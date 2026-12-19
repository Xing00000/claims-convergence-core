"""Black-box time and payment probes. Every query uses only a local owner's connection."""

import json
from dataclasses import replace
from datetime import timedelta
from decimal import Decimal
from uuid import uuid4

from postgres18 import one, rejects

from reference.exchange import Event, EventKey
from reference.finance_intake import accept
from reference.history import Cutoff
from reference.pg_delivery import EventHistory


def bank_case(db, receiver, unit, relay):
    """Simulate an external payment adapter that settled V1 before learning of V2."""
    request, journal = uuid4(), uuid4()
    at = one(db, "select clock_timestamp()")
    rows = [
        {
            "request_id": request,
            "idempotency_key": str(request),
            "payee_ref": "fixture",
            "submitted_at": at,
            "currency_code": "TWD",
            "requested_amount": Decimal(470000),
            "request_line_id": uuid4(),
            "benefit_scheme": "CORE",
            "benefit_version": "1",
            "benefit_code": "TEST",
            "component_code": "PRINCIPAL",
            "amount": Decimal(470000),
        }
    ]
    assert accept(db, rows) == accept(db, rows)
    body = {
        "submitted_on": at.date().isoformat(),
        "currency": "TWD",
        "amount": 470000,
        "units": [
            {
                "unit": str(unit),
                "principal": 470000,
                "decision": one(db, "select finance.fact('claim','adjustment',%s)->>'decision'", unit),
            }
        ],
    }
    event = Event(EventKey("claim", "principal", request), uuid4(), json.dumps(body))
    with rejects(receiver.db, "Unmatched principal"):
        receiver.accept(replace(event, body=json.dumps(dict(body, amount=400000))))
    assert receiver.accept(event) == receiver.accept(event)
    db.execute(
        """insert into finance.payable_events values
       (%s,2,'D1-approval','APPROVED',clock_timestamp(),'approver'),
       (%s,3,'D1-execution','EXECUTING',clock_timestamp(),'executor')""",
        (request, request),
    )
    db.execute(
        "insert into finance.disbursements values ('D1-bank',%s,'fixture','approver',current_date,470000)",
        (request,),
    )
    assert one(db, "select paid from finance.unit_balances where unit_id=%s", unit) == 0
    with db.transaction():
        db.execute(
            """insert into accounting.journal_lines values
          (%s,1,'CLAIMS_PAYABLE','TWD',470000),(%s,2,'BANK','TWD',-470000)""",
            (journal, journal),
        )
        db.execute(
            "insert into accounting.journal_entries values (%s,'D1-bank',current_date)", (journal,)
        )
        db.execute("insert into accounting.payment_postings values (%s,%s)", (request, journal))
    relay("claim", "finance", "adjustment", unit, 2)
    assert receiver.accept(event) == event.event_id
    assert db.execute(
        "select awarded,paid,outstanding,recovery_due from finance.unit_balances where unit_id=%s",
        (unit,),
    ).fetchone() == (450000, 470000, 0, 20000)
    print(
        "  P0 external payment fixture, posted 470000 vs revised 450000, recovery due 20000, retry and mismatch OK"
    )


def owner_clocks(owners, claims):
    """A newly recorded assertion cannot be observed at an earlier cutoff."""
    clocks = {**owners, "claim": claims}
    samples = {
        "applications": "proposals",
        "catalog": "calculation_rule_versions",
        "underwriting": "assessments",
        "billing": "movements",
        "policy_admin": "versions",
        "endorsements": "changes",
        "claim": "cover_adoptions",
        "finance": "accounting.journal_entries",
        "reinsurance": "receipts",
        "membership": "members",
        "directory": "party_versions",
        "documents": "versions",
        "registry": "catastrophes",
        "clinical": "metric_ids",
    }
    for owner, relation in samples.items():
        db = clocks[owner]
        relation = relation if "." in relation else f"{owner}.{relation}"
        valid, known = db.execute(
            f"""select lower(valid_period),recorded_at from {owner}.fact_times
           where relation_name=%s order by recorded_at limit 1""",
            (relation,),
        ).fetchone()

        def exists(day, stamp, db=db, owner=owner, relation=relation, known=known):
            return one(
                db,
                f"select exists(select from {owner}.known_facts(%s,%s,%s) where recorded_at=%s)",
                relation,
                day,
                stamp,
                known,
            )

        assert exists(valid, known) and not exists(valid, known - timedelta(microseconds=1))
        assert not exists(valid - timedelta(days=1), known)
        with rejects(db, "Immutable fact clock"):
            db.execute(f"delete from {owner}.fact_times where false")
    paths = {
        "catalog": "offer",
        "applications": "submitted",
        "underwriting": "ruling",
        "billing": "premium",
        "policy_admin": "term",
        "endorsements": "approved",
        "claim": "adjustment",
        "finance": "paid",
        "reinsurance": "paid",
    }
    for owner, topic in paths.items():
        db = clocks[owner]
        history = EventHistory(db, owner)
        src, key, day, known = db.execute(
            f"""select origin,object_id,valid_from,known_at from {owner}.timeline
         where topic=%s and revision=1 order by known_at limit 1""",
            (topic,),
        ).fetchone()
        assert history.as_of(src, topic, key, Cutoff(day, known)).revision == 1
        assert history.as_of(src, topic, key, Cutoff(day, known - timedelta(microseconds=1))) is None
        assert history.as_of(src, topic, key, Cutoff(day - timedelta(days=1), known)) is None
    print("  P0 business day and knowledge cutoff checked at 14 owners and 9 event paths OK")
