"""Verkställer ägarens ja i beslutskön (183) för frågor av typen merge_pr.

Körs av .github/workflows/zeus-agarbeslut.yml: direkt när Tobias svarar ja (databasen startar
workflowet) och på schema som reserv. För varje fråga med svaret ja:

- PR:en redan mergad            -> verkstalld
- PR:en stängd                  -> misslyckad
- utkast                        -> markeras klar för granskning, mergas vid nästa körning
- efter main (behind)           -> väntar; Claude uppdaterar grenen (en push med workflowets
                                   token startar inte CI), sedan mergas den vid nästa körning.
                                   Självbyggda PR:er uppdateras av verkställaren, se nedan.
- konflikt (dirty)              -> misslyckad, Claude löser konflikten och frågar igen
                                   (självbyggda PR:er: se nedan)
- CI röd                        -> väntar; efter 72 timmar utan grön CI -> misslyckad
- CI grön och clean             -> squash-merge med exakt head, -> verkstalld

En väntande fråga (inget svar än) vars PR har mergats eller stängts utanför kön blir inaktuell.

211 (självbygget, docs/plan/SJALVBYGGE.md): en fråga som hör till en order i Zeus egen cell har en rad i
zeus_sjalvbygge_pr med orderns id och den head som CI och granskaren godkände (R). Då mergas bara R, eller en
head som bevisligen bara har tagit in main i R. Efter mergen rapporteras den med zeus_sjalv_mergad(order, R),
så att ordern blir godkänd och nästa del planeras; den faktiskt mergade headen står i verkställningstexten.
Rapporten görs före verkstalld; misslyckas den står frågan kvar som ja och nästa körning rapporterar igen.

Ligger en självbyggd PR efter main (behind) eller har den konflikt (dirty) tar verkställaren själv in main i
grenen (merge, aldrig rebase eller force), men bara i nästa PR i tur (Tur nedan, Actions-kostnad punkt 5: en
uppdatering åt gången, lägst PR-nummer först). Först avvisas PR:en om den granskade headen ändrar sites-admin/build.mjs
eller har en symlänk eller submodul under sites-admin/ eller contracts/ (som bygget läser); inget byggs då. En konflikt som bara gäller genererade
filer löses med mains version; annan konflikt ger misslyckad. Sedan byggs de genererade filerna (GENERERADE) om
med mains egen sites-admin/build.mjs (aldrig PR:ens). Pushen görs med appen Zeus byggare så att CI startar. Nekas
den (appen saknar Workflows, så en merge som tar in ändrade workflows kan nekas) och GitHubs update-branch inte
heller går, väntar frågan på att Claude uppdaterar grenen. Gränsen är 72 timmar efter ja, och den gäller före
allt annat i den vägen: även ett tillfälligt fel (git, nätet, appens nyckel) ger väntar fram till gränsen.
Nästa körning provar den nya headen. En head som inte är R godtas bara om samma prov håller för den, och provet
görs om vid varje körning utan sparat läge:

- headen ligger i samma repo (ingen fork) och R finns i headens historik,
- ingen symlänk eller submodul under sites-admin/ eller contracts/ i R eller headen, och R ändrar inte
  sites-admin/build.mjs,
- headens träd är, utom de genererade filerna, exakt det träd som git merge-tree ger för R och den main-commit
  som headen har tagit in (M = merge-base(head, main): den senaste main-commiten i headens historik, och
  nuvarande main när headen är exakt merge(R, main)). En konflikt mellan R och M utanför de genererade
  filerna avvisar headen. Så kan en granskad ändring inte flyttas till ett annat ställe i en fil,
- de genererade filerna är byggda från källan (M:s sites-admin/build.mjs --check, som ska ge beskedet
  "<sida> är aktuell" för varje sida; ett tyst exit 0 godtas inte).

build.mjs körs med bara PATH, HOME och LC_ALL i miljön. Det är ingen sandlåda: node kan läsa föräldraprocessens
miljö (till exempel via /proc), därför körs bara mains egen byggfil.

Paus vid röd natt (Tobias 2026-11-17, nattlage nedan): är den senaste nattkörningen av Kontrakt på main inte klar
och grön (röd i något jobb, pågående, för gammal), eller går läget inte att läsa, rörs ingen självbyggd PR med ja i den
körningen (ingen merge, ingen intagning av main); en PR som redan är mergad rapporteras som förut, och frågan blir
inte misslyckad på grund av tid medan pausen gäller. Claudes PR:er med Tobias ja verkställs som förut; mergas en sådan
vid röd natt skrivs raden "röd natt: mergar ändå på Tobias ja #N".

Sedan krävs grön CI på den nya headen före squash-mergen med exakt sha. Allt annat blir misslyckad med
orsaken i klartext. Övriga frågor som förut.
Ett nej och en obesvarad fråga verkställs aldrig. Skriptet läser och skriver bara via
REST/RPC med service-nyckeln och GitHub-token som workflowet ger det; inget av dem loggas.
"""
import base64
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud.github_app import AppTokenError  # noqa: E402

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
GRON = {"success", "neutral", "skipped"}
VANTA_MAX = datetime.timedelta(hours=72)

# Sidorna som sites-admin/build.mjs skriver (dess TARGETS); tests/test_agarbeslut.py håller listan lika.
GENERERADE = frozenset({"sites-admin/index.html", "sites-admin/v3/index.html"})
BYGGSKRIPT = "sites-admin/build.mjs"
# Filer som bygget kör. build.mjs importerar i dag bara node:-moduler och har inga egna hjälpfiler.
BYGGFILER = frozenset({BYGGSKRIPT})
LANK_LAGEN = ("120000", "160000")   # symlänk och submodul
# Kataloger som bygget läser: sites-admin/ och ../contracts/*.json. Ingen symlänk eller submodul får finnas där.
BYGGKATALOGER = ("sites-admin", "contracts")
SJALV_GREN = re.compile(r"zeus/s-[0-9a-f]{8}-[1-9][0-9]{0,19}")   # cloud/sjalvbygge.branch
SHA = re.compile(r"[0-9a-f]{40}")
VERKSTALLARE = ("Zeus verkställare", "zeus-verkstallare@users.noreply.github.com")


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
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-agarbeslut"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)

    def call(self, method, path, body=None):
        return _req("https://api.github.com/repos/" + REPO + path, method, self.h, body)

    def graphql(self, query, variables):
        return _req("https://api.github.com/graphql", "POST", self.h, {"query": query, "variables": variables})


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def fragor(self):
        urval = "&typ=eq.merge_pr&status=in.(ja,vantar)&order=skapad_at"
        status, rows = _req(self.url + "/rest/v1/zeus_agarbeslut?select=id,typ,pr_nummer,status,besvarad_at,"
                            "zeus_sjalvbygge_pr(order_id,head_sha)" + urval, headers=self.h)
        if status != 200:
            # Före migration 211 finns inte zeus_sjalvbygge_pr; då finns inga självbyggda frågor heller.
            status, rows = _req(self.url + "/rest/v1/zeus_agarbeslut?select=id,typ,pr_nummer,status,besvarad_at"
                                + urval, headers=self.h)
        if status != 200 or not isinstance(rows, list):
            raise RuntimeError("beslutskön kunde inte läsas (HTTP %s)" % status)
        return rows

    def verkstall(self, fraga_id, status, resultat):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_agarbeslut_verkstall", "POST", self.h,
                          {"p_id": fraga_id, "p_status": status, "p_resultat": resultat[:2000]})
        if code != 200:
            raise RuntimeError("resultatet kunde inte skrivas (HTTP %s): %s" % (code, (svar or {}).get("message")))

    def sjalv_mergad(self, order_id, sha):
        """211: ordern i Zeus egen cell blir godkänd med verifierad sha (zeus_sjalv_mergad)."""
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_sjalv_mergad", "POST", self.h,
                          {"p_order": order_id, "p_sha": sha})
        if code != 200:
            raise RuntimeError("mergen kunde inte rapporteras (HTTP %s): %s" % (code, (svar or {}).get("message")))
        return svar


