begin;
create schema finance;
create schema accounting;
set local search_path = finance, pg_temp;

create table finance.payables (
 request_id uuid not null,
 idempotency_key text not null check (btrim(idempotency_key)<>''),
 payee_ref text not null check (btrim(payee_ref)<>''),
 submitted_at timestamptz not null check (isfinite(submitted_at)),
 currency_code text not null check (btrim(currency_code)<>''),
 requested_amount numeric(22,4) not null check (requested_amount>0 and requested_amount<'NaN'::numeric),
 primary key (request_id),
 unique (idempotency_key)
);

create table finance.payable_lines (
 request_line_id uuid not null,
 request_id uuid not null references payables (request_id) deferrable initially deferred,
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 component_code text not null check (component_code in ('PRINCIPAL','INTEREST')),
 amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
 primary key (request_line_id)
);
create index ix_payables_payee on payables (payee_ref,submitted_at);
create index ix_payables_lines on payable_lines (request_id);

create table finance.disbursements (
 payment_ref text not null check (btrim(payment_ref)<>''),
 request_id uuid not null references payables (request_id),
 account_holder_ref text not null check (btrim(account_holder_ref)<>''),
 approved_by text not null check (btrim(approved_by)<>''),
 paid_on date not null check (isfinite(paid_on)),
 paid_amount numeric(22,4) not null check (paid_amount>0 and paid_amount<'NaN'::numeric),
 primary key (payment_ref),
 unique (request_id)
);

create function finance.guard_payable() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_op<>'INSERT' or current_setting('transaction_isolation')<>'serializable'
 then raise exception 'Append only in serializable transaction'; end if;
 if tg_table_name='journal_lines' then
  if exists(select 1 from accounting.journal_entries where journal_id=new.journal_id)
  then raise exception 'FIN74: posted journal frozen, reverse or post an adjustment'; end if;
 elsif tg_table_name='payable_lines' then
  if exists(select 1 from payables where request_id=new.request_id) then raise exception 'Closed payable'; end if;
 elsif tg_table_name='payables' then
  if new.requested_amount is distinct from (select sum(amount) from payable_lines where request_id=new.request_id)
   then raise exception 'Payable lines do not reconcile'; end if;
 elsif tg_table_name='disbursements' then
  if new.paid_amount is distinct from (select requested_amount from payables where request_id=new.request_id)
   then raise exception 'Payment must match payable'; end if;
 end if;
 return new;
end;
$$;
create trigger protect before insert or update or delete on payables for each row execute function finance.guard_payable();
create trigger protect before insert or update or delete on payable_lines for each row execute function finance.guard_payable();
create trigger protect before insert or update or delete on disbursements for each row execute function finance.guard_payable();


create view finance.v_payee_purposes with (security_invoker=true) as
 select a.payee_ref,a.request_id,a.submitted_at,l.request_line_id,l.benefit_scheme,l.benefit_version,l.benefit_code,l.component_code,
  a.currency_code,l.amount,d.payment_ref,d.paid_on
 from payables a join payable_lines l using(request_id) left join disbursements d using(request_id);

-- BR-74 財務庫自行控管競爭的狀態轉換。每次成功狀態變動有一個全域事件鍵。
create table finance.payable_events (
 request_id uuid not null references payables (request_id),
 event_no integer not null check (event_no>0),
 event_ref text not null check (btrim(event_ref)<>''),
 state_code text not null check (state_code in ('ACCEPTED','APPROVED','EXECUTING','FAILED','CANCELLED','PAID')),
 occurred_at timestamptz not null default clock_timestamp() check (isfinite(occurred_at)),
 actor_ref text not null check (btrim(actor_ref)<>''),
 reason_code text,
 primary key (request_id,event_no),
 unique (event_ref),
 check (state_code not in ('FAILED','CANCELLED') or reason_code is not null),
 check (reason_code in ('BANK_RETURN','DUPLICATE','INVALID_ACCOUNT','CANCEL_REQUEST','STALE_DECISION','TECHNICAL_FAILURE','REJECTED'))
);

