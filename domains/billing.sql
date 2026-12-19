begin;
create schema billing;
set local search_path=billing,pg_temp;
create table billing.invoices (
 application_id uuid primary key,
 premium bigint not null check (premium>0),
 currency text not null check (currency ~ '^[A-Z]{3}$')
);
create table billing.collections (
 application_id uuid primary key references billing.invoices,
 payment_id uuid not null unique,
 amount bigint not null check (amount>0),
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 paid_on date not null
);

create function billing.reconcile() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from billing.invoices where application_id=new.application_id
               and premium=new.amount and currency=new.currency)
 then raise exception 'Premium mismatch'; end if;
 return new;
end;
$$;
create trigger reconcile before insert on billing.collections for each row execute function billing.reconcile();

-- The invoice is the aggregate. Cash movements stay in integer minor units.
create table billing.dues (
 application_id uuid references billing.invoices, installment integer check(installment>0),
 due_on date not null check(isfinite(due_on)), amount bigint not null check(amount>0),
 primary key(application_id,installment)
);
create table billing.movements (
 movement_id uuid primary key, application_id uuid not null, installment integer not null,
 sequence_no integer not null check(sequence_no>0), bank_ref text not null unique check(btrim(bank_ref)<>''),
 funds_effective_on date not null check(isfinite(funds_effective_on)), amount bigint not null check(amount<>0),
 currency text not null, reverses uuid unique references billing.movements,
 foreign key(application_id,installment) references billing.dues,
 unique(application_id,sequence_no), check((amount<0)=(reverses is not null))
);
create function billing.post_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare k uuid:=new.application_id; d jsonb:=billing.fact('underwriting','ruling',k);
    total bigint; collected bigint; last_no integer; latest date; due bigint;
begin
 if current_setting('transaction_isolation')<>'serializable' or (d->>'accepted')::boolean is not true
 then raise exception 'Billing requires accepted risk'; end if;
 if tg_table_name='invoices' then
  if (new.premium,new.currency) is distinct from ((d->>'premium')::bigint,d->>'currency')
   then raise exception 'Invoice disagrees with ruling'; end if;
  return new;
 end if;
 select premium into strict total from billing.invoices where application_id=k for update;
 select coalesce(max(sequence_no),0),max(funds_effective_on),coalesce(sum(amount),0)
  into last_no,latest,collected from billing.movements where application_id=k;
 if tg_table_name='dues' then
  if last_no<>0 or new.due_on not between (d->>'decided_on')::date and (d->>'expires')::date
    or (select coalesce(sum(amount),0)+new.amount>total or coalesce(max(installment),0)+1<>new.installment
        or max(due_on)>new.due_on from billing.dues where application_id=k)
  then raise exception 'Invalid installment schedule'; end if;
 elsif tg_table_name='movements' then
  select amount into strict due from billing.dues where application_id=k and installment=new.installment;
  if last_no+1<>new.sequence_no or new.currency<>d->>'currency' or new.funds_effective_on<latest
    or new.funds_effective_on<(d->>'decided_on')::date
    or (select sum(amount) from billing.dues where application_id=k)<>total
    or (select coalesce(sum(amount),0)+new.amount from billing.movements
        where application_id=k and installment=new.installment) not between 0 and due
    or (new.amount<0 and not exists(select from billing.movements m where movement_id=new.reverses
        and m.application_id=k and m.installment=new.installment and m.amount=-new.amount))
  then raise exception 'Invalid collection, sequence or reversal'; end if;
  if exists(select from billing.collections where application_id=k) then
    insert into billing.outbox(topic,object_id,revision,body)
     select 'premium',k,1+count(*),jsonb_build_object('balance',collected+new.amount,'movement',new.movement_id,'paid_on',new.funds_effective_on,
       'status',case when collected+new.amount=total then 'RESTORED' else 'SHORTFALL' end)
      from billing.outbox where object_id=k and topic='premium';
  end if;
 else
  if total<>collected or new.paid_on is distinct from latest or new.paid_on>(d->>'expires')::date
   then raise exception 'Collection not reconciled'; end if;
 end if;
 return new;
end;
$$;
create trigger payment before insert on billing.invoices for each row execute function billing.post_v1();
create trigger payment before insert on billing.dues for each row execute function billing.post_v1();
create trigger payment before insert on billing.movements for each row execute function billing.post_v1();
create trigger verify before insert on billing.collections for each row execute function billing.post_v1();
create function billing.confirm_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 insert into billing.outbox(topic,object_id,revision,body) values('premium',new.application_id,1,
  to_jsonb(new)||jsonb_build_object('status','SETTLED'));
 return new;
end;
$$;
revoke all on function billing.post_v1(),billing.confirm_v1() from public;
create trigger paid after insert on billing.collections for each row execute function billing.confirm_v1();
--@include domains/shared/immutable.sql
--@links 'underwriting.ruling'
--@include domains/shared/events.sql
create view billing.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from billing.outbox where topic in ('premium');
do $routes$ begin
if to_regrole('relay_underwriting_billing') is not null then
             grant usage on schema billing to relay_underwriting_billing;
             grant execute on function billing.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_billing; end if;
if to_regrole('relay_billing_policy_admin') is not null then
             grant usage on schema billing to relay_billing_policy_admin;
             grant select on billing.to_policy_admin to relay_billing_policy_admin; end if;
end; $routes$;
--@include domains/shared/history.sql
commit;
