"""Emit one self-contained SQL script from the reviewed Markdown DDL blocks."""
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CORES = ['insurance_claims_v0_1_9.md', 'life_claims_simple_v0_1_9.md']


def blocks(name, lang='sql'):
    return re.findall(r'```' + lang + r'\n(.*?)\n```', (ROOT / name).read_text(), re.S)


def build(profile):
    if profile == 'finance':
        return blocks(CORES[0])[-2]
    index = ['general', 'life'].index(profile)
    replay = blocks('claims_rule_engine_review.md')
    core = blocks(CORES[index])[-1].strip()
    if not core.startswith('begin;') or not core.endswith('commit;') or len(replay) != 3:
        raise ValueError('unexpected DDL layout')
    # Install the release gate, model tables and grants before the first commit.
    return '\n'.join([
        core.removesuffix('commit;'), 'set local search_path = public, pg_temp;',
        replay[index], replay[-1], blocks('claims_rule_definitions.md')[0],
        (ROOT/'acceptance/verifier_grants.sql').read_text(), 'commit;',
    ])


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('profile', choices=('general', 'life', 'finance'))
    print(build(cli.parse_args().profile))
