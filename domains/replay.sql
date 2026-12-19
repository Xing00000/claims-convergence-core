create view claim.v_rule_subjects with (security_invoker=true) as
select review_unit_id, subject_id as subject_key from claim.claim_review_units;
create table product.rule_release_events (
  rule_version_id uuid not null,
  event_kind text not null check (btrim(event_kind) <> ''),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  actor_ref text not null check (btrim(actor_ref) <> ''),
  evidence_id uuid not null,
  primary key (rule_version_id, event_kind),
  unique (rule_version_id, recorded_at),
  foreign key (rule_version_id) references product.calculation_rule_versions (rule_version_id) on delete restrict,
  foreign key (evidence_id) references evidence.evidence_records (evidence_id) on delete restrict,
  check (event_kind in ('PUBLISH','WITHDRAW'))
);

create table product.rule_benefit_inputs (
  rule_version_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  source_kind text not null check (btrim(source_kind) <> ''),
  criterion_ref text,
  allow_empty boolean not null,
  primary key (rule_version_id, input_code),
  foreign key (rule_version_id) references product.benefit_rules (rule_version_id) on delete restrict,
  check (source_kind in ('DECISION','COVERED','RECEIPT','ADVANCE','OTHER','AMOUNT','FACT','HOLD','POSTING')),
  foreign key (rule_version_id,criterion_ref) references product.benefit_criteria (rule_version_id,criterion_ref) on delete restrict
);

create table policy.benefit_input_bindings (
  coverage_id uuid not null,
  benefit_ref text not null check (btrim(benefit_ref) <> ''),
  rule_version_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  source_coverage_id uuid not null,
  source_benefit_ref text not null check (btrim(source_benefit_ref) <> ''),
  primary key (coverage_id, benefit_ref, rule_version_id, input_code, source_coverage_id, source_benefit_ref),
  foreign key (coverage_id, benefit_ref) references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
  foreign key (rule_version_id, input_code) references product.rule_benefit_inputs (rule_version_id, input_code) on delete restrict,
  foreign key (source_coverage_id, source_benefit_ref) references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
  check ((coverage_id, benefit_ref) <> (source_coverage_id, source_benefit_ref))
);

create index ix_benefit_input_bindings on policy.benefit_input_bindings (source_coverage_id, source_benefit_ref);

create table adjudication.decision_covered_items (
  decision_id uuid not null,
  covered_no integer not null check (covered_no > 0),
  clause_version_id uuid not null,
  provision_ref text not null check (btrim(provision_ref) <> ''),
  change_id uuid not null,
  primary key (decision_id, covered_no),
  unique (decision_id, clause_version_id, provision_ref, change_id),
  foreign key (decision_id) references adjudication.claim_decisions (decision_id) on delete restrict,
  foreign key (clause_version_id) references product.clause_versions (clause_version_id) on delete restrict,
  foreign key (change_id) references claim.fact_changes (change_id) on delete restrict
);

create index ix_decision_covered_items on adjudication.decision_covered_items (change_id, decision_id);

create table adjudication.other_coverage_versions (
  other_id uuid not null,
  series_ref text not null check (btrim(series_ref) <> ''),
  version_no integer not null check (version_no > 0),
  benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
  benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
  benefit_code text not null check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  is_void boolean not null,
  primary key (other_id),
  unique (series_ref, version_no),
  foreign key (other_id) references adjudication.other_insurance_coverages (other_id) on delete restrict,
  foreign key (benefit_scheme, benefit_version, benefit_code) references product.benefit_types (benefit_scheme, benefit_version, benefit_code) on delete restrict
);

create table payment.receipt_versions (
  receipt_version_id uuid not null default uuidv7(),
  transfer_ref text not null check (btrim(transfer_ref) <> ''),
  receipt_kind text not null check (btrim(receipt_kind) <> ''),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  incident_id uuid not null,
  payer_id uuid not null,
  recipient_id uuid not null,
  received_at timestamptz not null check (isfinite(received_at)),
  amount numeric(22,4) not null,
  currency_code text not null check (btrim(currency_code) <> ''),
  is_void boolean not null,
  primary key (receipt_version_id),
  unique (transfer_ref, recorded_at),
  foreign key (incident_id) references claim.incidents (incident_id) on delete restrict,
  foreign key (payer_id) references party.parties (party_id) on delete restrict,
  foreign key (recipient_id) references party.parties (party_id) on delete restrict,
  check (received_at <= recorded_at),
  check (amount > 0 and amount < 'Infinity'::numeric)
);

create index ix_receipt_versions on payment.receipt_versions (incident_id, recipient_id, recorded_at);

create table payment.receipt_payout_lines (
  receipt_version_id uuid not null,
  payment_ref text not null check (btrim(payment_ref) <> ''),
  allocation_id uuid not null,
  primary key (receipt_version_id),
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  foreign key (payment_ref, allocation_id) references payment.payout_lines (payment_ref, allocation_id) on delete restrict
);

create index ix_receipt_payout_lines on payment.receipt_payout_lines (payment_ref, allocation_id);

