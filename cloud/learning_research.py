"""Fail-closed cloud seam for C1 learning evidence.

The control plane owns authorization and TTL filtering. This module performs
no HTTP, model call, local caching, cost accounting, or production write.
Migration 146 and the Växel research route must be reviewed before dispatch.
"""
from __future__ import annotations

import hashlib
import unicodedata
from dataclasses import dataclass
from typing import Callable, Mapping
from uuid import UUID


PROVIDER_ID = "anthropic"


def canonical_question(value: str) -> str:
    """C1/146 cache-key form: trim, NFC, UTF-8, case preserved."""
    if not isinstance(value, str):
        raise ValueError("invalid research question")
    normalized = unicodedata.normalize("NFC", value.strip())
    if not 0 < len(normalized) <= 800:
        raise ValueError("invalid research question")
    return normalized


@dataclass(frozen=True)
class EvidenceQuery:
    task_id: str
    requirement_version: int
    question: str
    provider_id: str = PROVIDER_ID

    def __post_init__(self):
        try:
            UUID(self.task_id)
        except (ValueError, AttributeError, TypeError) as exc:
            raise ValueError("invalid trusted task identity") from exc
        if type(self.requirement_version) is not int or self.requirement_version < 1:
            raise ValueError("invalid requirement version")
        canonical_question(self.question)
        if self.provider_id != PROVIDER_ID:
            raise ValueError("unregistered research provider")

    @property
    def question_hash(self) -> str:
        return hashlib.sha256(canonical_question(self.question).encode("utf-8")).hexdigest()


def authorized_cache_lookup(
    query: EvidenceQuery,
    *,
    read_rpc: Callable[[Mapping[str, object]], Mapping[str, object]] | None = None,
) -> dict[str, object]:
    """Use only zeus_larande_belagg_hamta, which checks authorization first.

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
    if response.get("authorized") is not True:
        raise PermissionError("learning evidence access denied")
    ids = response.get("evidence_ids")
    if response.get("hit") is False:
        if ids not in (None, []):
            raise PermissionError("contradictory cache decision")
        return {"hit": False, "evidence_ids": ()}
    if response.get("hit") is not True:
        raise PermissionError("invalid cache decision")
    if not isinstance(ids, list) or not ids or len(ids) > 10:
        raise PermissionError("invalid evidence receipt")
    if any(type(item) is not int or item <= 0 for item in ids):
        raise PermissionError("invalid evidence identity")
    if len(set(ids)) != len(ids):
        raise PermissionError("duplicate evidence identity")
    return {"hit": True, "evidence_ids": tuple(ids)}
