-- The original BR-37 accounts remain the only money ledger. D1 adds the
-- approved formula, loss evidence and deterministic membership behind a line.
create trigger sealed before update or delete or truncate on product.deductible_sections
 for each statement execute function claim.sealed();
create trigger sealed before update or delete or truncate on product.deductible_options
 for each statement execute function claim.sealed();

-- Resolve from the locally acknowledged policy and the separately verified
-- product. An event uses the adopted incident, never a free-form claim number.
create function adjudication.anniversary(start_on date, day_on date) returns date
 language sql immutable strict set search_path=pg_catalog as $$
 select case when d>day_on then (start_on+make_interval(years=>n-1))::date else d end
 from (select extract(year from day_on)::int-extract(year from start_on)::int n) a,
 lateral (select (start_on+make_interval(years=>n))::date d) b
$$;

create view adjudication.deductible_inputs with (security_invoker=true) as
 select r.run_id,r.review_unit_id,r.rule_version_id,r.basis_on,r.knowledge_at,h.claim_id,h.contract_revision
 from adjudication.claim_calculations r join claim.run_cover h using(run_id)
 union all
 select null,u.review_unit_id,l.rule_version_id,l.loss_on,null,u.claim_id,l.contract_revision
 from claim.claim_review_units u join claim.loss_cover l using(claim_id);

create view adjudication.deductible_context with (security_invoker=true) as
 select r.run_id,c.policy_id,c.currency_code,u.review_unit_id,l.claim_id,l.coverage_id,l.subject_id,
    l.loss_on,l.contract_revision,l.terms_hash,l.standing,
    l.recorded_at as adopted_at,m.received_at as term_received_at,
    case o.priority when 'SECTION_FIRST' then s.section_rank else 0 end as first_rank,
    s.section_rank,u.occurrence_ref,u.benefit_ref,(initial.body->>'effective_on')::date inception,
    l.valid_until,o as option_row,
    coalesce((m.body->'epochs'->>o.program)::int,1) epoch,
    case o.rate_basis when 'SUM_INSURED' then (b->>'sum_insured_minor')::bigint
         when 'INSURED_VALUE' then (b->>'insured_value_minor')::bigint end base_minor,
    case o.scope_kind when 'POLICY' then c.policy_id when 'SECTION' then l.coverage_id
         when 'SUBJECT' then l.subject_id when 'LOCATION' then (b->>'location_id')::uuid end scope_id,
    case o.period_kind when 'CALENDAR_YEAR' then extract(year from l.loss_on)::int::text
      when 'TERM' then 'TERM' when 'UNIT' then u.review_unit_id::text
      when 'POLICY_YEAR' then (adjudication.anniversary((initial.body->>'effective_on')::date,l.loss_on)
                                   - date '2000-01-01')::text
      when 'EVENT' then case when r.run_id is null then (
        select min(incident_id::text) from claim.review_unit_incidents where review_unit_id=u.review_unit_id
         having count(*)=1) else (
       select min(v.incident_id::text) from adjudication.run_incidents i
         join claim.incident_revisions v using(revision_id)
         join claim.review_unit_incidents a on a.review_unit_id=r.review_unit_id and a.incident_id=v.incident_id
       where i.run_id=r.run_id and v.recorded_at<=r.knowledge_at
       having count(*)=1 and (select count(*) from adjudication.run_incidents where run_id=r.run_id)=1
        and (select count(*) from claim.review_unit_incidents where review_unit_id=r.review_unit_id)=1)
      end
    end period_key
 from adjudication.deductible_inputs r join claim.claim_review_units u using(review_unit_id,claim_id)
 join claim.policy_claims c using(claim_id) join claim.cover_adoptions l using(claim_id,contract_revision)
 join claim.inbox_v1 m on (m.origin,m.topic,m.object_id,m.revision)=('policy_admin','term',c.policy_id,l.contract_revision)
 join claim.inbox_v1 initial on (initial.origin,initial.topic,initial.object_id,initial.revision)=('policy_admin','term',c.policy_id,1)
 cross join lateral jsonb_array_elements(m.body->'schedule') b
 join product.deductible_sections s on s.section_code=b->>'code'
 join product.deductible_options o on (o.rule_version_id,o.program)=(s.rule_version_id,s.program)
 where s.rule_version_id=l.rule_version_id and o.option_code=m.body->'choices'->>s.program
   and (r.rule_version_id,u.coverage_id,u.subject_id,r.basis_on)=(l.rule_version_id,l.coverage_id,l.subject_id,l.loss_on)
   and (b->>'coverage_id')::uuid=l.coverage_id and (b->>'subject_id')::uuid=l.subject_id
   and (b->>'starts')::date<=l.loss_on and l.loss_on<(b->>'ends')::date
   and (b->>'minor_digits')::int=o.minor_digits;

