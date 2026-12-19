begin;
create schema reinsurance;
set local search_path=reinsurance,pg_temp;
-- A cedent transfers a fraction of its own liability, never the insured's right.
create table reinsurance.cessions (
 policy_id uuid not null,
 cedent_id uuid not null,
 treaty_id uuid not null,
 share_ppm integer not null check (share_ppm between 1 and 1000000),
 primary key(policy_id,cedent_id)
);
create table reinsurance.recoverables (
 request_id uuid not null,
 cedent_id uuid not null,
 policy_id uuid not null,
 amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
 currency text not null,
 primary key(request_id,cedent_id),
 foreign key(policy_id,cedent_id) references reinsurance.cessions
);

create table reinsurance.receipts (
 request_id uuid not null,
 cedent_id uuid not null,
 remittance_id uuid not null unique,
 amount numeric not null,
 currency text not null,
 received_on date not null check(isfinite(received_on)),
 primary key(request_id,cedent_id),
 foreign key(request_id,cedent_id) references reinsurance.recoverables
);
create function reinsurance.reconcile() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from reinsurance.recoverables where request_id=new.request_id
     and cedent_id=new.cedent_id and amount=new.amount and currency=new.currency)
   or new.received_on<(reinsurance.fact('finance','paid',new.request_id)->>'paid_on')::date
 then raise exception 'Reinsurance remittance mismatch'; end if;
 return new;
end;
$$;
create trigger reconcile before insert on reinsurance.receipts
 for each row execute function reinsurance.reconcile();

-- A posted debt retains the exact basis and external allocation evidence.
create table reinsurance.bases (
 request_id uuid not null,
 cedent_id uuid not null,
 policy_id uuid not null,
 gross numeric not null check(gross>0 and gross<'NaN'::numeric and gross=trunc(gross,4)),
 currency text not null,
 issuer_ppm integer not null check(issuer_ppm between 1 and 1000000),
 allocation_ref text not null check(btrim(allocation_ref)<>''),
 primary key(request_id,cedent_id),
 foreign key(policy_id,cedent_id) references reinsurance.cessions
);
create function reinsurance.validate_debt() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from reinsurance.bases b join reinsurance.cessions c using(policy_id,cedent_id)
    where (b.request_id,b.policy_id,b.cedent_id,b.currency)=(new.request_id,new.policy_id,new.cedent_id,new.currency)
    and round(b.gross*b.issuer_ppm*c.share_ppm*0.000000000001,4)=new.amount)
 then raise exception 'Incorrect quota share'; end if;
 return new;
end;
$$;
create trigger validate_debt before insert on reinsurance.recoverables
 for each row execute function reinsurance.validate_debt();

create table reinsurance.treaties (
 treaty_id uuid primary key, cedent_id uuid not null, reinsurer_id uuid not null,
 effective_on date not null, expires date not null check(expires>effective_on),
 currency text not null, max_ppm integer not null check(max_ppm between 1 and 1000000),
 aggregate_cap numeric not null check(aggregate_cap>0 and aggregate_cap<'NaN'::numeric),
 check(cedent_id<>reinsurer_id)
);
alter table reinsurance.cessions add foreign key(treaty_id) references reinsurance.treaties;
create function reinsurance.confirm_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare term jsonb:=reinsurance.fact('policy_admin','term',new.policy_id); p jsonb; r jsonb;
 treaty reinsurance.treaties;
begin
 if current_setting('transaction_isolation')<>'serializable' then raise exception 'Serializable recovery required'; end if;
 if tg_table_name='cessions' then
  select * into strict treaty from reinsurance.treaties where treaty_id=new.treaty_id;
  if new.share_ppm>treaty.max_ppm or new.cedent_id<>treaty.cedent_id
   or (term->>'effective_on')::date<treaty.effective_on or (term->>'effective_on')::date>=treaty.expires
  then raise exception 'Outside treaty'; end if;
 elsif tg_table_name='bases' then
  p:=reinsurance.fact('finance','paid',new.request_id);
  r:=reinsurance.fact('claim','request',new.request_id);
  if ((p->>'amount')::numeric,p->>'currency') is distinct from (new.gross,new.currency)
    or ((r->>'amount')::numeric,r->>'currency',(r->>'policy')::uuid) is distinct from
       (new.gross,new.currency,new.policy_id)
  then raise exception 'Unmatched paid basis'; end if;
 else
  select t.* into strict treaty from reinsurance.treaties t join reinsurance.cessions c using(treaty_id)
    where c.cedent_id=new.cedent_id and c.policy_id=new.policy_id for update of t;
  if treaty.currency<>new.currency or
   (select coalesce(sum(d.amount),0)+new.amount from reinsurance.recoverables d
    join reinsurance.cessions c using(policy_id,cedent_id) where c.treaty_id=treaty.treaty_id
    and d.request_id<>new.request_id)>treaty.aggregate_cap
  then raise exception 'Treaty currency or aggregate exceeded'; end if;
 end if;
 return new;
end;
$$;
revoke all on function reinsurance.confirm_v1() from public;
create trigger confirm before insert on reinsurance.cessions for each row execute function reinsurance.confirm_v1();
create trigger confirm before insert on reinsurance.bases for each row execute function reinsurance.confirm_v1();
create trigger z_cap before insert on reinsurance.recoverables for each row execute function reinsurance.confirm_v1();
--@include domains/shared/immutable.sql
--@links 'policy_admin.term','finance.paid','claim.request'
--@include domains/shared/events.sql
do $routes$ begin
if to_regrole('relay_claim_reinsurance') is not null then
             grant usage on schema reinsurance to relay_claim_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_claim_reinsurance; end if;
if to_regrole('relay_finance_reinsurance') is not null then
             grant usage on schema reinsurance to relay_finance_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_finance_reinsurance; end if;
if to_regrole('relay_policy_admin_reinsurance') is not null then
             grant usage on schema reinsurance to relay_policy_admin_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_policy_admin_reinsurance; end if;
end; $routes$;
do $read$ begin if to_regrole('reinsurance_service') is not null then grant select on reinsurance.inbox_v1 to reinsurance_service; end if; end; $read$;
--@include domains/shared/history.sql
commit;
