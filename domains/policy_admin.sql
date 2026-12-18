-- The policy timeline owns legal effect. All foreign references below are local.
create table policy_admin.versions (
 policy_id uuid references policy_admin.policies,
 revision integer check (revision>0),
 coverage_id uuid not null references policy_admin.policy_coverages,
 application_id uuid not null,
 rule_id uuid not null,
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 effective_on date not null,
 valid_until date not null,
 status text not null check (status in ('ACTIVE','LAPSED','SURRENDERED','MATURED','CANCELLED')),
 terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
 command_id uuid not null unique,
 primary key(policy_id,revision),
 check (effective_on<valid_until or (effective_on=valid_until and status='MATURED'))
);
create unique index one_issue on policy_admin.versions(application_id) where revision=1;

create function policy_admin.check_version() returns trigger language plpgsql
 set search_path=pg_catalog as $$
declare prev policy_admin.versions;
begin
 if not exists(select from policy_admin.policy_coverages
    where policy_id=new.policy_id and coverage_id=new.coverage_id)
 then raise exception 'Coverage belongs to another policy'; end if;
 if new.revision=1 then
  if new.status<>'ACTIVE' or new.command_id<>new.application_id then raise exception 'Invalid issue'; end if;
 else
  select * into prev from policy_admin.versions where policy_id=new.policy_id and revision=new.revision-1;
  if not found or prev.status not in ('ACTIVE','LAPSED') or prev.effective_on>new.effective_on
    or (prev.application_id,prev.coverage_id,prev.rule_id,prev.currency,prev.valid_until)
        is distinct from (new.application_id,new.coverage_id,new.rule_id,new.currency,new.valid_until)
    or (new.status='MATURED')<>(new.effective_on=new.valid_until)
    or (prev.status='LAPSED' and new.status not in ('ACTIVE','CANCELLED','MATURED'))
    or (prev.terms_hash<>new.terms_hash)<>(prev.status='ACTIVE' and new.status='ACTIVE')
  then raise exception 'Invalid policy history'; end if;
 end if;
 return new;
end;
$$;
create trigger timeline before insert on policy_admin.versions
 for each row execute function policy_admin.check_version();

-- Contract identities only. A policy number alone never proves eligibility.
create view policy_admin.outgoing as
 select coverage_id as object_id, 1::bigint as revision,
   jsonb_build_object('policy',policy_id,'number',policy_no,'scope',coverage_scope,
    'coverage',coverage_no,'component',component_kind,'product',product_ref) as payload
 from policy_admin.policy_coverages join policy_admin.policies using(policy_id)
 where exists (select from policy_admin.versions v
               where v.coverage_id=policy_coverages.coverage_id and v.revision=1);

-- A prepaid renewal is a fresh, independently issued adjacent term.
create table policy_admin.renewals (
 previous_id uuid primary key references policy_admin.policies,
 successor_id uuid not null unique references policy_admin.policies,
 check (previous_id<>successor_id)
);
create function policy_admin.adjacent() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from policy_admin.versions old_term join policy_admin.versions new_term
      on old_term.valid_until=new_term.effective_on and old_term.currency=new_term.currency
      where old_term.policy_id=new.previous_id and old_term.status='MATURED'
       and new_term.policy_id=new.successor_id and new_term.revision=1)
 then raise exception 'Renewal requires adjacent issued terms'; end if;
 return new;
end;
$$;
create trigger adjacent before insert on policy_admin.renewals
 for each row execute function policy_admin.adjacent();
