-- One delivery identity per trusted feed, independent of transport retries.
create table claim.inbox (
 source_code text not null,
 object_id uuid not null,
 revision bigint not null check (revision>0),
 payload jsonb not null check (jsonb_typeof(payload)='object'),
 receipt_id uuid not null unique default uuidv7(),
 received_at timestamptz not null default clock_timestamp(),
 primary key(source_code,object_id,revision)
);
create function claim.sealed() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 raise exception 'Immutable delivery';
end;
$$;
create trigger sealed before update or delete or truncate on claim.inbox
 for each statement execute function claim.sealed();

-- Fail closed on schema drift, unexpected PII, type coercion or a wrong connector.
create function claim.receive_v1(src text,k uuid,v bigint,p jsonb) returns uuid
language plpgsql security definer set search_path=pg_catalog set datestyle='ISO, YMD' as $$
declare ack uuid; prev uuid; subtype uuid; required text[]; field text;
begin
 if current_setting('transaction_isolation')<>'serializable'
 then raise exception 'Serializable delivery required'; end if;
 if src is null or session_user::text is distinct from 'claims_'||src||'_feed'
 then raise exception 'Wrong delivery identity'; end if;
 case src
  when 'documents' then required:=array['source','reference','version','type_scheme','type_version','type','sha256'];
  when 'policy_admin' then required:=array['policy','number','scope','coverage','component','product'];
  when 'directory' then required:=array['kind','name','effective_on','proof'];
  when 'clinical' then
   if to_regclass('medical.assessment_metrics') is null then raise exception 'No medical port'; end if;
   required:=array['instrument_scheme','instrument','version','metric'];
  when 'registry' then
   if to_regclass('property.catastrophes') is null then raise exception 'No catastrophe port'; end if;
   required:=array[]::text[];
  when 'catalog' then required:=null; -- separate, independently approved contract
  else raise exception 'Unsupported feed';
 end case;
 if required is not null then
  if (p-required) is distinct from '{}'::jsonb then raise exception 'Unexpected fields'; end if;
  foreach field in array required loop
   if jsonb_typeof(p->field) is distinct from 'string' then raise exception 'Invalid field %',field; end if;
  end loop;
 end if;
 insert into claim.inbox(source_code,object_id,revision,payload) values(src,k,v,p)
 on conflict(source_code,object_id,revision) do nothing returning receipt_id into ack;
 if not found then
  select receipt_id into ack from claim.inbox
   where (source_code,object_id,revision,payload)=(src,k,v,p);
  if not found then raise exception 'Conflicting delivery'; end if;
  return ack;
 end if;
 if v>1 then
  select receipt_id into prev from claim.inbox where (source_code,object_id,revision)=(src,k,v-1);
  if not found or src not in ('directory','catalog') then raise exception 'Unexpected revision'; end if;
 end if;
 case src
 when 'documents' then
  if p->>'sha256' !~ '^[0-9a-f]{64}$' then raise exception 'Invalid document digest'; end if;
  insert into evidence.evidence_sources values(p->>'source',p->>'source') on conflict do nothing;
  insert into evidence.evidence_types values(p->>'type_scheme',p->>'type_version',p->>'type',p->>'type') on conflict do nothing;
  insert into evidence.evidence_records(evidence_id,source_code,source_ref,version_ref,type_scheme,type_version,type_code,received_at)
   values(k,p->>'source',p->>'reference',p->>'version',p->>'type_scheme',p->>'type_version',p->>'type',clock_timestamp());
 when 'policy_admin' then
  insert into policy.policies(policy_id,policy_no) values((p->>'policy')::uuid,p->>'number')
   on conflict(policy_id) do nothing;
  if not exists(select from policy.policies where policy_id=(p->>'policy')::uuid and policy_no=p->>'number')
   then raise exception 'Inconsistent policy identity'; end if;
  insert into policy.policy_coverages values(k,(p->>'policy')::uuid,p->>'scope',p->>'coverage',
                                          p->>'component',p->>'product');
 when 'directory' then
  if p->>'effective_on' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Invalid date'; end if;
  insert into claim.fact_changes values(ack,'parties',prev,case when v=1 then 'ASSERT' else 'CORRECT' end,
        (p->>'effective_on')::date,clock_timestamp(),session_user,'directory v1');
  insert into claim.change_sources values(ack,(p->>'proof')::uuid);
  insert into claim.h_parties values(ack,k,p->>'kind',p->>'name');
  if v=1 and p->>'kind'='PERSON' then
   insert into claim.fact_changes(entity_name,operation,effective_on,recorded_at,actor_ref,change_note)
    values('persons','ASSERT',(p->>'effective_on')::date,clock_timestamp(),session_user,'directory v1')
    returning change_id into subtype;
   insert into claim.change_sources values(subtype,(p->>'proof')::uuid);
   insert into claim.h_persons values(subtype,k,null,null,null);
  elsif v=1 then
   insert into party.organizations values(k);
  end if;
  set constraints party.person80, claim.complete22 immediate;
  set constraints party.person80, claim.complete22 deferred;
 when 'clinical' then
  insert into medical.assessment_metrics values(p->>'instrument_scheme',p->>'instrument',p->>'version',p->>'metric');
 when 'registry' then
  insert into property.catastrophes values(k);
 when 'catalog' then
  perform claim.activate_v1(k,v,p);
 end case;
 return ack;
