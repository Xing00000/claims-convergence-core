"""D1 exercise. All writes use normal logins, real checks, no replica mode."""

import json
from dataclasses import asdict, replace
from datetime import date, timedelta
from itertools import permutations
from uuid import uuid4

import psycopg
from postgres18 import one, rejects
from psycopg.types.json import Jsonb

from reference.convergence import Approved, replay
from reference.deductibles import Acceptance, Choice, Option, Result, total
from reference.delivery import Key
from reference.history import Cutoff
from reference.lifecycle import (
    Change,
    Proposal,
    apply,
    collect,
    invoice,
    issue,
    quote,
    underwrite,
)
from reference.pg_deductibles import Deductibles
from reference.pg_delivery import EventHistory, TermHistory
from reference.pg_lifecycle import Local, PolicyBook, Released

START = date(2024, 2, 29)
END = date(2027, 3, 1)
PLANS = {
    "POOL": ("POLICY", "TERM", Option("RATE", rate_ppm=100000, rate_basis="LOSS", limit_minor=100000)),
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


def publish(author, verifier, checker, sources, sinks, relay, proof, existing=None):
    rule, clause, version, model = [uuid4() for _ in range(4)]
    with author.transaction():
        edition = '2' if existing else '1'
        if existing:
            clause = existing
        else:
            author.execute("insert into catalog.clauses values(%s,'CORE','D1','Property')", (clause,))
        author.execute(
            "insert into catalog.clause_versions values(%s,%s,%s,%s)", (version, clause, edition, proof)
        )
        author.execute("insert into catalog.clause_benefits values(%s,'CORE','1','TEST')", (version,))
        author.execute(
            """insert into catalog.calculation_rule_versions
          values(%s,'CORE','D1',%s,%s,null,now(),'sha256:'||repeat('d',64),1000,'TWD',array['loss'])""",
            (rule, edition, START),
        )
        author.execute(
            "insert into catalog.benefit_rules values(%s,'D1',%s,'CORE','1','TEST',false)", (rule, version)
        )
        author.execute(
            "insert into catalog.award_requirements values(%s,'NONE','RULE',null,null,'D1',0)", (rule,)
        )
        author.execute("insert into catalog.pc_rule_requirements values(%s,'NONE')", (rule,))
        author.execute("insert into catalog.benefit_criteria values(%s,'PROPERTY')", (rule,))
        author.execute("""insert into catalog.rule_benefit_inputs
            values(%s,'GRADE','FACT','PROPERTY',true),(%s,'UNITS','FACT',null,true)""", (rule, rule))
        for entity in ("claim_review_units", "review_unit_incidents"):
            author.execute("insert into catalog.rule_fact_inputs values(%s,%s,false)", (rule, entity))
        author.execute("""insert into catalog.rule_fact_inputs
            values(%s,'@area',false,'APPRAISAL','1','AREA')""",(rule,))
        author.execute("""insert into catalog.rule_fact_inputs
            values(%s,'@cause',false,'REPORT','1','CAUSE',true)""",(rule,))
        author.execute("insert into rules.model_versions values(%s,'property',%s,'CORE-2')", (model,edition))
        author.execute("insert into rules.nodes values(%s,'gross')", (model,))
        author.execute("insert into rules.outputs values(%s,'PAYABLE','gross')", (model,))
        author.execute("insert into rules.constants values(%s,'gross','MONEY','100')", (model,))
        author.execute("insert into rules.bindings values(%s,%s)", (model, rule))
        if not existing:
            with rejects(author, "empty input vocabulary"):
                author.execute("select rules.proposal85(%s,%s,'owner')", (rule, proof))
            with rejects(author, "check constraint", "23514"):
                author.execute("insert into catalog.criterion_outcomes values('PROPERTY','YES',' ')")
            author.execute("insert into catalog.criterion_outcomes values('PROPERTY','YES','符合財產保障')")
            author.execute("insert into catalog.criterion_outcomes values('PROPERTY','NO','未符合財產保障')")
        for rank, code in enumerate(("FIRE", "FLOOD"), 1):
            author.execute(
                "insert into catalog.deductible_sections values(%s,%s,'CAT',%s)", (rule, code, rank)
            )
        for code, (scope, period, o) in PLANS.items():
            author.execute(
                """insert into catalog.deductible_options
               values(%s,'CAT',%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,0,%s)""",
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
                    "SECTION_FIRST" if code == "MAX" else "LOSS_FIRST",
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
                    + ",null,null,'POLICY','EVENT',default,default,default,default,'LOSS_FIRST')",
                    (rule,),
                )
    packet = one(author, "select rules.proposal85(%s,%s,'owner')::text", rule, proof)
    assert json.loads(packet)["outcomes"] == [
        dict(criterion_ref="PROPERTY", result_code="NO", result_name="未符合財產保障"),
        dict(criterion_ref="PROPERTY", result_code="YES", result_name="符合財產保障")
    ]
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
    if existing:
        return rule, version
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


def amend(svc, reviewers, relay, book, v, day, code, negative=False, decided=None):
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
            (cmd.change_id, accepted, decided or day),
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
    owners,
    finance_inbox,
    reviewer,
    bank,
):
    arithmetic(db)
    damage_type = one(db, """insert into evidence.fact_types
        (fact_scheme,fact_version,fact_code,fact_name,result_kind,unit_scheme,unit_code,minimum)
        values('APPRAISAL','1','AREA','公證受損面積','NUMBER','UCUM','m2',0) returning fact_type_id""")
    db.execute("""insert into evidence.fact_source_types select %s,type_scheme,type_version,type_code
        from evidence.evidence_records where evidence_id=%s""",(damage_type,proof))
    cause_type = one(db, """insert into evidence.fact_types
        (fact_scheme,fact_version,fact_code,fact_name,result_kind,result_scheme,result_version)
        values('REPORT','1','CAUSE','通報成因','CODE','WEATHER','1') returning fact_type_id""")
    db.execute("insert into evidence.fact_codes values('WEATHER','1','RAIN','豪雨')")
    db.execute("""insert into evidence.fact_source_types select %s,type_scheme,type_version,type_code
        from evidence.evidence_records where evidence_id=%s""",(cause_type,proof))
    offer, clause, version = publish(author, verifier, checker, sources, sinks, relay, proof)
    book, issued, flood, a, b = originate(svc, reviewers, relay, offer, send, proof)
    delayed = []

    def hold(src, dest, topic, key, revision=1):
        if (src, dest, topic, revision) == ("policy_admin", "claim", "term", 2):
            delayed.append((src, dest, topic, key, revision))
            return
        return relay(src, dest, topic, key, revision)

    site = amend(svc, reviewers, hold, book, issued, START + timedelta(days=1), "SITE", True)
    assert (
        one(db, "show session_replication_role") == "origin" and one(db, "show is_superuser") == "off"
    )
    sink = sinks["policy_admin"]
    terms = {}
    for cov in (issued.coverage_id, flood):
        term, link = uuid4(), uuid4()
        terms[cov] = (term, link)
        db.execute("insert into policy.coverage_benefits values(%s,%s,'P','CORE','1','TEST')", (clause, cov))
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
            """insert into claim.fact_changes(entity_name,operation,effective_on,recorded_at,actor_ref,change_note)
          values(%s,'ASSERT',%s,clock_timestamp(),'adjuster','D1') returning change_id""",
            entity,
            day,
        )
        db.execute("insert into claim.change_sources values(%s,%s)", (key, proof))
        return key

    loss_ids = {}
    damage, causes = {}, {}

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
            series = one(db, """insert into evidence.fact_series(fact_type_id,incident_id)
                values(%s,%s) returning fact_id""",cause_type,incident)
            causes[rev] = uuid4()
            db.execute("insert into evidence.fact_sources values(%s,%s)",(causes[rev],proof))
            db.execute("""insert into evidence.fact_versions
                values(%s,%s,%s,now(),'ASSERTED','RAIN',null,null)""",(causes[rev],series,day))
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
            damage[unit] = uuid4()
            series = one(db, """insert into evidence.fact_series(fact_type_id,subject_id)
                values(%s,%s) returning fact_id""", damage_type,subject)
            db.execute("insert into evidence.fact_sources values(%s,%s)",(damage[unit],proof))
            db.execute("""insert into evidence.fact_versions(fact_version_id,fact_id,effective_on,
                recorded_at,state_code,measurement) values(%s,%s,%s,now(),'ASSERTED',12.5)""",
                (damage[unit],series,day))
            db.execute(
                "insert into adjudication.assessment_cases values(%s,%s,'PROPERTY','loss',%s)",
                (assessment, unit,issued.rule_id),
            )
            db.execute(
                "insert into adjudication.benefit_eligibility_assessments values(%s,%s,%s,'YES',now(),'adjuster',%s)",
                (finding, assessment, day, day),
            )
            db.execute("insert into adjudication.assessment_evidence values(%s,%s)", (finding, proof))
            db.execute("insert into adjudication.assessment_facts values(%s,%s)",(finding,damage[unit]))
            db.execute("insert into adjudication.assessment_facts values(%s,%s)",(finding,causes[rev]))
        return unit, cov, day, rev, unit_fact, link_fact, finding

    def run(case, gross, net, negative=False, context=None, denial=None):
        unit, cov, day, rev, unit_fact, link_fact, finding = case
        term, link = terms[cov]
        k = uuid4()
        with db.transaction():
            db.execute(
                "insert into adjudication.claim_calculations values(%s,%s,%s,%s,now(),now(),%s,'engine',%s)",
                (k, unit, issued.rule_id, day, proof, net),
            )
            db.execute("insert into adjudication.run_evidence values(%s,%s)", (k, proof))
            db.execute("""insert into adjudication.run_check_scopes
                values(%s,'GRADE',1,%s),(%s,'UNITS',1,%s)""", (k, proof, k, proof))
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
            if negative:
                input_sql = "insert into adjudication.calculation_inputs values(%s,%s,1,%s,%s)"
                for role, number, code in (("GRADE", None, "符合財產保障"), ("GRADE", None, "UNKNOWN"),
                                           ("GRADE", 1, None), ("UNITS", None, "YES"), ("BAD", 1, None)):
                    with rejects(db, "Invalid calculation input"):
                        db.execute(input_sql, (k, role, number, code))
                with db.transaction(force_rollback=True):
                    db.execute(input_sql, (k, "GRADE", None, "YES"))
                    db.execute(input_sql, (k, "UNITS", 1, None))
                for result, why in (("DENIED", None), ("DENIED", "不在保障範圍"),
                                    ("DENIED", "UNKNOWN"), ("PARTIAL", "LAPSED"),
                                    ("APPROVED", "LIMIT_REACHED")):
                    with rejects(db, "check constraint", "23514"):
                        db.execute("insert into adjudication.rule_conclusions values(%s,%s,%s,%s)",
                                   (k, result, proof, why))
                with db.transaction(force_rollback=True):
                    db.execute("insert into adjudication.rule_conclusions values(%s,'PARTIAL',%s,'LIMIT_REACHED')", (k, proof))
                print("  coded adjudication rejects prose, unknown, missing and incompatible reasons")
            db.execute(
                "insert into adjudication.rule_conclusions values(%s,%s,%s,%s)",
                (k, "DENIED" if denial else "APPROVED", proof, denial),
            )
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
        if not denial:
            if context is not None:
                actual = port.record(k, term, proof, gross, context)
            else:
                actual = port.adjust(k, term, proof, gross)
            if actual.payable != net:
                archive()
                raise AssertionError((actual, net))
            assert actual == port.adjust(k, term, proof, gross)
            if negative:
                with rejects(db, "Missing or incorrect deductible"):
                    db.execute("insert into adjudication.calculation_items values(%s,8,'FAKE',1)", (k,))
                    archive()
        check_area = """insert into adjudication.run_fact_checks values(%s,'@area','USED',
            encode(sha256(convert_to(%s::text,'UTF8')),'hex'),null,%s)"""
        db.execute(check_area.replace('@area','@cause'),(k,causes[rev],proof))
        if negative:
            with rejects(db,"inconsistent fact inventory"):
                archive()
            with rejects(db,"inconsistent fact inventory"):
                db.execute(check_area,(k,uuid4(),proof))
                archive()
        db.execute(check_area,(k,damage[unit],proof))
        packet = one(db, "select claim.envelope84('RUN',%s,%s)::text", k, Jsonb(header))
        assert json.loads(packet)["incident_revisions"] == [str(rev)]
        assert json.loads(packet)["document_inputs"] == [
            {"run_id":str(k), "entity_name":"@area", "fact_version_id":str(damage[unit]),"is_cause":False},
            {"run_id":str(k), "entity_name":"@cause", "fact_version_id":str(causes[rev]),"is_cause":True}]
        assert json.loads(packet)["assessments"][0]["clause_version_id"] == str(version)
        if not denial:
            expected = json.loads(packet)["deductible"]
            assert expected["gross_minor"] == gross and expected["payable"] == net
            assert json.loads(packet)["adoption"]["contract_revision"] == expected["contract_revision"]
        else:
            assert "deductible" not in json.loads(packet) and net == 0
        run_verifier.execute("select claim.approve84('RUN',%s,%s::jsonb)", (k, packet))
        archive()
        db.execute(
            "insert into adjudication.run_reviews values(%s,1,'FINAL','reviewer',now(),'authority','AUTHORIZED')",
            (k,),
        )
        return k, net, loss_ids[unit], gross

    def seal(result, previous=None, conn=db, adopted=None, finding="PROXIMATE"):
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
            if adopted is None:
                adopted = one(conn,"select fact_version_id from adjudication.v_run_document_inputs where run_id=%s and not is_cause",k)
            if adopted:
                conn.execute("insert into adjudication.decision_facts values(%s,%s,'CURRENT')",
                             (decision,adopted))
                conn.execute("""insert into adjudication.decision_facts
                    select %s,fact_version_id,'CURRENT',%s from adjudication.v_run_document_inputs
                    where run_id=%s and is_cause""",(decision,finding,k))
            conn.execute(
                "insert into adjudication.decision_seals values(%s,clock_timestamp())", (decision,)
            )
        return decision

    port = Deductibles(db)

    def prepare(cases, changes, denials=None):
        plan = replay(port, changes, denials=denials)
        batch = []
        for item in plan:
            outcome = run(
                cases[item.basis.unit],
                item.gross,
                item.result.payable,
                context=item.context,
                denial=item.denial,
            )
            k, _, loss, gross = outcome
            batch.append(
                Approved(
                    "reviewer", k, item.replaces, () if item.denial else ((loss, gross),), item.denial, "PROXIMATE"
                )
            )
        return plan, batch

    def awards(*cases):
        return [
            int(
                one(
                    db,
                    """select p.cash_entitlement from adjudication.ordered_deductibles x
              join adjudication.claim_decisions p using(decision_id) where x.review_unit_id=%s""",
                    case[0],
                )
            )
            for case in cases
        ]

    def cid(case):
        return one(db, "select claim_id from claim.claim_review_units where review_unit_id=%s", case[0])

    # V2 has been certified at PAS, yet has not reached claims.
    assert len(delayed) == 1
    day = site.effective_on
    old_storm = event(day)
    old_a = open_case(issued, a, old_storm, day)
    # Routing never adjudicates coverage. Neither edition is selected by criterion name alone.
    with db.transaction(force_rollback=True):
        submission, item = uuid4(),uuid4()
        db.execute("insert into claim.h_claim_submissions values(%s,%s,now())",
                   (fact("claim_submissions",day),submission))
        db.execute("insert into claim.h_submission_items values(%s,%s,%s)",
                   (fact("submission_items",day),item,submission))
        db.execute("insert into claim.claim_item_assignments values(%s,%s,clock_timestamp())",(cid(old_a),item))
        route = "insert into claim.intake_routes values(%s,%s,clock_timestamp(),%s,'intake',%s)"
        for state,reason in [('NOT_INSURED','NO_POLICY'),('OUT_OF_PERIOD','DATE_MISMATCH'),
                             ('SUBJECT_NOT_COVERED','SUBJECT_MISMATCH'),('MATCHED','EXCLUSION')]:
            with rejects(db,'check constraint','23514'):
                db.execute(route,(cid(old_a),item,state,reason))
        db.execute(route,(cid(old_a),item,'MATCHED',None))

    other_rule, other_version = publish(author,verifier,checker,sources,sinks,relay,proof,existing=clause)
    with db.transaction(force_rollback=True):
        old_case = one(db,"select assessment_case_id from adjudication.benefit_eligibility_assessments where determination_id=%s",old_a[-1])
        case2 = one(db,"""insert into adjudication.assessment_cases
            values(uuidv7(),%s,'PROPERTY','loss',%s) returning assessment_case_id""",old_a[0],other_rule)
        assess = """insert into adjudication.benefit_eligibility_assessments
            values(uuidv7(),%s,%s,'NO',clock_timestamp(),'adjuster',%s) returning determination_id"""
        with rejects(db,"Clause not applicable"):
            one(db,assess,case2,day,day)
        past = one(db,'select clock_timestamp()')
        db.execute("""insert into policy.coverage_clauses values(uuidv7(),%s,%s,%s,null,clock_timestamp(),%s)""",
                   (old_a[1],other_version,START,proof))
        editions = """select rule_version_id from adjudication.fact_candidates(%s,%s,%s)
            where fact_version_id=%s and coverage_id=%s"""
        cause = causes[old_storm[1]]
        for stamp,expected in ((past,issued.rule_id),(one(db,'select clock_timestamp()'),other_rule)):
            assert db.execute(editions,(cid(old_a),day,stamp,cause,old_a[1])).fetchall()==[(expected,)]
        with rejects(db,"Clause not applicable"):
            one(db,assess,old_case,day,day)
        unrelated = event(day)
        changed = one(db,assess,case2,day,day)
        with rejects(db,'Fact outside assessment incident'):
            db.execute("insert into adjudication.assessment_facts values(%s,%s)",(changed,causes[unrelated[1]]))
        db.execute("insert into adjudication.assessment_facts values(%s,%s)",(changed,cause))
        db.execute("insert into adjudication.assessment_evidence values(%s,%s)",(changed,proof))
        assert set(db.execute("""select a.rule_version_id,a.result_code from claim.v_assessments a
            join adjudication.assessment_facts f using(determination_id)
            where f.fact_version_id=%s and a.review_unit_id=%s""",(cause,old_a[0])).fetchall()) == {
                (issued.rule_id,'YES'),(other_rule,'NO')}
        trial = one(db,"""insert into adjudication.claim_calculations
            values(uuidv7(),%s,%s,%s,clock_timestamp(),clock_timestamp(),%s,'engine',0) returning run_id""",
            old_a[0],issued.rule_id,day,proof)
        with rejects(db,"Assessment outside run"):
            db.execute("insert into adjudication.run_assessments values('CURRENT',%s,%s)",(trial,changed))
        print("  intake cannot deny, same incident and criterion across two editions YES/NO, no cross-use OK")
    with db.transaction(force_rollback=True):
        patient = one(db, "select incident_party_id from claim.incident_parties where incident_id=%s",old_storm[0])
        encounter = uuid4()
        visit = fact("medical_encounters",day)
        row = "insert into claim.h_medical_encounters values(%s,%s,%s,'VETERINARY',null,%s,null)"
        with rejects(db,"Missing treated object"):
            db.execute(row,(visit,encounter,patient,day))
        db.execute("insert into medical.encounter_objects values(%s,%s,%s)",(visit,a,proof))
        db.execute(row,(visit,encounter,patient,day))
        measure = one(db, """insert into evidence.fact_types(fact_scheme,fact_version,fact_code,fact_name,result_kind)
              values('EXAM','1','DATE','檢查日期','DATE') returning fact_type_id""")
        link = "insert into evidence.fact_series(fact_type_id,incident_party_id,care_encounter_id) values(%s,%s,%s)"
        db.execute(link,(measure,patient,encounter))
        second = event(day)
        other_patient = one(db,"select incident_party_id from claim.incident_parties where incident_id=%s",second[0])
        with rejects(db,'foreign key','23503'):
            db.execute(link,(measure,other_patient,encounter))
        print("  veterinary source required and cross-incident fact rejected")
    old_b = open_case(replace(issued, coverage_id=flood), b, old_storm, day)
    with db.transaction(force_rollback=True):
        key = cid(old_a)
        matches = db.execute("""select * from adjudication.fact_candidates(%s,%s,clock_timestamp())
            where fact_version_id=%s""",(key,day,damage[old_a[0]])).fetchall()
        assert matches == [(issued.coverage_id,'P',a,issued.rule_id,damage[old_a[0]])], matches
        add = """insert into adjudication.review_candidates
            (claim_id,coverage_id,benefit_ref,subject_id,rule_version_id,basis_on,fact_version_id)
            values(%s,%s,'P',%s,%s,%s,%s) returning candidate_id"""
        args = (key,issued.coverage_id,a,issued.rule_id,day)
        with rejects(db,"Unrelated or unavailable candidate"):
            one(db,add,*args,damage[old_b[0]])
        candidate = one(db,add,*args,damage[old_a[0]])
        with rejects(db,'duplicate key','23505'):
            one(db,add,*args,damage[old_a[0]])
        result = """insert into adjudication.candidate_results
            values(%s,%s,%s,clock_timestamp(),'adjuster') returning reviewed_at"""
        with rejects(db,'Unrelated review unit'):
            one(db,result,candidate,old_b[0],None)
        first = one(db,result,candidate,None,'INSUFFICIENT_EVIDENCE')
        assert one(db,result,candidate,old_a[0],None)>first
        with rejects(db,'Append candidate result'):
            db.execute("insert into adjudication.candidate_results values(%s,null,'DUPLICATE',%s,'adjuster')",
                       (candidate,first))
        correction = uuid4()
        db.execute("insert into evidence.fact_sources values(%s,%s)",(correction,proof))
        db.execute("""insert into evidence.fact_versions
            select %s,fact_id,effective_on,clock_timestamp(),'WITHDRAWN',null,null,null
            from evidence.fact_versions where fact_version_id=%s""",(correction,damage[old_a[0]]))
        with rejects(db,"Candidate fact no longer current"):
            one(db,result,candidate,old_a[0],None)
        print("  fact-driven candidate, wrong subject, duplicate, cross-claim and ordered review OK")
    # The same source can support separate professional opinions. A correction
    # of one opinion must never replace another site's or assessor's series.
    with db.transaction(force_rollback=True):
        db.execute("insert into property.geographic_locations values ('A','SITE',null),('B','SITE',null)")
        hazard = one(db, """insert into evidence.fact_types
            (fact_scheme,fact_version,fact_code,fact_name,result_kind,result_scheme,result_version)
            values('HAZARD','1','FLOOD','淹水風險','CODE','EXPOSURE','1') returning fact_type_id""")
        db.execute("""insert into evidence.fact_source_types select %s,type_scheme,type_version,type_code
            from evidence.evidence_records where evidence_id=%s""",(hazard,proof))
        entry = """insert into evidence.fact_series(fact_type_id,location_ref,assessor_ref,assessed_at)
                   values(%s,%s,%s,now()) returning fact_id"""
        site_a = one(db,entry,hazard,'A','expert-1')
        with rejects(db,'duplicate key','23505'):
            one(db,entry,hazard,'A','expert-1')
        peer = one(db,entry,hazard,'A','expert-2')
        site_b = one(db,entry,hazard,'B','expert-1')

        def assess(series, code):
            v = uuid4()
            db.execute("insert into evidence.fact_sources values(%s,%s)",(v,proof))
            db.execute("""insert into evidence.fact_versions values
                (%s,%s,%s,clock_timestamp(),'ASSERTED',%s,null,null)""",(v,series,day,code))
            return v

        with rejects(db,'Invalid fact result'):
            assess(site_a,'HIGH')
        db.execute("""insert into evidence.fact_codes values
            ('EXPOSURE','1','HIGH','高'),('EXPOSURE','1','LOW','低')""")
        high, low, wrong = assess(site_a,'HIGH'), assess(peer,'LOW'), assess(site_b,'LOW')
        pos, trial = uuid4(), uuid4()
        db.execute("insert into claim.incident_windows values(%s,%s,null,'UTC')",(old_a[3],day))
        db.execute("insert into evidence.pc_facts values(%s,clock_timestamp())",(pos,))
        db.execute("insert into evidence.pc_fact_evidence values(%s,%s)",(pos,proof))
        db.execute("""insert into property.object_positions
            select %s,object_id,%s,'A' from policy.subject_properties where subject_id=%s""",(pos,day,a))
        known = one(db,"""insert into adjudication.claim_calculations
            values(%s,%s,%s,%s,clock_timestamp(),clock_timestamp(),%s,'engine',0)
            returning knowledge_at""",trial,old_a[0],issued.rule_id,day,proof)
        db.execute("insert into adjudication.run_evidence values(%s,%s)",(trial,proof))
        db.execute("insert into adjudication.run_incidents values(%s,%s)",(trial,old_a[3]))
        db.execute("insert into adjudication.run_pc_facts values(%s,%s)",(trial,pos))
        db.execute("insert into adjudication.run_object_dates values(%s,%s,%s)",(trial,pos,old_a[3]))
        check = 'select evidence.usable(%s,%s,%s,%s,true)'
        assert one(db,check,high,trial,day,known) and one(db,check,low,trial,day,known)
        assert not one(db,check,wrong,trial,day,known)
        corrected = assess(site_a,'LOW')
        later = one(db,'select clock_timestamp()')
        assert one(db,check,high,trial,day,known) and not one(db,check,high,trial,day,later)
        assert one(db,check,corrected,trial,day,later) and one(db,check,low,trial,day,later)
        assert one(db,"""select exists(select from claim.v_impacted_units23
            where kind='FACT' and event_id=%s and review_unit_id=%s)""",corrected,old_a[0])
        db.execute("set constraints all immediate")
        print("  location: unregistered code, duplicate opinion, wrong site, correction and impact OK")
    pending = run(old_a, 300000, 250000)
    approved_a = run(old_a, 300000, 250000)
    with rejects(db, "Invalid, stale or unrelated decision fact"):
        seal(approved_a, adopted=damage[old_b[0]])
    with rejects(db,"Missing adoption"):
        seal(approved_a,adopted=False)
    with rejects(db,"Causal finding"):
        seal(approved_a,finding=None)
    first_old = seal(approved_a, adopted=damage[old_a[0]])
    with db.transaction(force_rollback=True):
        old = damage[old_a[0]]
        corrected = uuid4()
        db.execute("insert into evidence.fact_sources values(%s,%s)", (corrected, proof))
        db.execute("""insert into evidence.fact_versions(fact_version_id,fact_id,effective_on,
            recorded_at,state_code,measurement) select %s,fact_id,effective_on,clock_timestamp(),
            'ASSERTED',14.5 from evidence.fact_versions where fact_version_id=%s""",(corrected,old))
        assert one(db, """select exists(select from claim.v_impacted_units23
            where kind='FACT' and event_id=%s and review_unit_id=%s)""",corrected,old_a[0])
        assert one(db,"select fact_version_id from adjudication.decision_facts where decision_id=%s and finding_code is null",
                   first_old)==old
        assert not one(db,"select evidence.usable(%s,%s,%s,clock_timestamp(),true)",old,approved_a[0],day)
    print("  nonmedical document adopted, wrong property rejected, correction routed to sealed case")
    approved_b = run(old_b, 500000, 470000)
    second_old = seal(approved_b,finding="CONTRIBUTING")
    assert set(db.execute("""select finding_code from adjudication.decision_facts
        where decision_id in (%s,%s) and fact_version_id=%s""",
        (first_old,second_old,causes[old_storm[1]])).fetchall()) == {("PROXIMATE",),("CONTRIBUTING",)}
    with db.transaction(force_rollback=True):
        withdrawn = uuid4()
        db.execute("insert into evidence.fact_sources values(%s,%s)",(withdrawn,proof))
        db.execute("""insert into evidence.fact_versions
            select %s,fact_id,effective_on,clock_timestamp(),'WITHDRAWN',null,null,null
            from evidence.fact_versions where fact_version_id=%s""",(withdrawn,causes[old_storm[1]]))
        impacted = db.execute("""select review_unit_id from claim.v_impacted_units23
            where kind='FACT' and event_id=%s""",(withdrawn,)).fetchall()
        assert {old_a[0],old_b[0]} <= {u for u, in impacted}
        assert not one(db,"""select exists(select from adjudication.fact_candidates(%s,%s,clock_timestamp())
            where fact_version_id=%s)""",cid(old_a),day,causes[old_storm[1]])
    print("  shared incident version, independent contractual cause findings and withdrawal OK")
    assert awards(old_a, old_b) == [250000, 470000]
    before = one(db, "select clock_timestamp()")
    cutoff = Cutoff(day, before)
    pas = EventHistory(owners["policy_admin"], "policy_admin")
    claims = EventHistory(db, "claim")

    def at(history, cutoff):
        return history.as_of("policy_admin", "term", issued.policy_id, cutoff)

    assert at(pas, cutoff).revision == 2 and at(claims, cutoff).revision == 1
    assert sink.register(cid(old_a), issued, day, a, {}) == cid(old_a)
    # V3 precedes V2. A duplicate delivery cannot open a gap in the admitted history.
    annual = amend(svc, reviewers, relay, book, site, START + timedelta(days=2), "FIX")
    relay("policy_admin", "claim", "term", issued.policy_id, 3)
    assert one(db, "select count(*) from claim.gaps where object_id=%s", issued.policy_id) == 1
    assert len(TermHistory(db).terms(issued.policy_id)) == 1
    with rejects(db, "Missing or stale deductible coverage"):
        seal(pending, first_old)
    assert relay(*delayed[0]) == relay(*delayed[0])
    after = one(db, "select clock_timestamp()")
    assert at(claims, cutoff).revision == 1 and at(claims, Cutoff(day, after)).revision == 2
    assert at(claims, Cutoff(START, after)).revision == 1 and at(claims, Cutoff(END, after)) is None
    assert at(claims, Cutoff(annual.effective_on, after)).revision == 3
    assert len(TermHistory(db, before).terms(issued.policy_id)) == 1
    assert len(TermHistory(db, after).terms(issued.policy_id)) == 3
    assert one(db, "select required from claim.pending_adoptions where claim_id=%s", cid(old_a)) == 2
    with rejects(db, "Missing or stale deductible coverage"):
        seal(pending, first_old)
    with rejects(sink.db, "Wrong contract"):
        sink.register(uuid4(), issued, day, a, {})
    with rejects(sink.db, "Conflicting loss"):
        sink.register(cid(old_a), site, day, b, {})
    for case, v, s in ((old_a, site, a), (old_b, replace(site, coverage_id=flood), b)):
        assert sink.register(cid(case), v, day, s, {}) == cid(case)
        assert sink.register(cid(case), v, day, s, {}) == cid(case)
    assert sink.register(cid(old_a), issued, day, a, {}) == cid(old_a)
    assert one(db, "select contract_revision from claim.loss_cover where claim_id=%s", cid(old_a)) == 2
    assert (
        one(
            db,
            "select contract_revision from adjudication.deductible_results where run_id=%s",
            pending[0],
        )
        == 1
    )
    with rejects(db, "Missing or stale deductible coverage"):
        seal(pending, first_old)
    readopted = one(db, "select clock_timestamp()")
    corrections = port.pending(issued.policy_id)
    assert corrections == {old_a[0]: 300000, old_b[0]: 500000}
    plan, batch = prepare({c[0]: c for c in (old_a, old_b)}, corrections)
    assert sorted(p.delta_minor for p in plan) == [-20000, 0]
    with rejects(db, "Stale deductible prefix"):
        port.post([next(r for r in batch if r.previous == first_old)])
    assert port.post(batch) == port.post(batch[::-1])
    assert awards(old_a, old_b) == [250000, 450000]
    assert not port.pending(issued.policy_id)

    def audit(stamp):
        return db.execute(
            "select known_revision,adopted_revision,sealed_revision,awarded from claim.case_at(%s,%s,%s)",
            (cid(old_b), day, stamp),
        ).fetchone()

    assert audit(before) == (1, 1, 1, 470000)
    assert audit(after) == (2, 1, 1, 470000)
    assert audit(readopted) == (2, 2, 1, 470000)
    assert audit(one(db, "select clock_timestamp()")) == (2, 2, 2, 450000)
    print(
        "  P0 historical known/adopted/sealed revisions 111→211→221→222, original 470000 preserved OK"
    )
    from journey import invalid

    with invalid("conflicting decision"):
        port.post([replace(batch[0], previous=None)])
    assert (
        one(
            db,
            "select count(*) from adjudication.active_deductibles where deductible_id=(select deductible_id from adjudication.deductible_runs where run_id=%s)",
            approved_a[0],
        )
        == 0
    )
    print(
        "  P0 delayed V2, received 1/3/3/2/2, as-of PAS=2 vs claims=1, same claims V1→V2, stale blocked, cross-account 250000/470000→250000/450000 OK"
    )

    finance = owners["finance"]

    def reconcile(unit, delta, net):
        def forward(n):
            return relay("claim", "finance", "adjustment", unit, n)

        assert forward(2) == forward(2)
        assert not one(finance, "select count(*) from finance.unit_balances where unit_id=%s", unit)
        assert forward(1) == forward(1)
        assert forward(2)
        assert finance.execute(
            "select awarded,paid,outstanding,recovery_due from finance.unit_balances where unit_id=%s",
            (unit,),
        ).fetchone() == (net, 0, net, 0)
        assert (
            one(
                finance,
                """select coalesce(sum(l.signed_amount),0)
            from finance.inbox_v1 i join accounting.journal_lines l on l.journal_id=i.event_id
            where i.object_id=%s and i.revision=2 and l.account_code='CLAIMS_EXPENSE'""",
                unit,
            )
            == delta
        )
        assert (
            one(
                finance,
                """select count(*) from finance.inbox_v1 where object_id=%s and
            (body->>'amount')::numeric+(body->>'reversal')::numeric=(body->>'delta')::numeric""",
                unit,
            )
            == 2
        )

    from temporal import bank_case, owner_clocks

    relay("claim", "finance", "adjustment", old_b[0])
    bank_case(finance, finance_inbox, old_b[0], relay)
    reconcile(old_a[0], 0, 250000)
    print(
        "  P0 finance adjustment 2/2/1/1/2, full reversal, -20000 and zero, no duplicate bank or journal OK"
    )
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
    plan, batch = prepare({c[0]: c for c in (left, right)}, {left[0]: 200000})
    assert [item.delta_minor for item in plan] == [-100000, 10000]
    with rejects(db, "Stale deductible prefix"):
        port.post(batch[:1])
    assert (
        one(
            db,
            "select count(*) from adjudication.active_deductibles where deductible_id=%s",
            account(l),
        )
        == 2
    )
    assert [item.previous for item in batch] == [first, second]
    assert port.post(batch) == port.post(batch)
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
        == 1330000
    )
    print(
        "  D1 partial replay rolled back, both replacements committed, active withholding 70000, cash 630000"
    )
    reconcile(left[0], -100000, 150000)
    reconcile(right[0], 10000, 480000)
    reverse = event(START)
    A = open_case(issued, a, reverse)
    B = open_case(replace(issued, coverage_id=flood), b, reverse)
    seal(run(B, 500000, 450000))
    plan, batch = prepare({c[0]: c for c in (A, B)}, {A[0]: 300000})
    assert [p.delta_minor for p in plan] == [250000, 20000]
    assert port.post(batch) == port.post(batch)
    assert awards(A, B) == [250000, 470000]
    reconcile(B[0], 20000, 470000)
    print(
        "  P0 event MAX, signed section order AB=BA 250000/470000, +20000, reassessment -100000/+10000 OK"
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
    with rejects(db, "Stale deductible prefix"):
        seal(pending[loser])
    plan, batch = prepare({c[0]: c for c in contenders}, {contenders[loser][0]: 60000})
    assert port.post(batch) == port.post(batch)
    assert awards(*[c for _, c in sorted(zip((a, b), contenders))]) == [0, 20000]

    early_day = date(2026, 4, 3)
    late_day = date(2026, 7, 5)
    early = open_case(replace(annual, coverage_id=flood), a, event(early_day), early_day)
    late = open_case(annual, b, event(late_day), late_day)
    seal(run(late, 70000, 0))
    plan, batch = prepare({c[0]: c for c in (early, late)}, {early[0]: 80000})
    assert [p.context.position_no for p in plan] == [1, 2]
    port.post(batch)
    assert awards(early, late) == [0, 50000]
    reconcile(late[0], 50000, 50000)
    print("  P0 annual LOSS_FIRST AB=BA 0/50000, same-day SSI loser re-planned in product order OK")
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
        current = amend(svc, reviewers, relay, book, current, late_day + timedelta(days=1 + i), code)
        case = open_case(current, a, event(current.effective_on))
        if code == "FIRST":
            with rejects(db, "Missing or incorrect deductible"):
                run(case, gross, 1080000)
        seal(run(case, gross, net))
    print(
        "  D1 insured sum vs value, S→D 1000000 vs D→S 1080000, wrong order rejected, cap-first and band OK"
    )

    from reference.coverage import assess
    from reference.lifecycle import coverage_at

    # Insert an earlier segment after several later approvals have been recorded.
    retro_day = date(2026, 8, 1)
    future = amend(svc, reviewers, relay, book, current, retro_day + timedelta(days=30), "SITE")
    observed = one(db, "select clock_timestamp()")
    retro = amend(
        svc, reviewers, relay, book, future, retro_day, "FIX", decided=retro_day + timedelta(days=35)
    )
    now = one(db, "select clock_timestamp()")
    assert at(claims, Cutoff(retro_day, observed)).revision == current.revision
    assert at(claims, Cutoff(retro_day, now)).revision == retro.revision
    for v in (retro, future):
        assert coverage_at(book, issued.policy_id, v.effective_on) == v
        assert at(claims, Cutoff(v.effective_on, now)).revision == v.revision
        assert (
            assess(TermHistory(db), v.policy_id, v.coverage_id, a, v.effective_on, {}).revision
            == v.revision
        )
        seal(run(open_case(v, a, event(v.effective_on)), 150000, 50000 if v == retro else 100000))
    assert at(claims, Cutoff(retro_day, now)).valid_until == future.effective_on
    owner_clocks(owners, db)
    print(
        "  P0 backdated endorsement bounded by later segment, delayed underwriting, PAS/claims/python replay OK"
    )

    # A first-position withdrawal must also replace the other unit.
    day = date(2026, 10, 1)
    v = amend(svc, reviewers, relay, book, retro, day, "MAX")
    pair = event(day)
    x = open_case(v, a, pair)
    y = open_case(replace(v, coverage_id=flood), b, pair)
    seal(run(x, 300000, 250000))
    seal(run(y, 500000, 470000))
    cases = {c[0]: c for c in (x, y)}
    plan, batch = prepare(cases, {x[0]: 300000}, {x[0]: "EVIDENCE_REVOKED"})
    assert [e.delta_minor for e in plan] == [-250000, -20000]
    with rejects(db, "Rule exception or superseded basis"):
        port.post([replace(batch[0], denial="NOT_COVERED"), batch[1]])
    with rejects(db, "Stale deductible prefix"):
        port.post(batch[:1])
    assert awards(x, y) == [250000, 470000]
    assert port.post(batch) == port.post(batch[::-1])
    assert awards(y) == [450000]
    print("  P0 revoked evidence releases first position, partial batch fails, second 470000→450000 OK")

    def transition(current, operation):
        cmd = Change(
            uuid4(), current.policy_id, current.revision, operation, day, current.terms_hash, uuid4()
        )
        svc["endorsements"].execute(
            """insert into endorsements.requests
           values(%s,%s,%s,%s,%s,%s,'consent',uuidv7())""",
            (cmd.change_id, cmd.policy_id, cmd.base_revision, operation, day, cmd.terms_hash),
        )
        Local(reviewers["endorsements"]).save(cmd)
        relay("endorsements", "policy_admin", "approved", cmd.change_id)
        state = apply(book, cmd)
        for dest in ("endorsements", "claim"):
            relay("policy_admin", dest, "term", state.policy_id, state.revision)
        return state

    day = date(2026, 11, 1)
    late = open_case(v, a, event(day), day)
    unit = late[0]
    first = seal(run(late, 300000, 250000))
    stale = run(late, 250000, 200000)
    from reference.pg_reassessment import ClaimsImpact
    from reference.reassessment import discover

    impact = ClaimsImpact(db)
    lapsed = transition(v, "LAPSE")
    before = discover(impact, {unit})[unit]
    assert before.needs_adoption and before.contract_changed and before.head == first
    with rejects(sink.db, "No active cover"):
        sink.register(uuid4(), lapsed, day, a, {})
    with rejects(db, "Missing or stale deductible"):
        seal(stale, first)
    for _ in range(2):
        assert sink.register(cid(late), lapsed, day, a, {}) == cid(late)
    with rejects(db, "Missing deductible context"):
        run(late, 300000, 250000)
    changes = port.pending(v.policy_id)
    assert changes == {unit: 300000}
    adopted = discover(impact, {unit})[unit]
    assert not adopted.needs_adoption and adopted.contract_changed and adopted.standing == "LAPSED"
    plan, batch = prepare({unit: late}, changes)
    assert plan[0].denial == "LAPSED" and plan[0].delta_minor == -250000
    second = port.post(batch)[batch[0].run]
    assert port.post(batch)[batch[0].run] == second
    assert not port.pending(v.policy_id)
    assert (
        one(db, "select decision_code from adjudication.current_awards where review_unit_id=%s", unit)
        == "DENIED"
    )
    assert (
        one(db, "select count(*) from adjudication.ordered_deductibles where review_unit_id=%s", unit)
        == 0
    )
    active = transition(lapsed, "REINSTATE")
    assert sink.register(cid(late), active, day, a, {}) == cid(late)
    changes = port.pending(v.policy_id)
    assert changes == {unit: 300000}
    plan, batch = prepare({unit: late}, {unit: 250000})
    assert plan[0].replaces == second and plan[0].delta_minor == 200000
    assert port.post(batch) == port.post(batch)
    assert awards(late) == [200000]
    print(
        "  P0 same case ACTIVE 250000 → LAPSED denial 0 → REINSTATED revised 200000, stale and duplicate OK"
    )
    from redress import settle_reversal

    settle_reversal(db, owners["finance"], finance_inbox, reviewer, bank, relay, unit, first, second)

    pool = amend(svc, reviewers, relay, book, active, date(2026, 12, 1), "POOL")
    days = [pool.effective_on + timedelta(days=i) for i in range(11)]
    group = [open_case(pool, a, event(d), d) for d in days]
    cases = {c[0]: c for c in group}
    root = group[0][0]
    amounts = {u: 10000 for u in cases}
    amounts[root] = 120000
    plan, batch = prepare(cases, amounts)
    assert [r.result.payable for r in plan] == [100000] + [0] * 10
    port.post(batch)
    assert awards(*group) == [100000] + [0] * 10
    scope = discover(impact, {root})
    assert cases.keys() <= scope.keys()
    assert all(scope[u].head and not scope[u].contract_changed for u in cases)
    plan, batch = prepare(cases, {root: 120000}, {root: "EVIDENCE_REVOKED"})
    assert [r.delta_minor for r in plan] == [-100000] + [9000] * 10
    with rejects(db, "Stale deductible prefix"):
        port.post(batch[:-1])
    assert awards(*group) == [100000] + [0] * 10
    assert port.post(batch[::-1]) == port.post(batch)
    assert awards(*group[1:]) == [9000] * 10
    print("  P0 11 cases shared 100000 cap, missing last rejected, full replacement 0 + 10 × 9000 OK")
