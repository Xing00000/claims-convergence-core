"""Build fresh PG18 databases. Compose domains without changing their contracts."""

import argparse
import re
from pathlib import Path
from ports_pg18 import ports
from history_pg18 import history

ROOT = Path(__file__).resolve().parent
CORE = "insurance_claims_v0_1_9.md"
CAPABILITIES = ("benefit_checks", "medical", "loss", "reserves", "payment_options")
LIFECYCLE = (
    "applications",
    "underwriting",
    "billing",
    "endorsements",
    "reinsurance",
    "membership",
)
ADAPTERS = ("mutual", "notary")
PARTNERS = (
    LIFECYCLE
    + ADAPTERS
    + (
        "catalog",
        "directory",
        "policy_admin",
        "documents",
        "clinical",
        "registry",
        "finance",
    )
)
MOVED = ("unit_names", "organization_unit_relations", "party_roles", "party_preferences")


def blocks(name, lang="sql"):
    return re.findall(r"```" + lang + r"\n(.*?)\n```", (ROOT / name).read_text(), re.S)


def sql(name):
    folder = "adapters" if name in ADAPTERS else "domains"
    return (ROOT / folder / (name + ".sql")).read_text()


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


def claims(core):
    # Omit definitions, their local guards and indexes before emitting any DDL.
    core = core.replace(directory_guard(core), "")
    moved = ["party." + t for t in MOVED]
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
    code = "\n".join([contracts, events, gate, sql("deductible_options"), verifier, models])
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
    if name in ("applications", "underwriting", "policy_admin"):
        code = sql("deductible_contract").replace("@owner", name) + code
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
    if name == "policy_admin":
        code += ports(name) + sql("sections")
    if name == "membership":
        code += """do $acl$ begin
          if to_regrole('membership_service') is not null then
           revoke insert on membership.roll,membership.allocations,membership.votes from membership_service;
          end if;
        end; $acl$;"""
    if name in LIFECYCLE + ADAPTERS:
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


def select_claims(ddl, enabled):
    """Remove optional storage and its guards. Keep typed opt_api contracts."""
    off = set(CAPABILITIES) - set(enabled) - {"benefit_checks"}
    if "payment_options" in off:
        off.remove("payment_options")
        off.add("finance")
    blocks = re.compile(r"^-- @module (\w+)\ncreate table (\w+)\.(\w+) \(\n([\s\S]*?)^\);\n", re.M)
    available = {m[1] for m in blocks.finditer(ddl)}
    if off - available:
        raise ValueError("未知或本版沒有的模組")
    gone = {m[3]: m[4] for m in blocks.finditer(ddl) if m[1] in off}
    for block in blocks.finditer(ddl):
        if block[3] == "encounter_objects" and "loss" in off:
            gone[block[3]] = block[4]
    sql = blocks.sub(lambda m: "" if m[3] in gone else m[0], ddl)
    if "loss" in off:
        sql = re.sub(r"(?m)^-- (?:6p|9p|10p|19p) .*\n", "", sql)
        sql = re.sub(r"(?ms)^-- BEGIN LOSS18.*?^-- END LOSS18\n", "", sql)
    if "reserves" in off:
        sql = re.sub(r"(?ms)^-- BEGIN RES21.*?^-- END RES21\n", "", sql)
        sql = re.sub(r"(?m)^-- 13b .*\n", "", sql)
    if "medical" in off:
        sql = re.sub(r"(?ms)^-- BEGIN MED22.*?^-- END MED22\n", "", sql)
    if off & {"medical", "loss"}:
        sql = re.sub(r"(?ms)^-- BEGIN OBJECT15.*?^-- END OBJECT15\n", "", sql)

    def adapter(m):
        if m[1] not in gone:
            return m[0]
        fields = re.findall(
            r"^ +(\w+) +(uuid|text|integer|bigint|boolean|timestamptz|date|time|numeric(?:\(\d+, *\d+\))?)(?= |,|\n|$)",
            gone[m[1]],
            re.M,
        )
        if not fields:
            raise ValueError(m[1])
        return (
            "create view opt_api."
            + m[1]
            + " with (security_invoker=true) as select "
            + ", ".join("null::" + ty + " as " + col for col, ty in fields)
            + " where false;"
        )

    sql = re.sub(r"^create view opt_api\.(\w+) .*?;$", adapter, sql, flags=re.M)
    sql = re.sub(
        r"^create (?:unique index|index|constraint trigger|trigger) [^;]*? on (\w+)\b[^;]*;\n",
        lambda m: "" if m[1] in gone else m[0],
        sql,
        flags=re.M,
    )
    sql = re.sub(r"^ \('(\w+)','O',[^\n]*\n", lambda m: "" if m[1] in gone else m[0], sql, flags=re.M)
    sql = sql.replace(",\n ) as manifest", "\n ) as manifest")
    if set(gone).intersection(re.findall(r"\breferences (\w+)", sql)):
        raise ValueError("仍有外鍵引用停用表")
    guards = []
    if "finance" in off:
        guards.extend(
            [
                "alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');",
                "alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');",
                "alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');",
            ]
        )
    if "benefit_checks" not in enabled:
        guards.append("alter table product.benefit_criteria add check (check_scope='NONE');")
    return sql.removesuffix("commit;") + "\n" + "\n".join(guards)


