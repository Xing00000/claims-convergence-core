"""Replay all affected accounts, preserving the independent approval boundary."""

from dataclasses import dataclass
from typing import Protocol
from uuid import UUID

from services.deductibles import Context, Option, Result, assess
from services.lifecycle import require


@dataclass(frozen=True)
class Exposure:
    unit: UUID
    account: str
    priority: tuple[str, ...]
    revision: int
    option: Option
    base: int | None


@dataclass(frozen=True)
class Posted:
    basis: Exposure
    gross: int
    prior: int
    position: int
    decision: UUID
    payable: int


@dataclass(frozen=True)
class Review:
    basis: Exposure
    gross: int
    context: Context
    result: Result
    replaces: UUID | None
    delta_minor: int


class Portfolio(Protocol):
    def snapshot(self, units: set[UUID]) -> tuple[list[Exposure], list[Posted]]: ...


def replay(book: Portfolio, changes: dict[UUID, int]) -> list[Review]:
    """Changes are full replacement losses, never incremental amounts."""
    require(bool(changes), "empty replay")
    proposals, current = book.snapshot(set(changes))
    old = {row.basis.unit: row for row in current}
    proposed = {row.unit: row for row in proposals}
    require(
        len(old) == len(current) and len(proposed) == len(proposals) and set(proposed) == set(changes),
        "missing, stale or ambiguous exposure",
    )
    members = [(row.basis, row.gross) for unit, row in old.items() if unit not in changes]
    members.extend((basis, changes[unit]) for unit, basis in proposed.items())
    positions = {}
    plan = []
    for basis, gross in sorted(members, key=lambda pair: (pair[0].account, pair[0].priority)):
        pos, prior = positions.get(basis.account, (1, 0))
        ctx = Context(basis.option, basis.base, prior, pos)
        result = assess(ctx, gross)
        previous = old.get(basis.unit)
        if basis.unit in changes or (previous.prior, previous.position) != (prior, pos):
            plan.append(
                Review(
                    basis,
                    gross,
                    ctx,
                    result,
                    previous.decision if previous else None,
                    result.payable - (previous.payable if previous else 0),
                )
            )
        positions[basis.account] = (pos + 1, prior + gross)
    return plan


@dataclass(frozen=True)
class Approved:
    reviewer: str
    run: UUID
    previous: UUID | None
    # Property items are expressed in minor units. Other modules may have no item.
    losses: tuple[tuple[UUID, int], ...] = ()


class Settlement(Protocol):
    def post(self, approvals: list[Approved]) -> dict[UUID, UUID]: ...
