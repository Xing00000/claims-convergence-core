"""Optional external mandate and issuer-number mapping."""

from dataclasses import astuple
from reference.lifecycle import Basis, require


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
