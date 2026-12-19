begin;
create schema policy_admin;
set local search_path=policy_admin,pg_temp;
--@include domains/shared/deductible_contract.sql
create table policy_admin.policies (
 policy_id uuid not null default uuidv7(),
 policy_no text not null check (policy_no=btrim(policy_no) and policy_no<>''),
 lock_version bigint not null default 1 check (lock_version>=1),
 primary key (policy_id),
 unique (policy_no)
);
create table policy_admin.policy_coverages (
 coverage_id uuid not null default uuidv7(),
 policy_id uuid not null,
 coverage_scope text not null,
 coverage_no text not null,
 component_kind text not null,
 product_ref text not null,
 primary key (coverage_id),
 unique (policy_id, coverage_no),
 foreign key (policy_id) references policies (policy_id) on delete restrict,
 check (btrim(coverage_scope) <> ''),
 check (coverage_scope in ('GROUP','NON_GROUP')),
 check (btrim(coverage_no) <> ''),
 check (btrim(component_kind) <> ''),
 check (btrim(product_ref) <> ''),
 check (component_kind in ('BASE','RIDER','ENDORSEMENT'))
);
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
  select * into prev from policy_admin.versions where policy_id=new.policy_id
    and effective_on<=new.effective_on order by effective_on desc,revision desc limit 1;
  if not found or prev.status not in ('ACTIVE','LAPSED') or
    new.revision<>(select max(revision)+1 from policy_admin.versions where policy_id=new.policy_id)
    or (not (new.status='ACTIVE' and prev.status='ACTIVE') and exists(
       select from policy_admin.versions where policy_id=new.policy_id and effective_on>new.effective_on))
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

-- Each term binds receipts from independent publishers. No incoming message
-- can make a policy effective on its own.
create function policy_admin.certify_v1() returns trigger language plpgsql security definer
 set search_path=pg_catalog set datestyle='ISO,YMD' as $$
declare k uuid:=new.application_id; doc jsonb:=policy_admin.fact('applications','submitted',k);
 q jsonb:=doc->'quote'; u jsonb; cash jsonb; change_doc jsonb; offer jsonb; part jsonb;
 choices jsonb; epochs jsonb; options jsonb; prev jsonb; selection jsonb; prog text;
