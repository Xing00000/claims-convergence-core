begin;
create schema claim;
create schema adjudication;
create schema entitlement;
create schema evidence;
create schema liability;
create schema medical;
create schema party;
create schema payment;
create schema policy;
create schema product;
create schema property;
create schema recovery;
create schema settlement;
create schema opt_api;
set local search_path = claim, adjudication, entitlement, evidence, liability, medical, party, payment, policy, product, property, recovery, settlement, pg_temp;

create table party.parties (
 party_id uuid not null default uuidv7(),
 party_kind text not null,
 display_name text not null,
 lock_version bigint not null default 1,
 primary key (party_id),
 check (btrim(party_kind) <> ''),
 check (btrim(display_name) <> ''),
 check (party_kind in ('PERSON','ORG')),
 check (lock_version >= 1)
);

create table party.persons (
 party_id uuid not null,
 birth_date date,
 gender_scheme text check (gender_scheme ~ '^[^[:space:]]+$'),
 check (num_nonnulls(gender_scheme, gender_code) in (0,2)),
 gender_code text,
 lock_version bigint not null default 1,
 primary key (party_id),
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (gender_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (lock_version >= 1)
);

create table party.party_identifiers (
 party_id uuid not null,
 identifier_scheme text not null,
 identifier_number text not null,
 primary key (party_id, identifier_scheme, identifier_number),
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (btrim(identifier_scheme) <> ''),
 check (btrim(identifier_number) <> '')
);

create table party.organizations (
 party_id uuid not null,
 primary key (party_id),
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table party.organization_units (
 unit_id uuid not null default uuidv7(),
 organization_id uuid not null,
 unit_code text not null,
 primary key (unit_id),
 unique (organization_id, unit_code),
 foreign key (organization_id) references organizations (party_id) on delete restrict,
 check (btrim(unit_code) <> '')
);







create table party.party_assignments (
 assignment_id uuid not null default uuidv7(),
 party_id uuid not null,
 unit_id uuid not null,
 assignment_scheme text not null check (assignment_scheme ~ '^[^[:space:]]+$'),
 assignment_code text not null,
 valid_from date not null,
 recorded_at timestamptz not null,
 valid_until date,
 primary key (assignment_id),
 unique (party_id, unit_id, assignment_scheme, assignment_code, valid_from, recorded_at),
 foreign key (party_id) references persons (party_id) on delete restrict,
 foreign key (unit_id) references organization_units (unit_id) on delete restrict,
 check (assignment_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (valid_until is null or valid_until >= valid_from)
);

create table evidence.evidence_sources (
 source_code text not null,
 source_name text not null,
 lock_version bigint not null default 1,
 primary key (source_code),
 check (btrim(source_code) <> ''),
 check (btrim(source_name) <> ''),
 check (lock_version >= 1)
);

create table evidence.evidence_types (
 type_scheme text not null check (type_scheme ~ '^[^[:space:]]+$'),
 type_version text not null check (type_version ~ '^[^[:space:]]+$'),
 type_code text not null,
 type_name text not null,
 lock_version bigint not null default 1,
 primary key (type_scheme, type_version, type_code),
 check (type_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(type_name) <> ''),
 check (lock_version >= 1)
);

create table evidence.evidence_records (
 evidence_id uuid not null default uuidv7(),
 source_code text not null,
 source_ref text not null,
 version_ref text not null,
 type_scheme text not null check (type_scheme ~ '^[^[:space:]]+$'),
 type_version text not null check (type_version ~ '^[^[:space:]]+$'),
 type_code text not null,
 issuer_party_id uuid,
 received_at timestamptz not null,
 primary key (evidence_id),
 unique (source_code, source_ref, version_ref),
 foreign key (source_code) references evidence_sources (source_code) on delete restrict,
 foreign key (type_scheme, type_version, type_code) references evidence_types (type_scheme, type_version, type_code) on delete restrict,
 foreign key (issuer_party_id) references parties (party_id) on delete restrict,
 check (btrim(source_code) <> ''),
 check (btrim(source_ref) <> ''),
 check (btrim(version_ref) <> ''),
 check (type_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);

create table claim.identity_evidence (
 identity_entry_id uuid not null default uuidv7(),
 evidence_id uuid not null,
 entry_no integer not null,
 party_kind text not null,
 identifier_scheme text not null,
 identifier_number text not null,
 birth_date date,
 gender_scheme text check (gender_scheme ~ '^[^[:space:]]+$'),
 check (num_nonnulls(gender_scheme, gender_code) in (0,2)),
 gender_code text,
 primary key (identity_entry_id),
 unique (evidence_id, entry_no),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (entry_no > 0),
 check (btrim(party_kind) <> ''),
 check (btrim(identifier_scheme) <> ''),
 check (btrim(identifier_number) <> ''),
 check (gender_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (party_kind in ('PERSON','ORG')),
 check (party_kind = 'PERSON' or (birth_date is null and gender_code is null))
);

create table claim.identity_reviews (
 identity_entry_id uuid not null,
 reviewed_at timestamptz not null,
 party_id uuid,
 reviewer_ref text not null,
 reason_code text not null,
 primary key (identity_entry_id, reviewed_at),
 foreign key (identity_entry_id) references identity_evidence (identity_entry_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (btrim(reviewer_ref) <> ''),
 check (reason_code in ('IDENTIFIER_MATCH','DOCUMENT_MATCH','MANUAL_VERIFICATION','CONFLICT','INSUFFICIENT_EVIDENCE'))
);

create table claim.identity_review_evidence (
 identity_entry_id uuid not null,
 reviewed_at timestamptz not null,
 evidence_id uuid not null,
 primary key (identity_entry_id, reviewed_at, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

create table policy.policies (
 policy_id uuid not null default uuidv7(),
 policy_no text not null check (policy_no=btrim(policy_no) and policy_no<>''),
 lock_version bigint not null default 1 check (lock_version>=1),
 primary key (policy_id),
 unique (policy_no)
);

create table policy.policy_roles (
 policy_id uuid not null,
 party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 effective_on date not null,
 recorded_at timestamptz not null,
 is_active boolean not null,
 primary key (policy_id,party_id,role_scheme, role_code,effective_on,recorded_at),
 foreign key (policy_id) references policies (policy_id),
 foreign key (party_id) references parties (party_id)
);

create table policy.risk_objects (
 object_id uuid not null default uuidv7(),
 object_kind text not null,
 object_ref text not null,
 lock_version bigint not null default 1,
 primary key (object_id),
 unique (object_kind, object_ref),
 check (btrim(object_kind) <> ''),
 check (btrim(object_ref) <> ''),
 check (lock_version >= 1)
);

create table policy.insured_subjects (
 subject_id uuid not null default uuidv7(),
 subject_type text not null,
 primary key (subject_id),
 check (btrim(subject_type) <> ''),
 check (subject_type in ('PARTY','PROPERTY','LIABILITY','INTEREST','GROUP'))
);

create table policy.subject_parties (
 subject_id uuid not null,
 party_id uuid not null,
 primary key (subject_id),
 unique (party_id),
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table policy.subject_properties (
 subject_id uuid not null,
 object_id uuid not null,
 primary key (subject_id),
 unique (object_id),
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 foreign key (object_id) references risk_objects (object_id) on delete restrict
);

create table policy.subject_liabilities (
 subject_id uuid not null,
 party_id uuid not null,
 scope_ref text not null,
 primary key (subject_id),
 unique (party_id, scope_ref),
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (btrim(scope_ref) <> '')
);

create table policy.subject_interests (
 subject_id uuid not null,
 party_id uuid not null,
 interest_ref text not null,
 primary key (subject_id),
 unique (party_id, interest_ref),
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (btrim(interest_ref) <> '')
);

create table policy.subject_groups (
 subject_id uuid not null,
 rule_ref text not null,
 primary key (subject_id),
 unique (rule_ref),
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 check (btrim(rule_ref) <> '')
);

create table policy.policy_coverages (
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

create table policy.coverage_subjects (
 coverage_id uuid not null,
 subject_id uuid not null,
 primary key (coverage_id, subject_id),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict
);

create table policy.coverage_relations (
 coverage_id uuid not null,
 related_coverage_id uuid not null,
 relation_code text not null,
 primary key (coverage_id, related_coverage_id, relation_code),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (related_coverage_id) references policy_coverages (coverage_id) on delete restrict,
 check (btrim(relation_code) <> ''),
 check (coverage_id <> related_coverage_id),
 check (relation_code in ('ATTACHED','MODIFIES'))
);

create table policy.coverage_effectivity (
  effective_time time,
 coverage_id uuid not null,
 effective_on date not null,
 recorded_at timestamptz not null,
 status_code text not null,
 primary key (coverage_id, effective_on, recorded_at),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 check (btrim(status_code) <> ''),
 check (status_code in ('ACTIVE','SUSPENDED','ENDED'))
);

create table product.benefit_types (
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 benefit_name text not null,
 primary key (benefit_scheme, benefit_version, benefit_code),
 check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(benefit_name) <> '')
);

create table product.clauses (
 clause_id uuid not null default uuidv7(),
 clause_scheme text not null check (clause_scheme ~ '^[^[:space:]]+$'),
 clause_code text not null check (clause_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 clause_name text not null check (btrim(clause_name)<>''),
 primary key (clause_id),
 unique (clause_scheme, clause_code)
);

create table policy.coverage_benefits (
 clause_id uuid not null,
 foreign key (clause_id) references clauses (clause_id),
 coverage_id uuid not null,
 benefit_ref text not null,
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 expense_pool text,
 primary key (coverage_id, benefit_ref),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (benefit_scheme, benefit_version, benefit_code) references benefit_types (benefit_scheme, benefit_version, benefit_code) on delete restrict,
 check (btrim(benefit_ref) <> ''),
 check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(expense_pool) <> '')
);

create table policy.benefit_term_applications (
 coverage_id uuid not null,
 benefit_ref text not null,
 modifier_id uuid not null,
 primary key (coverage_id, benefit_ref, modifier_id),
 foreign key (modifier_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
 check (btrim(benefit_ref) <> ''),
 check (coverage_id <> modifier_id)
);

create table policy.benefit_subjects (
 coverage_id uuid not null,
 benefit_ref text not null,
 subject_id uuid not null,
 primary key (coverage_id, benefit_ref, subject_id),
 foreign key (coverage_id, subject_id) references coverage_subjects (coverage_id, subject_id) on delete restrict,
 foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
 check (btrim(benefit_ref) <> '')
);

create table product.clause_versions (
 clause_version_id uuid not null default uuidv7(),
 clause_id uuid not null,
 version_code text not null check (btrim(version_code)<>''),
 document_id uuid not null,
 primary key (clause_version_id),
 unique (clause_id,version_code),
 foreign key (clause_id) references clauses (clause_id),
 foreign key (document_id) references evidence_records (evidence_id)
);

create table product.clause_benefits (
 clause_version_id uuid not null,
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 primary key (clause_version_id,benefit_scheme, benefit_version, benefit_code),
 foreign key (clause_version_id) references clause_versions (clause_version_id),
 foreign key (benefit_scheme, benefit_version, benefit_code) references benefit_types (benefit_scheme, benefit_version, benefit_code)
);

create table policy.coverage_clauses (
 coverage_clause_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 clause_version_id uuid not null,
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (coverage_clause_id),
 unique (coverage_id,clause_version_id,valid_from,recorded_at),
 foreign key (coverage_id) references policy_coverages (coverage_id),
 foreign key (clause_version_id) references clause_versions (clause_version_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (valid_until is null or valid_from<valid_until)
);

create table policy.coverage_terms (
 coverage_term_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 clause_id uuid,
 subject_id uuid,
 benefit_ref text,
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (coverage_term_id),
 foreign key (coverage_id) references policy_coverages (coverage_id),
 foreign key (clause_id) references clauses (clause_id),
 foreign key (coverage_id,subject_id) references coverage_subjects (coverage_id,subject_id),
 foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref),
 foreign key (coverage_id,benefit_ref,subject_id) references benefit_subjects (coverage_id,benefit_ref,subject_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (valid_until is null or valid_from<valid_until)
);

create table policy.coverage_amounts (
 coverage_term_id uuid not null,
 amount_type text not null check (btrim(amount_type)<>''),
 amount numeric(22,4) not null check (amount>=0 and amount<>'NaN'::numeric),
 currency_code text not null check (btrim(currency_code)<>''),
 primary key (coverage_term_id,amount_type),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id)
);

create table policy.policy_periods (
 period_id uuid not null default uuidv7(),
 policy_id uuid not null,
 anniversary_on date not null,
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (period_id),
 foreign key (policy_id) references policies (policy_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (policy_id,valid_from,recorded_at), check (valid_until is null or valid_until>valid_from)
);

create table policy.coverage_periods (
 span_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 period_id uuid not null,
 span_kind text not null check (btrim(span_kind)<>''),
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (span_id),
 foreign key (coverage_id) references policy_coverages (coverage_id),
 foreign key (period_id) references policy_periods (period_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (coverage_id,valid_from,recorded_at), check (valid_until is null or valid_until>valid_from)
);

create table policy.premium_payment_terms (
 schedule_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 payment_until date,
 payment_mode text not null check (btrim(payment_mode)<>''),
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (schedule_id),
 foreign key (coverage_id) references policy_coverages (coverage_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (coverage_id,valid_from,recorded_at), check (valid_until is null or valid_until>valid_from)
);

create table policy.contract_value_records (
 measure_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 measure_kind text not null check (btrim(measure_kind)<>''),
 as_of_on date not null,
 recorded_at timestamptz not null,
 quantity numeric(28,10) not null check (quantity<>'NaN'::numeric),
 unit_scheme text not null check (unit_scheme ~ '^[^[:space:]]+$'),
 unit_code text not null check (unit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 evidence_id uuid not null,
 primary key (measure_id),
 foreign key (coverage_id) references policy_coverages (coverage_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (coverage_id,measure_kind,as_of_on,recorded_at)
);

create table policy.coverage_subject_effectivity (
 coverage_id uuid not null,
 subject_id uuid not null,
 effective_on date not null,
  effective_time time,
 recorded_at timestamptz not null,
 status_code text not null check (btrim(status_code)<>''),
 evidence_id uuid not null,
 primary key (coverage_id,subject_id,effective_on,recorded_at),
 foreign key (evidence_id) references evidence_records (evidence_id),
 foreign key (coverage_id,subject_id) references coverage_subjects (coverage_id,subject_id), check (status_code in ('ACTIVE','SUSPENDED','ENDED'))
);

create table product.benefit_plans (
 plan_id uuid not null default uuidv7(),
 plan_scheme text not null check (plan_scheme ~ '^[^[:space:]]+$'),
 plan_code text not null check (plan_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (plan_id),
 unique (plan_scheme, plan_code)
);

create table product.benefit_plan_versions (
 plan_version_id uuid not null default uuidv7(),
 plan_id uuid not null,
 version_code text not null check (btrim(version_code)<>''),
 evidence_id uuid not null,
 primary key (plan_version_id),
 foreign key (plan_id) references benefit_plans (plan_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (plan_id,version_code)
);

create table product.plan_benefit_terms (
 plan_version_id uuid not null,
 scope_code text not null check (btrim(scope_code)<>''),
 term_code text not null check (btrim(term_code)<>''),
 quantity numeric(28,10) not null check (quantity<>'NaN'::numeric),
 unit_scheme text not null check (unit_scheme ~ '^[^[:space:]]+$'),
 unit_code text not null check (unit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (plan_version_id,scope_code,term_code),
 foreign key (plan_version_id) references benefit_plan_versions (plan_version_id),
 check (quantity>=0)
);

create table policy.coverage_plan_selections (
 coverage_term_id uuid not null,
 plan_version_id uuid not null,
 units numeric(28,10) not null check (units<>'NaN'::numeric),
 primary key (coverage_term_id),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id),
 foreign key (plan_version_id) references benefit_plan_versions (plan_version_id),
 check (units>0)
);

create table policy.group_coverage_units (
 coverage_id uuid not null,
 unit_id uuid not null,
 plan_ref text not null,
 primary key (coverage_id, unit_id),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (unit_id) references organization_units (unit_id) on delete restrict,
 check (btrim(plan_ref) <> '')
);

create table policy.group_enrollments (
 enrollment_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 insured_id uuid not null,
 member_id uuid not null,
 valid_from date not null,
 recorded_at timestamptz not null,
 valid_until date,
 primary key (enrollment_id),
 unique (coverage_id, insured_id, member_id, valid_from, recorded_at),
 foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
 foreign key (insured_id) references persons (party_id) on delete restrict,
 foreign key (member_id) references persons (party_id) on delete restrict,
 check (valid_until is null or valid_until >= valid_from)
);

create table policy.enrollment_evidence (
 enrollment_id uuid not null,
 evidence_id uuid not null,
 primary key (enrollment_id, evidence_id),
 foreign key (enrollment_id) references group_enrollments (enrollment_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table policy.plan_benefits (
 plan_ref text not null,
 coverage_id uuid not null,
 benefit_ref text not null,
 primary key (plan_ref, coverage_id, benefit_ref),
 foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
 check (btrim(plan_ref) <> ''),
 check (btrim(benefit_ref) <> '')
);

create table product.calculation_rule_versions (
 rule_version_id uuid not null default uuidv7(),
 rule_scheme text not null check (rule_scheme ~ '^[^[:space:]]+$'),
 rule_code text not null,
 version_code text not null,
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 artifact_ref text not null,
 primary key (rule_version_id),
 unique (rule_scheme, rule_code, version_code),
 check (rule_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(version_code) <> ''),
 check (btrim(artifact_ref) <> ''),
 check (artifact_ref ~ '^sha256:[0-9a-f]{64}$'),
 check (valid_until > valid_from),
 unit_price bigint check(unit_price>0),
 price_currency text check(price_currency ~ '^[A-Z]{3}$'),
 check((unit_price is null)=(price_currency is null)),
 required_capabilities text[] not null default '{}' check (required_capabilities <@
   array['medical','loss','reserves','payment_options','benefit_checks']::text[])

);

create table product.benefit_rules (
 rule_version_id uuid not null,
 product_ref text not null check (btrim(product_ref)<>''),
 clause_version_id uuid not null,
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 expense_limited boolean not null,
 primary key (rule_version_id),
 foreign key (rule_version_id) references calculation_rule_versions (rule_version_id),
 foreign key (clause_version_id,benefit_scheme, benefit_version, benefit_code) references clause_benefits (clause_version_id,benefit_scheme, benefit_version, benefit_code)
);

create table product.rule_modifiers (
 rule_version_id uuid not null,
 modifier_clause_version_id uuid not null,
 primary key (rule_version_id,modifier_clause_version_id),
 foreign key (rule_version_id) references benefit_rules (rule_version_id),
 foreign key (modifier_clause_version_id) references clause_versions (clause_version_id)
);

create table product.benefit_criteria (
 rule_version_id uuid not null,
 criterion_ref text not null check (btrim(criterion_ref)<>''),
 primary key (rule_version_id,criterion_ref),
 foreign key (rule_version_id) references benefit_rules (rule_version_id),
 check_scope text not null default 'NONE' check (check_scope in ('NONE','DECISION','INSTALLMENT','BOTH'))
);

create table product.criterion_outcomes (
 criterion_ref text not null check (btrim(criterion_ref) <> ''),
 result_code text not null check (result_code collate "C" ~ '^[A-Za-z0-9][A-Za-z0-9._:/+-]*$'),
 result_name text not null check (result_name ~ '[^[:space:]]'),
 primary key (criterion_ref,result_code)
);

create table product.benefit_coordination_rules (
 rule_version_id uuid not null,
 mode_code text not null check (mode_code in ('DIFFERENCE','HIGHEST','EXCLUSIVE','TERMINATED')),
 primary key (rule_version_id),
 foreign key (rule_version_id) references benefit_rules (rule_version_id)
);

create table policy.benefit_dependencies (
 coverage_id uuid not null,
 benefit_ref text not null,
 rule_version_id uuid not null,
 source_coverage_id uuid not null,
 source_benefit_ref text not null,
 primary key (coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref),
 foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref),
 foreign key (rule_version_id) references benefit_coordination_rules (rule_version_id),
 foreign key (source_coverage_id,source_benefit_ref) references coverage_benefits (coverage_id,benefit_ref),
 check ((coverage_id,benefit_ref)<>(source_coverage_id,source_benefit_ref))
);

create table policy.benefit_deadline_rules (
 coverage_id uuid not null,
 benefit_ref text not null check (btrim(benefit_ref) <> ''),
 rule_ref text not null check (btrim(rule_ref) <> ''),
 primary key (coverage_id,benefit_ref,rule_ref),
 foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);

create table product.required_reviews (
 rule_version_id uuid not null,
 stage_code text not null,
 primary key (rule_version_id, stage_code),
 foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
 check (btrim(stage_code) <> '')
);

create table product.limit_programs (
 program_ref text not null,
 scope_kind text not null,
 unit_code text not null,
 currency_code text,
 mode_code text not null,
 primary key (program_ref),
 check (btrim(program_ref) <> ''),
 check (btrim(scope_kind) <> ''),
 check (btrim(unit_code) <> ''),
 check (btrim(currency_code) <> ''),
 check (btrim(mode_code) <> ''),
 check (mode_code in ('NET','RULE') and (mode_code<>'NET' or unit_code='AMOUNT')),
 check ((unit_code='AMOUNT')=(currency_code is not null))
);

create table policy.coverage_limits (
 coverage_id uuid not null,
 benefit_ref text not null,
 program_ref text not null,
 primary key (coverage_id, benefit_ref, program_ref),
 foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
 foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
 check (btrim(benefit_ref) <> ''),
 check (btrim(program_ref) <> '')
);

create table claim.claim_submissions (
 submission_id uuid not null default uuidv7(),
 received_at timestamptz not null,
 lock_version bigint not null default 1,
 primary key (submission_id),
 check (lock_version >= 1)
);

create table claim.submission_items (
 item_id uuid not null default uuidv7(),
 submission_id uuid not null,
 request_scheme text check (request_scheme ~ '^[^[:space:]]+$'),
 request_version text check (request_version ~ '^[^[:space:]]+$'),
 check (num_nonnulls(request_scheme, request_version, request_code) in (0,3)),
 request_code text,
 lock_version bigint not null default 1,
 primary key (item_id),
 foreign key (submission_id) references claim_submissions (submission_id) on delete restrict,
 check (request_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (lock_version >= 1)
);

create table claim.item_parties (
 item_id uuid not null,
 party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null,
 primary key (item_id, party_id, role_scheme, role_code),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);

create table claim.item_evidence (
 item_id uuid not null,
 evidence_id uuid not null,
 primary key (item_id, evidence_id),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.policy_claims (
 claim_id uuid not null default uuidv7(),
 policy_id uuid not null,
 currency_code text not null,
 lock_version bigint not null default 1,
 primary key (claim_id),
 foreign key (policy_id) references policies (policy_id) on delete restrict,
 check (btrim(currency_code) <> ''),
 check (lock_version >= 1)
);

create table claim.claim_item_assignments (
 claim_id uuid not null,
 item_id uuid not null,
 assigned_at timestamptz not null,
 primary key (claim_id, item_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict
);

create table claim.claim_links (
 claim_id uuid not null,
 related_id uuid not null,
 link_code text not null,
 primary key (claim_id, related_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (related_id) references policy_claims (claim_id) on delete restrict,
 check (btrim(link_code) <> ''),
 check (claim_id<>related_id and link_code in ('SPLIT','MERGE','TRANSFER'))
);

create table claim.claim_identities (
 claim_id uuid not null,
 identity_entry_id uuid not null,
 reviewed_at timestamptz not null,
 primary key (claim_id, identity_entry_id, reviewed_at),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

create table claim.claim_targets (
 claim_id uuid not null,
 subject_id uuid not null,
 primary key (claim_id, subject_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict
);

create table claim.claim_events (
 claim_id uuid not null,
 event_no integer not null,
 state_code text not null,
 occurred_at timestamptz not null,
 actor_ref text not null,
 reason_code text,
 primary key (claim_id, event_no),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 check (btrim(state_code) <> ''),
 check (btrim(actor_ref) <> ''),
 check (event_no > 0),
 check (reason_code in ('NEW_EVIDENCE','CORRECTION','APPEAL','LEGAL_ORDER','REASSESSMENT','ADMINISTRATIVE'))
);

create table claim.incidents (
 incident_id uuid not null default uuidv7(),
 reported_on_date date not null,
 lock_version bigint not null default 1,
 primary key (incident_id),
 check (lock_version >= 1)
);

create table adjudication.limit_scopes (
 scope_ref text not null,
 scope_kind text not null,
 party_id uuid,
 incident_id uuid,
 subject_id uuid,
 primary key (scope_ref),
 foreign key (party_id) references parties (party_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict,
 foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
 check (btrim(scope_ref) <> ''),
 check (btrim(scope_kind) <> ''),
 check (num_nonnulls(party_id,incident_id,subject_id)<=1),
 check ((scope_kind='PERSON')=(party_id is not null)),
 check ((scope_kind='INCIDENT')=(incident_id is not null)),
 check ((scope_kind='SUBJECT')=(subject_id is not null))
);

create table adjudication.limit_accounts (
 account_ref text not null,
 program_ref text not null,
 scope_ref text not null,
 valid_from date not null,
 valid_until date not null,
 ceiling numeric(22,4) not null,
 primary key (account_ref),
 unique (program_ref, scope_ref, valid_from),
 foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
 foreign key (scope_ref) references limit_scopes (scope_ref) on delete restrict,
 check (btrim(account_ref) <> ''),
 check (btrim(program_ref) <> ''),
 check (btrim(scope_ref) <> ''),
 check (ceiling <> 'NaN'::numeric),
 check (valid_until>valid_from and ceiling>0)
);

create table claim.incident_parties (
 incident_party_id uuid not null default uuidv7(),
 incident_id uuid not null,
 party_id uuid not null,
 lock_version bigint not null default 1,
 primary key (incident_party_id),
 unique (incident_id, party_id),
 foreign key (incident_id) references incidents (incident_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (lock_version >= 1)
);

create table claim.incident_roles (
 incident_party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null,
 primary key (incident_party_id, role_scheme, role_code),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);

create table claim.incident_categories (
 incident_id uuid not null,
 category_scheme text not null check (category_scheme ~ '^[^[:space:]]+$'),
 category_version text not null check (category_version ~ '^[^[:space:]]+$'),
 category_code text not null,
 primary key (incident_id, category_scheme, category_version, category_code),
 foreign key (incident_id) references incidents (incident_id) on delete restrict,
 check (category_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);


create table claim.item_incidents (
 item_id uuid not null,
 incident_id uuid not null,
 primary key (item_id, incident_id),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table claim.incident_links (
 prior_id uuid not null,
 subsequent_id uuid not null,
 primary key (prior_id, subsequent_id),
 foreign key (prior_id) references incidents (incident_id) on delete restrict,
 foreign key (subsequent_id) references incidents (incident_id) on delete restrict,
 check (prior_id <> subsequent_id)
);

create table claim.incident_revisions (
 revision_id uuid not null default uuidv7(),
 incident_id uuid not null,
 effective_on date not null,
 recorded_at timestamptz not null,
 primary key (revision_id),
 unique (incident_id, recorded_at),
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table claim.revision_causes (
 revision_id uuid not null,
 cause_scheme text not null check (cause_scheme ~ '^[^[:space:]]+$'),
 cause_version text not null check (cause_version ~ '^[^[:space:]]+$'),
 cause_code text not null,
 primary key (revision_id, cause_scheme, cause_version, cause_code),
 foreign key (revision_id) references incident_revisions (revision_id) on delete restrict,
 check (cause_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);

create table claim.revision_evidence (
 revision_id uuid not null,
 evidence_id uuid not null,
 primary key (revision_id, evidence_id),
 foreign key (revision_id) references incident_revisions (revision_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.benefit_occurrences (
 claim_id uuid not null,
 coverage_id uuid not null,
 benefit_ref text not null,
 subject_id uuid not null,
 occurrence_ref text not null,
 basis_id uuid not null,
 primary key (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (basis_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (coverage_id, benefit_ref, subject_id) references benefit_subjects (coverage_id, benefit_ref, subject_id) on delete restrict,
 check (btrim(benefit_ref) <> ''),
 check (btrim(occurrence_ref) <> '')
);

create table claim.claim_review_units (
 review_unit_id uuid not null default uuidv7(),
 claim_id uuid not null,
 coverage_id uuid not null,
 subject_id uuid not null,
 benefit_ref text not null,
 occurrence_ref text not null,
 lock_version bigint not null default 1,
 primary key (review_unit_id),
 unique (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref),
 foreign key (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) references benefit_occurrences (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) on delete restrict,
 check (btrim(benefit_ref) <> ''),
 check (btrim(occurrence_ref) <> ''),
 check (lock_version >= 1)
);

create table claim.item_review_units (
 item_id uuid not null,
 review_unit_id uuid not null,
 primary key (item_id, review_unit_id),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table claim.review_unit_claimants (
 review_unit_id uuid not null,
 party_id uuid not null,
 primary key (review_unit_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.review_unit_incidents (
 review_unit_id uuid not null,
 incident_id uuid not null,
 primary key (review_unit_id, incident_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

--@if loss
-- @module loss
create table liability.affected_parties (
 review_unit_id uuid not null,
 incident_party_id uuid not null,
 primary key (review_unit_id,incident_party_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);
--@end

create table claim.benefit_due_events (
 review_unit_id uuid not null,
 due_on date not null,
 party_id uuid not null,
 lock_version bigint not null default 1,
 primary key (review_unit_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (lock_version >= 1)
);

create table claim.claim_unit_assignments (
 claim_id uuid not null,
 duty_scheme text not null check (duty_scheme ~ '^[^[:space:]]+$'),
 duty_code text not null,
 effective_at timestamptz not null,
 recorded_at timestamptz not null,
 unit_id uuid,
 primary key (claim_id, duty_scheme, duty_code, effective_at, recorded_at),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (unit_id) references organization_units (unit_id) on delete restrict,
 check (duty_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);

create table claim.review_unit_events (
 review_unit_id uuid not null,
 event_no integer not null,
 state_code text not null,
 occurred_at timestamptz not null,
 actor_ref text not null,
 reason_code text,
 reopen_kind text,
 check ((state_code='REOPENED')=(reopen_kind is not null) and reopen_kind in ('ADMIN','REASSESS')),
 primary key (review_unit_id, event_no),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 check (btrim(state_code) <> ''),
 check (btrim(actor_ref) <> ''),
 check (event_no > 0),
 check (reason_code in ('NEW_EVIDENCE','CORRECTION','APPEAL','LEGAL_ORDER','REASSESSMENT','ADMINISTRATIVE','NOT_COVERED','DUPLICATE','EXCLUSION'))
);

create table claim.review_unit_scopes (
 review_unit_id uuid not null,
 program_ref text not null,
 scope_ref text not null,
 evidence_id uuid not null,
 primary key (review_unit_id, program_ref),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
 foreign key (scope_ref) references limit_scopes (scope_ref) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (btrim(program_ref) <> ''),
 check (btrim(scope_ref) <> '')
);

create table claim.coverage_assessments (
 claim_id uuid not null,
 item_id uuid not null,
 assessed_at timestamptz not null,
 result_code text not null,
 reviewer_ref text not null,
 reason_code text,
 primary key (claim_id, item_id, assessed_at),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 check (btrim(result_code) <> ''),
 check (btrim(reviewer_ref) <> ''),
 check (result_code in ('PENDING','MATCHED','NOT_INSURED','OUT_OF_PERIOD','SUBJECT_NOT_COVERED','DUPLICATE','WITHDRAWN','TRANSFERRED')),
 check (result_code in ('PENDING','MATCHED') or reason_code is not null),
 check (reason_code in ('NO_POLICY','NO_MATCH','SUBJECT_MISMATCH','DATE_MISMATCH','DUPLICATE','WITHDRAWAL','TRANSFER','EXCLUSION'))
);

-- @module extensions
create table claim.member_eligibility (
 review_unit_id uuid not null,
 party_id uuid not null,
 covered_from date,
 covered_until date,
 lock_version bigint not null default 1,
 primary key (review_unit_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 check (covered_until is null or (covered_from is not null and covered_until > covered_from)),
 check (lock_version >= 1)
);

-- @module extensions
create table claim.member_eligibility_evidence (
 review_unit_id uuid not null,
 evidence_id uuid not null,
 primary key (review_unit_id, evidence_id),
 foreign key (review_unit_id) references member_eligibility (review_unit_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.document_requirements (
 requirement_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 requirement_ref text not null check (btrim(requirement_ref)<>''),
 requested_at timestamptz not null,
 beneficiary_id uuid,
 foreign key (beneficiary_id) references parties (party_id),
 primary key (requirement_id),
 unique (review_unit_id,requirement_ref),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table claim.requirement_assessments (
 finding_id uuid not null default uuidv7(),
 requirement_id uuid not null,
 assessed_at timestamptz not null,
 result_code text not null check (result_code in ('MISSING','MET','SUBSTITUTE','WAIVED')),
 reviewer_ref text not null check (btrim(reviewer_ref)<>''),
 primary key (finding_id),
 unique (requirement_id,assessed_at),
 foreign key (requirement_id) references document_requirements (requirement_id) on delete restrict
);

create table claim.requirement_evidence (
 finding_id uuid not null,
 evidence_id uuid not null,
 primary key (finding_id,evidence_id),
 foreign key (finding_id) references requirement_assessments (finding_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.completeness_assessments (
 completeness_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 assessed_at timestamptz not null,
 complete_on date,
 assessor_ref text not null check (btrim(assessor_ref)<>''),
 beneficiary_id uuid,
 foreign key (beneficiary_id) references parties (party_id),
 primary key (completeness_id),
  unique nulls not distinct (review_unit_id,beneficiary_id,assessed_at),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table claim.claim_deadlines (
 deadline_id uuid not null default uuidv7(),
 completeness_id uuid not null,
 rule_ref text not null check (btrim(rule_ref) <> ''),
 purpose text not null check (purpose in ('REVIEW','PAYMENT')),
 due_on date not null,
 starts_on date not null,
 assessed_at timestamptz not null,
 assessor_ref text not null check (btrim(assessor_ref) <> ''),
 primary key (deadline_id),
 unique (completeness_id,purpose,assessed_at),
 foreign key (completeness_id) references completeness_assessments (completeness_id) on delete restrict,
 check (starts_on>=due_on)
);

create table claim.deadline_evidence (
 deadline_id uuid not null,
 evidence_id uuid not null,
 primary key (deadline_id,evidence_id),
 foreign key (deadline_id) references claim_deadlines (deadline_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

--@if reserves
-- @module reserves
create table claim.reserve_categories (
 category_scheme text not null check (category_scheme ~ '^[^[:space:]]+$'),
 category_version text not null check (category_version ~ '^[^[:space:]]+$'),
 category_code text not null,
 cost_type text not null,
 primary key (category_scheme, category_version, category_code),
 check (category_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(cost_type) <> ''),
 check (cost_type in ('INDEMNITY','EXPENSE'))
);
-- @module reserves
create table claim.claim_reserve_lines (
 reserve_line_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 category_scheme text not null check (category_scheme ~ '^[^[:space:]]+$'),
 category_version text not null check (category_version ~ '^[^[:space:]]+$'),
 category_code text not null,
 primary key (reserve_line_id),
 unique (review_unit_id, category_scheme, category_version, category_code),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (category_scheme, category_version, category_code) references reserve_categories (category_scheme, category_version, category_code) on delete restrict,
 check (category_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);
-- @module reserves
create table claim.reserve_movements (
 posting_ref text not null,
 reserve_line_id uuid not null,
 posted_on date not null,
 delta_amount numeric(22,4) not null,
 primary key (posting_ref),
 foreign key (reserve_line_id) references claim_reserve_lines (reserve_line_id) on delete restrict,
 check (btrim(posting_ref) <> ''),
 check (delta_amount <> 'NaN'::numeric),
 check (delta_amount <> 0)
);
-- @module reserves
create table claim.reserve_reversals (
 original_ref text not null,
 reversing_ref text not null,
 primary key (original_ref),
 unique (reversing_ref),
 foreign key (original_ref) references reserve_movements (posting_ref) on delete restrict,
 foreign key (reversing_ref) references reserve_movements (posting_ref) on delete restrict,
 check (btrim(original_ref) <> ''),
 check (btrim(reversing_ref) <> ''),
 check (original_ref <> reversing_ref)
);
--@end

create table claim.death_findings (
 incident_party_id uuid not null,
 checked_at timestamptz not null,
 finding_code text not null,
 primary key (incident_party_id, checked_at),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (btrim(finding_code) <> ''),
 check (finding_code in ('REPORTED','CERTIFIED','DECLARED','REVOKED'))
);

create table claim.death_finding_evidence (
 incident_party_id uuid not null,
 checked_at timestamptz not null,
 evidence_id uuid not null,
 primary key (incident_party_id, checked_at, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) deferrable initially deferred
);

create table claim.functional_findings (
 finding_id uuid not null default uuidv7(),
 incident_party_id uuid not null,
 criterion_ref text not null,
 result_code text not null,
 effective_on date not null,
 primary key (finding_id),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 foreign key (criterion_ref,result_code) references product.criterion_outcomes on delete restrict
);

create index ix_functional_criterion on claim.functional_findings(criterion_ref,result_code);

create table claim.functional_finding_evidence (
 finding_id uuid not null,
 evidence_id uuid not null,
 primary key (finding_id, evidence_id),
 foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.survival_checks (
 check_id uuid not null default uuidv7(),
 party_id uuid not null,
 as_of_date date not null,
 result_code text not null,
 primary key (check_id),
 foreign key (party_id) references persons (party_id) on delete restrict,
 check (btrim(result_code) <> ''),
 check (result_code in ('ALIVE','DECEASED','UNVERIFIED'))
);

create table claim.survival_check_evidence (
 check_id uuid not null,
 evidence_id uuid not null,
 primary key (check_id, evidence_id),
 foreign key (check_id) references survival_checks (check_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

--@if medical
-- @module medical
create table medical.medical_encounters (
 encounter_id uuid not null default uuidv7(),
 incident_party_id uuid not null,
 encounter_type text not null,
 facility_ref text,
 started_on date not null,
 ended_on date,
 lock_version bigint not null default 1,
 primary key (encounter_id),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (btrim(encounter_type) <> ''),
 check (encounter_type in ('INPATIENT','EMERGENCY','OUTPATIENT','OTHER')),
 check (btrim(facility_ref) <> ''),
 check (ended_on >= started_on),
 check (lock_version >= 1)
);
-- @module medical
create table medical.ward_segments (
 encounter_id uuid not null,
 started_at timestamptz not null,
 ended_at timestamptz,
 ward_scheme text not null check (ward_scheme ~ '^[^[:space:]]+$'),
 ward_version text not null check (ward_version ~ '^[^[:space:]]+$'),
 ward_code text not null,
 lock_version bigint not null default 1,
 primary key (encounter_id, started_at),
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict,
 check (ward_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (ended_at > started_at),
 check (lock_version >= 1)
);
-- @module medical
create table medical.item_stays (
 item_id uuid not null,
 encounter_id uuid not null,
 primary key (item_id, encounter_id),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict
);
-- @module medical
create table medical.diagnoses (
 incident_party_id uuid not null,
 diagnosis_scheme text not null check (diagnosis_scheme ~ '^[^[:space:]]+$'),
 diagnosis_version text not null check (diagnosis_version ~ '^[^[:space:]]+$'),
 diagnosis_code text not null,
 confirmed_on date not null,
 primary key (incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (diagnosis_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);
-- @module medical
create table medical.diagnosis_evidence (
 incident_party_id uuid not null,
 diagnosis_scheme text not null check (diagnosis_scheme ~ '^[^[:space:]]+$'),
 diagnosis_version text not null check (diagnosis_version ~ '^[^[:space:]]+$'),
 diagnosis_code text not null,
 confirmed_on date not null,
 evidence_id uuid not null,
 primary key (incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on) references diagnoses (incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on) on delete restrict,
 check (diagnosis_code ~ '^[^[:space:]](.*[^[:space:]])?$')
);
-- @module medical
create table medical.diagnosis_versions (
 care_encounter_id uuid references medical_encounters (encounter_id),
 fact_version_id uuid not null default uuidv7(),
 fact_ref text not null check (btrim(fact_ref)<>''),
 incident_party_id uuid not null,
 diagnosis_scheme text not null check (diagnosis_scheme ~ '^[^[:space:]]+$'),
 diagnosis_version text not null check (diagnosis_version ~ '^[^[:space:]]+$'),
 diagnosis_code text not null,
 confirmed_on date not null,
 recorded_at timestamptz not null,
 state_code text not null check (state_code in ('ASSERTED','WITHDRAWN')),
 primary key (fact_version_id),
 unique (fact_ref,recorded_at),
 foreign key (incident_party_id,diagnosis_scheme, diagnosis_version, diagnosis_code,confirmed_on) references diagnoses (incident_party_id,diagnosis_scheme, diagnosis_version, diagnosis_code,confirmed_on) on delete restrict
);
-- @module medical
create table medical.diagnosis_sources (
 fact_version_id uuid not null,
 evidence_id uuid not null,
 primary key (fact_version_id,evidence_id),
 foreign key (fact_version_id) references diagnosis_versions (fact_version_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
-- @module medical
create table medical.procedures (
 procedure_id uuid not null default uuidv7(),
 incident_party_id uuid not null,
 procedure_scheme text not null check (procedure_scheme ~ '^[^[:space:]]+$'),
 procedure_version text not null check (procedure_version ~ '^[^[:space:]]+$'),
 procedure_code text not null,
 performed_on date not null,
 lock_version bigint not null default 1,
 primary key (procedure_id),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (procedure_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (lock_version >= 1)
);
-- @module medical
create table medical.assessments (
 care_encounter_id uuid references medical_encounters (encounter_id),
 assessment_id uuid not null default uuidv7(),
 incident_party_id uuid not null,
 assessed_on date not null,
 lock_version bigint not null default 1,
 primary key (assessment_id),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 check (lock_version >= 1)
);
-- @module medical
create table medical.assessment_metrics (
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null,
 version_code text not null,
 metric_code text not null,
 primary key (instrument_scheme, instrument_code, version_code, metric_code),
 check (instrument_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(version_code) <> ''),
 check (btrim(metric_code) <> '')
);
-- @module medical
create table medical.assessment_results (
 assessment_id uuid not null,
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null,
 version_code text not null,
 metric_code text not null,
 measurement numeric(16,6) not null,
 lock_version bigint not null default 1,
 primary key (assessment_id, instrument_scheme, instrument_code, version_code, metric_code),
 foreign key (assessment_id) references assessments (assessment_id) on delete restrict,
 foreign key (instrument_scheme, instrument_code, version_code, metric_code) references assessment_metrics (instrument_scheme, instrument_code, version_code, metric_code) on delete restrict,
 check (instrument_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(version_code) <> ''),
 check (btrim(metric_code) <> ''),
 check (measurement <> 'NaN'::numeric),
 check (lock_version >= 1)
);
--@end

-- @module extensions
create table claim.incident_windows (
 revision_id uuid not null,
 started_at timestamptz not null,
 ended_at timestamptz,
 zone_name text not null check (btrim(zone_name)<>''),
 primary key (revision_id),
 foreign key (revision_id) references incident_revisions (revision_id),
 check (ended_at is null or ended_at>started_at)
);

--@if medical
-- @module medical
create table medical.procedure_sessions (
 session_id uuid not null default uuidv7(),
 encounter_id uuid not null,
 session_no integer not null,
 primary key (session_id),
 foreign key (encounter_id) references medical_encounters (encounter_id),
 unique (encounter_id,session_no), check (session_no>0)
);
--@end



create table evidence.expense_documents (
 external_key text not null check (external_key=btrim(external_key) and external_key<>''),
 unique (issuer_party_id,external_key),
 receipt_ref text not null,
 issuer_party_id uuid not null,
 issued_on date not null check (isfinite(issued_on)),
 currency_code text not null,
 lock_version bigint not null default 1,
 primary key (receipt_ref),
 foreign key (issuer_party_id) references parties (party_id) on delete restrict,
 check (btrim(receipt_ref) <> ''),
 check (btrim(currency_code) <> ''),
 check (lock_version >= 1)
);

create table evidence.expense_lines (
 receipt_ref text not null,
 line_no integer not null,
 expense_scheme text not null check (expense_scheme ~ '^[^[:space:]]+$'),
 expense_version text not null check (expense_version ~ '^[^[:space:]]+$'),
 expense_code text not null,
 line_amount numeric(22,4) not null,
 lock_version bigint not null default 1,
 primary key (receipt_ref, line_no),
 foreign key (receipt_ref) references expense_documents (receipt_ref) on delete restrict,
 check (btrim(receipt_ref) <> ''),
 check (expense_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (line_amount <> 'NaN'::numeric),
 check (line_no > 0),
 check (line_amount >= 0),
 check (lock_version >= 1)
);

create table evidence.expense_allocations (
 replaces_split integer,
 replacement_code text,
 unique (receipt_ref,line_no,replaces_split),
 foreign key (receipt_ref,line_no,replaces_split) references expense_allocations (receipt_ref,line_no,split_no),
 check ((replaces_split is null and replacement_code is null) or
  (replaces_split is not null and replaces_split<split_no and replacement_code is not null and replacement_code in ('CORRECTION','DUPLICATE','REALLOCATION','REVERSAL'))),
 receipt_ref text not null,
 line_no integer not null,
 split_no integer not null check (split_no>0),
 amount numeric(22,4) not null,
 primary key (receipt_ref, line_no, split_no),
 foreign key (receipt_ref, line_no) references expense_lines (receipt_ref, line_no) on delete restrict,
 check (btrim(receipt_ref) <> ''),
 check (amount <> 'NaN'::numeric),
 check (amount > 0 or (amount=0 and replaces_split is not null))
);

--@if medical
-- @module medical
create table medical.expense_encounters (
 receipt_ref text not null,
 line_no integer not null,
 split_no integer not null,
 encounter_id uuid not null,
 primary key (receipt_ref, line_no, split_no),
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict,
 foreign key (receipt_ref, line_no, split_no) references expense_allocations (receipt_ref, line_no, split_no) on delete restrict,
 check (btrim(receipt_ref) <> '')
);
--@end

create table evidence.item_expenses (
 item_id uuid not null,
 receipt_ref text not null,
 line_no integer not null,
 primary key (item_id, receipt_ref, line_no),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (receipt_ref, line_no) references expense_lines (receipt_ref, line_no) on delete restrict,
 check (btrim(receipt_ref) <> '')
);



--@if loss
-- @module loss
create table property.losses (
 loss_id uuid not null default uuidv7(),
 incident_party_id uuid not null,
 object_id uuid,
 loss_kind text not null,
 lock_version bigint not null default 1,
 primary key (loss_id),
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 foreign key (object_id) references risk_objects (object_id) on delete restrict,
 check (btrim(loss_kind) <> ''),
 check (loss_kind <> 'PROPERTY' or object_id is not null),
 check (lock_version >= 1)
);
-- @module loss
create table property.item_losses (
 item_id uuid not null,
 loss_id uuid not null,
 primary key (item_id, loss_id),
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (loss_id) references losses (loss_id) on delete restrict
);
-- @module loss
create table property.review_unit_losses (
 review_unit_id uuid not null,
 loss_id uuid not null,
 primary key (review_unit_id, loss_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (loss_id) references losses (loss_id) on delete restrict
);
-- @module loss
create table property.expense_losses (
 receipt_ref text not null,
 line_no integer not null,
 split_no integer not null,
 loss_id uuid not null references losses (loss_id),
 primary key (receipt_ref, line_no, split_no),
 foreign key (receipt_ref,line_no,split_no) references expense_allocations (receipt_ref,line_no,split_no)
);
create index ix_expense_losses_loss on expense_losses (loss_id);
--@end

create table adjudication.assessment_cases (
 assessment_case_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 criterion_ref text not null check (btrim(criterion_ref)<>''),
 assessment_ref text not null check (btrim(assessment_ref)<>''),
 primary key (assessment_case_id),
 unique (review_unit_id,criterion_ref,assessment_ref),
 foreign key (review_unit_id) references claim_review_units (review_unit_id)
);

create table adjudication.benefit_eligibility_assessments (
 determination_id uuid not null default uuidv7(),
 assessment_case_id uuid not null,
 effective_on date not null,
 result_code text not null check (btrim(result_code)<>''),
 assessed_at timestamptz not null,
 assessor_ref text not null check (btrim(assessor_ref)<>''),
 primary key (determination_id),
 foreign key (assessment_case_id) references assessment_cases (assessment_case_id)
);

create table adjudication.assessment_relations (
 previous_id uuid not null,
 replacement_id uuid not null,
 relation_type text not null check (relation_type in ('PROGRESSION','CORRECTION','CONFIRMATION','REVOCATION','REASSESSMENT','COMPARISON')),
 reason_code text not null,
 primary key (previous_id,replacement_id),
 foreign key (previous_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 foreign key (replacement_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 check (previous_id<>replacement_id),
 check (reason_code in ('NEW_EVIDENCE','CORRECTION','REASSESSMENT','CONDITION_CHANGE','EVIDENCE_REVOKED','APPEAL','LEGAL_ORDER'))
);

create table adjudication.assessment_evidence (
 determination_id uuid not null,
 evidence_id uuid not null,
 primary key (determination_id,evidence_id),
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

--@if medical
-- @module medical
create table adjudication.assessment_diagnoses (
 determination_id uuid not null,
 fact_version_id uuid not null,
 primary key (determination_id,fact_version_id),
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 foreign key (fact_version_id) references diagnosis_versions (fact_version_id) on delete restrict
);
-- @module medical
create table adjudication.assessment_procedures (
 determination_id uuid not null,
 procedure_id uuid not null,
 primary key (determination_id,procedure_id),
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 foreign key (procedure_id) references procedures (procedure_id) on delete restrict
);
-- @module medical
create table adjudication.assessment_observations (
 determination_id uuid not null,
 assessment_id uuid not null,
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null check (instrument_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 version_code text not null check (btrim(version_code) <> ''),
 metric_code text not null check (btrim(metric_code) <> ''),
 primary key (determination_id,assessment_id,instrument_scheme, instrument_code,version_code,metric_code),
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
 foreign key (assessment_id,instrument_scheme, instrument_code,version_code,metric_code) references assessment_results (assessment_id,instrument_scheme, instrument_code,version_code,metric_code) on delete restrict
);
--@end

create table adjudication.benefit_event_groups (
 event_group_id uuid not null default uuidv7(),
 clause_version_id uuid not null,
 purpose text not null check (btrim(purpose)<>''),
 window_start timestamptz,
 window_end timestamptz,
 determined_at timestamptz not null,
 evidence_id uuid not null,
 primary key (event_group_id),
 foreign key (clause_version_id) references clause_versions (clause_version_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check ((window_start is null)=(window_end is null) and (window_end is null or window_end>window_start))
);

--@if medical
-- @module medical
create table adjudication.benefit_event_encounters (
 event_group_id uuid not null,
 encounter_id uuid not null,
 primary key (event_group_id,encounter_id),
 foreign key (event_group_id) references benefit_event_groups (event_group_id),
 foreign key (encounter_id) references medical_encounters (encounter_id)
);
--@end

create table adjudication.benefit_event_incidents (
 event_group_id uuid not null,
 revision_id uuid not null,
 primary key (event_group_id,revision_id),
 foreign key (event_group_id) references benefit_event_groups (event_group_id),
 foreign key (revision_id) references incident_revisions (revision_id)
);

--@if medical
-- @module medical
create table adjudication.benefit_event_procedures (
 event_group_id uuid not null,
 procedure_id uuid not null,
 primary key (event_group_id,procedure_id),
 foreign key (event_group_id) references benefit_event_groups (event_group_id),
 foreign key (procedure_id) references procedures (procedure_id)
);
--@end

create table adjudication.qualification_intervals (
 interval_id uuid not null default uuidv7(),
 determination_id uuid not null,
 purpose text not null check (btrim(purpose)<>''),
 threshold_on date,
 result_code text not null check (result_code in ('CONTINUOUS','NOT_MATURED','INTERRUPTED')),
 valid_from date not null,
 valid_until date,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (interval_id),
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (valid_until is null or valid_until>valid_from)
);

-- @module coordination
create table adjudication.election_scopes (
 scope_id uuid not null default uuidv7(),
 scope_ref text not null check (btrim(scope_ref)<>''),
 evidence_id uuid not null,
 primary key (scope_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (scope_ref)
);

-- @module coordination
create table adjudication.benefit_election_items (
 scope_id uuid not null,
 review_unit_id uuid not null,
 option_code text not null check (btrim(option_code)<>''),
 primary key (scope_id,review_unit_id),
 foreign key (scope_id) references election_scopes (scope_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id)
);

-- @module coordination
create table adjudication.benefit_elections (
 election_id uuid not null default uuidv7(),
 scope_id uuid not null,
 actor_id uuid not null,
 principal_id uuid,
 chosen_option text check (btrim(chosen_option)<>''),
 chosen_at timestamptz not null,
 evidence_id uuid not null,
 primary key (election_id),
 foreign key (scope_id) references election_scopes (scope_id),
 foreign key (actor_id) references parties (party_id),
 foreign key (principal_id) references parties (party_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (scope_id,chosen_at)
);

-- @module coordination
create table adjudication.other_insurance_coverages (
 other_id uuid not null default uuidv7(),
 insurer_id uuid not null,
 contract_ref text not null check (btrim(contract_ref)<>''),
 local_coverage_id uuid,
 insured_id uuid not null,
 applied_at timestamptz,
 insured_amount numeric(22,4) check (insured_amount<>'NaN'::numeric),
 currency_code text not null check (btrim(currency_code)<>''),
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (other_id),
 foreign key (insurer_id) references organizations (party_id),
 foreign key (local_coverage_id) references policy_coverages (coverage_id),
 foreign key (insured_id) references parties (party_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (insured_amount>=0)
);

-- @module coordination
create table adjudication.external_payment_events (
 external_event_id uuid not null default uuidv7(),
 issuer_ref text not null check (btrim(issuer_ref)<>''),
 source_ref text not null check (btrim(source_ref)<>''),
 primary key (external_event_id),
 unique (issuer_ref,source_ref)
);

-- @module coordination
create table adjudication.other_insurance_payments (
 payment_id uuid not null default uuidv7(),
 other_id uuid not null,
 external_event_id uuid not null,
 paid_amount numeric(22,4) not null check (paid_amount<>'NaN'::numeric),
 recorded_at timestamptz not null,
 proof_kind text not null check (btrim(proof_kind)<>''),
 primary key (payment_id),
 foreign key (other_id) references other_insurance_coverages (other_id),
 foreign key (external_event_id) references external_payment_events (external_event_id), unique (external_event_id,recorded_at), check (paid_amount>=0)
);

-- @module coordination
create table adjudication.other_payment_evidence (
 payment_id uuid not null,
 evidence_id uuid not null,
 primary key (payment_id,evidence_id),
 foreign key (payment_id) references other_insurance_payments (payment_id),
 foreign key (evidence_id) references evidence_records (evidence_id)
);

-- @module coordination
create table adjudication.other_payment_expenses (
 payment_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 line_no integer not null,
 amount numeric(22,4) not null check (amount<>'NaN'::numeric),
 primary key (payment_id,receipt_ref,line_no),
 foreign key (payment_id) references other_insurance_payments (payment_id),
 foreign key (receipt_ref,line_no) references expense_lines (receipt_ref,line_no), check (amount>0)
);

create table adjudication.claim_calculations (
 run_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 rule_version_id uuid not null,
 basis_on date not null,
 knowledge_at timestamptz not null,
 calculated_at timestamptz not null,
 snapshot_id uuid not null,
 prepared_by text not null,
 primary key (run_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
 foreign key (snapshot_id) references evidence_records (evidence_id) on delete restrict,
 check (knowledge_at <= calculated_at),
 check (btrim(prepared_by) <> ''),
 suggested_amount numeric(22,4) check (suggested_amount>=0 and suggested_amount<'NaN'::numeric)
);


create table adjudication.run_basis_dates (
 run_id uuid not null,
 purpose text not null,
 basis_on date not null,
 evidence_id uuid not null,
 primary key (run_id, purpose, basis_on),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (btrim(purpose) <> '')
);

create table adjudication.run_coverage_terms (
 run_id uuid not null,
 coverage_term_id uuid not null,
 primary key (run_id,coverage_term_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id)
);

create table adjudication.run_clauses (
 run_id uuid not null,
 coverage_clause_id uuid not null,
 primary key (run_id,coverage_clause_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (coverage_clause_id) references coverage_clauses (coverage_clause_id)
);

create table adjudication.run_terms (
 run_id uuid not null,
 modifier_id uuid not null,
 result_code text not null,
 reason_code text,
 primary key (run_id, modifier_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (modifier_id) references policy_coverages (coverage_id) on delete restrict,
 check (btrim(result_code) <> ''),
 check (result_code in ('APPLIED','EXCLUDED') and ((result_code='APPLIED') = (reason_code is null))),
 check (reason_code in ('OUT_OF_PERIOD','NOT_APPLICABLE','SUPERSEDED','EXCLUSION'))
);

create table adjudication.run_group_basis (
 run_id uuid not null,
 assignment_id uuid,
 enrollment_id uuid,
 exclusion_code text,
 primary key (run_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (assignment_id) references party_assignments (assignment_id) on delete restrict,
 foreign key (enrollment_id) references group_enrollments (enrollment_id) on delete restrict,
 check ((assignment_id is not null and enrollment_id is not null and exclusion_code is null)
        or (assignment_id is null and enrollment_id is null and exclusion_code is not null )),
 check (exclusion_code in ('NOT_ENROLLED','INELIGIBLE','OUT_OF_PERIOD','EMPLOYMENT_ENDED','INSUFFICIENT_EVIDENCE'))
);

create table adjudication.run_identities (
 run_id uuid not null,
 identity_entry_id uuid not null,
 reviewed_at timestamptz not null,
 primary key (run_id, identity_entry_id, reviewed_at),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

create table adjudication.run_incidents (
 run_id uuid not null,
 revision_id uuid not null,
 primary key (run_id, revision_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (revision_id) references incident_revisions (revision_id) on delete restrict
);

create table adjudication.run_evidence (
 run_id uuid not null,
 evidence_id uuid not null,
 primary key (run_id, evidence_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table adjudication.run_assessments (
 basis_role text not null check (basis_role in ('CURRENT','PRIOR','BASELINE','COMPARATIVE')),
 run_id uuid not null,
 determination_id uuid not null,
 primary key (run_id,determination_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict
);

-- @module extensions
create table adjudication.run_coverage_clocks (
 run_id uuid not null,
 basis_at timestamptz not null,
 zone_name text not null check (btrim(zone_name)<>''),
 evidence_id uuid not null,
 primary key (run_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (evidence_id) references evidence_records (evidence_id)
);

create table adjudication.run_periods (
 run_id uuid not null,
 span_id uuid not null,
 schedule_id uuid,
 primary key (run_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (span_id) references coverage_periods (span_id),
 foreign key (schedule_id) references premium_payment_terms (schedule_id)
);

create table adjudication.run_contract_values (
 run_id uuid not null,
 measure_id uuid not null,
 primary key (run_id,measure_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (measure_id) references contract_value_records (measure_id)
);

create table adjudication.run_event_groups (
 run_id uuid not null,
 event_group_id uuid not null,
 primary key (run_id,event_group_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (event_group_id) references benefit_event_groups (event_group_id)
);

create table adjudication.run_qualifications (
 run_id uuid not null,
 interval_id uuid not null,
 primary key (run_id,interval_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (interval_id) references qualification_intervals (interval_id)
);

-- @module coordination
create table adjudication.run_elections (
 run_id uuid not null,
 election_id uuid not null,
 primary key (run_id,election_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (election_id) references benefit_elections (election_id)
);

create table adjudication.calculation_inputs (
 run_id uuid not null,
 input_code text not null,
 item_no integer not null,
 numeric_input numeric(28,10),
 coded_input text,
 primary key (run_id, input_code, item_no),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 check (btrim(input_code) <> ''),
 check (numeric_input <> 'NaN'::numeric),
 check (coded_input collate "C" ~ '^[A-Za-z0-9][A-Za-z0-9._:/+-]*$'),
 check (item_no > 0),
 check ((numeric_input is null) <> (coded_input is null))
);

create table adjudication.input_evidence (
 run_id uuid not null,
 input_code text not null,
 item_no integer not null,
 evidence_id uuid not null,
 primary key (run_id, input_code, item_no, evidence_id),
 foreign key (run_id, input_code, item_no) references calculation_inputs (run_id, input_code, item_no) on delete restrict,
 foreign key (run_id, evidence_id) references run_evidence (run_id, evidence_id) on delete restrict,
 check (btrim(input_code) <> '')
);

create table adjudication.calculation_items (
 run_id uuid not null,
 line_no integer not null,
 component_code text not null,
 amount numeric(22,4) not null,
 primary key (run_id, line_no),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 check (btrim(component_code) <> ''),
 check (amount <> 'NaN'::numeric),
 check (line_no > 0)
);

create table adjudication.calculation_adjustments (
 run_id uuid not null,
 adjustment_no integer not null,
 delta_amount numeric(22,4) not null,
 reason_code text not null,
 actor_ref text not null,
 primary key (run_id, adjustment_no),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 check (delta_amount <> 'NaN'::numeric),
 check (btrim(actor_ref) <> ''),
 check (adjustment_no > 0 and delta_amount <> 0),
 check (reason_code in ('ROUNDING','LIMIT','COORDINATION','CORRECTION','DEDUCTIBLE','RECOVERY','LEGAL_ORDER'))
);

create table adjudication.run_expenses (
 expense_item_id uuid not null references submission_items (item_id),
 expense_rate numeric check(expense_rate=trunc(expense_rate,14) and expense_rate<1e16),
 rate_on date,
 rate_scale integer,
 rate_evidence_id uuid,
 foreign key (run_id,rate_evidence_id) references run_evidence (run_id,evidence_id),
 check ((expense_rate is null and rate_on is null and rate_scale is null and rate_evidence_id is null)
  or (expense_rate is not null and expense_rate>0 and expense_rate<'NaN'::numeric
   and rate_on is not null and isfinite(rate_on) and rate_scale is not null and rate_scale between 0 and 4
   and rate_evidence_id is not null)),
 run_id uuid not null,
 receipt_ref text not null,
 line_no integer not null,
 split_no integer not null check (split_no>0),
 recognized numeric(22,4) not null,
 primary key (run_id, receipt_ref, line_no, split_no),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (receipt_ref, line_no, split_no) references expense_allocations (receipt_ref, line_no, split_no) on delete restrict,
 check (btrim(receipt_ref) <> ''),
 check (recognized <> 'NaN'::numeric),
 check (recognized > 0),
 converted_amount numeric(22,4) check ((expense_rate is null)=(converted_amount is null) and converted_amount>0 and converted_amount<'NaN'::numeric)
);

create table adjudication.benefit_eligibility_periods (
 run_id uuid not null,
 valid_from date not null,
 valid_until date,
 state_code text not null,
 primary key (run_id, valid_from),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 check (btrim(state_code) <> ''),
 check (state_code in ('FULL','PARTIAL','SUSPENDED')),
 check (valid_until > valid_from)
);

create table adjudication.run_limits (
 run_id uuid not null,
 account_ref text not null,
 target_usage numeric(22,4) not null,
 basis_ref text not null,
 primary key (run_id, account_ref),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (account_ref) references limit_accounts (account_ref) on delete restrict,
 check (btrim(account_ref) <> ''),
 check (target_usage <> 'NaN'::numeric),
 check (target_usage>=0),
 check (btrim(basis_ref) <> '')
);

create table adjudication.limit_bases (
 run_id uuid not null,
 program_ref text not null check (btrim(program_ref) <> ''),
 basis_on date not null,
 evidence_id uuid not null,
 source_line text not null check (btrim(source_line) <> ''),
 usage_qty numeric(22,4) not null,
 primary key (run_id,program_ref,evidence_id,source_line),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (usage_qty>=0 and usage_qty<'NaN'::numeric)
);

-- @module coordination
create table adjudication.run_other_payments (
 run_id uuid not null,
 payment_id uuid not null,
 recognized numeric(22,4) not null check (recognized<>'NaN'::numeric),
 exchange_evidence_id uuid,
 foreign key (exchange_evidence_id) references evidence_records (evidence_id),
 primary key (run_id,payment_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (payment_id) references other_insurance_payments (payment_id),
 check (recognized>=0)
);

-- @module coordination
create table adjudication.coordination_shares (
 run_id uuid not null,
 other_id uuid not null,
 priority_no integer not null,
 share_amount numeric(22,4) not null check (share_amount<>'NaN'::numeric),
 refund_amount numeric(22,4) check (refund_amount<>'NaN'::numeric),
 evidence_id uuid not null,
 primary key (run_id,other_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (other_id) references other_insurance_coverages (other_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (priority_no>0 and share_amount>=0 and refund_amount>=0)
);

create table adjudication.calculation_steps (
 run_id uuid not null,
 step_no integer not null,
 operation_code text not null check (btrim(operation_code)<>''),
 rounding_code text not null check (btrim(rounding_code)<>''),
 step_result numeric(28,10) not null check (step_result<>'NaN'::numeric),
 line_no integer,
 primary key (run_id,step_no),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (run_id,line_no) references calculation_items (run_id,line_no), check (step_no>0)
);

create table adjudication.step_operands (
 run_id uuid not null,
 step_no integer not null,
 operand_no integer not null,
 prior_step integer,
 input_code text,
 item_no integer,
 primary key (run_id,step_no,operand_no),
 foreign key (run_id,step_no) references calculation_steps (run_id,step_no),
 foreign key (run_id,prior_step) references calculation_steps (run_id,step_no),
 foreign key (run_id,input_code,item_no) references calculation_inputs (run_id,input_code,item_no),
 check (operand_no>0),
 check ((prior_step is not null and prior_step<step_no and input_code is null and item_no is null)
        or (prior_step is null and input_code is not null and btrim(input_code)<>'' and item_no is not null))
);

create table adjudication.calculation_segments (
 run_id uuid not null,
 step_no integer not null,
 span_id uuid not null,
 coverage_term_id uuid not null,
 from_on date not null,
 until_on date not null,
 primary key (run_id,step_no),
 foreign key (span_id) references coverage_periods (span_id),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id),
 foreign key (run_id,step_no) references calculation_steps (run_id,step_no), check (until_on>from_on)
);

create table adjudication.run_corrections (
 run_id uuid not null,
 coverage_term_id uuid not null,
 impact_code text not null check (btrim(impact_code)<>''),
 evidence_id uuid not null,
 primary key (run_id,coverage_term_id,evidence_id),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id),
 foreign key (evidence_id) references evidence_records (evidence_id)
);

--@if medical
-- @module medical
create table adjudication.review_candidates (
 claim_id uuid not null,
 coverage_id uuid not null,
 benefit_ref text not null check (btrim(benefit_ref) <> ''),
 procedure_id uuid not null,
 evidence_id uuid not null,
 primary key (claim_id,coverage_id,benefit_ref,procedure_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (procedure_id) references procedures (procedure_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);
-- @module medical
create table adjudication.candidate_results (
 claim_id uuid not null,
 coverage_id uuid not null,
 benefit_ref text not null check (btrim(benefit_ref) <> ''),
 procedure_id uuid not null,
 review_unit_id uuid,
 reason_code text,
 reviewed_at timestamptz not null,
 reviewer_ref text not null check (btrim(reviewer_ref)<>''),
 primary key (claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (claim_id,coverage_id,benefit_ref,procedure_id) references review_candidates (claim_id,coverage_id,benefit_ref,procedure_id) on delete restrict,
 check ((review_unit_id is null)<>(reason_code is null)),
 check (reason_code in ('NOT_COVERED','DUPLICATE','NOT_APPLICABLE','EXCLUSION','INSUFFICIENT_EVIDENCE'))
);
--@end

create table adjudication.run_reviews (
 run_id uuid not null,
 step_no integer not null,
 stage_code text not null,
 actor_ref text not null,
 reviewed_at timestamptz not null,
 authority_ref text not null,
 result_code text not null,
 primary key (run_id, step_no),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 check (btrim(stage_code) <> ''),
 check (btrim(actor_ref) <> ''),
 check (btrim(authority_ref) <> ''),
 check (btrim(result_code) <> ''),
 check (step_no > 0 and result_code in ('AUTHORIZED','RETURNED'))
);

-- Canonical decision classes. Map external reason systems at the boundary.
-- Explicit null handling is required because CHECK accepts UNKNOWN.
create function adjudication.valid_reason_v1(decision text, reason text) returns boolean
 language sql immutable parallel safe set search_path=pg_catalog as $$
 select case decision
   when 'APPROVED' then reason is null
   when 'PARTIAL' then reason is not null and reason in
     ('DEDUCTIBLE','LIMIT_REACHED','COINSURANCE','COORDINATION','EXCLUSION','INSUFFICIENT_EVIDENCE','INELIGIBLE_EXPENSE')
   when 'DENIED' then reason is not null and reason in
     ('LAPSED','CANCELLED','SURRENDERED','EVIDENCE_REVOKED','INSUFFICIENT_EVIDENCE',
      'NOT_COVERED','EXCLUSION','WAITING_PERIOD','LIMIT_EXHAUSTED','DUPLICATE')
   else false end
$$;

create table adjudication.rule_conclusions (
 run_id uuid not null,
 outcome text not null check (outcome in ('APPROVED','PARTIAL','DENIED')),
 evidence_id uuid not null,
 reason_code text,
 check (adjudication.valid_reason_v1(outcome,reason_code)),
 primary key (run_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table adjudication.decision_exceptions (
 run_id uuid not null,
 approved_code text not null check (approved_code in ('APPROVED','PARTIAL','DENIED')),
 authority_ref text not null check (btrim(authority_ref)<>''),
 exception_code text not null check (exception_code in ('NEW_EVIDENCE','RULE_CORRECTION','APPEAL','LEGAL_ORDER')),
 reason_code text,
 check (adjudication.valid_reason_v1(approved_code,reason_code)),
 evidence_id uuid not null,
 primary key (run_id),
 foreign key (run_id) references rule_conclusions (run_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table adjudication.claim_decisions (
 decision_id uuid not null default uuidv7(),
 cash_entitlement numeric(22,4),
 prior_decision_id uuid,
 run_id uuid not null,
 decided_at timestamptz not null,
 decision_code text not null,
 reason_code text,
 reviewer_ref text not null,
 primary key (decision_id),
 unique (run_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (prior_decision_id) references claim_decisions (decision_id) on delete restrict,
 check (cash_entitlement <> 'NaN'::numeric),
 check (cash_entitlement >= 0),
 check (decision_code <> 'DENIED' or coalesce(cash_entitlement,0) = 0),
 check (btrim(decision_code) <> ''),
 check (btrim(reviewer_ref) <> ''),
 check (decision_code in ('APPROVED','PARTIAL','DENIED')),
 check (adjudication.valid_reason_v1(decision_code,reason_code))
);

create table adjudication.decision_evidence (
 decision_id uuid not null,
 evidence_id uuid not null,
 weight_code text not null,
 reason_code text,
 primary key (decision_id, evidence_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (btrim(weight_code) <> ''),
 check (weight_code in ('ACCEPTED','PARTIAL','EXCLUDED')),
 check ((weight_code='ACCEPTED') = (reason_code is null)),
 check (reason_code in ('UNVERIFIED','REVOKED','CONFLICTING','DUPLICATE','OUT_OF_SCOPE','INSUFFICIENT_EVIDENCE'))
);

create table adjudication.decision_deaths (
 decision_id uuid not null,
 incident_party_id uuid not null,
 checked_at timestamptz not null,
 primary key (decision_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) on delete restrict
);

create table adjudication.decision_causes (
 check (finding_code in ('PROXIMATE','CONTRIBUTING','EXCLUDED','NOT_ADOPTED')),
 decision_id uuid not null,
 revision_id uuid not null,
 cause_scheme text not null check (cause_scheme ~ '^[^[:space:]]+$'),
 cause_version text not null check (cause_version ~ '^[^[:space:]]+$'),
 cause_code text not null,
 finding_code text not null,
 primary key (decision_id, revision_id, cause_scheme, cause_version, cause_code),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (revision_id, cause_scheme, cause_version, cause_code) references revision_causes (revision_id, cause_scheme, cause_version, cause_code) on delete restrict,
 check (cause_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(finding_code) <> '')
);

create table adjudication.decision_findings (
 decision_id uuid not null,
 finding_id uuid not null,
 basis_role text not null,
 primary key (decision_id, finding_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
 check (btrim(basis_role) <> ''),
 check (basis_role in ('CURRENT','PRIOR'))
);

create table adjudication.decision_survival (
 decision_id uuid not null,
 check_id uuid not null,
 primary key (decision_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (check_id) references survival_checks (check_id) on delete restrict
);

--@if loss
-- @module loss
create table property.decision_losses (
 decision_id uuid not null,
 loss_id uuid not null,
 assessed_amount numeric(22,4) not null,
 liability_mode text,
 primary key (decision_id, loss_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (loss_id) references losses (loss_id) on delete restrict,
 check (assessed_amount <> 'NaN'::numeric),
 check (assessed_amount >= 0),
 check (btrim(liability_mode) <> ''),
 check (liability_mode in ('PROPORTIONAL','JOINT'))
);
-- @module loss
create table property.loss_assessment_evidence (
 decision_id uuid not null,
 loss_id uuid not null,
 evidence_id uuid not null,
 primary key (decision_id, loss_id, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (decision_id, loss_id) references decision_losses (decision_id, loss_id) on delete restrict
);
-- @module loss
create table liability.liability_shares (
 decision_id uuid not null,
 loss_id uuid not null,
 party_id uuid not null,
 share_ratio numeric(16,6) not null,
 primary key (decision_id, loss_id, party_id),
 foreign key (party_id) references parties (party_id) on delete restrict,
 foreign key (decision_id, loss_id) references decision_losses (decision_id, loss_id) on delete restrict,
 check (share_ratio <> 'NaN'::numeric),
 check (share_ratio between 0 and 1)
);
--@end

create table adjudication.decision_seals (
 decision_id uuid not null,
 sealed_at timestamptz not null,
 primary key (decision_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict
);

create table adjudication.calculation_prior_awards (
 run_id uuid not null,
 source_decision_id uuid not null,
 line_no integer,
 primary key (run_id,source_decision_id),
 unique (run_id,line_no),
 foreign key (run_id) references claim_calculations (run_id),
 foreign key (source_decision_id) references decision_seals (decision_id),
 foreign key (run_id,line_no) references calculation_items (run_id,line_no)
);

create table adjudication.decision_notices (
 decision_id uuid not null,
 recipient_id uuid not null,
 evidence_id uuid not null,
 primary key (decision_id, recipient_id, evidence_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (recipient_id) references parties (party_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table adjudication.limit_movements (
 decision_id uuid not null,
 account_ref text not null,
 delta_amount numeric(22,4) not null,
 primary key (decision_id, account_ref),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (account_ref) references limit_accounts (account_ref) on delete restrict,
 check (btrim(account_ref) <> ''),
 check (delta_amount <> 'NaN'::numeric)
);

-- @module extensions
create table adjudication.limit_holds (
 hold_id uuid not null default uuidv7(),
 account_ref text not null check (btrim(account_ref)<>''),
 entitlement_ref text not null check (btrim(entitlement_ref)<>''),
 evidence_id uuid not null,
 primary key (hold_id),
 foreign key (account_ref) references limit_accounts (account_ref),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (account_ref,entitlement_ref)
);

-- @module extensions
create table adjudication.limit_hold_events (
 hold_id uuid not null,
 recorded_at timestamptz not null,
 state_code text not null check (btrim(state_code)<>''),
 held_qty numeric(22,4) not null check (held_qty<>'NaN'::numeric),
 decision_id uuid,
 evidence_id uuid not null,
 primary key (hold_id,recorded_at),
 foreign key (hold_id) references limit_holds (hold_id),
 foreign key (decision_id) references claim_decisions (decision_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check ((state_code in ('PENDING','RESERVED') and held_qty>0 and decision_id is null) or (state_code='RELEASED' and held_qty=0 and decision_id is null) or (state_code='POSTED' and held_qty=0 and decision_id is not null))
);

create table adjudication.coverage_amount_movements (
 movement_id uuid not null default uuidv7(),
 coverage_term_id uuid not null,
 amount_type text not null check (btrim(amount_type)<>''),
 movement_kind text not null check (btrim(movement_kind)<>''),
 delta_amount numeric(22,4) not null check (delta_amount<>'NaN'::numeric),
 effective_at timestamptz not null,
 recorded_at timestamptz not null,
 decision_id uuid,
 evidence_id uuid not null,
 primary key (movement_id),
 foreign key (decision_id) references claim_decisions (decision_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 foreign key (coverage_term_id,amount_type) references coverage_amounts (coverage_term_id,amount_type), check ((movement_kind='USE' and delta_amount<0 and decision_id is not null) or (movement_kind in ('RESTORE','REVERSAL') and delta_amount>0) or (movement_kind='ADJUST' and delta_amount<>0))
);

-- @module extensions
create table adjudication.decision_effects (
 coverage_id uuid not null,
 effective_on date not null,
 recorded_at timestamptz not null,
 decision_id uuid not null,
 evidence_id uuid not null,
 primary key (coverage_id,effective_on,recorded_at),
 foreign key (decision_id) references claim_decisions (decision_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 foreign key (coverage_id,effective_on,recorded_at) references coverage_effectivity (coverage_id,effective_on,recorded_at)
);

create table entitlement.allocation_decisions (
 allocation_decision_id uuid not null default uuidv7(),
 claim_decision_id uuid not null,
 prior_allocation_decision_id uuid,
 decided_at timestamptz not null,
 reviewer_ref text not null check (btrim(reviewer_ref)<>''),
 reason_code text not null check (btrim(reason_code)<>''),
 check (reason_code in ('INITIAL','TRANSFER','DISQUALIFICATION','REASSESSMENT','CORRECTION','RECOVERY')),
 primary key (allocation_decision_id),
 foreign key (claim_decision_id) references claim_decisions (decision_id),
 foreign key (prior_allocation_decision_id) references allocation_decisions (allocation_decision_id)
);

create table entitlement.allocation_evidence (
 allocation_decision_id uuid not null,
 evidence_id uuid not null,
 primary key (allocation_decision_id,evidence_id),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id),
 foreign key (evidence_id) references evidence_records (evidence_id)
);

create table entitlement.allocation_seals (
 allocation_decision_id uuid not null,
 sealed_at timestamptz not null,
 primary key (allocation_decision_id),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id)
);

create table entitlement.beneficiary_findings (
 allocation_decision_id uuid not null,
 beneficiary_id uuid not null,
 basis_code text not null,
 result_code text not null,
 right_amount numeric(22,4),
 primary key (allocation_decision_id, beneficiary_id),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id) on delete restrict,
 foreign key (beneficiary_id) references parties (party_id) on delete restrict,
 check (btrim(basis_code) <> ''),
 check (btrim(result_code) <> ''),
 check (result_code in ('ELIGIBLE','WAIVED','INELIGIBLE')),
 check (right_amount <> 'NaN'::numeric),
 check (right_amount is null or (result_code='ELIGIBLE' and right_amount>0))
);

create table entitlement.beneficiary_finding_evidence (
 allocation_decision_id uuid not null,
 beneficiary_id uuid not null,
 evidence_id uuid not null,
 primary key (allocation_decision_id, beneficiary_id, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (allocation_decision_id, beneficiary_id) references beneficiary_findings (allocation_decision_id, beneficiary_id) on delete restrict
);

create table entitlement.benefit_obligations (
 obligation_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 obligation_ref text not null check (btrim(obligation_ref)<>''),
 primary key (obligation_id),
 unique (review_unit_id,obligation_ref),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table entitlement.period_rights (
 allocation_decision_id uuid not null,
 beneficiary_id uuid not null,
 obligation_id uuid not null,
 foreign key (obligation_id) references benefit_obligations (obligation_id) on delete restrict,
 amount numeric(22,4) not null,
 primary key (allocation_decision_id,beneficiary_id,obligation_id),
 check (amount>0 and amount<'NaN'::numeric),
 foreign key (allocation_decision_id,beneficiary_id) references beneficiary_findings (allocation_decision_id,beneficiary_id) on delete restrict
);

create table entitlement.awarded_benefits (
 benefit_id uuid not null default uuidv7(),
 allocation_decision_id uuid not null,
 benefit_kind text not null,
 primary key (benefit_id),
 unique (allocation_decision_id, benefit_kind),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id) on delete restrict,
 check (btrim(benefit_kind) <> ''),
 check (benefit_kind in ('CASH','WAIVER'))
);

--@if payment_options
-- @module finance
create table entitlement.premium_waivers (
 benefit_id uuid not null,
 premium_ref text not null,
 starts_on date not null,
 ends_before date,
 primary key (benefit_id, premium_ref, starts_on),
 foreign key (benefit_id) references awarded_benefits (benefit_id) on delete restrict,
 check (btrim(premium_ref) <> ''),
 check (ends_before > starts_on)
);
-- @module finance
create table entitlement.waiver_events (
 benefit_id uuid not null,
 premium_ref text not null,
 starts_on date not null,
 effective_on date not null,
 state_code text not null,
 evidence_id uuid not null,
 primary key (benefit_id, premium_ref, starts_on, effective_on),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (benefit_id, premium_ref, starts_on) references premium_waivers (benefit_id, premium_ref, starts_on) on delete restrict,
 check (btrim(premium_ref) <> ''),
 check (btrim(state_code) <> ''),
 check (effective_on>=starts_on and state_code in ('APPLIED','SUSPENDED','RESUMED','REVOKED'))
);
-- @module finance
create table entitlement.fund_redemptions (
 trade_ref text not null,
 decision_id uuid not null,
 fund_ref text not null,
 valuation_on date not null,
 units numeric(16,6) not null,
 proceeds numeric(22,4) not null,
 primary key (trade_ref),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 check (btrim(trade_ref) <> ''),
 check (btrim(fund_ref) <> ''),
 check (units <> 'NaN'::numeric),
 check (proceeds <> 'NaN'::numeric),
 check (units > 0 and proceeds >= 0)
);
--@end

--@if loss
-- @module loss
create table liability.security_interests (
 interest_id uuid not null default uuidv7(),
 subject_id uuid not null,
 creditor_id uuid not null,
 debtor_id uuid not null,
 evidence_id uuid not null,
 primary key (interest_id),
 foreign key (subject_id) references insured_subjects (subject_id),
 foreign key (creditor_id) references parties (party_id),
 foreign key (debtor_id) references parties (party_id),
 foreign key (evidence_id) references evidence_records (evidence_id)
);
-- @module loss
create table liability.priority_settlements (
 allocation_decision_id uuid not null,
 interest_id uuid not null,
 priority_no integer not null,
 outstanding numeric(22,4) not null check (outstanding<>'NaN'::numeric),
 allocated numeric(22,4) not null check (allocated<>'NaN'::numeric),
 evidence_id uuid not null,
 primary key (allocation_decision_id,interest_id),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id),
 foreign key (interest_id) references security_interests (interest_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 check (priority_no>0 and allocated>=0 and allocated<=outstanding)
);
--@end

create table entitlement.benefit_installments (
 installment_id uuid not null default uuidv7(),
 benefit_id uuid not null,
 installment_no integer not null,
 due_on date not null,
 approved_amount numeric(22,4) not null,
 entitlement_on date not null,
 obligation_id uuid not null,
 foreign key (obligation_id) references benefit_obligations (obligation_id) on delete restrict,
 primary key (installment_id),
 unique (benefit_id, installment_no),
 foreign key (benefit_id) references awarded_benefits (benefit_id) on delete restrict,
 check (approved_amount <> 'NaN'::numeric),
 check (installment_no > 0 and approved_amount > 0)
);

create table entitlement.installment_survival (
 installment_id uuid not null,
 check_id uuid not null,
 primary key (installment_id, check_id),
 foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
 foreign key (check_id) references survival_checks (check_id) on delete restrict
);

create table entitlement.installment_findings (
 installment_id uuid not null,
 finding_id uuid not null,
 primary key (installment_id, finding_id),
 foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
 foreign key (finding_id) references functional_findings (finding_id) on delete restrict
);

create table entitlement.installment_events (
 installment_id uuid not null,
 event_no integer not null,
 state_code text not null,
 evidence_id uuid not null,
 primary key (installment_id, event_no),
 foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (btrim(state_code) <> ''),
 check (event_no>0 and state_code in ('HELD','RELEASED','CANCELLED'))
);

create table entitlement.benefit_allocations (
 allocation_id uuid not null default uuidv7(),
 installment_id uuid not null,
 beneficiary_id uuid not null,
 principal numeric(22,4) not null,
 primary key (allocation_id),
 unique (installment_id, beneficiary_id),
 foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
 foreign key (beneficiary_id) references parties (party_id) on delete restrict,
 check (principal <> 'NaN'::numeric),
 check (principal > 0)
);

create table settlement.settlement_adjustments (
 allocation_id uuid not null,
 adjustment_ref text not null,
 adjustment_code text not null,
 amount numeric(22,4) not null,
 primary key (allocation_id, adjustment_ref),
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
 check (btrim(adjustment_ref) <> ''),
 check (btrim(adjustment_code) <> ''),
 check (amount <> 'NaN'::numeric),
 check (amount <> 0),
 check (adjustment_code in ('REVISION','INTEREST','TAX','OFFSET'))
);

create table settlement.late_interest_calculations (
 calculation_id uuid not null default uuidv7(),
 deadline_id uuid not null,
 allocation_id uuid not null,
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
 until_on date not null,
 calculated_at timestamptz not null,
 evidence_id uuid not null,
 primary key (calculation_id),
 unique (allocation_id,calculated_at),
 foreign key (deadline_id) references claim_deadlines (deadline_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table settlement.interest_suspensions (
 calculation_id uuid not null,
 from_on date not null,
 until_on date not null,
 reason_scheme text not null check (reason_scheme ~ '^[^[:space:]]+$'),
 reason_code text not null check (reason_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 evidence_id uuid not null,
 primary key (calculation_id,from_on),
 foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (until_on>from_on)
);

create table settlement.interest_segments (
 calculation_id uuid not null,
 from_on date not null,
 until_on date not null,
 principal numeric(22,4) not null,
 annual_rate numeric(18,12) not null,
 amount numeric(22,4) not null,
 primary key (calculation_id,from_on),
 foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
 check (until_on>from_on and principal>0 and principal<'NaN'::numeric and annual_rate>=0 and annual_rate<'NaN'::numeric and amount>=0 and amount<'NaN'::numeric)
);

--@if payment_options
-- @module finance
create table settlement.offset_debts (
 debt_id uuid not null default uuidv7(),
 debtor_id uuid not null,
 debt_ref text not null check (btrim(debt_ref)<>''),
 debt_kind text not null check (btrim(debt_kind)<>''),
 currency_code text not null check (btrim(currency_code)<>''),
 amount numeric(22,4) not null check (amount<>'NaN'::numeric),
 evidence_id uuid not null,
 primary key (debt_id),
 foreign key (debtor_id) references parties (party_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (debt_ref), check (amount>0)
);
-- @module finance
create table settlement.offset_applications (
 allocation_id uuid not null,
 adjustment_ref text not null check (btrim(adjustment_ref)<>''),
 debt_id uuid not null,
 effective_on date not null,
 primary key (allocation_id,adjustment_ref),
 foreign key (debt_id) references offset_debts (debt_id),
 foreign key (allocation_id,adjustment_ref) references settlement_adjustments (allocation_id,adjustment_ref)
);
--@end

create table settlement.settlements (
 settlement_id uuid not null default uuidv7(),
 approved_at timestamptz not null,
 approver_ref text not null check (btrim(approver_ref)<>''),
 primary key (settlement_id)
);

create table settlement.settlement_items (
 settlement_id uuid not null,
 allocation_id uuid not null,
 principal_open numeric(22,4) not null check (principal_open<>'NaN'::numeric),
 interest_open numeric(22,4) not null check (interest_open<>'NaN'::numeric),
 primary key (settlement_id,allocation_id),
 foreign key (settlement_id) references settlements (settlement_id) deferrable initially deferred,
 foreign key (allocation_id) references benefit_allocations (allocation_id),
 check (principal_open>=0 and interest_open>=0 and principal_open+interest_open>0)
);

create table settlement.settlement_authorizations (
 authorization_ref text not null,
 allocation_id uuid not null,
 adjustment_code text not null,
 amount numeric(22,4) not null,
 approver_ref text not null,
 evidence_id uuid not null,
 accrual_from date,
 accrual_until date,
 primary key (authorization_ref),
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (btrim(authorization_ref) <> ''),
 check (btrim(adjustment_code) <> ''),
 check (amount <> 'NaN'::numeric),
 check (btrim(approver_ref) <> ''),
 check (((adjustment_code='INTEREST' and amount<>0 and accrual_from is not null and accrual_until is not null and accrual_until>accrual_from) or (adjustment_code in ('TAX','OFFSET') and amount<0 and accrual_from is null and accrual_until is null)))
);

create table settlement.late_interest_decisions (
 calculation_id uuid not null,
 decided_at timestamptz not null,
 reviewer_ref text not null check (btrim(reviewer_ref) <> ''),
 amount numeric(22,4) not null,
 reason_code text,
 authorization_ref text check (btrim(authorization_ref) <> ''),
 primary key (calculation_id),
 foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
 foreign key (authorization_ref) references settlement_authorizations (authorization_ref) on delete restrict,
 unique (authorization_ref),
 check (amount>=0 and amount<'NaN'::numeric),
 check (reason_code in ('ROUNDING','WAIVER','LEGAL_ORDER','CORRECTION','EXEMPTION'))
);

create table payment.payment_instructions (
 instruction_id uuid not null default uuidv4(),
 idempotency_key text not null,
 payee_id uuid not null,
 currency_code text not null,
 requested_amount numeric(22,4) not null,
 primary key (instruction_id),
 unique (idempotency_key),
 foreign key (payee_id) references parties (party_id) on delete restrict,
 check (btrim(idempotency_key) <> ''),
 check (btrim(currency_code) <> ''),
 check (requested_amount <> 'NaN'::numeric),
 check (requested_amount > 0)
);

--@if payment_options
-- @module finance
create table payment.fx_confirmations (
 instruction_id uuid not null,
 rate numeric not null check(rate=trunc(rate,6) and rate<10000000000),
 rounding_scale integer not null,
 evidence_id uuid not null,
 primary key (instruction_id),
 foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (rate <> 'NaN'::numeric),
 check (rate>0 and rounding_scale between 0 and 4)
);
--@end

-- BR-81 理賠端的受領決定，先寫受領人和憑證，表頭最後寫入。
create table entitlement.benefit_recipient_assignments (
 suspended boolean not null default false,
 check (not suspended or (prior_assignment_id is not null and reason_code is not null and reason_code in ('REVOCATION','LEGAL_ORDER','DISPUTE'))),
 assignment_id uuid not null default uuidv7(),
 allocation_id uuid not null references benefit_allocations (allocation_id),
 prior_assignment_id uuid references benefit_recipient_assignments (assignment_id),
 determined_at timestamptz not null default clock_timestamp() check (isfinite(determined_at)),
 determined_by text not null check (btrim(determined_by)<>''),
 reason_code text,
 primary key (assignment_id),
 unique (allocation_id,determined_at),
 unique (prior_assignment_id),
 check (prior_assignment_id is null or (prior_assignment_id<>assignment_id and reason_code is not null)),
 check (reason_code in ('REVOCATION','LEGAL_ORDER','NEW_EVIDENCE','CORRECTION','DISPUTE','REINSTATEMENT'))
);
create unique index ix_recipient_first81 on benefit_recipient_assignments (allocation_id) where prior_assignment_id is null;

create table entitlement.benefit_recipients (
 benefit_recipient_id uuid not null default uuidv7(),
 assignment_id uuid not null references benefit_recipient_assignments (assignment_id) deferrable initially deferred,
 party_id uuid not null references parties (party_id),
 recipient_role text not null check (recipient_role in ('SELF','GUARDIAN','AGENT','CREDITOR','OTHER')),
 principal_amount numeric(22,4) not null,
 interest_amount numeric(22,4) not null,
 valid_until timestamptz check (isfinite(valid_until)),
 primary key (benefit_recipient_id),
 unique (assignment_id,party_id),
 check (principal_amount>=0 and interest_amount>=0 and principal_amount+interest_amount>0
   and principal_amount+interest_amount<'NaN'::numeric)
);
create index ix_recipient_party81 on benefit_recipients (party_id,assignment_id);

create table entitlement.recipient_evidence (
 benefit_recipient_id uuid not null references benefit_recipients (benefit_recipient_id),
 evidence_id uuid not null references evidence_records (evidence_id),
 primary key (benefit_recipient_id,evidence_id)
);
create index ix_recipient_evidence81 on recipient_evidence (evidence_id);


create table payment.instruction_lines (
 instruction_id uuid not null,
 allocation_id uuid not null,
 benefit_recipient_id uuid not null references benefit_recipients (benefit_recipient_id),
 reserved_amount numeric(22,4) not null,
 interest_amount numeric(22,4) not null check (interest_amount between 0 and reserved_amount),
 settlement_id uuid not null,
 foreign key (settlement_id,allocation_id) references settlement_items (settlement_id,allocation_id),
 primary key (instruction_id, allocation_id),
 unique (instruction_id,benefit_recipient_id),
 foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
 check (reserved_amount <> 'NaN'::numeric),
 check (reserved_amount > 0)
);
create index ix_instruction_recipient81 on instruction_lines (benefit_recipient_id);

create table payment.payment_events (
 instruction_id uuid not null,
 event_no integer not null,
 state_code text not null,
 occurred_at timestamptz not null,
 actor_ref text not null,
 reason_code text,
 primary key (instruction_id, event_no),
 foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
 check (btrim(state_code) <> ''),
 check (btrim(actor_ref) <> ''),
 check (event_no > 0),
 check (reason_code in ('BANK_RETURN','DUPLICATE','INVALID_ACCOUNT','CANCEL_REQUEST','STALE_DECISION','TECHNICAL_FAILURE','REJECTED'))
);

create table payment.payouts (
 payment_ref text not null,
 instruction_id uuid not null,
 payee_id uuid not null,
 paid_on date not null,
 currency_code text not null,
 paid_amount numeric(22,4) not null,
 primary key (payment_ref),
 unique (instruction_id),
 foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
 foreign key (payee_id) references parties (party_id) on delete restrict,
 check (btrim(payment_ref) <> ''),
 check (btrim(currency_code) <> ''),
 check (paid_amount <> 'NaN'::numeric),
 check (paid_amount > 0)
);

create table payment.payout_lines (
 payment_ref text not null,
 allocation_id uuid not null,
 settled_amount numeric(22,4) not null,
 primary key (payment_ref, allocation_id),
 foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
 check (btrim(payment_ref) <> ''),
 check (settled_amount <> 'NaN'::numeric),
 check (settled_amount > 0)
);

create table payment.payout_reversals (
 payment_ref text not null,
 reversal_ref text not null,
 reversed_on date not null,
 reason_code text not null,
 primary key (payment_ref),
 unique (reversal_ref),
 foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
 check (btrim(payment_ref) <> ''),
 check (btrim(reversal_ref) <> ''),
 check (reason_code in ('BANK_RETURN','DUPLICATE','WRONG_PAYEE','WRONG_AMOUNT','INVALID_ACCOUNT','LEGAL_ORDER'))
);

create table settlement.interest_returns (
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 allocation_id uuid not null,
 received_on date not null,
 amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
 primary key (receipt_ref),
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict
);

-- @module extensions
create table payment.payout_effects (
 coverage_id uuid not null,
 effective_on date not null,
 recorded_at timestamptz not null,
 payment_ref text not null check (btrim(payment_ref)<>''),
 allocation_id uuid not null,
 evidence_id uuid not null,
 primary key (coverage_id,effective_on,recorded_at),
 foreign key (evidence_id) references evidence_records (evidence_id),
 foreign key (coverage_id,effective_on,recorded_at) references coverage_effectivity (coverage_id,effective_on,recorded_at), foreign key (payment_ref,allocation_id) references payout_lines (payment_ref,allocation_id)
);

create table recovery.claim_recoveries (
 recovery_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 recovery_kind text not null,
 counterparty_id uuid not null,
 basis_ref text not null,
 expected_amount numeric(22,4) not null,
 primary key (recovery_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (counterparty_id) references parties (party_id) on delete restrict,
 check (btrim(recovery_kind) <> ''),
 check (btrim(basis_ref) <> ''),
 check (expected_amount <> 'NaN'::numeric),
 check (expected_amount > 0)
);

create table recovery.decision_recoveries (
 recovery_id uuid not null,
 allocation_decision_id uuid not null,
 primary key (recovery_id),
 foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id) on delete restrict
);

create table recovery.recovery_sources (
 recovery_id uuid not null,
 payment_ref text not null,
 allocation_id uuid not null,
 amount numeric(22,4) not null,
 primary key (recovery_id, payment_ref, allocation_id),
 foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
 foreign key (payment_ref, allocation_id) references payout_lines (payment_ref, allocation_id) on delete restrict,
 check (btrim(payment_ref) <> ''),
 check (amount <> 'NaN'::numeric),
 check (amount > 0)
);

create table entitlement.decision_offsets (
 allocation_id uuid not null,
 adjustment_ref text not null,
 allocation_decision_id uuid not null,
 primary key (allocation_id, adjustment_ref),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id) on delete restrict,
 foreign key (allocation_id, adjustment_ref) references settlement_adjustments (allocation_id, adjustment_ref) on delete restrict,
 check (btrim(adjustment_ref) <> '')
);

--@if payment_options
-- @module finance
create table payment.collection_authorities (
 instruction_id uuid not null,
 allocation_id uuid not null,
 evidence_id uuid not null,
 primary key (instruction_id, allocation_id, evidence_id),
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 foreign key (instruction_id, allocation_id) references instruction_lines (instruction_id, allocation_id) on delete restrict
);
--@end

create table recovery.recovery_releases (
 allocation_decision_id uuid not null,
 recovery_id uuid not null,
 payment_ref text not null check (btrim(payment_ref) <> ''),
 allocation_id uuid not null,
 amount numeric(22,4) not null,
 primary key (allocation_decision_id,recovery_id,payment_ref,allocation_id),
 foreign key (allocation_decision_id) references allocation_decisions (allocation_decision_id) on delete restrict,
 foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
 check (amount>0 and amount<'NaN'::numeric),
 foreign key (recovery_id,payment_ref,allocation_id) references recovery_sources (recovery_id,payment_ref,allocation_id) on delete restrict
);

create table recovery.recovery_receipts (
 receipt_key text not null,
 recovery_id uuid not null,
 received_on date not null,
 amount numeric(22,4) not null,
 primary key (receipt_key),
 foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
 check (btrim(receipt_key) <> ''),
 check (amount <> 'NaN'::numeric),
 check (amount > 0)
);

create table recovery.recovery_applications (
 receipt_key text not null,
 payment_ref text not null,
 allocation_id uuid not null,
 amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
 primary key (receipt_key,payment_ref,allocation_id),
 foreign key (receipt_key) references recovery_receipts (receipt_key) on delete restrict,
 foreign key (payment_ref,allocation_id) references payout_lines (payment_ref,allocation_id) on delete restrict
);

create table entitlement.entitlement_transfers (
 allocation_id uuid not null,
 adjustment_ref text not null check (btrim(adjustment_ref)<>''),
 destination_id uuid not null,
 amount numeric(22,4) not null check (amount<>'NaN'::numeric),
 primary key (allocation_id,adjustment_ref,destination_id),
 foreign key (destination_id) references benefit_allocations (allocation_id),
 foreign key (allocation_id,adjustment_ref) references decision_offsets (allocation_id,adjustment_ref), check (amount>0 and allocation_id<>destination_id)
);

create table claim.review_cases (
 review_id uuid not null default uuidv7(),
 review_unit_id uuid not null,
 review_kind text not null,
 opened_at timestamptz not null,
 primary key (review_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 check (btrim(review_kind) <> '')
);

create table claim.review_evidence (
 review_id uuid not null,
 evidence_id uuid not null,
 primary key (review_id, evidence_id),
 foreign key (review_id) references review_cases (review_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.review_decisions (
 review_id uuid not null,
 decision_id uuid not null,
 primary key (review_id),
 foreign key (review_id) references review_cases (review_id) on delete restrict,
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict
);

create table claim.review_outcomes (
 review_id uuid not null,
 closed_at timestamptz not null,
 result_scheme text not null check (result_scheme ~ '^[^[:space:]]+$'),
 result_code text not null,
 replacement_id uuid,
 primary key (review_id),
 foreign key (review_id) references review_cases (review_id) on delete restrict,
 foreign key (replacement_id) references claim_decisions (decision_id) on delete restrict,
 check (result_code in ('UPHELD','REVISED','DISMISSED','WITHDRAWN','REFERRED'))
);

create table adjudication.deductible_accounts (
 deductible_id uuid not null default uuidv7(),
 policy_id uuid not null,
 scope_key text not null check (btrim(scope_key)<>''),
 basis_code text not null check (btrim(basis_code)<>''),
 valid_from date not null,
 valid_until date not null,
 currency_code text not null check (btrim(currency_code)<>''),
 ceiling numeric(22,4) not null,
 primary key (deductible_id),
 unique (policy_id, scope_key),
 foreign key (policy_id) references policies (policy_id) on delete restrict,
 check (valid_from<valid_until),
 check (ceiling>0 and ceiling<'NaN'::numeric)
);

create table adjudication.deductible_terms (
 deductible_id uuid not null,
 coverage_term_id uuid not null,
 primary key (deductible_id, coverage_term_id),
 foreign key (deductible_id) references deductible_accounts (deductible_id) on delete restrict,
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id) on delete restrict
);

create table claim.claim_numbers (
 claim_id uuid not null,
 issuer_scope text not null check (btrim(issuer_scope)<>''),
 claim_no text not null check (btrim(claim_no)<>''),
 primary key (claim_id, issuer_scope),
 unique (issuer_scope, claim_no),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 check (claim_no=btrim(claim_no) and issuer_scope=btrim(issuer_scope))
);

create table claim.claim_children (
 child_id uuid not null,
 parent_id uuid not null,
 subclaim_no text not null check (btrim(subclaim_no)<>''),
 primary key (child_id),
 unique (parent_id, subclaim_no),
 foreign key (child_id) references policy_claims (claim_id) on delete restrict,
 foreign key (parent_id) references policy_claims (claim_id) on delete restrict,
 check (child_id<>parent_id),
 check (subclaim_no=btrim(subclaim_no))
);

--@if loss
-- @module loss
create table product.pc_rule_requirements (
 rule_version_id uuid not null,
 fact_kind text not null check (btrim(fact_kind)<>''),
 primary key (rule_version_id, fact_kind),
 foreign key (rule_version_id) references benefit_rules (rule_version_id) on delete restrict,
 check (fact_kind in ('NONE','DEMAND','NOTICE','RECEIPT','POSITION','COMPONENT','CATASTROPHE'))
);
-- @module loss
create table evidence.pc_facts (
 fact_id uuid not null default uuidv7(),
 recorded_at timestamptz not null,
 primary key (fact_id)
);
-- @module loss
create table evidence.pc_fact_evidence (
 fact_id uuid not null,
 evidence_id uuid not null,
 primary key (fact_id, evidence_id),
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
--@end

-- 9g 地點與風險評估 · geographic_locations　地理位置版本
--@if loss
-- @module loss
create table property.geographic_locations (
  location_ref text not null check (btrim(location_ref)<>''),
  kind text not null check (btrim(kind)<>''),
  parent_ref text check (btrim(parent_ref)<>''),
  primary key (location_ref),
  foreign key (parent_ref) references geographic_locations (location_ref) on delete restrict,
  check (parent_ref<>location_ref)
);
-- @module loss
create table property.object_positions (
 fact_id uuid not null,
 object_id uuid not null,
 effective_at timestamptz not null,
 location_ref text check (btrim(location_ref)<>''),
 foreign key (location_ref) references geographic_locations (location_ref) on delete restrict,
 primary key (fact_id),
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict,
 foreign key (object_id) references risk_objects (object_id) on delete restrict
);
-- @module loss
create table property.object_components (
 fact_id uuid not null,
 object_id uuid not null,
 effective_at timestamptz not null,
 parent_id uuid,
 primary key (fact_id),
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict,
 foreign key (object_id) references risk_objects (object_id) on delete restrict,
 foreign key (parent_id) references risk_objects (object_id) on delete restrict,
 check (parent_id<>object_id)
);
-- @module loss
create table property.catastrophes (
 catastrophe_id uuid not null default uuidv7(),
 primary key (catastrophe_id)
);
--@end

-- @module loss


--@if loss
-- @module loss
create table property.catastrophe_links (
 fact_id uuid not null,
 catastrophe_id uuid not null,
 incident_id uuid not null,
 included boolean not null,
 primary key (fact_id),
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict,
 foreign key (catastrophe_id) references catastrophes (catastrophe_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);
-- @module loss
create table liability.claims_made_terms (
 coverage_term_id uuid not null,
 boundary_code text not null check (btrim(boundary_code)<>''),
 boundary_at timestamptz not null,
 primary key (coverage_term_id, boundary_code),
 foreign key (coverage_term_id) references coverage_terms (coverage_term_id) on delete restrict,
 check (boundary_code in ('ENTRY','RETROACTIVE','EXTENDED_FROM','EXTENDED_UNTIL'))
);
-- @module loss
create table liability.legal_matters (
 matter_id uuid not null default uuidv7(),
 matter_kind text not null check (btrim(matter_kind)<>''),
 matter_ref text not null check (btrim(matter_ref)<>''),
 primary key (matter_id),
 unique (matter_kind, matter_ref),
 check (matter_kind in ('DEMAND','NEGOTIATION','ARBITRATION','LITIGATION'))
);
-- @module loss
create table liability.matter_claims (
 matter_id uuid not null,
 claim_id uuid not null,
 primary key (matter_id, claim_id),
 foreign key (matter_id) references legal_matters (matter_id) on delete restrict,
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict
);
-- @module loss
create table liability.liability_demands (
 demand_id uuid not null default uuidv7(),
 claim_id uuid not null,
 claimant_id uuid not null,
 demand_ref text not null check (btrim(demand_ref)<>''),
 primary key (demand_id),
 unique (claim_id, demand_ref),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (claimant_id) references parties (party_id) on delete restrict
);
-- @module loss
create table liability.unit_demands (
 review_unit_id uuid not null,
 demand_id uuid not null,
 primary key (review_unit_id, demand_id),
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (demand_id) references liability_demands (demand_id) on delete restrict
);
-- @module loss
create table liability.matter_roles (
 role_id uuid not null default uuidv7(),
 matter_id uuid not null,
 claim_id uuid not null,
 party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 starts_at timestamptz not null,
 ends_at timestamptz,
 primary key (role_id),
 unique (matter_id, claim_id, party_id, role_scheme, role_code, starts_at),
 foreign key (party_id) references parties (party_id) on delete restrict,
 foreign key (matter_id, claim_id) references matter_claims (matter_id, claim_id) on delete restrict,
 check (starts_at<ends_at)
);
-- @module loss
create table liability.legal_mandates (
 mandate_id uuid not null default uuidv7(),
 role_id uuid not null,
 agent_id uuid not null,
 act_code text not null check (btrim(act_code)<>''),
 starts_at timestamptz not null,
 ends_at timestamptz,
 evidence_id uuid not null,
 primary key (mandate_id),
 unique (role_id, agent_id, act_code, starts_at),
 foreign key (role_id) references matter_roles (role_id) on delete restrict,
 foreign key (agent_id) references parties (party_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (starts_at<ends_at)
);
-- @module loss
create table liability.mandate_revocations (
 mandate_id uuid not null,
 revoked_at timestamptz not null,
 recorded_at timestamptz not null,
 evidence_id uuid not null,
 primary key (mandate_id),
 foreign key (mandate_id) references legal_mandates (mandate_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
-- @module loss
create table liability.legal_acts (
 fact_id uuid not null,
 demand_id uuid not null,
 matter_id uuid not null,
 act_code text not null check (btrim(act_code)<>''),
 occurred_at timestamptz not null,
 actor_id uuid not null,
 recipient_id uuid,
 responds_to uuid,
 provision text check (btrim(provision)<>''),
 amount numeric(22,4),
 currency_code text check (btrim(currency_code)<>''),
 primary key (fact_id),
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict,
 foreign key (demand_id) references liability_demands (demand_id) on delete restrict,
 foreign key (matter_id) references legal_matters (matter_id) on delete restrict,
 foreign key (actor_id) references parties (party_id) on delete restrict,
 foreign key (recipient_id) references parties (party_id) on delete restrict,
 foreign key (responds_to) references legal_acts (fact_id) on delete restrict,
 check (act_code in ('DEMAND','NOTICE','RECEIPT','OFFER','COUNTER','ACCEPT','REJECT','SETTLEMENT','AWARD','JUDGMENT','WITHDRAW')),
 check ((amount is null)=(currency_code is null)),
 check (amount>=0 and amount<'NaN'::numeric),
 check (act_code not in ('COUNTER','ACCEPT','REJECT','WITHDRAW') or responds_to is not null),
 check (act_code not in ('OFFER','COUNTER') or ((amount is not null or provision is not null) and recipient_id is not null and recipient_id<>actor_id)),
 check (responds_to<>fact_id),
 check (responds_to is null or act_code in ('COUNTER','ACCEPT','REJECT','WITHDRAW'))
);
-- @module loss
create table liability.act_mandates (
 fact_id uuid not null,
 mandate_id uuid not null,
 primary key (fact_id),
 foreign key (fact_id) references legal_acts (fact_id) on delete restrict,
 foreign key (mandate_id) references legal_mandates (mandate_id) on delete restrict
);
-- @module loss
create table adjudication.run_pc_facts (
 run_id uuid not null,
 fact_id uuid not null,
 primary key (run_id, fact_id),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (fact_id) references pc_facts (fact_id) on delete restrict
);
-- @module loss
create table adjudication.run_act_exclusions (
 run_id uuid not null,
 fact_id uuid not null,
 reason_code text not null,
 evidence_id uuid not null,
 primary key (run_id, fact_id),
 foreign key (fact_id) references legal_acts (fact_id) on delete restrict,
 foreign key (run_id, evidence_id) references run_evidence (run_id, evidence_id) on delete restrict,
 check (reason_code in ('OUT_OF_PERIOD','OUT_OF_SCOPE','SUPERSEDED','DUPLICATE','INVALID_AUTHORITY','INSUFFICIENT_EVIDENCE'))
);
-- @module loss
create table adjudication.run_object_dates (
 run_id uuid not null,
 fact_id uuid not null,
 revision_id uuid not null,
 primary key (run_id, fact_id, revision_id),
 foreign key (run_id, fact_id) references run_pc_facts (run_id, fact_id) on delete restrict,
 foreign key (run_id, revision_id) references run_incidents (run_id, revision_id) on delete restrict
);
--@end

--@if reserves
-- @module reserves
create table claim.reserve_denominations (
 reserve_line_id uuid not null,
 currency_code text not null check (btrim(currency_code)<>''),
 primary key (reserve_line_id),
 foreign key (reserve_line_id) references claim_reserve_lines (reserve_line_id) on delete restrict
);
-- @module reserves
create table claim.reserve_batches (
 batch_id uuid not null default uuidv7(),
 claim_id uuid not null,
 submitted_at timestamptz not null,
 submitted_by uuid not null,
 line_count integer not null,
 primary key (batch_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (submitted_by) references parties (party_id) on delete restrict,
 check (line_count>0)
);
-- @module reserves
create table claim.reserve_proposals (
 posting_ref text not null check (btrim(posting_ref)<>''),
 batch_id uuid not null,
 reserve_line_id uuid not null,
 tx_currency text not null check (btrim(tx_currency)<>''),
 tx_amount numeric(22,4) not null,
 primary key (posting_ref),
 foreign key (batch_id) references reserve_batches (batch_id) on delete restrict,
 foreign key (reserve_line_id) references reserve_denominations (reserve_line_id) on delete restrict,
 check (tx_amount<>0 and tx_amount<'NaN'::numeric),
 check (posting_ref=btrim(posting_ref))
);
-- @module reserves
create table claim.reserve_conversions (
 posting_ref text not null check (btrim(posting_ref)<>''),
 leg integer not null,
 rate numeric not null check(rate=trunc(rate,14) and rate<1e14),
 rounding_scale integer not null,
 quoted_at timestamptz not null,
 evidence_id uuid not null,
 primary key (posting_ref, leg),
 foreign key (posting_ref) references reserve_proposals (posting_ref) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (leg in (1,2)),
 check (rate>0 and rate<'NaN'::numeric),
 check (rounding_scale between 0 and 4),
 target_amount numeric(22,4) not null check (target_amount<>0 and target_amount<'NaN'::numeric)
);
-- @module reserves
create table claim.reserve_authorities (
 authority_id uuid not null default uuidv7(),
 claim_id uuid not null,
 approver_id uuid not null,
 valid_from timestamptz not null,
 valid_until timestamptz not null,
 ceiling numeric(22,4) not null,
 evidence_id uuid not null,
 primary key (authority_id),
 foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
 foreign key (approver_id) references parties (party_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
 check (valid_from<valid_until),
 check (ceiling>0 and ceiling<'NaN'::numeric)
);
-- @module reserves
create table claim.reserve_rulings (
 batch_id uuid not null,
 authority_id uuid not null,
 decided_at timestamptz not null,
 approved boolean not null,
 primary key (batch_id),
 foreign key (batch_id) references reserve_batches (batch_id) on delete restrict,
 foreign key (authority_id) references reserve_authorities (authority_id) on delete restrict
);
-- @module reserves
create table claim.reserve_receipts (
 batch_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 received_at timestamptz not null,
 primary key (batch_id),
 unique (receipt_ref),
 foreign key (batch_id) references reserve_rulings (batch_id) on delete restrict
);
--@end

create table adjudication.run_deductibles (
 run_id uuid not null,
 line_no integer not null,
 deductible_id uuid not null,
 primary key (run_id, line_no),
 foreign key (deductible_id) references deductible_accounts (deductible_id) on delete restrict,
 foreign key (run_id, line_no) references calculation_items (run_id, line_no) on delete restrict
);

create table payment.joint_instruments (
 instruction_id uuid not null,
 primary_role_scheme text not null check (primary_role_scheme ~ '^[^[:space:]]+$'),
 primary_role text not null check (btrim(primary_role)<>''),
 instrument_ref text not null check (btrim(instrument_ref)<>''),
 primary key (instruction_id),
 unique (instrument_ref),
 foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict
);

create table payment.instrument_copayees (
 instruction_id uuid not null,
 party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 evidence_id uuid not null,
 primary key (instruction_id, party_id),
 foreign key (instruction_id) references joint_instruments (instruction_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create index ix_identity_reviews_party_id on identity_reviews (party_id);
create index ix_submission_items_submission_id on submission_items (submission_id);
create index ix_item_parties_party_id on item_parties (party_id);
create index ix_incident_parties_party_id on incident_parties (party_id);
create index ix_item_incidents_incident_id on item_incidents (incident_id);
create index ix_incident_links_subsequent_id on incident_links (subsequent_id);
create index ix_functional_findings_incident_party_id on functional_findings (incident_party_id);
create index ix_survival_checks_party_id on survival_checks (party_id);
--@if medical
create index ix_medical_encounters_incident_party_id on medical_encounters (incident_party_id);
create index ix_item_stays_encounter_id on item_stays (encounter_id);
create index ix_procedures_incident_party_id on procedures (incident_party_id);
create index ix_assessments_incident_party_id on assessments (incident_party_id);
create index ix_assessment_results_instrument_code on assessment_results (instrument_scheme, instrument_code, version_code, metric_code);
--@end
create index ix_expense_documents_issuer on expense_documents (issuer_party_id);
--@if medical
create index ix_expense_encounters_encounter_id on expense_encounters (encounter_id);
--@end
create index ix_item_expenses_receipt_ref on item_expenses (receipt_ref, line_no);
create index ix_policy_roles_party_id on policy_roles (party_id);
create index ix_policy_claims_policy_id on policy_claims (policy_id);
create index ix_item_review_units_review_unit_id on item_review_units (review_unit_id);
create index ix_benefit_due_events_party_id on benefit_due_events (party_id);
create index ix_member_eligibility_party_id on member_eligibility (party_id);
create index ix_claim_decisions_prior_decision_id on claim_decisions (prior_decision_id);
--@if reserves
create index ix_claim_reserve_lines_category_code on claim_reserve_lines (category_scheme, category_version, category_code);
create index ix_reserve_movements_reserve_line_id on reserve_movements (reserve_line_id);
--@end
create index ix_decision_deaths_incident_party_id on decision_deaths (incident_party_id, checked_at);
create index ix_decision_causes_revision_id on decision_causes (revision_id, cause_scheme, cause_version, cause_code);
create index ix_decision_findings_finding_id on decision_findings (finding_id);
create index ix_decision_survival_check_id on decision_survival (check_id);
--@if payment_options
create index ix_fund_redemptions_decision_id on fund_redemptions (decision_id);
--@end
create index ix_beneficiary_findings_beneficiary_id on beneficiary_findings (beneficiary_id);
create index ix_installment_survival_check_id on installment_survival (check_id);
create index ix_installment_findings_finding_id on installment_findings (finding_id);
create index ix_benefit_allocations_beneficiary_id on benefit_allocations (beneficiary_id);
create index ix_payouts_payee_id on payouts (payee_id);
create index ix_payout_lines_allocation_id on payout_lines (allocation_id);
--@if loss
create index ix_losses_incident_party_id on losses (incident_party_id);
create index ix_losses_object_id on losses (object_id);
create index ix_item_losses_loss_id on item_losses (loss_id);
create index ix_decision_losses_loss_id on decision_losses (loss_id);
create index ix_liability_shares_party_id on liability_shares (party_id);
--@end
create index ix_coverage_subjects_subject_id on coverage_subjects (subject_id);
create index ix_evidence_records_type_code on evidence_records (type_scheme, type_version, type_code);
create index ix_evidence_records_issuer_party_id on evidence_records (issuer_party_id);
create index ix_identity_review_evidence_evidence_id on identity_review_evidence (evidence_id);
create index ix_item_evidence_evidence_id on item_evidence (evidence_id);
create index ix_death_finding_evidence_evidence_id on death_finding_evidence (evidence_id);
create index ix_functional_finding_evidence_evidence_id on functional_finding_evidence (evidence_id);
create index ix_survival_check_evidence_evidence_id on survival_check_evidence (evidence_id);
--@if medical
create index ix_diagnosis_evidence_evidence_id on diagnosis_evidence (evidence_id);
--@end
create index ix_member_eligibility_evidence_evidence_id on member_eligibility_evidence (evidence_id);
create index ix_beneficiary_finding_evidence_evidence_id on beneficiary_finding_evidence (evidence_id);
--@if loss
create index ix_loss_assessment_evidence_evidence_id on loss_assessment_evidence (evidence_id);
--@end
create index ix_decision_evidence_evidence_id on decision_evidence (evidence_id);
create index ix_review_unit_claimants_party_id on review_unit_claimants (party_id);
create index ix_review_unit_incidents_incident_id on review_unit_incidents (incident_id);
create index ix_claim_calculations_review_unit_id on claim_calculations (review_unit_id);
create index ix_claim_calculations_rule_version_id on claim_calculations (rule_version_id);
create index ix_claim_calculations_snapshot_id on claim_calculations (snapshot_id);
create index ix_run_incidents_revision_id on run_incidents (revision_id);
create index ix_run_evidence_evidence_id on run_evidence (evidence_id);
create index ix_limit_movements_account_ref on limit_movements (account_ref);
create index ix_payment_instructions_payee_id on payment_instructions (payee_id);
create index ix_instruction_lines_allocation_id on instruction_lines (allocation_id);
create index ix_claim_recoveries_review_unit_id on claim_recoveries (review_unit_id);
create index ix_claim_recoveries_counterparty_id on claim_recoveries (counterparty_id);
create index ix_recovery_receipts_recovery_id on recovery_receipts (recovery_id);
create index ix_decision_recoveries_decision_id on decision_recoveries (allocation_decision_id);
create index ix_decision_offsets_decision_id on decision_offsets (allocation_decision_id);
--@if loss
create index ix_review_unit_losses_loss_id on review_unit_losses (loss_id);
--@end
create index ix_review_cases_review_unit_id on review_cases (review_unit_id);
create index ix_review_outcomes_replacement_id on review_outcomes (replacement_id);


create index ix_party_assignments_unit_id on party_assignments (unit_id);
create index ix_group_coverage_units_unit_id on group_coverage_units (unit_id);
create index ix_group_enrollments_insured_id on group_enrollments (insured_id);
create index ix_group_enrollments_member_id on group_enrollments (member_id);
create index ix_enrollment_evidence_evidence_id on enrollment_evidence (evidence_id);
create index ix_run_group_basis_assignment_id on run_group_basis (assignment_id);
create index ix_run_group_basis_enrollment_id on run_group_basis (enrollment_id);
create index ix_claim_unit_assignments_unit_id on claim_unit_assignments (unit_id);
create index ix_coverage_relations_related_coverage_id on coverage_relations (related_coverage_id);
create index ix_coverage_benefits_benefit_code on coverage_benefits (benefit_scheme, benefit_version, benefit_code);
create index ix_benefit_term_applications_modifier_id on benefit_term_applications (modifier_id);
create index ix_benefit_subjects_coverage_id on benefit_subjects (coverage_id, subject_id);
create index ix_rule_product on benefit_rules (product_ref,benefit_scheme, benefit_version, benefit_code);
create index ix_claim_targets_subject_id on claim_targets (subject_id);
create index ix_coverage_assessments_item_id on coverage_assessments (item_id);
create index ix_claim_identities_identity_entry_id on claim_identities (identity_entry_id, reviewed_at);
create index ix_revision_evidence_evidence_id on revision_evidence (evidence_id);
create index ix_review_decisions_decision_id on review_decisions (decision_id);
create index ix_run_expenses_item83 on run_expenses (expense_item_id);
create index ix_run_expenses_rate83 on run_expenses (run_id,rate_evidence_id);
create index ix_run_expenses_receipt_ref on run_expenses (receipt_ref, line_no, split_no);
create index ix_run_limits_account_ref on run_limits (account_ref);
create index ix_prior_source15 on calculation_prior_awards (source_decision_id,run_id);
create index ix_recovery_sources_payment_ref on recovery_sources (payment_ref, allocation_id);
--@if payment_options
create index ix_collection_authorities_evidence_id on collection_authorities (evidence_id);
--@end
create index ix_benefit_occurrences_basis_id on benefit_occurrences (basis_id);
create index ix_benefit_occurrences_coverage_id on benefit_occurrences (coverage_id, benefit_ref, subject_id);
create index ix_claim_item_assignments_item_id on claim_item_assignments (item_id);
create index ix_claim_links_related_id on claim_links (related_id);
create index ix_run_basis_dates_evidence_id on run_basis_dates (evidence_id);
create index ix_run_terms_modifier_id on run_terms (modifier_id);
create index ix_modifier_version on rule_modifiers (modifier_clause_version_id);
create index ix_input_evidence_run_id on input_evidence (run_id, evidence_id);
create index ix_run_identities_identity_entry_id on run_identities (identity_entry_id, reviewed_at);
create index ix_plan_benefits_coverage_id on plan_benefits (coverage_id, benefit_ref);
create index ix_review_evidence_evidence_id on review_evidence (evidence_id);
create index ix_decision_notices_recipient_id on decision_notices (recipient_id);
create index ix_decision_notices_evidence_id on decision_notices (evidence_id);
create index ix_installment_events_evidence_id on installment_events (evidence_id);
--@if payment_options
create index ix_waiver_events_evidence_id on waiver_events (evidence_id);
--@end
create index ix_settlement_authorizations_allocation_id on settlement_authorizations (allocation_id);
create index ix_settlement_authorizations_evidence_id on settlement_authorizations (evidence_id);
--@if payment_options
create index ix_fx_confirmations_evidence_id on fx_confirmations (evidence_id);
--@end
create index ix_limit_scopes_party_id on limit_scopes (party_id);
create index ix_limit_scopes_incident_id on limit_scopes (incident_id);
create index ix_limit_scopes_subject_id on limit_scopes (subject_id);
create index ix_limit_accounts_scope_ref on limit_accounts (scope_ref);
create index ix_coverage_limits_program_ref on coverage_limits (program_ref);
create index ix_review_unit_scopes_program_ref on review_unit_scopes (program_ref);
create index ix_review_unit_scopes_scope_ref on review_unit_scopes (scope_ref);
create index ix_review_unit_scopes_evidence_id on review_unit_scopes (evidence_id);
create index ix_identifier_lookup on party_identifiers (identifier_scheme, identifier_number);

-- 標的及其子型可在同一交易內依序建立，提交時驗證最終狀態。
create view opt_api.incident_windows with (security_invoker=true) as select * from claim.incident_windows offset 0;
--@if loss
create view opt_api.affected_parties with (security_invoker=true) as select * from liability.affected_parties offset 0;
--@else
create view opt_api.affected_parties with (security_invoker=true) as select null::uuid as review_unit_id, null::uuid as incident_party_id where false;
--@end
--@if medical
create view opt_api.assessment_diagnoses with (security_invoker=true) as select * from adjudication.assessment_diagnoses offset 0;
--@else
create view opt_api.assessment_diagnoses with (security_invoker=true) as select null::uuid as determination_id, null::uuid as fact_version_id where false;
--@end
--@if medical
create view opt_api.assessment_observations with (security_invoker=true) as select * from adjudication.assessment_observations offset 0;
--@else
create view opt_api.assessment_observations with (security_invoker=true) as select null::uuid as determination_id, null::uuid as assessment_id, null::text as instrument_scheme, null::text as instrument_code, null::text as version_code, null::text as metric_code where false;
--@end
--@if medical
create view opt_api.assessment_procedures with (security_invoker=true) as select * from adjudication.assessment_procedures offset 0;
--@else
create view opt_api.assessment_procedures with (security_invoker=true) as select null::uuid as determination_id, null::uuid as procedure_id where false;
--@end
--@if medical
create view opt_api.assessments with (security_invoker=true) as select * from medical.assessments offset 0;
--@else
create view opt_api.assessments with (security_invoker=true) as select null::uuid as care_encounter_id, null::uuid as assessment_id, null::uuid as incident_party_id, null::date as assessed_on, null::bigint as lock_version where false;
--@end
create view opt_api.benefit_election_items with (security_invoker=true) as select * from adjudication.benefit_election_items offset 0;
create view opt_api.benefit_elections with (security_invoker=true) as select * from adjudication.benefit_elections offset 0;
--@if medical
create view opt_api.benefit_event_encounters with (security_invoker=true) as select * from adjudication.benefit_event_encounters offset 0;
--@else
create view opt_api.benefit_event_encounters with (security_invoker=true) as select null::uuid as event_group_id, null::uuid as encounter_id where false;
--@end
--@if medical
create view opt_api.benefit_event_procedures with (security_invoker=true) as select * from adjudication.benefit_event_procedures offset 0;
--@else
create view opt_api.benefit_event_procedures with (security_invoker=true) as select null::uuid as event_group_id, null::uuid as procedure_id where false;
--@end
--@if medical
create view opt_api.candidate_results with (security_invoker=true) as select * from adjudication.candidate_results offset 0;
--@else
create view opt_api.candidate_results with (security_invoker=true) as select null::uuid as claim_id, null::uuid as coverage_id, null::text as benefit_ref, null::uuid as procedure_id, null::uuid as review_unit_id, null::text as reason_code, null::timestamptz as reviewed_at, null::text as reviewer_ref where false;
--@end
--@if reserves
create view opt_api.claim_reserve_lines with (security_invoker=true) as select * from claim.claim_reserve_lines offset 0;
--@else
create view opt_api.claim_reserve_lines with (security_invoker=true) as select null::uuid as reserve_line_id, null::uuid as review_unit_id, null::text as category_scheme, null::text as category_version, null::text as category_code where false;
--@end
--@if payment_options
create view opt_api.collection_authorities with (security_invoker=true) as select * from payment.collection_authorities offset 0;
--@else
create view opt_api.collection_authorities with (security_invoker=true) as select null::uuid as instruction_id, null::uuid as allocation_id, null::uuid as evidence_id where false;
--@end
create view opt_api.coordination_shares with (security_invoker=true) as select * from adjudication.coordination_shares offset 0;
--@if loss
create view opt_api.decision_losses with (security_invoker=true) as select * from property.decision_losses offset 0;
--@else
create view opt_api.decision_losses with (security_invoker=true) as select null::uuid as decision_id, null::uuid as loss_id, null::numeric(22,4) as assessed_amount, null::text as liability_mode where false;
--@end
--@if medical
create view opt_api.diagnosis_sources with (security_invoker=true) as select * from medical.diagnosis_sources offset 0;
--@else
create view opt_api.diagnosis_sources with (security_invoker=true) as select null::uuid as fact_version_id, null::uuid as evidence_id where false;
--@end
--@if medical
create view opt_api.diagnosis_versions with (security_invoker=true) as select * from medical.diagnosis_versions offset 0;
--@else
create view opt_api.diagnosis_versions with (security_invoker=true) as select null::uuid as care_encounter_id, null::uuid as fact_version_id, null::text as fact_ref, null::uuid as incident_party_id, null::text as diagnosis_scheme, null::text as diagnosis_version, null::text as diagnosis_code, null::date as confirmed_on, null::timestamptz as recorded_at, null::text as state_code where false;
--@end
create view opt_api.expense_allocations with (security_invoker=true) as select * from evidence.expense_allocations offset 0;
--@if payment_options
create view opt_api.fx_confirmations with (security_invoker=true) as select * from payment.fx_confirmations offset 0;
--@else
create view opt_api.fx_confirmations with (security_invoker=true) as select null::uuid as instruction_id, null::numeric as rate, null::integer as rounding_scale, null::uuid as evidence_id where false;
--@end
create view opt_api.item_expenses with (security_invoker=true) as select * from evidence.item_expenses offset 0;
--@if loss
create view opt_api.liability_shares with (security_invoker=true) as select * from liability.liability_shares offset 0;
--@else
create view opt_api.liability_shares with (security_invoker=true) as select null::uuid as decision_id, null::uuid as loss_id, null::uuid as party_id, null::numeric(16,6) as share_ratio where false;
--@end
create view opt_api.limit_hold_events with (security_invoker=true) as select * from adjudication.limit_hold_events offset 0;
create view opt_api.limit_holds with (security_invoker=true) as select * from adjudication.limit_holds offset 0;
--@if medical
create view opt_api.medical_encounters with (security_invoker=true) as select * from medical.medical_encounters offset 0;
--@else
create view opt_api.medical_encounters with (security_invoker=true) as select null::uuid as encounter_id, null::uuid as incident_party_id, null::text as encounter_type, null::text as facility_ref, null::date as started_on, null::date as ended_on, null::bigint as lock_version where false;
--@end
create view opt_api.expense_documents with (security_invoker=true) as select * from evidence.expense_documents offset 0;
create view opt_api.member_eligibility with (security_invoker=true) as select * from claim.member_eligibility offset 0;
--@if payment_options
create view opt_api.offset_applications with (security_invoker=true) as select * from settlement.offset_applications offset 0;
--@else
create view opt_api.offset_applications with (security_invoker=true) as select null::uuid as allocation_id, null::text as adjustment_ref, null::uuid as debt_id, null::date as effective_on where false;
--@end
--@if payment_options
create view opt_api.offset_debts with (security_invoker=true) as select * from settlement.offset_debts offset 0;
--@else
create view opt_api.offset_debts with (security_invoker=true) as select null::uuid as debt_id, null::uuid as debtor_id, null::text as debt_ref, null::text as debt_kind, null::text as currency_code, null::numeric(22,4) as amount, null::uuid as evidence_id where false;
--@end
create view opt_api.other_insurance_coverages with (security_invoker=true) as select * from adjudication.other_insurance_coverages offset 0;
create view opt_api.other_insurance_payments with (security_invoker=true) as select * from adjudication.other_insurance_payments offset 0;
create view opt_api.other_payment_evidence with (security_invoker=true) as select * from adjudication.other_payment_evidence offset 0;
create view opt_api.other_payment_expenses with (security_invoker=true) as select * from adjudication.other_payment_expenses offset 0;
--@if payment_options
create view opt_api.premium_waivers with (security_invoker=true) as select * from entitlement.premium_waivers offset 0;
--@else
create view opt_api.premium_waivers with (security_invoker=true) as select null::uuid as benefit_id, null::text as premium_ref, null::date as starts_on, null::date as ends_before where false;
--@end
--@if loss
create view opt_api.priority_settlements with (security_invoker=true) as select * from liability.priority_settlements offset 0;
--@else
create view opt_api.priority_settlements with (security_invoker=true) as select null::uuid as allocation_decision_id, null::uuid as interest_id, null::integer as priority_no, null::numeric(22,4) as outstanding, null::numeric(22,4) as allocated, null::uuid as evidence_id where false;
--@end
--@if medical
create view opt_api.procedures with (security_invoker=true) as select * from medical.procedures offset 0;
--@else
create view opt_api.procedures with (security_invoker=true) as select null::uuid as procedure_id, null::uuid as incident_party_id, null::text as procedure_scheme, null::text as procedure_version, null::text as procedure_code, null::date as performed_on, null::bigint as lock_version where false;
--@end
--@if medical
create view opt_api.expense_encounters with (security_invoker=true) as select * from medical.expense_encounters offset 0;
--@else
create view opt_api.expense_encounters with (security_invoker=true) as select null::text as receipt_ref, null::integer as line_no, null::integer as split_no, null::uuid as encounter_id where false;
--@end
create view opt_api.expense_lines with (security_invoker=true) as select * from evidence.expense_lines offset 0;
--@if reserves
create view opt_api.reserve_movements with (security_invoker=true) as select * from claim.reserve_movements offset 0;
--@else
create view opt_api.reserve_movements with (security_invoker=true) as select null::text as posting_ref, null::uuid as reserve_line_id, null::date as posted_on, null::numeric(22,4) as delta_amount where false;
--@end
--@if reserves
create view opt_api.reserve_reversals with (security_invoker=true) as select * from claim.reserve_reversals offset 0;
--@else
create view opt_api.reserve_reversals with (security_invoker=true) as select null::text as original_ref, null::text as reversing_ref where false;
--@end
--@if medical
create view opt_api.review_candidates with (security_invoker=true) as select * from adjudication.review_candidates offset 0;
--@else
create view opt_api.review_candidates with (security_invoker=true) as select null::uuid as claim_id, null::uuid as coverage_id, null::text as benefit_ref, null::uuid as procedure_id, null::uuid as evidence_id where false;
--@end
--@if loss
create view opt_api.review_unit_losses with (security_invoker=true) as select * from property.review_unit_losses offset 0;
--@else
create view opt_api.review_unit_losses with (security_invoker=true) as select null::uuid as review_unit_id, null::uuid as loss_id where false;
--@end
create view opt_api.run_coverage_clocks with (security_invoker=true) as select * from adjudication.run_coverage_clocks offset 0;
create view opt_api.run_elections with (security_invoker=true) as select * from adjudication.run_elections offset 0;
create view opt_api.run_expenses with (security_invoker=true) as select * from adjudication.run_expenses offset 0;
create view opt_api.run_other_payments with (security_invoker=true) as select * from adjudication.run_other_payments offset 0;
--@if loss
create view opt_api.security_interests with (security_invoker=true) as select * from liability.security_interests offset 0;
--@else
create view opt_api.security_interests with (security_invoker=true) as select null::uuid as interest_id, null::uuid as subject_id, null::uuid as creditor_id, null::uuid as debtor_id, null::uuid as evidence_id where false;
--@end
--@if payment_options
create view opt_api.waiver_events with (security_invoker=true) as select * from entitlement.waiver_events offset 0;
--@else
create view opt_api.waiver_events with (security_invoker=true) as select null::uuid as benefit_id, null::text as premium_ref, null::date as starts_on, null::date as effective_on, null::text as state_code, null::uuid as evidence_id where false;
--@end
create view v_coverage_rules with (security_invoker=true) as
select b.coverage_id,b.benefit_ref,r.rule_version_id,r.clause_version_id,r.expense_limited
from coverage_benefits b join policy_coverages p using(coverage_id)
join clause_versions v on v.clause_id=b.clause_id
join benefit_rules r on r.clause_version_id=v.clause_version_id
 and r.product_ref=p.product_ref and (r.benefit_scheme,r.benefit_version,r.benefit_code)=(b.benefit_scheme,b.benefit_version,b.benefit_code);

create view v_allocation_versions with (security_invoker=true) as
select a.*,d.run_id,d.cash_entitlement,d.decision_code
from allocation_decisions a join claim_decisions d on d.decision_id=a.claim_decision_id;
create view v_allocation_delta with (security_invoker=true) as
select d.allocation_decision_id, r.review_unit_id,
    coalesce(d.cash_entitlement,0) - coalesce(p.cash_entitlement,0) as delta_amount
from v_allocation_versions d join claim_calculations r using(run_id)
left join v_allocation_versions p on p.allocation_decision_id=d.prior_allocation_decision_id;
create function check_subject_subtype() returns trigger
language plpgsql set search_path from current as $$
declare
 k uuid;
 kind text;
 actual text;
 n integer;
begin
  if tg_op = 'UPDATE' then
    if new.subject_id <> old.subject_id then
      raise exception 'Subject key is immutable';
    end if;
  end if;
  if tg_op = 'DELETE' then
    k := old.subject_id;
  else
    k := new.subject_id;
  end if;
  select subject_type into kind from insured_subjects where subject_id = k for update;
  if not found then
    return null;
  end if;
  select count(*), min(x.kind) into n, actual
  from (
    select 'PARTY'::text as kind from subject_parties where subject_id = k
    union all select 'PROPERTY' from subject_properties where subject_id = k
    union all select 'LIABILITY' from subject_liabilities where subject_id = k
    union all select 'INTEREST' from subject_interests where subject_id = k
    union all select 'GROUP' from subject_groups where subject_id = k
  ) x;
  if n <> 1 or actual is distinct from kind then
    raise exception 'Subject % requires exactly one subtype matching %', k, kind;
  end if;
  return null;
end;
$$;

create constraint trigger ck_insured_subjects_kind
after insert or update or delete on insured_subjects
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_parties_kind
after insert or update or delete on subject_parties
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_properties_kind
after insert or update or delete on subject_properties
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_liabilities_kind
after insert or update or delete on subject_liabilities
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_interests_kind
after insert or update or delete on subject_interests
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_groups_kind
after insert or update or delete on subject_groups
deferrable initially deferred
for each row execute function check_subject_subtype();

-- 案件與承保項目固定所屬保單。
create function prevent_policy_move() returns trigger
language plpgsql set search_path from current as $$
begin
  if new.policy_id is distinct from old.policy_id or
    (to_jsonb(new)->>'currency_code') is distinct from (to_jsonb(old)->>'currency_code') then
    raise exception 'Policy and claim currency cannot be reassigned';
  end if;
  return new;
end;
$$;

create trigger fix_claim_policy before update on policy_claims
for each row execute function prevent_policy_move();

create trigger fix_coverage_policy before update on policy_coverages
for each row execute function prevent_policy_move();

create function check_review_unit_policy() returns trigger
language plpgsql set search_path from current as $$
begin
  if not exists (
    select 1 from policy_claims c
    join policy_coverages g on g.policy_id = c.policy_id
    where c.claim_id = new.claim_id and g.coverage_id = new.coverage_id
     and exists(select 1 from claim_targets ct where ct.claim_id=c.claim_id and ct.subject_id=new.subject_id)
    for key share of c, g
  ) then
    raise exception 'Coverage and claim must use the same policy';
  end if;
  return new;
end;
$$;

create trigger ck_review_unit_policy before insert or update on claim_review_units
for each row execute function check_review_unit_policy();

-- 組織與自然人沿用相同的主體鍵，型別建立後不可互換。
create function validate_party_subtype() returns trigger
language plpgsql set search_path from current as $$
begin
  if tg_table_name = 'parties' then
    if new.party_kind is distinct from old.party_kind then
      raise exception 'Party kind is immutable';
    end if;
  else
    if not exists (select 1 from parties p where p.party_id = new.party_id
            and p.party_kind = tg_argv[0]) then
      raise exception 'Incompatible party kind for %', tg_table_name;
    end if;
  end if;
  return new;
end;
$$;

create trigger fix_party_kind before update of party_kind on parties
for each row execute function validate_party_subtype();
create trigger require_org before insert on organizations
for each row execute function validate_party_subtype('ORG');
create trigger require_person before insert or update of party_id on persons
for each row execute function validate_party_subtype('PERSON');

-- 同一組織才能建立內部直接上下級，跨法人關係另依契約角色處理。


-- 按事件日和資料截止時間回查，先選各期間當時最新的記載，再判定是否有效。
create function run_day(rid uuid, purpose_code text) returns date language sql stable set search_path from current as $$
  select coalesce((select x.basis_on from run_basis_dates x
          where x.run_id=rid and x.purpose=purpose_code),r.basis_on)
  from claim_calculations r where r.run_id=rid
$$;

create function claim.vet83(batch uuid,subject_key uuid,party_key uuid,kind text,fact_key uuid)
returns boolean language plpgsql stable set search_path from current as $$
begin
--@if medical loss
-- BEGIN OBJECT15
 return exists(select 1 from run_fact_changes r join h_medical_encounters m using(change_id)
  join encounter_objects o using(change_id) join run_evidence ev on ev.run_id=r.run_id and ev.evidence_id=o.evidence_id
  where r.run_id=batch and o.subject_id=subject_key and m.incident_party_id=party_key and m.encounter_type='VETERINARY'
   and ((kind='E' and m.encounter_id=fact_key)
    or (kind='D' and exists(select 1 from diagnosis_versions v where v.fact_version_id=fact_key
      and v.care_encounter_id=m.encounter_id and v.incident_party_id=party_key))
    or (kind='A' and exists(select 1 from run_fact_changes q join h_assessments v using(change_id)
      where q.run_id=batch and v.assessment_id=fact_key and v.care_encounter_id=m.encounter_id and v.incident_party_id=party_key))
    or (kind='P' and exists(select 1 from run_fact_changes q join h_procedures v using(change_id)
      join procedure_encounters pc using(change_id) join procedure_sessions ps using(session_id)
      where q.run_id=batch and v.procedure_id=fact_key and v.incident_party_id=party_key and ps.encounter_id=m.encounter_id))));
-- END OBJECT15
--@end
 return false;
end;
$$;

create function insured_person(eid uuid) returns uuid language sql stable set search_path from current as $$
  select coalesce(p.party_id,m.party_id) from claim_review_units e left join subject_parties p using(subject_id)
  left join opt_api.member_eligibility m using(review_unit_id) where e.review_unit_id=eid
$$;

create function freeze_basis() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='run_basis_dates' then
    if new.purpose='GROUP' and exists(select 1 from run_group_basis where run_id=new.run_id) then
      raise exception 'Set group day before enrollment selection';
    end if;
  elsif exists(select 1 from claim_calculations r where r.review_unit_id=new.review_unit_id) or exists(select 1 from review_unit_scopes where review_unit_id=new.review_unit_id) then
    raise exception 'Use a new responsibility for changed facts';
  end if;
  return new;
end;
$$;

create unique index uq_basis_single on run_basis_dates (run_id, purpose) where purpose in ('GROUP','COVERAGE','ASSESSMENT','AMOUNT','CLAUSE');

create function check_group_basis() returns trigger
language plpgsql set search_path from current as $$
begin
    if new.exclusion_code is not null then return new; end if;
  if not exists (
    select 1
    from claim_calculations r
    join claim_review_units x on x.review_unit_id = r.review_unit_id
    join group_enrollments e on e.enrollment_id = new.enrollment_id
                and e.coverage_id = x.coverage_id
    join party_assignments a on a.assignment_id = new.assignment_id
                 and a.party_id = e.member_id
    join group_coverage_units u on u.coverage_id = e.coverage_id and u.unit_id = a.unit_id
    join insured_subjects s on s.subject_id = x.subject_id
    left join subject_parties sp on sp.subject_id = s.subject_id
    left join opt_api.member_eligibility me on me.review_unit_id = x.review_unit_id
    where r.run_id = new.run_id
     and ((s.subject_type = 'PARTY' and sp.party_id = e.insured_id)
      or (s.subject_type = 'GROUP' and me.party_id = e.insured_id
        and (me.covered_from is null or me.covered_from <= run_day(r.run_id,'GROUP'))
        and (me.covered_until is null or run_day(r.run_id,'GROUP') < me.covered_until)))
     and a.recorded_at <= r.knowledge_at and e.recorded_at <= r.knowledge_at
     and a.valid_from <= run_day(r.run_id,'GROUP') and (a.valid_until is null or run_day(r.run_id,'GROUP') < a.valid_until)
     and e.valid_from <= run_day(r.run_id,'GROUP') and (e.valid_until is null or run_day(r.run_id,'GROUP') < e.valid_until)
     and not exists (
      select 1 from party_assignments b
      where b.party_id = a.party_id and b.unit_id = a.unit_id
       and b.assignment_scheme = a.assignment_scheme and b.assignment_code = a.assignment_code and b.valid_from = a.valid_from
       and b.recorded_at > a.recorded_at and b.recorded_at <= r.knowledge_at
     )
     and not exists (
      select 1 from group_enrollments c
      where c.coverage_id = e.coverage_id and c.insured_id = e.insured_id
       and c.member_id = e.member_id and c.valid_from = e.valid_from
       and c.recorded_at > e.recorded_at and c.recorded_at <= r.knowledge_at
     )
  ) then
    raise exception 'Invalid enrollment, insured, assignment or unit plan at calculation cutoff';
  end if;
  return new;
end;
$$;

create trigger validate_group_basis before insert on run_group_basis
for each row execute function check_group_basis();

-- 一套列寫入規則。呼叫端須同時帶入原版次作為更新條件。
create function enforce_row_write_mode() returns trigger
language plpgsql set search_path from current as $$
begin
  if tg_argv[0] = 'VERSIONED' then
    if tg_op = 'INSERT' then
      if new.lock_version is distinct from 1::bigint then
        raise exception 'Initial lock_version must be 1 on %', tg_table_name;
      end if;
      return new;
    elsif tg_op = 'UPDATE' then
      if new.lock_version is distinct from old.lock_version + 1 then
        raise exception 'Expected next lock_version on %', tg_table_name;
      end if;
      return new;
    end if;
  end if;
  raise exception '% is not allowed on %', tg_op, tg_table_name;
end;
$$;

-- 已領用的理算版本不可重新解釋。
create function validate_claim_chain() returns trigger
language plpgsql set search_path from current as $$
begin
  if tg_table_name = 'claim_calculations' then
    if not exists (select 1 from calculation_rule_versions r
     where r.rule_version_id = new.rule_version_id
      and r.recorded_at <= new.knowledge_at
      and r.valid_from <= new.basis_on
      and (r.valid_until is null or r.valid_until > new.basis_on)) then
      raise exception 'Rule unavailable at the selected dates';
    end if;
  elsif tg_table_name = 'run_incidents' then
    if not exists (
      select 1 from claim_calculations r
      join review_unit_incidents e on e.review_unit_id = r.review_unit_id
      join incident_revisions v on v.incident_id = e.incident_id
      join revision_evidence src on src.revision_id=v.revision_id
      join evidence_records s on s.evidence_id=src.evidence_id
      where r.run_id = new.run_id and v.revision_id = new.revision_id
       and s.received_at <= v.recorded_at and v.recorded_at <= r.knowledge_at
       and not exists (select 1 from incident_revisions later
         where later.incident_id = v.incident_id and later.recorded_at > v.recorded_at
          and later.recorded_at <= r.knowledge_at)
    ) then
      raise exception 'Incident version outside claim review unit or knowledge time';
    end if;
  elsif tg_table_name = 'run_evidence' then
    if not exists (select 1 from claim_calculations r join evidence_records e
       on e.received_at <= r.knowledge_at
       where r.run_id = new.run_id and e.evidence_id = new.evidence_id) then
      raise exception 'Evidence unavailable at calculation cutoff';
    end if;
  elsif tg_table_name = 'claim_decisions' then
    if not exists (select 1 from claim_calculations r where r.run_id = new.run_id
            and r.calculated_at <= new.decided_at) then
      raise exception 'Decision predates its run';
    end if;
  elsif tg_table_name = 'awarded_benefits' then
    if not exists (select 1 from v_allocation_versions d where d.allocation_decision_id = new.allocation_decision_id
             and d.decision_code in ('APPROVED','PARTIAL')) then
      raise exception 'No benefit allowed for this decision';
    end if;
  elsif tg_table_name in ('premium_waivers','benefit_installments') then
    if not exists (select 1 from awarded_benefits b where b.benefit_id = new.benefit_id
      and b.benefit_kind = case when tg_table_name = 'premium_waivers' then 'WAIVER' else 'CASH' end) then
      raise exception 'Incompatible benefit kind';
    end if;
  elsif tg_table_name = 'benefit_allocations' then
    if not exists (select 1 from benefit_installments i join awarded_benefits b using (benefit_id)
       join beneficiary_findings f on f.allocation_decision_id = b.allocation_decision_id
       where i.installment_id = new.installment_id and f.beneficiary_id = new.beneficiary_id
        and f.result_code = 'ELIGIBLE') then
      raise exception 'Beneficiary not eligible for this decision';
    end if;
  elsif tg_table_name = 'reserve_reversals' then
    if not exists (select 1 from opt_api.reserve_movements a
      join opt_api.reserve_movements b on a.reserve_line_id = b.reserve_line_id
      where a.posting_ref = new.original_ref and b.posting_ref = new.reversing_ref
       and a.delta_amount = -b.delta_amount and a.posted_on <= b.posted_on) then
      raise exception 'Invalid reserve reversal';
    end if;
  elsif tg_table_name = 'payout_lines' then
    if not exists (select 1 from payouts p join instruction_lines l using (instruction_id)
     where p.payment_ref = new.payment_ref and l.allocation_id = new.allocation_id
      and l.reserved_amount = new.settled_amount) then
      raise exception 'Payment does not match instruction allocation';
    end if;
  elsif tg_table_name = 'payout_reversals' then
    if not exists (select 1 from payouts p where p.payment_ref = new.payment_ref
             and p.paid_on <= new.reversed_on) then
      raise exception 'Invalid payment reversal date';
    end if;
  end if;
  return new;
end;
$$;

create trigger validate before insert on claim_calculations
for each row execute function validate_claim_chain();

create trigger validate before insert on run_incidents
for each row execute function validate_claim_chain();

create trigger validate before insert on run_evidence
for each row execute function validate_claim_chain();

create trigger validate before insert on claim_decisions
for each row execute function validate_claim_chain();

create trigger validate before insert on awarded_benefits
for each row execute function validate_claim_chain();

--@if payment_options
create trigger validate before insert on premium_waivers
for each row execute function validate_claim_chain();
--@end

create trigger validate before insert on benefit_installments
for each row execute function validate_claim_chain();

create trigger validate before insert on benefit_allocations
for each row execute function validate_claim_chain();

--@if reserves
create trigger validate before insert on reserve_reversals
for each row execute function validate_claim_chain();
--@end

create trigger validate before insert on payout_lines
for each row execute function validate_claim_chain();

create trigger validate before insert on payout_reversals
for each row execute function validate_claim_chain();

create view v_calculation_totals with (security_invoker=true) as
select r.run_id, x.line_total, coalesce(y.manual_total,0) as manual_total,
    r.suggested_amount
from claim_calculations r
left join (select run_id, sum(amount) as line_total from calculation_items group by run_id) x using (run_id)
left join (select run_id, sum(delta_amount) as manual_total from calculation_adjustments group by run_id) y using (run_id);

create view v_incident_history with (security_invoker=true) as
select revision_id, incident_id, effective_on, recorded_at,
    lead(recorded_at) over (partition by incident_id order by recorded_at) as known_until
from incident_revisions;

-- 26r 銀行逐次退匯 · payment_returns　銀行退匯憑證
create table payment.payment_returns (
  return_id uuid not null default uuidv7(),
  payment_ref text not null check (btrim(payment_ref)<>''),
  return_ref text not null check (btrim(return_ref)<>''),
  returned_on date not null,
  returned_amount numeric(22,4) not null,
  primary key (return_id),
  unique (return_ref),
  foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
  check (isfinite(returned_on) and returned_amount>0 and returned_amount<'NaN'::numeric)
);

-- 26r 銀行逐次退匯 · payment_return_lines　退匯分配明細
create table payment.payment_return_lines (
  return_id uuid not null,
  allocation_id uuid not null,
  principal numeric(22,4) not null,
  interest numeric(22,4) not null,
  primary key (return_id, allocation_id),
  foreign key (return_id) references payment_returns (return_id) on delete restrict,
  foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
  check (principal>=0 and interest>=0 and principal+interest>0 and principal+interest<'NaN'::numeric)
);


create index ix_returns_payment15 on payment_returns (payment_ref);
create view v_payment_parts with (security_invoker=true) as
with base as (
 select l.payment_ref,l.allocation_id,p.paid_on,l.settled_amount-i.interest_amount principal_paid,
 i.interest_amount interest_paid,r.reversed_on
 from payout_lines l join payouts p using(payment_ref)
 join instruction_lines i on i.instruction_id=p.instruction_id and i.allocation_id=l.allocation_id
 left join payout_reversals r using(payment_ref)
), slices as (
 select h.payment_ref,t.allocation_id,h.returned_on,t.principal,t.interest
 from payment_returns h join payment_return_lines t using(return_id))
select b.payment_ref,b.allocation_id,b.paid_on,b.principal_paid-coalesce(s.principal,0) principal_paid,
 b.interest_paid-coalesce(s.interest,0) interest_paid,b.reversed_on
from base b left join (select payment_ref,allocation_id,sum(principal) principal,sum(interest) interest
 from slices group by payment_ref,allocation_id) s using(payment_ref,allocation_id)
union all select b.payment_ref,b.allocation_id,b.paid_on,s.principal,s.interest,s.returned_on
 from base b join slices s using(payment_ref,allocation_id);

create view v_allocation_posted with (security_invoker=true) as
with parts as (
 select a.allocation_id,
 a.principal+coalesce(sum(j.amount) filter(where j.adjustment_code<>'INTEREST'),0) as principal_due,
 coalesce(sum(j.amount) filter(where j.adjustment_code='INTEREST'),0) as interest_due
 from benefit_allocations a left join settlement_adjustments j using(allocation_id) group by a.allocation_id,a.principal
), remaining as (
 select x.*,coalesce(y.principal_paid,0) as principal_paid,
 coalesce(y.interest_paid,0)-coalesce(t.returned,0) as net_interest_paid
 from parts x left join (select allocation_id,sum(principal_paid) principal_paid,sum(interest_paid) interest_paid
 from v_payment_parts where reversed_on is null group by allocation_id) y using(allocation_id)
 left join (select allocation_id,sum(amount) returned from interest_returns group by allocation_id) t using(allocation_id)
)
select *,principal_due+interest_due payable,principal_paid+net_interest_paid paid,
 principal_due-principal_paid as principal_open,greatest(interest_due-net_interest_paid,0) interest_open,
 greatest(net_interest_paid-interest_due,0) interest_receivable,
 principal_due-principal_paid+greatest(interest_due-net_interest_paid,0) outstanding from remaining;

-- 涉及跨列判斷的交易一律使用 SERIALIZABLE，40001 由呼叫端整筆重試。
create function require_serializable() returns trigger language plpgsql set search_path from current as $$
begin
  if current_setting('transaction_isolation') <> 'serializable' then
    raise exception 'Serializable transaction required for %', tg_table_name;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

create unique index uq_decision_successor on claim_decisions(prior_decision_id)
where prior_decision_id is not null;

create function guard_run() returns trigger language plpgsql set search_path from current as $$
declare
 target uuid;
 prior uuid;
 prior_time timestamptz;
 scope_code text;
begin
  if tg_table_name = 'claim_review_units' then
    if exists (select 1 from claim_calculations where review_unit_id = old.review_unit_id)
      and (to_jsonb(new) - 'lock_version') is distinct from (to_jsonb(old) - 'lock_version') then
      raise exception 'Claim review unit already used';
    end if;
    return new;
  elsif tg_table_name in ('review_unit_claimants','review_unit_incidents') then
    target := case when tg_op = 'DELETE' then old.review_unit_id else new.review_unit_id end;
    if exists (select 1 from claim_calculations where review_unit_id = target) then
      raise exception 'Claim review unit associations frozen';
    end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_table_name <> 'claim_decisions' then
    if tg_table_name='calculation_inputs' then
      if not exists (
        select from claim_calculations r join product.rule_benefit_inputs i using(rule_version_id)
        where r.run_id=new.run_id and i.input_code=new.input_code
          and ((i.criterion_ref is null and new.numeric_input is not null)
            or exists (select from product.criterion_outcomes o
                       where (o.criterion_ref,o.result_code)=(i.criterion_ref,new.coded_input))))
      then raise exception 'Invalid calculation input for rule criterion'; end if;
    end if;
    if tg_table_name='run_reviews' then
      if new.step_no<>(select coalesce(max(step_no),0)+1 from run_reviews where run_id=new.run_id)
       or exists(select 1 from run_reviews where run_id=new.run_id and reviewed_at>new.reviewed_at) then
        raise exception 'Invalid review sequence';
      end if;
    elsif exists(select 1 from run_reviews where run_id=new.run_id and result_code='AUTHORIZED') then
      raise exception 'Calculation already authorized';
    end if;
    if exists (select 1 from claim_decisions where run_id = new.run_id) then
      raise exception 'Run already decided';
    end if;
    return new;
  end if;
  select e.review_unit_id, c.coverage_scope into strict target,scope_code
  from claim_calculations r join claim_review_units e using(review_unit_id)
  join policy_coverages c using(coverage_id) where r.run_id = new.run_id;
  if (select count(*) from run_group_basis g
    where g.run_id=new.run_id) <> (case when scope_code='GROUP' then 1 else 0 end) then
    raise exception 'Coverage and group basis disagree';
  end if;
  select d.decision_id,d.decided_at into prior,prior_time
  from claim_decisions d join claim_calculations r using(run_id)
  where r.review_unit_id = target order by d.decided_at desc limit 1;
  if prior is not null and not exists(select 1 from decision_seals where decision_id=prior) then
    raise exception 'Unsealed prior determination';
  end if;
  if new.prior_decision_id is distinct from prior or new.decided_at <= prior_time
    or new.prior_decision_id = new.decision_id then
    raise exception 'Invalid predecessor or decision time';
  end if;
  return new;
end;
$$;

create view v_assessments with (security_invoker=true) as
select a.*,c.review_unit_id,c.criterion_ref,c.assessment_ref
from benefit_eligibility_assessments a join assessment_cases c using(assessment_case_id);

create unique index uq_withdrawn_assessment on assessment_relations(previous_id)
where relation_type in ('CORRECTION','REVOCATION');
create index ix_assessment_history on benefit_eligibility_assessments(assessment_case_id,effective_on,assessed_at);

create view v_required_accounts with (security_invoker=true) as
select distinct r.run_id,s.program_ref,a.account_ref
from claim_calculations r join claim_review_units e using(review_unit_id)
join coverage_limits c on c.coverage_id=e.coverage_id and c.benefit_ref=e.benefit_ref
join review_unit_scopes s on s.review_unit_id=e.review_unit_id and s.program_ref=c.program_ref
join limit_bases b on b.run_id=r.run_id and b.program_ref=c.program_ref
join limit_accounts a on a.program_ref=s.program_ref and a.scope_ref=s.scope_ref
  and b.basis_on>=a.valid_from and b.basis_on<a.valid_until;

create view v_required_movements with (security_invoker=true) as
select decision_id,account_ref,sum(qty) as required_delta from (
  select d.decision_id,j.account_ref,j.target_usage as qty from claim_decisions d join run_limits j using(run_id)
  union all
  select d.decision_id,j.account_ref,-j.target_usage from claim_decisions d
  join claim_decisions p on p.decision_id=d.prior_decision_id join run_limits j on j.run_id=p.run_id
) u group by decision_id,account_ref;

create function check_limits() returns trigger language plpgsql set search_path from current as $$
declare
 target uuid;
 selected_run uuid;
 curr text;
 award numeric;
begin
  if tg_table_name='decision_recoveries' then
    if not exists(select 1 from claim_recoveries x join v_allocation_versions d on d.allocation_decision_id=new.allocation_decision_id
      where x.recovery_id=new.recovery_id and x.review_unit_id=(select review_unit_id from claim_calculations where run_id=d.run_id) and x.recovery_kind='OVERPAYMENT'
      and d.prior_allocation_decision_id is not null) then raise exception 'Wrong recovery basis'; end if;
    return null;
  end if;
  select r.review_unit_id,r.run_id,c.currency_code,coalesce(d.cash_entitlement,0)
  into strict target,selected_run,curr,award
  from claim_decisions d join claim_calculations r using(run_id)
  join claim_review_units e using(review_unit_id) join policy_claims c using(claim_id)
  where d.decision_id=new.decision_id;
  if exists(select 1 from claim_review_units e join coverage_limits z using(coverage_id,benefit_ref)
    join limit_programs p using(program_ref)
    where e.review_unit_id=target and (
     (p.unit_code='AMOUNT' and p.currency_code<>curr)
     or not exists(select 1 from v_required_accounts v where v.run_id=selected_run and v.program_ref=p.program_ref)
     or exists(select 1 from limit_bases b where b.run_id=selected_run and b.program_ref=p.program_ref
      and not exists(select 1 from v_required_accounts v join limit_accounts a using(account_ref)
        where v.run_id=selected_run and v.program_ref=p.program_ref
         and b.basis_on>=a.valid_from and b.basis_on<a.valid_until))
     or (p.mode_code='NET' and (select sum(j.target_usage) from run_limits j join limit_accounts a using(account_ref)
      where j.run_id=selected_run and a.program_ref=p.program_ref) is distinct from award)
    )) then raise exception 'Missing scope, period or unreconciled amount'; end if;
  if exists(select 1 from limit_bases h join evidence_records f using(evidence_id)
    join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
    where h.run_id=selected_run and (f.received_at>r.knowledge_at or not exists(
    select 1 from coverage_limits c where c.coverage_id=e.coverage_id and c.benefit_ref=e.benefit_ref and c.program_ref=h.program_ref)))
    or exists(select 1 from run_limits j join limit_accounts z using(account_ref)
    where j.run_id=selected_run and j.target_usage is distinct from
    (select sum(h.usage_qty) from limit_bases h where h.run_id=j.run_id and h.program_ref=z.program_ref
    and h.basis_on>=z.valid_from and h.basis_on<z.valid_until))
    then raise exception 'Limit source period mismatch'; end if;
  if exists(select 1 from (select account_ref from v_required_accounts where run_id=selected_run) v
    full join (select account_ref from run_limits where run_id=selected_run) j using(account_ref)
    where v.account_ref is null or j.account_ref is null)
    or exists(select 1 from run_limits j join limit_accounts a using(account_ref) join limit_programs p using(program_ref)
     where j.run_id=selected_run and ((p.unit_code='COUNT' and j.target_usage<>trunc(j.target_usage))
      or (j.target_usage<>0 and exists(select 1 from claim_decisions where decision_id=new.decision_id and decision_code='DENIED')))) then
    raise exception 'Invalid target usage';
  end if;
  if exists(select 1 from (select * from v_required_movements where decision_id=new.decision_id) v
    full join (select * from limit_movements where decision_id=new.decision_id) m using(account_ref)
    where v.required_delta is distinct from m.delta_amount) then
    raise exception 'Post each account difference, including released periods';
  end if;
  if exists(select 1 from v_required_movements v join limit_accounts a using(account_ref)
    cross join lateral (select sum(m.delta_amount) used from limit_movements m
              where m.account_ref=a.account_ref) x
    where v.decision_id=new.decision_id and (x.used<0 or x.used>a.ceiling)) then
    raise exception 'Limit outside allowed range';
  end if;
  return null;
end;
$$;

create function validate_period() returns trigger language plpgsql set search_path from current as $$
begin
  if exists (select 1 from benefit_eligibility_periods p where p.run_id = new.run_id
    and daterange(p.valid_from,p.valid_until,'[)') && daterange(new.valid_from,new.valid_until,'[)')) then
    raise exception 'Overlapping eligibility';
  end if;
  return new;
end;
$$;
create trigger period_overlap before insert on benefit_eligibility_periods
for each row execute function validate_period();

create function check_due_period() returns trigger language plpgsql set search_path from current as $$
declare
 rid uuid;
begin
  select d.run_id into strict rid from awarded_benefits b join v_allocation_versions d using(allocation_decision_id)
  where b.benefit_id = new.benefit_id;
  if exists(select 1 from benefit_eligibility_periods where run_id=rid)
    and (new.entitlement_on is null or not exists(select 1 from benefit_eligibility_periods where run_id=rid
     and state_code <> 'SUSPENDED' and daterange(valid_from,valid_until,'[)') @> new.entitlement_on)) then
    raise exception 'Installment outside eligible period';
  end if;
  return new;
end;
$$;
create trigger eligible_due before insert on benefit_installments
for each row execute function check_due_period();

create view v_decision_delta with (security_invoker=true) as
select d.decision_id, r.review_unit_id,
    coalesce(d.cash_entitlement,0) - coalesce(p.cash_entitlement,0) as delta_amount
from claim_decisions d join claim_calculations r using(run_id)
left join claim_decisions p on p.decision_id=d.prior_decision_id;

create function reconcile_decision() returns trigger language plpgsql set search_path from current as $$
declare
 did uuid;
 target uuid;
 delta numeric;
 raised numeric;
 cut numeric;
 debt numeric;
begin
  if tg_table_name = 'benefit_installments' then
    select allocation_decision_id into strict did from awarded_benefits where benefit_id=new.benefit_id;
  else
    did := new.allocation_decision_id;
  end if;
  select review_unit_id,delta_amount into strict target,delta from v_allocation_delta where allocation_decision_id=did;
  select coalesce(sum(i.approved_amount),0) into raised
  from awarded_benefits b join benefit_installments i using(benefit_id) where b.allocation_decision_id=did;
  select coalesce(sum(r.expected_amount),0) into debt
  from decision_recoveries x join claim_recoveries r using(recovery_id) where x.allocation_decision_id=did;
  select coalesce(-sum(a.amount),0) into cut
  from decision_offsets x join settlement_adjustments a using(allocation_id,adjustment_ref) where x.allocation_decision_id=did;
  if exists (select 1 from decision_offsets x join settlement_adjustments a using(allocation_id,adjustment_ref)
    join benefit_allocations l using(allocation_id) join benefit_installments i using(installment_id)
    join awarded_benefits b using(benefit_id) join v_allocation_versions old_d on old_d.allocation_decision_id=b.allocation_decision_id
    join claim_calculations r on r.run_id=old_d.run_id join v_allocation_versions d on d.allocation_decision_id=x.allocation_decision_id
    where x.allocation_decision_id=did and (r.review_unit_id<>target or old_d.decided_at>=d.decided_at
     or a.amount>=0 or a.adjustment_code<>'REVISION')) then
    raise exception 'Invalid revision offset';
  end if;
  if raised + coalesce((select sum(amount) from recovery_releases where allocation_decision_id=did),0) - cut - debt <> delta then
    raise exception 'Revision delta must equal installments or offsets plus claim_recoveries';
  end if;
  return null;
end;
$$;

create view v_allocation_balance with (security_invoker=true) as
with held as (
  select l.allocation_id,sum(l.reserved_amount) as reserved,sum(l.interest_amount) as held_interest
  from instruction_lines l
  where not exists (select 1 from payouts p where p.instruction_id=l.instruction_id)
   and not exists (select 1 from payment_events e where e.instruction_id=l.instruction_id
           and e.state_code in ('FAILED','CANCELLED'))
  group by l.allocation_id
)
select a.*,coalesce(h.reserved,0) as in_transit,
    a.outstanding-coalesce(h.reserved,0) as available,
    coalesce(h.reserved-h.held_interest,0) as principal_pending,
    a.principal_open-coalesce(h.reserved-h.held_interest,0) as principal_available,
    a.interest_open-coalesce(h.held_interest,0) as interest_available
from v_allocation_posted a left join held h using(allocation_id);

create function payment_guard() returns trigger language plpgsql set search_path from current as $$
declare
 inst uuid;
 aid uuid;
begin
  if tg_table_name='settlement_adjustments' then
    aid := new.allocation_id;
    if new.adjustment_code='REVISION' and not exists (select 1 from decision_offsets x
      where x.allocation_id=aid and x.adjustment_ref=new.adjustment_ref) then
      raise exception 'Unlinked revision';
    end if;
  elsif tg_table_name in ('payout_lines','payout_reversals','payment_returns') then
    select instruction_id into strict inst from payouts where payment_ref=new.payment_ref;
  else
    inst := new.instruction_id;
  end if;
  if inst is not null then
    if not exists(select 1 from instruction_lines where instruction_id=inst) then
      raise exception 'Empty payment instruction';
    end if;
    if exists(select 1 from instruction_lines l join benefit_allocations a using(allocation_id)
      join payment_instructions q using(instruction_id) where q.instruction_id=inst and q.payee_id<>a.beneficiary_id
      and not exists(select 1 from recipient_evidence w where w.benefit_recipient_id=l.benefit_recipient_id)) then
      raise exception 'Missing collection authority';
    end if;
    if exists (select 1 from payouts p join payment_instructions q using(instruction_id)
      where p.instruction_id=inst and (p.payee_id<>q.payee_id or p.currency_code<>q.currency_code
        or p.paid_amount<>q.requested_amount
        or exists(select 1 from payment_events e where e.instruction_id=inst
         and e.state_code in ('FAILED','CANCELLED'))
        or exists(select 1 from instruction_lines l where l.instruction_id=inst
         and not exists(select 1 from payout_lines x where x.payment_ref=p.payment_ref
          and x.allocation_id=l.allocation_id and x.settled_amount=l.reserved_amount)))) then
      raise exception 'Payment mismatch or cancelled instruction';
    end if;
    if exists (select 1 from payment_instructions q join instruction_lines l using(instruction_id)
      join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
      join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id)
      join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
      join policy_claims c using(claim_id) where q.instruction_id=inst
      group by q.requested_amount,q.currency_code
      having count(distinct c.currency_code)>1 or
       (min(c.currency_code)=q.currency_code and sum(l.reserved_amount)<>q.requested_amount)) then
      raise exception 'Incorrect amount or mixed source currencies';
    end if;
  end if;
  if exists (select 1 from v_allocation_balance v where (v.principal_available<0 or v.interest_available<0 or v.net_interest_paid<0)
    and (v.allocation_id=aid or exists (select 1 from instruction_lines l
      where l.instruction_id=inst and l.allocation_id=v.allocation_id))) then
    raise exception 'Allocation overcommitted';
  end if;
  return null;
end;
$$;

create function payment_sequence() returns trigger language plpgsql set search_path from current as $$
begin
  if exists (select 1 from payment_events where instruction_id=new.instruction_id
        and state_code in ('FAILED','CANCELLED')) then
    raise exception 'Terminal failure or cancellation';
  end if;
  if tg_table_name='payment_events' then
    if not isfinite(new.occurred_at)
           or exists(select 1 from payment_events e where e.instruction_id=new.instruction_id
                     and e.occurred_at>new.occurred_at)
           or new.event_no <> (select coalesce(max(event_no),0)+1 from payment_events
              where instruction_id=new.instruction_id)
      or (new.state_code in ('FAILED','CANCELLED') and new.reason_code is null) then
      raise exception 'Invalid payment sequence or missing reason';
    end if;
  elsif exists(select 1 from payment_events where instruction_id=new.instruction_id)
    or exists(select 1 from payouts where instruction_id=new.instruction_id) then
    raise exception 'Instruction already sent';
  end if;
  return new;
end;
$$;
create trigger event_sequence before insert on payment_events
for each row execute function payment_sequence();
create trigger freeze_instruction before insert on instruction_lines
for each row execute function payment_sequence();

create function check_encounter() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='medical_encounters' then
    if new.encounter_type<>old.encounter_type or new.incident_party_id<>old.incident_party_id then
      raise exception 'Encounter context is immutable';
    end if;
  elsif not exists(select 1 from opt_api.medical_encounters where encounter_id=new.encounter_id
           and encounter_type='INPATIENT') then
    raise exception 'Inpatient encounter required';
  end if;
  return new;
end;
$$;

create view v_receipt_care with (security_invoker=true) as
with facts as (
  select r.receipt_ref,l.line_no,e.encounter_id,e.encounter_type,
      e.encounter_type as care
  from opt_api.expense_documents r left join opt_api.expense_lines l using(receipt_ref)
  left join (select g.* from expense_allocations g where not exists(select 1 from expense_allocations nxt where nxt.receipt_ref=g.receipt_ref and nxt.line_no=g.line_no and nxt.replaces_split=g.split_no) and g.amount>0) a using(receipt_ref,line_no)
  left join opt_api.expense_encounters x using(receipt_ref,line_no,split_no)
  left join opt_api.medical_encounters e using(encounter_id)
)
select receipt_ref,
  case when bool_or(care='INPATIENT') and bool_or(care<>'INPATIENT') then 'MIXED'
     when bool_or(care is null) then 'UNKNOWN'
     when bool_or(care='INPATIENT') then 'INPATIENT'
     else 'NON_INPATIENT' end as care_scope,
  count(distinct encounter_id) filter(where encounter_type='INPATIENT') as stay_count,
  count(distinct line_no) filter(where encounter_id is null) as unresolved_lines
from facts group by receipt_ref;

create function check_principal() returns trigger language plpgsql set search_path from current as $$
begin
  if (select sum(principal) from benefit_allocations where installment_id=new.installment_id)
    is distinct from (select approved_amount from benefit_installments where installment_id=new.installment_id) then
    raise exception 'Incomplete or excessive principal allocation';
  end if;
  return null;
end;
$$;

create trigger guard_run before insert on claim_decisions
for each row execute function guard_run();

create trigger guard_run before insert on run_incidents
for each row execute function guard_run();

create trigger guard_run before insert on run_evidence
for each row execute function guard_run();

create trigger guard_run before insert on run_group_basis
for each row execute function guard_run();

create trigger guard_run before insert on calculation_inputs
for each row execute function guard_run();

create trigger guard_run before insert on calculation_items
for each row execute function guard_run();

create trigger guard_run before insert on calculation_adjustments
for each row execute function guard_run();

create trigger guard_run before insert on benefit_eligibility_periods
for each row execute function guard_run();

create trigger iso before insert or update on claim_review_units
for each row execute function require_serializable();

create trigger guard_run before update on claim_review_units
for each row execute function guard_run();

create trigger iso before insert or delete on review_unit_claimants
for each row execute function require_serializable();

create trigger guard_run before insert or delete on review_unit_claimants
for each row execute function guard_run();

create trigger iso before insert or delete on review_unit_incidents
for each row execute function require_serializable();

create trigger guard_run before insert or delete on review_unit_incidents
for each row execute function guard_run();

create constraint trigger check_limits after insert on claim_decisions deferrable initially deferred
for each row execute function check_limits();

create constraint trigger check_limits after insert on limit_movements deferrable initially deferred
for each row execute function check_limits();

create constraint trigger check_limits after insert on decision_recoveries deferrable initially deferred
for each row execute function check_limits();

create constraint trigger reconcile_allocation after insert on allocation_decisions deferrable initially deferred
for each row execute function reconcile_decision();

create constraint trigger reconcile_decision after insert on benefit_installments deferrable initially deferred
for each row execute function reconcile_decision();

create constraint trigger reconcile_decision after insert on decision_recoveries deferrable initially deferred
for each row execute function reconcile_decision();

create constraint trigger reconcile_decision after insert on decision_offsets deferrable initially deferred
for each row execute function reconcile_decision();

create constraint trigger check_principal after insert on benefit_allocations deferrable initially deferred
for each row execute function check_principal();

create constraint trigger check_principal after insert on benefit_installments deferrable initially deferred
for each row execute function check_principal();

create constraint trigger payment_guard after insert on payment_instructions deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on instruction_lines deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on payment_events deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on payouts deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on payout_lines deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on payout_reversals deferrable initially deferred
for each row execute function payment_guard();

create constraint trigger payment_guard after insert on settlement_adjustments deferrable initially deferred
for each row execute function payment_guard();


--@if medical
create trigger check_encounter before update on medical_encounters
for each row execute function check_encounter();
--@end


--@if medical
create trigger check_encounter before insert on item_stays
for each row execute function check_encounter();
create trigger check_encounter before insert or update on ward_segments
for each row execute function check_encounter();
--@end

create function verify_contract_link() returns trigger language plpgsql set search_path from current as $$
declare
 other_id uuid;
begin
  if tg_table_name='coverage_relations' then
    other_id := new.related_coverage_id;
    if exists (with recursive path(id) as (
      select other_id union
      select r.related_coverage_id from coverage_relations r join path p on p.id=r.coverage_id
    ) select 1 from path where id=new.coverage_id) then
      raise exception 'Cyclic coverage dependency';
    end if;
  else
    other_id := new.modifier_id;
    if not exists (select 1 from coverage_relations where coverage_id=other_id
      and related_coverage_id=new.coverage_id and relation_code='MODIFIES') then
      raise exception 'Missing modifier relationship';
    end if;
  end if;
  if not exists (select 1 from policy_coverages a join policy_coverages b using(policy_id)
          where a.coverage_id=new.coverage_id and b.coverage_id=other_id) then
    raise exception 'Different policies';
  end if;
  return new;
end;
$$;

create function coverage_status(cid uuid, day_on date, cutoff timestamptz, rid uuid)
returns text language sql stable set search_path from current as $$
 with ctx as (
  select u.subject_id as target,(c.basis_at at time zone c.zone_name)::time as at_time
  from claim_calculations r join claim_review_units u using(review_unit_id)
  left join opt_api.run_coverage_clocks c using(run_id) where r.run_id=rid
 ), states as (
  select 0 as level_no,effective_on,effective_time,recorded_at,status_code
  from coverage_effectivity where coverage_id=cid
  union all
  select 1,effective_on,effective_time,recorded_at,status_code
  from coverage_subject_effectivity join ctx on subject_id=ctx.target where coverage_id=cid
 ), known as (
  select * from states cross join ctx where effective_on<=day_on and recorded_at<=cutoff
 ), applicable as (
  select distinct on (level_no) level_no,status_code from known
  where effective_on<day_on or effective_time is null or effective_time<=at_time
  order by level_no,effective_on desc,effective_time desc nulls last,recorded_at desc
 )
 select case
 when exists(select 1 from known where effective_on=day_on and effective_time is not null and at_time is null) then null
 when (select status_code from applicable where level_no=0)='ACTIVE'
 then coalesce((select status_code from applicable where level_no=1),'ACTIVE')
 else (select status_code from applicable where level_no=0) end
$$;

create view v_unreviewed_benefits with (security_invoker=true) as
select t.claim_id,t.subject_id,b.coverage_id,b.benefit_ref,o.occurrence_ref
from claim_targets t join policy_claims c using(claim_id)
join policy_coverages g using(policy_id)
join benefit_subjects b on b.coverage_id=g.coverage_id and b.subject_id=t.subject_id
left join benefit_occurrences o on o.claim_id=t.claim_id and o.subject_id=t.subject_id
 and o.coverage_id=b.coverage_id and o.benefit_ref=b.benefit_ref
where not exists (select 1 from claim_review_units e where e.claim_id=t.claim_id
  and e.subject_id=t.subject_id and e.coverage_id=b.coverage_id and e.benefit_ref=b.benefit_ref
  and e.occurrence_ref=o.occurrence_ref);

create view v_item_decisions with (security_invoker=true) as
select e.claim_id,e.review_unit_id,e.subject_id,g.coverage_no,e.benefit_ref,e.occurrence_ref,b.benefit_scheme,b.benefit_version,b.benefit_code,
    ev.state_code,d.decision_id,d.decision_code,d.cash_entitlement,d.reviewer_ref,d.decided_at
from claim_review_units e join policy_coverages g using(coverage_id)
join coverage_benefits b using(coverage_id,benefit_ref)
left join lateral (select state_code from review_unit_events x where x.review_unit_id=e.review_unit_id
          order by event_no desc limit 1) ev on true
left join lateral (select a.* from claim_calculations r join claim_decisions a using(run_id)
          where r.review_unit_id=e.review_unit_id order by a.decided_at desc limit 1) d on true;

create function verify_run_basis() returns trigger language plpgsql set search_path from current as $$
declare
  r claim_calculations%rowtype;
  e claim_review_units%rowtype;
  last_step run_reviews%rowtype;
 code text;
 calculated numeric;
begin
  select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
  select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
  if not exists (select 1 from v_coverage_rules b where b.coverage_id=e.coverage_id
    and b.benefit_ref=e.benefit_ref and b.rule_version_id=r.rule_version_id) then
    raise exception 'Rule unavailable for this benefit';
  end if;
  code := coverage_status(e.coverage_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at,r.run_id);
  if code is null or (code<>'ACTIVE' and new.decision_code<>'DENIED') then
    raise exception 'Missing or inactive coverage';
  end if;
  if exists(select 1 from benefit_term_applications t where t.coverage_id=e.coverage_id
   and t.benefit_ref=e.benefit_ref and coverage_status(t.modifier_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at,r.run_id) is null) then
    raise exception 'Unknown modifier status';
  end if;
  if exists(select 1 from run_group_basis z where z.run_id=r.run_id and z.exclusion_code is not null) and
    (new.decision_code<>'DENIED' or not exists(select 1 from run_evidence x where x.run_id=r.run_id)) then
    raise exception 'Negative eligibility requires denial and evidence';
  end if;
  select * into last_step from run_reviews x where x.run_id=r.run_id order by step_no desc limit 1;
  if not found or last_step.result_code<>'AUTHORIZED' or last_step.actor_ref<>new.reviewer_ref
    or exists(select 1 from run_reviews x where x.run_id=r.run_id
         and (x.reviewed_at>new.decided_at or x.reviewed_at<r.calculated_at)) then
    raise exception 'Invalid final authority';
  end if;
  select suggested_amount into calculated from v_calculation_totals v where v.run_id=r.run_id;
  if exists(select 1 from v_calculation_totals v where v.run_id=r.run_id
   and coalesce(v.suggested_amount,0)<>coalesce(v.line_total,0)+v.manual_total)
  then raise exception 'BR84: service result differs from ledger'; end if;
  if new.cash_entitlement is not null and (calculated is null or calculated<>new.cash_entitlement)
    or new.cash_entitlement is null and coalesce(calculated,0)<>0 then
    raise exception 'Reconcile full award with calculated total and documented calculation changes';
  end if;

  if exists(select 1 from review_unit_incidents x where x.review_unit_id=e.review_unit_id and not exists
     (select 1 from run_incidents ri join incident_revisions v using(revision_id)
     where ri.run_id=r.run_id and v.incident_id=x.incident_id)) then
    raise exception 'Missing incident version';
  end if;
  return new;
end;
$$;

create function check_revision_source() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='incident_revisions' then
    if not exists(select 1 from revision_evidence where revision_id=new.revision_id) then
      raise exception 'Missing incident evidence';
    end if;
    return null;
  end if;
  if exists(select 1 from run_incidents where revision_id=new.revision_id) then
    raise exception 'Incident basis already used';
  end if;
  if tg_table_name='revision_evidence' then
    if not exists(select 1 from incident_revisions v join evidence_records s
     on s.received_at<=v.recorded_at where v.revision_id=new.revision_id and s.evidence_id=new.evidence_id) then
      raise exception 'Future evidence';
    end if;
  end if;
  return new;
end;
$$;

create function verify_review() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='review_cases' then
    if new.review_kind='APPEAL' and not exists(select 1 from review_decisions where review_id=new.review_id) then
      raise exception 'Appeal needs a prior decision';
    end if;
  elsif tg_table_name='review_decisions' then
    if not exists(select 1 from claim_decisions d join claim_calculations r using(run_id)
      join review_cases x using(review_unit_id) where d.decision_id=new.decision_id
      and x.review_id=new.review_id and d.decided_at<=x.opened_at) then
      raise exception 'Wrong decision for review';
    end if;
  elsif not exists(select 1 from review_cases where review_id=new.review_id and opened_at<=new.closed_at) then
    raise exception 'Invalid review end';
  end if;
  return null;
end;
$$;

create unique index one_person_scope on limit_scopes(party_id) where scope_kind='PERSON';

create function protect_observation7() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from opt_api.assessment_observations where assessment_id=old.assessment_id) then raise exception 'Referenced observation'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
--@if medical
create trigger sealed_measure before update or delete on assessment_results for each row execute function protect_observation7();
create trigger sealed_test before update or delete on assessments for each row execute function protect_observation7();
--@end
create function protect_procedure7() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from opt_api.assessment_procedures where procedure_id=old.procedure_id) or
  exists(select 1 from opt_api.review_candidates where procedure_id=old.procedure_id) then raise exception 'Procedure in use'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
--@if medical
create trigger sealed_procedure before update or delete on procedures for each row execute function protect_procedure7();
--@end
create view v_period_postings with (security_invoker=true) as
select x.allocation_decision_id,a.beneficiary_id,i.obligation_id,sum(x.qty) as booked,
    sum(greatest(x.qty,0)) as increases
from (
 select b.allocation_decision_id,a.allocation_id,a.principal as qty
 from awarded_benefits b join benefit_installments i using(benefit_id) join benefit_allocations a using(installment_id)
 union all select x.allocation_decision_id,x.allocation_id,j.amount
 from decision_offsets x join settlement_adjustments j using(allocation_id,adjustment_ref)
 union all select d.allocation_decision_id,s.allocation_id,-s.amount from decision_recoveries d join recovery_sources s using(recovery_id)
 union all select allocation_decision_id,allocation_id,amount from recovery_releases
) x join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
group by x.allocation_decision_id,a.beneficiary_id,i.obligation_id;

create view v_current_deadlines with (security_invoker=true) as
select distinct on(c.review_unit_id,c.beneficiary_id,p.purpose) c.review_unit_id,c.beneficiary_id,c.complete_on,p.*
from claim_deadlines p join completeness_assessments c using(completeness_id)
where not exists(select 1 from completeness_assessments x where x.review_unit_id=c.review_unit_id and x.beneficiary_id is not distinct from c.beneficiary_id and x.assessed_at>c.assessed_at)
 and (p.purpose='REVIEW' or not exists(select 1 from document_requirements d left join requirement_assessments z using(requirement_id)
  where d.review_unit_id=c.review_unit_id and (d.beneficiary_id is null or d.beneficiary_id=c.beneficiary_id) and (d.requested_at>c.assessed_at or z.assessed_at>c.assessed_at)))
order by c.review_unit_id,c.beneficiary_id,p.purpose,p.assessed_at desc;
create view v_interest_history with (security_invoker=true) as
select d.*,c.allocation_id,p.starts_on,c.until_on,
 d.amount-lag(d.amount,1,0::numeric) over(partition by c.allocation_id order by d.decided_at) as delta
from late_interest_decisions d join late_interest_calculations c using(calculation_id)
join claim_deadlines p using(deadline_id);

create function check_interest7() returns trigger language plpgsql set search_path from current as $$
declare
 v v_interest_history%rowtype;
 k uuid;
begin
 if tg_table_name='settlement_authorizations' then
  if new.adjustment_code='INTEREST' and not exists(select 1 from late_interest_decisions where authorization_ref=new.authorization_ref)
  then raise exception 'Unlinked interest authorization'; end if;
  return null;
 end if;
 k:=new.calculation_id;
 select * into strict v from v_interest_history where calculation_id=k;
 if exists(select 1 from v_interest_history h where h.allocation_id=v.allocation_id and h.calculation_id<>k and h.decided_at>=v.decided_at)
 or not exists(
 select 1 from late_interest_calculations c join claim_deadlines p using(deadline_id)
 join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
 join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id) join allocation_seals s using(allocation_decision_id)
 join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
 join benefit_deadline_rules z on z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.rule_ref=p.rule_ref
 join evidence_records f on f.evidence_id=c.evidence_id
 join completeness_assessments ca on ca.completeness_id=p.completeness_id and ca.review_unit_id=e.review_unit_id
 and (ca.beneficiary_id=a.beneficiary_id or (ca.beneficiary_id is null and not exists(
 select 1 from completeness_assessments h where h.review_unit_id=e.review_unit_id and h.beneficiary_id=a.beneficiary_id)
 and not exists(select 1 from document_requirements h where h.review_unit_id=e.review_unit_id and h.beneficiary_id=a.beneficiary_id)))
 where c.calculation_id=k and p.purpose='PAYMENT' and p.assessed_at<=c.calculated_at and c.calculated_at<=v.decided_at
 and f.received_at<=c.calculated_at and s.sealed_at<=v.decided_at
 and exists(select 1 from deadline_evidence where deadline_id=p.deadline_id)
 and not exists(select 1 from deadline_evidence j join evidence_records y using(evidence_id)
   where j.deadline_id=p.deadline_id and y.received_at>p.assessed_at))
 then raise exception 'Interest version, evidence or applicable rule invalid'; end if;
 if exists(select 1 from late_interest_calculations newer join late_interest_calculations prior_c on prior_c.allocation_id=newer.allocation_id
  join late_interest_decisions prior_d on prior_d.calculation_id=prior_c.calculation_id
  where newer.calculation_id=k and prior_d.decided_at<v.decided_at and newer.calculated_at<prior_d.decided_at)
 or not exists(select 1 from late_interest_calculations c join v_current_deadlines t using(deadline_id) where c.calculation_id=k)
 or exists(select 1 from interest_suspensions h join evidence_records f using(evidence_id)
  join late_interest_calculations c on c.calculation_id=h.calculation_id
  where h.calculation_id=k and f.received_at>c.calculated_at)
 or exists(select 1 from interest_segments g join benefit_allocations a on a.allocation_id=v.allocation_id
  where g.calculation_id=k and (exists(select 1 from opt_api.offset_applications w where w.allocation_id=a.allocation_id and w.effective_on>g.from_on and w.effective_on<g.until_on)
  or g.principal>a.principal+coalesce((select sum(j.amount) from opt_api.offset_applications w join settlement_adjustments j using(allocation_id,adjustment_ref)
    where w.allocation_id=a.allocation_id and w.effective_on<=g.from_on),0)-coalesce((select sum(y.principal_paid) from v_payment_parts y
  where y.allocation_id=a.allocation_id and y.paid_on<=g.from_on and (y.reversed_on is null or y.reversed_on>g.from_on)),0)
  or exists(select 1 from v_payment_parts y where y.allocation_id=a.allocation_id and y.principal_paid>0 and
   ((y.paid_on>g.from_on and y.paid_on<g.until_on) or (y.reversed_on>g.from_on and y.reversed_on<g.until_on)))))
 then raise exception 'Incorrect payment boundary, evidence or deadline'; end if;
 if exists(with spans as (
  select from_on,until_on from interest_segments where calculation_id=k
  union all select from_on,until_on from interest_suspensions where calculation_id=k
 ), ordered as (select *,lag(until_on,1,v.starts_on) over(order by from_on,until_on) as expected from spans)
 select 1 from ordered where expected<>from_on or until_on>v.until_on)
 or greatest(v.starts_on,v.until_on)<>coalesce((select max(t) from (
 select until_on as t from interest_segments where calculation_id=k
 union all select until_on from interest_suspensions where calculation_id=k) q),v.starts_on)
 or exists(select 1 from interest_segments g join benefit_allocations a on a.allocation_id=v.allocation_id
 where g.calculation_id=k and g.principal>a.principal)
 then raise exception 'Interest gap, overlap or principal excess'; end if;
 if v.amount<>coalesce((select sum(amount) from interest_segments where calculation_id=k),0) and v.reason_code is null
 then raise exception 'Explain interest override'; end if;
 if (v.delta=0)<>(v.authorization_ref is null) or (v.delta<>0 and not exists(
 select 1 from settlement_authorizations a join settlement_adjustments j on j.allocation_id=a.allocation_id and j.adjustment_ref=a.authorization_ref
 where a.authorization_ref=v.authorization_ref and a.allocation_id=v.allocation_id
 and a.adjustment_code='INTEREST' and a.amount=v.delta and j.amount=v.delta
 and ((v.delta>0 and a.accrual_from=v.starts_on and a.accrual_until=v.until_on) or (v.delta<0 and exists(select 1 from v_interest_history old_v where old_v.allocation_id=v.allocation_id and old_v.decided_at<v.decided_at and old_v.starts_on=a.accrual_from and old_v.until_on=a.accrual_until)))))
 then raise exception 'Post authorized cumulative interest difference exactly once'; end if;
 return null;
end;
$$;
create constraint trigger audit_interest after insert on late_interest_decisions deferrable initially deferred for each row execute function check_interest7();
create constraint trigger link_interest after insert on settlement_authorizations deferrable initially deferred for each row execute function check_interest7();

create function freeze7() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name in ('interest_segments','interest_suspensions') then
  if exists(select 1 from late_interest_decisions where calculation_id=new.calculation_id) then raise exception 'Interest sealed'; end if;
 elsif tg_table_name='deadline_evidence' then
  if exists(select 1 from late_interest_calculations where deadline_id=new.deadline_id) then raise exception 'Deadline used'; end if;
 elsif tg_table_name in ('run_assessments','limit_bases') then
  if exists(select 1 from claim_decisions where run_id=new.run_id) then raise exception 'Run used'; end if;
 elsif tg_table_name in ('period_rights','recovery_releases') then
  if exists(select 1 from allocation_seals where allocation_decision_id=new.allocation_decision_id) then raise exception 'Decision sealed'; end if;
 elsif tg_table_name in ('review_candidates','candidate_results') then
  if (select state_code from claim_events where claim_id=new.claim_id order by event_no desc limit 1)='CLOSED' then raise exception 'Reopen claim'; end if;
 else
  if exists(select 1 from run_assessments where determination_id=new.determination_id) then raise exception 'Assessment used'; end if;
 end if;
 return new;
end;
$$;

create function protect_rule17() returns trigger language plpgsql set search_path from current as $$
begin
 if current_setting('transaction_isolation') <> 'serializable' then raise exception 'Serializable required for rule version'; end if;
 if tg_table_name='claim_calculations' then
   perform 1 from benefit_criteria where rule_version_id=new.rule_version_id;
   perform 1 from rule_modifiers where rule_version_id=new.rule_version_id;
   perform 1 from required_reviews where rule_version_id=new.rule_version_id;
   perform 1 from benefit_coordination_rules where rule_version_id=new.rule_version_id;
 end if;
 if tg_table_name='claim_calculations' then
   if not exists(select 1 from claim_review_units u join v_coverage_rules v using(coverage_id,benefit_ref)
     where u.review_unit_id=new.review_unit_id and v.rule_version_id=new.rule_version_id)
   then raise exception 'No matching product and benefit rule'; end if;
 elsif exists(select 1 from claim_calculations where rule_version_id=new.rule_version_id)
 then raise exception 'Published rule package is immutable'; end if;
 return new;
end;
$$;
create trigger protect17 before insert on claim_calculations for each row execute function protect_rule17();
create trigger protect17 before insert on benefit_criteria for each row execute function protect_rule17();
create trigger protect17 before insert on rule_modifiers for each row execute function protect_rule17();
create trigger protect17 before insert on benefit_coordination_rules for each row execute function protect_rule17();
create trigger protect17 before insert on required_reviews for each row execute function protect_rule17();
create view v_active_links with (security_invoker=true) as
select l.* from item_review_units l join claim_review_units e using(review_unit_id)
where coalesce((select a.result_code from coverage_assessments a where a.item_id=l.item_id and a.claim_id=e.claim_id
 order by assessed_at desc limit 1),'PENDING') not in ('WITHDRAWN','TRANSFERRED');

create view v_contract_units with (security_invoker=true) as
select e.review_unit_id,g.policy_id,g.coverage_no,e.benefit_ref,e.subject_id,e.occurrence_ref
from claim_review_units e join policy_coverages g using(coverage_id);

create function review7() returns trigger language plpgsql set search_path from current as $$
declare
 r claim_calculations%rowtype;
 e claim_review_units%rowtype;
begin
 select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
 select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
 if not exists(select 1 from rule_conclusions q join evidence_records f on q.evidence_id=f.evidence_id
  left join decision_exceptions m on m.run_id=q.run_id left join evidence_records y on y.evidence_id=m.evidence_id
  where q.run_id=r.run_id and f.received_at<=r.calculated_at and coalesce(m.approved_code,q.outcome)=new.decision_code
  and (case when m.run_id is null then q.reason_code else m.reason_code end) is not distinct from new.reason_code
  and (m.run_id is null or (y.received_at<=new.decided_at and m.approved_code<>q.outcome)))
 or exists(select 1 from run_assessments x join assessment_relations t on t.previous_id=x.determination_id
  join v_assessments c on c.determination_id=t.replacement_id
  where x.run_id=r.run_id and x.basis_role='CURRENT' and c.assessed_at<=r.knowledge_at
  and (t.relation_type in ('CORRECTION','REVOCATION') or
   (t.relation_type in ('PROGRESSION','REASSESSMENT') and c.effective_on<=run_day(r.run_id,'ASSESSMENT'))))
 or exists(select 1 from run_assessments x join opt_api.assessment_diagnoses j using(determination_id)
  join benefit_eligibility_assessments c using(determination_id) join opt_api.diagnosis_versions v using(fact_version_id)
  where x.run_id=r.run_id and x.basis_role='CURRENT' and (v.state_code='WITHDRAWN' or v.recorded_at>least(c.assessed_at,r.knowledge_at)
   or not exists(select 1 from opt_api.diagnosis_sources h where h.fact_version_id=v.fact_version_id)
   or exists(select 1 from opt_api.diagnosis_versions n where n.fact_ref=v.fact_ref and n.recorded_at>v.recorded_at and n.recorded_at<=r.knowledge_at)))
 then raise exception 'Rule exception or superseded basis'; end if;
 if not exists(select 1 from run_assessments where run_id=r.run_id)
 or exists(select 1 from benefit_criteria b where b.rule_version_id=r.rule_version_id
 and not exists(select 1 from run_assessments j join v_assessments a using(determination_id)
 where j.run_id=r.run_id and a.criterion_ref=b.criterion_ref and j.basis_role='CURRENT'))
 or exists(select 1 from v_assessments a where a.review_unit_id=e.review_unit_id
 and exists(select 1 from benefit_criteria bc where bc.rule_version_id=r.rule_version_id and bc.criterion_ref=a.criterion_ref)
 and a.assessed_at<=r.knowledge_at and a.effective_on<=run_day(r.run_id,'ASSESSMENT')
 and (select count(*) from run_assessments j join v_assessments m using(determination_id)
 where j.run_id=r.run_id and m.assessment_case_id=a.assessment_case_id and j.basis_role='CURRENT')<>1)
 or exists(select 1 from run_assessments j join v_assessments a using(determination_id)
 where j.run_id=r.run_id and (a.review_unit_id<>e.review_unit_id or a.assessed_at>least(r.calculated_at,r.knowledge_at)
 or a.effective_on>run_day(r.run_id,'ASSESSMENT') or (j.basis_role='CURRENT' and a.result_code='REVOKED')
 or not exists(select 1 from run_assessments z join v_assessments cur using(determination_id)
 where z.run_id=r.run_id and z.basis_role='CURRENT' and cur.assessment_case_id=a.assessment_case_id
 and (j.basis_role not in ('PRIOR','BASELINE') or (a.assessed_at<cur.assessed_at and a.effective_on<=cur.effective_on)))
 or not exists(select 1 from benefit_criteria b where b.rule_version_id=r.rule_version_id and b.criterion_ref=a.criterion_ref)
 or not exists(select 1 from assessment_evidence h where h.determination_id=a.determination_id)
 or exists(select 1 from assessment_evidence h join evidence_records f using(evidence_id)
 where h.determination_id=a.determination_id and f.received_at>least(a.assessed_at,r.knowledge_at))))
 then raise exception 'Missing, duplicate, foreign or untimely finding'; end if;
 if exists(select 1 from run_assessments x join (
 select determination_id,incident_party_id,'D'::text as kind,fact_version_id as fact_key from opt_api.assessment_diagnoses join opt_api.diagnosis_versions using(fact_version_id)
 union all select determination_id,incident_party_id,'A'::text as kind,assessment_id as fact_key from opt_api.assessment_observations join opt_api.assessments using(assessment_id)
 union all select determination_id,incident_party_id,'P'::text as kind,procedure_id as fact_key from opt_api.assessment_procedures join opt_api.procedures using(procedure_id)
 ) y using(determination_id) join incident_parties p on p.incident_party_id=y.incident_party_id
 where x.run_id=r.run_id and (((claim.vet83(r.run_id,e.subject_id,p.incident_party_id,y.kind,y.fact_key) or p.party_id=insured_person(e.review_unit_id) or exists(select 1 from opt_api.affected_parties h join subject_liabilities l on l.subject_id=e.subject_id where h.review_unit_id=e.review_unit_id and h.incident_party_id=p.incident_party_id))) is not true or not exists(
 select 1 from run_incidents z join incident_revisions f using(revision_id) where z.run_id=r.run_id and f.incident_id=p.incident_id)))
 then raise exception 'Medical fact outside covered occurrence'; end if;
 if exists(select 1 from benefit_rules where rule_version_id=r.rule_version_id and expense_limited)
 and coalesce(new.cash_entitlement,0)>coalesce((select sum(coalesce(converted_amount,recognized)) from opt_api.run_expenses where run_id=r.run_id),0)
 then raise exception 'Indemnity exceeds accepted expenses'; end if;
 if exists(select 1 from v_contract_units a join v_contract_units b using(policy_id,coverage_no,benefit_ref,subject_id,occurrence_ref)
 join claim_calculations z on z.review_unit_id=b.review_unit_id join claim_decisions d on d.run_id=z.run_id
 where a.review_unit_id=e.review_unit_id and b.review_unit_id<>a.review_unit_id)
 then raise exception 'Reuse prior decision chain across claims'; end if;
 if exists(select 1 from run_identities h join identity_reviews j using(identity_entry_id,reviewed_at)
 where h.run_id=r.run_id and j.party_id is distinct from insured_person(e.review_unit_id)
 and not exists(select 1 from run_incidents z join incident_revisions f using(revision_id)
 join incident_parties p using(incident_id) where z.run_id=r.run_id and p.party_id=j.party_id)
 and not exists(select 1 from review_unit_claimants u where u.review_unit_id=e.review_unit_id and u.party_id=j.party_id)
 and not exists(select 1 from item_review_units l join item_parties u using(item_id) where l.review_unit_id=e.review_unit_id and u.party_id=j.party_id))
 then raise exception 'Unrelated identity'; end if;
 return new;
end;
$$;
create trigger review7 before insert on claim_decisions for each row execute function review7();

create view v_recovery_open with (security_invoker=true) as
select s.*,s.amount-coalesce((select sum(x.amount) from recovery_applications x join recovery_receipts h using(receipt_key)
 where h.recovery_id=s.recovery_id and x.payment_ref=s.payment_ref and x.allocation_id=s.allocation_id),0)
 -coalesce((select sum(y.amount) from recovery_releases y where y.recovery_id=s.recovery_id
 and y.payment_ref=s.payment_ref and y.allocation_id=s.allocation_id),0) as uncollected
from recovery_sources s;
create function check_release7() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from v_recovery_open where recovery_id=new.recovery_id and uncollected<0)
 or not exists(select 1 from decision_recoveries x join v_allocation_delta a using(allocation_decision_id)
 join v_allocation_delta b on b.allocation_decision_id=new.allocation_decision_id join v_allocation_versions p on p.allocation_decision_id=x.allocation_decision_id
 join v_allocation_versions q on q.allocation_decision_id=new.allocation_decision_id
 where x.recovery_id=new.recovery_id and a.review_unit_id=b.review_unit_id and p.decided_at<q.decided_at)
 or (select sum(amount) from recovery_releases where recovery_id=new.recovery_id and payment_ref=new.payment_ref
 and allocation_id=new.allocation_id)>(select amount from recovery_sources where recovery_id=new.recovery_id
 and payment_ref=new.payment_ref and allocation_id=new.allocation_id)
 or (select sum(amount) from recovery_releases where recovery_id=new.recovery_id)
 +coalesce((select sum(amount) from recovery_receipts where recovery_id=new.recovery_id),0)>
 (select expected_amount from claim_recoveries where recovery_id=new.recovery_id)
 then raise exception 'Invalid release of outstanding debt'; end if;
 return null;
end;
$$;
create constraint trigger release7 after insert on recovery_releases deferrable initially deferred for each row execute function check_release7();
create trigger freeze7 before insert on interest_segments for each row execute function freeze7();
create trigger freeze7 before insert on interest_suspensions for each row execute function freeze7();
create trigger freeze7 before insert on deadline_evidence for each row execute function freeze7();
create trigger freeze7 before insert on run_assessments for each row execute function freeze7();
create trigger freeze7 before insert on limit_bases for each row execute function freeze7();
create trigger freeze7 before insert on period_rights for each row execute function freeze7();
create trigger freeze7 before insert on recovery_releases for each row execute function freeze7();
create trigger freeze7 before insert on assessment_evidence for each row execute function freeze7();
--@if medical
create trigger freeze7 before insert on assessment_observations for each row execute function freeze7();
create trigger freeze7 before insert on assessment_diagnoses for each row execute function freeze7();
create trigger freeze7 before insert on assessment_procedures for each row execute function freeze7();
create trigger freeze7 before insert on review_candidates for each row execute function freeze7();
create trigger freeze7 before insert on candidate_results for each row execute function freeze7();
--@end

create view v_right_changes with (security_invoker=true) as
with rights as (
  select d.allocation_decision_id,f.beneficiary_id,coalesce(f.right_amount,0) as delta
  from v_allocation_versions d join beneficiary_findings f using(allocation_decision_id)
  union all
  select d.allocation_decision_id,f.beneficiary_id,-coalesce(f.right_amount,0)
  from v_allocation_versions d join beneficiary_findings f on f.allocation_decision_id=d.prior_allocation_decision_id
), moved as (
  select x.allocation_decision_id,a.beneficiary_id,x.amount as amount from recovery_releases x join benefit_allocations a using(allocation_id)
  union all
  select b.allocation_decision_id,a.beneficiary_id,a.principal as amount
  from benefit_allocations a join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
  union all
  select x.allocation_decision_id,a.beneficiary_id,j.amount
  from decision_offsets x join settlement_adjustments j using(allocation_id,adjustment_ref) join benefit_allocations a using(allocation_id)
  union all
  select x.allocation_decision_id,a.beneficiary_id,-s.amount
  from decision_recoveries x join recovery_sources s using(recovery_id) join benefit_allocations a using(allocation_id)
)
select allocation_decision_id,beneficiary_id,sum(delta) as right_delta,sum(amount) as booked_delta
from (select allocation_decision_id,beneficiary_id,delta,0::numeric as amount from rights
   union all select allocation_decision_id,beneficiary_id,0::numeric,amount from moved) u
group by allocation_decision_id,beneficiary_id;

create function check_money_source() returns trigger language plpgsql set search_path from current as $$
declare
 rid uuid;
begin
  if tg_table_name='payout_reversals' then
    if exists(select 1 from recovery_sources where payment_ref=new.payment_ref) then
      raise exception 'Payment already assigned to recovery';
    end if;
  elsif tg_table_name='reserve_reversals' then
    if exists(select 1 from opt_api.reserve_reversals where original_ref=new.reversing_ref
           or reversing_ref=new.original_ref) then
      raise exception 'Reused reversal';
    end if;
  elsif tg_table_name='recovery_receipts' then
    if (select sum(amount) from recovery_receipts where recovery_id=new.recovery_id)+coalesce((select sum(amount) from recovery_releases where recovery_id=new.recovery_id),0)>
      (select expected_amount from claim_recoveries where recovery_id=new.recovery_id) then
      raise exception 'Excess collections';
    end if;
  else
    rid := new.recovery_id;
    if exists(select 1 from claim_recoveries where recovery_id=rid and recovery_kind='OVERPAYMENT') then
      if not exists(select 1 from decision_recoveries where recovery_id=rid)
        or (select sum(amount) from recovery_sources where recovery_id=rid)
         is distinct from (select expected_amount from claim_recoveries where recovery_id=rid) then
        raise exception 'Unsubstantiated debt';
      end if;
    end if;
    if exists(select 1 from recovery_sources s
      join decision_recoveries x using(recovery_id) join v_allocation_versions d on d.allocation_decision_id=x.allocation_decision_id
      join claim_calculations r on r.run_id=d.run_id
      join benefit_allocations a on a.allocation_id=s.allocation_id
      join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
      join v_allocation_versions original on original.allocation_decision_id=b.allocation_decision_id
      join claim_calculations old_run on old_run.run_id=original.run_id
      join v_payment_parts p on p.reversed_on is null and p.allocation_id=s.allocation_id and p.payment_ref=s.payment_ref
      where s.recovery_id=rid and (old_run.review_unit_id<>r.review_unit_id or original.decided_at>=d.decided_at
       or exists(select 1 from payout_reversals z where z.payment_ref=s.payment_ref)
       or (select sum(y.amount) from recovery_sources y where y.payment_ref=s.payment_ref
         and y.allocation_id=s.allocation_id)-coalesce((select sum(z.amount) from recovery_releases z where z.payment_ref=s.payment_ref and z.allocation_id=s.allocation_id),0)>p.principal_paid)) then
      raise exception 'Invalid recovered payment';
    end if;
    if exists(select 1 from recovery_sources s where s.recovery_id=rid)
      and not exists(select 1 from decision_recoveries where recovery_id=rid) then
      raise exception 'No revision for payment recovery';
    end if;
  end if;
  return null;
end;
$$;

create function check_expenses() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='run_expenses' then
    if new.recognized>(select amount from opt_api.expense_allocations where receipt_ref=new.receipt_ref
     and line_no=new.line_no and split_no=new.split_no) then
      raise exception 'Expense exceeds split';
    end if;
  else
    if (select sum(g.amount) from opt_api.expense_allocations g where g.receipt_ref=new.receipt_ref and g.line_no=new.line_no and not exists(select 1 from expense_allocations nxt where nxt.receipt_ref=g.receipt_ref and nxt.line_no=g.line_no and nxt.replaces_split=g.split_no))
     >(select line_amount from opt_api.expense_lines where receipt_ref=new.receipt_ref and line_no=new.line_no) then
      raise exception 'Expense split exceeds original';
    end if;
  end if;
  return null;
end;
$$;

create view v_current_expenses with (security_invoker=true) as
select x.*,b.expense_pool as pool_ref from opt_api.run_expenses x join claim_decisions d using(run_id)
join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
join coverage_benefits b using(coverage_id,benefit_ref)
where d.decision_code in ('APPROVED','PARTIAL')
and not exists(select 1 from claim_decisions later where later.prior_decision_id=d.decision_id);

create function require_seal() returns trigger language plpgsql set search_path from current as $$
begin
  if not exists(select 1 from decision_seals where decision_id=new.decision_id) then
    raise exception 'Seal required in decision transaction';
  end if;
  return null;
end;
$$;

create function inspect_seal() returns trigger language plpgsql set search_path from current as $$
declare
  d claim_decisions%rowtype;
 target uuid;
begin
  select * into strict d from claim_decisions where decision_id=new.decision_id;
  select review_unit_id into strict target from claim_calculations where run_id=d.run_id;
  if d.prior_decision_id is not null and not exists(select 1 from decision_seals s where s.decision_id=d.prior_decision_id and s.sealed_at<=d.decided_at) then
    raise exception 'Seal prior determination before revision';
  end if;
  if new.sealed_at<d.decided_at or exists(select 1 from decision_evidence x
    join evidence_records s using(evidence_id) where x.decision_id=d.decision_id and s.received_at>d.decided_at)
    or exists(select 1 from decision_causes c where c.decision_id=d.decision_id and not exists
      (select 1 from run_incidents x join incident_revisions v using(revision_id)
      join revision_causes y using(revision_id) where x.run_id=d.run_id and x.revision_id=c.revision_id
      and (y.cause_scheme,y.cause_version,y.cause_code)=(c.cause_scheme,c.cause_version,c.cause_code))) then
    raise exception 'Inconsistent evidence or cause';
  end if;
  if exists(select 1 from v_current_expenses x join opt_api.expense_allocations s using(receipt_ref,line_no,split_no)
     where x.run_id=d.run_id and x.pool_ref is not null and
     (select sum(y.recognized) from v_current_expenses y where y.receipt_ref=x.receipt_ref
      and y.line_no=x.line_no and y.split_no=x.split_no and y.pool_ref=x.pool_ref)>s.amount)
    or exists(select 1 from v_current_expenses x join expense_lines l using(receipt_ref,line_no)
     where x.run_id=d.run_id and x.pool_ref is not null and
      (exists(select 1 from expense_allocations n where n.receipt_ref=x.receipt_ref and n.line_no=x.line_no and n.replaces_split=x.split_no)
       or (select sum(y.recognized) from v_current_expenses y where y.receipt_ref=x.receipt_ref and y.line_no=x.line_no and y.pool_ref=x.pool_ref)>l.line_amount
       or exists(select 1 from v_current_expenses y join expense_allocations n on n.receipt_ref=y.receipt_ref
         and n.line_no=y.line_no and n.replaces_split=y.split_no where y.receipt_ref=x.receipt_ref and y.line_no=x.line_no and y.pool_ref=x.pool_ref)))
    then
    raise exception 'Duplicate reimbursement';
  end if;
  if exists(select 1 from opt_api.decision_losses l where l.decision_id=d.decision_id
    and not exists(select 1 from opt_api.review_unit_losses x where x.review_unit_id=target and x.loss_id=l.loss_id))
    or exists(select 1 from opt_api.decision_losses l left join opt_api.liability_shares h using(decision_id,loss_id)
     where l.decision_id=d.decision_id group by l.loss_id,l.liability_mode
     having (l.liability_mode='PROPORTIONAL' and coalesce(sum(h.share_ratio),0)<>1)
       or (l.liability_mode is distinct from 'PROPORTIONAL' and count(h.party_id)>0)) then
    raise exception 'Unrelated loss or invalid proportional shares';
  end if;
  return new;
end;
$$;

create function freeze_decision_set() returns trigger language plpgsql set search_path from current as $$
declare
 did uuid;
begin
  if tg_table_name in ('benefit_installments','premium_waivers') then
    select allocation_decision_id into strict did from awarded_benefits where benefit_id=new.benefit_id;
  elsif tg_table_name in ('benefit_allocations','installment_survival','installment_findings','installment_checks') then
    select b.allocation_decision_id into strict did from awarded_benefits b join benefit_installments i using(benefit_id)
    where i.installment_id=new.installment_id;
  else
    did := coalesce((to_jsonb(new)->>'allocation_decision_id')::uuid,(to_jsonb(new)->>'decision_id')::uuid);
  end if;
  if tg_table_name in ('beneficiary_findings','awarded_benefits','period_rights','decision_offsets','decision_recoveries','recovery_releases','priority_settlements','beneficiary_finding_evidence','premium_waivers','benefit_installments','installment_checks','installment_findings','installment_survival','benefit_allocations') then
    if exists(select 1 from allocation_seals where allocation_decision_id=did) then raise exception 'Allocation sealed'; end if;
  elsif exists(select 1 from decision_seals where decision_id=did) then
    raise exception 'Decision package sealed';
  end if;
  return new;
end;
$$;

create function check_claim_gate() returns trigger language plpgsql set search_path from current as $$
declare
 cid uuid;
 previous_state text;
 seq integer;
 latest_time timestamptz;
begin
  if tg_table_name in ('review_unit_events','review_cases','claim_calculations') then
    select claim_id into strict cid from claim_review_units where review_unit_id=new.review_unit_id;
  elsif tg_table_name='claim_decisions' then
    select e.claim_id into strict cid from claim_review_units e join claim_calculations r using(review_unit_id)
    where r.run_id=new.run_id;
  else
    cid := new.claim_id;
  end if;
  select state_code,event_no,occurred_at into previous_state,seq,latest_time
  from claim_events where claim_id=cid order by event_no desc limit 1;
  if tg_table_name='claim_events' then
    if new.state_code='CLOSED' and exists(
         select 1 from review_unit_events e join claim_review_units u using(review_unit_id)
         where u.claim_id=cid and e.occurred_at>new.occurred_at) then
         raise exception 'Claim closes before unit event';
     end if;
     if not isfinite(new.occurred_at) or new.event_no<>coalesce(seq,0)+1 or new.occurred_at<latest_time or
      (coalesce(previous_state='CLOSED',false)<>(new.state_code='REOPENED')) or
      (new.state_code='REOPENED' and new.reason_code is null) then
      raise exception 'Invalid claim sequence or reopening';
    end if;
    return new;
  end if;
  if previous_state='CLOSED' then raise exception 'Reopen claim first'; end if;
  if tg_table_name='claim_review_units' and tg_op='UPDATE' then
    if (to_jsonb(new)-'lock_version') is distinct from (to_jsonb(old)-'lock_version') then
      raise exception 'Recreate responsibility instead of changing contractual identity';
    end if;
  end if;
  if tg_table_name='review_unit_events' then
     if not isfinite(new.occurred_at) or not exists(
         select 1 from claim_events e where e.claim_id=cid
          and (e.event_no=1 or e.state_code='REOPENED') and e.occurred_at<=new.occurred_at
          and not exists(select 1 from claim_events x where x.claim_id=cid
                         and x.state_code='REOPENED' and x.event_no>e.event_no)) then
         raise exception 'Unit event outside open claim period';
     end if;
     select state_code,event_no,occurred_at into previous_state,seq,latest_time
    from review_unit_events where review_unit_id=new.review_unit_id order by event_no desc limit 1;
    if new.event_no<>coalesce(seq,0)+1 or new.occurred_at<latest_time
      or (new.state_code='NOT_APPLICABLE' and exists(select 1 from claim_calculations r join claim_decisions d using(run_id) where r.review_unit_id=new.review_unit_id))
      or (new.state_code in ('NOT_APPLICABLE','REOPENED') and new.reason_code is null)
      or (coalesce(previous_state in ('CLOSED','NOT_APPLICABLE'),false)<>(new.state_code='REOPENED')) then
      raise exception 'Invalid claim review unit transition';
    end if;
  elsif tg_table_name in ('claim_calculations','review_cases','claim_decisions') then
    if tg_table_name='claim_decisions' then
      select x.state_code into previous_state from claim_calculations r join review_unit_events x using(review_unit_id)
      where r.run_id=new.run_id order by x.event_no desc limit 1;
    else
      select state_code into previous_state from review_unit_events where review_unit_id=new.review_unit_id
      order by event_no desc limit 1;
    end if;
    if previous_state in ('CLOSED','NOT_APPLICABLE') then raise exception 'Reopen claim review unit first'; end if;
  end if;
  return new;
end;
$$;

create function check_completion() returns trigger language plpgsql set search_path from current as $$
declare
 cid uuid;
 eid uuid;
begin
  if tg_table_name='claim_events' then
    if new.state_code<>'CLOSED' then return null; end if;
    cid:=new.claim_id;
    if not exists(select 1 from coverage_assessments where claim_id=cid)
      and not exists(select 1 from claim_review_units where claim_id=cid) then
      raise exception 'Empty case';
    end if;
    if exists(select 1 from opt_api.candidate_results h where h.claim_id=cid and h.reviewed_at>new.occurred_at)
     or exists(select 1 from opt_api.review_candidates c left join (select distinct on(claim_id,coverage_id,benefit_ref,procedure_id) *
     from opt_api.candidate_results where reviewed_at<=new.occurred_at
     order by claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at desc) x using(claim_id,coverage_id,benefit_ref,procedure_id)
     where c.claim_id=cid and (x.claim_id is null or (x.review_unit_id is not null and not exists(
     select 1 from claim_review_units e where e.review_unit_id=x.review_unit_id and e.claim_id=c.claim_id and e.coverage_id=c.coverage_id and e.benefit_ref=c.benefit_ref))))
     or exists(select 1 from v_unreviewed_benefits where claim_id=cid)
      or exists(select 1 from v_item_decisions where claim_id=cid and
       coalesce(state_code,'OPEN') not in ('CLOSED','NOT_APPLICABLE')) then
      raise exception 'Unreviewed benefit items or open claim review unit';
    end if;
    if exists(with current_items as (
       select distinct on(item_id) item_id,result_code from coverage_assessments
       where claim_id=cid order by item_id,assessed_at desc
      ), linked as (
       select distinct l.item_id from v_active_links l join claim_review_units e using(review_unit_id)
       where e.claim_id=cid
      ) select 1 from current_items a full join linked l using(item_id)
       where a.result_code is null or a.result_code='PENDING'
       or (a.result_code='MATCHED')<>(l.item_id is not null)) then
      raise exception 'Unresolved or inconsistent request';
    end if;
  else
    if new.state_code not in ('CLOSED','NOT_APPLICABLE') then return null; end if;
    eid:=new.review_unit_id;
    select claim_id into strict cid from claim_review_units where review_unit_id=eid;
    if (new.state_code='CLOSED')<>exists(select 1 from claim_calculations r join claim_decisions d using(run_id)
      join decision_seals s using(decision_id) where r.review_unit_id=eid and s.sealed_at<=new.occurred_at
       and not exists(select 1 from claim_decisions f where f.prior_decision_id=d.decision_id)
       and ((d.decision_code='DENIED' and d.prior_decision_id is null) or exists(
        select 1 from allocation_decisions a join allocation_seals z using(allocation_decision_id)
        where a.claim_decision_id=d.decision_id and z.sealed_at<=new.occurred_at
        and not exists(select 1 from allocation_decisions y where y.prior_allocation_decision_id=a.allocation_decision_id)))
       and not exists(select 1 from review_unit_events h where h.review_unit_id=eid and h.state_code='REOPENED'
       and h.event_no<new.event_no and h.occurred_at>=d.decided_at and h.reopen_kind='REASSESS'))
      or (new.state_code='NOT_APPLICABLE' and exists(select 1 from v_active_links where review_unit_id=eid)) then
      raise exception 'Missing determination or improper exclusion';
    end if;
  end if;
  if exists(select 1 from claim_review_units e join claim_calculations r using(review_unit_id)
    join v_allocation_versions d using(run_id) join awarded_benefits b using(allocation_decision_id) join benefit_installments i using(benefit_id)
    join benefit_allocations a using(installment_id)
    where e.claim_id=cid and (eid is null or eid=e.review_unit_id)
    and not exists(select 1 from v_current_deadlines p join late_interest_calculations c using(deadline_id)
     join late_interest_decisions q using(calculation_id)
     where p.review_unit_id=e.review_unit_id and p.purpose='PAYMENT'
     and (p.beneficiary_id=a.beneficiary_id or (p.beneficiary_id is null and not exists(
     select 1 from completeness_assessments h where h.review_unit_id=e.review_unit_id and h.beneficiary_id=a.beneficiary_id)
     and not exists(select 1 from document_requirements h where h.review_unit_id=e.review_unit_id and h.beneficiary_id=a.beneficiary_id))) and c.allocation_id=a.allocation_id
     and q.decided_at<=new.occurred_at and q.decided_at>=p.assessed_at
     and not exists(select 1 from late_interest_calculations w where w.allocation_id=a.allocation_id and w.calculated_at>c.calculated_at
       and w.calculated_at<=new.occurred_at)
     and not exists(select 1 from claim_decisions newer join claim_calculations rr using(run_id)
       where rr.review_unit_id=e.review_unit_id and newer.decided_at>q.decided_at)
     and not exists(select 1 from v_payment_parts y where y.allocation_id=a.allocation_id and y.principal_paid>0
       and greatest(y.paid_on,y.reversed_on)>c.until_on)
     and not exists(select 1 from v_interest_history v where v.allocation_id=a.allocation_id and v.decided_at>q.decided_at)))
  then raise exception 'Resolve interest, including explicit zero, before closure'; end if;
  if exists(select 1 from review_cases x join claim_review_units e using(review_unit_id)
     where e.claim_id=cid and (eid is null or e.review_unit_id=eid)
     and not exists(select 1 from review_outcomes y where y.review_id=x.review_id))
    or exists(select 1 from claim_review_units e join claim_calculations r using(review_unit_id)
     join v_allocation_versions d using(run_id) join awarded_benefits b using(allocation_decision_id)
     join benefit_installments i using(benefit_id) join benefit_allocations a using(installment_id)
     join v_allocation_balance v using(allocation_id)
     where e.claim_id=cid and (eid is null or e.review_unit_id=eid)
     and (v.in_transit<>0 or v.outstanding<>0 or v.interest_receivable<>0))
    or exists(select 1 from claim_review_units e join opt_api.claim_reserve_lines l using(review_unit_id)
     join opt_api.reserve_movements m using(reserve_line_id) where e.claim_id=cid
     and (eid is null or e.review_unit_id=eid) group by l.reserve_line_id having sum(m.delta_amount)<>0) then
    raise exception 'Unresolved review, payment or reserve';
  end if;
  return null;
end;
$$;

create function gate_followup() returns trigger language plpgsql set search_path from current as $$
declare
 eid uuid;
begin
  if tg_table_name='coverage_effectivity' then
    if new.recorded_at>clock_timestamp() then raise exception 'Future recording'; end if;
    return new;
  elsif tg_table_name='payout_reversals' then
    if exists(select 1 from payout_lines p join benefit_allocations a using(allocation_id)
      join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
      join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
      where p.payment_ref=new.payment_ref and
       (select state_code from review_unit_events where review_unit_id=r.review_unit_id order by event_no desc limit 1)
       in ('CLOSED','NOT_APPLICABLE')) then raise exception 'Reopen before reversal'; end if;
    return new;
  elsif tg_table_name in ('item_review_units','review_unit_losses') then
    eid:=case when tg_op='DELETE' then old.review_unit_id else new.review_unit_id end;
    if exists(select 1 from claim_calculations where review_unit_id=eid) then raise exception 'Association already used'; end if;
  elsif tg_table_name='reserve_movements' then
    select review_unit_id into strict eid from opt_api.claim_reserve_lines where reserve_line_id=new.reserve_line_id;
  else
    select r.review_unit_id into strict eid from benefit_allocations a join benefit_installments i using(installment_id)
    join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
    where a.allocation_id=new.allocation_id;
  end if;
  if (select state_code from review_unit_events where review_unit_id=eid order by event_no desc limit 1)
     in ('CLOSED','NOT_APPLICABLE') then raise exception 'Reopen claim review unit first'; end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end;
$$;

create trigger v5_verify_contract_link before insert on coverage_relations
for each row execute function verify_contract_link();

create trigger v5_verify_contract_link before insert on benefit_term_applications
for each row execute function verify_contract_link();

create trigger v5_verify_run_basis before insert on claim_decisions
for each row execute function verify_run_basis();

create constraint trigger v5_check_revision_source after insert on incident_revisions deferrable initially deferred
for each row execute function check_revision_source();

create trigger v5_check_revision_source before insert on revision_evidence
for each row execute function check_revision_source();

create trigger v5_check_revision_source before insert on revision_causes
for each row execute function check_revision_source();

create constraint trigger v5_verify_review after insert on review_cases deferrable initially deferred
for each row execute function verify_review();

create constraint trigger v5_verify_review after insert on review_decisions deferrable initially deferred
for each row execute function verify_review();

create constraint trigger v5_verify_review after insert on review_outcomes deferrable initially deferred
for each row execute function verify_review();

create trigger v5_guard_run before insert on run_reviews
for each row execute function guard_run();

create trigger v5_guard_run before insert on run_limits
for each row execute function guard_run();

create trigger v5_guard_run before insert on run_expenses
for each row execute function guard_run();


create constraint trigger v5_check_money_source after insert on recovery_sources deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source after insert on claim_recoveries deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source after insert on recovery_receipts deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source after insert on decision_recoveries deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source after insert on payout_reversals deferrable initially deferred
for each row execute function check_money_source();

--@if reserves
create constraint trigger v5_check_money_source after insert on reserve_reversals deferrable initially deferred
for each row execute function check_money_source();
--@end

create trigger v5_check_expenses after insert on expense_allocations
for each row execute function check_expenses();

create trigger v5_check_expenses after insert on run_expenses
for each row execute function check_expenses();

create trigger iso before update on expense_lines
for each row execute function require_serializable();

create trigger v5_check_expenses after update on expense_lines
for each row execute function check_expenses();

create constraint trigger v5_require_seal after insert on claim_decisions deferrable initially deferred
for each row execute function require_seal();

create trigger v5_inspect_seal before insert on decision_seals
for each row execute function inspect_seal();

create trigger v5_freeze_decision_set before insert on decision_deaths
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on decision_causes
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on decision_findings
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on decision_survival
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on awarded_benefits
for each row execute function freeze_decision_set();

--@if payment_options
create trigger v5_freeze_decision_set before insert on premium_waivers
for each row execute function freeze_decision_set();
create trigger v5_freeze_decision_set before insert on fund_redemptions
for each row execute function freeze_decision_set();
--@end

create trigger v5_freeze_decision_set before insert on beneficiary_findings
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on benefit_installments
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on installment_survival
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on installment_findings
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on benefit_allocations
for each row execute function freeze_decision_set();

--@if loss
create trigger v5_freeze_decision_set before insert on decision_losses
for each row execute function freeze_decision_set();
create trigger v5_freeze_decision_set before insert on liability_shares
for each row execute function freeze_decision_set();
--@end

create trigger v5_freeze_decision_set before insert on beneficiary_finding_evidence
for each row execute function freeze_decision_set();

--@if loss
create trigger v5_freeze_decision_set before insert on loss_assessment_evidence
for each row execute function freeze_decision_set();
--@end

create trigger v5_freeze_decision_set before insert on decision_evidence
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on limit_movements
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on decision_recoveries
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set before insert on decision_offsets
for each row execute function freeze_decision_set();

create trigger v5_check_claim_gate before insert on claim_events
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on review_unit_events
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on review_cases
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on claim_decisions
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on claim_calculations
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on coverage_assessments
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on claim_targets
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert on claim_identities
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate before insert or update on claim_review_units
for each row execute function check_claim_gate();

create constraint trigger v5_check_completion after insert on claim_events deferrable initially deferred
for each row execute function check_completion();

create constraint trigger v5_check_completion after insert on review_unit_events deferrable initially deferred
for each row execute function check_completion();

--@if reserves
create trigger v5_gate_followup before insert on reserve_movements
for each row execute function gate_followup();
--@end

create trigger v5_gate_followup before insert on settlement_adjustments
for each row execute function gate_followup();

create trigger v5_gate_followup before insert on payout_reversals
for each row execute function gate_followup();

create trigger v5_gate_followup before insert on instruction_lines
for each row execute function gate_followup();

create trigger iso before insert or delete on item_review_units
for each row execute function require_serializable();

create trigger v5_gate_followup before insert or delete on item_review_units
for each row execute function gate_followup();

--@if loss
create trigger iso before insert or delete on review_unit_losses
for each row execute function require_serializable();
create trigger v5_gate_followup before insert or delete on review_unit_losses
for each row execute function gate_followup();
--@end

create trigger v5_gate_followup before insert on coverage_effectivity
for each row execute function gate_followup();

create function fixed_allocation_context() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='recovery_sources' then
    if exists(select 1 from decision_recoveries x join allocation_seals s using(allocation_decision_id)
         where x.recovery_id=new.recovery_id) then raise exception 'Recovery sealed'; end if;
  elsif tg_table_name='collection_authorities' then
    if exists(select 1 from payment_events where instruction_id=new.instruction_id)
      or exists(select 1 from payouts where instruction_id=new.instruction_id) then
      raise exception 'Authorization too late';
    end if;
  elsif tg_table_name='claim_targets' then
    if not exists(select 1 from policy_claims c join policy_coverages g using(policy_id)
      join coverage_subjects t using(coverage_id) where c.claim_id=new.claim_id
      and t.subject_id=new.subject_id) then
      raise exception 'Unknown insured target for policy';
    end if;
  end if;
  return new;
end;
$$;

create trigger freeze_sources before insert on recovery_sources
for each row execute function fixed_allocation_context();
--@if payment_options
create trigger authorize_before_sending before insert on collection_authorities
for each row execute function fixed_allocation_context();
--@end
create trigger validate_claim_target before insert on claim_targets
for each row execute function fixed_allocation_context();

create function validate_scope() returns trigger language plpgsql set search_path from current as $$
declare
  e claim_review_units%rowtype;
  s limit_scopes%rowtype;
begin
  select * into strict s from limit_scopes where scope_ref=new.scope_ref;
  if not exists(select 1 from limit_programs where program_ref=new.program_ref and scope_kind=s.scope_kind) then
    raise exception 'Scope mismatch';
  end if;
  if tg_table_name='limit_accounts' then
    if exists(select 1 from limit_accounts a where a.scope_ref=s.scope_ref and a.program_ref=new.program_ref
      and daterange(a.valid_from,a.valid_until,'[)') && daterange(new.valid_from,new.valid_until,'[)')) then
      raise exception 'Overlapping account period';
    end if;
    return new;
  end if;
  select * into strict e from claim_review_units where review_unit_id=new.review_unit_id;
  if not exists(select 1 from coverage_limits c where c.coverage_id=e.coverage_id
    and c.benefit_ref=e.benefit_ref and c.program_ref=new.program_ref)
    or (s.subject_id is not null and s.subject_id<>e.subject_id)
    or (s.incident_id is not null and not exists(select 1 from review_unit_incidents x
      where x.review_unit_id=e.review_unit_id and x.incident_id=s.incident_id))
    or (s.party_id is not null and s.party_id is distinct from insured_person(e.review_unit_id))
    or exists(select 1 from claim_calculations r where r.review_unit_id=e.review_unit_id) then
    raise exception 'Wrong or late account assignment';
  end if;
  return new;
end;
$$;

create function check_run_context() returns trigger language plpgsql set search_path from current as $$
declare
  r claim_calculations%rowtype;
  e claim_review_units%rowtype;
 person_key uuid;
begin
  select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
  select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
  person_key:=insured_person(e.review_unit_id);
  if not exists(select 1 from evidence_records where evidence_id=r.snapshot_id and received_at<=r.knowledge_at)
    or exists(select 1 from run_basis_dates x join evidence_records y using(evidence_id)
         where x.run_id=r.run_id and y.received_at>r.knowledge_at)
    or exists(select 1 from review_unit_scopes s join evidence_records z using(evidence_id)
         where s.review_unit_id=e.review_unit_id and z.received_at>r.knowledge_at)
    or not exists(select 1 from run_incidents where run_id=r.run_id)
     and not exists(select 1 from benefit_due_events where review_unit_id=e.review_unit_id) then
    raise exception 'Missing occurrence, due event or timely snapshot';
  end if;
  if not exists(select 1 from benefit_occurrences o join evidence_records v on v.evidence_id=o.basis_id
    where o.claim_id=e.claim_id and o.coverage_id=e.coverage_id and o.benefit_ref=e.benefit_ref
     and o.subject_id=e.subject_id and o.occurrence_ref=e.occurrence_ref and v.received_at<=r.knowledge_at) then
    raise exception 'Occurrence unknown at calculation cutoff'; end if;
  if exists(select 1 from claim_identities j where j.claim_id=e.claim_id and j.reviewed_at<=r.knowledge_at)
    and not exists(select 1 from run_identities x where x.run_id=r.run_id) then
    raise exception 'Explicitly select identity findings';
  end if;
  if exists(select 1 from run_identities x join identity_reviews y using(identity_entry_id,reviewed_at)
    where x.run_id=r.run_id and (y.party_id is null or y.reviewed_at>r.knowledge_at
     or not exists(select 1 from claim_identities j where j.claim_id=e.claim_id
      and j.identity_entry_id=x.identity_entry_id and j.reviewed_at=x.reviewed_at))) then
    raise exception 'Invalid identity version';
  end if;
  if exists(select 1 from benefit_eligibility_periods p join claim_calculations earlier using(run_id)
    join claim_decisions v on v.run_id=earlier.run_id where earlier.review_unit_id=e.review_unit_id)
    and new.decision_code<>'DENIED' and not exists(select 1 from benefit_eligibility_periods p where p.run_id=r.run_id) then
    raise exception 'Restate continuing benefit periods on revision';
  end if;
  if exists(select 1 from calculation_inputs i where i.run_id=r.run_id and not exists(
     select 1 from input_evidence b where b.run_id=i.run_id and b.input_code=i.input_code and b.item_no=i.item_no)) then
    raise exception 'Missing input provenance';
  end if;
  if exists(select 1 from benefit_term_applications a where a.coverage_id=e.coverage_id and a.benefit_ref=e.benefit_ref
     and not exists(select 1 from run_terms t where t.run_id=r.run_id and t.modifier_id=a.modifier_id))
    or exists(select 1 from run_terms t where t.run_id=r.run_id and (
     not exists(select 1 from benefit_term_applications a where a.coverage_id=e.coverage_id
       and a.benefit_ref=e.benefit_ref and a.modifier_id=t.modifier_id)
     or (t.result_code='APPLIED' and coverage_status(t.modifier_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at,r.run_id)
       is distinct from 'ACTIVE')))
    or exists(select 1 from run_terms t where t.run_id=r.run_id and t.result_code='APPLIED'
          and not exists(select 1 from run_clauses a join coverage_clauses c using(coverage_clause_id)
            join rule_modifiers m on m.modifier_clause_version_id=c.clause_version_id
            where a.run_id=t.run_id and c.coverage_id=t.modifier_id and m.rule_version_id=r.rule_version_id))
       or exists(select 1 from rule_modifiers m where m.rule_version_id=r.rule_version_id
          and not exists(select 1 from run_clauses a join coverage_clauses c using(coverage_clause_id)
            join run_terms t on t.run_id=a.run_id and t.modifier_id=c.coverage_id
            where a.run_id=r.run_id and t.result_code='APPLIED' and c.clause_version_id=m.modifier_clause_version_id)) then
        raise exception 'Incorrect modifier set';
  end if;
  if exists(select 1 from required_reviews q where q.rule_version_id=r.rule_version_id and
    (select x.result_code from run_reviews x where x.run_id=r.run_id and x.stage_code=q.stage_code
     order by x.step_no desc limit 1) is distinct from 'AUTHORIZED')
    or exists(select 1 from run_reviews x where x.run_id=r.run_id and x.actor_ref=r.prepared_by
     and x.result_code='AUTHORIZED') then raise exception 'Approval incomplete or self-approved'; end if;
  if new.decision_code<>'DENIED' and exists(select 1 from run_group_basis g join party_assignments j using(assignment_id)
    join group_coverage_units u on u.unit_id=j.unit_id and u.coverage_id=e.coverage_id
    where g.run_id=r.run_id and not exists(select 1 from plan_benefits b where b.plan_ref=u.plan_ref
     and b.coverage_id=e.coverage_id and b.benefit_ref=e.benefit_ref)) then raise exception 'Plan excludes item'; end if;
  if new.decision_code<>'DENIED' and coalesce(new.cash_entitlement,0)>0 and exists(select 1 from coverage_benefits z
    where z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.expense_pool is not null)
    and not exists(select 1 from opt_api.run_expenses x where x.run_id=r.run_id) then
    raise exception 'Missing expense recognition';
  end if;
  if exists(select 1 from opt_api.run_expenses x where x.run_id=r.run_id) and not exists(select 1 from coverage_benefits z where z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.expense_pool is not null) then raise exception 'Contract must define reimbursement pool'; end if;
  if exists(select 1 from opt_api.run_expenses x join opt_api.expense_encounters link using(receipt_ref,line_no,split_no) join opt_api.medical_encounters m using(encounter_id)
    join incident_parties p on p.incident_party_id=m.incident_party_id
    where x.run_id=r.run_id and (((case when m.encounter_type='VETERINARY' then claim.vet83(r.run_id,e.subject_id,p.incident_party_id,'E',m.encounter_id) else p.party_id=insured_person(e.review_unit_id) or exists(select 1 from opt_api.affected_parties h join subject_liabilities l on l.subject_id=e.subject_id where h.review_unit_id=e.review_unit_id and h.incident_party_id=p.incident_party_id) end)) is not true
     or not exists(select 1 from run_incidents i join incident_revisions v using(revision_id)
             where i.run_id=x.run_id and v.incident_id=p.incident_id)
     or not exists(select 1 from opt_api.item_expenses l join item_review_units h using(item_id)
             where h.review_unit_id=e.review_unit_id and l.receipt_ref=x.receipt_ref and l.line_no=x.line_no))) then
    raise exception 'Expense not attributable to request, person and incident';
  end if;
  return new;
end;
$$;

create function installment_payable(iid uuid) returns boolean language sql stable set search_path from current as $$
  select coalesce((select state_code from installment_events x where x.installment_id=iid
           order by event_no desc limit 1),'RELEASED')='RELEASED'
    and (not exists(select 1 from benefit_eligibility_periods p where p.run_id=latest.run_id)
      or exists(select 1 from benefit_eligibility_periods p where p.run_id=latest.run_id
           and p.state_code<>'SUSPENDED' and daterange(p.valid_from,p.valid_until,'[)') @> i.entitlement_on))
    and latest.decision_code<>'DENIED'
  from benefit_installments i join awarded_benefits b using(benefit_id)
  join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
  cross join lateral (select x.run_id,x.decision_code from claim_calculations j join claim_decisions x using(run_id)
     where j.review_unit_id=r.review_unit_id order by x.decided_at desc limit 1) latest
  where i.installment_id=iid
$$;

create function protect_payment() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='installment_events' then
    if new.event_no<>(select coalesce(max(event_no),0)+1 from installment_events where installment_id=new.installment_id)
     or exists(select 1 from installment_events where installment_id=new.installment_id and state_code='CANCELLED')
     or exists(select 1 from benefit_allocations a join v_allocation_balance v using(allocation_id)
         where a.installment_id=new.installment_id and (v.principal_pending<>0
         or (new.state_code='CANCELLED' and v.principal_open<>0))) then
      raise exception 'Resolve pending payment or balance before changing installment';
    end if;
  elsif tg_table_name='instruction_lines' then
    if not exists(select 1 from benefit_allocations a where a.allocation_id=new.allocation_id
           and (new.interest_amount=new.reserved_amount or installment_payable(a.installment_id))) then raise exception 'Payment suspended'; end if;
  elsif tg_table_name='payouts' then
    if exists(select 1 from instruction_lines l join benefit_allocations a using(allocation_id)
         where l.instruction_id=new.instruction_id and l.reserved_amount>l.interest_amount and installment_payable(a.installment_id) is not true)
      then raise exception 'Reconcile suspended payment before posting'; end if;
  elsif tg_table_name='settlement_adjustments' then
    if new.adjustment_code<>'REVISION' and not exists(select 1 from settlement_authorizations x
     where x.authorization_ref=new.adjustment_ref and x.allocation_id=new.allocation_id
      and x.adjustment_code=new.adjustment_code and x.amount=new.amount) then
      raise exception 'Missing exact authorized adjustment';
    end if;
  elsif tg_table_name='reserve_movements' then
    if exists(select 1 from (select sum(sum(delta_amount)) over(order by posted_on) balance
       from opt_api.reserve_movements where reserve_line_id=new.reserve_line_id group by posted_on) x
       where balance<0) then raise exception 'Negative daily reserve'; end if;
  else
    if exists(select 1 from payment_instructions q join instruction_lines l using(instruction_id)
     join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
     join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
     join claim_review_units e using(review_unit_id) join policy_claims c using(claim_id)
     left join opt_api.fx_confirmations f on f.instruction_id=q.instruction_id
     where q.instruction_id=new.instruction_id
     group by c.currency_code,q.currency_code,q.requested_amount,f.rate,f.rounding_scale
     having (c.currency_code=q.currency_code and f.rate is not null)
       or (c.currency_code<>q.currency_code and f.rate is null)) then
      raise exception 'Invalid FX confirmation';
    end if;
  end if;
  return new;
end;
$$;

create function check_direction() returns trigger language plpgsql set search_path from current as $$
declare
 target uuid;
begin
  select review_unit_id into strict target from v_allocation_delta where allocation_decision_id=new.allocation_decision_id;
  if exists(select 1 from benefit_allocations a join v_allocation_balance x using(allocation_id)
    join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
    join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
    where r.review_unit_id=target and x.principal_pending>0 and installment_payable(i.installment_id) is not true) then
    raise exception 'Resolve pending transfers before suspending an obligation';
  end if;
  if exists(select 1 from period_rights p join benefit_obligations o using(obligation_id)
    where p.allocation_decision_id=new.allocation_decision_id and o.review_unit_id<>target)
  or exists(select 1 from awarded_benefits b join benefit_installments i using(benefit_id) join benefit_obligations o using(obligation_id)
    where b.allocation_decision_id=new.allocation_decision_id and o.review_unit_id<>target)
  or exists(select 1 from beneficiary_findings f where f.allocation_decision_id=new.allocation_decision_id
    and coalesce(f.right_amount,0)<>coalesce((select sum(p.amount) from period_rights p where p.allocation_decision_id=f.allocation_decision_id and p.beneficiary_id=f.beneficiary_id),0))
  or exists(with expected as (
    select p.beneficiary_id,p.obligation_id,sum(case when p.allocation_decision_id=new.allocation_decision_id then p.amount else -p.amount end) as qty
    from period_rights p join v_allocation_versions d on d.allocation_decision_id=new.allocation_decision_id
    where p.allocation_decision_id in (d.allocation_decision_id,d.prior_allocation_decision_id) group by p.beneficiary_id,p.obligation_id)
    select 1 from expected f full join (select * from v_period_postings where allocation_decision_id=new.allocation_decision_id) x using(beneficiary_id,obligation_id)
    where coalesce(f.qty,0)<>coalesce(x.booked,0) or coalesce(x.increases,0)<>greatest(coalesce(f.qty,0),0))
  or exists(select 1 from awarded_benefits nb join benefit_installments ni using(benefit_id) join benefit_allocations na using(installment_id)
    join benefit_allocations oa on oa.beneficiary_id=na.beneficiary_id join benefit_installments oi on oi.installment_id=oa.installment_id
    join v_recovery_open rs on rs.allocation_id=oa.allocation_id join claim_recoveries rr on rr.recovery_id=rs.recovery_id
    where nb.allocation_decision_id=new.allocation_decision_id and oi.obligation_id=ni.obligation_id and rr.review_unit_id=target
    and rs.uncollected>0)
  or exists(select 1 from decision_recoveries d join recovery_sources z using(recovery_id)
    join benefit_allocations a using(allocation_id) join v_allocation_balance v using(allocation_id)
    where d.allocation_decision_id=new.allocation_decision_id and (v.principal_pending>0 or v.principal_open>0))
  then raise exception 'Reconcile by beneficiary and entitlement date before collection';
  end if;
  return new;
end;
$$;

create view v_unassigned_items with (security_invoker=true) as
select i.submission_id,i.item_id from submission_items i
where not exists(select 1 from claim_item_assignments a where a.item_id=i.item_id);

create function verify_dispatch() returns trigger language plpgsql set search_path from current as $$
declare
 cid uuid;
begin
  if tg_table_name='item_review_units' then
    select claim_id into strict cid from claim_review_units where review_unit_id=new.review_unit_id;
  else
    cid:=new.claim_id;
  end if;
  if tg_table_name='benefit_occurrences' then
    if not exists(select 1 from policy_claims c join policy_coverages g using(policy_id)
     join claim_targets t using(claim_id) where c.claim_id=cid and g.coverage_id=new.coverage_id
     and t.subject_id=new.subject_id) then raise exception 'Wrong occurrence scope'; end if;
  elsif tg_table_name in ('item_review_units','coverage_assessments') then
    if not exists(select 1 from claim_item_assignments where claim_id=cid and item_id=new.item_id) then
      raise exception 'Assign item before reviewing';
    end if;
  elsif tg_table_name='claim_events' then
    if new.state_code='CLOSED' and exists(select 1 from coverage_assessments z where z.claim_id=cid and z.assessed_at>new.occurred_at) then raise exception 'Close time predates assessment'; end if;
    if new.state_code='CLOSED' and exists(select 1 from claim_item_assignments a join submission_items i using(item_id)
      where a.claim_id=cid and (exists(select 1 from v_unassigned_items u where u.submission_id=i.submission_id)
       or not exists(select 1 from coverage_assessments z where z.claim_id=cid
           and z.item_id=a.item_id and z.assessed_at between a.assigned_at and new.occurred_at))) then
      raise exception 'Unassigned sibling item or missing assessment';
    end if;
  end if;
  return new;
end;
$$;

create function verify_resolution() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='review_outcomes' then
    if not exists(select 1 from review_evidence x join evidence_records y using(evidence_id)
           where x.review_id=new.review_id and y.received_at<=new.closed_at)
      or exists(select 1 from review_cases c where c.review_id=new.review_id and (c.review_kind='APPEAL' or new.replacement_id is not null or new.result_code='REVISED')
       and (new.result_code not in ('UPHELD','REVISED')
        or (new.result_code='REVISED')<>(new.replacement_id is not null)
        or (new.replacement_id is not null and not exists(select 1 from review_decisions x
         join claim_decisions d on d.prior_decision_id=x.decision_id join decision_seals s on s.decision_id=d.decision_id
         where x.review_id=c.review_id and d.decision_id=new.replacement_id
         and d.decided_at>=c.opened_at and s.sealed_at<=new.closed_at)))) then
      raise exception 'Invalid review replacement or supporting evidence';
    end if;
  elsif tg_table_name in ('review_evidence','review_decisions') then
    if exists(select 1 from review_outcomes where review_id=new.review_id) then raise exception 'Review sealed'; end if;
  else
    if new.state_code='CLOSED' and exists(select 1 from claim_calculations r join claim_decisions d using(run_id)
       where r.review_unit_id=new.review_unit_id and (
       not exists(select 1 from decision_notices n join evidence_records z using(evidence_id)
             where n.decision_id=d.decision_id and z.received_at between d.decided_at and new.occurred_at)
       or exists(select 1 from awarded_benefits b join opt_api.premium_waivers w using(benefit_id)
        where b.allocation_decision_id in (select allocation_decision_id from allocation_decisions where claim_decision_id=d.decision_id) and not exists(select 1 from opt_api.waiver_events v
        where v.benefit_id=w.benefit_id and v.premium_ref=w.premium_ref and v.starts_on=w.starts_on)))) then
      raise exception 'Missing notification or waiver implementation';
    end if;
  end if;
  return new;
end;
$$;

create trigger v6_guard_run before insert on run_basis_dates
for each row execute function guard_run();

create trigger v6_guard_run before insert on run_terms
for each row execute function guard_run();

create trigger v6_guard_run before insert on run_identities
for each row execute function guard_run();

create trigger v6_guard_run before insert on input_evidence
for each row execute function guard_run();

create trigger v6_freeze_basis before insert on run_basis_dates
for each row execute function freeze_basis();

create trigger iso before insert or update on benefit_due_events
for each row execute function require_serializable();

create trigger v6_freeze_basis before insert or update on benefit_due_events
for each row execute function freeze_basis();

create trigger iso before insert or update on member_eligibility
for each row execute function require_serializable();

create trigger v6_freeze_basis before insert or update on member_eligibility
for each row execute function freeze_basis();

create trigger v6_check_claim_gate before insert on benefit_occurrences
for each row execute function check_claim_gate();

create trigger v6_check_claim_gate before insert on claim_item_assignments
for each row execute function check_claim_gate();

create trigger v6_verify_dispatch before insert on benefit_occurrences
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch before insert on item_review_units
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch before insert on coverage_assessments
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch before insert on claim_events
for each row execute function verify_dispatch();

create constraint trigger v6_verify_resolution after insert on review_outcomes deferrable initially deferred
for each row execute function verify_resolution();

create constraint trigger v6_verify_resolution after insert on review_unit_events deferrable initially deferred
for each row execute function verify_resolution();

create trigger v6_verify_resolution before insert on review_evidence
for each row execute function verify_resolution();

create trigger v6_verify_resolution before insert on review_decisions
for each row execute function verify_resolution();

create trigger v6_check_run_context before insert on claim_decisions
for each row execute function check_run_context();

create trigger v6_validate_scope before insert on limit_accounts
for each row execute function validate_scope();

create trigger v6_validate_scope before insert on review_unit_scopes
for each row execute function validate_scope();

create trigger v6_protect_payment before insert on installment_events
for each row execute function protect_payment();

create constraint trigger v6_protect_payment after insert on settlement_adjustments deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment after insert on instruction_lines deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment after insert on payouts deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment after insert on payment_instructions deferrable initially deferred
for each row execute function protect_payment();

--@if payment_options
create constraint trigger v6_protect_payment after insert on fx_confirmations deferrable initially deferred
for each row execute function protect_payment();
--@end

--@if reserves
create constraint trigger v6_protect_payment after insert on reserve_movements deferrable initially deferred
for each row execute function protect_payment();
--@end

create trigger direction14 before insert on allocation_seals
for each row execute function check_direction();

create function preserve_ledger_basis() returns trigger language plpgsql set search_path from current as $$
begin
  if tg_table_name='review_unit_incidents' then
    if exists(select 1 from review_unit_scopes x join limit_scopes s using(scope_ref)
      where x.review_unit_id=old.review_unit_id and s.incident_id=old.incident_id)
     then raise exception 'Incident owns an assigned limit'; end if;
    return old;
  elsif tg_table_name='coverage_assessments' then
    if new.assessed_at<(select assigned_at from claim_item_assignments where
      item_id=new.item_id and claim_id=new.claim_id) then raise exception 'Assessment before assignment'; end if;
    if new.result_code='TRANSFERRED' and not exists(select 1 from claim_links k
       join claim_item_assignments a on a.claim_id=k.related_id
       where k.claim_id=new.claim_id and a.item_id=new.item_id)
       then raise exception 'Missing receiving assignment'; end if;
  elsif tg_table_name='claim_links' then
    if exists(with recursive related(id) as (
      select new.related_id union select k.related_id from claim_links k join related p on k.claim_id=p.id
    ) select 1 from related where id=new.claim_id) then raise exception 'Case transfer cycle'; end if;
  elsif tg_table_name='installment_events' then
    if exists(select 1 from installment_events where installment_id=new.installment_id
       and event_no=new.event_no-1 and state_code=new.state_code)
      or (new.event_no=1 and new.state_code='RELEASED') then raise exception 'Invalid payment hold change'; end if;
  elsif tg_table_name='benefit_eligibility_periods' then
    if new.state_code='SUSPENDED' and exists(select 1 from claim_calculations r join claim_calculations earlier
      on earlier.review_unit_id=r.review_unit_id join v_allocation_versions d on d.run_id=earlier.run_id
      join awarded_benefits b using(allocation_decision_id) join benefit_installments i using(benefit_id)
      join benefit_allocations a using(installment_id) join v_allocation_balance v using(allocation_id)
      where r.run_id=new.run_id and v.principal_pending>0
       and daterange(new.valid_from,new.valid_until,'[)') @> i.entitlement_on) then
      raise exception 'Resolve pending bank transactions before suspension';
    end if;
  end if;
  return new;
end;
$$;

create trigger enforce_case_link before insert on claim_links
for each row execute function preserve_ledger_basis();
create trigger protect_scope_incident before delete on review_unit_incidents
for each row execute function preserve_ledger_basis();
create trigger validate_assignment before insert on coverage_assessments
for each row execute function preserve_ledger_basis();
create trigger validate_hold before insert on installment_events
for each row execute function preserve_ledger_basis();
create trigger validate_suspension before insert on benefit_eligibility_periods
for each row execute function preserve_ledger_basis();

create function validate_history8() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='assessment_relations' then
 if exists(select 1 from run_assessments where determination_id=new.replacement_id)
  or not exists(select 1 from v_assessments a join v_assessments b using(assessment_case_id)
   where a.determination_id=new.previous_id and b.determination_id=new.replacement_id and b.assessed_at>a.assessed_at
   and (new.relation_type not in ('PROGRESSION','CONFIRMATION','REASSESSMENT') or b.effective_on>=a.effective_on)
   and (new.relation_type<>'CONFIRMATION' or b.result_code=a.result_code)
   and (new.relation_type='REVOCATION')=(b.result_code='REVOKED'))
 then raise exception 'Invalid or frozen assessment relation'; end if;
 elsif tg_table_name='diagnosis_sources' then
 if exists(select 1 from opt_api.assessment_diagnoses where fact_version_id=new.fact_version_id)
  or exists(select 1 from evidence_records f join opt_api.diagnosis_versions v on v.fact_version_id=new.fact_version_id
    where f.evidence_id=new.evidence_id and f.received_at>v.recorded_at)
 then raise exception 'Frozen or premature source'; end if;
 elsif tg_table_name='diagnosis_versions' then
 if exists(select 1 from opt_api.diagnosis_versions where fact_ref=new.fact_ref and
   (recorded_at>=new.recorded_at or incident_party_id<>new.incident_party_id))
 then raise exception 'Append fact versions in order'; end if;
 elsif tg_table_name='decision_exceptions' then
 if exists(select 1 from claim_decisions where run_id=new.run_id) then raise exception 'Already decided'; end if;
 elsif tg_table_name='document_requirements' then
 if exists(select 1 from completeness_assessments c where c.review_unit_id=new.review_unit_id and (new.beneficiary_id is null or c.beneficiary_id=new.beneficiary_id) and c.assessed_at>=new.requested_at)
 then raise exception 'Backdated document request'; end if;
 elsif tg_table_name='requirement_assessments' then
 if not exists(select 1 from document_requirements d where d.requirement_id=new.requirement_id and d.requested_at<=new.assessed_at
  and not exists(select 1 from completeness_assessments c where c.review_unit_id=d.review_unit_id and (d.beneficiary_id is null or c.beneficiary_id=d.beneficiary_id) and c.assessed_at>=new.assessed_at))
 then raise exception 'Document determination outside open window'; end if;
 elsif tg_table_name='requirement_evidence' then
 if not exists(select 1 from requirement_assessments f join document_requirements d using(requirement_id)
  join evidence_records s on s.evidence_id=new.evidence_id where f.finding_id=new.finding_id and s.received_at<=f.assessed_at
  and not exists(select 1 from completeness_assessments c where c.review_unit_id=d.review_unit_id and (d.beneficiary_id is null or c.beneficiary_id=d.beneficiary_id) and c.assessed_at>=f.assessed_at))
 then raise exception 'Invalid document evidence time'; end if;
 elsif tg_table_name='completeness_assessments' then
 if exists(select 1 from completeness_assessments where review_unit_id=new.review_unit_id and beneficiary_id is not distinct from new.beneficiary_id and assessed_at>=new.assessed_at)
  or (new.complete_on is not null and exists(select 1 from document_requirements d
  left join lateral (select * from requirement_assessments x where x.requirement_id=d.requirement_id and x.assessed_at<=new.assessed_at
   order by x.assessed_at desc limit 1) h on true
  where d.review_unit_id=new.review_unit_id and (d.beneficiary_id is null or d.beneficiary_id=new.beneficiary_id) and d.requested_at<=new.assessed_at and
  (coalesce(h.result_code,'MISSING')='MISSING' or not exists(select 1 from requirement_evidence z where z.finding_id=h.finding_id))))
 then raise exception 'Unresolved requirement or stale completeness'; end if;
 elsif tg_table_name='claim_deadlines' then
 if not exists(select 1 from completeness_assessments c join claim_review_units e using(review_unit_id)
  join benefit_deadline_rules b using(coverage_id,benefit_ref)
  where c.completeness_id=new.completeness_id and c.assessed_at<=new.assessed_at and b.rule_ref=new.rule_ref
   and (new.purpose='REVIEW' or c.complete_on is not null))
 then raise exception 'Invalid deadline basis'; end if;
 elsif tg_table_name='candidate_results' then
  if new.review_unit_id is not null and not exists(select 1 from claim_review_units u
    where u.review_unit_id=new.review_unit_id and u.claim_id=new.claim_id
    and u.coverage_id=new.coverage_id and u.benefit_ref=new.benefit_ref)
  then raise exception 'Candidate belongs to another coverage or claim'; end if;
 if not exists(select 1 from opt_api.review_candidates c join evidence_records z using(evidence_id)
   where c.claim_id=new.claim_id and c.coverage_id=new.coverage_id and c.benefit_ref=new.benefit_ref
   and c.procedure_id=new.procedure_id and z.received_at<=new.reviewed_at)
  or exists(select 1 from opt_api.candidate_results c where c.claim_id=new.claim_id and c.coverage_id=new.coverage_id
   and c.benefit_ref=new.benefit_ref and c.procedure_id=new.procedure_id and c.reviewed_at>=new.reviewed_at)
 then raise exception 'Append candidate result in order'; end if;
 end if;
 return new;
end;
$$;

create function check_cash8() returns trigger language plpgsql set search_path from current as $$
declare
 rid uuid;
begin
 if tg_table_name='interest_returns' then
  if not exists(select 1 from v_allocation_balance a where a.allocation_id=new.allocation_id
   and a.net_interest_paid>=a.interest_due and a.interest_available>=0)
  then raise exception 'Excess interest refund'; end if;
  return null;
 end if;
 select recovery_id into strict rid from recovery_receipts where receipt_key=new.receipt_key;
 if exists(select 1 from recovery_sources where recovery_id=rid) or tg_table_name='recovery_applications' then
  if (select sum(amount) from recovery_applications where receipt_key=new.receipt_key) is distinct from
   (select amount from recovery_receipts where receipt_key=new.receipt_key)
   or exists(select 1 from recovery_applications h left join v_recovery_open s
    on s.recovery_id=rid and s.allocation_id=h.allocation_id and s.payment_ref=h.payment_ref
    where h.receipt_key=new.receipt_key and (s.recovery_id is null or s.uncollected<0))
  then raise exception 'Invalid recovery distribution'; end if;
 end if;
 return null;
end;
$$;
--@if medical
create trigger validate8 before insert on candidate_results for each row execute function validate_history8();
--@end
create trigger validate8 before insert on claim_deadlines for each row execute function validate_history8();
create trigger validate8 before insert on assessment_relations for each row execute function validate_history8();
--@if medical
create trigger validate8 before insert on diagnosis_versions for each row execute function validate_history8();
create trigger validate8 before insert on diagnosis_sources for each row execute function validate_history8();
--@end
create trigger validate8 before insert on decision_exceptions for each row execute function validate_history8();
create trigger validate8 before insert on document_requirements for each row execute function validate_history8();
create trigger validate8 before insert on requirement_assessments for each row execute function validate_history8();
create trigger validate8 before insert on requirement_evidence for each row execute function validate_history8();
create trigger validate8 before insert on completeness_assessments for each row execute function validate_history8();
create constraint trigger cash8 after insert on recovery_receipts deferrable initially deferred for each row execute function check_cash8();
create constraint trigger cash8 after insert on recovery_applications deferrable initially deferred for each row execute function check_cash8();
create constraint trigger cash8 after insert on interest_returns deferrable initially deferred for each row execute function check_cash8();

create function guard11() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='assessment_cases' then
 if not exists(select 1 from claim_review_units u join v_coverage_rules v using(coverage_id,benefit_ref) join benefit_criteria b using(rule_version_id)
   where u.review_unit_id=new.review_unit_id and b.criterion_ref=new.criterion_ref)
 then raise exception 'Criterion outside benefit'; end if;
 elsif tg_table_name='benefit_eligibility_assessments' then
 if not exists(select 1 from assessment_cases c join criterion_outcomes o using(criterion_ref)
    where c.assessment_case_id=new.assessment_case_id and o.result_code=new.result_code)
 then raise exception 'Unknown criterion outcome'; end if;
 elsif tg_table_name='calculation_prior_awards' then
 if exists(select 1 from claim_decisions where run_id=new.run_id)
 then raise exception 'Decided run'; end if;
 else
 if exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
  where (u.coverage_id,u.benefit_ref,r.rule_version_id)=(new.coverage_id,new.benefit_ref,new.rule_version_id))
 then raise exception 'Used coordination rule'; end if;
 if tg_table_name='benefit_dependencies' then
   if not exists(select 1 from v_coverage_rules v where v.coverage_id=new.coverage_id and v.benefit_ref=new.benefit_ref
      and v.rule_version_id=new.rule_version_id) then raise exception 'Foreign coordination target'; end if;
  if not exists(select 1 from policy_coverages a join policy_coverages b using(policy_id)
   where a.coverage_id=new.coverage_id and b.coverage_id=new.source_coverage_id)
  then raise exception 'Different policies'; end if;
 end if;
 end if;
 return new;
end;
$$;

create view v_prior_awards with (security_invoker=true) as
select r.run_id,d.decision_id as source_decision_id,d.cash_entitlement,
    pc.currency_code=sc.currency_code as same_currency
from claim_calculations r join claim_review_units u using(review_unit_id)
join policy_claims pc on pc.claim_id=u.claim_id
join benefit_dependencies b on (b.coverage_id,b.benefit_ref,b.rule_version_id)=(u.coverage_id,u.benefit_ref,r.rule_version_id)
join claim_review_units s on (s.coverage_id,s.benefit_ref,s.subject_id,s.occurrence_ref)=
 (b.source_coverage_id,b.source_benefit_ref,u.subject_id,u.occurrence_ref)
join policy_claims sc on sc.claim_id=s.claim_id
join claim_calculations z on z.review_unit_id=s.review_unit_id
join claim_decisions d on d.run_id=z.run_id
join decision_seals f on f.decision_id=d.decision_id
where f.sealed_at<=r.knowledge_at and d.cash_entitlement>0
and not exists(select 1 from claim_decisions n join decision_seals h using(decision_id)
 where n.prior_decision_id=d.decision_id and h.sealed_at<=r.knowledge_at);

create function coordinate11() returns trigger language plpgsql set search_path from current as $$
declare
 m text;
 gross numeric;
 prior_total numeric;
 n integer;
begin
 select c.mode_code into m from claim_calculations r join claim_review_units u using(review_unit_id)
 join benefit_coordination_rules c using(rule_version_id)
 where r.run_id=new.run_id;
 if m is not null and not exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
 join benefit_dependencies b using(coverage_id,benefit_ref,rule_version_id) where r.run_id=new.run_id)
 then raise exception 'Missing source benefit'; end if;
 if exists(select 1 from (select * from v_prior_awards where run_id=new.run_id) v
 full join (select * from calculation_prior_awards where run_id=new.run_id) a using(run_id,source_decision_id)
 left join calculation_items i on i.run_id=a.run_id and i.line_no=a.line_no
 where v.same_currency is not true or a.run_id is null
 or (a.line_no is not null and (i.component_code<>'PRIOR_AWARD' or i.amount>=0 or -i.amount>v.cash_entitlement)))
 or exists(select 1 from calculation_items i where i.run_id=new.run_id and i.component_code='PRIOR_AWARD'
 and not exists(select 1 from calculation_prior_awards a where a.run_id=i.run_id and a.line_no=i.line_no))
 then raise exception 'Missing, foreign or invalid prior award'; end if;
 select count(*),sum(cash_entitlement) into n,prior_total from v_prior_awards where run_id=new.run_id;
 if n=0 then return new; end if;
 if m in ('EXCLUSIVE','TERMINATED') then
 if new.decision_code<>'DENIED' or exists(select 1 from calculation_prior_awards where run_id=new.run_id and line_no is not null)
 then raise exception 'Prior award precludes benefit'; end if;
 else
 select coalesce(t.suggested_amount,0)-coalesce((select sum(amount) from calculation_items
  where run_id=new.run_id and component_code='PRIOR_AWARD'),0) into gross
 from v_calculation_totals t where t.run_id=new.run_id;
 if (m='HIGHEST' and n>1) or gross<0 or coalesce(new.cash_entitlement,0)<>greatest(0,gross-prior_total)
  or (select coalesce(sum(-amount),0) from calculation_items where run_id=new.run_id and component_code='PRIOR_AWARD')<>least(gross,prior_total)
 then raise exception 'Incorrect coordinated entitlement'; end if;
 end if;
 return new;
end;
$$;
create trigger coordinate11 before insert on claim_decisions for each row execute function coordinate11();
create trigger guard11 before insert on assessment_cases for each row execute function guard11();

create trigger guard11 before insert on benefit_dependencies for each row execute function guard11();
create trigger guard11 before insert on calculation_prior_awards for each row execute function guard11();
create trigger guard11 before insert on benefit_eligibility_assessments for each row execute function guard11();

create unique index uq_term_scope on coverage_terms
 (coverage_id,clause_id,subject_id,benefit_ref,valid_from,recorded_at) nulls not distinct;
create index ix_run_term_basis on run_coverage_terms (coverage_term_id);
create index ix_run_clause_basis on run_clauses (coverage_clause_id);
create index ix_clause_selection on coverage_clauses (coverage_id,valid_from,recorded_at);
create index ix_clause_version on coverage_clauses (clause_version_id);

create function contract_guard12() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='policies' then
 if new.policy_id<>old.policy_id then raise exception 'Immutable policy identity'; end if;
 elsif tg_table_name='coverage_amounts' then
 if exists(select 1 from run_coverage_terms where coverage_term_id=new.coverage_term_id)
 then raise exception 'Frozen amount set'; end if;
 elsif tg_table_name='clause_benefits' then
 if exists(select 1 from coverage_clauses where clause_version_id=new.clause_version_id)
 then raise exception 'Published clause version'; end if;
 elsif tg_table_name in ('run_clauses','run_coverage_terms') then
 if exists(select 1 from claim_decisions where run_id=new.run_id)
 then raise exception 'Decided contract basis'; end if;
 elsif tg_table_name in ('coverage_clauses','coverage_terms') then
 if not exists(select 1 from evidence_records where evidence_id=new.evidence_id and received_at<=new.recorded_at)
 then raise exception 'Premature contract evidence'; end if;
 if tg_table_name='coverage_clauses' then
  if not exists(select 1 from clause_versions v join evidence_records e on e.evidence_id=v.document_id
    where v.clause_version_id=new.clause_version_id and e.received_at<=new.recorded_at)
  or exists(select 1 from coverage_clauses a join clause_versions v using(clause_version_id)
    join clause_versions b on b.clause_id=v.clause_id where b.clause_version_id=new.clause_version_id
    and a.coverage_id=new.coverage_id and a.valid_from=new.valid_from and a.recorded_at=new.recorded_at)
  then raise exception 'Unavailable or ambiguous clause edition'; end if;
 end if;
 end if;
 return new;
end;
$$;
create trigger identity12 before update on policies for each row execute function contract_guard12();

create view v_contract_scope with (security_invoker=true) as
select run_id,coverage_id from claim_calculations join claim_review_units using(review_unit_id)
union
select run_id,modifier_id from run_terms where result_code='APPLIED';

create view v_applicable_clauses with (security_invoker=true) as
select run_id,coverage_id,coverage_clause_id,clause_version_id,clause_id
from (
 select s.run_id,s.coverage_id,a.coverage_clause_id,v.clause_version_id,v.clause_id,a.valid_until,
 run_day(s.run_id,'CLAUSE') as at_day,
 row_number() over(partition by s.run_id,s.coverage_id,v.clause_id order by a.valid_from desc,a.recorded_at desc) as seq
 from v_contract_scope s join claim_calculations r using(run_id)
 join coverage_clauses a using(coverage_id) join clause_versions v using(clause_version_id)
 where a.valid_from<=run_day(s.run_id,'CLAUSE') and a.recorded_at<=r.knowledge_at
) q where seq=1 and (valid_until is null or at_day<valid_until);

create view v_applicable_terms with (security_invoker=true) as
select q.run_id,q.coverage_id,q.coverage_term_id
from (
 select s.run_id,t.coverage_id,t.coverage_term_id,t.clause_id,t.valid_until,run_day(s.run_id,'AMOUNT') as at_day,
 row_number() over(partition by s.run_id,t.coverage_id,t.clause_id,t.subject_id,t.benefit_ref
 order by t.valid_from desc,t.recorded_at desc) as seq
 from v_contract_scope s join claim_calculations r using(run_id)
 join claim_review_units u using(review_unit_id) join coverage_terms t on t.coverage_id=s.coverage_id
 where t.valid_from<=run_day(s.run_id,'AMOUNT') and t.recorded_at<=r.knowledge_at
 and (t.subject_id is null or t.subject_id=u.subject_id)
 and (t.benefit_ref is null or (s.coverage_id=u.coverage_id and t.benefit_ref=u.benefit_ref))
) q where seq=1 and (valid_until is null or at_day<valid_until)
and (clause_id is null or exists(select 1 from v_applicable_clauses a
 where a.run_id=q.run_id and a.coverage_id=q.coverage_id and a.clause_id=q.clause_id));

create function verify_contract12() returns trigger language plpgsql set search_path from current as $$
declare
 u claim_review_units%rowtype;
begin
 select e.* into strict u from claim_calculations r join claim_review_units e using(review_unit_id)
 where r.run_id=new.run_id;
 if exists(select 1 from (select coverage_clause_id from v_applicable_clauses where run_id=new.run_id) a
  full join (select coverage_clause_id from run_clauses where run_id=new.run_id) b using(coverage_clause_id)
  where a.coverage_clause_id is null or b.coverage_clause_id is null)
 or exists(select 1 from (select coverage_term_id from v_applicable_terms where run_id=new.run_id) a
  full join (select coverage_term_id from run_coverage_terms where run_id=new.run_id) b using(coverage_term_id)
  where a.coverage_term_id is null or b.coverage_term_id is null)
 then raise exception 'Incomplete or foreign contract basis'; end if;
 if new.decision_code<>'DENIED' and (
  not exists(select 1 from v_applicable_clauses a join clause_benefits b using(clause_version_id)
   join coverage_benefits c on c.coverage_id=a.coverage_id and c.clause_id=a.clause_id and (c.benefit_scheme,c.benefit_version,c.benefit_code)=(b.benefit_scheme,b.benefit_version,b.benefit_code)
   join v_coverage_rules br on br.coverage_id=c.coverage_id and br.benefit_ref=c.benefit_ref and br.clause_version_id=a.clause_version_id
   join claim_calculations cr on cr.run_id=a.run_id and cr.rule_version_id=br.rule_version_id
   where a.run_id=new.run_id and c.coverage_id=u.coverage_id and c.benefit_ref=u.benefit_ref)
  or not exists(select 1 from v_applicable_terms t join coverage_terms h using(coverage_term_id)
   join coverage_benefits cb on cb.coverage_id=t.coverage_id and cb.benefit_ref=u.benefit_ref
   where t.run_id=new.run_id and t.coverage_id=u.coverage_id and (h.clause_id is null or h.clause_id=cb.clause_id))
  or exists(select 1 from v_contract_scope s where s.run_id=new.run_id and not exists(
    select 1 from v_applicable_clauses a where a.run_id=s.run_id and a.coverage_id=s.coverage_id)))
 then raise exception 'Missing active clause, benefit or terms'; end if;
 return new;
end;
$$;
create trigger contract12 before insert on claim_decisions for each row execute function verify_contract12();
create trigger guard12 before insert on clause_benefits for each row execute function contract_guard12();
create trigger guard12 before insert on coverage_clauses for each row execute function contract_guard12();
create trigger guard12 before insert on coverage_terms for each row execute function contract_guard12();
create trigger guard12 before insert on coverage_amounts for each row execute function contract_guard12();
create trigger guard12 before insert on run_coverage_terms for each row execute function contract_guard12();
create trigger guard12 before insert on run_clauses for each row execute function contract_guard12();


create index ix_benefit_rule_clause on benefit_rules (clause_version_id);

create view v_current_holds with (security_invoker=true) as
 select distinct on (h.hold_id) h.hold_id,h.account_ref,x.held_qty,x.state_code,x.decision_id
 from opt_api.limit_holds h join opt_api.limit_hold_events x using(hold_id)
 order by h.hold_id,x.recorded_at desc;

create view v_limit_availability with (security_invoker=true) as
 select a.account_ref,a.ceiling,
 coalesce((select sum(m.delta_amount) from limit_movements m where m.account_ref=a.account_ref),0) as used_qty,
 coalesce((select sum(h.held_qty) from v_current_holds h where h.account_ref=a.account_ref),0) as held_qty
 from limit_accounts a;

create function check_holds13() returns trigger language plpgsql set search_path from current as $$
declare k text;
begin
 if tg_table_name='limit_hold_events' then
 select account_ref into strict k from opt_api.limit_holds where hold_id=new.hold_id;
 if new.state_code='POSTED' and not exists(
  select 1 from limit_movements m join claim_decisions d using(decision_id)
   join claim_calculations r using(run_id)
   join opt_api.hold_assignments w on w.hold_id=new.hold_id and w.review_unit_id=r.review_unit_id
   join lateral (select h.held_qty,h.recorded_at from opt_api.limit_hold_events h
    where h.hold_id=w.hold_id and h.recorded_at<new.recorded_at order by h.recorded_at desc limit 1) q on true
  where m.account_ref=k and m.decision_id=new.decision_id and q.held_qty>0
   and greatest(w.assigned_at,q.recorded_at)<=r.knowledge_at and d.decided_at<=new.recorded_at
   and m.delta_amount>0 and m.delta_amount>=(
    select sum(prior.held_qty) from opt_api.limit_hold_events x join opt_api.limit_holds t using(hold_id)
    join lateral (select p.held_qty from opt_api.limit_hold_events p
      where p.hold_id=x.hold_id and p.recorded_at<x.recorded_at order by p.recorded_at desc limit 1) prior on true
    where x.state_code='POSTED' and x.decision_id=m.decision_id and t.account_ref=k))
 then raise exception 'CLM78: unrelated, stale or insufficient hold posting'; end if;
 else k:=new.account_ref;
 end if;
 if exists(select 1 from v_limit_availability where account_ref=k and used_qty+held_qty>ceiling)
 then raise exception 'Posted and held amounts exceed limit'; end if;
 return null;
end;
$$;
create constraint trigger held13 after insert on limit_hold_events deferrable initially deferred
 for each row execute function check_holds13();
create constraint trigger used13 after insert on limit_movements deferrable initially deferred
 for each row execute function check_holds13();

create function freeze13() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='limit_hold_events' then
 if exists(select 1 from opt_api.limit_hold_events where hold_id=new.hold_id and
  (recorded_at>=new.recorded_at or state_code in ('RELEASED','POSTED')))
 then raise exception 'Hold out of order or closed'; end if;
 elsif tg_table_name='benefit_election_items' then
 if exists(select 1 from claim_calculations where review_unit_id=new.review_unit_id)
  or exists(select 1 from opt_api.benefit_elections where scope_id=new.scope_id)
 then raise exception 'Register options before choosing and calculating'; end if;
 elsif tg_table_name='benefit_elections' then
 if new.chosen_option is not null and not exists(select 1 from opt_api.benefit_election_items
  where scope_id=new.scope_id and option_code=new.chosen_option)
 then raise exception 'Unknown election option'; end if;
 elsif tg_table_name='coverage_plan_selections' then
 if exists(select 1 from run_coverage_terms where coverage_term_id=new.coverage_term_id)
 then raise exception 'Terms already used'; end if;
 elsif tg_table_name='plan_benefit_terms' then
 if exists(select 1 from coverage_plan_selections where plan_version_id=new.plan_version_id)
 then raise exception 'Plan already selected'; end if;
 elsif tg_table_name like 'benefit_event_%' then
 if exists(select 1 from run_event_groups where event_group_id=new.event_group_id)
 then raise exception 'Event group already used'; end if;
 elsif tg_table_name in ('other_payment_expenses','other_payment_evidence') then
 if exists(select 1 from opt_api.run_other_payments where payment_id=new.payment_id)
 then raise exception 'Payment already used'; end if;
 if tg_table_name='other_payment_expenses' then
  if new.amount+coalesce((select sum(amount) from opt_api.other_payment_expenses where payment_id=new.payment_id),0)>
   (select paid_amount from opt_api.other_insurance_payments where payment_id=new.payment_id)
  then raise exception 'External allocation exceeds payment'; end if;
 end if;
 elsif tg_table_name='coverage_periods' then
 if not exists(select 1 from policy_periods p join policy_coverages c using(policy_id)
  where p.period_id=new.period_id and c.coverage_id=new.coverage_id and p.valid_from<=new.valid_from
  and (p.valid_until is null or new.valid_until<=p.valid_until))
 then raise exception 'Period outside contract'; end if;
 end if;
 return new;
end;
$$;

create function verify13() returns trigger language plpgsql set search_path from current as $$
declare
 r claim_calculations%rowtype;
 u claim_review_units%rowtype;
begin
 select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
 select * into strict u from claim_review_units where review_unit_id=r.review_unit_id;
 if exists(select 1 from opt_api.run_coverage_clocks c join evidence_records e using(evidence_id)
   where c.run_id=r.run_id and ((c.basis_at at time zone c.zone_name)::date<>run_day(r.run_id,'COVERAGE')
   or e.received_at>r.knowledge_at))
 then raise exception 'Clock disagrees with coverage day or evidence'; end if;
 if exists(select 1 from run_periods x join coverage_periods c using(span_id)
  join policy_periods p using(period_id) left join premium_payment_terms s using(schedule_id)
  where x.run_id=r.run_id and (c.coverage_id<>u.coverage_id or greatest(c.recorded_at,p.recorded_at,s.recorded_at)>r.knowledge_at
  or not (daterange(c.valid_from,c.valid_until,'[)') @> run_day(r.run_id,'COVERAGE'))
  or (s.schedule_id is not null and (s.coverage_id<>u.coverage_id or
    not (daterange(s.valid_from,s.valid_until,'[)') @> run_day(r.run_id,'AMOUNT'))))))
 or exists(select 1 from run_contract_values x join contract_value_records v using(measure_id)
  where x.run_id=r.run_id and (v.coverage_id<>u.coverage_id or v.recorded_at>r.knowledge_at))
 then raise exception 'Unrelated or untimely contract basis'; end if;
 if exists(select 1 from run_qualifications x join qualification_intervals q using(interval_id)
  where x.run_id=r.run_id and (q.recorded_at>r.knowledge_at or not exists(select 1 from run_assessments a
  where a.run_id=r.run_id and a.determination_id=q.determination_id)))
 then raise exception 'Qualification lacks selected assessment'; end if;
 if exists(select 1 from run_event_groups x join benefit_event_groups g using(event_group_id)
  where x.run_id=r.run_id and (g.determined_at>r.calculated_at
  or not exists(select 1 from run_clauses a join coverage_clauses c using(coverage_clause_id)
   where a.run_id=r.run_id and c.clause_version_id=g.clause_version_id)
  or not exists(select 1 from benefit_event_incidents i where i.event_group_id=g.event_group_id)
  or exists(select 1 from benefit_event_incidents i where i.event_group_id=g.event_group_id and not exists(
   select 1 from run_incidents z where z.run_id=r.run_id and z.revision_id=i.revision_id))))
 then raise exception 'Event group outside selected incidents or wording'; end if;
 if exists(select 1 from opt_api.run_elections x join opt_api.benefit_elections e using(election_id)
  where x.run_id=r.run_id and (e.chosen_at>r.knowledge_at or not exists(
  select 1 from opt_api.benefit_election_items i where i.scope_id=e.scope_id and i.review_unit_id=u.review_unit_id)
  or exists(select 1 from opt_api.benefit_elections z where z.scope_id=e.scope_id and z.chosen_at>e.chosen_at and z.chosen_at<=r.knowledge_at)))
 then raise exception 'Invalid election basis'; end if;
 if new.decision_code<>'DENIED' and exists(select 1 from benefit_coordination_rules b
  where b.rule_version_id=r.rule_version_id and b.mode_code='EXCLUSIVE')
  and not exists(select 1 from opt_api.benefit_election_items where review_unit_id=u.review_unit_id)
 then raise exception 'Register exclusive options before calculation'; end if;
 if new.decision_code<>'DENIED' and exists(
  select 1 from opt_api.benefit_election_items i where i.review_unit_id=u.review_unit_id and (
  not exists(select 1 from opt_api.run_elections x join opt_api.benefit_elections e using(election_id)
   where x.run_id=r.run_id and e.scope_id=i.scope_id and e.chosen_option=i.option_code
   and not exists(select 1 from opt_api.benefit_elections z where z.scope_id=i.scope_id and z.chosen_at>e.chosen_at and z.chosen_at<=new.decided_at))
  or exists(select 1 from opt_api.benefit_election_items j join claim_calculations c using(review_unit_id)
    join claim_decisions d using(run_id) where j.scope_id=i.scope_id and j.option_code<>i.option_code
    and d.decision_code<>'DENIED' and not exists(select 1 from claim_decisions next_d where next_d.prior_decision_id=d.decision_id))))
 then raise exception 'Missing election or conflicting award'; end if;
 if exists(select 1 from opt_api.run_other_payments x join opt_api.other_insurance_payments p using(payment_id)
  join opt_api.other_insurance_coverages o using(other_id)
  where x.run_id=r.run_id and (greatest(p.recorded_at,o.recorded_at)>r.knowledge_at or (p.paid_amount=0 and x.recognized<>0)
  or (o.currency_code=(select currency_code from policy_claims where claim_id=u.claim_id) and x.recognized>p.paid_amount)
  or (o.currency_code<>(select currency_code from policy_claims where claim_id=u.claim_id) and x.recognized>0
    and not exists(select 1 from evidence_records where evidence_id=x.exchange_evidence_id and received_at<=r.knowledge_at))
  or not exists(select 1 from opt_api.other_payment_evidence where payment_id=p.payment_id)
  or exists(select 1 from opt_api.other_payment_evidence b join evidence_records f using(evidence_id)
       where b.payment_id=p.payment_id and f.received_at>r.knowledge_at)
  or exists(select 1 from opt_api.other_insurance_payments z where z.external_event_id=p.external_event_id
    and z.recorded_at>p.recorded_at and z.recorded_at<=r.knowledge_at)))
 or exists(select 1 from opt_api.coordination_shares s join opt_api.other_insurance_coverages o using(other_id)
  where s.run_id=r.run_id and o.recorded_at>r.knowledge_at)
 then raise exception 'Invalid external insurance basis'; end if;
 if exists(select 1 from calculation_steps s join calculation_items i using(run_id,line_no)
  where s.run_id=r.run_id and s.step_result<>i.amount)
 then raise exception 'Step differs from posted line'; end if;
 return new;
end;
$$;
create trigger verify13 before insert on claim_decisions for each row execute function verify13();
create unique index ix_step_output on calculation_steps(run_id,line_no) where line_no is not null;
create index ix_option_unit on benefit_election_items(review_unit_id);
create trigger freeze13 before insert on coverage_periods for each row execute function freeze13();
create trigger freeze13 before insert on plan_benefit_terms for each row execute function freeze13();
create trigger freeze13 before insert on coverage_plan_selections for each row execute function freeze13();
--@if medical
create trigger freeze13 before insert on benefit_event_encounters for each row execute function freeze13();
--@end
create trigger freeze13 before insert on benefit_event_incidents for each row execute function freeze13();
--@if medical
create trigger freeze13 before insert on benefit_event_procedures for each row execute function freeze13();
--@end
create trigger freeze13 before insert on benefit_election_items for each row execute function freeze13();
create trigger freeze13 before insert on benefit_elections for each row execute function freeze13();
create trigger freeze13 before insert on other_payment_evidence for each row execute function freeze13();
create trigger freeze13 before insert on other_payment_expenses for each row execute function freeze13();
create trigger run13 before insert on run_coverage_clocks for each row execute function guard_run();
create trigger run13 before insert on run_periods for each row execute function guard_run();
create trigger run13 before insert on run_contract_values for each row execute function guard_run();
create trigger run13 before insert on run_event_groups for each row execute function guard_run();
create trigger run13 before insert on run_qualifications for each row execute function guard_run();
create trigger run13 before insert on run_elections for each row execute function guard_run();
create trigger run13 before insert on run_other_payments for each row execute function guard_run();
create trigger run13 before insert on coordination_shares for each row execute function guard_run();
create trigger run13 before insert on calculation_steps for each row execute function guard_run();
create trigger run13 before insert on step_operands for each row execute function guard_run();
create trigger freeze13 before insert on limit_hold_events for each row execute function freeze13();

create function check_event_members13() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(
 select 1 from (
  select ip.incident_id from opt_api.benefit_event_encounters x join opt_api.medical_encounters y using(encounter_id) join incident_parties ip using(incident_party_id)
  where x.event_group_id=new.event_group_id
  union all
  select ip.incident_id from opt_api.benefit_event_procedures x join opt_api.procedures y using(procedure_id) join incident_parties ip using(incident_party_id)
  where x.event_group_id=new.event_group_id
 ) m where not exists(select 1 from benefit_event_incidents i join incident_revisions v using(revision_id)
   where i.event_group_id=new.event_group_id and v.incident_id=m.incident_id)
 ) then raise exception 'Member outside grouped incidents'; end if;
 return new;
end;
$$;
create trigger event13 before insert on run_event_groups for each row execute function check_event_members13();

create view v_coverage_balances with (security_invoker=true) as
 select a.coverage_term_id,a.amount_type,a.currency_code,a.amount as original_amount,
 a.amount+coalesce(sum(m.delta_amount),0) as balance
 from coverage_amounts a left join coverage_amount_movements m using(coverage_term_id,amount_type)
 group by a.coverage_term_id,a.amount_type,a.currency_code,a.amount;

create function check_movement13() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from (
  select a.amount+sum(m.delta_amount) over(order by m.effective_at,m.recorded_at,m.movement_id rows unbounded preceding) as balance
  from coverage_amounts a join coverage_amount_movements m using(coverage_term_id,amount_type)
  where a.coverage_term_id=new.coverage_term_id and a.amount_type=new.amount_type
 ) z where z.balance<0) then raise exception 'Negative insured balance'; end if;
 if new.decision_id is not null and not exists(
 select 1 from claim_decisions d join run_coverage_terms t using(run_id)
 where d.decision_id=new.decision_id and t.coverage_term_id=new.coverage_term_id)
 then raise exception 'Amount movement outside adopted terms'; end if;
 return null;
end;
$$;
create constraint trigger movement13 after insert on coverage_amount_movements deferrable initially deferred
 for each row execute function check_movement13();

create function check_priority13() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from opt_api.priority_settlements p join opt_api.security_interests i using(interest_id)
  join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
  join claim_review_units u using(review_unit_id)
  where p.allocation_decision_id=new.allocation_decision_id and i.subject_id<>u.subject_id)
 or exists(select 1 from opt_api.priority_settlements p join opt_api.security_interests i using(interest_id)
  left join beneficiary_findings b on b.allocation_decision_id=p.allocation_decision_id and b.beneficiary_id=i.creditor_id
  where p.allocation_decision_id=new.allocation_decision_id group by i.creditor_id,b.right_amount
  having sum(p.allocated)>coalesce(b.right_amount,0))
 then raise exception 'Security interest or creditor amount outside award'; end if;
 return null;
end;
$$;
--@if loss
create constraint trigger priority13 after insert on priority_settlements deferrable initially deferred
 for each row execute function check_priority13();
--@end
create function freeze_decision_effects() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from decision_seals where decision_id=new.decision_id)
 then raise exception 'Decision sealed'; end if;
 return new;
end;
$$;
create trigger seal13 before insert on decision_effects for each row execute function freeze_decision_effects();
create function freeze_priority_settlements() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from allocation_seals where allocation_decision_id=new.allocation_decision_id)
 then raise exception 'Decision sealed'; end if;
 return new;
end;
$$;
--@if loss
create trigger seal13 before insert on priority_settlements for each row execute function freeze_priority_settlements();
--@end

create function verify_effect13() returns trigger language plpgsql set search_path from current as $$
declare k uuid;
begin
 if tg_table_name='payout_effects' then
 select (select claim_decision_id from allocation_decisions where allocation_decision_id=b.allocation_decision_id) into strict k from payout_lines l join payouts p using(payment_ref)
 join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
 join awarded_benefits b using(benefit_id)
 where l.payment_ref=new.payment_ref and l.allocation_id=new.allocation_id
 and p.paid_on<=new.effective_on and exists(select 1 from v_payment_parts v where v.payment_ref=l.payment_ref and v.allocation_id=l.allocation_id and v.reversed_on is null and v.principal_paid>0);
 else k:=new.decision_id;
 end if;
 if not exists(select 1 from claim_decisions d join claim_calculations r using(run_id)
  join claim_review_units u using(review_unit_id) join policy_coverages c using(coverage_id)
  join policy_coverages t on t.policy_id=c.policy_id
  where d.decision_id=k and t.coverage_id=new.coverage_id and d.decision_code<>'DENIED')
 then raise exception 'Effect outside awarded policy'; end if;
 return new;
end;
$$;
create trigger effect13 before insert on payout_effects for each row execute function verify_effect13();
create trigger effect13 before insert on decision_effects for each row execute function verify_effect13();

create unique index uq_distribution_next on allocation_decisions(prior_allocation_decision_id) where prior_allocation_decision_id is not null;
create index ix_distribution_award on allocation_decisions(claim_decision_id);
--@if payment_options
create index ix_debt_use on offset_applications(debt_id);
--@end
create index ix_settlement_source on settlement_items(allocation_id);
create function distribution14() returns trigger language plpgsql set search_path from current as $$
declare d v_allocation_versions%rowtype; prev uuid;
begin
 if tg_table_name='allocation_decisions' then
  if not exists(select 1 from allocation_seals where allocation_decision_id=new.allocation_decision_id) then raise exception 'Missing distribution seal'; end if;
  return null;
 elsif tg_table_name='allocation_evidence' then
  if exists(select 1 from allocation_seals where allocation_decision_id=new.allocation_decision_id) then raise exception 'Frozen allocation'; end if;
  return new;
 end if;
 select * into strict d from v_allocation_versions where allocation_decision_id=new.allocation_decision_id;
 select a.allocation_decision_id into prev from v_allocation_versions a join allocation_seals s using(allocation_decision_id)
 join claim_calculations x on x.run_id=a.run_id join claim_calculations y using(review_unit_id)
 where y.run_id=d.run_id order by a.decided_at desc limit 1;
 if (select h.state_code from review_unit_events h join claim_calculations c using(review_unit_id)
 where c.run_id=d.run_id order by h.event_no desc limit 1) in ('CLOSED','NOT_APPLICABLE')
 or new.sealed_at<d.decided_at or prev is distinct from d.prior_allocation_decision_id
 or exists(select 1 from v_allocation_versions a join allocation_seals s using(allocation_decision_id)
  where a.allocation_decision_id=prev and (s.sealed_at>d.decided_at or a.decided_at>=d.decided_at))
 or not exists(select 1 from decision_seals where decision_id=d.claim_decision_id and sealed_at<=d.decided_at)
 or exists(select 1 from claim_decisions where prior_decision_id=d.claim_decision_id)
 or not exists(select 1 from allocation_evidence where allocation_decision_id=d.allocation_decision_id)
 or exists(select 1 from allocation_evidence e join evidence_records f using(evidence_id)
  where e.allocation_decision_id=d.allocation_decision_id and f.received_at>d.decided_at)
 then raise exception 'Invalid distribution sequence or basis'; end if;
  if coalesce((select sum(right_amount) from beneficiary_findings where allocation_decision_id=d.allocation_decision_id),0)
    <> coalesce(d.cash_entitlement,0) or exists(select 1 from v_right_changes
     where allocation_decision_id=d.allocation_decision_id and right_delta<>booked_delta) then
    raise exception 'Beneficiary rights and postings disagree';
  end if;

 if exists(select 1 from decision_recoveries x join claim_recoveries y using(recovery_id)
    where x.allocation_decision_id=d.allocation_decision_id and y.expected_amount is distinct from
      (select sum(s.amount) from recovery_sources s where s.recovery_id=y.recovery_id)) then
    raise exception 'Attach paid sources before sealing';
  end if;
  if exists(select 1 from awarded_benefits b where b.allocation_decision_id=d.allocation_decision_id and b.benefit_kind='WAIVER'
     and not exists(select 1 from opt_api.premium_waivers w where w.benefit_id=b.benefit_id)) then
    raise exception 'Missing waiver';
  end if;
  if d.decision_code<>'DENIED' and coalesce(d.cash_entitlement,0)=0 and not exists
    (select 1 from awarded_benefits b where b.allocation_decision_id=d.allocation_decision_id and b.benefit_kind='WAIVER')
    and d.prior_allocation_decision_id is null
        and not exists(select 1 from run_deductibles x where x.run_id=d.run_id and d.cash_entitlement=0) then
        raise exception 'Empty initial award';
  end if;
  if (prev is null) <> (d.reason_code='INITIAL')
 or (prev is not null and (d.reason_code='REASSESSMENT') <>
    (d.claim_decision_id<>(select claim_decision_id from allocation_decisions where allocation_decision_id=prev)))
 then raise exception 'Distribution reason does not match award chain'; end if;
 if d.reason_code in ('TRANSFER','DISQUALIFICATION') and (
  d.claim_decision_id is distinct from (select claim_decision_id from allocation_decisions where allocation_decision_id=prev)
  or not exists(select 1 from decision_offsets where allocation_decision_id=d.allocation_decision_id)
  or exists(select 1 from decision_offsets o join settlement_adjustments j using(allocation_id,adjustment_ref)
   where o.allocation_decision_id=d.allocation_decision_id and -j.amount<>coalesce((select sum(t.amount) from entitlement_transfers t
    where t.allocation_id=o.allocation_id and t.adjustment_ref=o.adjustment_ref),0))
  or exists(select 1 from awarded_benefits b join benefit_installments i using(benefit_id)
   join benefit_allocations a using(installment_id) where b.allocation_decision_id=d.allocation_decision_id
   and a.principal<>coalesce((select sum(t.amount) from entitlement_transfers t where t.destination_id=a.allocation_id),0))
  or exists(select 1 from decision_recoveries where allocation_decision_id=d.allocation_decision_id)
  or exists(select 1 from recovery_releases where allocation_decision_id=d.allocation_decision_id))
 then raise exception 'Transfer must pair all unpaid amounts'; end if;
 return new;
end;
$$;
create constraint trigger must_distribute14 after insert on allocation_decisions deferrable initially deferred for each row execute function distribution14();
create trigger seal14 before insert on allocation_seals for each row execute function distribution14();
create trigger proof14 before insert on allocation_evidence for each row execute function distribution14();

create function transfer14() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from decision_offsets o join allocation_decisions d using(allocation_decision_id)
  join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
  join benefit_allocations z on z.allocation_id=new.destination_id
  join benefit_installments j on j.installment_id=z.installment_id join awarded_benefits b on b.benefit_id=j.benefit_id
  where o.allocation_id=new.allocation_id and o.adjustment_ref=new.adjustment_ref
  and d.reason_code in ('TRANSFER','DISQUALIFICATION') and b.allocation_decision_id=d.allocation_decision_id
  and i.obligation_id=j.obligation_id and a.beneficiary_id<>z.beneficiary_id
  and not exists(select 1 from allocation_seals where allocation_decision_id=d.allocation_decision_id))
 then raise exception 'Invalid transfer'; end if;
 return new;
end;
$$;
create trigger transfer14 before insert on entitlement_transfers for each row execute function transfer14();

create function valid_settlement15(batch uuid, aid uuid, stamp timestamptz, approving boolean)
returns boolean language sql stable set search_path from current as $$
 select exists(
   select 1 from settlement_items h join v_allocation_balance v using(allocation_id)
   join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
   join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id)
   join claim_calculations r using(run_id)
   join claim_calculations c on c.review_unit_id=r.review_unit_id
   join v_allocation_versions latest on latest.run_id=c.run_id
   join allocation_seals f on f.allocation_decision_id=latest.allocation_decision_id
   where h.settlement_id=batch and h.allocation_id=aid and f.sealed_at<=stamp
     and h.principal_open=v.principal_open and h.interest_open=v.interest_open
     and (not approving or v.in_transit=0)
     and not exists(select 1 from allocation_decisions k where k.prior_allocation_decision_id=latest.allocation_decision_id)
     and not exists(select 1 from claim_decisions k where k.prior_decision_id=latest.claim_decision_id)
     and not exists(select 1 from settlement_items x join settlements y using(settlement_id)
       where x.allocation_id=aid and y.approved_at>=stamp and x.settlement_id<>batch))
$$;
create function check_settlement14() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='settlement_adjustments' then
  if new.adjustment_code='OFFSET' and not exists(select 1 from opt_api.offset_applications
   where allocation_id=new.allocation_id and adjustment_ref=new.adjustment_ref)
  then raise exception 'Debt required'; end if;
  return null;
 elsif tg_table_name='offset_applications' then
  if not exists(select 1 from settlement_adjustments j join benefit_allocations a using(allocation_id)
   join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
   join v_allocation_versions d using(allocation_decision_id) join claim_calculations r using(run_id)
   join claim_review_units u using(review_unit_id) join policy_claims p using(claim_id)
   join opt_api.offset_debts t on t.debt_id=new.debt_id
   where j.allocation_id=new.allocation_id and j.adjustment_ref=new.adjustment_ref
    and j.adjustment_code='OFFSET' and j.amount<0 and t.currency_code=p.currency_code
    and t.amount>=(select -sum(x.amount) from opt_api.offset_applications w join settlement_adjustments x using(allocation_id,adjustment_ref)
    where w.debt_id=new.debt_id))
  then raise exception 'Invalid offset or debt exhausted'; end if;
  return null;
 elsif tg_table_name='settlement_items' then
   if exists(select 1 from settlements where settlement_id=new.settlement_id)
   then raise exception 'Approved batch is immutable'; end if;
   return new;
 elsif tg_table_name='settlements' then
   if not exists(select 1 from settlement_items where settlement_id=new.settlement_id)
   or exists(select 1 from settlement_items i where i.settlement_id=new.settlement_id
      and not valid_settlement15(i.settlement_id,i.allocation_id,new.approved_at,true))
   then raise exception 'Missing or stale settlement detail'; end if;
   return new;
 end if;
 if not exists(select 1 from settlements s where s.settlement_id=new.settlement_id
   and valid_settlement15(s.settlement_id,new.allocation_id,s.approved_at,false))
 then raise exception 'Use latest approved settlement and current balance'; end if;
 return new;
end;
$$;
create constraint trigger debt14 after insert on settlement_adjustments deferrable initially deferred for each row execute function check_settlement14();
--@if payment_options
create constraint trigger offset14 after insert on offset_applications deferrable initially deferred for each row execute function check_settlement14();
--@end
create trigger batch15 before insert on settlements for each row execute function check_settlement14();
create trigger balance14 before insert on settlement_items for each row execute function check_settlement14();
create trigger payment14 before insert on instruction_lines for each row execute function check_settlement14();

create function segment14() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
  join coverage_terms t using(coverage_id) join evidence_records e on e.evidence_id=t.evidence_id
  where r.run_id=new.run_id and t.coverage_term_id=new.coverage_term_id
  and (t.subject_id is null or t.subject_id=u.subject_id) and (t.benefit_ref is null or t.benefit_ref=u.benefit_ref)
  and greatest(e.received_at,t.recorded_at)<=r.knowledge_at)
 then raise exception 'Term outside run'; end if;
 if tg_table_name='calculation_segments' then
  if not exists(select 1 from coverage_periods p join coverage_terms t using(coverage_id)
   join claim_calculations r on r.run_id=new.run_id join evidence_records e on e.evidence_id=p.evidence_id
   where t.coverage_term_id=new.coverage_term_id and p.span_id=new.span_id
   and daterange(new.from_on,new.until_on) <@ daterange(p.valid_from,p.valid_until)
   and daterange(new.from_on,new.until_on) <@ daterange(t.valid_from,t.valid_until)
   and greatest(p.recorded_at,e.received_at)<=r.knowledge_at)
  then raise exception 'Split at contract boundary'; end if;
 elsif not exists(select 1 from evidence_records e join claim_calculations r on r.run_id=new.run_id
  where e.evidence_id=new.evidence_id and e.received_at<=r.knowledge_at)
 then raise exception 'Unknown correction'; end if;
 return new;
end;
$$;
create trigger segment14 before insert on calculation_segments for each row execute function segment14();
create trigger correction14 before insert on run_corrections for each row execute function segment14();
create trigger run14 before insert on calculation_segments for each row execute function guard_run();
create trigger run14 before insert on run_corrections for each row execute function guard_run();

-- K 理賠、E 外部投影、S 共用憑證、O 選配。
-- 每列指定表名、責任、寫入模式、保護觸發器名稱、序列化觸發器名稱。
create function check_child19() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(with recursive parents(id) as (
   select new.parent_id union select a.parent_id from claim_children a join parents p on a.child_id=p.id
 ) select 1 from parents where id=new.child_id)
 then raise exception 'Cyclic claim hierarchy'; end if;
 return new;
end;
$$;
create constraint trigger child19 after insert on claim_children deferrable initially deferred for each row execute function check_child19();
create index ix_deductible_run on run_deductibles (deductible_id,run_id);
create index ix_deductible_term on deductible_terms (coverage_term_id);
create view v_deductible_history with (security_invoker=true) as
select x.deductible_id,d.decision_id,x.run_id,x.line_no,-i.amount as consumed,s.sealed_at,
 (select f.sealed_at from claim_decisions k join decision_seals f using(decision_id)
  where k.prior_decision_id=d.decision_id) as replaced_at
from run_deductibles x join calculation_items i using(run_id,line_no)
join claim_decisions d using(run_id) join decision_seals s using(decision_id);

create view v_posted_balance20 with (security_invoker=true) as
with changes(book,account_key,stamp,delta) as (
 select 'D'::text,deductible_id::text,sealed_at,consumed from v_deductible_history
 union all select 'D',deductible_id::text,replaced_at,-consumed from v_deductible_history where replaced_at is not null
 union all select 'L',m.account_ref,s.sealed_at,m.delta_amount from limit_movements m join decision_seals s using(decision_id)
)
select book,account_key,stamp,sum(sum(delta)) over(partition by book,account_key order by stamp) as used
from changes group by book,account_key,stamp;

create function guard_deductible18() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='deductible_terms' then
  if not exists(select 1 from deductible_accounts a join policy_coverages p using(policy_id)
    join coverage_terms t using(coverage_id)
    where a.deductible_id=new.deductible_id and t.coverage_term_id=new.coverage_term_id
      and t.valid_from<a.valid_until and (t.valid_until is null or t.valid_until>a.valid_from))
  then raise exception 'Unrelated deductible term'; end if;
 elsif tg_table_name='run_deductibles' then
  if exists(select 1 from claim_decisions where run_id=new.run_id)
   or exists(select 1 from run_reviews where run_id=new.run_id)
   or not exists(select 1 from calculation_items where run_id=new.run_id and line_no=new.line_no
     and component_code='SHARED_DEDUCTIBLE' and amount<0)
  then raise exception 'Invalid or frozen deductible line'; end if;
 elsif tg_table_name='claim_decisions' then
  if exists(select 1 from calculation_items i where i.run_id=new.run_id and i.component_code='SHARED_DEDUCTIBLE'
   and not exists(select 1 from run_deductibles x join deductible_accounts a using(deductible_id)
    join deductible_terms m using(deductible_id) join run_coverage_terms h using(run_id,coverage_term_id)
    join coverage_terms t using(coverage_term_id) join claim_calculations r using(run_id)
    join claim_review_units u on u.review_unit_id=r.review_unit_id and u.coverage_id=t.coverage_id
    join policy_claims c on c.claim_id=u.claim_id and c.policy_id=a.policy_id
    where x.run_id=i.run_id and x.line_no=i.line_no and c.currency_code=a.currency_code
    and (t.subject_id is null or t.subject_id=u.subject_id) and (t.benefit_ref is null or t.benefit_ref=u.benefit_ref)
    and r.basis_on>=a.valid_from and r.basis_on<a.valid_until and new.decision_code<>'DENIED'))
  then raise exception 'Deductible basis missing'; end if;
 else
  if exists(select 1 from limit_movements m join limit_accounts a using(account_ref)
   join v_posted_balance20 b on b.book='L' and b.account_key=a.account_ref
   where m.decision_id=new.decision_id and (b.used<0 or b.used>a.ceiling))
   then raise exception 'Historical limit outside allowed range'; end if;
  if exists(select 1 from v_posted_balance20 b join deductible_accounts a
   on b.book='D' and b.account_key=a.deductible_id::text
   where a.deductible_id in (select deductible_id from v_deductible_history where decision_id=new.decision_id)
    and (b.used>a.ceiling or b.used<0))
  then raise exception 'Shared deductible exceeded'; end if;
 end if;
 return new;
end;
$$;
create trigger d18 before insert on deductible_terms for each row execute function guard_deductible18();
create trigger d18 before insert on run_deductibles for each row execute function guard_deductible18();
create trigger d18 after insert on claim_decisions for each row execute function guard_deductible18();
create constraint trigger d18 after insert on decision_seals deferrable initially deferred for each row execute function guard_deductible18();
create view payment.v_named_payees21 with (security_invoker=true) as
 select q.instruction_id,q.payee_id,j.primary_role_scheme as role_scheme,j.primary_role as role_code,true as primary_name
 from payment_instructions q left join joint_instruments j using(instruction_id)
 union all select instruction_id,party_id,role_scheme,role_code,false from instrument_copayees;
create function joint21() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_when='AFTER' then
  if not exists(select 1 from instrument_copayees where instruction_id=new.instruction_id)
  then raise exception 'Joint instrument needs another name'; end if;
 elsif exists(select 1 from payment_events where instruction_id=new.instruction_id)
    or exists(select 1 from payouts where instruction_id=new.instruction_id)
 then raise exception 'Payment names sealed';
 elsif tg_table_name='instrument_copayees' then
  if exists(select 1 from payment_instructions where instruction_id=new.instruction_id and payee_id=new.party_id)
  then raise exception 'Primary already named'; end if;
 end if;
 return new;
end;
$$;
create trigger named21 before insert on joint_instruments for each row execute function joint21();
create trigger named21 before insert on instrument_copayees for each row execute function joint21();
create constraint trigger names21 after insert on joint_instruments deferrable initially deferred for each row execute function joint21();

--@if reserves
-- BEGIN RES21
create view claim.v_reserve_amounts21 with (security_invoker=true) as
 with amounts as (
 select p.posting_ref,p.batch_id,p.reserve_line_id,p.tx_currency,p.tx_amount,d.currency_code as reserve_currency,
 c.currency_code as claim_currency,u.claim_id as owner_claim,
 case when p.tx_currency=d.currency_code then p.tx_amount else x.target_amount end as reserve_amount
 from reserve_proposals p join reserve_denominations d using(reserve_line_id)
 join claim_reserve_lines l using(reserve_line_id) join claim_review_units u using(review_unit_id)
 join policy_claims c using(claim_id) left join reserve_conversions x on x.posting_ref=p.posting_ref and x.leg=1)
 select a.*,case when a.reserve_currency=a.claim_currency then a.reserve_amount else y.target_amount end as claim_amount
 from amounts a left join reserve_conversions y on y.posting_ref=a.posting_ref and y.leg=2;
create function reserve21() returns trigger language plpgsql set search_path from current as $$
declare b uuid; s record;
begin
 if tg_table_name='reserve_conversions' then
  select batch_id into strict b from reserve_proposals where posting_ref=new.posting_ref;
 elsif tg_table_name='reserve_movements' then
  select batch_id into strict b from reserve_proposals where posting_ref=new.posting_ref;
  if not exists(select 1 from reserve_receipts where batch_id=b)
  then raise exception 'Receipt required before movement'; end if;
  return new;
 else b:=new.batch_id;
 end if;
 select * into strict s from reserve_batches where batch_id=b;
 if tg_when='BEFORE' and tg_table_name in ('reserve_conversions','reserve_proposals') then
  if exists(select 1 from reserve_rulings where batch_id=b) then raise exception 'Frozen proposal'; end if;
  return new;
 end if;
 if exists(select from v_reserve_amounts21 a join reserve_conversions x using(posting_ref)
   where a.batch_id=b and x.target_amount is distinct from
     round((case x.leg when 1 then a.tx_amount else a.reserve_amount end)*x.rate,x.rounding_scale))
 then raise exception 'BR84: reserve FX mismatch'; end if;
 if s.line_count<>(select count(*) from reserve_proposals where batch_id=b)
 or exists(select 1 from v_reserve_amounts21 a where a.batch_id=b and (
  a.owner_claim<>s.claim_id or a.reserve_amount is null or a.claim_amount is null or (a.tx_amount>0)<>(a.reserve_amount>0) or (a.reserve_amount>0)<>(a.claim_amount>0)
  or (a.tx_currency<>a.reserve_currency)<>exists(select 1 from reserve_conversions x where x.posting_ref=a.posting_ref and x.leg=1)
  or (a.reserve_currency<>a.claim_currency)<>exists(select 1 from reserve_conversions x where x.posting_ref=a.posting_ref and x.leg=2)))
 or exists(select 1 from reserve_proposals p join reserve_conversions x using(posting_ref)
  join evidence_records e using(evidence_id) where p.batch_id=b and (x.quoted_at>s.submitted_at or e.received_at>s.submitted_at))
 then raise exception 'Incomplete or inconsistent submission'; end if;
 if tg_table_name='reserve_rulings' then
  if new.decided_at<s.submitted_at or not exists(select 1 from reserve_authorities h join evidence_records e using(evidence_id)
   where h.authority_id=new.authority_id and h.claim_id=s.claim_id and h.approver_id<>s.submitted_by
    and new.decided_at>=h.valid_from and new.decided_at<h.valid_until and e.received_at<=new.decided_at
    and (not new.approved or h.ceiling>=(select sum(abs(claim_amount)) from v_reserve_amounts21 where batch_id=b)))
  then raise exception 'Ineligible reviewer or approval limit'; end if;
 elsif tg_table_name='reserve_receipts' then
  if not exists(select 1 from reserve_rulings where batch_id=b and approved and decided_at<=new.received_at)
   or exists(select 1 from v_reserve_amounts21 a left join reserve_movements m using(posting_ref)
     where a.batch_id=b and (m.posting_ref is null or m.reserve_line_id<>a.reserve_line_id or m.delta_amount<>a.claim_amount
       or m.posted_on<(new.received_at at time zone 'UTC')::date))
   or (select count(distinct posted_on) from reserve_movements join reserve_proposals using(posting_ref) where batch_id=b)<>1
  then raise exception 'Atomic authorized posting required'; end if;
 end if;
 return new;
end;
$$;
create constraint trigger batch21 after insert on reserve_batches deferrable initially deferred for each row execute function reserve21();
create trigger batch21 before insert on reserve_proposals for each row execute function reserve21();
create trigger batch21 before insert on reserve_conversions for each row execute function reserve21();
create trigger batch21 before insert on reserve_rulings for each row execute function reserve21();
create constraint trigger batch21 after insert on reserve_receipts deferrable initially deferred for each row execute function reserve21();
create trigger batch21 before insert on reserve_movements for each row execute function reserve21();
create constraint trigger validate21 after insert on reserve_proposals deferrable initially deferred for each row execute function reserve21();
create constraint trigger validate21 after insert on reserve_conversions deferrable initially deferred for each row execute function reserve21();
create function reserve_history21() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='reserve_reversals' then
  if not exists(select 1 from v_reserve_amounts21 a join v_reserve_amounts21 b on b.posting_ref=new.reversing_ref
   where a.posting_ref=new.original_ref and a.tx_currency=b.tx_currency and a.tx_amount=-b.tx_amount
   and a.reserve_amount=-b.reserve_amount)
  then raise exception 'Currency reversal mismatch'; end if;
 elsif exists(select 1 from (
   select sum(sum(a.reserve_amount)) over(order by m.posted_on) as native_balance,
          sum(sum(m.delta_amount)) over(order by m.posted_on) as claim_balance
   from reserve_movements m join v_reserve_amounts21 a using(posting_ref)
   where m.reserve_line_id=new.reserve_line_id group by m.posted_on) d
   where native_balance<0 or (native_balance=0)<>(claim_balance=0))
 then raise exception 'Residual or negative reserve'; end if;
 return null;
end;
$$;
create constraint trigger history21 after insert on reserve_movements deferrable initially deferred for each row execute function reserve_history21();
create constraint trigger history21 after insert on reserve_reversals deferrable initially deferred for each row execute function reserve_history21();
-- END RES21
--@end
--@if loss
-- BEGIN LOSS18
create index ix_unit_demands20 on unit_demands (demand_id);
create function check_scope20() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='pc_rule_requirements' then
  if exists(select 1 from claim_calculations where rule_version_id=new.rule_version_id)
    or exists(select 1 from pc_rule_requirements q where q.rule_version_id=new.rule_version_id
      and (q.fact_kind='NONE' or new.fact_kind='NONE'))
  then raise exception 'Used or contradictory fact requirement'; end if;
 elsif tg_table_name='unit_demands' then
  if exists(select 1 from claim_calculations where review_unit_id=new.review_unit_id)
   or not exists(select 1 from claim_review_units u join liability_demands d using(claim_id)
     where u.review_unit_id=new.review_unit_id and d.demand_id=new.demand_id
       and not exists(select 1 from review_unit_claimants j where j.review_unit_id=u.review_unit_id
          and j.party_id<>d.claimant_id))
  then raise exception 'Frozen or unrelated demand'; end if;
 else
  if not exists(select 1 from pc_rule_requirements q where q.rule_version_id=new.rule_version_id)
   or exists(select 1 from unit_demands j join liability_demands d using(demand_id)
     join claim_review_units u using(review_unit_id)
     left join review_unit_claimants p using(review_unit_id)
     where j.review_unit_id=new.review_unit_id and (u.claim_id<>d.claim_id or p.party_id<>d.claimant_id))
  then raise exception 'Unspecified fact policy or inconsistent demand set'; end if;
 end if;
 return new;
end;
$$;
create trigger scope20 before insert on pc_rule_requirements for each row execute function check_scope20();
create trigger scope20 before insert on unit_demands for each row execute function check_scope20();
create trigger scope20 before insert on claim_calculations for each row execute function check_scope20();

create view claim.v_act_candidates21 with (security_invoker=true) as
 select r.run_id,a.fact_id,a.demand_id,a.act_code,a.occurred_at
 from claim_calculations r join unit_demands j using(review_unit_id)
 join legal_acts a using(demand_id) join pc_facts p using(fact_id)
 where p.recorded_at<=r.knowledge_at and a.occurred_at<=r.knowledge_at
 and a.act_code in ('DEMAND','NOTICE','RECEIPT')
 and (exists(select 1 from pc_rule_requirements q where q.rule_version_id=r.rule_version_id and q.fact_kind=a.act_code)
 or exists(select 1 from run_pc_facts f join legal_acts b using(fact_id)
 where f.run_id=r.run_id and b.demand_id=a.demand_id and b.act_code=a.act_code));
create function disposition21() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='legal_acts' then
  if exists(select 1 from v_act_candidates21 c where c.fact_id=new.fact_id and
    (exists(select 1 from run_reviews v where v.run_id=c.run_id and v.result_code='AUTHORIZED')
     or exists(select 1 from claim_decisions v where v.run_id=c.run_id))
    and not exists(select 1 from run_pc_facts f where f.run_id=c.run_id and f.fact_id=c.fact_id)
    and not exists(select 1 from run_act_exclusions f where f.run_id=c.run_id and f.fact_id=c.fact_id))
  then raise exception 'Backdated candidate changes authorized scope'; end if;
 elsif tg_table_name='run_act_exclusions' then
  if exists(select 1 from run_reviews where run_id=new.run_id)
   or exists(select 1 from claim_decisions where run_id=new.run_id)
   or exists(select 1 from run_pc_facts where run_id=new.run_id and fact_id=new.fact_id)
   or not exists(select 1 from v_act_candidates21 c join claim_calculations r using(run_id)
     join evidence_records e on e.evidence_id=new.evidence_id
     where c.run_id=new.run_id and c.fact_id=new.fact_id and e.received_at<=r.knowledge_at)
  then raise exception 'Invalid exclusion'; end if;
 elsif exists(select 1 from run_act_exclusions where run_id=new.run_id and fact_id=new.fact_id)
 then raise exception 'Already excluded'; end if;
 return new;
end;
$$;
create trigger classify21 before insert on run_act_exclusions for each row execute function disposition21();
create trigger classify21 before insert on run_pc_facts for each row execute function disposition21();
create constraint trigger classify21 after insert on legal_acts deferrable initially deferred for each row execute function disposition21();
create function required_pc20() returns trigger language plpgsql set search_path from current as $$
declare r record; req text;
begin
 if tg_table_name='run_reviews' then
  if new.result_code<>'AUTHORIZED' then return new; end if;
 end if;
 select x.review_unit_id,x.rule_version_id,x.knowledge_at,u.subject_id into strict r
 from claim_calculations x join claim_review_units u using(review_unit_id) where x.run_id=new.run_id;
 if exists(select 1 from run_pc_facts f join legal_acts a using(fact_id)
  join act_mandates l using(fact_id) join mandate_revocations z using(mandate_id)
  where f.run_id=new.run_id and z.revoked_at<=a.occurred_at and z.recorded_at<=r.knowledge_at)
 then raise exception 'Revoked authority at selected knowledge time'; end if;
 if exists(select 1 from v_act_candidates21 c left join run_pc_facts f using(run_id,fact_id)
  left join run_act_exclusions x using(run_id,fact_id)
  where c.run_id=new.run_id and (f.fact_id is null)=(x.fact_id is null))
 then raise exception 'Each candidate requires exactly one disposition'; end if;
 for req in select fact_kind from pc_rule_requirements where rule_version_id=r.rule_version_id loop
  if req in ('DEMAND','NOTICE','RECEIPT') then
   if not exists(select 1 from unit_demands j where j.review_unit_id=r.review_unit_id)
    or exists(select 1 from unit_demands j where j.review_unit_id=r.review_unit_id
      and not exists(select 1 from run_pc_facts f join legal_acts a using(fact_id)
        where f.run_id=new.run_id and a.demand_id=j.demand_id and a.act_code=req))
   then raise exception 'Missing act per demand: %',req; end if;
  elsif req='CATASTROPHE' then
   if not exists(select 1 from run_incidents where run_id=new.run_id)
    or exists(select 1 from run_incidents i join incident_revisions v using(revision_id)
     where i.run_id=new.run_id and not exists(select 1 from run_pc_facts f join catastrophe_links c using(fact_id)
      where f.run_id=i.run_id and c.incident_id=v.incident_id and c.included
       and c.fact_id=(select h.fact_id from catastrophe_links h join pc_facts p using(fact_id)
          where h.incident_id=c.incident_id and h.catastrophe_id=c.catastrophe_id and p.recorded_at<=r.knowledge_at
          order by p.recorded_at desc,h.fact_id desc limit 1)))
   then raise exception 'Missing active catastrophe for an incident'; end if;
  elsif req in ('POSITION','COMPONENT') then
   if not exists(select 1 from run_incidents where run_id=new.run_id)
    or exists(with targets as (
      select i.revision_id,z.object_id from run_incidents i
       join subject_properties z on z.subject_id=r.subject_id where i.run_id=new.run_id
      union select i.revision_id,x.object_id from run_incidents i join incident_revisions v using(revision_id)
       join incident_parties p using(incident_id) join losses x using(incident_party_id)
       join review_unit_losses l using(loss_id) where i.run_id=new.run_id
       and l.review_unit_id=r.review_unit_id and x.object_id is not null
     )
     select 1 from run_incidents i left join targets t using(revision_id) where i.run_id=new.run_id
     and not exists(select 1 from run_object_dates o
       where o.run_id=i.run_id and o.revision_id=i.revision_id and
        ((req='POSITION' and exists(select 1 from object_positions z where z.fact_id=o.fact_id
           and z.object_id=t.object_id and z.location_ref is not null))
         or (req='COMPONENT' and exists(select 1 from object_components z where z.fact_id=o.fact_id
           and z.object_id=t.object_id and z.parent_id is not null)))))
   then raise exception 'Missing fact for object and incident: %',req; end if;
  end if;
 end loop;
 return new;
end;
$$;
create trigger fact20 before insert on run_reviews for each row execute function required_pc20();
create trigger fact20 before insert on claim_decisions for each row execute function required_pc20();
create view v_demand_filings with (security_invoker=true) as
select r.run_id,a.demand_id,min(a.occurred_at) as first_adopted_at
from run_pc_facts r join legal_acts a using(fact_id)
where a.act_code='DEMAND' group by r.run_id,a.demand_id;
create unique index ux_response19 on legal_acts (responds_to) where responds_to is not null;
create index ix_demand19 on legal_acts (demand_id,occurred_at);
create index ix_role19 on matter_roles (party_id);
create index ix_components_history on object_components (object_id,effective_at);
create index ix_position_history on object_positions (object_id,effective_at);
create index ix_matter_claim on matter_claims (claim_id);
create index ix_cat_incident on catastrophe_links (incident_id);
create index ix_pc_used on run_pc_facts (fact_id);
create function check_pc18() returns trigger language plpgsql set search_path from current as $$
declare k uuid; r record;
begin
 k:=new.fact_id;
 if tg_table_name='pc_fact_evidence' then
  if exists(select 1 from run_pc_facts where fact_id=k) or exists(select 1 from run_act_exclusions where fact_id=k) then raise exception 'Evidence already used'; end if;
  return new;
 end if;
 if tg_table_name='run_pc_facts' then
  select u.claim_id,u.review_unit_id,u.subject_id,c.knowledge_at into strict r
   from claim_calculations c join claim_review_units u using(review_unit_id) where c.run_id=new.run_id;
  if exists(select 1 from claim_decisions where run_id=new.run_id)
   or exists(select 1 from run_reviews where run_id=new.run_id)
   or exists(select 1 from pc_facts where fact_id=k and recorded_at>r.knowledge_at)
   or not exists(select 1 from pc_fact_evidence where fact_id=k)
   or exists(select 1 from pc_fact_evidence e join evidence_records v using(evidence_id)
      where e.fact_id=k and (v.received_at>r.knowledge_at or not exists(
       select 1 from run_evidence b where b.run_id=new.run_id and b.evidence_id=e.evidence_id)))
   or not (exists(select 1 from legal_acts a join liability_demands m using(demand_id)
           join unit_demands j on j.demand_id=m.demand_id and j.review_unit_id=r.review_unit_id
           where a.fact_id=k and m.claim_id=r.claim_id and a.occurred_at<=r.knowledge_at
           and not exists(select 1 from act_mandates l join legal_mandates g using(mandate_id)
              join evidence_records e on e.evidence_id=g.evidence_id
              where l.fact_id=k and (e.received_at>r.knowledge_at
               or not exists(select 1 from run_evidence re where re.run_id=new.run_id and re.evidence_id=g.evidence_id)
               or exists(select 1 from mandate_revocations z where z.mandate_id=g.mandate_id
                and z.revoked_at<=a.occurred_at and z.recorded_at<=r.knowledge_at))))
     or exists(select 1 from catastrophe_links a join incident_revisions v using(incident_id)
           join run_incidents b using(revision_id) where a.fact_id=k and b.run_id=new.run_id and a.included
           and k=(select c.fact_id from catastrophe_links c join pc_facts f using(fact_id)
             where c.incident_id=a.incident_id and c.catastrophe_id=a.catastrophe_id and f.recorded_at<=r.knowledge_at
             order by f.recorded_at desc,c.fact_id desc limit 1))
     or exists(select 1 from (select object_id from object_components where fact_id=k union
        select object_id from object_positions where fact_id=k) x where
        exists(select 1 from subject_properties z where z.subject_id=r.subject_id and z.object_id=x.object_id)
        or exists(select 1 from review_unit_losses l join losses z using(loss_id)
          where l.review_unit_id=r.review_unit_id and z.object_id=x.object_id)))
   then raise exception 'Missing, unrelated, future or frozen basis'; end if;
  return new;
 end if;
 if (select count(*) from (select fact_id from legal_acts where fact_id=k union all
   select fact_id from object_components where fact_id=k union all select fact_id from object_positions where fact_id=k
   union all select fact_id from catastrophe_links where fact_id=k) s)<>1
   or not exists(select 1 from pc_fact_evidence where fact_id=k)
 then raise exception 'One fact subtype and evidence required'; end if;
 if tg_table_name='legal_acts' then
  if not exists(select 1 from matter_claims m join liability_demands q using(claim_id)
      where m.matter_id=new.matter_id and q.demand_id=new.demand_id
      and (new.act_code<>'DEMAND' or q.claimant_id=new.actor_id))
   or (new.responds_to is not null and not exists(select 1 from legal_acts a
     where a.fact_id=new.responds_to and a.demand_id=new.demand_id and a.matter_id=new.matter_id
      and a.occurred_at<new.occurred_at and a.act_code in ('OFFER','COUNTER')
      and ((new.act_code='WITHDRAW' and new.actor_id=a.actor_id
            and (new.recipient_id is null or new.recipient_id=a.recipient_id))
        or (new.act_code<>'WITHDRAW' and new.actor_id=a.recipient_id
            and (new.recipient_id is null or new.recipient_id=a.actor_id)))))
  then raise exception 'Invalid demand, case or response'; end if;
 elsif tg_table_name='object_components' then
  if exists(with recursive ticks as (
     select distinct effective_at as t from object_components where effective_at>=new.effective_at
    ), walk(t,id,path,cycle) as (
     select t,new.object_id,array[new.object_id],false from ticks
     union all
     select w.t,z.parent_id,array_append(w.path,z.parent_id),z.parent_id=any(w.path)
     from walk w cross join lateral (
       select c.parent_id from object_components c join pc_facts f using(fact_id)
       where c.object_id=w.id and c.effective_at<=w.t order by c.effective_at desc,f.recorded_at desc,c.fact_id desc limit 1
     ) z where not w.cycle and z.parent_id is not null
    ) select 1 from walk where cycle)
  then raise exception 'Component cycle'; end if;
 end if;
 return new;
end;
$$;
create function check_agent19() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from run_pc_facts where fact_id=new.fact_id) or exists(select 1 from run_act_exclusions where fact_id=new.fact_id)
 or not exists(select 1 from legal_acts a join liability_demands q using(demand_id)
    join legal_mandates g on g.mandate_id=new.mandate_id join matter_roles p using(role_id)
    where a.fact_id=new.fact_id and p.matter_id=a.matter_id and p.claim_id=q.claim_id
     and p.party_id=a.actor_id and g.agent_id<>a.actor_id and g.act_code=a.act_code
     and p.starts_at<=a.occurred_at and (p.ends_at is null or p.ends_at>a.occurred_at)
     and g.starts_at<=a.occurred_at and (g.ends_at is null or g.ends_at>a.occurred_at)
    )
 then raise exception 'Invalid or frozen representation'; end if;
 return new;
end;
$$;
create trigger agent19 before insert on act_mandates for each row execute function check_agent19();

create function check_object19() returns trigger language plpgsql set search_path from current as $$
declare t timestamptz; known_at timestamptz; unit_key uuid; subject_key uuid; obj uuid; latest uuid;
begin
 if tg_table_name='run_pc_facts' then
  if (exists(select 1 from object_positions where fact_id=new.fact_id) or
      exists(select 1 from object_components where fact_id=new.fact_id))
   and not exists(select 1 from run_object_dates where run_id=new.run_id and fact_id=new.fact_id)
   then raise exception 'Object needs adopted occurrence time'; end if;
  return new;
 end if;
 if exists(select 1 from run_reviews where run_id=new.run_id)
   or exists(select 1 from claim_decisions where run_id=new.run_id)
 then raise exception 'Object basis frozen'; end if;
 select w.started_at,r.knowledge_at,u.review_unit_id,u.subject_id into strict t,known_at,unit_key,subject_key
 from claim_calculations r join claim_review_units u using(review_unit_id)
 join run_incidents i using(run_id) join opt_api.incident_windows w using(revision_id)
 where r.run_id=new.run_id and i.revision_id=new.revision_id;
 if t>known_at then raise exception 'Future incident'; end if;
 with history as (
  select fact_id,object_id,effective_at,'P' as family from object_positions
  union all select fact_id,object_id,effective_at,'C' from object_components
 )
 select h.fact_id,h.object_id into strict latest,obj from history h join pc_facts f using(fact_id)
 join history chosen on chosen.fact_id=new.fact_id and h.object_id=chosen.object_id and h.family=chosen.family
 where h.effective_at<=t and f.recorded_at<=known_at
 order by h.effective_at desc,f.recorded_at desc,h.fact_id desc limit 1;
 if latest<>new.fact_id or not (
    exists(select 1 from subject_properties where subject_id=subject_key and object_id=obj)
    or exists(select 1 from review_unit_losses l join losses x using(loss_id) join incident_parties p using(incident_party_id)
      join incident_revisions v using(incident_id) where l.review_unit_id=unit_key and x.object_id=obj
       and v.revision_id=new.revision_id))
 then raise exception 'Object outside occurrence'; end if;
 return new;
end;
$$;
create constraint trigger need_time19 after insert on run_pc_facts deferrable initially deferred for each row execute function check_object19();
create trigger time19 before insert on run_object_dates for each row execute function check_object19();
create trigger pc18 before insert on pc_fact_evidence for each row execute function check_pc18();
create trigger pc18 before insert on run_pc_facts for each row execute function check_pc18();
create constraint trigger pc18 after insert on pc_facts deferrable initially deferred for each row execute function check_pc18();
create constraint trigger pc18 after insert on legal_acts deferrable initially deferred for each row execute function check_pc18();
create constraint trigger pc18 after insert on object_components deferrable initially deferred for each row execute function check_pc18();
create constraint trigger pc18 after insert on object_positions deferrable initially deferred for each row execute function check_pc18();
create constraint trigger pc18 after insert on catastrophe_links deferrable initially deferred for each row execute function check_pc18();
-- END LOSS18
--@end

create table claim.fact_changes (
 change_id uuid not null default uuidv7(),
 entity_name text not null check (btrim(entity_name)<>''),
 prior_id uuid,
 operation text not null check (btrim(operation)<>''),
 effective_on date not null,
 recorded_at timestamptz not null,
 actor_ref text not null check (btrim(actor_ref)<>''),
 change_note text check (change_note ~ '[^[:space:]]'),
 primary key (change_id),
 foreign key (prior_id) references fact_changes (change_id) on delete restrict,
 check (operation in ('ASSERT','CORRECT','REVOKE','RESTORE','REISSUE')),
 check ((operation='ASSERT')=(prior_id is null)),
 check (change_id<>prior_id),
 check (isfinite(effective_on)),
 check (entity_name in ('parties','persons','party_identifiers','claim_submissions','submission_items','item_parties','incidents','incident_parties','incident_roles','incident_categories','item_incidents','incident_links','medical_encounters','ward_segments','item_stays','procedures','assessments','assessment_results','expense_documents','expense_lines','expense_encounters','item_expenses','risk_objects','claim_review_units','item_review_units','benefit_due_events','member_eligibility','review_unit_claimants','review_unit_incidents','losses','item_losses','item_evidence','review_unit_losses','expense_losses'))
);

create table claim.change_sources (
 change_id uuid not null,
 evidence_id uuid not null,
 primary key (change_id, evidence_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table claim.change_scopes (
 change_id uuid not null,
 review_unit_id uuid not null,
 primary key (change_id, review_unit_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table adjudication.run_fact_changes (
 run_id uuid not null,
 change_id uuid not null,
 used_on date not null,
 primary key (run_id, change_id, used_on),
 foreign key (run_id) references claim_calculations (run_id) on delete restrict,
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 check (isfinite(used_on))
);

create table claim.change_reviews (
 review_id uuid not null,
 change_id uuid not null,
 primary key (review_id, change_id),
 foreign key (review_id) references review_decisions (review_id) on delete restrict,
 foreign key (change_id) references fact_changes (change_id) on delete restrict
);

create table claim.h_parties (
 change_id uuid not null,
 party_id uuid not null,
 party_kind text not null check (btrim(party_kind)<>''),
 display_name text not null check (btrim(display_name)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict
);

create table claim.h_persons (
 change_id uuid not null,
 party_id uuid not null,
 birth_date date,
 gender_scheme text check (gender_scheme ~ '^[^[:space:]]+$'),
 check (num_nonnulls(gender_scheme, gender_code) in (0,2)),
 gender_code text check (gender_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_party_identifiers (
 change_id uuid not null,
 party_id uuid not null,
 identifier_scheme text not null check (btrim(identifier_scheme)<>''),
 identifier_number text not null check (btrim(identifier_number)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_claim_submissions (
 change_id uuid not null,
 submission_id uuid not null,
 received_at timestamptz not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict
);

create table claim.h_submission_items (
 change_id uuid not null,
 item_id uuid not null,
 submission_id uuid not null,
 request_scheme text check (request_scheme ~ '^[^[:space:]]+$'),
 request_version text check (request_version ~ '^[^[:space:]]+$'),
 check (num_nonnulls(request_scheme, request_version, request_code) in (0,3)),
 request_code text check (request_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (submission_id) references claim_submissions (submission_id) on delete restrict
);

create table claim.h_item_parties (
 change_id uuid not null,
 item_id uuid not null,
 party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_incidents (
 change_id uuid not null,
 incident_id uuid not null,
 reported_on_date date not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict
);

create table claim.h_incident_parties (
 change_id uuid not null,
 incident_party_id uuid not null,
 incident_id uuid not null,
 party_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_incident_roles (
 change_id uuid not null,
 incident_party_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);

create table claim.h_incident_categories (
 change_id uuid not null,
 incident_id uuid not null,
 category_scheme text not null check (category_scheme ~ '^[^[:space:]]+$'),
 category_version text not null check (category_version ~ '^[^[:space:]]+$'),
 category_code text not null check (category_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table claim.h_item_incidents (
 change_id uuid not null,
 item_id uuid not null,
 incident_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table claim.h_incident_links (
 change_id uuid not null,
 prior_id uuid not null,
 subsequent_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (prior_id) references incidents (incident_id) on delete restrict,
 foreign key (subsequent_id) references incidents (incident_id) on delete restrict
);

create table claim.h_claim_review_units (
 change_id uuid not null,
 review_unit_id uuid not null,
 claim_id uuid not null,
 coverage_id uuid not null,
 subject_id uuid not null,
 benefit_ref text not null check (btrim(benefit_ref)<>''),
 occurrence_ref text not null check (btrim(occurrence_ref)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) references benefit_occurrences (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) on delete restrict
);

create table claim.h_item_review_units (
 change_id uuid not null,
 item_id uuid not null,
 review_unit_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

create table claim.h_benefit_due_events (
 change_id uuid not null,
 review_unit_id uuid not null,
 due_on date not null,
 party_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

-- @module extensions
create table claim.h_member_eligibility (
 change_id uuid not null,
 review_unit_id uuid not null,
 party_id uuid not null,
 covered_from date,
 covered_until date,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_review_unit_claimants (
 change_id uuid not null,
 review_unit_id uuid not null,
 party_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (party_id) references parties (party_id) on delete restrict
);

create table claim.h_review_unit_incidents (
 change_id uuid not null,
 review_unit_id uuid not null,
 incident_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

--@if loss
-- @module loss
create table claim.h_losses (
 change_id uuid not null,
 loss_id uuid not null,
 incident_party_id uuid not null,
 object_id uuid,
 loss_kind text not null check (btrim(loss_kind)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
 foreign key (object_id) references risk_objects (object_id) on delete restrict
);
-- @module loss
create table claim.h_item_losses (
 change_id uuid not null,
 item_id uuid not null,
 loss_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (loss_id) references losses (loss_id) on delete restrict
);
--@end

create table claim.h_item_evidence (
 change_id uuid not null,
 item_id uuid not null,
 evidence_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

--@if loss
-- @module loss
create table claim.h_expense_losses (
 change_id uuid not null references fact_changes (change_id),
 receipt_ref text not null,
 line_no integer not null,
 split_no integer not null,
 loss_id uuid not null references losses (loss_id),
 primary key (change_id),
 foreign key (receipt_ref,line_no,split_no) references expense_allocations (receipt_ref,line_no,split_no)
);
create index ix_h_expense_losses_loss on h_expense_losses (loss_id);
create index ix_h_expense_losses_split on h_expense_losses (receipt_ref,line_no,split_no);
-- @module loss
create table claim.h_review_unit_losses (
 change_id uuid not null,
 review_unit_id uuid not null,
 loss_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
 foreign key (loss_id) references losses (loss_id) on delete restrict
);
--@end

--@if medical
-- @module medical
create table claim.h_medical_encounters (
 change_id uuid not null,
 encounter_id uuid not null,
 incident_party_id uuid not null,
 encounter_type text not null check (btrim(encounter_type)<>''),
 facility_ref text check (btrim(facility_ref)<>''),
 started_on date not null,
 ended_on date,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);
-- @module medical
create table claim.h_ward_segments (
 change_id uuid not null,
 encounter_id uuid not null,
 started_at timestamptz not null,
 ended_at timestamptz,
 ward_scheme text not null check (ward_scheme ~ '^[^[:space:]]+$'),
 ward_version text not null check (ward_version ~ '^[^[:space:]]+$'),
 ward_code text not null check (ward_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict
);
-- @module medical
create table claim.h_item_stays (
 change_id uuid not null,
 item_id uuid not null,
 encounter_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict
);
-- @module medical
create table claim.h_procedures (
 change_id uuid not null,
 procedure_id uuid not null,
 incident_party_id uuid not null,
 procedure_scheme text not null check (procedure_scheme ~ '^[^[:space:]]+$'),
 procedure_version text not null check (procedure_version ~ '^[^[:space:]]+$'),
 procedure_code text not null check (procedure_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 performed_on date not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);
-- @module medical
create table claim.h_assessments (
 care_encounter_id uuid references medical_encounters (encounter_id),
 change_id uuid not null,
 assessment_id uuid not null,
 incident_party_id uuid not null,
 assessed_on date not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);
-- @module medical
create table claim.h_assessment_results (
 change_id uuid not null,
 assessment_id uuid not null,
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null check (instrument_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 version_code text not null check (btrim(version_code)<>''),
 metric_code text not null check (btrim(metric_code)<>''),
 measurement numeric(16,6) not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (assessment_id) references assessments (assessment_id) on delete restrict,
 foreign key (instrument_scheme, instrument_code, version_code, metric_code) references assessment_metrics (instrument_scheme, instrument_code, version_code, metric_code) on delete restrict
);
--@end

create table claim.h_expense_documents (
 external_key text not null check (external_key=btrim(external_key) and external_key<>''),
 change_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 issuer_party_id uuid not null,
 issued_on date not null check (isfinite(issued_on)),
 currency_code text not null check (btrim(currency_code)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (issuer_party_id) references parties (party_id) on delete restrict
);

create table claim.h_expense_lines (
 change_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 line_no integer not null,
 expense_scheme text not null check (expense_scheme ~ '^[^[:space:]]+$'),
 expense_version text not null check (expense_version ~ '^[^[:space:]]+$'),
 expense_code text not null check (expense_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 line_amount numeric(22,4) not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (receipt_ref) references expense_documents (receipt_ref) on delete restrict
);

--@if medical
-- @module medical
create table claim.h_expense_encounters (
 change_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 line_no integer not null,
 split_no integer not null,
 encounter_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict,
 foreign key (receipt_ref, line_no, split_no) references expense_allocations (receipt_ref, line_no, split_no) on delete restrict
);
--@end

create table claim.h_item_expenses (
 change_id uuid not null,
 item_id uuid not null,
 receipt_ref text not null check (btrim(receipt_ref)<>''),
 line_no integer not null,
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict,
 foreign key (item_id) references submission_items (item_id) on delete restrict,
 foreign key (receipt_ref, line_no) references expense_lines (receipt_ref, line_no) on delete restrict
);

create table claim.h_risk_objects (
 change_id uuid not null,
 object_id uuid not null,
 object_kind text not null check (btrim(object_kind)<>''),
 object_ref text not null check (btrim(object_ref)<>''),
 primary key (change_id),
 foreign key (change_id) references fact_changes (change_id) on delete restrict
);

create unique index single_child22 on fact_changes(prior_id) where prior_id is not null;
create index backtrace22 on run_fact_changes(change_id,run_id);

create function has_payload22(k uuid) returns boolean language plpgsql set search_path from current as $$
declare t text; ok boolean;
begin
 select entity_name into strict t from fact_changes where change_id=k;
 execute format('select exists(select 1 from claim.%I where change_id=$1)','h_'||t) into ok using k;
 return ok;
end;
$$;
create function header22() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_when='AFTER' then
  if not has_payload22(new.change_id) then raise exception 'No typed payload'; end if;
 elsif tg_table_name='change_sources' then
  if has_payload22(new.change_id) or not exists(select 1 from fact_changes f join evidence_records e
    on e.evidence_id=new.evidence_id where f.change_id=new.change_id and e.received_at<=f.recorded_at)
  then raise exception 'Late evidence'; end if;
 else
  new.recorded_at:=claim.record_time79(new.recorded_at);
  if new.prior_id is not null and not exists(select 1 from fact_changes f where f.change_id=new.prior_id
    and f.entity_name=new.entity_name and f.recorded_at<new.recorded_at
    and (f.operation='REVOKE')=(new.operation='RESTORE'))
  then raise exception 'Invalid predecessor'; end if;
 end if;
 return new;
end;
$$;
create trigger stamp22 before insert on fact_changes for each row execute function header22();
create constraint trigger complete22 after insert on fact_changes deferrable initially deferred for each row execute function header22();
create trigger source22 before insert on change_sources for each row execute function header22();

create function projection_guard22() returns trigger language plpgsql set search_path from current as $$
begin
 if pg_trigger_depth()<2 then
  if tg_op='UPDATE' then
   if (to_jsonb(new)-'lock_version')=(to_jsonb(old)-'lock_version') then return new; end if;
  end if;
  raise exception 'Write typed history first';
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
create function project22() returns trigger language plpgsql set search_path from current as $$
declare f record; prev uuid; target text; pred text; names text; vals text; sets text; qty bigint;
begin
 select * into strict f from fact_changes where change_id=new.change_id;
 if f.entity_name='expense_documents' then
  if exists(select 1 from h_expense_documents h
   where h.issuer_party_id=new.issuer_party_id and h.external_key=new.external_key and h.receipt_ref<>new.receipt_ref)
   or exists(select 1 from h_expense_documents h where h.receipt_ref=new.receipt_ref and h.currency_code<>new.currency_code)
  then raise exception 'EXP83: duplicate source identity or change of original currency'; end if;
 end if;
 if (f.entity_name='expense_documents' and not exists(select 1 from change_sources where change_id=f.change_id))
  or f.entity_name<>tg_argv[1] or (tg_argv[2]='LINK' and f.operation in ('CORRECT','REISSUE'))
  or (tg_argv[2]<>'LINK' and f.operation in ('REVOKE','RESTORE'))
  or (f.prior_id is not null and not exists(select 1 from change_sources where change_id=f.change_id))
 then raise exception 'Wrong payload, operation or missing evidence'; end if;
 target:=format('%I.%I',tg_argv[0],tg_argv[1]);
 select string_agg(format('v.%I=($1).%I',k,k),' and ') into pred from unnest(string_to_array(tg_argv[3],',')) k;
 execute format('select v.change_id from claim.%I v join fact_changes c using(change_id)
   where %s and v.change_id<>($1).change_id order by c.recorded_at desc limit 1',tg_table_name,pred) into prev using new;
 if f.operation='REISSUE' then
  if prev is not null or not has_payload22(f.prior_id) then raise exception 'Reissue requires a fresh key'; end if;
 elsif prev is distinct from f.prior_id then raise exception 'Stale or unrelated history'; end if;
 select string_agg(format('%I',attname),',' order by attnum),
        string_agg(format('($1).%I',attname),',' order by attnum),
        string_agg(format('%I=($1).%I',attname,attname),',' order by attnum)
 into names,vals,sets from pg_catalog.pg_attribute where attrelid=tg_relid and attnum>0 and not attisdropped and attname<>'change_id';
 if f.operation='REVOKE' then
  execute format('delete from %s v where %s',target,pred) using new;
 elsif f.operation='CORRECT' then
  execute format('update %s v set %s,lock_version=v.lock_version+1 where %s',target,sets,pred) using new;
 else
  execute format('insert into %s (%s) select %s',target,names,vals) using new;
 end if;
 get diagnostics qty=row_count;
 if qty<>1 then raise exception 'Projection conflict'; end if;
 return new;
end;
$$;

create view claim.v_change_paths22 with (security_invoker=true) as
 with recursive path(ancestor,descendant) as (
  select prior_id,change_id from fact_changes where prior_id is not null
  union all select p.ancestor,c.change_id from path p join fact_changes c on c.prior_id=p.descendant)
 select * from path;
create function claim.as_of22(day_on date,known_at timestamptz) returns setof claim.fact_changes
 language sql stable set search_path from current as $$
 with recursive superseded(id) as (
   select prior_id from fact_changes where prior_id is not null and effective_on<=day_on and recorded_at<=known_at
   union select c.prior_id from superseded s join fact_changes c on c.change_id=s.id where c.prior_id is not null)
 select f.* from fact_changes f where f.effective_on<=day_on and f.recorded_at<=known_at
 and not exists(select 1 from superseded s where s.id=f.change_id)
$$;
create function claim.visible_fact15(k uuid,day_on date,known_at timestamptz) returns boolean
 language sql stable set search_path from current as $$
 with recursive successors(id) as (
   select change_id from fact_changes where prior_id=k
   union select c.change_id from successors s join fact_changes c on c.prior_id=s.id)
 select exists(select 1 from fact_changes where change_id=k and effective_on<=day_on and recorded_at<=known_at)
 and not exists(select 1 from successors s join fact_changes f on f.change_id=s.id
                where f.effective_on<=day_on and f.recorded_at<=known_at)
$$;
-- BR-79 只允許隔離匯入身分沿用來源時間。一般交易忽略呼叫者傳入時間。
create function claim.record_time79(source_time timestamptz) returns timestamptz
language plpgsql volatile set search_path from current as $$
declare now_at timestamptz:=clock_timestamp();
begin
 if current_user='claims_history_import' then
  if source_time is null or not isfinite(source_time) or source_time>now_at
   then raise exception 'HIS79: invalid source timestamp'; end if;
  return source_time;
 end if;
 return now_at;
end;
$$;
create function product.rule_clock79() returns trigger language plpgsql set search_path from current as $$
begin
 new.recorded_at:=claim.record_time79(new.recorded_at);
 return new;
end;
$$;
create trigger rule_clock79 before insert on calculation_rule_versions for each row execute function product.rule_clock79();

create table claim.fact_transactions (
 change_id uuid not null references fact_changes (change_id),
 writer_xid xid8 not null,
 ingested_at timestamptz not null,
 primary key (change_id)
);
create table adjudication.run_visibility (
 run_id uuid not null references claim_calculations (run_id),
 reader_xid xid8 not null,
 read_snapshot pg_snapshot not null,
 primary key (run_id)
);
create function claim.capture79() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='fact_changes' then
  insert into fact_transactions values(new.change_id,pg_current_xact_id(),clock_timestamp());
 else
  insert into run_visibility values(new.run_id,pg_current_xact_id(),pg_current_snapshot());
 end if;
 return new;
end;
$$;
create trigger capture79 after insert on fact_changes for each row execute function claim.capture79();
create trigger capture79 after insert on claim_calculations for each row execute function claim.capture79();

create function claim.seen79(batch uuid,version_key uuid) returns boolean
language sql stable set search_path from current as $$
 select exists(select 1 from fact_transactions f cross join run_visibility r
  where f.change_id=version_key and r.run_id=batch
   and (r.reader_xid=f.writer_xid or pg_visible_in_snapshot(f.writer_xid,r.read_snapshot)))
$$;
create function claim.run_as_of79(batch uuid,day_on date) returns setof claim.fact_changes
language sql stable set search_path from current as $$
 select f.* from fact_changes f join claim_calculations r on r.run_id=batch
 where f.effective_on<=day_on and f.recorded_at<=r.knowledge_at and claim.seen79(batch,f.change_id)
 and not exists(select 1 from v_change_paths22 p join fact_changes n on n.change_id=p.descendant
   where p.ancestor=f.change_id and n.effective_on<=day_on and n.recorded_at<=r.knowledge_at
    and claim.seen79(batch,n.change_id))
$$;
create function claim.run_visible79(batch uuid,k uuid,day_on date) returns boolean
language sql stable set search_path from current as $$
 select exists(
   select 1 from fact_changes f join claim_calculations r on r.run_id=batch
    where f.change_id=k and f.operation<>'REVOKE' and f.effective_on<=day_on
     and f.recorded_at<=r.knowledge_at and claim.seen79(batch,k)
     and not exists(with recursive chain(id) as (
       select change_id from fact_changes where prior_id=k
       union all select c.change_id from chain x join fact_changes c on c.prior_id=x.id)
       select 1 from chain x join fact_changes c on c.change_id=x.id
        where c.effective_on<=day_on and c.recorded_at<=r.knowledge_at and claim.seen79(batch,x.id)))
$$;
create view claim.v_projection_status with (security_invoker=true) as
 select f.change_id,f.entity_name,f.operation,f.effective_on,f.recorded_at,
  case when f.effective_on>current_date or f.recorded_at>statement_timestamp() then 'FUTURE'
   when a.change_id is null then 'SUPERSEDED'
   when f.operation='REVOKE' then 'REVOKED' else 'CURRENT' end as projection_status
 from fact_changes f left join claim.as_of22(current_date,statement_timestamp()) a using(change_id);


create function bind22() returns trigger language plpgsql set search_path from current as $$
declare r record;
begin
 select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
 if exists(select 1 from run_reviews where run_id=r.run_id)
  or exists(select 1 from claim_decisions where run_id=r.run_id)
  or exists(select 1 from run_archives where run_id=r.run_id)
  or not has_payload22(new.change_id)
  or not claim.run_visible79(r.run_id,new.change_id,new.used_on)
   or exists(select 1 from fact_changes f where f.change_id=new.change_id and f.operation='REVOKE')
  or exists(select 1 from change_sources c where c.change_id=new.change_id
   and not exists(select 1 from run_evidence e where e.run_id=new.run_id and e.evidence_id=c.evidence_id))
 then raise exception 'Unusable or frozen version'; end if;
 return new;
end;
$$;
create trigger bind22 before insert on run_fact_changes for each row execute function bind22();

create function verify22() returns trigger language plpgsql set search_path from current as $$
declare r record;
begin
 if tg_table_name='run_reviews' then
  if new.result_code<>'AUTHORIZED' then return new; end if;
 end if;
 select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
 if not exists(select 1 from run_fact_changes x join h_claim_review_units h using(change_id)
   where x.run_id=r.run_id and x.used_on=r.basis_on and h.review_unit_id=r.review_unit_id)
  or exists(select 1 from claim.run_as_of79(r.run_id,r.basis_on) f join (
    select change_id,review_unit_id from h_review_unit_incidents
    union all select change_id,review_unit_id from h_review_unit_claimants
    union all select change_id,review_unit_id from h_benefit_due_events
    union all select change_id,review_unit_id from h_item_review_units
   ) h using(change_id) where h.review_unit_id=r.review_unit_id and f.operation<>'REVOKE'
   and not exists(select 1 from run_fact_changes b where b.run_id=r.run_id and b.used_on=r.basis_on and b.change_id=f.change_id))
  or exists(select 1 from run_fact_changes x join h_claim_review_units u using(change_id)
    where x.run_id=r.run_id and u.review_unit_id<>r.review_unit_id)
  or exists(select 1 from run_fact_changes x where x.run_id=r.run_id and
   (not claim.run_visible79(r.run_id,x.change_id,x.used_on)
   or exists(select 1 from fact_changes f where f.change_id=x.change_id and f.operation='REVOKE')
    or exists(select 1 from change_sources c where c.change_id=x.change_id and not exists(
     select 1 from run_evidence e where e.run_id=x.run_id and e.evidence_id=c.evidence_id))))
 then raise exception 'Missing unit basis or invalid version'; end if;
 return new;
end;
$$;
create trigger verify22 before insert on run_reviews for each row execute function verify22();
create trigger verify22 before insert on claim_decisions for each row execute function verify22();
--@if medical
-- BEGIN MED22
create function medical_basis22() returns trigger language plpgsql set search_path from current as $$
declare k uuid;
begin
 if tg_table_name='run_reviews' then
  if new.result_code<>'AUTHORIZED' then return new; end if;
 end if;
 k:=new.run_id;
 if exists(select 1 from claim_calculations r join rule_fact_inputs q using(rule_version_id)
  where r.run_id=k and q.entity_name='ward_segments'
   and (exists(select 1 from run_event_groups g join benefit_event_encounters e using(event_group_id)
     where g.run_id=k and not exists(select 1 from run_fact_changes x join h_medical_encounters h using(change_id)
      where x.run_id=k and h.encounter_id=e.encounter_id))
    or exists(select 1 from run_fact_changes x join h_medical_encounters h using(change_id)
     join h_ward_segments w on w.encounter_id=h.encounter_id
     where x.run_id=k and claim.run_visible79(r.run_id,w.change_id,x.used_on)
      and not exists(select 1 from run_fact_changes z where z.run_id=k and z.change_id=w.change_id and z.used_on=x.used_on))))
 then raise exception 'Missing encounter or ward segment version'; end if;
 if exists(select 1 from run_expenses e join expense_encounters cur using(receipt_ref,line_no,split_no)
 where e.run_id=k and not exists(
  select 1 from run_fact_changes a join h_expense_encounters l using(change_id)
   join (run_fact_changes b join h_expense_lines x using(change_id)) on b.run_id=a.run_id and x.receipt_ref=l.receipt_ref and x.line_no=l.line_no
   join (run_fact_changes c join h_medical_encounters y using(change_id)) on c.run_id=a.run_id and y.encounter_id=l.encounter_id
   join (run_fact_changes d join h_expense_documents z using(change_id)) on d.run_id=a.run_id and z.receipt_ref=l.receipt_ref
   where a.run_id=k and l.receipt_ref=e.receipt_ref and l.line_no=e.line_no and l.split_no=e.split_no and l.encounter_id=cur.encounter_id
   and a.used_on=b.used_on and b.used_on=c.used_on and c.used_on=d.used_on))
 or exists(select 1 from run_assessments a join assessment_observations o using(determination_id)
  where a.run_id=k and not exists(select 1 from run_fact_changes b join h_assessment_results v using(change_id)
   join (run_fact_changes c join h_assessments t using(change_id)) on c.run_id=b.run_id and c.used_on=b.used_on and t.assessment_id=v.assessment_id
   where b.run_id=k and v.assessment_id=o.assessment_id and v.instrument_scheme=o.instrument_scheme and v.instrument_code=o.instrument_code
   and v.version_code=o.version_code and v.metric_code=o.metric_code))
 or exists(select 1 from run_assessments a join assessment_procedures o using(determination_id)
  where a.run_id=k and not exists(select 1 from run_fact_changes x join h_procedures p using(change_id)
   where x.run_id=k and p.procedure_id=o.procedure_id))
 then raise exception 'Missing medical version'; end if;
 return new;
end;
$$;
create trigger medical22 before insert on run_reviews for each row execute function medical_basis22();
create trigger medical22 before insert on claim_decisions for each row execute function medical_basis22();
-- END MED22
--@end

-- 6r 規則需要的資料 · rule_fact_inputs　規則事實需求
create table product.rule_fact_inputs (
  rule_version_id uuid not null,
  entity_name text not null check (btrim(entity_name)<>''),
  allow_absence boolean not null,
  primary key (rule_version_id, entity_name),
  foreign key (rule_version_id) references benefit_rules (rule_version_id) on delete restrict
);

-- 19r 事實核對與重算封存 · run_fact_checks　理算事實核對
create table adjudication.run_fact_checks (
  run_id uuid not null,
  entity_name text not null check (btrim(entity_name)<>''),
  status_code text not null check (btrim(status_code)<>''),
  expected_hash text,
  reason_code text,
  evidence_id uuid not null,
  primary key (run_id, entity_name),
  foreign key (run_id, evidence_id) references run_evidence (run_id, evidence_id) on delete restrict,
  check ((status_code='USED' and expected_hash is not null and expected_hash ~ '^[0-9a-f]{64}$' and reason_code is null) or (status_code in ('ABSENT','EXCLUDED') and expected_hash is null and reason_code is not null)),
 check (reason_code in ('NO_RECORD','NOT_REQUIRED','OUT_OF_SCOPE','SUPERSEDED','DUPLICATE','REVOKED','INSUFFICIENT_EVIDENCE'))
);

-- 19r 事實核對與重算封存 · run_archives　理算重現封存
create table adjudication.run_archives (
  run_id uuid not null,
  engine_hash text not null check (btrim(engine_hash)<>''),
  rule_hash text not null check (btrim(rule_hash)<>''),
  input_hash text not null check (btrim(input_hash)<>''),
  output_hash text not null check (btrim(output_hash)<>''),
  primary key (run_id),
  foreign key (run_id) references claim_calculations (run_id) on delete restrict,
  check (engine_hash ~ '^[0-9a-f]{64}$'),
  check (rule_hash ~ '^[0-9a-f]{64}$'),
  check (input_hash ~ '^[0-9a-f]{64}$'),
  check (output_hash ~ '^[0-9a-f]{64}$')
);

-- 27r 重算比對 · replay_attempts　核賠重算驗證
create table claim.replay_attempts (
  attempt_id uuid not null default uuidv7(),
  decision_id uuid not null,
  checked_at timestamptz not null,
  output_hash text check (btrim(output_hash)<>''),
  evidence_id uuid not null,
  primary key (attempt_id),
  foreign key (decision_id) references decision_seals (decision_id) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
  check (output_hash ~ '^[0-9a-f]{64}$')
);

create function immutable_input23() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from run_archives where run_id=new.run_id) then raise exception 'Archived inputs'; end if;
 return new;
end;
$$;
create function verify_attempt24() returns trigger language plpgsql set search_path from current as $$
begin
 if not isfinite(new.checked_at) or not exists(select 1 from decision_seals s join evidence_records e on e.evidence_id=new.evidence_id
 where s.decision_id=new.decision_id and new.checked_at>=s.sealed_at and e.received_at>=new.checked_at)
 then raise exception 'Expected sealed decision, replay, then signed report'; end if;
 return new;
end;
$$;
create trigger replay24 before insert on replay_attempts for each row execute function verify_attempt24();
create function check_inputs23() returns trigger language plpgsql set search_path from current as $$
declare r record;
begin
 if tg_table_name='rule_fact_inputs' then
  if not exists(select 1 from pg_catalog.pg_tables where schemaname='claim' and tablename='h_'||new.entity_name)
   or exists(select 1 from claim_calculations where rule_version_id=new.rule_version_id)
  then raise exception 'Unknown or frozen input category'; end if;
 elsif tg_table_name='claim_calculations' then
  if not exists(select 1 from rule_fact_inputs where rule_version_id=new.rule_version_id
    and entity_name='claim_review_units' and not allow_absence)
  or (exists(select 1 from rule_fact_inputs where rule_version_id=new.rule_version_id and entity_name='ward_segments')
    and not exists(select 1 from rule_fact_inputs where rule_version_id=new.rule_version_id and entity_name='medical_encounters' and not allow_absence))
  then raise exception 'Declare mandatory unit and all input categories first'; end if;
 elsif tg_table_name in ('run_fact_checks','run_archives') then
  if exists(select 1 from run_reviews where run_id=new.run_id) or exists(select 1 from claim_decisions where run_id=new.run_id)
   or (tg_table_name='run_fact_checks' and exists(select 1 from run_archives where run_id=new.run_id))
  then raise exception 'Frozen archive'; end if;
 else
  select * into r from claim_calculations where run_id=new.run_id;
  if not found then raise exception 'CLM79: unknown calculation run %',new.run_id; end if;
  if not exists(select 1 from run_archives where run_id=r.run_id)
   or exists(with used as (
    select f.entity_name,encode(sha256(convert_to(string_agg(a.change_id::text||'@'||(a.used_on-date '2000-01-01')::text,
     ',' order by a.change_id,a.used_on),'UTF8')),'hex') digest from run_fact_changes a join fact_changes f using(change_id)
     where a.run_id=r.run_id group by f.entity_name)
    select 1 from (select * from rule_fact_inputs where rule_version_id=r.rule_version_id) q
     full join (select * from run_fact_checks where run_id=r.run_id) c using(entity_name)
     full join used u using(entity_name)
     left join evidence_records e on e.evidence_id=c.evidence_id
    where q.entity_name is null or c.entity_name is null or e.received_at>r.knowledge_at
     or c.expected_hash is distinct from u.digest or (not q.allow_absence and c.status_code<>'USED'))
  then raise exception 'Missing archive or inconsistent fact inventory'; end if;
 end if;
 return new;
end;
$$;
create trigger inventory23 before insert on rule_fact_inputs for each row execute function check_inputs23();
create trigger inventory23 before insert on claim_calculations for each row execute function check_inputs23();
create trigger inventory23 before insert on run_fact_checks for each row execute function check_inputs23();
create trigger inventory23 before insert on run_archives for each row execute function check_inputs23();
create trigger inventory23 before insert on run_reviews for each row execute function check_inputs23();
create trigger inventory23 before insert on claim_decisions for each row execute function check_inputs23();

create view claim.v_replay23 with (security_invoker=true) as
 select a.attempt_id,d.decision_id,d.run_id,d.decision_code,d.cash_entitlement,a.checked_at,
 case when a.output_hash is null then 'UNAVAILABLE' when a.output_hash=r.output_hash then 'MATCH' else 'MISMATCH' end as result
 from replay_attempts a join claim_decisions d using(decision_id) join run_archives r using(run_id);

-- 2c 聯絡點與送達偏好 · contact_points　聯絡點
create table party.contact_points (
  contact_id uuid not null default uuidv7(),
  channel text not null check (btrim(channel)<>''),
  endpoint_ref text not null check (btrim(endpoint_ref)<>''),
  primary key (contact_id),
  unique (channel, endpoint_ref)
);

-- 2c 聯絡點與送達偏好 · party_contacts　主體聯絡用途
create table party.party_contacts (
  party_id uuid not null,
  contact_id uuid not null,
  purpose text not null check (btrim(purpose)<>''),
  effective_at timestamptz not null,
  recorded_at timestamptz not null,
  permitted boolean not null,
  evidence_id uuid not null,
  primary key (party_id, contact_id, purpose, effective_at, recorded_at),
  foreign key (party_id) references parties (party_id) on delete restrict,
  foreign key (contact_id) references contact_points (contact_id) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);




-- 3r 契約間關係 · policy_relationships　契約關係沿革
create table policy.policy_relationships (
  source_id uuid not null,
  target_id uuid not null,
  relation_scheme text not null check (relation_scheme ~ '^[^[:space:]]+$'),
  relation_code text not null check (relation_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  effective_at timestamptz not null,
  recorded_at timestamptz not null,
  is_active boolean not null,
  evidence_id uuid not null,
  primary key (source_id, target_id, relation_scheme, relation_code, effective_at, recorded_at),
  foreign key (source_id) references policies (policy_id) on delete restrict,
  foreign key (target_id) references policies (policy_id) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
  check (source_id<>target_id)
);

-- 21n 通知送達途徑 · notice_routes　決定通知途徑
create table adjudication.notice_routes (
  decision_id uuid not null,
  recipient_id uuid not null,
  evidence_id uuid not null,
  contact_id uuid not null,
  sent_at timestamptz not null,
  primary key (decision_id, recipient_id, evidence_id, contact_id, sent_at),
  foreign key (contact_id) references contact_points (contact_id) on delete restrict,
  foreign key (decision_id, recipient_id, evidence_id) references decision_notices (decision_id, recipient_id, evidence_id) on delete restrict
);

-- 9g 地點與風險評估 · location_addresses　地點地址
--@if loss
-- @module loss
create table property.location_addresses (
  location_ref text not null check (btrim(location_ref)<>''),
  contact_id uuid not null,
  primary key (location_ref, contact_id),
  foreign key (location_ref) references geographic_locations (location_ref) on delete restrict,
  foreign key (contact_id) references contact_points (contact_id) on delete restrict
);
--@end

-- 9g 地點與風險評估 · place_assessments　場所風險評估
--@if loss
-- @module loss
create table property.place_assessments (
  assessment_ref uuid not null default uuidv7(),
  location_ref text not null check (btrim(location_ref)<>''),
  assessed_at timestamptz not null,
  peril_scheme text not null check (peril_scheme ~ '^[^[:space:]]+$'),
  peril_version text not null check (peril_version ~ '^[^[:space:]]+$'),
  peril_code text not null check (peril_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  result_scheme text not null check (result_scheme ~ '^[^[:space:]]+$'),
  result_code text not null check (result_code in ('EXPOSED','NOT_EXPOSED','UNDETERMINED','LOW','MODERATE','HIGH','EXTREME')),
  evidence_id uuid not null,
  primary key (assessment_ref),
  foreign key (location_ref) references geographic_locations (location_ref) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
--@end

-- 9g 地點與風險評估 · run_place_assessments　理算採信場所評估
--@if loss
-- @module loss
create table adjudication.run_place_assessments (
  run_id uuid not null,
  fact_id uuid not null,
  assessment_ref uuid not null,
  primary key (run_id, fact_id, assessment_ref),
  foreign key (assessment_ref) references place_assessments (assessment_ref) on delete restrict,
  foreign key (run_id, fact_id) references run_pc_facts (run_id, fact_id) on delete restrict
);
--@end

create function record_time25() returns trigger language plpgsql set search_path from current as $$
begin
 new.recorded_at:=claim.record_time79(new.recorded_at);
 if not exists(select 1 from evidence_records where evidence_id=new.evidence_id and received_at<=new.recorded_at)
 then raise exception 'Evidence not yet available'; end if;
 return new;
end;
$$;
create trigger stamp25 before insert on party_contacts for each row execute function record_time25();

create trigger stamp25 before insert on policy_relationships for each row execute function record_time25();

create function route25() returns trigger language plpgsql set search_path from current as $$
begin
 if not isfinite(new.sent_at) or new.sent_at>clock_timestamp()
 or not exists(select 1 from claim_decisions where decision_id=new.decision_id and decided_at<=new.sent_at)
 or (select permitted from party_contacts p where p.party_id=new.recipient_id and p.contact_id=new.contact_id
 and p.purpose='DECISION' and p.effective_at<=new.sent_at and p.recorded_at<=new.sent_at
 order by p.effective_at desc,p.recorded_at desc limit 1) is not true
 then raise exception 'No applicable delivery permission'; end if;
 return new;
end;
$$;
create trigger verify25 before insert on notice_routes for each row execute function route25();
create view claim.v_related_policies25 with (security_invoker=true) as
 with recursive edge(a,b) as (
 select source_id,target_id from policy_relationships union select target_id,source_id from policy_relationships
 ), reached(a,b) as (
 select policy_id,policy_id from policies
 union select r.a,e.b from reached r join edge e on e.a=r.b)
 select a as origin_id,b as related_id from reached;
--@if loss
-- BEGIN LOSS18
create function place25() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='location_addresses' then
  if not exists(select 1 from contact_points where contact_id=new.contact_id and channel='POST')
  then raise exception 'Postal endpoint required'; end if;
 elsif tg_table_name='geographic_locations' then
  if new.parent_ref is not null and not exists(select 1 from geographic_locations where location_ref=new.parent_ref)
  then raise exception 'Create parent before child'; end if;
 else
  if exists(select 1 from run_reviews where run_id=new.run_id)
   or exists(select 1 from claim_decisions where run_id=new.run_id)
   or not exists(select 1 from claim_calculations r join object_positions o on o.fact_id=new.fact_id
     join place_assessments a on a.location_ref=o.location_ref and a.assessment_ref=new.assessment_ref
     join run_evidence v on v.run_id=r.run_id and v.evidence_id=a.evidence_id
     join evidence_records e on e.evidence_id=v.evidence_id
     where r.run_id=new.run_id and a.assessed_at<=r.knowledge_at and e.received_at<=r.knowledge_at)
  then raise exception 'Place, knowledge time or source mismatch'; end if;
 end if;
 return new;
end;
$$;
create trigger verify25 before insert on geographic_locations for each row execute function place25();
create trigger verify25 before insert on location_addresses for each row execute function place25();
create trigger verify25 before insert on run_place_assessments for each row execute function place25();
-- END LOSS18
--@end
--@if medical
-- @module medical
create table medical.procedure_encounters (
 change_id uuid not null,
 session_id uuid not null,
 primary key (change_id),
 foreign key (change_id) references h_procedures (change_id) deferrable initially deferred,
 foreign key (session_id) references procedure_sessions (session_id)
);
-- @module medical
create table medical.procedure_sites (
 change_id uuid not null,
 site_scheme text not null check (site_scheme ~ '^[^[:space:]]+$'),
 site_version text not null check (site_version ~ '^[^[:space:]]+$'),
 site_code text not null check (site_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 side_code text not null check (btrim(side_code)<>''),
 primary key (change_id,site_scheme, site_version, site_code,side_code),
 foreign key (change_id) references h_procedures (change_id) deferrable initially deferred
);
--@end
-- 20r 他保費用採用與複查 · run_payment_expenses　他保費用採用明細
-- @module coordination
create table adjudication.run_payment_expenses (
  run_id uuid not null,
  payment_id uuid not null,
  receipt_ref text not null check (btrim(receipt_ref)<>''),
  line_no integer not null,
  split_no integer not null check (split_no>0),
  receipt_amount numeric(22,4) not null,
  original_amount numeric(22,4) not null,
  recognized numeric(22,4) not null,
  primary key (run_id, payment_id, receipt_ref, line_no, split_no),
  foreign key (run_id, payment_id) references run_other_payments (run_id, payment_id) on delete restrict,
  foreign key (payment_id, receipt_ref, line_no) references other_payment_expenses (payment_id, receipt_ref, line_no) on delete restrict,
  foreign key (run_id, receipt_ref, line_no, split_no) references run_expenses (run_id, receipt_ref, line_no, split_no) on delete restrict,
  check (receipt_amount>0 and receipt_amount<'NaN'::numeric and original_amount>0 and original_amount<'NaN'::numeric and recognized>0 and recognized<'NaN'::numeric)
);

-- 20r 他保費用採用與複查 · other_payment_reviews　他保給付複查來源
-- @module coordination
create table adjudication.other_payment_reviews (
  review_id uuid not null,
  payment_id uuid not null,
  primary key (review_id, payment_id),
  foreign key (review_id) references review_decisions (review_id) on delete restrict,
  foreign key (payment_id) references other_insurance_payments (payment_id) on delete restrict
);

-- 15r 非人身標的受診歸屬 · encounter_objects　就醫版本受診標的
--@if medical loss
-- @module medical
create table medical.encounter_objects (
  change_id uuid not null,
  subject_id uuid not null,
  evidence_id uuid not null,
  primary key (change_id),
  foreign key (change_id) references h_medical_encounters (change_id) on delete restrict deferrable initially deferred,
  foreign key (subject_id) references subject_properties (subject_id) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
--@end

-- 23r 抵押債權優先資格 · mortgage_rules　抵押優先給付規則
--@if loss
-- @module loss
create table liability.mortgage_rules (
  rule_version_id uuid not null,
  zone_name text not null check (btrim(zone_name)<>''),
  cure_days integer not null,
  proof_days integer not null,
  primary key (rule_version_id),
  foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
  check (cure_days>0 and proof_days>0)
);
--@end

-- 23r 抵押債權優先資格 · mortgage_findings　抵押權保費資格認定
--@if loss
-- @module loss
create table liability.mortgage_findings (
  allocation_decision_id uuid not null,
  interest_id uuid not null,
  premium_current boolean not null,
  evidence_id uuid not null,
  notified_on date,
  notice_id uuid,
  paid_on date,
  payment_id uuid,
  primary key (allocation_decision_id, interest_id),
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
  foreign key (notice_id) references evidence_records (evidence_id) on delete restrict,
  foreign key (payment_id) references evidence_records (evidence_id) on delete restrict,
  foreign key (allocation_decision_id, interest_id) references priority_settlements (allocation_decision_id, interest_id) on delete restrict,
  check ((notified_on is null)=(notice_id is null) and (paid_on is null)=(payment_id is null)),
  check (not premium_current or (notified_on is null and paid_on is null)),
  check (paid_on is null or (notified_on is not null and paid_on>=notified_on))
);
--@end

-- 23r 抵押債權優先資格 · mortgage_proofs　抵押清償繳款證明
--@if loss
-- @module loss
create table liability.mortgage_proofs (
  allocation_decision_id uuid not null,
  interest_id uuid not null,
  payment_ref text not null check (btrim(payment_ref)<>''),
  evidence_id uuid not null,
  primary key (allocation_decision_id, interest_id, payment_ref),
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
  foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
  foreign key (allocation_decision_id, interest_id) references mortgage_findings (allocation_decision_id, interest_id) on delete restrict
);
--@end

create view opt_api.other_payment_reviews with (security_invoker=true) as select * from adjudication.other_payment_reviews offset 0;
create view opt_api.run_payment_expenses with (security_invoker=true) as select * from adjudication.run_payment_expenses offset 0;
create index ix_external_expense15 on other_payment_expenses (receipt_ref,line_no,payment_id);
create index ix_item_receipt15 on h_item_expenses (receipt_ref,line_no,item_id);
create view claim.v_deductible_units23 with (security_invoker=true) as
 select r.review_unit_id,d.deductible_id from claim_calculations r join run_deductibles d using(run_id)
 union select r.review_unit_id,d.deductible_id from claim_calculations r join run_coverage_terms t using(run_id)
 join deductible_terms d using(coverage_term_id);
create view claim.v_unit_edges23 with (security_invoker=true) as
 with pools as (
 select r.review_unit_id,'L' k,l.account_ref ref from claim_calculations r join run_limits l using(run_id)
 union select u.review_unit_id,'L',a.account_ref from review_unit_scopes u join limit_accounts a using(program_ref,scope_ref)
 union select review_unit_id,'D',deductible_id::text from claim.v_deductible_units23)
 , hubs as (
 select review_unit_id,k,first_value(review_unit_id) over (partition by k,ref order by review_unit_id) as hub
 from pools where ref is not null)
 select review_unit_id src,hub dst,k reason from hubs where review_unit_id<>hub
 union select hub,review_unit_id,k from hubs where review_unit_id<>hub
 union select a.review_unit_id,b.review_unit_id,'POLICY' from claim_review_units a join policy_claims x on x.claim_id=a.claim_id
 join policy_relationships p on x.policy_id in (p.source_id,p.target_id)
 join policy_claims y on y.policy_id in (p.source_id,p.target_id) and y.policy_id<>x.policy_id
 join claim_review_units b on b.claim_id=y.claim_id
 union select x.review_unit_id,y.review_unit_id,'PRIOR' from calculation_prior_awards a
 join claim_decisions d on d.decision_id=a.source_decision_id join claim_calculations x on x.run_id=d.run_id
 join claim_calculations y on y.run_id=a.run_id;

create view claim.v_party_coverages23 with (security_invoker=true) as
 select party_id,coverage_id from coverage_subjects join subject_parties using(subject_id) union select party_id,coverage_id from coverage_subjects join subject_interests using(subject_id)
 union select insured_id,coverage_id from group_enrollments
 union select member_id,coverage_id from group_enrollments;
create view claim.v_policy_seeds23 with (security_invoker=true) as
 with identities(event_id,party_id) as (
 select change_id,party_id from h_persons union select change_id,party_id from h_parties
 union select change_id,party_id from h_party_identifiers union select change_id,party_id from h_item_parties
 union select change_id,party_id from h_review_unit_claimants
 union select x.change_id,y.party_id from h_party_identifiers x join h_party_identifiers y using(identifier_scheme,identifier_number)
--@if medical
-- BEGIN MED22
 union select w.change_id,p.party_id from h_ward_segments w join h_medical_encounters e using(encounter_id) join h_incident_parties p using(incident_party_id)
 union select e.change_id,p.party_id from h_medical_encounters e join h_incident_parties p using(incident_party_id)
 union select e.change_id,p.party_id from h_procedures e join h_incident_parties p using(incident_party_id)
 union select e.change_id,p.party_id from h_assessments e join h_incident_parties p using(incident_party_id)
 union select w.change_id,p.party_id from h_assessment_results w join h_assessments e using(assessment_id) join h_incident_parties p using(incident_party_id)
-- END MED22
--@end
 ), seeds(kind,event_id,coverage_id) as (
 select 'CHANGE'::text,i.event_id,c.coverage_id from identities i join v_party_coverages23 c using(party_id)
 union select 'EVIDENCE',e.evidence_id,c.coverage_id from h_item_evidence e join h_item_parties i using(item_id)
 join v_party_coverages23 c using(party_id)
 union select 'TERM',coverage_term_id,coverage_id from coverage_terms
 union select 'CLAUSE',coverage_clause_id,coverage_id from coverage_clauses
 union select 'ENROLLMENT',enrollment_id,coverage_id from group_enrollments
 union select 'IDENTITY',i.identity_entry_id,p.coverage_id from identity_reviews i join v_party_coverages23 p using(party_id)
 union select 'DIAGNOSIS',e.fact_version_id,p.coverage_id from opt_api.diagnosis_versions e join h_incident_parties x using(incident_party_id) join v_party_coverages23 p on p.party_id=x.party_id
 )
 select distinct kind,event_id,l.related_id as policy_id from seeds join policy_coverages p using(coverage_id)
 join v_related_policies25 l on l.origin_id=p.policy_id
 union select 'EVIDENCE',r.evidence_id,l.related_id from policy_relationships r join v_related_policies25 l on l.origin_id=r.source_id;

create view claim.v_impacted_units23 with (security_invoker=true) as
 with recursive direct(kind,event_id,run_id) as (

  select 'CHANGE'::text,p.descendant,r.run_id from run_fact_changes r join v_change_paths22 p on p.ancestor=r.change_id
  join fact_changes f on f.change_id=p.descendant where f.effective_on<=r.used_on
  union select 'CHANGE',f.change_id,r.run_id from change_scopes c join fact_changes f using(change_id)
   join claim_calculations r using(review_unit_id) where (r.knowledge_at<f.recorded_at or not claim.seen79(r.run_id,f.change_id))
 union select 'DIAGNOSIS',n.fact_version_id,a.run_id from run_assessments a
   join opt_api.assessment_diagnoses d using(determination_id) join opt_api.diagnosis_versions o using(fact_version_id)
   join opt_api.diagnosis_versions n on n.fact_ref=o.fact_ref and n.recorded_at>o.recorded_at
  union select 'INCIDENT',n.revision_id,a.run_id from run_incidents a join incident_revisions o using(revision_id)
   join incident_revisions n on n.incident_id=o.incident_id and n.recorded_at>o.recorded_at

 ), seed(kind,event_id,review_unit_id) as (
 select d.kind,d.event_id,r.review_unit_id from direct d join claim_calculations r using(run_id)
--@if medical loss
-- BEGIN OBJECT15
 union select 'CHANGE',x.change_id,u.review_unit_id from encounter_objects x
 join claim_review_units u using(subject_id)
-- END OBJECT15
--@end
 union select 'CHANGE',change_id,review_unit_id from change_scopes
--@if loss
-- BEGIN LOSS18
 union select 'CHANGE',x.change_id,u.review_unit_id from h_expense_losses x join h_item_expenses i using(receipt_ref,line_no) join h_item_review_units u using(item_id)
-- END LOSS18
--@end
--@if medical
-- BEGIN MED22
 union select 'CHANGE',x.change_id,u.review_unit_id from h_expense_encounters x join h_item_expenses i using(receipt_ref,line_no) join h_item_review_units u using(item_id)
-- END MED22
--@end
 union select 'CHANGE',s.change_id,u.review_unit_id from h_item_expenses s join h_item_review_units u using(item_id)
 union select 'CHANGE',l.change_id,u.review_unit_id from h_expense_lines l join h_item_expenses s using(receipt_ref,line_no) join h_item_review_units u using(item_id)
 union select 'CHANGE',z.change_id,u.review_unit_id from h_expense_documents z join h_item_expenses s using(receipt_ref) join h_item_review_units u using(item_id)
 union select p.kind,p.event_id,u.review_unit_id from v_policy_seeds23 p join policy_claims c using(policy_id)
 join claim_review_units u using(claim_id)
 union select 'CHANGE',e.change_id,u.review_unit_id from h_item_evidence e join h_item_review_units u using(item_id)
 union select 'CHANGE',f.change_id,r.review_unit_id from fact_changes f join run_fact_checks c using(entity_name)
 join claim_calculations r using(run_id) where c.status_code<>'USED' and (f.recorded_at>r.knowledge_at or not claim.seen79(r.run_id,f.change_id))
 and not exists(select 1 from v_policy_seeds23 p where p.kind='CHANGE' and p.event_id=f.change_id)
 union select 'EVIDENCE',e.evidence_id,u.review_unit_id from h_item_evidence e join h_item_review_units u using(item_id)
 union select 'EVIDENCE',e.evidence_id,r.review_unit_id from run_evidence e join claim_calculations r using(run_id)
 union select 'EVIDENCE',e.evidence_id,t.review_unit_id from requirement_evidence e
 join requirement_assessments a using(finding_id) join document_requirements t using(requirement_id)
 union select 'EVIDENCE',e.evidence_id,c.review_unit_id from deadline_evidence e join claim_deadlines d using(deadline_id)
 join completeness_assessments c using(completeness_id)
 union select 'COMPLETENESS',completeness_id,review_unit_id from completeness_assessments
 union select 'DEADLINE',d.deadline_id,c.review_unit_id from claim_deadlines d join completeness_assessments c using(completeness_id)
 union select 'INCIDENT',i.revision_id,u.review_unit_id from incident_revisions i join h_review_unit_incidents u using(incident_id)
--@if medical
-- BEGIN MED22
 union select 'CHANGE',w.change_id,r.review_unit_id from h_ward_segments w join h_medical_encounters e using(encounter_id)
 join run_fact_changes x on x.change_id=e.change_id join claim_calculations r using(run_id)
 union select 'CHANGE',w.change_id,r.review_unit_id from h_ward_segments w join benefit_event_encounters g using(encounter_id)
 join run_event_groups a using(event_group_id) join claim_calculations r using(run_id)
-- END MED22
--@end
--@if loss
-- BEGIN LOSS18
 union select 'PLACE',a.assessment_ref,c.review_unit_id from place_assessments a join object_positions z using(location_ref)
 join run_pc_facts x using(fact_id) join claim_calculations c using(run_id)
-- END LOSS18
--@end
 union select 'RETURN',x.return_id,r.review_unit_id from payment_return_lines x
 join benefit_allocations b using(allocation_id) join benefit_installments i using(installment_id)
 join awarded_benefits w using(benefit_id) join allocation_decisions a using(allocation_decision_id)
 join claim_decisions d on d.decision_id=a.claim_decision_id join claim_calculations r on r.run_id=d.run_id
 union select 'REVERSAL',p.instruction_id,r.review_unit_id from payout_reversals x join payouts p using(payment_ref)
 join payout_lines l using(payment_ref) join benefit_allocations b using(allocation_id)
 join benefit_installments i using(installment_id) join awarded_benefits w using(benefit_id)
 join allocation_decisions a using(allocation_decision_id) join claim_decisions d on d.decision_id=a.claim_decision_id
 join claim_calculations r on r.run_id=d.run_id
 union select 'REVISION',d.decision_id,r.review_unit_id from claim_decisions d join claim_calculations r using(run_id)
 where d.prior_decision_id is not null
 union select 'OTHER',n.payment_id,r.review_unit_id from opt_api.other_insurance_payments n
 join opt_api.other_insurance_payments p on p.external_event_id=n.external_event_id and p.recorded_at<=n.recorded_at
 join opt_api.other_payment_expenses m on m.payment_id=p.payment_id
 join opt_api.run_expenses x on x.receipt_ref=m.receipt_ref and x.line_no=m.line_no
 join claim_calculations r on r.run_id=x.run_id
 union select 'OTHER',n.payment_id,u.review_unit_id from opt_api.other_insurance_payments n
 join opt_api.other_payment_expenses m on m.payment_id=n.payment_id
 join h_item_expenses l on l.receipt_ref=m.receipt_ref and l.line_no=m.line_no
 join h_item_review_units u using(item_id)
 union select 'OTHER',n.payment_id,r.review_unit_id from opt_api.other_insurance_payments n
 join opt_api.other_insurance_payments p on p.external_event_id=n.external_event_id and p.recorded_at<n.recorded_at
 join opt_api.run_other_payments x on x.payment_id=p.payment_id join claim_calculations r on r.run_id=x.run_id
 union select 'HOLD',h.hold_id,r.review_unit_id from opt_api.limit_holds h join run_limits l using(account_ref)
 join claim_calculations r using(run_id)
 union select 'HOLD',h.hold_id,s.review_unit_id from opt_api.limit_holds h join limit_accounts a using(account_ref)
 join review_unit_scopes s using(program_ref,scope_ref)
 ), reached(kind,event_id,review_unit_id) as (
 select * from seed
 union select 'EVIDENCE',n.evidence_id,s.review_unit_id from seed s join evidence_records o on o.evidence_id=s.event_id
 join evidence_records n using(source_code,source_ref) where s.kind='EVIDENCE' and n.received_at>=o.received_at
 union select a.kind,a.event_id,e.dst from reached a join v_unit_edges23 e on e.src=a.review_unit_id)
 select * from reached;

create view claim.v_interest_review23 with (security_invoker=true) as
 select i.*,c.completeness_id,d.deadline_id,l.calculation_id,j.amount from v_impacted_units23 i
 left join completeness_assessments c using(review_unit_id) left join claim_deadlines d using(completeness_id)
 left join late_interest_calculations l using(deadline_id) left join late_interest_decisions j using(calculation_id);

create view claim.v_candidates23 with (security_invoker=true) as
 with origin as (
 select kind,event_id,policy_id from v_policy_seeds23
 union select i.kind,i.event_id,c.policy_id from v_impacted_units23 i join claim_review_units u using(review_unit_id)
 join policy_claims c using(claim_id))
 select distinct a.kind,a.event_id,p.policy_id,p.coverage_id,b.benefit_ref,s.subject_id,
 c.claim_id,u.review_unit_id,u.occurrence_ref
 from origin a join v_related_policies25 rel on rel.origin_id=a.policy_id join policy_coverages p on p.policy_id=rel.related_id join coverage_benefits b using(coverage_id)
 left join benefit_subjects s using(coverage_id,benefit_ref)
 left join policy_claims c on c.policy_id=p.policy_id
 left join claim_review_units u on u.claim_id=c.claim_id and u.coverage_id=b.coverage_id and u.benefit_ref=b.benefit_ref
 and (s.subject_id is null or s.subject_id=u.subject_id);

create view claim.v_unrouted23 with (security_invoker=true) as
 with events(kind,event_id) as (
 select 'CHANGE'::text,change_id from fact_changes
 union all select 'EVIDENCE',evidence_id from evidence_records
 union all select 'DIAGNOSIS',fact_version_id from opt_api.diagnosis_versions
 union all select 'INCIDENT',revision_id from incident_revisions
 union all select 'TERM',coverage_term_id from coverage_terms
 union all select 'CLAUSE',coverage_clause_id from coverage_clauses
 union all select 'IDENTITY',identity_entry_id from identity_evidence
 union all select 'ENROLLMENT',enrollment_id from group_enrollments
--@if loss
-- BEGIN LOSS18
 union all select 'PLACE',assessment_ref from place_assessments
-- END LOSS18
--@end
 union all select 'COMPLETENESS',completeness_id from completeness_assessments
 union all select 'DEADLINE',deadline_id from claim_deadlines
 union all select 'RETURN',return_id from payment_returns
 union all select 'REVERSAL',p.instruction_id from payout_reversals x join payouts p using(payment_ref)
 union all select 'REVISION',decision_id from claim_decisions where prior_decision_id is not null
 union all select 'OTHER',payment_id from opt_api.other_insurance_payments
 union all select 'HOLD',hold_id from opt_api.limit_holds)
 select e.* from events e where not exists(select 1 from v_candidates23 c where c.kind=e.kind and c.event_id=e.event_id);

create view claim.v_impacted_decisions22 with (security_invoker=true) as
 with impacted as (
 select i.kind,i.event_id,d.decision_id from v_impacted_units23 i join claim_calculations r using(review_unit_id)
 join claim_decisions d using(run_id))
 select i.*,d.run_id,r.review_unit_id,u.claim_id,u.coverage_id,u.benefit_ref,d.cash_entitlement,s.sealed_at,
 exists(select 1 from allocation_decisions l join awarded_benefits b using(allocation_decision_id)
  join benefit_installments t using(benefit_id) join benefit_allocations a using(installment_id)
  join payout_lines p using(allocation_id) where l.claim_decision_id=i.decision_id) as ever_paid
 from impacted i join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
 join claim_review_units u using(review_unit_id) left join decision_seals s using(decision_id);
create function check_impact22() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from review_decisions d join review_cases c using(review_id)
  join v_impacted_decisions22 i on i.decision_id=d.decision_id and i.review_unit_id=c.review_unit_id
  join fact_changes f on f.change_id=i.event_id
  where d.review_id=new.review_id and i.kind='CHANGE' and f.change_id=new.change_id
   and f.recorded_at<=c.opened_at and not exists(select 1 from review_outcomes o where o.review_id=d.review_id))
 then raise exception 'Unrelated or closed review'; end if;
 return new;
end;
$$;
create trigger related22 before insert on change_reviews for each row execute function check_impact22();
create view claim.v_review_deltas22 with (security_invoker=true) as
 select r.review_id,d.decision_id,o.result_code,o.replacement_id,
 case when n.decision_id is not null then
   (case when n.decision_code='DENIED' then 0 else n.cash_entitlement end)
   - (case when d.decision_code='DENIED' then 0 else d.cash_entitlement end)
 end as entitlement_change
 from review_decisions r join claim_decisions d using(decision_id)
 left join review_outcomes o using(review_id) left join claim_decisions n on n.decision_id=o.replacement_id
 where exists(select 1 from change_reviews x where x.review_id=r.review_id)
 or exists(select 1 from opt_api.other_payment_reviews x where x.review_id=r.review_id);
create trigger apply22 after insert on h_parties for each row execute function project22('party','parties','VERSIONED','party_id');
create trigger guard22 before insert or update or delete on parties for each row execute function projection_guard22();
create trigger apply22 after insert on h_persons for each row execute function project22('party','persons','VERSIONED','party_id');
create trigger guard22 before insert or update or delete on persons for each row execute function projection_guard22();
create index ix_h_party_identifiers15 on h_party_identifiers (party_id,identifier_scheme,identifier_number);
create trigger apply22 after insert on h_party_identifiers for each row execute function project22('party','party_identifiers','LINK','party_id,identifier_scheme,identifier_number');
create trigger guard22 before insert or update or delete on party_identifiers for each row execute function projection_guard22();
create trigger apply22 after insert on h_claim_submissions for each row execute function project22('claim','claim_submissions','VERSIONED','submission_id');
create trigger guard22 before insert or update or delete on claim_submissions for each row execute function projection_guard22();
create trigger apply22 after insert on h_submission_items for each row execute function project22('claim','submission_items','VERSIONED','item_id');
create trigger guard22 before insert or update or delete on submission_items for each row execute function projection_guard22();
create trigger apply22 after insert on h_item_parties for each row execute function project22('claim','item_parties','LINK','item_id,party_id,role_scheme,role_code');
create trigger guard22 before insert or update or delete on item_parties for each row execute function projection_guard22();
create trigger apply22 after insert on h_incidents for each row execute function project22('claim','incidents','VERSIONED','incident_id');
create trigger guard22 before insert or update or delete on incidents for each row execute function projection_guard22();
create trigger apply22 after insert on h_incident_parties for each row execute function project22('claim','incident_parties','VERSIONED','incident_party_id');
create trigger guard22 before insert or update or delete on incident_parties for each row execute function projection_guard22();
create trigger apply22 after insert on h_incident_roles for each row execute function project22('claim','incident_roles','LINK','incident_party_id,role_scheme,role_code');
create trigger guard22 before insert or update or delete on incident_roles for each row execute function projection_guard22();
create trigger apply22 after insert on h_incident_categories for each row execute function project22('claim','incident_categories','LINK','incident_id,category_scheme,category_version,category_code');
create trigger guard22 before insert or update or delete on incident_categories for each row execute function projection_guard22();
create trigger apply22 after insert on h_item_incidents for each row execute function project22('claim','item_incidents','LINK','item_id,incident_id');
create trigger guard22 before insert or update or delete on item_incidents for each row execute function projection_guard22();
create trigger apply22 after insert on h_incident_links for each row execute function project22('claim','incident_links','LINK','prior_id,subsequent_id');
create trigger guard22 before insert or update or delete on incident_links for each row execute function projection_guard22();
create trigger apply22 after insert on h_claim_review_units for each row execute function project22('claim','claim_review_units','VERSIONED','review_unit_id');
create trigger guard22 before insert or update or delete on claim_review_units for each row execute function projection_guard22();
create trigger apply22 after insert on h_item_review_units for each row execute function project22('claim','item_review_units','LINK','item_id,review_unit_id');
create trigger guard22 before insert or update or delete on item_review_units for each row execute function projection_guard22();
create trigger apply22 after insert on h_benefit_due_events for each row execute function project22('claim','benefit_due_events','VERSIONED','review_unit_id');
create trigger guard22 before insert or update or delete on benefit_due_events for each row execute function projection_guard22();
create trigger apply22 after insert on h_member_eligibility for each row execute function project22('claim','member_eligibility','VERSIONED','review_unit_id');
create trigger guard22 before insert or update or delete on member_eligibility for each row execute function projection_guard22();
create trigger apply22 after insert on h_review_unit_claimants for each row execute function project22('claim','review_unit_claimants','LINK','review_unit_id,party_id');
create trigger guard22 before insert or update or delete on review_unit_claimants for each row execute function projection_guard22();
create trigger apply22 after insert on h_review_unit_incidents for each row execute function project22('claim','review_unit_incidents','LINK','review_unit_id,incident_id');
create trigger guard22 before insert or update or delete on review_unit_incidents for each row execute function projection_guard22();
--@if loss
create trigger apply22 after insert on h_losses for each row execute function project22('property','losses','VERSIONED','loss_id');
create trigger guard22 before insert or update or delete on losses for each row execute function projection_guard22();
create trigger apply22 after insert on h_item_losses for each row execute function project22('property','item_losses','LINK','item_id,loss_id');
create trigger guard22 before insert or update or delete on item_losses for each row execute function projection_guard22();
--@end
create trigger apply22 after insert on h_item_evidence for each row execute function project22('claim','item_evidence','LINK','item_id,evidence_id');
create trigger guard22 before insert or update or delete on item_evidence for each row execute function projection_guard22();
--@if loss
create trigger apply22 after insert on h_expense_losses for each row execute function project22('property','expense_losses','LINK','receipt_ref,line_no,split_no,loss_id');
create trigger guard22 before insert or update or delete on expense_losses for each row execute function projection_guard22();
create trigger apply22 after insert on h_review_unit_losses for each row execute function project22('property','review_unit_losses','LINK','review_unit_id,loss_id');
create trigger guard22 before insert or update or delete on review_unit_losses for each row execute function projection_guard22();
--@end
--@if medical
create index ix_h_medical_encounters15 on h_medical_encounters (encounter_id);
create trigger apply22 after insert on h_medical_encounters for each row execute function project22('medical','medical_encounters','VERSIONED','encounter_id');
create trigger guard22 before insert or update or delete on medical_encounters for each row execute function projection_guard22();
create index ix_h_ward_segments15 on h_ward_segments (encounter_id,started_at);
create trigger apply22 after insert on h_ward_segments for each row execute function project22('medical','ward_segments','VERSIONED','encounter_id,started_at');
create trigger guard22 before insert or update or delete on ward_segments for each row execute function projection_guard22();
create trigger apply22 after insert on h_item_stays for each row execute function project22('medical','item_stays','LINK','item_id,encounter_id');
create trigger guard22 before insert or update or delete on item_stays for each row execute function projection_guard22();
create trigger apply22 after insert on h_procedures for each row execute function project22('medical','procedures','VERSIONED','procedure_id');
create trigger guard22 before insert or update or delete on procedures for each row execute function projection_guard22();
create trigger apply22 after insert on h_assessments for each row execute function project22('medical','assessments','VERSIONED','assessment_id');
create trigger guard22 before insert or update or delete on assessments for each row execute function projection_guard22();
create trigger apply22 after insert on h_assessment_results for each row execute function project22('medical','assessment_results','VERSIONED','assessment_id,instrument_scheme,instrument_code,version_code,metric_code');
create trigger guard22 before insert or update or delete on assessment_results for each row execute function projection_guard22();
--@end
create trigger apply22 after insert on h_expense_documents for each row execute function project22('evidence','expense_documents','VERSIONED','receipt_ref');
create trigger guard22 before insert or update or delete on expense_documents for each row execute function projection_guard22();
create trigger apply22 after insert on h_expense_lines for each row execute function project22('evidence','expense_lines','VERSIONED','receipt_ref,line_no');
create trigger guard22 before insert or update or delete on expense_lines for each row execute function projection_guard22();
--@if medical
create trigger apply22 after insert on h_expense_encounters for each row execute function project22('medical','expense_encounters','LINK','receipt_ref,line_no,split_no,encounter_id');
create trigger guard22 before insert or update or delete on expense_encounters for each row execute function projection_guard22();
--@end
create trigger apply22 after insert on h_item_expenses for each row execute function project22('evidence','item_expenses','LINK','item_id,receipt_ref,line_no');
create trigger guard22 before insert or update or delete on item_expenses for each row execute function projection_guard22();
create trigger apply22 after insert on h_risk_objects for each row execute function project22('policy','risk_objects','VERSIONED','object_id');
create trigger guard22 before insert or update or delete on risk_objects for each row execute function projection_guard22();



create function guard_returns15() returns trigger language plpgsql set search_path from current as $$
declare h record;
begin
 if tg_table_name='payout_reversals' then
  if exists(select 1 from payment_returns where payment_ref=new.payment_ref or return_ref=new.reversal_ref)
  then raise exception 'Already returned in parts'; end if;
  return new;
 end if;
 select * into strict h from payment_returns where return_id=new.return_id;
 if not exists(select 1 from payouts p where p.payment_ref=h.payment_ref and p.paid_on<=h.returned_on)
 or exists(select 1 from payout_reversals where payment_ref=h.payment_ref or reversal_ref=h.return_ref)
 or h.returned_amount is distinct from (select sum(principal+interest) from payment_return_lines where return_id=h.return_id)
 or exists(select 1 from payment_return_lines x where x.return_id=h.return_id and
  not exists(select 1 from v_payment_parts b where b.payment_ref=h.payment_ref and b.allocation_id=x.allocation_id
   and b.reversed_on is null and b.interest_paid>=0 and b.principal_paid>=0
   and b.principal_paid>=(select coalesce(sum(amount),0) from recovery_sources where payment_ref=b.payment_ref and allocation_id=b.allocation_id)
      -(select coalesce(sum(amount),0) from recovery_releases where payment_ref=b.payment_ref and allocation_id=b.allocation_id)))
 then raise exception 'Unmatched return or amount exceeds available payment'; end if;
 return new;
end;
$$;
create constraint trigger return_check after insert on payment_returns deferrable initially deferred for each row execute function guard_returns15();
create constraint trigger return_line_check after insert on payment_return_lines deferrable initially deferred for each row execute function guard_returns15();
create constraint trigger full_check after insert on payout_reversals deferrable initially deferred for each row execute function guard_returns15();
create function return_gate15() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from benefit_allocations a join benefit_installments i using(installment_id)
  join awarded_benefits b using(benefit_id) join v_allocation_versions d using(allocation_decision_id)
  join claim_calculations r using(run_id) where a.allocation_id=new.allocation_id
  and (select state_code from review_unit_events where review_unit_id=r.review_unit_id
       order by event_no desc limit 1) in ('CLOSED','NOT_APPLICABLE'))
 then raise exception 'Reopen the returned allocation before recording a return'; end if;
 return new;
end;
$$;
create trigger return_gate before insert on payment_return_lines for each row execute function return_gate15();
create constraint trigger return_balance after insert on payment_returns deferrable initially deferred for each row execute function payment_guard();

create function other_review_lock15() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from opt_api.other_payment_reviews where payment_id=new.payment_id)
 then raise exception 'Submit a new payment version after review'; end if;
 return new;
end;
$$;
create trigger review_lock15 before insert on other_payment_expenses for each row execute function other_review_lock15();
create trigger review_lock15 before insert on other_payment_evidence for each row execute function other_review_lock15();
create function other_review15() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from review_decisions d join review_cases c using(review_id)
 join v_impacted_decisions22 i on i.decision_id=d.decision_id and i.review_unit_id=c.review_unit_id
 join opt_api.other_insurance_payments p on p.payment_id=i.event_id
 where d.review_id=new.review_id and i.kind='OTHER' and p.payment_id=new.payment_id
 and p.recorded_at<=c.opened_at and not exists(select 1 from review_outcomes o where o.review_id=d.review_id))
 then raise exception 'Unrelated external payment or closed review'; end if;
 return new;
end;
$$;
create trigger related15 before insert on other_payment_reviews for each row execute function other_review15();
create function check_expenses15() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select from opt_api.run_expenses e where e.run_id=new.run_id and e.expense_rate is not null
    and e.converted_amount is distinct from round(e.recognized*e.expense_rate,e.rate_scale))
 then raise exception 'BR84: invalid expense conversion'; end if;
 if exists(select 1 from opt_api.run_other_payments x where x.run_id=new.run_id
  and (exists(select 1 from opt_api.run_expenses e where e.run_id=x.run_id)
       or exists(select 1 from opt_api.other_payment_expenses m where m.payment_id=x.payment_id))
  and x.recognized<>(select coalesce(sum(s.recognized),0) from opt_api.run_payment_expenses s
   where s.run_id=x.run_id and s.payment_id=x.payment_id))
 or exists(select 1 from opt_api.run_payment_expenses s join opt_api.other_payment_expenses m using(payment_id,receipt_ref,line_no)
  where s.run_id=new.run_id group by s.payment_id,s.receipt_ref,s.line_no,m.amount having sum(s.original_amount)>m.amount)
 or exists(select 1 from opt_api.run_payment_expenses s join opt_api.run_expenses e using(run_id,receipt_ref,line_no,split_no)
  where s.run_id=new.run_id group by s.receipt_ref,s.line_no,s.split_no,e.recognized,e.converted_amount having sum(s.receipt_amount)>e.recognized or sum(s.recognized)>coalesce(e.converted_amount,e.recognized))
 or exists(select 1 from opt_api.run_payment_expenses s join opt_api.other_insurance_payments p using(payment_id)
  join opt_api.other_insurance_coverages o using(other_id) join claim_calculations r using(run_id)
  join claim_review_units u using(review_unit_id) join policy_claims c using(claim_id)
  join opt_api.expense_documents z on z.receipt_ref=s.receipt_ref
  where s.run_id=new.run_id and ((c.currency_code=o.currency_code and s.original_amount<>s.recognized)
  or (z.currency_code=c.currency_code and s.receipt_amount<>s.recognized)
  or (z.currency_code<>c.currency_code and not exists(select 1 from run_expenses q
    where q.run_id=s.run_id and q.receipt_ref=s.receipt_ref and q.line_no=s.line_no and q.split_no=s.split_no
      and s.recognized<=q.converted_amount and s.recognized=round(s.receipt_amount*q.expense_rate,q.rate_scale)))
  or (z.currency_code=o.currency_code and s.receipt_amount<>s.original_amount)))
 then raise exception 'Inconsistent itemized external payment'; end if;
 return new;
end;
$$;
-- BR-82 封存時逐筆核對本次採用的憑證版本、申請範圍及分攤額。
create view evidence.v_expense_evidence with (security_invoker=true) as
 select d.receipt_ref,d.change_id,s.evidence_id,r.type_scheme,r.type_version,r.type_code,r.received_at
 from h_expense_documents d join change_sources s using(change_id)
 join evidence_records r using(evidence_id);

create function adjudication.expense82() returns trigger language plpgsql set search_path from current as $$
declare unit_key uuid; rule_key uuid; claim_ccy text;
begin
 select r.review_unit_id,r.rule_version_id,c.currency_code into strict unit_key,rule_key,claim_ccy
 from claim_calculations r join claim_review_units u using(review_unit_id) join policy_claims c using(claim_id)
 where r.run_id=new.run_id;
 if exists(select 1 from run_expenses e where e.run_id=new.run_id and not exists(
  select 1 from run_fact_changes a join h_expense_lines l using(change_id)
  join h_expense_documents z on z.receipt_ref=l.receipt_ref
  join run_fact_changes b on b.change_id=z.change_id and b.run_id=a.run_id and b.used_on=a.used_on
  join h_item_expenses i on i.item_id=e.expense_item_id and i.receipt_ref=l.receipt_ref and i.line_no=l.line_no
  join run_fact_changes f on f.change_id=i.change_id and f.run_id=a.run_id and f.used_on=a.used_on
  join h_item_review_units u on u.item_id=i.item_id and u.review_unit_id=unit_key
  join run_fact_changes v on v.change_id=u.change_id and v.run_id=a.run_id and v.used_on=a.used_on
  where a.run_id=e.run_id and l.receipt_ref=e.receipt_ref and l.line_no=e.line_no
   and ((z.currency_code=claim_ccy and e.expense_rate is null)
    or (z.currency_code<>claim_ccy and e.expense_rate is not null and e.converted_amount>0
     and exists(select 1 from evidence_records fx join claim_calculations rr on rr.run_id=e.run_id
      where fx.evidence_id=e.rate_evidence_id and fx.received_at<=rr.knowledge_at and e.rate_on<=(rr.knowledge_at at time zone 'UTC')::date)))
   and e.recognized<=l.line_amount
   and not exists(select 1 from expense_allocations newer where newer.receipt_ref=e.receipt_ref
     and newer.line_no=e.line_no and newer.replaces_split=e.split_no)
   and (select sum(g.amount) from expense_allocations g where g.receipt_ref=l.receipt_ref and g.line_no=l.line_no and not exists(select 1 from expense_allocations nxt where nxt.receipt_ref=g.receipt_ref and nxt.line_no=g.line_no and nxt.replaces_split=g.split_no))<=l.line_amount
   and exists(select 1 from item_expenses t join item_review_units j using(item_id)
    where t.item_id=i.item_id and t.receipt_ref=i.receipt_ref and t.line_no=i.line_no and j.review_unit_id=unit_key)
   and exists(select 1 from change_sources s join run_evidence g using(evidence_id)
     where s.change_id=z.change_id and g.run_id=e.run_id)))
 then raise exception 'EXP82: missing matched item, document, currency, evidence or line version'; end if;
--@if medical
-- BEGIN MED22
 if exists(select 1 from run_expenses e join expense_encounters t using(receipt_ref,line_no,split_no)
  where e.run_id=new.run_id and not exists(
   select 1 from run_fact_changes a join h_expense_encounters x using(change_id)
   join h_medical_encounters h on h.encounter_id=x.encounter_id
   join run_fact_changes b on b.change_id=h.change_id and b.run_id=a.run_id and b.used_on=a.used_on
   where a.run_id=e.run_id and x.receipt_ref=e.receipt_ref and x.line_no=e.line_no
    and x.split_no=e.split_no and x.encounter_id=t.encounter_id))
 then raise exception 'EXP82: missing encounter basis'; end if;
-- END MED22
--@end
 if exists(select 1 from run_expenses e join rule_fact_inputs q on q.rule_version_id=rule_key
   where e.run_id=new.run_id and q.entity_name='expense_encounters' and not q.allow_absence
   and not exists(select 1 from opt_api.expense_encounters m where m.receipt_ref=e.receipt_ref
    and m.line_no=e.line_no and m.split_no=e.split_no))
 then raise exception 'EXP82: medical rule requires an encounter per split'; end if;
--@if loss
-- BEGIN LOSS18
 if exists(select 1 from run_expenses e left join expense_losses s using(receipt_ref,line_no,split_no)
  where e.run_id=new.run_id and
  ((s.loss_id is null and exists(select 1 from rule_fact_inputs q where q.rule_version_id=rule_key
     and q.entity_name='expense_losses' and not q.allow_absence))
   or (s.loss_id is not null and not exists(
    select 1 from h_expense_losses x join run_fact_changes a on a.change_id=x.change_id
    join h_review_unit_losses u on u.loss_id=x.loss_id and u.review_unit_id=unit_key
    join run_fact_changes b on b.change_id=u.change_id and b.run_id=a.run_id and b.used_on=a.used_on
    join h_losses h on h.loss_id=x.loss_id
    join run_fact_changes c on c.change_id=h.change_id and c.run_id=a.run_id and c.used_on=a.used_on
    join review_unit_losses v on v.loss_id=x.loss_id and v.review_unit_id=unit_key
    where a.run_id=e.run_id and x.receipt_ref=e.receipt_ref and x.line_no=e.line_no
      and x.split_no=e.split_no and x.loss_id=s.loss_id
      and exists(select 1 from h_item_expenses ie join h_item_review_units iu using(item_id)
       join h_item_losses il using(item_id)
       join item_losses live on live.item_id=il.item_id and live.loss_id=il.loss_id
       join item_review_units cur on cur.item_id=ie.item_id and cur.review_unit_id=unit_key
       join item_expenses ce on ce.item_id=ie.item_id and ce.receipt_ref=e.receipt_ref and ce.line_no=e.line_no
       where ie.item_id=e.expense_item_id and ie.receipt_ref=e.receipt_ref and ie.line_no=e.line_no and iu.review_unit_id=unit_key and il.loss_id=x.loss_id
        and not exists(select 1 from (values(ie.change_id),(iu.change_id),(il.change_id)) need(id)
         where not exists(select 1 from run_fact_changes k where k.run_id=e.run_id and k.used_on=a.used_on and k.change_id=need.id)))))))
 then raise exception 'EXP82: missing loss or wrong review unit'; end if;
-- END LOSS18
--@end
 return new;
end;
$$;
create trigger expense82 before insert on run_archives for each row execute function adjudication.expense82();

create trigger expense15 before insert on run_archives for each row execute function check_expenses15();

--@if medical
-- BEGIN MED22
create function version_details15() returns trigger language plpgsql set search_path from current as $$
begin
 if has_payload22(new.change_id) or not exists(select 1 from change_sources where change_id=new.change_id)
 then raise exception 'Attach evidence and details before typed version'; end if;
 return new;
end;
$$;
create trigger detail15 before insert on procedure_sites for each row execute function version_details15();
create trigger detail15 before insert on procedure_encounters for each row execute function version_details15();
create function session_check15() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from run_fact_changes f join h_procedures p using(change_id)
  join procedure_encounters x using(change_id) join procedure_sessions s using(session_id)
  where f.run_id=new.run_id and not exists(select 1 from run_fact_changes a join h_medical_encounters e using(change_id)
   where a.run_id=f.run_id and e.encounter_id=s.encounter_id and e.incident_party_id=p.incident_party_id
    and p.performed_on>=e.started_on and (e.ended_on is null or p.performed_on<=e.ended_on)))
 or exists(select 1 from run_event_groups g join benefit_event_procedures t using(event_group_id)
  where g.run_id=new.run_id and not exists(select 1 from run_fact_changes f join h_procedures p using(change_id)
    where f.run_id=g.run_id and p.procedure_id=t.procedure_id))
 then raise exception 'Missing or inconsistent procedure context'; end if;
 return new;
end;
$$;
create trigger session15 before insert on run_archives for each row execute function session_check15();
-- END MED22
--@end

--@if medical loss
-- BEGIN OBJECT15
create trigger detail15 before insert on encounter_objects for each row execute function version_details15();
create function object_check15() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='h_medical_encounters' then
  if (new.encounter_type='VETERINARY' and not exists(select 1 from encounter_objects where change_id=new.change_id))
   or exists(select 1 from encounter_objects x where x.change_id=new.change_id and not exists(
     select 1 from change_sources c where c.change_id=x.change_id and c.evidence_id=x.evidence_id))
  then raise exception 'Missing treated object or supporting evidence'; end if;
 else
  if exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
    join run_fact_changes a using(run_id) join h_medical_encounters e using(change_id)
    left join encounter_objects x using(change_id)
    where r.run_id=new.run_id and (x.subject_id is not null or e.encounter_type='VETERINARY')
    and x.subject_id is distinct from u.subject_id)
   or exists(select 1 from run_event_groups g join benefit_event_encounters m using(event_group_id)
    where g.run_id=new.run_id and not exists(select 1 from run_fact_changes a join h_medical_encounters e using(change_id)
     where a.run_id=g.run_id and e.encounter_id=m.encounter_id))
  then raise exception 'Encounter version does not identify reviewed subject'; end if;
 end if;
 return new;
end;
$$;
create trigger object15 before insert on h_medical_encounters for each row execute function object_check15();
create trigger object15 before insert on run_archives for each row execute function object_check15();
-- END OBJECT15
--@end
--@if loss
-- BEGIN LOSS18
create trigger mortgage_freeze15 before insert on mortgage_findings for each row execute function freeze_priority_settlements();
create function mortgage_check15() returns trigger language plpgsql set search_path from current as $$
declare a record;
begin
 if tg_table_name='mortgage_rules' then
  if exists(select 1 from claim_calculations where rule_version_id=new.rule_version_id)
  then raise exception 'Rule already used'; end if;
  return new;
 end if;
 select r.rule_version_id,u.subject_id,d.cash_entitlement,d.decided_at,m.cure_days,m.zone_name into a
 from v_allocation_versions d join claim_calculations r using(run_id) join claim_review_units u using(review_unit_id)
 join mortgage_rules m using(rule_version_id) where d.allocation_decision_id=new.allocation_decision_id;
 if not found then
  if exists(select 1 from mortgage_findings where allocation_decision_id=new.allocation_decision_id)
  then raise exception 'No mortgage rule for finding'; end if;
  return new;
 end if;
 if exists(select 1 from allocation_decisions curr join v_allocation_versions prev
  on prev.allocation_decision_id=curr.prior_allocation_decision_id
  join claim_calculations source on source.run_id=prev.run_id
  join claim_calculations older on older.review_unit_id=source.review_unit_id
  join v_allocation_versions former on former.run_id=older.run_id
  join awarded_benefits w on w.allocation_decision_id=former.allocation_decision_id
  join benefit_installments s using(benefit_id) join benefit_allocations b using(installment_id)
  join v_allocation_balance v using(allocation_id)
  where curr.allocation_decision_id=new.allocation_decision_id and former.allocation_decision_id<>curr.allocation_decision_id
  and v.in_transit>0)
 then raise exception 'Reconcile pending instructions before changing mortgage priority'; end if;
 if a.cash_entitlement is null or exists(
   select 1 from security_interests i where i.subject_id=a.subject_id and not exists(
    select 1 from mortgage_findings f where f.interest_id=i.interest_id and f.allocation_decision_id=new.allocation_decision_id))
 or exists(select 1 from priority_settlements p where p.allocation_decision_id=new.allocation_decision_id
    group by p.priority_no having count(*)>1)
 or exists(select 1 from mortgage_findings f join priority_settlements p using(allocation_decision_id,interest_id)
   join evidence_records e on e.evidence_id in (f.evidence_id,f.notice_id,f.payment_id,p.evidence_id)
   where f.allocation_decision_id=new.allocation_decision_id and
    (e.received_at>a.decided_at or f.paid_on>(a.decided_at at time zone a.zone_name)::date
     or f.notified_on>(a.decided_at at time zone a.zone_name)::date))
 or exists(with eligible as (
  select p.priority_no,p.allocated,case when f.premium_current or f.paid_on<=f.notified_on+a.cure_days
   then p.outstanding else 0 end due
  from priority_settlements p join mortgage_findings f using(allocation_decision_id,interest_id)
  where p.allocation_decision_id=new.allocation_decision_id)
  select 1 from eligible x where x.allocated<>least(x.due,greatest(0,a.cash_entitlement-
   coalesce((select sum(y.due) from eligible y where y.priority_no<x.priority_no),0))))
 then raise exception 'Missing mortgage qualification, evidence or priority waterfall'; end if;
 return new;
end;
$$;
create trigger mortgage15 before insert on mortgage_rules for each row execute function mortgage_check15();
create trigger mortgage15 before insert on allocation_seals for each row execute function mortgage_check15();
create view liability.v_mortgage_receipts15 with (security_invoker=true) as
 select distinct f.allocation_decision_id,f.interest_id,l.payment_ref,p.paid_on,m.proof_days,m.zone_name
 from mortgage_findings f join priority_settlements t using(allocation_decision_id,interest_id)
 join security_interests i using(interest_id) join v_allocation_versions d using(allocation_decision_id)
 join claim_calculations r using(run_id) join mortgage_rules m using(rule_version_id)
 join awarded_benefits w using(allocation_decision_id) join benefit_installments s using(benefit_id)
 join benefit_allocations b using(installment_id) join payout_lines l using(allocation_id)
 join payouts p using(payment_ref) where b.beneficiary_id=i.creditor_id and t.allocated>0
 and exists(select 1 from v_payment_parts v where v.payment_ref=p.payment_ref and v.allocation_id=b.allocation_id
 and v.reversed_on is null and v.principal_paid>0);
create function mortgage_proof15() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from v_mortgage_receipts15 v join evidence_records e on e.evidence_id=new.evidence_id
 where v.payment_ref=new.payment_ref and v.interest_id=new.interest_id and v.allocation_decision_id=new.allocation_decision_id
 and (e.received_at at time zone v.zone_name)::date>=v.paid_on)
 then raise exception 'Unrelated mortgage receipt'; end if;
 return new;
end;
$$;
create trigger proof15 before insert on mortgage_proofs for each row execute function mortgage_proof15();
-- END LOSS18
--@end

--@if loss
-- BEGIN LOSS18
create view liability.v_mortgage_proof_status15 with (security_invoker=true) as
 select v.*,p.evidence_id,e.received_at
 from v_mortgage_receipts15 v left join mortgage_proofs p using(allocation_decision_id,interest_id,payment_ref)
 left join evidence_records e on e.evidence_id=p.evidence_id;
-- END LOSS18
--@end
-- BR-70 指定以給付及承保對象為範圍。先送子列，最後寫入完整版本。
create table policy.beneficiary_designation_scopes (
 scope_id uuid not null default uuidv7(),
 coverage_id uuid not null,
 benefit_ref text not null,
 subject_id uuid not null,
 primary key (scope_id),
 unique (coverage_id,benefit_ref,subject_id),
 foreign key (coverage_id,benefit_ref,subject_id) references benefit_subjects (coverage_id,benefit_ref,subject_id)
);

create table policy.beneficiary_designations (
 designation_id uuid not null default uuidv7(),
 scope_id uuid not null references beneficiary_designation_scopes (scope_id),
 effective_on date not null check (isfinite(effective_on)),
 recorded_at timestamptz not null default clock_timestamp(),
 withdrawn boolean not null,
 primary key (designation_id),
 unique (scope_id,effective_on,recorded_at)
);

create table policy.beneficiary_designation_members (
 designation_id uuid not null references beneficiary_designations (designation_id) deferrable initially deferred,
 priority_no integer not null check (priority_no>0),
 beneficiary_id uuid not null references parties (party_id),
 allocation_method text not null,
 share_numerator integer,
 share_denominator integer,
 fixed_amount numeric(22,4),
 primary key (designation_id,priority_no,beneficiary_id),
 check (allocation_method in ('PROPORTIONAL','EQUAL','FIXED','PRIORITY','RESIDUAL')),
 check ((allocation_method='PROPORTIONAL')=(share_numerator is not null)
    and (share_numerator is null)=(share_denominator is null)
    and (share_numerator is null or share_numerator between 1 and share_denominator)),
 check ((allocation_method in ('FIXED','PRIORITY'))=(fixed_amount is not null)
    and (fixed_amount is null or (fixed_amount>0 and fixed_amount<'NaN'::numeric)))
);

create table policy.beneficiary_designation_evidence (
 designation_id uuid not null references beneficiary_designations (designation_id) deferrable initially deferred,
 evidence_id uuid not null references evidence_records (evidence_id),
 primary key (designation_id,evidence_id)
);

-- BR-71 每筆正額分配保留採用版本及最小幣別單位，比例屬於權利人認定。
create table entitlement.allocation_terms (
 allocation_decision_id uuid not null references allocation_decisions (allocation_decision_id),
 designation_id uuid references beneficiary_designations (designation_id),
 priority_no integer not null check (priority_no>0),
 rounding_scale integer not null check (rounding_scale between 0 and 4),
 override_reason_code text,
 primary key (allocation_decision_id),
 check (override_reason_code in ('LEGAL_ORDER','DESIGNATION_REVOKED','WAIVER','INELIGIBLE','CORRECTION'))
);

create table entitlement.beneficiary_shares (
 allocation_decision_id uuid not null references allocation_terms (allocation_decision_id),
 beneficiary_id uuid not null,
 allocation_method text not null,
 share_numerator integer,
 share_denominator integer,
 primary key (allocation_decision_id,beneficiary_id),
 foreign key (allocation_decision_id,beneficiary_id) references beneficiary_findings (allocation_decision_id,beneficiary_id),
 check (allocation_method in ('PROPORTIONAL','EQUAL','FIXED','PRIORITY','RESIDUAL')),
 check ((allocation_method='PROPORTIONAL')=(share_numerator is not null)
    and (share_numerator is null)=(share_denominator is null)
    and (share_numerator is null or share_numerator between 1 and share_denominator))
);

create index ix_designated_party on beneficiary_designation_members (beneficiary_id);
create index ix_designation_proof on beneficiary_designation_evidence (evidence_id);
create index ix_adopted_designation on allocation_terms (designation_id);

-- 分配服務負責通分，保留原始指定文件。
create aggregate entitlement.group_gcd84(integer) (sfunc=pg_catalog.gcd,stype=integer,initcond='0');

create function entitlement.check_split70(k uuid, contract boolean) returns void
language plpgsql set search_path from current as $$
declare g record;
begin
 for g in
  select priority_no,count(*) cnt,count(*) filter(where allocation_method='PROPORTIONAL') ratios,
   count(*) filter(where allocation_method='EQUAL') equals_n,
   count(*) filter(where allocation_method='RESIDUAL') residuals
  from (
   select priority_no,allocation_method from beneficiary_designation_members where contract and designation_id=k
   union all
   select priority_no,allocation_method from beneficiary_shares join allocation_terms using(allocation_decision_id) where not contract and allocation_decision_id=k
  ) x group by priority_no
 loop
  if g.ratios not in (0,g.cnt) or g.equals_n not in (0,g.cnt) or g.residuals>1 then
   raise exception 'Incompatible share methods in tier %',g.priority_no;
  end if;
  -- 本順位分子總和等於共同分母，故全組分子最大公因數必須為一。
  if g.ratios>0 and exists(select 1 from (
   select share_numerator,share_denominator from beneficiary_designation_members
    where contract and designation_id=k and priority_no=g.priority_no
   union all select share_numerator,share_denominator from beneficiary_shares join allocation_terms using(allocation_decision_id)
    where not contract and allocation_decision_id=k and priority_no=g.priority_no
   ) m having min(share_denominator)<>max(share_denominator) or sum(share_numerator)<>max(share_denominator)
      or entitlement.group_gcd84(share_numerator)<>1)
  then raise exception 'Shares must use a common denominator and total one'; end if;
 end loop;
end;
$$;

create function policy.designation70() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name<>'beneficiary_designations' then
  if exists(select 1 from beneficiary_designations where designation_id=new.designation_id)
   then raise exception 'Designation already frozen'; end if;
  return new;
 end if;
 new.recorded_at:=claim.record_time79(new.recorded_at);
 if new.withdrawn=exists(select 1 from beneficiary_designation_members where designation_id=new.designation_id)
  or not exists(select 1 from beneficiary_designation_evidence where designation_id=new.designation_id)
  or exists(select 1 from beneficiary_designation_evidence p join evidence_records e using(evidence_id)
    where p.designation_id=new.designation_id and e.received_at>new.recorded_at)
 then raise exception 'Missing or invalid designation members or proof'; end if;
 perform entitlement.check_split70(new.designation_id,true);
 return new;
end;
$$;
create trigger freeze70 before insert on beneficiary_designations for each row execute function policy.designation70();
create trigger freeze70 before insert on beneficiary_designation_members for each row execute function policy.designation70();
create trigger freeze70 before insert on beneficiary_designation_evidence for each row execute function policy.designation70();

-- 封存的審理單元提供原始標的及給付，避免更正現況後改寫舊請款。
create view entitlement.v_distribution_basis with (security_invoker=true) as
 select a.allocation_decision_id,r.basis_on,h.claim_id,h.review_unit_id,h.coverage_id,h.benefit_ref,h.subject_id,b.benefit_scheme,b.benefit_version,b.benefit_code
 from allocation_decisions a join claim_decisions c on c.decision_id=a.claim_decision_id
 join claim_calculations r on r.run_id=c.run_id
 join run_fact_changes f on f.run_id=r.run_id and f.used_on=r.basis_on
 join h_claim_review_units h on h.change_id=f.change_id and h.review_unit_id=r.review_unit_id
 join coverage_benefits b on b.coverage_id=h.coverage_id and b.benefit_ref=h.benefit_ref;

create function entitlement.shares71() returns trigger language plpgsql set search_path from current as $$
declare k uuid:=new.allocation_decision_id; a record; t record; b record;
 chosen uuid; members numeric; mult numeric; units numeric;
begin
 if tg_table_name<>'allocation_seals' then
  if exists(select 1 from allocation_seals where allocation_decision_id=k) then raise exception 'Shares frozen'; end if;
  return new;
 end if;
 select * into strict a from v_allocation_versions where allocation_decision_id=k;
 if coalesce(a.cash_entitlement,0)=0 then
  if exists(select 1 from allocation_terms where allocation_decision_id=k) then raise exception 'No cash to split'; end if;
  return new;
 end if;
 select * into t from allocation_terms where allocation_decision_id=k;
 if not found then raise exception 'ENT71: positive award requires allocation_terms before sealing'; end if;
 if (t.override_reason_code is not null)<>exists(select 1 from allocation_override_evidence where allocation_decision_id=k)
 then raise exception 'ENT71: attach evidence specifically supporting the override'; end if;
 if a.prior_allocation_decision_id is not null and a.reason_code<>'REASSESSMENT' and
   ((a.reason_code='RECOVERY')<>exists(select 1 from decision_recoveries where allocation_decision_id=k))
 then raise exception 'ENT71: paid recovery requires matching reason and source'; end if;
 if a.reason_code='CORRECTION' and not exists(
  with details as (
   select allocation_decision_id,'RIGHT' kind,to_jsonb(f)-'allocation_decision_id' payload from beneficiary_findings f
   union all select allocation_decision_id,'SHARE',to_jsonb(s)-'allocation_decision_id' from beneficiary_shares s
   union all select allocation_decision_id,'PERIOD',to_jsonb(p)-'allocation_decision_id' from period_rights p
   union all select allocation_decision_id,'TERMS',to_jsonb(z)-'allocation_decision_id'-'override_reason_code' from allocation_terms z
  ), x as (select kind,payload from details where allocation_decision_id=k),
  y as (select kind,payload from details where allocation_decision_id=a.prior_allocation_decision_id)
  (select * from x except select * from y) union all (select * from y except select * from x)
 ) then raise exception 'ENT71: correction must change distribution facts'; end if;

 select * into b from entitlement.v_distribution_basis where allocation_decision_id=k;
 if not found or (select count(*) from entitlement.v_distribution_basis where allocation_decision_id=k)<>1
 then raise exception 'ENT71: expected one archived benefit and subject'; end if;
 select v.designation_id into chosen from beneficiary_designation_scopes s join beneficiary_designations v using(scope_id)
  where s.coverage_id=b.coverage_id and s.benefit_ref=b.benefit_ref and s.subject_id=b.subject_id
    and v.effective_on<=b.basis_on and v.recorded_at<=a.decided_at
  order by v.effective_on desc,v.recorded_at desc limit 1;
 if chosen is distinct from t.designation_id then raise exception 'Wrong designation version or scope'; end if;
 if exists(select 1 from beneficiary_findings f left join beneficiary_shares s using(allocation_decision_id,beneficiary_id)
   where f.allocation_decision_id=k and ((f.right_amount is not null)<>(s.beneficiary_id is not null)
    or (f.basis_code='DESIGNATED' and f.right_amount is not null and not exists(
      select 1 from beneficiary_designation_members m where m.designation_id=chosen and m.beneficiary_id=f.beneficiary_id))))
 then raise exception 'Share must match a positive right and valid basis'; end if;
 select count(*) into members from beneficiary_shares where allocation_decision_id=k;
 if members=0 then raise exception 'Select one eligible beneficiary tier'; end if;
 perform entitlement.check_split70(k,false);
 if chosen is not null and t.override_reason_code is null and exists(select 1 from beneficiary_designations where designation_id=chosen and not withdrawn)
 and exists(
  with original as (select * from beneficiary_designation_members where designation_id=chosen
   and priority_no=(select min(priority_no) from beneficiary_designation_members where designation_id=chosen)),
  adopted as (select s.*,t.priority_no as priority_no,f.right_amount from beneficiary_shares s join beneficiary_findings f using(allocation_decision_id,beneficiary_id)
   where s.allocation_decision_id=k)
  select 1 from original o full join adopted x using(beneficiary_id,priority_no,allocation_method)
  where o.beneficiary_id is null or x.beneficiary_id is null
   or o.share_numerator is distinct from x.share_numerator or o.share_denominator is distinct from x.share_denominator
   or (o.fixed_amount is not null and o.fixed_amount<>x.right_amount)
 ) then raise exception 'Changed tier, member, method or amount needs documented override'; end if;
 mult:=power(10::numeric,t.rounding_scale); units:=a.cash_entitlement*mult;
 if units<>trunc(units) or exists(select 1 from beneficiary_findings f where f.allocation_decision_id=k
   and f.right_amount*mult<>trunc(f.right_amount*mult)) then raise exception 'Invalid currency scale'; end if;
 -- 最大餘數法。同餘數以 UUID 排序。用交叉相乘比較餘數，避免除法捨入。
 if exists(
  with parts as (
   select s.beneficiary_id,f.right_amount*mult actual,units*coalesce(s.share_numerator,1) top_n,
    coalesce(s.share_denominator,members) bottom_n
   from beneficiary_shares s join beneficiary_findings f using(allocation_decision_id,beneficiary_id)
   where s.allocation_decision_id=k and s.allocation_method in ('EQUAL','PROPORTIONAL')
  ), amounts as (select *,div(top_n,bottom_n) base,mod(top_n,bottom_n) rem_n from parts)
  select 1 from amounts x where x.actual<>x.base+case when
   (select count(*) from amounts y where y.rem_n*x.bottom_n>x.rem_n*y.bottom_n
    or (y.rem_n*x.bottom_n=x.rem_n*y.bottom_n and y.beneficiary_id<x.beneficiary_id))
    <units-(select sum(base) from amounts) then 1 else 0 end
 ) then raise exception 'Beneficiary amount does not follow approved ratio'; end if;
 return new;
end;
$$;
create trigger freeze71 before insert on allocation_terms for each row execute function entitlement.shares71();
create trigger freeze71 before insert on beneficiary_shares for each row execute function entitlement.shares71();
create trigger split71 before insert on allocation_seals for each row execute function entitlement.shares71();

-- BR-72 理賠本地請款。沿用指示鍵及保留機制，不對財務庫建立外鍵。
create table payment.payment_requests (
 instruction_id uuid not null references payment_instructions (instruction_id),
 payee_ref text not null check (btrim(payee_ref)<>''),
 submitted_at timestamptz not null default clock_timestamp() check (isfinite(submitted_at)),
 primary key (instruction_id)
);

create table payment.payment_request_sources (
 request_line_id uuid not null check(uuid_extract_version(request_line_id) is not distinct from 4),
 instruction_id uuid not null,
 allocation_id uuid not null,
 component_code text not null check (component_code in ('PRINCIPAL','INTEREST')),
 primary key (request_line_id),
 unique (instruction_id,allocation_id,component_code),
 foreign key (instruction_id,allocation_id) references instruction_lines (instruction_id,allocation_id),
 foreign key (instruction_id) references payment_requests (instruction_id) deferrable initially deferred,
 line_amount numeric not null check (line_amount>0 and line_amount<1e18 and line_amount=trunc(line_amount,4))
);

create table payment.payment_result_events (
 result_ref text not null check (btrim(result_ref)<>''),
 instruction_id uuid not null references payment_requests (instruction_id),
 event_no integer not null check (event_no>1),
 primary key (result_ref),
 unique (instruction_id,event_no),
 foreign key (instruction_id,event_no) references payment_events (instruction_id,event_no)
);

create index ix_request_payee on payment_requests (payee_ref,submitted_at);

-- BR-84 逐行輸出服務已核定的付款幣金額。
create view payment.payment_request_lines with (security_invoker=true) as
 select s.instruction_id as request_id,s.request_line_id,b.benefit_scheme,b.benefit_version,b.benefit_code,s.component_code,s.line_amount as amount
 from payment_request_sources s join benefit_allocations x on x.allocation_id=s.allocation_id
 join benefit_installments i on i.installment_id=x.installment_id
 join awarded_benefits w on w.benefit_id=i.benefit_id
 join entitlement.v_distribution_basis b on b.allocation_decision_id=w.allocation_decision_id;

-- 僅整合服務讀這個投影。財務收到白名單欄位，不需要理賠資料庫帳號。
create view payment.v_request_export with (security_invoker=true) as
 select r.instruction_id request_id,q.idempotency_key,r.payee_ref,r.submitted_at,q.currency_code,q.requested_amount,
  l.request_line_id,l.benefit_scheme,l.benefit_version,l.benefit_code,l.component_code,l.amount
 from payment_requests r join payment_instructions q using(instruction_id)
 join payment_request_lines l on l.request_id=r.instruction_id;

-- Export a single committed request. The bridge needs no base-table grants.
create function payment.export84(k uuid) returns setof payment.v_request_export
language sql stable security definer set search_path=pg_catalog as $$
 select * from payment.v_request_export where request_id=k order by request_line_id
$$;
revoke all on function payment.export84(uuid) from public;

create view payment.payment_request_events with (security_invoker=true) as
 select e.instruction_id request_id,e.event_no,e.state_code,e.occurred_at,e.reason_code,x.result_ref
 from payment_events e left join payment_result_events x using(instruction_id,event_no);

-- BR-81 每版只處理當時未付的本金及利息。舊版與原付款維持綁定。
create function entitlement.assign81() returns trigger language plpgsql set search_path from current as $$
declare prior_row record; a record; target uuid;
begin
 if tg_table_name='recipient_evidence' then
  select assignment_id into target from benefit_recipients where benefit_recipient_id=new.benefit_recipient_id;
  if not found then raise exception 'ENT81: add recipient before evidence'; end if;
 elsif tg_table_name='benefit_recipients' then
  target:=new.assignment_id;
 end if;
 if tg_table_name<>'benefit_recipient_assignments' then
  if exists(select 1 from benefit_recipient_assignments where assignment_id=target)
   then raise exception 'ENT81: recipient assignment already sealed'; end if;
  return new;
 end if;
 new.determined_at:=claim.record_time79(new.determined_at);
 select x.beneficiary_id,s.sealed_at,b.principal_open,b.interest_open,b.in_transit into a
 from benefit_allocations x join benefit_installments i using(installment_id)
 join awarded_benefits w using(benefit_id) join allocation_seals s using(allocation_decision_id)
 join v_allocation_balance b using(allocation_id) where x.allocation_id=new.allocation_id;
 if not found or a.sealed_at>new.determined_at or new.determined_at>clock_timestamp() or (a.in_transit<>0 and not new.suspended)
 then raise exception 'ENT81: seal allocation and resolve pending instructions before assignment'; end if;
 select assignment_id,determined_at into prior_row from benefit_recipient_assignments
  where allocation_id=new.allocation_id order by determined_at desc limit 1;
 if prior_row.assignment_id is distinct from new.prior_assignment_id or prior_row.determined_at>=new.determined_at
  or exists(select 1 from instruction_lines l join payment_events e using(instruction_id)
   where l.allocation_id=new.allocation_id and e.occurred_at>new.determined_at)
 then raise exception 'ENT81: stale, unrelated or backdated assignment'; end if;
 if new.suspended then
  if exists(select 1 from benefit_recipients where assignment_id=new.assignment_id)
  then raise exception 'ENT83: suspended assignment cannot designate recipients'; end if;
  return new;
 end if;
 if not exists(select 1 from benefit_recipients r where r.assignment_id=new.assignment_id
   group by r.assignment_id having sum(r.principal_amount)=a.principal_open and sum(r.interest_amount)=a.interest_open)
 then raise exception 'ENT81: recipient amounts must cover outstanding principal and interest separately'; end if;
 if exists(select 1 from benefit_recipients r where r.assignment_id=new.assignment_id and
   ((r.recipient_role='SELF')<>(r.party_id=a.beneficiary_id) or r.valid_until<=new.determined_at
    or (r.recipient_role<>'SELF' and not exists(select 1 from recipient_evidence z where z.benefit_recipient_id=r.benefit_recipient_id))
    or exists(select 1 from recipient_evidence z join evidence_records e using(evidence_id)
      where z.benefit_recipient_id=r.benefit_recipient_id and e.received_at>new.determined_at)))
 then raise exception 'ENT81: invalid recipient identity, authority period or proof'; end if;
 return new;
end;
$$;
create trigger assign81 before insert on benefit_recipient_assignments for each row execute function entitlement.assign81();
create trigger assign81 before insert on benefit_recipients for each row execute function entitlement.assign81();
create trigger assign81 before insert on recipient_evidence for each row execute function entitlement.assign81();

-- 一個分配可能多次請款。先按受領明細算淨實付與預占，再按整個受領版本對帳。
create view entitlement.v_recipient_balances with (security_invoker=true) as
with paid as (
 select l.benefit_recipient_id,sum(p.principal_paid) principal_paid,sum(p.interest_paid) interest_paid
 from v_payment_parts p join payouts y using(payment_ref)
 join instruction_lines l on l.instruction_id=y.instruction_id and l.allocation_id=p.allocation_id
 where p.reversed_on is null group by l.benefit_recipient_id
), pending as (
 select l.benefit_recipient_id,sum(l.reserved_amount-l.interest_amount) principal_pending,sum(l.interest_amount) interest_pending
 from instruction_lines l
 where not exists(select 1 from payouts y where y.instruction_id=l.instruction_id)
 and not exists(select 1 from payment_events e where e.instruction_id=l.instruction_id and e.state_code in ('FAILED','CANCELLED'))
 group by l.benefit_recipient_id
), remaining as (
 select r.*,a.allocation_id,a.determined_at,a.determined_by,
  coalesce(p.principal_paid,0) principal_paid,coalesce(p.interest_paid,0) interest_paid,
  coalesce(h.principal_pending,0) principal_pending,coalesce(h.interest_pending,0) interest_pending,
  r.principal_amount-coalesce(p.principal_paid,0)-coalesce(h.principal_pending,0) principal_left,
  r.interest_amount-coalesce(p.interest_paid,0)-coalesce(h.interest_pending,0) interest_left
 from benefit_recipients r join benefit_recipient_assignments a using(assignment_id)
 left join paid p using(benefit_recipient_id) left join pending h using(benefit_recipient_id)
)
select x.*,not exists(select 1 from benefit_recipient_assignments n where n.prior_assignment_id=x.assignment_id) as is_current,
 (sum(x.principal_left) over(partition by x.assignment_id)=b.principal_available
  and sum(x.interest_left) over(partition by x.assignment_id)=b.interest_available) as reconciled
from remaining x join v_allocation_balance b using(allocation_id);

-- 每個受領明細一列。以核賠當時的審理單元回查，查歷史請款時不必重算餘額。
create view entitlement.v_recipient_items with (security_invoker=true) as
 select c.policy_id,p.policy_no,db.claim_id,db.review_unit_id,db.coverage_id,k.coverage_no,k.component_kind,
  db.benefit_ref,db.benefit_scheme,db.benefit_version,db.benefit_code,t.benefit_name,d.claim_decision_id,w.allocation_decision_id,i.installment_id,
  i.installment_no,i.due_on,a.beneficiary_id,r.party_id as payee_id,r.recipient_role,r.assignment_id,
  r.benefit_recipient_id,a.allocation_id,c.currency_code
 from benefit_recipients r join benefit_recipient_assignments s on s.assignment_id=r.assignment_id
 join benefit_allocations a on a.allocation_id=s.allocation_id
 join benefit_installments i on i.installment_id=a.installment_id
 join awarded_benefits w on w.benefit_id=i.benefit_id
 join allocation_decisions d on d.allocation_decision_id=w.allocation_decision_id
 join entitlement.v_distribution_basis db on db.allocation_decision_id=d.allocation_decision_id
 join policy_claims c on c.claim_id=db.claim_id join policies p on p.policy_id=c.policy_id
 join policy_coverages k on k.coverage_id=db.coverage_id
 join benefit_types t on (t.benefit_scheme,t.benefit_version,t.benefit_code)=(db.benefit_scheme,db.benefit_version,db.benefit_code);

create view entitlement.v_recipient_benefits with (security_invoker=true) as
 select x.*,b.determined_at,b.determined_by,b.valid_until,b.is_current,b.reconciled,
 b.principal_amount,b.interest_amount,b.principal_paid,b.interest_paid,b.principal_pending,b.interest_pending,
 case when b.is_current and b.reconciled and (b.valid_until is null or b.valid_until>statement_timestamp())
  then b.principal_left else 0 end as principal_available,
 case when b.is_current and b.reconciled and (b.valid_until is null or b.valid_until>statement_timestamp())
  then b.interest_left else 0 end as interest_available
 from entitlement.v_recipient_items x join entitlement.v_recipient_balances b using(benefit_recipient_id);


create function payment.bind_recipient81() returns trigger language plpgsql set search_path from current as $$
begin
 if not exists(select 1 from entitlement.v_recipient_balances b
   join payment_instructions q on q.payee_id=b.party_id
   where q.instruction_id=new.instruction_id and b.benefit_recipient_id=new.benefit_recipient_id and b.allocation_id=new.allocation_id
   and b.is_current and b.reconciled
   and (b.valid_until is null or b.valid_until>clock_timestamp() or current_user='claims_history_import')
   and new.reserved_amount-new.interest_amount<=b.principal_left and new.interest_amount<=b.interest_left)
 then raise exception 'PAY81: stale recipient, wrong allocation/payee or recipient balance exceeded'; end if;
 return new;
end;
$$;
create trigger bind81 before insert on instruction_lines for each row execute function payment.bind_recipient81();


create view payment.v_payee_benefits with (security_invoker=true) as
 select p.payee_id,p.role_scheme,p.role_code,p.primary_name,x.beneficiary_id,s.allocation_id,l.benefit_recipient_id,
  x.payee_id as recipient_party_id,x.recipient_role,x.policy_id,x.policy_no,x.claim_id,x.review_unit_id,
  x.coverage_id,x.coverage_no,x.component_kind,x.benefit_ref,x.benefit_name,x.claim_decision_id,
  x.allocation_decision_id,x.installment_no,v.*,
  e.state_code,e.occurred_at
 from payment.v_named_payees21 p join payment_request_sources s using(instruction_id)
 join instruction_lines l on l.instruction_id=s.instruction_id and l.allocation_id=s.allocation_id
 join entitlement.v_recipient_items x on x.benefit_recipient_id=l.benefit_recipient_id
 join payment.v_request_export v on v.request_line_id=s.request_line_id
 join lateral (select h.state_code,h.occurred_at from payment_events h
    where h.instruction_id=s.instruction_id order by h.event_no desc limit 1) e on true;

create function payment.submit72() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='payment_request_sources' then
  if exists(select 1 from payment_requests where instruction_id=new.instruction_id)
   then raise exception 'Request already submitted'; end if;
  return new;
 end if;
 new.submitted_at:=claim.record_time79(new.submitted_at);
 if exists(select 1 from instruction_lines l join entitlement.v_recipient_balances b using(benefit_recipient_id)
   where l.instruction_id=new.instruction_id and (not b.is_current or not b.reconciled or b.principal_left<0 or b.interest_left<0
    or new.submitted_at<b.determined_at or b.valid_until<=new.submitted_at))
 then raise exception 'PAY81: recheck authority, recipient version and amounts before submission'; end if;
 if exists(select 1 from instruction_lines l
  left join payment_request_sources p on p.instruction_id=l.instruction_id and p.allocation_id=l.allocation_id and p.component_code='PRINCIPAL'
  left join payment_request_sources i on i.instruction_id=l.instruction_id and i.allocation_id=l.allocation_id and i.component_code='INTEREST'
  left join opt_api.fx_confirmations f on f.instruction_id=l.instruction_id
  where l.instruction_id=new.instruction_id and (
   (l.reserved_amount>l.interest_amount)<>(p.request_line_id is not null)
   or (l.interest_amount>0)<>(i.request_line_id is not null)
   or (f.instruction_id is null and (coalesce(i.line_amount,0)<>l.interest_amount
     or coalesce(p.line_amount,0)+coalesce(i.line_amount,0)<>l.reserved_amount))))
 then raise exception 'BR84: missing, unexpected or mismatched service lines'; end if;
 if not exists(select 1 from payment_request_lines p join payment_instructions q on q.instruction_id=p.request_id
    where p.request_id=new.instruction_id group by q.requested_amount
    having sum(p.amount)=q.requested_amount and min(p.amount)>0
     and count(*)=count(distinct p.request_line_id)
     and count(*)=(select count(*) from payment_request_sources where instruction_id=new.instruction_id))
 then raise exception 'Missing benefit basis or request total mismatch'; end if;
 return new;
end;
$$;
create trigger request72 before insert on payment_requests for each row execute function payment.submit72();
create trigger freeze72 before insert on payment_request_sources for each row execute function payment.submit72();

create function payment.publish72() returns trigger language plpgsql set search_path from current as $$
begin
 insert into payment_events(instruction_id,event_no,state_code,occurred_at,actor_ref)
 values(new.instruction_id,1,'SUBMITTED',new.submitted_at,current_user);
 return new;
end;
$$;
create trigger publish72 after insert on payment_requests for each row execute function payment.publish72();

-- 允許正向回報與多次退匯，失敗、取消或整筆沖銷後須另開請款。
create function payment.sequence72() returns trigger language plpgsql set search_path from current as $$
declare prev text;
begin
 if new.event_no=1 then
  if new.state_code<>'SUBMITTED' or not exists(select 1 from payment_requests
    where instruction_id=new.instruction_id and submitted_at=new.occurred_at)
   then raise exception 'First event must be the request'; end if;
 else
  select state_code into strict prev from payment_events where instruction_id=new.instruction_id and event_no=new.event_no-1;
  if not ((prev='SUBMITTED' and new.state_code in ('ACCEPTED','FAILED','CANCELLED'))
   or (prev='ACCEPTED' and new.state_code in ('PAID','FAILED','CANCELLED'))
   or (prev='PAID' and new.state_code in ('REVERSED','RETURNED'))
   or (prev='RETURNED' and new.state_code='RETURNED'))
  then raise exception 'Invalid request status transition'; end if;
 end if;
 return new;
end;
$$;
create trigger sequence72 before insert on payment_events for each row execute function payment.sequence72();

-- BR-73 每筆回報與理賠本地的實付、沖銷、退匯收據必須雙向一致。
create function payment.match73() returns trigger language plpgsql set search_path from current as $$
declare k uuid;
begin
 if tg_table_name in ('payout_reversals','payment_returns') then
  select instruction_id into strict k from payouts where payment_ref=new.payment_ref;
 else
  k:=new.instruction_id;
 end if;
 if not exists(select 1 from payment_requests where instruction_id=k)
  or exists(select 1 from payment.payment_request_events where request_id=k and event_no>1 and result_ref is null)
  or exists(
   with expected as (
    select state_code,result_ref from payment.payment_request_events
     where request_id=k and state_code in ('PAID','REVERSED','RETURNED')
   ), actual as (
    select 'PAID' state_code,payment_ref result_ref from payouts where instruction_id=k
    union all select 'REVERSED',r.reversal_ref from payout_reversals r join payouts p using(payment_ref) where p.instruction_id=k
    union all select 'RETURNED',r.return_ref from payment_returns r join payouts p using(payment_ref) where p.instruction_id=k
   )
   select 1 from expected e full join actual a using(state_code,result_ref)
    where e.result_ref is null or a.result_ref is null
  ) then raise exception 'Missing request, result reference or matching posting'; end if;
 return null;
end;
$$;
create constraint trigger match73 after insert on payment_instructions deferrable initially deferred for each row execute function payment.match73();
create constraint trigger match73 after insert on payment_events deferrable initially deferred for each row execute function payment.match73();
create constraint trigger match73 after insert on payouts deferrable initially deferred for each row execute function payment.match73();
create constraint trigger match73 after insert on payout_reversals deferrable initially deferred for each row execute function payment.match73();
create constraint trigger match73 after insert on payment_returns deferrable initially deferred for each row execute function payment.match73();


-- BR-75 商品條款給付約束。逐版明示，避免把保額當成所有給付的一律上限。
create table product.award_requirements (
 rule_version_id uuid not null references benefit_rules (rule_version_id),
 death_basis text not null check (death_basis in ('NONE','DEATH','ACCIDENTAL')),
 amount_mode text not null check (amount_mode in ('MULTIPLE','RULE','LIMIT')),
 amount_type text check (btrim(amount_type)<>''),
 maximum_factor numeric check (maximum_factor>0 and maximum_factor<1e10 and maximum_factor=trunc(maximum_factor,6)),
 basis_ref text not null check (btrim(basis_ref)<>''),
 cap_scale integer not null default 4 check (cap_scale between 0 and 4),
 primary key (rule_version_id),
 check ((amount_mode='MULTIPLE')=(amount_type is not null) and (amount_mode='MULTIPLE')=(maximum_factor is not null))
);

create table adjudication.run_award_bases (
 run_id uuid not null,
 coverage_term_id uuid not null,
 primary key (run_id),
 foreign key (run_id,coverage_term_id) references run_coverage_terms (run_id,coverage_term_id),
 award_cap numeric(22,4) not null check (award_cap>=0 and award_cap<'NaN'::numeric)
);

create function claim.award75() returns trigger language plpgsql set search_path from current as $$
declare r record; cap numeric; award numeric;
begin
 if tg_table_name='claim_decisions' then award:=new.cash_entitlement; end if;
 select a.*,b.benefit_scheme,b.benefit_version,b.benefit_code,u.coverage_id,u.benefit_ref,c.currency_code,b.clause_id
 into r from claim_calculations x join award_requirements a using(rule_version_id)
 join claim_review_units u using(review_unit_id) join policy_claims c using(claim_id)
 join coverage_benefits b on b.coverage_id=u.coverage_id and b.benefit_ref=u.benefit_ref
 where x.run_id=new.run_id;
 if not found then raise exception 'CLM75: missing calculation or award requirements'; end if;
 if r.benefit_scheme='CORE' and ((r.benefit_code='DEATH' and r.death_basis='NONE')
  or (r.benefit_code='ACC_DEATH' and r.death_basis<>'ACCIDENTAL'))
 then raise exception 'CLM75: death benefit classification required'; end if;
 if r.amount_mode='MULTIPLE' then
  select x.award_cap into cap from run_award_bases x
   join coverage_terms t using(coverage_term_id) join coverage_amounts m using(coverage_term_id)
   where x.run_id=new.run_id and t.coverage_id=r.coverage_id
   and (t.benefit_ref is null or t.benefit_ref=r.benefit_ref)
   and (t.clause_id is null or t.clause_id=r.clause_id)
   and m.currency_code=r.currency_code and m.amount_type=r.amount_type
   and claim.check_cap84(m.amount,r.maximum_factor,r.cap_scale,x.award_cap);
  if cap is null or award>cap or exists(select 1 from claim_calculations cc where cc.run_id=new.run_id and cc.suggested_amount>cap) then raise exception 'CLM75: missing contract amount or benefit exceeds supplied cap'; end if;
 elsif exists(select 1 from run_award_bases where run_id=new.run_id) then
  raise exception 'CLM75: unexpected amount basis';
 elsif r.amount_mode='LIMIT' and not exists(
  select 1 from run_limits l join limit_accounts a using(account_ref) join limit_programs p using(program_ref)
  join coverage_limits c using(program_ref) where l.run_id=new.run_id and p.mode_code='NET'
   and c.coverage_id=r.coverage_id and c.benefit_ref=r.benefit_ref and p.currency_code=r.currency_code)
 then raise exception 'CLM75: benefit requires a covered net limit'; end if;
 return new;
end;
$$;
create trigger award75 before insert on run_archives for each row execute function claim.award75();
create trigger award75 before insert on claim_decisions for each row execute function claim.award75();

-- BR-76 查證按鍵與核對時間追加，憑證先寫，查證表頭封存。
create function claim.death76() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='death_finding_evidence' then
  if exists(select 1 from death_findings where incident_party_id=new.incident_party_id and checked_at=new.checked_at)
   or not exists(select 1 from evidence_records where evidence_id=new.evidence_id and received_at<=new.checked_at)
  then raise exception 'CLM76: late death evidence or sealed finding'; end if;
 elsif not isfinite(new.checked_at) or not exists(select 1 from death_finding_evidence
     where incident_party_id=new.incident_party_id and checked_at=new.checked_at)
  or exists(select 1 from death_findings where incident_party_id=new.incident_party_id and checked_at>=new.checked_at)
 then raise exception 'CLM76: missing proof or out-of-order finding'; end if;
 return new;
end;
$$;
create trigger death76 before insert on death_finding_evidence for each row execute function claim.death76();
create trigger death76 before insert on death_findings for each row execute function claim.death76();

create function claim.adopt76() returns trigger language plpgsql set search_path from current as $$
declare d record; incident_key uuid;
begin
 select x.run_id,x.decided_at,x.decision_code,r.knowledge_at,r.review_unit_id,a.death_basis
 into strict d from claim_decisions x join claim_calculations r using(run_id)
 join award_requirements a using(rule_version_id) where x.decision_id=new.decision_id;
 if exists(select 1 from decision_deaths where decision_id=new.decision_id) then
  select i.incident_id into incident_key from decision_deaths y join death_findings f using(incident_party_id,checked_at)
   join incident_parties i on i.incident_party_id=f.incident_party_id
   join subject_parties sp on sp.party_id=i.party_id
   join claim_review_units u on u.review_unit_id=d.review_unit_id and u.subject_id=sp.subject_id
   where y.decision_id=new.decision_id and f.finding_code in ('CERTIFIED','DECLARED')
    and f.checked_at<=least(d.decided_at,d.knowledge_at)
    and not exists(select 1 from death_findings v where v.incident_party_id=f.incident_party_id
      and v.checked_at>f.checked_at and v.checked_at<=d.decided_at)
    and exists(select 1 from run_incidents j join incident_revisions v using(revision_id)
      where j.run_id=d.run_id and v.incident_id=i.incident_id)
    and not exists(select 1 from death_finding_evidence e where e.incident_party_id=f.incident_party_id and e.checked_at=f.checked_at
      and not exists(select 1 from run_evidence w where w.run_id=d.run_id and w.evidence_id=e.evidence_id));
  if incident_key is null then raise exception 'CLM76: invalid, stale or unrelated death evidence'; end if;
 end if;
 if d.decision_code in ('APPROVED','PARTIAL') and d.death_basis<>'NONE' then
  if incident_key is null then raise exception 'CLM76: missing adopted death finding'; end if;
  if d.death_basis='ACCIDENTAL' and not exists(
   select 1 from decision_causes c join incident_revisions v using(revision_id)
   join run_incidents j using(revision_id) where c.decision_id=new.decision_id and j.run_id=d.run_id
    and v.incident_id=incident_key and c.finding_code='PROXIMATE')
  then raise exception 'CLM76: missing adopted proximate cause for the same death'; end if;
 end if;
 return new;
end;
$$;
create trigger adopt76 before insert on decision_seals for each row execute function claim.adopt76();

-- BR-77 明定收件及開始審理時點。
create function claim.open77() returns trigger language plpgsql set search_path from current as $$
declare u uuid; stamp timestamptz;
begin
 if tg_table_name='claim_events' then
  if (new.event_no=1)<>(new.state_code='RECEIVED') then raise exception 'CLM77: first event must be RECEIVED'; end if;
  return new;
 elsif tg_table_name='review_unit_events' then
  if (new.event_no=1)<>(new.state_code='OPENED') then raise exception 'CLM77: first unit event must be OPENED'; end if;
  return new;
 elsif tg_table_name='claim_calculations' then
  if not exists(select 1 from award_requirements where rule_version_id=new.rule_version_id)
   then raise exception 'CLM75: configure award requirements before calculation'; end if;
  u:=new.review_unit_id; stamp:=new.calculated_at;
 elsif tg_table_name='claim_decisions' then
  select review_unit_id into u from claim_calculations where run_id=new.run_id;
  stamp:=new.decided_at;
 else
  select r.review_unit_id into u from claim_decisions d join claim_calculations r using(run_id)
    where d.decision_id=new.claim_decision_id;
  stamp:=new.decided_at;
 end if;
 if not exists(select 1 from claim_review_units x join claim_events c using(claim_id)
  join review_unit_events e using(review_unit_id) where x.review_unit_id=u
  and c.event_no=1 and c.state_code='RECEIVED' and e.event_no=1 and e.state_code='OPENED'
  and c.occurred_at<=e.occurred_at and e.occurred_at<=stamp)
 or exists(select 1 from claim_review_units x join claim_events c using(claim_id)
   where x.review_unit_id=u and c.occurred_at>stamp)
 or exists(select 1 from review_unit_events e where e.review_unit_id=u and e.occurred_at>stamp)
 then raise exception 'CLM77: receive claim and open unit before processing'; end if;
 return new;
end;
$$;
create trigger open77 before insert on claim_events for each row execute function claim.open77();
create trigger open77 before insert on review_unit_events for each row execute function claim.open77();
create trigger open77 before insert on claim_calculations for each row execute function claim.open77();
create trigger open77 before insert on claim_decisions for each row execute function claim.open77();
create trigger open77 before insert on allocation_decisions for each row execute function claim.open77();

-- BR-78 共用限額成員資格，按每個採計日固定當時可見的版本。
create table adjudication.limit_memberships (
 membership_id uuid not null default uuidv7(),
 scope_ref text not null references limit_scopes (scope_ref),
 party_id uuid not null references parties (party_id),
 effective_on date not null check (isfinite(effective_on)),
 recorded_at timestamptz not null default clock_timestamp(),
 eligible boolean not null,
 evidence_id uuid not null references evidence_records (evidence_id),
 primary key (membership_id),
 unique (scope_ref,party_id,effective_on,recorded_at)
);
create table adjudication.run_memberships (
 run_id uuid not null references claim_calculations (run_id),
 program_ref text not null references limit_programs (program_ref),
 basis_on date not null check (isfinite(basis_on)),
 membership_id uuid not null references limit_memberships (membership_id),
 primary key (run_id,program_ref,basis_on)
);

create function claim.member78() returns trigger language plpgsql set search_path from current as $$
begin
 if tg_table_name='limit_memberships' then
  new.recorded_at:=claim.record_time79(new.recorded_at);
  if not exists(select 1 from limit_scopes where scope_ref=new.scope_ref and scope_kind in ('FAMILY','GROUP'))
   or not exists(select 1 from evidence_records where evidence_id=new.evidence_id and received_at<=new.recorded_at)
  then raise exception 'CLM78: invalid group or membership evidence'; end if;
  return new;
 end if;
 if exists(
  with required as (
   select distinct b.program_ref,b.basis_on,s.scope_ref,sp.party_id as member_id,r.knowledge_at
   from claim_calculations r join claim_review_units u using(review_unit_id)
   left join subject_parties sp on sp.subject_id=u.subject_id
   join limit_bases b on b.run_id=r.run_id
   join limit_programs z on z.program_ref=b.program_ref
   join review_unit_scopes s on s.review_unit_id=r.review_unit_id and s.program_ref=b.program_ref
   where r.run_id=new.run_id and z.scope_kind in ('FAMILY','GROUP')
  ), chosen as (select * from run_memberships where run_id=new.run_id)
  select 1 from required x full join chosen y using(program_ref,basis_on)
  left join lateral (select m.* from limit_memberships m where m.scope_ref=x.scope_ref and m.party_id=x.member_id
   and m.effective_on<=x.basis_on and m.recorded_at<=x.knowledge_at
   order by m.effective_on desc,m.recorded_at desc limit 1) v on true
  where x.program_ref is null or y.membership_id is distinct from v.membership_id or v.eligible is not true
   or not exists(select 1 from run_evidence e where e.run_id=new.run_id and e.evidence_id=v.evidence_id)
 ) then raise exception 'CLM78: missing, stale or ineligible group membership'; end if;
 return new;
end;
$$;
create trigger member78 before insert on limit_memberships for each row execute function claim.member78();
create trigger member78 before insert on run_archives for each row execute function claim.member78();

-- @module extensions
create table adjudication.hold_assignments (
 hold_id uuid not null references limit_holds (hold_id),
 review_unit_id uuid not null references claim_review_units (review_unit_id),
 evidence_id uuid not null references evidence_records (evidence_id),
 assigned_at timestamptz not null default clock_timestamp(),
 primary key (hold_id)
);
create view opt_api.hold_assignments with (security_invoker=true) as select * from adjudication.hold_assignments offset 0;
create function claim.hold78() returns trigger language plpgsql set search_path from current as $$
begin
 new.assigned_at:=claim.record_time79(new.assigned_at);
 if not exists(select 1 from opt_api.limit_holds h join limit_accounts a using(account_ref)
  join review_unit_scopes s using(scope_ref,program_ref) join evidence_records e on e.evidence_id=new.evidence_id
  where h.hold_id=new.hold_id and s.review_unit_id=new.review_unit_id and e.received_at<=new.assigned_at)
 then raise exception 'CLM78: hold needs matching unit, scope and evidence'; end if;
 return new;
end;
$$;
create trigger assign78 before insert on hold_assignments for each row execute function claim.hold78();

-- BR-80 交易提交時驗證 PERSON 子型別，容許同交易先寫主體。
create function party.person80() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select 1 from parties p where p.party_id=new.party_id and
  ((p.party_kind='PERSON')<>exists(select 1 from persons s where s.party_id=p.party_id)))
 then raise exception 'PTY80: PERSON must have exactly one person record'; end if;
 return null;
end;
$$;
create constraint trigger person80 after insert or update on parties deferrable initially deferred for each row execute function party.person80();
create constraint trigger person80 after insert or update on persons deferrable initially deferred for each row execute function party.person80();

create function claim.deny_truncate80() returns trigger language plpgsql set search_path from current as $$
begin
 raise exception 'CLM80: TRUNCATE forbidden on %.%',tg_table_schema,tg_table_name;
end;
$$;


create table entitlement.allocation_override_evidence (
 allocation_decision_id uuid not null references allocation_terms (allocation_decision_id),
 evidence_id uuid not null,
 primary key (allocation_decision_id,evidence_id),
 foreign key (allocation_decision_id,evidence_id) references allocation_evidence (allocation_decision_id,evidence_id)
);
create trigger freeze71 before insert on allocation_override_evidence for each row execute function entitlement.shares71();


-- BR-80 僅補尚無完整前導欄位的外鍵，優先覆蓋較長的複合鍵。
create index fk80_000_coverage_benefits_clause_id on coverage_benefits (clause_id);
create index fk80_001_clause_versions_document_id on clause_versions (document_id);
create index fk80_002_clause_benefits_benefit_code on clause_benefits (benefit_scheme, benefit_version, benefit_code);
create index fk80_003_coverage_clauses_evidence_id on coverage_clauses (evidence_id);
create index fk80_004_coverage_terms_coverage_id on coverage_terms (coverage_id, benefit_ref, subject_id);
create index fk80_005_coverage_terms_coverage_id on coverage_terms (coverage_id, subject_id);
create index fk80_006_coverage_terms_clause_id on coverage_terms (clause_id);
create index fk80_007_coverage_terms_evidence_id on coverage_terms (evidence_id);
create index fk80_008_policy_periods_evidence_id on policy_periods (evidence_id);
create index fk80_009_coverage_periods_period_id on coverage_periods (period_id);
create index fk80_010_coverage_periods_evidence_id on coverage_periods (evidence_id);
create index fk80_011_premium_payment_terms_evidence_id on premium_payment_terms (evidence_id);
create index fk80_012_contract_value_records_evidence_id on contract_value_records (evidence_id);
create index fk80_013_coverage_subject_effectivity_evidence_id on coverage_subject_effectivity (evidence_id);
create index fk80_014_benefit_plan_versions_evidence_id on benefit_plan_versions (evidence_id);
create index fk80_015_coverage_plan_selections_plan_version_id on coverage_plan_selections (plan_version_id);
create index fk80_016_benefit_rules_clause_version_id on benefit_rules (clause_version_id, benefit_scheme, benefit_version, benefit_code);
create index fk80_017_benefit_dependencies_source_coverage_id on benefit_dependencies (source_coverage_id, source_benefit_ref);
create index fk80_018_benefit_dependencies_rule_version_id on benefit_dependencies (rule_version_id);
--@if loss
create index fk80_019_affected_parties_incident_party_id on affected_parties (incident_party_id);
--@end
create index fk80_020_document_requirements_beneficiary_id on document_requirements (beneficiary_id);
create index fk80_021_requirement_evidence_evidence_id on requirement_evidence (evidence_id);
create index fk80_022_completeness_assessments_beneficiary_id on completeness_assessments (beneficiary_id);
create index fk80_023_deadline_evidence_evidence_id on deadline_evidence (evidence_id);
--@if medical
create index fk80_024_diagnosis_versions_incident_party_id on diagnosis_versions (incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on);
create index fk80_025_diagnosis_sources_evidence_id on diagnosis_sources (evidence_id);
--@end
create index fk80_026_assessment_relations_replacement_id on assessment_relations (replacement_id);
create index fk80_027_assessment_evidence_evidence_id on assessment_evidence (evidence_id);
--@if medical
create index fk80_028_assessment_diagnoses_fact_version_id on assessment_diagnoses (fact_version_id);
create index fk80_029_assessment_procedures_procedure_id on assessment_procedures (procedure_id);
create index fk80_030_assessment_observations_assessment_id on assessment_observations (assessment_id, instrument_scheme, instrument_code, version_code, metric_code);
--@end
create index fk80_031_benefit_event_groups_clause_version_id on benefit_event_groups (clause_version_id);
create index fk80_032_benefit_event_groups_evidence_id on benefit_event_groups (evidence_id);
--@if medical
create index fk80_033_benefit_event_encounters_encounter_id on benefit_event_encounters (encounter_id);
--@end
create index fk80_034_benefit_event_incidents_revision_id on benefit_event_incidents (revision_id);
--@if medical
create index fk80_035_benefit_event_procedures_procedure_id on benefit_event_procedures (procedure_id);
--@end
create index fk80_036_qualification_intervals_determination_id on qualification_intervals (determination_id);
create index fk80_037_qualification_intervals_evidence_id on qualification_intervals (evidence_id);
create index fk80_038_election_scopes_evidence_id on election_scopes (evidence_id);
create index fk80_039_benefit_elections_actor_id on benefit_elections (actor_id);
create index fk80_040_benefit_elections_principal_id on benefit_elections (principal_id);
create index fk80_041_benefit_elections_evidence_id on benefit_elections (evidence_id);
create index fk80_042_other_insurance_coverages_insurer_id on other_insurance_coverages (insurer_id);
create index fk80_043_other_insurance_coverages_local_coverage_id on other_insurance_coverages (local_coverage_id);
create index fk80_044_other_insurance_coverages_insured_id on other_insurance_coverages (insured_id);
create index fk80_045_other_insurance_coverages_evidence_id on other_insurance_coverages (evidence_id);
create index fk80_046_other_insurance_payments_other_id on other_insurance_payments (other_id);
create index fk80_047_other_payment_evidence_evidence_id on other_payment_evidence (evidence_id);
create index fk80_048_run_assessments_determination_id on run_assessments (determination_id);
create index fk80_049_run_coverage_clocks_evidence_id on run_coverage_clocks (evidence_id);
create index fk80_050_run_periods_span_id on run_periods (span_id);
create index fk80_051_run_periods_schedule_id on run_periods (schedule_id);
create index fk80_052_run_contract_values_measure_id on run_contract_values (measure_id);
create index fk80_053_run_event_groups_event_group_id on run_event_groups (event_group_id);
create index fk80_054_run_qualifications_interval_id on run_qualifications (interval_id);
create index fk80_055_run_elections_election_id on run_elections (election_id);
create index fk80_056_limit_bases_program_ref on limit_bases (program_ref);
create index fk80_057_limit_bases_evidence_id on limit_bases (evidence_id);
create index fk80_058_run_other_payments_exchange_evidence_id on run_other_payments (exchange_evidence_id);
create index fk80_059_run_other_payments_payment_id on run_other_payments (payment_id);
create index fk80_060_coordination_shares_other_id on coordination_shares (other_id);
create index fk80_061_coordination_shares_evidence_id on coordination_shares (evidence_id);
create index fk80_062_calculation_steps_run_id on calculation_steps (run_id, line_no);
create index fk80_063_step_operands_run_id on step_operands (run_id, input_code, item_no);
create index fk80_064_step_operands_run_id on step_operands (run_id, prior_step);
create index fk80_065_calculation_segments_span_id on calculation_segments (span_id);
create index fk80_066_calculation_segments_coverage_term_id on calculation_segments (coverage_term_id);
create index fk80_067_run_corrections_coverage_term_id on run_corrections (coverage_term_id);
create index fk80_068_run_corrections_evidence_id on run_corrections (evidence_id);
--@if medical
create index fk80_069_review_candidates_coverage_id on review_candidates (coverage_id, benefit_ref);
create index fk80_070_review_candidates_procedure_id on review_candidates (procedure_id);
create index fk80_071_review_candidates_evidence_id on review_candidates (evidence_id);
create index fk80_072_candidate_results_review_unit_id on candidate_results (review_unit_id);
--@end
create index fk80_073_rule_conclusions_evidence_id on rule_conclusions (evidence_id);
create index fk80_074_decision_exceptions_evidence_id on decision_exceptions (evidence_id);
create index fk80_075_limit_holds_evidence_id on limit_holds (evidence_id);
create index fk80_076_limit_hold_events_decision_id on limit_hold_events (decision_id);
create index fk80_077_limit_hold_events_evidence_id on limit_hold_events (evidence_id);
create index fk80_078_coverage_amount_movements_coverage_term_id on coverage_amount_movements (coverage_term_id, amount_type);
create index fk80_079_coverage_amount_movements_decision_id on coverage_amount_movements (decision_id);
create index fk80_080_coverage_amount_movements_evidence_id on coverage_amount_movements (evidence_id);
create index fk80_081_decision_effects_decision_id on decision_effects (decision_id);
create index fk80_082_decision_effects_evidence_id on decision_effects (evidence_id);
create index fk80_083_allocation_decisions_prior_allocation_decision_id on allocation_decisions (prior_allocation_decision_id);
create index fk80_084_allocation_evidence_evidence_id on allocation_evidence (evidence_id);
create index fk80_085_period_rights_obligation_id on period_rights (obligation_id);
--@if loss
create index fk80_086_security_interests_subject_id on security_interests (subject_id);
create index fk80_087_security_interests_creditor_id on security_interests (creditor_id);
create index fk80_088_security_interests_debtor_id on security_interests (debtor_id);
create index fk80_089_security_interests_evidence_id on security_interests (evidence_id);
create index fk80_090_priority_settlements_interest_id on priority_settlements (interest_id);
create index fk80_091_priority_settlements_evidence_id on priority_settlements (evidence_id);
--@end
create index fk80_092_benefit_installments_obligation_id on benefit_installments (obligation_id);
create index fk80_093_late_interest_calculations_deadline_id on late_interest_calculations (deadline_id);
create index fk80_094_late_interest_calculations_evidence_id on late_interest_calculations (evidence_id);
create index fk80_095_interest_suspensions_evidence_id on interest_suspensions (evidence_id);
--@if payment_options
create index fk80_096_offset_debts_debtor_id on offset_debts (debtor_id);
create index fk80_097_offset_debts_evidence_id on offset_debts (evidence_id);
--@end
create index fk80_098_instruction_lines_settlement_id on instruction_lines (settlement_id, allocation_id);
create index fk80_099_interest_returns_allocation_id on interest_returns (allocation_id);
create index fk80_100_payout_effects_payment_ref on payout_effects (payment_ref, allocation_id);
create index fk80_101_payout_effects_evidence_id on payout_effects (evidence_id);
create index fk80_102_recovery_releases_recovery_id on recovery_releases (recovery_id, payment_ref, allocation_id);
create index fk80_103_recovery_releases_allocation_id on recovery_releases (allocation_id);
create index fk80_104_recovery_applications_payment_ref on recovery_applications (payment_ref, allocation_id);
create index fk80_105_entitlement_transfers_destination_id on entitlement_transfers (destination_id);
--@if loss
create index fk80_106_pc_fact_evidence_evidence_id on pc_fact_evidence (evidence_id);
create index fk80_107_geographic_locations_parent_ref on geographic_locations (parent_ref);
create index fk80_108_object_positions_location_ref on object_positions (location_ref);
create index fk80_109_object_components_parent_id on object_components (parent_id);
create index fk80_111_catastrophe_links_catastrophe_id on catastrophe_links (catastrophe_id);
create index fk80_112_liability_demands_claimant_id on liability_demands (claimant_id);
create index fk80_113_legal_mandates_agent_id on legal_mandates (agent_id);
create index fk80_114_legal_mandates_evidence_id on legal_mandates (evidence_id);
create index fk80_115_mandate_revocations_evidence_id on mandate_revocations (evidence_id);
create index fk80_116_legal_acts_matter_id on legal_acts (matter_id);
create index fk80_117_legal_acts_actor_id on legal_acts (actor_id);
create index fk80_118_legal_acts_recipient_id on legal_acts (recipient_id);
create index fk80_119_legal_acts_responds_to on legal_acts (responds_to);
create index fk80_120_act_mandates_mandate_id on act_mandates (mandate_id);
create index fk80_121_run_act_exclusions_run_id on run_act_exclusions (run_id, evidence_id);
create index fk80_122_run_act_exclusions_fact_id on run_act_exclusions (fact_id);
create index fk80_123_run_object_dates_run_id on run_object_dates (run_id, revision_id);
--@end
--@if reserves
create index fk80_124_reserve_batches_claim_id on reserve_batches (claim_id);
create index fk80_125_reserve_batches_submitted_by on reserve_batches (submitted_by);
create index fk80_126_reserve_proposals_batch_id on reserve_proposals (batch_id);
create index fk80_127_reserve_proposals_reserve_line_id on reserve_proposals (reserve_line_id);
create index fk80_128_reserve_conversions_evidence_id on reserve_conversions (evidence_id);
create index fk80_129_reserve_authorities_claim_id on reserve_authorities (claim_id);
create index fk80_130_reserve_authorities_approver_id on reserve_authorities (approver_id);
create index fk80_131_reserve_authorities_evidence_id on reserve_authorities (evidence_id);
create index fk80_132_reserve_rulings_authority_id on reserve_rulings (authority_id);
--@end
create index fk80_133_instrument_copayees_party_id on instrument_copayees (party_id);
create index fk80_134_instrument_copayees_evidence_id on instrument_copayees (evidence_id);
create index fk80_135_payment_return_lines_allocation_id on payment_return_lines (allocation_id);
create index fk80_136_fact_changes_prior_id on fact_changes (prior_id);
create index fk80_137_change_sources_evidence_id on change_sources (evidence_id);
create index fk80_138_change_scopes_review_unit_id on change_scopes (review_unit_id);
create index fk80_139_change_reviews_change_id on change_reviews (change_id);
create index fk80_140_h_persons_party_id on h_persons (party_id);
create index fk80_141_h_submission_items_submission_id on h_submission_items (submission_id);
create index fk80_142_h_item_parties_item_id on h_item_parties (item_id);
create index fk80_143_h_item_parties_party_id on h_item_parties (party_id);
create index fk80_144_h_incident_parties_incident_id on h_incident_parties (incident_id);
create index fk80_145_h_incident_parties_party_id on h_incident_parties (party_id);
create index fk80_146_h_incident_roles_incident_party_id on h_incident_roles (incident_party_id);
create index fk80_147_h_incident_categories_incident_id on h_incident_categories (incident_id);
create index fk80_148_h_item_incidents_item_id on h_item_incidents (item_id);
create index fk80_149_h_item_incidents_incident_id on h_item_incidents (incident_id);
create index fk80_150_h_incident_links_prior_id on h_incident_links (prior_id);
create index fk80_151_h_incident_links_subsequent_id on h_incident_links (subsequent_id);
create index fk80_152_h_claim_review_units_claim_id on h_claim_review_units (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref);
create index fk80_153_h_item_review_units_item_id on h_item_review_units (item_id);
create index fk80_154_h_item_review_units_review_unit_id on h_item_review_units (review_unit_id);
create index fk80_155_h_benefit_due_events_review_unit_id on h_benefit_due_events (review_unit_id);
create index fk80_156_h_benefit_due_events_party_id on h_benefit_due_events (party_id);
create index fk80_157_h_member_eligibility_review_unit_id on h_member_eligibility (review_unit_id);
create index fk80_158_h_member_eligibility_party_id on h_member_eligibility (party_id);
create index fk80_159_h_review_unit_claimants_review_unit_id on h_review_unit_claimants (review_unit_id);
create index fk80_160_h_review_unit_claimants_party_id on h_review_unit_claimants (party_id);
create index fk80_161_h_review_unit_incidents_review_unit_id on h_review_unit_incidents (review_unit_id);
create index fk80_162_h_review_unit_incidents_incident_id on h_review_unit_incidents (incident_id);
--@if loss
create index fk80_163_h_losses_incident_party_id on h_losses (incident_party_id);
create index fk80_164_h_losses_object_id on h_losses (object_id);
create index fk80_165_h_item_losses_item_id on h_item_losses (item_id);
create index fk80_166_h_item_losses_loss_id on h_item_losses (loss_id);
--@end
create index fk80_167_h_item_evidence_item_id on h_item_evidence (item_id);
create index fk80_168_h_item_evidence_evidence_id on h_item_evidence (evidence_id);
--@if loss
create index fk80_169_h_review_unit_losses_review_unit_id on h_review_unit_losses (review_unit_id);
create index fk80_170_h_review_unit_losses_loss_id on h_review_unit_losses (loss_id);
--@end
--@if medical
create index fk80_171_h_medical_encounters_incident_party_id on h_medical_encounters (incident_party_id);
create index fk80_172_h_item_stays_item_id on h_item_stays (item_id);
create index fk80_173_h_item_stays_encounter_id on h_item_stays (encounter_id);
create index fk80_174_h_procedures_incident_party_id on h_procedures (incident_party_id);
create index fk80_175_h_assessments_incident_party_id on h_assessments (incident_party_id);
create index fk80_176_h_assessment_results_instrument_code on h_assessment_results (instrument_scheme, instrument_code, version_code, metric_code);
create index fk80_177_h_assessment_results_assessment_id on h_assessment_results (assessment_id);
--@end
create index ix_h_expense_documents_issuer on h_expense_documents (issuer_party_id);
create index fk80_179_h_expense_lines_receipt_ref on h_expense_lines (receipt_ref);
--@if medical
create index fk80_180_h_expense_encounters_receipt_ref on h_expense_encounters (receipt_ref, line_no, split_no);
create index fk80_181_h_expense_encounters_encounter_id on h_expense_encounters (encounter_id);
--@end
create index fk80_182_h_item_expenses_item_id on h_item_expenses (item_id);
create index fk80_183_run_fact_checks_run_id on run_fact_checks (run_id, evidence_id);
create index fk80_184_replay_attempts_decision_id on replay_attempts (decision_id);
create index fk80_185_replay_attempts_evidence_id on replay_attempts (evidence_id);
create index fk80_186_party_contacts_contact_id on party_contacts (contact_id);
create index fk80_187_party_contacts_evidence_id on party_contacts (evidence_id);

create index fk80_189_policy_relationships_target_id on policy_relationships (target_id);
create index fk80_190_policy_relationships_evidence_id on policy_relationships (evidence_id);
create index fk80_191_notice_routes_contact_id on notice_routes (contact_id);
--@if loss
create index fk80_192_location_addresses_contact_id on location_addresses (contact_id);
create index fk80_193_place_assessments_location_ref on place_assessments (location_ref);
create index fk80_194_place_assessments_evidence_id on place_assessments (evidence_id);
create index fk80_195_run_place_assessments_assessment_ref on run_place_assessments (assessment_ref);
--@end
--@if medical
create index fk80_196_procedure_encounters_session_id on procedure_encounters (session_id);
--@end
create index fk80_197_run_payment_expenses_run_id on run_payment_expenses (run_id, receipt_ref, line_no, split_no);
create index fk80_198_run_payment_expenses_payment_id on run_payment_expenses (payment_id, receipt_ref, line_no);
create index fk80_199_other_payment_reviews_payment_id on other_payment_reviews (payment_id);
--@if medical loss
create index fk80_200_encounter_objects_subject_id on encounter_objects (subject_id);
create index fk80_201_encounter_objects_evidence_id on encounter_objects (evidence_id);
--@end
--@if loss
create index fk80_202_mortgage_findings_evidence_id on mortgage_findings (evidence_id);
create index fk80_203_mortgage_findings_notice_id on mortgage_findings (notice_id);
create index fk80_204_mortgage_findings_payment_id on mortgage_findings (payment_id);
create index fk80_205_mortgage_proofs_evidence_id on mortgage_proofs (evidence_id);
create index fk80_206_mortgage_proofs_payment_ref on mortgage_proofs (payment_ref);
--@end
create index fk80_207_run_award_bases_run_id on run_award_bases (run_id, coverage_term_id);
create index fk80_208_limit_memberships_party_id on limit_memberships (party_id);
create index fk80_209_limit_memberships_evidence_id on limit_memberships (evidence_id);
create index fk80_210_run_memberships_program_ref on run_memberships (program_ref);
create index fk80_211_run_memberships_membership_id on run_memberships (membership_id);
create index fk80_212_hold_assignments_review_unit_id on hold_assignments (review_unit_id);
create index fk80_213_hold_assignments_evidence_id on hold_assignments (evidence_id);

do $guards$
declare g record;
begin
 for g in select * from (values
 ('beneficiary_designation_scopes','E','APPEND','write72','iso72'),
 ('beneficiary_designations','E','APPEND','write72','iso72'),
 ('beneficiary_designation_members','E','APPEND','write72','iso72'),
 ('beneficiary_designation_evidence','E','APPEND','write72','iso72'),
 ('allocation_terms','K','APPEND','write72','iso72'),
 ('beneficiary_shares','K','APPEND','write72','iso72'),
 ('payment_requests','K','APPEND','write72','iso72'),
 ('payment_request_sources','K','APPEND','write72','iso72'),
 ('payment_result_events','K','APPEND','write72','iso72'),
 ('fact_transactions','K','APPEND','write80','iso80'),
 ('run_visibility','K','APPEND','write80','iso80'),
 ('award_requirements','E','APPEND','write80','iso80'),
 ('run_award_bases','K','APPEND','write80','iso80'),
 ('limit_memberships','K','APPEND','write80','iso80'),
 ('run_memberships','K','APPEND','write80','iso80'),
 ('hold_assignments','O','APPEND','write80','iso80'),
 ('allocation_override_evidence','K','APPEND','write80','iso80'),
 ('benefit_recipient_assignments','K','APPEND','write81','iso81'),
 ('benefit_recipients','K','APPEND','write81','iso81'),
 ('recipient_evidence','K','APPEND','write81','iso81'),
 ('parties','E','VERSIONED','write',null),
 ('persons','E','VERSIONED','write',null),
 ('party_identifiers','E','LINK','write',null),
 ('evidence_sources','S','VERSIONED','write',null),
 ('evidence_types','S','VERSIONED','write',null),
 ('evidence_records','S','APPEND','write',null),
 ('identity_evidence','K','APPEND','write',null),
 ('identity_reviews','K','APPEND','write',null),
 ('claim_submissions','K','VERSIONED','write',null),
 ('submission_items','K','VERSIONED','write',null),
 ('item_parties','K','LINK','write',null),
 ('incidents','K','VERSIONED','write',null),
 ('incident_parties','K','VERSIONED','write',null),
 ('incident_roles','K','LINK','write',null),
 ('incident_categories','K','LINK','write',null),
 ('item_incidents','K','LINK','write',null),
 ('death_findings','K','APPEND','write','iso76'),
 ('incident_links','K','LINK','write',null),
 ('functional_findings','K','APPEND','write',null),
 ('survival_checks','K','APPEND','write',null),
--@if medical
 ('medical_encounters','O','VERSIONED','write',null),
 ('ward_segments','O','VERSIONED','write',null),
 ('item_stays','O','LINK','write',null),
 ('diagnoses','O','APPEND','write',null),
 ('procedures','O','VERSIONED','write',null),
 ('assessments','O','VERSIONED','write',null),
 ('assessment_metrics','O','APPEND','write',null),
 ('assessment_results','O','VERSIONED','write',null),
--@end
 ('expense_documents','K','VERSIONED','write',null),
 ('expense_lines','K','VERSIONED','write',null),
--@if medical
 ('expense_encounters','O','LINK','write',null),
--@end
 ('item_expenses','K','LINK','write',null),
 ('policies','E','VERSIONED','write',null),
 ('risk_objects','E','VERSIONED','write',null),
 ('insured_subjects','E','APPEND','write',null),
 ('subject_parties','E','APPEND','write',null),
 ('subject_properties','E','APPEND','write',null),
 ('subject_liabilities','E','APPEND','write',null),
 ('subject_interests','E','APPEND','write',null),
 ('subject_groups','E','APPEND','write',null),
 ('policy_coverages','E','APPEND','write',null),
 ('coverage_subjects','E','APPEND','write',null),
 ('coverage_relations','E','APPEND','write','iso'),
 ('coverage_effectivity','E','APPEND','write','iso'),
 ('benefit_types','E','APPEND','write',null),
 ('coverage_benefits','E','APPEND','write',null),
 ('benefit_term_applications','E','APPEND','write','iso'),
 ('benefit_subjects','E','APPEND','write',null),
 ('policy_roles','E','APPEND','write',null),
 ('policy_claims','K','VERSIONED','write',null),
 ('claim_review_units','K','VERSIONED','write',null),
 ('item_review_units','K','LINK','write',null),
 ('benefit_due_events','K','VERSIONED','write',null),
 ('member_eligibility','O','VERSIONED','write',null),
 ('review_unit_claimants','K','LINK','write',null),
 ('review_unit_incidents','K','LINK','write',null),
 ('incident_revisions','K','APPEND','write','iso'),
 ('calculation_rule_versions','E','APPEND','write',null),
 ('claim_calculations','K','APPEND','write','iso'),
 ('run_incidents','K','APPEND','write','iso'),
 ('run_evidence','K','APPEND','write','iso'),
 ('calculation_inputs','K','APPEND','write','iso'),
 ('calculation_items','K','APPEND','write','iso'),
 ('calculation_adjustments','K','APPEND','write','iso'),
 ('claim_decisions','K','APPEND','write','iso'),
--@if reserves
 ('reserve_categories','O','APPEND','write',null),
 ('claim_reserve_lines','O','APPEND','write',null),
 ('reserve_movements','O','APPEND','write','iso'),
--@end
 ('decision_deaths','K','APPEND','write','iso'),
 ('decision_causes','K','APPEND','write','iso'),
 ('decision_findings','K','APPEND','write','iso'),
 ('decision_survival','K','APPEND','write','iso'),
 ('awarded_benefits','K','APPEND','write','iso'),
--@if payment_options
 ('premium_waivers','O','APPEND','write','iso'),
 ('fund_redemptions','O','APPEND','write','iso'),
--@end
 ('beneficiary_findings','K','APPEND','write','iso'),
 ('benefit_installments','K','APPEND','write','iso'),
 ('installment_survival','K','APPEND','write','iso'),
 ('installment_findings','K','APPEND','write','iso'),
 ('benefit_allocations','K','APPEND','write','iso'),
 ('settlement_adjustments','K','APPEND','write','iso'),
 ('payment_instructions','K','APPEND','write','iso'),
 ('instruction_lines','K','APPEND','write','iso'),
 ('claim_events','K','APPEND','write','iso'),
 ('review_unit_events','K','APPEND','write','iso'),
 ('payment_events','K','APPEND','write','iso'),
 ('payouts','K','APPEND','write','iso'),
 ('payout_lines','K','APPEND','write','iso'),
--@if loss
 ('losses','O','VERSIONED','write',null),
 ('item_losses','O','LINK','write',null),
 ('decision_losses','O','APPEND','write','iso'),
 ('liability_shares','O','APPEND','write','iso'),
--@end
 ('identity_review_evidence','K','APPEND','write',null),
 ('item_evidence','K','LINK','write',null),
 ('death_finding_evidence','K','APPEND','write','iso76'),
 ('functional_finding_evidence','K','APPEND','write',null),
 ('survival_check_evidence','K','APPEND','write',null),
--@if medical
 ('diagnosis_evidence','O','APPEND','write',null),
--@end
 ('member_eligibility_evidence','O','APPEND','write',null),
 ('beneficiary_finding_evidence','K','APPEND','write','iso'),
--@if loss
 ('loss_assessment_evidence','O','APPEND','write','iso'),
--@end
 ('decision_evidence','K','APPEND','write','iso'),
 ('payout_reversals','K','APPEND','write','iso'),
--@if reserves
 ('reserve_reversals','O','APPEND','write','iso'),
--@end
 ('claim_recoveries','K','APPEND','write','iso'),
 ('recovery_receipts','K','APPEND','write','iso'),
--@if loss
 ('expense_losses','O','LINK','write82','iso82'),
 ('h_expense_losses','O','APPEND','write82','iso82'),
 ('review_unit_losses','O','LINK','write',null),
--@end
 ('review_cases','K','APPEND','write','iso'),
 ('review_outcomes','K','APPEND','write','iso'),
 ('organizations','E','APPEND','write',null),
 ('organization_units','E','APPEND','write',null),



 ('party_assignments','E','APPEND','write','iso'),
 ('group_coverage_units','E','APPEND','write',null),
 ('group_enrollments','E','APPEND','write','iso'),
 ('enrollment_evidence','E','APPEND','write',null),
 ('run_group_basis','K','APPEND','write','iso'),
 ('claim_unit_assignments','K','APPEND','write',null),
 ('limit_accounts','K','APPEND','write','iso'),
 ('coverage_limits','E','APPEND','write','iso'),
 ('limit_movements','K','APPEND','write','iso'),
 ('benefit_eligibility_periods','K','APPEND','write','iso'),
 ('decision_recoveries','K','APPEND','write','iso'),
 ('decision_offsets','K','APPEND','write','iso'),
 ('benefit_rules','E','APPEND','write',null),
 ('claim_targets','K','APPEND','write','iso'),
 ('coverage_assessments','K','APPEND','write','iso'),
 ('claim_identities','K','APPEND','write','iso'),
 ('revision_causes','K','APPEND','write','iso'),
 ('revision_evidence','K','APPEND','write','iso'),
 ('review_decisions','K','APPEND','write','iso'),
 ('run_reviews','K','APPEND','write','iso'),
 ('decision_seals','K','APPEND','write','iso'),
 ('expense_allocations','K','APPEND','write','iso'),
 ('run_expenses','K','APPEND','write','iso'),
 ('run_limits','K','APPEND','write','iso'),
 ('recovery_sources','K','APPEND','write','iso'),
--@if payment_options
 ('collection_authorities','O','APPEND','write','iso'),
--@end
 ('benefit_criteria','E','APPEND','write7','iso7'),
 ('criterion_outcomes','E','APPEND','write7','iso7'),
 ('benefit_eligibility_assessments','K','APPEND','write7','iso7'),
 ('assessment_evidence','K','APPEND','write7','iso7'),
--@if medical
 ('assessment_diagnoses','O','APPEND','write7','iso7'),
 ('assessment_procedures','O','APPEND','write7','iso7'),
 ('assessment_observations','O','APPEND','write7','iso7'),
--@end
 ('run_assessments','K','APPEND','write7','iso7'),
 ('benefit_deadline_rules','E','APPEND','write7','iso7'),
 ('claim_deadlines','K','APPEND','write7','iso7'),
 ('deadline_evidence','K','APPEND','write7','iso7'),
 ('late_interest_calculations','K','APPEND','write7','iso7'),
 ('interest_suspensions','K','APPEND','write7','iso7'),
 ('interest_segments','K','APPEND','write7','iso7'),
 ('late_interest_decisions','K','APPEND','write7','iso7'),
 ('period_rights','K','APPEND','write7','iso7'),
 ('recovery_releases','K','APPEND','write7','iso7'),
 ('limit_bases','K','APPEND','write7','iso7'),
--@if medical
 ('review_candidates','O','APPEND','write7','iso7'),
 ('candidate_results','O','APPEND','write7','iso7'),
--@end
--@if loss
 ('affected_parties','O','APPEND','write7','iso7'),
--@end
 ('benefit_occurrences','K','APPEND','write','iso'),
 ('limit_programs','E','APPEND','write',null),
 ('limit_scopes','K','APPEND','write',null),
 ('review_unit_scopes','K','APPEND','write','iso'),
 ('claim_item_assignments','K','APPEND','write','iso'),
 ('claim_links','K','APPEND','write','iso'),
 ('run_basis_dates','K','APPEND','write','iso'),
 ('run_terms','K','APPEND','write','iso'),
 ('rule_modifiers','E','APPEND','write',null),
 ('input_evidence','K','APPEND','write','iso'),
 ('run_identities','K','APPEND','write','iso'),
 ('required_reviews','E','APPEND','write',null),
 ('plan_benefits','E','APPEND','write',null),
 ('review_evidence','K','APPEND','write','iso'),
 ('decision_notices','K','APPEND','write','iso'),
 ('installment_events','K','APPEND','write','iso'),
--@if payment_options
 ('waiver_events','O','APPEND','write','iso'),
--@end
 ('settlement_authorizations','K','APPEND','write','iso'),
--@if payment_options
 ('fx_confirmations','O','APPEND','write','iso'),
--@end
 ('benefit_obligations','K','APPEND','append8','iso8'),
--@if medical
 ('diagnosis_versions','O','APPEND','append8','iso8'),
 ('diagnosis_sources','O','APPEND','append8','iso8'),
--@end
 ('assessment_relations','K','APPEND','append8','iso8'),
 ('rule_conclusions','K','APPEND','append8','iso8'),
 ('decision_exceptions','K','APPEND','append8','iso8'),
 ('document_requirements','K','APPEND','append8','iso8'),
 ('requirement_assessments','K','APPEND','append8','iso8'),
 ('requirement_evidence','K','APPEND','append8','iso8'),
 ('completeness_assessments','K','APPEND','append8','iso8'),
 ('interest_returns','K','APPEND','append8','iso8'),
 ('recovery_applications','K','APPEND','append8','iso8'),
 ('assessment_cases','K','APPEND','write11','iso11'),
 ('benefit_coordination_rules','E','APPEND','write11','iso11'),
 ('benefit_dependencies','E','APPEND','write11','iso11'),
 ('calculation_prior_awards','K','APPEND','write11','iso11'),
 ('clauses','E','APPEND','write12','iso12'),
 ('clause_versions','E','APPEND','write12','iso12'),
 ('clause_benefits','E','APPEND','write12','iso12'),
 ('coverage_clauses','E','APPEND','write12','iso12'),
 ('coverage_terms','E','APPEND','write12','iso12'),
 ('coverage_amounts','E','APPEND','write12','iso12'),
 ('run_coverage_terms','K','APPEND','write12','iso12'),
 ('run_clauses','K','APPEND','write12','iso12'),
 ('policy_periods','E','APPEND','append13','iso13'),
 ('coverage_periods','E','APPEND','append13','iso13'),
 ('premium_payment_terms','E','APPEND','append13','iso13'),
 ('contract_value_records','E','APPEND','append13','iso13'),
 ('coverage_subject_effectivity','E','APPEND','append13','iso13'),
 ('benefit_plans','E','APPEND','append13','iso13'),
 ('benefit_plan_versions','E','APPEND','append13','iso13'),
 ('plan_benefit_terms','E','APPEND','append13','iso13'),
 ('coverage_plan_selections','E','APPEND','append13','iso13'),
 ('incident_windows','O','APPEND','append13','iso13'),
--@if medical
 ('procedure_sessions','O','APPEND','append13','iso13'),
 ('procedure_encounters','O','APPEND','append13','iso13'),
 ('procedure_sites','O','APPEND','append13','iso13'),
--@end
 ('benefit_event_groups','K','APPEND','append13','iso13'),
--@if medical
 ('benefit_event_encounters','O','APPEND','append13','iso13'),
--@end
 ('benefit_event_incidents','K','APPEND','append13','iso13'),
--@if medical
 ('benefit_event_procedures','O','APPEND','append13','iso13'),
--@end
 ('qualification_intervals','K','APPEND','append13','iso13'),
 ('election_scopes','O','APPEND','append13','iso13'),
 ('benefit_election_items','O','APPEND','append13','iso13'),
 ('benefit_elections','O','APPEND','append13','iso13'),
 ('other_insurance_coverages','O','APPEND','append13','iso13'),
 ('other_insurance_payments','O','APPEND','append13','iso13'),
 ('other_payment_evidence','O','APPEND','append13','iso13'),
 ('other_payment_expenses','O','APPEND','append13','iso13'),
 ('run_coverage_clocks','O','APPEND','append13','iso13'),
 ('run_periods','K','APPEND','append13','iso13'),
 ('run_contract_values','K','APPEND','append13','iso13'),
 ('run_event_groups','K','APPEND','append13','iso13'),
 ('run_qualifications','K','APPEND','append13','iso13'),
 ('run_elections','O','APPEND','append13','iso13'),
 ('run_other_payments','O','APPEND','append13','iso13'),
 ('coordination_shares','O','APPEND','append13','iso13'),
 ('calculation_steps','K','APPEND','append13','iso13'),
 ('step_operands','K','APPEND','append13','iso13'),
 ('limit_holds','O','APPEND','append13','iso13'),
 ('limit_hold_events','O','APPEND','append13','iso13'),
 ('coverage_amount_movements','K','APPEND','append13','iso13'),
 ('decision_effects','O','APPEND','append13','iso13'),
 ('payout_effects','O','APPEND','append13','iso13'),
--@if loss
 ('security_interests','O','APPEND','append13','iso13'),
 ('priority_settlements','O','APPEND','append13','iso13'),
--@end
 ('allocation_decisions','K','APPEND','append14','iso14'),
 ('allocation_evidence','K','APPEND','append14','iso14'),
 ('allocation_seals','K','APPEND','append14','iso14'),
--@if payment_options
 ('offset_debts','O','APPEND','append14','iso14'),
 ('offset_applications','O','APPEND','append14','iso14'),
--@end
 ('settlements','K','APPEND','append14','iso14'),
 ('settlement_items','K','APPEND','append14','iso14'),
 ('calculation_segments','K','APPEND','append14','iso14'),
 ('run_corrections','K','APPEND','append14','iso14'),
 ('external_payment_events','O','APPEND','append14','iso14'),
 ('deductible_accounts','K','APPEND','write18','iso18'),
 ('deductible_terms','K','APPEND','write18','iso18'),
 ('claim_numbers','K','APPEND','write18','iso18'),
 ('claim_children','K','APPEND','write18','iso18'),
--@if loss
 ('pc_rule_requirements','O','APPEND','write18','iso18'),
 ('pc_facts','O','APPEND','write18','iso18'),
 ('pc_fact_evidence','O','APPEND','write18','iso18'),
 ('object_positions','O','APPEND','write18','iso18'),
 ('object_components','O','APPEND','write18','iso18'),
 ('catastrophes','O','APPEND','write18','iso18'),
 ('catastrophe_links','O','APPEND','write18','iso18'),
 ('claims_made_terms','O','APPEND','write18','iso18'),
 ('legal_matters','O','APPEND','write18','iso18'),
 ('matter_claims','O','APPEND','write18','iso18'),
 ('liability_demands','O','APPEND','write18','iso18'),
 ('unit_demands','O','APPEND','write18','iso18'),
 ('matter_roles','O','APPEND','write18','iso18'),
 ('legal_mandates','O','APPEND','write18','iso18'),
 ('mandate_revocations','O','APPEND','write18','iso18'),
 ('legal_acts','O','APPEND','write18','iso18'),
 ('act_mandates','O','APPEND','write18','iso18'),
 ('run_pc_facts','O','APPEND','write18','iso18'),
 ('run_act_exclusions','O','APPEND','write18','iso18'),
 ('run_object_dates','O','APPEND','write18','iso18'),
--@end
--@if reserves
 ('reserve_denominations','O','APPEND','write18','iso18'),
 ('reserve_batches','O','APPEND','write18','iso18'),
 ('reserve_proposals','O','APPEND','write18','iso18'),
 ('reserve_conversions','O','APPEND','write18','iso18'),
 ('reserve_authorities','O','APPEND','write18','iso18'),
 ('reserve_rulings','O','APPEND','write18','iso18'),
 ('reserve_receipts','O','APPEND','write18','iso18'),
--@end
 ('run_deductibles','K','APPEND','write18','iso18'),
 ('joint_instruments','K','APPEND','write18','iso18'),
 ('instrument_copayees','K','APPEND','write18','iso18'),
 ('fact_changes','K','APPEND','write18','iso18'),
 ('change_sources','K','APPEND','write18','iso18'),
 ('change_scopes','K','APPEND','write18','iso18'),
 ('run_fact_changes','K','APPEND','write18','iso18'),
 ('change_reviews','K','APPEND','write18','iso18'),
 ('h_parties','K','APPEND','write18','iso18'),
 ('h_persons','K','APPEND','write18','iso18'),
 ('h_party_identifiers','K','APPEND','write18','iso18'),
 ('h_claim_submissions','K','APPEND','write18','iso18'),
 ('h_submission_items','K','APPEND','write18','iso18'),
 ('h_item_parties','K','APPEND','write18','iso18'),
 ('h_incidents','K','APPEND','write18','iso18'),
 ('h_incident_parties','K','APPEND','write18','iso18'),
 ('h_incident_roles','K','APPEND','write18','iso18'),
 ('h_incident_categories','K','APPEND','write18','iso18'),
 ('h_item_incidents','K','APPEND','write18','iso18'),
 ('h_incident_links','K','APPEND','write18','iso18'),
 ('h_claim_review_units','K','APPEND','write18','iso18'),
 ('h_item_review_units','K','APPEND','write18','iso18'),
 ('h_benefit_due_events','K','APPEND','write18','iso18'),
 ('h_member_eligibility','O','APPEND','write18','iso18'),
 ('h_review_unit_claimants','K','APPEND','write18','iso18'),
 ('h_review_unit_incidents','K','APPEND','write18','iso18'),
--@if loss
 ('h_losses','O','APPEND','write18','iso18'),
 ('h_item_losses','O','APPEND','write18','iso18'),
--@end
 ('h_item_evidence','K','APPEND','write18','iso18'),
--@if loss
 ('h_review_unit_losses','O','APPEND','write18','iso18'),
--@end
--@if medical
 ('h_medical_encounters','O','APPEND','write18','iso18'),
 ('h_ward_segments','O','APPEND','write18','iso18'),
 ('h_item_stays','O','APPEND','write18','iso18'),
 ('h_procedures','O','APPEND','write18','iso18'),
 ('h_assessments','O','APPEND','write18','iso18'),
 ('h_assessment_results','O','APPEND','write18','iso18'),
--@end
 ('h_expense_documents','K','APPEND','write18','iso18'),
 ('h_expense_lines','K','APPEND','write18','iso18'),
--@if medical
 ('h_expense_encounters','O','APPEND','write18','iso18'),
--@end
 ('h_item_expenses','K','APPEND','write18','iso18'),
 ('h_risk_objects','K','APPEND','write18','iso18'),
 ('rule_fact_inputs','K','APPEND','write18','iso18'),
 ('run_fact_checks','K','APPEND','write18','iso18'),
 ('run_archives','K','APPEND','write18','iso18'),
 ('replay_attempts','K','APPEND','write18','iso18'),
 ('contact_points','K','APPEND','write18','iso18'),
 ('party_contacts','K','APPEND','write18','iso18'),

 ('policy_relationships','K','APPEND','write18','iso18'),
 ('notice_routes','K','APPEND','write18','iso18'),
--@if loss
 ('geographic_locations','O','APPEND','write18','iso18'),
 ('location_addresses','O','APPEND','write18','iso18'),
 ('place_assessments','O','APPEND','write18','iso18'),
 ('run_place_assessments','O','APPEND','write18','iso18'),
--@end
 ('payment_returns','K','APPEND','write18','iso18'),
 ('payment_return_lines','K','APPEND','write18','iso18'),
 ('run_payment_expenses','O','APPEND','write18','iso18'),
 ('other_payment_reviews','O','APPEND','write18','iso18'),
--@if medical loss
 ('encounter_objects','O','APPEND','write18','iso18'),
--@end
--@if loss
 ('mortgage_rules','O','APPEND','write18','iso18'),
 ('mortgage_findings','O','APPEND','write18','iso18'),
 ('mortgage_proofs','O','APPEND','write18','iso18'),
--@end
 ('entitlement_transfers','K','APPEND','append14','iso14')
 ) as manifest(tbl,boundary,mode_code,write_name,iso_name)
 loop
   execute format('create trigger deny_truncate before truncate on %I for each statement execute function claim.deny_truncate80()',g.tbl);
   execute format('create trigger %I before %s on %I for each row execute function enforce_row_write_mode(%L)',g.write_name,case g.mode_code when 'VERSIONED' then 'insert or update or delete' when 'LINK' then 'update' else 'update or delete' end,g.tbl,g.mode_code);
   if g.tbl not in ('run_reviews','claim_decisions','decision_exceptions','claim_calculations','run_archives')
    and exists(select 1 from pg_catalog.pg_attribute where attrelid=to_regclass(g.tbl) and attname='run_id' and not attisdropped) then
     execute format('create trigger immutable23 before insert on %I for each row execute function immutable_input23()',g.tbl);
   end if;
   if g.iso_name is not null then
     execute format('create trigger %I before insert on %I for each row execute function require_serializable()',g.iso_name,g.tbl);
   end if;
 end loop;
end;
$guards$;

-- BR-84. Independent arithmetic checks. No function here writes service amounts.
create function claim.check_cap84(base numeric, factor numeric, places integer, proposed numeric)
returns boolean language sql immutable set search_path=pg_catalog as $$
 select (base>=0 and base<'NaN'::numeric and factor>0 and factor<'NaN'::numeric
     and places between 0 and 4 and proposed=round(base*factor,places)
     and (base=0 or proposed>0)) is true
$$;

-- All arithmetic is decimal. Integer ranking never depends on transport UUIDs.
-- Empty result means no positive floor/ceiling solution.
create function payment.expected84(sources jsonb, rate numeric, places integer)
returns table(allocation_id uuid,component_code text,amount numeric)
language sql immutable set search_path=pg_catalog as $$
 with exact as (
   select t.allocation_id,t.component_code,t.source_amount*rate*power(10::numeric,places) units
   from jsonb_to_recordset(sources) t(allocation_id uuid, component_code text, source_amount numeric)
   where rate>0 and rate<10000000000 and rate=trunc(rate,6) and places between 0 and 4
 ), bounds as (
   select *,greatest(1,floor(units)) lo from exact
 ), ranked as (
   select *,round(sum(units) over())-sum(lo) over() extras,
     count(*) filter(where units>lo) over() available,
     row_number() over(order by units-lo desc,allocation_id,component_code='INTEREST') pos
   from bounds
 )
 select allocation_id,component_code,
   (lo+case when pos<=extras then 1 else 0 end)*power(0.1::numeric,places)
 from ranked where extras between 0 and available
$$;

create function payment.check_fx84(k uuid) returns void language plpgsql set search_path from current as $$
declare f record; src jsonb;
begin
 select * into f from opt_api.fx_confirmations where instruction_id=k;
 if not found then return; end if;
 select jsonb_agg(jsonb_build_object('allocation_id',l.allocation_id,'component_code',p.code,'source_amount',p.amount))
 into src from instruction_lines l cross join lateral
   (values ('PRINCIPAL',l.reserved_amount-l.interest_amount),('INTEREST',l.interest_amount)) p(code,amount)
 where l.instruction_id=k and p.amount>0;
 if src is null or exists(
   select from payment.expected84(src,f.rate,f.rounding_scale) e
   full join (select * from payment_request_sources where instruction_id=k) s using(allocation_id,component_code)
   where e.amount is distinct from s.line_amount
 ) then raise exception 'BR84: invalid FX apportionment'; end if;
end;
$$;

create function payment.freeze_fx84() returns trigger language plpgsql set search_path from current as $$
begin
 if exists(select from payment_requests where instruction_id=new.instruction_id)
 then raise exception 'BR84: submitted FX frozen'; end if;
 return new;
end;
$$;
--@if payment_options
create trigger freeze_fx84 before insert on fx_confirmations for each row execute function payment.freeze_fx84();
--@end

-- Dedicated verifier identity. Pre-approve before the writer transaction begins.
-- No distributed FK or grant on a partner system is required.
create table claim.approvals84 (
 scope_code text not null check(scope_code in ('RELEASE','RUN','SPLIT','RESERVE','PAYMENT')),
 subject_id uuid not null,
 expected jsonb not null check(jsonb_typeof(expected)='object'),
 verified_by name not null,
 verified_at timestamptz not null,
 primary key (scope_code,subject_id)
);
create function claim.protect_approval84() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op<>'INSERT' or session_user::text is distinct from
    'claims_'||lower(new.scope_code collate "C")||'_verifier'
 then raise exception 'BR84: independent verifier only'; end if;
 new.verified_by:=session_user;
 new.verified_at:=clock_timestamp();
 return new;
end;
$$;
create trigger verify84 before insert or update or delete on claim.approvals84
 for each row execute function claim.protect_approval84();
create trigger no_truncate84 before truncate on claim.approvals84
 for each statement execute function claim.deny_truncate80();

-- The verifier can retry the exact same envelope. Conflicting content fails closed.
create function claim.approve84(scope_name text, subject uuid, payload jsonb) returns void
language plpgsql security definer set search_path=pg_catalog as $$
begin
 insert into claim.approvals84(scope_code,subject_id,expected) values(scope_name,subject,payload)
 on conflict(scope_code,subject_id) do nothing;
 if not found and not exists(select from claim.approvals84 where scope_code=scope_name
     and subject_id=subject and expected=payload)
 then raise exception 'BR84: conflicting approval'; end if;
end;
$$;
revoke all on function claim.approve84(text,uuid,jsonb) from public;

-- Only a boolean match crosses the verifier/writer permission boundary.
create function claim.require_approval84(scope_name text,subject uuid,actual jsonb) returns void
language plpgsql security definer set search_path=pg_catalog as $$
begin
 if not exists(select from claim.approvals84 where scope_code=scope_name and subject_id=subject
   and verified_by<>session_user and expected=actual)
 then raise exception 'BR84: missing or mismatched % approval',scope_name; end if;
end;
$$;

-- Reconstruct the local projection, including the version of the calculation
-- contract. Clocks assigned at submission are deliberately outside the proposal.
create function claim.envelope84(kind text,k uuid,header jsonb) returns jsonb
language plpgsql set search_path from current set timezone='UTC' set datestyle='ISO, YMD' as $$
declare result jsonb;
begin
 case kind
 when 'RUN' then
   select jsonb_build_object(
    'algorithm','NET-CAP-1','archive',header,'run',to_jsonb(c),'rule',v.artifact_ref,
    'requirements',to_jsonb(r),'basis',to_jsonb(b),'amount',to_jsonb(m),
    'items',(select jsonb_agg(i order by line_no) from calculation_items i where run_id=k),
    'adjustments',(select jsonb_agg(a order by adjustment_no) from calculation_adjustments a where run_id=k),
    'facts',(select jsonb_agg(f order by change_id,used_on) from run_fact_changes f where run_id=k),
    'evidence',(select jsonb_agg(evidence_id order by evidence_id) from run_evidence where run_id=k),
    'expenses',(select jsonb_agg(e order by receipt_ref collate "C",line_no,split_no) from opt_api.run_expenses e where run_id=k),
    'other',(select jsonb_agg(o order by payment_id,receipt_ref collate "C",line_no,split_no)
             from opt_api.run_payment_expenses o where run_id=k),
    'other_totals',(select jsonb_agg(t order by payment_id) from opt_api.run_other_payments t where run_id=k),
    'priors',(select jsonb_agg(p order by source_decision_id) from calculation_prior_awards p where run_id=k)
   ) into strict result from claim_calculations c join calculation_rule_versions v using(rule_version_id)
    join award_requirements r using(rule_version_id) left join run_award_bases b using(run_id)
    left join coverage_amounts m on m.coverage_term_id=b.coverage_term_id and m.amount_type=r.amount_type
   where c.run_id=k;
 when 'PAYMENT' then
   select jsonb_build_object(
    'algorithm','FX-POSITIVE-1','payee_ref',header->'payee_ref','instruction',to_jsonb(q),'fx',to_jsonb(f),
    'lines',(select jsonb_agg(l order by allocation_id) from instruction_lines l where instruction_id=k),
    'sources',(select jsonb_agg(s order by allocation_id,component_code='INTEREST')
               from payment_request_sources s where instruction_id=k)
   ) into strict result from payment_instructions q left join opt_api.fx_confirmations f using(instruction_id)
    where instruction_id=k;
 when 'SPLIT' then
   select jsonb_build_object(
    'algorithm','SHARE-1','decision',to_jsonb(d),'terms',to_jsonb(t),
    'members',(select jsonb_agg(s order by beneficiary_id) from beneficiary_shares s where allocation_decision_id=k),
    'periods',(select jsonb_agg(p order by beneficiary_id,obligation_id) from period_rights p where allocation_decision_id=k),
    'findings',(select jsonb_agg(f order by beneficiary_id) from beneficiary_findings f where allocation_decision_id=k),
    'evidence',(select jsonb_agg(evidence_id order by evidence_id) from allocation_evidence where allocation_decision_id=k)
   ) into strict result from allocation_decisions d left join allocation_terms t using(allocation_decision_id)
    where allocation_decision_id=k;
--@if loss
-- BEGIN LOSS18
   result:=result||jsonb_build_object(
    'priority',(select jsonb_agg(p order by interest_id) from priority_settlements p where allocation_decision_id=k),
    'mortgages',(select jsonb_agg(m order by interest_id) from mortgage_findings m where allocation_decision_id=k));
-- END LOSS18
--@end
--@if reserves
-- BEGIN RES21
 when 'RESERVE' then
   select jsonb_build_object('algorithm','RESERVE-FX-1','batch',to_jsonb(b),
    'amounts',(select jsonb_agg(a order by posting_ref collate "C") from claim.v_reserve_amounts21 a where batch_id=k),
    'quotes',(select jsonb_agg(x order by posting_ref collate "C",leg)
      from reserve_proposals p join reserve_conversions x using(posting_ref) where batch_id=k)
   ) into strict result from reserve_batches b where batch_id=k;
-- END RES21
--@end
 else raise exception 'BR84: unknown verification scope';
 end case;
 return result;
end;
$$;

create function claim.authorize84() returns trigger language plpgsql set search_path from current as $$
declare kind text:=tg_argv[0]; k uuid:=(to_jsonb(new)->>tg_argv[1])::uuid;
begin
 if current_setting('transaction_isolation')<>'serializable'
 then raise exception 'BR84: serializable submission required'; end if;
 if kind='RUN' then
   if not exists(select from claim_calculations c join calculation_rule_versions v using(rule_version_id)
      where c.run_id=k and v.artifact_ref='sha256:'||new.rule_hash)
   then raise exception 'BR84: wrong rule artifact'; end if;
   if exists(select from v_calculation_totals t where t.run_id=k and
     coalesce(t.suggested_amount,0)<>coalesce(t.line_total,0)+t.manual_total)
   then raise exception 'BR84: proposed ledger mismatch'; end if;
 elsif kind='PAYMENT' then
   perform payment.check_fx84(k);
 end if;
 perform claim.require_approval84(kind,k,claim.envelope84(kind,k,to_jsonb(new)));
 return new;
end;
$$;
create trigger verify84 before insert on run_archives for each row execute function claim.authorize84('RUN','run_id');
create trigger verify84 before insert on allocation_seals for each row execute function claim.authorize84('SPLIT','allocation_decision_id');
create trigger verify84 before insert on payment_requests for each row execute function claim.authorize84('PAYMENT','instruction_id');
--@if reserves
-- BEGIN RES21
create trigger verify84 before insert on reserve_rulings for each row when (new.approved) execute function claim.authorize84('RESERVE','batch_id');
-- END RES21
--@end
--@if payment_options
--@else
alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');
alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');
alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');
--@end
--@if benefit_checks
create table claim.benefit_checks (
 foreign key (criterion_ref,result_code) references criterion_outcomes (criterion_ref,result_code),
 check_id uuid not null default uuidv7(),
 party_id uuid not null,
 criterion_ref text not null,
 as_of_date date not null,
 result_code text not null,
 checked_at timestamptz not null,
 primary key (check_id),
 foreign key (party_id) references persons (party_id) on delete restrict,
 check (btrim(criterion_ref) <> ''),
 check (btrim(result_code) <> '')
);

create table claim.check_incidents (
 check_id uuid not null,
 incident_id uuid not null,
 primary key (check_id, incident_id),
 foreign key (check_id) references benefit_checks (check_id) on delete restrict,
 foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table claim.check_evidence (
 check_id uuid not null,
 evidence_id uuid not null,
 primary key (check_id, evidence_id),
 foreign key (check_id) references benefit_checks (check_id) on delete restrict,
 foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table adjudication.decision_checks (
 decision_id uuid not null,
 check_id uuid not null,
 basis_role text not null,
 primary key (decision_id, check_id),
 foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
 foreign key (check_id) references benefit_checks (check_id) on delete restrict,
 check (btrim(basis_role) <> ''),
 check (basis_role in ('CURRENT','PRIOR'))
);

create table entitlement.installment_checks (
 installment_id uuid not null,
 check_id uuid not null,
 primary key (installment_id, check_id),
 foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
 foreign key (check_id) references benefit_checks (check_id) on delete restrict
);

create index ix_benefit_checks_party_id on benefit_checks (party_id);

create index ix_check_incidents_incident_id on check_incidents (incident_id);

create index ix_check_evidence_evidence_id on check_evidence (evidence_id);

create index ix_decision_checks_check_id on decision_checks (check_id);

create index ix_installment_checks_check_id on installment_checks (check_id);

create function claim.benefit_check83() returns trigger language plpgsql set search_path from current as $$
declare ctx record;
begin
 if tg_table_name in ('check_evidence','check_incidents') then
  if exists(select 1 from decision_checks where check_id=new.check_id)
   or exists(select 1 from installment_checks where check_id=new.check_id)
   or (tg_table_name='check_evidence' and not exists(select 1 from benefit_checks c join evidence_records e on e.evidence_id=(to_jsonb(new)->>'evidence_id')::uuid
     where c.check_id=new.check_id and e.received_at<=c.checked_at))
  then raise exception 'L83: late or already bound evidence'; end if;
 elsif tg_table_name='decision_seals' then
  select r.*,coalesce(sp.party_id,ge.insured_id) as party_id,d.decision_code,d.decided_at into strict ctx from claim_decisions d join claim_calculations r using(run_id)
   join claim_review_units u using(review_unit_id)
   left join policy.subject_parties sp on sp.subject_id=u.subject_id
   left join adjudication.run_group_basis gb on gb.run_id=r.run_id and gb.exclusion_code is null
   left join policy.group_enrollments ge on ge.enrollment_id=gb.enrollment_id where d.decision_id=new.decision_id;
  if exists(select 1 from decision_checks b join benefit_checks c using(check_id)
    where b.decision_id=new.decision_id and (c.party_id is distinct from ctx.party_id or c.checked_at>ctx.knowledge_at or c.checked_at>ctx.decided_at
     or c.as_of_date>ctx.basis_on
     or (b.basis_role='PRIOR' and not exists(select 1 from decision_checks cur join benefit_checks newer using(check_id)
       where cur.decision_id=b.decision_id and cur.basis_role='CURRENT' and newer.criterion_ref=c.criterion_ref
        and newer.as_of_date>=c.as_of_date and newer.checked_at>c.checked_at))
     or not exists(select 1 from benefit_criteria bc where bc.rule_version_id=ctx.rule_version_id and bc.criterion_ref=c.criterion_ref)
     or not exists(select 1 from check_evidence e join run_evidence x using(evidence_id)
      where e.check_id=c.check_id and x.run_id=ctx.run_id)))
   or (ctx.decision_code in ('APPROVED','PARTIAL') and exists(select 1 from benefit_criteria q
    where q.rule_version_id=ctx.rule_version_id and q.check_scope in ('DECISION','BOTH') and
     (select count(*) from decision_checks b join benefit_checks c using(check_id)
      where b.decision_id=new.decision_id and b.basis_role='CURRENT' and c.criterion_ref=q.criterion_ref
        and c.as_of_date=ctx.basis_on)<>1))
  then raise exception 'L83: missing or inconsistent decision check'; end if;
 else
  select r.*,coalesce(sp.party_id,ge.insured_id) as party_id,a.decided_at into strict ctx from allocation_decisions a join claim_decisions d on d.decision_id=a.claim_decision_id
   join claim_calculations r using(run_id) join claim_review_units u using(review_unit_id)
   left join policy.subject_parties sp on sp.subject_id=u.subject_id
   left join adjudication.run_group_basis gb on gb.run_id=r.run_id and gb.exclusion_code is null
   left join policy.group_enrollments ge on ge.enrollment_id=gb.enrollment_id
   where a.allocation_decision_id=new.allocation_decision_id;
  if exists(select 1 from awarded_benefits b join benefit_installments i using(benefit_id)
    join installment_checks l using(installment_id) join benefit_checks c using(check_id)
    where b.allocation_decision_id=new.allocation_decision_id and (c.party_id is distinct from ctx.party_id or c.as_of_date<>i.entitlement_on
      or c.checked_at>ctx.decided_at or not exists(select 1 from benefit_criteria bc where bc.rule_version_id=ctx.rule_version_id and bc.criterion_ref=c.criterion_ref)
      or not exists(select 1 from check_evidence e where e.check_id=c.check_id)))
   or exists(select 1 from awarded_benefits b join benefit_installments i using(benefit_id)
    join benefit_criteria q on q.rule_version_id=ctx.rule_version_id and q.check_scope in ('INSTALLMENT','BOTH')
    where b.allocation_decision_id=new.allocation_decision_id and
     (select count(*) from installment_checks l join benefit_checks c using(check_id)
      where l.installment_id=i.installment_id and c.criterion_ref=q.criterion_ref)<>1)
  then raise exception 'L83: missing or inconsistent installment check'; end if;
 end if;
 return new;
end;
$$;
create trigger benefit_check83 before insert on check_evidence for each row execute function claim.benefit_check83();
create trigger benefit_check83 before insert on decision_seals for each row execute function claim.benefit_check83();
create trigger benefit_check83 before insert on allocation_seals for each row execute function claim.benefit_check83();

create trigger benefit_check83 before insert on check_incidents for each row execute function claim.benefit_check83();
create trigger freeze83 before insert on decision_checks for each row execute function freeze_decision_set();
create trigger freeze83 before insert on installment_checks for each row execute function freeze_decision_set();
do $checks$
declare rel regclass;
begin
 foreach rel in array array['claim.benefit_checks'::regclass,'claim.check_evidence'::regclass,
 'claim.check_incidents'::regclass,'adjudication.decision_checks'::regclass,'entitlement.installment_checks'::regclass]
 loop
  execute format('create trigger write83 before update or delete on %s for each row execute function enforce_row_write_mode(''APPEND'')',rel);
  execute format('create trigger serial83 before insert on %s for each row execute function require_serializable()',rel);
  execute format('create trigger immutable83 before truncate on %s for each statement execute function claim.deny_truncate80()',rel);
 end loop;
end;
$checks$;
--@else
alter table product.benefit_criteria add check (check_scope='NONE');
--@end
set local search_path = public, pg_temp;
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
create function claim.capabilities_v1() returns text[] language sql immutable as $$ select array[@capabilities]::text[] $$;
--@links 'policy_admin.term','finance.recovered'
--@include domains/shared/events.sql
create view claim.to_finance as select topic,object_id,revision,event_id,
                    body as body from claim.outbox where topic in ('adjustment','principal');
create view claim.to_reinsurance as select topic,object_id,revision,event_id,
                    body as body from claim.outbox where topic in ('request');
do $routes$ begin
if to_regrole('relay_finance_claim') is not null then
             grant usage on schema claim to relay_finance_claim;
             grant execute on function claim.deliver(text,text,uuid,integer,uuid,jsonb) to relay_finance_claim; end if;
if to_regrole('relay_policy_admin_claim') is not null then
             grant usage on schema claim to relay_policy_admin_claim;
             grant execute on function claim.deliver(text,text,uuid,integer,uuid,jsonb) to relay_policy_admin_claim; end if;
if to_regrole('relay_claim_finance') is not null then
             grant usage on schema claim to relay_claim_finance;
             grant select on claim.to_finance to relay_claim_finance; end if;
if to_regrole('relay_claim_reinsurance') is not null then
             grant usage on schema claim to relay_claim_reinsurance;
             grant select on claim.to_reinsurance to relay_claim_reinsurance; end if;
end; $routes$;
--@include domains/shared/deductible_options.sql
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
  select to_jsonb(q) into extra from adjudication.rule_conclusions q where q.run_id=k and q.outcome in ('DENIED','PARTIAL');
  if found then packet:=packet||jsonb_build_object('conclusion',extra); end if;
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
      where q.run_id=d.run_id and q.outcome='DENIED' and q.reason_code=d.reason_code
      and (case when l.standing='ACTIVE' then q.reason_code not in ('LAPSED','CANCELLED','SURRENDERED')
                else q.reason_code=l.standing end))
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
--@include domains/shared/history.sql
-- One independent login per enabled scope. No table or partner DB privileges.
do $grants$
declare who text;
begin
 foreach who in array array['claims_release_verifier','claims_run_verifier',
    'claims_split_verifier','claims_reserve_verifier','claims_payment_verifier']
 loop
   if to_regrole(who) is not null then
     execute format('grant usage on schema claim to %I',who);
     execute format('grant execute on function claim.approve84(text,uuid,jsonb) to %I',who);
   end if;
 end loop;
end;
$grants$;
commit;
