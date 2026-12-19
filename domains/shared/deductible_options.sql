-- Product authoring and claims' typed, read-only copy have the same wire shape.
-- A program is shared by the listed sections. Exactly one option per program
-- is elected for the contract. Missing and overlapping mappings fail closed.
create table @product.deductible_sections (
 rule_version_id uuid references @product.benefit_rules(rule_version_id),
 section_code text check(btrim(section_code)<>''),
 program text not null check(btrim(program)<>''),
 section_rank integer not null check(section_rank>0),
 primary key(rule_version_id,section_code)
);
create table @product.deductible_options (
 rule_version_id uuid references @product.benefit_rules(rule_version_id),
 program text check(btrim(program)<>''),
 option_code text check(btrim(option_code)<>''),
 method text not null check(method in ('FIXED','RATE','MAX','MIN','NONE')),
 fixed_minor bigint check(fixed_minor>0),
 rate_ppm integer check(rate_ppm between 1 and 1000000),
 rate_basis text check(rate_basis in ('LOSS','SUM_INSURED','INSURED_VALUE')),
 floor_minor bigint check(floor_minor>=0),
 ceiling_minor bigint check(ceiling_minor>0 and ceiling_minor>=floor_minor),
 scope_kind text not null check(scope_kind in ('POLICY','SECTION','SUBJECT','LOCATION')),
 period_kind text not null check(period_kind in ('EVENT','POLICY_YEAR','CALENDAR_YEAR','TERM','UNIT')),
 share_ppm integer not null default 1000000 check(share_ppm between 1 and 1000000),
 limit_minor bigint check(limit_minor>0),
 steps text not null default 'SDL' check(steps in ('SDL','SLD','DSL','DLS','LSD','LDS')),
 minor_digits smallint not null default 2 check(minor_digits between 0 and 4),
 priority text not null check(priority in ('LOSS_FIRST','SECTION_FIRST')),
 primary key(rule_version_id,program,option_code),
 check((method in ('FIXED','MAX','MIN'))=(fixed_minor is not null)),
 check((method in ('RATE','MAX','MIN'))=(rate_ppm is not null)),
 check((rate_ppm is null)=(rate_basis is null)),
 check(rate_basis is null or rate_basis='LOSS' or scope_kind='SUBJECT'),
 check(method not in ('FIXED','NONE') or (floor_minor is null and ceiling_minor is null))
);
create trigger package85 before insert on @product.deductible_options
 for each row execute function @product.freeze_package85();
create trigger package85 before insert on @product.deductible_sections
 for each row execute function @product.freeze_package85();

create function @product.validate_deductibles() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if new.event_kind='PUBLISH' and (
   exists(select from @product.deductible_sections s where s.rule_version_id=new.rule_version_id
    and not exists(select from @product.deductible_options o
      where (o.rule_version_id,o.program)=(s.rule_version_id,s.program)))
   or exists(select from @product.deductible_options o where o.rule_version_id=new.rule_version_id
    and not exists(select from @product.deductible_sections s
      where (o.rule_version_id,o.program)=(s.rule_version_id,s.program)))
   or (select count(distinct minor_digits) from @product.deductible_options
       where rule_version_id=new.rule_version_id)>1)
 then raise exception 'Incomplete or inconsistent deductible program'; end if;
 return new;
end;
$$;
create trigger deductible_package before insert on @product.rule_release_events
 for each row execute function @product.validate_deductibles();
