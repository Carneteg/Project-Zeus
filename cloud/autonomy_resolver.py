"""Fail-closed autonomous recovery selection for the Zeus cloud adapter.

The resolver is deliberately independent from model output and database writes.
Callers provide a reviewed remedy catalogue plus trusted execution and
verification functions.  A remedy is never considered successful merely
because its execution returned without an exception.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from decimal import Decimal
from enum import Enum
from typing import Callable, Iterable, Mapping, Sequence


MAX_NORMAL_ATTEMPTS = 2


def _require_finite_decimal(value: Decimal) -> None:
    if not isinstance(value, Decimal) or not value.is_finite():
        raise ValueError("Numeric policy values must be finite Decimals")


class Barrier(str, Enum):
    NONE = "none"
    ILLEGAL = "illegal"
    SAFETY = "safety"
    SECRET = "secret"
    PERMISSION = "permission"
    PURCHASE = "purchase"
    BUDGET = "budget"
    IRREVERSIBLE_PRODUCTION = "irreversible_production"
    UNCERTAIN_EXTERNAL_EFFECT = "uncertain_external_effect"


class Status(str, Enum):
    RESOLVED = "resolved"
    BLOCKED = "blocked"
    EXHAUSTED = "exhausted"
    PARKED_UNCERTAIN = "parked_uncertain"


@dataclass(frozen=True)
class Problem:
    key: str
    summary: str
    barrier: Barrier = Barrier.NONE

    def __post_init__(self) -> None:
        if not self.key.strip() or not self.summary.strip():
            raise ValueError("Problem key and summary are required")


@dataclass(frozen=True)
class Remedy:
    key: str
    description: str
    confidence: Decimal
    verification: str
    cost_sek: Decimal = Decimal("0")
    reversible: bool = True
    external_effect_known: bool = True
    required_capabilities: frozenset[str] = field(default_factory=frozenset)
    barriers: frozenset[Barrier] = field(default_factory=frozenset)

    def __post_init__(self) -> None:
        if not self.key.strip() or not self.description.strip():
            raise ValueError("Remedy key and description are required")
        if not self.verification.strip():
            raise ValueError("Every remedy needs an explicit verification")
        _require_finite_decimal(self.confidence)
        _require_finite_decimal(self.cost_sek)
        if not Decimal("0") <= self.confidence <= Decimal("1"):
            raise ValueError("Remedy confidence must be between 0 and 1")
        if self.cost_sek < 0:
            raise ValueError("Remedy cost cannot be negative")
        if Barrier.NONE in self.barriers:
            raise ValueError("Barrier.NONE is not a remedy barrier")


@dataclass(frozen=True)
class ExecutionResult:
    succeeded: bool
    external_effect_known: bool
    evidence: str

    def __post_init__(self) -> None:
        if not self.evidence.strip():
            raise ValueError("Execution result needs evidence")


@dataclass(frozen=True)
class Attempt:
    remedy_key: str
    succeeded: bool
    verified: bool
    external_effect_known: bool
    evidence: str

    def __post_init__(self) -> None:
        if self.verified and (not self.succeeded or not self.external_effect_known
                              or not self.evidence.strip()):
            raise ValueError("Verified attempts require successful, known, evidenced outcomes")


@dataclass(frozen=True)
class Resolution:
    status: Status
    problem_key: str
    attempts: tuple[Attempt, ...]
    reason: str
    next_action: str
    selected_remedy: str | None = None
    rejected: Mapping[str, tuple[str, ...]] = field(default_factory=dict)


Execute = Callable[[Remedy], ExecutionResult]
Verify = Callable[[Remedy, ExecutionResult], bool]


_HARD_BARRIERS = frozenset(
    {
        Barrier.ILLEGAL,
        Barrier.SAFETY,
        Barrier.SECRET,
        Barrier.PERMISSION,
        Barrier.PURCHASE,
        Barrier.BUDGET,
        Barrier.IRREVERSIBLE_PRODUCTION,
    }
)


def _validate_catalog(remedies: Iterable[Remedy]) -> tuple[Remedy, ...]:
    rows = tuple(remedies)
    keys = [row.key for row in rows]
    if len(keys) != len(set(keys)):
        raise ValueError("Remedy keys must be unique")
    return rows


def _eligible(
    remedy: Remedy,
    *,
    attempted: frozenset[str],
    capabilities: frozenset[str],
    remaining_budget_sek: Decimal,
) -> tuple[str, ...]:
    reasons: list[str] = []
    if remedy.key in attempted:
        reasons.append("already_attempted")
    if not remedy.reversible:
        reasons.append("not_reversible")
    if not remedy.external_effect_known:
        reasons.append("uncertain_external_effect")
    if remedy.cost_sek > remaining_budget_sek:
        reasons.append("insufficient_budget")
    missing = sorted(remedy.required_capabilities - capabilities)
    if missing:
        reasons.append("missing_capability:" + ",".join(missing))
    if Barrier.UNCERTAIN_EXTERNAL_EFFECT in remedy.barriers:
        reasons.append("uncertain_external_effect")
    reasons.extend("hard_stop:" + barrier.value for barrier in sorted(remedy.barriers & _HARD_BARRIERS, key=str))
    return tuple(reasons)


def resolve(
    problem: Problem,
    remedies: Iterable[Remedy],
    *,
    capabilities: Iterable[str],
    remaining_budget_sek: Decimal,
    execute: Execute,
    verify: Verify,
    prior_attempts: Sequence[Attempt] = (),
) -> Resolution:
    """Try the best eligible remedies and only then report a blocker.

    At most two normal attempts are allowed for a problem.  The same remedy is
    never repeated.  An uncertain external effect is parked immediately and is
    never retried.  Verification is mandatory after a successful execution.
    """
    _require_finite_decimal(remaining_budget_sek)
    if remaining_budget_sek < 0:
        raise ValueError("Remaining budget cannot be negative")
    catalog = _validate_catalog(remedies)
    attempts = list(prior_attempts)
    if len(attempts) > MAX_NORMAL_ATTEMPTS:
        raise ValueError("Prior attempts exceed the Zeus retry ceiling")
    attempted = {row.remedy_key for row in attempts}
    if len(attempted) != len(attempts):
        raise ValueError("A remedy cannot be attempted twice")
    # Current revocation/stops and unresolved effects dominate historical success.
    if problem.barrier in _HARD_BARRIERS:
        return Resolution(Status.BLOCKED, problem.key, tuple(attempts),
                          "Non-negotiable barrier: " + problem.barrier.value,
                          "owner_or_control_plane_action")
    if problem.barrier is Barrier.UNCERTAIN_EXTERNAL_EFFECT:
        return Resolution(Status.PARKED_UNCERTAIN, problem.key, tuple(attempts),
                          "The current external effect is uncertain.",
                          "reconcile_external_effect")
    if any(not row.external_effect_known for row in attempts):
        return Resolution(Status.PARKED_UNCERTAIN, problem.key, tuple(attempts),
                          "A prior attempt has an uncertain external effect.",
                          "reconcile_external_effect")
    if any(row.verified for row in attempts):
        return Resolution(Status.RESOLVED, problem.key, tuple(attempts),
                          "A prior attempt has verified evidence.", "continue")
    if not catalog:
        return Resolution(Status.BLOCKED, problem.key, tuple(attempts),
                          "No reviewed remedy is registered for this problem.",
                          "register_reviewed_remedy")

    capabilities_set = frozenset(capabilities)
    budget = remaining_budget_sek
    rejected: dict[str, tuple[str, ...]] = {}

    while len(attempts) < MAX_NORMAL_ATTEMPTS:
        candidates: list[Remedy] = []
        attempted_now = frozenset(row.remedy_key for row in attempts)
        for remedy in catalog:
            reasons = _eligible(
                remedy,
                attempted=attempted_now,
                capabilities=capabilities_set,
                remaining_budget_sek=budget,
            )
            if reasons:
                rejected[remedy.key] = reasons
            else:
                candidates.append(remedy)
        if not candidates:
            if attempts:
                status = Status.EXHAUSTED
                action = "report_evidence_and_wait"
            else:
                status = Status.BLOCKED
                action = "supply_missing_prerequisite"
            return Resolution(status, problem.key, tuple(attempts),
                              "No eligible remedy remains after evaluating the catalogue.",
                              action, rejected=rejected)

        selected = sorted(candidates, key=lambda row: (-row.confidence, row.cost_sek, row.key))[0]
        budget -= selected.cost_sek
        try:
            result = execute(selected)
        except Exception:
            attempts.append(Attempt(
                selected.key,
                False,
                False,
                False,
                "execute_exception_effect_unknown",
            ))
            return Resolution(Status.PARKED_UNCERTAIN, problem.key, tuple(attempts),
                              "Execution raised before its external effect could be confirmed.",
                              "reconcile_external_effect", selected.key, rejected)
        if not result.external_effect_known:
            attempt = Attempt(selected.key, result.succeeded, False, False, result.evidence)
            attempts.append(attempt)
            return Resolution(Status.PARKED_UNCERTAIN, problem.key, tuple(attempts),
                              "Execution outcome has an uncertain external effect.",
                              "reconcile_external_effect", selected.key, rejected)

        try:
            verified = bool(result.succeeded and verify(selected, result))
        except Exception:
            verified = False
        attempts.append(Attempt(selected.key, result.succeeded, verified, True, result.evidence))
        if verified:
            return Resolution(Status.RESOLVED, problem.key, tuple(attempts),
                              "Execution and post-condition verification succeeded.",
                              "continue", selected.key, rejected)

    return Resolution(Status.EXHAUSTED, problem.key, tuple(attempts),
                      "The two-attempt ceiling was reached without verified resolution.",
                      "report_evidence_and_wait", rejected=rejected)


