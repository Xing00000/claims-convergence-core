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
--@links 'claim.adjustment','claim.principal'
--@include domains/shared/events.sql
create view finance.to_claim as select topic,object_id,revision,event_id,
                    body as body from finance.outbox where topic in ('recovered');
create view finance.to_reinsurance as select topic,object_id,revision,event_id,
                    body as body from finance.outbox where topic in ('paid');
do $routes$ begin
if to_regrole('relay_finance_claim') is not null then
             grant usage on schema finance to relay_finance_claim;
             grant select on finance.to_claim to relay_finance_claim; end if;
if to_regrole('relay_claim_finance') is not null then
             grant usage on schema finance to relay_claim_finance;
             grant execute on function finance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_claim_finance; end if;
if to_regrole('relay_finance_reinsurance') is not null then
             grant usage on schema finance to relay_finance_reinsurance;
             grant select on finance.to_reinsurance to relay_finance_reinsurance; end if;
end; $routes$;
create function finance.confirm_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.state_code='PAID' then
  insert into finance.outbox(topic,object_id,revision,body)
   select 'paid',new.request_id,1,jsonb_build_object('amount',d.paid_amount,'currency',p.currency_code,
     'bank_ref',new.event_ref,'paid_on',d.paid_on)
    from finance.payables p join finance.disbursements d using(request_id) where p.request_id=new.request_id;
  if not found then raise exception 'Unmatched remittance'; end if;
 end if;
 return new;
end;
$$;
revoke all on function finance.confirm_v1() from public;
create trigger confirm after insert on finance.payable_events for each row execute function finance.confirm_v1();

-- Match the journal to a real disbursement, including currency and both legs.
create table accounting.payment_postings (
 request_id uuid primary key references finance.disbursements(request_id),
 journal_id uuid not null unique references accounting.journal_entries
);
create function accounting.check_payment() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op<>'INSERT' or not exists(select from finance.disbursements d join finance.payables p using(request_id)
   join accounting.journal_entries j on j.journal_id=new.journal_id
   where p.request_id=new.request_id and j.source_ref=d.payment_ref and j.posted_on>=d.paid_on
     and (select count(*)=2 and bool_and(l.currency_code=p.currency_code and
         ((l.account_code='CLAIMS_PAYABLE' and l.signed_amount=d.paid_amount)
           or (l.account_code='BANK' and l.signed_amount=-d.paid_amount)))
          from accounting.journal_lines l where l.journal_id=new.journal_id))
 then raise exception 'Unmatched payment posting'; end if;
 return new;
end;
$$;
create trigger reconcile before insert or update or delete on accounting.payment_postings
 for each row execute function accounting.check_payment();
create trigger frozen before truncate on accounting.payment_postings for each statement execute function finance.block_truncate();

-- The inbox identity and the journal are committed together. Posting only
-- the difference leaves previously reconciled bank journals intact.
create function accounting.accrue() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare b jsonb:=new.body; prior jsonb; delta numeric:=(b->>'delta')::numeric;
  amount numeric:=(b->>'amount')::numeric; ccy text:=b->>'currency'; k uuid:=new.event_id;
begin
 if new.revision>1 then
  prior:=finance.fact('claim','adjustment',new.object_id,new.revision-1);
 end if;
 if (b->>'previous')::uuid is distinct from (prior->>'decision')::uuid
    or (b->>'decision')::uuid is null or (b->>'loss_on')::date is null
    or prior is not null and (ccy,b->>'loss_on') is distinct from (prior->>'currency',prior->>'loss_on')
    or (ccy ~ '^[A-Z]{3}$' and amount>=0 and amount<'NaN'::numeric and amount=trunc(amount,4)) is not true
    or (b->>'reversal')::numeric is distinct from -coalesce((prior->>'amount')::numeric,0)
    or delta is distinct from amount+(b->>'reversal')::numeric
 then raise exception 'Invalid adjustment chain'; end if;
 if delta<>0 then
  insert into accounting.journal_lines values(k,1,'CLAIMS_EXPENSE',ccy,delta),(k,2,'CLAIMS_PAYABLE',ccy,-delta);
  insert into accounting.journal_entries values(k,'D1:'||(b->>'decision'),(new.received_at at time zone 'UTC')::date);
 end if;
 return new;
