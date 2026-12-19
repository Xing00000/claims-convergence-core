begin;
create schema applications;
set local search_path=applications,pg_temp;
--@include domains/deductible_contract.sql
--@include domains/applications.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
