"""286: verkställaren mergar en självbyggd PR inom mandat (#556, ombyggd efter #681; designen i #143).

Körs av .github/workflows/zeus-agarbeslut.yml före verkställningen av ägarens ja: var tionde minut och när Kontrakt
blir klart (check_suite togs bort som trigger i Actions-kostnad punkt 6, 2026-11-17). Zeus mergar då en självbyggd PR (211) utan Tobias klick, men bara när alla villkor
håller. Annars görs ingenting, orsaken skrivs i körningens logg och frågan står kvar i beslutskön för Tobias.

Villkoren, i den ordning de prövas:

  databasen   zeus_automerge_kandidater() (286) ger hindret för varje väntande merge_pr-fråga från självbygget:
              nödstoppet av, ett aktivt mandat med automerge och merge (zeus_mandat, som bara Tobias sätter och återkallar;
              rutinmandatet från 253 har bara merge och räcker inte),
              auto-merge inte pausad, en i taget, ordern i Zeus egen cell och granskas, ingen skyddsregel (F36).
              zeus_automerge_besluta prövar samma hinder igen i samma transaktion som beslutet.
  natten      paus vid röd natt (Tobias 2026-11-17): är den senaste körningen av Kontrakt med schedule på main röd
              i något jobb, pågående eller köande, äldre än v.NATT_MAX_ALDER eller på en sha utanför main, prövas
              ingen kandidat och main tas inte in någonstans (v.nattlage). Pausen hävs av nästa gröna nattkörning
              eller av en grön omkörning av den röda nattkörningen i GitHub. Ett API-fel ger samma paus
              (fail-closed); ingen natt alls ger ingen paus bara före v.NATT_INFORD_SENAST. Tobias manuella merge
              påverkas inte.
  PR:en       öppen, mot main, i Zeus eget repo (ingen fork), på självbyggets gren för just ordern.
  C-listan    ingen ändrad fil (också det gamla namnet vid en flytt) ligger i C-listan (C_LISTA nedan): listan i
              AUTONOMI.md, mergevaktens lista (scripts/merge_vakt.c_traffar) och de strängare tilläggen här (allt
              under .github/, cloud/, scripts/, sites-admin/ och supabase/migrations/). Undantaget för workflows
              (#35, Tobias 2026-11-16) gäller Claude, inte Zeus självbygge: WORKFLOW_UNDANTAG_ZEUS är av.
  sökvägar    varje sökväg ska vara kanonisk.
  draft       markeras klar för granskning; prövas igen vid nästa körning.
  efter main  main tas in i grenen (merge, aldrig rebase eller force) och grinden väntar på CI på den nya headen. En
              head som inte är den granskade godtas bara om Gren.verifiera visar att den är den granskade med main
              intagen.
  CI          de obligatoriska kontrollerna är gröna på exakt aktuell head, och ingen annan kontroll är röd.
  kvalitet    ett kvalitetskvitto enligt #681 (scripts/kvalitet.fran_ci) ur CI på exakt head, med C-listan som skyddade
              sökvägar och blockerande granskningsfynd (NACK, changes requested, high/critical) som blockerande. Ett
              AI-utlåtande är aldrig kvalitetsbevis. Riskklassen prövas mot automerge.max_risk i databasen.
  mergeable   mergeable och merge-läget clean.
  en i taget  högst en merge per körning.
  i tur       main tas in i högst en gren åt gången (Actions-kostnad punkt 5, Tobias ja 2026-11-17): kandidaterna
              prövas i fast ordning, lägst PR-nummer (äldst PR) först. Bara den första som ligger efter main får main
              intagen, och bara när ingen självbyggd PR redan har main intagen och CI som startade inom 185 min körs
              (v.Tur, v.TUR_MAX) och ingen av ägarens självbyggda ja-frågor ligger efter main inom sina 72 timmar
              (de går före i 30 min efter att main rörde sig eller frågan besvarades, v.JA_FORETRADE;
              verkställaren tar in main i dem i samma körning). Övriga väntar orörda och kan
              uppdateras och mergas manuellt. Mergen och dess villkor ovan är oförändrade.

Sedan: zeus_automerge_besluta (frågan blir ja med "Zeus beslutade inom mandat", ett leveranskvitto registreras),
squash-merge med exakt head med appen Zeus byggare, zeus_automerge_mergad (mergens sha på kvittot, så att
mergevakten känner igen mergen), zeus_sjalv_mergad och verkstalld. Nekar GitHub mergen läses PR:en igen; är den inte
mergad blir frågan väntande igen (zeus_automerge_atergang).

Efter mergen bevakas CI på main. Blir någon obligatorisk kontroll röd skapar Zeus en revert-PR (git revert av
mergecommiten, en ny commit på en ny gren, aldrig force och aldrig direkt mot main) och zeus_automerge_main_ci
pausar auto-merge. Kommer ingen CI inom 195 minuter (MAIN_CI_MAX) pausas auto-merge också. Pausen hävs när en människa har svarat
eller kvitterat och main är grön igen på en commit efter mergen.

Nycklarna (service-nyckeln, workflowets token och appens nyckel) loggas aldrig. Före migration 286 i drift gör
skriptet ingenting.
"""
import datetime
import fnmatch
import os
import re
import sys
from pathlib import Path, PurePosixPath

HAR = Path(__file__).resolve().parent
if str(HAR) not in sys.path:
    sys.path.insert(0, str(HAR))
import agarbeslut_verkstall as v  # noqa: E402
import kvalitet  # noqa: E402
import merge_vakt  # noqa: E402

AppTokenError = v.AppTokenError

AUTONOMI = "docs/zeus/AUTONOMI.md"

