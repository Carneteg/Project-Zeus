"""Fail-closed verifier for a hosted Kimi Claw pilot evidence bundle.

This module verifies already collected, secret-free observations.  It never
calls Kimi, OpenClaw, GitHub, or a browser and cannot manufacture live proof.
The caller must obtain the GitHub snapshot from the authenticated GitHub API
and the hook/offline observations from trusted Zeus-side observers.
"""

from __future__ import annotations

from dataclasses import dataclass
import re
from typing import Any, Mapping


HOSTED_PROVIDER = "kimi-claw/openclaw-hook"
HOSTED_TRANSPORT = "hosted-kimi-claw"
HOOK_OBSERVER = "zeus-hook-observer"
GITHUB_OBSERVER = "github-api"
OFFLINE_OBSERVER = "zeus-cloud-observer"
RESTART_ACTION = "github-reconciled-no-dispatch"

SHA40_RE = re.compile(r"^[0-9a-f]{40}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
RUN_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:-]{5,199}$")
AGENT_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")


class KimiClawEvidenceError(ValueError):
    """The bundle is incomplete, inconsistent, or not independent evidence."""


@dataclass(frozen=True)
class EvidenceExpectation:
    repository: str
    base_sha: str
    agent_id: str
    task_id: str
    allowed_path: str

    def validate(self) -> None:
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", self.repository):
            raise KimiClawEvidenceError("invalid expected repository")
        if not SHA40_RE.fullmatch(self.base_sha):
            raise KimiClawEvidenceError("invalid expected base SHA")
        if not AGENT_ID_RE.fullmatch(self.agent_id):
            raise KimiClawEvidenceError("invalid expected agent id")
        if not self.task_id or len(self.task_id) > 200:
            raise KimiClawEvidenceError("invalid expected task id")
        parts = self.allowed_path.split("/")
        if (not self.allowed_path or self.allowed_path.startswith("/") or
                "\\" in self.allowed_path or ".." in parts or
                any(not part for part in parts)):
            raise KimiClawEvidenceError("invalid expected allowed path")


@dataclass(frozen=True)
class VerifiedLiveEvidence:
    task_id: str
    run_id: str
    request_sha256: str
    commit_sha: str
    pull_request_number: int
    observer_run_id: str
    cost_sek: str


ROOT_FIELDS = {"contract", "hook", "github", "offline", "cost"}
HOOK_FIELDS = {
    "provider", "transport", "agent_id", "task_id", "run_id",
    "request_sha256", "idempotency_key_sha256", "completion_status",
    "terminal_completed", "wrong_token_status", "replay_run_id",
    "replay_request_sha256", "restart_action", "restart_head_sha",
    "observer", "self_reported",
}
GITHUB_FIELDS = {
    "observer", "repository", "base_sha", "head_sha", "commit_sha",
    "pull_request_number", "draft", "merged", "changed_files",
    "hook_run_id", "request_sha256", "self_reported",
}
OFFLINE_FIELDS = {
    "observer", "observer_run_id", "hook_run_id", "computer_offline",
    "browser_offline", "self_reported",
}
COST_FIELDS = {"currency", "actual_sek", "task_id", "run_id", "measured"}


def _object(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, Mapping):
        raise KimiClawEvidenceError(f"{label} must be an object")
    return value


def _exact_fields(value: Mapping[str, Any], expected: set[str], label: str) -> None:
    actual = set(value)
    if actual != expected:
        missing = sorted(expected - actual)
        extra = sorted(actual - expected)
        detail = "missing fields" if missing else "unknown fields"
        raise KimiClawEvidenceError(f"{label} has {detail}")


def _require_string(value: Any, pattern: re.Pattern[str], label: str) -> str:
    if not isinstance(value, str) or not pattern.fullmatch(value):
        raise KimiClawEvidenceError(f"invalid {label}")
    return value


def _require_true(value: Any, label: str) -> None:
    if value is not True:
        raise KimiClawEvidenceError(f"{label} is not verified")


def _require_independent(section: Mapping[str, Any], observer: str, label: str) -> None:
    if section.get("observer") != observer or section.get("self_reported") is not False:
        raise KimiClawEvidenceError(f"{label} is not independent evidence")


