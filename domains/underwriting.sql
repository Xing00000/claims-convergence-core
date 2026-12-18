create table underwriting.decisions (
 application_id uuid primary key,
 accepted boolean not null,
 evidence_id uuid not null,
 decided_on date not null
);
