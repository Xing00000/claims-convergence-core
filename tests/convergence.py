"""No database needed. Check late insertions and corrections against the final ordering."""

from dataclasses import replace
from itertools import permutations
from uuid import UUID

from reference.convergence import Exposure, Posted, replay
from reference.deductibles import Option, total


class Book:
    def __init__(self, option):
        self.units = {
            key: Exposure(key, "A", (str(n),), 1, option, None)
            for n, key in enumerate(UUID(int=i) for i in range(1, 6))
        }
        self.active = {}
        self.balance = {}

    def snapshot(self, units):
        return [self.units[k] for k in units], list(self.active.values())

    def apply(self, changes, denials=None):
        for item in replay(self, changes, denials=denials):
            unit = item.basis.unit
            old = self.active.get(unit)
            assert item.replaces == (old.decision if old else self.units[unit].head)
            self.balance[unit] = self.balance.get(unit, 0) + item.delta_minor
            self.units[unit] = replace(self.units[unit], head=unit)
            if item.denial:
                assert self.balance[unit] == 0 and item.context is None
                self.active.pop(unit, None)
                continue
            self.active[unit] = Posted(
                item.basis,
                item.gross,
                item.context.prior_minor,
                item.context.position_no,
                unit,
                item.result.payable,
            )
        prior = 0
        for pos, key in enumerate(sorted(self.active), 1):
            row = self.active[key]
            assert (row.position, row.prior) == (pos, prior)
            before = total(row.basis.option, prior)
            prior += row.gross
            after = total(row.basis.option, prior)
            assert self.balance[key] == row.payable == after.payable - before.payable


def main():
    trials = 0
    amounts = (1, 79, 120, 351, 453)
    for steps in permutations("DSL"):
        for method in ("FIXED", "MAX"):
            rate = (100000, "LOSS") if method == "MAX" else (None, None)
            option = Option(method, 50, *rate, share_ppm=734511, limit_minor=645, steps="".join(steps))
            target = Book(option)
            changes = dict(zip(target.units, amounts, strict=True))
            target.apply(changes)
            for order in permutations(changes):
                book = Book(option)
                for unit in order:
                    book.apply({unit: changes[unit]})
                assert book.balance == target.balance
                book.apply({order[0]: 515, order[-1]: 322})
                book.apply({order[-1]: changes[order[-1]], order[0]: changes[order[0]]})
                assert book.balance == target.balance
                for key in order[:2]:
                    book.apply({key: changes[key]}, {key: "REVOKED"})
                for key in reversed(order[:2]):
                    book.apply({key: changes[key]})
                assert book.balance == target.balance
                trials += 1
    print(
        f"Replay {trials} permutations of 5 units with paired reassessments, denials and reopenings, each prefix and per-unit balance OK"
    )


if __name__ == "__main__":
    main()
