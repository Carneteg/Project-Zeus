"""Mergevakten (217, 246): rapporterar varje push till main till databasen.

Körs av .github/workflows/zeus-merge-vakt.yml vid varje push till main. Skriptet slår upp vilken PR
commiten (GITHUB_SHA) hör till (GitHub /commits/{sha}/pulls), vem som mergade den (merged_by) och
rapporterar sha, PR-nummer och login med zeus_merge_rapportera. Databasen (zeus_merge_vakt, pg_cron var
tionde minut) prövar sedan om mergen gick via verkställaren (en fråga merge_pr med status verkstalld) och
lägger annars en fråga i beslutskön. En push utan PR rapporteras utan PR-nummer och ger också en fråga.

246 (Tobias 2026-11-06: "yes, build 246"): en merge som Claude gör själv som BK-A (docs/zeus/AUTONOMI.md) ska
inte ge en fråga utan loggas. Skriptet prövar därför också, bara genom att läsa i GitHub, om mergen höll alla
villkor och skickar bedömningen med (zeus_merge_rapportera med fyra argument, p_auto):
  1. pushen är PR:ens egen merge-commit (merge_commit_sha) och bevisat en squash: en förälder, en annan commit än
     PR:ens head och en rubrik som slutar med " (#N)" (GitHubs squashform); med flera commits hör föräldern inte
     till samma PR (en rebase-merge gör det), med en commit skiljer sig PR:ens commitmeddelande från
     merge-commitens (en rebase-merge behåller det). Räcker bevisen inte blir det ingen auto;
  2. alla check runs och commit-statusar på PR:ens head är klara och gröna (success, neutral, skipped), minst en
     check run med success, ingen röd och ingen som väntar;
  3. ingen ändrad fil (eller tidigare namn vid flytt) står i C-listan (C_MAPPAR, C_FILER och C_NAMN nedan, från
     docs/zeus/AUTONOMI.md). Varje ändring under supabase/migrations/ och supabase/functions/ räknas som träff
     (granskningen av #578: ett radmönster kan inte avgöra om SQL är destruktiv eller rör RLS/auth), utom en
     ändring av exakt supabase/migrations/STATUS.json som inte är en flytt (STATUS_UNDANTAG, för kvitton);
  4. en kommentar eller review på PR:en från ägaren, en medlem eller en medarbetare (author_association OWNER,
     MEMBER eller COLLABORATOR), skriven och senast ändrad före mergen, har en egen rad utanför kodblock
     (inramade eller indragna med fyra blanksteg) och HTML-kommentarer exakt
        Oberoende granskning: ACK <hela head-sha:n, 40 tecken>
     för PR:ens slutliga head, och ingen sådan rad säger NACK för samma head. En review med begärda ändringar
     eller som avfärdats räknas inte som ACK.
Dessutom ger en PR som ändrar mergevakten själv (EGEN_KOD: skriptet, .github/ och migrationerna 217 och 246) aldrig
auto, oberoende av C-listan. Workflowet kör skriptet från commiten före pushen (github.event.before), så att en PR
aldrig bedöms av sin egen nya kod. Alla agenter kommenterar i dag med ägarens GitHub-konto: att granskaren är
oberoende är en överenskommelse som ACK-raden intygar, inte något skriptet kan kontrollera.
Databasen prövar bedömningen igen (bara service_role kan skicka den) och ställer ingen fråga för en merge som
håller allt; den loggas i zeus_sjalvandring. Allt annat ger frågan som förut. Går en del av bedömningen inte att
göra (fel från GitHub) rapporteras mergen ändå, utan auto, och frågan ställs. Finns inte 246 i databasen än
rapporteras med tre argument som före 246.

Kan workflowet inte hämta commiten före pushen (till exempel efter en force-push) körs skriptet från den nya
commiten med --utan-auto: mergen rapporteras ändå, alltid utan auto, så frågan ställs.

Skriptet ändrar ingenting i GitHub. Går uppslaget av PR:en inte att göra rapporteras inget (då vore varje fel ett
falskt larm om en push utan PR); körningen blir röd i stället. Nycklarna loggas aldrig.
"""
import fnmatch
import json
import os
import re
import sys
import urllib.error
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
SHA = re.compile(r"^[0-9a-f]{40}$")
GRON = {"success", "neutral", "skipped"}
BETRODDA = {"OWNER", "MEMBER", "COLLABORATOR"}
# Högst tre blanksteg först: fyra blanksteg eller en tabb är ett indraget kodblock i Markdown och räknas inte.
ACK_RAD = re.compile(r"^ {0,3}Oberoende granskning:[ \t]*(ACK|NACK)[ \t]+([0-9a-f]{40})[ \t]*$", re.M)
MAX_SIDOR = 30

