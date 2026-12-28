begin;
create schema catalog;
set local search_path=catalog,pg_temp;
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
  fact_scheme text check (fact_scheme ~ '^[^[:space:]]+$'),
  fact_version text check (fact_version ~ '^[^[:space:]]+$'),
  fact_code text check (fact_code ~ '^[^[:space:]]+$'),
  is_cause boolean not null default false check (not is_cause or fact_code is not null),
  primary key (rule_version_id, entity_name),
  unique (rule_version_id,fact_scheme,fact_version,fact_code),
  check ((num_nonnulls(fact_scheme,fact_version,fact_code)=0 and left(entity_name,1)<>'@')
      or (num_nonnulls(fact_scheme,fact_version,fact_code)=3 and entity_name ~ '^@[^[:space:]]+$')),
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
--@include domains/shared/deductible_options.sql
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
create schema rules;

create table rules.model_versions (
  model_id uuid not null default uuidv7(),
  model_code text not null check (btrim(model_code) <> ''),
  version_code text not null check (btrim(version_code) <> ''),
  language_version text not null check (btrim(language_version) <> ''),
  primary key (model_id),
  unique (model_code, version_code)
);

create table rules.nodes (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id) references rules.model_versions (model_id) on delete restrict
);

create table rules.input_nodes (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  source_code text not null check (btrim(source_code) <> ''),
  data_type text not null check (btrim(data_type) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (data_type in ('NUMBER','MONEY','DATE','BOOLEAN','CODE','DATE_SET','INSTANT','ROWS','BENEFIT_ROWS'))
);

create table rules.benefit_inputs (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  benefit_scheme text not null check (benefit_scheme ~ '^[^[:space:]]+$'),
  benefit_version text not null check (benefit_version ~ '^[^[:space:]]+$'),
  benefit_code text not null check (benefit_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  provision_ref text not null check (btrim(provision_ref) <> ''),
  primary key (model_id, node_code, benefit_scheme, benefit_version, benefit_code, provision_ref),
  foreign key (model_id, node_code) references rules.input_nodes (model_id, node_code) on delete restrict,
  foreign key (benefit_scheme, benefit_version, benefit_code) references catalog.benefit_types (benefit_scheme, benefit_version, benefit_code) on delete restrict
);

create table rules.constants (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  data_type text not null check (btrim(data_type) <> ''),
  literal text not null check (btrim(literal) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (data_type in ('NUMBER','MONEY','DATE','BOOLEAN','CODE'))
);

create table rules.operations (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  operator_code text not null check (btrim(operator_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict
);

create table rules.arguments (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  position_no integer not null check (position_no>0),
  operand_code text not null check (btrim(operand_code) <> ''),
  primary key (model_id, node_code, position_no),
  foreign key (model_id, node_code) references rules.operations (model_id, node_code) on delete restrict,
  foreign key (model_id, operand_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>operand_code)
);

create table rules.decision_tables (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  hit_policy text not null check (btrim(hit_policy) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (hit_policy in ('FIRST','UNIQUE'))
);

create table rules.decision_rows (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  row_no integer not null check (row_no>0),
  condition_code text not null check (btrim(condition_code) <> ''),
  result_code text not null check (btrim(result_code) <> ''),
  primary key (model_id, node_code, row_no),
  foreign key (model_id, node_code) references rules.decision_tables (model_id, node_code) on delete restrict,
  foreign key (model_id, condition_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (model_id, result_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>condition_code and node_code<>result_code)
);

create table rules.outputs (
  model_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  node_code text not null check (btrim(node_code) <> ''),
  primary key (model_id, output_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict
);

create table rules.bindings (
  model_id uuid not null,
  rule_version_id uuid not null,
  primary key (rule_version_id),
  foreign key (model_id) references rules.model_versions (model_id) on delete restrict,
  foreign key (rule_version_id) references catalog.benefit_rules (rule_version_id) on delete restrict
);

create table rules.row_fields (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  input_code text not null check (btrim(input_code) <> ''),
  field_code text not null check (btrim(field_code) <> ''),
  data_type text not null check (btrim(data_type) <> ''),
  primary key (model_id, node_code),
  unique (model_id, input_code, field_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (model_id, input_code) references rules.input_nodes (model_id, node_code) on delete restrict,
  check (data_type in ('MONEY','NUMBER','CODE','DATE','INSTANT','BOOLEAN'))
);

create table rules.model_calls (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  callee_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (callee_id, output_code) references rules.outputs (model_id, output_code) on delete restrict,
  check (model_id<>callee_id)
);

create table rules.call_arguments (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  parameter_code text not null check (btrim(parameter_code) <> ''),
  argument_code text not null check (btrim(argument_code) <> ''),
  primary key (model_id, node_code, parameter_code),
  foreign key (model_id, node_code) references rules.model_calls (model_id, node_code) on delete restrict,
  foreign key (model_id, argument_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>argument_code)
);

create table rules.output_overrides (
  model_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  modifier_id uuid not null,
  priority_no integer not null check (priority_no>0),
  replacement_code text not null check (btrim(replacement_code) <> ''),
  primary key (model_id, output_code, modifier_id),
  unique (model_id, output_code, priority_no),
  foreign key (model_id, output_code) references rules.outputs (model_id, output_code) on delete restrict,
  foreign key (modifier_id) references catalog.clause_versions (clause_version_id) on delete restrict,
  foreign key (model_id, replacement_code) references rules.nodes (model_id, node_code) on delete restrict
);
-- BR-85. One local snapshot per released benefit, including shared callees.
create table rules.release_manifests (
 rule_version_id uuid not null references rules.bindings(rule_version_id),
 source_sha256 text not null check (source_sha256 ~ '^[0-9a-f]{64}$'),
 artifact_ref text not null,
 primary key (rule_version_id)
);
create table rules.released_models (
 rule_version_id uuid not null references rules.release_manifests(rule_version_id),
 model_id uuid not null references rules.model_versions(model_id),
 primary key (rule_version_id,model_id)
);
create index released_models85 on rules.released_models(model_id);

create function rules.protect85() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op='INSERT' and tg_table_name in ('release_manifests','released_models') and
    current_user=pg_get_userbyid((select relowner from pg_class where oid=tg_relid))
    and pg_trigger_depth()>1 then return new; end if;
 if tg_op='TRUNCATE' or tg_table_name in ('release_manifests','released_models') then
   raise exception 'BR85: immutable manifest or forbidden truncate';
 end if;
 if current_setting('transaction_isolation')<>'serializable' then
   raise exception 'BR85: serializable model write required';
 end if;
 if tg_table_name='bindings' then
   if exists(select from catalog.rule_release_events
     where rule_version_id in (old.rule_version_id,new.rule_version_id)) then
     raise exception 'BR85: released binding';
   end if;
 elsif exists(select from rules.released_models
     where model_id in (old.model_id,new.model_id)) then
   raise exception 'BR85: released model';
 end if;
 return case when tg_op='DELETE' then old else new end;
end;
$$;

do $models$
declare rel regclass;
begin
 for rel in select oid from pg_catalog.pg_class
   where relnamespace='rules'::regnamespace and relkind='r'
 loop
   execute format('create trigger no_truncate85 before truncate on %s for each statement execute function rules.protect85()',rel);
   execute format('create trigger protect85 before %s on %s for each row execute function rules.protect85()',
     'insert or update or delete', rel);
 end loop;
end;
$models$;

-- UNION (not UNION ALL) bounds reachability even on cyclic drafts.
create function rules.closure85(root_id uuid) returns uuid[]
language plpgsql set search_path=pg_catalog as $$
declare ids uuid[];
begin
 with recursive calls(src,dst) as (
   select root_id,root_id
   union
   select c.model_id,c.callee_id from calls p join rules.model_calls c on c.model_id=p.dst
 )
 select array_agg(distinct dst order by dst) into ids from calls;
 if exists(
   with recursive paths(src,dst) as (
     select model_id,callee_id from rules.model_calls where model_id=any(ids)
     union
     select p.src,c.callee_id from paths p join rules.model_calls c on c.model_id=p.dst
   ) select from paths where src=dst
 ) then raise exception 'BR85: model cycle'; end if;
 if exists(
   with recursive edges(m,src,dst) as (
     select model_id,node_code,operand_code from rules.arguments where model_id=any(ids)
     union all select model_id,node_code,condition_code from rules.decision_rows where model_id=any(ids)
     union all select model_id,node_code,result_code from rules.decision_rows where model_id=any(ids)
     union all select model_id,node_code,argument_code from rules.call_arguments where model_id=any(ids)
     union all select model_id,node_code,input_code from rules.row_fields where model_id=any(ids)
   ), paths(m,src,dst) as (
     select * from edges
     union
     select p.m,p.src,e.dst from paths p join edges e on (e.m,e.src)=(p.m,p.dst)
   ) select from paths where src=dst
 ) then raise exception 'BR85: node cycle'; end if;
 if exists(select from rules.model_versions m where model_id=any(ids) and
    (language_version<>'CORE-2' or not exists(select from rules.outputs o where o.model_id=m.model_id)))
 or exists(
   select from rules.nodes n
   left join rules.input_nodes i using(model_id,node_code)
   left join rules.constants c using(model_id,node_code)
   left join rules.operations o using(model_id,node_code)
   left join rules.decision_tables d using(model_id,node_code)
   left join rules.row_fields f using(model_id,node_code)
   left join rules.model_calls l using(model_id,node_code)
   where n.model_id=any(ids) and num_nonnulls(i.node_code,c.node_code,o.node_code,d.node_code,f.node_code,l.node_code)<>1
 ) then raise exception 'BR85: language, output or node subtype'; end if;
 if exists(select from rules.operations o where o.model_id=any(ids) and (
    operator_code not in ('ADD','SUB','MUL','DIV','ROUND','MIN','MAX','LT','GE','EQ','CONTAINS','DAYS',
      'MONTHS','HOURS','FILTER','SUM','COUNT_DISTINCT','EXISTS','GROUP_BY','GROUP_TOTAL','WINDOW_HOURS')
    or (select array_agg(position_no order by position_no) from rules.arguments a
        where (a.model_id,a.node_code)=(o.model_id,o.node_code)) is distinct from
       case when operator_code='WINDOW_HOURS' then array[1,2,3] else array[1,2] end))
 or exists(select from rules.decision_tables d where d.model_id=any(ids) and not exists(
    select from rules.decision_rows r where (r.model_id,r.node_code)=(d.model_id,d.node_code)))
 or exists(select from rules.model_calls c where c.model_id=any(ids) and
   (select array_agg(parameter_code order by parameter_code) from rules.call_arguments a
    where (a.model_id,a.node_code)=(c.model_id,c.node_code)) is distinct from
   (select array_agg(node_code order by node_code) from rules.input_nodes i where i.model_id=c.callee_id))
 or exists(select from rules.input_nodes i where i.model_id=any(ids) and
    (i.data_type='BENEFIT_ROWS')<>exists(select from rules.benefit_inputs b
     where (b.model_id,b.node_code)=(i.model_id,i.node_code)))
 or exists(select from rules.row_fields f join rules.input_nodes i on (i.model_id,i.node_code)=(f.model_id,f.input_code)
    where f.model_id=any(ids) and i.data_type not in ('ROWS','BENEFIT_ROWS'))
 or exists(select from rules.constants c where c.model_id=any(ids) and (
   (data_type in ('MONEY','NUMBER') and literal !~ '^[+-]?[0-9]+([.][0-9]+)?$')
   or (data_type='CODE' and literal collate "C" !~ '^[A-Za-z0-9][A-Za-z0-9._:/+-]*$')
   or (data_type='BOOLEAN' and literal not in ('true','false'))
   or (data_type='DATE' and (literal !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or not pg_input_is_valid(literal,'date')))))
 then raise exception 'BR85: invalid expression or parameter contract'; end if;
 return ids;
end;
$$;

-- Preview for the approval service. Recompute against the committing transaction.
create function rules.proposal85(k uuid,proof uuid,actor text) returns jsonb
language plpgsql set search_path=pg_catalog set timezone='UTC' set datestyle='ISO, YMD' as $$
declare root_id uuid; ids uuid[]; tab text; rows_json jsonb; source_doc jsonb; package jsonb;
begin
 select model_id into root_id from rules.bindings where rule_version_id=k;
 if not found then raise exception 'BR85: missing benefit model binding'; end if;
 if exists(select from catalog.rule_benefit_inputs i
   where i.rule_version_id=k and i.criterion_ref is not null and not exists(
    select from catalog.criterion_outcomes o where o.criterion_ref=i.criterion_ref))
 then raise exception 'BR86: empty input vocabulary'; end if;
 if exists(select from catalog.award_requirements a where a.rule_version_id=k and a.death_basis='ACCIDENTAL')
    and not exists(select from catalog.rule_fact_inputs q where q.rule_version_id=k and q.is_cause)
 then raise exception 'Accidental death requires a declared cause input'; end if;
 ids:=rules.closure85(root_id);
 source_doc:=jsonb_build_object('root',root_id,'format','CORE-2/PG18-v2');
 foreach tab in array array['model_versions','nodes','input_nodes','benefit_inputs','constants','operations',
   'arguments','decision_tables','decision_rows','outputs','row_fields','model_calls','call_arguments','output_overrides']
 loop
   execute format('select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text collate "C")
                   from rules.%I t where model_id=any($1)',tab) into rows_json using ids;
   source_doc:=source_doc||jsonb_build_object(tab,rows_json);
 end loop;
 package:=jsonb_build_object('rule',k,'evidence',proof,'publisher',actor,'models',ids,
   'source_sha256',encode(sha256(convert_to(source_doc::text,'UTF8')),'hex'),
   'artifact_ref',(select artifact_ref from catalog.calculation_rule_versions where rule_version_id=k),
   'outcomes',(select jsonb_agg(o order by o.criterion_ref collate "C",o.result_code collate "C")
      from catalog.benefit_criteria b join catalog.criterion_outcomes o using(criterion_ref) where b.rule_version_id=k));
 foreach tab in array array['catalog.calculation_rule_versions','catalog.benefit_rules','catalog.award_requirements',
   'catalog.rule_benefit_inputs','catalog.benefit_criteria','catalog.rule_modifiers','catalog.benefit_coordination_rules',
   'catalog.required_reviews','catalog.rule_fact_inputs','catalog.pc_rule_requirements','catalog.mortgage_rules',
   'catalog.deductible_options','catalog.deductible_sections']
 loop
   if to_regclass(tab) is not null then
     execute format('select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text collate "C")
                     from %s t where rule_version_id=$1',to_regclass(tab)) into rows_json using k;
     package:=package||jsonb_build_object(tab,rows_json);
   end if;
 end loop;
 return package;
end;
$$;

-- Only the release trigger writes the manifest and its normalized dependencies.
create function rules.publish85() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare packet jsonb;
begin
 if new.event_kind<>'PUBLISH' or not exists(
   select from catalog.benefit_rules where rule_version_id=new.rule_version_id) then return new; end if;
 packet:=rules.proposal85(new.rule_version_id,new.evidence_id,new.actor_ref);
 perform catalog.require_approval84('RELEASE',new.rule_version_id,packet);
 insert into rules.release_manifests(rule_version_id,source_sha256,artifact_ref)
 values(new.rule_version_id,packet->>'source_sha256',packet->>'artifact_ref');
 insert into rules.released_models(rule_version_id,model_id)
 select new.rule_version_id,m::uuid from jsonb_array_elements_text(packet->'models') m;
 return new;
end;
$$;
revoke all on function rules.publish85() from public;
create trigger release85 after insert on catalog.rule_release_events for each row execute function rules.publish85();
-- The publisher has its own verifier and a durable, transaction-local outbox.
do $access$
begin
 if to_regrole('catalog_release_verifier') is not null then
   grant usage on schema catalog to catalog_release_verifier;
   grant execute on function catalog.approve84(text,uuid,jsonb) to catalog_release_verifier;
 end if;
end;
$access$;

create table catalog.deliveries (
 object_id uuid not null,
 revision bigint not null check (revision in (1,2)),
 payload jsonb not null,
 primary key(object_id,revision)
);
create view catalog.outgoing as select object_id,revision,payload from catalog.deliveries;

create function catalog.sealed() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 raise exception 'Immutable catalog entry';
end;
$$;
do $immutable$
declare t regclass;
begin
 for t in select oid::regclass from pg_class
          where relnamespace='catalog'::regnamespace and relkind='r'
 loop
  execute format('create trigger sealed before update or delete or truncate on %s
                  for each statement execute function catalog.sealed()',t);
 end loop;
end;
$immutable$;

create function catalog.capture_v1() returns trigger language plpgsql security definer
 set search_path=pg_catalog set timezone='UTC' set datestyle='ISO, YMD' as $$
declare k uuid:=new.rule_version_id; packet jsonb; related uuid[]; header jsonb;
begin
 header:=jsonb_build_object('event',new.event_kind,'rule',k,'publisher',new.actor_ref,
                            'evidence',new.evidence_id,'event_id',uuidv7());
 if new.event_kind='WITHDRAW' then
  if not exists(select from catalog.deliveries where object_id=k and revision=1)
  then raise exception 'No publication to withdraw'; end if;
  insert into catalog.deliveries values(k,2,header);
  return new;
 end if;
 if exists(select from catalog.benefit_rules where rule_version_id=k) then
  -- release85 has already checked the graph and the independent source approval.
  packet:=rules.proposal85(k,new.evidence_id,new.actor_ref);
  select array_agg(id) into related from (
    select clause_version_id as id from catalog.benefit_rules where rule_version_id=k
    union select modifier_clause_version_id from catalog.rule_modifiers where rule_version_id=k
  ) refs;
  packet:=packet||jsonb_build_object(
   'benefit_types',(select jsonb_agg(t) from catalog.benefit_types t join catalog.benefit_rules b
       using(benefit_scheme,benefit_version,benefit_code) where b.rule_version_id=k),
   'clauses',(select jsonb_agg(t order by clause_id) from catalog.clauses t
       where clause_id in (select clause_id from catalog.clause_versions where clause_version_id=any(related))),
   'clause_versions',(select jsonb_agg(t order by clause_version_id) from catalog.clause_versions t
       where clause_version_id=any(related)),
   'clause_benefits',(select jsonb_agg(t) from catalog.clause_benefits t join catalog.benefit_rules b
       using(clause_version_id,benefit_scheme,benefit_version,benefit_code) where b.rule_version_id=k));
 else
  -- An interest-only rule carries no benefit model.
  packet:=jsonb_build_object('catalog.calculation_rule_versions',
     (select jsonb_agg(t) from catalog.calculation_rule_versions t where rule_version_id=k),
     'catalog.required_reviews',(select jsonb_agg(t order by stage_code) from catalog.required_reviews t
      where rule_version_id=k),
     'catalog.mortgage_rules',(select jsonb_agg(t) from catalog.mortgage_rules t where rule_version_id=k));
 end if;
 insert into catalog.deliveries values(k,1,header||jsonb_build_object('package',packet));
 return new;
end;
$$;
revoke all on function catalog.capture_v1() from public;
create trigger ship_v1 after insert on catalog.rule_release_events
 for each row execute function catalog.capture_v1();

-- Emit a fixed product contract. JSONB bytes are pinned at publication.
create function catalog.offer_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare contract jsonb:=new.payload#>'{package,catalog.calculation_rule_versions,0}';
begin
 insert into catalog.outbox(topic,object_id,revision,body)
 values('offer',new.object_id,new.revision,jsonb_build_object(
 'state',new.payload->>'event','product',new.payload#>>'{package,catalog.benefit_rules,0,product_ref}',
 'from',coalesce(contract->'valid_from',to_jsonb((clock_timestamp() at time zone 'UTC')::date)),'until',contract->'valid_until',
 'options',coalesce(nullif(new.payload#>'{package,catalog.deductible_options}','null'),'[]'::jsonb),
 'programs',coalesce(nullif(new.payload#>'{package,catalog.deductible_sections}','null'),'[]'::jsonb),
 'unit_price',contract->'unit_price','currency',contract->'price_currency',
 'terms_hash',encode(sha256(convert_to(new.payload::text,'UTF8')),'hex')));
 return new;
end;
$$;
revoke all on function catalog.offer_v1() from public;
create trigger relay_offer after insert on catalog.deliveries for each row execute function catalog.offer_v1();
--@include domains/shared/feed.sql
--@links
--@include domains/shared/events.sql
create view catalog.to_applications as select topic,object_id,revision,event_id,
                    body as body from catalog.outbox where topic in ('offer');
create view catalog.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from catalog.outbox where topic in ('offer');
do $routes$ begin
if to_regrole('relay_catalog_applications') is not null then
             grant usage on schema catalog to relay_catalog_applications;
             grant select on catalog.to_applications to relay_catalog_applications; end if;
if to_regrole('relay_catalog_policy_admin') is not null then
             grant usage on schema catalog to relay_catalog_policy_admin;
             grant select on catalog.to_policy_admin to relay_catalog_policy_admin; end if;
end; $routes$;
--@include domains/shared/history.sql
commit;
