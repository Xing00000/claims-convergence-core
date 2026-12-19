begin;
create schema notary;
set local search_path=notary,pg_temp;
-- A private mapping with one anchor per network and version. Salts remain off-chain.
create table notary.mappings (
 context text not null check(btrim(context)<>''),
 object_id uuid not null,
 revision bigint not null check(revision>0),
 network text not null check(btrim(network)<>''),
 reference text not null check(btrim(reference)<>''),
 commitment text not null check(commitment ~ '^[0-9a-f]{64}$'),
 primary key(context,object_id,revision,network),
 unique(network,reference)
);
--@include domains/shared/immutable.sql
commit;
