-- The publisher has its own verifier and a durable, transaction-local outbox.
do $access$
begin
 if to_regrole('catalog_release_verifier') is not null then
   grant usage on schema catalog to catalog_release_verifier;
   grant execute on function catalog.approve84(text,uuid,jsonb) to catalog_release_verifier;
 end if;
end;
$access$;

create table catalog.deliveries (
 object_id uuid not null,
 revision bigint not null check (revision in (1,2)),
 payload jsonb not null,
 primary key(object_id,revision)
);
create view catalog.outgoing as select object_id,revision,payload from catalog.deliveries;

create function catalog.sealed() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 raise exception 'Immutable catalog entry';
end;
$$;
do $immutable$
declare t regclass;
begin
 for t in select oid::regclass from pg_class
          where relnamespace='catalog'::regnamespace and relkind='r'
 loop
  execute format('create trigger sealed before update or delete or truncate on %s
                  for each statement execute function catalog.sealed()',t);
 end loop;
end;
$immutable$;

create function catalog.capture_v1() returns trigger language plpgsql security definer
 set search_path=pg_catalog set timezone='UTC' set datestyle='ISO, YMD' as $$
declare k uuid:=new.rule_version_id; packet jsonb; related uuid[]; header jsonb;
begin
 header:=jsonb_build_object('event',new.event_kind,'rule',k,'publisher',new.actor_ref,
                            'evidence',new.evidence_id,'event_id',uuidv7());
 if new.event_kind='WITHDRAW' then
  if not exists(select from catalog.deliveries where object_id=k and revision=1)
  then raise exception 'No publication to withdraw'; end if;
  insert into catalog.deliveries values(k,2,header);
  return new;
 end if;
 if exists(select from catalog.benefit_rules where rule_version_id=k) then
  -- release85 has already checked the graph and the independent source approval.
  packet:=rules.proposal85(k,new.evidence_id,new.actor_ref);
  select array_agg(id) into related from (
    select clause_version_id as id from catalog.benefit_rules where rule_version_id=k
    union select modifier_clause_version_id from catalog.rule_modifiers where rule_version_id=k
  ) refs;
  packet:=packet||jsonb_build_object(
   'benefit_types',(select jsonb_agg(t) from catalog.benefit_types t join catalog.benefit_rules b
       using(benefit_scheme,benefit_version,benefit_code) where b.rule_version_id=k),
   'clauses',(select jsonb_agg(t order by clause_id) from catalog.clauses t
       where clause_id in (select clause_id from catalog.clause_versions where clause_version_id=any(related))),
   'clause_versions',(select jsonb_agg(t order by clause_version_id) from catalog.clause_versions t
       where clause_version_id=any(related)),
   'clause_benefits',(select jsonb_agg(t) from catalog.clause_benefits t join catalog.benefit_rules b
       using(clause_version_id,benefit_scheme,benefit_version,benefit_code) where b.rule_version_id=k));
 else
  -- An interest-only rule carries no benefit model.
  packet:=jsonb_build_object('catalog.calculation_rule_versions',
     (select jsonb_agg(t) from catalog.calculation_rule_versions t where rule_version_id=k),
     'catalog.required_reviews',(select jsonb_agg(t order by stage_code) from catalog.required_reviews t
      where rule_version_id=k),
     'catalog.mortgage_rules',(select jsonb_agg(t) from catalog.mortgage_rules t where rule_version_id=k));
 end if;
 insert into catalog.deliveries values(k,1,header||jsonb_build_object('package',packet));
 return new;
end;
$$;
revoke all on function catalog.capture_v1() from public;
create trigger ship_v1 after insert on catalog.rule_release_events
 for each row execute function catalog.capture_v1();

-- Emit a fixed product contract. JSONB bytes are pinned at publication.
create function catalog.offer_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare contract jsonb:=new.payload#>'{package,catalog.calculation_rule_versions,0}';
begin
 insert into catalog.outbox(topic,object_id,revision,body)
 values('offer',new.object_id,new.revision,jsonb_build_object(
 'state',new.payload->>'event','product',new.payload#>>'{package,catalog.benefit_rules,0,product_ref}',
 'from',coalesce(contract->'valid_from',to_jsonb((clock_timestamp() at time zone 'UTC')::date)),'until',contract->'valid_until',
 'options',coalesce(nullif(new.payload#>'{package,catalog.deductible_options}','null'),'[]'::jsonb),
 'programs',coalesce(nullif(new.payload#>'{package,catalog.deductible_sections}','null'),'[]'::jsonb),
 'unit_price',contract->'unit_price','currency',contract->'price_currency',
 'terms_hash',encode(sha256(convert_to(new.payload::text,'UTF8')),'hex')));
 return new;
end;
$$;
revoke all on function catalog.offer_v1() from public;
create trigger relay_offer after insert on catalog.deliveries for each row execute function catalog.offer_v1();
