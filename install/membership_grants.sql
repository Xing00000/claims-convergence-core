do $acl$ begin
          if to_regrole('membership_service') is not null then
           revoke insert on membership.roll,membership.allocations,membership.votes from membership_service;
          end if;
        end; $acl$;
