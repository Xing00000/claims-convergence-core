"""Cross-domain negative cases with only per-domain connections."""

from datetime import timedelta
from uuid import uuid4

from postgres18 import one, rejects
from reference.lifecycle import Proposal, underwrite, invoice, collect


def originate(svc, relay, reviewers, q, main, party, proof, subject_key=None):
    apps, uw, bill = svc["applications"], svc["underwriting"], svc["billing"]
    k, start, end = q.application_id, q.valid_from, q.valid_until
    applicant = party
    party = subject_key or uuid4()
    member, dependent, warehouse, rider, building, pool = [uuid4() for _ in range(6)]
    with apps.transaction():
        apps.execute("insert into applications.pools values(%s,%s,500000)", (k, pool))
        for ref, kind in [(party, "PERSON"), (dependent, "PERSON"), (warehouse, "PROPERTY")]:
            apps.execute(
                "insert into applications.subjects values(%s,%s,%s,%s)",
                (k, ref, kind, applicant if ref == party else uuid4()),
            )
        for ref, code, scope, kind, parent in [
            (main, "G", "GROUP", "BASE", None),
            (rider, "G1", "GROUP", "RIDER", main),
            (building, "P", "NON_GROUP", "BASE", None),
        ]:
            apps.execute(
                "insert into applications.sections values(%s,%s,%s,%s,%s,%s,%s)",
                (k, ref, code, scope, kind, parent, pool),
            )

        def bind(coverage, subject, starts, ends, person, units):
            apps.execute(
                "insert into applications.bindings values(%s,%s,%s,%s,%s,%s,%s)",
                (k, coverage, subject, starts, ends, person, units),
            )

        bind(main, party, start, end, member, 4)
        until = start + timedelta(days=10)
        bind(main, dependent, start, until, member, 2)
        with rejects(apps, "Invalid scope"):
            bind(main, dependent, start + timedelta(days=1), end, member, 2)
        with rejects(apps, "Invalid scope"):
            bind(rider, dependent, start, end, member, 2)
        with rejects(apps, "Invalid scope"):
            bind(main, warehouse, start, end, member, 2)
        bind(rider, party, start, end, member, 1)
        bind(building, warehouse, start, end, None, q.premium // 1000 - 7)
        for cov, sub, fact in [
            (main, party, "employed"),
            (rider, party, "accident"),
            (building, warehouse, "fire"),
        ]:
            apps.execute(
                "insert into applications.conditions values(%s,%s,%s,%s,%s,%s,true)",
                (k, cov, sub, start, uuid4(), fact),
            )
        with rejects(apps, "Expired"):
            apps.execute(
                "insert into applications.proposals values(%s,%s,%s,%s)", (k, party, proof, end)
            )
        proposal = Proposal(k, applicant, proof, start)
        apps.execute(
            "insert into applications.proposals values(%s,%s,%s,%s)", (k, applicant, proof, start)
        )
        with rejects(apps, "Closed"):
            bind(building, uuid4(), start, end, None, 1)
    for dest in ["underwriting", "policy_admin"]:
        assert relay("applications", dest, "submitted", k) == relay(
            "applications", dest, "submitted", k
        )
    decision = underwrite(q, proposal, True, proof, start)

    def assess(c, s, risk):
        uw.execute(
            "insert into underwriting.assessments values(%s,%s,%s,%s,%s,%s,%s)",
            (k, c, s, start, proof, risk, start),
        )

    with rejects(uw, "Unknown exposure"):
        assess(building, party, "STANDARD")
    for c, s in [(main, party), (main, dependent), (building, warehouse)]:
        assess(c, s, "STANDARD")
    assess(rider, party, "REFER")
    with rejects(uw, "Incomplete"):
        uw.execute("insert into underwriting.decisions values(%s,true,%s,%s)", (k, proof, start))
    sql = "insert into underwriting.reviews values(%s,%s,%s,%s,true,%s,'RISK_VERIFIED')"
    with rejects(uw, "Independent referral"):
        uw.execute(sql, (k, rider, party, start, start))
    for invalid_reason in ("同意承保", "NOT_A_CODE", "RISK_EXCEEDED"):
        with rejects(reviewers["underwriting"], "check constraint", "23514"):
            reviewers["underwriting"].execute(sql.replace("RISK_VERIFIED", invalid_reason),
                                               (k, rider, party, start, start))
    reviewers["underwriting"].execute(sql, (k, rider, party, start, start))
    uw.execute("insert into underwriting.decisions values(%s,true,%s,%s)", (k, proof, start))
    with rejects(bill, "Missing underwriting"):
        bill.execute("insert into billing.invoices values(%s,1,'USD')", (k,))
    for dest in ["billing", "policy_admin"]:
        relay("underwriting", dest, "ruling", k)
    with rejects(bill, "Invoice disagrees"):
        bill.execute("insert into billing.invoices values(%s,1,'USD')", (k,))
    due = invoice(q, decision)
    bill.execute("insert into billing.invoices values(%s,%s,'USD')", (k, due.premium))
    half = q.premium // 2
    for n in (1, 2):
        bill.execute("insert into billing.dues values(%s,%s,%s,%s)", (k, n, start, half))

    def move(n, i, amt, ref=None):
        uid = uuid4()
        bill.execute(
            "insert into billing.movements values(%s,%s,%s,%s,%s,%s,%s,'USD',%s)",
            (uid, k, i, n, str(uid), start, amt, ref),
        )
        return uid

    first = move(1, 1, half)
    with rejects(bill, "Collection not reconciled"):
        bill.execute(
            "insert into billing.collections values(%s,uuidv7(),%s,'USD',%s)", (k, q.premium, start)
        )
    with rejects(bill, "Invalid collection"):
        move(2, 1, 1)
    with rejects(bill, "Invalid collection"):
        move(2, 1, -1, first)
    move(2, 1, -half, first)
    move(3, 1, half)
    last = move(4, 2, half)
    with rejects(bill, "Premium mismatch"):
        bill.execute(
            "insert into billing.collections values(%s,uuidv7(),%s,'EUR',%s)", (k, q.premium, start)
        )
    cash = collect(due, last, q.premium, "USD", start)
    bill.execute(
        "insert into billing.collections values(%s,%s,%s,'USD',%s)", (k, last, q.premium, start)
    )
    relay("billing", "policy_admin", "premium", k)
    print(
        "  one contract, three sections, four exposures, rider/parent, eligibility dates, independent referral and cash restitution OK"
    )
    return proposal, decision, cash, dependent, rider, building, warehouse, party


def governance(owner, svc, alice, bob):
    owner.execute("""grant usage on schema membership to alice,bob;
        grant insert on membership.votes to alice,bob""")
    a, b, meeting = [uuid4() for _ in range(3)]
    for actor, key in [("alice", a), ("bob", b)]:
        svc.execute(
            "insert into membership.members values(%s,current_date-1,uuidv7(),%s)", (key, actor)
        )
    svc.execute(
        "insert into membership.meetings values(%s,current_date,repeat('a',64),750000,'TWD',101)",
        (meeting,),
    )
    ballot = "insert into membership.votes values(%s,%s,repeat('a',64),true)"
    with rejects(alice, "Wrong voter"):
        alice.execute(ballot, (meeting, b))
    with rejects(svc, "permission denied", "42501"):
        svc.execute("insert into membership.allocations values(%s,%s,10000)", (meeting, a))
    alice.execute(ballot, (meeting, a))
    with rejects(svc, "Wrong quorum"):
        svc.execute("insert into membership.resolutions values(%s,2,1,0,true)", (meeting,))
    with rejects(alice, "duplicate key", "23505"):
        alice.execute(ballot, (meeting, a))
    bob.execute(ballot, (meeting, b))
    svc.execute("insert into membership.resolutions values(%s,2,2,0,true)", (meeting,))
    with rejects(bob, "closed vote"):
        bob.execute(ballot, (meeting, b))
    assert one(
        svc, "select array_agg(amount_minor order by amount_minor) from membership.allocations"
    ) == [50, 51]
    print(
        "  membership voting snapshot, unauthorized ballot, duplicate, quorum, 101 minor units conserved OK"
    )


def shared_limit(connect, name, db, registered, refs):
    """Only pre-existing review contexts are fixtures. The guard runs in origin mode."""
    case, coverage, person, subject = registered
    assert (
        one(db, "select party_id from policy.subject_parties where subject_id=%s", subject)
        == person
        != subject
    )
    policy, pool = db.execute(
        """select policy_id,pool_id from claim.loss_cover join claim.policy_claims
                               using(claim_id) where claim_id=%s""",
        (case,),
    ).fetchone()
    assert one(db, "select adjudication.pool_used(%s,%s)", policy, pool) == 100
    other, section, risk = db.execute(
        """select claim_id,coverage_id,subject_id from claim.loss_cover
                                      where pool_id=%s and subject_id<>%s""",
        (pool, subject),
    ).fetchone()
    rule, proof, _ = refs
    decision, run, unit = uuid4(), uuid4(), uuid4()
    with connect(name, "bootstrap") as seed, seed.transaction():
        seed.execute("set local session_replication_role=replica")
        seed.execute(
            "insert into claim.claim_review_units values(%s,%s,%s,%s,'B','O')",
            (unit, other, section, risk),
        )
        seed.execute(
            """insert into adjudication.claim_calculations values(
               %s,%s,%s,current_date,now(),now(),%s,'engine',4901)""",
            (run, unit, rule, proof),
        )
        seed.execute(
            "insert into claim.run_cover select %s,claim_id,contract_revision from claim.loss_cover where claim_id=%s",
            (run, other),
        )
        seed.execute(
            """insert into adjudication.claim_decisions values(
               %s,4901,null,%s,now(),'APPROVED',null,'reviewer')""",
            (decision, run),
        )
    with rejects(db, "Shared contract limit exceeded"):
        db.execute("insert into adjudication.decision_seals values(%s,now())", (decision,))
    assert one(db, "select adjudication.pool_used(%s,%s)", policy, pool) == 100
    print("  first subject 100 + second subject 4901 > shared 5000 rejected")


def compare_terms(db, case):
    from reference.coverage import assess
    from reference.pg_delivery import TermHistory

    history = TermHistory(db)
    policy = one(db, "select policy_id from claim.policy_claims where claim_id=%s", case)
    terms = history.terms(policy)
    assert len(terms) == 5
    for coverage, subject, day, flags, revision in db.execute(
        """select coverage_id,subject_id,loss_on,facts,contract_revision
             from claim.loss_cover join claim.policy_claims using(claim_id) where policy_id=%s""",
        (policy,),
    ):
        eligible = assess(history, policy, coverage, subject, day, flags)
        assert eligible.revision == revision
        for fact in flags:
            try:
                assess(history, policy, coverage, subject, day, dict(flags, **{fact: False}))
            except ValueError as exc:
                assert "failed condition" in str(exc)
            else:
                raise AssertionError("condition silently ignored")
    print("  Python coverage replay agrees with stored main, rider and property evidence")


def benefit_guards(db, registered, refs):
    """Exercise the extra five-table capability with normal triggers and FKs."""
    case, _, person, _ = registered
    _, proof, _ = refs
    check = uuid4()
    db.execute("insert into product.criterion_outcomes values('ANNUITY','YES','符合年金資格')")
    db.execute(
        """insert into claim.benefit_checks
        values(%s,%s,'ANNUITY',current_date,'YES',clock_timestamp())""",
        (check, person),
    )
    db.execute("insert into claim.check_evidence values(%s,%s)", (check, proof))
    earlier = uuid4()
    db.execute(
        """insert into claim.benefit_checks
        values(%s,%s,'ANNUITY',current_date,'YES',now()-interval '1 day')""",
        (earlier, person),
    )
    with rejects(db, "late or already bound"):
        db.execute("insert into claim.check_evidence values(%s,%s)", (earlier, proof))
    decision = one(db, """select decision_id from adjudication.pool_basis where claim_id=%s""", case)
    installment = one(db, "select installment_id from entitlement.benefit_installments")
    with rejects(db, "Decision package sealed"):
        db.execute(
            "insert into adjudication.decision_checks values(%s,%s,'CURRENT')", (decision, check)
        )
    with rejects(db, "Allocation sealed"):
        db.execute("insert into entitlement.installment_checks values(%s,%s)", (installment, check))
    print("  proof chronology and post-seal decision/installment changes rejected")
