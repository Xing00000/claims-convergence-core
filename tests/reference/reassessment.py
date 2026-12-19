"""Conservative candidate discovery independent of product and transport."""

from dataclasses import dataclass
from typing import Protocol
from uuid import UUID

from reference.lifecycle import require


@dataclass(frozen=True)
class Candidate:
    unit: UUID
    case: UUID
    head: UUID | None
    adopted: int | None
    required: int | None
    standing: str | None
    needs_adoption: bool
    contract_changed: bool


class Impact(Protocol):
    def scope(self, roots: set[UUID]) -> list[Candidate]: ...


def discover(source: Impact, roots: set[UUID]) -> dict[UUID, Candidate]:
    """Pass explicit units or the seeds of a fact correction to product handlers."""
    require(bool(roots), "missing review roots")
    rows = source.scope(roots)
    candidates = {item.unit: item for item in rows}
    require(
        len(rows) == len(candidates) and roots <= candidates.keys(), "missing or ambiguous review units"
    )
    return candidates
