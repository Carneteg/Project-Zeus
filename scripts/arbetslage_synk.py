"""Arbetsläget (147): synkar PR:er och steg till zeus_arbetslage för Kommandobryggan.

Källor:
  - GitHub-PR:er i repot (öppna, och mergade de senaste 7 dygnen), med CI på varje öppen PR:s head.
    Läge, ansvarig, vad den väntar på och nästa steg står i en dold rad i PR-beskrivningen:

        <!-- zeus-läge
        läge: väntar          (pågår | väntar | stoppad | ej påbörjad | klar)
        ansvarig: claude      (claude | codex | tobias)
        väntar på: Merge (Tobias)
        nästa: Driftsätt workern före 146
        område: C1 3A agent
        -->

    En mergad PR väntar på verifierat mergeresultat. En öppen PR utan raden får sitt grundläge av utkast och CI (Tobias 2026-10-30:
    "Ingen zeus-läge-rad" säger ingenting): utkast pågår, röd CI rättas av Claude, CI som körs eller inte
    har startat väntar på CI. Grön CI kräver dessutom exakt granskning och avstämt beslutsunderlag.
  - docs/arbetslage.json: steg som inte är PR:er (drift, beslut, kommande arbete), samma fält.

Skriver en ögonblicksbild med zeus_arbetslage_synk (service_role). Körs när CI (Kontrakt) blir klar,
alltså efter varje push, PR och merge, när beslutskön har mergat något, och varje timme som reserv, med
GitHubs egen token (GITHUB_TOKEN) och SUPABASE_URL/SUPABASE_SERVICE_ROLE_KEY. Inga värden skrivs ut.
Alla öppna PR:er hämtas sida för sida, och stängda tills sjudygnsgränsen passerats. Bilden har högst
200 rader (databasens tak): öppna PR:er och steg tas alltid med, och de senast mergade fyller resten.
Ryms inte öppna PR:er och steg i 200 rader skrivs ingenting (fail-closed). Workflowen
`.github/workflows/zeus-arbetslage-synk.yml` kör synken från standardgrenen med samma granskade script och skyddade environment.

Per händelse (GITHUB_TOKEN har 1000 REST-anrop per timme och repo): vid varje workflow_run, oavsett vilket flöde
som kör (zeus-arbetslage-synk.yml eller synkjobbet i zeus-agarbeslut.yml, och ett okänt flöde också), läses bara
PR:erna i `workflow_run.pull_requests[]` med base main (samma mönster som event_pr i pr_drift_report.py). Den
delvisa körningen publicerar bara Cockpits bevis för dem (cirka 7 anrop per PR) och SKRIVER INGEN ögonblicksbild:
zeus_arbetslage_synk ersätter hela källans bild och tar bort alla rader som inte är med, och service_role kan
inte läsa tabellen för att slå ihop.
KONSEKVENS (godtagen av ägaren): tabellen zeus_arbetslage uppdateras bara av full genomgång, alltså schemat (en
gång i timmen), workflow_dispatch (beslutsköns dispatch efter ett ja ingår) och okänt GITHUB_EVENT_NAME. Felriktningen
är medvetet att spara anrop, eftersom kvoten annars stoppar driften.
Fel i händelsen (saknad fil, ogiltig JSON, fel typer, för stor) stänger körningen utan anrop.

Cockpits väntande frågor om skyddad merge (B6/B16, 2026-12-01): en fråga (zeus_agarbeslut, fragat_av cockpit_atgard,
bunt cockpit272:<pr>:<head>, status vantar, utan svar) gäller exakt en head. Både full och delvis körning gör samma
avstämning (avstam_cockpitfragor):
  - Före publiceringen läses de väntande frågorna och sedan deras PR:er (en listning av de senast ändrade PR:erna,
    och bara de som saknas där en och en; inga frågor ger inga anrop). En PR som är mergad eller stängd tas med i Cockpits
    bevis också i en delvis körning (förut bara i full genomgång), så att Cockpits ärende visar mergad eller stängd
    och det ordinarie svepet (zeus_fraga_stada, 341: zeus_fraga_giltig_cockpit272_341) stänger frågan.
  - Efter publiceringen läses frågorna igen (bara databasen). En fråga som lästes före PR:en, fortfarande väntar
    och vars head inte längre är PR:ens head (ny push, eller mergad eller stängd på en annan head) blir inaktuell med en loggad orsak genom den befintliga
    RPC:n zeus_agarbeslut_verkstall (183: en väntande fråga kan bli inaktuell). En fråga för en öppen PR på samma head
    rörs aldrig, och en mergad eller stängd PR på samma head lämnas till svepet (som låser raden och kräver svar null).
  Okänt (ogiltig rad, PR som inte kunde läsas, ogiltig head) ändrar ingenting.

  python3 scripts/arbetslage_synk.py --torr   # visar bilden, skriver inget
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path
import cockpit_atgarder

ROOT = Path(__file__).resolve().parent.parent
STEG_FIL = ROOT / "docs" / "arbetslage.json"
KALLA = "github"
MERGAD_DAGAR = 7

LAGEN = {"pågår": "pagar", "pagar": "pagar", "väntar": "vantar", "vantar": "vantar", "stoppad": "stoppad",
         "ej påbörjad": "ej_paborjad", "ej_paborjad": "ej_paborjad", "klar": "klar"}
ANSVARIGA = ("claude", "codex", "tobias")
FALT = {"läge": "lage", "lage": "lage", "ansvarig": "ansvarig", "väntar på": "vantar_pa", "vantar_pa": "vantar_pa",
        "nästa": "nasta", "nasta": "nasta", "område": "omrade", "omrade": "omrade"}
BLOCK = re.compile(r"<!--\s*zeus-läge\s*\n(.*?)-->", re.S | re.I)
LANK = re.compile(r"^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+$")
NYCKEL = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")


def lasa_block(body: str | None) -> dict:
    """Fälten i PR-beskrivningens zeus-läge-rad. Okända rader och värden ignoreras."""
    m = BLOCK.search(body or "")
    if not m:
        return {}
    ut = {}
    for rad in m.group(1).splitlines():
        if ":" not in rad:
            continue
        k, v = rad.split(":", 1)
        falt = FALT.get(k.strip().lower())
        v = v.strip()
        if not falt or not v:
            continue
        if falt == "lage":
            v = LAGEN.get(v.lower())
        elif falt == "ansvarig":
            v = v.lower() if v.lower() in ANSVARIGA else None
        if v:
            ut[falt] = v[:300]
    return ut


def ci_lage(check_runs: list[dict]) -> str:
    """CI på en head: rod om något föll, kor om något körs, gron om allt gick igenom, annars okand."""
    if not check_runs:
        return "okand"
    if any(c.get("conclusion") in ("failure", "timed_out", "cancelled", "action_required") for c in check_runs):
        return "rod"
    if any(c.get("status") != "completed" for c in check_runs):
        return "kor"
    if all(c.get("conclusion") in ("success", "neutral", "skipped") for c in check_runs):
        return "gron"
    return "okand"


def harlett_lage(pr_lage: str, ci: str) -> dict:
    """Läget för en öppen PR utan zeus-läge-rad, härlett ur utkast och CI. Visas på svenska för ägaren."""
    if pr_lage == "utkast":
        return {"lage": "pagar", "ansvarig": "claude", "vantar_pa": "", "nasta": "Utkast: arbetet pågår"}
    if ci == "rod":
        return {"lage": "pagar", "ansvarig": "claude", "vantar_pa": "", "nasta": "CI är röd; Claude rättar"}
    if ci == "gron":
        return {"lage": "vantar", "ansvarig": "claude", "vantar_pa": "Granskning och beslutsunderlag",
                "nasta": "CI är grön. Zeus verifierar exakt granskad kodversion och tidigare godkännanden."}
    if ci == "kor":
        return {"lage": "vantar", "ansvarig": "claude", "vantar_pa": "CI körs", "nasta": "Klart för ditt beslut när CI är grön"}
    return {"lage": "vantar", "ansvarig": "claude", "vantar_pa": "CI har inte startat", "nasta": "Klart för ditt beslut när CI är grön"}


def rad_fran_pr(pr: dict, check_runs: list[dict] | None, ordning: int) -> dict | None:
    """En rad för en PR, eller None för en stängd PR som inte mergades."""
    mergad = bool(pr.get("merged_at"))
    if pr.get("state") == "closed" and not mergad:
        return None
    block = lasa_block(pr.get("body"))
    lank = pr.get("html_url") or ""
    if not LANK.match(lank):
        return None
    ansvarig = block.get("ansvarig") or ("codex" if "codex" in (pr.get("head", {}).get("ref") or "") else "claude")
    rad = {
        "nyckel": f"pr-{int(pr['number'])}", "typ": "pr", "sak": (pr.get("title") or "")[:200] or f"PR {pr['number']}",
        "ansvarig": ansvarig, "pr": int(pr["number"]), "lank": lank, "ordning": ordning,
        "pr_lage": "mergad" if mergad else ("utkast" if pr.get("draft") else "oppen"),
        "andrad_at": pr.get("updated_at"),
    }
    sha = (pr.get("head") or {}).get("sha") or ""
    if re.fullmatch(r"[0-9a-f]{40}", sha):
        rad["head_sha"] = sha
    if mergad:
        rad.update(lage="vantar", vantar_pa="Verifiering av mergeresultat",
                   nasta="Kodmergad; resultat och drift är ännu inte verifierade.")
    else:
        rad["ci"] = ci_lage(check_runs or [])
        harlett = harlett_lage(rad["pr_lage"], rad["ci"])
        if not block.get("ansvarig"):
            rad["ansvarig"] = harlett["ansvarig"] if harlett["ansvarig"] == "tobias" else ansvarig
        rad["lage"] = block.get("lage") or harlett["lage"]
        rad["vantar_pa"] = block.get("vantar_pa") or ("" if block.get("lage") else harlett["vantar_pa"])
        rad["nasta"] = block.get("nasta") or ("" if block.get("lage") else harlett["nasta"])
        sha = (pr.get("head") or {}).get("sha") or ""
        if re.fullmatch(r"[0-9a-f]{40}", sha):
            rad["head_sha"] = sha
    if block.get("omrade"):
        rad["omrade"] = block["omrade"]
    return rad


def rader_fran_steg(steg: list[dict], start: int) -> list[dict]:
    """Stegen i docs/arbetslage.json. Ett ogiltigt steg stoppar synken (rättas i filen)."""
    ut = []
    for i, s in enumerate(steg):
        nyckel = str(s.get("nyckel", ""))
        lage = LAGEN.get(str(s.get("lage", "")).lower())
        ansvarig = str(s.get("ansvarig", "")).lower()
        if not NYCKEL.match(nyckel) or nyckel.startswith("pr-") or not lage or ansvarig not in ANSVARIGA or not s.get("sak"):
            raise ValueError(f"docs/arbetslage.json: steg {i + 1} är ogiltigt (nyckel, läge, ansvarig och sak krävs)")
        ut.append({"nyckel": nyckel, "typ": "steg", "lage": lage, "sak": str(s["sak"])[:200], "ansvarig": ansvarig,
                   "vantar_pa": str(s.get("vantar_pa", ""))[:300], "nasta": str(s.get("nasta", ""))[:300],
                   "omrade": str(s.get("omrade", ""))[:100], "ordning": start + i})
    return ut


MAX_RADER = 200  # samma tak som zeus_arbetslage_synk (147_arbetslage.sql)


def ogonblicksbild(prs: list[dict], checks: dict[int, list[dict]], steg: list[dict], nu: dt.datetime) -> list[dict]:
    """Hela bilden: öppna PR:er och nyligen mergade, sedan stegen. Mergade äldre än en vecka tas inte med.
    Öppna PR:er och steg tas alltid med; mergade (klara) fyller resten av taket, senast mergade först
    (2026-11-05: 196 mergade på en vecka sprängde taket). Ryms inte öppna och steg stoppas synken."""
    grans = nu - dt.timedelta(days=MERGAD_DAGAR)
    def mergad_tid(pr):
        return dt.datetime.fromisoformat(pr["merged_at"].replace("Z", "+00:00"))
    aktuella = [p for p in prs if not (p.get("merged_at") and mergad_tid(p) < grans)]
    oppna = [p for p in aktuella if not p.get("merged_at") and p.get("state") != "closed"]
    plats = MAX_RADER - len(oppna) - len(steg)
    mergade = sorted((p for p in aktuella if p.get("merged_at")), key=mergad_tid, reverse=True)[:max(plats, 0)]
    rader = []
    for pr in sorted(oppna + mergade, key=lambda p: -int(p["number"])):
        rad = rad_fran_pr(pr, checks.get(int(pr["number"])), len(rader) + 1)
        if rad:
            rader.append(rad)
    rader += rader_fran_steg(steg, len(rader) + 1)
    if len(rader) > MAX_RADER:
        raise ValueError(f"fler än {MAX_RADER} rader i arbetsläget")
    return rader


def _get(url: str, token: str) -> object:
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json",
                                               "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-arbetslage"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode("utf-8"))


SIDA = 100
MAX_SIDOR = 20  # 2 000 PR:er per lista; fler är fel och stoppar synken i stället för att visa en del


def _sidor(bas: str, token: str, get, stopp=None) -> list[dict]:
    """Alla sidor av en lista, tills en sida är kortare än SIDA eller stopp(sidan) säger att resten är för gammalt."""
    ut = []
    for sida in range(1, MAX_SIDOR + 1):
        rader = get(f"{bas}&per_page={SIDA}&page={sida}", token)
        if not isinstance(rader, list):
            raise ValueError("GitHub svarade inte med en lista")
        ut += rader
        if len(rader) < SIDA or (stopp and stopp(rader)):
            return ut
    raise ValueError(f"fler än {MAX_SIDOR} sidor PR:er; synken stoppas hellre än visar en del")


def hamta_github(repo: str, token: str, nu: dt.datetime | None = None, get=None) -> tuple[list[dict], dict[int, list[dict]]]:
    """Alla öppna PR:er, och stängda PR:er tills listan (sorterad på senast ändrad) passerat sjudygnsgränsen.
    En PR som mergades inom gränsen har ändrats efter gränsen, så ingen sådan kan finnas längre ner."""
    get = get or _get
    nu = nu or dt.datetime.now(dt.timezone.utc)
    grans = nu - dt.timedelta(days=MERGAD_DAGAR)
    bas = f"https://api.github.com/repos/{repo}/pulls"
    oppna = _sidor(f"{bas}?state=open&sort=created&direction=desc", token, get)

    def for_gammal(rader):
        sista = rader[-1].get("updated_at") if rader else None
        return bool(sista) and dt.datetime.fromisoformat(sista.replace("Z", "+00:00")) < grans
    stangda = _sidor(f"{bas}?state=closed&sort=updated&direction=desc", token, get, for_gammal)
    prs = {int(p["number"]): p for p in stangda + oppna}
    oppen = [nr for nr, pr in prs.items() if pr.get("state") == "open"]

    def kontroller(nr):
        sha = urllib.parse.quote(prs[nr]["head"]["sha"])
        return cockpit_atgarder.pages(f"https://api.github.com/repos/{repo}/commits/{sha}/check-runs",
                                      token, get, "check_runs")
    # Punkt 6: parallellt (cockpit_atgarder.parallellt); samma anrop och samma resultat som en seriell loop.
    checks = dict(zip(oppen, cockpit_atgarder.parallellt(kontroller, oppen)))
    return list(prs.values()), checks


MAX_HANDELSE = 4_000_000
MAX_PR_I_HANDELSE = 20


def _strikt(par):
    ut = {}
    for k, v in par:
        if k in ut:
            raise ValueError("dubblerad nyckel")
        ut[k] = v
    return ut


def handelse_prs(env: dict | None = None) -> list[int] | None:
    """None = full genomgång (schedule, workflow_dispatch, annat eller okänt GITHUB_EVENT_NAME, lokalt).
    Varje workflow_run ger delkörning, vilket flöde det än är.
    Annars PR-numren (högst MAX_PR_I_HANDELSE, kan vara tom) ur workflow_run.pull_requests[] med base main.
    Ogiltig händelse kastar ValueError: körningen stängs i stället för att falla tillbaka på alla PR:er."""
    env = os.environ if env is None else env
    if env.get("GITHUB_EVENT_NAME") != "workflow_run":
        return None
    path = env.get("GITHUB_EVENT_PATH")
    if not isinstance(path, str) or not path:
        raise ValueError("händelsefilen saknas")
    try:
        with open(path, "rb") as f:
            raw = f.read(MAX_HANDELSE + 1)
    except OSError:
        raise ValueError("händelsefilen kunde inte läsas") from None
    if len(raw) > MAX_HANDELSE:
        raise ValueError("händelsefilen är för stor")
    def _nej_konstant(c):
        raise ValueError(c)

    try:
        handelse = json.loads(raw.decode("utf-8"), object_pairs_hook=_strikt,
                              parse_constant=_nej_konstant)
    except (ValueError, RecursionError):
        raise ValueError("händelsefilen är inte giltig JSON") from None
    run = handelse.get("workflow_run") if isinstance(handelse, dict) else None
    lista = run.get("pull_requests") if isinstance(run, dict) else None
    if not isinstance(lista, list) or len(lista) > MAX_PR_I_HANDELSE:
        raise ValueError("workflow_run.pull_requests saknas eller är för lång")
    nummer = set()
    for p in lista:
        bas = p.get("base") if isinstance(p, dict) else None
        nr = p.get("number") if isinstance(p, dict) else None
        if not isinstance(bas, dict) or not isinstance(bas.get("ref"), str) or type(nr) is not int or nr <= 0:
            raise ValueError("en PR i händelsen har fel typer")
        repo = bas.get("repo")
        if repo is not None and (not isinstance(repo, dict) or repo.get("url") != cockpit_atgarder.ROOT):
            raise ValueError("en PR i händelsen hör till ett annat repo")
        if bas["ref"] == "main":
            nummer.add(nr)
    return sorted(nummer)


def delvis_genomgang(repo: str, token: str, nummer: list[int], nu: dt.datetime, get=None) -> dict:
    """Bara PR:erna i händelsen: en läsning av PR:en, CI på dess head och Cockpits bevis (publiceras mot 272).
    Skriver ingen ögonblicksbild (se huvudet). Stängda PR:er och PR:er mot annat än main hoppas över."""
    get = get or _get
    if repo != cockpit_atgarder.REPO:
        raise ValueError("Cockpits avstämning är bunden till Zeus eget repo")
    fragor, fprs = fragor_och_prs_tryggt(token, get)  # B6: väntande Cockpit-frågor och deras PR:er
    stangda = stangda_prs(fprs)
    lasta = cockpit_atgarder.parallellt(lambda n: get(f"{cockpit_atgarder.ROOT}/pulls/{n}", token), nummer)
    oppna = {}
    for nr, p in zip(nummer, lasta):
        if not isinstance(p, dict) or p.get("number") != nr:
            raise ValueError("GitHub svarade inte med rätt PR")
        if p.get("state") == "open" and (p.get("base") or {}).get("ref") == "main":
            oppna[nr] = p
    nycklar = list(oppna)

    def kontroller(nr):
        sha = urllib.parse.quote(oppna[nr]["head"]["sha"])
        return cockpit_atgarder.pages(f"{cockpit_atgarder.ROOT}/commits/{sha}/check-runs", token, get, "check_runs")
    checks = dict(zip(nycklar, cockpit_atgarder.parallellt(kontroller, nycklar)))
    underlag = cockpit_atgarder.collect(list(oppna.values()) + [p for n, p in stangda.items() if n not in oppna],
                                        checks, token, get, nu, set(stangda))
    try:
        cockpit_atgarder.publish(underlag)
    except cockpit_atgarder.DatabaseNotReady:
        print("Cockpits beslutsavstämning väntar på godkänd 272.", file=sys.stderr)
    _logga_stangda(avstam_cockpitfragor(fragor, fprs))
    return underlag


def _logga_stangda(stangda: list[dict]) -> None:
    for f in stangda:
        print(f"Cockpits fråga {f['id']} (PR #{f['pr']}) blev inaktuell: {f['orsak']}")


# ---------------------------------------------------------------- B6/B16: Cockpits väntande frågor (se huvudet)

FRAGA_BUNT = re.compile(r"^cockpit272:([1-9][0-9]{0,8}):([0-9a-f]{40})$")
MAX_FRAGOR = 200


def _supabase(path: str, body: dict | None = None) -> object:
    url = os.environ["SUPABASE_URL"].rstrip("/") + path
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    req = urllib.request.Request(url, method="GET" if body is None else "POST",
                                 data=None if body is None else json.dumps(body).encode("utf-8"),
                                 headers={"apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read().decode("utf-8")
    return json.loads(raw) if raw else None


def vantande_cockpitfragor(las=None) -> list[dict]:
    """Cockpits väntande frågor utan svar: [{'id', 'pr', 'head'}]. Rader med annan form ignoreras (rörs aldrig);
    ett svar som inte är en lista, eller fler än MAX_FRAGOR rader, stoppar avstämningen (fail-closed)."""
    las = las or _supabase
    rader = las("/rest/v1/zeus_agarbeslut?select=id,pr_nummer,bunt,status,svar,typ,fragat_av"
                "&status=eq.vantar&fragat_av=eq.cockpit_atgard&typ=eq.ovrigt&bunt=like.cockpit272:*"
                f"&order=skapad_at.asc&limit={MAX_FRAGOR + 1}")
    if not isinstance(rader, list) or len(rader) > MAX_FRAGOR:
        raise ValueError("Cockpits väntande frågor kunde inte läsas fullständigt")
    ut = []
    for r in rader:
        if not isinstance(r, dict):
            continue
        m = FRAGA_BUNT.fullmatch(r.get("bunt") or "") if isinstance(r.get("bunt"), str) else None
        if (m and isinstance(r.get("id"), str) and type(r.get("pr_nummer")) is int and int(m.group(1)) == r["pr_nummer"]
                and r.get("status") == "vantar" and r.get("svar") is None and r.get("typ") == "ovrigt"
                and r.get("fragat_av") == "cockpit_atgard"):
            ut.append({"id": r["id"], "pr": r["pr_nummer"], "head": m.group(2)})
    return ut


def _pr_head(pr: object, nr: int) -> str | None:
    if not isinstance(pr, dict) or pr.get("number") != nr:
        return None
    sha = (pr.get("head") or {}).get("sha") if isinstance(pr.get("head"), dict) else None
    return sha if isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{40}", sha) else None


def inaktuell_orsak(fraga: dict, pr: object) -> str | None:
    """Orsaken när frågan inte längre gäller PR:ens head, annars None. Samma head ger alltid None (en öppen PR:s
    fråga rörs aldrig; en mergad eller stängd PR på samma head stängs av svepet efter Cockpits rapport)."""
    head = _pr_head(pr, fraga["pr"])
    if head is None or head == fraga["head"] or pr.get("state") not in ("open", "closed"):
        return None
    lage = ("mergad" if pr.get("merged") or pr.get("merged_at") else "stängd utan merge") if pr.get("state") == "closed" else "öppen"
    return (f"Inaktuell (B6, arbetsläget): PR #{fraga['pr']} är {lage} med head {head}; frågan om skyddad merge "
            f"gällde head {fraga['head']} och gäller inte längre. Ett ja för en annan head godtas aldrig av mergevakten.")


def stang_fraga(fraga_id: str, orsak: str, send=None) -> None:
    """Den befintliga RPC:n (183): en väntande fråga blir inaktuell med resultatet som loggad orsak."""
    (send or _supabase)("/rest/v1/rpc/zeus_agarbeslut_verkstall",
                        {"p_id": fraga_id, "p_status": "inaktuell", "p_resultat": orsak[:2000]})


def fragor_och_prs(token: str, get, las=None) -> tuple[list[dict], dict[int, dict]]:
    """Före publiceringen: de väntande frågorna, sedan deras PR:er (frågan läses före PR:en, så att en PR:s head
    aldrig är äldre än frågan). En listning av de senast ändrade PR:erna (ett anrop) täcker de flesta; resten läses
    en och en. Ingen fråga: inga anrop mot GitHub."""
    fragor = (las or vantande_cockpitfragor)()
    nummer = sorted({f["pr"] for f in fragor})
    if not nummer:
        return fragor, {}
    lista = get(f"{cockpit_atgarder.ROOT}/pulls?state=all&sort=updated&direction=desc&per_page=100&page=1", token)
    prs = {p["number"]: p for p in (lista if isinstance(lista, list) else [])
           if isinstance(p, dict) and p.get("number") in nummer}
    saknade = [n for n in nummer if n not in prs]
    for nr, p in zip(saknade, cockpit_atgarder.parallellt(
            lambda n: get(f"{cockpit_atgarder.ROOT}/pulls/{n}", token), saknade)):
        prs[nr] = p
    return fragor, {nr: p for nr, p in prs.items() if _pr_head(p, nr)}


def fragor_och_prs_tryggt(token: str, get, las=None) -> tuple[list[dict], dict[int, dict]]:
    """Som fragor_och_prs, men ett fel i läsningen av frågorna eller deras PR:er stoppar aldrig Cockpits publicering
    eller ögonblicksbilden: B6 hoppas då över i den här körningen (inget stängs, inget rapporteras extra)."""
    try:
        return fragor_och_prs(token, get, las)
    except Exception as e:  # noqa: BLE001 - B6 är en avstämning; synken ska gå som före B6
        print(f"B6: väntande Cockpit-frågor kunde inte läsas ({type(e).__name__}); avstämningen hoppas över.",
              file=sys.stderr)
        return [], {}


def stangda_prs(prs: dict[int, dict]) -> dict[int, dict]:
    """Mergade eller stängda PR:er mot main som har en väntande fråga: de tas med i Cockpits bevis."""
    return {nr: p for nr, p in prs.items() if p.get("state") == "closed" and (p.get("base") or {}).get("ref") == "main"}


def avstam_cockpitfragor(fragor: list[dict], prs: dict[int, dict], las=None, stang=None) -> list[dict]:
    """Efter publiceringen: bara frågor som lästes före PR:en och fortfarande väntar utan svar (läses om) prövas,
    så att en fråga som Cockpits rapport skapade eller stängde under publiceringen aldrig rörs. En fråga för en
    annan head än PR:ens blir inaktuell. Returnerar de stängda."""
    if not fragor:
        return []
    try:
        vantar = {f["id"] for f in (las or vantande_cockpitfragor)()}
    except Exception as e:  # noqa: BLE001 - efter bilden: ett läsfel stänger inget och ger inget rött jobb
        print(f"B6: väntande Cockpit-frågor kunde inte läsas om ({type(e).__name__}); inget stängs.", file=sys.stderr)
        return []
    stang = stang or stang_fraga
    stangda = []
    for f in fragor:
        orsak = inaktuell_orsak(f, prs.get(f["pr"])) if f["id"] in vantar else None
        if orsak:
            try:
                stang(f["id"], orsak)
            except Exception as e:  # noqa: BLE001 - t.ex. ägaren svarade nej just nu; nästa fråga prövas ändå
                print(f"B6: frågan {f['id']} (PR #{f['pr']}) stängdes inte ({type(e).__name__}).", file=sys.stderr)
                continue
            stangda.append({"id": f["id"], "pr": f["pr"], "orsak": orsak})
    return stangda


def skriv(rader: list[dict]) -> dict:
    url = os.environ["SUPABASE_URL"].rstrip("/") + "/rest/v1/rpc/zeus_arbetslage_synk"
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    req = urllib.request.Request(url, method="POST", data=json.dumps({"p_kalla": KALLA, "p_rader": rader}).encode("utf-8"),
                                 headers={"apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode("utf-8"))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--torr", action="store_true", help="visa bilden, skriv inget")
    args = ap.parse_args(argv)
    repo = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
    token = os.environ.get("GITHUB_TOKEN", "")
    if not token:
        print("GITHUB_TOKEN saknas; inget hämtades.", file=sys.stderr)
        return 2
    nu = dt.datetime.now(dt.timezone.utc)
    if not args.torr:
        try:
            nummer = handelse_prs()
        except ValueError as exc:
            print(f"Ogiltig händelse ({exc}); körningen stängs utan anrop.", file=sys.stderr)
            return 2
        if nummer is not None:
            underlag = delvis_genomgang(repo, token, nummer, nu)
            print(f"arbetsläget: delvis körning, bevis för {len(underlag)} PR:er; ögonblicksbilden skrivs av schemat")
            return 0
    steg = json.loads(STEG_FIL.read_text(encoding="utf-8")).get("steg", []) if STEG_FIL.exists() else []
    start = time.monotonic()
    prs, checks = hamta_github(repo, token, nu)
    rader = ogonblicksbild(prs, checks, steg, nu)
    if repo != cockpit_atgarder.REPO:
        raise ValueError("Cockpits avstämning är bunden till Zeus eget repo")
    sparade = () if args.torr else cockpit_atgarder.tracked_prs()
    fragor, fprs = ([], {}) if args.torr else fragor_och_prs_tryggt(token, _get)
    if not args.torr:  # B6: mergad eller stängd PR med väntande Cockpit-fråga rapporteras alltid
        stangda = stangda_prs(fprs)
        kanda = {int(p["number"]) for p in prs}
        prs = prs + [p for n, p in stangda.items() if n not in kanda]
        sparade = set(sparade) | set(stangda)
    underlag = cockpit_atgarder.collect(prs, checks, token, _get, nu, sparade)
    rader = [cockpit_atgarder.apply_to_row(r, underlag[r['pr']]) if r.get('pr') in underlag else r for r in rader]
    lasning = time.monotonic() - start
    if args.torr:
        print(json.dumps(rader, ensure_ascii=False, indent=1))
        return 0
    try:
        avstamda = cockpit_atgarder.publish(underlag)
    except cockpit_atgarder.DatabaseNotReady:
        # Mergad klient/synk före ägarens godkända migration är ett vänteläge,
        # inte ett avbrott i den fungerande 147-synken. Inga frågor/svar antas.
        avstamda = {}
        print('Cockpits beslutsavstämning väntar på godkänd 272; arbetsläget synkas utan nya ägaråtgärder.', file=sys.stderr)
    for r in rader:
        if avstamda.get(r.get('pr'), {}).get('grupp') == 'nu':
            r.update(lage='vantar', ansvarig='tobias', vantar_pa='Din manuella åtgärd med verifierat underlag',
                     nasta='Öppna Cockpit: granskningsbevis, befintligt ja och konkret åtgärd visas där.')
    svar = skriv(rader)
    print(f"arbetsläget: {svar.get('skrivna')} rader skrivna, {svar.get('borttagna')} borttagna")
    _logga_stangda(avstam_cockpitfragor(fragor, fprs))  # B6: efter bilden, så att ett fel här inte stoppar den
    # Punkt 6: tiderna i loggen, så att veckorapporten kan se att synken håller sig under en debiterad minut.
    print(f"tider: GitHub {lasning:.1f} s ({len(underlag)} PR:er), avstämning och skrivning "
          f"{time.monotonic() - start - lasning:.1f} s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
