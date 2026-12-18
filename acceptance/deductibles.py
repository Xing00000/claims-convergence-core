"""D1 exercise. All writes use normal logins, real checks, no replica mode."""

import json
from dataclasses import asdict, replace
from datetime import date, timedelta
from itertools import permutations
from uuid import uuid4

import psycopg
from postgres18 import one, rejects
from psycopg.types.json import Jsonb

from services.deductibles import Acceptance, Choice, Option, Result, total
from services.delivery import Key
from services.lifecycle import (
    Change,
    Proposal,
    apply,
    collect,
    invoice,
    issue,
    quote,
    underwrite,
)
from services.pg_deductibles import Deductibles
from services.pg_lifecycle import Local, PolicyBook, Released

START = date(2024, 2, 29)
END = date(2027, 3, 1)
PLANS = {
    "MAX": ("POLICY", "EVENT", Option("MAX", 50000, 100000, "LOSS")),
    "SITE": ("LOCATION", "EVENT", Option("MAX", 50000, 100000, "LOSS")),
    "FIX": ("POLICY", "POLICY_YEAR", Option("FIXED", 100000)),
    "INS": ("SUBJECT", "TERM", Option("RATE", rate_ppm=20000, rate_basis="SUM_INSURED")),
    "VAL": ("SUBJECT", "EVENT", Option("RATE", rate_ppm=10000, rate_basis="INSURED_VALUE")),
    "FIRST": ("SECTION", "EVENT", Option("FIXED", 200000, share_ppm=600000)),
    "LAST": ("SECTION", "EVENT", Option("FIXED", 200000, share_ppm=600000, steps="DSL")),
    "CAP": (
        "SECTION",
        "UNIT",
        Option("RATE", rate_ppm=100000, rate_basis="LOSS", limit_minor=500000, steps="LDS"),
    ),
    "BAND": (
        "POLICY",
        "EVENT",
        Option("RATE", rate_ppm=100000, rate_basis="LOSS", floor_minor=100, ceiling_minor=10000),
    ),
}


def publish(author, verifier, checker, sources, sinks, relay, proof):
    rule, clause, version, model = [uuid4() for _ in range(4)]
    with author.transaction():
        author.execute("insert into catalog.clauses values(%s,'D1','Property')", (clause,))
        author.execute(
            "insert into catalog.clause_versions values(%s,%s,'1',%s)", (version, clause, proof)
        )
        author.execute("insert into catalog.clause_benefits values(%s,'TEST')", (version,))
        author.execute(
            """insert into catalog.calculation_rule_versions
          values(%s,'D1','1',%s,null,now(),'sha256:'||repeat('d',64),1000,'TWD',array['loss'])""",
            (rule, START),
        )
        author.execute(
            "insert into catalog.benefit_rules values(%s,'D1',%s,'TEST',false)", (rule, version)
        )
        author.execute(
            "insert into catalog.award_requirements values(%s,'NONE','RULE',null,null,'D1',0)", (rule,)
        )
        author.execute("insert into catalog.pc_rule_requirements values(%s,'NONE')", (rule,))
        author.execute("insert into catalog.benefit_criteria values(%s,'PROPERTY')", (rule,))
        author.execute("insert into catalog.criterion_outcomes values('PROPERTY','YES')")
        for entity in ("claim_review_units", "review_unit_incidents"):
            author.execute("insert into catalog.rule_fact_inputs values(%s,%s,false)", (rule, entity))
        author.execute("insert into rules.model_versions values(%s,'property','1','CORE-2')", (model,))
        author.execute("insert into rules.nodes values(%s,'gross')", (model,))
        author.execute("insert into rules.outputs values(%s,'PAYABLE','gross')", (model,))
        author.execute("insert into rules.constants values(%s,'gross','MONEY','100')", (model,))
        author.execute("insert into rules.bindings values(%s,%s)", (model, rule))
        for code in ("FIRE", "FLOOD"):
            author.execute("insert into catalog.deductible_sections values(%s,%s,'CAT')", (rule, code))
        for code, (scope, period, o) in PLANS.items():
            author.execute(
                """insert into catalog.deductible_options
               values(%s,'CAT',%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,0)""",
                (
                    rule,
                    code,
                    o.method,
                    o.fixed_minor,
                    o.rate_ppm,
                    o.rate_basis,
                    o.floor_minor,
                    o.ceiling_minor,
                    scope,
                    period,
                    o.share_ppm,
                    o.limit_minor,
                    o.steps,
                ),
            )
        for bad in (
            "'MAX',1,null,null",
            "'FIXED',-1,null,null",
            "'RATE',null,1000001,'LOSS'",
            "'RATE',null,10000,null",
            "'RATE',null,10000,'INSURED_VALUE'",
        ):
            with rejects(author, "check constraint", "23514"):
                author.execute(
                    "insert into catalog.deductible_options values(%s,'CAT','bad',"
                    + bad
                    + ",null,null,'POLICY','EVENT')",
                    (rule,),
                )
    packet = one(author, "select rules.proposal85(%s,%s,'owner')::text", rule, proof)
    assert len(json.loads(packet)["catalog.deductible_options"]) == len(PLANS)
    verifier.execute("select catalog.approve84('RELEASE',%s,%s::jsonb)", (rule, packet))
    author.execute(
        "insert into catalog.rule_release_events values(%s,'PUBLISH',now(),'owner',%s)", (rule, proof)
    )
    with rejects(author, "released product"):
        author.execute("insert into catalog.deductible_sections values(%s,'OTHER','CAT')", (rule,))
    key = Key("catalog", rule)
    message = sources["catalog"].read(key)
    checker.execute("select claim.approve84('RELEASE',%s,%s::jsonb)", (rule, message.payload))
    with rejects(sinks["catalog"].db, "missing or mismatched"):
        sinks["catalog"].receive(replace(message, payload=message.payload.replace('"MAX"', '"MIN"')))
    sinks["catalog"].receive(message)
    for dest in ("applications", "policy_admin"):
        relay("catalog", dest, "offer", rule)
    return Released(sources["catalog"].db, rule), clause, version


