begin;
create schema membership;
set local search_path=membership,pg_temp;
-- Member voting rights have no dependence on insurance shares or chain addresses.
create table membership.members (
 member_id uuid primary key, joined_on date not null check(isfinite(joined_on)),
 admission_id uuid not null unique, voting_login name not null unique
);
create table membership.exits (
 member_id uuid primary key references membership.members, ended_on date not null check(isfinite(ended_on)),
 evidence_id uuid not null unique
);
create table membership.meetings (
 meeting_id uuid primary key, record_on date not null check(isfinite(record_on)),
 proposal_hash text not null check(proposal_hash ~ '^[0-9a-f]{64}$'),
 quorum_ppm integer not null check(quorum_ppm between 1 and 1000000),
 currency text not null check(currency ~ '^[A-Z]{3}$'), distributable_minor bigint not null check(distributable_minor>=0)
);
create table membership.roll (
 meeting_id uuid references membership.meetings, member_id uuid references membership.members,
 primary key(meeting_id,member_id)
);
create table membership.votes (
 meeting_id uuid,member_id uuid,proposal_hash text not null, assent boolean not null,
 primary key(meeting_id,member_id), foreign key(meeting_id,member_id) references membership.roll
);
create table membership.resolutions (
 meeting_id uuid primary key references membership.meetings,
 eligible integer not null, yes_count integer not null,no_count integer not null,passed boolean not null
);
create table membership.allocations (
 meeting_id uuid, member_id uuid, amount_minor bigint not null check(amount_minor>=0),
 primary key(meeting_id,member_id), foreign key(meeting_id,member_id) references membership.roll,
 foreign key(meeting_id) references membership.resolutions
);
create function membership.guard() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare m membership.meetings; n integer; y integer; a integer; result boolean;
begin
 if current_setting('transaction_isolation')<>'serializable' then raise exception 'Serializable membership required'; end if;
 if tg_table_name='exits' then
  if not exists(select from membership.members where member_id=new.member_id and joined_on<new.ended_on)
  then raise exception 'Exit before membership'; end if;
 elsif tg_table_name='meetings' then
  insert into membership.roll select new.meeting_id,b.member_id from membership.members b
   left join membership.exits e using(member_id) where b.joined_on<=new.record_on and
   (e.ended_on is null or e.ended_on>new.record_on);
  if not found then raise exception 'Empty voting roll'; end if;
 else
  select * into strict m from membership.meetings where meeting_id=new.meeting_id for update;
  if tg_table_name='votes' then
   if m.proposal_hash<>new.proposal_hash or not exists(select from membership.members
      where member_id=new.member_id and voting_login=session_user)
    or exists(select from membership.resolutions where meeting_id=m.meeting_id)
   then raise exception 'Wrong voter, motion or closed vote'; end if;
  elsif tg_when='BEFORE' then
   select count(*),count(*) filter(where v.assent),count(v.member_id) into n,y,a
    from membership.roll r left join membership.votes v using(meeting_id,member_id) where r.meeting_id=m.meeting_id;
   result:=a::bigint*1000000>=m.quorum_ppm::bigint*n and 2::bigint*y>a;
   if (new.eligible,new.yes_count,new.no_count,new.passed) is distinct from (n,y,a-y,result)
   then raise exception 'Wrong quorum or result'; end if;
  elsif new.passed then
   insert into membership.allocations
    select m.meeting_id,r.member_id,m.distributable_minor/new.eligible+
      (row_number() over(order by r.member_id)<=m.distributable_minor%new.eligible)::int
     from membership.roll r where meeting_id=m.meeting_id;
  end if;
 end if;
 return new;
end;
$$;
revoke all on function membership.guard() from public;
create trigger validate before insert on membership.exits for each row execute function membership.guard();
create trigger capture after insert on membership.meetings for each row execute function membership.guard();
create trigger ballot before insert on membership.votes for each row execute function membership.guard();
create trigger tally before insert on membership.resolutions for each row execute function membership.guard();
create trigger distribution after insert on membership.resolutions for each row execute function membership.guard();
--@include domains/shared/immutable.sql
do $acl$ begin
          if to_regrole('membership_service') is not null then
           revoke insert on membership.roll,membership.allocations,membership.votes from membership_service;
          end if;
        end; $acl$;
--@include domains/shared/history.sql
commit;
