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
import traceback
from supabase import create_client

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")


class Cancelled(Exception):
    """GitHub cancelled the job (SIGTERM); the run still ends through zeus_moln_klar."""


def _cancel(signum, frame):
    raise Cancelled()


def task_state(db, task_id):
    """(status, forsok, claimed_by) for the task, or None when it cannot be read."""
    try:
        rows = db.table("agent_tasks").select("status,forsok,claimed_by").eq("id", task_id).execute().data
    except Exception:
        return None
    if not rows:
        return None
    r = rows[0]
    return r.get("status"), r.get("forsok"), r.get("claimed_by")


def never_claimed(before, after):
    """The task is still pending on the same attempt and no executor holds it."""
    return (before is not None and after is not None and after[0] == "pending"
            and after[1] == before[1] and after[2] in (None, ""))


def main():
    korning_id = os.environ.get("ZEUS_KORNING_ID", "").strip()
    run_id = int(os.environ.get("GITHUB_RUN_ID", "0"))
    if not UUID.fullmatch(korning_id) or run_id <= 0:
        print("Invalid korning_id or GitHub run id", file=sys.stderr)
        return 64

    db = create_client(os.environ["SUPABASE_URL"].strip(),
                       os.environ["SUPABASE_SERVICE_ROLE_KEY"].strip())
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
        if code:
            outcome, reason = "misslyckad", "runtime_fel"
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
        if never_claimed(before, task_state(db, task_id)):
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
    try:
        exit_code = main()
    except Exception as exc:
        # The job log is public: an uncaught error shows code lines and its type, never the database's message.
        print("".join(traceback.format_tb(exc.__traceback__)) + type(exc).__name__, file=sys.stderr)
        exit_code = 1
    raise SystemExit(exit_code)
