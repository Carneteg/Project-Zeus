"""Read-only GitHub evidence for Cockpit. Publishing never merges or answers yes.

The existing sync calls this module. Database RPC 272 owns reconciliation and
deduplication. PR text and hidden status blocks cannot establish review/approval.
"""
from __future__ import annotations

import datetime as dt
import json
import os
import re
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from merge_vakt import c_traffar, merge_identity
import kvalitet

REPO = "Carneteg/Project-Zeus"
ROOT = "https://api.github.com/repos/" + REPO
WEB = "https://github.com/" + REPO
GEMINI_ID = 176961590
REQUIRED = (
    "Kontrakt, Sites, databas och worker",
    "Kommandobryggans klienttester",
    "Växeln (Edge Function)",
    "Migrationer och självtester (Postgres 16 med Supabase-stubbar)",
)
SHA = re.compile(r"^[0-9a-f]{40}$")
HIGH = re.compile(r"(?:/(?:high|critical)-priority\.svg|\[P[01]\]|severity\s*[:=]\s*(?:high|critical))", re.I)


class DatabaseNotReady(RuntimeError):
    """Only the new RPC is absent; the old work snapshot can still be synced."""


def pages(url, token, get, field=None):
    rows = []
    sep = "&" if "?" in url else "?"
    for page in range(1, 21):
        value = get(f"{url}{sep}per_page=100&page={page}", token)
        batch = value.get(field) if field and isinstance(value, dict) else value
        if not isinstance(batch, list) or not all(isinstance(x, dict) for x in batch):
            raise ValueError("Ofullständig GitHub-lista")
        rows.extend(batch)
        if len(batch) < 100:
            return rows
    raise ValueError("GitHub-listan är för stor; inget tomt läge antas")


def ci(runs, head):
    latest = {}
    for run in runs:
        if run.get("head_sha") != head or run.get("name") not in REQUIRED:
            continue
        name = run["name"]
        if name not in latest or int(run.get("id", 0)) > int(latest[name].get("id", 0)):
            latest[name] = run
    if any(r.get("conclusion") in ("failure", "timed_out", "cancelled", "action_required") for r in latest.values()):
        return "rod"
    if len(latest) != len(REQUIRED):
        return "okand"
    if any(r.get("status") != "completed" for r in latest.values()):
        return "kor"
    return "gron" if all(r.get("conclusion") == "success" for r in latest.values()) else "okand"


def review(reviews, comments, head):
    # Optional review is still evidence of concrete faults, whatever provider
    # raised them. An unavailable reviewer cannot erase another provider's high.
    # REST cannot prove resolution of an old inline finding. A new commit must
    # not silently clear it now that a fresh AI review is no longer mandatory.
    current = [r for r in reviews if r.get('state') != 'DISMISSED']
    ids_all = {r.get('id') for r in current}
    findings = any(r.get('state') == 'CHANGES_REQUESTED' or HIGH.search(r.get('body') or '') for r in current)
    findings |= any(c.get('pull_request_review_id') in ids_all and HIGH.search(c.get('body') or '') for c in comments)
    matching = [r for r in reviews if r.get("commit_id") == head
                and r.get("user", {}).get("id") == GEMINI_ID
                and r.get("user", {}).get("login") == "gemini-code-assist[bot]"
                and r.get("state") in ("COMMENTED", "APPROVED", "CHANGES_REQUESTED")]
    if findings and not matching:
        return 'fynd', None
    if not matching:
        return "saknas", None
    last = max(matching, key=lambda r: int(r.get("id", 0)))
    # REST does not prove that a finding has been resolved. Retain every high on
    # this exact head, including an earlier review; a new commit needs new review.
    ids = {r.get("id") for r in matching}
    high = findings or any(r.get("state") == "CHANGES_REQUESTED" or HIGH.search(r.get("body") or "") for r in matching)
    high |= any(c.get("pull_request_review_id") in ids and HIGH.search(c.get("body") or "")
                for c in comments)
    link = last.get("html_url")
    if not isinstance(link, str) or not link.startswith(WEB + "/pull/"):
        return "okand", None
    return ("fynd" if high else "klar"), link


def agarfraga_utan_kvalitet_ok(item, kvalitet_giltig):
    """316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; 2026-11-15: "Följ Codex", docs/zeus/KVALITET.md):
    en PR som kräver ägaren (C-listad eller kritisk) får bli en ägarfråga före det fullständiga kvalitetsbeviset,
    när kvalitetsbedömningen uttryckligen saknar blockerande fynd (blockerande_fynd is False; saknas den: ingen
    fråga). Det gäller bara frågan: ägarens ja ersätter aldrig kvalitetsbeviset, och mergen godtas först med
    kvalitet.giltig på exakt head (kritisk: isolerad_provning och rollback True). Granskningen (fynd) prövas för sig.
    Samma villkor som zeus_cockpit_rapportera_272 efter 316."""
    if kvalitet_giltig:
        return True
    q = item.get('kvalitet')
    return item.get('agare_kravs') is True and isinstance(q, dict) and q.get('blockerande_fynd') is False


