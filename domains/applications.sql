begin;
create schema applications;
set local search_path=applications,pg_temp;
--@include domains/shared/deductible_contract.sql
create table applications.quotes (
 application_id uuid primary key,
 product_ref text not null check (btrim(product_ref)<>''),
 rule_id uuid not null,
 terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
 premium bigint not null check (premium>0),
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 valid_from date not null,
 valid_until date not null check (valid_until>valid_from),
 expires date not null check (expires<=valid_from)
);
create table applications.proposals (
 application_id uuid primary key references applications.quotes,
 applicant_ref uuid not null,
 consent_ref uuid not null,
 applied_on date not null
);

-- A proposed schedule is frozen on submission. The same relation supports
-- individuals, covered dependants, buildings and liability interests.
create table applications.subjects (
 application_id uuid references applications.quotes,
 subject_id uuid,
 kind text not null check(kind in ('PERSON','PROPERTY','LIABILITY','INTEREST')),
 external_ref uuid not null,
 primary key(application_id,subject_id), unique(application_id,kind,external_ref)
);
create table applications.pools (
 application_id uuid references applications.quotes,
 pool_id uuid,
 maximum_minor bigint not null check(maximum_minor>0),
 minor_digits smallint not null default 2 check(minor_digits between 0 and 4),
 primary key(application_id,pool_id)
);
create table applications.sections (
 application_id uuid references applications.quotes,
 coverage_id uuid,
 code text not null check(btrim(code)<>''),
 scope text not null check(scope in ('GROUP','NON_GROUP')),
 kind text not null check(kind in ('BASE','RIDER','ENDORSEMENT')),
 parent_id uuid,
 pool_id uuid not null,
 primary key(application_id,coverage_id), unique(application_id,code),
 foreign key(application_id,parent_id) references applications.sections,
 foreign key(application_id,pool_id) references applications.pools,
 check((kind='BASE')=(parent_id is null) and coverage_id<>parent_id is not false)
);
create table applications.bindings (
 application_id uuid, coverage_id uuid, subject_id uuid,
 starts date not null, ends date not null check(ends>starts),
 member_id uuid, units integer not null check(units>0),
 primary key(application_id,coverage_id,subject_id,starts),
 foreign key(application_id,coverage_id) references applications.sections,
 foreign key(application_id,subject_id) references applications.subjects
);
create table applications.conditions (
 application_id uuid, coverage_id uuid, subject_id uuid, starts date,
 clause_version uuid, fact text check(btrim(fact)<>''), expected boolean not null,
 primary key(application_id,coverage_id,subject_id,starts,clause_version,fact),
 foreign key(application_id,coverage_id,subject_id,starts) references applications.bindings
);
-- Sums are in quote-currency minor units and are stable for the insured subject.
create table applications.valuations (
 application_id uuid, subject_id uuid, location_id uuid,
 sum_insured_minor bigint check(sum_insured_minor>0),
 insured_value_minor bigint check(insured_value_minor>0),
 primary key(application_id,subject_id),
 foreign key(application_id,subject_id) references applications.subjects
);
create table applications.deductible_choices (
 application_id uuid references applications.quotes,
 program text, option_code text not null,
 primary key(application_id,program)
);
create function applications.draft_only() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if current_setting('transaction_isolation')<>'serializable'
   or exists(select from applications.proposals where application_id=new.application_id)
 then raise exception 'Closed or non-serializable application'; end if;
 if tg_table_name='bindings' then
  if not exists(select from applications.quotes q join applications.sections s using(application_id)
    join applications.subjects r using(application_id)
    where q.application_id=new.application_id and s.coverage_id=new.coverage_id and r.subject_id=new.subject_id
      and q.valid_from<=new.starts and new.ends<=q.valid_until
      and (s.scope='GROUP')=(new.member_id is not null)
      and (s.scope<>'GROUP' or r.kind='PERSON')
      and (s.parent_id is null or exists(select from applications.bindings b
         where b.application_id=s.application_id and b.coverage_id=s.parent_id
          and b.subject_id=new.subject_id and b.starts<=new.starts and new.ends<=b.ends
          and b.member_id is not distinct from new.member_id)))
    or exists(select from applications.bindings b where b.application_id=new.application_id
      and b.coverage_id=new.coverage_id and b.subject_id=new.subject_id
      and b.starts<new.ends and new.starts<b.ends)
  then raise exception 'Invalid scope, parent or overlapping interval'; end if;
 elsif tg_table_name='sections' then
  if new.parent_id is not null and not exists(select from applications.sections p
    where p.application_id=new.application_id and p.coverage_id=new.parent_id and p.kind='BASE' and p.scope=new.scope)
  then raise exception 'Rider needs matching base'; end if;
 end if;
 return new;