end;
$$;
revoke all on function claim.receive_v1(text,uuid,bigint,jsonb) from public;
do $access$
declare who text;
begin
 foreach who in array array['claims_documents_feed','claims_directory_feed','claims_policy_admin_feed',
                            'claims_clinical_feed','claims_registry_feed','claims_catalog_feed']
 loop
  if to_regrole(who) is not null then
   execute format('grant usage on schema claim to %I',who);
   execute format('grant execute on function claim.receive_v1(text,uuid,bigint,jsonb) to %I',who);
  end if;
 end loop;
end;
$access$;

-- Decision evidence for the sample single-coverage claim, independent of any
-- subsequent amendments or the naming scheme of a joint issuer.
create table claim.cover_adoptions (
 claim_id uuid not null references claim.policy_claims,
 coverage_id uuid not null references policy.policy_coverages,
 loss_on date not null check(isfinite(loss_on)),
 pool_id uuid not null, maximum numeric not null check(maximum>0 and maximum<'NaN'::numeric),
 subject_id uuid not null, facts jsonb not null check(jsonb_typeof(facts)='object'),
 contract_revision integer not null check(contract_revision>0),
 rule_version_id uuid not null references product.calculation_rule_versions,
 terms_hash text not null check(terms_hash ~ '^[0-9a-f]{64}$'),
 valid_from date not null,
 valid_until date not null,
 standing text not null check(standing in ('ACTIVE','LAPSED','CANCELLED','SURRENDERED')),
 recorded_at timestamptz not null default clock_timestamp(),
 primary key(claim_id,contract_revision),
 check(isfinite(valid_from) and isfinite(valid_until) and loss_on>=valid_from and loss_on<valid_until)
);
create trigger sealed before update or delete or truncate on claim.cover_adoptions
 for each statement execute function claim.sealed();
create view claim.loss_cover with (security_invoker=true) as
 select distinct on (claim_id) * from claim.cover_adoptions order by claim_id,contract_revision desc;

-- Pin the adoption, including its evidence, at calculation time. A later
-- intake cannot change a signed envelope or backfill an earlier cutoff.
create table claim.run_cover (
 run_id uuid primary key references adjudication.claim_calculations,
 claim_id uuid not null, contract_revision integer not null,
 previous_id uuid references adjudication.claim_decisions,
 foreign key(claim_id,contract_revision) references claim.cover_adoptions
);
create index run_by_case on claim.run_cover(claim_id,contract_revision);
create trigger sealed before update or delete or truncate on claim.run_cover
 for each statement execute function claim.sealed();
