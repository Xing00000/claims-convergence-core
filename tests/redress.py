"""Synthetic external instructions and bank responses, real local approvals and journals."""

import json
from dataclasses import replace
from datetime import timedelta
from decimal import Decimal
from uuid import uuid4

import psycopg
from postgres18 import one, rejects

from reference.exchange import Event, EventKey
from reference.finance_intake import accept
from reference.pg_redress import BankFeed, Reviewer
from reference.redress import Receipt, Recovery


def request_payment(db, receiver, unit, decision, amount):
    req = uuid4()
    at = one(db, "select clock_timestamp()")
    rows = [
        {
            "request_id": req,
            "idempotency_key": str(req),
            "payee_ref": "fixture",
            "submitted_at": at,
            "currency_code": "TWD",
            "requested_amount": Decimal(amount),
            "request_line_id": uuid4(),
            "benefit_scheme": "CORE",
            "benefit_version": "1",
            "benefit_code": "TEST",
            "component_code": "PRINCIPAL",
            "amount": Decimal(amount),
        }
    ]
    assert accept(db, rows) == accept(db, rows)
    body = {
        "submitted_on": at.date().isoformat(),
        "currency": "TWD",
        "amount": amount,
        "units": [{"unit": str(unit), "principal": amount, "decision": str(decision)}],
    }
    event = Event(EventKey("claim", "principal", req), uuid4(), json.dumps(body))
    with rejects(receiver.db, "Unmatched principal"):
        receiver.accept(replace(event, body=json.dumps(dict(body, amount=amount + 1))))
    db.execute(
        """insert into finance.payable_events values
        (%s,2,%s,'APPROVED',clock_timestamp(),'approver')""",
        (req, "approve/" + str(req)),
    )
    with rejects(db, "Missing claims principal"):
        execute(db, req)
    assert receiver.accept(event) == receiver.accept(event)
    return req


def execute(db, req):
    db.execute(
        """insert into finance.payable_events values
       (%s,3,%s,'EXECUTING',clock_timestamp(),'executor')""",
        (req, "execute/" + str(req)),
    )


def confirm(db, req, amount):
    ref = "bank/" + str(req)
    journal = uuid4()
    db.execute(
        """insert into finance.disbursements values
        (%s,%s,'fixture','approver',current_date,%s)""",
        (ref, req, amount),
    )
    with db.transaction():
        db.execute(
            """insert into accounting.journal_lines values
          (%s,1,'CLAIMS_PAYABLE','TWD',%s),(%s,2,'BANK','TWD',%s)""",
            (journal, amount, journal, -amount),
        )
        db.execute("insert into accounting.journal_entries values (%s,%s,current_date)", (journal, ref))
        db.execute("insert into accounting.payment_postings values (%s,%s)", (req, journal))


def settle_reversal(claims, db, receiver, reviewer, bank, relay, unit, original, denial):
    auth = Reviewer(reviewer)
    feed = BankFeed(bank)

    def send(n):
        return relay("claim", "finance", "adjustment", unit, n)

    def balance():
        return db.execute(
            """select awarded,paid,recovered,net_paid,outstanding,recovery_due
           from finance.unit_balances where unit_id=%s""",
            (unit,),
        ).fetchone()

    send(1)
    req = request_payment(db, receiver, unit, original, 250000)
    stale = request_payment(db, receiver, unit, original, 1)
    execute(db, req)
    with rejects(db, "Principal exceeds"):
        execute(db, stale)
    confirm(db, req, 250000)
    assert balance() == (250000, 250000, 0, 250000, 0, 0)
    ack = send(2)
    for _ in range(100):
        assert ack == send(2)
    assert balance() == (0, 250000, 0, 250000, 0, 250000)
    with rejects(db, "Unknown or stale"):
        execute(db, stale)
    order = Recovery(uuid4(), unit, denial, req, "TWD", Decimal(100000))
    with rejects(reviewer, "Recovery exceeds"):
        auth.authorize(replace(order, amount=Decimal(250001)))
    assert auth.authorize(order) == auth.authorize(order) == order.order
    with rejects(reviewer, "Conflicting recovery"):
        auth.authorize(replace(order, amount=Decimal(1)))
    with rejects(reviewer, "permission denied", "42501"):
        BankFeed(reviewer).receive(
            Receipt(order.order, "x", one(db, "select current_date"), "TWD", order.amount)
        )
    receipt = Receipt(order.order, "partial-1", one(db, "select current_date"), "TWD", order.amount)
    with rejects(bank, "Payment does not match"):
        feed.receive(replace(receipt, currency="USD"))
    with rejects(bank, "Invalid recovery date"):
        feed.receive(replace(receipt, received_on=receipt.received_on - timedelta(days=1)))
    journal = feed.receive(receipt)
    assert journal == feed.receive(receipt)
    with rejects(bank, "Conflicting bank"):
        feed.receive(replace(receipt, bank_ref="partial-2"))
    assert balance() == (0, 250000, 100000, 150000, 0, 150000)
    assert relay("finance", "claim", "recovered", order.order) == relay(
        "finance", "claim", "recovered", order.order
    )
    assert (
        one(claims, "select (claim.fact('finance','recovered',%s)->>'amount')::numeric", order.order)
        == 100000
    )
    later = replace(order, order=uuid4())
    competing = replace(later, order=uuid4())
    with psycopg.connect(reviewer.info.dsn, autocommit=True) as other:
        other.execute("set default_transaction_isolation=serializable")
        try:
            with reviewer.transaction(), other.transaction():
                auth.authorize(later)
                Reviewer(other).authorize(competing)
        except psycopg.errors.SerializationFailure:
            pass
        else:
            raise AssertionError("concurrent recovery overbooking")
    reserved = db.execute(
        "select order_id from finance.recovery_orders where order_id in (%s,%s)",
        (later.order, competing.order),
    ).fetchall()
    assert len(reserved) == 1
    later = replace(later, order=reserved[0][0])
    print("  P0 concurrent 100000 + 100000 against 150000, exactly one approved, 40001 OK")
    with rejects(reviewer, "Recovery exceeds unreserved"):
        auth.authorize(replace(later, order=uuid4()))
    send(3)
    assert balance() == (200000, 250000, 100000, 150000, 50000, 0)
    assert feed.receive(receipt) == journal
    with rejects(bank, "Unknown or stale"):
        feed.receive(replace(receipt, order=later.order, bank_ref="expired"))
    restored = one(
        claims, "select decision_id from adjudication.current_awards where review_unit_id=%s", unit
    )
    extra = request_payment(db, receiver, unit, restored, 50000)
    execute(db, extra)
    confirm(db, extra, 50000)
    assert balance() == (200000, 300000, 100000, 200000, 0, 0)
    excess = request_payment(db, receiver, unit, restored, 1)
    with rejects(db, "Principal exceeds"):
        execute(db, excess)
    assert (
        one(
            db,
            """select sum(signed_amount) from accounting.journal_lines where account_code='CLAIMS_PAYABLE'
        and journal_id in (
          select event_id from finance.inbox_v1 where topic='adjustment' and object_id=%s
          union all select journal_id from accounting.payment_postings where request_id in (%s,%s)
          union all select %s::uuid)""",
            unit,
            req,
            extra,
            journal,
        )
        == 0
    )
    print(
        "  P0 100 retries, posted 250000, partial recovery 100000, reinstated 200000, supplement 50000, open ledger=0 OK"
    )
