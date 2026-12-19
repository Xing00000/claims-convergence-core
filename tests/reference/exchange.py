"""At-least-once handoff between authenticated endpoints. No shared transaction."""

from dataclasses import dataclass
from typing import Protocol
from uuid import UUID


@dataclass(frozen=True)
class EventKey:
    origin: str
    topic: str
    object_id: UUID
    revision: int = 1


@dataclass(frozen=True)
class Event:
    key: EventKey
    event_id: UUID
    body: str


class Reader(Protocol):
    def load(self, key: EventKey) -> Event: ...


class Inbox(Protocol):
    def accept(self, event: Event) -> UUID: ...


def forward(source: Reader, destination: Inbox, key: EventKey) -> UUID:
    event = source.load(key)
    if event.key != key:
        raise ValueError("wrong event")
    result = destination.accept(event)
    if result != event.event_id:
        raise ValueError("wrong acknowledgement")
    return result
