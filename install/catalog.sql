begin;
create schema catalog;
set local search_path=catalog,pg_temp;
--@include domains/catalog.sql
--@include domains/publish.sql
--@include install/feed.sql
--@include domains/routes.sql
--@include domains/history.sql
commit;
