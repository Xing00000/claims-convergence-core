begin;
create schema notary;
set local search_path=notary,pg_temp;
--@include adapters/notary.sql
--@include install/immutable.sql
commit;
