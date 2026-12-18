-- Pure wire predicates. Install a local copy for each consumer. No remote FK.
create function @owner.valid_selection(options jsonb, programs jsonb, choices jsonb, schedule jsonb)
 returns boolean language sql immutable set search_path=pg_catalog as $$
 select coalesce(jsonb_typeof(options)='array' and jsonb_typeof(programs)='array'
   and jsonb_typeof(choices)='object' and jsonb_typeof(schedule)='array'
   and (jsonb_array_length(options)>0 or (choices='{}' and programs='[]'))
   and not exists(
    select from jsonb_each(choices) c where jsonb_typeof(c.value)<>'string'
     or not exists(select from jsonb_array_elements(programs) p, jsonb_array_elements(schedule) b
                   where p->>'program'=c.key and p->>'section_code'=b->>'code'))
   and not exists(
    select from jsonb_array_elements(schedule) b where jsonb_array_length(options)>0 and
     (select count(*) from jsonb_array_elements(programs) p join jsonb_array_elements(options) o
        on p->>'program'=o->>'program' and choices->(p->>'program')=o->'option_code'
      where p->>'section_code'=b->>'code' and o->'minor_digits'=b->'minor_digits'
       and (o->>'scope_kind'<>'LOCATION' or b->>'location_id' is not null)
       and case o->>'rate_basis' when 'SUM_INSURED' then (b->>'sum_insured_minor')::bigint>0
         when 'INSURED_VALUE' then (b->>'insured_value_minor')::bigint>0 else true end)<>1),false)
$$;