create function adjudication.account_key(d adjudication.deductible_context) returns text
 language sql immutable strict set search_path=pg_catalog as $$
 select 'D1:'||encode(sha256(convert_to(jsonb_build_array(d.policy_id,(d.option_row).rule_version_id,
   (d.option_row).program,(d.option_row).option_code,d.epoch,d.scope_id,d.period_key)::text,'UTF8')),'hex')
$$;
-- Never round a ratio to floating point. Each money step is rounded once in
-- minor units. LOSS means the amount entering D at its contractual position.
set local search_path=pg_catalog,product,adjudication,pg_temp;
create function adjudication.deductible_total(o deductible_options, gross numeric, base numeric)
 returns table(withheld numeric, share_reduction numeric, limit_reduction numeric, payable numeric)
 language plpgsql immutable set search_path=pg_catalog,product,adjudication,pg_temp as $$
declare part numeric; candidate numeric;
begin
 if gross is null or gross<0 or gross>='NaN'::numeric or trunc(gross)<>gross
    or (o.rate_basis in ('SUM_INSURED','INSURED_VALUE') and (base>0) is not true)
 then raise exception 'Invalid deductible basis'; end if;
 payable:=gross;
 for i in 1..3 loop
  case substr(o.steps,i,1)
   when 'S' then
    share_reduction:=payable-round(payable*o.share_ppm*0.000001);
    payable:=payable-share_reduction;
   when 'L' then
    limit_reduction:=payable-least(payable,o.limit_minor);
    payable:=payable-limit_reduction;
   when 'D' then
    part:=round((case o.rate_basis when 'LOSS' then payable else base end)*o.rate_ppm*0.000001);
    candidate:=case o.method when 'NONE' then 0 when 'FIXED' then o.fixed_minor when 'RATE' then part
       when 'MAX' then greatest(o.fixed_minor,part) when 'MIN' then least(o.fixed_minor,part) end;
    withheld:=least(payable,o.ceiling_minor,greatest(candidate,o.floor_minor));
    payable:=payable-withheld;
  end case;
 end loop;
 return next;
end;
$$;

create table adjudication.deductible_runs (
 run_id uuid primary key references adjudication.claim_calculations,
 deductible_id uuid not null references adjudication.deductible_accounts,
 coverage_term_id uuid not null, evidence_id uuid not null,
 gross_minor bigint not null check(gross_minor>0),
 prior_minor numeric not null check(prior_minor>=0 and prior_minor<'NaN'::numeric and trunc(prior_minor)=prior_minor),
 position_no bigint not null check(position_no>0),
 foreign key(run_id,coverage_term_id) references adjudication.run_coverage_terms,
 foreign key(run_id,evidence_id) references adjudication.run_evidence,
 foreign key(deductible_id,coverage_term_id) references adjudication.deductible_terms
);
create index deductible_order on adjudication.deductible_runs(deductible_id,position_no);
create trigger sealed before update or delete or truncate on adjudication.deductible_runs
 for each statement execute function claim.sealed();

-- Legacy account memberships are inferred from the adopted terms. For D1
-- this would falsely join unrelated sites, accidents and policy years.
create or replace view claim.v_deductible_units23 with (security_invoker=true) as
 select r.review_unit_id,d.deductible_id from adjudication.claim_calculations r
 join adjudication.run_deductibles d using(run_id)
 union select r.review_unit_id,d.deductible_id from adjudication.claim_calculations r
 join adjudication.run_coverage_terms t using(run_id) join adjudication.deductible_terms d using(coverage_term_id)
 join adjudication.deductible_accounts a using(deductible_id) where a.basis_code<>'D1'
 union select r.review_unit_id,d.deductible_id from adjudication.claim_calculations r
 join adjudication.deductible_runs d using(run_id);