begin
 if current_setting('transaction_isolation')<>'serializable' then raise exception 'Serializable policy required'; end if;
 if new.revision=1 then
  u:=policy_admin.fact('underwriting','ruling',k);
  cash:=policy_admin.fact('billing','premium',k);
  offer:=policy_admin.fact('catalog','offer',new.rule_id);
  choices:=doc->'choices';
  epochs:='{}';
  if doc->'options' is distinct from offer->'options' or doc->'programs' is distinct from offer->'programs'
   or not policy_admin.valid_selection(offer->'options',offer->'programs',choices,doc->'schedule')
  then raise exception 'Unsigned deductible schedule'; end if;
  -- Only publish alternatives that fit the frozen valuations and locations.
  select coalesce(jsonb_agg(o order by o::text collate "C"),'[]') into options
   from jsonb_array_elements(offer->'options') o where choices ? (o->>'program')
    and policy_admin.valid_selection(offer->'options',offer->'programs',
      choices||jsonb_build_object(o->>'program',o->>'option_code'),doc->'schedule');
  if (u->>'accepted')::boolean is not true or (cash->>'status') is distinct from 'SETTLED'
    or u->>'proposal_hash' is distinct from encode(sha256(convert_to(doc::text,'UTF8')),'hex')
    or (q->>'currency',q->>'premium') is distinct from (cash->>'currency',cash->>'amount')
    or (cash->>'paid_on')::date not between (u->>'decided_on')::date and (q->>'expires')::date
    or (new.effective_on,new.valid_until,new.currency,new.terms_hash,new.rule_id)
       is distinct from ((q->>'valid_from')::date,(q->>'valid_until')::date,q->>'currency',q->>'terms_hash',(q->>'rule_id')::uuid)
    or offer->>'terms_hash' is distinct from new.terms_hash
    or exists(select from policy_admin.gaps where origin='billing' and object_id=k)
    or exists(select from policy_admin.inbox_v1 where (origin='catalog' and object_id=new.rule_id
               or origin='billing' and object_id=k) and revision>1)
    or not exists(select from jsonb_array_elements(doc->'schedule') b where (b->>'coverage_id')::uuid=new.coverage_id and b->>'kind'='BASE')
  then raise exception 'Inconsistent issue evidence'; end if;
  for part in select distinct b-'starts'-'ends'-'conditions'-'subject_id' from jsonb_array_elements(doc->'schedule') b loop
   if not exists(select from policy_admin.policy_coverages c where
     (c.policy_id,c.coverage_id,c.component_kind,c.coverage_scope,c.coverage_no,c.product_ref)=
     (new.policy_id,(part->>'coverage_id')::uuid,part->>'kind',part->>'scope',part->>'code',q->>'product_ref'))
   then raise exception 'Missing schedule section'; end if;
  end loop;
 else
  change_doc:=policy_admin.fact('endorsements','approved',new.command_id);
  if ((change_doc->>'policy_id')::uuid,(change_doc->>'base_revision')::integer,(change_doc->>'effective_on')::date,
      change_doc->>'terms_hash',case change_doc->>'operation' when 'AMEND' then 'ACTIVE' when 'LAPSE' then 'LAPSED'
       when 'REINSTATE' then 'ACTIVE' when 'MATURE' then 'MATURED' when 'CANCEL' then 'CANCELLED' when 'SURRENDER' then 'SURRENDERED' end)
       is distinct from (new.policy_id,new.revision-1,new.effective_on,new.terms_hash,new.status)
  then raise exception 'Unapproved policy transition'; end if;
  select body into strict prev from policy_admin.outbox where topic='term' and object_id=new.policy_id
      and revision<new.revision and (body->>'effective_on')::date<=new.effective_on
      order by (body->>'effective_on')::date desc,revision desc limit 1;
  choices:=prev->'choices';
  epochs:=prev->'epochs';
  options:=prev->'options';
  selection:=nullif(change_doc->'selection','null');
  if selection is not null then
   prog:=selection->>'program';
   u:=policy_admin.fact('underwriting','amended',new.command_id);
   if u->'accepted' is distinct from 'true'::jsonb or u->'proposal' is distinct from selection
    or (selection->>'operation',selection->>'terms_hash',(selection->>'policy_id')::uuid,
        (selection->>'base_revision')::int,(selection->>'effective_on')::date,(selection->>'change_id')::uuid)
       is distinct from ('AMEND',new.terms_hash,new.policy_id,new.revision-1,new.effective_on,new.command_id)
    or change_doc->>'operation'<>'AMEND' or choices->prog is distinct from selection->'previous'
    or (options @> jsonb_build_array(selection->'option')) is not true
    or selection#>>'{option,program}' is distinct from prog
    or selection#>>'{option,option_code}' is distinct from selection->>'option_code'
   then raise exception 'Uncertified deductible change'; end if;
   choices:=choices||jsonb_build_object(prog,selection->>'option_code');
   epochs:=epochs||jsonb_build_object(prog,new.revision);
  end if;
 end if;
 insert into policy_admin.outbox(topic,object_id,revision,body) values('term',new.policy_id,new.revision,
   to_jsonb(new)||jsonb_build_object('schedule',doc->'schedule','product_ref',q->'product_ref',
    'choices',choices,'epochs',epochs,'options',options,'programs',doc->'programs'));
 return new;