# C-listan i AUTONOMI.md, exakt de sökvägar som står där (tests/test_auto_merge.py jämför med dokumentet).
# En post som slutar med / är en mapp.
C_FRAN_AUTONOMI = (
    ".github/workflows/",
    "docs/zeus/AUTONOMI.md",
    "CLAUDE.md",
    ".claude/",
    ".cursor/",
    "docs/SAMARBETE.md",
    "contracts/",
    "scripts/merge_vakt.py",
    "scripts/agarbeslut_verkstall.py",
    "cloud/sjalvbygge.py",
    "cloud/sjalvvakt.py",
    "cloud/github_app.py",
    "cloud_runtime.py",
    "worker_v1_2.py",
    ".github/workflows/zeus-merge-vakt.yml",
    "docs/cloud/KONTEXT.md",
    "AGENTS.md",
    "docs/ZEUS-UPPDRAG.md",
    "docs/zeus/UPPDRAG.md",
    "docs/BESLUTSKO.md",
    "contracts/zeus/governance.v1.json",
)

# Strängare än dokumentet ("vid tvekan väljs den strängare klassen"), med skälet.
C_EXTRA = (
    # Hela Kommandobryggan (körs med Tobias session) och varje migration: aldrig auto-merge, oavsett klassare.
    ("sites-admin/", "Kommandobryggan körs med ägarens session"),
    ("supabase/migrations/", "en migration i drift kräver ägarens ja (DRIFT_JA.json eller lågriskposten)"),
    # Grindens egna filer och styrdokumenten för drift, kvalitet och roller.
    ("scripts/auto_merge.py", "den här grinden"),
    ("tests/test_auto_merge.py", "den här grindens prov"),
    ("docs/zeus/DRIFT.md", "driftflödet"),
    ("docs/zeus/KVALITET.md", "kvalitetsmodellen (#681)"),
    ("docs/zeus/ROLLER.md", "roller och ägarbeslut"),
    ("scripts/kvalitet.py", "kvalitetskvittot (#681)"),
    # All kod som körs med hemligheter (#556 NACK P1-1): allt under .github/ (workflows, CODEOWNERS, lokala actions),
    # cloud/ (molnadaptern, växelns klient som ger ACK:en, förbedömningen, låsfilerna) och scripts/ (körs med
    # nycklar). tests/test_auto_merge.py härleder mängden ur workflowens run:-rader och importer och kräver att
    # varje sådan fil är C-listad.
    # Undantaget för workflows i AUTONOMI.md och SAMARBETE.md (#35, Tobias 2026-11-16 "workflows ingår också") gäller
    # Claudes merge ("Claude mergar dem som BK-A"), inte självbyggda PR:er; därför står .github/ kvar här. Se
    # WORKFLOW_UNDANTAG_ZEUS nedan.
    (".github/", "workflows, CODEOWNERS och lokala actions"),
    ("cloud/", "molnkod som körs med hemligheter"),
    ("scripts/", "skript som körs med nycklar"),
    # Växeln hämtar nycklar och håller budgettaken.
    ("supabase/functions/", "växeln hanterar nycklar och budgettak"),
    # Den här grinden och proven som håller den och de andra grindarna.
    ("tests/test_agarbeslut.py", "verkställarens prov"),
    ("tests/test_merge_vakt.py", "mergevaktens prov"),
    ("cloud/test_sjalvbygge.py", "självbyggets prov"),
    ("cloud/test_workflow_secret_boundary.py", "den byte-låsta listan över workflowens hemligheter"),
    # Granskningen och ACK:en (zeus_sjalv_granskad), skyddsreglerna (F36), självbyggets sandlåda.
    ("cloud/projektpr.py", "granskningen som ger ACK:en"),
    ("cloud/skydd.py", "skyddsreglerna (F36)"),
    ("cloud/sandlada-sjalv.Dockerfile", "självbyggets sandlåda"),
    ("safety_v2.py", "säkerhetsgrinden"),
    # Proven som zeus-privat-prov kör med hemligheten ZEUS_PRIVAT_TOKEN (Tobias 2026-12-10, Zeus-private).
    ("tests/privat.py", "läser Zeus-private i zeus-privat-prov"),
    ("tests/__init__.py", "paketets __init__ körs före proven i zeus-privat-prov"),
    ("tests/test_migration_347.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_363.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_364.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_366.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_367.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_385.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_migration_386.py", "körs med ZEUS_PRIVAT_TOKEN"),
    ("tests/test_styrdokument.py", "körs med ZEUS_PRIVAT_TOKEN"),
)

# Rotfiler som importeras av kod som körs med hemligheter (härledda av tests/test_auto_merge.py).
C_ROTFILER = ("beslut.py", "browser_controller.py", "desktop_agent_v1_2.py", "efterkontroll.py", "granskning.py",
              "komponent.py", "leverans.py", "mutation.py", "nathamtning.py", "planregler.py", "projekt.py", "rokprov.py", "scb.py",
              "sokvagar.py", "stegkontroll.py", "visuell.py")

# Hantering av hemligheter och nycklar, och beroendelåsningen (samma namn som självbyggets spärr nekar).
C_NAMN = ('.env', '.env.*', '*.env', '*.pem', '*.key', '*.p12', '*.pfx', '*.jks', '*.keystore', '*.crt',
          '*secret*', '*hemlig*', '*nyckel*', '*token*', 'id_rsa*', 'id_ed25519*', 'id_ecdsa*', 'requirements*.txt',
          '.npmrc', '.netrc', '.pypirc')

C_LISTA = tuple(dict.fromkeys(C_FRAN_AUTONOMI + tuple(p for p, _ in C_EXTRA) + C_ROTFILER))

MIGRATIONER = "supabase/migrations/"
# Klientproven körs bara i CI (Kontrakt, utan hemligheter), aldrig med Tobias session.
KLIENTPROV = re.compile(r"^sites-admin/(?:test-[a-z0-9-]+\.cjs|tests/[a-z0-9_-]+\.test\.mjs)$")
# AVSTÄNGT (P3-2): undantaget för klientproven är avstängt, och ett klientprov är C som resten av sites-admin/.
# Orsaken var en workflow som körde PR-kod med en leverantörsnyckel; den är borttagen (#747, Qodo helt borttagen
# 2026-11-25), men undantaget förblir avstängt. Slå på (True) bara efter Tobias uttryckliga ja, och uppdatera då AUTONOMI.md.
KLIENTPROV_UNDANTAG = False
VANLIG_FIL = "100644"   # ett klientprov är BK-A bara som vanlig fil (ingen symlänk, inget körbart läge, ingen submodul)
# #35: undantaget för vanliga workflows (merge_vakt.workflow_orsak: inte en grindworkflow, inga hemligheter eller
# rättigheter i den tolkade YAML-strukturen eller råtexten, inga namnkrockar, allt läst på exakt head). AV: dokumenten ger undantaget till Claude, inte till Zeus självbygge.
# Slå på (True) bara efter Tobias uttryckliga ja för självbygget, och uppdatera då AUTONOMI.md och SAMARBETE.md.
WORKFLOW_UNDANTAG_ZEUS = False

