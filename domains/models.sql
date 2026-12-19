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
  foreign key (benefit_scheme, benefit_version, benefit_code) references product.benefit_types (benefit_scheme, benefit_version, benefit_code) on delete restrict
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
  foreign key (rule_version_id) references product.benefit_rules (rule_version_id) on delete restrict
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
  foreign key (modifier_id) references product.clause_versions (clause_version_id) on delete restrict,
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
   if exists(select from product.rule_release_events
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
 if exists(select from product.rule_benefit_inputs i
   where i.rule_version_id=k and i.criterion_ref is not null and not exists(
    select from product.criterion_outcomes o where o.criterion_ref=i.criterion_ref))
 then raise exception 'BR86: empty input vocabulary'; end if;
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
   'artifact_ref',(select artifact_ref from product.calculation_rule_versions where rule_version_id=k),
   'outcomes',(select jsonb_agg(o order by o.criterion_ref collate "C",o.result_code collate "C")
      from product.benefit_criteria b join product.criterion_outcomes o using(criterion_ref) where b.rule_version_id=k));
 foreach tab in array array['product.calculation_rule_versions','product.benefit_rules','product.award_requirements',
   'product.rule_benefit_inputs','product.benefit_criteria','product.rule_modifiers','product.benefit_coordination_rules',
   'product.required_reviews','product.rule_fact_inputs','product.pc_rule_requirements','liability.mortgage_rules',
   'product.deductible_options','product.deductible_sections']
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
   select from product.benefit_rules where rule_version_id=new.rule_version_id) then return new; end if;
 packet:=rules.proposal85(new.rule_version_id,new.evidence_id,new.actor_ref);
 perform claim.require_approval84('RELEASE',new.rule_version_id,packet);
 insert into rules.release_manifests(rule_version_id,source_sha256,artifact_ref)
 values(new.rule_version_id,packet->>'source_sha256',packet->>'artifact_ref');
 insert into rules.released_models(rule_version_id,model_id)
 select new.rule_version_id,m::uuid from jsonb_array_elements_text(packet->'models') m;
 return new;
end;
$$;
revoke all on function rules.publish85() from public;
create trigger release85 after insert on product.rule_release_events for each row execute function rules.publish85();