# C-listan i docs/zeus/AUTONOMI.md ("C-listan": mergas aldrig som BK-A). Vid tvekan den strängare läsningen:
# hela mappen där listan nämner en del av den (contracts/, .github/), och hela filen där listan nämner en del av den
# (worker_v1_2.py). Tobias 2026-11-06 nämnde också zeus-drift, edge-deploy (båda under .github/), auto-merge
# (cloud/projektpr.py, cloud/sjalvbygge.py), Scout (idébevakningen i desktop_agent_v1_2.py) och Qodo.
C_MAPPAR = (
    ".github/",
    "supabase/migrations/",
    "supabase/functions/",
    ".claude/",
    "contracts/",
    "cloud/qodo/",
    "supabase/functions/nyckelkontroll/",
)
C_FILER = (
    "CLAUDE.md",
    "AGENTS.md",
    "docs/zeus/AUTONOMI.md",
    "docs/SAMARBETE.md",
    "docs/cloud/KONTEXT.md",
    "docs/ZEUS-UPPDRAG.md",
    "docs/zeus/UPPDRAG.md",
    "docs/BESLUTSKO.md",
    "scripts/merge_vakt.py",
    "scripts/agarbeslut_verkstall.py",
    "cloud/sjalvbygge.py",
    "cloud/sjalvvakt.py",
    "cloud/github_app.py",
    "cloud/projektpr.py",
    "cloud/skydd.py",
    "cloud/qodo_tester.py",
    "cloud_runtime.py",
    "worker_v1_2.py",
    "desktop_agent_v1_2.py",
    "safety_v2.py",
    "cloud/preview_http.py",
    "cloud/projektbygge.py",
    "cloud/forbedomning.py",
    "cloud/bevis.py",
    "cloud/molnbygge.py",
    "sokvagar.py",
    "leverans.py",
    "supabase/migrations/217_larm_utanfor_flodet.sql",
)
# Hemligheter och nycklar, på varje del av sökvägen (som NEKADE_NAMN i cloud/sjalvvakt.py, och nyckel/key/vault).
C_NAMN = ("*secret*", "*hemlig*", "*nyckel*", "*vault*", "*credential*", ".env", ".env.*", "*.env", "*.pem", "*.key",
          "*.p12", "*.pfx", "*.jks", "*.keystore", "*.crt", "id_rsa*", "id_ed25519*", "id_ecdsa*", ".npmrc", ".netrc",
          ".pypirc")
C_NYCKEL_DEL = re.compile(r"(^|[_.\-])keys?([_.\-]|$)")
# Undantaget från mappregeln för supabase/migrations/ (beslut 2026-11-06 i granskningen av #578): exakt den här
# sökvägen, så att ett kvitto (STATUS.json, docs/reviews/, kartan) kan vara BK-A. Inget prefix, inget mönster, ingen
# flytt till eller från en annan fil. Allt annat under supabase/migrations/ och supabase/functions/ står i C-listan.
STATUS_UNDANTAG = "supabase/migrations/STATUS.json"

