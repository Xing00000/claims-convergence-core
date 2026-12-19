-- A local index of immutable assertions. Keep only primary keys here, never a
-- second copy of the medical record, bank instruction or document locator.
create table @owner.fact_times (
 relation_name text not null, identity_key jsonb not null,
 valid_period daterange not null, recorded_at timestamptz not null,
 primary key(relation_name,identity_key)
);
create index by_knowledge on @owner.fact_times(relation_name,recorded_at);
create function @owner.track_time() returns trigger language plpgsql security definer
 set search_path=pg_catalog set datestyle='ISO,YMD' set timezone='UTC' as $$
declare doc jsonb; key_doc jsonb; stamp timestamptz:=clock_timestamp(); first_day date; last_day date;
begin
 if tg_op<>'INSERT' then raise exception 'Immutable fact clock'; end if;
 doc:=to_jsonb(new);
 select jsonb_object_agg(a.attname,doc->a.attname) into strict key_doc
  from pg_index i join pg_attribute a on a.attrelid=i.indrelid and a.attnum=any(i.indkey)
  where i.indrelid=tg_relid and i.indisprimary;
 case tg_argv[0]
  when 'registration' then first_day:=stamp::date;
--@if reinsurance
  when 'cession' then first_day:=(@owner.fact('policy_admin','term',new.policy_id)->>'effective_on')::date;
  when 'disbursement' then first_day:=(@owner.fact('finance','paid',new.request_id)->>'paid_on')::date;
--@end
--@if policy_admin
  when 'renewal' then
   select effective_on into strict first_day from @owner.versions where policy_id=new.successor_id and revision=1;
--@end
--@if membership
  when 'meeting' then
   select record_on into strict first_day from @owner.meetings where meeting_id=new.meeting_id;
--@end
  else first_day:=(doc->>tg_argv[0])::date;
 end case;
 if tg_nargs>1 then last_day:=(doc->>tg_argv[1])::date; end if;
 if first_day is null then raise exception 'Missing business time on %',tg_table_name; end if;
 insert into @owner.fact_times values(tg_table_schema||'.'||tg_table_name,key_doc,
   daterange(first_day,last_day,'[)'),stamp);
 return new;
end;
$$;
revoke all on function @owner.track_time() from public;
create trigger permanent before update or delete or truncate on @owner.fact_times
 for each statement execute function @owner.track_time();
create function @owner.known_facts(kind text,valid_on date,known_by timestamptz)
 returns setof @owner.fact_times language sql stable strict set search_path=pg_catalog as $$
 select * from @owner.fact_times where relation_name=kind and valid_period @> valid_on and recorded_at<=known_by
$$;

--@if catalog
create trigger record_time after insert on catalog.calculation_rule_versions for each row execute function catalog.track_time('valid_from','valid_until');
--@end

--@if applications
create trigger record_time after insert on applications.quotes for each row execute function applications.track_time('valid_from','valid_until');
create trigger record_time after insert on applications.proposals for each row execute function applications.track_time('applied_on');
create trigger record_time after insert on applications.bindings for each row execute function applications.track_time('starts','ends');
--@end

--@if underwriting
create trigger record_time after insert on underwriting.assessments for each row execute function underwriting.track_time('assessed_on');
create trigger record_time after insert on underwriting.reviews for each row execute function underwriting.track_time('reviewed_on');
create trigger record_time after insert on underwriting.decisions for each row execute function underwriting.track_time('decided_on');
create trigger record_time after insert on underwriting.amendment_decisions for each row execute function underwriting.track_time('decided_on');
--@end

--@if billing
create trigger record_time after insert on billing.invoices for each row execute function billing.track_time('registration');
create trigger record_time after insert on billing.dues for each row execute function billing.track_time('due_on');
create trigger record_time after insert on billing.movements for each row execute function billing.track_time('funds_effective_on');
create trigger record_time after insert on billing.collections for each row execute function billing.track_time('paid_on');
--@end

--@if policy_admin
create trigger record_time after insert on policy_admin.versions for each row execute function policy_admin.track_time('effective_on');
create trigger record_time after insert on policy_admin.renewals for each row execute function policy_admin.track_time('renewal');
--@end

--@if endorsements
create trigger record_time after insert on endorsements.requests for each row execute function endorsements.track_time('effective_on');
create trigger record_time after insert on endorsements.changes for each row execute function endorsements.track_time('effective_on');
--@end

--@if membership
create trigger record_time after insert on membership.members for each row execute function membership.track_time('joined_on');
create trigger record_time after insert on membership.exits for each row execute function membership.track_time('ended_on');
create trigger record_time after insert on membership.meetings for each row execute function membership.track_time('record_on');
create trigger record_time after insert on membership.roll for each row execute function membership.track_time('meeting');
create trigger record_time after insert on membership.votes for each row execute function membership.track_time('meeting');
create trigger record_time after insert on membership.resolutions for each row execute function membership.track_time('meeting');
create trigger record_time after insert on membership.allocations for each row execute function membership.track_time('meeting');
--@end

--@if claim
create trigger record_time after insert on claim.cover_adoptions for each row execute function claim.track_time('loss_on');
create trigger record_time after insert on claim.claim_events for each row execute function claim.track_time('occurred_at');
create trigger record_time after insert on adjudication.claim_calculations for each row execute function claim.track_time('basis_on');
create trigger record_time after insert on adjudication.claim_decisions for each row execute function claim.track_time('decided_at');
create trigger record_time after insert on adjudication.decision_seals for each row execute function claim.track_time('sealed_at');
create trigger record_time after insert on entitlement.benefit_installments for each row execute function claim.track_time('entitlement_on');
create trigger record_time after insert on settlement.settlements for each row execute function claim.track_time('approved_at');
create trigger record_time after insert on payment.payment_requests for each row execute function claim.track_time('submitted_at');
create trigger record_time after insert on recovery.claim_recoveries for each row execute function claim.track_time('registration');
--@end

--@if finance
create trigger record_time after insert on finance.recovery_orders for each row execute function finance.track_time('recorded_at');
create trigger record_time after insert on finance.recovery_receipts for each row execute function finance.track_time('received_on');
create trigger record_time after insert on finance.payables for each row execute function finance.track_time('submitted_at');
create trigger record_time after insert on finance.payable_events for each row execute function finance.track_time('occurred_at');
create trigger record_time after insert on finance.disbursements for each row execute function finance.track_time('paid_on');
create trigger record_time after insert on accounting.journal_entries for each row execute function finance.track_time('posted_on');
--@end

--@if reinsurance
create trigger record_time after insert on reinsurance.treaties for each row execute function reinsurance.track_time('effective_on','expires');
create trigger record_time after insert on reinsurance.cessions for each row execute function reinsurance.track_time('cession');
create trigger record_time after insert on reinsurance.bases for each row execute function reinsurance.track_time('disbursement');
create trigger record_time after insert on reinsurance.recoverables for each row execute function reinsurance.track_time('disbursement');
create trigger record_time after insert on reinsurance.receipts for each row execute function reinsurance.track_time('received_on');
--@end

--@if directory
create trigger record_time after insert on directory.party_versions for each row execute function directory.track_time('effective_on');
--@end

--@if documents
create trigger record_time after insert on documents.versions for each row execute function documents.track_time('registration');
--@end

--@if clinical
create trigger record_time after insert on clinical.metric_ids for each row execute function clinical.track_time('registration');
--@end

--@if registry
create trigger record_time after insert on registry.catastrophes for each row execute function registry.track_time('registration');
--@end
