"""A prepaid product sold by two carriers. No shared tables or database links."""

from contextlib import contextmanager
from dataclasses import replace
from datetime import date, timedelta
from decimal import Decimal
from uuid import uuid4

from postgres18 import one, rejects
from scenarios import originate

from reference.federation import Federated
from reference.lifecycle import (
    Cession,
    Change,
    Remittance,
    Renewal,
    apply,
    changed,
    collect,
    coverage_at,
    invoice,
    issue,
    quote,
    recover,
    underwrite,
)
from reference.pg_lifecycle import Local, PolicyBook, Released, paid_basis


@contextmanager
def invalid(message):
    try:
        yield
    except ValueError as exc:
        assert message in str(exc), str(exc)
    else:
        raise AssertionError("expected " + message)


def joint(offer, owner, mutual, alice, bob):
    p = offer.current()
    mandate, first, second = [uuid4() for _ in range(3)]
    owner.execute("""grant usage on schema mutual to alice,bob;
        grant execute on function mutual.sign(uuid,text) to alice,bob""")
    mutual.execute(
        "insert into mutual.mandates values(%s,%s,%s,%s)",
        (mandate, p.rule_id, p.product_ref, p.terms_hash),
    )
    mutual.execute("insert into mutual.members values(%s,%s,'alice',600000)", (mandate, first))
    wrapper = Federated(offer, mutual, mandate)
    with rejects(alice, "Invalid signature"):
        alice.execute(
            "select mutual.sign(%s,mutual_digest.d) from (values (%s)) mutual_digest(d)",
            (mandate, one(mutual, "select mutual.digest(%s)", mandate)),
        )
    mutual.execute("insert into mutual.members values(%s,%s,'bob',400000)", (mandate, second))
    digest = one(mutual, "select mutual.digest(%s)", mandate)
    with rejects(alice, "Invalid signature"):
        alice.execute("select mutual.sign(%s,%s)", (mandate, "f" * 64))
    alice.execute("select mutual.sign(%s,%s)", (mandate, digest))
    with rejects(mutual, "Signed roster"):
        mutual.execute("insert into mutual.members values(%s,uuidv7(),'late',1)", (mandate,))
    with invalid("missing joint"):
        wrapper.current()
    with rejects(mutual, "Unsigned mandate"):
        mutual.execute("insert into mutual.contracts values(uuidv7(),uuidv7(),%s)", (mandate,))
    bob.execute("select mutual.sign(%s,%s)", (mandate, digest))
    assert wrapper.current() == p
    return wrapper, first, second


