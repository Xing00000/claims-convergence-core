begin;
create schema reinsurance;
set local search_path=reinsurance,pg_temp;
--@include domains/reinsurance.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
