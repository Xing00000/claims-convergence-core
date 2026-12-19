--@include domains/claims.sql
--@if payment_options
--@else
alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');
alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');
alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');
--@end
--@if benefit_checks
--@include domains/benefit_checks.sql
--@else
alter table product.benefit_criteria add check (check_scope='NONE');
--@end
set local search_path = public, pg_temp;
--@include domains/replay.sql
create function claim.capabilities_v1() returns text[] language sql immutable as $$ select array[@capabilities]::text[] $$;
--@include domains/routes.sql
--@include domains/deductible_options.sql
--@include domains/receive.sql
--@include domains/deductible_claims.sql
--@include domains/reassessment.sql
--@include domains/release.sql
--@include domains/history.sql
--@include install/verifier_grants.sql
commit;
