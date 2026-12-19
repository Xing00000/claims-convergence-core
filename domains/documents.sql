begin;
create schema documents;
set local search_path=documents,pg_temp;
create table documents.versions (
 evidence_id uuid primary key,
 source_code text not null check (btrim(source_code)<>''),
 source_ref text not null check (btrim(source_ref)<>''),
 version_ref text not null check (btrim(version_ref)<>''),
 type_scheme text not null check (type_scheme ~ '^[^[:space:]]+$'),
 type_version text not null check (type_version ~ '^[^[:space:]]+$'),
 type_code text not null check (type_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
 storage_locator text not null,
 unique(source_code,source_ref,version_ref)
);
create view documents.outgoing as
 select evidence_id as object_id, 1::bigint as revision,
   jsonb_build_object('source',source_code,'reference',source_ref,'version',version_ref,
                      'type_scheme',type_scheme,'type_version',type_version,'type',type_code,'sha256',content_sha256) as payload
 from documents.versions;
--@include domains/shared/immutable.sql
--@include domains/shared/feed.sql
--@include domains/shared/history.sql
commit;
