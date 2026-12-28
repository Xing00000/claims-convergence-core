"""Real PostgreSQL 18 ports. Same contract across a shared DB and separate DBs."""

import argparse
import re
from contextlib import ExitStack
from dataclasses import replace
from uuid import uuid4
import json

from postgres18 import cluster, one, rejects, money_cases, accept, publish
from deployment import build, compose, ROOT, PARTNERS, LIFECYCLE, ADAPTERS
from reference.delivery import Key, transfer
from journey import journey, settle, invalid
from scenarios import governance, shared_limit, compare_terms, benefit_guards
from reference.pg_delivery import Claims, Published, Channel
from reference.exchange import forward, EventKey
# Independently expected relay accounts for the integration tests.
ROUTES = {'applications': ('catalog.offer',),
 'billing': ('underwriting.ruling',),
 'claim': ('policy_admin.term', 'finance.recovered'),
 'endorsements': ('policy_admin.term', 'underwriting.amended'),
 'finance': ('claim.adjustment', 'claim.principal'),
 'policy_admin': ('applications.submitted',
                  'underwriting.ruling',
                  'billing.premium',
                  'endorsements.approved',
                  'underwriting.amended',
                  'catalog.offer'),
 'reinsurance': ('policy_admin.term', 'finance.paid', 'claim.request'),
 'underwriting': ('applications.submitted', 'endorsements.proposed')}

FEEDS = ("directory", "policy_admin", "documents", "clinical", "registry", "catalog")


def check_ownership():
    def tables(profile):
        return set(re.findall(r"^create table (\w+\.\w+)", build(profile), re.M))

    current = tables("claims")
    inventory = {}
    for line in (ROOT / "docs/ownership.md").read_text().splitlines():
        if line.startswith(("|本地|", "|外置|", "|投影|", "|回執|")):
            _, kind, _, schema, names, _ = line.split("|")
            for table in names.split():
                key = schema + "." + table
                assert key not in inventory, key
                inventory[key] = kind
    external = {k for k, v in inventory.items() if v == "外置"}
    assert set(inventory) - external == current, set(inventory) ^ (current | external)
    assert tables("finance") <= external
    upstream = set().union(*(tables(p) for p in ("catalog", "directory", "registry", "finance")))
    assert external <= upstream, external - upstream
    print("Ownership", len(current), "claims tables,", len(external), "external dependencies")


def install(connect, name, bundled):
    names = {n: name if bundled else n for n in PARTNERS}
    with connect("postgres", "bootstrap") as admin:
        for n in PARTNERS:
            if not bundled and n != "finance":
                admin.execute(f"create database {n} owner builder")
            admin.execute(f"grant create on database {names[n]} to {n}_owner")
    with connect(name) as db:
        db.execute(build("claims"))
        for t in (
            "rules.nodes",
            "party.unit_names",
            "party.organization_unit_relations",
            "party.party_roles",
            "party.party_preferences",
            "property.catastrophe_codes",
        ):
            assert one(db, "select to_regclass(%s)", t) is None
        assert one(db, "select count(*) from pg_tables where tableowner=current_user") == 386
    for n in PARTNERS:
        with connect(names[n], n + "_owner") as db:
            db.execute(build(n))
            assert not one(
                db,
                """select exists(select from pg_constraint c
             join pg_class a on a.oid=c.conrelid join pg_class b on b.oid=c.confrelid
             where c.contype='f' and a.relowner<>b.relowner)""",
            )
            if not bundled:
                assert one(db, "select to_regnamespace('claim')") is None
    return names


def approve(db, schema, k, packet):
    db.execute(f"select {schema}.approve84('RELEASE',%s,%s::jsonb)", (k, packet))