create view adjudication.current_awards with (security_invoker=true) as
 select d.*,r.review_unit_id,s.sealed_at
 from adjudication.claim_decisions d join adjudication.decision_seals s using(decision_id)
 join adjudication.claim_calculations r using(run_id)
 where not exists(select from adjudication.claim_decisions n join adjudication.decision_seals z using(decision_id)
    where n.prior_decision_id=d.decision_id);

create function claim.pin_cover() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_table_name='claim_calculations' then
  insert into claim.run_cover
   select new.run_id,u.claim_id,l.contract_revision,
       (select decision_id from adjudication.current_awards a where a.review_unit_id=u.review_unit_id
           and a.sealed_at<=new.knowledge_at)
   from claim.claim_review_units u join claim.cover_adoptions l using(claim_id)
   where u.review_unit_id=new.review_unit_id and l.recorded_at<=new.knowledge_at
   order by l.contract_revision desc limit 1;
 elsif pg_trigger_depth()<>2 then
  raise exception 'Direct cover pin forbidden';
 end if;
 return new;
end;
$$;
create trigger pin after insert on adjudication.claim_calculations for each row execute function claim.pin_cover();
create trigger pin before insert on claim.run_cover for each row execute function claim.pin_cover();

create view claim.pending_adoptions with (security_invoker=true) as
 select l.claim_id,l.contract_revision as adopted,m.revision as required,m.body->>'status' as status
 from claim.loss_cover l join claim.policy_claims p using(claim_id)
 cross join lateral claim.as_of('policy_admin','term',p.policy_id,l.loss_on,'infinity') m
 where m.revision>l.contract_revision;
-- Map the contract subject and the external person/property independently.
-- Only the selected exposure crosses into typed claims storage.
create function claim.bind_subject_v1(s uuid,c uuid,b jsonb) returns void
 language plpgsql set search_path=pg_catalog as $$
declare kind text:=case b->>'subject_kind' when 'PERSON' then 'PARTY' else b->>'subject_kind' end;
 ext uuid:=(b->>'external_ref')::uuid; change_key uuid;
begin
 insert into policy.insured_subjects values(s,kind) on conflict do nothing;
 if not exists(select from policy.insured_subjects where subject_id=s and subject_type=kind)
 then raise exception 'Conflicting subject kind'; end if;
 case kind
 when 'PARTY' then
  insert into policy.subject_parties values(s,ext) on conflict do nothing;
  if not exists(select from policy.subject_parties p join party.persons t using(party_id)
                where p.subject_id=s and p.party_id=ext)
  then raise exception 'Unverified person mapping'; end if;
 when 'PROPERTY' then
  if not exists(select from policy.risk_objects where object_id=ext) then
   insert into claim.fact_changes(entity_name,operation,effective_on,recorded_at,actor_ref,change_note)
    values('risk_objects','ASSERT',(b->>'starts')::date,clock_timestamp(),session_user,'policy_admin v1')
    returning change_id into change_key;
   insert into claim.h_risk_objects values(change_key,ext,'PROPERTY',ext::text);
  end if;
  insert into policy.subject_properties values(s,ext) on conflict do nothing;
  if not exists(select from policy.subject_properties where subject_id=s and object_id=ext)
  then raise exception 'Conflicting property mapping'; end if;
 when 'LIABILITY' then
  insert into policy.subject_liabilities values(s,ext,s::text) on conflict do nothing;
  if not exists(select from policy.subject_liabilities where subject_id=s and party_id=ext)
  then raise exception 'Conflicting liability mapping'; end if;
 when 'INTEREST' then
  insert into policy.subject_interests values(s,ext,s::text) on conflict do nothing;
  if not exists(select from policy.subject_interests where subject_id=s and party_id=ext)
  then raise exception 'Conflicting interest mapping'; end if;
 else raise exception 'Unknown insured subject';
 end case;
 insert into policy.coverage_subjects values(c,s) on conflict do nothing;
 set constraints claim.complete22,policy.ck_insured_subjects_kind,policy.ck_subject_parties_kind,
  policy.ck_subject_properties_kind,policy.ck_subject_liabilities_kind,policy.ck_subject_interests_kind immediate;
 set constraints claim.complete22,policy.ck_insured_subjects_kind,policy.ck_subject_parties_kind,
  policy.ck_subject_properties_kind,policy.ck_subject_liabilities_kind,policy.ck_subject_interests_kind deferred;