end;
$$;
revoke all on function policy_admin.certify_v1() from public;
create trigger certify after insert on policy_admin.versions for each row execute function policy_admin.certify_v1();
--@include domains/shared/immutable.sql
--@links 'applications.submitted','underwriting.ruling','billing.premium','endorsements.approved','underwriting.amended','catalog.offer'
--@include domains/shared/events.sql
create view policy_admin.to_endorsements as select topic,object_id,revision,event_id,
                    body-'schedule'-'application_id' as body from policy_admin.outbox where topic in ('term');
create view policy_admin.to_claim as select topic,object_id,revision,event_id,
                    body-'options'-'programs' as body from policy_admin.outbox where topic in ('term');
create view policy_admin.to_reinsurance as select topic,object_id,revision,event_id,
                    jsonb_build_object('effective_on',body->'effective_on','valid_until',body->'valid_until','status',body->'status') as body from policy_admin.outbox where topic in ('term');
do $routes$ begin
if to_regrole('relay_applications_policy_admin') is not null then
             grant usage on schema policy_admin to relay_applications_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_applications_policy_admin; end if;
if to_regrole('relay_billing_policy_admin') is not null then
             grant usage on schema policy_admin to relay_billing_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_billing_policy_admin; end if;
if to_regrole('relay_catalog_policy_admin') is not null then
             grant usage on schema policy_admin to relay_catalog_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_catalog_policy_admin; end if;
if to_regrole('relay_endorsements_policy_admin') is not null then
             grant usage on schema policy_admin to relay_endorsements_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_endorsements_policy_admin; end if;
if to_regrole('relay_underwriting_policy_admin') is not null then
             grant usage on schema policy_admin to relay_underwriting_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_policy_admin; end if;
if to_regrole('relay_policy_admin_endorsements') is not null then
             grant usage on schema policy_admin to relay_policy_admin_endorsements;
             grant select on policy_admin.to_endorsements to relay_policy_admin_endorsements; end if;
if to_regrole('relay_policy_admin_claim') is not null then
             grant usage on schema policy_admin to relay_policy_admin_claim;
             grant select on policy_admin.to_claim to relay_policy_admin_claim; end if;
if to_regrole('relay_policy_admin_reinsurance') is not null then
             grant usage on schema policy_admin to relay_policy_admin_reinsurance;
             grant select on policy_admin.to_reinsurance to relay_policy_admin_reinsurance; end if;
end; $routes$;
-- Contract identities only. A policy number alone never proves eligibility.
create view policy_admin.outgoing as
 select coverage_id as object_id, 1::bigint as revision,
   jsonb_build_object('policy',policy_id,'number',policy_no,'scope',coverage_scope,
    'coverage',coverage_no,'component',component_kind,'product',product_ref) as payload
 from policy_admin.policy_coverages join policy_admin.policies using(policy_id)
 where exists (select from policy_admin.versions v
               where v.policy_id=policy_coverages.policy_id and v.revision=1 and exists(
                select from policy_admin.inbox_v1 m, jsonb_array_elements(m.body->'schedule') b
                where m.origin='applications' and m.object_id=v.application_id
                   and (b->>'coverage_id')::uuid=policy_coverages.coverage_id));
create view policy_admin.proposed_sections as
 select distinct m.object_id as application_id,(b->>'coverage_id')::uuid as coverage_id,
 b->>'scope' as scope,b->>'code' as code,b->>'kind' as kind,m.body#>>'{quote,product_ref}' as product_ref
 from policy_admin.inbox_v1 m,jsonb_array_elements(m.body->'schedule') b where m.origin='applications';
create view policy_admin.deductible_choices as
 select object_id as policy_id,revision,body->'choices' as choices,body->'epochs' as epochs
 from policy_admin.outbox where topic='term';
do $read$
begin
 if to_regrole('policy_admin_service') is not null then
   grant select on policy_admin.proposed_sections,policy_admin.deductible_choices to policy_admin_service;
 end if;
end;
$read$;
--@include domains/shared/feed.sql
--@include domains/shared/history.sql
commit;