def validate_live_evidence(
    raw: Mapping[str, Any], expectation: EvidenceExpectation
) -> VerifiedLiveEvidence:
    """Validate an exact hosted-Claw/GitHub/offline evidence binding.

    A successful return means the supplied observations are internally bound
    and meet the pilot contract. It does not authenticate their provenance;
    callers must construct sections from the named trusted data sources.
    """
    expectation.validate()
    root = _object(raw, "evidence")
    _exact_fields(root, ROOT_FIELDS, "evidence")
    if root.get("contract") != "zeus-kimi-claw-live-evidence/v1":
        raise KimiClawEvidenceError("unknown evidence contract")

    hook = _object(root.get("hook"), "hook")
    github = _object(root.get("github"), "github")
    offline = _object(root.get("offline"), "offline")
    cost = _object(root.get("cost"), "cost")
    _exact_fields(hook, HOOK_FIELDS, "hook")
    _exact_fields(github, GITHUB_FIELDS, "github")
    _exact_fields(offline, OFFLINE_FIELDS, "offline")
    _exact_fields(cost, COST_FIELDS, "cost")
    _require_independent(hook, HOOK_OBSERVER, "hook")
    _require_independent(github, GITHUB_OBSERVER, "github")
    _require_independent(offline, OFFLINE_OBSERVER, "offline")

    if hook["provider"] != HOSTED_PROVIDER or hook["transport"] != HOSTED_TRANSPORT:
        raise KimiClawEvidenceError("provider is not hosted Kimi Claw hook")
    if hook["agent_id"] != expectation.agent_id:
        raise KimiClawEvidenceError("wrong dedicated agent")
    if hook["task_id"] != expectation.task_id:
        raise KimiClawEvidenceError("hook task mismatch")
    run_id = _require_string(hook["run_id"], RUN_ID_RE, "hook run id")
    request_hash = _require_string(
        hook["request_sha256"], SHA256_RE, "request hash")
    _require_string(hook["idempotency_key_sha256"], SHA256_RE,
                    "idempotency key hash")
    if hook["completion_status"] != "ok":
        raise KimiClawEvidenceError("hook lacks successful completion")
    _require_true(hook["terminal_completed"], "terminal completion")
    if type(hook["wrong_token_status"]) is not int or hook["wrong_token_status"] not in (401, 403):
        raise KimiClawEvidenceError("wrong-token proof is missing")
    if hook["replay_run_id"] != run_id or hook["replay_request_sha256"] != request_hash:
        raise KimiClawEvidenceError("replay is not idempotently bound")

    if github["observer"] != GITHUB_OBSERVER:
        raise KimiClawEvidenceError("GitHub snapshot is not API evidence")
    if github["repository"] != expectation.repository:
        raise KimiClawEvidenceError("GitHub repository mismatch")
    if github["base_sha"] != expectation.base_sha:
        raise KimiClawEvidenceError("GitHub base SHA mismatch")
    head_sha = _require_string(github["head_sha"], SHA40_RE, "head SHA")
    if github["commit_sha"] != head_sha:
        raise KimiClawEvidenceError("commit is not the PR head")
    if type(github["pull_request_number"]) is not int or github["pull_request_number"] <= 0:
        raise KimiClawEvidenceError("invalid pull request number")
    _require_true(github["draft"], "draft pull request")
    if github["merged"] is not False:
        raise KimiClawEvidenceError("pilot pull request must be unmerged")
    if github["changed_files"] != [expectation.allowed_path]:
        raise KimiClawEvidenceError("changed files exceed the allowlist")
    if github["hook_run_id"] != run_id or github["request_sha256"] != request_hash:
        raise KimiClawEvidenceError("GitHub artifact is not bound to the hook")

    if hook["restart_action"] != RESTART_ACTION or hook["restart_head_sha"] != head_sha:
        raise KimiClawEvidenceError("restart was not reconciled through GitHub")
    if offline["hook_run_id"] != run_id:
        raise KimiClawEvidenceError("offline proof is not bound to the hook")
    observer_run_id = _require_string(
        offline["observer_run_id"], RUN_ID_RE, "offline observer run id")
    _require_true(offline["computer_offline"], "computer offline")
    _require_true(offline["browser_offline"], "browser offline")

    if cost["currency"] != "SEK" or cost["task_id"] != expectation.task_id or cost["run_id"] != run_id:
        raise KimiClawEvidenceError("cost is not bound to the run")
    _require_true(cost["measured"], "actual cost")
    actual_sek = cost["actual_sek"]
    if (not isinstance(actual_sek, str) or
            not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.[0-9]{1,4})?", actual_sek)):
        raise KimiClawEvidenceError("invalid actual cost")

    return VerifiedLiveEvidence(
        task_id=expectation.task_id,
        run_id=run_id,
        request_sha256=request_hash,
        commit_sha=head_sha,
        pull_request_number=github["pull_request_number"],
        observer_run_id=observer_run_id,
        cost_sek=actual_sek,
    )