def originate(svc, reviewers, relay, offer, send, proof):
    apps, uw, bill = (svc[n] for n in ("applications", "underwriting", "billing"))
    app, policy, pool, fire, flood, a, b, site = [uuid4() for _ in range(8)]
    q = Local(apps).save(quote(offer, app, 4000, "TWD", START, END, START))
    apps.execute("insert into applications.pools values(%s,%s,100000000,0)", (app, pool))
    for subject, place in [(a, site), (b, uuid4())]:
        apps.execute(
            "insert into applications.subjects values(%s,%s,'PROPERTY',uuidv7())", (app, subject)
        )
        apps.execute(
            "insert into applications.valuations values(%s,%s,%s,6000000,10000000)",
            (app, subject, place),
        )
    for cov, code in ((fire, "FIRE"), (flood, "FLOOD")):
        apps.execute(
            "insert into applications.sections values(%s,%s,%s,'NON_GROUP','BASE',null,%s)",
            (app, cov, code, pool),
        )
        for subject in (a, b):
            apps.execute(
                "insert into applications.bindings values(%s,%s,%s,%s,%s,null,1)",
                (app, cov, subject, START, END),
            )
    proposal = Proposal(app, uuid4(), proof, START)
    for bad in (None, "invented"):
        with rejects(apps, "Invalid or missing deductible"):
            if bad:
                apps.execute(
                    "insert into applications.deductible_choices values(%s,'CAT',%s)", (app, bad)
                )
            Local(apps).save(proposal)
    assert len(
        one(apps, "select options from applications.deductible_menu where object_id=%s", q.rule_id)
    ) == len(PLANS)
    choice = Choice(app, "CAT", "MAX")
    assert Local(apps).save(choice) == choice
    Local(apps).save(proposal)
    with rejects(apps, "Closed"):
        apps.execute("insert into applications.deductible_choices values(%s,'other','FIX')", (app,))
    for dest in ("underwriting", "policy_admin"):
        relay("applications", dest, "submitted", app)
    for cov in (fire, flood):
        for subject in (a, b):
            uw.execute(
                "insert into underwriting.assessments values(%s,%s,%s,%s,%s,'STANDARD',%s)",
                (app, cov, subject, START, proof, START),
            )
    decision = underwrite(q, proposal, True, proof, START)
    with rejects(uw, "Incomplete deductible"):
        Local(uw).save(decision)
    with rejects(uw, "Unrequested"):
        uw.execute(
            "insert into underwriting.deductible_acceptances values(%s,'CAT','FIX',%s)", (app, proof)
        )
    assert one(uw, "select choices from underwriting.deductible_menu where object_id=%s", app) == {
        "CAT": "MAX"
    }
    Local(uw).save(Acceptance(app, "CAT", "MAX", proof))
    Local(uw).save(decision)
    for dest in ("billing", "policy_admin"):
        relay("underwriting", dest, "ruling", app)
    due = Local(bill).save(invoice(q, decision))
    payment = collect(due, uuid4(), 4000, "TWD", START)
    bill.execute("insert into billing.dues values(%s,1,%s,4000)", (app, START))
    bill.execute(
        "insert into billing.movements values(%s,%s,1,1,'CAT',%s,4000,'TWD')",
        (payment.payment_id, app, START),
    )
    Local(bill).save(payment)
    relay("billing", "policy_admin", "premium", app)
    book = PolicyBook(svc["policy_admin"])
    v = issue(book, offer, q, decision, payment, policy, "D1", fire)
    for cov in (fire, flood):
        send("policy_admin", cov)
    for dest in ("endorsements", "claim"):
        relay("policy_admin", dest, "term", policy)
    return book, v, flood, a, b


