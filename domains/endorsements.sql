begin;
create schema endorsements;
set local search_path=endorsements,pg_temp;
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

create table endorsements.requests (
 change_id uuid primary key, policy_id uuid not null, base_revision integer not null,
 operation text not null, effective_on date not null, terms_hash text not null,
 request_note text check (request_note ~ '[^[:space:]]'), consent_id uuid not null unique,
 requested_by name not null default session_user,
 program text, option_code text,
 check((program is null)=(option_code is null)),
 check(program is null or operation='AMEND')
);
-- The base revision is an optimistic concurrency token. A retroactive
-- endorsement reads the most recent effective segment at that token.
create function endorsements.basis(k uuid,v integer,day date) returns jsonb
 language plpgsql stable set search_path=pg_catalog as $$
begin
 return (select body from endorsements.inbox_v1 where origin='policy_admin' and topic='term'
   and object_id=k and revision<=v and (body->>'effective_on')::date<=day
 order by (body->>'effective_on')::date desc,revision desc limit 1);
end;
$$;
-- A change of selection is bound to the prior terms and the exact signed option.
create function endorsements.selection_hash(k uuid,v integer,day date,prog text,choice text)
 returns text language plpgsql stable security definer set search_path=pg_catalog set datestyle='ISO,YMD' as $$
begin
 return (select encode(sha256(convert_to(jsonb_build_array('deductible-v1',k,v,day,
       b->>'terms_hash',o)::text,'UTF8')),'hex')
 from (select endorsements.basis(k,v,day) b) t,
 jsonb_array_elements(b->'options') o
 where o->>'program'=prog and o->>'option_code'=choice and b->'choices'->>prog<>choice);
end;
$$;
revoke all on function endorsements.selection_hash(uuid,integer,date,text,text) from public;
do $hash$
begin
 if to_regrole('endorsements_service') is not null then
  grant execute on function endorsements.selection_hash(uuid,integer,date,text,text) to endorsements_service;
 end if;
end;
$hash$;
create function endorsements.change_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare k uuid:=new.policy_id; old_doc jsonb:=endorsements.basis(k,new.base_revision,new.effective_on);
 previous text:=old_doc->>'status';
begin
 if current_setting('transaction_isolation')<>'serializable'
  or old_doc is null or new.base_revision is distinct from
      (select max(revision) from endorsements.inbox_v1 where origin='policy_admin' and topic='term' and object_id=k)
  or exists(select from endorsements.gaps where origin='policy_admin' and object_id=k)
  or (new.operation<>'AMEND' and exists(select from endorsements.inbox_v1 where origin='policy_admin'
      and object_id=k and (body->>'effective_on')::date>new.effective_on))
  or (new.operation='AMEND')<>(old_doc->>'terms_hash'<>new.terms_hash)
  or new.effective_on not between (old_doc->>'effective_on')::date and (old_doc->>'valid_until')::date
  or (new.operation='MATURE')<>(new.effective_on=(old_doc->>'valid_until')::date)
  or not ((previous='ACTIVE' and new.operation in ('AMEND','LAPSE','SURRENDER','CANCEL','MATURE'))
      or (previous='LAPSED' and new.operation in ('REINSTATE','CANCEL','MATURE')))
 then raise exception 'Stale or illegal endorsement'; end if;
 if tg_table_name='requests' then
   if new.program is not null and new.terms_hash is distinct from
     endorsements.selection_hash(k,new.base_revision,new.effective_on,new.program,new.option_code)
   then raise exception 'Invalid deductible amendment'; end if;
   new.requested_by:=session_user;
 elsif session_user<>'endorsements_reviewer' or not exists(select from endorsements.requests r
   where r.change_id=new.change_id and r.requested_by<>session_user and
   (r.policy_id,r.base_revision,r.operation,r.effective_on,r.terms_hash)=
   (k,new.base_revision,new.operation,new.effective_on,new.terms_hash))
 then raise exception 'Independent matching approval required'; end if;
 return new;
