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