# Mergevaktens egen kod: en PR som ändrar något av detta får aldrig auto, oavsett vad C-listan ovan säger.
EGEN_KOD_MAPPAR = (".github/",)
EGEN_KOD_FILER = ("scripts/merge_vakt.py", "supabase/migrations/217_larm_utanfor_flodet.sql",
                  "supabase/migrations/246_mergevakt_bk_a.sql")
KODBLOCK = re.compile(r"^[ \t]*(```|~~~).*?(^[ \t]*\1[^\n]*$|\Z)", re.M | re.S)
# HTML-kommentarer syns inte i den renderade kommentaren; en ACK-rad där räknas inte (en oavslutad till slutet).
HTML_KOMMENTAR = re.compile(r"<!--.*?(-->|\Z)", re.S)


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
            return e.code, {"message": raw.decode("utf-8", "replace")[:300]}


class GitHub:
    def __init__(self, token):
        self.h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-merge-vakt"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)

    def alla(self, path, nyckel=None):
        """Alla sidor (per_page=100) av en lista; nyckel för svar som {nyckel: [...]}. Fel ger RuntimeError."""
        ut = []
        for sida in range(1, MAX_SIDOR + 1):
            code, svar = self.get("%s%sper_page=100&page=%d" % (path, "&" if "?" in path else "?", sida))
            rader = (svar or {}).get(nyckel) if nyckel and isinstance(svar, dict) else svar
            if code != 200 or not isinstance(rader, list):
                raise RuntimeError("%s kunde inte läsas (HTTP %s)" % (path.split("?")[0], code))
            ut.extend(rader)
            if len(rader) < 100:
                return ut
        raise RuntimeError("%s har fler än %d sidor" % (path.split("?")[0], MAX_SIDOR))


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def rapportera(self, sha, pr, merged_by, auto=None):
        body = {"p_sha": sha, "p_pr": pr, "p_merged_by": merged_by}
        if auto is not None:
            code, svar = _req(self.url + "/rest/v1/rpc/zeus_merge_rapportera", "POST", self.h, dict(body, p_auto=auto))
            # 246 finns inte i databasen än: rapportera som före 246 (frågan ställs då som förut).
            if not (code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202"):
                return self._svar(code, svar)
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_merge_rapportera", "POST", self.h, body)
        return self._svar(code, svar)

    @staticmethod
    def _svar(code, svar):
        if code != 200:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("mergen kunde inte rapporteras (HTTP %s): %s" % (code, msg))
        return svar


def hitta_pr(gh, sha):
    """(PR-nummer, merged_by, PR:en) för commiten på main, eller (None, None, None) för en push utan PR."""
    code, prs = gh.get("/commits/" + sha + "/pulls")
    if code != 200 or not isinstance(prs, list):
        raise RuntimeError("PR:en för %s kunde inte slås upp (HTTP %s)" % (sha[:7], code))
    mergade = [p for p in prs if p.get("merged_at") and (p.get("base") or {}).get("ref") == "main"]
    exakt = [p for p in mergade if p.get("merge_commit_sha") == sha]
    val = (exakt or mergade or [None])[0]
    if val is None:
        return None, None, None
    nr = int(val["number"])
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200 or not isinstance(pr, dict):
        raise RuntimeError("PR #%d kunde inte läsas (HTTP %s)" % (nr, code))
    return nr, ((pr.get("merged_by") or {}).get("login") or None), pr


# ---------------------------------------------------------------- 246: bedömningen

def c_listforslag():
    """Veckopunkt 2: beredningsunderlag, aldrig ett tillstånd eller en aktiveringsväg.

    c_orsak/c_traffar och alla mergevägar använder fortsatt de gamla reglerna.
    #645 måste först bevisas i drift; native review-läsning ensam räcker inte.
    En framtida aktivering kräver separat C-listad kodändring och ägarbeslut.
    Inga flaggor, miljövariabler, credentials eller inkommande kvitton aktiverar
    detta förslag. Nyckelförbudet i veckomandatet gäller fortfarande.
    """
    return {
        "veckopunkt": 2,
        "status": "inaktivt_forslag",
        "gallande_klassning": "befintlig_c_lista",
        "skyddade_filer": [
            "docs/zeus/AUTONOMI.md", "CLAUDE.md", "AGENTS.md", "docs/SAMARBETE.md",
        ],
        "skyddade_omraden": [
            "nycklar/hemligheter", "nödstopp", "totaltak", "destruktiv SQL",
            "RLS/auth", "grindkoden", "mergevakten",
        ],
        "villkorad_bk_a": ["vanliga migrationer", "vanliga workflows"],
        "bk_a_villkor": [
            "samtliga check-runs och statuses gröna på exakt head",
            "faktisk oberoende fullständig head-review och källänkat ACK",
            "inga öppna hög/kritisk eller träffar i skyddade områden",
            "oförändrade F36-, projekt-, budget- och behörighetsgrindar",
        ],
        "aktiveringskrav": [
            "#645 verifierat i drift med zeus_leveranskvitto",
            "verifierad credentialseparation och skydd för alla mergevägar inklusive admin/bypass",
            "separat C-listad aktiveringsändring med Tobias beslut",
        ],
    }


def c_orsak(path):
    """None om filen inte står i C-listan, annars orsaken."""
    if not isinstance(path, str) or not path.strip():
        return "ogiltig sökväg"
    p = path.strip()
    lag = p.lower()
    for m in C_MAPPAR:
        if lag.startswith(m.lower()):
            return "C-listan: " + m
    if lag in {f.lower() for f in C_FILER}:
        return "C-listan: " + p
    for d in lag.split("/"):
        if any(fnmatch.fnmatchcase(d, m) for m in C_NAMN) or C_NYCKEL_DEL.search(d):
            return "C-listan: hemligheter och nycklar"
    return None


def egen_kod(filer):
    """Filer som hör till mergevakten själv (EGEN_KOD_*)."""
    ut = set()
    for f in filer:
        for namn in {f.get("filename"), f.get("previous_filename")} - {None}:
            lag = namn.strip().lower()
            if lag.startswith(EGEN_KOD_MAPPAR) or lag in EGEN_KOD_FILER:
                ut.add(namn)
    return sorted(ut)


def kvitto_undantag(f):
    """True bara för en ändring av exakt STATUS_UNDANTAG som inte är en flytt till eller från en annan fil."""
    return f.get("filename") == STATUS_UNDANTAG and f.get("previous_filename") in (None, STATUS_UNDANTAG)


def c_traffar(filer):
    traffar = []
    for f in filer:
        for namn in {f.get("filename"), f.get("previous_filename")} - {None}:
            if namn == STATUS_UNDANTAG and kvitto_undantag(f):
                continue
            o = c_orsak(namn)
            if o:
                traffar.append("%s: %s" % (namn, o))
    return sorted(set(traffar))


def ci_lage(runs, statusar):
    """'gron', 'rod' eller 'vantar' för check runs och commit-statusar på en commit."""
    if any(r.get("status") == "completed" and r.get("conclusion") not in GRON for r in runs) \
            or any(s.get("state") in ("failure", "error") for s in statusar):
        return "rod"
    # Bara skipped och neutral är ingen grön CI (granskningen av #578).
    if not any(r.get("conclusion") == "success" for r in runs) or any(r.get("status") != "completed" for r in runs) \
            or any(s.get("state") != "success" for s in statusar):
        return "vantar"
    return "gron"


def _tid(k):
    return k.get("submitted_at") or k.get("created_at") or ""


def _fore(k, merged_at):
    """Skriven och senast ändrad före mergen. En kommentar som redigerats efter mergen räknas inte (updated_at)."""
    if not _tid(k):
        return False
    if not merged_at:
        return True
    return _tid(k) < merged_at and (not k.get("updated_at") or k["updated_at"] < merged_at)


def ack(kommentarer, head, merged_at=None):
    """(ACK-kommentaren eller None, orsak). Bara betrodda författare, rader utanför kodblock (inramade och indragna)
    och HTML-kommentarer, skrivna och senast ändrade före mergen; en review med begärda ändringar eller som avfärdats
    är inget ACK. Ett NACK för samma head vinner."""
    acks, nacks = [], []
    for k in kommentarer:
        if (k.get("author_association") or "").upper() not in BETRODDA:
            continue
        text = KODBLOCK.sub("", HTML_KOMMENTAR.sub("", (k.get("body") or "").replace("\r\n", "\n")))
        for typ, sha in ACK_RAD.findall(text):
            if sha != head:
                continue
            if typ == "NACK":
                nacks.append(k)
            elif (k.get("state") or "").upper() not in ("CHANGES_REQUESTED", "DISMISSED") \
                    and _fore(k, merged_at):
                acks.append(k)
    if nacks:
        return None, "NACK för head %s" % head[:7]
    if not acks:
        return None, "ingen rad 'Oberoende granskning: ACK %s' från en betrodd författare före mergen" % head[:7]
    return acks[-1], None


def bedom(gh, sha, nr, pr):
    """Bedömningen som skickas som p_auto. auto är true bara när alla villkor håller; varje fel ger skäl."""
    skal = []
    head = ((pr.get("head") or {}).get("sha") or "").lower()
    ut = {"version": 1, "auto": False, "pr": nr, "sha": sha, "head_sha": head or None, "squash": False,
          "ci": "okand", "c_lista": [], "ack_sha": None, "ack_av": None, "ack_url": None, "skal": skal}
    if not SHA.match(head):
        skal.append("PR:ens head saknas")
        return ut
    if pr.get("merge_commit_sha") != sha:
        skal.append("pushen är inte PR:ens merge-commit")
    commit = None
    try:
        code, commit = gh.get("/commits/" + sha)
        if code != 200 or not isinstance(commit, dict):
            raise RuntimeError("commiten kunde inte läsas (HTTP %s)" % code)
        foraldrar = [p.get("sha") for p in commit.get("parents") or []]
        meddelande = ((commit.get("commit") or {}).get("message") or "").replace("\r\n", "\n").strip()
        rubrik = meddelande.split("\n", 1)[0].rstrip()
        # Granskningen av #578 (Qodo): en rebase-merge av en PR med en commit ser ut som en squash (en förälder som
        # inte hör till PR:en). Squash kräver därför bevis, och när bevisen inte räcker blir det ingen auto.
        if len(foraldrar) != 1:
            skal.append("inte en squash (%d föräldrar)" % len(foraldrar))
        elif sha == head:
            skal.append("inte en squash (merge-commiten är PR:ens head)")
        elif not rubrik.endswith(" (#%d)" % nr):
            skal.append("inte bevisat en squash (rubriken slutar inte med (#%d), GitHubs squashform)" % nr)
        elif int(pr.get("commits") or 0) == 1:
            pr_commits = gh.alla("/pulls/%d/commits" % nr)
            if len(pr_commits) != 1:
                raise RuntimeError("PR:ens commits kunde inte läsas (%d av 1)" % len(pr_commits))
            enda = pr_commits[0]
            enda_medd = ((enda.get("commit") or {}).get("message") or "").replace("\r\n", "\n").strip()
            if (enda.get("sha") or "").lower() == sha or not enda_medd or enda_medd == meddelande:
                skal.append("inte bevisat en squash (PR:ens enda commit har samma meddelande, kan vara en rebase-merge)")
            else:
                ut["squash"] = True
        elif int(pr.get("commits") or 0) > 1:
            code, prs = gh.get("/commits/" + foraldrar[0] + "/pulls")
            if code != 200 or not isinstance(prs, list):
                raise RuntimeError("förälderns PR kunde inte slås upp (HTTP %s)" % code)
            if any(int(p.get("number") or 0) == nr for p in prs):
                skal.append("inte en squash (föräldern hör till samma PR, en rebase-merge)")
            else:
                ut["squash"] = True
        else:
            skal.append("inte bevisat en squash (PR:ens antal commits saknas)")
    except RuntimeError as e:
        skal.append(str(e))
    try:
        filer = gh.alla("/pulls/%d/files" % nr)
        if pr.get("changed_files") is not None and len(filer) != int(pr["changed_files"]):
            skal.append("alla ändrade filer kunde inte läsas (%d av %s)" % (len(filer), pr["changed_files"]))
        # Också filerna i själva merge-commiten (det som kom in på main), om de skiljer sig från PR:ens.
        if isinstance(commit, dict):
            filer += [f for f in commit.get("files") or [] if isinstance(f, dict)]
        ut["c_lista"] = c_traffar(filer)
        if ut["c_lista"]:
            skal.append("filer i C-listan")
        ut["egen_kod"] = egen_kod(filer)
        if ut["egen_kod"]:
            skal.append("PR:en ändrar mergevakten själv: " + ", ".join(ut["egen_kod"][:5]))
    except RuntimeError as e:
        skal.append(str(e))
    try:
        runs = gh.alla("/commits/%s/check-runs" % head, "check_runs")
        statusar = gh.alla("/commits/%s/statuses" % head)
        # Senaste statusen per context gäller (GitHub listar nyast först).
        senaste = {}
        for s in statusar:
            senaste.setdefault(s.get("context"), s)
        ut["ci"] = ci_lage(runs, list(senaste.values()))
        ut["ci_antal"] = len(runs) + len(senaste)
        if ut["ci"] != "gron":
            skal.append("CI på head är %s" % ut["ci"])
    except RuntimeError as e:
        skal.append(str(e))
    try:
        kommentarer = gh.alla("/issues/%d/comments" % nr) + gh.alla("/pulls/%d/reviews" % nr)
        if not pr.get("merged_at"):
            raise RuntimeError("PR:ens merged_at saknas")
        k, orsak = ack(kommentarer, head, pr["merged_at"])
        if k is None:
            skal.append(orsak)
        else:
            ut["ack_sha"] = head
            ut["ack_av"] = (k.get("user") or {}).get("login")
            ut["ack_url"] = k.get("html_url")
    except RuntimeError as e:
        skal.append(str(e))
    ut["auto"] = not skal
    return ut


UTAN_AUTO = "--utan-auto"
UTAN_AUTO_SKAL = ("skriptet kördes från den nya commiten eftersom commiten före pushen (github.event.before) "
                  "inte kunde hämtas: ingen auto, en merge bedöms aldrig av sin egen nya kod")


def kor(gh, zeus, sha, utan_auto=False):
    sha = (sha or "").strip().lower()
    if not SHA.match(sha):
        raise RuntimeError("GITHUB_SHA saknas eller är ogiltig")
    nr, login, pr = hitta_pr(gh, sha)
    if nr is None:
        zeus.rapportera(sha, None, None)
        return "%s: push utan PR rapporterad" % sha[:7]
    try:
        auto = bedom(gh, sha, nr, pr)
    except Exception as e:  # bedömningen får aldrig stoppa rapporten: utan auto ställs frågan som förut
        auto = {"version": 1, "auto": False, "pr": nr, "sha": sha, "skal": ["bedömningen misslyckades: %s" % e]}
    if utan_auto:
        auto["auto"] = False
        auto.setdefault("skal", []).append(UTAN_AUTO_SKAL)
    zeus.rapportera(sha, nr, login, auto)
    return "%s: PR #%d (mergad av %s) rapporterad, %s" % (
        sha[:7], nr, login or "okänd",
        "BK-A (ingen fråga)" if auto.get("auto") else "fråga: " + "; ".join(auto.get("skal") or [])[:300])


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if any(a != UTAN_AUTO for a in argv):
        print("mergevakten: okänt argument (bara %s)" % UTAN_AUTO, file=sys.stderr)
        return 2
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    try:
        print(kor(gh, zeus, os.environ.get("GITHUB_SHA", ""), utan_auto=UTAN_AUTO in argv))
    except Exception as e:
        print("mergevakten: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
