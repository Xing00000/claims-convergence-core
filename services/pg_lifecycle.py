"""Local PostgreSQL adapters. Each repository uses just its own service login."""

from dataclasses import astuple, fields
from decimal import Decimal
from hashlib import sha256
import json

from psycopg import sql

from services.lifecycle import (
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
        arity = 2 if schema_type in (Version, Cession, Recoverable, Remittance, Basis) else 1
        q = sql.SQL("insert into {} values ({}) on conflict do nothing").format(
            table, sql.SQL(",").join(sql.Placeholder() for _ in values)
        )
        with self.db.transaction():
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
                values(%s,%s,'NON_GROUP','1','BASE',%s) on conflict do nothing""",
                (state.coverage_id, state.policy_id, product_ref),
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


class Federated:
    """Optional wrapper of the same offering port. No change to quote or issue."""

    def __init__(self, offer, db, mandate):
        self.offer, self.db, self.mandate = offer, db, mandate

    def current(self):
        p = self.offer.current()
        row = self.db.execute(
            """select product_ref,rule_id,terms_hash from mutual.authorized
                                 where mandate_id=%s""",
            (self.mandate,),
        ).fetchone()
        require(row == astuple(p), "missing joint authority")
        return p

    def map_policy(self, state, aliases):
        # Only attach to a product version covered by the signed mandate.
        with self.db.transaction():
            p = self.offer.current()
            require(
                state.revision == 1 and (state.rule_id, state.terms_hash) == (p.rule_id, p.terms_hash),
                "wrong policy version",
            )
            self.current()
            roster = self.db.execute(
                "select issuer_id from mutual.members where mandate_id=%s", (self.mandate,)
            ).fetchall()
            require(set(aliases) == {r[0] for r in roster}, "incomplete issuer mapping")
            self.db.execute(
                "insert into mutual.contracts values(%s,%s,%s) on conflict do nothing",
                (state.policy_id, state.coverage_id, self.mandate),
            )
            for issuer, number in aliases.items():
                self.db.execute(
                    "insert into mutual.policy_aliases values(%s,%s,%s,%s,%s) on conflict do nothing",
                    (self.mandate, issuer, number, state.policy_id, state.coverage_id),
                )
            rows = self.db.execute(
                """select issuer_id,external_no from mutual.policy_aliases
                where policy_id=%s and coverage_id=%s and mandate_id=%s""",
                (state.policy_id, state.coverage_id, self.mandate),
            ).fetchall()
            require(dict(rows) == aliases, "conflicting issuer mapping")

    def basis(self, paid, cedent_id):
        # Use historical authority even after product withdrawal.
        row = self.db.execute(
            """select share_ppm,digest from mutual.contracts
              join mutual.members using(mandate_id) join mutual.authorized using(mandate_id)
              where policy_id=%s and issuer_id=%s and mandate_id=%s""",
            (paid.policy_id, cedent_id, self.mandate),
        ).fetchone()
        require(row is not None, "unknown cedent")
        return Basis(paid.request_id, cedent_id, paid.policy_id, paid.amount, paid.currency, *row)


def paid_basis(claims, finance, request_id):
    """A receipt must belong to a single contract and agree with its request."""
    rows = claims.execute(
        """select policy_id,currency_code,requested_amount
        from payment.request_contracts where request_id=%s""",
        (request_id,),
    ).fetchall()
    require(len(rows) == 1, "ambiguous request")
    policy_id, currency, amount = rows[0]
    receipt = finance.execute(
        """select currency_code,paid_amount
        from finance.disbursements join finance.payables using(request_id)
        join finance.payable_events using(request_id)
        where request_id=%s and state_code='PAID' and event_ref=payment_ref""",
        (request_id,),
    ).fetchone()
    require(receipt == (currency, amount), "unconfirmed payment")
    return Paid(request_id, policy_id, amount, currency)
