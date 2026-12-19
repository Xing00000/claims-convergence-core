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

-- Acknowledgement means durable custody. Only a contiguous prefix is
-- admitted to the operational inbox, using the local admission time.
create table @owner.deliveries_v2 (
 origin text not null, topic text not null, object_id uuid not null, revision integer not null check(revision>0),
 event_id uuid unique not null, body jsonb not null check(jsonb_typeof(body)='object'),
 received_at timestamptz not null default clock_timestamp(),
 primary key(origin,topic,object_id,revision)
);
create trigger permanent before update or delete or truncate on @owner.deliveries_v2
 for each statement execute function @owner.seal_events();
create view @owner.gaps with (security_invoker=true) as
 select q.* from @owner.deliveries_v2 q where not exists
 (select from @owner.inbox_v1 i where i.event_id=q.event_id);

create function @owner.deliver(src text,kind text,k uuid,v integer,event uuid,p jsonb) returns uuid
 language plpgsql security definer set search_path=pg_catalog as $$
declare n integer;
begin
 if current_setting('transaction_isolation')<>'serializable'
   or session_user::text is distinct from 'relay_'||src||'_@owner'
   or (kind='offer' and v>2)
   or (kind in ('recovered','principal','request','paid','submitted','ruling','amended','proposed','approved') and v<>1)
   or ((src||'.'||kind)=any(array[@links]::text[])) is not true
 then raise exception 'Wrong event channel'; end if;
 insert into @owner.deliveries_v2(origin,topic,object_id,revision,event_id,body)
 values(src,kind,k,v,event,p) on conflict do nothing;
 if not found and not exists(select from @owner.deliveries_v2 where
  (origin,topic,object_id,revision,event_id,body)=(src,kind,k,v,event,p))
 then raise exception 'Conflicting event'; end if;
 select coalesce(max(revision),0) into n from @owner.inbox_v1
  where (origin,topic,object_id)=(src,kind,k);
 loop
  insert into @owner.inbox_v1(origin,topic,object_id,revision,event_id,body)
   select src,kind,k,revision,event_id,body from @owner.deliveries_v2
    where (origin,topic,object_id,revision)=(src,kind,k,n+1);
  exit when not found;
  n:=n+1;
 end loop;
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

-- The two dates belong to this owner. Transport time, source assertion time
-- and business validity are intentionally independent. End dates are exclusive.
create view @owner.timeline with (security_invoker=true) as
 select s.*,
  case topic
    when 'offer' then (body->>'from')::date
    when 'submitted' then (body#>>'{proposal,applied_on}')::date
    when 'ruling' then (body->>'decided_on')::date
    when 'amended' then (body->>'decided_on')::date
    when 'premium' then (body->>'paid_on')::date
    when 'paid' then (body->>'paid_on')::date
    when 'principal' then (body->>'submitted_on')::date
    when 'request' then (body->>'submitted_on')::date
    when 'adjustment' then (body->>'loss_on')::date
    else (body->>'effective_on')::date end as valid_from,
  case topic when 'term' then (body->>'valid_until')::date
             when 'offer' then (body->>'until')::date end as valid_until
 from (
  select '@owner'::text as origin,topic,object_id,revision,event_id,body,recorded_at as known_at from @owner.outbox
  union all
  select origin,topic,object_id,revision,event_id,body,received_at from @owner.inbox_v1
 ) s;

create function @owner.as_of(src text,kind text,k uuid,valid_on date,known_by timestamptz)
 returns setof @owner.timeline language sql stable strict set search_path=pg_catalog as $$
 with visible as (
  select * from @owner.timeline where (origin,topic,object_id)=(src,kind,k) and known_at<=known_by
 ), chosen as (
  select * from visible where valid_from<=valid_on order by valid_from desc,revision desc limit 1
 )
 select origin,topic,object_id,revision,event_id,body,known_at,valid_from,
        least(valid_until,(select min(n.valid_from) from visible n where n.valid_from>valid_on))
 from chosen where valid_until is null or valid_on<valid_until
$$;
