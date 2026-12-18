-- A local index of immutable assertions. Keep only primary keys here, never a
-- second copy of the medical record, bank instruction or document locator.
create table @owner.fact_times (
 relation_name text not null, identity_key jsonb not null,
 valid_period daterange not null, recorded_at timestamptz not null,
 primary key(relation_name,identity_key)
);
create index by_knowledge on @owner.fact_times(relation_name,recorded_at);
create function @owner.track_time() returns trigger language plpgsql security definer
 set search_path=pg_catalog set datestyle='ISO,YMD' set timezone='UTC' as $$
declare doc jsonb; key_doc jsonb; stamp timestamptz:=clock_timestamp(); first_day date; last_day date;
begin
 if tg_op<>'INSERT' then raise exception 'Immutable fact clock'; end if;
 doc:=to_jsonb(new);
 select jsonb_object_agg(a.attname,doc->a.attname) into strict key_doc
  from pg_index i join pg_attribute a on a.attrelid=i.indrelid and a.attnum=any(i.indkey)
  where i.indrelid=tg_relid and i.indisprimary;
 case tg_argv[0]
  when 'registration' then first_day:=stamp::date;
@derived
  else first_day:=(doc->>tg_argv[0])::date;
 end case;
 if tg_nargs>1 then last_day:=(doc->>tg_argv[1])::date; end if;
 if first_day is null then raise exception 'Missing business time on %',tg_table_name; end if;
 insert into @owner.fact_times values(tg_table_schema||'.'||tg_table_name,key_doc,
   daterange(first_day,last_day,'[)'),stamp);
 return new;
end;
$$;
revoke all on function @owner.track_time() from public;
create trigger permanent before update or delete or truncate on @owner.fact_times
 for each statement execute function @owner.track_time();
create function @owner.known_facts(kind text,valid_on date,known_by timestamptz)
 returns setof @owner.fact_times language sql stable strict set search_path=pg_catalog as $$
 select * from @owner.fact_times where relation_name=kind and valid_period @> valid_on and recorded_at<=known_by
$$;
