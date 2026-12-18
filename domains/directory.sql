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