# De obligatoriska kontrollerna på main (jobben i .github/workflows/kontrakt.yml; provet håller listan lika).
OBLIGATORISKA = (
    "Kontrakt, Sites, databas och worker",
    "Kommandobryggans klienttester",
    "Migrationer och självtester (Postgres 16 med Supabase-stubbar)",
    "Växeln (Edge Function)",
)
MAX_FILER = 3000            # GitHub listar högst 3 000 filer för en PR; fler godtas aldrig
# Databasdelens gräns (180 min, Tobias 2026-12-08) plus 15 minuters marginal; var två timmar när gränsen var 120.
MAIN_CI_MAX = datetime.timedelta(minutes=195)
REVERT_GREN = "zeus/revert-%d-%s"


def kanonisk(path):
    """Sant bara för en kanonisk relativ sökväg: inga tomma, "." eller ".."-delar, inget / först eller sist, inga
    blanksteg i kanterna, inga styrtecken eller omvända snedstreck."""
    if not isinstance(path, str) or not path or path != path.strip() or path.startswith("/") or path.endswith("/"):
        return False
    if "\\" in path or any(ord(c) < 32 or ord(c) == 127 for c in path):
        return False
    return all(d not in ("", ".", "..") for d in path.split("/"))


def c_listad(path):
    """None om filen inte ligger i C-listan, annars orsaken. Skiftläget spelar ingen roll (strängare)."""
    if not kanonisk(path):
        return "ogiltig sökväg (inte kanonisk)"
    p = path
    lag = p.lower()
    delar = [d for d in PurePosixPath(lag).parts]
    if any(d == ".git" for d in delar):
        return "ogiltig sökväg"
    for post in C_LISTA:
        mal = post.lower()
        if (mal.endswith("/") and (lag.startswith(mal) or lag == mal.rstrip("/"))) or lag == mal:
            return "C-listan: " + post
    for d in delar:
        for m in C_NAMN:
            if fnmatch.fnmatchcase(d, m):
                return "C-listan: hemligheter och nycklar (" + m + ")"
    return None


def fil_orsak(fil, bara_klientprov=False, innehall=None):
    """None om filen får mergas som BK-A, annars orsaken. bara_klientprov: varje fil i PR:en är ett klientprov.
    innehall: {sökväg: hela filen på exakt head} för varje workflow på den sha:n (merge_vakt.workflow_innehall);
    prövas bara när WORKFLOW_UNDANTAG_ZEUS är på."""
    namn, forra = fil.get("filename"), fil.get("previous_filename")
    if not kanonisk(namn) or (forra is not None and not kanonisk(forra)):
        return "ogiltig sökväg (inte kanonisk)"
    if namn.lower().startswith(merge_vakt.WORKFLOWS):
        if not WORKFLOW_UNDANTAG_ZEUS:
            return "C-listan: .github/workflows/ (undantaget för workflows gäller Claude, inte självbygget)"
        o = merge_vakt.workflow_orsak(fil, (innehall or {}).get(namn), innehall)
        if o:
            return o
        for d in PurePosixPath(namn.lower()).parts:
            for m in C_NAMN:
                if fnmatch.fnmatchcase(d, m):
                    return "C-listan: hemligheter och nycklar (" + m + ")"
        return None
    if KLIENTPROV.match(namn) and forra is None and fil.get("status") in ("added", "modified"):
        if not KLIENTPROV_UNDANTAG:
            return "C-listan: undantaget för klientproven är avstängt (P3-2)"
        if not bara_klientprov:
            return "C-listan: klientprovet %s är BK-A bara när ingen annan fil ändras" % namn
        if fil.get("mode") != VANLIG_FIL:
            return "C-listan: klientprovet %s är inte en vanlig fil (läge %s)" % (namn, fil.get("mode") or "okänt")
        return None
    for p in (forra, namn):
        if p is not None and (o := c_listad(p)):
            return o
    return None


# ---------------------------------------------------------------- databasen

class Zeus(v.Zeus):
    """Verkställarens Zeus (verkstall, sjalv_mergad) och auto-mergens RPC:er (286)."""

    def _rpc(self, namn, body, fel):
        code, svar = v._req(self.url + "/rest/v1/rpc/" + namn, "POST", self.h, body)
        if code != 200:
            raise RuntimeError("%s (HTTP %s): %s" % (fel, code, (svar or {}).get("message") if isinstance(svar, dict) else svar))
        return svar

    def lage(self):
        code, svar = v._req(self.url + "/rest/v1/rpc/zeus_automerge_lage", "POST", self.h, {})
        if code == 404:
            return None     # 286 är inte i drift
        if code != 200 or not isinstance(svar, dict):
            raise RuntimeError("auto-mergens läge kunde inte läsas (HTTP %s)" % code)
        return svar

    def kandidater(self):
        svar = self._rpc("zeus_automerge_kandidater", {}, "kandidaterna kunde inte läsas")
        if not isinstance(svar, list):
            raise RuntimeError("kandidaterna har fel form")
        return svar

    def besluta(self, fraga, head, gren, kvalitet_, filer, motivering):
        return int(self._rpc("zeus_automerge_besluta", {"p_fraga": fraga, "p_head": head, "p_gren": gren,
                                                        "p_kvalitet": kvalitet_, "p_filer": filer,
                                                        "p_motivering": motivering}, "databasen nekade auto-mergen"))

    def verifierad_head(self, fraga, head):
        return self._rpc("zeus_automerge_verifierad_head", {"p_fraga": fraga, "p_head": head},
                         "den verifierade headen kunde inte registreras")

    def gron_igen(self, am, sha):
        return self._rpc("zeus_automerge_gron_igen", {"p_id": am, "p_sha": sha}, "grön main kunde inte rapporteras")

    def atergang(self, am, orsak):
        return self._rpc("zeus_automerge_atergang", {"p_id": am, "p_orsak": orsak[:2000]}, "beslutet kunde inte återgå")

    def mergad(self, am, sha):
        return self._rpc("zeus_automerge_mergad", {"p_id": am, "p_merge_sha": sha}, "mergen kunde inte loggas")

    def main_ci(self, am, lage, revert_pr, text):
        return self._rpc("zeus_automerge_main_ci", {"p_id": am, "p_lage": lage, "p_revert_pr": revert_pr,
                                                     "p_text": enrad(text)}, "CI på main kunde inte rapporteras")


