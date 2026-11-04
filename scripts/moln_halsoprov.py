"""Trusted cloud health receipt. Never imports the worker or claims business work.

Only the reviewed main workflow may run this script. The database supplies the
receipt time, so delayed runs cannot backfill missing evidence. No automatic retry.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import urllib.request

REPO = "Carneteg/Project-Zeus"
API = "https://api.github.com/repos/" + REPO + "/branches/main"
RPC = "https://zxxxmxrhvhxpvgqebqhb.supabase.co/rest/v1/rpc/zeus_moln_halsa_rapportera"
SHA = re.compile(r"[0-9a-f]{40}\Z")
UUID = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\Z")
POSITIVE = re.compile(r"[1-9][0-9]{0,15}\Z")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise RuntimeError("health transport refused redirect")


def request(url, headers, body=None):
    if url not in (API, RPC):
        raise ValueError("health origin refused")
    raw = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=raw, headers=headers)
    with urllib.request.build_opener(NoRedirect()).open(req, timeout=20) as response:
        if response.status != 200:
            raise RuntimeError("health transport failed")
        data = response.read(65537)
        if len(data) > 65536:
            raise RuntimeError("health response too large")
        return json.loads(data.decode("utf-8"))


def checkout_head(root):
    return subprocess.check_output(
        ["git", "rev-parse", "--verify", "HEAD"], cwd=root,
        text=True, stderr=subprocess.DEVNULL, timeout=10,
    ).strip()


def run(root, env, transport=request, head=checkout_head):
    # Validate all uncredentialed context before either external transport.
    if (env.get("ZEUS_HEALTHCHECK_ENABLED") != "true"
            or env.get("GITHUB_REPOSITORY") != REPO
            or env.get("GITHUB_REF") != "refs/heads/main"
            or env.get("GITHUB_EVENT_NAME") not in ("schedule", "workflow_dispatch")):
        raise ValueError("health workflow context refused")
    sha = env.get("GITHUB_SHA", "")
    korning = env.get("ZEUS_KORNING_ID", "")
    run_id, attempt = env.get("GITHUB_RUN_ID", ""), env.get("GITHUB_RUN_ATTEMPT", "")
    if (not SHA.fullmatch(sha) or not UUID.fullmatch(korning) or not POSITIVE.fullmatch(run_id)
            or not POSITIVE.fullmatch(attempt)
            or int(run_id) > 9007199254740991 or int(attempt) > 2147483647
            or head(root) != sha):
        raise ValueError("health identity refused")
    github_token = env.get("GITHUB_TOKEN")
    db_token = env.get("SUPABASE_SERVICE_ROLE_KEY")
    if not github_token or not db_token:
        raise ValueError("health credentials unavailable")
    current = transport(API, {
        "Authorization": "Bearer " + github_token,
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "zeus-healthcheck",
    })
    if not isinstance(current, dict) or current.get("commit", {}).get("sha") != sha:
        raise ValueError("health checkout is not current main")
    receipt = transport(RPC, {
        "Authorization": "Bearer " + db_token, "apikey": db_token,
        "Content-Type": "application/json", "User-Agent": "zeus-healthcheck",
    }, {"p_run_id": int(run_id), "p_attempt": int(attempt), "p_commit": sha, "p_korning": korning})
    if (not isinstance(receipt, dict) or receipt.get("run_id") != int(run_id)
            or receipt.get("attempt") != int(attempt) or receipt.get("commit") != sha
            or receipt.get("korning") != korning
            or not isinstance(receipt.get("recorded_at"), str)):
        raise RuntimeError("health receipt unverified")
    return {"run_id": int(run_id), "attempt": int(attempt), "commit": sha}


def main():
    try:
        proof = run(Path(__file__).resolve().parents[1], os.environ)
    except Exception:
        # Transport exceptions can contain Authorization headers or response data.
        print("Cloud health check failed; no business work was claimed.", file=sys.stderr)
        return 1
    print(json.dumps(proof, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
