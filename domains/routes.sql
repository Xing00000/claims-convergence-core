--@if applications
--@links 'catalog.offer'
--@include domains/events.sql
create view applications.to_underwriting as select topic,object_id,revision,event_id,
                    body as body from applications.outbox where topic in ('submitted');
create view applications.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from applications.outbox where topic in ('submitted');
do $routes$ begin
if to_regrole('relay_catalog_applications') is not null then
             grant usage on schema applications to relay_catalog_applications;
             grant execute on function applications.deliver(text,text,uuid,integer,uuid,jsonb) to relay_catalog_applications; end if;
if to_regrole('relay_applications_underwriting') is not null then
             grant usage on schema applications to relay_applications_underwriting;
             grant select on applications.to_underwriting to relay_applications_underwriting; end if;
if to_regrole('relay_applications_policy_admin') is not null then
             grant usage on schema applications to relay_applications_policy_admin;
             grant select on applications.to_policy_admin to relay_applications_policy_admin; end if;
end; $routes$;
create view applications.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from applications.inbox_v1 where origin='catalog' and topic='offer';
         do $read$ begin if to_regrole('applications_service') is not null then
           grant select on applications.deductible_menu to applications_service;
         end if; end; $read$;
--@end

--@if billing
--@links 'underwriting.ruling'
--@include domains/events.sql
create view billing.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from billing.outbox where topic in ('premium');
do $routes$ begin
if to_regrole('relay_underwriting_billing') is not null then
             grant usage on schema billing to relay_underwriting_billing;
             grant execute on function billing.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_billing; end if;
if to_regrole('relay_billing_policy_admin') is not null then
             grant usage on schema billing to relay_billing_policy_admin;
             grant select on billing.to_policy_admin to relay_billing_policy_admin; end if;
end; $routes$;
--@end

--@if catalog
--@links
--@include domains/events.sql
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
--@end

--@if claim
--@links 'policy_admin.term','finance.recovered'
--@include domains/events.sql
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
--@end

--@if endorsements
--@links 'policy_admin.term','underwriting.amended'
--@include domains/events.sql
create view endorsements.to_underwriting as select topic,object_id,revision,event_id,
                    body as body from endorsements.outbox where topic in ('proposed');
create view endorsements.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from endorsements.outbox where topic in ('approved');
do $routes$ begin
if to_regrole('relay_endorsements_underwriting') is not null then
             grant usage on schema endorsements to relay_endorsements_underwriting;
             grant select on endorsements.to_underwriting to relay_endorsements_underwriting; end if;
if to_regrole('relay_endorsements_policy_admin') is not null then
             grant usage on schema endorsements to relay_endorsements_policy_admin;
             grant select on endorsements.to_policy_admin to relay_endorsements_policy_admin; end if;
if to_regrole('relay_policy_admin_endorsements') is not null then
             grant usage on schema endorsements to relay_policy_admin_endorsements;
             grant execute on function endorsements.deliver(text,text,uuid,integer,uuid,jsonb) to relay_policy_admin_endorsements; end if;
if to_regrole('relay_underwriting_endorsements') is not null then
             grant usage on schema endorsements to relay_underwriting_endorsements;
             grant execute on function endorsements.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_endorsements; end if;
end; $routes$;
create view endorsements.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from endorsements.inbox_v1 where origin='policy_admin' and topic='term';
         do $read$ begin if to_regrole('endorsements_service') is not null then
           grant select on endorsements.deductible_menu to endorsements_service;
         end if; end; $read$;
--@end

--@if finance
--@links 'claim.adjustment','claim.principal'
--@include domains/events.sql
create view finance.to_claim as select topic,object_id,revision,event_id,
                    body as body from finance.outbox where topic in ('recovered');
create view finance.to_reinsurance as select topic,object_id,revision,event_id,
                    body as body from finance.outbox where topic in ('paid');