def enrad(text, langd=300):
    """Ett stycke utan radbrytningar, högst langd tecken (frågans femradersgräns får aldrig stoppa pausen)."""
    return " ".join(str(text or "").split())[:langd]


# ---------------------------------------------------------------- GitHub

class LatGitHub:
    """GitHub med appens nyckel (Zeus byggare), hämtad först när den behövs. En merge och en PR med appens nyckel
    startar Kontrakt och mergevakten på main; workflowets egen token startar inga workflows."""

    def __init__(self, token_fn):
        self._token_fn, self._gh = token_fn, None

    def _g(self):
        if self._gh is None:
            self._gh = v.GitHub(self._token_fn())
        return self._gh

    def get(self, path):
        return self._g().get(path)

    def call(self, method, path, body=None):
        return self._g().call(method, path, body)


def fillagen(gh, sha):
    """{sökväg: läge} för hela trädet på exakt sha (GitHubs tree-API), eller None om trädet inte kunde läsas helt."""
    code, svar = gh.get("/git/trees/%s?recursive=1" % sha)
    if code != 200 or not isinstance(svar, dict) or svar.get("truncated") or not isinstance(svar.get("tree"), list):
        return None
    return {t.get("path"): t.get("mode") for t in svar["tree"] if isinstance(t, dict)}


def andrade_filer(gh, nr):
    """Alla filer som PR:en ändrar (GitHubs poster med filename, status och previous_filename). Ger (filer, fel)."""
    filer, sida = [], 1
    while True:
        code, svar = gh.get("/pulls/%d/files?per_page=100&page=%d" % (nr, sida))
        if code != 200 or not isinstance(svar, list):
            return None, "PR:ens filer kunde inte läsas (HTTP %s)" % code
        for f in svar:
            if not isinstance(f, dict) or not isinstance(f.get("filename"), str):
                return None, "PR:ens fillista har fel form"
            filer.append(f)
        if len(svar) < 100:
            break
        sida += 1
        if sida > MAX_FILER // 100:
            return None, "PR:en ändrar fler än %d filer" % MAX_FILER
    if not filer:
        return None, "PR:en ändrar inga filer"
    return filer, None


def kontroller(gh, sha):
    """{namn: (status, conclusion)} för den senaste körningen av varje kontroll på exakt den här commiten."""
    senaste, sida = {}, 1
    while sida <= 5:
        code, svar = gh.get("/commits/%s/check-runs?per_page=100&page=%d" % (sha, sida))
        if code != 200 or not isinstance(svar, dict):
            return None
        runs = svar.get("check_runs") or []
        for r in runs:
            namn = r.get("name")
            if not isinstance(namn, str):
                continue
            # En obligatorisk kontroll räknas bara från GitHub Actions; en annan app med samma namn räknas inte som
            # grön (men en röd körning från vilken app som helst räknas som röd, se ci_lage).
            if namn in OBLIGATORISKA and ((r.get("app") or {}).get("slug") != "github-actions"):
                if r.get("status") == "completed" and r.get("conclusion") not in v.GRON:
                    namn = "%s (annan app)" % namn
                else:
                    continue
            if namn not in senaste or (r.get("id") or 0) > senaste[namn][0]:
                senaste[namn] = (r.get("id") or 0, r.get("status"), r.get("conclusion"))
        if len(runs) < 100:
            break
        sida += 1
    return {k: (s, c) for k, (_, s, c) in senaste.items()}


def kontrollkorningar(gh, sha):
    """Råa check runs på exakt sha, i den form som scripts/kvalitet.fran_ci läser (head_sha, app.id, namn, status)."""
    alla, sida = [], 1
    while sida <= 5:
        code, svar = gh.get("/commits/%s/check-runs?per_page=100&page=%d" % (sha, sida))
        if code != 200 or not isinstance(svar, dict):
            return None
        runs = svar.get("check_runs") or []
        alla += [r for r in runs if isinstance(r, dict)]
        if len(runs) < 100:
            break
        sida += 1
    return alla


def blockerande_fynd(gh, nr, head):
    """Sant om PR:en har ett blockerande granskningsfynd, med samma regler som mergevakten (merge_vakt.bedom): NACK,
    changes requested eller ett fynd märkt high/critical. Ett saknat AI-svar är inget fynd (#681). Ger None om
    granskningarna inte kunde läsas."""
    try:
        kommentarer = []
        for path in ("/issues/%d/comments" % nr, "/pulls/%d/reviews" % nr, "/pulls/%d/comments" % nr):
            sida = 1
            while sida <= merge_vakt.MAX_SIDOR:
                code, svar = gh.get("%s?per_page=100&page=%d" % (path, sida))
                if code != 200 or not isinstance(svar, list):
                    return None
                kommentarer += [(path, c) for c in svar if isinstance(c, dict)]
                if len(svar) < 100:
                    break
                sida += 1
    except RuntimeError:
        return None
    reviews = [c for p, c in kommentarer if p.endswith("/reviews") and c.get("state") != "DISMISSED"]
    dismissed = {c.get("id") for p, c in kommentarer if p.endswith("/reviews") and c.get("state") == "DISMISSED"}
    inline = [c for p, c in kommentarer if p.endswith("/pulls/%d/comments" % nr)]
    _, orsak = merge_vakt.ack([c for p, c in kommentarer if not p.endswith("/pulls/%d/comments" % nr)], head)
    if orsak and orsak.startswith("NACK"):
        return True
    if any(c.get("state") == "CHANGES_REQUESTED" for c in reviews):
        return True
    if any(merge_vakt.HIGH.search(c.get("body") or "") for c in reviews):
        return True
    return any(c.get("pull_request_review_id") not in dismissed and merge_vakt.HIGH.search(c.get("body") or "")
               for c in inline)