def journey(relay, reviewers, svc, owner, alice, bob, source, sink, send, rule, party, proof):
    plain = Released(source.db, rule)
    m = svc["mutual"]
    offer, first, second = joint(plain, owner, m, alice, bob)
    day = date.today()
    start = day - timedelta(days=20)
    end = day + timedelta(days=345)
    key, policy, coverage, case = [uuid4() for _ in range(4)]
    apps, _uw, bill, changes, ri = [
        Local(svc[n])
        for n in ("applications", "underwriting", "billing", "endorsements", "reinsurance")
    ]
    book = PolicyBook(svc["policy_admin"])
    q = apps.save(quote(offer, key, 10000, "USD", start, end, start))
    assert q == quote(plain, key, 10000, "USD", start, end, start)
    insured = party
    proposal, decision, paid, dependent, rider, building, warehouse, party = originate(
        svc, relay, reviewers, q, coverage, party, proof
    )
    with invalid("expired"):
        underwrite(q, proposal, True, proof, day)
    with invalid("underwriting approval"):
        invoice(q, underwrite(q, proposal, False, proof, start))
    with invalid("premium mismatch"):
        collect(invoice(q, decision), uuid4(), 9999, "USD", start)
    assert bill.save(paid) == paid
    with invalid("conflicting"):
        bill.save(replace(paid, payment_id=uuid4()))
    with invalid("wrong or late"):
        issue(book, offer, q, decision, replace(paid, application_id=uuid4()), policy, "A", coverage)
    issued = issue(book, offer, q, decision, paid, policy, "A", coverage)
    assert issued == issue(book, offer, q, decision, paid, policy, "A", coverage)
    with invalid("incomplete issuer"):
        offer.map_policy(issued, {first: "A1"})
    offer.map_policy(issued, {first: "A1", second: "B1"})
    offer.map_policy(issued, {first: "A1", second: "B1"})
    with invalid("conflicting issuer"):
        offer.map_policy(issued, {first: "A1", second: "C1"})
    assert one(m, "select count(distinct policy_id) from mutual.policy_aliases") == 1
    with rejects(m, "duplicate key", "23505"):
        m.execute(
            "insert into mutual.policy_aliases values(%s,%s,'A1',%s,%s)",
            (offer.mandate, first, policy, coverage),
        )
    assert send("policy_admin", coverage) == send("policy_admin", coverage)
    if svc["billing"].info.dbname == m.info.dbname:
        with rejects(bill.db, "permission denied", "42501"):
            bill.db.execute("select * from underwriting.decisions")
    print(
        "  60/40 joint launch, partial mandate, changed consent, decline, wrong premium and issue retry OK"
    )

    def transmit(state):
        for dest in ("endorsements", "claim", "reinsurance"):
            relay("policy_admin", dest, "term", state.policy_id, state.revision)

    transmit(issued)
    send("policy_admin", rider)
    send("policy_admin", building)

    def amend(base, op, effective, terms="b" * 64):
        command = Change(uuid4(), base.policy_id, base.revision, op, effective, terms, uuid4())
        expected = changed(base, command)
        changes.db.execute(
            "insert into endorsements.requests values(%s,%s,%s,%s,%s,%s,'consent',uuidv7())",
            (command.change_id, base.policy_id, base.revision, op, effective, terms),
        )
        with rejects(changes.db, "Independent matching"):
            changes.save(command)
        approved = Local(reviewers["endorsements"]).save(command)
        with rejects(book.db, "Missing endorsements"):
            apply(book, approved)
        relay("endorsements", "policy_admin", "approved", command.change_id)
        assert apply(book, approved) == expected == apply(book, approved)
        transmit(expected)
        return expected

    amended = amend(issued, "AMEND", start + timedelta(days=2))
    with invalid("conflicting amendment"):
        apply(book, Change(uuid4(), policy, 1, "CANCEL", day, issued.terms_hash, proof))
    lapsed = amend(amended, "LAPSE", start + timedelta(days=3))
    with invalid("no active"):
        coverage_at(book, policy, lapsed.effective_on)
    active = amend(lapsed, "REINSTATE", day)
    assert coverage_at(book, policy, start) == issued
    assert coverage_at(book, policy, day) == active
    with rejects(sink.db, "No active cover"):
        sink.register(uuid4(), lapsed, lapsed.effective_on, party, {})
    with rejects(sink.db, "No active cover"):
        sink.register(uuid4(), active, end, party, {})
    assert (
        sink.register(case, active, day, party, {"employed": True})
        == case
        == sink.register(case, active, day, party, {"employed": True})
    )
    with rejects(sink.db, "Conflicting loss"):
        sink.register(case, issued, start, party, {"employed": True})
    with rejects(book.db, "Invalid policy history"):
        book.save(replace(active, revision=9, command_id=uuid4()))
    for cid, subject, flags in [
        (building, party, {"fire": True}),
        (coverage, dependent, {}),
        (rider, party, {"accident": True}),
        (rider, party, {"employed": True}),
    ]:
        with rejects(sink.db, "Wrong subject"):
            sink.register(uuid4(), replace(active, coverage_id=cid), day, subject, flags)
    with rejects(sink.db, "Wrong contract"):
        sink.register(uuid4(), issued, lapsed.effective_on, party, {"employed": True})
    sink.register(
        uuid4(), replace(active, coverage_id=rider), day, party, {"employed": True, "accident": True}
    )
    sink.register(uuid4(), replace(active, coverage_id=building), day, warehouse, {"fire": True})
    treaty_id = uuid4()
    ri.db.execute(
        "insert into reinsurance.treaties values(%s,%s,uuidv7(),%s,%s,'TWD',250000,1000)",
        (treaty_id, first, start, end),
    )
    with rejects(ri.db, "Outside treaty"):
        ri.save(Cession(policy, first, treaty_id, 300000))
    treaty = ri.save(Cession(policy, first, treaty_id, 250000))
    mature = amend(active, "MATURE", end)
    with invalid("invalid transition"):
        amend(mature, "REINSTATE", end)
    with invalid("no active"):
        coverage_at(book, policy, end)
    assert coverage_at(book, policy, day) == active
    successor = uuid4()
    next_q = apps.save(quote(offer, uuid4(), 11000, "USD", end, end + timedelta(days=365), end))
    next_coverage = uuid4()
    _, next_decision, next_payment, *_ = originate(
        svc, relay, reviewers, next_q, next_coverage, insured, uuid4(), party
    )
    new_term = issue(book, offer, next_q, next_decision, next_payment, successor, "A-2", next_coverage)
    offer.map_policy(new_term, {first: "A2", second: "B2"})
    with rejects(book.db, "Renewal requires"):
        book.save(Renewal(successor, policy))
    book.save(Renewal(policy, successor))
    assert coverage_at(book, successor, end).policy_id == successor
    transmit(new_term)
    surrendered = amend(new_term, "SURRENDER", end + timedelta(days=30), new_term.terms_hash)
    with invalid("no active"):
        coverage_at(book, successor, surrendered.effective_on)
    with invalid("invalid transition"):
        amend(surrendered, "REINSTATE", surrendered.effective_on, surrendered.terms_hash)

    print(
        "  renewal, actual policy to claim, amendment, gap, lapse, reinstatement, maturity and historical cover OK"
    )
    return (case, coverage, insured, party), treaty, offer


