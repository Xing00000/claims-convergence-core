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
 reason text not null check(btrim(reason)<>''), consent_id uuid not null unique,
 requested_by name not null default session_user
);
create function endorsements.change_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare k uuid:=new.policy_id; old_doc jsonb:=endorsements.fact('policy_admin','term',k,new.base_revision);
 previous text:=old_doc->>'status';
begin
 if current_setting('transaction_isolation')<>'serializable'
  or exists(select from endorsements.inbox_v1 where object_id=k and revision>new.base_revision)
  or (new.operation='AMEND')<>(old_doc->>'terms_hash'<>new.terms_hash)
  or new.effective_on not between (old_doc->>'effective_on')::date and (old_doc->>'valid_until')::date
  or (new.operation='MATURE')<>(new.effective_on=(old_doc->>'valid_until')::date)
  or not ((previous='ACTIVE' and new.operation in ('AMEND','LAPSE','SURRENDER','CANCEL','MATURE'))
      or (previous='LAPSED' and new.operation in ('REINSTATE','CANCEL','MATURE')))
 then raise exception 'Stale or illegal endorsement'; end if;
 if tg_table_name='requests' then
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
create function endorsements.publish_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 insert into endorsements.outbox(topic,object_id,revision,body)
 values('approved',new.change_id,1,to_jsonb(new));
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
