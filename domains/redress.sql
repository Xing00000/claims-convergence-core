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