create view adjudication.deductible_results with (security_invoker=true) as
 select x.*,d.option_row,d.epoch,d.period_key,d.scope_id,d.base_minor,d.contract_revision,d.terms_hash,d.adopted_at,d.term_received_at,
   d.first_rank,d.loss_on,d.section_rank,d.subject_id,d.occurrence_ref,d.claim_id,d.benefit_ref,
   power(0.1::numeric,(d.option_row).minor_digits::int) unit,
   b.withheld-a.withheld as withheld,b.share_reduction-a.share_reduction as share_reduction,
   b.limit_reduction-a.limit_reduction as limit_reduction,b.payable-a.payable as payable
 from adjudication.deductible_runs x join adjudication.deductible_context d using(run_id)
 cross join lateral adjudication.deductible_total(d.option_row,x.prior_minor,d.base_minor) a
 cross join lateral adjudication.deductible_total(d.option_row,x.prior_minor+x.gross_minor,d.base_minor) b;

-- Contract components are deltas of cumulative calculations. This includes
-- the cents and share/limit reductions, so splitting a loss cannot create cash.
create view adjudication.deductible_lines with (security_invoker=true) as
 select r.run_id,l.n as line_no,l.code as component_code,l.v*r.unit as amount
 from adjudication.deductible_results r cross join lateral (values
 (1,'ASSESSED_LOSS',r.gross_minor),(2,'SHARED_DEDUCTIBLE',-r.withheld),
 (3,'SHARE_REDUCTION',-r.share_reduction),(4,'LIMIT_REDUCTION',-r.limit_reduction)) l(n,code,v)
 where l.v<>0;

create function adjudication.check_deductible_input() returns trigger language plpgsql set search_path=pg_catalog,product,adjudication,pg_temp as $$
declare d deductible_context;
begin
 select * into d from adjudication.deductible_context where run_id=new.run_id;
 if not found or d.standing<>'ACTIVE' or d.scope_id is null or d.period_key is null
   or current_setting('transaction_isolation')<>'serializable'
   or exists(select from adjudication.run_archives where run_id=new.run_id)
   or exists(select from adjudication.claim_decisions where run_id=new.run_id)
   or exists(select from adjudication.run_reviews where run_id=new.run_id)
   or not exists(select from adjudication.deductible_accounts a where a.deductible_id=new.deductible_id
     and (a.policy_id,a.scope_key,a.basis_code,a.currency_code,a.valid_from,a.valid_until)=
      (d.policy_id,adjudication.account_key(d),'D1',d.currency_code,d.inception,d.valid_until))
   or not exists(select from policy.coverage_terms t,adjudication.claim_calculations r,evidence.evidence_records e
     where r.run_id=new.run_id and t.coverage_term_id=new.coverage_term_id and t.coverage_id=d.coverage_id
       and (t.subject_id is null or t.subject_id=d.subject_id)
       and t.valid_from<=d.loss_on and (t.valid_until is null or d.loss_on<t.valid_until)
       and e.evidence_id=new.evidence_id and greatest(t.recorded_at,e.received_at)<=r.knowledge_at)
 then raise exception 'Invalid or frozen deductible input'; end if;
 return new;
end;
$$;
create trigger d1_input before insert on adjudication.deductible_runs
 for each row execute function adjudication.check_deductible_input();

-- Command writes normal BR-37 account/term/line records, never a balance.
create function adjudication.record_deductible(k uuid,term uuid,proof uuid,gross bigint,prior numeric,pos bigint)
 returns uuid language plpgsql set search_path=pg_catalog,product,adjudication,pg_temp as $$
