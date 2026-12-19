begin;
create schema mutual;
set local search_path=mutual,pg_temp;
--@include adapters/mutual.sql
--@include install/immutable.sql
commit;
