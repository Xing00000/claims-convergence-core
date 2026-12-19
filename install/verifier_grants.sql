-- One independent login per enabled scope. No table or partner DB privileges.
do $grants$
declare who text;
begin
 foreach who in array array['claims_release_verifier','claims_run_verifier',
    'claims_split_verifier','claims_reserve_verifier','claims_payment_verifier']
 loop
   if to_regrole(who) is not null then
     execute format('grant usage on schema claim to %I',who);
     execute format('grant execute on function claim.approve84(text,uuid,jsonb) to %I',who);
   end if;
 end loop;
end;
$grants$;
