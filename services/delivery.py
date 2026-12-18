"""Synchronous delivery use case. A worker can replay the same version after a timeout."""

from dataclasses import dataclass
from typing import Protocol
from uuid import UUID


@dataclass(frozen=True)
class Key:
    source: str
    object_id: UUID
    revision: int = 1


@dataclass(frozen=True)
class Delivery:
    key: Key
    payload: str  # UTF-8 JSON, decimal amounts never pass through a binary float


class Source(Protocol):
    def read(self, key: Key) -> Delivery: ...


class Receiver(Protocol):
    def receive(self, delivery: Delivery) -> UUID: ...


def transfer(source: Source, target: Receiver, key: Key) -> UUID:
    event = source.read(key)
    if event.key != key:
        raise ValueError("unexpected source or object version")
    return target.receive(event)