do $routes$ begin
if to_regrole('relay_finance_claim') is not null then
             grant usage on schema finance to relay_finance_claim;
             grant select on finance.to_claim to relay_finance_claim; end if;
if to_regrole('relay_claim_finance') is not null then
             grant usage on schema finance to relay_claim_finance;
             grant execute on function finance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_claim_finance; end if;
if to_regrole('relay_finance_reinsurance') is not null then
             grant usage on schema finance to relay_finance_reinsurance;
             grant select on finance.to_reinsurance to relay_finance_reinsurance; end if;
end; $routes$;
--@end

--@if policy_admin
--@links 'applications.submitted','underwriting.ruling','billing.premium','endorsements.approved','underwriting.amended','catalog.offer'
--@include domains/events.sql
create view policy_admin.to_endorsements as select topic,object_id,revision,event_id,
                    body-'schedule'-'application_id' as body from policy_admin.outbox where topic in ('term');
create view policy_admin.to_claim as select topic,object_id,revision,event_id,
                    body-'options'-'programs' as body from policy_admin.outbox where topic in ('term');
create view policy_admin.to_reinsurance as select topic,object_id,revision,event_id,
                    jsonb_build_object('effective_on',body->'effective_on','valid_until',body->'valid_until','status',body->'status') as body from policy_admin.outbox where topic in ('term');
do $routes$ begin
if to_regrole('relay_applications_policy_admin') is not null then
             grant usage on schema policy_admin to relay_applications_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_applications_policy_admin; end if;
if to_regrole('relay_billing_policy_admin') is not null then
             grant usage on schema policy_admin to relay_billing_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_billing_policy_admin; end if;
if to_regrole('relay_catalog_policy_admin') is not null then
             grant usage on schema policy_admin to relay_catalog_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_catalog_policy_admin; end if;
if to_regrole('relay_endorsements_policy_admin') is not null then
             grant usage on schema policy_admin to relay_endorsements_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_endorsements_policy_admin; end if;
if to_regrole('relay_underwriting_policy_admin') is not null then
             grant usage on schema policy_admin to relay_underwriting_policy_admin;
             grant execute on function policy_admin.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_policy_admin; end if;
if to_regrole('relay_policy_admin_endorsements') is not null then
             grant usage on schema policy_admin to relay_policy_admin_endorsements;
             grant select on policy_admin.to_endorsements to relay_policy_admin_endorsements; end if;
if to_regrole('relay_policy_admin_claim') is not null then
             grant usage on schema policy_admin to relay_policy_admin_claim;
             grant select on policy_admin.to_claim to relay_policy_admin_claim; end if;
if to_regrole('relay_policy_admin_reinsurance') is not null then
             grant usage on schema policy_admin to relay_policy_admin_reinsurance;
             grant select on policy_admin.to_reinsurance to relay_policy_admin_reinsurance; end if;
end; $routes$;
--@end

--@if reinsurance
--@links 'policy_admin.term','finance.paid','claim.request'
--@include domains/events.sql
do $routes$ begin
if to_regrole('relay_claim_reinsurance') is not null then
             grant usage on schema reinsurance to relay_claim_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_claim_reinsurance; end if;
if to_regrole('relay_finance_reinsurance') is not null then
             grant usage on schema reinsurance to relay_finance_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_finance_reinsurance; end if;
if to_regrole('relay_policy_admin_reinsurance') is not null then
             grant usage on schema reinsurance to relay_policy_admin_reinsurance;
             grant execute on function reinsurance.deliver(text,text,uuid,integer,uuid,jsonb) to relay_policy_admin_reinsurance; end if;
end; $routes$;
do $read$ begin if to_regrole('reinsurance_service') is not null then grant select on reinsurance.inbox_v1 to reinsurance_service; end if; end; $read$;
--@end

--@if underwriting
--@links 'applications.submitted','endorsements.proposed'
--@include domains/events.sql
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
--@end