def amend(svc, reviewers, relay, book, v, day, code, negative=False):
    changes = svc["endorsements"]
    digest = one(
        changes,
        "select endorsements.selection_hash(%s,%s,%s,'CAT',%s)",
        v.policy_id,
        v.revision,
        day,
        code,
    )
    assert digest
    for accepted in (False, True) if negative else (True,):
        cmd = Change(uuid4(), v.policy_id, v.revision, "AMEND", day, digest, uuid4())

        def request(choice, cmd=cmd, v=v):
            changes.execute(
                """insert into endorsements.requests
               values(%s,%s,%s,'AMEND',%s,%s,'choice',uuidv7(),default,'CAT',%s)""",
                (cmd.change_id, v.policy_id, v.revision, day, digest, choice),
            )

        if negative:
            with rejects(changes, "Invalid deductible amendment"):
                request("other")
        request(code)
        reviewer = Local(reviewers["endorsements"])
        with rejects(reviewer.db, "Missing underwriting"):
            reviewer.save(cmd)
        relay("endorsements", "underwriting", "proposed", cmd.change_id)
        assert (
            one(
                reviewers["underwriting"],
                "select body->>'option_code' from underwriting.deductible_reviews where object_id=%s",
                cmd.change_id,
            )
            == code
        )
        with rejects(svc["underwriting"], "Invalid deductible reassessment"):
            svc["underwriting"].execute(
                "insert into underwriting.amendment_decisions values(%s,true,uuidv7(),%s)",
                (cmd.change_id, day),
            )
        reviewers["underwriting"].execute(
            "insert into underwriting.amendment_decisions values(%s,%s,uuidv7(),%s)",
            (cmd.change_id, accepted, day),
        )
        relay("underwriting", "endorsements", "amended", cmd.change_id)
        if not accepted:
            with rejects(reviewer.db, "declined"):
                reviewer.save(cmd)
            continue
        reviewer.save(cmd)
        relay("endorsements", "policy_admin", "approved", cmd.change_id)
        with rejects(book.db, "Missing underwriting"):
            apply(book, cmd)
        relay("underwriting", "policy_admin", "amended", cmd.change_id)
        v = apply(book, cmd)
        assert apply(book, cmd) == v
        assert one(
            book.db,
            "select choices from policy_admin.deductible_choices where policy_id=%s and revision=%s",
            v.policy_id,
            v.revision,
        ) == {"CAT": code}
        for dest in ("endorsements", "claim"):
            relay("policy_admin", dest, "term", v.policy_id, v.revision)
        return v


