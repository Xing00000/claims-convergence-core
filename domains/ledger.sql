create function finance.confirm_v1() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.state_code='PAID' then
  insert into finance.outbox(topic,object_id,revision,body)
   select 'paid',new.request_id,1,jsonb_build_object('amount',d.paid_amount,'currency',p.currency_code,
     'bank_ref',new.event_ref,'paid_on',d.paid_on)
    from finance.payables p join finance.disbursements d using(request_id) where p.request_id=new.request_id;
  if not found then raise exception 'Unmatched remittance'; end if;
 end if;
 return new;
end;
$$;
revoke all on function finance.confirm_v1() from public;
create trigger confirm after insert on finance.payable_events for each row execute function finance.confirm_v1();

-- Match the journal to a real disbursement, including currency and both legs.
create table accounting.payment_postings (
 request_id uuid primary key references finance.disbursements(request_id),
 journal_id uuid not null unique references accounting.journal_entries
);
create function accounting.check_payment() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op<>'INSERT' or not exists(select from finance.disbursements d join finance.payables p using(request_id)
   join accounting.journal_entries j on j.journal_id=new.journal_id
   where p.request_id=new.request_id and j.source_ref=d.payment_ref and j.posted_on>=d.paid_on
     and (select count(*)=2 and bool_and(l.currency_code=p.currency_code and
         ((l.account_code='CLAIMS_PAYABLE' and l.signed_amount=d.paid_amount)
           or (l.account_code='BANK' and l.signed_amount=-d.paid_amount)))
          from accounting.journal_lines l where l.journal_id=new.journal_id))
 then raise exception 'Unmatched payment posting'; end if;
 return new;
end;
$$;
create trigger reconcile before insert or update or delete on accounting.payment_postings
 for each row execute function accounting.check_payment();
create trigger frozen before truncate on accounting.payment_postings for each statement execute function finance.block_truncate();