def evidence(pr, runs, token, get, now):
    """Bounded, current-head evidence. Any failed read stays explicitly unknown."""
    nr = int(pr["number"])
    out = {"version": 1, "pr": nr, "head_sha": pr.get("head", {}).get("sha"),
           "rubrik": (pr.get("title") or f"PR #{nr}")[:180],
           "byggare": ("Cursor" if pr.get("head", {}).get("ref", "").startswith("cursor/")
                       else "Kimi" if pr.get("head", {}).get("ref", "").startswith("kimi/")
                       else "Codex" if "codex" in pr.get("head", {}).get("ref", "") else "Zeus"),
           "kontrollerad_at": now.isoformat(), "ci": "okand", "granskning": "okand",
           "granskning_url": None, "agare_kravs": None, "kallor_ok": False,
           "pr_lage": "oppen", "utkast": bool(pr.get("draft")), "merge_sha": None, "merge_identity": None, "merge_ci": "okand", "redo": False,
           "lank": f"{WEB}/pull/{nr}", "ci_url": f"{WEB}/commit/{pr.get('head', {}).get('sha', '')}/checks"}
    try:
        if not SHA.fullmatch(out["head_sha"] or ""):
            raise ValueError("Ogiltig head")
        detail = get(f"{ROOT}/pulls/{nr}", token)
        if detail.get("head", {}).get("sha") != out["head_sha"]:
            raise ValueError("Head ändrades under läsningen")
        files = pages(f"{ROOT}/pulls/{nr}/files", token, get)
        if not files or any(not isinstance(f.get("filename"), str) for f in files):
            raise ValueError("Ändrade filer saknas")
        if detail.get('changed_files') is not None and len(files) != detail['changed_files']:
            raise ValueError('Filinventeringen är ofullständig')
        out["agare_kravs"] = bool(c_traffar(files))
        out["ci"] = ci(runs, out["head_sha"])
        reviews = pages(f"{ROOT}/pulls/{nr}/reviews", token, get)
        comments = pages(f"{ROOT}/pulls/{nr}/comments", token, get)
        out["granskning"], out["granskning_url"] = review(reviews, comments, out["head_sha"])
        out['kvalitet'] = kvalitet.fran_ci(files, runs, out['head_sha'], protected=c_traffar(files),
                                         ci_gron=out['ci'] == 'gron',
                                         blockerande_fynd=out['granskning'] == 'fynd')
        out['agare_kravs'] |= out['kvalitet']['riskklass'] == 'kritisk'
        out["pr_lage"] = "mergad" if detail.get("merged") else "stangd" if detail.get("state") == "closed" else "oppen"
        if out["pr_lage"] == "mergad":
            merge = detail.get("merge_commit_sha")
            out['merge_identity'] = merge_identity(detail, nr, merge)
            if out['merge_identity'] is None:
                raise ValueError("Mergebevis saknar exakt GitHub-identitet eller tid")
            out["merge_sha"] = merge
            out["merge_ci"] = ci(pages(f"{ROOT}/commits/{merge}/check-runs", token, get, "check_runs"), merge)
        out["redo"] = bool(out["pr_lage"] == "oppen" and not detail.get("draft")
                           and detail.get("base", {}).get("ref") == "main"
                           and detail.get("mergeable_state") == "clean"
                           and out["ci"] == "gron" and out["granskning"] != "fynd"
                           and agarfraga_utan_kvalitet_ok(out, kvalitet.giltig(out['kvalitet'], out['head_sha'])))
        # A second read fences the complete evidence set. No stale-head question.
        final = get(f"{ROOT}/pulls/{nr}", token)
        if (final.get("head", {}).get("sha") != out["head_sha"]
                or bool(final.get("merged")) != bool(detail.get("merged"))
                or final.get("state") != detail.get("state")
                or final.get('base', {}).get('ref') != detail.get('base', {}).get('ref')
                or final.get('merge_commit_sha') != detail.get('merge_commit_sha')
                or final.get('merged_at') != detail.get('merged_at')):
            raise ValueError("PR ändrades under kontrollen")
        out["kallor_ok"] = True
    except (ValueError, KeyError, TypeError, OSError):
        out["kallor_ok"] = False
        out["redo"] = False
    return out


