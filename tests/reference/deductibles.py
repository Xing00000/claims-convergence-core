"""Contract math in integer minor units. No driver, transport or SQL types."""

from dataclasses import dataclass
from typing import Protocol
from uuid import UUID

from reference.lifecycle import require


@dataclass(frozen=True)
class Choice:
    application_id: UUID
    program: str
    option_code: str


@dataclass(frozen=True)
class Acceptance(Choice):
    evidence_id: UUID


@dataclass(frozen=True)
class Option:
    method: str
    fixed_minor: int | None = None
    rate_ppm: int | None = None
    rate_basis: str | None = None
    floor_minor: int | None = None
    ceiling_minor: int | None = None
    share_ppm: int = 1_000_000
    limit_minor: int | None = None
    steps: str = "SDL"

    def __post_init__(self):
        require(self.method in ("FIXED", "RATE", "MAX", "MIN", "NONE"), "unknown method")
        require(
            (self.method in ("FIXED", "MAX", "MIN")) == (self.fixed_minor is not None), "fixed amount"
        )
        require((self.method in ("RATE", "MAX", "MIN")) == (self.rate_ppm is not None), "rate")
        if self.method in ("FIXED", "NONE"):
            require(
                self.rate_basis is None and self.floor_minor is None and self.ceiling_minor is None,
                "fixed fields",
            )
        else:
            require(self.rate_basis in ("LOSS", "SUM_INSURED", "INSURED_VALUE"), "rate basis")
            require(type(self.rate_ppm) is int and 0 < self.rate_ppm <= 1_000_000, "rate")
        for amount in (self.fixed_minor, self.limit_minor, self.ceiling_minor):
            require(amount is None or type(amount) is int and amount > 0, "invalid amount")
        if self.floor_minor is not None:
            require(type(self.floor_minor) is int and self.floor_minor >= 0, "floor")
            require(self.ceiling_minor is None or self.ceiling_minor >= self.floor_minor, "bounds")
        require(type(self.share_ppm) is int and 0 < self.share_ppm <= 1_000_000, "share")
        require(type(self.steps) is str and sorted(self.steps) == list("DLS"), "step order")


@dataclass(frozen=True)
class Result:
    withheld: int
    share_reduction: int
    limit_reduction: int
    payable: int


def ppm(amount, rate):
    return (amount * rate + 500_000) // 1_000_000


def total(option: Option, gross: int, base: int | None = None) -> Result:
    require(type(gross) is int and gross >= 0, "gross")
    if option.rate_basis in ("SUM_INSURED", "INSURED_VALUE"):
        require(type(base) is int and base > 0, "valuation")
    remaining = gross
    for step in option.steps:
        if step == "S":
            after = ppm(remaining, option.share_ppm)
            share = remaining - after
            remaining = after
        elif step == "L":
            limit = max(0, remaining - (option.limit_minor or remaining))
            remaining -= limit
        else:
            values = []
            if option.fixed_minor is not None:
                values.append(option.fixed_minor)
            if option.rate_ppm is not None:
                amount = remaining if option.rate_basis == "LOSS" else base
                values.append(ppm(amount, option.rate_ppm))
            target = min(values) if option.method == "MIN" else max(values, default=0)
            withheld = min(
                remaining, option.ceiling_minor or remaining, max(option.floor_minor or 0, target)
            )
            remaining -= withheld
    return Result(withheld, share, limit, remaining)


@dataclass(frozen=True)
class Context:
    option: Option
    base_minor: int | None
    prior_minor: int
    position_no: int


class Adjustments(Protocol):
    def context(self, run: UUID) -> Context: ...
    def record(self, run: UUID, term: UUID, evidence: UUID, gross: int, ctx: Context) -> Result: ...


def assess(ctx: Context, gross: int) -> Result:
    require(type(gross) is int and gross > 0, "loss")
    require(type(ctx.position_no) is int and ctx.position_no > 0, "position")
    a = total(ctx.option, ctx.prior_minor, ctx.base_minor)
    b = total(ctx.option, ctx.prior_minor + gross, ctx.base_minor)
    return Result(
        b.withheld - a.withheld,
        b.share_reduction - a.share_reduction,
        b.limit_reduction - a.limit_reduction,
        b.payable - a.payable,
    )


def adjust(port: Adjustments, run: UUID, term: UUID, evidence: UUID, gross: int) -> Result:
    """Call inside one unit of work. Any disagreement must abort that transaction."""
    ctx = port.context(run)
    expected = assess(ctx, gross)
    require(port.record(run, term, evidence, gross, ctx) == expected, "ledger disagrees")
    return expected