declare d deductible_context; account uuid; o deductible_options; bound numeric;
begin
 select * into d from adjudication.deductible_context where run_id=k;
 if not found or d.standing<>'ACTIVE' or d.scope_id is null or d.period_key is null then raise exception 'Missing deductible context'; end if;
 o:=d.option_row;
 select deductible_id into account from adjudication.deductible_runs
 where run_id=k and (coverage_term_id,evidence_id,gross_minor,prior_minor,position_no)=(term,proof,gross,prior,pos);
 if found then return account; end if;
 -- For uncapped percentage cover the exact, variable ceiling is enforced
 -- on every prefix below. BR-37 still enforces the ledger type's maximum.
 bound:=least(999999999999999999.9999,
   (case when o.method='FIXED' then o.fixed_minor else o.ceiling_minor end)*power(0.1::numeric,o.minor_digits::int));
 insert into adjudication.deductible_accounts(policy_id,scope_key,basis_code,valid_from,valid_until,currency_code,ceiling)
 values(d.policy_id,adjudication.account_key(d),'D1',d.inception,d.valid_until,d.currency_code,bound)
 on conflict(policy_id,scope_key) do nothing;
 select deductible_id into strict account from adjudication.deductible_accounts
 where policy_id=d.policy_id and scope_key=adjudication.account_key(d) and ceiling=bound;
 insert into adjudication.deductible_terms values(account,term) on conflict do nothing;
 insert into adjudication.deductible_runs values(k,account,term,proof,gross,prior,pos);
 insert into adjudication.calculation_items select * from adjudication.deductible_lines where run_id=k;
 insert into adjudication.run_deductibles
 select k,2,account from adjudication.deductible_results where run_id=k and withheld>0;
 return account;
end;
$$;

alter table adjudication.rule_conclusions add column denial_reason text
 check(denial_reason is null or (outcome='DENIED' and btrim(denial_reason)<>''));

-- Include the actual adopted rule, evidence and ordering in independent RUN
-- approval. Include the pinned adoption for every registered policy claim.
alter function claim.envelope84(text,uuid,jsonb) rename to base_envelope84;
create function claim.envelope84(kind text,k uuid,header jsonb) returns jsonb language plpgsql
 set search_path=pg_catalog set datestyle='ISO,YMD' set timezone='UTC' as $$
declare packet jsonb:=claim.base_envelope84(kind,k,header); extra jsonb;
begin
 if kind='RUN' then
  select to_jsonb(l)||jsonb_build_object('previous_id',h.previous_id) into extra from claim.run_cover h join claim.cover_adoptions l using(claim_id,contract_revision)
    where h.run_id=k;
  if found then packet:=packet||jsonb_build_object('adoption',extra); end if;
  select to_jsonb(q) into extra from adjudication.rule_conclusions q where q.run_id=k and q.denial_reason is not null;
  if found then packet:=packet||jsonb_build_object('denial',extra); end if;
  select to_jsonb(x) into extra from adjudication.deductible_results x where x.run_id=k;
  if found then packet:=packet||jsonb_build_object('deductible',extra); end if;
 end if;
 return packet;
end;
$$;

create function adjudication.verify_deductible(k uuid, denied boolean) returns void
 language plpgsql set search_path=pg_catalog,product,adjudication,pg_temp as $$
