create view registry.outgoing as
 select catastrophe_id as object_id, 1::bigint as revision, '{}'::jsonb as payload
 from registry.catastrophes;
