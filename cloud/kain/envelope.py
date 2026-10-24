"""Fail-closed-validering av uppdragsenvelopen från kain-gateway.

Pollern accepterar bara strikt strukturerade jobb: kända fält, rätt format,
rätt scope (arbetsyta och agentprofil konfigurerade lokalt) och rätt storlek.
Allt annat permanent-fails utan att en enda instruktion exekveras.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from datetime import datetime

UUID_FORMAT = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
)
PROFIL_FORMAT = re.compile(r"^[a-z0-9][a-z0-9-]{0,39}$")
TILLATNA_FALT = {
    "id", "workspace_id", "agent_profile", "payload", "status", "attempts",
    "max_attempts", "lease_until", "priority", "run_after", "fence",
}
PAYLOAD_MAX_BYTES = 65536


@dataclass(frozen=True)
class Envelope:
    job_id: str
    workspace_id: str
    agent_profile: str
    payload: dict
    attempts: int
    max_attempts: int
    fence: int

    def till_resultat(self, status: str, resultat: dict | None, fel: str | None,
                      tokens_in: int = 0, tokens_out: int = 0, cost_sek: float = 0.0) -> dict:
        kropp: dict = {
            "action": "complete",
            "job_id": self.job_id,
            "status": status,
            "tokens_in": tokens_in,
            "tokens_out": tokens_out,
            "cost_sek": cost_sek,
        }
        if status == "completed":
            kropp["result"] = resultat if resultat is not None else {}
        else:
            kropp["error"] = (fel or "okänt fel")[:2000]
        return kropp


def validera(job: object, tillatna_workspaces: frozenset[str],
             tillatna_profiler: frozenset[str]) -> tuple[Envelope | None, str | None]:
    """Returnerar (envelope, None) eller (None, säkert felmeddelande)."""
    if not isinstance(job, dict):
        return None, "envelope_invalid: jobbet är inget objekt"
    oväntade = set(job) - TILLATNA_FALT
    if oväntade:
        return None, f"envelope_invalid: okända fält {sorted(oväntade)}"
    for falt in ("id", "workspace_id", "agent_profile", "payload", "attempts", "max_attempts", "fence"):
        if falt not in job:
            return None, f"envelope_invalid: saknas {falt}"
    if not isinstance(job["id"], str) or not UUID_FORMAT.match(job["id"]):
        return None, "envelope_invalid: id har fel format"
    if not isinstance(job["workspace_id"], str) or not UUID_FORMAT.match(job["workspace_id"]):
        return None, "envelope_invalid: workspace_id har fel format"
    if job["workspace_id"] not in tillatna_workspaces:
        return None, "envelope_invalid: arbetsytan tillhör inte denna instans"
    profil = job["agent_profile"]
    if not isinstance(profil, str) or not PROFIL_FORMAT.match(profil):
        return None, "envelope_invalid: agent_profile har fel format"
    if profil not in tillatna_profiler:
        return None, "envelope_invalid: agent_profile är inte tillåten"
    payload = job["payload"]
    if not isinstance(payload, dict):
        return None, "envelope_invalid: payload måste vara ett objekt"
    if len(json.dumps(payload, ensure_ascii=False).encode("utf-8")) > PAYLOAD_MAX_BYTES:
        return None, "envelope_invalid: payload överstiger 64 KiB"
    for falt in ("attempts", "max_attempts", "fence"):
        if not isinstance(job[falt], int) or isinstance(job[falt], bool) or job[falt] < 0:
            return None, f"envelope_invalid: {falt} måste vara ett heltal >= 0"
    if job["fence"] < 1 or job["fence"] > 9007199254740991:
        return None, "envelope_invalid: fence måste vara ett säkert heltal >= 1"
    if job.get("status") not in ("claimed", "running"):
        return None, "envelope_invalid: jobbet är inte claimat"
    lease = job.get("lease_until")
    if lease is not None:
        if not isinstance(lease, str):
            return None, "envelope_invalid: lease_until har fel format"
        try:
            datetime.fromisoformat(lease.replace("Z", "+00:00"))
        except ValueError:
            return None, "envelope_invalid: lease_until är ingen tidpunkt"
    return Envelope(
        job_id=job["id"],
        workspace_id=job["workspace_id"],
        agent_profile=profil,
        payload=payload,
        attempts=job["attempts"],
        max_attempts=job["max_attempts"],
        fence=job["fence"],
    ), None
