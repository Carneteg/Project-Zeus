"""L1.0. Läs bara GitHub-metadata. Inga kommentarer, titlar eller användarnamn till registret."""
import datetime as dt
import json
import os
import re
import urllib.request

REPO = "Carneteg/Project-Zeus"
DB = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
DRIFT = "supabase/migrations/DRIFT_JA.json"
# "GODKÄNN EFTER RÄTTNING" är inget godkännande. Rubrikraden "Granskningsrunda 3/3, <vad>: GODKÄNN <sha>" är det (#1787, #1826).
# En rad som räknar upp utlåtandena, eller säger att ett ja saknas eller krävs, är inget ja.
JA = re.compile(r"(?m)^[#*` ]*(?:Granskningsrunda \d+/3\b(?![^\n]*(?:UNDERKÄNN|ÄNDRA|GODKÄNN[^\n]*GODKÄNN))[^\n]*?[:·.)][*` ]*)?"
                r"GODKÄNN\b(?![*` ]*(?:EFTER|saknas|krävs|, GODKÄNN))")
NEJ = re.compile(r"UNDERKÄNN|GODKÄNN[* ]+EFTER")


def request(url, token, body=None):
    req = urllib.request.Request(url, headers={
        "Authorization": "Bearer " + token, "Content-Type": "application/json",
        **({"apikey": token} if body is not None else {})},
        data=None if body is None else json.dumps(body).encode())
    with urllib.request.urlopen(req, timeout=15) as result:
        return json.loads(result.read() or "null")


def rpc(name, **args):
    return request(os.environ["SUPABASE_URL"] + "/rest/v1/rpc/zeus_" + name + "_476",
                   os.environ["SUPABASE_SERVICE_ROLE_KEY"], args)


def pages(path, key=None):
    for page in range(1, 101):
        result = request(f"https://api.github.com/repos/{REPO}/{path}?per_page=100&page={page}",
                         os.environ["GITHUB_TOKEN"])
        rows = result[key] if key else result
        yield from rows
        if len(rows) < 100:
            return
    raise RuntimeError("Ofullständig sidindelning")


def etikett(sha):
    runs = pages(f"commits/{sha}/check-runs", "check_runs")
    red = [r for r in runs if r["conclusion"] not in (None, "success", "skipped", "neutral")]
    if len(red) != 1 or red[0]["name"] != DB or red[0]["conclusion"] != "failure" or red[0]["app"]["slug"] != "github-actions":
        return False
    latest = {}
    for status in pages(f"commits/{sha}/statuses"):
        latest.setdefault(status["context"], status["state"])
    if {"failure", "error"} & set(latest.values()):
        return False
    errors = [a for a in pages(f"check-runs/{red[0]['id']}/annotations") if a["annotation_level"] == "failure"]
    if len(errors) == 2:
        errors = [a for a in errors if a["message"] != "Process completed with exit code 1."]
    return (len(errors) == 1 and errors[0]["title"] == "Databaskedjan väntar på klar-for-merge"
            and errors[0]["message"].startswith("Ändringen kräver databaskedjan"))


def granskning(n, sha):
    comments = list(pages(f"issues/{n}/comments")) + list(pages(f"pulls/{n}/reviews"))
    turns = 0
    approved = False
    senast = False  # senaste utlåtandet, oavsett head: en godkänd ändring som bara har fått en ny head är inget nej
    for row in sorted(comments, key=lambda x: x.get("submitted_at") or x.get("created_at") or ""):
        if row["author_association"] not in ("OWNER", "MEMBER", "COLLABORATOR"):
            continue
        body = (row["body"] or "").strip()
        match = re.match(r"[#* ]*Granskningsrunda (\d+)/3\b", body)
        if match:
            turns = max(turns, int(match[1]))
        if sha in body or row.get("commit_id") == sha:
            if row.get("state") in ("CHANGES_REQUESTED", "DISMISSED") or "ÅTGÄRDA" in body:
                approved = False
            elif JA.search(body):
                approved = True
            elif NEJ.search(body):
                approved = False
        # Vid tvekan inget ja: en ny runda, ett tillbakadraget ja eller en begäran om ägarens beslut nollställer.
        if row.get("state") in ("CHANGES_REQUESTED", "DISMISSED") or re.search(r"ÅTGÄRDA|(?i:beslut behövs)", body):
            senast = False
        elif JA.search(body):
            senast = True
        elif match or NEJ.search(body):
            senast = False
    return turns, approved, senast


def observe(pr, now, prior=None):
    branch = pr["head"]["ref"]
    if (pr["head"]["repo"] or {}).get("full_name") != REPO or "gamble" in branch.lower() or "@" in branch:
        return
    n, sha = pr["number"], pr["head"]["sha"]
    updated = dt.datetime.fromisoformat(pr["updated_at"].replace("Z", "+00:00"))
    turns, approved, senast = granskning(n, sha)
    # Ägarens fråga gäller bara när tre rundor slutade utan godkännande. Är den senaste rundan godkänd men headen ny
    # (till exempel main intagen) är det granskaren som bekräftar den, inte ägaren.
    agarfraga = turns >= 3 and not approved and not senast
    if approved and any(f["filename"] == DRIFT for f in pages(f"pulls/{n}/files")):
        reason = "Invänta Tobias merge av DRIFT_JA"
    elif agarfraga:
        reason = "Beslut behövs efter tre granskningsrundor"
    elif not pr.get("draft", False) and etikett(sha):
        reason = "OM kontrollerar etikettgrinden"
    elif now - updated >= dt.timedelta(hours=24):
        reason = "Följ upp PR utan rörelse"
    else:
        if prior and updated > dt.datetime.fromisoformat(prior["tid"].replace("Z", "+00:00")):
            rpc("avsluta", p_id=prior["id"], p_bevis="sha:" + sha)
        return
    prefix = branch.split("/")[0]
    owner = prefix if prefix in ("codex", "claude", "om") else "om"
    rpc("overlamna", p_nyckel=f"pr:{n}", p_pr=n, p_gren=branch, p_roll=owner, p_steg=reason,
        p_tid=updated.isoformat(), p_frist=(updated + dt.timedelta(hours=24)).isoformat(),
        p_varv=4 if agarfraga else turns)


def main():
    event = os.environ["GITHUB_EVENT_NAME"]
    if event in ("pull_request_target", "workflow_run"):
        rpc("om_puls", p_kalla=event, p_run=int(os.environ["GITHUB_RUN_ID"]))
        return
    report = rpc("morgonrapport")
    if report["larm"]:
        print("::error::Timsvepets hjärtrad saknas eller är minst två timmar gammal")
    now = dt.datetime.now(dt.timezone.utc)
    opened = {p["number"]: p for p in pages("pulls")}
    prior = {item["pr"]: item for item in report["oppna"]}
    for item in report["oppna"]:
        n = item["pr"]
        if n not in opened:
            pr = request(f"https://api.github.com/repos/{REPO}/pulls/{n}", os.environ["GITHUB_TOKEN"])
            if pr["state"] == "closed" and pr["number"] == n:
                rpc("avsluta", p_id=item["id"], p_bevis=f"pr:{n}")
    scan_error = False
    failed = report["larm"]
    for pr in opened.values():
        try:
            observe(pr, now, prior.get(pr["number"]))
        except Exception:
            scan_error = True
            failed = True
            print(f"::error::Kunde inte kontrollera PR {int(pr['number'])}")
    if not scan_error:
        rpc("action_puls")
    if report["action_larm"]:
        print("::error::GitHub-vaktens föregående hjärtrad saknas eller är för gammal (gränsen är tolv timmar, 507)")
        failed = True
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
