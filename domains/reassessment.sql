-- Candidates include prior dependencies and the current and sealed contract
-- pools. A hub is only a reachability shortcut, never a payment priority.
create function adjudication.review_scope(roots uuid[])
 returns table(unit_id uuid,case_id uuid,head_id uuid,contract_revision integer,
               required_revision integer,standing text,needs_adoption boolean,needs_review boolean)
 language sql stable strict set search_path=pg_catalog as $$
 with recursive memberships as (
  select u.review_unit_id,'contract' as kind,p.policy_id,l.pool_id as bucket
  from claim.claim_review_units u join claim.policy_claims p using(claim_id)
   join claim.loss_cover l using(claim_id)
  union select h.review_unit_id,'contract',b.policy_id,b.pool_id
   from adjudication.current_awards h join adjudication.pool_basis b using(decision_id)
  union select h.review_unit_id,'deductible',a.policy_id,x.deductible_id
   from adjudication.current_awards h join adjudication.deductible_runs x using(run_id)
   join adjudication.deductible_accounts a using(deductible_id)
 ), hubs as (
  select review_unit_id,first_value(review_unit_id) over
    (partition by kind,policy_id,bucket order by review_unit_id) as hub from memberships
 ), edges as materialized (
  select src,dst from claim.v_unit_edges23
  union select review_unit_id,hub from hubs where hub<>review_unit_id
  union select hub,review_unit_id from hubs where hub<>review_unit_id
 ), impacted(id) as (
  select unnest(roots)
  union select e.dst from impacted i join edges e on e.src=i.id
 )
 select u.review_unit_id,u.claim_id,h.decision_id,l.contract_revision,
        coalesce(g.required,l.contract_revision),l.standing,g.required is not null,
        h.decision_id is not null and (g.required is not null or l.contract_revision is distinct from b.contract_revision)
 from impacted i join claim.claim_review_units u on u.review_unit_id=i.id
 left join adjudication.current_awards h using(review_unit_id)
 left join claim.run_cover b on b.run_id=h.run_id
 left join claim.loss_cover l on l.claim_id=u.claim_id
 left join claim.pending_adoptions g on g.claim_id=u.claim_id
 order by u.review_unit_id
$$;
