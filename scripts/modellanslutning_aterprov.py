"""Bounded cloud wake-up for connection recovery; all timing and claims live in SQL.

This process never chooses a route, resets a counter, releases a reservation or
declares a connection recovered. The Edge gateway performs its fixed capability
probe and SQL verifies the actual settled receipt. No HTTP request is retried.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request


ORIGIN = "https://zxxxmxrhvhxpvgqebqhb.supabase.co"
REPO = "Carneteg/Project-Zeus"
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
SLUG = re.compile(r"^[a-z0-9][a-z0-9-]{1,39}$")
MAX_CLAIMS = 3
MAX_RESPONSE_BYTES = 131072


class UncertainRequest(Exception):
    """The request may have reached its destination. Never auto-retry it."""


class InvalidConfiguration(Exception):
    """Configuration is rejected before any network access."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def config(env):
    if (env.get("GITHUB_REPOSITORY") != REPO
            or env.get("GITHUB_REF") != "refs/heads/main"
            or env.get("GITHUB_EVENT_NAME") != "workflow_dispatch"
            or env.get("SUPABASE_URL") != ORIGIN
            or not env.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()):
        raise InvalidConfiguration()
    return env["SUPABASE_SERVICE_ROLE_KEY"].strip()


class Zeus:
    def __init__(self, key, opener=None):
        self.headers = {"Authorization": "Bearer " + key, "apikey": key,
                        "Content-Type": "application/json"}
        self.opener = opener or urllib.request.build_opener(NoRedirect())

    def post(self, path, payload):
        # Paths are fixed by this module, never from a returned claim.
        request = urllib.request.Request(ORIGIN + path,
            data=json.dumps(payload, separators=(",", ":")).encode("utf-8"),
            headers=self.headers, method="POST")
        try:
            response = self.opener.open(request, timeout=150)
        except urllib.error.HTTPError as error:
            response = error
        except Exception:
            raise UncertainRequest() from None
        try:
            with response:
                raw = response.read(MAX_RESPONSE_BYTES + 1)
                status = response.code
            if len(raw) > MAX_RESPONSE_BYTES:
                raise ValueError()
            parsed = json.loads(raw) if raw else None
        except Exception:
            raise UncertainRequest() from None
        return status, parsed

    def claim(self):
        status, claim = self.post("/rest/v1/rpc/zeus_modellanslutning_claim", {"p_id": None})
        if status != 200:
            raise UncertainRequest()
        return claim

    def probe(self, claim):
        probe_id = claim["probe_id"]
        return self.post("/functions/v1/vaxel", {
            "contract_version": 2, "workspace": claim["workspace"], "klass": claim["klass"],
            "trace_id": "recovery:" + probe_id, "prompt_version": "connection-probe-v1",
            "exekverare": "connection-recovery", "idempotency_key": claim["idempotency_key"],
            "recovery_probe_id": probe_id,
            # Edge discards this placeholder and uses only its bound SQL claim.
            "request": {"max_tokens": 96, "messages": [{"role": "user", "content": "Synthetic recovery probe"}]},
        })

    def abort_unsent(self, probe_id):
        status, _ = self.post("/rest/v1/rpc/zeus_modellanslutning_avbryt",
            {"p_probe": probe_id, "p_reason": "gateway_rejected_before_transport"})
        if status != 200:
            raise UncertainRequest()


def valid_claim(claim):
    return (isinstance(claim, dict)
        and all(isinstance(claim.get(k), str) and UUID.fullmatch(claim[k])
                for k in ("probe_id", "connection_id", "workspace_id"))
        and isinstance(claim.get("workspace"), str) and SLUG.fullmatch(claim["workspace"])
        and claim.get("klass") in ("klassa", "sammanfatta", "skriva", "koda-liten", "koda-stor", "granska", "las-stor")
        and claim.get("capability") in ("text", "tools")
        and claim.get("idempotency_key") == "connection-probe:" + claim["probe_id"])


def definitely_unsent(status, body):
    # No generic 403/409 inference: those can be provider/reservation outcomes.
    return (isinstance(body, dict) and body.get("anrop_id") is None
            and ((status == 400 and body.get("fel") == "ogiltigt_anrop")
                 or (status == 401 and body.get("fel") == "obehorig")))


def run(zeus):
    summary = {"claimed": 0, "responses": 0, "rejected": 0, "uncertain": 0,
               "empty": False, "runner_cost": "unknown"}
    seen = set()
    for _ in range(MAX_CLAIMS):
        try:
            claim = zeus.claim()
        except Exception:
            summary["uncertain"] += 1
            break
        if claim is None:
            summary["empty"] = True
            break
        if not valid_claim(claim) or claim["probe_id"] in seen:
            summary["uncertain"] += 1
            break
        seen.add(claim["probe_id"])
        summary["claimed"] += 1
        try:
            status, body = zeus.probe(claim)
        except Exception:
            # Even aborting could erase evidence of a live request; leave SQL's
            # durable lease in place for reconciliation, and stop this sweep.
            summary["uncertain"] += 1
            break
        if status == 200:
            summary["responses"] += 1  # Not a declaration of recovered health.
        else:
            summary["rejected"] += 1
            if definitely_unsent(status, body):
                try:
                    zeus.abort_unsent(claim["probe_id"])
                except Exception:
                    summary["uncertain"] += 1
                    break
    return summary


def main(env=None):
    # A standalone cron would bypass the existing runner cost reservation.
    # Entry is exclusively through the bound task in zeus-cloud-run.
    print('{"status":"bound_cloud_task_required"}', file=sys.stderr)
    return 1


def run_bound_task(client, worker_id, task, env=None):
    env = os.environ if env is None else env
    key = config(env)
    task_id = task.get("id")
    run_id = env.get("GITHUB_RUN_ID", "")
    cloud_id = env.get("ZEUS_KORNING_ID", "")
    if (task.get("source") != "modellanslutning_aterprov"
            or any(not isinstance(value, str) or not UUID.fullmatch(value)
                   for value in (task_id, worker_id, cloud_id))
            or not re.fullmatch(r"[1-9][0-9]{0,18}", run_id)
            or task.get("claimed_by") != worker_id
            or task.get("status") not in ("claimed", "running")):
        raise InvalidConfiguration()
    # SQL is authoritative: source text and environment alone confer no right
    # to run. This verifies the protected enqueue binding, task ownership and
    # exact started runner reservation before the first connection claim.
    accepted = client.rpc("zeus_modellanslutning_uppdrag_starta", {
        "p_task": task_id, "p_worker": worker_id, "p_korning": cloud_id,
        "p_github_run_id": int(run_id),
    }).execute().data
    if accepted is not True:
        raise InvalidConfiguration()
    summary = run(Zeus(key))
    summary["runner_cost"] = "zeus_moln_korningar"
    return summary


if __name__ == "__main__":
    raise SystemExit(main())