create table payment.receipt_evidence (
  receipt_version_id uuid not null,
  evidence_id uuid not null,
  primary key (receipt_version_id, evidence_id),
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  foreign key (evidence_id) references evidence.evidence_records (evidence_id) on delete restrict
);

create table adjudication.run_check_scopes (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  evidence_id uuid not null,
  party_id uuid,
  benefit_scheme text check (benefit_scheme ~ '^[^[:space:]]+$'),
  benefit_version text check (benefit_version ~ '^[^[:space:]]+$'),
  benefit_code text check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  event_group_id uuid,
  coverage_term_id uuid,
  amount_type text check (btrim(amount_type) <> ''),
  account_ref text check (btrim(account_ref) <> ''),
  from_at timestamptz check (isfinite(from_at)),
  until_at timestamptz check (isfinite(until_at)),
  primary key (run_id, input_code, scope_no),
  foreign key (run_id) references adjudication.claim_calculations (run_id) on delete restrict,
  foreign key (run_id, evidence_id) references adjudication.run_evidence (run_id, evidence_id) on delete restrict,
  foreign key (party_id) references party.parties (party_id) on delete restrict,
  foreign key (benefit_scheme, benefit_version, benefit_code) references product.benefit_types (benefit_scheme, benefit_version, benefit_code) match full on delete restrict,
  foreign key (run_id, event_group_id) references adjudication.run_event_groups (run_id, event_group_id) on delete restrict,
  foreign key (coverage_term_id, amount_type) references policy.coverage_amounts (coverage_term_id, amount_type) on delete restrict,
  foreign key (account_ref) references adjudication.limit_accounts (account_ref) on delete restrict,
  check ((coverage_term_id is null) = (amount_type is null)),
  check (from_at is null or until_at is null or from_at < until_at)
);

create index ix_run_check_scopes1 on adjudication.run_check_scopes (party_id, benefit_scheme, benefit_version, benefit_code);

create index ix_run_check_scopes2 on adjudication.run_check_scopes (coverage_term_id, amount_type);

create index ix_run_check_scopes3 on adjudication.run_check_scopes (account_ref);

create domain adjudication.exclusion_code as text check (value in
    ('OUT_OF_SCOPE','OUT_OF_PERIOD','SUPERSEDED','DUPLICATE','REVOKED','NOT_APPLICABLE','INSUFFICIENT_EVIDENCE'));

