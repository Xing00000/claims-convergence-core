begin;
create schema billing;
set local search_path=billing,pg_temp;
--@include domains/billing.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
