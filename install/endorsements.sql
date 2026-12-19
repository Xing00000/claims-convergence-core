begin;
create schema endorsements;
set local search_path=endorsements,pg_temp;
--@include domains/endorsements.sql
--@include install/immutable.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
