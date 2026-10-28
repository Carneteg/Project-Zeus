"""Migration 172 adapter: bind a dispatched run to one database request."""
import os
import re
import subprocess
import sys
import time
from supabase import create_client

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")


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

    env = os.environ.copy()
    env["ZEUS_TARGET_TASK_ID"] = str(started)
    began = time.monotonic()
    outcome = "klar"
    reason = None
    code = 0
    try:
        result = subprocess.run([sys.executable, "cloud_runtime.py"], env=env, check=False)
        code = result.returncode
        if code:
            outcome = "misslyckad"
            reason = "runtime_fel"
    except Exception:
        outcome = "misslyckad"
        reason = "runtime_fel"
        code = 1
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
