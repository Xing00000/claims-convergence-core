begin;
create schema clinical;
set local search_path=clinical,pg_temp;
--@include domains/clinical.sql
--@include install/immutable.sql
--@include install/feed.sql
--@include domains/history.sql
commit;
