begin;
create schema directory;
set local search_path=directory,pg_temp;
create table directory.evidence_records (evidence_id uuid primary key);
create table directory.parties (
 party_id uuid not null default uuidv7(),
 party_kind text not null,
 display_name text not null,
 lock_version bigint not null default 1,
 primary key (party_id),
 check (btrim(party_kind) <> ''),
 check (btrim(display_name) <> ''),
 check (party_kind in ('PERSON','ORG')),
 check (lock_version >= 1)
);
create table directory.organizations (
 party_id uuid not null,
 primary key (party_id),
 foreign key (party_id) references parties (party_id) on delete restrict
);
create table directory.organization_units (
 unit_id uuid not null default uuidv7(),
 organization_id uuid not null,
 unit_code text not null,
 primary key (unit_id),
 unique (organization_id, unit_code),
 foreign key (organization_id) references organizations (party_id) on delete restrict,
 check (btrim(unit_code) <> '')
);
create table directory.unit_names (
 unit_id uuid not null,
 valid_from date not null,
 recorded_at timestamptz not null,
 unit_name text not null,
 primary key (unit_id, valid_from, recorded_at),
 foreign key (unit_id) references organization_units (unit_id) on delete restrict,
 check (btrim(unit_name) <> '')
);
create table directory.organization_unit_relations (
 child_unit_id uuid not null,
 valid_from date not null,
 recorded_at timestamptz not null,
 parent_unit_id uuid,
 primary key (child_unit_id, valid_from, recorded_at),
 foreign key (child_unit_id) references organization_units (unit_id) on delete restrict,
 foreign key (parent_unit_id) references organization_units (unit_id) on delete restrict,
 check (parent_unit_id <> child_unit_id)
);
create table directory.party_roles (
 party_id uuid not null,
 organization_id uuid not null,
 role_scheme text not null check (role_scheme ~ '^[^[:space:]]+$'),
 role_code text not null,
 valid_from date not null,
 recorded_at timestamptz not null,
 valid_until date,
 primary key (party_id, organization_id, role_scheme, role_code, valid_from, recorded_at),
 foreign key (party_id) references parties (party_id) on delete restrict,
 foreign key (organization_id) references organizations (party_id) on delete restrict,
 check (role_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (valid_until is null or valid_until >= valid_from)
);
create table directory.party_preferences (
  party_id uuid not null,
  purpose text not null check (btrim(purpose)<>''),
  preference_scheme text not null check (preference_scheme ~ '^[^[:space:]]+$'),
  preference_code text not null check (preference_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
  selection_code text check (selection_code collate "C" ~ '^[A-Za-z0-9][A-Za-z0-9._:/+-]*$'),
  effective_at timestamptz not null,
  recorded_at timestamptz not null,
  evidence_id uuid not null,
  primary key (party_id, purpose, preference_scheme, preference_code, effective_at, recorded_at),
  foreign key (party_id) references parties (party_id) on delete restrict,
  foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);
create function validate_unit_parent() returns trigger
language plpgsql set search_path from current as $$
begin
  if new.parent_unit_id is not null and not exists (
    select 1 from organization_units c join organization_units p
     on p.organization_id = c.organization_id
    where c.unit_id = new.child_unit_id and p.unit_id = new.parent_unit_id
  ) then
    raise exception 'Parent and child must belong to the same organization';
  end if;
  return new;
end;
$$;

create trigger check_unit_parent before insert on organization_unit_relations
for each row execute function validate_unit_parent();
-- A directory can retain internal preferences and the organization tree.
-- Only the versioned identity below crosses the boundary.
create table directory.party_versions (
 party_id uuid references directory.parties,
 revision bigint check (revision>0),
 effective_on date not null check (isfinite(effective_on)),
 evidence_id uuid not null references directory.evidence_records,
 display_name text not null check (btrim(display_name)<>''),
 primary key(party_id,revision)
);
create view directory.outgoing as
 select party_id as object_id, revision,
   jsonb_build_object('kind',party_kind,'name',v.display_name,
     'effective_on',effective_on,'proof',evidence_id) as payload
 from directory.party_versions v join directory.parties p using(party_id);
--@include domains/shared/immutable.sql
--@include domains/shared/feed.sql
--@include domains/shared/history.sql
commit;
