create table endorsements.changes (
 change_id uuid primary key,
 policy_id uuid not null,
 base_revision integer not null check (base_revision>0),
 operation text not null check (operation in ('AMEND','LAPSE','REINSTATE','SURRENDER','MATURE','CANCEL')),
 effective_on date not null,
 terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
 approval_ref uuid not null,
 unique(policy_id,base_revision)
);
