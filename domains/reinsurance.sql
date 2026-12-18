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
 primary key(request_id,cedent_id),
 foreign key(request_id,cedent_id) references reinsurance.recoverables
);
create function reinsurance.reconcile() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from reinsurance.recoverables where request_id=new.request_id
     and cedent_id=new.cedent_id and amount=new.amount and currency=new.currency)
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
