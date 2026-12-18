"""One connection per adapter, including when two services share a database."""

from psycopg import sql

from services.delivery import Delivery, Key


class Published:
    def __init__(self, db):
        self.db = db

    def read(self, key: Key) -> Delivery:
        q = sql.SQL("select payload::text from {}.outgoing where object_id=%s and revision=%s")
        row = self.db.execute(
            q.format(sql.Identifier(key.source)), (key.object_id, key.revision)
        ).fetchone()
        if not row:
            raise LookupError(key)
        return Delivery(key, row[0])


class Claims:
    def __init__(self, db):
        self.db = db

    def receive(self, delivery: Delivery):
        key = delivery.key
        with self.db.transaction():
            if self.db.execute("show transaction_isolation").fetchone()[0] != "serializable":
                raise ValueError("receiving transaction must be serializable")
            return self.db.execute(
                "select claim.receive_v1(%s,%s,%s,%s::jsonb)",
                (key.source, key.object_id, key.revision, delivery.payload),
            ).fetchone()[0]

    def register(self, case, version, loss_on):
        return self.db.execute(
            "select claim.register_v1(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)",
            (
                case,
                version.policy_id,
                version.coverage_id,
                version.currency,
                loss_on,
                version.revision,
                version.rule_id,
                version.terms_hash,
                version.effective_on,
                version.valid_until,
                version.status,
            ),
        ).fetchone()[0]
