"""Boot every allowed capability selection on PostgreSQL 18, no remote DB."""

from itertools import combinations
from uuid import uuid4

from postgres18 import cluster, one, rejects
from deployment import CAPABILITIES, build, compose


def main():
    probes = {
        "medical": "medical.assessment_metrics",
        "loss": "property.catastrophes",
        "benefit_checks": "claim.benefit_checks",
        "reserves": "claim.reserve_movements",
        "payment_options": "payment.fx_confirmations",
    }
    assert set(probes) == set(CAPABILITIES)
    for invalid in [("general",), ("life",), ("reference-general",), ("claims", "claims")]:
        try:
            compose(invalid)
        except ValueError:
            continue
        raise AssertionError(invalid)
    count = 0
    with cluster() as connect, connect("postgres", "bootstrap") as admin:
        for n in ("clinical", "registry", "catalog"):
            admin.execute(f"create role claims_{n}_feed login")
        for size in range(len(probes) + 1):
            for selected in combinations(CAPABILITIES, size):
                count += 1
                name = f"profile_{count}"
                admin.execute(f"create database {name} owner builder")
                with connect(name) as db:
                    db.execute(build("claims", selected))
                    assert set(one(db, "select claim.capabilities_v1()")) == set(selected)
                    # A disabled capability must expose the same typed, empty port.
                    signature = db.execute("""
                        select table_name,ordinal_position,column_name,udt_name
                        from information_schema.columns where table_schema='opt_api'
                        order by table_name,ordinal_position""").fetchall()
                    if not selected:
                        base_signature = signature
                    assert signature == base_signature, selected
                    for key, table in probes.items():
                        assert (one(db, "select to_regclass(%s)", table) is not None) == (
                            key in selected
                        )
                    assert not one(
                        db,
                        "select exists(select from pg_namespace where nspname in ('mutual','notary','rules','catalog'))",
                    )
                    print(
                        count,
                        selected,
                        one(db, "select count(*) from pg_tables where tableowner=current_user"),
                    )
                for key, src, message in [
                    ("medical", "clinical", "No medical port"),
                    ("loss", "registry", "No catastrophe port"),
                ]:
                    if key not in selected:
                        with connect(name, "claims_" + src + "_feed") as feed, rejects(feed, message):
                            feed.execute("select claim.receive_v1(%s,%s,1,'{}')", (src, uuid4()))
                if size < len(probes):
                    missing = sorted(set(probes) - set(selected))[0]
                    obj = uuid4()
                    from psycopg.types.json import Jsonb

                    payload = Jsonb(
                        {
                            "event_id": str(uuid4()),
                            "event": "PUBLISH",
                            "rule": str(obj),
                            "package": {
                                "catalog.calculation_rule_versions": [
                                    {"required_capabilities": [missing]}
                                ]
                            },
                        }
                    )
                    with connect(name, "claims_release_verifier") as verifier:
                        verifier.execute("select claim.approve84('RELEASE',%s,%s)", (obj, payload))
                    with (
                        connect(name, "claims_catalog_feed") as feed,
                        rejects(feed, "Rule requires unavailable"),
                    ):
                        feed.execute("select claim.receive_v1('catalog',%s,1,%s)", (obj, payload))
    assert count == 2 ** len(probes)
    print("PG18 capability matrix and disabled dependency rejections OK", count)


if __name__ == "__main__":
    main()
