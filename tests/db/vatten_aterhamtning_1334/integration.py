"""One real worker run against its normal Edge handler and a disposable PG16 database."""

import argparse
import contextlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from collections import Counter
from unittest.mock import patch

import jwt
from postgrest import SyncPostgrestClient

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("ZEUS_1334_ROOT", HERE.parents[2])).resolve()
if (ROOT / ".env").exists():
    raise RuntimeError("Använd en separat källkopia utan .env för den lokala workern.")
sys.path[:0] = [str(ROOT), str(ROOT / "tests")]
from tests.db.g0_repokvitto_worker import LocalGitHub, REPO_ORG, worker
from cloud import repo_las


def run(args, **kwargs):
    proc = subprocess.run(args, text=True, capture_output=True, **kwargs)
    if proc.returncode:
        raise RuntimeError(proc.stderr or proc.stdout)
    return proc.stdout.strip()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("rest_port", type=int)
    ap.add_argument("directory", type=Path)
    ap.add_argument("--lage", choices=["baslinje", "kandidat"], required=True)
    args = ap.parse_args()
    out = args.directory.resolve()
    out.mkdir(parents=True, exist_ok=True)
    github = LocalGitHub(out / "git")
    github.directory.mkdir()
    github.git("init", "--quiet", "--initial-branch=main")
    github.git("config", "user.email", "vatten@example.invalid")
    github.git("config", "user.name", "Vattenprov 1334")
    (github.directory / "README.md").write_text(
        "Tre badplatser med vattenstånd, badtemperatur, ort, källa, mättid och felvisning.\n"
    )
    github.git("add", "README.md")
    github.git("commit", "--quiet", "-m", "Lokal källrevision för vattenprojektet")
    psql = ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-d", "zeus_selftest_water1334"]
    result = run([*psql, "-v", "sha=" + github.head(), "-f", str(HERE / "seed.sql")])
    fixture = json.loads(result.splitlines()[-1])
    github.repo = REPO_ORG + "/" + fixture["slug"]
    task_id = fixture["task"]
    worker_id = fixture["worker"]
    project = fixture["project"]
    token = jwt.encode(
        {"role": "service_role", "exp": int(time.time()) + 1800},
        "only-for-1334-local-database-role-testing",
        algorithm="HS256",
    )
    trace = out / "transport.jsonl"
    edge = subprocess.Popen(
        [
            "node",
            "--v8-pool-size=1",
            str(HERE / "edge.mjs"),
            str(args.rest_port),
            token,
            str(trace),
            str(ROOT),
        ],
        text=True,
        stdout=subprocess.PIPE,
        env={"PATH": os.environ["PATH"], "UV_THREADPOOL_SIZE": "1"},
    )
    try:
        edge_port = int(edge.stdout.readline().strip())
        client = SyncPostgrestClient(
            "http://127.0.0.1:" + str(args.rest_port),
            headers={"Authorization": "Bearer " + token},
        )
        # The only replacement in the worker is the GitHub App transport. Git, the reader and receipt are real.
        original = repo_las.oppna

        def local_repo(org, slug, *creds, **kw):
            assert (org, slug) == (REPO_ORG, fixture["slug"])
            return original(
                org, slug, "", "", request=github, token_fn=lambda: "lokalt-prov", **kw
            )

        runtime = {
            "SUPABASE_URL": f"http://127.0.0.1:{edge_port}",
            "SUPABASE_SERVICE_ROLE_KEY": token,
            "WORKER_NAME": "vatten1334",
            "NO_PROXY": "*",
            "HOME": str(out),
            "PATH": os.environ["PATH"],
        }
        with patch.dict(os.environ, runtime, clear=True), patch.object(
            repo_las, "oppna", local_repo
        ), contextlib.chdir(out):
            location = client.rpc(
                "claim_specific_task_ws",
                {
                    "p_worker_id": worker_id,
                    "p_workspaces": ["zeus"],
                    "p_task_id": task_id,
                },
            ).execute()
            assert (
                len(location.data) == 1 and location.data[0]["id"] == task_id
            ), location.data
            worker.run_task(client, worker_id, location.data[0], 60)
        state = json.loads(
            run(
                [
                    *psql,
                    "-v",
                    "p=" + project,
                    "-v",
                    "t=" + task_id,
                    "-f",
                    str(HERE / "utfall.sql"),
                ]
            ).splitlines()[-1]
        )
        state["source"] = run(["git", "-C", str(ROOT), "rev-parse", "HEAD"])
        state["project"] = project
        state["initial_owner_questions"] = fixture["owner_questions"]
        state["task"] = task_id
        state["source_repo"] = {"repo": github.repo, "sha": github.head()}
        wire = [json.loads(line) for line in trace.read_text().splitlines()]
        state["calls"] = [
            {
                "task": item["worker"]["task_id"],
                "trace": item["worker"]["trace_id"],
                "model": item["provider"]["model"],
            }
            for item in wire
            if item["kind"] == "provider"
        ]
        state["responses"] = [
            {
                "trace": item["trace"],
                "status": item["status"],
                "model": item["result"].get("model"),
                "id": item["result"].get("anrop_id"),
                "skipped": item["result"].get("hoppade", []),
            }
            for item in wire
            if item["kind"] == "response"
        ]
        (out / "result.json").write_text(
            json.dumps(state, ensure_ascii=False, indent=2) + "\n"
        )
        verify(state, args.lage)
        print(
            f"{args.lage}: {len(state['calls'])} leverantörsanrop. Ägare {state['incident']['ansvarig']}. Resultat {out/'result.json'}."
        )
    finally:
        edge.terminate()
        edge.wait(timeout=10)


