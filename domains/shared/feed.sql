do $access$
begin
 if to_regrole('claims_@owner_feed') is not null then
   grant usage on schema @owner to claims_@owner_feed;
   grant select on @owner.outgoing to claims_@owner_feed;
 end if;
end;
$access$;
