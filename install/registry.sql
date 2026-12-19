begin;
create schema registry;
set local search_path=registry,pg_temp;
--@include domains/registry.sql
--@include install/immutable.sql
--@include install/feed.sql
--@include domains/history.sql
commit;
