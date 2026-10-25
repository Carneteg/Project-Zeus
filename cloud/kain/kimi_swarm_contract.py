"""Strikt kontrakt för Kimi Swarm v1.

Profilen är analys-only. Okända fält, roller eller format nekas innan OpenClaw
startas. Databasen har samma regler i migration 160.
"""

from __future__ import annotations

import hashlib
import json
import re

PROFILE = "kimi-swarm-v1"
CONTRACT_VERSION = 1
KIND = "kimi_swarm"
OUTPUT_SCHEMA = "kimi_swarm_result_v1"
ALLOWED_KEYS = {
    "contract_version", "kind", "goal", "member_roles",
    "timeout_seconds", "output_schema", "mode", "budget_cap_sek",
    "model", "max_output_tokens",
}
ROLE_FORMAT = re.compile(r"^[a-z0-9][a-z0-9_-]{1,31}$")


def canonical_json(value: object) -> bytes:
    return json.dumps(
        value, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")


def sha256_json(value: object) -> str:
    return hashlib.sha256(canonical_json(value)).hexdigest()


def validate_payload(payload: object) -> dict:
    if not isinstance(payload, dict):
        raise ValueError("swarm_payload_invalid: payload måste vara ett objekt")
    unknown = set(payload) - ALLOWED_KEYS
    if unknown:
        raise ValueError(f"swarm_payload_invalid: okända fält {sorted(unknown)}")
    if payload.get("contract_version") != CONTRACT_VERSION:
        raise ValueError("swarm_payload_invalid: contract_version måste vara 1")
    if payload.get("kind") != KIND:
        raise ValueError("swarm_payload_invalid: kind måste vara kimi_swarm")
    if payload.get("output_schema") != OUTPUT_SCHEMA:
        raise ValueError("swarm_payload_invalid: fel output_schema")
    if payload.get("mode") != "analysis_only":
        raise ValueError("swarm_payload_invalid: mode måste vara analysis_only")
    goal = payload.get("goal")
    if not isinstance(goal, str) or not (10 <= len(goal.strip()) <= 8000):
        raise ValueError("swarm_payload_invalid: goal måste vara 10–8000 tecken")
    roles = payload.get("member_roles")
    if not isinstance(roles, list) or not (2 <= len(roles) <= 3):
        raise ValueError("swarm_payload_invalid: member_roles måste innehålla 2–3 roller")
    if any(not isinstance(role, str) or not ROLE_FORMAT.fullmatch(role) for role in roles):
        raise ValueError("swarm_payload_invalid: ogiltigt rollnamn")
    if len(set(roles)) != len(roles):
        raise ValueError("swarm_payload_invalid: roller måste vara unika")
    timeout = payload.get("timeout_seconds")
    if not isinstance(timeout, int) or isinstance(timeout, bool) or not (60 <= timeout <= 600):
        raise ValueError("swarm_payload_invalid: timeout_seconds måste vara 60–600")
    budget = payload.get("budget_cap_sek")
    if not isinstance(budget, (int, float)) or isinstance(budget, bool) or not (0 < budget <= 39.8):
        raise ValueError("swarm_payload_invalid: budget_cap_sek måste vara över 0 och högst 39,8")
    if payload.get("model") != "moonshot/kimi-k3":
        raise ValueError("swarm_payload_invalid: model måste vara moonshot/kimi-k3")
    if payload.get("max_output_tokens") != 2048:
        raise ValueError("swarm_payload_invalid: max_output_tokens måste vara 2048")
    return {
        "contract_version": CONTRACT_VERSION,
        "kind": KIND,
        "goal": goal.strip(),
        "member_roles": list(roles),
        "timeout_seconds": timeout,
        "output_schema": OUTPUT_SCHEMA,
        "mode": "analysis_only",
        "budget_cap_sek": float(budget),
        "model": "moonshot/kimi-k3",
        "max_output_tokens": 2048,
    }
