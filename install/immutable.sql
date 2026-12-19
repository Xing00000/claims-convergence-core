create function @owner.immutable() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 raise exception 'Immutable @owner fact';
end;
$$;
do $protect$
declare t regclass;
begin
 for t in select oid::regclass from pg_class where relnamespace='@owner'::regnamespace and relkind='r'
 loop
  execute format('create trigger immutable before update or delete or truncate on %s
                  for each statement execute function @owner.immutable()',t);
 end loop;
 if to_regrole('@owner_service') is not null then
  grant usage on schema @owner to @owner_service;
  grant insert,select on all tables in schema @owner to @owner_service;
 end if;
end;
$protect$;