def build(profile, capabilities=None):
    if profile == "finance":
        return (
            blocks(CORE)[-2].strip().removesuffix("commit;")
            + "\n"
            + ports("finance")
            + sql("ledger")
            + sql("redress")
            + history("finance")
            + "\ncommit;"
        )
    replay = blocks("claims_rule_engine_review.md")
    models = blocks("claims_rule_definitions.md")[0]
    core = blocks(CORE)[-1].strip()
    if profile in PARTNERS:
        body = partner(profile, core, replay[-1], models)
        return (
            "begin;\n"
            + body
            + "\n"
            + (ports(profile) if profile != "policy_admin" else "")
            + history(profile)
            + "\ncommit;"
        )
    if profile != "claims":
        raise ValueError("unknown domain: " + profile)
    enabled = sorted(set(CAPABILITIES if capabilities is None else capabilities))
    if set(enabled) - set(CAPABILITIES):
        raise ValueError("unknown capability")
    if not core.startswith("begin;") or not core.endswith("commit;") or len(replay) != 2:
        raise ValueError("unexpected DDL layout")
    options = ",".join("'" + n + "'" for n in enabled)
    return "\n".join(
        [
            select_claims(claims(core), enabled),
            sql("benefit_checks") if "benefit_checks" in enabled else "",
            "set local search_path = public, pg_temp;",
            *replay,
            f"create function claim.capabilities_v1() returns text[] language sql immutable as $$ select array[{options}]::text[] $$;",
            ports("claim"),
            sql("deductible_options"),
            sql("receive"),
            sql("deductible_claims"),
            sql("reassessment"),
            sql("release"),
            history("claim"),
            (ROOT / "acceptance/verifier_grants.sql").read_text(),
            "commit;",
        ]
    )


def compose(profiles, capabilities=None):
    if not profiles or len(set(profiles)) != len(profiles):
        raise ValueError("choose distinct domains")
    if capabilities is not None and "claims" not in profiles:
        raise ValueError("claims capabilities need the claims domain")
    return "\n".join(build(p, capabilities if p == "claims" else None) for p in profiles)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("profiles", nargs="+", choices=("claims", *PARTNERS))
    cli.add_argument(
        "--capabilities",
        nargs="*",
        choices=CAPABILITIES,
        help="select claims capabilities, omit for all, pass no values for base only",
    )
    args = cli.parse_args()
    print(compose(args.profiles, args.capabilities))
