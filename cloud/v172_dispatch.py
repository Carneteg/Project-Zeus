"""Migration 172 adapter: bind a dispatched run to one database request.

docs/cloud/KOKOPPLAD-START.md: zeus_moln_start before claim; claim exactly the returned task;
zeus_moln_klar in finally. A run whose task was never claimed ends as ('avbruten', 'ej_claimad')
so the task is requested again for the same attempt instead of being stranded.
"""
import os
import re
import signal
import subprocess
import sys
import time
from supabase import create_client

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")


class Cancelled(Exception):
    """GitHub cancelled the job (SIGTERM); the run still ends through zeus_moln_klar."""


def _cancel(signum, frame):
    raise Cancelled()


def task_state(db, task_id):
    """Task state and bounded failure evidence, or None when it cannot be read."""
    try:
        rows = (
            db.table("agent_tasks")
            .select("status,forsok,claimed_by,error,result")
            .eq("id", task_id)
            .execute()
            .data
        )
    except Exception:
        return None
    if not rows:
        return None
    r = rows[0]
    return {
        "status": r.get("status"),
        "forsok": r.get("forsok"),
        "claimed_by": r.get("claimed_by"),
        "error": str(r.get("error") or "")[:4000],
        "result": str(r.get("result") or "")[:4000],
    }


def typed_reason(state, code=0):
    """Stable, non-secret reason for Cockpit; never return provider text."""
    if not state:
        return "runtime_fel"
    evidence = (state.get("error", "") + "\n" + state.get("result", "")).lower()
    if "ingen_modell" in evidence:
        return "ingen_kompatibel_modell"
    if "underlag_otillgangligt" in evidence or (
        "agenten blev inte godkänd i verifieringen" in evidence
        and any(x in evidence for x in ("repo_lista", "diffen kunde inte läsas", "underlag"))
    ):
        return "underlag_otillgangligt"
    if "agenten blev inte godkänd i verifieringen" in evidence:
        return "verifiering_underkand"
    if "leverantor_fel" in evidence:
        return "leverantor_fel"
    if state.get("status") == "cancelled" and "avbrottskontroll" in evidence:
        return "avbrottskontroll_fel"
    return "runtime_fel"


def never_claimed(before, after):
    """The task is still pending on the same attempt and no executor holds it."""
    return (
        before is not None
        and after is not None
        and after.get("status") == "pending"
        and after.get("forsok") == before.get("forsok")
        and after.get("claimed_by") in (None, "")
    )


def main():
    korning_id = os.environ.get("ZEUS_KORNING_ID", "").strip()
    run_id = int(os.environ.get("GITHUB_RUN_ID", "0"))
    if not UUID.fullmatch(korning_id) or run_id <= 0:
        print("Invalid korning_id or GitHub run id", file=sys.stderr)
        return 64

    db = create_client(
        os.environ["SUPABASE_URL"].strip(),
        os.environ["SUPABASE_SERVICE_ROLE_KEY"].strip(),
    )
    started = db.rpc("zeus_moln_start", {
        "p_korning": korning_id,
        "p_github_run_id": run_id,
    }).execute().data
    if not started:
        print("Run was stopped before claim")
        return 0

    task_id = str(started)
    before = task_state(db, task_id)
    env = os.environ.copy()
    env["ZEUS_TARGET_TASK_ID"] = task_id
    began = time.monotonic()
    outcome, reason, code = "klar", None, 0
    signal.signal(signal.SIGTERM, _cancel)
    child = None
    try:
        child = subprocess.Popen([sys.executable, "cloud_runtime.py"], env=env)
        code = child.wait()
        after = task_state(db, task_id)
        if code:
            outcome, reason = "misslyckad", typed_reason(after, code)
        elif after and after.get("status") == "failed":
            outcome, reason = "misslyckad", typed_reason(after, code)
        elif after and after.get("status") == "cancelled":
            outcome, reason = "avbruten", typed_reason(after, code)
        elif not after or (
            after.get("status") != "completed" and not never_claimed(before, after)
        ):
            # Exit 0 utan ett färdigt uppdrag är inget leveransbevis.
            outcome, reason, code = "misslyckad", "runtime_fel", 1
    except Cancelled:
        outcome, reason, code = "avbruten", "avbruten", 130
        if child is not None and child.poll() is None:
            child.terminate()
            try:
                child.wait(timeout=20)
            except Exception:
                child.kill()
    except Exception:
        outcome, reason, code = "misslyckad", "runtime_fel", 1
    finally:
        after = task_state(db, task_id)
        if never_claimed(before, after):
            outcome, reason = "avbruten", "ej_claimad"
        seconds = max(0, min(86400, int(time.monotonic() - began)))
        db.rpc("zeus_moln_klar", {
            "p_korning": korning_id,
            "p_utfall": outcome,
            "p_sekunder": seconds,
            "p_orsak": reason,
        }).execute()
    return code


if __name__ == "__main__":
    raise SystemExit(main())
