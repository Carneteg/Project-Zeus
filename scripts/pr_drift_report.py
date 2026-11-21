#!/usr/bin/env python3
"""Publish one scoped readback receipt; never run PR code or contact the database."""
import datetime as dt
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import stat
import sys
import urllib.error
import urllib.parse
import urllib.request
import zipfile

REPO = "Carneteg/Project-Zeus"
REPO_ID = 1342799409
WORKFLOW_ID = 410961396
WORKFLOW_PATH = ".github/workflows/zeus-readback.yml"
API = "https://api.github.com/repos/" + REPO
MARKER = "<!-- zeus-pr-drift-report:v1 -->"
SHA = re.compile(r"[a-f0-9]{40}\Z")
UUID = re.compile(r"[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}\Z")
UTC = dt.timezone.utc
MAX_ZIP = 512000
MAX_JSON = 256000
STAGES = {"forvillkor", "handelse", "lasunderlag", "pr_lista", "pr_lasning", "kommentarlista",
          "kallomkontroll", "headomkontroll", "kommentarskrivning"}
STAGE = "forvillkor"


class Invalid(ValueError):
    """Fixed-message error: never print tokens, response bodies or signed URLs."""


class HTTPFailure(Invalid):
    def __init__(self, status, permissions=None):
        self.status = status if type(status) is int and 400 <= status <= 599 else 0
        # Emit only closed labels, never the untrusted header. Comma means AND,
        # semicolon separates alternative permission sets in GitHub's header.
        rules = {"pull_requests=write": "pr_write",
                 "issues=write": "issues_write",
                 "issues=write,pull_requests=write": "issues_and_pr_write",
                 "pull_requests=write,issues=write": "issues_and_pr_write",
                 "issues=write;pull_requests=write": "issues_or_pr_write",
                 "pull_requests=write;issues=write": "issues_or_pr_write"}
        rule = re.sub(r"[ \t]", "", permissions.lower()) if (
            type(permissions) is str and len(permissions) <= 200
            and "\r" not in permissions and "\n" not in permissions) else ""
        self.permission_hint = rules.get(rule, "unknown")
        super().__init__("GitHub-anropet misslyckades")


def require(condition):
    if not condition:
        raise Invalid("Kontrollen av rapportunderlaget misslyckades")


def stage(value):
    global STAGE
    require(value in STAGES)
    STAGE = value


def positive(value):
    require(type(value) is int and value > 0)
    return value


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result)
        result[key] = value
    return result


def decode(data):
    def invalid_constant(_):
        raise Invalid("Ogiltigt JSON-tal")
    return json.loads(data, object_pairs_hook=unique, parse_constant=invalid_constant)


def timestamp(value):
    require(isinstance(value, str) and len(value) <= 40)
    parsed = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    require(parsed.tzinfo is not None)
    return parsed.astimezone(UTC)


