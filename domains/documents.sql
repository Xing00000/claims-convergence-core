create table documents.versions (
 evidence_id uuid primary key,
 source_code text not null check (btrim(source_code)<>''),
 source_ref text not null check (btrim(source_ref)<>''),
 version_ref text not null check (btrim(version_ref)<>''),
 type_code text not null check (btrim(type_code)<>''),
 content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
 storage_locator text not null,
 unique(source_code,source_ref,version_ref)
);
create view documents.outgoing as
 select evidence_id as object_id, 1::bigint as revision,
   jsonb_build_object('source',source_code,'reference',source_ref,'version',version_ref,
                      'type',type_code,'sha256',content_sha256) as payload
 from documents.versions;
