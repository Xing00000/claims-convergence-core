"""Pure BR-84 reference calculations. No database or transport dependencies."""
from uuid import UUID
from decimal import Decimal as D, localcontext, ROUND_HALF_UP
from fractions import Fraction
from math import lcm
from datetime import timedelta

def need(ok):
    if not ok:
        raise ValueError("review required")

def dec(x):
    need(type(x) in (int, str, D))
    n = D(x)
    need(n.is_finite())
    return n

def rounded(n, scale):
    need(type(scale) is int and 0 <= scale <= 4)
    with localcontext() as c:
        c.prec = 80
        y = n.quantize(D(1).scaleb(-scale), rounding=ROUND_HALF_UP)
        need(abs(y) < 10**18)
        return y

def fx(source, rate, scale):
    with localcontext() as c:
        c.prec = 80
        amount, rate = dec(source), dec(rate)
        need(rate > 0)
        result = rounded(amount * rate, scale)
        need(amount == 0 or result != 0)
        return result

def award(base, multiple, gross, prior, mode, scale):
    """NET-CAP-1. Apply the ceiling to the net award only."""
    need(mode in ('DIFFERENCE','HIGHEST','EXCLUSIVE','TERMINATED'))
    base, multiple, gross = map(dec, (base, multiple, gross))
    prior = [dec(x) for x in prior]
    need(base >= 0 and multiple > 0 and gross >= 0 and all(x > 0 for x in prior))
    cap = fx(base, multiple, scale)
    need(mode != 'HIGHEST' or len(prior) <= 1)
    if prior and mode in ('EXCLUSIVE','TERMINATED'):
        return cap, D(0), 'DENIED'
    net = rounded(max(D(0), gross - sum(prior)), scale)
    need(net <= cap)
    return cap, net, 'REVIEW'

def split(total, ratios, scale):
    # UUID keys. Equal shares use (1, count) for every member.
    total = dec(total)
    need(total > 0 and rounded(total, scale) == total and ratios)
    weights = {}
    for key, (n, d) in ratios.items():
        need(type(n) is int and type(d) is int and 0 < n <= d)
        weights[key] = Fraction(n, d)
    need(sum(weights.values()) == 1)
    denom = lcm(*(w.denominator for w in weights.values()))
    need(denom <= 2147483647)
    normalized = {k: (int(w * denom), denom) for k, w in weights.items()}
    units = int(total.scaleb(scale))
    exact = {k: units * w for k, w in weights.items()}
    parts = {k: int(v) for k, v in exact.items()}
    order = sorted(parts, key=lambda k: (parts[k] - exact[k], k))
    for k in order[:units - sum(parts.values())]:
        parts[k] += 1
    need(min(parts.values()) > 0)
    return normalized, {k: D(v).scaleb(-scale) for k,v in parts.items()}


def payment(lines, rate, scale):
    """FX-POSITIVE-1. Keys are (archived allocation UUID, component), not line IDs.

    Calculate in exact fractions of the target minor unit. Each nonzero source
    must receive either its floor or its ceiling, at least one unit. Within
    these constraints, minimize absolute error with deterministic tie breaks.
    """
    need(lines and type(scale) is int and 0 <= scale <= 4)
    rate = Fraction(dec(rate))
    need(0 < rate < 10**10 and (rate * 10**6).denominator == 1)
    factor = 10**scale
    exact = {}
    for key, value in lines.items():
        need(isinstance(key, tuple) and len(key) == 2 and isinstance(key[0], UUID)
             and key[1] in ('PRINCIPAL', 'INTEREST'))
        source = Fraction(dec(value))
        need(0 < source < 10**18 and (source * 10000).denominator == 1)
        exact[key] = source * rate * factor
    target = int(sum(exact.values()) + Fraction(1, 2))
    need(target < 10**18 * factor)
    units = {k: max(1, int(v)) for k, v in exact.items()}
    remaining = target - sum(units.values())
    candidates = sorted(
        (k for k in units if units[k] < exact[k]),
        key=lambda k: (units[k] - exact[k], k[0], k[1] != 'PRINCIPAL'),
    )
    need(0 <= remaining <= len(candidates))
    for key in candidates[:remaining]:
        units[key] += 1
    with localcontext() as ctx:
        ctx.prec = 80
        return {k: D(v).scaleb(-scale) for k, v in units.items()}, D(target).scaleb(-scale)

def mortgage(total, rows, cure_days):
    remaining = dec(total)
    need(remaining >= 0 and cure_days > 0)
    allocations = {}
    for rank, balance, current, notice, paid in sorted(rows, key=lambda r:r[0]):
        need(rank > 0 and rank not in allocations and dec(balance) >= 0)
        eligible = current or (notice is not None and paid is not None
                               and notice <= paid <= notice + timedelta(days=cure_days))
        allocations[rank] = min(remaining, dec(balance)) if eligible else D(0)
        remaining -= allocations[rank]
    return allocations, remaining

def proof(paid, days, received):
    need(days > 0 and (received is None or received >= paid))
    due = paid + timedelta(days=days)
    return due, 'PENDING' if received is None else 'LATE' if received > due else 'TIMELY'

def reconcile(expected, proposed):
    need(proposed == expected)
    return proposed