declare x deductible_results; r claim_calculations;
begin
 select * into strict r from adjudication.claim_calculations where run_id=k;
 if not exists(select from product.deductible_options where rule_version_id=r.rule_version_id) then
  if exists(select from claim.claim_review_units u join claim.policy_claims c using(claim_id)
     join claim.inbox_v1 m on (m.origin,m.topic,m.object_id,m.revision)=('policy_admin','term',c.policy_id,1)
     where u.review_unit_id=r.review_unit_id and m.body->'choices'<>'{}'::jsonb)
  then raise exception 'Contract requires a deductible rule'; end if;
  if exists(select from adjudication.run_deductibles j join adjudication.deductible_accounts a using(deductible_id)
            where j.run_id=k and a.basis_code='D1')
  then raise exception 'Unrelated deductible account'; end if;
  return;
 end if;
 if current_setting('transaction_isolation')<>'serializable' then raise exception 'Serializable deductible required'; end if;
 if not exists(select from claim.claim_review_units u join claim.run_cover h using(claim_id) join claim.cover_adoptions l using(claim_id,contract_revision)
   join claim.policy_claims c using(claim_id) where u.review_unit_id=r.review_unit_id and h.run_id=k
    and (u.subject_id,u.coverage_id,l.rule_version_id,l.loss_on)=(l.subject_id,l.coverage_id,r.rule_version_id,r.basis_on)
    and l.contract_revision=(select m.revision from claim.as_of('policy_admin','term',c.policy_id,l.loss_on,'infinity') m)
    and not exists(select from claim.gaps where origin='policy_admin' and topic='term' and object_id=c.policy_id))
 then raise exception 'Missing or stale deductible coverage'; end if;
 if not denied and exists(select from claim.run_cover h join claim.cover_adoptions l using(claim_id,contract_revision)
   where h.run_id=k and l.standing<>'ACTIVE') then raise exception 'Inactive cover permits only denial'; end if;
 if denied then
  if exists(select from adjudication.deductible_runs where run_id=k)
    or exists(select from adjudication.run_deductibles where run_id=k)
    or exists(select from adjudication.calculation_items where run_id=k and component_code='SHARED_DEDUCTIBLE')
  then raise exception 'Denial cannot consume deductible'; end if;
  return;
 end if;
 select * into x from adjudication.deductible_results where run_id=k;
 if not found or x.period_key is null or x.scope_id is null
   or r.suggested_amount is distinct from x.payable*x.unit
   or exists(select from adjudication.calculation_adjustments where run_id=k)
   or (select count(*) from adjudication.run_deductibles where run_id=k)<>(x.withheld>0)::int
   or exists(select from adjudication.run_deductibles where run_id=k
             and (line_no,deductible_id)<>(2,x.deductible_id))
   or exists(select from (select * from adjudication.deductible_lines where run_id=k) expected
     full join (select * from adjudication.calculation_items where run_id=k) actual
      using(run_id,line_no,component_code,amount)
     where expected.run_id is null or actual.run_id is null)
 then raise exception 'Missing or incorrect deductible calculation'; end if;
end;
$$;

create function adjudication.guard_deductible_run() returns trigger language plpgsql set search_path=pg_catalog,product,adjudication,pg_temp as $$
declare d claim_decisions; a uuid; prior_account uuid; latest timestamptz;
begin
 if tg_table_name='run_archives' then
  -- An empty zero run may still be denied. Sealing ANY non-denial requires D1.
  if exists(select from adjudication.deductible_runs where run_id=new.run_id)
    or exists(select from adjudication.claim_calculations where run_id=new.run_id and suggested_amount>0)
  then perform adjudication.verify_deductible(new.run_id,false); end if;
  return new;
 end if;
 select * into strict d from adjudication.claim_decisions where decision_id=new.decision_id;
 if d.decision_code='DENIED' and exists(select from adjudication.claim_calculations r
      join product.deductible_options o using(rule_version_id) where r.run_id=d.run_id)
    and not exists(select from adjudication.rule_conclusions q join claim.run_cover h using(run_id)
      join claim.cover_adoptions l using(claim_id,contract_revision)
      where q.run_id=d.run_id and q.outcome='DENIED' and q.denial_reason=d.reason
      and (l.standing='ACTIVE' or q.denial_reason=l.standing))
 then raise exception 'Unsigned denial reason'; end if;
 perform adjudication.verify_deductible(d.run_id,d.decision_code='DENIED');
 select x.deductible_id into a from adjudication.deductible_runs x where x.run_id=d.run_id;
 select x.deductible_id into prior_account from adjudication.claim_decisions p
    join adjudication.deductible_runs x using(run_id) where p.decision_id=d.prior_decision_id;
 if a is not null then
  if 'loss'=any(claim.capabilities_v1()) then
   -- When an insured property is being adjusted, reconcile the decision's
   -- itemized loss and proof against the independently archived gross.
   if exists(select from adjudication.deductible_results x
      join adjudication.claim_calculations r using(run_id)
      join claim.claim_review_units u using(review_unit_id)
      join policy.subject_properties sp on sp.subject_id=u.subject_id
      where x.run_id=d.run_id and (
        x.gross_minor*x.unit is distinct from
          (select sum(assessed_amount) from property.decision_losses where decision_id=d.decision_id)
        or exists(select from property.decision_losses z join property.losses l using(loss_id)
          join claim.incident_parties ip using(incident_party_id)
          where z.decision_id=d.decision_id and
           (l.object_id is distinct from sp.object_id or not exists(
             select from adjudication.run_incidents i join claim.incident_revisions v using(revision_id)
             where i.run_id=d.run_id and v.incident_id=ip.incident_id)
            or not exists(select from property.loss_assessment_evidence e
              where (e.decision_id,e.loss_id,e.evidence_id)=(z.decision_id,z.loss_id,x.evidence_id))))))
   then raise exception 'Deductible gross differs from property evidence'; end if;
  end if;
  if not exists(select from adjudication.run_archives h join adjudication.deductible_results x using(run_id)
    where h.run_id=d.run_id and d.cash_entitlement=x.payable*x.unit)
  then raise exception 'Deductible award differs from archive'; end if;
 end if;
 if a is null and prior_account is null then return new; end if;
 select max(s.sealed_at) into latest
 from adjudication.deductible_runs x join adjudication.claim_decisions p using(run_id)
 join adjudication.decision_seals s using(decision_id) where x.deductible_id in (a,prior_account);
 if not isfinite(new.sealed_at) or new.sealed_at<latest or new.sealed_at>clock_timestamp()
 then raise exception 'Invalid deductible posting order'; end if;
 return new;
