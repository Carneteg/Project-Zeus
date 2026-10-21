"""Pure learning decisions for the cloud coordinator; no execution or credentials.

Outputs are proposals. The existing worker/control plane must authorize,
reserve budget, persist checkpoints and execute research or deployment.
"""
from dataclasses import dataclass
from decimal import Decimal
import re


HASH = re.compile(r"[0-9a-f]{64}")
FORBIDDEN = frozenset({"permissions", "budget", "secrets", "safety", "mandate"})


def money(value):
    amount = Decimal(str(value))
    if not amount.is_finite() or amount < 0:
        raise ValueError("invalid cost")
    return amount


@dataclass(frozen=True)
class LearningTask:
    task_id: str
    project_id: str
    requirement_hash: str
    question: str
    baseline_hash: str
    candidate_hash: str
    metric: str
    min_gain: float
    max_cost_sek: str
    max_attempts: int = 2

    def __post_init__(self):
        if not all(isinstance(v, str) and v.strip() for v in (
            self.task_id, self.project_id, self.question, self.metric,
        )):
            raise ValueError("missing task identity or question")
        if not all(HASH.fullmatch(v) for v in (
            self.requirement_hash, self.baseline_hash, self.candidate_hash,
        )):
            raise ValueError("invalid artifact identity")
        if self.baseline_hash == self.candidate_hash:
            raise ValueError("candidate must differ from baseline")
        import math
        if not math.isfinite(self.min_gain) or self.min_gain <= 0:
            raise ValueError("gain threshold must be positive")
        if type(self.max_attempts) is not int or not 1 <= self.max_attempts <= 3:
            raise ValueError("attempt limit must be 1..3")
        money(self.max_cost_sek)


def research_request(task, *, available_sek, attempt):
    """Prepare a question for a registered research port, never an arbitrary URL."""
    if type(attempt) is not int or not 1 <= attempt <= task.max_attempts:
        raise ValueError("attempt limit reached")
    if money(available_sek) < money(task.max_cost_sek):
        return {"status": "blocked_budget", "task_id": task.task_id}
    return {
        "status": "research_requested",
        "task_id": task.task_id,
        "project_id": task.project_id,
        "requirement_hash": task.requirement_hash,
        "query": task.question,
        "attempt": attempt,
        "max_cost_sek": str(money(task.max_cost_sek)),
        "content_trust": "untrusted_evidence",
        "execution_authorized": False,
    }


def assess(task, *, requirement_hash, baseline_hash, candidate_hash,
           baseline_score, candidate_score, sources, tests_passed,
           reviewer, author, actual_cost_sek, changed_controls=()):
    """Evaluate higher-is-better scores; never promote or install a candidate."""
    import math
    if (requirement_hash, baseline_hash, candidate_hash) != (
        task.requirement_hash, task.baseline_hash, task.candidate_hash,
    ):
        raise ValueError("evaluation belongs to different artifacts")
    if not all(math.isfinite(v) for v in (baseline_score, candidate_score)):
        raise ValueError("invalid measured score")
    if money(actual_cost_sek) > money(task.max_cost_sek):
        return {"status": "rejected_cost", "execution_authorized": False}
    # Sources are references to trusted-store records, not web content or prompts.
    valid_sources = all(
        isinstance(s, dict)
        and set(s) == {"evidence_id", "content_hash"}
        and isinstance(s["evidence_id"], str) and s["evidence_id"].strip()
        and isinstance(s["content_hash"], str)
        and HASH.fullmatch(s["content_hash"])
        for s in sources
    )
    if not sources or not valid_sources:
        status = "needs_evidence"
    elif changed_controls:
        status = "blocked_control_change"
    elif tests_passed is not True:
        status = "rejected_tests"
    elif not reviewer or not author or reviewer == author:
        status = "needs_independent_review"
    elif candidate_score - baseline_score < task.min_gain:
        status = "rejected_no_gain"
    else:
        status = "ready_for_review"
    return {
        "task_id": task.task_id,
        "status": status,
        "metric": task.metric,
        "gain": candidate_score - baseline_score,
        "candidate_hash": task.candidate_hash,
        "execution_authorized": False,
    }
