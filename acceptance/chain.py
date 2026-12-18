"""Run a local Solidity contract and keep the proof mapping in a separate PG18 DB."""

import json
import secrets
from dataclasses import replace
from hashlib import sha256
from pathlib import Path
from subprocess import Popen, PIPE
from uuid import uuid4

from postgres18 import cluster, one
from build_pg18 import build
from services.proofs import Subject, Mappings, FinalizedEVM


def anchor(db, subject, content):
    salt = secrets.token_bytes(32)
    digest = subject.commit(content, salt)
    assert digest != replace(subject, context="billing").commit(content, salt)
    with Popen(
        ["node", Path(__file__).with_name("evm.cjs"), digest], stdin=PIPE, stdout=PIPE, text=True
    ) as node:
        address, tx = json.loads(node.stdout.readline())

        def rpc(method, params):
            print(json.dumps([method, params]), file=node.stdin, flush=True)
            return json.loads(node.stdout.readline())

        adapter = FinalizedEVM(rpc, 1337, address)
        assert adapter.verify(tx, digest)
        assert not adapter.verify(tx, "f" * 64)
        assert not replace(adapter, chain=1).verify(tx, digest)
        assert not replace(adapter, address="0x" + "0" * 40).verify(tx, digest)
        for failure in ("pending", "reorg", "failed"):

            def altered(method, params, failure=failure):
                row = rpc(method, params)
                if method == "eth_getBlockByNumber":
                    if failure == "pending":
                        row["number"] = "0x0"
                    if failure == "reorg":
                        row["hash"] = "0x" + "0" * 64
                if method == "eth_getTransactionReceipt" and failure == "failed":
                    row["status"] = "0x0"
                return row

            assert not replace(adapter, rpc=altered).verify(tx, digest)
        for _ in range(2):
            Mappings(db).record(subject, "eip155:1337", tx, digest, adapter)
        assert one(db, "select count(*) from notary.mappings") == 1
        node.stdin.close()
        assert node.wait(timeout=20) == 0
    print(
        "Local EVM + PostgreSQL: anchored once, unauthorized and duplicate rejected, wrong chain, address, digest, failed, pending and reorg rejected"
    )


if __name__ == "__main__":
    with cluster() as connect, connect("general") as db:
        db.execute(build("notary"))
        anchor(db, Subject("mutual", uuid4(), 1), sha256(b"fixture signed mandate").digest())
        assert one(db, "select to_regnamespace('claim')") is None
