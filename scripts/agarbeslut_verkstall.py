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
grenen (merge, aldrig rebase eller force). En konflikt som bara gäller genererade filer löses med mains version;
annan konflikt ger misslyckad. Sedan byggs de genererade filerna (GENERERADE) om med
node sites-admin/build.mjs. Pushen görs med appen Zeus byggare så att CI startar. Nekas den (appen saknar
Workflows, så en merge som tar in ändrade workflows kan nekas) och GitHubs update-branch inte heller går, väntar
frågan på att Claude uppdaterar grenen (högst 72 timmar efter ja); nästa körning provar den nya headen. En head som inte är R godtas
bara om samma prov håller för den, och provet görs om vid varje körning utan sparat läge:

- R finns i headens historik,
- samma ändrade filer som i den granskade PR:en, utom de genererade,
- för varje sådan fil samma ändring från merge-basen mot main som R hade (diffen utan radnummer),
- de genererade filerna är byggda från källan (node sites-admin/build.mjs --check),
- PR:en ändrar inte sites-admin/build.mjs (det skriptet körs här, utan nycklar i miljön).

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
REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
GRON = {"success", "neutral", "skipped"}
VANTA_MAX = datetime.timedelta(hours=72)

# Sidorna som sites-admin/build.mjs skriver (dess TARGETS); tests/test_agarbeslut.py håller listan lika.
GENERERADE = frozenset({"sites-admin/index.html", "sites-admin/v3/index.html"})
BYGGSKRIPT = "sites-admin/build.mjs"
SJALV_GREN = re.compile(r"zeus/s-[0-9a-f]{8}-[1-9][0-9]{0,19}")   # cloud/sjalvbygge.branch
SHA = re.compile(r"[0-9a-f]{40}")
HUNK = re.compile(r"^@@ -\d+(?:,\d+)? \+\d+(?:,\d+)? @@", re.M)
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
    node kör main:s sites-admin/build.mjs med en tom miljö."""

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

    def _patch(self, a, b, fil):
        ut = self.git("diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-renames", "--binary",
                      "-U3", a, b, "--", fil).stdout
        # Radnummer och blob-id ändras när main har ändrat annat i filen; själva ändringen ska vara lika.
        return HUNK.sub("@@", "\n".join(r for r in ut.split("\n") if not r.startswith("index ")))

    def _worktree(self, sha):
        d = tempfile.mkdtemp(prefix="zeus-verkstall-")
        self.git("worktree", "add", "--detach", "--quiet", d, sha)
        return d

    def _bort(self, d):
        self.git("worktree", "remove", "--force", d, ok=(0, 128))
        self.git("worktree", "prune", ok=(0, 128))

    def _bygg(self, d, *flaggor):
        if not os.path.isfile(os.path.join(d, BYGGSKRIPT)):
            raise Avvikelse("%s saknas" % BYGGSKRIPT)
        try:
            r = subprocess.run([self.node, BYGGSKRIPT, *flaggor], cwd=d, capture_output=True, text=True, timeout=120,
                               env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": d, "LC_ALL": "C"})
        except subprocess.TimeoutExpired:
            raise Avvikelse("%s tog för lång tid" % BYGGSKRIPT) from None
        return r.returncode == 0

    def verifiera(self, granskad, head, main):
        """Godtar head bara om den är den granskade PR:en med main intagen och genererade filer ombyggda."""
        if not all(isinstance(s, str) and SHA.fullmatch(s) for s in (granskad, head, main)):
            raise Avvikelse("ogiltig sha")
        if self.git("merge-base", "--is-ancestor", granskad, head, ok=(0, 1, 128)).returncode != 0:
            raise Avvikelse("den granskade headen %s finns inte i grenens historik" % granskad[:7])
        bas_r = self.git("merge-base", granskad, main).stdout.strip()
        bas_h = self.git("merge-base", head, main).stdout.strip()
        fore, nu = self._andrade(bas_r, granskad), self._andrade(bas_h, head)
        if BYGGSKRIPT in fore | nu:
            raise Avvikelse("PR:en ändrar %s, som verkställaren inte kör" % BYGGSKRIPT)
        fore, nu = fore - GENERERADE, nu - GENERERADE
        if fore != nu:
            raise Avvikelse("andra filer än de granskade har ändrats (%s)" % ", ".join(sorted(fore ^ nu)[:5]))
        for fil in sorted(fore):
            if self._patch(bas_r, granskad, fil) != self._patch(bas_h, head, fil):
                raise Avvikelse("ändringen i %s är inte den granskade" % fil)
        d = self._worktree(head)
        try:
            if not self._bygg(d, "--check"):
                raise Avvikelse("de genererade filerna är inte byggda från källan (%s --check)" % BYGGSKRIPT)
        finally:
            self._bort(d)

    def uppdatera(self, nr, ref, granskad, head, main):
        """Tar in main i grenen med en merge-commit, bygger om, provar och pushar. Ger den nya headen."""
        if not isinstance(ref, str) or not SJALV_GREN.fullmatch(ref):
            raise Avvikelse("grenen %s är ingen självbyggd gren" % ref)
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
            if not self._bygg(d):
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


def _avvikelse(gren, pr, nr, sjalv):
    """None om headen är den granskade eller provet i Gren.verifiera håller för den; annars orsaken."""
    head = pr["head"]["sha"]
    if head == sjalv["head_sha"]:
        return None
    if gren is None:
        raise RuntimeError("git-arbetet för självbyggda PR:er saknas")
    repo = ((pr.get("head") or {}).get("repo") or {}).get("full_name", REPO)
    if str(repo).lower() != REPO.lower():
        return "headen ligger i ett annat repo"
    h, main = gren.hamta(nr, pr["head"].get("ref"))
    if h != head:
        raise RuntimeError("grenen ändrades under körningen")
    try:
        gren.verifiera(sjalv["head_sha"], head, main)
    except Avvikelse as e:
        return str(e)
    return None


def ci_lage(gh, sha):
    """'gron', 'vantar' eller 'rod' för alla check runs på exakt den här commiten."""
    code, svar = gh.get("/commits/%s/check-runs?per_page=100" % sha)
    if code != 200:
        return "vantar", []
    runs = svar.get("check_runs") or []
    if not runs:
        return "vantar", []
    roda = [r["name"] for r in runs if r.get("status") == "completed" and r.get("conclusion") not in GRON]
    if roda:
        return "rod", roda
    if any(r.get("status") != "completed" for r in runs):
        return "vantar", []
    return "gron", []


def _besvarad(fraga):
    return datetime.datetime.fromisoformat(fraga["besvarad_at"].replace("Z", "+00:00"))


def hantera(gh, zeus, fraga, nu, gren=None):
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

    if pr.get("draft"):
        code, _ = gh.graphql("mutation($id:ID!){markPullRequestReadyForReview(input:{pullRequestId:$id}){clientMutationId}}",
                             {"id": pr["node_id"]})
        return "#%d markerad klar för granskning (HTTP %s)" % (nr, code)

    head = pr["head"]["sha"]
    if sjalv and (fel := _avvikelse(gren, pr, nr, sjalv)):
        zeus.verkstall(fraga["id"], "misslyckad",
                       "PR #%d har ändrats efter Zeus granskning (%s, granskad %s) på annat sätt än att main "
                       "togs in: %s. Den mergas inte." % (nr, head[:7], sjalv["head_sha"][:7], fel))
        return "#%d ändrad efter granskningen" % nr
    state = pr.get("mergeable_state")
    if sjalv and state in ("behind", "dirty"):
        # 211: verkställaren tar själv in main (före CI-kollen: en PR med konflikt får ingen CI).
        if gren is None:
            raise RuntimeError("git-arbetet för självbyggda PR:er saknas")
        h, main = gren.hamta(nr, pr["head"].get("ref"))
        if h != head:
            raise RuntimeError("grenen ändrades under körningen")
        try:
            ny = gren.uppdatera(nr, pr["head"].get("ref"), sjalv["head_sha"], head, main)
        except Avvikelse as e:
            zeus.verkstall(fraga["id"], "misslyckad",
                           "PR #%d ligger efter main och kunde inte uppdateras säkert: %s. Den mergas inte." % (nr, e))
            return "#%d kunde inte uppdateras" % nr
        except PushNekad:
            # Claude uppdaterar då grenen med sin egen nyckel; nästa körning provar den nya headen.
            if nu - _besvarad(fraga) > VANTA_MAX:
                zeus.verkstall(fraga["id"], "misslyckad",
                               "PR #%d kunde inte uppdateras mot main inom 72 timmar efter ditt ja." % nr)
                return "#%d gav upp efter 72 h" % nr
            return ("#%d kunde inte uppdateras av appen (troligen workflowfiler från main); "
                    "väntar på att Claude uppdaterar grenen" % nr)
        return "#%d: main togs in (%s); väntar på CI på den nya headen" % (nr, (ny or "via GitHub")[:7])
    lage, roda = ci_lage(gh, head)
    besvarad = _besvarad(fraga)
    if lage != "gron":
        if nu - besvarad > VANTA_MAX:
            zeus.verkstall(fraga["id"], "misslyckad",
                           "PR #%d fick inte grön CI inom 72 timmar efter ditt ja%s." %
                           (nr, (" (röd: " + ", ".join(roda[:5]) + ")") if roda else ""))
            return "#%d gav upp efter 72 h" % nr
        return "#%d väntar på CI (%s)" % (nr, ", ".join(roda[:5]) or "körs")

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
    if str(ROOT) not in sys.path:
        sys.path.insert(0, str(ROOT))
    from cloud import github_app
    return github_app.installation_token_sjalv(
        os.environ.get("ZEUS_BYGGARE_APP_ID", ""), os.environ.get("ZEUS_BYGGARE_APP_KEY", ""),
        permissions={"contents": "write", "pull_requests": "write", "metadata": "read"})


def uppdatera_via_api(nr, head):
    """GitHubs egen uppdatering av grenen (samma merge av main), med appens nyckel."""
    code, _ = GitHub(app_token()).call("PUT", "/pulls/%d/update-branch" % nr, {"expected_head_sha": head})
    return code == 202


def main():
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    nu = datetime.datetime.now(datetime.timezone.utc)
    gren = Gren(ROOT, "https://github.com/%s.git" % REPO, las_token=os.environ["GITHUB_TOKEN"],
                skriv_token=app_token, uppdatera_via_api=uppdatera_via_api)
    fel = 0
    for fraga in zeus.fragor():
        try:
            print(hantera(gh, zeus, fraga, nu, gren))
        except Exception as e:  # en fråga får inte stoppa de andra
            fel += 1
            print("fråga %s: %s" % (fraga.get("id"), e), file=sys.stderr)
    return 1 if fel else 0


if __name__ == "__main__":
    sys.exit(main())
