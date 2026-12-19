"""Tests consume the same entry point as a deployment with no Python installed."""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CAPABILITIES = ('benefit_checks', 'medical', 'loss', 'reserves', 'payment_options')
LIFECYCLE = ('applications', 'underwriting', 'billing', 'endorsements', 'reinsurance', 'membership')
ADAPTERS = ('mutual', 'notary')
PARTNERS = ('applications', 'underwriting', 'billing', 'endorsements', 'reinsurance', 'membership', 'mutual', 'notary', 'catalog', 'directory', 'policy_admin', 'documents', 'clinical', 'registry', 'finance')


def compose(profiles, capabilities=None):
    args = ["awk", "-f", "build_pg18.awk", *profiles]
    if capabilities is not None:
        args.extend(["--capabilities", *capabilities])
    result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
    if result.returncode:
        if result.stdout:
            raise RuntimeError("incomplete build: " + result.stderr)
        raise ValueError(result.stderr)
    return result.stdout


def build(profile, capabilities=None):
    return compose([profile], capabilities)


def replay_sql():
    sql = build("claims")
    _, start, tail = sql.partition("set local search_path = public, pg_temp;")
    replay, end, _ = tail.partition("create function claim.capabilities_v1()")
    assert start and end
    return replay