def ci_lage(gh, sha, bara_obligatoriska=False):
    """('gron' | 'vantar' | 'rod', detalj). Grön kräver att varje obligatorisk kontroll finns, är klar och grön på
    exakt sha, och (före merge) att ingen annan kontroll på sha är röd."""
    k = kontroller(gh, sha)
    if k is None:
        return "vantar", "kontrollerna kunde inte läsas"
    granskas = k if not bara_obligatoriska else {n: x for n, x in k.items() if n in OBLIGATORISKA}
    roda = sorted(n for n, (s, c) in granskas.items() if s == "completed" and c not in v.GRON)
    if roda:
        return "rod", ", ".join(roda[:5])
    saknas = [n for n in OBLIGATORISKA if n not in k]
    if saknas:
        return "vantar", "saknas: " + ", ".join(saknas)
    korda = sorted(n for n, (s, _) in granskas.items() if s != "completed")
    if korda:
        return "vantar", "körs: " + ", ".join(korda[:5])
    return "gron", ""


# ---------------------------------------------------------------- grinden

def _uppdatera(gren, pr, nr, granskad):
    """Efter main eller konflikt: main tas in i grenen (aldrig rebase eller force); grinden väntar sedan på CI."""
    head, ref = pr["head"]["sha"], pr["head"].get("ref")
    if gren is None:
        return "#%d ligger efter main; git-arbetet saknas, väntar" % nr
    try:
        if head != granskad:
            fel = v._avvikelse(gren, pr, nr, {"head_sha": granskad})
            if fel:
                return "#%d: ingen auto-merge: headen är inte den granskade med main intagen (%s)" % (nr, fel)
        h, main = gren.hamta(nr, ref)
        if h != head:
            return "#%d: grenen ändrades under körningen; prövas igen" % nr
        ny = gren.uppdatera(nr, ref, granskad, head, main, v._head_repo(pr))
    except v.Avvikelse as e:
        return "#%d: ingen auto-merge: main kan inte tas in säkert (%s)" % (nr, e)
    except v.PushNekad:
        return "#%d ligger efter main och appen fick inte pusha; väntar" % nr
    except (RuntimeError, AppTokenError) as e:
        return "#%d ligger efter main och kunde inte uppdateras nu (%s); väntar" % (nr, e)
    return "#%d: main togs in (%s); väntar på CI på den nya headen" % (nr, (ny or "via GitHub")[:7])