create table adjudication.run_benefit_sources (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  source_decision_id uuid not null,
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, source_decision_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (source_decision_id) references adjudication.decision_seals (decision_id) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_benefit_sources_use on adjudication.run_benefit_sources (run_id, input_code, source_decision_id) where item_no is not null;

create index ix_run_benefit_sources_origin on adjudication.run_benefit_sources (source_decision_id, run_id);

create table adjudication.run_covered_items (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  source_decision_id uuid not null,
  covered_no integer not null check (covered_no > 0),
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, source_decision_id, covered_no),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (source_decision_id) references adjudication.decision_seals (decision_id) on delete restrict,
  foreign key (source_decision_id, covered_no) references adjudication.decision_covered_items (decision_id, covered_no) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_covered_items_use on adjudication.run_covered_items (run_id, input_code, source_decision_id, covered_no) where item_no is not null;

create index ix_run_covered_items_origin on adjudication.run_covered_items (source_decision_id, covered_no, run_id);

create table adjudication.run_received_amounts (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  receipt_version_id uuid not null,
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, receipt_version_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_received_amounts_use on adjudication.run_received_amounts (run_id, input_code, receipt_version_id) where item_no is not null;

create index ix_run_received_amounts_origin on adjudication.run_received_amounts (receipt_version_id, run_id);

create table adjudication.run_other_coverages (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  other_id uuid not null,
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, other_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (other_id) references adjudication.other_coverage_versions (other_id) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_other_coverages_use on adjudication.run_other_coverages (run_id, input_code, other_id) where item_no is not null;

create index ix_run_other_coverages_origin on adjudication.run_other_coverages (other_id, run_id);

create table adjudication.run_amount_movements (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  movement_id uuid not null,
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, movement_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (movement_id) references adjudication.coverage_amount_movements (movement_id) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_amount_movements_use on adjudication.run_amount_movements (run_id, input_code, movement_id) where item_no is not null;

create index ix_run_amount_movements_origin on adjudication.run_amount_movements (movement_id, run_id);

create table adjudication.run_scope_facts (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  change_id uuid not null,
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, change_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (change_id) references claim.fact_changes (change_id) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_scope_facts_use on adjudication.run_scope_facts (run_id, input_code, change_id) where item_no is not null;

create index ix_run_scope_facts_origin on adjudication.run_scope_facts (change_id, run_id);

create table adjudication.run_hold_inputs (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  hold_id uuid not null,
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, hold_id, recorded_at),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (hold_id, recorded_at) references adjudication.limit_hold_events (hold_id, recorded_at) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_hold_inputs_use on adjudication.run_hold_inputs (run_id, input_code, hold_id, recorded_at) where item_no is not null;

create index ix_run_hold_inputs_origin on adjudication.run_hold_inputs (hold_id, recorded_at, run_id);

create table adjudication.run_posting_inputs (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  decision_id uuid not null,
  account_ref text not null check (btrim(account_ref) <> ''),
  item_no integer check (item_no > 0),
  exclusion_code adjudication.exclusion_code,
  primary key (run_id, input_code, scope_no, decision_id, account_ref),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (decision_id, account_ref) references adjudication.limit_movements (decision_id, account_ref) on delete restrict,
  check ((item_no is null) <> (exclusion_code is null))
);

create unique index ix_run_posting_inputs_use on adjudication.run_posting_inputs (run_id, input_code, decision_id, account_ref) where item_no is not null;

create index ix_run_posting_inputs_origin on adjudication.run_posting_inputs (decision_id, account_ref, run_id);

alter table payment.payouts add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

alter table payment.payment_returns add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

alter table payment.payout_reversals add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

create table settlement.interest_archives (
  calculation_id uuid not null,
  rule_version_id uuid not null,
  knowledge_at timestamptz not null check (isfinite(knowledge_at)),
  engine_hash text not null check (btrim(engine_hash) <> ''),
  input_hash text not null check (btrim(input_hash) <> ''),
  output_hash text not null check (btrim(output_hash) <> ''),
  primary key (calculation_id),
  foreign key (calculation_id) references settlement.late_interest_calculations (calculation_id) on delete restrict,
  foreign key (rule_version_id) references product.calculation_rule_versions (rule_version_id) on delete restrict,
  check (engine_hash ~ '^[0-9a-f]{64}$'),
  check (input_hash ~ '^[0-9a-f]{64}$'),
  check (output_hash ~ '^[0-9a-f]{64}$')
);

create table settlement.interest_payment_sources (
  calculation_id uuid not null,
  payment_ref text not null check (btrim(payment_ref) <> ''),
  primary key (calculation_id, payment_ref),
  foreign key (calculation_id) references settlement.interest_archives (calculation_id) on delete restrict,
  foreign key (payment_ref) references payment.payouts (payment_ref) on delete restrict
);

create table settlement.interest_return_sources (
  calculation_id uuid not null,
  return_id uuid not null,
  primary key (calculation_id, return_id),
  foreign key (calculation_id) references settlement.interest_archives (calculation_id) on delete restrict,
  foreign key (return_id) references payment.payment_returns (return_id) on delete restrict
);

create view adjudication.v_role_candidates with (security_invoker=true) as
select c.run_id, c.input_code, c.scope_no, c.item_no, 'DECISION'::text as source_kind
from adjudication.run_benefit_sources c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'COVERED'::text as source_kind
from adjudication.run_covered_items c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, p.receipt_kind as source_kind
from adjudication.run_received_amounts c join payment.receipt_versions p using (receipt_version_id)
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'OTHER'::text as source_kind
from adjudication.run_other_coverages c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'AMOUNT'::text as source_kind
from adjudication.run_amount_movements c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'FACT'::text as source_kind
from adjudication.run_scope_facts c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'HOLD'::text as source_kind
from adjudication.run_hold_inputs c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'POSTING'::text as source_kind
from adjudication.run_posting_inputs c;

create view adjudication.run_benefit_checks with (security_invoker=true) as
select s.run_id,s.input_code,s.scope_no,
 case when count(c.item_no)>0 then 'USED'
      when count(c.source_kind)>0 then 'EXCLUDED' else 'ABSENT' end as status_code
from adjudication.run_check_scopes s
left join adjudication.v_role_candidates c using(run_id,input_code,scope_no)
group by s.run_id,s.input_code,s.scope_no;

create view adjudication.v_input_violations with (security_invoker=true) as
with needed as (
 select r.run_id,d.input_code,d.source_kind,d.criterion_ref,d.allow_empty
 from adjudication.claim_calculations r
 join product.rule_benefit_inputs d using(rule_version_id)
), checked as (
 select run_id,input_code,bool_or(status_code='USED') as adopted
 from adjudication.run_benefit_checks group by run_id,input_code
)
select run_id,input_code,'MISSING_OR_UNDECLARED'::text as issue
from needed n full join checked c using(run_id,input_code)
where n.source_kind is null or c.adopted is null or (not n.allow_empty and not c.adopted)
union all
select c.run_id,c.input_code,'WRONG_KIND'
from adjudication.v_role_candidates c join needed n using(run_id,input_code)
where c.source_kind<>n.source_kind
union all
select i.run_id,i.input_code,'ORPHAN_OR_WRONG_TYPE'
from adjudication.calculation_inputs i left join needed n using(run_id,input_code)
where n.run_id is null or (i.numeric_input is not null)<>(n.criterion_ref is null)
 or (i.coded_input is not null and not exists (
   select from product.criterion_outcomes o
   where (o.criterion_ref,o.result_code)=(n.criterion_ref,i.coded_input)))
 or not exists (
 select from adjudication.v_role_candidates c
 where (c.run_id,c.input_code,c.item_no)=(i.run_id,i.input_code,i.item_no))
union all
select s.run_id,s.input_code,'MISSING_SCOPE'
from adjudication.run_check_scopes s join needed n using(run_id,input_code)
where (n.source_kind='OTHER' and (s.party_id is null or s.benefit_code is null))
 or (n.source_kind='AMOUNT' and s.coverage_term_id is null)
 or (n.source_kind in ('HOLD','POSTING') and s.account_ref is null)
 or (n.source_kind in ('ADVANCE','RECEIPT') and (s.party_id is null or s.event_group_id is null));

create view adjudication.v_hold_conversion_errors with (security_invoker=true) as
with ordered as (
 select h.account_ref,e.*,
 lag(e.held_qty) over(partition by e.hold_id order by e.recorded_at) as prior_qty,
 lag(e.state_code) over(partition by e.hold_id order by e.recorded_at) as prior_state
 from adjudication.limit_hold_events e join adjudication.limit_holds h using(hold_id)
)
select x.account_ref,x.decision_id
from ordered x left join adjudication.limit_movements m using(account_ref,decision_id)
where x.state_code='POSTED'
group by x.account_ref,x.decision_id
having bool_or(x.prior_state is null or x.prior_state not in ('PENDING','RESERVED'))
 or count(m.delta_amount)=0 or sum(x.prior_qty)>max(m.delta_amount);

create view adjudication.v_selected_decisions with (security_invoker=true) as
select run_id,input_code,source_decision_id from adjudication.run_benefit_sources where item_no is not null
union
select run_id,input_code,source_decision_id from adjudication.run_covered_items where item_no is not null
union
select u.run_id,u.input_code,d.claim_decision_id
from adjudication.run_received_amounts u
join payment.receipt_payout_lines p using(receipt_version_id)
join entitlement.benefit_allocations a using(allocation_id)
join entitlement.benefit_installments i using(installment_id)
join entitlement.awarded_benefits b using(benefit_id)
join entitlement.allocation_decisions d using(allocation_decision_id)
where u.item_no is not null;

create view adjudication.v_decision_source_errors with (security_invoker=true) as
select x.run_id,x.input_code,x.source_decision_id
from adjudication.v_selected_decisions x
join adjudication.claim_calculations r on r.run_id=x.run_id
join claim.claim_review_units t on t.review_unit_id=r.review_unit_id
join adjudication.claim_decisions d on d.decision_id=x.source_decision_id
join adjudication.claim_calculations a on a.run_id=d.run_id
join claim.claim_review_units u on u.review_unit_id=a.review_unit_id
left join adjudication.decision_seals z on z.decision_id=d.decision_id
join claim.v_rule_subjects ts on ts.review_unit_id=t.review_unit_id
join claim.v_rule_subjects us on us.review_unit_id=u.review_unit_id
join policy.policy_coverages tc on tc.coverage_id=t.coverage_id
join policy.policy_coverages uc on uc.coverage_id=u.coverage_id
where z.sealed_at is null or z.sealed_at>r.knowledge_at
 or ts.subject_key<>us.subject_key or tc.policy_id<>uc.policy_id
 or not exists (
  select from policy.benefit_input_bindings b
  where (b.coverage_id,b.benefit_ref,b.rule_version_id,b.input_code) =
        (t.coverage_id,t.benefit_ref,r.rule_version_id,x.input_code)
    and (b.source_coverage_id,b.source_benefit_ref)=(u.coverage_id,u.benefit_ref))
 or (exists (select from product.rule_benefit_inputs k
  where k.rule_version_id=r.rule_version_id and k.input_code=x.input_code and k.source_kind in ('DECISION','COVERED'))
  and exists (select from adjudication.claim_decisions n
  join adjudication.decision_seals s using(decision_id)
  where n.prior_decision_id=d.decision_id and s.sealed_at<=r.knowledge_at));

create view adjudication.v_version_source_errors with (security_invoker=true) as
select c.run_id,c.input_code,c.scope_no
from adjudication.run_received_amounts c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join payment.receipt_versions p using(receipt_version_id)
where c.item_no is not null and
 (p.recorded_at>r.knowledge_at or p.is_void or s.party_id is distinct from p.recipient_id
  or ((p.receipt_kind='RECEIPT') <> exists(
    select from payment.receipt_payout_lines l where l.receipt_version_id=p.receipt_version_id))
  or exists(select from payment.receipt_payout_lines l join payment.payouts y using(payment_ref)
    where l.receipt_version_id=p.receipt_version_id and y.recorded_at>r.knowledge_at)
  or p.received_at<s.from_at or p.received_at>=s.until_at
  or not exists (select from adjudication.benefit_event_incidents e
    join claim.incident_revisions i using(revision_id)
    where e.event_group_id=s.event_group_id and i.incident_id=p.incident_id)
  or exists (select from payment.receipt_versions n where n.transfer_ref=p.transfer_ref
    and n.recorded_at>p.recorded_at and n.recorded_at<=r.knowledge_at)
  or not exists (select from payment.receipt_evidence z where z.receipt_version_id=p.receipt_version_id)
  or exists (select from payment.receipt_evidence z join evidence.evidence_records e using(evidence_id)
    where z.receipt_version_id=p.receipt_version_id and e.received_at>r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_other_coverages c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join adjudication.other_coverage_versions v on v.other_id=c.other_id
join adjudication.other_insurance_coverages o on o.other_id=v.other_id
where c.item_no is not null and
 (v.is_void or o.recorded_at>r.knowledge_at or o.insured_id is distinct from s.party_id
  or (v.benefit_scheme,v.benefit_version,v.benefit_code) is distinct from (s.benefit_scheme,s.benefit_version,s.benefit_code)
  or exists (select from adjudication.other_coverage_versions n
    join adjudication.other_insurance_coverages x using(other_id)
    where n.series_ref=v.series_ref and n.version_no>v.version_no and x.recorded_at<=r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_amount_movements c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join adjudication.coverage_amount_movements m on m.movement_id=c.movement_id
where c.item_no is not null and (m.recorded_at>r.knowledge_at
 or (m.coverage_term_id,m.amount_type) is distinct from (s.coverage_term_id,s.amount_type)
 or m.effective_at<s.from_at or m.effective_at>=s.until_at)
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_scope_facts c join adjudication.claim_calculations r using(run_id)
join claim.fact_changes f using(change_id)
where c.item_no is not null and (f.recorded_at>r.knowledge_at or not exists
 (select from adjudication.run_fact_changes z where z.run_id=c.run_id and z.change_id=c.change_id))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_hold_inputs c join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id) join adjudication.limit_holds h on h.hold_id=c.hold_id
where c.item_no is not null and (c.recorded_at>r.knowledge_at or h.account_ref is distinct from s.account_ref
 or exists (select from adjudication.limit_hold_events n where n.hold_id=c.hold_id
  and n.recorded_at>c.recorded_at and n.recorded_at<=r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_posting_inputs c join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id) left join adjudication.decision_seals z using(decision_id)
where c.item_no is not null and (s.account_ref is distinct from c.account_ref or z.sealed_at is null or z.sealed_at>r.knowledge_at);

create view settlement.v_interest_source_errors with (security_invoker=true) as
select a.calculation_id,'CLOCK_OR_RULE'::text as issue
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join product.calculation_rule_versions b using(rule_version_id)
where a.knowledge_at>c.calculated_at or b.recorded_at>a.knowledge_at
 or not exists(select from product.rule_release_events e where e.rule_version_id=a.rule_version_id
  and e.event_kind='PUBLISH' and e.recorded_at<=a.knowledge_at)
 or exists(select from product.rule_release_events e where e.rule_version_id=a.rule_version_id
  and e.event_kind='WITHDRAW' and e.recorded_at<=a.knowledge_at)
union
select x.calculation_id,'PAYMENT_LINE'
from settlement.interest_payment_sources x join settlement.interest_archives a using(calculation_id)
join settlement.late_interest_calculations c using(calculation_id)
join payment.payouts p using(payment_ref)
where p.paid_on>c.until_on or p.recorded_at>a.knowledge_at or not exists(select from payment.payout_lines l
 where l.payment_ref=x.payment_ref and l.allocation_id=c.allocation_id)
union
select x.calculation_id,'RETURN_LINE'
from settlement.interest_return_sources x join settlement.interest_archives a using(calculation_id)
join settlement.late_interest_calculations c using(calculation_id)
join payment.payment_returns p using(return_id)
where p.returned_on>c.until_on or p.recorded_at>a.knowledge_at or not exists(select from payment.payment_return_lines l
 where l.return_id=x.return_id and l.allocation_id=c.allocation_id)
 or not exists(select from settlement.interest_payment_sources y
 where y.calculation_id=x.calculation_id and y.payment_ref=p.payment_ref)
union
select a.calculation_id,'MISSING_PAYMENT'
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join payment.payout_lines l on l.allocation_id=c.allocation_id
join payment.payouts p on p.payment_ref=l.payment_ref
where p.recorded_at<=a.knowledge_at and p.paid_on<=c.until_on
 and not exists(select from settlement.interest_payment_sources x
  where x.calculation_id=a.calculation_id and x.payment_ref=p.payment_ref)
union
select a.calculation_id,'MISSING_RETURN'
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join payment.payment_return_lines l on l.allocation_id=c.allocation_id
join payment.payment_returns p on p.return_id=l.return_id
where p.recorded_at<=a.knowledge_at and p.returned_on<=c.until_on
 and not exists(select from settlement.interest_return_sources x
  where x.calculation_id=a.calculation_id and x.return_id=p.return_id);

create view settlement.v_interest_rechecks with (security_invoker=true) as
with late(kind,source_ref,allocation_id,posted_on,known_at) as (
 select 'RETURN',p.return_id::text,l.allocation_id,p.returned_on,p.recorded_at
 from payment.payment_returns p join payment.payment_return_lines l using(return_id)
 union all
 select 'REVERSAL',p.reversal_ref,l.allocation_id,p.reversed_on,p.recorded_at
 from payment.payout_reversals p join payment.payout_lines l using(payment_ref)
 union all
 select 'PAYOUT',p.payment_ref,l.allocation_id,p.paid_on,p.recorded_at
 from payment.payouts p join payment.payout_lines l using(payment_ref)
)
select x.kind,x.source_ref,c.calculation_id,c.allocation_id
from late x join settlement.late_interest_calculations c using(allocation_id)
join settlement.interest_archives a using(calculation_id)
where x.known_at>a.knowledge_at and x.posted_on<=c.until_on;

create view claim.v_rule_scope_hits with (security_invoker=true) as
with other_history as (
 select n.other_id as event_id, o.insured_id,p.benefit_scheme,p.benefit_version,p.benefit_code, k.recorded_at
 from adjudication.other_coverage_versions n
 join adjudication.other_insurance_coverages k on k.other_id=n.other_id
 join adjudication.other_coverage_versions p on p.series_ref=n.series_ref and p.version_no<=n.version_no
 join adjudication.other_insurance_coverages o on o.other_id=p.other_id
), received_history as (
 select n.receipt_version_id as event_id, n.recorded_at, p.recipient_id, p.incident_id
 from payment.receipt_versions n join payment.receipt_versions p
 on p.transfer_ref=n.transfer_ref and p.recorded_at<=n.recorded_at
)
select 'OTHER_COVERAGE'::text as kind,h.event_id,s.run_id
from other_history h join adjudication.run_check_scopes s
 on s.party_id=h.insured_id and (s.benefit_scheme,s.benefit_version,s.benefit_code)=(h.benefit_scheme,h.benefit_version,h.benefit_code)
join adjudication.claim_calculations r using(run_id) where h.recorded_at>r.knowledge_at
union
select 'RECEIPT',h.event_id,s.run_id
from received_history h join adjudication.run_check_scopes s on s.party_id=h.recipient_id
join adjudication.claim_calculations r using(run_id)
join adjudication.benefit_event_incidents g on g.event_group_id=s.event_group_id
join claim.incident_revisions i on i.revision_id=g.revision_id and i.incident_id=h.incident_id
where h.recorded_at>r.knowledge_at
union
select 'AMOUNT',m.movement_id,s.run_id
from adjudication.coverage_amount_movements m join adjudication.run_check_scopes s using(coverage_term_id,amount_type)
join adjudication.claim_calculations r using(run_id)
where m.recorded_at>r.knowledge_at
union
select 'HOLD',e.hold_id,s.run_id
from adjudication.limit_hold_events e join adjudication.limit_holds h using(hold_id)
join adjudication.run_check_scopes s using(account_ref)
join adjudication.claim_calculations r using(run_id) where e.recorded_at>r.knowledge_at
union
select 'POSTING',m.decision_id,s.run_id
from adjudication.limit_movements m join adjudication.decision_seals z using(decision_id)
join adjudication.run_check_scopes s using(account_ref)
join adjudication.claim_calculations r using(run_id) where z.sealed_at>r.knowledge_at;

create view claim.v_binding_targets with (security_invoker=true) as
select distinct d.decision_id as event_id,b.coverage_id,b.benefit_ref,b.rule_version_id,b.input_code,t.review_unit_id
from adjudication.claim_decisions d join adjudication.decision_seals z using(decision_id)
join adjudication.claim_calculations r using(run_id) join claim.claim_review_units u using(review_unit_id)
join claim.v_rule_subjects us on us.review_unit_id=u.review_unit_id
join policy.benefit_input_bindings b on (u.coverage_id,u.benefit_ref)=(b.source_coverage_id,b.source_benefit_ref)
left join (claim.claim_review_units t join claim.v_rule_subjects ts on ts.review_unit_id=t.review_unit_id)
 on (t.coverage_id,t.benefit_ref)=(b.coverage_id,b.benefit_ref) and ts.subject_key=us.subject_key;

create view claim.v_rule_impacts with (security_invoker=true) as
with recursive edge(src,dst) as (
 select src,dst from claim.v_unit_edges23
 union
 select s.review_unit_id,t.review_unit_id from adjudication.v_selected_decisions x
 join adjudication.claim_decisions d on d.decision_id=x.source_decision_id
 join adjudication.claim_calculations s on s.run_id=d.run_id
 join adjudication.claim_calculations t on t.run_id=x.run_id
), seed(kind,event_id,unit_id) as (
 select kind,event_id,review_unit_id from claim.v_impacted_units23
 union
 select h.kind,h.event_id,r.review_unit_id from claim.v_rule_scope_hits h
 join adjudication.claim_calculations r using(run_id)
 union
 select 'DECISION',event_id,review_unit_id from claim.v_binding_targets where review_unit_id is not null
 union
 select 'CHANGE',f.change_id,r.review_unit_id from adjudication.decision_covered_items c
 join claim.v_change_paths22 p on p.ancestor=c.change_id
 join claim.fact_changes f on f.change_id=p.descendant
 join adjudication.claim_decisions d on d.decision_id=c.decision_id
 join adjudication.claim_calculations r on r.run_id=d.run_id
 where f.recorded_at>r.knowledge_at
), reached(kind,event_id,review_unit_id) as (
 select * from seed
 union
 select r.kind,r.event_id,e.dst from reached r join edge e on e.src=r.review_unit_id
)
select * from reached;

create view claim.v_rule_unrouted with (security_invoker=true) as
with events(kind,event_id) as (
 select 'RECEIPT'::text,receipt_version_id from payment.receipt_versions
 union all select 'OTHER_COVERAGE',other_id from adjudication.other_coverage_versions
 union all select 'AMOUNT',movement_id from adjudication.coverage_amount_movements
 union all select 'POSTING',decision_id from adjudication.limit_movements
 union all select 'HOLD',hold_id from adjudication.limit_hold_events
)
select distinct e.kind,e.event_id from events e where not exists
 (select from claim.v_rule_impacts i where (i.kind,i.event_id)=(e.kind,e.event_id));


-- BR-85. The publication boundary is the release event, including the interval
-- before the first calculation. Concurrent edits and releases must both use SSI.
create function product.freeze_package85() returns trigger
language plpgsql set search_path = pg_catalog as $$
begin
 if current_setting('transaction_isolation') <> 'serializable' then
   raise exception 'BR85: serializable rule write required';
 end if;
 if tg_table_name='rule_release_events' then return new; end if;
 if tg_table_name='criterion_outcomes' then
   if exists(select from product.benefit_criteria b join product.rule_release_events e using(rule_version_id)
             where b.criterion_ref=new.criterion_ref) then
     raise exception 'BR85: released criterion';
   end if;
 elsif exists(select from product.rule_release_events where rule_version_id=new.rule_version_id) then
   raise exception 'BR85: released product package';
 end if;
 return new;
end;
$$;

do $package$
declare rel regclass;
begin
 foreach rel in array array[
   'product.rule_release_events'::regclass,'product.benefit_rules'::regclass,
   'product.award_requirements'::regclass,'product.rule_benefit_inputs'::regclass,
   'product.benefit_criteria'::regclass,'product.criterion_outcomes'::regclass,
   'product.rule_modifiers'::regclass,'product.benefit_coordination_rules'::regclass,
   'product.required_reviews'::regclass,'product.rule_fact_inputs'::regclass,
   to_regclass('product.pc_rule_requirements'),to_regclass('liability.mortgage_rules')]
 loop
   if rel is not null then
     execute format('create trigger package85 before insert on %s for each row execute function product.freeze_package85()',rel);
   end if;
 end loop;
end;
$package$;

create function adjudication.guard_trace() returns trigger
language plpgsql set search_path = pg_catalog as $$
declare
 r adjudication.claim_calculations%rowtype;
begin
 if tg_op <> 'INSERT' then raise exception 'Append only: %',tg_table_name; end if;
 if tg_table_name='rule_release_events' then
   perform 1 from product.calculation_rule_versions where rule_version_id=new.rule_version_id for update;
   new.recorded_at:=claim.record_time79(new.recorded_at);
   if new.event_kind='PUBLISH' and (
     not exists(select 1 from product.calculation_rule_versions v
       where v.rule_version_id=new.rule_version_id and v.recorded_at<=new.recorded_at)
     or (exists(select 1 from product.benefit_rules b where b.rule_version_id=new.rule_version_id)
       and not exists(select 1 from product.award_requirements a where a.rule_version_id=new.rule_version_id)))
   then raise exception 'RULE75: register award requirements and rule version before release'; end if;
   if not exists(select from evidence.evidence_records e where e.evidence_id=new.evidence_id
     and e.received_at<=new.recorded_at)
    or (new.event_kind='WITHDRAW' and not exists(select from product.rule_release_events e
       where e.rule_version_id=new.rule_version_id and e.event_kind='PUBLISH' and e.recorded_at<new.recorded_at))
   then raise exception 'Invalid release evidence or sequence'; end if;
 elsif tg_table_name in ('rule_benefit_inputs','benefit_rules','award_requirements') then
   perform 1 from product.calculation_rule_versions where rule_version_id=new.rule_version_id for update;
   if exists(select from product.rule_release_events where rule_version_id=new.rule_version_id)
   then raise exception 'Published inputs are immutable'; end if;
 elsif tg_table_name in ('receipt_payout_lines','receipt_evidence') then
   perform 1 from payment.receipt_versions where receipt_version_id=new.receipt_version_id for update;
   if exists(select from adjudication.run_received_amounts m
     join adjudication.run_archives a using(run_id) where m.receipt_version_id=new.receipt_version_id)
    or (tg_table_name='receipt_payout_lines' and exists(select from payment.receipt_versions v
      where v.receipt_version_id=new.receipt_version_id and v.receipt_kind<>'RECEIPT'))
   then raise exception 'Frozen receipt or external advance'; end if;
 elsif tg_table_name='decision_covered_items' then
   select a.* into strict r from adjudication.claim_decisions d
    join adjudication.claim_calculations a using(run_id) where d.decision_id=new.decision_id for update of d;
   if exists(select from adjudication.decision_seals where decision_id=new.decision_id)
    or not exists(select from adjudication.run_fact_changes f where f.run_id=r.run_id and f.change_id=new.change_id)
    or not exists(select from adjudication.run_clauses c join policy.coverage_clauses b using(coverage_clause_id)
       where c.run_id=r.run_id and b.clause_version_id=new.clause_version_id)
   then raise exception 'Frozen or unrelated covered item'; end if;
 elsif tg_table_name='late_interest_decisions' then
   perform 1 from settlement.interest_archives where calculation_id=new.calculation_id for update;
   if not found or exists(select from settlement.v_interest_source_errors x where x.calculation_id=new.calculation_id)
   then raise exception 'Interest inputs not verified'; end if;
 elsif tg_table_name in ('interest_payment_sources','interest_return_sources') then
   perform 1 from settlement.interest_archives where calculation_id=new.calculation_id for update;
   if exists(select from settlement.late_interest_decisions where calculation_id=new.calculation_id)
   then raise exception 'Interest already decided'; end if;
 elsif tg_table_name='run_archives' then
   select * into r from adjudication.claim_calculations where run_id=new.run_id for update;
   if not found then raise exception 'RULE79: unknown calculation run %',new.run_id; end if;
   if not exists(select from product.calculation_rule_versions g where g.rule_version_id=r.rule_version_id
       and g.recorded_at<=r.knowledge_at and g.valid_from<=r.basis_on and (g.valid_until is null or r.basis_on<g.valid_until))
    or not exists(select from product.rule_release_events e where e.rule_version_id=r.rule_version_id
       and e.event_kind='PUBLISH' and e.recorded_at<=r.knowledge_at)
    or exists(select from product.rule_release_events e where e.rule_version_id=r.rule_version_id
       and e.event_kind='WITHDRAW' and e.recorded_at<=r.knowledge_at)
    or exists(select from adjudication.v_input_violations x where x.run_id=new.run_id)
    or exists(select from adjudication.v_decision_source_errors x where x.run_id=new.run_id)
    or exists(select from adjudication.v_version_source_errors x where x.run_id=new.run_id)
   then raise exception 'Invalid release or input archive'; end if;
 elsif tg_table_name like 'run_%' then
   perform 1 from adjudication.claim_calculations where run_id=new.run_id for update;
   if not found then raise exception 'RULE79: unknown calculation run %',new.run_id; end if;
   if exists(select from adjudication.run_archives where run_id=new.run_id)
   then raise exception 'Run already archived'; end if;
 end if;
 return new;
end;
$$;

create trigger trace_guard before insert on product.benefit_rules for each row execute function adjudication.guard_trace();
create trigger trace_guard before insert on product.award_requirements for each row execute function adjudication.guard_trace();
create trigger trace_guard before insert or update or delete on product.rule_release_events for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on product.rule_benefit_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on policy.benefit_input_bindings for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.decision_covered_items for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.other_coverage_versions for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_versions for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_payout_lines for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_evidence for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_check_scopes for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_benefit_sources for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_covered_items for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_received_amounts for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_other_coverages for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_amount_movements for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_scope_facts for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_hold_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_posting_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_archives for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_payment_sources for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_return_sources for each row execute function adjudication.guard_trace();

create trigger trace_gate before insert on adjudication.run_archives for each row execute function adjudication.guard_trace();

create trigger trace_gate before insert on settlement.late_interest_decisions for each row execute function adjudication.guard_trace();

create function adjudication.guard_hold_totals() returns trigger
language plpgsql set search_path = pg_catalog as $$
begin
 if exists(select from adjudication.limit_hold_events h
  where h.hold_id=new.hold_id and h.state_code in ('POSTED','RELEASED')
  and exists(select from adjudication.limit_hold_events n
    where n.hold_id=h.hold_id and n.recorded_at>h.recorded_at))
 then raise exception 'Hold already closed'; end if;
 if new.state_code='POSTED' and exists(
  select from adjudication.v_hold_conversion_errors e
  join adjudication.limit_holds h using(account_ref)
  where h.hold_id=new.hold_id and e.decision_id=new.decision_id)
 then raise exception 'Hold conversion exceeds posted amount or lacks prior hold'; end if;
 return null;
end;
$$;
create constraint trigger trace_holds after insert on adjudication.limit_hold_events
 deferrable initially deferred for each row execute function adjudication.guard_hold_totals();

create trigger deny_truncate before truncate on product.rule_release_events for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on product.rule_benefit_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on policy.benefit_input_bindings for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.decision_covered_items for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.other_coverage_versions for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_versions for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_payout_lines for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_evidence for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_check_scopes for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_benefit_sources for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_covered_items for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_received_amounts for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_other_coverages for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_amount_movements for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_scope_facts for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_hold_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_posting_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_archives for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_payment_sources for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_return_sources for each statement execute function claim.deny_truncate80();
