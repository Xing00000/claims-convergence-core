begin;
create schema directory;
set local search_path=directory,pg_temp;
--@include domains/directory.sql
--@include install/immutable.sql
--@include install/feed.sql
--@include domains/history.sql
commit;