def sjalvbygge(fraga):
    """211: {'order_id', 'head_sha'} om frågan hör till en order i Zeus egen cell, annars None."""
    rad = fraga.get("zeus_sjalvbygge_pr")
    if isinstance(rad, list):
        rad = rad[0] if rad else None
    if isinstance(rad, dict) and rad.get("order_id") and rad.get("head_sha"):
        return rad
    return None


class Avvikelse(Exception):
    """Den självbyggda PR:en är inte (längre) den granskade; frågan blir misslyckad med texten."""


class PushNekad(Exception):
    """Appen fick inte uppdatera grenen (troligen workflowfiler från main). Frågan väntar på Claude."""


class Gren:
    """211: git-arbetet för en självbyggd PR. Läser med las_token, pushar med skriv_token() (appen).

    Nycklarna finns bara i git-processens miljö (extraheader), aldrig i en fil, en URL eller loggen.
    node kör mains sites-admin/build.mjs med bara PATH, HOME och LC_ALL (ingen sandlåda, se modulens text)."""

    def __init__(self, katalog, remote, las_token=None, skriv_token=None, uppdatera_via_api=None,
                 pr_ref=None, node="node"):
        self.katalog, self.remote, self.node = str(katalog), remote, node
        self.push_remote = remote
        self.las_token, self.skriv_token, self.uppdatera_via_api = las_token, skriv_token, uppdatera_via_api
        self.pr_ref = pr_ref or (lambda nr, ref: "refs/pull/%d/head" % nr)

    def _env(self, token):
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tempfile.gettempdir(), "LC_ALL": "C",
               "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
               "GIT_LITERAL_PATHSPECS": "1",
               "GIT_AUTHOR_NAME": VERKSTALLARE[0], "GIT_AUTHOR_EMAIL": VERKSTALLARE[1],
               "GIT_COMMITTER_NAME": VERKSTALLARE[0], "GIT_COMMITTER_EMAIL": VERKSTALLARE[1]}
        cfg = [("core.hooksPath", os.devnull), ("gc.auto", "0"), ("maintenance.auto", "false"),
               ("credential.helper", ""), ("commit.gpgsign", "false")]
        if token:
            basic = base64.b64encode(("x-access-token:" + token).encode()).decode()
            cfg.append(("http.https://github.com/.extraheader", "AUTHORIZATION: basic " + basic))
        env["GIT_CONFIG_COUNT"] = str(len(cfg))
        for i, (k, val) in enumerate(cfg):
            env["GIT_CONFIG_KEY_%d" % i], env["GIT_CONFIG_VALUE_%d" % i] = k, val
        return env

    def git(self, *args, cwd=None, token=None, ok=(0,)):
        try:
            r = subprocess.run(["git", *args], cwd=cwd or self.katalog, env=self._env(token),
                               capture_output=True, text=True, timeout=300)
        except subprocess.TimeoutExpired:
            raise RuntimeError("git %s tog för lång tid" % args[0]) from None
        if r.returncode not in ok:
            # git skriver aldrig ut extraheader; stderr kortas ändå.
            raise RuntimeError("git %s misslyckades: %s" % (args[0], (r.stderr or "").strip()[-300:]))
        return r

    def _sha(self, ref):
        return self.git("rev-parse", "--verify", "--quiet", ref + "^{commit}").stdout.strip()

    def hamta(self, nr, ref):
        """Hämtar main och PR:ens head. Ger (head, main)."""
        djup = self.git("rev-parse", "--is-shallow-repository").stdout.strip() == "true"
        self.git("fetch", "--no-tags", "--quiet", *(["--unshallow"] if djup else []), self.remote,
                 "+refs/heads/main:refs/zeus/main", "+%s:refs/zeus/pr-%d" % (self.pr_ref(nr, ref), nr),
                 token=self.las_token)
        return self._sha("refs/zeus/pr-%d" % nr), self._sha("refs/zeus/main")

    def _andrade(self, a, b):
        ut = self.git("diff", "--name-only", "--no-renames", "-z", a, b).stdout
        return {f for f in ut.split("\0") if f}

    def _bas(self, a, b):
        baser = self.git("merge-base", "--all", a, b, ok=(0, 1)).stdout.split()
        if len(baser) != 1:
            raise Avvikelse("ingen entydig merge-bas mellan %s och %s" % (a[:7], b[:7]))
        return baser[0]

    def _granskad_ok(self, granskad, head, main):
        """Prov före allt bygge: ingen symlänk eller submodul under BYGGKATALOGER, och R ändrar inte bygget."""
        for sha in (granskad, head):
            ut = self.git("ls-tree", "-r", "-z", "--full-tree", sha, "--", *BYGGKATALOGER).stdout
            for post in ut.split("\0"):
                lage, _, rest = post.partition(" ")
                if lage in LANK_LAGEN:
                    raise Avvikelse("%s i %s är en symlänk eller submodul" % (rest.partition("\t")[2], sha[:7]))
        andrade = self._andrade(self._bas(granskad, main), granskad) & BYGGFILER
        if andrade:
            raise Avvikelse("PR:en ändrar %s, som verkställaren inte kör" % ", ".join(sorted(andrade)))

    def _forvantat(self, granskad, main_i_head):
        """Trädet för R med main_i_head intagen (git merge-tree). Konflikt utanför GENERERADE -> Avvikelse."""
        r = self.git("merge-tree", "--write-tree", "--name-only", "--no-messages", "-z",
                     "--merge-base", self._bas(granskad, main_i_head), main_i_head, granskad, ok=(0, 1))
        delar = r.stdout.split("\0")
        if r.returncode == 1:
            utanfor = {f for f in delar[1:] if f} - GENERERADE
            if utanfor or not any(delar[1:]):
                raise Avvikelse("den granskade headen och main %s krockar (%s)"
                                % (main_i_head[:7], ", ".join(sorted(utanfor)[:5]) or "okänd fil"))
        if not SHA.fullmatch(delar[0]):
            raise Avvikelse("git merge-tree gav inget träd")
        return delar[0]

    def _worktree(self, sha):
        d = tempfile.mkdtemp(prefix="zeus-verkstall-")
        self.git("worktree", "add", "--detach", "--quiet", d, sha)
        return d

    def _bort(self, d):
        self.git("worktree", "remove", "--force", d, ok=(0, 128))
        self.git("worktree", "prune", ok=(0, 128))

    def _bygg(self, d, main, *flaggor):
        """Kör mains build.mjs (aldrig worktreens) mot worktreens sites-admin/.

        build.mjs hittar sina sökvägar via import.meta.url (sin egen plats), inte via cwd eller argument.
        Därför läggs mains fil i en egen tillfällig fil i worktreens sites-admin/; den committas aldrig.
        node får filens verkliga sökväg (realpath): build.mjs kör bara när process.argv[1] är exakt dess egen
        sökväg, och går den via en symlänk (till exempel /tmp på macOS) hoppas allt över med exit 0. Därför krävs
        också build.mjs besked för varje sida ("<sida> är aktuell" vid --check, "<sida> byggd (..." annars);
        saknas det blir det Avvikelse. Ger True om build.mjs lyckades, False om det avslutades med fel."""
        kod = self.git("cat-file", "blob", "%s:%s" % (main, BYGGSKRIPT), ok=(0, 128))
        if kod.returncode != 0:
            raise Avvikelse("%s saknas i main" % BYGGSKRIPT)
        mapp = os.path.join(d, os.path.dirname(BYGGSKRIPT))
        if os.path.islink(mapp) or not os.path.isdir(mapp):
            raise Avvikelse("%s saknas" % os.path.dirname(BYGGSKRIPT))
        fd, skript = tempfile.mkstemp(prefix=".zeus-bygg-main-", suffix=".mjs", dir=mapp)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(kod.stdout)
            r = subprocess.run([self.node, os.path.realpath(skript), *flaggor], cwd=d, capture_output=True,
                               text=True, timeout=120,
                               env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": d, "LC_ALL": "C"})
        except subprocess.TimeoutExpired:
            raise Avvikelse("%s tog för lång tid" % BYGGSKRIPT) from None
        finally:
            os.unlink(skript)
        if r.returncode != 0:
            return False
        rader = r.stdout.splitlines()
        check = "--check" in flaggor
        saknas = []
        for sida in sorted(GENERERADE):
            namn = sida[len(os.path.dirname(BYGGSKRIPT)) + 1:]
            if not any(rad == namn + " är aktuell" if check else rad.startswith(namn + " byggd (") for rad in rader):
                saknas.append(sida)
        if saknas:
            raise Avvikelse("%s%s gav inget besked för %s; inget kontrollerades"
                            % (BYGGSKRIPT, " --check" if check else "", ", ".join(saknas)))
        return True

    def verifiera(self, granskad, head, main):
        """Godtar head bara om den är den granskade PR:en med main intagen och genererade filer ombyggda."""
        if not all(isinstance(s, str) and SHA.fullmatch(s) for s in (granskad, head, main)):
            raise Avvikelse("ogiltig sha")
        if self.git("merge-base", "--is-ancestor", granskad, head, ok=(0, 1, 128)).returncode != 0:
            raise Avvikelse("den granskade headen %s finns inte i grenens historik" % granskad[:7])
        self._granskad_ok(granskad, head, main)
        # Den main som headen faktiskt har tagit in: den senaste main-commiten i headens historik.
        # Är headen exakt merge(R, main) är det nuvarande main.
        main_i_head = self._bas(head, main)
        forvantat = self._forvantat(granskad, main_i_head)
        avvikande = self._andrade(forvantat, head + "^{tree}") - GENERERADE
        if avvikande:
            raise Avvikelse("andra ändringar än de granskade med main %s intagen (%s)"
                            % (main_i_head[:7], ", ".join(sorted(avvikande)[:5])))
        d = self._worktree(head)
        try:
            if not self._bygg(d, main_i_head, "--check"):
                raise Avvikelse("de genererade filerna är inte byggda från källan (%s --check)" % BYGGSKRIPT)
        finally:
            self._bort(d)

    def uppdatera(self, nr, ref, granskad, head, main, repo=None):
        """Tar in main i grenen med en merge-commit, bygger om, provar och pushar. Ger den nya headen."""
        if not isinstance(ref, str) or not SJALV_GREN.fullmatch(ref):
            raise Avvikelse("grenen %s är ingen självbyggd gren" % ref)
        if _ar_fork(repo):
            raise Avvikelse("headen ligger i ett annat repo")
        if not all(isinstance(s, str) and SHA.fullmatch(s) for s in (granskad, head, main)):
            raise Avvikelse("ogiltig sha")
        self._granskad_ok(granskad, head, main)   # före merge och bygge
        d = self._worktree(head)
        try:
            if self.git("merge", "--no-ff", "--no-edit", "-m", "Tar in main (%s) i PR #%d (verkställaren, 211)"
                        % (main[:7], nr), main, cwd=d, ok=(0, 1)).returncode != 0:
                konflikter = {f for f in self.git("diff", "--name-only", "--diff-filter=U", "-z",
                                                  cwd=d).stdout.split("\0") if f}
                if not konflikter or not konflikter <= GENERERADE:
                    self.git("merge", "--abort", cwd=d, ok=(0, 128))
                    raise Avvikelse("main kan inte tas in utan konflikt (%s)"
                                    % ", ".join(sorted(konflikter - GENERERADE)[:5] or ["okänd fil"]))
                # Bara genererade filer krockar: mains version, sedan byggs de om nedan och provas med --check.
                self.git("checkout", "--theirs", "--", *sorted(konflikter), cwd=d)
                self.git("add", "--", *sorted(konflikter), cwd=d)
                self.git("commit", "--no-edit", "--quiet", cwd=d)
            if not self._bygg(d, main):
                raise Avvikelse("%s gick inte att köra efter mergen" % BYGGSKRIPT)
            self.git("add", "--", *sorted(f for f in GENERERADE if os.path.isfile(os.path.join(d, f))), cwd=d)
            ombyggd = self.git("diff", "--cached", "--quiet", cwd=d, ok=(0, 1)).returncode == 1
            if ombyggd:
                # Merge-commiten behåller sina två föräldrar; bara de genererade filerna ändras.
                self.git("commit", "--amend", "--no-edit", "--quiet", cwd=d)
            ny = self.git("rev-parse", "HEAD", cwd=d).stdout.strip()
        finally:
            self._bort(d)
        self.verifiera(granskad, ny, main)   # samma prov som nästa körning gör
        token = self.skriv_token() if self.skriv_token else None
        if self.git("push", "--quiet", "--no-verify", self.push_remote, "%s:refs/heads/%s" % (ny, ref),
                    token=token, ok=(0, 1, 128)).returncode == 0:
            return ny
        # Appen saknar Workflows: en merge som tar in ändrade workflows nekas som push. Då uppdaterar
        # GitHub grenen själv med samma merge, om inga genererade filer behövde byggas om; nästa körning provar.
        if not ombyggd and self.uppdatera_via_api and self.uppdatera_via_api(nr, head):
            return None
        raise PushNekad("pushen av merge-commiten %s nekades" % ny[:7])


def _ar_fork(repo):
    """Sant om headen inte ligger i Zeus eget repo. Saknat repo (borttagen fork) räknas som fork."""
    return not isinstance(repo, str) or repo.lower() != REPO.lower()


def _head_repo(pr):
    return ((pr.get("head") or {}).get("repo") or {}).get("full_name")


def _avvikelse(gren, pr, nr, sjalv):
    """None om headen är den granskade eller provet i Gren.verifiera håller för den; annars orsaken."""
    head = pr["head"]["sha"]
    if head == sjalv["head_sha"]:
        return None
    if gren is None:
        raise RuntimeError("git-arbetet för självbyggda PR:er saknas")
    if _ar_fork(_head_repo(pr)):
        return "headen ligger i ett annat repo"
    h, main = gren.hamta(nr, pr["head"].get("ref"))
    if h != head:
        raise RuntimeError("grenen ändrades under körningen")
    try:
        gren.verifiera(sjalv["head_sha"], head, main)
    except Avvikelse as e:
        return str(e)
    return None


_ANDRAD = ("PR #%d har ändrats efter Zeus granskning (%s, granskad %s) på annat sätt än att main togs in: %s. "
           "Den mergas inte.")


def _efter_main(zeus, fraga, pr, nr, sjalv, nu, gren):
    """211: verkställaren tar själv in main i en självbyggd PR (före CI-kollen: en PR med konflikt får ingen CI)."""
    head = pr["head"]["sha"]
    # Gränsen först, oavsett vad som hände förra gången: main kan röra sig snabbare än CI blir klar.
    if nu - _besvarad(fraga) > VANTA_MAX:
        zeus.verkstall(fraga["id"], "misslyckad",
                       "PR #%d kunde inte uppdateras mot main och mergas inom 72 timmar efter ditt ja." % nr)
        return "#%d gav upp efter 72 h" % nr
    try:
        if fel := _avvikelse(gren, pr, nr, sjalv):
            zeus.verkstall(fraga["id"], "misslyckad", _ANDRAD % (nr, head[:7], sjalv["head_sha"][:7], fel))
            return "#%d ändrad efter granskningen" % nr
        if gren is None:
            raise RuntimeError("git-arbetet för självbyggda PR:er saknas")
        h, main = gren.hamta(nr, pr["head"].get("ref"))
        if h != head:
            raise RuntimeError("grenen ändrades under körningen")
        ny = gren.uppdatera(nr, pr["head"].get("ref"), sjalv["head_sha"], head, main, _head_repo(pr))
    except Avvikelse as e:
        zeus.verkstall(fraga["id"], "misslyckad",
                       "PR #%d ligger efter main och kunde inte uppdateras säkert: %s. Den mergas inte." % (nr, e))
        return "#%d kunde inte uppdateras" % nr
    except PushNekad:
        # Claude uppdaterar då grenen med sin egen nyckel; nästa körning provar den nya headen.
        return ("#%d kunde inte uppdateras av appen (troligen workflowfiler från main); "
                "väntar på att Claude uppdaterar grenen (högst 72 timmar efter ditt ja)" % nr)
    except (RuntimeError, AppTokenError) as e:
        # Tillfälligt fel (git, nätet, appens nyckel): frågan väntar och provas igen, högst 72 timmar efter ja.
        return "#%d kunde inte uppdateras nu (%s); väntar, högst 72 timmar efter ditt ja" % (nr, e)
    return "#%d: main togs in (%s); väntar på CI på den nya headen" % (nr, (ny or "via GitHub")[:7])


def _ci(gh, sha, nu=None):
    """(läge, röda, pågår, hängd): läget och de röda kontrollerna som ci_lage, om någon kontroll körs på sha
    och håller turen, och om den körs men har hängt (granskningen av 5490cd2a, M1). Med nu håller en körning
    turen bara när den senaste kontrollen på sha startade inom TUR_MAX; utan nu räcker att någon körs."""
    code, svar = gh.get("/commits/%s/check-runs?per_page=100" % sha)
    if code != 200:
        return "vantar", [], False, False
    runs = svar.get("check_runs") or []
    if not runs:
        return "vantar", [], False, False
    roda = [r["name"] for r in runs if r.get("status") == "completed" and r.get("conclusion") not in GRON]
    if roda:
        return "rod", roda, False, False
    if any(r.get("status") != "completed" for r in runs):
        nyligen = nu is None or startad_nyligen(runs, nu)
        return "vantar", [], nyligen, not nyligen
    return "gron", [], False, False


# Engångsetiketten (Tobias 2026-12-08): databaskedjan körs på en PR bara i händelsen labeled med klar-for-merge
# (scripts/ci_databas_behovs.py). När main har tagits in i en PR som redan hade etiketten blir det obligatoriska jobbet
# rött med orsaken att kedjan väntar. Då sätter verkställaren etiketten igen, en gång per ny head, med appens nyckel
# (en etikett med workflowets token startar ingen körning). Etiketten kedja-extra sätts aldrig här: den är Tobias.
ETIKETT = "klar-for-merge"
DB_KONTROLL = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
VANTAR_TITEL = "Databaskedjan väntar på klar-for-merge"


def etikett_igen(gh, skriv_fn, nr, pr, head):
    """En rad om etiketten sattes igen, annars None. Bara när PR:en har etiketten, alla kontroller på exakt head är
    klara, den enda röda är databaskontrollen och dess orsak är att kedjan väntar på etiketten. Röd av något annat
    (ett prov, taket) lämnas orörd, så etiketten sätts högst en gång per head och kan inte loopa."""
    namn = [x.get("name") for x in pr.get("labels") or [] if isinstance(x, dict)]
    if ETIKETT not in namn or not isinstance(head, str) or not SHA.fullmatch(head):
        return None
    code, svar = gh.get("/commits/%s/check-runs?per_page=100" % head)
    runs = (svar or {}).get("check_runs") if code == 200 and isinstance(svar, dict) else None
    if not runs or any(r.get("status") != "completed" for r in runs):
        return None
    roda = [r for r in runs if r.get("conclusion") not in GRON]
    if len(roda) != 1 or roda[0].get("name") != DB_KONTROLL or type(roda[0].get("id")) is not int:
        return None
    code, ann = gh.get("/check-runs/%d/annotations?per_page=100" % roda[0]["id"])
    if code != 200 or not isinstance(ann, list) or not any(
            isinstance(a, dict) and a.get("title") == VANTAR_TITEL for a in ann):
        return None
    try:
        skriv = skriv_fn()
        c1, _ = skriv.call("DELETE", "/issues/%d/labels/%s" % (nr, ETIKETT))
        c2, _ = skriv.call("POST", "/issues/%d/labels" % nr, {"labels": [ETIKETT]})
        # _req ger statuskoden i stället för att kasta (Gemini på #1428): ett nekat anrop är ett fel, inte ett utfall.
        if c2 not in (200, 201):
            raise RuntimeError("HTTP %s/%s" % (c1, c2))
    except Exception as e:  # noqa: BLE001 — nästa körning försöker igen
        return "#%d: kedjan väntar på etiketten på %s, men den kunde inte sättas igen (%s: %s)" % (
            nr, head[:7], type(e).__name__, str(e)[:60])
    return "#%d: kedjan väntade på %s på ny head %s; etiketten sattes igen (HTTP %s/%s)" % (
        nr, ETIKETT, head[:7], c1, c2)


def ci_lage(gh, sha):
    """'gron', 'vantar' eller 'rod' för alla check runs på exakt den här commiten."""
    lage, roda, *_ = _ci(gh, sha)
    return lage, roda


# ---------------------------------------------------------------- en uppdatering åt gången (Actions-kostnad punkt 5)

# M1 i granskningen av 5490cd2a: CI som hänger får inte hålla turen för alltid. Samma gräns som DB-jobbets
# timeout (60 min) plus marginal: har den senaste kontrollen på exakt head startat för längre sedan släpper turen.
TUR_MAX = datetime.timedelta(minutes=185)
HANGD = "CI har inte blivit klar inom 185 min efter senaste start och håller inte turen"


def startad_nyligen(runs, nu):
    """Sant när den senaste kontrollen (started_at) som inte är klar bland runs startade inom TUR_MAX före nu.
    Avslutade kontroller räknas inte (Qodo på 300acfea): en nyss avslutad kontroll får inte hålla turen åt en
    som har hängt. Saknas en läsbar tid räknas körningen som gammal: turen släpps hellre än hålls (det kostar
    bara CI, aldrig en merge)."""
    tider = []
    for r in runs:
        if r.get("status") == "completed":
            continue
        try:
            t = datetime.datetime.fromisoformat(str(r.get("started_at")).replace("Z", "+00:00"))
        except ValueError:
            continue
        if t.tzinfo is not None:
            tider.append(t)
    return bool(tider) and nu - max(tider) <= TUR_MAX


UPPDATERAD = ": main togs in ("       # står i raden när en gren faktiskt fick main intagen
TUR_MILJO = "ZEUS_UPPDATERINGSTUR"   # fil i jobbets RUNNER_TEMP som auto_merge.py skriver och verkställaren läser


class Tur:
    """Actions-kostnad punkt 5 (Tobias ja 2026-11-17): skripten tar in main i högst en PR åt gången.

    Med strict "branch up to date" gör varje merge alla andra PR:er "behind". Uppdateras alla direkt ger varje
    merge N-1 nya Kontrakt-körningar, men bara en av dem blir mergad innan main rör sig igen. Nu gäller:

      ordning    ägarens självbyggda ja-frågor går före auto-mergens kandidater (M2 i granskningen av 5490cd2a):
                 ligger en ja-fråga efter main inom sina 72 timmar tar auto_merge.py inte in main någonstans,
                 utan verkställaren gör det i samma körning. Inom varje skript gäller lägst PR-nummer först.
                 Ja-frågan har en gräns (72 timmar, sedan misslyckad); auto-kandidaterna har ingen och väntar.
                 Företrädet gäller i JA_FORETRADE (30 min) efter att main rörde sig eller frågan besvarades, så
                 en ja-fråga som inte går att uppdatera stoppar inte auto-kandidaterna (Q4, Qodo på 300acfea).
      på väg     en självbyggd PR i kön som har main intagen och CI som körs på exakt head håller turen. Då
                 uppdateras ingen annan, i något av skripten, förrän den är mergad, har fått röd CI eller har
                 lämnat kön. Turen hålls bara när den senaste kontrollen på head startade inom TUR_MAX (185 min: databasdelens gräns 180 plus marginal,
                 M1); CI som hänger släpper turen.
      ingen      den första PR:en efter main (behind eller dirty) i ordningen får main intagen, högst en per
      på väg     körning. Blir uppdateringen inte av (avvikelse, nekad push, tillfälligt fel eller ett undantag,
                 M3) prövas nästa. Ett undantag loggas och räknas i fel; kor mergar aldrig något.

    Mergen ändras inte: en PR som är grön på exakt head och clean mergas som förut, och strict ligger kvar hos
    GitHub, så skyddet är detsamma. En PR som inte står i tur rörs inte och kan uppdateras och mergas manuellt.
    auto_merge.py skriver sitt läge till filen i ZEUS_UPPDATERINGSTUR. Saknas filen eller går den inte att läsa
    avgör verkställaren själv; då kan i värsta fall två grenar uppdateras samma varv, vilket bara kostar CI."""

    def __init__(self, fil=None):
        self.fil = fil
        self.pa_vag = set()      # PR:er med main intagen och CI som körs på headen
        self.efter = {}          # PR-nummer -> funktion som tar in main och ger raden
        self.uppdaterad = None   # PR:en som fick main intagen i den här körningen
        self.fel = 0             # undantag i kor (M3): loggas som rad, nästa i tur prövas
        if fil:
            try:
                d = json.loads(Path(fil).read_text(encoding="utf-8"))
                self.pa_vag |= {int(n) for n in d.get("pa_vag", [])}
                if d.get("uppdaterad") is not None:
                    self.uppdaterad = int(d["uppdaterad"])
            except (OSError, ValueError, TypeError, AttributeError):
                pass

    def kor(self):
        """Tar in main i nästa PR i tur, om ingen är på väg. Ger raderna för loggen."""
        if not self.efter:
            return []
        vantande = ", ".join("#%d" % n for n in sorted(self.efter))
        if self.uppdaterad is not None:
            return ["en uppdatering åt gången: main togs in i #%d i den här körningen; %s väntar"
                    % (self.uppdaterad, vantande)]
        if self.pa_vag:
            return ["en uppdatering åt gången: #%d har main intagen och CI körs; %s väntar"
                    % (min(self.pa_vag), vantande)]
        ut = []
        for nr in sorted(self.efter):
            try:
                rad = self.efter[nr]()
            except Exception as e:  # noqa: BLE001  en PR får inte stoppa turen för de andra (M3)
                self.fel += 1
                ut.append("#%d: uppdateringen gav ett fel (%s: %s); ingen merge, nästa i tur prövas"
                          % (nr, type(e).__name__, e))
                continue
            ut.append(rad)
            if UPPDATERAD in rad:
                self.uppdaterad = nr
                break
        return ut

    def spara(self):
        if not self.fil:
            return
        try:
            Path(self.fil).write_text(json.dumps({"pa_vag": sorted(self.pa_vag), "uppdaterad": self.uppdaterad}),
                                      encoding="utf-8")
        except OSError:
            pass


def sjalv_lage(gh, fragor, nu):
    """(på väg, efter main) för ägarens självbyggda ja-frågor, för auto-mergen som körs före verkställaren.
    På väg: PR:en har main intagen och CI som körs och startade inom TUR_MAX (M1). Efter main: PR:en ligger efter
    main (behind eller dirty) inom 72 timmar efter ja, så verkställaren tar in main i den i samma körning (M2);
    efter är {PR-nummer: tiden för ja} för ja_fore."""
    pa_vag, efter = set(), {}
    for f in fragor:
        if f.get("status") != "ja" or not sjalvbygge(f) or type(f.get("pr_nummer")) is not int:
            continue
        code, pr = gh.get("/pulls/%d" % f["pr_nummer"])
        if code != 200 or not isinstance(pr, dict) or pr.get("merged") or pr.get("state") != "open" or pr.get("draft"):
            continue
        if pr.get("mergeable_state") in ("behind", "dirty"):
            try:
                besvarad = _besvarad(f)
                if nu - besvarad <= VANTA_MAX:
                    efter[f["pr_nummer"]] = besvarad
            except (KeyError, TypeError, AttributeError, ValueError):
                pass   # utan läsbart ja tar verkställaren inte in main i den heller
            continue
        if _ci(gh, pr["head"]["sha"], nu)[2]:
            pa_vag.add(f["pr_nummer"])
    return pa_vag, efter


# Qodo på 300acfea (Q4): ägarens företräde gäller i ett fönster efter att main rörde sig eller
# frågan besvarades.
# Verkställaren körs minst var tionde minut, så ja-frågan hinner prövas några gånger. Har den inte fått main
# intagen inom fönstret (nekad push, tillfälligt fel) går auto-kandidaterna före tills main rör sig igen.
JA_FORETRADE = datetime.timedelta(minutes=30)


def main_sha(gh):
    """Main-headens sha, läst entydigt ur grenens ref (GET /git/ref/heads/main), eller None vid fel eller oväntad
    form. M1' i deltagranskningen av 65b935fc: namnet "main" i /commits/main och /compare/...main kan också vara en
    tagg; refs/heads/main kan bara vara grenen."""
    code, svar = gh.get("/git/ref/heads/main")
    if code != 200 or not isinstance(svar, dict) or svar.get("ref") != "refs/heads/main":
        return None
    obj = svar.get("object")
    if not isinstance(obj, dict) or obj.get("type") != "commit" or not SHA.fullmatch(str(obj.get("sha"))):
        return None
    return obj["sha"]


def _main_rorde(gh):
    """Tiden för senaste commit på main (committer), eller None om den inte kan läsas."""
    try:
        sha = main_sha(gh)
        if sha is None:
            return None
        code, svar = gh.get("/commits/%s" % sha)
        t = datetime.datetime.fromisoformat(str(svar["commit"]["committer"]["date"]).replace("Z", "+00:00"))
    except (KeyError, TypeError, ValueError, AttributeError):
        return None
    return t if code == 200 and t.tzinfo is not None else None


def ja_fore(gh, efter, nu):
    """Ja-frågorna efter main som går före auto-kandidaterna nu: de vars senaste händelse (main rörde sig eller ja)
    ligger inom JA_FORETRADE. Utan läsbar tid för main räknas bara tiden för ja. Påverkar bara turordningen
    för att ta in main, aldrig en merge."""
    if not efter:
        return set()
    rorde = _main_rorde(gh)
    return {nr for nr, besvarad in efter.items()
            if nu - (max(besvarad, rorde) if rorde is not None else besvarad) <= JA_FORETRADE}


# ---------------------------------------------------------------- paus vid röd natt (Tobias 2026-11-17 "883 Ja, paus vid röd natt")

# Natten kör hela Kontrakt (jobben python, sites, databas och vaxel) på main, bara med schedule; kontrakt.yml har
# ingen workflow_dispatch (granskningen av 61da4290, B1). Pausen gäller tills den senaste nattkörningen är klar och
# grön: rött i vilket jobb som helst pausar. Den hävs av nästa gröna nattkörning, eller av att Tobias kör om den röda
# nattkörningen i GitHub ("Re-run"): samma körning får då ett nytt försök, och dess slutsats läses här. Fail-closed:
# ett fel eller ett oväntat svar från API:t ger paus i den här körningen. Pausen gäller bara de automatiska vägarna;
# Tobias manuella merge påverkas inte.
#
# M1 (granskningen av 61da4290): körningen läses utan statusfilter. Pågår eller köar den senaste nattkörningen ger
# det paus, både vid en omkörning (run_attempt > 1) och vid en ny natt. Att skilja fallen åt skulle kräva ett andra
# anrop (den senaste avslutade körningen) och ett antagande om att försök 1 aldrig är en omkörning; vinsten vore bara
# att auto-mergen inte väntar under nattens cirka 40 minuter kring 02:41 UTC, då sällan något väntar på merge.
#
# M1 (deltagranskningen av 06d7e1b8): nattens head_sha måste finnas på main (GET /compare/{sha}...{main_sha} ger
# identical eller ahead), där main_sha läses entydigt ur refs/heads/main (M1' b). Annars, och vid varje fel, paus.
#
# L1 (granskningen av 61da4290): är den senaste nattkörningen äldre än NATT_MAX_ALDER har natten slutat gå (schemat
# avstängt, workflowen inaktiverad); det ger paus, så att en gammal grön natt inte räknas för alltid. Tobias 2026-12-09
# (efter #1464, där push till main inte längre kör databaskedjan): 26 timmar, ett dygn plus två timmars marginal för
# en försenad schemakörning, så att Zeus egen automerge inte bygger mer än ett dygn på main-träd som natten inte prövat.
# En utebliven schemakörning hos GitHub pausar nu (var 50 timmar: två missade nätter plus marginal).
#
# L1 (deltagranskningen av 06d7e1b8): ingen nattkörning alls ger ingen paus bara före NATT_INFORD_SENAST, så att
# första dygnet efter mergen (innan den första natten har gått) inte pausar allt. Ett fast datum valdes framför att
# läsa när schedule-triggern kom in i kontrakt.yml: inget extra API-anrop, går att prova exakt och kan bara flyttas
# genom en ändring av den här C-listade filen. Efter datumet ger en tom lista paus tills en natt har kört grönt.
NATT_WORKFLOW = "kontrakt.yml"
NATT_INFORD_SENAST = datetime.datetime(2026, 11, 24, tzinfo=datetime.timezone.utc)
NATT_MAX_ALDER = datetime.timedelta(hours=26)
NATT_JOBB = "python, sites, databasvag, databasgrund, databasdel, databas, vaxel"
NATT_HAVS = "hävs av nästa gröna nattkörning, eller när Tobias kör om den röda nattkörningen i GitHub och den blir grön"
NATT_HAVS_NASTA = "hävs av nästa gröna nattkörning"
PA_MAIN = ("identical", "ahead")   # /compare/{bas}...{topp}: topp är bas eller ligger efter den
KORNINGSLANK = re.compile(r"https://github\.com/[\w.-]+/[\w.-]+/actions/runs/\d+(/attempts/\d+)?")


class Nattfel(Exception):
    """Nattens läge kunde inte läsas säkert."""


def _innehaller(gh, bas, topp):
    """Sant bara när bas finns i toppens historik (compare ger identical eller ahead). Nattfel vid fel."""
    code, svar = gh.get("/compare/%s...%s" % (bas, topp))
    if code != 200 or not isinstance(svar, dict):
        raise Nattfel("jämförelsen av %s med %s kunde inte läsas (HTTP %s)" % (bas[:7], topp[:7], code))
    return svar.get("status") in PA_MAIN


def _senaste_natt(gh):
    """Den senaste nattkörningen av Kontrakt på main (schedule), i vilket läge som helst (inget statusfilter, M1),
    eller None om ingen finns. Nattfel vid fel eller oväntad form."""
    code, svar = gh.get("/actions/workflows/%s/runs?event=schedule&branch=main&per_page=1" % NATT_WORKFLOW)
    runs = svar.get("workflow_runs") if code == 200 and isinstance(svar, dict) else None
    if not isinstance(runs, list):
        raise Nattfel("nattkörningarna kunde inte läsas (HTTP %s)" % code)
    if not runs:
        return None
    r = runs[0]
    if not isinstance(r, dict) or type(r.get("id")) is not int or r.get("event") != "schedule" \
            or r.get("head_branch") != "main" or not isinstance(r.get("status"), str) or not r["status"] \
            or type(r.get("run_attempt")) is not int or r["run_attempt"] < 1 \
            or not SHA.fullmatch(str(r.get("head_sha"))):
        raise Nattfel("oväntat svar för nattkörningarna")
    try:
        t = datetime.datetime.fromisoformat(str(r.get("created_at")).replace("Z", "+00:00"))
    except ValueError:
        raise Nattfel("körningen %d saknar läsbar tid" % r["id"]) from None
    if t.tzinfo is None:
        raise Nattfel("körningen %d saknar läsbar tid" % r["id"])
    url = r.get("html_url")
    return {"id": r["id"], "status": r["status"], "conclusion": r.get("conclusion"), "tid": t,
            "head_sha": r["head_sha"], "forsok": r["run_attempt"],
            "url": url if isinstance(url, str) and KORNINGSLANK.fullmatch(url) else None}


def _paus(orsak, havs):
    return True, ("paus vid röd natt: %s; ingen automatisk merge och ingen intagning av main i den här körningen; "
                  "pausen %s" % (orsak, havs))


def nattlage(gh, nu):
    """(paus, rad). paus är sant när den senaste nattkörningen inte är klar och grön: röd i något jobb, pågående
    eller köande (M1), äldre än NATT_MAX_ALDER (L1), på en sha utanför main, eller saknad efter NATT_INFORD_SENAST;
    och när läget inte kunde läsas (fail-closed). rad är orsaken för loggen."""
    try:
        main = main_sha(gh)
        if main is None:
            raise Nattfel("main-headen kunde inte läsas ur refs/heads/main")
        natt = _senaste_natt(gh)
        if natt is None:
            if nu < NATT_INFORD_SENAST:
                return False, "natten (Kontrakt, schedule på main) har ännu inte körts; ingen paus vid röd natt"
            return _paus("ingen nattkörning på main efter %s" % NATT_INFORD_SENAST.date().isoformat(), NATT_HAVS_NASTA)
        if natt["status"] != "completed":
            return _paus("nattkörning %d pågår eller köar (%s, försök %d) och räknas först när den är klar"
                         % (natt["id"], natt["status"], natt["forsok"]), "hävs när den blir klar och grön")
        if nu - natt["tid"] > NATT_MAX_ALDER:
            return _paus("ingen nattkörning på %d timmar (senaste: körning %d)"
                         % (NATT_MAX_ALDER.total_seconds() // 3600, natt["id"]), NATT_HAVS_NASTA)
        if not _innehaller(gh, natt["head_sha"], main):
            return _paus("nattkörningen %d gällde %s, som inte finns på main" % (natt["id"], natt["head_sha"][:7]),
                         NATT_HAVS_NASTA)
        if natt["conclusion"] == "success":
            return False, "natten är grön (körning %d)" % natt["id"]
        return _paus("körning %d av Kontrakt på main slutade %s; en röd natt i vilket jobb som helst i Kontrakt (%s) "
                     "pausar, och det röda jobbet syns i %s"
                     % (natt["id"], natt["conclusion"], NATT_JOBB, natt["url"] or "körningen i GitHub"), NATT_HAVS)
    except Exception as e:  # noqa: BLE001  fail-closed: allt som inte är ett läsbart läge ger paus
        return True, ("paus: nattens läge kunde inte läsas (%s: %s); ingen automatisk merge och ingen intagning av "
                      "main i den här körningen" % (type(e).__name__, e))


def markera_mergad():
    """En merge i den här körningen: workflowet synkar arbetsläget efteråt (Actions-kostnad punkt 6)."""
    fil = os.environ.get("GITHUB_OUTPUT")
    if fil:
        with open(fil, "a", encoding="utf-8") as f:
            f.write("mergad=true\n")


def _besvarad(fraga):
    return datetime.datetime.fromisoformat(fraga["besvarad_at"].replace("Z", "+00:00"))


def hantera(gh, zeus, fraga, nu, gren=None, tur=None, paus=False):
    """En fråga. paus (nattlage, paus vid röd natt) gäller självbyggda PR:er: en redan mergad eller stängd PR
    rapporteras som förut, men ingen merge och ingen intagning av main görs, och frågan blir inte misslyckad på
    grund av tid (VANTA_MAX) medan pausen gäller (Qodo på #883)."""
    nr = fraga["pr_nummer"]
    sjalv = sjalvbygge(fraga)
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200:
        return "PR #%d kunde inte läsas (HTTP %s)" % (nr, code)
    if pr.get("merged"):
        if fraga["status"] == "vantar":
            zeus.verkstall(fraga["id"], "inaktuell", "PR #%d mergades utanför beslutskön." % nr)
        elif sjalv and (fel := _avvikelse(gren, pr, nr, sjalv)):
            zeus.verkstall(fraga["id"], "misslyckad",
                           "PR #%d mergades med en annan head än den granskade: %s." % (nr, fel))
        else:
            if sjalv:
                # En tidigare körning mergade men hann inte rapportera; samma rapport igen är ofarlig.
                zeus.sjalv_mergad(sjalv["order_id"], sjalv["head_sha"])
            zeus.verkstall(fraga["id"], "verkstalld", "PR #%d var redan mergad (%s)." % (nr, pr.get("merge_commit_sha", "")[:7]))
        return "#%d redan mergad" % nr
    if pr.get("state") == "closed":
        if fraga["status"] == "vantar":
            zeus.verkstall(fraga["id"], "inaktuell", "PR #%d stängdes utan merge." % nr)
        else:
            zeus.verkstall(fraga["id"], "misslyckad", "PR #%d är stängd och kan inte mergas." % nr)
        return "#%d stängd" % nr
    if fraga["status"] != "ja":
        return "#%d väntar på ditt svar" % nr
    if sjalv and paus:
        # Före allt som mergar, tar in main eller ger upp efter 72 timmar.
        return "#%d: ingen merge och ingen intagning av main: paus vid röd natt" % nr

    if pr.get("draft"):
        code, _ = gh.graphql("mutation($id:ID!){markPullRequestReadyForReview(input:{pullRequestId:$id}){clientMutationId}}",
                             {"id": pr["node_id"]})
        return "#%d markerad klar för granskning (HTTP %s)" % (nr, code)

    head = pr["head"]["sha"]
    state = pr.get("mergeable_state")
    if sjalv and state in ("behind", "dirty"):
        if tur is None or nu - _besvarad(fraga) > VANTA_MAX:
            return _efter_main(zeus, fraga, pr, nr, sjalv, nu, gren)
        # Punkt 5: main tas bara in i nästa PR i tur (Tur.kor efter alla frågor).
        tur.efter[nr] = lambda: _efter_main(zeus, fraga, pr, nr, sjalv, nu, gren)
        return "#%d ligger efter main; main tas in när den står i tur (en uppdatering åt gången)" % nr
    if sjalv and (fel := _avvikelse(gren, pr, nr, sjalv)):
        zeus.verkstall(fraga["id"], "misslyckad", _ANDRAD % (nr, head[:7], sjalv["head_sha"][:7], fel))
        return "#%d ändrad efter granskningen" % nr
    lage, roda, pagar, hangd = _ci(gh, head, nu)
    besvarad = _besvarad(fraga)
    if lage == "rod" and (rad := etikett_igen(gh, lambda: GitHub(app_token()), nr, pr, head)):
        return rad
    if lage != "gron":
        if sjalv and pagar and tur is not None:
            tur.pa_vag.add(nr)
        if nu - besvarad > VANTA_MAX:
            zeus.verkstall(fraga["id"], "misslyckad",
                           "PR #%d fick inte grön CI inom 72 timmar efter ditt ja%s." %
                           (nr, (" (röd: " + ", ".join(roda[:5]) + ")") if roda else ""))
            return "#%d gav upp efter 72 h" % nr
        return "#%d väntar på CI (%s)%s" % (nr, ", ".join(roda[:5]) or "körs",
                                             "; " + HANGD if sjalv and hangd else "")

    if state == "behind":
        # En push med workflowets token startar inte CI, så grenen uppdateras av Claude (som bevakar
        # sina PR:er) och inte här; frågan väntar under tiden.
        return "#%d ligger efter main; väntar på att grenen uppdateras" % nr
    if state == "dirty":
        zeus.verkstall(fraga["id"], "misslyckad", "PR #%d har en konflikt mot main. Claude löser den och frågar igen." % nr)
        return "#%d konflikt" % nr
    if state not in ("clean", "unstable", "has_hooks"):
        return "#%d väntar (merge-läge %s)" % (nr, state)

    code, svar = gh.call("PUT", "/pulls/%d/merge" % nr, {"merge_method": "squash", "sha": head})
    if code == 200 and (svar or {}).get("merged"):
        markera_mergad()   # Qodo på 300acfea: först, så att synken körs även om rapporten nedan kastar
        if sjalv:
            # zeus_sjalv_mergad kräver den granskade headen; den mergade står i texten nedan.
            zeus.sjalv_mergad(sjalv["order_id"], sjalv["head_sha"])
        extra = ("" if not sjalv or head == sjalv["head_sha"]
                 else " (granskad %s, main intagen av verkställaren)" % sjalv["head_sha"][:7])
        zeus.verkstall(fraga["id"], "verkstalld",
                       "PR #%d mergad som %s efter grön CI på %s%s." % (nr, svar.get("sha", "")[:7], head[:7], extra))
        return "#%d mergad" % nr
    return "#%d kunde inte mergas nu (HTTP %s: %s)" % (nr, code, (svar or {}).get("message", "")[:200])


def app_token():
    """211: nyckel från appen Zeus byggare för Project-Zeus (Contents och Pull requests), så att pushen
    startar CI. En push med workflowets egen token startar inga workflows."""
    from cloud import github_app
    return github_app.installation_token_sjalv(
        os.environ.get("ZEUS_BYGGARE_APP_ID", ""), os.environ.get("ZEUS_BYGGARE_APP_KEY", ""),
        permissions={"contents": "write", "pull_requests": "write", "metadata": "read"})


def uppdatera_via_api(nr, head):
    """GitHubs egen uppdatering av grenen (samma merge av main), med appens nyckel."""
    code, _ = GitHub(app_token()).call("PUT", "/pulls/%d/update-branch" % nr, {"expected_head_sha": head})
    return code == 202


def kor(gh, zeus, nu, gren, tur):
    """Alla frågor. Paus vid röd natt (nattlage) gäller de självbyggda PR:erna med ägarens ja, som verkställaren
    själv tar in main i och mergar: ingen merge och ingen intagning av main i den här körningen, men en PR som redan
    är mergad eller stängd rapporteras (hantera med paus). Övriga frågor (Claudes PR:er med Tobias ja) verkställs
    som förut."""
    fel = 0
    natt = None
    for fraga in zeus.fragor():
        try:
            sjalv = fraga.get("status") == "ja" and sjalvbygge(fraga)
            if sjalv and natt is None:
                natt = nattlage(gh, nu)
                print(natt[1])
            # Qodo på #883: hantera körs också vid paus, så att en PR som Tobias mergat för hand rapporteras.
            rad = hantera(gh, zeus, fraga, nu, gren, tur, paus=bool(sjalv and natt[0]))
            print(rad)
            if not sjalv and fraga.get("status") == "ja" and rad == "#%d mergad" % fraga["pr_nummer"]:
                # L2: Claudes PR med Tobias ja mergas också vid röd natt, men det ska synas i loggen.
                if natt is None:
                    natt = nattlage(gh, nu)
                    print(natt[1])
                if natt[0]:
                    print("röd natt: mergar ändå på Tobias ja #%s" % fraga.get("pr_nummer"))
        except Exception as e:  # en fråga får inte stoppa de andra
            fel += 1
            print("fråga %s: %s" % (fraga.get("id"), e), file=sys.stderr)
    try:
        for rad in tur.kor():
            print(rad)
    except Exception as e:  # noqa: BLE001
        fel += 1
        print("uppdateringen: %s" % e, file=sys.stderr)
    fel += tur.fel
    return 1 if fel else 0


def main():
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    nu = datetime.datetime.now(datetime.timezone.utc)
    gren = Gren(ROOT, "https://github.com/%s.git" % REPO, las_token=os.environ["GITHUB_TOKEN"],
                skriv_token=app_token, uppdatera_via_api=uppdatera_via_api)
    return kor(gh, zeus, nu, gren, Tur(os.environ.get(TUR_MILJO)))


if __name__ == "__main__":
    sys.exit(main())
