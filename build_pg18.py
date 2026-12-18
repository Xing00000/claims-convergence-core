"""Build fresh PG18 databases. Compose domains without changing their contracts."""

import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CORES = ["insurance_claims_v0_1_9.md", "life_claims_simple_v0_1_9.md"]
LIFECYCLE = (
    "applications",
    "underwriting",
    "billing",
    "endorsements",
    "reinsurance",
    "mutual",
    "notary",
)
PARTNERS = LIFECYCLE + (
    "catalog",
    "directory",
    "policy_admin",
    "documents",
    "clinical",
    "registry",
    "finance",
)
MOVED = ("unit_names", "organization_unit_relations", "party_roles", "party_preferences")


def blocks(name, lang="sql"):
    return re.findall(r"```" + lang + r"\n(.*?)\n```", (ROOT / name).read_text(), re.S)


def sql(name):
    return (ROOT / "domains" / (name + ".sql")).read_text()


def section(source, start, end):
    if source.count(start) != 1:
        raise ValueError("expected exactly one " + start)
    i = source.index(start)
    return source[i : source.index(end, i) + len(end)]


def tables(source, names, target):
    return "\n".join(
        section(source, "create table " + name + " (", "\n);").replace(
            "create table " + name, "create table " + target + "." + name.split(".")[1]
        )
        for name in names
    )


def directory_guard(core):
    return section(
        core,
        "create function validate_unit_parent()",
        "for each row execute function validate_unit_parent();",
    )


def claims(core, index):
    # Omit definitions, their local guards and indexes before emitting any DDL.
    core = core.replace(directory_guard(core), "")
    moved = ["party." + t for t in MOVED]
    if index == 0:
        moved.append("property.catastrophe_codes")
    for name in moved:
        core = core.replace(section(core, "create table " + name + " (", "\n);"), "")
        table = name.split(".")[1]
        core = re.sub(
            r"(?m)^(?:create (?:index|trigger) .* on "
            + table
            + r" .*;| \('"
            + table
            + r"',.*\),|-- .*· "
            + table
            + r"\s+[^\n]*)$",
            "",
            core,
        )
        if re.search(r"\b" + table + r"\b", core):
            raise ValueError("unresolved ownership dependency " + name)
    return core


def catalog(core, replay, models):
    # Share the exact CORE-2 graph checks, package freeze and verifier mechanics
    # with the reference design, bound only to the publisher's local tables.
    names = (
        "benefit_types clauses clause_versions clause_benefits benefit_plans "
        "benefit_plan_versions plan_benefit_terms limit_programs calculation_rule_versions "
        "benefit_rules rule_modifiers benefit_criteria criterion_outcomes "
        "benefit_coordination_rules required_reviews pc_rule_requirements "
        "rule_fact_inputs award_requirements"
    ).split()
    contracts = tables(core, ["product." + n for n in names] + ["liability.mortgage_rules"], "catalog")
    events = tables(replay, ["product.rule_release_events", "product.rule_benefit_inputs"], "catalog")
    gate = section(replay, "create function product.freeze_package85()", "$package$;")
    verifier = "\n".join(
        [
            section(core, "create function claim.deny_truncate80()", "\n$$;"),
            section(
                core,
                "create table claim.approvals84 (",
                "revoke all on function claim.approve84(text,uuid,jsonb) from public;",
            ),
            section(core, "create function claim.require_approval84(", "\n$$;"),
        ]
    )
    verifier = verifier.replace("in ('RELEASE','RUN','SPLIT','RESERVE','PAYMENT')", "= 'RELEASE'")
    code = "\n".join([contracts, events, gate, verifier, models])
    for schema in ("product", "liability", "evidence", "claim"):
        code = code.replace(schema + ".", "catalog.")
    return (
        "create table catalog.evidence_records (evidence_id uuid primary key);\n"
        + code.replace("'claims_'||lower", "'catalog_'||lower")
        + "\n"
        + sql("publish")
    )


def partner(name, core, replay, models):
    if name == "catalog":
        code = catalog(core, replay, models)
    elif name == "directory":
        code = (
            "create table directory.evidence_records (evidence_id uuid primary key);\n"
            + tables(
                core,
                ["party." + n for n in ("parties", "organizations", "organization_units", *MOVED)],
                name,
            )
            + "\n"
            + directory_guard(core)
            + "\n"
            + sql(name)
        )
    elif name == "policy_admin":
        code = tables(core, ["policy.policies", "policy.policy_coverages"], name) + "\n" + sql(name)
    elif name == "registry":
        code = (
            tables(core, ["property.catastrophes", "property.catastrophe_codes"], name)
            + "\n"
            + sql(name)
        )
    elif name == "clinical":
        code = tables(core, ["medical.assessment_metrics"], name) + "\n" + sql(name)
    else:
        code = sql(name)
    if name != "catalog":
        code += f"""
create function {name}.immutable() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 raise exception 'Immutable {name} fact';
end;
$$;
do $protect$
declare t regclass;
begin
 for t in select oid::regclass from pg_class where relnamespace='{name}'::regnamespace and relkind='r'
 loop
  execute format('create trigger immutable before update or delete or truncate on %s
                  for each statement execute function {name}.immutable()',t);
 end loop;
 if to_regrole('{name}_service') is not null then
  grant usage on schema {name} to {name}_service;
  grant insert,select on all tables in schema {name} to {name}_service;
 end if;
end;
$protect$;"""
    if name in LIFECYCLE:
        return f"create schema {name};\nset local search_path={name},pg_temp;\n" + code
    code += f"""
do $access$
begin
 if to_regrole('claims_{name}_feed') is not null then
   grant usage on schema {name} to claims_{name}_feed;
   grant select on {name}.outgoing to claims_{name}_feed;
 end if;
end;
$access$;"""
    return f"create schema {name};\nset local search_path={name},pg_temp;\n" + code


def build(profile):
    if profile == "finance":
        return blocks(CORES[0])[-2]
    replay = blocks("claims_rule_engine_review.md")
    models = blocks("claims_rule_definitions.md")[0]
    if profile in PARTNERS:
        body = partner(profile, blocks(CORES[0])[-1], replay[-1], models)
        return "begin;\n" + body + "\ncommit;"
    reference = profile.startswith("reference-")
    index = ["general", "life"].index(profile.removeprefix("reference-"))
    core = blocks(CORES[index])[-1].strip()
    if not core.startswith("begin;") or not core.endswith("commit;") or len(replay) != 3:
        raise ValueError("unexpected DDL layout")
    if not reference:
        core = claims(core, index)
    return "\n".join(
        [
            core.removesuffix("commit;"),
            "set local search_path = public, pg_temp;",
            replay[index],
            replay[-1],
            models if reference else sql("receive") + "\n" + sql("release"),
            (ROOT / "acceptance/verifier_grants.sql").read_text(),
            "commit;",
        ]
    )


def compose(profiles):
    if (
        len(set(profiles)) != len(profiles)
        or sum(p not in PARTNERS for p in profiles) > 1
        or (len(profiles) > 1 and any(p.startswith("reference-") for p in profiles))
    ):
        raise ValueError("choose distinct domains with at most one claims core")
    return "\n".join(build(p) for p in profiles)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument(
        "profiles",
        nargs="+",
        choices=("general", "life", "reference-general", "reference-life", *PARTNERS),
    )
    print(compose(cli.parse_args().profiles))