end;
$$;
create trigger proposed before insert on endorsements.requests for each row execute function endorsements.change_v1();
create trigger approved before insert on endorsements.changes for each row execute function endorsements.change_v1();
create function endorsements.propose() returns trigger language plpgsql security definer set search_path=pg_catalog
 set datestyle='ISO,YMD' as $$
declare prior jsonb; opt jsonb;
begin
 prior:=endorsements.basis(new.policy_id,new.base_revision,new.effective_on);
 select o into strict opt from jsonb_array_elements(prior->'options') o
 where o->>'program'=new.program and o->>'option_code'=new.option_code;
 insert into endorsements.outbox(topic,object_id,revision,body)
 values('proposed',new.change_id,1,(to_jsonb(new)-'request_note'-'requested_by')||
   jsonb_build_object('option',opt,'previous',prior->'choices'->new.program,'from',prior->'effective_on'));
 return new;
end;
$$;
create trigger propose after insert on endorsements.requests
 for each row when (new.program is not null) execute function endorsements.propose();
revoke all on function endorsements.propose() from public;

create function endorsements.publish_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare proposed jsonb; reply jsonb;
begin
 select body into proposed from endorsements.outbox where topic='proposed' and object_id=new.change_id;
 if found then
  reply:=endorsements.fact('underwriting','amended',new.change_id);
  if reply->'accepted' is distinct from 'true'::jsonb or reply->'proposal' is distinct from proposed
  then raise exception 'Deductible change declined or mismatched'; end if;
 end if;
 insert into endorsements.outbox(topic,object_id,revision,body)
 values('approved',new.change_id,1,to_jsonb(new)||jsonb_build_object('selection',proposed));
 return new;
end;
$$;
create trigger send after insert on endorsements.changes for each row execute function endorsements.publish_v1();
revoke all on function endorsements.change_v1(),endorsements.publish_v1() from public;
do $review$
begin
 if to_regrole('endorsements_reviewer') is not null then
  grant usage on schema endorsements to endorsements_reviewer;
  grant insert,select on endorsements.changes to endorsements_reviewer;
 end if;
end;
$review$;
--@include domains/shared/immutable.sql
--@links 'policy_admin.term','underwriting.amended'
--@include domains/shared/events.sql
create view endorsements.to_underwriting as select topic,object_id,revision,event_id,
                    body as body from endorsements.outbox where topic in ('proposed');
create view endorsements.to_policy_admin as select topic,object_id,revision,event_id,
                    body as body from endorsements.outbox where topic in ('approved');
do $routes$ begin
if to_regrole('relay_endorsements_underwriting') is not null then
             grant usage on schema endorsements to relay_endorsements_underwriting;
             grant select on endorsements.to_underwriting to relay_endorsements_underwriting; end if;
if to_regrole('relay_endorsements_policy_admin') is not null then
             grant usage on schema endorsements to relay_endorsements_policy_admin;
             grant select on endorsements.to_policy_admin to relay_endorsements_policy_admin; end if;
if to_regrole('relay_policy_admin_endorsements') is not null then
             grant usage on schema endorsements to relay_policy_admin_endorsements;
             grant execute on function endorsements.deliver(text,text,uuid,integer,uuid,jsonb) to relay_policy_admin_endorsements; end if;
if to_regrole('relay_underwriting_endorsements') is not null then
             grant usage on schema endorsements to relay_underwriting_endorsements;
             grant execute on function endorsements.deliver(text,text,uuid,integer,uuid,jsonb) to relay_underwriting_endorsements; end if;
end; $routes$;
create view endorsements.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from endorsements.inbox_v1 where origin='policy_admin' and topic='term';
         do $read$ begin if to_regrole('endorsements_service') is not null then
           grant select on endorsements.deductible_menu to endorsements_service;
         end if; end; $read$;
--@include domains/shared/history.sql
commit;
