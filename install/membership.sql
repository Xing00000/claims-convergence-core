begin;
create schema membership;
set local search_path=membership,pg_temp;
--@include domains/membership.sql
--@include install/immutable.sql
--@include install/membership_grants.sql
--@include domains/history.sql
commit;