end;
$$;
do $draft$
declare n text;
begin
 foreach n in array array['subjects','sections','bindings','conditions','pools','valuations','deductible_choices'] loop
  execute format('create trigger freeze_draft before insert on applications.%I for each row execute function applications.draft_only()',n);
 end loop;
end;
$draft$;

create view applications.schedule as
 select b.application_id,b.coverage_id,b.subject_id,b.starts,b.ends,b.member_id,b.units,
        s.code,s.scope,s.kind,s.parent_id,s.pool_id,p.maximum_minor,p.minor_digits,t.kind as subject_kind,t.external_ref,
        v.location_id,v.sum_insured_minor,v.insured_value_minor,
        coalesce((select jsonb_agg(jsonb_build_object('clause',c.clause_version,'fact',c.fact,'expected',c.expected)
                   order by c.clause_version,c.fact collate "C")
          from applications.conditions c where (c.application_id,c.coverage_id,c.subject_id,c.starts)=
            (b.application_id,b.coverage_id,b.subject_id,b.starts)),'[]') as conditions
 from applications.bindings b join applications.sections s using(application_id,coverage_id)
 join applications.pools p using(application_id,pool_id) join applications.subjects t using(application_id,subject_id)
 left join applications.valuations v using(application_id,subject_id);

create function applications.submit_v1() returns trigger language plpgsql security definer
 set search_path=pg_catalog set datestyle='ISO,YMD' as $$
declare q applications.quotes; offer jsonb; schedule_doc jsonb; choices jsonb; qty bigint;
begin
 select * into strict q from applications.quotes where application_id=new.application_id;
 offer:=applications.fact('catalog','offer',q.rule_id);
 if current_setting('transaction_isolation')<>'serializable' or not isfinite(new.applied_on)
    or not isfinite(q.valid_until) or new.applied_on>q.expires or q.valid_from<(offer->>'from')::date
    or q.valid_from>=(offer->>'until')::date
    or (offer->>'state',offer->>'terms_hash',offer->>'product',offer->>'currency')
       is distinct from ('PUBLISH',q.terms_hash,q.product_ref,q.currency)
    or exists(select from applications.inbox_v1 where origin='catalog' and object_id=q.rule_id and revision>1)
 then raise exception 'Expired or incompatible offer'; end if;
 select jsonb_agg(to_jsonb(s) order by coverage_id,subject_id,starts),sum(units)
 into schedule_doc,qty from applications.schedule s where application_id=q.application_id;
 if qty is null or q.premium is distinct from qty*(offer->>'unit_price')::numeric
   or exists(select from applications.sections s where s.application_id=q.application_id and
     not exists(select from applications.bindings b where b.application_id=q.application_id and b.coverage_id=s.coverage_id))
 then raise exception 'Unbound section or incorrect premium'; end if;
 select coalesce(jsonb_object_agg(program,option_code),'{}') into choices
 from applications.deductible_choices where application_id=q.application_id;
 if not applications.valid_selection(offer->'options',offer->'programs',choices,schedule_doc)
 then raise exception 'Invalid or missing deductible selection'; end if;
 insert into applications.outbox(topic,object_id,revision,body) values('submitted',q.application_id,1,
  jsonb_build_object('quote',to_jsonb(q),'proposal',to_jsonb(new),'schedule',schedule_doc,
    'choices',choices,'options',offer->'options','programs',offer->'programs'));
 return new;
end;
$$;
revoke all on function applications.submit_v1() from public;
create trigger submit after insert on applications.proposals for each row execute function applications.submit_v1();
--@include domains/shared/immutable.sql
--@links 'catalog.offer'
--@include domains/shared/events.sql
create view applications.to_underwriting as select topic,object_id,revision,event_id,
                    body as body from applications.outbox where topic in ('submitted');
create view applications.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from applications.outbox where topic in ('submitted');
do $routes$ begin
if to_regrole('relay_catalog_applications') is not null then
             grant usage on schema applications to relay_catalog_applications;
             grant execute on function applications.deliver(text,text,uuid,integer,uuid,jsonb) to relay_catalog_applications; end if;
if to_regrole('relay_applications_underwriting') is not null then
             grant usage on schema applications to relay_applications_underwriting;
             grant select on applications.to_underwriting to relay_applications_underwriting; end if;
if to_regrole('relay_applications_policy_admin') is not null then
             grant usage on schema applications to relay_applications_policy_admin;
             grant select on applications.to_policy_admin to relay_applications_policy_admin; end if;
end; $routes$;
create view applications.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from applications.inbox_v1 where origin='catalog' and topic='offer';
         do $read$ begin if to_regrole('applications_service') is not null then
           grant select on applications.deductible_menu to applications_service;
         end if; end; $read$;
--@include domains/shared/history.sql
commit;
