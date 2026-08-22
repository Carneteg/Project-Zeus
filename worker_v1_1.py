"""
DesktopAgent worker v1.1 — Supabase transport test.

This worker does NOT import desktop_agent_v1_verified.py. It only proves
the remote control plane: kill switch, atomic claiming, status
transitions, events, and heartbeat. "Execution" is a local print plus a
short sleep, and finished tasks are marked done_test — never completed —
so a transport test can never be mistaken for a real run.

Configuration (environment variables only, never in code):

  SUPABASE_URL                e.g. https://xxxx.supabase.co
  SUPABASE_SERVICE_ROLE_KEY   service-role key; lives only on this PC
  WORKER_NAME                 optional, default: tobias-pc-1

Install:  pip install -r requirements-worker.txt
Run:      python worker_v1_1.py
"""

import os
import random
import sys
import time
from datetime import datetime, timezone

from supabase import create_client


POLL_MIN_SECONDS = 3.0
POLL_MAX_SECONDS = 5.0
DISABLED_IDLE_SECONDS = 10.0
SIMULATED_WORK_SECONDS = 2.0

DEFAULT_WORKER_NAME = "tobias-pc-1"


def now_iso():
    return datetime.now(timezone.utc).isoformat()


def get_client():
    url = os.environ.get("SUPABASE_URL", "").strip()
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()

    if not url or not key:
        print(
            "Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY "
            "environment variable."
        )
        sys.exit(1)

    return create_client(url, key)


def log_db_event(
    client,
    event_type,
    data=None,
    task_id=None,
    worker_id=None
):
    try:
        client.table("agent_events").insert({
            "event_type": event_type,
            "data": data or {},
            "task_id": task_id,
            "worker_id": worker_id,
        }).execute()

    except Exception as e:
        # Event logging must never take the worker down.
        print(f"[warn] failed to log event '{event_type}': {e}")


def register_worker(client, name):
    existing = (
        client.table("agent_workers")
        .select("*")
        .eq("name", name)
        .execute()
    )

    if existing.data:
        return existing.data[0]

    created = (
        client.table("agent_workers")
        .insert({"name": name})
        .execute()
    )

    return created.data[0]


def read_own_row(client, worker_id):
    result = (
        client.table("agent_workers")
        .select("*")
        .eq("id", worker_id)
        .execute()
    )

    if not result.data:
        return None

    return result.data[0]


def heartbeat(client, worker_id):
    client.table("agent_workers").update({
        "last_seen_at": now_iso()
    }).eq("id", worker_id).execute()


def claim_next_task(client, worker_id):
    result = client.rpc(
        "claim_next_task",
        {"p_worker_id": worker_id}
    ).execute()

    if not result.data:
        return None

    return result.data[0]


def set_task_status(client, task_id, fields):
    client.table("agent_tasks").update(
        fields
    ).eq("id", task_id).execute()


def run_task(client, worker_id, task):
    task_id = task["id"]
    goal = task["goal"]

    log_db_event(
        client,
        "task_claimed",
        {"goal": goal},
        task_id=task_id,
        worker_id=worker_id
    )

    set_task_status(client, task_id, {
        "status": "running",
        "started_at": now_iso(),
    })

    log_db_event(
        client,
        "task_started",
        {},
        task_id=task_id,
        worker_id=worker_id
    )

    print()
    print("=" * 60)
    print("CLAIMED TASK:", task_id)
    print("GOAL:", goal)
    print("(v1.1 transport test: printing only, nothing is executed)")
    print("=" * 60)

    try:
        time.sleep(SIMULATED_WORK_SECONDS)

        result_note = (
            "v1.1 transport test: goal printed locally, "
            "no execution performed."
        )

        set_task_status(client, task_id, {
            "status": "done_test",
            "result": result_note,
            "completed_at": now_iso(),
        })

        log_db_event(
            client,
            "task_done_test",
            {"result": result_note},
            task_id=task_id,
            worker_id=worker_id
        )

        print("TASK MARKED done_test")

    except Exception as e:
        set_task_status(client, task_id, {
            "status": "failed",
            "error": str(e),
            "completed_at": now_iso(),
        })

        log_db_event(
            client,
            "task_failed",
            {"error": str(e)},
            task_id=task_id,
            worker_id=worker_id
        )

        print("TASK MARKED failed:", e)


def main():
    name = os.environ.get(
        "WORKER_NAME",
        DEFAULT_WORKER_NAME
    ).strip()

    client = get_client()

    worker = register_worker(client, name)
    worker_id = worker["id"]

    print()
    print("DesktopAgent worker v1.1 (transport test)")
    print("Worker:", name)
    print("Worker id:", worker_id)
    print("Kill switch: agent_workers.enabled")
    print("-" * 50)

    log_db_event(
        client,
        "worker_started",
        {"name": name},
        worker_id=worker_id
    )

    was_disabled = False

    try:
        while True:
            heartbeat(client, worker_id)

            row = read_own_row(client, worker_id)

            if row is None:
                print("Worker row deleted — stopping.")
                return

            if not row["enabled"]:
                if not was_disabled:
                    was_disabled = True
                    print("Kill switch OFF (enabled=false) — idling.")
                    log_db_event(
                        client,
                        "worker_disabled_idle",
                        {},
                        worker_id=worker_id
                    )

                time.sleep(DISABLED_IDLE_SECONDS)
                continue

            if was_disabled:
                was_disabled = False
                print("Kill switch ON again — resuming polling.")
                log_db_event(
                    client,
                    "worker_enabled_resume",
                    {},
                    worker_id=worker_id
                )

            task = claim_next_task(client, worker_id)

            if task is not None:
                run_task(client, worker_id, task)
                continue

            time.sleep(
                random.uniform(
                    POLL_MIN_SECONDS,
                    POLL_MAX_SECONDS
                )
            )

    except KeyboardInterrupt:
        print()
        print("Stopped by user.")

        log_db_event(
            client,
            "worker_stopped",
            {},
            worker_id=worker_id
        )


if __name__ == "__main__":
    main()