create function finance.advance74() returns trigger language plpgsql set search_path from current as $$
declare last_event record; t timestamptz;
begin
 select submitted_at into strict t from payables where request_id=new.request_id for update;
 select * into last_event from payable_events where request_id=new.request_id order by event_no desc limit 1;
 if tg_table_name='disbursements' then
  if last_event.state_code is distinct from 'EXECUTING' or last_event.actor_ref=new.approved_by
   or not exists(select 1 from payable_events where request_id=new.request_id
       and state_code='APPROVED' and actor_ref=new.approved_by)
  then raise exception 'FIN74: payment requires separate approval and execution'; end if;
  return new;
 end if;
 if new.event_no<>coalesce(last_event.event_no,0)+1 or new.occurred_at<coalesce(last_event.occurred_at,t)
  or not (case coalesce(last_event.state_code,'RECEIVED')
   when 'RECEIVED' then new.state_code in ('ACCEPTED','FAILED','CANCELLED')
   when 'ACCEPTED' then new.state_code in ('APPROVED','FAILED','CANCELLED')
   when 'APPROVED' then new.state_code in ('EXECUTING','FAILED','CANCELLED')
   when 'EXECUTING' then new.state_code in ('PAID','FAILED')
   else false end)
 then raise exception 'FIN74: invalid transition or terminal request'; end if;
 if new.state_code='PAID' and not exists(select 1 from disbursements
   where request_id=new.request_id and payment_ref=new.event_ref)
 then raise exception 'FIN74: missing disbursement'; end if;
 if new.state_code='EXECUTING' and last_event.actor_ref=new.actor_ref
 then raise exception 'FIN74: approver cannot execute payment'; end if;
 return new;
end;
$$;
create function finance.paid74() returns trigger language plpgsql set search_path from current as $$
begin
 insert into payable_events(request_id,event_no,event_ref,state_code,actor_ref,occurred_at)
 select request_id,event_no+1,new.payment_ref,'PAID',actor_ref,greatest(clock_timestamp(),occurred_at)
 from payable_events where request_id=new.request_id and state_code='EXECUTING';
 if not found then raise exception 'FIN74: missing execution'; end if;
 return new;
end;
$$;
create trigger protect before insert or update or delete on payable_events for each row execute function finance.guard_payable();
create trigger advance74 before insert on payable_events for each row execute function finance.advance74();
create trigger advance74 before insert on disbursements for each row execute function finance.advance74();
create trigger paid74 after insert on disbursements for each row execute function finance.paid74();

create view finance.v_response_events with (security_invoker=true) as
 select request_id,1+row_number() over(partition by request_id order by event_no) as event_no,
 event_ref as result_ref,state_code,occurred_at,actor_ref,reason_code
 from payable_events where state_code in ('ACCEPTED','FAILED','CANCELLED','PAID');


set local search_path = accounting, finance, pg_temp;
create table accounting.journal_entries (
 journal_id uuid not null default uuidv7(),
 source_ref text not null,
 posted_on date not null,
 primary key (journal_id),
 unique (source_ref),
 check (btrim(source_ref) <> '')
);

create table accounting.journal_lines (
 journal_id uuid not null,
 line_no integer not null,
 account_code text not null,
 currency_code text not null,
 signed_amount numeric(22,4) not null,
 primary key (journal_id, line_no),
 foreign key (journal_id) references journal_entries (journal_id) deferrable initially deferred,
 check (btrim(account_code) <> ''),
 check (btrim(currency_code) <> ''),
 check (signed_amount <> 'NaN'::numeric),
 check (line_no > 0 and signed_amount <> 0)
);

create function require_balanced_journal() returns trigger
language plpgsql set search_path from current as $$
begin
  if not exists (select 1 from journal_lines where journal_id = new.journal_id)
    or exists (select 1 from journal_lines where journal_id = new.journal_id
         group by currency_code having sum(signed_amount) <> 0) then
    raise exception 'Unbalanced journal %', new.journal_id;
  end if;
  return null;
end;
$$;

create constraint trigger balance_header after insert on journal_entries
deferrable initially deferred for each row execute function require_balanced_journal();

create constraint trigger balance_lines after insert on journal_lines
deferrable initially deferred for each row execute function require_balanced_journal();


create trigger protect before insert or update or delete on journal_entries for each row execute function finance.guard_payable();
create trigger protect before insert or update or delete on journal_lines for each row execute function finance.guard_payable();

create function finance.block_truncate() returns trigger language plpgsql set search_path from current as $$
begin
 raise exception 'FIN74: financial records cannot be truncated';
end;
$$;
do $protect$
declare t regclass;
begin
 foreach t in array array['finance.payables'::regclass,'finance.payable_lines'::regclass,
  'finance.payable_events'::regclass,'finance.disbursements'::regclass,
  'accounting.journal_entries'::regclass,'accounting.journal_lines'::regclass]
 loop
  execute format('create trigger deny_truncate before truncate on %s for each statement execute function finance.block_truncate()',t);
 end loop;
end;
$protect$;
