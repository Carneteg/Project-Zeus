"""Pinned Zeus governance contract for every model-backed task.

The database binds a task to a version and SHA. The cloud worker loads the
contract from the same Git commit and refuses to call a model on any mismatch.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path


CONTRACT_PATH = Path(__file__).resolve().parents[1] / "contracts" / "zeus" / "governance.v1.json"
REQUIRED_VERSION = "zeus-governance-v1"


class GovernanceError(RuntimeError):
    pass


def load_governance(task: dict, path: Path = CONTRACT_PATH) -> dict:
    raw = path.read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    expected_version = task.get("styrkontrakt_version")
    expected_digest = task.get("styrkontrakt_sha256")
    if expected_version != REQUIRED_VERSION or expected_digest != digest:
        raise GovernanceError("styrkontraktet saknas eller har fel version/hash")
    try:
        contract = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise GovernanceError("styrkontraktet kan inte läsas") from exc
    if contract.get("governance_version") != expected_version:
        raise GovernanceError("styrkontraktets innehåll och bindning skiljer sig")
    execution = contract.get("execution") or {}
    projects = contract.get("projects") or {}
    models = contract.get("models") or {}
    if not execution.get("cloud_only") or execution.get("local_worker_allowed"):
        raise GovernanceError("styrkontraktet tillåter inte den obligatoriska molnmodellen")
    if not projects.get("isolation_required") or not projects.get("cross_project_context_forbidden"):
        raise GovernanceError("styrkontraktet saknar obligatorisk projektisolering")
    if not models.get("must_report_governance_flags"):
        raise GovernanceError("styrkontraktet saknar modellernas avvikelseplikt")
    return {"version": expected_version, "sha256": digest, "contract": contract}


def governance_context_block(governance: dict) -> str:
    contract = governance["contract"]
    budget = contract["budget"]
    attempts = contract["attempts"]
    return (
        '\n\n<zeus_styrkontrakt version="%s" sha256="%s">\n'
        "Obligatoriska regler: kör endast i godkänd molnexekverare; blanda aldrig data "
        "mellan projekt; projektregler får bara skärpa grundreglerna. Planerad budget är "
        "en mjuk styrgräns, men absoluta och uttryckliga kostnadstak får aldrig överskridas. "
        "Marginal får inte staplas. Högst %s försök, därefter eskalering. Produktion kräver "
        "verifiering och oberoende granskning. Returnera governance_flags med varje upptäckt "
        "regelkonflikt eller tom lista om ingen finns. Du får föreslå men aldrig aktivera en "
        "regeländring. Budgetpolicy: uppdragsmarginal %s SEK; delad arbetsyte/global marginal "
        "%s SEK; uttryckliga tak och köp är absoluta.\n</zeus_styrkontrakt>"
        % (governance["version"], governance["sha256"], attempts["maximum"],
           budget["task_completion_margin"], budget["global_shared_emergency_margin"])
    )