end;
$$;
create trigger deductible_archive before insert on adjudication.run_archives
 for each row execute function adjudication.guard_deductible_run();
create trigger a_deductible before insert on adjudication.decision_seals
 for each row execute function adjudication.guard_deductible_run();

create view adjudication.active_deductibles with (security_invoker=true) as
 select x.*,p.decision_id from adjudication.deductible_runs x
 join adjudication.current_awards p using(run_id);

-- A denied head has no active consumption. Preserve its identity and locate
-- the last verified loss in the same decision chain for possible reinstatement.
create view adjudication.pending_reassessments with (security_invoker=true) as
 select p.policy_id,h.claim_id,r.review_unit_id,r.decision_id,x.gross_minor,x.deductible_id,
        h.contract_revision as sealed_revision,l.contract_revision as adopted_revision,
        coalesce(g.required,l.contract_revision) as required_revision,l.standing,r.decision_code
 from adjudication.current_awards r join claim.run_cover h using(run_id)
 join claim.policy_claims p using(claim_id) join claim.loss_cover l using(claim_id)
 left join claim.pending_adoptions g using(claim_id)
 left join lateral (
   with recursive chain(run_id,prev,depth) as (
     select r.run_id,r.prior_decision_id,0
     union all select d.run_id,d.prior_decision_id,c.depth+1 from chain c
       join adjudication.claim_decisions d on d.decision_id=c.prev)
   select z.gross_minor,case when depth=0 then z.deductible_id end as deductible_id
    from chain join adjudication.deductible_runs z using(run_id) order by depth limit 1
 ) x on true
 where h.contract_revision<>l.contract_revision or g.required is not null;

-- One ordering relation for planning and the commit-time proof. Business
-- identifiers break ties, never calculation UUIDs or local receipt order.
create function adjudication.priority_key(d adjudication.deductible_context) returns text[]
 language sql immutable strict set search_path=pg_catalog as $$
 select array[lpad(d.first_rank::text,10,'0'),lpad((d.loss_on-date '4713-01-01 BC')::text,10,'0'),
   lpad(d.section_rank::text,10,'0'),d.subject_id::text,d.occurrence_ref,d.claim_id::text,d.benefit_ref]
$$;
create view adjudication.ordered_deductibles with (security_invoker=true) as
 select x.*,d.review_unit_id,adjudication.account_key(d) as account_key,
   adjudication.priority_key(d) collate "C" as priority_key
 from adjudication.active_deductibles x join adjudication.deductible_context d using(run_id);

create function adjudication.check_deductible_prefix() returns trigger language plpgsql set search_path=pg_catalog as $$
declare a uuid;
begin
 for a in select distinct x.deductible_id from adjudication.claim_decisions d
  join adjudication.claim_decisions p on p.decision_id in (d.decision_id,d.prior_decision_id)
  join adjudication.deductible_runs x on x.run_id=p.run_id where d.decision_id=new.decision_id
 loop
  if exists(select from (
     select prior_minor,position_no,row_number() over w expected_pos,
      sum(gross_minor) over (w rows between unbounded preceding and 1 preceding) expected
     from adjudication.ordered_deductibles where deductible_id=a window w as (order by priority_key)
   ) totals where prior_minor<>coalesce(expected,0) or position_no<>expected_pos)
    or exists(select from adjudication.pending_reassessments where deductible_id=a)
  then raise exception 'Stale deductible prefix, replay affected decisions'; end if;
 end loop;
 return null;