end;
$$;
revoke all on function accounting.accrue() from public;
create trigger accrue after insert on finance.inbox_v1
 for each row when (new.origin='claim' and new.topic='adjustment') execute function accounting.accrue();

-- BR-84 approves the original instruction and the apportioned bank
-- components together. Never infer original principal by dividing rounded cash.
create view finance.principal_units with (security_invoker=true) as
 select i.object_id request_id,(u->>'unit')::uuid unit_id,(u->>'decision')::uuid decision_id,
    (u->>'principal')::numeric principal,i.body->>'currency' currency,
    coalesce(u->>'award_currency',i.body->>'currency') award_currency,
    coalesce(u->>'award_principal',u->>'principal')::numeric award_principal
 from finance.inbox_v1 i cross join lateral jsonb_array_elements(i.body->'units') u
 where i.origin='claim' and i.topic='principal';

-- Validate in either order. A principal message may precede local intake.
create function finance.match_principal() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare k uuid; b jsonb;
begin
 if tg_table_name='inbox_v1' then
  k:=new.object_id;
  b:=new.body;
 else
  k:=new.request_id;
  select body into b from finance.inbox_v1 where origin='claim' and topic='principal' and object_id=k;
  if not found then return new; end if;
 end if;
 if (jsonb_typeof(b->'units')='array' and jsonb_array_length(b->'units')>0
     and (b->>'amount')::numeric>0 and b->>'currency' ~ '^[A-Z]{3}$') is not true
   or (select count(*)<>count(distinct (x->>'unit')::uuid)
      or not bool_and(coalesce((x->>'principal')::numeric between 0 and (b->>'amount')::numeric,false))
       from jsonb_array_elements(b->'units') x)
   or exists(select from finance.principal_units u where u.request_id=k and
          ((award_currency ~ '^[A-Z]{3}$' and award_principal>=0 and award_principal<1e18
            and award_principal=trunc(award_principal,4) and (principal>0)=(award_principal>0)
            and (currency<>award_currency or principal=award_principal)) is not true))
   or exists(select from finance.payables p where request_id=k and
    ((p.currency_code,p.requested_amount) is distinct from (b->>'currency',(b->>'amount')::numeric)
     or (select sum((x->>'principal')::numeric) from jsonb_array_elements(b->'units') x)
       is distinct from (select coalesce(sum(amount),0) from finance.payable_lines
                         where request_id=k and component_code='PRINCIPAL')))
 then raise exception 'Unmatched principal allocation'; end if;
 return new;
end;
$$;
revoke all on function finance.match_principal() from public;
create trigger apply_principal after insert on finance.inbox_v1
 for each row when (new.origin='claim' and new.topic='principal') execute function finance.match_principal();
create trigger match_principal after insert on finance.payables
 for each row execute function finance.match_principal();

-- Principal applications are derived from actual posted bank payments only.
create view finance.unit_balances with (security_invoker=true) as
 with accrual as (
  select object_id as unit_id,body->>'currency' as currency,sum((body->>'delta')::numeric) as awarded
  from finance.inbox_v1 where origin='claim' and topic='adjustment' group by 1,2
 ), cash as (
  select u.unit_id,u.award_currency as currency,sum(u.award_principal) as paid
  from finance.principal_units u join accounting.payment_postings j using(request_id)
  group by 1,2
 )
 select unit_id,currency,awarded,coalesce(paid,0) as paid,
    greatest(awarded-coalesce(paid,0),0) as outstanding,
    greatest(coalesce(paid,0)-awarded,0) as recovery_due
 from accrual left join cash using(unit_id,currency);
-- BR-73 imports must reconcile the principal projection before execution.
-- Locally originated FIN74 entries have no claims message.
alter table finance.payables add column claims_import boolean not null default false;

