"""Fail-closed cloud seam for C1 learning evidence.

The control plane owns authorization and TTL filtering. This module performs
no HTTP, model call, local caching, cost accounting, or production write.
Migration 146 and the Växel research route must be reviewed before dispatch.
"""
from __future__ import annotations

import hashlib
from dataclasses import dataclass
from typing import Callable, Mapping
from uuid import UUID


PROVIDER_ID = "anthropic"


@dataclass(frozen=True)
class EvidenceQuery:
    task_id: str
    project_id: str
    requirement_version: int
    requirement_hash: str
    question: str
    provider_id: str = PROVIDER_ID

    def __post_init__(self):
        for value in (self.task_id, self.project_id):
            try:
                UUID(value)
            except (ValueError, AttributeError, TypeError) as exc:
                raise ValueError("invalid trusted task identity") from exc
        if type(self.requirement_version) is not int or self.requirement_version < 1:
            raise ValueError("invalid requirement version")
        if (not isinstance(self.requirement_hash, str)
                or len(self.requirement_hash) != 64
                or any(c not in "0123456789abcdef" for c in self.requirement_hash)):
            raise ValueError("invalid requirement hash")
        if not isinstance(self.question, str) or not 0 < len(self.question.strip()) <= 800:
            raise ValueError("invalid research question")
        if self.provider_id != PROVIDER_ID:
            raise ValueError("unregistered research provider")

    @property
    def question_hash(self) -> str:
        return hashlib.sha256(self.question.encode("utf-8")).hexdigest()


def authorized_cache_lookup(
    query: EvidenceQuery,
    *,
    read_rpc: Callable[[Mapping[str, object]], Mapping[str, object]] | None = None,
) -> dict[str, object]:
    """Use only zeus_larande_belagg_hamta, which checks current authorization first.

    A cache miss is not permission for web search. The paid search route must
    independently obtain a fenced attempt and an atomic Växel reservation.
    """
    if not isinstance(query, EvidenceQuery):
        raise TypeError("EvidenceQuery required")
    if read_rpc is None:
        raise PermissionError("learning control plane unavailable")
    response = read_rpc({
        "p_task": query.task_id,
        "p_fraga_hash": query.question_hash,
        "p_provider_id": query.provider_id,
        "p_kravversion": query.requirement_version,
    })
    if not isinstance(response, Mapping):
        raise PermissionError("invalid control plane response")
    # Do not turn a failed or malformed RPC response into an apparent cache miss.
    if response.get("authorized") is not True:
        raise PermissionError("learning evidence access denied")
    if response.get("hit") is False:
        return {"hit": False, "evidence_ids": ()}
    if response.get("hit") is not True:
        raise PermissionError("invalid cache decision")
    ids = response.get("evidence_ids")
    if not isinstance(ids, list) or not ids or len(ids) > 10:
        raise PermissionError("invalid evidence receipt")
    try:
        canonical_ids = tuple(str(UUID(item)) for item in ids)
    except (ValueError, TypeError, AttributeError) as exc:
        raise PermissionError("invalid evidence identity") from exc
    return {"hit": True, "evidence_ids": canonical_ids}
