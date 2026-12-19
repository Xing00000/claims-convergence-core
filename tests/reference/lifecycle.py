"""Insurance decisions. Each command consumes immutable facts from authenticated
ports and returns a fact for exactly one owner to commit. No SQL or chain types.
The sample uses a single prepaid term, integer premium minor units and [start,end).
"""

from dataclasses import dataclass, replace
from datetime import date
from decimal import ROUND_HALF_UP, Decimal, localcontext
from typing import Protocol
from uuid import UUID


def require(condition, message):
    if not condition:
        raise ValueError(message)


@dataclass(frozen=True)
class Product:
    product_ref: str
    rule_id: UUID
    terms_hash: str


class Offering(Protocol):
    def current(self) -> Product: ...


@dataclass(frozen=True)
class Quote:
    application_id: UUID
    product_ref: str
    rule_id: UUID
    terms_hash: str
    premium: int
    currency: str
    valid_from: date
    valid_until: date
    expires: date


@dataclass(frozen=True)
class Proposal:
    application_id: UUID
    applicant_ref: UUID
    consent_ref: UUID
    applied_on: date


@dataclass(frozen=True)
class Decision:
    application_id: UUID
    accepted: bool
    evidence_id: UUID
    decided_on: date


@dataclass(frozen=True)
class Invoice:
    application_id: UUID
    premium: int
    currency: str


@dataclass(frozen=True)
class Collection:
    application_id: UUID
    payment_id: UUID
    amount: int
    currency: str
    paid_on: date


@dataclass(frozen=True)
class Version:
    policy_id: UUID
    revision: int
    coverage_id: UUID
    application_id: UUID
    rule_id: UUID
    currency: str
    effective_on: date
    valid_until: date
    status: str
    terms_hash: str
    command_id: UUID


@dataclass(frozen=True)
class Change:
    change_id: UUID
    policy_id: UUID
    base_revision: int
    operation: str
    effective_on: date
    terms_hash: str
    approval_ref: UUID


@dataclass(frozen=True)
class Cession:
    policy_id: UUID
    cedent_id: UUID
    treaty_id: UUID
    share_ppm: int


@dataclass(frozen=True)
class Paid:
    request_id: UUID
    policy_id: UUID
    amount: Decimal
    currency: str


@dataclass(frozen=True)
class Recoverable:
    request_id: UUID
    cedent_id: UUID
    policy_id: UUID
    amount: Decimal
    currency: str


class Contracts(Protocol):
    def history(self, policy_id: UUID) -> list[Version]: ...
    def issue(self, state: Version, policy_no: str, product_ref: str) -> None: ...
    def append(self, state: Version) -> None: ...


def quote(offer: Offering, key, premium, currency, start, end, expires):
    p = offer.current()
    require(type(premium) is int and premium > 0 and expires <= start < end, "invalid quote")
    return Quote(key, p.product_ref, p.rule_id, p.terms_hash, premium, currency, start, end, expires)


def underwrite(q: Quote, request: Proposal, accepted, evidence, day):
    require(
        q.application_id == request.application_id and request.applied_on <= day <= q.expires,
        "unknown or expired application",
    )
    return Decision(q.application_id, accepted, evidence, day)


def invoice(q: Quote, decision: Decision):
    require(
        decision.application_id == q.application_id
        and decision.accepted is True
        and decision.decided_on <= q.expires,
        "underwriting approval required",
    )
    return Invoice(q.application_id, q.premium, q.currency)


def collect(bill: Invoice, payment_id, amount, currency, day):
    require(
        type(amount) is int and (amount, currency) == (bill.premium, bill.currency), "premium mismatch"
    )
    return Collection(bill.application_id, payment_id, amount, currency, day)