end;
$$;
revoke all on function claim.bind_subject_v1(uuid,uuid,jsonb) from public;

create function claim.register_v1(k uuid,contract uuid,coverage uuid,ccy text,loss date,
  revision integer,rule_id uuid,digest text,from_on date,until_on date,standing text,subject uuid,observed jsonb) returns uuid
language plpgsql security definer set search_path=pg_catalog as $$
declare term jsonb; part jsonb;
begin
 if session_user<>'claims_policy_admin_feed' or current_setting('transaction_isolation')<>'serializable'
 then raise exception 'Invalid intake channel'; end if;
 if observed is null or jsonb_typeof(observed)<>'object' then raise exception 'Missing observations'; end if;
 -- A negative status is evidence for reassessment of an existing exposure only.
 if (standing is distinct from 'ACTIVE' and not exists(
     select from claim.cover_adoptions where claim_id=k)) or (loss>=from_on and loss<until_on) is not true
 then raise exception 'No active cover on loss date'; end if;
 -- Acknowledge an exact replay even after supersession, without reverting the head.
 if exists(select from claim.cover_adoptions where claim_id=k and contract_revision=revision) then
  if not exists(select from claim.policy_claims a join claim.cover_adoptions b using(claim_id)
    where a.claim_id=k and (a.policy_id,a.currency_code,b.coverage_id,b.loss_on,b.contract_revision,
       b.rule_version_id,b.terms_hash,b.valid_from,b.valid_until,b.subject_id,b.facts,b.standing)=
       (contract,ccy,coverage,loss,revision,rule_id,digest,from_on,until_on,subject,observed,register_v1.standing))
  then raise exception 'Conflicting loss registration'; end if;
  return k;
 end if;
 term:=claim.fact('policy_admin','term',contract,revision);
 if ((term->>'effective_on')::date,(term->>'valid_until')::date,term->>'status',
      (term->>'rule_id')::uuid,term->>'currency',term->>'terms_hash')
   is distinct from (from_on,until_on,standing,rule_id,ccy,digest)
   or revision is distinct from
      (select m.revision from claim.as_of('policy_admin','term',contract,loss,'infinity') m)
   or exists(select from claim.gaps where origin='policy_admin' and topic='term' and object_id=contract)
 then raise exception 'Wrong contract at loss'; end if;
 select b into part from jsonb_array_elements(term->'schedule') b
   where (b->>'coverage_id')::uuid=coverage and (b->>'subject_id')::uuid=subject
    and (b->>'starts')::date<=loss and loss<(b->>'ends')::date;
 if not found or standing='ACTIVE' and exists(
    select from jsonb_array_elements(term->'schedule') b, jsonb_array_elements(b->'conditions') c
    where (b->>'subject_id')::uuid=subject and (b->>'starts')::date<=loss and loss<(b->>'ends')::date
     and (b->>'coverage_id')::uuid in (coverage,(part->>'parent_id')::uuid)
     and observed->(c->>'fact') is distinct from c->'expected')
 then raise exception 'Wrong subject, interval or clause'; end if;
 if not exists(select from policy.policy_coverages c join product.benefit_rules b using(product_ref)
   join product.rule_release_events e using(rule_version_id)
   where c.policy_id=contract and c.coverage_id=coverage and b.rule_version_id=rule_id and e.event_kind='PUBLISH')
 then raise exception 'Missing contract or product mapping'; end if;
 insert into claim.policy_claims(claim_id,policy_id,currency_code) values(k,contract,ccy) on conflict do nothing;
 if not found and not exists(select from claim.policy_claims a join claim.loss_cover b using(claim_id)
    where a.claim_id=k and (a.policy_id,a.currency_code,b.coverage_id,b.loss_on,b.subject_id)=
      (contract,ccy,coverage,loss,subject) and b.contract_revision<revision)
 then raise exception 'Conflicting loss registration'; end if;
 perform claim.bind_subject_v1(subject,coverage,part);
 insert into claim.cover_adoptions values(k,coverage,loss,(part->>'pool_id')::uuid,
     (part->>'maximum_minor')::numeric*power(0.1::numeric,(part->>'minor_digits')::integer),
     subject,observed,revision,rule_id,digest,from_on,until_on,standing);
 return k;