def document_cases(db, docs, party, incident_party=None):
    """The same input contract works without visits, procedures or clinical feeds."""
    def series(code, kind, sources, scheme=None, incident=False):
        t = one(db, """insert into evidence.fact_types
          (fact_scheme,fact_version,fact_code,fact_name,result_kind,result_scheme,result_version,
           unit_scheme,unit_code,minimum,maximum)
          values ('CLAIM','1',%s,%s,%s,%s,%s,%s,%s,%s,%s) returning fact_type_id""",
                code, code, kind, scheme, '1' if scheme else None,
                *(('UCUM','{score}',0,100) if kind == 'NUMBER' else (None,)*4))
        for source in sources:
            db.execute("insert into evidence.fact_source_types values(%s,'DOC','1',%s)", (t, source))
        return one(db, """insert into evidence.fact_series(fact_type_id,incident_party_id,party_id)
           values(%s,%s,%s) returning fact_id""", t, incident_party if incident else None,
                   None if incident else party)

    def record(key, sources, code=None, score=None, day=None, withdraw=False, early=False):
        vid = uuid4()
        for doc in sources:
            db.execute("insert into evidence.fact_sources values(%s,%s)", (vid, docs[doc]))
        return one(db, """insert into evidence.fact_versions values(%s,%s,date '2025-01-01',
          case when %s then '2000-01-01'::timestamptz else clock_timestamp() end,%s,%s,%s,%s)
          returning recorded_at""", vid, key, early, 'WITHDRAWN' if withdraw else 'ASSERTED',
                   code, score, day)

    db.execute("""insert into evidence.fact_codes values
        ('ICD','1','X','檢查結果甲'),('ICD','2','X','檢查結果乙'),('OTHER','1','X','檢查結果丙'),
        ('ICD','2','NEW','新版結果'),('CARE','1','A','需照護'),('CARE','2','B','需照護'),
        ('DEATH_STATUS','1','CERTIFIED','已證明死亡'),('STATUS','1','ALIVE','生存')""")
    with rejects(db, "duplicate key", "23505"):
        db.execute("insert into evidence.fact_codes values('ICD','1','X','重複')")
    with rejects(db, "check constraint", "23514"):
        db.execute("insert into evidence.fact_codes values(' ','1','X','空白')")
    with rejects(db, "result_version", "23502"):
        db.execute("insert into evidence.fact_codes values('ICD',null,'X','未指定版本')")
    dx = series('CONDITION','CODE',['CERT','PATH'],'ICD',bool(incident_party))
    score = series('BARTHEL','NUMBER',['SCALE'])
    care = series('CARE','CODE',['SCALE'],'CARE')
    death = series('DEATH','CODE',['DEATH','REMOVAL'],'DEATH_STATUS',bool(incident_party))
    alive = series('LIVING','CODE',['REGISTER'],'STATUS')
    date = series('ATTESTED','DATE',['NOTARY'])
    for invalid in ('需照護','B','UNKNOWN'):
        with rejects(db,'Invalid fact result'):
            record(care,['SCALE'],invalid)
    with rejects(db,'Invalid fact result'):
        record(dx,['CERT'],'NEW')
    with rejects(db,'Document type'):
        record(alive,['REMOVAL'],'ALIVE')
    with rejects(db,'Document type'):
        record(death,['CERT'],'CERTIFIED')
    for invalid in (-1,101):
        with rejects(db,'Invalid fact result'):
            record(score,['SCALE'],score=invalid)
    with rejects(db,'Invalid fact result'):
        record(score,['SCALE'],'A')
    with rejects(db,'Missing or premature'):
        record(dx,[],'X')
    with rejects(db,'Missing or premature'):
        record(dx,['PATH'],'X',early=True)
    with rejects(db,'Invalid fact sequence'):
        record(score,['SCALE'],withdraw=True)
    record(date,['NOTARY'],day='2025-01-01')
    record(death,['DEATH','REMOVAL'],'CERTIFIED')
    record(alive,['REGISTER'],'ALIVE')
    record(dx,['CERT','PATH'],'X')
    record(care,['SCALE'],'A')
    first = record(score,['SCALE'],score=20)
    second = record(score,['SCALE'],score=40)
    last = record(score,['SCALE'],withdraw=True)
    lookup = "select max(measurement) from evidence.as_of(%s,%s,%s)"
    for clock, expected in ((first,20),(second,40),(last,None)):
        assert one(db,lookup,score,'2025-01-01',clock)==expected
    assert one(db,lookup,score,'2024-12-31',first) is None
    assert one(db,"""select count(distinct v.fact_id) from evidence.fact_versions v
        join evidence.fact_sources using(fact_version_id) where evidence_id=%s""",docs['SCALE'])==2
    with rejects(db,'Fact sources sealed'):
        db.execute("""insert into evidence.fact_sources select fact_version_id,%s
         from evidence.fact_versions where fact_id=%s""",(docs['SCALE'],alive))
    with rejects(db,'check constraint','23514'):
        record(dx,['CERT'],'X',score=1)
    assert one(db,"""select result_name from evidence.fact_versions join evidence.fact_series using(fact_id)
        join evidence.fact_types using(fact_type_id) join evidence.fact_codes using(result_scheme,result_version,result_code)
        where fact_id=%s""",care)=='需照護'
    print("  7 document types, coded/date/score facts, source sealing and as-of withdrawal OK")