end;
$$;
create constraint trigger a_deductible_prefix after insert on adjudication.decision_seals
 deferrable initially deferred for each row execute function adjudication.check_deductible_prefix();

set local search_path=public,pg_temp;

-- Reconcile after the entire replacement set, including moves between scopes.
create function adjudication.check_replay_pool() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if exists(select from adjudication.pool_basis b join adjudication.claim_decisions d using(decision_id)
    join adjudication.deductible_runs x using(run_id)
    where b.decision_id=new.decision_id and adjudication.pool_used(b.policy_id,b.pool_id)>b.maximum)
 then raise exception 'Shared contract limit exceeded'; end if;
 return null;
end;
$$;
create constraint trigger replay_pool after insert on adjudication.decision_seals
 deferrable initially deferred for each row execute function adjudication.check_replay_pool();

-- A replacement retires the entire previous award. Emit the net obligation
-- change, even for a zero award. No bank transfer is implied by a seal.
create function adjudication.publish_adjustment() returns trigger language plpgsql
 security definer set search_path=pg_catalog set datestyle='ISO,YMD' set timezone='UTC' as $$
declare v record; prior jsonb; n integer:=1; old_amount numeric:=0;
begin
 select c.review_unit_id,c.basis_on,l.contract_revision,p.currency_code,d.prior_decision_id,d.decision_code,
    coalesce(d.cash_entitlement,0) as amount into v
 from adjudication.claim_decisions d join adjudication.claim_calculations c using(run_id)
 join claim.run_cover l using(run_id) join claim.policy_claims p using(claim_id)
 where d.decision_id=new.decision_id;
 if not found then return new; end if;
 select revision+1,body into n,prior from claim.outbox
  where topic='adjustment' and object_id=v.review_unit_id order by revision desc limit 1;
 if (prior->>'decision')::uuid is distinct from v.prior_decision_id
 then raise exception 'Broken adjustment chain'; end if;
 old_amount:=coalesce((prior->>'amount')::numeric,0);
 insert into claim.outbox(topic,object_id,revision,body)
 values('adjustment',v.review_unit_id,coalesce(n,1),jsonb_build_object(
   'decision',new.decision_id,'outcome',v.decision_code,'previous',v.prior_decision_id,'loss_on',v.basis_on,
   'contract_revision',v.contract_revision,'currency',v.currency_code,
   'reversal',-old_amount,'amount',v.amount,'delta',v.amount-old_amount,'sealed_at',new.sealed_at));
 return new;
end;
$$;
revoke all on function adjudication.publish_adjustment() from public;
create trigger send_adjustment after insert on adjudication.decision_seals
 for each row execute function adjudication.publish_adjustment();

-- Point-in-time audit of the three different heads: acknowledged, adopted,
-- and actually adjudicated. Never join an old cutoff to today's latest run.
create function claim.case_at(k uuid,day_on date,known_by timestamptz)
 returns table(known_revision integer,adopted_revision integer,review_unit_id uuid,
               sealed_revision integer,decision_id uuid,awarded numeric)
 language sql stable strict set search_path=pg_catalog as $$
 with adoption as (
  select c.policy_id,l.claim_id,l.contract_revision from claim.cover_adoptions l
    join claim.policy_claims c using(claim_id) where l.claim_id=k and l.loss_on=day_on
    and l.recorded_at<=known_by order by l.contract_revision desc limit 1
 ), awards as (
  select distinct on (e.object_id) e.object_id,e.body
  from claim.run_cover h join adjudication.claim_calculations r using(run_id)
  join claim.outbox e on e.object_id=r.review_unit_id and e.topic='adjustment'
  where h.claim_id=k and e.recorded_at<=known_by and (e.body->>'loss_on')::date=day_on
  order by e.object_id,e.revision desc
 )
 select m.revision,a.contract_revision,w.object_id,(w.body->>'contract_revision')::int,
    (w.body->>'decision')::uuid,(w.body->>'amount')::numeric
 from adoption a cross join lateral claim.as_of('policy_admin','term',a.policy_id,day_on,known_by) m
 left join awards w on true
$$;