def settle(svc, db, finance, rows, treaty, offer, relay):
    request = rows[0]["request_id"]
    assert relay("claim", "finance", "principal", request) == relay(
        "claim", "finance", "principal", request
    )
    unit, decision, principal, original, ccy = finance.execute(
        "select unit_id,decision_id,principal,award_principal,award_currency from finance.principal_units where request_id=%s",
        (request,),
    ).fetchone()
    assert decision and (principal, original, ccy) == (2, 1, "USD")
    with rejects(finance, "Unknown or stale"):
        finance.execute(
            """insert into finance.payable_events values
            (%s,2,'approval','APPROVED',clock_timestamp(),'approver'),
            (%s,3,'execution','EXECUTING',clock_timestamp(),'executor')""",
            (request, request),
        )
    relay("claim", "finance", "adjustment", unit)
    relay("claim", "reinsurance", "request", request)
    with invalid("unconfirmed payment"):
        paid_basis(svc["reinsurance"], request)
    finance.execute(
        """insert into finance.payable_events values
        (%s,2,'approval','APPROVED',clock_timestamp(),'approver'),
        (%s,3,'execution','EXECUTING',clock_timestamp(),'executor')""",
        (request, request),
    )
    finance.execute(
        """insert into finance.disbursements values
        ('bank',%s,'payee','approver',current_date,3)""",
        (request,),
    )
    relay("finance", "reinsurance", "paid", request)
    with rejects(finance, "Unmatched payment posting"), finance.transaction():
        wrong = uuid4()
        finance.execute(
            "insert into accounting.journal_lines values(%s,1,'CLAIMS_PAYABLE','TWD',4),(%s,2,'BANK','TWD',-4)",
            (wrong, wrong),
        )
        finance.execute(
            "insert into accounting.journal_entries values(%s,'bank',current_date)", (wrong,)
        )
        finance.execute("insert into accounting.payment_postings values(%s,%s)", (request, wrong))
    with finance.transaction():
        journal = uuid4()
        finance.execute(
            "insert into accounting.journal_lines values(%s,1,'CLAIMS_PAYABLE','TWD',3),(%s,2,'BANK','TWD',-3)",
            (journal, journal),
        )
        finance.execute(
            "insert into accounting.journal_entries values(%s,'bank',current_date)", (journal,)
        )
        finance.execute("insert into accounting.payment_postings values(%s,%s)", (request, journal))
    assert finance.execute(
        "select awarded,paid,outstanding from finance.unit_balances where unit_id=%s", (unit,)
    ).fetchone() == (100, 1, 99)
    print("  P0 USD 100 award, stale blocked, TWD 2 principal + 1 interest, USD 1 paid and 99 open OK")
    paid = paid_basis(svc["reinsurance"], request)
    ri = Local(svc["reinsurance"])
    with invalid("unknown cedent"):
        offer.basis(paid, uuid4())
    share = ri.save(offer.basis(paid, treaty.cedent_id)).issuer_ppm
    with rejects(ri.db, "Incorrect quota"):
        ri.save(recover(paid, treaty, 1000000))
    with invalid("invalid cession"):
        recover(replace(paid, policy_id=uuid4()), treaty, share)
    debt = ri.save(recover(paid, treaty, share))
    assert ri.save(debt) == debt and debt.amount == Decimal("0.4500") and paid.amount == 3
    receipt = Remittance(
        request,
        treaty.cedent_id,
        uuid4(),
        debt.amount,
        debt.currency,
        one(finance, "select current_date"),
    )
    with rejects(ri.db, "remittance mismatch"):
        ri.save(replace(receipt, received_on=receipt.received_on - timedelta(days=1)))
    with rejects(ri.db, "remittance mismatch"):
        ri.save(replace(receipt, amount=Decimal("0.45001")))
    assert ri.save(receipt) == ri.save(receipt)
    print("  bank PAID before recovery, 3 x 60% x 25% = 0.4500, no double booking")