end;
$$;
revoke all on function claim.register_v1(uuid,uuid,uuid,text,date,integer,uuid,text,date,date,text,uuid,jsonb) from public;
do $intake$
begin
 if to_regrole('claims_policy_admin_feed') is not null then
  grant execute on function claim.register_v1(uuid,uuid,uuid,text,date,integer,uuid,text,date,date,text,uuid,jsonb)
    to claims_policy_admin_feed;
 end if;
end;
$intake$;

create view payment.request_contracts as
 select distinct r.instruction_id as request_id,c.policy_id,i.currency_code,i.requested_amount
 from payment.payment_requests r join payment.payment_instructions i using(instruction_id)
 join payment.instruction_lines l using(instruction_id)
 join entitlement.benefit_allocations a using(allocation_id)
 join entitlement.benefit_installments b using(installment_id)
 join entitlement.benefit_obligations o using(obligation_id)
 join claim.claim_review_units u using(review_unit_id)
 join claim.policy_claims c using(claim_id);


create function payment.recovery_basis_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 insert into claim.outbox(topic,object_id,revision,body)
 select 'request',new.instruction_id,1,jsonb_build_object('policy',min(policy_id::text),
         'submitted_on',(new.submitted_at at time zone 'UTC')::date,'currency',min(currency_code),'amount',min(requested_amount))
 from payment.request_contracts where request_id=new.instruction_id having count(*)=1;
 insert into claim.outbox(topic,object_id,revision,body)
 select 'principal',new.instruction_id,1,jsonb_build_object(
    'submitted_on',(new.submitted_at at time zone 'UTC')::date,'currency',i.currency_code,'amount',i.requested_amount,
    'units',(select jsonb_agg(to_jsonb(t) order by t.unit) from (
      select o.review_unit_id as unit,
        d.claim_decision_id as decision,c.currency_code as award_currency,
        sum(case when l.component_code='PRINCIPAL' then z.reserved_amount-z.interest_amount else 0 end) as award_principal,
        sum(case when l.component_code='PRINCIPAL' then l.line_amount else 0 end) as principal
      from payment.payment_request_sources l join payment.instruction_lines z using(instruction_id,allocation_id)
       join entitlement.benefit_allocations a using(allocation_id)
       join entitlement.benefit_installments b using(installment_id)
       join entitlement.benefit_obligations o using(obligation_id)
       join entitlement.awarded_benefits w using(benefit_id)
       join entitlement.allocation_decisions d using(allocation_decision_id)
       join claim.claim_review_units u using(review_unit_id)
       join claim.policy_claims c using(claim_id)
      where l.instruction_id=i.instruction_id group by o.review_unit_id,d.claim_decision_id,c.currency_code) t))
 from payment.payment_instructions i where i.instruction_id=new.instruction_id;
 return new;
end;
$$;
revoke all on function payment.recovery_basis_v1() from public;
create trigger send after insert on payment.payment_requests for each row execute function payment.recovery_basis_v1();

