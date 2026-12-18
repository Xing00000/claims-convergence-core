-- Installed independently in each participating schema. @owner and @links are
-- build-time constants. The runtime routing key never becomes a SQL identifier.
create table @owner.outbox (
 topic text not null, object_id uuid not null, revision integer not null check(revision>0),
 event_id uuid unique not null default uuidv7(), body jsonb not null check(jsonb_typeof(body)='object'),
 recorded_at timestamptz not null default clock_timestamp(),
 primary key(topic,object_id,revision)
);
create table @owner.inbox_v1 (
 origin text not null, topic text not null, object_id uuid not null, revision integer not null check(revision>0),
 event_id uuid unique not null, body jsonb not null check(jsonb_typeof(body)='object'),
 received_at timestamptz not null default clock_timestamp(),
 primary key(origin,topic,object_id,revision)
);
create function @owner.seal_events() returns trigger language plpgsql set search_path=pg_catalog as $$
begin raise exception 'Immutable event'; end;
$$;
create trigger permanent before update or delete or truncate on @owner.inbox_v1
 for each statement execute function @owner.seal_events();
create trigger permanent before update or delete or truncate on @owner.outbox
 for each statement execute function @owner.seal_events();

create function @owner.deliver(src text,kind text,k uuid,v integer,event uuid,p jsonb) returns uuid
 language plpgsql security definer set search_path=pg_catalog as $$
begin
 if current_setting('transaction_isolation')<>'serializable'
   or session_user::text is distinct from 'relay_'||src||'_@owner'
   or ((src||'.'||kind)=any(array[@links]::text[])) is not true
 then raise exception 'Wrong event channel'; end if;
 if v>1 and not exists(select from @owner.inbox_v1 where
  (origin,topic,object_id,revision)=(src,kind,k,v-1)) then raise exception 'Missing predecessor'; end if;
 insert into @owner.inbox_v1(origin,topic,object_id,revision,event_id,body)
 values(src,kind,k,v,event,p) on conflict do nothing;
 if not found and not exists(select from @owner.inbox_v1 where
  (origin,topic,object_id,revision,event_id,body)=(src,kind,k,v,event,p))
 then raise exception 'Conflicting event'; end if;
 return event;
end;
$$;
revoke all on function @owner.deliver(text,text,uuid,integer,uuid,jsonb) from public;
create function @owner.fact(src text,kind text,k uuid,v integer default 1) returns jsonb
 language plpgsql stable set search_path=pg_catalog as $$
declare p jsonb;
begin
 select body into p from @owner.inbox_v1 where (origin,topic,object_id,revision)=(src,kind,k,v);
 if not found then raise exception 'Missing % % revision %', src,kind,v; end if;
 return p;
end;
$$;