def apply_to_row(row, item):
    """The old work view must not call green CI an owner-ready decision."""
    row = dict(row)
    if item is None or not item.get("kallor_ok"):
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Underlaget kunde inte verifieras",
                   nasta="Zeus läser om gransknings- och beslutsunderlaget; okänt är inte noll.")
    elif item["pr_lage"] == "mergad":
        verified = item.get("merge_ci") == "gron"
        row.update(lage="klar" if verified else "vantar", ansvarig="codex",
                   vantar_pa="" if verified else "Verifiering av mergens resultat",
                   nasta="Merge verifierad; drift verifieras separat." if verified else "Mergad kod är inte en verifierad leverans. Zeus kontrollerar resultatet.")
    elif item.get("granskning") == "fynd":
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Blockerande granskningsfynd",
                   nasta="Zeus rättar fynd och verifierar den ändrade kodversionen.")
    elif not agarfraga_utan_kvalitet_ok(item, kvalitet.giltig(item.get('kvalitet'), item.get('head_sha'))):
        row.update(lage='vantar', ansvarig='codex', vantar_pa='Riskbaserad verifiering återstår',
                   nasta='Zeus slutför kvalitetsproven för riskklassen. AI-granskning är frivillig.')
    elif not item.get("redo"):
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Kontroller eller beroenden återstår",
                   nasta="Zeus slutför kontroller och synkar rätt kodversion; inget nytt ägarsvar behövs ännu.")
    else:
        # The DB reconciliation, not a PR body, owns ready/approval/queue state.
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Avstämning mot beslutskön",
                   nasta="Zeus återanvänder giltigt ja eller säkerställer ett konkret beslut med bevis.")
    return row


def rpc(payload):
    url = os.environ["SUPABASE_URL"].rstrip("/") + "/rest/v1/rpc/zeus_cockpit_rapportera_272"
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    req = urllib.request.Request(url, method="POST", data=json.dumps({"p": payload}).encode(),
                                 headers={"apikey": key, "Authorization": "Bearer " + key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            result = json.loads(res.read())
    except urllib.error.HTTPError as exc:
        try:
            detail = json.loads(exc.read(32768))
        except (ValueError, OSError):
            raise exc from None
        if exc.code == 404 and isinstance(detail, dict) and detail.get('code') == 'PGRST202':
            raise DatabaseNotReady('Cockpits rapport-RPC väntar på godkänd migration 272') from None
        raise
    if not isinstance(result, dict) or result.get("head_sha") != payload["head_sha"]:
        raise ValueError("Avstämningen saknar versionsbundet kvitto")
    return result


def tracked_prs():
    """Only already tracked unresolved merges need post-merge verification."""
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    url = os.environ["SUPABASE_URL"].rstrip("/") + "/rest/v1/zeus_arende?select=pr_nummer&kalla=eq.cockpit_arbetslage&status=in.(oppen,pagar)&limit=201"
    req = urllib.request.Request(url, headers={"apikey": key, "Authorization": "Bearer " + key})
    with urllib.request.urlopen(req, timeout=30) as res:
        rows = json.loads(res.read())
    if not isinstance(rows, list) or len(rows) > 200 or any(not isinstance(r.get("pr_nummer"), int) for r in rows):
        raise ValueError("Pågående ärenden kunde inte läsas fullständigt")
    return {r["pr_nummer"] for r in rows}


# Actions-kostnad punkt 6 (2026-11-17): läsningarna görs parallellt så att synken håller sig under en debiterad
# minut. Varje PR läses som förut (samma anrop, samma andra läsning som staket); bara väntan på nätet överlappar.
# Resultatet har samma nycklar i samma ordning som en seriell läsning. 8 samtidiga GET ligger långt under GitHubs
# gränser (100 samtidiga, 900 punkter per minut; en synk gör cirka 300 GET).
PARALLELLA = 8


def parallellt(fn, poster, workers=None):
    """[fn(x) for x in poster], med upp till workers (PARALLELLA) samtidiga anrop. Ett fel kastas som i en loop."""
    poster = list(poster)
    workers = PARALLELLA if workers is None else workers
    if workers <= 1 or len(poster) <= 1:
        return [fn(x) for x in poster]
    with ThreadPoolExecutor(max_workers=min(workers, len(poster))) as pool:
        return list(pool.map(fn, poster))


def collect(prs, checks, token, get, now, tracked=()):
    """Historic unrelated merges are never inferred to be deployments."""
    selected = {int(p["number"]): p for p in prs if p.get("state") == "open" or int(p["number"]) in tracked}
    saknade = sorted(set(tracked) - selected.keys())
    for nr, pr in zip(saknade, parallellt(lambda n: get(f"{ROOT}/pulls/{n}", token), saknade)):
        selected[nr] = pr
    items = list(selected.items())
    bevis = parallellt(lambda np: evidence(np[1], checks.get(np[0], []), token, get, now), items)
    return {nr: b for (nr, _), b in zip(items, bevis)}


def publish(items, send=rpc):
    # No approval or RPC writes in --torr. An uncertain publish fails the sync;
    # the UI then sees stale evidence instead of a fabricated fresh empty queue.
    return {nr: send(item) for nr, item in items.items()}
