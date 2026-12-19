begin;
create schema policy_admin;
set local search_path=policy_admin,pg_temp;
--@include domains/deductible_contract.sql
--@include domains/policy_admin.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/sections.sql
--@include install/feed.sql
--@include domains/history.sql
commit;
