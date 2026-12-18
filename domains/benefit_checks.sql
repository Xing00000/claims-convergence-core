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
   left join adjudication.run_group_basis gb on gb.run_id=r.run_id and gb.exclusion_reason is null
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
   left join adjudication.run_group_basis gb on gb.run_id=r.run_id and gb.exclusion_reason is null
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
