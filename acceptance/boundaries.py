"""Real PostgreSQL 18 ports. Same contract across a shared DB and separate DBs."""

import argparse
import re
from contextlib import ExitStack
from dataclasses import replace
from uuid import uuid4
import json

from postgres18 import cluster, one, rejects, money_cases, accept, publish
from build_pg18 import build, compose, ROOT, PARTNERS, LIFECYCLE
from services.delivery import Key, transfer
from journey import journey, settle, invalid
from services.pg_delivery import Claims, Published

FEEDS = ("directory", "policy_admin", "documents", "clinical", "registry", "catalog")


def check_ownership():
    def tables(profile):
        return set(re.findall(r"^create table (\w+\.\w+)", build(profile), re.M))

    legacy = tables("reference-general") | tables("reference-life") | tables("finance")
    current = tables("general") | tables("life")
    inventory = {}
    for line in (ROOT / "domains/ownership.md").read_text().splitlines():
        if line.startswith(("|本地|", "|外置|", "|投影|", "|回執|")):
            _, kind, _, schema, names, _ = line.split("|")
            for table in names.split():
                key = schema + "." + table
                assert key not in inventory, key
                inventory[key] = kind
    assert set(inventory) == legacy | current
    assert {k for k, v in inventory.items() if v == "外置"} == legacy - current
    print(
        "Ownership",
        len(legacy),
        "original tables,",
        len(legacy - current),
        "outside claims including finance",
    )


def install(connect, name, bundled):
    names = {n: name if bundled else n for n in PARTNERS}
    with connect("postgres", "bootstrap") as admin:
        for n in PARTNERS:
            if not bundled and n != "finance":
                admin.execute(f"create database {n} owner builder")
            admin.execute(f"grant create on database {names[n]} to {n}_owner")
    with connect(name) as db:
        db.execute(build(name))
        for t in (
            "rules.nodes",
            "party.unit_names",
            "party.organization_unit_relations",
            "party.party_roles",
            "party.party_preferences",
            "property.catastrophe_codes",
        ):
            assert one(db, "select to_regclass(%s)", t) is None
        assert one(db, "select count(*) from pg_tables where tableowner=current_user") == (
            391 if name == "general" else 331
        )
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


def release(db, author, verifier, checker, source, sink, proof):
    rule, clause, version, model = [uuid4() for _ in range(4)]
    with author.transaction():
        author.execute("insert into catalog.evidence_records values(%s)", (proof,))
        author.execute("insert into catalog.benefit_types values('TEST','test')")
        author.execute("insert into catalog.clauses values(%s,'T','test')", (clause,))
        author.execute(
            "insert into catalog.clause_versions values(%s,%s,'1',%s)", (version, clause, proof)
        )
        author.execute("insert into catalog.clause_benefits values(%s,'TEST')", (version,))
        author.execute(
            """insert into catalog.calculation_rule_versions
            values(%s,'T','1',current_date,null,now(),'sha256:'||repeat('a',64))""",
            (rule,),
        )
        author.execute(
            "insert into catalog.benefit_rules values(%s,'T',%s,'TEST',false)", (rule, version)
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
        author.execute("update rules.constants set literal_value='900'")
    with rejects(author, "released product"):
        author.execute("insert into catalog.required_reviews values(%s,'LATE')", (rule,))
    key = Key("catalog", rule)
    sent = source.read(key)
    assert "literal_value" not in sent.payload
    with rejects(sink.db, "missing or mismatched"):
        sink.receive(sent)
    approve(checker, "claim", rule, sent.payload)
    with rejects(sink.db, "missing or mismatched"):
        sink.receive(replace(sent, payload=sent.payload.replace('"BASE"', '"OTHER"')))
    assert not one(db, "select exists(select from product.benefit_rules)")
    assert sink.receive(sent) == transfer(source, sink, key)
    assert one(db, "select count(*) from product.rule_release_events") == 1
    assert one(db, "select count(*) from product.award_requirements") == 1
    print("  source freeze, approval on both sides, direct publish and tampered package rejected")
    return rule, proof, clause


def run(connect, name, bundled, evm):
    print(name, "same DB" if bundled else "separate DBs")
    names = install(connect, name, bundled)
    with ExitStack() as stack:

        def open_db(n, login):
            return stack.enter_context(connect(n, login))

        db = open_db(name, "builder")
        owners = {n: open_db(names[n], n + "_owner") for n in PARTNERS}
        sources = {n: Published(open_db(names[n], "claims_" + n + "_feed")) for n in FEEDS}
        sinks = {n: Claims(open_db(name, "claims_" + n + "_feed")) for n in FEEDS}

        def send(n, k, v=1):
            return transfer(sources[n], sinks[n], Key(n, k, v))

        proof, party, metric, cat = [uuid4() for _ in range(4)]
        owners["documents"].execute(
            """insert into documents.versions values
            (%s,'T','fixture','1','T',repeat('a',64),'private://secret')""",
            (proof,),
        )
        d = sources["documents"].read(Key("documents", proof))
        assert "private" not in d.payload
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
        owners["clinical"].execute("insert into clinical.assessment_metrics values('A','1','M')")
        owners["clinical"].execute("insert into clinical.metric_ids values(%s,'A','1','M')", (metric,))
        send("clinical", metric)
        owners["registry"].execute("insert into registry.catastrophes values(%s)", (cat,))
        if name == "general":
            send("registry", cat)
        else:
            with rejects(sinks["registry"].db, "No catastrophe port"):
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
        svc = {n: open_db(names[n], n + "_service") for n in (*LIFECYCLE, "policy_admin")}
        registered, treaty, offer = journey(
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
        if evm:
            from chain import anchor
            from services.proofs import Subject

            digest = one(svc["mutual"], "select mutual.digest(%s)", offer.mandate)
            anchor(svc["notary"], Subject("mutual", offer.mandate, 1), bytes.fromhex(digest))
        rows = money_cases(
            connect, name, db, open_db(name, "claims_payment_verifier"), refs, registered
        )
        assert accept(owners["finance"], rows) == accept(owners["finance"], rows[::-1])
        settle(svc, db, owners["finance"], rows, treaty, offer)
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
        assert one(db, "select count(*) from product.rule_release_events") == 2
        print("  financial receipt and verified withdrawal OK")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--evm", action="store_true", help="also anchor the joint mandate on a local EVM")
    args = cli.parse_args()
    check_ownership()
    with cluster() as connect:
        with connect("postgres", "bootstrap") as admin:
            for role in (
                ["catalog_release_verifier", "alice", "bob"]
                + [n + "_service" for n in (*LIFECYCLE, "policy_admin")]
                + ["claims_" + n + "_feed" for n in FEEDS]
                + [n + "_owner" for n in PARTNERS]
            ):
                admin.execute("create role " + role + " login")
        with connect("postgres", "bootstrap") as admin:
            admin.execute("create database combined owner builder")
        with connect("combined") as db:
            db.execute(compose(("general", *PARTNERS)))
            print("Full same-owner composition OK")
        run(connect, "general", False, args.evm)
        run(connect, "life", True, args.evm)


if __name__ == "__main__":
    main()
