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