DOCUMENTS = ('NOTARY','CERT','DEATH','PATH','SCALE','REMOVAL','REGISTER')


def code_cases(db, party, proof, docs):
    incident, subject = uuid4(), uuid4()

    def fact(table):
        k = one(db, """insert into claim.fact_changes
            (entity_name,operation,effective_on,recorded_at,actor_ref,change_note)
            values(%s,'ASSERT',current_date,clock_timestamp(),'review','fixture')
            returning change_id""", table)
        db.execute("insert into claim.change_sources values(%s,%s)", (k, proof))
        return k

    with db.transaction(force_rollback=True):
        db.execute("insert into claim.h_incidents values(%s,%s,current_date)",
                   (fact("incidents"), incident))
        db.execute("insert into claim.h_incident_parties values(%s,%s,%s,%s)",
                   (fact("incident_parties"), subject, incident, party))
        document_cases(db, docs, party, subject)
        for scheme, version in (("A", "1"), ("A", "2"), ("B", "1")):
            # Classifications are coded assertions with documentary provenance, even before a policy exists.
            kind = one(db, """insert into evidence.fact_types
                (fact_scheme,fact_version,fact_code,fact_name,result_kind,result_scheme,result_version)
                values('OBS',%s,%s,'事件分類','CODE',%s,%s) returning fact_type_id""",
                version,scheme,scheme,version)
            db.execute("insert into evidence.fact_codes values(%s,%s,'X','分類')",(scheme,version))
            db.execute("""insert into evidence.fact_source_types select %s,type_scheme,type_version,type_code
                from evidence.evidence_records where evidence_id=%s""",(kind,proof))
            with rejects(db,'check constraint','23514'):
                db.execute("""insert into evidence.fact_series(fact_type_id,incident_id,incident_party_id)
                    values(%s,%s,%s)""",(kind,incident,subject))
            series = one(db,"""insert into evidence.fact_series(fact_type_id,incident_id)
                values(%s,%s) returning fact_id""",kind,incident)
            ver = uuid4()
            db.execute("insert into evidence.fact_sources values(%s,%s)",(ver,proof))
            db.execute("""insert into evidence.fact_versions values
                (%s,%s,current_date,clock_timestamp(),'ASSERTED','X',null,null)""",(ver,series))
            db.execute("insert into claim.h_procedures values(%s,%s,%s,%s,%s,'X',current_date)",
                       (fact("procedures"), uuid4(), subject, scheme, version))
        assert one(db, """select count(distinct (result_scheme,result_version,result_code))
            from evidence.fact_series join evidence.fact_types using(fact_type_id)
            join evidence.fact_versions using(fact_id) where incident_id=%s""",incident) == 3
        assert one(db, """select count(distinct (procedure_scheme,procedure_version,procedure_code))
            from medical.procedures where incident_party_id=%s""", subject) == 3