def stamp(value):
    return value.astimezone(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class GitHub:
    def __init__(self, token):
        require(isinstance(token, str) and bool(token))
        self.token = token
        self.opener = urllib.request.build_opener(NoRedirect())

    def request(self, path, method="GET", body=None, archive=False):
        require(path.startswith("/") and not path.startswith("//"))
        headers = {"Authorization": "Bearer " + self.token,
                   "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"}
        data = None if body is None else json.dumps(body).encode()
        if data is not None:
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(API + path, data=data, headers=headers, method=method)
        try:
            response = self.opener.open(request, timeout=30)
        except urllib.error.HTTPError as exc:
            try:
                if not archive or exc.code != 302:
                    raise HTTPFailure(exc.code, exc.headers.get("X-Accepted-GitHub-Permissions")
                                      if exc.headers is not None else None) from None
                # Location is issued by GitHub. Follow once with NO Authorization header.
                url = exc.headers.get("Location", "")
                parsed = urllib.parse.urlsplit(url)
                require(parsed.scheme == "https" and parsed.hostname is not None
                        and parsed.username is None and parsed.password is None
                        and parsed.port is None and not parsed.fragment
                        and any(parsed.hostname.endswith(suffix) for suffix in
                                (".blob.core.windows.net", ".actions.githubusercontent.com")))
            finally:
                # Release the unread error body; later GC warnings can expose its message.
                exc.close()
            response = self.opener.open(urllib.request.Request(url), timeout=30)
        limit = MAX_ZIP if archive else 4_000_000
        with response:
            require(response.status == 200 or (not archive and response.status == 201))
            result = response.read(limit + 1)
        require(len(result) <= limit)
        return result if archive else decode(result)

    def pages(self, path):
        # Construct pagination ourselves; never follow a response-controlled URL.
        result = []
        separator = "&" if "?" in path else "?"
        for page in range(1, 101):
            batch = self.request(f"{path}{separator}per_page=100&page={page}")
            require(isinstance(batch, list))
            result.extend(batch)
            if len(batch) < 100:
                return result
        raise Invalid("För många GitHub-sidor")


def trusted_run(run):
    require(isinstance(run, dict))
    positive(run.get("id"))
    positive(run.get("run_attempt"))
    require(run.get("workflow_id") == WORKFLOW_ID and run.get("path") == WORKFLOW_PATH
            and run.get("event") == "workflow_dispatch" and run.get("head_branch") == "main"
            and isinstance(run.get("head_sha"), str) and SHA.fullmatch(run["head_sha"]))
    for key in ("repository", "head_repository"):
        repo = run.get(key)
        require(isinstance(repo, dict)
                and repo.get("id") == REPO_ID and repo.get("full_name") == REPO)
    timestamp(run.get("run_started_at"))
    return run


def latest_run(api):
    # Latest REQUEST (creation order), not a rerun of an older request. No success filter.
    data = api.request(f"/actions/workflows/{WORKFLOW_ID}/runs?branch=main&event=workflow_dispatch&per_page=1")
    require(isinstance(data, dict) and isinstance(data.get("workflow_runs"), list))
    runs = data["workflow_runs"]
    return trusted_run(runs[0]) if runs else None


def validate_schema(value, schema):
    """The receipt schema's small fixed subset; unsupported keywords fail closed."""
    supported = {"type", "const", "properties", "required", "additionalProperties",
                 "maxItems", "items", "minimum", "pattern"}
    require(set(schema) <= supported)
    if "const" in schema:
        require(type(value) is type(schema["const"]) and value == schema["const"])
    if "type" in schema:
        types = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        match = {"object": type(value) is dict, "array": type(value) is list,
                 "string": type(value) is str, "null": value is None,
                 "boolean": type(value) is bool, "integer": type(value) is int,
                 "number": type(value) in (int, float)}
        require(all(t in match for t in types) and any(match[t] for t in types))
    if type(value) in (int, float):
        require(math.isfinite(value) and abs(value) <= 1e12)
        if "minimum" in schema:
            require(value >= schema["minimum"])
    if isinstance(value, str):
        require(len(value) <= 10000)
        if "pattern" in schema:
            require(re.fullmatch(schema["pattern"], value))
    if isinstance(value, dict):
        props = schema.get("properties", {})
        require(set(schema.get("required", [])) <= set(value))
        if schema.get("additionalProperties") is False:
            require(set(value) <= set(props))
        for key, item in value.items():
            require(key in props)
            validate_schema(item, props[key])
    if isinstance(value, list):
        require(len(value) <= schema.get("maxItems", 0))
        for item in value:
            validate_schema(item, schema["items"])


def read_receipt(api, run, now):
    data = api.request(f"/actions/runs/{run['id']}/artifacts?per_page=100")
    require(type(data.get("total_count")) is int and data["total_count"] <= 100)
    items = [a for a in data.get("artifacts", [])
             if a.get("name") == f"zeus-kontrollkvitto-{run['id']}"]
    require(len(items) == 1)
    artifact = items[0]
    positive(artifact.get("id"))
    require(artifact.get("expired") is False and type(artifact.get("size_in_bytes")) is int
            and 0 < artifact["size_in_bytes"] <= MAX_ZIP
            and re.fullmatch(r"sha256:[a-f0-9]{64}", artifact.get("digest", ""))
            and isinstance(artifact.get("workflow_run"), dict)
            and artifact["workflow_run"].get("id") == run["id"]
            and artifact["workflow_run"].get("head_sha") == run["head_sha"]
            and artifact["workflow_run"].get("repository_id") == REPO_ID
            and artifact["workflow_run"].get("head_repository_id") == REPO_ID)
    # Reruns can retain a previous attempt's artifact; accept only current attempt time.
    started = timestamp(run["run_started_at"])
    require(started <= timestamp(artifact.get("created_at")) <= now + dt.timedelta(minutes=5))
    archive = api.request(f"/actions/artifacts/{artifact['id']}/zip", archive=True)
    require(len(archive) <= MAX_ZIP and hashlib.sha256(archive).hexdigest() == artifact["digest"][7:])
    with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
        infos = zipped.infolist()
        require(len(infos) == 1)
        info = infos[0]
        require(info.filename == "zeus-kontrollkvitto.json" and not info.is_dir()
                and not info.flag_bits & 1 and not stat.S_ISLNK(info.external_attr >> 16)
                and 0 < info.file_size <= MAX_JSON)
        with zipped.open(info) as member:
            raw = member.read(MAX_JSON + 1)
        require(len(raw) <= MAX_JSON)
    envelope = decode(raw)
    require(type(envelope) is dict and set(envelope) == {"receipt", "verified_by"}
            and envelope["verified_by"] == {"kind": "github_oidc", "run_id": str(run["id"]),
                                            "sha": run["head_sha"]})
    receipt = envelope["receipt"]
    schema = json.loads((Path(__file__).resolve().parents[1] /
                         "supabase/functions/drift-lasare/schemas/receipt.schema.json").read_text())
    validate_schema(receipt, schema)
    snapshot = timestamp(receipt["snapshot_at"])
    require(started - dt.timedelta(seconds=30) <= snapshot <= now + dt.timedelta(minutes=5))
    accounting = receipt["accounting"]
    require(accounting["call_count"] == len(receipt["calls"])
            and accounting["uncertain_calls"] <= accounting["call_count"])
    require(not accounting["settled"] or (accounting["uncertain_calls"] == 0
            and accounting["reserved_sek"] == 0 and accounting["booked_sek"] is not None))
    return receipt


def source_report(api, now):
    run = latest_run(api)
    if run is None:
        return None, None, "Ingen läsning finns. Driftläget är okänt."
    if run.get("status") != "completed":
        return run, None, "Senast beställda läsning är inte klar. Driftläget är okänt."
    if run.get("conclusion") != "success":
        return run, None, "Senast beställda läsning misslyckades eller avbröts. Driftläget är okänt."
    try:
        return run, read_receipt(api, run, now), None
    except (Invalid, ValueError, KeyError, TypeError, OverflowError, zipfile.BadZipFile,
            RuntimeError, OSError):
        return run, None, "Kvittot från senast beställda läsning saknas eller kunde inte verifieras. Driftläget är okänt."


def target(pr):
    if not isinstance(pr, dict):
        return False
    base, head = pr.get("base"), pr.get("head")
    if not (isinstance(base, dict) and isinstance(head, dict)):
        return False
    repo = base.get("repo")
    return (isinstance(repo, dict) and pr.get("state") == "open"
            and base.get("ref") == "main" and repo.get("id") == REPO_ID
            and repo.get("full_name") == REPO
            and isinstance(head.get("sha"), str)
            and bool(SHA.fullmatch(head["sha"])))


def money(value):
    return "okänd" if value is None else f"{value:.4f} SEK"


# Fixed labels only: receipt strings are untrusted and are never copied to a comment.
TASK_STATES = {
    "pending": ("Väntar", "unfinished"),
    "claimed": ("Tilldelat", "unfinished"),
    "running": ("Pågår", "unfinished"),
    "waiting_approval": ("Väntar på beslut", "unfinished"),
    "completed": ("Klart", "completed"),
    "failed": ("Misslyckat", "failed"),
    "cancelled": ("Avbrutet", "cancelled"),
}


def task_outcomes(receipt):
    tasks = receipt["tasks"]
    ids = [task["id"] for task in tasks]
    if len(set(ids)) != len(ids):
        return "Okänt", "Okänt"
    root = [task for task in tasks if task["id"] == receipt["task_id"]]
    label = TASK_STATES.get(root[0]["status"], ("Okänt", "unknown"))[0] if len(root) == 1 else "Okänt"
    counts = {key: 0 for key in ("completed", "failed", "cancelled", "unfinished", "unknown")}
    for task in tasks:
        counts[TASK_STATES.get(task["status"], ("Okänt", "unknown"))[1]] += 1
    summary = " / ".join(str(counts[key]) for key in counts)
    return label, summary


def render(pr, run, receipt, message, now):
    head = pr["head"]["sha"]
    run_id = run["id"] if run else 0
    attempt = run["run_attempt"] if run else 0
    lines = [MARKER, f"<!-- source:{run_id}:{attempt} -->", "### Zeus driftrapport — avgränsat läskvitto", "",
             f"PR-head vid publicering: `{head}`.",
             "Rapporten gäller ett befintligt uppdrag i databasen. Den verifierar varken PR-koden eller hela Zeus drift och är inget ACK.", ""]
    if message:
        lines.append(message)
    if run:
        lines += [f"Läsning: [körning {run_id}, försök {attempt}](https://github.com/{REPO}/actions/runs/{run_id}/attempts/{attempt}).",
                  f"Läsarens main-version: `{run['head_sha']}`."]
    if receipt:
        snapshot = timestamp(receipt["snapshot_at"])
        until = snapshot + dt.timedelta(hours=1)
        lines += [f"Snapshot: **{stamp(snapshot)}**. Färskhetsgräns: **{stamp(until)}** (UTC).",
                  "**Inaktuellt underlag vid publicering.**" if now > until else
                  "Underlaget räknas som inaktuellt efter färskhetsgränsen ovan, även om kommentaren inte uppdaterats.",
                  f"Uppdrag: `{receipt['task_id']}`.", "", "| Mätvärde för uppdraget | Värde |", "| --- | --- |",
                  f"| Uppgifter / försök / anrop / körningar i kvittot | {len(receipt['tasks'])} / {len(receipt['attempts'])} / {len(receipt['calls'])} / {len(receipt['runs'])} |"]
        outcome, chain = task_outcomes(receipt)
        lines += [f"| Uppdragets registrerade status | {outcome} |",
                  f"| Kedjan: klara / misslyckade / avbrutna / ej avslutade / okända | {chain} |"]
        a = receipt["accounting"]
        lines += [f"| Bokfört | {money(a['booked_sek'])} |",
                  f"| Reserverat | {money(a['reserved_sek'])} |",
                  f"| Osäkra anrop / samtliga anrop | {a['uncertain_calls']} / {a['call_count']} |",
                  f"| Bokföring slutreglerad | {'ja' if a['settled'] else 'nej'} |"]
    lines += ["", "Kedjans utfall beskriver uppgifter i kvittot, inte antalet öppna driftfel.", "", "Endast fasta statusetiketter och antal visas. Råa statusfält, modellnamn, orsaker, prompter, resultat och nycklar publiceras inte.",
              "Gemini Code Assist kan läsa denna kommentar. Publiceraren lämnar inga nycklar, DB-anrop eller skrivrättigheter till kod/databas till granskaren.",
              "Geminis separata GitHub-app har ägargodkänd läsrätt till kod/metadata och skrivrätt till issues/PR för granskningssvar."]
    return "\n".join(lines) + "\n"


def fingerprint(run):
    return None if run is None else (run["id"], run["run_attempt"], run["status"], run["conclusion"])


def owned_comment(comment):
    user = comment.get("user")
    body = comment.get("body")
    return (isinstance(user, dict) and isinstance(body, str)
            and body.startswith(MARKER + "\n") and user.get("id") == 41898282
            and user.get("login") == "github-actions[bot]" and user.get("type") == "Bot")


MAX_EVENT = 4_000_000
SKIP = object()


def event_pr(path):
    """The pull_request_target event's own PR number, SKIP, or a fixed-label failure.

    Never falls back to every open PR: an unreadable event stops this run (fail-closed).
    """
    stage("handelse")
    require(isinstance(path, str) and bool(path))
    try:
        with open(path, "rb") as handle:
            raw = handle.read(MAX_EVENT + 1)
    except OSError:
        raise Invalid("Händelsefilen kunde inte läsas") from None
    require(len(raw) <= MAX_EVENT)
    try:
        event = decode(raw)
    except (ValueError, RecursionError):
        raise Invalid("Händelsefilen är inte giltig JSON") from None
    require(type(event) is dict)
    pr = event.get("pull_request")
    require(type(pr) is dict)
    number = positive(pr.get("number"))
    base = pr.get("base")
    require(type(base) is dict and base.get("ref") == "main")
    changes = event.get("changes")
    # Title/body edits do not affect the report; "base" is present only when it changed.
    if event.get("action") == "edited" and type(changes) is dict and "base" not in changes:
        return SKIP
    return number


def publish(api, now, only=None):
    """Publish on every open main PR, or only on PR `only` (pull_request_target).

    Coalesced pull_request_target runs (the shared concurrency group keeps only the
    newest pending run) can therefore miss a PR until the next workflow_run receipt
    run, a workflow_dispatch, or the next event on that PR repairs it.
    """
    stage("lasunderlag")
    run, receipt, message = source_report(api, now)
    count = 0
    stage("pr_lista")
    items = [{"number": positive(only)}] if only is not None else api.pages("/pulls?state=open&base=main")
    for item in items:
        number = positive(item.get("number"))
        stage("pr_lasning")
        pr = api.request(f"/pulls/{number}")
        if not target(pr):
            continue
        body = render(pr, run, receipt, message, now)
        stage("kommentarlista")
        comments = api.pages(f"/issues/{number}/comments")
        owned = [c for c in comments if owned_comment(c)]
        require(len(owned) <= 1)
        if owned:
            prior = re.search(r"<!-- source:(\d+):(\d+) -->", owned[0]["body"])
            prior_version = tuple(map(int, prior.groups())) if prior is not None else (0, 0)
            current = (run["id"], run["run_attempt"]) if run else (0, 0)
            # Removed run history is an explicit UNKNOWN state, not an older receipt.
            if run is not None and prior_version > current:
                continue  # Preserve newer evidence; this PR must not block unrelated PRs.
        # Recheck metadata immediately before mutation. All triggers share concurrency.
        stage("kallomkontroll")
        require(fingerprint(latest_run(api)) == fingerprint(run))
        stage("headomkontroll")
        fresh = api.request(f"/pulls/{number}")
        if not target(fresh) or fresh["head"]["sha"] != pr["head"]["sha"]:
            continue  # The new head's synchronize event (or the next full run) repairs this PR.
        if owned:
            if owned[0]["body"] == body:
                continue
            comment_id = positive(owned[0].get("id"))
            stage("kommentarskrivning")
            api.request(f"/issues/comments/{comment_id}", "PATCH", {"body": body})
        else:
            stage("kommentarskrivning")
            api.request(f"/issues/{number}/comments", "POST", {"body": body})
        count += 1
    return count


def main():
    stage("forvillkor")
    require(os.environ.get("GITHUB_REPOSITORY") == REPO
            and os.environ.get("GITHUB_REF") == "refs/heads/main"
            and os.environ.get("GITHUB_EVENT_NAME") in
            ("pull_request_target", "workflow_run", "workflow_dispatch"))
    only = None
    if os.environ["GITHUB_EVENT_NAME"] == "pull_request_target":
        # Only this event's PR; workflow_run/workflow_dispatch still repair all open PRs.
        only = event_pr(os.environ.get("GITHUB_EVENT_PATH"))
        if only is SKIP:
            print("Driftrapporten hoppades över: bara titel eller text ändrades.")
            return
    count = publish(GitHub(os.environ.get("ZEUS_REPORT_GITHUB_TOKEN")), dt.datetime.now(UTC), only)
    print(f"Driftrapport publicerad på {count} PR.")


def entrypoint():
    try:
        main()
        return 0
    except Exception as exc:
        # No raw exception: it could contain Authorization, a signed URL or free DB text.
        category = {Invalid: "kontroll", HTTPFailure: "http", urllib.error.URLError: "transport",
                    TimeoutError: "timeout", ValueError: "format", KeyError: "format",
                    TypeError: "format"}.get(type(exc), "internt")
        safe_stage = STAGE if STAGE in STAGES else "forvillkor"
        http = (f"; http_status={exc.status}; permission_hint={exc.permission_hint}"
                if type(exc) is HTTPFailure else "")
        print(f"Driftrapporten kunde inte publiceras säkert. Steg={safe_stage}; kategori={category}{http}.",
              file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(entrypoint())

