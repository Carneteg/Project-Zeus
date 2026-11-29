"""Händelser i koden (361): skickar en GitHub-händelse till zeus_kodhandelse_registrera.

Tobias 2026-11-25: "ja händelseloggen" (docs/zeus/AGARBESLUT.md). Körs av .github/workflows/zeus-kodhandelser.yml,
alltid från main och aldrig med PR:ens kod:
- pull_request_target (opened, closed, reopened, synchronize) mot main: händelsen oppnad, stangd, mergad,
  oppnad_igen eller uppdaterad. Händelsens id är pr:<run_id>; en omkörning av samma körning ger ingen ny rad.
- workflow_run (requested) för "Zeus kodhändelser push", som körs vid varje push till en gren: händelsen pushad.
  Uppgifterna kommer ur workflow_run i GitHubs händelse, aldrig ur grenens utdata. Id: push:<workflow_run.id>.

Vems grenen är avgörs av uppdragsraden i docs/zeus/RESERVATIONER.json eller docs/zeus/reservationer/uppdrag/ på main (byggare och reserv för exakt den
grenen; saknar main raden läses grenens egen fil i head-commiten som data, se med_grenens_rad) och annars av
prefixet, som databasen räknar fram (AGARBESLUT 2026-11-25, regeln i #1062). Vem som gjorde det: GitHub-kontot
(aktor), appen om händelsen gjordes genom en GitHub-app (via_app) och, när det går att avgöra, parten (aktor_part):
appen eller ett bot-konto, annars head-commitens författare (Cursor Agent) eller dess släprader (Co-Authored-By:
Claude, Claude-Session, Cursor, Codex). Pekar commiten på fler än en part (en squashad merge från main) är parten okänd. Går parten inte att avgöra är den okänd (null); parterna arbetar ofta från ägarens konto,
så kontot ensamt säger inget.

Finns RPC:n inte (361 inte i drift) avslutas skriptet utan fel. Nycklarna loggas aldrig; ett fel skriver bara HTTP-status
och databasens felkod.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROT = Path(__file__).resolve().parents[1]
PARTER = ("claude", "codex", "cursor", "kimi")
PR_HANDELSE = {"opened": "oppnad", "reopened": "oppnad_igen", "synchronize": "uppdaterad"}
PUSH_WORKFLOW = "Zeus kodhändelser push"
SHA = re.compile(r"^[0-9a-f]{40}$")
REPO = re.compile(r"^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$")
APP = re.compile(r"^[a-z0-9][a-z0-9-]{0,99}$")
CLAUDE_SLAP = re.compile(r"^(co-authored-by:\s*claude\b|claude-session:)", re.I | re.M)
CODEX_SLAP = re.compile(r"^co-authored-by:\s*(codex|chatgpt)\b", re.I | re.M)
CURSOR_SLAP = re.compile(r"^co-authored-by:\s*cursor\b", re.I | re.M)
CURSOR_EPOST = "cursoragent@cursor.com"
MAX_HANDELSESIDOR = 5
# En fil per ny uppdragsrad (Tobias 2026-11-29), utöver huvudfilen. Högst så många nya radfiler läses per händelse.
RADKATALOG = "docs/zeus/reservationer/uppdrag"
RADFIL = re.compile(r"^[A-Za-z0-9._-]{1,200}\.json$")  # samma som RADFILNAMN i scripts/reservationer.py
MAX_RADFILER = 5


def part_ur_namn(namn):
    """Parten ur en app eller ett bot-konto: cursor, claude, codex eller chatgpt i namnet. Flera eller ingen: None."""
    n = (namn or "").lower()
    traff = {p for p, ord_ in (("cursor", ("cursor",)), ("claude", ("claude", "anthropic")),
                                ("codex", ("codex", "chatgpt", "openai"))) if any(o in n for o in ord_)}
    return traff.pop() if len(traff) == 1 else None


def app_ur_konto(anvandare):
    """Ett bot-konto (typ Bot, login slutar på [bot]) är en GitHub-app: appens namn utan [bot]."""
    if not isinstance(anvandare, dict) or anvandare.get("type") != "Bot":
        return None
    namn = str(anvandare.get("login") or "").lower()
    namn = namn[:-5] if namn.endswith("[bot]") else namn
    return namn if APP.match(namn) else None


def part_ur_commit(commit):
    """Parten ur head-commiten: författaren Cursor Agent, eller släprader från exakt en part. Annars None.
    commit är GitHubs commit-objekt (author.email/name och message), som i workflow_run.head_commit eller commit i
    /commits/{sha}."""
    if not isinstance(commit, dict):
        return None
    forfattare = commit.get("author")
    forfattare = forfattare if isinstance(forfattare, dict) else {}
    epost = str(forfattare.get("email") or "").lower()
    namn = str(forfattare.get("name") or "").lower()
    meddelande = str(commit.get("message") or "")
    traff = set()
    if epost == CURSOR_EPOST or namn == "cursor agent" or CURSOR_SLAP.search(meddelande):
        traff.add("cursor")
    if CLAUDE_SLAP.search(meddelande):
        traff.add("claude")
    if CODEX_SLAP.search(meddelande):
        traff.add("codex")
    return traff.pop() if len(traff) == 1 else None


def uppdrag_for_gren(reservationer, gren):
    """Byggare och reserv ur den senaste uppdragsraden med exakt den grenen; (None, None) utan rad."""
    if not gren or not isinstance(reservationer, dict):
        return None, None
    rader = [u for u in reservationer.get("uppdrag") or [] if isinstance(u, dict) and u.get("gren") == gren]
    if not rader:
        return None, None
    rad = rader[-1]
    byggare = rad.get("byggare") if rad.get("byggare") in PARTER else None
    reserv = rad.get("reserv") if rad.get("reserv") in PARTER else None
    return byggare, reserv


def prefixpart(gren):
    """Parten ur grenens prefix, som zeus_kodhandelse_prefixpart i 361."""
    m = re.match(r"^(claude|codex|cursor|kimi)/.", gren or "")
    return m.group(1) if m else None


def med_grenens_rad(reservationer, fran_grenen, gren):
    """Uppdragsraden ur grenens egen RESERVATIONER.json (läst som data ur head-commiten) när main saknar en rad för
    grenen, till exempel innan uppdragets PR är mergad. Grenens fil styrs av grenen, så en rad därifrån godtas bara
    när byggaren är grenens prefixpart: den kan lägga till reserven men aldrig flytta grenen till en annan part.
    main:s rad går alltid före."""
    if uppdrag_for_gren(reservationer, gren) != (None, None):
        return reservationer
    byggare, reserv = uppdrag_for_gren(fran_grenen, gren)
    if byggare is None or byggare != prefixpart(gren):
        return reservationer
    bas = dict(reservationer) if isinstance(reservationer, dict) else {}
    bas["uppdrag"] = list(bas.get("uppdrag") or []) + [{"gren": gren, "byggare": byggare, "reserv": reserv}]
    return bas


def via_app_ur_handelser(handelser, typ, aktor):
    """Appen som gjorde den senaste händelsen av typen (closed, reopened) av aktören, ur /issues/{n}/events."""
    for h in reversed(handelser or []):
        if not isinstance(h, dict) or h.get("event") != typ:
            continue
        aktoren = h.get("actor")
        if not isinstance(aktoren, dict) or (aktoren.get("login") or "") != aktor:
            continue
        app = h.get("performed_via_github_app")
        app = app if isinstance(app, dict) else {}
        slug = str(app.get("slug") or "").lower()
        return slug if APP.match(slug) else None
    return None


def _grund(repo, aktor, gren, head_repo=None):
    if not REPO.match(repo or ""):
        raise ValueError("ogiltigt repo")
    if not aktor:
        raise ValueError("aktör saknas")
    rad = {"repo": repo, "aktor": aktor[:100], "gren": gren[:255] if gren else None}
    if head_repo is not None and head_repo.lower() != repo.lower():
        # En PR från en fork räknas aldrig som en part (RESERVATIONER.json, regler).
        rad["gren"] = None
    return rad


def rad_ur_pr(handelse, run_id, reservationer=None, commit=None, via_app=None):
    """Raden för en pull_request_target-händelse. commit: head-commiten (för oppnad och uppdaterad)."""
    pr = handelse.get("pull_request") or {}
    action = handelse.get("action")
    if action == "closed":
        typ = "mergad" if pr.get("merged") else "stangd"
        tid = pr.get("merged_at") if pr.get("merged") else pr.get("closed_at")
    elif action in PR_HANDELSE:
        typ = PR_HANDELSE[action]
        tid = pr.get("created_at") if action == "opened" else pr.get("updated_at")
    else:
        return None
    head = pr.get("head") or {}
    avsandare = handelse.get("sender") or {}
    repo = (handelse.get("repository") or {}).get("full_name") or ""
    rad = _grund(repo, avsandare.get("login") or "", head.get("ref"), (head.get("repo") or {}).get("full_name") or "")
    app = via_app or app_ur_konto(avsandare)
    sha = head.get("sha") or ""
    aktor_part = part_ur_namn(app) if app else None
    if aktor_part is None and typ in ("oppnad", "uppdaterad"):
        aktor_part = part_ur_commit(commit)
    byggare, reserv = uppdrag_for_gren(reservationer, rad["gren"])
    rad.update({
        "github_id": "pr:%d" % int(run_id), "tid": tid, "pr": int(pr["number"]), "handelse": typ,
        "aktor_part": aktor_part, "via_app": app, "head_sha": sha if SHA.match(sha) else None,
        "uppdrag_part": byggare, "uppdrag_reserv": reserv,
    })
    return rad


def rad_ur_push(handelse, reservationer=None):
    """Raden för en push, ur workflow_run-händelsen för push-workflowet. Annat än en push: None."""
    wr = handelse.get("workflow_run") or {}
    if wr.get("event") != "push" or wr.get("name") != PUSH_WORKFLOW:
        return None
    aktor = wr.get("triggering_actor") or wr.get("actor") or {}
    repo = (wr.get("repository") or handelse.get("repository") or {}).get("full_name") or ""
    head_repo = (wr.get("head_repository") or {}).get("full_name") or repo
    rad = _grund(repo, aktor.get("login") or "", wr.get("head_branch"), head_repo)
    app = app_ur_konto(aktor)
    aktor_part = part_ur_namn(app) if app else part_ur_commit(wr.get("head_commit"))
    prs = [p.get("number") for p in wr.get("pull_requests") or [] if isinstance(p, dict) and isinstance(p.get("number"), int)]
    sha = wr.get("head_sha") or ""
    byggare, reserv = uppdrag_for_gren(reservationer, rad["gren"])
    rad.update({
        "github_id": "push:%d" % int(wr["id"]), "tid": wr.get("created_at"), "pr": prs[0] if len(prs) == 1 else None,
        "handelse": "pushad", "aktor_part": aktor_part, "via_app": app, "head_sha": sha if SHA.match(sha) else None,
        "uppdrag_part": byggare, "uppdrag_reserv": reserv,
    })
    return rad


# ------------------------------------------------------------------------------------------------ nätverk

def _req(url, method="GET", headers=None, body=None):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, None


def _github(token, repo, sokvag):
    h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
         "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-kodhandelser"}
    return _req("https://api.github.com/repos/" + repo + sokvag, headers=h)


def hamta_commit(token, repo, sha):
    if not token or not SHA.match(sha or ""):
        return None
    code, c = _github(token, repo, "/commits/" + sha)
    return (c or {}).get("commit") if code == 200 and isinstance(c, dict) else None


def hamta_via_app(token, repo, nummer, typ, aktor):
    if not token:
        return None
    handelser = []
    for sida in range(1, MAX_HANDELSESIDOR + 1):
        code, svar = _github(token, repo, "/issues/%d/events?per_page=100&page=%d" % (nummer, sida))
        if code != 200 or not isinstance(svar, list):
            break
        handelser.extend(svar)
        if len(svar) < 100:
            break
    return via_app_ur_handelser(handelser, typ, aktor)


def hamta_reservationer(token, repo, sha, kanda=None):
    """Reservationerna i en commit, via contents-API:t och bara som JSON-data; None om inget gick att läsa.

    Huvudfilen RESERVATIONER.json plus de uppdragsrader i docs/zeus/reservationer/uppdrag/ som inte redan finns på
    main (kanda: filnamnen i main:s katalog). Ett anrop för huvudfilen, ett för katalogens lista och högst
    MAX_RADFILER för nya radfiler: grenens egen rad är en ny fil, och main:s rader läses lokalt."""
    if not token or not SHA.match(sha or ""):
        return None
    h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github.raw+json",
         "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-kodhandelser"}
    bas = "https://api.github.com/repos/" + repo + "/contents/"
    code, svar = _req(bas + "docs/zeus/RESERVATIONER.json?ref=" + sha, headers=h)
    huvud = svar if code == 200 and isinstance(svar, dict) else None
    code, lista = _req(bas + RADKATALOG + "?ref=" + sha, headers=dict(h, Accept="application/vnd.github+json"))
    kanda = set(kanda or ())
    nya = sorted(str(p.get("name")) for p in (lista if code == 200 and isinstance(lista, list) else [])
                 if isinstance(p, dict) and p.get("type") == "file" and RADFIL.match(str(p.get("name") or ""))
                 and p.get("name") not in kanda)
    if len(nya) > MAX_RADFILER:
        print("VARNING: %d nya radfiler i %s vid %s; bara de %d första i namnordning läses"
              % (len(nya), RADKATALOG, sha[:12], MAX_RADFILER))
        nya = nya[:MAX_RADFILER]
    rader = []
    for namn in nya:
        code, rad = _req(bas + RADKATALOG + "/" + namn + "?ref=" + sha, headers=h)
        if code == 200 and isinstance(rad, dict):
            rader.append(rad)
    if huvud is None and not rader:
        return None
    ut = dict(huvud or {})
    ut["uppdrag"] = list(ut.get("uppdrag") if isinstance(ut.get("uppdrag"), list) else []) + rader
    return ut


def radfiler_pa_main(rot=ROT):
    """Filnamnen i main:s docs/zeus/reservationer/uppdrag/ (utcheckad lokalt)."""
    try:
        return sorted(p.name for p in (rot / RADKATALOG).iterdir()
                      if not p.is_symlink() and p.is_file() and RADFIL.match(p.name))
    except OSError:
        return []


def las_reservationer(rot=ROT):
    """main:s reservationer: huvudfilen plus en fil per ny uppdragsrad, som scripts/reservationer.py ladda().
    None när huvudfilen inte går att läsa; en trasig radfil hoppas över."""
    try:
        data = json.loads((rot / "docs" / "zeus" / "RESERVATIONER.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    rader = []
    for namn in radfiler_pa_main(rot):
        try:
            rad = json.loads((rot / RADKATALOG / namn).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if isinstance(rad, dict):
            rader.append(rad)
    if rader:
        data = dict(data)
        data["uppdrag"] = list(data.get("uppdrag") if isinstance(data.get("uppdrag"), list) else []) + rader
    return data


def registrera(url, nyckel, rad):
    h = {"apikey": nyckel, "Authorization": "Bearer " + nyckel}
    code, svar = _req(url.rstrip("/") + "/rest/v1/rpc/zeus_kodhandelse_registrera", "POST", h, {"p": rad})
    if code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202":
        return None
    if code != 200 or not isinstance(svar, dict):
        kod = svar.get("code") if isinstance(svar, dict) else None
        raise RuntimeError("händelsen kunde inte registreras (HTTP %s, kod %s)" % (code, kod))
    return svar


def main():
    namn = os.environ.get("GITHUB_EVENT_NAME", "")
    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as f:
        handelse = json.load(f)
    token = os.environ.get("GITHUB_TOKEN", "")
    reservationer = las_reservationer()
    kanda = radfiler_pa_main()
    if namn == "pull_request_target":
        pr = handelse.get("pull_request") or {}
        repo = (handelse.get("repository") or {}).get("full_name") or ""
        action = handelse.get("action")
        commit = hamta_commit(token, repo, (pr.get("head") or {}).get("sha")) if action in ("opened", "synchronize") else None
        via_app = None
        if action in ("closed", "reopened") and not (action == "closed" and pr.get("merged")):
            via_app = hamta_via_app(token, repo, int(pr["number"]), action, (handelse.get("sender") or {}).get("login") or "")
        rad = rad_ur_pr(handelse, os.environ["GITHUB_RUN_ID"], reservationer, commit, via_app)
        if rad is not None and rad["gren"] and rad["uppdrag_part"] is None:
            res = med_grenens_rad(reservationer, hamta_reservationer(token, repo, rad["head_sha"], kanda), rad["gren"])
            rad = rad_ur_pr(handelse, os.environ["GITHUB_RUN_ID"], res, commit, via_app)
    elif namn == "workflow_run":
        rad = rad_ur_push(handelse, reservationer)
        if rad is not None and rad["gren"] and rad["uppdrag_part"] is None:
            res = med_grenens_rad(reservationer, hamta_reservationer(token, rad["repo"], rad["head_sha"], kanda), rad["gren"])
            rad = rad_ur_push(handelse, res)
    else:
        rad = None
    if rad is None:
        print("Ingen kodhändelse att registrera (%s)." % (namn or "okänd händelse"))
        return 0
    svar = registrera(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"], rad)
    if svar is None:
        print("zeus_kodhandelse_registrera finns inte (361 är inte i drift); inget registrerat.")
        return 0
    print("Registrerad: %s %s %s (ny: %s, larm: %s)" % (rad["github_id"], rad["handelse"], rad.get("gren") or "-",
                                                         svar.get("ny"), ",".join(svar.get("larm") or []) or "inga"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