create table finance.recovery_orders (
 order_id uuid primary key, unit_id uuid not null, decision_id uuid not null,
 request_id uuid not null references accounting.payment_postings,
 currency text not null check(currency ~ '^[A-Z]{3}$'),
 amount numeric not null check(amount>0 and amount<1e18 and amount=trunc(amount,4)),
 authorized_by name not null, recorded_at timestamptz not null default clock_timestamp()
);
create index recovery_by_unit on finance.recovery_orders(unit_id,currency,decision_id);
create index recovery_by_payment on finance.recovery_orders(request_id);
create table finance.recovery_receipts (
 bank_ref text primary key check(btrim(bank_ref)<>''),
 order_id uuid not null unique references finance.recovery_orders,
 received_on date not null check(isfinite(received_on)),
 journal_id uuid not null unique references accounting.journal_entries,
 received_by name not null
);
create trigger immutable before update or delete or truncate on finance.recovery_orders
 for each statement execute function finance.seal_events();
create trigger immutable before update or delete or truncate on finance.recovery_receipts
 for each statement execute function finance.seal_events();

-- Keep original disbursements and recovery postings separately auditable.
alter view finance.unit_balances rename to gross_balances;
create view finance.unit_balances with (security_invoker=true) as
 with credits as (
   select unit_id,currency,sum(amount) recovered from finance.recovery_orders
    join finance.recovery_receipts using(order_id) group by 1,2
 )
 select unit_id,currency,awarded,paid,
    greatest(awarded-paid+coalesce(recovered,0),0) as outstanding,
    greatest(paid-coalesce(recovered,0)-awarded,0) as recovery_due,
    coalesce(recovered,0) as recovered,paid-coalesce(recovered,0) as net_paid
 from finance.gross_balances left join credits using(unit_id,currency);

-- Every monetary command compares against the latest contiguous award.
-- Serializable predicate reads include competing orders and in-flight payments.
create function finance.check_balance(k uuid,d uuid,ccy text) returns void
 language plpgsql set search_path=pg_catalog as $$
declare head jsonb;
begin
 select body into head from finance.inbox_v1 where origin='claim' and topic='adjustment' and object_id=k
  order by revision desc limit 1;
 if current_setting('transaction_isolation')<>'serializable' or d is null or
    ((head->>'decision')::uuid,head->>'currency') is distinct from (d,ccy)
    or exists(select from finance.gaps where origin='claim' and topic='adjustment' and object_id=k)
 then raise exception 'Unknown or stale award'; end if;
end;
$$;

create function finance.guard_execution() returns trigger language plpgsql set search_path=pg_catalog as $$
declare u record; due numeric; reserved numeric;
begin
 if exists(select from finance.payables where request_id=new.request_id and claims_import)
    and not exists(select from finance.principal_units where request_id=new.request_id)
 then raise exception 'Missing claims principal'; end if;
 for u in select * from finance.principal_units where request_id=new.request_id and principal>0 loop
  perform finance.check_balance(u.unit_id,u.decision_id,u.award_currency);
  select outstanding into strict due from finance.unit_balances where unit_id=u.unit_id and currency=u.award_currency;
  select coalesce(sum(p.award_principal),0) into reserved
   from finance.principal_units p join finance.payable_events e using(request_id)
   where p.unit_id=u.unit_id and p.award_currency=u.award_currency and e.state_code='EXECUTING'
    and not exists(select from finance.payable_events f where f.request_id=p.request_id and f.state_code='FAILED')
    and not exists(select from accounting.payment_postings j where j.request_id=p.request_id);
  if u.award_principal+reserved>due then raise exception 'Principal exceeds open balance'; end if;
 end loop;
 return new;
end;
$$;
create trigger verify_execution before insert on finance.payable_events
 for each row when (new.state_code='EXECUTING') execute function finance.guard_execution();

create function finance.check_recovery(k uuid,d uuid,req uuid,ccy text,n numeric,
    reserve boolean default false) returns date
 language plpgsql set search_path=pg_catalog as $$
