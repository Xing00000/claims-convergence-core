"""Optional external attestations. A digest proves inclusion, not business authority."""

from dataclasses import dataclass
from hashlib import sha256
import json
from collections.abc import Callable
from typing import Protocol
from uuid import UUID


class Proof(Protocol):
    def verify(self, reference: str, commitment: str) -> bool: ...


@dataclass(frozen=True)
class Subject:
    context: str
    object_id: UUID
    revision: int

    def commit(self, content_digest: bytes, secret_salt: bytes) -> str:
        if len(secret_salt) != 32 or len(content_digest) != 32 or self.revision < 1:
            raise ValueError("expected 32-byte private salt and SHA256 digest, positive revision")
        prefix = json.dumps(
            ["insurance-v1", self.context, str(self.object_id), self.revision],
            ensure_ascii=True,
            separators=(",", ":"),
        ).encode("ascii")
        return sha256(prefix + secret_salt + content_digest).hexdigest()


class Mappings:
    def __init__(self, db):
        self.db = db

    def record(self, subject: Subject, network, ref, digest, proof: Proof):
        if not proof.verify(ref, digest):
            raise ValueError("unconfirmed proof")
        key = (subject.context, subject.object_id, subject.revision, network)
        with self.db.transaction():
            self.db.execute(
                """insert into notary.mappings values(%s,%s,%s,%s,%s,%s)
                               on conflict do nothing""",
                (*key, ref, digest),
            )
            existing = self.db.execute(
                """select reference,commitment from notary.mappings
                where (context,object_id,revision,network)=(%s,%s,%s,%s)""",
                key,
            ).fetchone()
            if existing != (ref, digest):
                raise ValueError("conflicting proof mapping")


@dataclass(frozen=True)
class FinalizedEVM:
    """Trust the configured node, network and deployed code. No signing key."""

    rpc: Callable
    chain: int
    address: str

    def verify(self, reference: str, commitment: str) -> bool:
        # keccak256("Anchored(bytes32)"), with digest as indexed topic 1
        topic = "0xc8f7565859107929ba4b285bfb17dfba069f69ab64447f49d6fecb70f6bd552b"
        if self.rpc("eth_chainId", []) != hex(self.chain):
            return False
        r = self.rpc("eth_getTransactionReceipt", [reference])
        if not r or r.get("transactionHash") != reference or r.get("status") != "0x1":
            return False
        final = self.rpc("eth_getBlockByNumber", ["finalized", False])
        if not final or int(final["number"], 16) < int(r["blockNumber"], 16):
            return False
        canonical = self.rpc("eth_getBlockByNumber", [r["blockNumber"], False])
        if not canonical or canonical["hash"] != r["blockHash"]:
            return False
        return any(
            log["address"].lower() == self.address.lower()
            and not log.get("removed")
            and log["transactionHash"] == reference
            and log["blockHash"] == r["blockHash"]
            and log["topics"] == [topic, "0x" + commitment]
            and log["data"] == "0x"
            for log in r["logs"]
        )