def verify(result, mode):
    read = result["repo_read"]
    assert read["task_id"] == result["task"] and read["project_id"] == result["project"]
    assert (read["repo"], read["sha"]) == (
        result["source_repo"]["repo"],
        result["source_repo"]["sha"],
    )
    assert read["status"] == "ok" and "README.md" in read["lasta"], read
    calls, responses, journal = result["calls"], result["responses"], result["journal"]
    paid = {r["id"]: r for r in journal if r["status"] == "klar"}
    # Each external response claiming success must have the corresponding persisted payment and actual request.
    for response in responses:
        if response["status"] == 200:
            row = paid[response["id"]]
            assert (
                row["trace"] == response["trace"]
                and row["model"] == response["model"]
                and row["cost"] > 0
            ), row
            assert any(
                c["trace"] == row["trace"] and c["model"] == row["model"] for c in calls
            ), row
    assert len(calls) >= 5 and [r["status"] for r in responses[:5]] == [200] * 5
    assert (
        result["actual_rejections"] == 0
    ), "ett verkligt formatavslag uppstod under kvotförsöket"
    if mode == "baslinje":
        assert result["status"] == "failed" and result["technical_error"] is True
        assert (
            len(calls) == 5 and len(responses) == 6 and responses[-1]["status"] == 409
        ), responses
        assert len(paid) == 5 and sum(row["cost"] for row in paid.values()) == 2.09
        labels = Counter(
            row["reason"]
            for row in journal
            if row["status"] == "hoppad" and row["trace"] == responses[-1]["trace"]
        )
        assert labels == {"policy": 6, "kvot": 1}, labels
        assert (
            result["decision"]["nekad"] is True
            and result["decision"]["tillats"] is False
        )
        assert (
            result["incident"]["ansvarig"] == "claude"
            and result["incident"]["status"] == "oppen"
        )
        assert (
            result["inquiries"] == []
            and result["plans"] == []
            and result["orders"] == []
        ), result
    else:
        # This fixture has NO role-approved standby. A correct implementation should produce an observable wait.
        issue = result["incident"]
        assert (
            issue and issue["ansvarig"] == "zeus"
        ), f"Tekniskt stopp lämnades till {issue}"
        assert (
            issue["status"] in ("oppen", "pagar")
            and result["orders"] == []
            and result["plans"] == []
        )
        assert result["owner_questions"] == result["initial_owner_questions"]


if __name__ == "__main__":
    main()