def arithmetic(db):
    """Check every ordering in both implementations, including half-minor ties."""
    cases = []
    for mode in (
        Option("NONE"),
        Option("FIXED", 7),
        Option("MIN", 7, 500000, "LOSS"),
        Option("MAX", 7, 500000, "LOSS"),
        Option("RATE", rate_ppm=333333, rate_basis="LOSS", floor_minor=3, ceiling_minor=12),
        Option("RATE", rate_ppm=1000000, rate_basis="LOSS"),
        Option("RATE", rate_ppm=20000, rate_basis="SUM_INSURED"),
        Option("RATE", rate_ppm=1, rate_basis="INSURED_VALUE"),
    ):
        for order in permutations("SDL"):
            for share in (1000000, 600000, 333333):
                option = replace(mode, steps="".join(order), share_ppm=share, limit_minor=101)
                base = {"SUM_INSURED": 300, "INSURED_VALUE": 500000}.get(option.rate_basis)
                previous = Result(0, 0, 0, 0)
                for gross in (*range(121), 2**53 + 1):
                    expected = total(option, gross, base)
                    assert sum(asdict(expected).values()) == gross
                    for key, value in asdict(expected).items():
                        assert value >= getattr(previous, key)
                    previous = expected
                    cases.append(
                        {
                            "option": asdict(option),
                            "gross": gross,
                            "base": base,
                            "expected": asdict(expected),
                        }
                    )
    for i in range(0, len(cases), 500):
        assert (
            one(
                db,
                """select count(*) from jsonb_array_elements(%s) c
          cross join lateral adjudication.deductible_total(
             jsonb_populate_record(null::product.deductible_options,c->'option'),
             (c->>'gross')::numeric,(c->>'base')::numeric) a where to_jsonb(a)<>c->'expected'""",
                Jsonb(cases[i : i + 500]),
            )
            == 0
        )
    assert one(db, "select adjudication.anniversary(date '2024-02-29',date '2028-02-28')") == date(
        2027, 2, 28
    )
    assert one(db, "select adjudication.anniversary(date '2024-02-29',date '2028-02-29')") == date(
        2028, 2, 29
    )
    print(
        "  D1 SQL/Python integer cross-check",
        len(cases),
        "vectors, six step orders, ties and conservation OK",
    )


