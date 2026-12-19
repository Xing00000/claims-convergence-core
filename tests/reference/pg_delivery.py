"""One connection per adapter, including when two services share a database."""

from psycopg import sql

from reference.delivery import Delivery, Key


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

    def register(self, case, version, loss_on, subject, facts):
        from psycopg.types.json import Jsonb

        return self.db.execute(
            "select claim.register_v1(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)",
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
                subject,
                Jsonb(facts),
            ),
        ).fetchone()[0]


class Channel:
    """The read and write sides are separate logins on their respective databases."""

    def __init__(self, db, domain, destination=None):
        self.db = db
        self.domain = domain
        self.destination = destination

    def load(self, key):
        from reference.exchange import Event

        if key.origin != self.domain:
            raise ValueError("wrong publisher")
        q = sql.SQL(
            "select event_id,body::text from {} where topic=%s and object_id=%s and revision=%s"
        )
        row = self.db.execute(
            q.format(sql.Identifier(self.domain, "to_" + self.destination)),
            (key.topic, key.object_id, key.revision),
        ).fetchone()
        if not row:
            raise LookupError(key)
        return Event(key, *row)

    def accept(self, event):
        k = event.key
        q = sql.SQL("select {}.deliver(%s,%s,%s,%s,%s,%s::jsonb)").format(sql.Identifier(self.domain))
        with self.db.transaction():
            return self.db.execute(
                q, (k.origin, k.topic, k.object_id, k.revision, event.event_id, event.body)
            ).fetchone()[0]


class TermHistory:
    """Read exactly the terms the claims receiver has acknowledged."""

    def __init__(self, db, known_at=None):
        self.db = db
        self.known_at = known_at

    def terms(self, policy):
        from datetime import date
        from uuid import UUID

        from reference.coverage import Condition, Participation, Term

        def parse(b):
            return Participation(
                UUID(b["coverage_id"]),
                UUID(b["subject_id"]),
                UUID(b["member_id"]) if b["member_id"] else None,
                UUID(b["parent_id"]) if b["parent_id"] else None,
                date.fromisoformat(b["starts"]),
                date.fromisoformat(b["ends"]),
                UUID(b["pool_id"]),
                b["maximum_minor"],
                b["minor_digits"],
                tuple(Condition(UUID(c["clause"]), c["fact"], c["expected"]) for c in b["conditions"]),
            )

        rows = self.db.execute(
            """select revision,body from claim.inbox_v1
                   where origin='policy_admin' and topic='term' and object_id=%s
                   and received_at<=coalesce(%s::timestamptz,clock_timestamp()) order by revision""",
            (policy, self.known_at),
        )
        return [
            Term(
                policy,
                n,
                date.fromisoformat(b["effective_on"]),
                date.fromisoformat(b["valid_until"]),
                b["status"],
                tuple(map(parse, b["schedule"])),
            )
            for n, b in rows
        ]


class EventHistory:
    """Use the owner's local history reader, never a transport login."""

    def __init__(self, db, owner):
        self.db = db
        self.owner = owner

    def as_of(self, origin, topic, key, at):
        import json
        from decimal import Decimal

        from reference.history import Snapshot

        query = sql.SQL("""select revision,valid_from,valid_until,known_at,body::text
            from {}.as_of(%s,%s,%s,%s,%s)""").format(sql.Identifier(self.owner))
        row = self.db.execute(query, (origin, topic, key, at.valid_on, at.known_by)).fetchone()
        if row:
            return Snapshot(*row[:4], json.loads(row[4], parse_float=Decimal))