declare paid_day date; remaining numeric; debt numeric; held numeric; held_req numeric;
begin
 perform finance.check_balance(k,d,ccy);
 select p.paid_on,b.recovery_due,u.principal into paid_day,debt,remaining
 from finance.principal_units u join accounting.payment_postings j using(request_id)
 join finance.disbursements p using(request_id)
 join finance.unit_balances b on (b.unit_id,b.currency)=(u.unit_id,u.award_currency)
 where u.request_id=req and u.unit_id=k and u.currency=ccy and u.award_currency=ccy;
 if not found then raise exception 'Recovery exceeds verified payment or open debt'; end if;

 -- Settled receipts reduce both debt (via unit_balances) and their specific
 -- payment. Only current, unsettled orders reserve the remaining capacity.
 select remaining-coalesce(sum(o.amount) filter(where o.request_id=req and r.order_id is not null),0),
        coalesce(sum(o.amount) filter(where o.decision_id=d and r.order_id is null),0),
        coalesce(sum(o.amount) filter(where o.decision_id=d and r.order_id is null and o.request_id=req),0)
 into remaining,held,held_req
 from finance.recovery_orders o left join finance.recovery_receipts r using(order_id)
 where o.unit_id=k and o.currency=ccy;
 if n>remaining or n>debt then raise exception 'Recovery exceeds verified payment or open debt'; end if;
 if reserve and (n+held>debt or n+held_req>remaining)
 then raise exception 'Recovery exceeds unreserved balance'; end if;
 return paid_day;
end;
$$;

-- Each independently approved installment has exactly one real bank receipt.
create function finance.authorize_recovery(id uuid,k uuid,d uuid,req uuid,ccy text,n numeric) returns uuid
 language plpgsql security definer set search_path=pg_catalog as $$
begin
 if session_user<>'finance_recovery_reviewer' then raise exception 'Reviewer required'; end if;
 if exists(select from finance.recovery_orders where order_id=id) then
  if not exists(select from finance.recovery_orders where order_id=id and
    (unit_id,decision_id,request_id,currency,amount)=(k,d,req,ccy,n))
  then raise exception 'Conflicting recovery order'; end if;
  return id;
 end if;
 perform finance.check_recovery(k,d,req,ccy,n,true);
 insert into finance.recovery_orders values(id,k,d,req,ccy,n,session_user);
 return id;
end;
$$;
create function finance.receive_recovery(id uuid,ref text,day_on date,ccy text,n numeric) returns uuid
 language plpgsql security definer set search_path=pg_catalog set timezone='UTC' as $$
declare o record; j uuid;
begin
 if session_user<>'finance_bank_feed' or current_setting('transaction_isolation')<>'serializable'
 then raise exception 'Bank channel required'; end if;
 select * into strict o from finance.recovery_orders where order_id=id;
 if (o.currency,o.amount) is distinct from (ccy,n) or o.authorized_by=session_user
 then raise exception 'Payment does not match recovery approval'; end if;
 select journal_id into j from finance.recovery_receipts
  where (order_id,bank_ref,received_on)=(id,ref,day_on);
 if found then return j; end if;
 if exists(select from finance.recovery_receipts where bank_ref=ref or order_id=id)
 then raise exception 'Conflicting bank receipt'; end if;
 if day_on>current_date or day_on<finance.check_recovery(o.unit_id,o.decision_id,o.request_id,ccy,n)
 then raise exception 'Invalid recovery date'; end if;
 j:=uuidv7();
 insert into accounting.journal_lines values(j,1,'BANK',ccy,n),(j,2,'CLAIMS_PAYABLE',ccy,-n);
 insert into accounting.journal_entries values(j,'RETURN:'||ref,day_on);
 insert into finance.recovery_receipts values(ref,id,day_on,j,session_user);
 insert into finance.outbox(topic,object_id,revision,body)
 values('recovered',id,1,jsonb_build_object('unit',o.unit_id,'decision',o.decision_id,'request',o.request_id,
    'amount',n,'currency',ccy,'effective_on',day_on,'journal',j));
 return j;
end;
$$;
revoke all on function finance.authorize_recovery(uuid,uuid,uuid,uuid,text,numeric),
 finance.receive_recovery(uuid,text,date,text,numeric) from public;
do $roles$
begin
 if to_regrole('finance_recovery_reviewer') is not null then
  grant usage on schema finance to finance_recovery_reviewer;
  grant execute on function finance.authorize_recovery(uuid,uuid,uuid,uuid,text,numeric) to finance_recovery_reviewer;
 end if;
 if to_regrole('finance_bank_feed') is not null then
  grant usage on schema finance to finance_bank_feed;
  grant execute on function finance.receive_recovery(uuid,text,date,text,numeric) to finance_bank_feed;
 end if;
end;
$roles$;
--@include domains/shared/history.sql
commit;