def hantera(gh, skriv, zeus, k, gren, tur=None, nu=None):
    """En kandidat. Mergar bara när alla villkor håller; annars en rad med orsaken och ingen ändring.
    Med tur (kor) tas main inte in direkt: kandidaten ställs i kön och Tur.kor tar in main i nästa i tur."""
    nr, granskad = k.get("pr_nummer"), k.get("granskad_head")
    if type(nr) is not int or nr <= 0 or not isinstance(granskad, str) or not v.SHA.fullmatch(granskad):
        return "kandidat %s: fel form; ingen auto-merge" % k.get("fraga")
    if k.get("hinder"):
        return "#%d: ingen auto-merge: %s" % (nr, k["hinder"])
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200 or not isinstance(pr, dict):
        return "#%d kunde inte läsas (HTTP %s)" % (nr, code)
    if pr.get("merged") or pr.get("state") != "open":
        return "#%d är inte öppen; verkställaren tar frågan" % nr
    if (pr.get("base") or {}).get("ref") != "main":
        return "#%d: ingen auto-merge: PR:en går inte mot main" % nr
    if v._ar_fork(v._head_repo(pr)):
        return "#%d: ingen auto-merge: headen ligger i ett annat repo" % nr
    ref = pr["head"].get("ref")
    if not isinstance(ref, str) or not v.SJALV_GREN.fullmatch(ref):
        return "#%d: ingen auto-merge: grenen är ingen självbyggd gren" % nr
    if not ref.startswith("zeus/s-%s-" % str(k.get("order_id") or "")[:8]):
        return "#%d: ingen auto-merge: grenen %s hör inte till ordern" % (nr, ref)
    filer, fel = andrade_filer(gh, nr)
    if fel:
        return "#%d: ingen auto-merge: %s" % (nr, fel)
    head = pr["head"]["sha"]
    bara_prov = all(isinstance(f.get("filename"), str) and KLIENTPROV.match(f["filename"]) for f in filer)
    if bara_prov and KLIENTPROV_UNDANTAG:
        lagen = fillagen(gh, head)
        filer = [dict(f, mode=(lagen or {}).get(f["filename"])) for f in filer]
    # #35: workflowens innehåll läses på exakt head bara när undantaget är på (annars är varje workflow C).
    innehall = merge_vakt.workflow_innehall(gh, filer, head) if WORKFLOW_UNDANTAG_ZEUS else None
    c = ["%s (%s)" % (f["filename"], o) for f in filer if (o := fil_orsak(f, bara_prov, innehall))]
    if c:
        return "#%d: ingen auto-merge: BK-C, filer i C-listan ändras: %s; Tobias beslutar" % (nr, "; ".join(c[:5]))
    if pr.get("draft"):
        code, _ = gh.graphql("mutation($id:ID!){markPullRequestReadyForReview(input:{pullRequestId:$id}){clientMutationId}}",
                             {"id": pr["node_id"]})
        return "#%d markerad klar för granskning (HTTP %s); prövas vid nästa körning" % (nr, code)
    head, state = pr["head"]["sha"], pr.get("mergeable_state")
    if state in ("behind", "dirty"):
        if tur is None:
            return _uppdatera(gren, pr, nr, granskad)
        tur.efter[nr] = lambda: _uppdatera(gren, pr, nr, granskad)
        return "#%d ligger efter main; main tas in när den står i tur (en uppdatering åt gången)" % nr
    if head != granskad:
        if gren is None:
            return "#%d: ingen auto-merge: headen är inte den granskade och git-arbetet saknas" % nr
        fel = v._avvikelse(gren, pr, nr, {"head_sha": granskad})
        if fel:
            return "#%d: ingen auto-merge: ändrad efter granskningen (%s)" % (nr, fel)
    lage, detalj = ci_lage(gh, head)
    if lage == "rod" and (rad := v.etikett_igen(gh, lambda: skriv, nr, pr, head)):
        return rad
    if lage != "gron":
        if tur is not None and lage == "vantar" and detalj.startswith("körs"):
            # main intagen och CI körs: den håller turen, men bara om CI startade nyligen (M1, v.TUR_MAX)
            if v.startad_nyligen(kontrollkorningar(gh, head) or [],
                                 nu or datetime.datetime.now(datetime.timezone.utc)):
                tur.pa_vag.add(nr)
            else:
                detalj += "; " + v.HANGD
        return "#%d väntar: CI %s på %s (%s)" % (nr, "röd" if lage == "rod" else "inte klar", head[:7], detalj)
    if pr.get("mergeable") is not True or state != "clean":
        return "#%d väntar: merge-läget är %s" % (nr, state)
    # #681: kvalitetskvittot byggs bara ur CI på exakt head; ett AI-utlåtande räknas aldrig.
    runs = kontrollkorningar(gh, head)
    blockerare = blockerande_fynd(gh, nr, head)
    if runs is None or blockerare is None:
        return "#%d väntar: kontrollerna eller granskningarna kunde inte läsas" % nr
    skyddade = merge_vakt.c_traffar(filer, innehall)
    kv = kvalitet.fran_ci(filer, runs, head, protected=skyddade, ci_gron=True, blockerande_fynd=blockerare)
    if not kvalitet.giltig(kv, head):
        return "#%d: ingen auto-merge: kvalitetskvittot (#681) håller inte (risk %s%s)" % (
            nr, kv.get("riskklass"), ", blockerande fynd" if blockerare else "")
    if kv["riskklass"] == "kritisk":
        return "#%d: ingen auto-merge: kritisk kvalitetsrisk kräver Tobias beslut" % nr
    mot = ("CI grön på exakt head %s (%s), kvalitetskvitto #681 risk %s, ingen skyddsregel, ingen fil i C-listan "
           "(%d filer)." % (head[:7], ", ".join(OBLIGATORISKA), kv["riskklass"], len(filer)))
    try:
        if head != granskad:
            # Gren.verifiera höll ovan: headen är den granskade med main intagen. Databasen godtar bara en sådan.
            zeus.verifierad_head(k["fraga"], head)
        am = zeus.besluta(k["fraga"], head, ref, kv, [f["filename"] for f in filer], mot)
    except RuntimeError as e:
        return "#%d: ingen auto-merge: %s" % (nr, e)
    try:
        code, svar = skriv.call("PUT", "/pulls/%d/merge" % nr, {"merge_method": "squash", "sha": head})
    except AppTokenError as e:
        code, svar = 0, {"message": "appens nyckel: %s" % e}
    if code == 200 and isinstance(svar, dict) and svar.get("merged") and v.SHA.fullmatch(str(svar.get("sha"))):
        return MERGAD + _rapportera(zeus, am, k, nr, head, svar["sha"])
    # Läs PR:en igen innan beslutet återgår: mergen kan ha gått igenom trots ett fel i svaret.
    code2, nu_pr = gh.get("/pulls/%d" % nr)
    if code2 == 200 and isinstance(nu_pr, dict) and nu_pr.get("merged"):
        v.markera_mergad()   # PR:en är mergad på GitHub: arbetsläget synkas oavsett kvittot nedan
        bevis = _mergebelagg(nu_pr, nr, head)
        if bevis is None:
            return "#%d: avvikande mergeidentitet; beslutet står kvar, inget auto-mergkvitto skrivs" % nr
        return MERGAD + _rapportera(zeus, am, k, nr, head, bevis["merge_sha"], markera=False)
    if code2 != 200 or not isinstance(nu_pr, dict):
        return "#%d: mergens utfall är okänt (HTTP %s, sedan %s); beslutet står kvar och prövas nästa körning" % (
            nr, code, code2)
    zeus.atergang(am, "GitHub nekade mergen (HTTP %s: %s)" % (code, (svar or {}).get("message", "")[:200]))
    return "#%d kunde inte mergas nu (HTTP %s); frågan väntar igen" % (nr, code)


MERGAD = "MERGAD "   # en merge per körning: kor slutar efter den första


class RapportFel(RuntimeError):
    """GitHub har bekräftat mergen men rapporten till databasen kastade. kor slutar ändå (en merge per körning)."""


def _rapportera(zeus, am, k, nr, head, merge_sha, markera=True):
    """Qodo på 300acfea (Q2): mergen markeras för synken när GitHub har bekräftat den, före och oberoende av
    rapporten. Felhanteringen är densamma; ett fel i rapporten kommer som RapportFel."""
    if markera:
        v.markera_mergad()
    try:
        return _efter_merge(zeus, am, k, nr, head, merge_sha)
    except Exception as e:  # noqa: BLE001  samma fel, men kor vet att mergen gick igenom
        raise RapportFel("#%d mergad som %s, men rapporten misslyckades: %s" % (nr, merge_sha[:7], e)) from e


