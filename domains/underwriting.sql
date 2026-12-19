begin;
create schema underwriting;
set local search_path=underwriting,pg_temp;
--@include domains/shared/deductible_contract.sql
create table underwriting.decisions (
 application_id uuid primary key,
 accepted boolean not null,
 evidence_id uuid not null,
 decided_on date not null
);

create table underwriting.assessments (
 application_id uuid, coverage_id uuid, subject_id uuid, starts date,
 evidence_id uuid not null, risk_class text not null check(risk_class in ('STANDARD','REFER','DECLINE')),
 assessed_on date not null check(isfinite(assessed_on)),
 primary key(application_id,coverage_id,subject_id,starts)
);
create table underwriting.reviews (
 application_id uuid, coverage_id uuid, subject_id uuid, starts date,
 accepted boolean not null, reviewed_on date not null check(isfinite(reviewed_on)),
 reason_code text not null,
 check ((accepted and reason_code in ('RISK_VERIFIED','ADDITIONAL_EVIDENCE','TERMS_ADJUSTED'))
     or (not accepted and reason_code in ('RISK_EXCEEDED','INSUFFICIENT_EVIDENCE','INELIGIBLE'))),
 reviewer name not null default session_user,
 primary key(application_id,coverage_id,subject_id,starts),
 foreign key(application_id,coverage_id,subject_id,starts) references underwriting.assessments
);
create table underwriting.deductible_acceptances (
 application_id uuid, program text, option_code text not null, evidence_id uuid not null,
 primary key(application_id,program)
);
create function underwriting.assess_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare doc jsonb:=underwriting.fact('applications','submitted',new.application_id);
begin
 if current_setting('transaction_isolation')<>'serializable'
   or exists(select from underwriting.decisions where application_id=new.application_id)
 then raise exception 'Closed or non-serializable assessment'; end if;
 if tg_table_name='deductible_acceptances' then
  if doc->'choices'->>new.program is distinct from new.option_code
  then raise exception 'Unrequested deductible'; end if;
 elsif tg_table_name='reviews' then
  if session_user<>'underwriting_reviewer' or not exists(select from underwriting.assessments a
    where (a.application_id,a.coverage_id,a.subject_id,a.starts)=(new.application_id,new.coverage_id,new.subject_id,new.starts)
    and a.risk_class='REFER' and a.assessed_on<=new.reviewed_on)
  then raise exception 'Independent referral required'; end if;
  new.reviewer:=session_user;
 elsif new.assessed_on not between (doc#>>'{proposal,applied_on}')::date and (doc#>>'{quote,expires}')::date
   or not exists(select from jsonb_array_elements(doc->'schedule') b
       where ((b->>'subject_id')::uuid,(b->>'coverage_id')::uuid,(b->>'starts')::date)=
       (new.subject_id,new.coverage_id,new.starts))
 then raise exception 'Unknown exposure or assessment date'; end if;
 return new;
end;
$$;
create trigger assess before insert on underwriting.assessments for each row execute function underwriting.assess_v1();
create trigger assess before insert on underwriting.deductible_acceptances for each row execute function underwriting.assess_v1();
create trigger assess before insert on underwriting.reviews for each row execute function underwriting.assess_v1();
do $review$
begin
 if to_regrole('underwriting_reviewer') is not null then
  grant usage on schema underwriting to underwriting_reviewer;
  grant insert on underwriting.reviews to underwriting_reviewer;
 end if;
end;
$review$;
create function underwriting.decide_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare doc jsonb:=underwriting.fact('applications','submitted',new.application_id);
begin
 if current_setting('transaction_isolation')<>'serializable'
    or new.decided_on not between (doc#>>'{proposal,applied_on}')::date and (doc#>>'{quote,expires}')::date
    or (select count(*) from underwriting.assessments where application_id=new.application_id)<>jsonb_array_length(doc->'schedule')
    or exists(select from underwriting.assessments a left join underwriting.reviews r
     using(application_id,coverage_id,subject_id,starts) where a.application_id=new.application_id and
        (a.assessed_on>new.decided_on or (a.risk_class='REFER' and (r.accepted is null or r.reviewed_on>new.decided_on))
        or (new.accepted and (a.risk_class='DECLINE' or r.accepted=false))))
 then raise exception 'Incomplete, declined or unreviewed exposure'; end if;
 if new.accepted and (not underwriting.valid_selection(doc->'options',doc->'programs',doc->'choices',doc->'schedule')
    or doc->'choices' is distinct from (select coalesce(jsonb_object_agg(program,option_code),'{}')
          from underwriting.deductible_acceptances where application_id=new.application_id))
 then raise exception 'Incomplete deductible underwriting'; end if;
 insert into underwriting.outbox(topic,object_id,revision,body) values('ruling',new.application_id,1,
   to_jsonb(new)||jsonb_build_object('proposal_hash',encode(sha256(convert_to(doc::text,'UTF8')),'hex'),
    'premium',doc#>'{quote,premium}','currency',doc#>'{quote,currency}','expires',doc#>'{quote,expires}'));
 return new;
end;
$$;
revoke all on function underwriting.assess_v1(),underwriting.decide_v1() from public;
create trigger decide after insert on underwriting.decisions for each row execute function underwriting.decide_v1();

-- A change is a new underwriting decision on a specific, immutable proposal.
create table underwriting.amendment_decisions (
 change_id uuid primary key, accepted boolean not null, evidence_id uuid not null,
 decided_on date not null check(isfinite(decided_on))
);
create function underwriting.amend() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare doc jsonb:=underwriting.fact('endorsements','proposed',new.change_id);
begin
 if current_setting('transaction_isolation')<>'serializable'
   or session_user<>'underwriting_reviewer' or (new.decided_on >= (doc->>'from')::date) is not true
   or (doc->>'change_id')::uuid is distinct from new.change_id
   or doc->>'operation' is distinct from 'AMEND' or doc->>'program' is null
   or doc#>>'{option,option_code}' is distinct from doc->>'option_code'
   or doc#>>'{option,program}' is distinct from doc->>'program'
 then raise exception 'Invalid deductible reassessment'; end if;
 insert into underwriting.outbox(topic,object_id,revision,body)
 values('amended',new.change_id,1,to_jsonb(new)||jsonb_build_object('proposal',doc));
 return new;
end;
$$;
create trigger reassess after insert on underwriting.amendment_decisions
 for each row execute function underwriting.amend();
revoke all on function underwriting.amend() from public;
do $uw$
begin
 if to_regrole('underwriting_reviewer') is not null then
  grant insert on underwriting.amendment_decisions to underwriting_reviewer;
 end if;
end;
$uw$;
--@include domains/shared/immutable.sql
--@links 'applications.submitted','endorsements.proposed'
--@include domains/shared/events.sql
create view underwriting.to_billing as select topic,object_id,revision,event_id,
                    body as body from underwriting.outbox where topic in ('ruling');
create view underwriting.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from underwriting.outbox where topic in ('ruling','amended');
create view underwriting.to_endorsements as select topic,object_id,revision,event_id,
                    body as body from underwriting.outbox where topic in ('amended');
do $routes$ begin
if to_regrole('relay_applications_underwriting') is not null then
             grant usage on schema underwriting to relay_applications_underwriting;
             grant execute on function underwriting.deliver(text,text,uuid,integer,uuid,jsonb) to relay_applications_underwriting; end if;
if to_regrole('relay_endorsements_underwriting') is not null then
             grant usage on schema underwriting to relay_endorsements_underwriting;
             grant execute on function underwriting.deliver(text,text,uuid,integer,uuid,jsonb) to relay_endorsements_underwriting; end if;
if to_regrole('relay_underwriting_billing') is not null then
             grant usage on schema underwriting to relay_underwriting_billing;
             grant select on underwriting.to_billing to relay_underwriting_billing; end if;
if to_regrole('relay_underwriting_policy_admin') is not null then
             grant usage on schema underwriting to relay_underwriting_policy_admin;
             grant select on underwriting.to_policy_admin to relay_underwriting_policy_admin; end if;
if to_regrole('relay_underwriting_endorsements') is not null then
             grant usage on schema underwriting to relay_underwriting_endorsements;
             grant select on underwriting.to_endorsements to relay_underwriting_endorsements; end if;
end; $routes$;
create view underwriting.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from underwriting.inbox_v1 where origin='applications' and topic='submitted';
         do $read$ begin if to_regrole('underwriting_service') is not null then
           grant select on underwriting.deductible_menu to underwriting_service;
         end if; end; $read$;
create view underwriting.deductible_reviews as
          select object_id,body from underwriting.inbox_v1
           where origin='endorsements' and topic='proposed';
         do $read$ begin if to_regrole('underwriting_reviewer') is not null then
            grant select on underwriting.deductible_reviews to underwriting_reviewer;
         end if; end; $read$;
--@include domains/shared/history.sql
commit;
