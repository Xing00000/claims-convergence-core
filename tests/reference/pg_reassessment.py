"""Read only the local claims graph, including prior awards and shared limits."""

from reference.reassessment import Candidate


class ClaimsImpact:
    def __init__(self, db):
        self.db = db

    def scope(self, roots):
        return [
            Candidate(*row)
            for row in self.db.execute(
                "select * from adjudication.review_scope(%s::uuid[])", (list(roots),)
            )
        ]

    def event_units(self, kind, event):
        return {
            row[0]
            for row in self.db.execute(
                "select review_unit_id from claim.v_impacted_units23 where kind=%s and event_id=%s",
                (kind, event),
            )
        }