def release(db, author, verifier, checker, source, sink, proof):
    rule, clause, version, model = [uuid4() for _ in range(4)]
    with author.transaction():
        author.execute("insert into catalog.evidence_records values(%s)", (proof,))
        author.execute("insert into catalog.benefit_types values('CORE','1','TEST','test')")
        author.execute("""insert into catalog.benefit_types values
            ('ALT','1','TEST','alternate'),('CORE','2','TEST','revised')""")
        author.execute("insert into catalog.clauses values(%s,'CORE','T','test')", (clause,))
        author.execute(
            "insert into catalog.clause_versions values(%s,%s,'1',%s)", (version, clause, proof)
        )
        author.execute("insert into catalog.clause_benefits select %s,benefit_scheme,benefit_version,benefit_code from catalog.benefit_types", (version,))
        with rejects(author, "foreign key", "23503"):
            author.execute("insert into catalog.clause_benefits values(%s,'ALT','2','TEST')", (version,))
        author.execute(
            """insert into catalog.calculation_rule_versions
            values(%s,'CORE','T','1',current_date-30,null,now(),'sha256:'||repeat('a',64),1000,'USD')""",
            (rule,),
        )
        author.execute(
            "insert into catalog.benefit_rules values(%s,'T',%s,'CORE','1','TEST',false)", (rule, version)
        )
        author.execute(
            "insert into catalog.award_requirements values(%s,'NONE','MULTIPLE','BASE',1,'test',0)",
            (rule,),
        )
        author.execute(
            "insert into catalog.rule_fact_inputs values(%s,'claim_review_units',false)", (rule,)
        )
        author.execute("insert into rules.model_versions values(%s,'pay','1','CORE-2')", (model,))
        author.execute("insert into rules.nodes values(%s,'pay')", (model,))
        author.execute("insert into rules.outputs values(%s,'PAYABLE','pay')", (model,))
        author.execute("insert into rules.constants values(%s,'pay','MONEY','100')", (model,))
        author.execute("insert into rules.bindings values(%s,%s)", (model, rule))
    event = "insert into catalog.rule_release_events values(%s,%s,now(),'publisher',%s)"
    with rejects(author, "missing or mismatched"):
        author.execute(event, (rule, "PUBLISH", proof))
    with rejects(db, "Release requires"):
        publish(db, rule, proof)
    packet = one(author, "select rules.proposal85(%s,%s,'publisher')::text", rule, proof)
    approve(verifier, "catalog", rule, packet)
    author.execute(event, (rule, "PUBLISH", proof))
    with rejects(author, "released model"):
        author.execute("update rules.constants set literal='900'")
    with rejects(author, "released product"):
        author.execute("insert into catalog.required_reviews values(%s,'LATE')", (rule,))
    key = Key("catalog", rule)
    sent = source.read(key)
    assert "literal" not in sent.payload
    package = json.loads(sent.payload)["package"]
    assert package["benefit_types"] == [dict(benefit_scheme="CORE", benefit_version="1",
                                             benefit_code="TEST", benefit_name="test")]
    assert len(package["clause_benefits"]) == 1
    with rejects(sink.db, "missing or mismatched"):
        sink.receive(sent)
    # Even an approved envelope cannot splice in a different dictionary edition.
    other = uuid4()
    mismatch = json.loads(sent.payload.replace(str(rule), str(other)))
    mismatch["package"]["benefit_types"][0]["benefit_version"] = "2"
    payload = json.dumps(mismatch)
    approve(checker, "claim", other, payload)
    with rejects(sink.db, "Inconsistent benefit identity"):
        sink.receive(replace(sent, key=Key("catalog", other), payload=payload))
    approve(checker, "claim", rule, sent.payload)
    with rejects(sink.db, "missing or mismatched"):
        sink.receive(replace(sent, payload=sent.payload.replace('"BASE"', '"OTHER"')))
    assert not one(db, "select exists(select from product.benefit_rules)")
    assert sink.receive(sent) == transfer(source, sink, key)
    assert one(db, "select count(*) from product.rule_release_events") == 1
    assert one(db, "select count(*) from product.award_requirements") == 1
    with db.transaction(force_rollback=True):
        policy, coverage = uuid4(), uuid4()
        db.execute("insert into policy.policies values(%s,'CODE')", (policy,))
        db.execute("insert into policy.policy_coverages values(%s,%s,'GROUP','C','BASE','T')",
                   (coverage, policy))
        db.execute("""insert into product.benefit_types values
            ('ALT','1','TEST','alternate'),('CORE','2','TEST','revised')""")
        db.execute("""insert into policy.coverage_benefits
            select %s,%s,benefit_scheme||benefit_version,benefit_scheme,benefit_version,benefit_code
            from product.benefit_types""", (clause, coverage))
        assert db.execute("""select benefit_ref from claim.v_coverage_rules
            where coverage_id=%s and rule_version_id=%s""", (coverage, rule)).fetchall() == [("CORE1",)]
    print("  source freeze, approval on both sides, direct publish and tampered package rejected")
    return rule, proof, clause


