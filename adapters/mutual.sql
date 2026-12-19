begin;
create schema mutual;
set local search_path=mutual,pg_temp;
-- Optional federation adapter. One mandate per immutable product version.
create table mutual.mandates (
 mandate_id uuid primary key,
 rule_id uuid not null,
 product_ref text not null check (btrim(product_ref)<>''),
 terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$')
);
create table mutual.members (
 mandate_id uuid references mutual.mandates,
 issuer_id uuid not null,
 signer name not null,
 share_ppm integer not null check (share_ppm between 1 and 1000000),
 primary key(mandate_id,issuer_id),
 unique(mandate_id,signer)
);
create table mutual.approvals (
 mandate_id uuid not null,
 signer name not null,
 digest text not null,
 signed_at timestamptz not null default clock_timestamp(),
 primary key(mandate_id,signer),
 foreign key(mandate_id,signer) references mutual.members(mandate_id,signer)
);
create function mutual.digest(k uuid) returns text language sql stable security definer
 set search_path=pg_catalog as $$
 select encode(sha256(convert_to(jsonb_build_array('JOINT-PG18-v1',to_jsonb(m),
     (select jsonb_agg(t order by issuer_id) from mutual.members t where mandate_id=k)
  )::text,'UTF8')),'hex') from mutual.mandates m where m.mandate_id=k
$$;
create function mutual.guard() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if current_setting('transaction_isolation')<>'serializable' then raise exception 'Serializable mandate required'; end if;
 perform from mutual.mandates where mandate_id=new.mandate_id for update;
 if tg_table_name='members' then
  if exists(select from mutual.approvals where mandate_id=new.mandate_id)
  then raise exception 'Signed roster'; end if;
 elsif new.signer<>session_user or new.digest is distinct from mutual.digest(new.mandate_id)
   or (select sum(share_ppm) from mutual.members where mandate_id=new.mandate_id) is distinct from 1000000
 then raise exception 'Invalid signature, mandate or shares'; end if;
 return new;
end;
$$;
create trigger guard before insert on mutual.members for each row execute function mutual.guard();
create trigger guard before insert on mutual.approvals for each row execute function mutual.guard();
create function mutual.sign(k uuid, expected text) returns void language plpgsql security definer
 set search_path=pg_catalog as $$
begin
 insert into mutual.approvals(mandate_id,signer,digest) values(k,session_user,expected)
 on conflict(mandate_id,signer) do nothing;
end;
$$;
revoke all on function mutual.sign(uuid,text),mutual.digest(uuid) from public;
create view mutual.authorized as
 select m.*, mutual.digest(mandate_id) as digest from mutual.mandates m
 where (select sum(share_ppm) from mutual.members where mandate_id=m.mandate_id)=1000000
 and not exists(select from mutual.members t where t.mandate_id=m.mandate_id and not exists(
   select from mutual.approvals a where a.mandate_id=m.mandate_id and a.signer=t.signer
     and a.digest=mutual.digest(m.mandate_id)));

-- Multiple issuer-facing numbers resolve to the same contract and coverage.
create table mutual.policy_aliases (
 mandate_id uuid not null,
 issuer_id uuid not null,
 external_no text not null check (btrim(external_no)<>''),
 policy_id uuid not null,
 coverage_id uuid not null,
 primary key(issuer_id,external_no),
 unique(issuer_id,policy_id),
 foreign key(mandate_id,issuer_id) references mutual.members
);

-- One confirmed mandate for every alias of a contract.
create table mutual.contracts (
 policy_id uuid primary key,
 coverage_id uuid not null unique,
 mandate_id uuid not null references mutual.mandates,
 unique(policy_id,coverage_id,mandate_id)
);
alter table mutual.policy_aliases add foreign key(policy_id,coverage_id,mandate_id)
 references mutual.contracts(policy_id,coverage_id,mandate_id);
create function mutual.authorize() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if not exists(select from mutual.authorized where mandate_id=new.mandate_id)
 then raise exception 'Unsigned mandate'; end if;
 return new;
end;
$$;
create trigger authorize before insert on mutual.contracts for each row execute function mutual.authorize();
do $members$
begin
 if to_regrole('mutual_service') is not null then
   grant execute on function mutual.digest(uuid) to mutual_service;
 end if;
end;
$members$;
revoke all on function mutual.guard(), mutual.authorize() from public;
--@include domains/shared/immutable.sql
commit;
