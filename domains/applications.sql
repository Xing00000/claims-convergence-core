create table applications.quotes (
 application_id uuid primary key,
 product_ref text not null check (btrim(product_ref)<>''),
 rule_id uuid not null,
 terms_hash text not null check (terms_hash ~ '^[0-9a-f]{64}$'),
 premium bigint not null check (premium>0),
 currency text not null check (currency ~ '^[A-Z]{3}$'),
 valid_from date not null,
 valid_until date not null check (valid_until>valid_from),
 expires date not null check (expires<=valid_from)
);
create table applications.proposals (
 application_id uuid primary key references applications.quotes,
 applicant_ref uuid not null,
 consent_ref uuid not null,
 applied_on date not null
);
