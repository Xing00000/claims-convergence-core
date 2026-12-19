"""Each port needs its own authenticated connection to finance."""

from dataclasses import astuple

from reference.redress import Receipt, Recovery


class Reviewer:
    def __init__(self, db):
        self.db = db

    def authorize(self, order: Recovery):
        with self.db.transaction():
            return self.db.execute(
                "select finance.authorize_recovery(%s,%s,%s,%s,%s,%s)", astuple(order)
            ).fetchone()[0]


class BankFeed:
    def __init__(self, db):
        self.db = db

    def receive(self, receipt: Receipt):
        with self.db.transaction():
            return self.db.execute(
                "select finance.receive_recovery(%s,%s,%s,%s,%s)", astuple(receipt)
            ).fetchone()[0]
