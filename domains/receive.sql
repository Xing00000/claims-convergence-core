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
  when 'documents' then required:=array['source','reference','version','type','sha256'];
  when 'policy_admin' then required:=array['policy','number','scope','coverage','component','product'];
  when 'directory' then required:=array['kind','name','effective_on','proof'];
  when 'clinical' then required:=array['instrument','version','metric'];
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
  insert into evidence.evidence_types values(p->>'type',p->>'type') on conflict do nothing;
  insert into evidence.evidence_records(evidence_id,source_code,source_ref,version_ref,type_code,received_at)
   values(k,p->>'source',p->>'reference',p->>'version',p->>'type',clock_timestamp());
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
   insert into claim.fact_changes(entity_name,operation,effective_on,recorded_at,actor_ref,reason)
    values('persons','ASSERT',(p->>'effective_on')::date,clock_timestamp(),session_user,'directory v1')
    returning change_id into subtype;
   insert into claim.change_sources values(subtype,(p->>'proof')::uuid);
   insert into claim.h_persons values(subtype,k,null,null);
  elsif v=1 then
   insert into party.organizations values(k);
  end if;
  set constraints party.person80, claim.complete22 immediate;
  set constraints party.person80, claim.complete22 deferred;
 when 'clinical' then
  insert into medical.assessment_metrics values(p->>'instrument',p->>'version',p->>'metric');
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
create table claim.loss_cover (
 claim_id uuid primary key references claim.policy_claims,
 coverage_id uuid not null references policy.policy_coverages,
 loss_on date not null check(isfinite(loss_on)),
 contract_revision integer not null check(contract_revision>0),
 rule_version_id uuid not null references product.calculation_rule_versions,
 terms_hash text not null check(terms_hash ~ '^[0-9a-f]{64}$'),
 valid_from date not null,
 valid_until date not null,
 recorded_at timestamptz not null default clock_timestamp(),
 check(isfinite(valid_from) and isfinite(valid_until) and loss_on>=valid_from and loss_on<valid_until)
);
create trigger sealed before update or delete or truncate on claim.loss_cover
 for each statement execute function claim.sealed();
create function claim.register_v1(k uuid,contract uuid,coverage uuid,ccy text,loss date,
  revision integer,rule_id uuid,digest text,from_on date,until_on date,standing text) returns uuid
language plpgsql security definer set search_path=pg_catalog as $$
begin
 if session_user<>'claims_policy_admin_feed' or current_setting('transaction_isolation')<>'serializable'
 then raise exception 'Invalid intake channel'; end if;
 if standing is distinct from 'ACTIVE' or (loss>=from_on and loss<until_on) is not true
 then raise exception 'No active cover on loss date'; end if;
 if not exists(select from policy.policy_coverages c join product.benefit_rules b using(product_ref)
   join product.rule_release_events e using(rule_version_id)
   where c.policy_id=contract and c.coverage_id=coverage and b.rule_version_id=rule_id and e.event_kind='PUBLISH')
 then raise exception 'Missing contract or product mapping'; end if;
 insert into claim.policy_claims(claim_id,policy_id,currency_code) values(k,contract,ccy) on conflict do nothing;
 if not found then
  if not exists(select from claim.policy_claims a join claim.loss_cover b using(claim_id)
    where a.claim_id=k and (a.policy_id,a.currency_code,b.coverage_id,b.loss_on,b.contract_revision,
       b.rule_version_id,b.terms_hash,b.valid_from,b.valid_until)=
       (contract,ccy,coverage,loss,revision,rule_id,digest,from_on,until_on))
  then raise exception 'Conflicting loss registration'; end if;
 else
  insert into claim.loss_cover values(k,coverage,loss,revision,rule_id,digest,from_on,until_on);
 end if;
 return k;
end;
$$;
revoke all on function claim.register_v1(uuid,uuid,uuid,text,date,integer,uuid,text,date,date,text) from public;
do $intake$
begin
 if to_regrole('claims_policy_admin_feed') is not null then
  grant execute on function claim.register_v1(uuid,uuid,uuid,text,date,integer,uuid,text,date,date,text)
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