def _efter_merge(zeus, am, k, nr, head, merge_sha, redan=False):
    """Mergen loggas först (zeus_sjalvandring, bevakningen av main), sedan ordern och frågan."""
    zeus.mergad(am, merge_sha)
    zeus.sjalv_mergad(k["order_id"], k["granskad_head"])
    text = ("Zeus beslutade inom mandat (286): PR #%d squash-mergad som %s efter grön CI och kvalitetskvitto (#681) "
            "på %s." % (nr, merge_sha[:7], head[:7]))
    try:
        zeus.verkstall(k["fraga"], "verkstalld", text)
    except RuntimeError:
        if not redan:
            raise
    return "#%d auto-mergad som %s" % (nr, merge_sha[:7])


def _mergebelagg(pr, nr, head):
    """Återhämtning kräver faktisk merge av exakt beslutad kod i rätt repo."""
    if v._head_repo(pr) != v.REPO:
        return None
    bevis = merge_vakt.merge_identity(pr, nr, pr.get("merge_commit_sha"))
    return bevis if bevis is not None and bevis["head_sha"] == head else None


def stada(gh, zeus, lage):
    """Ett beslut utan rapporterad merge (körningen avbröts): mergad PR rapporteras, annars återgår frågan."""
    ut = []
    for b in lage.get("beslutade") or []:
        nr = b["pr_nummer"]
        code, pr = gh.get("/pulls/%d" % nr)
        if code != 200 or not isinstance(pr, dict):
            ut.append("beslut %s: #%d kunde inte läsas (HTTP %s)" % (b["id"], nr, code))
            continue
        if pr.get("merged"):
            bevis = _mergebelagg(pr, nr, b["head_sha"])
            if bevis is None:
                ut.append("beslut %s: #%d har avvikande mergeidentitet; inget auto-mergkvitto skrivs" % (b["id"], nr))
                continue
            ut.append(_efter_merge(zeus, b["id"], {**b, "fraga": b["fraga"]}, nr, b["head_sha"],
                                   bevis["merge_sha"], redan=True))
        else:
            zeus.atergang(b["id"], "körningen avbröts före mergen")
            ut.append("beslut %s: #%d mergades inte; frågan väntar igen" % (b["id"], nr))
    return ut


def skapa_revert(gren, skriv, nr, merge_sha):
    """En revert-PR för mergecommiten: ny commit ovanpå main på en ny gren, aldrig force, aldrig direkt mot main.
    Ger PR-numret. Kastar Avvikelse eller RuntimeError när den inte kan skapas."""
    if not v.SHA.fullmatch(merge_sha):
        raise v.Avvikelse("ogiltig sha")
    djup = gren.git("rev-parse", "--is-shallow-repository").stdout.strip() == "true"
    gren.git("fetch", "--no-tags", "--quiet", *(["--unshallow"] if djup else []), gren.remote,
             "+refs/heads/main:refs/zeus/main", token=gren.las_token)
    main = gren._sha("refs/zeus/main")
    if gren.git("merge-base", "--is-ancestor", merge_sha, main, ok=(0, 1, 128)).returncode != 0:
        raise v.Avvikelse("mergecommiten %s finns inte på main" % merge_sha[:7])
    foraldrar = gren.git("rev-list", "--parents", "-n", "1", merge_sha).stdout.split()[1:]
    d = gren._worktree(main)
    try:
        args = ["revert", "--no-edit"] + (["-m", "1"] if len(foraldrar) > 1 else []) + [merge_sha]
        if gren.git(*args, cwd=d, ok=(0, 1)).returncode != 0:
            gren.git("revert", "--abort", cwd=d, ok=(0, 128))
            raise v.Avvikelse("återställningen krockar med senare ändringar på main")
        ny = gren.git("rev-parse", "HEAD", cwd=d).stdout.strip()
    finally:
        gren._bort(d)
    grennamn = REVERT_GREN % (nr, merge_sha[:8])
    if gren.git("ls-remote", gren.remote, "refs/heads/" + grennamn, token=gren.las_token).stdout.strip():
        raise v.Avvikelse("grenen %s finns redan" % grennamn)
    token = gren.skriv_token() if gren.skriv_token else None
    if gren.git("push", "--quiet", "--no-verify", gren.push_remote, "%s:refs/heads/%s" % (ny, grennamn),
                token=token, ok=(0, 1, 128)).returncode != 0:
        raise RuntimeError("revert-grenen kunde inte pushas")
    code, svar = skriv.call("POST", "/pulls", {
        "title": "Återställ #%d (main röd efter auto-merge)" % nr, "head": grennamn, "base": "main",
        "body": ("Zeus mergade #%d (%s) inom mandat och CI på main blev röd. Den här PR:en återställer mergecommiten med "
                 "git revert; historiken på main ändras inte. Auto-merge är pausad tills en människa har svarat i "
                 "beslutskön." % (nr, merge_sha[:7]))})
    if code != 201 or not isinstance(svar, dict) or type(svar.get("number")) is not int:
        raise RuntimeError("revert-PR:en kunde inte öppnas (HTTP %s)" % code)
    return svar["number"]


def bevaka(gh, skriv, zeus, gren, lage, nu):
    """CI på main efter varje auto-merge: grön blir klar; röd ger revert-PR och paus; ingen CI inom MAIN_CI_MAX ger paus."""
    ut = []
    for b in lage.get("bevaka") or []:
        nr, sha = b["pr_nummer"], b["merge_sha"]
        ci, detalj = ci_lage(gh, sha, bara_obligatoriska=True)
        if ci == "gron":
            zeus.main_ci(b["id"], "gron", None, "")
            ut.append("main grön efter #%d (%s)" % (nr, sha[:7]))
        elif ci == "rod":
            try:
                revert = skapa_revert(gren, skriv, nr, sha) if gren is not None else None
                text = "Röd på main: %s." % detalj
            except (v.Avvikelse, RuntimeError, AppTokenError) as e:
                revert, text = None, "Röd på main: %s. Revert-PR:en kunde inte skapas: %s." % (detalj, e)
            zeus.main_ci(b["id"], "rod", revert, text)
            ut.append("main röd efter #%d; auto-merge pausad%s" % (nr, " (revert-PR #%d)" % revert if revert else ""))
        else:
            mergad = datetime.datetime.fromisoformat(str(b["mergad_at"]).replace("Z", "+00:00"))
            if nu - mergad > MAIN_CI_MAX:
                zeus.main_ci(b["id"], "saknas", None, "Ingen CI på main inom 195 minuter (%s)." % detalj)
                ut.append("ingen CI på main efter #%d; auto-merge pausad" % nr)
            else:
                ut.append("väntar på CI på main efter #%d (%s)" % (nr, detalj))
    ut += gron_igen(gh, zeus, lage)
    return ut