def exercise(
    db,
    author,
    verifier,
    checker,
    run_verifier,
    sources,
    sinks,
    relay,
    send,
    svc,
    reviewers,
    proof,
    other,
):
    arithmetic(db)
    offer, clause, version = publish(author, verifier, checker, sources, sinks, relay, proof)
    book, issued, flood, a, b = originate(svc, reviewers, relay, offer, send, proof)
    site = amend(svc, reviewers, relay, book, issued, START + timedelta(days=1), "SITE", True)
    annual = amend(svc, reviewers, relay, book, site, START + timedelta(days=2), "FIX")
    print(
        "  D1 signed choices, UW refusal/consent, independent change and immutable policy revisions OK"
    )
    assert (
        one(db, "show session_replication_role") == "origin" and one(db, "show is_superuser") == "off"
    )
    sink = sinks["policy_admin"]
    with rejects(sink.db, "Wrong contract"):
        sink.register(uuid4(), issued, site.effective_on, a, {})
    terms = {}
    for cov in (issued.coverage_id, flood):
        term, link = uuid4(), uuid4()
        terms[cov] = (term, link)
        db.execute("insert into policy.coverage_benefits values(%s,%s,'P','TEST')", (clause, cov))
        db.execute(
            "insert into policy.coverage_effectivity values(null,%s,%s,now(),'ACTIVE')", (cov, START)
        )
        db.execute(
            "insert into policy.coverage_clauses values(%s,%s,%s,%s,null,now(),%s)",
            (link, cov, version, START, proof),
        )
        db.execute(
            """insert into policy.coverage_terms(coverage_term_id,coverage_id,valid_from,recorded_at,evidence_id)
          values(%s,%s,%s,now(),%s)""",
            (term, cov, START, proof),
        )

    def fact(entity, day):
        key = one(
            db,
            """insert into claim.fact_changes(entity_name,operation,effective_on,recorded_at,actor_ref,reason)
          values(%s,'ASSERT',%s,clock_timestamp(),'adjuster','D1') returning change_id""",
            entity,
            day,
        )
        db.execute("insert into claim.change_sources values(%s,%s)", (key, proof))
        return key

    loss_ids = {}

    def event(day):
        incident, rev = uuid4(), uuid4()
        with db.transaction():
            db.execute(
                "insert into claim.h_incidents values(%s,%s,%s)",
                (fact("incidents", day), incident, day),
            )
            db.execute(
                "insert into claim.incident_revisions values(%s,%s,%s,now())", (rev, incident, day)
            )
            db.execute("insert into claim.revision_evidence values(%s,%s)", (rev, proof))
            actor = one(db, "select party_id from party.persons limit 1")
            db.execute(
                "insert into claim.h_incident_parties values(%s,uuidv7(),%s,%s)",
                (fact("incident_parties", day), incident, actor),
            )
        return incident, rev

    def open_case(v, subject, occurrence, day=None):
        incident, rev = occurrence
        day = day or v.effective_on
        case, unit, assessment, finding = [uuid4() for _ in range(4)]
        cov = v.coverage_id
        sink.register(case, v, day, subject, {})
        with db.transaction():
            db.execute(
                "insert into policy.benefit_subjects values(%s,'P',%s) on conflict do nothing",
                (cov, subject),
            )
            db.execute("insert into claim.claim_events values(%s,1,'RECEIVED',now(),'intake')", (case,))
            db.execute("insert into claim.claim_targets values(%s,%s)", (case, subject))
            db.execute(
                "insert into claim.benefit_occurrences values(%s,%s,'P',%s,%s,%s)",
                (case, cov, subject, str(incident), proof),
            )
            unit_fact = fact("claim_review_units", day)
            db.execute(
                "insert into claim.h_claim_review_units values(%s,%s,%s,%s,%s,'P',%s)",
                (unit_fact, unit, case, cov, subject, str(incident)),
            )
            db.execute(
                "insert into claim.review_unit_events values(%s,1,'OPENED',now(),'intake')", (unit,)
            )
            link_fact = fact("review_unit_incidents", day)
            db.execute(
                "insert into claim.h_review_unit_incidents values(%s,%s,%s)",
                (link_fact, unit, incident),
            )
            loss = uuid4()
            db.execute(
                """insert into claim.h_losses
                select %s,%s,ip.incident_party_id,p.object_id,'PROPERTY'
                from claim.incident_parties ip,policy.subject_properties p
                where ip.incident_id=%s and p.subject_id=%s""",
                (fact("losses", day), loss, incident, subject),
            )
            db.execute(
                "insert into claim.h_review_unit_losses values(%s,%s,%s)",
                (fact("review_unit_losses", day), unit, loss),
            )
            loss_ids[unit] = loss
            db.execute(
                "insert into adjudication.assessment_cases values(%s,%s,'PROPERTY','loss')",
                (assessment, unit),
            )
            db.execute(
                "insert into adjudication.benefit_eligibility_assessments values(%s,%s,%s,'YES',now(),'adjuster')",
                (finding, assessment, day),
            )
            db.execute("insert into adjudication.assessment_evidence values(%s,%s)", (finding, proof))
        return unit, cov, day, rev, unit_fact, link_fact, finding

    def run(case, gross, net, prior=None, negative=False):
        unit, cov, day, rev, unit_fact, link_fact, finding = case
        term, link = terms[cov]
        k = uuid4()
        with db.transaction():
            db.execute(
                "insert into adjudication.claim_calculations values(%s,%s,%s,%s,now(),now(),%s,'engine',%s)",
                (k, unit, issued.rule_id, day, proof, net),
            )
            db.execute("insert into adjudication.run_evidence values(%s,%s)", (k, proof))
            db.execute("insert into adjudication.run_incidents values(%s,%s)", (k, rev))
            for entity, key in (
                ("claim_review_units", unit_fact),
                ("review_unit_incidents", link_fact),
            ):
                db.execute("insert into adjudication.run_fact_changes values(%s,%s,%s)", (k, key, day))
                db.execute(
                    """insert into adjudication.run_fact_checks values(%s,%s,'USED',
                 encode(sha256(convert_to(%s::text||'@'||(%s-date '2000-01-01')::text,'UTF8')),'hex'),null,%s)""",
                    (k, entity, key, day, proof),
                )
            db.execute("insert into adjudication.run_clauses values(%s,%s)", (k, link))
            db.execute("insert into adjudication.run_coverage_terms values(%s,%s)", (k, term))
            db.execute("insert into adjudication.run_assessments values('CURRENT',%s,%s)", (k, finding))
            db.execute("insert into adjudication.rule_conclusions values(%s,'APPROVED',%s)", (k, proof))
        header = {
            "run_id": str(k),
            "engine_hash": "e" * 64,
            "rule_hash": "d" * 64,
            "input_hash": "1" * 64,
            "output_hash": "2" * 64,
        }

        def archive():
            db.execute(
                "insert into adjudication.run_archives values(%s,%s,%s,%s,%s)",
                (
                    k,
                    header["engine_hash"],
                    header["rule_hash"],
                    header["input_hash"],
                    header["output_hash"],
                ),
            )

        port = Deductibles(db)
        if negative:
            with rejects(db, "Missing or incorrect deductible"):
                archive()
            with rejects(db, "Invalid or frozen deductible"):
                rogue = one(
                    db,
                    """insert into adjudication.deductible_accounts(policy_id,scope_key,basis_code,
                    valid_from,valid_until,currency_code,ceiling) values(%s,'rogue','D1',%s,%s,'TWD',100000)
                    returning deductible_id""",
                    issued.policy_id,
                    START,
                    END,
                )
                db.execute("insert into adjudication.deductible_terms values(%s,%s)", (rogue, term))
                db.execute(
                    "insert into adjudication.deductible_runs values(%s,%s,%s,%s,%s,0,1)",
                    (k, rogue, term, proof, gross),
                )
        if prior is None:
            actual = port.adjust(k, term, proof, gross)
        else:
            ctx = replace(port.context(k), prior_minor=prior)
            actual = port.record(k, term, proof, gross, ctx)
        if actual.payable != net:
            archive()
            raise AssertionError((actual, net))
        assert actual == port.adjust(k, term, proof, gross)
        if negative:
            with rejects(db, "Missing or incorrect deductible"):
                db.execute("insert into adjudication.calculation_items values(%s,8,'FAKE',1)", (k,))
                archive()
        packet = one(db, "select claim.envelope84('RUN',%s,%s)::text", k, Jsonb(header))
        expected = json.loads(packet)["deductible"]
        assert expected["gross_minor"] == gross and expected["payable"] == net
        run_verifier.execute("select claim.approve84('RUN',%s,%s::jsonb)", (k, packet))
        archive()
        db.execute(
            "insert into adjudication.run_reviews values(%s,1,'FINAL','reviewer',now(),'authority','AUTHORIZED')",
            (k,),
        )
        return k, net, loss_ids[unit], gross

    def seal(result, previous=None, conn=db):
        k, net, loss, gross = result
        with conn.transaction():
            decision = one(
                conn,
                """insert into adjudication.claim_decisions
              values(uuidv7(),%s,%s,%s,clock_timestamp(),'APPROVED',null,'reviewer') returning decision_id""",
                net,
                previous,
                k,
            )
            conn.execute(
                "insert into property.decision_losses values(%s,%s,%s)", (decision, loss, gross)
            )
            conn.execute(
                "insert into property.loss_assessment_evidence values(%s,%s,%s)",
                (decision, loss, proof),
            )
            conn.execute(
                "insert into adjudication.decision_seals values(%s,clock_timestamp())", (decision,)
            )
        return decision

    storm = event(START)
    left = open_case(issued, a, storm)
    right = open_case(replace(issued, coverage_id=flood), b, storm)
    l = run(left, 300000, 250000, negative=True)
    with rejects(db, "Deductible gross differs"):
        seal((*l[:3], 300001))
    first = seal(l)
    r = run(right, 500000, 470000)
    second = seal(r)
    print("  D1 two sections, 300000 + 500000, event MAX(50000,10%) pays 720000 OK")

    def account(result):
        return one(
            db, "select deductible_id from adjudication.deductible_runs where run_id=%s", result[0]
        )

    assert account(l) == account(r)
    with rejects(db, "Immutable delivery"):
        db.execute("update adjudication.deductible_runs set prior_minor=0")
    with rejects(db, "Immutable delivery"):
        db.execute("update product.deductible_options set rate_ppm=999999")
    l2 = run(left, 200000, 150000)
    with rejects(db, "Stale deductible prefix"):
        seal(l2, first)
    assert (
        one(
            db,
            "select count(*) from adjudication.active_deductibles where deductible_id=%s",
            account(l),
        )
        == 2
    )
    r2 = run(right, 500000, 480000, prior=200000)
    with db.transaction():
        seal(l2, first)
        seal(r2, second)
    assert (
        one(
            db,
            """select sum(consumed) from claim.v_deductible_history where deductible_id=%s
     and replaced_at is null""",
            account(l),
        )
        == 70000
    )
    assert (
        one(
            db,
            "select adjudication.pool_used(policy_id,pool_id) from claim.loss_cover join claim.policy_claims using(claim_id) where policy_id=%s limit 1",
            issued.policy_id,
        )
        == 630000
    )
    print(
        "  D1 partial replay rolled back, both replacements committed, active withholding 70000, cash 630000"
    )
    storm = event(site.effective_on)
    loc1 = run(open_case(site, a, storm), 300000, 250000)
    loc2 = run(open_case(site, b, storm), 500000, 450000)
    seal(loc1)
    seal(loc2)
    assert account(loc1) != account(loc2)
    assert not one(
        db,
        """select exists(select from claim.v_deductible_units23 g
        join adjudication.claim_calculations r using(review_unit_id)
        where g.deductible_id=%s and r.run_id=%s)""",
        account(loc1),
        loc2[0],
    )
    later = run(open_case(replace(site, coverage_id=flood), a, storm), 200000, 200000)
    seal(later)
    assert account(later) == account(loc1)
    assert one(
        db,
        """select exists(select from claim.v_deductible_units23 g
        join adjudication.claim_calculations r using(review_unit_id)
        where g.deductible_id=%s and r.run_id=%s)""",
        account(loc1),
        later[0],
    )
    print("  D1 same losses by location pay 700000, second section shares the first location")

    def annual_run(day, subject, gross, net):
        return run(open_case(annual, subject, event(day), day), gross, net)

    year1 = annual_run(annual.effective_on, a, 80000, 0)
    seal(year1)
    another = annual_run(date(2025, 2, 27), b, 70000, 50000)
    seal(another)
    assert account(year1) == account(another)
    # Both assessors read an empty balance on the non-leap anniversary.
    anniversary = date(2025, 2, 28)
    contenders = [open_case(annual, s, event(anniversary), anniversary) for s in (a, b)]
    pending = [run(c, 60000, 0) for c in contenders]
    assert account(pending[0]) != account(year1)
    try:
        with db.transaction(), other.transaction():
            seal(pending[0])
            seal(pending[1], conn=other)
    except psycopg.errors.SerializationFailure:
        pass
    else:
        raise AssertionError("two simultaneous first positions")
    winners = [
        one(db, "select count(*) from adjudication.active_deductibles where run_id=%s", item[0])
        for item in pending
    ]
    assert sum(winners) == 1
    loser = winners.index(0)
    with rejects(db, "Invalid deductible posting order"):
        seal(pending[loser])
    seal(run(contenders[loser], 60000, 20000))
    print("  D1 zero award, 80000+70000 pays 50000, Feb 29 policy anniversary, SSI 40001 and retry OK")
    current = annual
    for i, (code, gross, net) in enumerate(
        (
            ("INS", 200000, 80000),
            ("VAL", 200000, 100000),
            ("FIRST", 2000000, 1000000),
            ("LAST", 2000000, 1080000),
            ("CAP", 800000, 450000),
            ("BAND", 200000, 190000),
        )
    ):
        current = amend(svc, reviewers, relay, book, current, anniversary + timedelta(days=1 + i), code)
        case = open_case(current, a, event(current.effective_on))
        if code == "FIRST":
            with rejects(db, "Missing or incorrect deductible"):
                run(case, gross, 1080000)
        seal(run(case, gross, net))
    print(
        "  D1 insured sum vs value, S→D 1000000 vs D→S 1080000, wrong order rejected, cap-first and band OK"
    )
