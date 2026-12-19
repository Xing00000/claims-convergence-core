-- Only an authenticated, independently verified delivery can activate a rule.
-- The receiver never needs the model graph or a connection back to its author.
create function claim.guard_release_v1() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if not exists(select from claim.inbox i where source_code='catalog' and object_id=new.rule_version_id
   and payload->>'event'=new.event_kind and payload->>'publisher'=new.actor_ref
   and (payload->>'evidence')::uuid=new.evidence_id)
 then raise exception 'Release requires an imported event'; end if;
 return new;
end;
$$;
create trigger inbound_only before insert on product.rule_release_events
 for each row execute function claim.guard_release_v1();

create function claim.activate_v1(k uuid,v bigint,p jsonb) returns void language plpgsql
 set search_path=pg_catalog set timezone='UTC' set datestyle='ISO, YMD' as $$
declare pkg jsonb:=p->'package'; tab text; key_name text; dest regclass; row_doc jsonb;
        typed jsonb; present boolean; approval_key uuid; is_benefit boolean; benefit jsonb; code_key jsonb;
begin
 if v not in (1,2) or (p->>'rule')::uuid is distinct from k
    or (p->>'event') is distinct from (case v when 1 then 'PUBLISH' else 'WITHDRAW' end)
    or (p->>'event_id')::uuid is null
    or (p ? 'package') is distinct from (v=1)
 then raise exception 'Invalid release envelope'; end if;
 approval_key:=case v when 1 then k else (p->>'event_id')::uuid end;
 perform claim.require_approval84('RELEASE',approval_key,p);
 if v=1 then
  if exists(select from jsonb_array_elements_text(pkg#>'{catalog.calculation_rule_versions,0,required_capabilities}') f
            where (f=any(claim.capabilities_v1())) is not true)
    or exists(select from jsonb_array_elements(coalesce(nullif(pkg->'catalog.rule_fact_inputs','null'),'[]')) f
            where to_regclass(format('claim.%I','h_'||(f->>'entity_name'))) is null)
  then raise exception 'Rule requires unavailable capability'; end if;
  is_benefit:=pkg->>'catalog.benefit_rules' is not null;
  if jsonb_array_length(pkg->'catalog.calculation_rule_versions') is distinct from 1
    or exists(select from product.calculation_rule_versions where rule_version_id=k)
  then raise exception 'Expected a fresh rule'; end if;
  if is_benefit and (
    (pkg->>'rule')::uuid is distinct from k or pkg->'publisher' is distinct from p->'publisher'
    or pkg->'evidence' is distinct from p->'evidence'
    or (pkg->>'source_sha256' ~ '^[0-9a-f]{64}$') is not true
    or pkg->>'artifact_ref' is distinct from pkg#>>'{catalog.calculation_rule_versions,0,artifact_ref}'
    or coalesce(jsonb_array_length(pkg->'models'),0)=0
    or jsonb_array_length(pkg->'catalog.benefit_rules') is distinct from 1)
  then raise exception 'Invalid benefit manifest'; end if;
  -- A previously imported dictionary entry must not mask a mismatched release.
  if is_benefit then
   benefit:=pkg#>'{catalog.benefit_rules,0}';
   code_key:=jsonb_build_object('benefit_scheme',benefit->'benefit_scheme',
        'benefit_version',benefit->'benefit_version','benefit_code',benefit->'benefit_code');
   if jsonb_array_length(pkg->'benefit_types') is distinct from 1
     or (pkg#>'{benefit_types,0}' @> code_key) is not true
     or pkg->'clause_benefits' is distinct from jsonb_build_array(
          code_key || jsonb_build_object('clause_version_id',benefit->'clause_version_id'))
   then raise exception 'Inconsistent benefit identity'; end if;
  end if;
  -- The allowlist and destination relation names are local constants. Shared
  -- references may recur across releases only with identical typed contents.
  foreach tab in array array['benefit_types','clauses','clause_versions','clause_benefits',
      'calculation_rule_versions','benefit_rules','deductible_options','deductible_sections','award_requirements',
      'benefit_criteria','criterion_outcomes','rule_benefit_inputs','rule_modifiers','benefit_coordination_rules',
      'required_reviews','rule_fact_inputs','pc_rule_requirements','mortgage_rules']
  loop
   key_name:=case when tab in ('benefit_types','clauses','clause_versions','clause_benefits') then tab
                  when tab='criterion_outcomes' then 'outcomes' else 'catalog.'||tab end;
   if pkg->>key_name is null then continue; end if;
   dest:=to_regclass(case when tab='mortgage_rules' then 'liability.' else 'product.' end||tab);
   if dest is null then raise exception 'Unsupported release component %',tab; end if;
   for row_doc in select value from jsonb_array_elements(pkg->key_name) loop
    if key_name like 'catalog.%' and (row_doc->>'rule_version_id')::uuid is distinct from k
    then raise exception 'Mixed rule identities'; end if;
    execute format('select to_jsonb(jsonb_populate_record(null::%s,$1))',dest) into typed using row_doc;
    if typed is distinct from row_doc then raise exception 'Invalid release row %',tab; end if;
    if key_name not like 'catalog.%' then
     execute format('select exists(select from %s t where to_jsonb(t)=$1)',dest) into present using row_doc;
     if present then continue; end if;
    end if;
    execute format('insert into %s select * from jsonb_populate_record(null::%s,$1)',dest,dest) using row_doc;
   end loop;
  end loop;
  if is_benefit and (
   exists(select from product.rule_benefit_inputs i
     where i.rule_version_id=k and i.criterion_ref is not null and not exists(
       select from product.criterion_outcomes o where o.criterion_ref=i.criterion_ref))
   or nullif(pkg->'outcomes','null'::jsonb) is distinct from
     (select jsonb_agg(o order by o.criterion_ref collate "C",o.result_code collate "C")
      from product.benefit_criteria b join product.criterion_outcomes o using(criterion_ref)
      where b.rule_version_id=k))
  then raise exception 'Inconsistent criterion outcomes'; end if;
 end if;
 insert into product.rule_release_events values(k,p->>'event',clock_timestamp(),p->>'publisher',
                                                (p->>'evidence')::uuid);
end;
$$;
revoke all on function claim.activate_v1(uuid,bigint,jsonb) from public;
