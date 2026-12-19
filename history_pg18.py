"""Local assertions not completely described by a published event.

The first token names the immutable fact. The remaining tokens specify
the business date (or its derivation) and optional exclusive end.
"""

from pathlib import Path

FACTS = {
    "catalog": ("calculation_rule_versions valid_from valid_until",),
    "applications": ("quotes valid_from valid_until", "proposals applied_on", "bindings starts ends"),
    "underwriting": (
        "assessments assessed_on",
        "reviews reviewed_on",
        "decisions decided_on",
        "amendment_decisions decided_on",
    ),
    "billing": ("invoices registration", "dues due_on", "movements value_on", "collections paid_on"),
    "policy_admin": ("versions effective_on", "renewals renewal"),
    "endorsements": ("requests effective_on", "changes effective_on"),
    "membership": (
        "members joined_on",
        "exits ended_on",
        "meetings record_on",
        "roll meeting",
        "votes meeting",
        "resolutions meeting",
        "allocations meeting",
    ),
    "claim": (
        "cover_adoptions loss_on",
        "claim_events occurred_at",
        "adjudication.claim_calculations basis_on",
        "adjudication.claim_decisions decided_at",
        "adjudication.decision_seals sealed_at",
        "entitlement.benefit_installments entitlement_on",
        "settlement.settlements approved_at",
        "payment.payment_requests submitted_at",
        "recovery.claim_recoveries registration",
    ),
    "finance": (
        "recovery_orders recorded_at",
        "recovery_receipts received_on",
        "payables submitted_at",
        "payable_events occurred_at",
        "disbursements paid_on",
        "accounting.journal_entries posted_on",
    ),
    "reinsurance": (
        "treaties effective_on expires",
        "cessions cession",
        "bases disbursement",
        "recoverables disbursement",
        "receipts received_on",
    ),
    "directory": ("party_versions effective_on",),
    "documents": ("versions registration",),
    "clinical": ("metric_ids registration",),
    "registry": ("catastrophes registration",),
}


DERIVED = {
    "reinsurance": """  when 'cession' then first_day:=(@owner.fact('policy_admin','term',new.policy_id)->>'effective_on')::date;
  when 'disbursement' then first_day:=(@owner.fact('finance','paid',new.request_id)->>'paid_on')::date;""",
    "policy_admin": """  when 'renewal' then
   select effective_on into strict first_day from @owner.versions where policy_id=new.successor_id and revision=1;""",
    "membership": """  when 'meeting' then
   select record_on into strict first_day from @owner.meetings where meeting_id=new.meeting_id;""",
}


def history(owner):
    if owner not in FACTS:
        return ""
    parts = [
        (Path(__file__).parent / "domains/history.sql")
        .read_text()
        .replace("@derived", DERIVED.get(owner, ""))
        .replace("@owner", owner)
    ]
    for rule in FACTS[owner]:
        name, *dates = rule.split()
        table = name if "." in name else owner + "." + name
        args = ",".join(map(repr, dates))
        parts.append(
            f"create trigger record_time after insert on {table} for each row execute function {owner}.track_time({args});"
        )
    return "\n".join(parts)
