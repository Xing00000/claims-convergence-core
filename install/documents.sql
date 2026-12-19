begin;
create schema documents;
set local search_path=documents,pg_temp;
--@include domains/documents.sql
--@include install/immutable.sql
--@include install/feed.sql
--@include domains/history.sql
commit;
