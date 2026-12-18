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