def gron_igen(gh, zeus, lage):
    """En pausad auto-merge: när main är grön igen på en commit efter den röda mergen rapporteras det. Pausen hävs
    först när också en människa har tittat (svar på frågan eller kvittering), vilket databasen håller."""
    ut = []
    pausade = [b for b in lage.get("pausade") or [] if not b.get("gron_igen")]
    if not pausade:
        return ut
    # M1': main-headen läses entydigt ur refs/heads/main (en tagg som heter main kan inte ge sha:n).
    main = v.main_sha(gh)
    if main is None:
        return ["main kunde inte läsas (refs/heads/main); pausen står kvar"]
    ci, detalj = ci_lage(gh, main, bara_obligatoriska=True)
    for b in pausade:
        nr, sha = b["pr_nummer"], b["merge_sha"]
        if main == sha:
            ut.append("pausad efter #%d: main är fortfarande den röda mergen" % nr)
            continue
        code, jfr = gh.get("/compare/%s...%s" % (sha, main))
        if code != 200 or not isinstance(jfr, dict) or jfr.get("status") != "ahead":
            ut.append("pausad efter #%d: main %s ligger inte efter mergen" % (nr, main[:7]))
        elif ci != "gron":
            ut.append("pausad efter #%d: main %s är inte grön (%s)" % (nr, main[:7], detalj))
        else:
            zeus.gron_igen(b["id"], main)
            ut.append("main grön igen efter #%d (%s); pausen hävs när en människa har tittat" % (nr, main[:7]))
    return ut


def kor(gh, skriv, zeus, gren, nu, tur=None):
    lage = zeus.lage()
    if lage is None:
        print("auto-merge: migration 286 är inte i drift; ingenting görs")
        return 0
    fel = 0
    for steg in (lambda: stada(gh, zeus, lage), lambda: bevaka(gh, skriv, zeus, gren, lage, nu)):
        try:
            for rad in steg():
                print("auto-merge: " + rad)
        except Exception as e:  # noqa: BLE001  ett fel här får inte stoppa resten
            fel += 1
            print("auto-merge: %s" % e, file=sys.stderr)
    tur = v.Tur() if tur is None else tur
    mergad = paus = False
    kandidater = sorted(zeus.kandidater(), key=_ordning)
    if kandidater:
        # Paus vid röd natt (Tobias 2026-11-17): ingen merge och ingen intagning av main när den senaste natten på
        # main inte är klar och grön, eller när läget inte kunde läsas (fail-closed, v.nattlage).
        paus, rad = v.nattlage(gh, nu or datetime.datetime.now(datetime.timezone.utc))
        print("auto-merge: " + rad)
        if paus:
            kandidater = []
    for k in kandidater:
        try:
            rad = hantera(gh, skriv, zeus, k, gren, tur, nu)
            print("auto-merge: " + rad.removeprefix(MERGAD))
            if rad.startswith(MERGAD):
                mergad = True
                print("auto-merge: en merge per körning; nästa prövas när CI på main är klar")
                break
        except Exception as e:  # noqa: BLE001  en kandidat får inte stoppa de andra
            fel += 1
            print("auto-merge: fråga %s: %s" % (k.get("fraga"), e), file=sys.stderr)
            if isinstance(e, RapportFel):
                mergad = True   # mergen gick igenom: ingen merge till och ingen uppdatering i den här körningen
                break
    if not mergad and not paus:
        # Paus vid röd natt: ingen intagning av main heller.
        # Punkt 5: main tas in i högst en gren, och bara när ingen självbyggd PR redan är på väg.
        try:
            if tur.efter and not tur.pa_vag:
                pa_vag, efter = v.sjalv_lage(gh, zeus.fragor(), nu)
                tur.pa_vag |= pa_vag
                ja_efter = v.ja_fore(gh, efter, nu) if not tur.pa_vag else set()
                if ja_efter:
                    # M2: ägarens ja går före (72-timmarsgränsen); verkställaren tar in main i samma körning.
                    # Q4: bara inom v.JA_FORETRADE efter att main rörde sig eller frågan besvarades.
                    print("auto-merge: en uppdatering åt gången: ägarens ja %s ligger efter main och går före; "
                          "%s väntar" % (", ".join("#%d" % n for n in sorted(ja_efter)),
                                         ", ".join("#%d" % n for n in sorted(tur.efter))))
                    tur.efter.clear()
            for rad in tur.kor():
                print("auto-merge: " + rad)
            fel += tur.fel
        except Exception as e:  # noqa: BLE001
            fel += 1
            print("auto-merge: uppdateringen: %s" % e, file=sys.stderr)
    tur.efter.clear()
    tur.spara()
    return 1 if fel else 0


def _ordning(k):
    """Punkt 5: kandidaterna i fast ordning, lägst PR-nummer (äldst PR) först; fel form sist."""
    nr = k.get("pr_nummer")
    return (0, nr) if type(nr) is int else (1, 0)


def main():
    gh = v.GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    gren = v.Gren(v.ROOT, "https://github.com/%s.git" % v.REPO, las_token=os.environ["GITHUB_TOKEN"],
                  skriv_token=v.app_token, uppdatera_via_api=v.uppdatera_via_api)
    return kor(gh, LatGitHub(v.app_token), zeus, gren, datetime.datetime.now(datetime.timezone.utc),
               v.Tur(os.environ.get(v.TUR_MILJO)))


if __name__ == "__main__":
    sys.exit(main())
