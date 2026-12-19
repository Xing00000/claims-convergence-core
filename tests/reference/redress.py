"""Cash corrections remain under finance control, including when bundled."""

from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Protocol
from uuid import UUID


@dataclass(frozen=True)
class Recovery:
    order: UUID
    unit: UUID
    decision: UUID
    payment: UUID
    currency: str
    amount: Decimal


@dataclass(frozen=True)
class Receipt:
    order: UUID
    bank_ref: str
    received_on: date
    currency: str
    amount: Decimal


class RecoveryAuthority(Protocol):
    def authorize(self, order: Recovery) -> UUID: ...


class Bank(Protocol):
    def receive(self, receipt: Receipt) -> UUID: ...
