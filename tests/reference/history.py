"""Time-aware, owner-local read port."""

from dataclasses import dataclass
from datetime import date, datetime
from typing import Protocol
from uuid import UUID


@dataclass(frozen=True)
class Cutoff:
    valid_on: date
    known_by: datetime

    def __post_init__(self):
        if self.known_by.utcoffset() is None:
            raise ValueError("a knowledge cutoff requires a time zone")


@dataclass(frozen=True)
class Snapshot:
    revision: int
    valid_from: date
    valid_until: date | None
    known_at: datetime
    body: dict


class History(Protocol):
    def as_of(self, origin: str, topic: str, key: UUID, at: Cutoff) -> Snapshot | None: ...