def issue(
    book: Contracts,
    offer: Offering,
    q: Quote,
    decision: Decision,
    cash: Collection,
    policy_id,
    policy_no,
    coverage_id,
):
    require(offer.current() == Product(q.product_ref, q.rule_id, q.terms_hash), "product changed")
    bill = invoice(q, decision)
    require(
        cash.application_id == q.application_id and decision.decided_on <= cash.paid_on <= q.expires,
        "wrong or late premium",
    )
    collect(bill, cash.payment_id, cash.amount, cash.currency, cash.paid_on)
    state = Version(
        policy_id,
        1,
        coverage_id,
        q.application_id,
        q.rule_id,
        q.currency,
        q.valid_from,
        q.valid_until,
        "ACTIVE",
        q.terms_hash,
        q.application_id,
    )
    book.issue(state, policy_no, q.product_ref)
    return state


TRANSITIONS = {
    "ACTIVE": {
        "AMEND": "ACTIVE",
        "LAPSE": "LAPSED",
        "SURRENDER": "SURRENDERED",
        "CANCEL": "CANCELLED",
        "MATURE": "MATURED",
    },
    "LAPSED": {"REINSTATE": "ACTIVE", "CANCEL": "CANCELLED", "MATURE": "MATURED"},
}


def changed(prior: Version, cmd: Change) -> Version:
    require((cmd.policy_id, cmd.base_revision) == (prior.policy_id, prior.revision), "stale amendment")
    status = TRANSITIONS.get(prior.status, {}).get(cmd.operation)
    require(
        status
        and prior.effective_on <= cmd.effective_on <= prior.valid_until
        and (cmd.operation == "MATURE") == (cmd.effective_on == prior.valid_until),
        "invalid transition",
    )
    require(
        (cmd.operation == "AMEND") == (prior.terms_hash != cmd.terms_hash), "unexpected change of terms"
    )
    return replace(
        prior,
        revision=prior.revision + 1,
        status=status,
        effective_on=cmd.effective_on,
        terms_hash=cmd.terms_hash,
        command_id=cmd.change_id,
    )


def apply(book: Contracts, cmd: Change) -> Version:
    states = book.history(cmd.policy_id)
    require(1 <= cmd.base_revision <= len(states), "missing policy revision")
    history = states[: cmd.base_revision]
    eligible = [v for v in history if v.effective_on <= cmd.effective_on]
    require(
        eligible and (len(eligible) == len(history) or cmd.operation == "AMEND"), "invalid transition"
    )
    basis = max(eligible, key=lambda v: (v.effective_on, v.revision))
    state = changed(replace(basis, revision=cmd.base_revision), cmd)
    if len(states) > cmd.base_revision:
        require(states[cmd.base_revision] == state, "conflicting amendment")
    else:
        book.append(state)
    return state


def coverage_at(book: Contracts, policy_id, loss_on) -> Version:
    versions = sorted(
        (v for v in book.history(policy_id) if v.effective_on <= loss_on),
        key=lambda v: (v.effective_on, v.revision),
    )
    require(
        versions and versions[-1].status == "ACTIVE" and loss_on < versions[-1].valid_until,
        "no active coverage at loss",
    )
    return versions[-1]


def recover(paid: Paid, treaty: Cession, issuer_ppm: int) -> Recoverable:
    require(
        paid.policy_id == treaty.policy_id
        and paid.amount.is_finite()
        and paid.amount > 0
        and 0 < issuer_ppm <= 1000000
        and 0 < treaty.share_ppm <= 1000000,
        "invalid cession basis",
    )
    # Quota share of this issuer's gross liability, one rounding at the end.
    with localcontext() as ctx:
        ctx.prec = 40
        amount = (paid.amount * issuer_ppm * treaty.share_ppm / 10**12).quantize(
            Decimal("0.0001"), rounding=ROUND_HALF_UP
        )
    require(amount > 0, "below recovery precision")
    return Recoverable(paid.request_id, treaty.cedent_id, paid.policy_id, amount, paid.currency)


@dataclass(frozen=True)
class Renewal:
    previous_id: UUID
    successor_id: UUID


@dataclass(frozen=True)
class Remittance:
    request_id: UUID
    cedent_id: UUID
    remittance_id: UUID
    amount: Decimal
    currency: str
    received_on: date


@dataclass(frozen=True)
class Basis:
    request_id: UUID
    cedent_id: UUID
    policy_id: UUID
    gross: Decimal
    currency: str
    issuer_ppm: int
    allocation_ref: str
