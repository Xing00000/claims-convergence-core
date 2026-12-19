create table catalog.evidence_records (evidence_id uuid primary key);
create table catalog.benefit_types (
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 benefit_name text not null,
 primary key (benefit_scheme, benefit_version, benefit_code),
 check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(benefit_name) <> '')
);
create table catalog.clauses (
 clause_id uuid not null default uuidv7(),
 clause_scheme text not null check (clause_scheme ~ '^[^[:space:]]+$'),
 clause_code text not null check (clause_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 clause_name text not null check (btrim(clause_name)<>''),
 primary key (clause_id),
 unique (clause_scheme, clause_code)
);
create table catalog.clause_versions (
 clause_version_id uuid not null default uuidv7(),
 clause_id uuid not null,
 version_code text not null check (btrim(version_code)<>''),
 document_id uuid not null,
 primary key (clause_version_id),
 unique (clause_id,version_code),
 foreign key (clause_id) references clauses (clause_id),
 foreign key (document_id) references evidence_records (evidence_id)
);
create table catalog.clause_benefits (
 clause_version_id uuid not null,
 benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
 benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
 benefit_code text not null,
 primary key (clause_version_id,benefit_scheme, benefit_version, benefit_code),
 foreign key (clause_version_id) references clause_versions (clause_version_id),
 foreign key (benefit_scheme, benefit_version, benefit_code) references benefit_types (benefit_scheme, benefit_version, benefit_code)
);
create table catalog.benefit_plans (
 plan_id uuid not null default uuidv7(),
 plan_scheme text not null check (plan_scheme ~ '^[^[:space:]]+$'),
 plan_code text not null check (plan_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 primary key (plan_id),
 unique (plan_scheme, plan_code)
);
create table catalog.benefit_plan_versions (
 plan_version_id uuid not null default uuidv7(),
 plan_id uuid not null,
 version_code text not null check (btrim(version_code)<>''),
 evidence_id uuid not null,
 primary key (plan_version_id),
 foreign key (plan_id) references benefit_plans (plan_id),
 foreign key (evidence_id) references evidence_records (evidence_id),
 unique (plan_id,version_code)
);
create table catalog.plan_benefit_terms (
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
create table catalog.limit_programs (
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
create table catalog.calculation_rule_versions (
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
create table catalog.benefit_rules (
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
create table catalog.rule_modifiers (
 rule_version_id uuid not null,
 modifier_clause_version_id uuid not null,
 primary key (rule_version_id,modifier_clause_version_id),
 foreign key (rule_version_id) references benefit_rules (rule_version_id),
 foreign key (modifier_clause_version_id) references clause_versions (clause_version_id)
);
create table catalog.benefit_criteria (
 rule_version_id uuid not null,
 criterion_ref text not null check (btrim(criterion_ref)<>''),
 primary key (rule_version_id,criterion_ref),
 foreign key (rule_version_id) references benefit_rules (rule_version_id),
 check_scope text not null default 'NONE' check (check_scope in ('NONE','DECISION','INSTALLMENT','BOTH'))
);
create table catalog.criterion_outcomes (
 criterion_ref text not null check (btrim(criterion_ref) <> ''),
 result_code text not null check (result_code collate "C" ~ '^[A-Za-z0-9][A-Za-z0-9._:/+-]*$'),
 result_name text not null check (result_name ~ '[^[:space:]]'),
 primary key (criterion_ref,result_code)
);
create table catalog.benefit_coordination_rules (
 rule_version_id uuid not null,
 mode_code text not null check (mode_code in ('DIFFERENCE','HIGHEST','EXCLUSIVE','TERMINATED')),
 primary key (rule_version_id),
 foreign key (rule_version_id) references benefit_rules (rule_version_id)
);
create table catalog.required_reviews (
 rule_version_id uuid not null,
 stage_code text not null,
 primary key (rule_version_id, stage_code),
 foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
 check (btrim(stage_code) <> '')
);
create table catalog.pc_rule_requirements (
 rule_version_id uuid not null,
 fact_kind text not null check (btrim(fact_kind)<>''),
 primary key (rule_version_id, fact_kind),
 foreign key (rule_version_id) references benefit_rules (rule_version_id) on delete restrict,
 check (fact_kind in ('NONE','DEMAND','NOTICE','RECEIPT','POSITION','COMPONENT','CATASTROPHE'))
);
create table catalog.rule_fact_inputs (
  rule_version_id uuid not null,
  entity_name text not null check (btrim(entity_name)<>''),
  allow_absence boolean not null,
  primary key (rule_version_id, entity_name),
  foreign key (rule_version_id) references benefit_rules (rule_version_id) on delete restrict
);
create table catalog.award_requirements (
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
create table catalog.mortgage_rules (
  rule_version_id uuid not null,
  zone_name text not null check (btrim(zone_name)<>''),
  cure_days integer not null,
  proof_days integer not null,
  primary key (rule_version_id),
  foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
  check (cure_days>0 and proof_days>0)
);
create table catalog.rule_release_events (
  rule_version_id uuid not null,
  event_kind text not null check (btrim(event_kind) <> ''),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  actor_ref text not null check (btrim(actor_ref) <> ''),
  evidence_id uuid not null,
  primary key (rule_version_id, event_kind),
  unique (rule_version_id, recorded_at),
  foreign key (rule_version_id) references catalog.calculation_rule_versions (rule_version_id) on delete restrict,
  foreign key (evidence_id) references catalog.evidence_records (evidence_id) on delete restrict,
  check (event_kind in ('PUBLISH','WITHDRAW'))
);
create table catalog.rule_benefit_inputs (
  rule_version_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  source_kind text not null check (btrim(source_kind) <> ''),
  criterion_ref text,
  allow_empty boolean not null,
  primary key (rule_version_id, input_code),
  foreign key (rule_version_id) references catalog.benefit_rules (rule_version_id) on delete restrict,
  check (source_kind in ('DECISION','COVERED','RECEIPT','ADVANCE','OTHER','AMOUNT','FACT','HOLD','POSTING')),
  foreign key (rule_version_id,criterion_ref) references catalog.benefit_criteria (rule_version_id,criterion_ref) on delete restrict
);
create function catalog.freeze_package85() returns trigger
language plpgsql set search_path = pg_catalog as $$
begin
 if current_setting('transaction_isolation') <> 'serializable' then
   raise exception 'BR85: serializable rule write required';
 end if;
 if tg_table_name='rule_release_events' then return new; end if;
 if tg_table_name='criterion_outcomes' then
   if exists(select from catalog.benefit_criteria b join catalog.rule_release_events e using(rule_version_id)
             where b.criterion_ref=new.criterion_ref) then
     raise exception 'BR85: released criterion';
   end if;
 elsif exists(select from catalog.rule_release_events where rule_version_id=new.rule_version_id) then
   raise exception 'BR85: released product package';
 end if;
 return new;
end;
$$;

do $package$
declare rel regclass;
begin
 foreach rel in array array[
   'catalog.rule_release_events'::regclass,'catalog.benefit_rules'::regclass,
   'catalog.award_requirements'::regclass,'catalog.rule_benefit_inputs'::regclass,
   'catalog.benefit_criteria'::regclass,'catalog.criterion_outcomes'::regclass,
   'catalog.rule_modifiers'::regclass,'catalog.benefit_coordination_rules'::regclass,
   'catalog.required_reviews'::regclass,'catalog.rule_fact_inputs'::regclass,
   to_regclass('catalog.pc_rule_requirements'),to_regclass('catalog.mortgage_rules')]
 loop
   if rel is not null then
     execute format('create trigger package85 before insert on %s for each row execute function catalog.freeze_package85()',rel);
   end if;
 end loop;
end;
$package$;
--@include domains/deductible_options.sql
create function catalog.deny_truncate80() returns trigger language plpgsql set search_path from current as $$
begin
 raise exception 'CLM80: TRUNCATE forbidden on %.%',tg_table_schema,tg_table_name;
end;
$$;
create table catalog.approvals84 (
 scope_code text not null check(scope_code = 'RELEASE'),
 subject_id uuid not null,
 expected jsonb not null check(jsonb_typeof(expected)='object'),
 verified_by name not null,
 verified_at timestamptz not null,
 primary key (scope_code,subject_id)
);
create function catalog.protect_approval84() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op<>'INSERT' or session_user::text is distinct from
    'catalog_'||lower(new.scope_code collate "C")||'_verifier'
 then raise exception 'BR84: independent verifier only'; end if;
 new.verified_by:=session_user;
 new.verified_at:=clock_timestamp();
 return new;
end;
$$;
create trigger verify84 before insert or update or delete on catalog.approvals84
 for each row execute function catalog.protect_approval84();
create trigger no_truncate84 before truncate on catalog.approvals84
 for each statement execute function catalog.deny_truncate80();

-- The verifier can retry the exact same envelope. Conflicting content fails closed.
create function catalog.approve84(scope_name text, subject uuid, payload jsonb) returns void
language plpgsql security definer set search_path=pg_catalog as $$
begin
 insert into catalog.approvals84(scope_code,subject_id,expected) values(scope_name,subject,payload)
 on conflict(scope_code,subject_id) do nothing;
 if not found and not exists(select from catalog.approvals84 where scope_code=scope_name
     and subject_id=subject and expected=payload)
 then raise exception 'BR84: conflicting approval'; end if;
end;
$$;
revoke all on function catalog.approve84(text,uuid,jsonb) from public;
create function catalog.require_approval84(scope_name text,subject uuid,actual jsonb) returns void
language plpgsql security definer set search_path=pg_catalog as $$
begin
 if not exists(select from catalog.approvals84 where scope_code=scope_name and subject_id=subject
   and verified_by<>session_user and expected=actual)
 then raise exception 'BR84: missing or mismatched % approval',scope_name; end if;
end;
$$;
--@include domains/models.sql
