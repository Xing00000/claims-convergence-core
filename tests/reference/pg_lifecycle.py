"""Local PostgreSQL adapters. Each repository uses just its own service login."""

from dataclasses import astuple, fields
from decimal import Decimal
from hashlib import sha256
import json

from psycopg import sql

from reference.deductibles import Acceptance, Choice
from reference.lifecycle import (
    Quote,
    Proposal,
    Decision,
    Product,
    Invoice,
    Collection,
    Version,
    Change,
    Cession,
    Paid,
    Recoverable,
    Remittance,
    Renewal,
    Basis,
    require,
)

TABLES = {
    Choice: ("applications", "deductible_choices"),
    Acceptance: ("underwriting", "deductible_acceptances"),
    Quote: ("applications", "quotes"),
    Proposal: ("applications", "proposals"),
    Decision: ("underwriting", "decisions"),
    Invoice: ("billing", "invoices"),
    Collection: ("billing", "collections"),
    Change: ("endorsements", "changes"),
    Version: ("policy_admin", "versions"),
    Cession: ("reinsurance", "cessions"),
    Recoverable: ("reinsurance", "recoverables"),
    Basis: ("reinsurance", "bases"),
    Remittance: ("reinsurance", "receipts"),
    Renewal: ("policy_admin", "renewals"),
}


class Local:
    """An existing key must match every column. Retry 40001 at the command boundary."""

    def __init__(self, db):
        self.db = db

    def get(self, schema_type, *key):
        table = sql.Identifier(*TABLES[schema_type])
        clauses = [
            sql.SQL("{}=%s").format(sql.Identifier(f.name)) for f in fields(schema_type)[: len(key)]
        ]
        q = sql.SQL("select * from {} where {}").format(table, sql.SQL(" and ").join(clauses))
        rows = self.db.execute(q, key).fetchall()
        if len(rows) != 1:
            raise LookupError(key)
        return schema_type(*rows[0])

    def save(self, fact):
        schema_type = type(fact)
        values = astuple(fact)
        table = sql.Identifier(*TABLES[schema_type])
        arity = (
            2
            if schema_type in (Choice, Acceptance, Version, Cession, Recoverable, Remittance, Basis)
            else 1
        )
        q = sql.SQL("insert into {} values ({}) on conflict do nothing").format(
            table, sql.SQL(",").join(sql.Placeholder() for _ in values)
        )
        with self.db.transaction():
            try:
                existing = self.get(schema_type, *values[:arity])
            except LookupError:
                pass
            else:
                require(existing == fact, "conflicting immutable fact")
                return existing
            self.db.execute(q, values)
            stored = self.get(schema_type, *values[:arity])
            require(fact == stored, "conflicting immutable fact")
            return stored


class PolicyBook(Local):
    def history(self, policy_id):
        return [
            Version(*r)
            for r in self.db.execute(
                "select * from policy_admin.versions where policy_id=%s order by revision", (policy_id,)
            )
        ]

    def issue(self, state, policy_no, product_ref):
        with self.db.transaction():
            self.db.execute(
                """insert into policy_admin.policies(policy_id,policy_no) values(%s,%s)
                on conflict do nothing""",
                (state.policy_id, policy_no),
            )
            self.db.execute(
                """insert into policy_admin.policy_coverages
                select coverage_id,%s,scope,code,kind,product_ref from policy_admin.proposed_sections
                where application_id=%s on conflict do nothing""",
                (state.policy_id, state.application_id),
            )
            actual = self.db.execute(
                """select policy_id,policy_no,product_ref from policy_admin.policies
                join policy_admin.policy_coverages using(policy_id) where coverage_id=%s""",
                (state.coverage_id,),
            ).fetchone()
            require(actual == (state.policy_id, policy_no, product_ref), "conflicting policy identity")
            self.save(state)

    def append(self, state):
        self.save(state)


class Released:
    def __init__(self, db, rule_id):
        self.db, self.rule_id = db, rule_id

    def current(self):
        rows = self.db.execute(
            """select revision,payload::text from catalog.outgoing
                where object_id=%s order by revision""",
            (self.rule_id,),
        ).fetchall()
        require(len(rows) == 1 and rows[0][0] == 1, "unpublished or withdrawn product")
        pkg = json.loads(rows[0][1], parse_float=Decimal)["package"]
        return Product(
            pkg["catalog.benefit_rules"][0]["product_ref"],
            self.rule_id,
            sha256(rows[0][1].encode("utf-8")).hexdigest(),
        )


def paid_basis(reinsurance, request_id):
    """Match two authenticated receipts without reading either remote ledger."""
    rows = reinsurance.execute(
        """select origin,body::text from reinsurance.inbox_v1
       where object_id=%s and revision=1 and topic in ('request','paid')""",
        (request_id,),
    )
    receipts = {src: json.loads(p, parse_float=Decimal, parse_int=Decimal) for src, p in rows}
    a, b = receipts.get("claim"), receipts.get("finance")
    require(
        a and b and (a["amount"], a["currency"]) == (b["amount"], b["currency"]), "unconfirmed payment"
    )
    from uuid import UUID

    return Paid(request_id, UUID(a["policy"]), a["amount"], a["currency"])
