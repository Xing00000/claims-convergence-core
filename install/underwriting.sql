begin;
create schema underwriting;
set local search_path=underwriting,pg_temp;
--@include domains/deductible_contract.sql
--@include domains/underwriting.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
