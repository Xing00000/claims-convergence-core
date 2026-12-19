begin;
create schema registry;
set local search_path=registry,pg_temp;
create table registry.catastrophes (
 catastrophe_id uuid not null default uuidv7(),
 primary key (catastrophe_id)
);
create table registry.catastrophe_codes (
 scheme_code text not null check (btrim(scheme_code)<>''),
 disaster_ref text not null check (btrim(disaster_ref)<>''),
 catastrophe_id uuid not null,
 primary key (scheme_code, disaster_ref),
 foreign key (catastrophe_id) references catastrophes (catastrophe_id) on delete restrict
);
create view registry.outgoing as
 select catastrophe_id as object_id, 1::bigint as revision, '{}'::jsonb as payload
 from registry.catastrophes;
--@include domains/shared/immutable.sql
--@include domains/shared/feed.sql
--@include domains/shared/history.sql
commit;
