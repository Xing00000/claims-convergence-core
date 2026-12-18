"""Resolve effective cover by subject across a policy's sections without a database."""

from dataclasses import dataclass
from datetime import date
from typing import Protocol
from uuid import UUID

from services.lifecycle import require


@dataclass(frozen=True)
class Condition:
    clause_version: UUID
    fact: str
    expected: bool


@dataclass(frozen=True)
class Participation:
    coverage_id: UUID
    subject_id: UUID
    member_id: UUID | None
    parent_id: UUID | None
    starts: date
    ends: date
    pool_id: UUID
    maximum_minor: int
    minor_digits: int
    conditions: tuple[Condition, ...]


@dataclass(frozen=True)
class Term:
    policy_id: UUID
    revision: int
    effective_on: date
    valid_until: date
    status: str
    schedule: tuple[Participation, ...]


class PolicyHistory(Protocol):
    def terms(self, policy: UUID) -> list[Term]: ...


@dataclass(frozen=True)
class Eligibility:
    revision: int
    participation: Participation
    applied: tuple[UUID, ...]


def assess(
    history: PolicyHistory,
    policy: UUID,
    coverage: UUID,
    subject: UUID,
    day: date,
    facts: dict[str, bool],
) -> Eligibility:
    """All active conditions on the exact binding and its base must agree."""
    terms = history.terms(policy)
    require(
        all(t.policy_id == policy and t.revision == n + 1 for n, t in enumerate(terms)),
        "incomplete history",
    )
    require(
        all(a.effective_on <= b.effective_on for a, b in zip(terms, terms[1:], strict=False)),
        "out-of-order history",
    )
    known = [t for t in terms if t.effective_on <= day]
    require(known and known[-1].status == "ACTIVE" and day < known[-1].valid_until, "inactive policy")
    term = known[-1]

    def select(section):
        found = [
            line
            for line in term.schedule
            if (line.subject_id, line.coverage_id) == (subject, section)
            and line.starts <= day < line.ends
        ]
        require(len(found) == 1, "uncovered or ambiguous subject")
        return found[0]

    selected = select(coverage)
    conditions = selected.conditions
    if selected.parent_id:
        parent = select(selected.parent_id)
        require(parent.parent_id is None and parent.member_id == selected.member_id, "invalid base")
        conditions = parent.conditions + conditions
    for c in conditions:
        require(facts.get(c.fact) is c.expected, "missing or failed condition")
    return Eligibility(term.revision, selected, tuple(c.clause_version for c in conditions))