-- Contract pool limits are an additional ceiling across subjects and sections.
-- Count only the last sealed replacement in each chain. SERIALIZABLE detects
-- concurrent consumers even if neither sees the other at decision time.
create index by_pool on claim.cover_adoptions(pool_id,claim_id);
create view adjudication.pool_basis with (security_invoker=true) as
 select c.policy_id,l.pool_id,l.maximum,c.currency_code,l.claim_id,d.decision_id,d.prior_decision_id,
        l.contract_revision,l.loss_on,l.standing,h.previous_id,d.decision_code,d.cash_entitlement,u.coverage_id=l.coverage_id and u.subject_id=l.subject_id
        and r.rule_version_id=l.rule_version_id as matches
 from claim.policy_claims c join claim.claim_review_units u using(claim_id)
 join adjudication.claim_calculations r using(review_unit_id)
 join claim.run_cover h on h.run_id=r.run_id and h.claim_id=c.claim_id
 join claim.cover_adoptions l on l.claim_id=c.claim_id and l.contract_revision=h.contract_revision
 join adjudication.claim_decisions d on d.run_id=r.run_id;

create function adjudication.pool_used(k uuid,p uuid) returns numeric language sql stable set search_path=pg_catalog as $$
 select coalesce(sum(b.cash_entitlement),0) from adjudication.pool_basis b
 join adjudication.decision_seals s using(decision_id)
 where b.policy_id=k and b.pool_id=p and not exists(
   select from adjudication.claim_decisions newer join adjudication.decision_seals z using(decision_id)
   where newer.prior_decision_id=b.decision_id)
$$;
create function adjudication.guard_pool() returns trigger language plpgsql set search_path=pg_catalog as $$
declare b record; prior numeric:=0;
begin
 select * into b from adjudication.pool_basis where decision_id=new.decision_id;
 if not found then
  if exists(select from adjudication.claim_decisions d join adjudication.claim_calculations r using(run_id)
    join claim.claim_review_units u using(review_unit_id) join claim.cover_adoptions l using(claim_id)
    where d.decision_id=new.decision_id) then raise exception 'Unpinned contract'; end if;
  return new;
 end if;
 if b.contract_revision is distinct from
    (select revision from claim.as_of('policy_admin','term',b.policy_id,b.loss_on,'infinity'))
    or exists(select from claim.gaps where origin='policy_admin' and topic='term' and object_id=b.policy_id)
 then raise exception 'Missing or stale deductible coverage or contract'; end if;
 if current_setting('transaction_isolation')<>'serializable' or b.matches is not true
 then raise exception 'Mismatched contract subject, section or version'; end if;
 if b.prior_decision_id is distinct from b.previous_id then raise exception 'Stale decision predecessor'; end if;
 if b.standing<>'ACTIVE' and b.decision_code<>'DENIED'
 then raise exception 'Inactive cover permits only denial'; end if;
 if b.prior_decision_id is not null then
   select coalesce(x.cash_entitlement,0) into strict prior from adjudication.pool_basis x
   join adjudication.decision_seals using(decision_id)
   where decision_id=b.prior_decision_id and x.claim_id=b.claim_id and x.pool_id=b.pool_id
    and not exists(select from adjudication.claim_decisions y join adjudication.decision_seals z using(decision_id)
                    where y.prior_decision_id=x.decision_id);
 end if;
 if exists(select from adjudication.deductible_runs x join adjudication.claim_decisions d using(run_id)
    where d.decision_id=new.decision_id) then return new; end if;
 if adjudication.pool_used(b.policy_id,b.pool_id)+coalesce(b.cash_entitlement,0)-prior>b.maximum
 then raise exception 'Shared contract limit exceeded'; end if;
 return new;
end;
$$;
create trigger a_contract before insert on adjudication.decision_seals
 for each row execute function adjudication.guard_pool();
