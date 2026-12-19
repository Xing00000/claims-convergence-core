begin isolation level serializable;
do $test$
declare
 c uuid:=gen_random_uuid(); p uuid:=gen_random_uuid(); j uuid:=uuidv7(); k uuid;
begin
 foreach k in array array[c,p] loop
  insert into finance.payable_lines values(gen_random_uuid(),k,'CORE','1','DEATH','PRINCIPAL',100);
  insert into finance.payables values(k,k::text,'TEST-PAYEE',clock_timestamp(),'TWD',100);
  insert into finance.payable_events(request_id,event_no,event_ref,state_code,actor_ref)
   values(k,1,'ACK/'||k,'ACCEPTED','intake');
 end loop;
 insert into finance.payable_events(request_id,event_no,event_ref,state_code,actor_ref,reason_code)
  values(c,2,'CANCEL/'||c,'CANCELLED','control','CANCEL_REQUEST');
 begin
  insert into finance.disbursements values('PAY/'||c,c,'holder','approver',current_date,100);
  raise exception 'cancelled payable accepted';
 exception when raise_exception then
  if sqlerrm not like 'FIN74: payment requires%' then raise; end if;
 end;
 insert into finance.payable_events(request_id,event_no,event_ref,state_code,actor_ref)
  values(p,2,'APPROVE/'||p,'APPROVED','approver');
 insert into finance.payable_events(request_id,event_no,event_ref,state_code,actor_ref)
  values(p,3,'EXEC/'||p,'EXECUTING','operator');
 insert into finance.disbursements values('PAY/'||p,p,'holder','approver',current_date,100);
 if not exists(select 1 from finance.v_response_events where request_id=p and event_no=3
   and state_code='PAID' and result_ref='PAY/'||p) then raise exception 'missing PAID response'; end if;
 insert into accounting.journal_lines values(j,1,'DR','TWD',100),(j,2,'CR','TWD',-100);
 insert into accounting.journal_entries values(j,'PAY/'||p,current_date);
 begin
  insert into accounting.journal_lines values(j,3,'DR','TWD',5),(j,4,'CR','TWD',-5);
  raise exception 'posted journal changed';
 exception when raise_exception then
  if sqlerrm not like 'FIN74: posted journal frozen%' then raise; end if;
 end;
end;
$test$;
set constraints all immediate;
rollback;