def run(connect, name, bundled, evm):
    print(name, "same DB" if bundled else "separate DBs")
    names = install(connect, name, bundled)
    with ExitStack() as stack:

        def open_db(n, login):
            return stack.enter_context(connect(n, login))

        routes = {}

        def relay(src, dest, topic, key, revision=1):
            if (src, dest) not in routes:
                who = f"relay_{src}_{dest}"
                routes[src, dest] = tuple(
                    Channel(open_db(names.get(n, name), who), n, dest) for n in (src, dest)
                )
            left, right = routes[src, dest]
            return forward(left, right, EventKey(src, topic, key, revision))

        reviewers = {n: open_db(names[n], n + "_reviewer") for n in ["underwriting", "endorsements"]}
        db = open_db(name, "builder")
        owners = {n: open_db(names[n], n + "_owner") for n in PARTNERS}
        sources = {n: Published(open_db(names[n], "claims_" + n + "_feed")) for n in FEEDS}
        sinks = {n: Claims(open_db(name, "claims_" + n + "_feed")) for n in FEEDS}

        def send(n, k, v=1):
            return transfer(sources[n], sinks[n], Key(n, k, v))

        proof, party, metric, cat = [uuid4() for _ in range(4)]
        owners["documents"].execute(
            """insert into documents.versions values
            (%s,'T','fixture','1','DOC','1','T',repeat('a',64),'private://secret')""",
            (proof,),
        )
        d = sources["documents"].read(Key("documents", proof))
        assert "private" not in d.payload
        legacy = json.loads(d.payload)
        del legacy["type_scheme"]
        with rejects(sinks["documents"].db, "Invalid field type_scheme"):
            sinks["documents"].receive(replace(d, payload=json.dumps(legacy)))
        with rejects(sinks["directory"].db, "Wrong delivery"):
            sinks["directory"].receive(d)
        with rejects(sinks["documents"].db, "Unexpected fields"):
            sinks["documents"].receive(replace(d, payload='{"bank_account":"private"}'))
        with rejects(sinks["documents"].db, "permission denied", "42501"):
            sinks["documents"].db.execute("select * from claim.inbox")
        with rejects(sources["documents"].db, "permission denied", "42501"):
            sources["documents"].db.execute("select * from documents.versions")
        assert send("documents", proof) == send("documents", proof)
        with rejects(sinks["documents"].db, "Conflicting delivery"):
            sinks["documents"].receive(replace(d, payload=d.payload.replace("fixture", "changed")))
        with rejects(db, "Immutable delivery"):
            db.execute("truncate claim.inbox")
        owner = owners["directory"]
        owner.execute("insert into directory.parties values(%s,'PERSON','A')", (party,))
        owner.execute("insert into directory.evidence_records values(%s)", (proof,))
        owner.execute(
            """insert into directory.party_versions values
          (%s,1,current_date,%s,'A'),(%s,2,current_date,%s,'B')""",
            (party, proof, party, proof),
        )
        with rejects(sinks["directory"].db, "Unexpected revision"):
            send("directory", party, 2)
        first = send("directory", party)
        send("directory", party, 2)
        assert first == send("directory", party)
        assert one(db, "select display_name from party.parties") == "B"
        assert one(db, "select display_name from claim.h_parties where change_id=%s", first) == "A"
        docs = {kind: uuid4() for kind in DOCUMENTS}
        for kind, key in docs.items():
            owners["documents"].execute("""insert into documents.versions values
             (%s,'T',%s,'1','DOC','1',%s,repeat('b',64),'private://original')""", (key,kind,kind))
            assert send("documents",key) == send("documents",key)
        code_cases(db, party, proof, docs)
        for scheme, key in (("SCALE", metric), ("OTHER", uuid4())):
            owners["clinical"].execute("insert into clinical.assessment_metrics values(%s,'A','1','M')", (scheme,))
            owners["clinical"].execute("insert into clinical.metric_ids values(%s,%s,'A','1','M')", (key, scheme))
            send("clinical", key)
        assert one(db, "select count(distinct instrument_scheme) from medical.assessment_metrics") == 2
        owners["registry"].execute("insert into registry.catastrophes values(%s)", (cat,))
        send("registry", cat)
        print(
            "  source ACL, field whitelist, lost ack, conflicting retry, ordered corrections and scope OK"
        )
        checker = open_db(name, "claims_release_verifier")
        author = owners["catalog"]
        refs = release(
            db,
            author,
            open_db(names["catalog"], "catalog_release_verifier"),
            checker,
            sources["catalog"],
            sinks["catalog"],
            proof,
        )
        svc = {n: open_db(names[n], n + "_service") for n in (*LIFECYCLE, *ADAPTERS, "policy_admin")}
        for dest in ("applications", "policy_admin"):
            relay("catalog", dest, "offer", refs[0])
        governance(
            owners["membership"],
            svc["membership"],
            open_db(names["membership"], "alice"),
            open_db(names["membership"], "bob"),
        )
        registered, treaty, offer = journey(
            relay,
            reviewers,
            svc,
            owners["mutual"],
            open_db(names["mutual"], "alice"),
            open_db(names["mutual"], "bob"),
            sources["catalog"],
            sinks["policy_admin"],
            send,
            refs[0],
            party,
            proof,
        )
        compare_terms(db, registered[0])
        left, right = routes["policy_admin", "reinsurance"]
        sample = left.load(EventKey("policy_admin", "term", treaty.policy_id))
        assert "schedule" not in sample.body and "application_id" not in sample.body
        with rejects(left.db, "permission denied", "42501"):
            left.db.execute("select * from policy_admin.outbox")
        with rejects(right.db, "Conflicting event"):
            right.accept(replace(sample, body="{}"))
        with rejects(right.db, "Wrong event channel"):
            right.accept(replace(sample, key=replace(sample.key, origin="finance", topic="paid")))
        with rejects(right.db, "Conflicting event"):
            right.accept(replace(sample, key=replace(sample.key, revision=99)))
        print("  relay ACL, purpose-limited payload, wrong sender, gap and conflicting retry OK")
        if evm:
            from chain import anchor
            from reference.proofs import Subject

            digest = one(svc["mutual"], "select mutual.digest(%s)", offer.mandate)
            anchor(svc["notary"], Subject("mutual", offer.mandate, 1), bytes.fromhex(digest))
        rows = money_cases(
            connect, name, db, open_db(name, "claims_payment_verifier"), refs, registered
        )
        benefit_guards(db, registered, refs)
        shared_limit(connect, name, db, registered, refs)
        assert accept(owners["finance"], rows) == accept(owners["finance"], rows[::-1])
        settle(svc, db, owners["finance"], rows, treaty, offer, relay)
        from deductibles import exercise

        exercise(
            db,
            author,
            open_db(names["catalog"], "catalog_release_verifier"),
            checker,
            open_db(name, "claims_run_verifier"),
            sources,
            sinks,
            relay,
            send,
            svc,
            reviewers,
            proof,
            open_db(name, "builder"),
            owners,
            Channel(open_db(names["finance"], "relay_claim_finance"), "finance"),
            open_db(names["finance"], "finance_recovery_reviewer"),
            open_db(names["finance"], "finance_bank_feed"),
        )
        rule = refs[0]
        author.execute(
            """insert into catalog.rule_release_events values
                          (%s,'WITHDRAW',now(),'publisher',%s)""",
            (rule, proof),
        )
        with invalid("withdrawn"):
            offer.current()
        withdrawal = sources["catalog"].read(Key("catalog", rule, 2))
        with rejects(sinks["catalog"].db, "missing or mismatched"):
            sinks["catalog"].receive(withdrawal)
        approve(checker, "claim", json.loads(withdrawal.payload)["event_id"], withdrawal.payload)
        assert send("catalog", rule, 2) == send("catalog", rule, 2)
        assert dict(db.execute("""select event_kind,count(*) from product.rule_release_events
            group by event_kind""").fetchall()) == {"PUBLISH":3,"WITHDRAW":1}
        print("  financial receipt and verified withdrawal OK")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--evm", action="store_true", help="also anchor the joint mandate on a local EVM")
    args = cli.parse_args()
    check_ownership()
    with cluster() as connect:
        with connect("postgres", "bootstrap") as admin:
            for role in (
                [
                    "finance_recovery_reviewer",
                    "finance_bank_feed",
                    "catalog_release_verifier",
                    "alice",
                    "bob",
                    "underwriting_reviewer",
                    "endorsements_reviewer",
                ]
                + sorted({f"relay_{t.split('.')[0]}_{d}" for d, ts in ROUTES.items() for t in ts})
                + [n + "_service" for n in (*LIFECYCLE, *ADAPTERS, "policy_admin")]
                + ["claims_" + n + "_feed" for n in FEEDS]
                + [n + "_owner" for n in PARTNERS]
            ):
                admin.execute("create role " + role + " login")
        with connect("postgres", "bootstrap") as admin:
            admin.execute("create database combined owner builder")
            admin.execute("create database minimal owner builder")
        with connect("minimal") as db:
            db.execute(build("claims", []))
            with db.transaction():
                docs = {kind: uuid4() for kind in DOCUMENTS}
                db.execute("insert into evidence.evidence_sources values('T','測試')")
                for kind, key in docs.items():
                    db.execute("insert into evidence.evidence_types values('DOC','1',%s,%s)",(kind,kind))
                    db.execute("""insert into evidence.evidence_records values
                        (%s,'T',%s,'1','DOC','1',%s,null,clock_timestamp())""",(key,kind,kind))
                party = uuid4()
                for name in ('parties','persons'):
                    change = one(db, """insert into claim.fact_changes
                        (entity_name,operation,effective_on,recorded_at,actor_ref)
                        values(%s,'ASSERT',current_date,clock_timestamp(),'fixture') returning change_id""",name)
                    db.execute("insert into claim.change_sources values(%s,%s)",(change,docs['NOTARY']))
                    if name=='parties':
                        db.execute("insert into claim.h_parties values(%s,%s,'PERSON','test')",(change,party))
                    else:
                        db.execute("insert into claim.h_persons values(%s,%s,null,null,null)",(change,party))
                document_cases(db, docs, party)
        with connect("combined") as db:
            base = ("claims", *(p for p in PARTNERS if p not in ADAPTERS))
            db.execute(compose(base))

            def signature():
                return db.execute("""select n.nspname,c.relname,c.relkind,a.attname,a.atttypid,a.attnotnull,
                  a.attnum,a.atttypmod from pg_class c join pg_namespace n on n.oid=c.relnamespace
                  join pg_attribute a on a.attrelid=c.oid and a.attnum>0 and not a.attisdropped
                  where n.nspname not in ('mutual','notary','information_schema') and n.nspname not like 'pg_%'
                  order by 1,2,7""").fetchall()

            before = signature()
            assert not one(
                db, "select exists(select from pg_namespace where nspname in ('mutual','notary'))"
            )
            db.execute(compose(ADAPTERS))
            assert before == signature()
            print("  unchanged domain columns after installing both optional mappings", len(before))
            print("Full same-owner composition OK")
        run(connect, "split", False, args.evm)
        run(connect, "bundled", True, args.evm)


if __name__ == "__main__":
    main()
