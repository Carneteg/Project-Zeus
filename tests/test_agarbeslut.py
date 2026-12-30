"""183: workflowet zeus-agarbeslut verkställer bara ett ja, bara med grön CI och exakt head."""
import contextlib
import datetime
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
import unittest.mock
from pathlib import Path

import sys  # noqa: E402
sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("agarbeslut_verkstall", REPO / "scripts" / "agarbeslut_verkstall.py")
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

NU = datetime.datetime(2026, 10, 30, 20, 0, tzinfo=datetime.timezone.utc)
HEAD = "a" * 40


class FakeGitHub:
    def __init__(self, pr, checks):
        self.pr, self.checks, self.anrop = pr, checks, []

    def get(self, path):
        self.anrop.append(("GET", path))
        if path.startswith("/pulls/"):
            return 200, self.pr
        return 200, {"check_runs": self.checks}

    def call(self, method, path, body=None):
        self.anrop.append((method, path, body))
        return 200, {"merged": True, "sha": "b" * 40}

    def graphql(self, query, variables):
        self.anrop.append(("GRAPHQL", variables))
        return 200, {}


class FakeZeus:
    def __init__(self, mergad_fel=False):
        self.skrivet, self.mergade, self.mergad_fel = [], [], mergad_fel

    def verkstall(self, fraga_id, status, resultat):
        self.skrivet.append((fraga_id, status, resultat))

    def sjalv_mergad(self, order_id, sha):
        self.mergade.append((order_id, sha))
        if self.mergad_fel:
            raise RuntimeError("mergen kunde inte rapporteras (HTTP 500)")
        return {"status": "godkand", "verifierad_sha": sha}


def pr(**kw):
    d = {"merged": False, "state": "open", "draft": False, "head": {"sha": HEAD},
         "mergeable_state": "clean", "node_id": "PR_1", "merge_commit_sha": "c" * 40}
    d.update(kw)
    d["head"] = dict(d["head"])
    d["head"].setdefault("repo", {"full_name": v.REPO})   # samma repo som verkställaren, ingen fork
    return d


def fraga(status="ja", timmar=1):
    return {"id": "f1", "pr_nummer": 351, "status": status,
            "besvarad_at": (NU - datetime.timedelta(hours=timmar)).isoformat() if status == "ja" else None}


GRONA = [{"name": "CI", "status": "completed", "conclusion": "success"},
         {"name": "Vercel", "status": "completed", "conclusion": "neutral"}]


class Verkstall(unittest.TestCase):
    def kor(self, p, checks=GRONA, f=None):
        gh, z = FakeGitHub(p, checks), FakeZeus()
        ut = v.hantera(gh, z, f or fraga(), NU)
        return gh, z, ut

    def test_green_and_clean_is_merged_with_the_exact_head(self):
        gh, z, _ = self.kor(pr())
        self.assertIn(("PUT", "/pulls/351/merge", {"merge_method": "squash", "sha": HEAD}), gh.anrop)
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertIn("efter grön CI på aaaaaaa", z.skrivet[0][2])

    def test_a_question_without_an_answer_is_never_merged(self):
        gh, z, ut = self.kor(pr(), f=fraga("vantar"))
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet, [])
        self.assertIn("väntar på ditt svar", ut)

    def test_red_or_running_ci_waits_and_gives_up_after_72_hours(self):
        roda = [{"name": "Kommandobryggans klienttester", "status": "completed", "conclusion": "failure"}]
        gh, z, ut = self.kor(pr(), roda)
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet, [])
        self.assertIn("väntar på CI", ut)
        gh, z, _ = self.kor(pr(), [{"name": "CI", "status": "in_progress", "conclusion": None}])
        self.assertEqual(z.skrivet, [])
        gh, z, _ = self.kor(pr(), roda, fraga("ja", timmar=73))
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("Kommandobryggans klienttester", z.skrivet[0][2])

    def test_no_checks_at_all_is_not_green(self):
        gh, z, _ = self.kor(pr(), [])
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])

    def test_behind_waits_and_dirty_fails(self):
        gh, z, ut = self.kor(pr(mergeable_state="behind"))
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertIn("efter main", ut)
        gh, z, _ = self.kor(pr(mergeable_state="dirty"))
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        gh, z, ut = self.kor(pr(mergeable_state="blocked"))
        self.assertEqual(z.skrivet, [])

    def test_draft_is_marked_ready_and_merged_on_a_later_run(self):
        gh, z, _ = self.kor(pr(draft=True))
        self.assertEqual(gh.anrop[-1], ("GRAPHQL", {"id": "PR_1"}))
        self.assertEqual(z.skrivet, [])

    def test_merged_or_closed_outside_the_queue(self):
        _, z, _ = self.kor(pr(merged=True))
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        _, z, _ = self.kor(pr(merged=True), f=fraga("vantar"))
        self.assertEqual(z.skrivet[0][1], "inaktuell")
        _, z, _ = self.kor(pr(state="closed"))
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        _, z, _ = self.kor(pr(state="closed"), f=fraga("vantar"))
        self.assertEqual(z.skrivet[0][1], "inaktuell")

    def test_the_workflow_runs_only_on_main_with_the_cloud_environment(self):
        wf = (REPO / ".github" / "workflows" / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        self.assertIn(forkvakt.villkor("github.ref == 'refs/heads/main'"), wf)
        self.assertIn("environment: zeus-cloud", wf)
        self.assertIn("persist-credentials: false", wf)
        self.assertIn("python3 scripts/agarbeslut_verkstall.py", wf)
        # Ett ja som kommer medan CI kör verkställs när CI blir klar, inte först vid schemat.
        self.assertIn("workflow_run:", wf)
        self.assertIn("workflows: ['Kontrakt']", wf)
        sql = (REPO / "supabase" / "migrations" / "183_agarbeslut.sql").read_text(encoding="utf-8")
        self.assertIn("workflows/zeus-agarbeslut.yml/dispatches", sql)


ORDER = "11111111-2222-4333-8444-555555555555"


def sjalv_fraga(status="ja", head=HEAD, lista=False):
    f = fraga(status)
    rad = {"order_id": ORDER, "head_sha": head}
    f["zeus_sjalvbygge_pr"] = [rad] if lista else rad
    return f


class AvvisandeGren:
    """En gren där provet alltid säger att headen inte är den granskade."""

    def hamta(self, nr, ref):
        return "d" * 40, "e" * 40

    def verifiera(self, granskad, head, main):
        raise v.Avvikelse("ändringen i app.js är inte den granskade")


class Sjalvbygget(unittest.TestCase):
    """211: en fråga om en självbyggd PR mergar bara den granskade headen och rapporterar mergen."""

    def kor(self, p, f, checks=GRONA, z=None):
        gh, z = FakeGitHub(p, checks), z or FakeZeus()
        return gh, z, v.hantera(gh, z, f, NU, AvvisandeGren())

    def test_vanlig_fraga_ar_oforandrad(self):
        for f in (fraga(), dict(fraga(), zeus_sjalvbygge_pr=None), dict(fraga(), zeus_sjalvbygge_pr=[])):
            with self.subTest(f=f):
                gh, z, _ = self.kor(pr(), f)
                self.assertEqual(z.mergade, [])
                self.assertEqual(z.skrivet[0][1], "verkstalld")

    def test_granskad_head_mergas_och_rapporteras_fore_verkstalld(self):
        for lista in (False, True):
            with self.subTest(lista=lista):
                gh, z, ut = self.kor(pr(), sjalv_fraga(lista=lista))
                self.assertIn(("PUT", "/pulls/351/merge", {"merge_method": "squash", "sha": HEAD}), gh.anrop)
                self.assertEqual(z.mergade, [(ORDER, HEAD)])
                self.assertEqual(z.skrivet[0][1], "verkstalld")

    def test_andrad_gren_efter_granskningen_mergas_aldrig(self):
        gh, z, ut = self.kor(pr(head={"sha": "d" * 40}), sjalv_fraga())
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.mergade, [])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("ändrats efter Zeus granskning", z.skrivet[0][2])
        self.assertIn("app.js", z.skrivet[0][2])

    def test_nej_och_obesvarad_mergas_aldrig(self):
        for status in ("vantar",):
            gh, z, ut = self.kor(pr(), sjalv_fraga(status))
            self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
            self.assertEqual((z.mergade, z.skrivet), ([], []))

    def test_misslyckad_rapport_lamnar_fragan_som_ja_och_nasta_korning_rapporterar(self):
        z = FakeZeus(mergad_fel=True)
        with self.assertRaises(RuntimeError):
            self.kor(pr(), sjalv_fraga(), z=z)
        self.assertEqual(z.skrivet, [])  # frågan står kvar som ja
        gh, z2, _ = self.kor(pr(merged=True), sjalv_fraga())
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z2.mergade, [(ORDER, HEAD)])
        self.assertEqual(z2.skrivet[0][1], "verkstalld")

    def test_synken_markeras_fast_rapporten_kastar(self):
        """Qodo på 300acfea (Q2): GitHub har bekräftat mergen; synken markeras även när rapporten kastar."""
        out = Path(tempfile.mkdtemp()) / "out"
        with unittest.mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(out)}):
            with self.assertRaises(RuntimeError):
                self.kor(pr(), sjalv_fraga(), z=FakeZeus(mergad_fel=True))
        self.assertEqual(out.read_text(encoding="utf-8"), "mergad=true\n")
        out2 = Path(tempfile.mkdtemp()) / "out"
        with unittest.mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(out2)}):
            gh, _, _ = self.kor(pr(), sjalv_fraga(), checks=[dict(GRONA[0], conclusion="failure")])
        self.assertFalse(out2.exists(), "ingen merge: ingen synk")

    def test_mergad_med_annan_head_eller_utanfor_kon(self):
        _, z, _ = self.kor(pr(merged=True, head={"sha": "d" * 40}), sjalv_fraga())
        self.assertEqual((z.mergade, z.skrivet[0][1]), ([], "misslyckad"))
        _, z, _ = self.kor(pr(merged=True), sjalv_fraga("vantar"))
        self.assertEqual((z.mergade, z.skrivet[0][1]), ([], "inaktuell"))

    def test_fragorna_laser_kopplingen_och_klarar_sig_fore_211(self):
        anrop = []

        def req(url, method="GET", headers=None, body=None):
            anrop.append(url)
            if "zeus_sjalvbygge_pr" in url:
                return 400, {"message": "relation saknas"}
            return 200, [fraga()]
        orig = v._req
        v._req = req
        try:
            rows = v.Zeus("https://x", "k").fragor()
        finally:
            v._req = orig
        self.assertEqual(len(rows), 1)
        self.assertIn("zeus_sjalvbygge_pr(order_id,head_sha)", anrop[0])
        self.assertNotIn("zeus_sjalvbygge_pr", anrop[1])

    def test_mergen_rapporteras_med_zeus_sjalv_mergad(self):
        anrop = []

        def req(url, method="GET", headers=None, body=None):
            anrop.append((url, method, body))
            return 200, {"status": "godkand"}
        orig = v._req
        v._req = req
        try:
            v.Zeus("https://x", "k").sjalv_mergad(ORDER, HEAD)
        finally:
            v._req = orig
        self.assertEqual(anrop, [("https://x/rest/v1/rpc/zeus_sjalv_mergad", "POST", {"p_order": ORDER, "p_sha": HEAD})])

# En liten byggfil med samma gränssnitt som sites-admin/build.mjs: src/*.txt sätts ihop till index.html.
# Som den riktiga kör den bara när process.argv[1] är dess egen sökväg, och skriver ett besked per sida.
BYGG_MJS = """import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
const T = [["sites-admin/src", "sites-admin/index.html"], ["sites-admin/v3/src", "sites-admin/v3/index.html"]];
if (process.argv[1] === fileURLToPath(import.meta.url)) {
const check = process.argv.includes("--check");
let fel = false;
for (const [s, o] of T) {
  const h = readdirSync(s).sort().map((f) => readFileSync(s + "/" + f, "utf8")).join("");
  const n = o.slice("sites-admin/".length);
  if (check) { if (readFileSync(o, "utf8") !== h) fel = true; else console.log(n + " är aktuell"); }
  else { writeFileSync(o, h); console.log(n + " byggd (" + h.length + " tecken)"); }
}
if (fel) process.exit(1);
}
"""
GREN = "zeus/s-11111111-42"


def _git_env():
    # Ingen lokal git-konfiguration och en egen identitet: CI-runnern har ingen (#540).
    return dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
                GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")


def _git_kor(cwd, *args):
    """Som _git men utan check=True, för kommandon som får misslyckas (till exempel en merge med konflikt)."""
    return subprocess.run(["git", *args], cwd=cwd, env=_git_env(), capture_output=True, text=True)


def _git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, env=_git_env(), check=True, capture_output=True,
                          text=True).stdout.strip()


@unittest.skipUnless(shutil.which("node") and shutil.which("git"), "node och git krävs")
class SjalvbyggetEfterMain(unittest.TestCase):
    """211: verkställaren tar själv in main i en självbyggd PR, bara med de granskade ändringarna."""

    def setUp(self):
        # realpath: testets egen byggfil kör, som den riktiga, bara när sökvägen inte går via en symlänk.
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="zeus-test-verk-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.origin = os.path.join(self.tmp, "origin.git")
        self.dev = os.path.join(self.tmp, "dev")
        self.work = os.path.join(self.tmp, "work")
        _git(self.tmp, "init", "--bare", "-q", "-b", "main", self.origin)
        _git(self.tmp, "clone", "-q", self.origin, self.dev)
        _git(self.dev, "checkout", "-q", "-b", "main")
        filer = {"sites-admin/build.mjs": BYGG_MJS, "sites-admin/src/a.txt": "a1\n", "sites-admin/src/b.txt": "b1\n",
                 "sites-admin/v3/src/x.txt": "x1\n", "app.js": "\n".join("rad %d" % i for i in range(30)) + "\n",
                 "annat.txt": "annat\n"}
        for f, t in filer.items():
            self.skriv(f, t)
        self.bygg()
        self.commit("start")
        _git(self.dev, "push", "-q", "origin", "main")
        # PR:en: en rad i app.js, en källfil och den ombyggda sidan.
        _git(self.dev, "checkout", "-q", "-b", GREN)
        self.skriv("app.js", self.las("app.js").replace("rad 25\n", "rad 25 ändrad\n"))
        self.skriv("sites-admin/src/a.txt", "a2\n")
        self.bygg()
        self.granskad = self.commit("del 1")
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "checkout", "-q", "main")
        _git(self.tmp, "clone", "-q", self.origin, self.work)
        self.gren = v.Gren(self.work, self.origin, pr_ref=lambda nr, ref: "refs/heads/" + ref)

    def skriv(self, f, t):
        p = os.path.join(self.dev, f)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        Path(p).write_text(t, encoding="utf-8")

    def las(self, f):
        return Path(self.dev, f).read_text(encoding="utf-8")

    def bygg(self):
        subprocess.run(["node", "sites-admin/build.mjs"], cwd=self.dev, check=True, capture_output=True)

    def commit(self, msg):
        _git(self.dev, "add", "-A")
        _git(self.dev, "commit", "-q", "-m", msg)
        return _git(self.dev, "rev-parse", "HEAD")

    def main_andras(self, filer, bygg=True):
        _git(self.dev, "checkout", "-q", "main")
        for f, t in filer.items():
            self.skriv(f, t)
        if bygg:
            self.bygg()
        sha = self.commit("main går vidare")
        _git(self.dev, "push", "-q", "origin", "main")
        return sha

    def origin_head(self):
        return _git(self.origin, "rev-parse", "refs/heads/" + GREN)

    def kor(self, head, state, checks=GRONA):
        p = pr(head={"sha": head, "ref": GREN}, mergeable_state=state)
        gh, z = FakeGitHub(p, checks), FakeZeus()
        return gh, z, v.hantera(gh, z, sjalv_fraga(head=self.granskad), NU, self.gren)

    def test_genererade_filer_ar_build_mjs_targets(self):
        bygg = (REPO / "sites-admin" / "build.mjs").read_text(encoding="utf-8")
        namn = re.findall(r'\{ name: "([^"]+)"', bygg)
        self.assertEqual(v.GENERERADE, frozenset("sites-admin/" + n for n in namn))

    def test_efter_main_utan_konflikt_mergas_main_in_och_vantar_pa_ci(self):
        main = self.main_andras({"annat.txt": "annat ändrat\n", "app.js": "ny första rad\n" + self.las("app.js")})
        gh, z, ut = self.kor(self.granskad, "behind")
        ny = self.origin_head()
        self.assertNotEqual(ny, self.granskad)
        self.assertEqual(_git(self.origin, "rev-list", "--parents", "-n1", ny).split()[1:], [self.granskad, main])
        self.assertIn("väntar på CI", ut)
        self.assertEqual((z.skrivet, z.mergade), ([], []))
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        # Nästa körning: samma prov på den nya headen; CI körs ännu -> väntar, grön -> squash med exakt sha.
        gh, z, ut = self.kor(ny, "clean", [{"name": "CI", "status": "in_progress", "conclusion": None}])
        self.assertEqual(z.skrivet, [])
        self.assertIn("väntar på CI", ut)
        gh, z, _ = self.kor(ny, "clean")
        self.assertIn(("PUT", "/pulls/351/merge", {"merge_method": "squash", "sha": ny}), gh.anrop)
        self.assertEqual(z.mergade, [(ORDER, self.granskad)])   # zeus_sjalv_mergad får den granskade headen
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertIn("granskad " + self.granskad[:7], z.skrivet[0][2])

    def test_konflikt_bara_i_genererad_fil_loses_och_byggs_om(self):
        # main ändrar b.txt; index.html får då en ändring på raden bredvid PR:ens -> konflikt bara där.
        self.main_andras({"sites-admin/src/b.txt": "b2\n"})
        gh, z, ut = self.kor(self.granskad, "dirty")
        self.assertEqual(z.skrivet, [], ut)
        ny = self.origin_head()
        self.assertEqual(_git(self.origin, "show", ny + ":sites-admin/index.html"), "a2\nb2")
        gh, z, _ = self.kor(ny, "clean")
        self.assertEqual(z.skrivet[0][1], "verkstalld")

    def test_konflikt_i_annan_fil_ger_misslyckad(self):
        self.main_andras({"app.js": self.las("app.js").replace("rad 25\n", "rad 25 på main\n")})
        gh, z, _ = self.kor(self.granskad, "dirty")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("konflikt (app.js)", z.skrivet[0][2])
        self.assertEqual(self.origin_head(), self.granskad)

    def test_egen_andring_efter_granskningen_ger_misslyckad(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        self.kor(self.granskad, "behind")
        _git(self.dev, "fetch", "-q", "origin")
        _git(self.dev, "checkout", "-q", "-B", GREN, "origin/" + GREN)
        self.skriv("app.js", self.las("app.js").replace("rad 3\n", "rad 3 smugglad\n"))
        smugglad = self.commit("extra")
        _git(self.dev, "push", "-q", "origin", GREN)
        gh, z, _ = self.kor(smugglad, "clean")
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("andra ändringar än de granskade", z.skrivet[0][2])
        self.assertIn("app.js", z.skrivet[0][2])

    def test_ny_fil_eller_felbyggd_sida_ger_misslyckad(self):
        _git(self.dev, "checkout", "-q", GREN)
        self.skriv("ny.txt", "ny\n")
        ny = self.commit("ny fil")
        _git(self.dev, "push", "-q", "origin", GREN)
        _, z, _ = self.kor(ny, "clean")
        self.assertIn("andra ändringar än de granskade", z.skrivet[0][2])
        self.assertIn("ny.txt", z.skrivet[0][2])
        _git(self.dev, "reset", "-q", "--hard", self.granskad)
        self.skriv("sites-admin/index.html", "handskriven\n")
        fel = self.commit("sidan för hand")
        _git(self.dev, "push", "-q", "-f", "origin", GREN)
        _, z, _ = self.kor(fel, "clean")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("inte byggda från källan", z.skrivet[0][2])

    def test_bara_ombyggd_genererad_fil_godtas(self):
        # main ändrar en källa utan att bygga om; grenens extra commit är bara ombyggnaden.
        self.main_andras({"sites-admin/v3/src/x.txt": "x2\n"}, bygg=False)
        _git(self.dev, "checkout", "-q", GREN)
        _git(self.dev, "merge", "-q", "--no-edit", "main")
        self.bygg()
        ny = self.commit("bygg om")
        _git(self.dev, "push", "-q", "origin", GREN)
        gh, z, _ = self.kor(ny, "clean")
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertIn(("PUT", "/pulls/351/merge", {"merge_method": "squash", "sha": ny}), gh.anrop)

    def test_nekad_push_vantar_pa_claude_och_ger_upp_efter_72_timmar(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        anrop = []

        def api(nr, head):
            anrop.append((nr, head))
            return False
        # Pushen går till ett remote som inte finns, som när appen nekas.
        self.gren.push_remote = os.path.join(self.tmp, "nekad.git")
        self.gren.uppdatera_via_api = api
        gh, z, ut = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet, [])
        self.assertIn("kunde inte uppdateras av appen", ut)
        self.assertIn("väntar på att Claude uppdaterar grenen", ut)
        self.assertEqual(anrop, [(351, self.granskad)])
        self.assertEqual(self.origin_head(), self.granskad)
        p = pr(head={"sha": self.granskad, "ref": GREN}, mergeable_state="behind")
        z = FakeZeus()
        v.hantera(FakeGitHub(p, GRONA), z, sjalv_fraga(head=self.granskad) | {"besvarad_at": (NU - datetime.timedelta(hours=73)).isoformat()}, NU, self.gren)
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("72 timmar", z.skrivet[0][2])
        # Claude uppdaterar grenen själv (vanlig merge av main); nästa körning godtar headen och mergar.
        _git(self.dev, "checkout", "-q", GREN)
        _git(self.dev, "merge", "-q", "--no-edit", "main")
        ny = _git(self.dev, "rev-parse", "HEAD")
        _git(self.dev, "push", "-q", "origin", GREN)
        gh, z, _ = self.kor(ny, "clean")
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertIn(("PUT", "/pulls/351/merge", {"merge_method": "squash", "sha": ny}), gh.anrop)

    def test_pr_som_andrar_build_mjs_uppdateras_inte(self):
        _git(self.dev, "checkout", "-q", GREN)
        self.skriv("sites-admin/build.mjs", BYGG_MJS + "// ändrad\n")
        ny = self.commit("byggfilen")
        _git(self.dev, "push", "-q", "origin", GREN)
        _, z, _ = self.kor(ny, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("build.mjs", z.skrivet[0][2])

    def test_vanlig_fraga_efter_main_rör_inte_grenen(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        p = pr(head={"sha": self.granskad, "ref": GREN}, mergeable_state="behind")
        gh, z = FakeGitHub(p, GRONA), FakeZeus()
        ut = v.hantera(gh, z, fraga(), NU, self.gren)
        self.assertIn("väntar på att grenen uppdateras", ut)
        self.assertEqual(self.origin_head(), self.granskad)
        self.assertEqual(z.skrivet, [])


    # Granskningen av PR #540: varje prov nedan slår ut en mutation av verkställaren.

    def ny_granskad(self, filer, msg="R2"):
        """En ny granskad head på grenen (källor ändrade och sidan ombyggd)."""
        _git(self.dev, "checkout", "-q", GREN)
        for f, t in filer.items():
            self.skriv(f, t)
        self.bygg()
        self.granskad = self.commit(msg)
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "checkout", "-q", "main")

    def claude_tar_in_main(self):
        _git(self.dev, "fetch", "-q", "origin")
        _git(self.dev, "checkout", "-q", "-B", GREN, "origin/" + GREN)
        _git(self.dev, "merge", "-q", "--no-edit", "main")
        return _git(self.dev, "rev-parse", "HEAD")

    def rakna_byggen(self):
        byggen = []
        orig = self.gren._bygg
        self.gren._bygg = lambda d, main, *f: byggen.append(f) or orig(d, main, *f)
        return byggen

    def test_flyttad_hunk_godtas_inte(self):
        # Samma block två gånger i filen; den granskade raden flyttas till det andra blocket.
        blk = "    x = 1\n    y = 2\n    z = 3\n\n    q = 4\n    r = 5\n    s = 6\n"
        mitt = "    # mitten\n" * 10
        self.main_andras({"dup.py": "class A:\n" + blk + mitt + blk})
        _git(self.dev, "checkout", "-q", GREN)
        _git(self.dev, "merge", "-q", "--no-edit", "main")
        ins = blk.replace("    z = 3\n\n", "    z = 3\n    OGRANSKAD_PLATS = True\n\n")
        self.skriv("dup.py", "class A:\n" + ins + mitt + blk)
        self.granskad = self.commit("R med dup")
        _git(self.dev, "push", "-q", "origin", GREN)
        self.main_andras({"annat.txt": "annat ändrat\n"})
        self.claude_tar_in_main()
        self.skriv("dup.py", "class A:\n" + blk + mitt + ins)
        flyttad = self.commit("flyttad")
        _git(self.dev, "push", "-q", "origin", GREN)
        gh, z, _ = self.kor(flyttad, "clean")
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("andra ändringar än de granskade", z.skrivet[0][2])
        self.assertIn("dup.py", z.skrivet[0][2])

    def test_granskad_som_andrar_build_mjs_avvisas_fore_merge_och_bygge(self):
        markor = os.path.join(self.tmp, "kord")
        self.ny_granskad({"sites-admin/build.mjs": 'import {writeFileSync as W_} from "node:fs";W_(%r, "x");\n'
                          % markor + BYGG_MJS})
        os.remove(markor)
        self.main_andras({"annat.txt": "annat ändrat\n"})
        byggen = self.rakna_byggen()
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("ändrar sites-admin/build.mjs", z.skrivet[0][2])
        self.assertEqual(byggen, [])                 # inget bygge alls, varken PR:ens eller mains
        self.assertFalse(os.path.exists(markor))
        self.assertEqual(self.origin_head(), self.granskad)
        # Samma granskade head med main intagen av Claude godtas inte heller.
        ny = self.claude_tar_in_main()
        _git(self.dev, "push", "-q", "origin", GREN)
        _, z, _ = self.kor(ny, "clean")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("ändrar sites-admin/build.mjs", z.skrivet[0][2])
        self.assertFalse(os.path.exists(markor))

    def test_bygget_kor_alltid_mains_build_mjs(self):
        # Mains byggfil lägger till en rad; sidan på den nya headen ska vara byggd med den.
        self.main_andras({"sites-admin/build.mjs": BYGG_MJS.replace('.join("")', '.join("") + "main\\n"')})
        self.kor(self.granskad, "behind")
        ny = self.origin_head()
        self.assertNotEqual(ny, self.granskad)
        self.assertEqual(_git(self.origin, "show", ny + ":sites-admin/index.html"), "a2\nb1\nmain")
        self.assertNotIn(".zeus-bygg-main", _git(self.origin, "ls-tree", "-r", "--name-only", ny))

    def test_bygg_kor_mains_fil_aven_om_worktreen_har_en_annan(self):
        # Extra skydd bakom kontrollen av build.mjs: worktreens egen byggfil körs aldrig.
        markor = os.path.join(self.tmp, "kord")
        self.ny_granskad({"sites-admin/build.mjs": 'import {writeFileSync as W_} from "node:fs";W_(%r, "x");\n'
                          % markor + BYGG_MJS})
        os.remove(markor)
        h, main = self.gren.hamta(351, GREN)
        d = self.gren._worktree(h)
        try:
            self.assertTrue(self.gren._bygg(d, main))
            self.assertTrue(self.gren._bygg(d, main, "--check"))
            self.assertEqual(sorted(os.listdir(os.path.join(d, "sites-admin"))), ["build.mjs", "index.html", "src", "v3"])
        finally:
            self.gren._bort(d)
        self.assertFalse(os.path.exists(markor))

    def test_samma_innehall_utan_granskad_i_historiken_godtas_inte(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        self.kor(self.granskad, "behind")
        trad = _git(self.origin, "rev-parse", self.origin_head() + "^{tree}")
        main = _git(self.dev, "rev-parse", "main")
        _git(self.dev, "fetch", "-q", "origin")
        falsk = _git(self.dev, "commit-tree", trad, "-p", main, "-m", "samma träd, bara main som förälder")
        _git(self.dev, "push", "-q", "-f", "origin", falsk + ":refs/heads/" + GREN)
        gh, z, _ = self.kor(falsk, "clean")
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("finns inte i grenens historik", z.skrivet[0][2])

    def test_provet_kors_fore_push(self):
        # Mains byggfil skriver en sida som dess --check inte godtar: provet efter mergen stoppar pushen.
        self.main_andras({"sites-admin/build.mjs": BYGG_MJS.replace("writeFileSync(o, h)",
                                                                    'writeFileSync(o, h + "x")')})
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("inte byggda från källan", z.skrivet[0][2])
        self.assertEqual(self.origin_head(), self.granskad)

    def test_ny_push_under_korningen_ger_vantar_och_ingen_push(self):
        # API:t visar den granskade headen, men grenen har just fått en ny commit.
        self.main_andras({"annat.txt": "annat ändrat\n"})
        _git(self.dev, "checkout", "-q", GREN)
        self.skriv("annat2.txt", "x\n")
        senare = self.commit("senare")
        _git(self.dev, "push", "-q", "origin", GREN)
        anrop = []
        self.gren.uppdatera_via_api = lambda nr, head: anrop.append(head) or False
        _, z, ut = self.kor(self.granskad, "behind")
        self.assertIn("grenen ändrades under körningen", ut)
        self.assertEqual((z.skrivet, anrop), ([], []))
        self.assertEqual(self.origin_head(), senare)
        # Samma sak när API:t visar en äldre, godtagbar head i det vanliga läget: körningen avbryts.
        ok = self.claude_tar_in_main()
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "commit", "-q", "--allow-empty", "-m", "ännu senare")
        _git(self.dev, "push", "-q", "origin", GREN)
        with self.assertRaises(RuntimeError):
            self.kor(ok, "clean")

    def test_head_i_en_fork_godtas_inte(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        ny = self.claude_tar_in_main()
        _git(self.dev, "push", "-q", "origin", GREN)
        for repo in ({"full_name": "angripare/Project-Zeus"}, None):
            p = pr(head={"sha": ny, "ref": GREN, "repo": repo}, mergeable_state="clean")
            gh, z = FakeGitHub(p, GRONA), FakeZeus()
            v.hantera(gh, z, sjalv_fraga(head=self.granskad), NU, self.gren)
            self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
            self.assertIn("annat repo", z.skrivet[0][2])
        # Även när headen är den granskade och main ska tas in: ingen push till en fork.
        _git(self.dev, "push", "-q", "-f", "origin", self.granskad + ":refs/heads/" + GREN)
        p = pr(head={"sha": self.granskad, "ref": GREN, "repo": {"full_name": "angripare/Project-Zeus"}},
               mergeable_state="behind")
        gh, z = FakeGitHub(p, GRONA), FakeZeus()
        v.hantera(gh, z, sjalv_fraga(head=self.granskad), NU, self.gren)
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("annat repo", z.skrivet[0][2])
        self.assertEqual(self.origin_head(), self.granskad)

    def test_bara_sjalvbyggda_grennamn_uppdateras(self):
        self.main_andras({"annat.txt": "annat ändrat\n"})
        h, main = self.gren.hamta(351, GREN)
        for ref in ("main", "zeus/s-11111111-42x", "x/zeus/s-11111111-42", "zeus/s-1111111-42",
                    "zeus/s-11111111-0", "zeus/s-1111111g-42", None):
            with self.assertRaises(v.Avvikelse, msg=ref):
                self.gren.uppdatera(351, ref, self.granskad, h, main, v.REPO)
        self.assertEqual(_git(self.origin, "rev-parse", "refs/heads/main"), main)
        self.assertEqual(self.origin_head(), self.granskad)
        self.assertTrue(self.gren.uppdatera(351, GREN, self.granskad, h, main, v.REPO))

    def test_symlank_eller_submodul_under_sites_admin_avvisas_fore_bygget(self):
        _git(self.dev, "checkout", "-q", GREN)
        os.symlink("/etc/hostname", os.path.join(self.dev, "sites-admin", "src", "c.txt"))
        self.granskad = self.commit("symlänk")
        _git(self.dev, "push", "-q", "origin", GREN)
        self.main_andras({"annat.txt": "annat ändrat\n"})
        byggen = self.rakna_byggen()
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("sites-admin/src/c.txt", z.skrivet[0][2])
        self.assertIn("symlänk eller submodul", z.skrivet[0][2])
        self.assertEqual(byggen, [])
        # Submodul (läge 160000) i en head som annars är den granskade med main intagen.
        _git(self.dev, "checkout", "-q", "-B", GREN, "origin/" + GREN)
        _git(self.dev, "reset", "-q", "--hard", "HEAD~1")
        self.granskad = _git(self.dev, "rev-parse", "HEAD")
        _git(self.dev, "merge", "-q", "--no-edit", "main")
        _git(self.dev, "update-index", "--add", "--cacheinfo", "160000," + self.granskad + ",sites-admin/sub")
        _git(self.dev, "commit", "-q", "-m", "submodul")
        sub = _git(self.dev, "rev-parse", "HEAD")
        _git(self.dev, "push", "-q", "-f", "origin", GREN)
        _, z, _ = self.kor(sub, "clean")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("sites-admin/sub", z.skrivet[0][2])
        self.assertEqual(byggen, [])

    def test_konflikt_mellan_granskad_och_main_avvisar_headen(self):
        # Claude löser en konflikt i app.js för hand; den lösningen är inte granskad.
        self.main_andras({"app.js": self.las("app.js").replace("rad 25\n", "rad 25 på main\n")})
        _git(self.dev, "checkout", "-q", "-B", GREN, self.granskad)
        self.assertEqual(_git_kor(self.dev, "merge", "-q", "main").returncode, 1)   # konflikt, inte avbruten
        self.skriv("app.js", self.las("app.js").split("<<<<<<<")[0] + "rad 25 löst\n" +
                   self.las("app.js").split(">>>>>>> main\n")[1])
        self.bygg()
        lost = self.commit("löst")
        _git(self.dev, "push", "-q", "-f", "origin", GREN)
        _, z, _ = self.kor(lost, "clean")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("krockar (app.js)", z.skrivet[0][2])

    def test_main_snabbare_an_ci_ger_upp_efter_72_timmar(self):
        # Varje körning har tagit in main och väntat på CI; efter 72 h tas main inte in igen.
        self.main_andras({"annat.txt": "annat ändrat\n"})
        p = pr(head={"sha": self.granskad, "ref": GREN}, mergeable_state="behind")
        z = FakeZeus()
        sen = sjalv_fraga(head=self.granskad) | {"besvarad_at": (NU - datetime.timedelta(hours=73)).isoformat()}
        ut = v.hantera(FakeGitHub(p, GRONA), z, sen, NU, self.gren)
        self.assertIn("72 h", ut)
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("72 timmar", z.skrivet[0][2])
        self.assertEqual(self.origin_head(), self.granskad)


    # Den oberoende granskningen av PR #540 (P3-1 till P3-3).

    def test_bygget_via_symlankad_katalog_kontrollerar_och_kraver_besked(self):
        # P3-1: worktreen nås via en symlänk (som /tmp på macOS). node får den verkliga sökvägen.
        h, main = self.gren.hamta(351, GREN)
        d = self.gren._worktree(h)
        lank = os.path.join(self.tmp, "via-lank")
        os.symlink(d, lank)
        try:
            self.assertTrue(self.gren._bygg(lank, main, "--check"))
            self.assertTrue(self.gren._bygg(lank, main))
            Path(lank, "sites-admin", "index.html").write_text("fel\n", encoding="utf-8")
            self.assertFalse(self.gren._bygg(lank, main, "--check"))
        finally:
            self.gren._bort(d)
        # En byggfil som avslutar med 0 utan besked godtas inte, varken vid --check eller vid bygge.
        self.main_andras({"sites-admin/build.mjs": BYGG_MJS.replace("console.log(", "(")}, bygg=False)
        h, tyst = self.gren.hamta(351, GREN)
        d = self.gren._worktree(h)
        try:
            for flaggor in (("--check",), ()):
                with self.assertRaises(v.Avvikelse, msg=flaggor) as e:
                    self.gren._bygg(d, tyst, *flaggor)
                self.assertIn("gav inget besked för sites-admin/index.html, sites-admin/v3/index.html", str(e.exception))
        finally:
            self.gren._bort(d)

    def test_bygg_godtar_inte_sites_admin_som_symlank(self):
        # Extra skydd bakom ls-tree: en worktree där sites-admin/ är en symlänk byggs inte.
        h, main = self.gren.hamta(351, GREN)
        d = self.gren._worktree(h)
        try:
            shutil.move(os.path.join(d, "sites-admin"), os.path.join(d, "riktig"))
            os.symlink("riktig", os.path.join(d, "sites-admin"))
            with self.assertRaises(v.Avvikelse) as e:
                self.gren._bygg(d, main, "--check")
            self.assertIn("sites-admin saknas", str(e.exception))
        finally:
            self.gren._bort(d)

    def test_symlank_eller_submodul_under_contracts_avvisas_fore_bygget(self):
        # P3-3: build.mjs läser ../contracts/*.json, så spärren gäller även contracts/.
        _git(self.dev, "checkout", "-q", GREN)
        os.makedirs(os.path.join(self.dev, "contracts"))
        os.symlink("/etc/hostname", os.path.join(self.dev, "contracts", "x.json"))
        self.granskad = self.commit("symlänk i contracts")
        _git(self.dev, "push", "-q", "origin", GREN)
        self.main_andras({"annat.txt": "annat ändrat\n"})
        byggen = self.rakna_byggen()
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("contracts/x.json i", z.skrivet[0][2])
        self.assertIn("symlänk eller submodul", z.skrivet[0][2])
        self.assertEqual(byggen, [])
        self.assertEqual(self.origin_head(), self.granskad)

    def symlankad_sida(self):
        """sites-admin/index.html som symlänk till en fil utanför repot med rätt innehåll."""
        sida = os.path.join(self.dev, "sites-admin", "index.html")
        utanfor = os.path.join(self.tmp, "sida-utanfor.html")
        Path(utanfor).write_text(Path(sida).read_text(encoding="utf-8"), encoding="utf-8")
        os.remove(sida)
        os.symlink(utanfor, sida)

    def test_symlank_pa_genererad_sida_i_headen_avvisas(self):
        # P3-2, mutationen for sha in (granskad,): bara headen har symlänken, och den ligger på en
        # genererad sökväg som trädjämförelsen hoppar över och som --check läser igenom.
        self.main_andras({"annat.txt": "annat ändrat\n"})
        self.claude_tar_in_main()
        self.symlankad_sida()
        ny = self.commit("sidan som symlänk")
        _git(self.dev, "push", "-q", "origin", GREN)
        gh, z, _ = self.kor(ny, "clean")
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("sites-admin/index.html i %s är en symlänk" % ny[:7], z.skrivet[0][2])

    def test_symlank_bara_i_granskad_avvisas(self):
        # P3-2, mutationen for sha in (head,): R har symlänken, headen har en vanlig ombyggd sida.
        _git(self.dev, "checkout", "-q", GREN)
        self.symlankad_sida()
        self.granskad = self.commit("R med sidan som symlänk")
        _git(self.dev, "push", "-q", "origin", GREN)
        self.main_andras({"annat.txt": "annat ändrat\n"})
        self.claude_tar_in_main()
        os.remove(os.path.join(self.dev, "sites-admin", "index.html"))
        self.bygg()
        ny = self.commit("sidan ombyggd")
        _git(self.dev, "push", "-q", "origin", GREN)
        self.assertEqual(_git(self.dev, "ls-tree", ny, "sites-admin/index.html").split()[0], "100644")
        gh, z, _ = self.kor(ny, "clean")
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("sites-admin/index.html i %s är en symlänk" % self.granskad[:7], z.skrivet[0][2])

    def test_submodul_i_granskad_avvisas(self):
        # P3-2, LANK_LAGEN utan 160000: R har en submodul som headen behåller oförändrad.
        _git(self.dev, "checkout", "-q", GREN)
        _git(self.dev, "update-index", "--add", "--cacheinfo", "160000," + self.granskad + ",sites-admin/sub")
        _git(self.dev, "commit", "-q", "-m", "R med submodul")
        self.granskad = _git(self.dev, "rev-parse", "HEAD")
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "checkout", "-q", "main")
        self.main_andras({"annat.txt": "annat ändrat\n"})
        byggen = self.rakna_byggen()
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("sites-admin/sub i %s är en symlänk eller submodul" % self.granskad[:7], z.skrivet[0][2])
        self.assertEqual(byggen, [])
        self.assertEqual(self.origin_head(), self.granskad)

    def test_criss_cross_merge_avvisas(self):
        # P3-2, len(baser) < 1: två merge-baser mellan R och main ger ingen entydig bas.
        x = self.main_andras({"annat.txt": "annat ändrat\n"})
        _git(self.dev, "checkout", "-q", "main")
        _git(self.dev, "merge", "-q", "--no-edit", "--no-ff", self.granskad)
        _git(self.dev, "push", "-q", "origin", "main")
        _git(self.dev, "checkout", "-q", GREN)
        _git(self.dev, "merge", "-q", "--no-edit", "--no-ff", x)
        self.granskad = _git(self.dev, "rev-parse", "HEAD")
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "checkout", "-q", "main")
        self.assertEqual(len(_git(self.dev, "merge-base", "--all", "main", GREN).split()), 2)
        byggen = self.rakna_byggen()
        _, z, _ = self.kor(self.granskad, "behind")
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertIn("ingen entydig merge-bas", z.skrivet[0][2])
        self.assertEqual(byggen, [])
        self.assertEqual(self.origin_head(), self.granskad)

    def test_merge_tree_med_konflikt_utan_fillista_avvisas(self):
        # P3-2, if utanfor: git merge-tree avslutar med 1 (konflikt) men listar ingen fil.
        h, main = self.gren.hamta(351, GREN)
        orig = self.gren.git

        def git(*args, **kw):
            if args[0] == "merge-tree":
                return subprocess.CompletedProcess(args, 1, "b" * 40 + "\0", "")
            return orig(*args, **kw)
        self.gren.git = git
        with self.assertRaises(v.Avvikelse) as e:
            self.gren._forvantat(self.granskad, main)
        self.assertIn("krockar (okänd fil)", str(e.exception))

    def test_head_med_aldre_main_intagen_godtas_nar_main_gatt_vidare(self):
        # P3-2, main_i_head = main: headen tog in main, sedan gick main vidare. Provet görs mot den main
        # som headen faktiskt har tagit in (merge-base), inte mot nuvarande main.
        self.main_andras({"annat.txt": "annat ändrat\n"})
        ny = self.claude_tar_in_main()
        _git(self.dev, "push", "-q", "origin", GREN)
        _git(self.dev, "checkout", "-q", "main")
        self.main_andras({"annat.txt": "annat ändrat igen\n", "app.js": "ny första rad\n" + self.las("app.js")})
        h, main = self.gren.hamta(351, GREN)
        self.assertNotEqual(self.gren._bas(h, main), main)
        self.gren.verifiera(self.granskad, ny, main)        # kastar inget
        gh, z, ut = self.kor(ny, "behind")
        self.assertEqual(z.skrivet, [])
        self.assertIn("main togs in", ut)
        self.assertNotEqual(self.origin_head(), ny)


class SjalvbyggetTillfalligtFel(unittest.TestCase):
    """211: ett tillfälligt fel när main ska tas in ger väntar, och efter 72 timmar misslyckad."""

    class FelGren:
        def __init__(self, fel):
            self.fel = fel

        def hamta(self, nr, ref):
            raise self.fel

    def kor(self, fel, timmar=1):
        p = pr(head={"sha": HEAD, "ref": "zeus/s-11111111-42"}, mergeable_state="behind")
        f = sjalv_fraga() | {"besvarad_at": (NU - datetime.timedelta(hours=timmar)).isoformat()}
        z = FakeZeus()
        return z, v.hantera(FakeGitHub(p, GRONA), z, f, NU, self.FelGren(fel))

    def test_runtimeerror_och_appens_nyckel_ger_vantar(self):
        for fel in (RuntimeError("git fetch misslyckades: nätet"), v.AppTokenError("installation")):
            z, ut = self.kor(fel)
            self.assertEqual(z.skrivet, [])
            self.assertIn("väntar, högst 72 timmar", ut)
            z, ut = self.kor(fel, timmar=73)
            self.assertEqual(z.skrivet[0][1], "misslyckad")
            self.assertIn("72 timmar", z.skrivet[0][2])

    def test_saknat_git_arbete_ger_vantar(self):
        p = pr(head={"sha": HEAD, "ref": "zeus/s-11111111-42"}, mergeable_state="dirty")
        z = FakeZeus()
        ut = v.hantera(FakeGitHub(p, GRONA), z, sjalv_fraga(), NU, None)
        self.assertEqual(z.skrivet, [])
        self.assertIn("saknas", ut)


# ---------------------------------------------------------------- Actions-kostnad punkt 5 och 6

class FlerGitHub(FakeGitHub):
    """Flera PR:er (nummer -> PR) och check runs per sha."""

    def __init__(self, prs, checks_per_sha=None):
        super().__init__(None, GRONA)
        self.prs, self.per_sha = prs, checks_per_sha or {}

    def get(self, path):
        self.anrop.append(("GET", path))
        if path.startswith("/pulls/"):
            return 200, self.prs[int(path.split("/")[2])]
        return 200, {"check_runs": self.per_sha.get(path.split("/")[2], GRONA)}


class RegistreradGren:
    """Gren där headen är den granskade; uppdatera registrerar och lyckas."""

    def __init__(self, prs):
        self.prs, self.uppdaterad = prs, []

    def hamta(self, nr, ref):
        return self.prs[nr]["head"]["sha"], "e" * 40

    def verifiera(self, granskad, head, main):
        pass

    def uppdatera(self, nr, ref, granskad, head, main, repo=None):
        self.uppdaterad.append(nr)
        return "c" * 40


def sjalv_ja(nr, timmar=1):
    f = dict(fraga("ja", timmar), id="f%d" % nr, pr_nummer=nr)
    f["zeus_sjalvbygge_pr"] = {"order_id": ORDER, "head_sha": HEAD}
    return f


def startad(minuter):
    """started_at för en kontroll som startade så många minuter före NU."""
    return (NU - datetime.timedelta(minutes=minuter)).isoformat().replace("+00:00", "Z")


def spr(nr, **kw):
    return pr(number=nr, head={"sha": HEAD, "ref": "zeus/s-11111111-%d" % nr}, **kw)


class EnUppdateringAtGangen(unittest.TestCase):
    """Punkt 5 (Tobias ja 2026-11-17): verkställaren tar in main i högst en självbyggd PR, lägst PR-nummer först."""

    def kor(self, prs, fragor, tur=None, per_sha=None):
        gh, z = FlerGitHub(prs, per_sha), FakeZeus()
        gren, tur = RegistreradGren(prs), tur or v.Tur()
        rader = [v.hantera(gh, z, f, NU, gren, tur) for f in fragor]
        rader += tur.kor()
        return gh, z, gren, tur, rader

    def test_bara_lagsta_pr_numret_uppdateras(self):
        prs = {362: spr(362, mergeable_state="behind"), 351: spr(351, mergeable_state="dirty"),
               360: spr(360, mergeable_state="behind")}
        gh, z, gren, tur, rader = self.kor(prs, [sjalv_ja(362), sjalv_ja(360), sjalv_ja(351)])
        self.assertEqual(gren.uppdaterad, [351])
        self.assertEqual(tur.uppdaterad, 351)
        self.assertEqual(z.skrivet, [], "de som inte står i tur väntar orörda")
        self.assertFalse([a for a in gh.anrop if a[0] != "GET"])

    def test_pa_vag_haller_turen(self):
        ny = "c" * 40
        prs = {351: spr(351, mergeable_state="behind"), 360: spr(360)}
        prs[360]["head"]["sha"] = ny   # main intagen i den granskade headen; CI körs på den nya
        korande = [{"name": "CI", "status": "in_progress", "conclusion": None, "started_at": startad(10)}]
        gh, z, gren, tur, rader = self.kor(prs, [sjalv_ja(351), sjalv_ja(360)], per_sha={ny: korande})
        self.assertEqual(gren.uppdaterad, [])
        self.assertIn(360, tur.pa_vag)
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"], "ingen merge utan grön CI på exakt head")

    def test_hangd_ci_haller_inte_turen(self):
        """M1 (granskningen av 5490cd2a): CI vars senaste kontroll startade för mer än 185 min sedan släpper turen (databasdelen får 180)."""
        ny = "c" * 40
        for minuter, haller in ((184, True), (186, False), (None, False)):
            with self.subTest(minuter=minuter):
                prs = {351: spr(351, mergeable_state="behind"), 360: spr(360)}
                prs[360]["head"]["sha"] = ny
                korande = [{"name": "CI", "status": "in_progress", "conclusion": None,
                            "started_at": startad(minuter) if minuter else None},
                           {"name": "Lint", "status": "completed", "conclusion": "success",
                            "started_at": startad(minuter + 5) if minuter else None}]
                gh, z, gren, tur, rader = self.kor(prs, [sjalv_ja(351), sjalv_ja(360)], per_sha={ny: korande})
                self.assertEqual((360 in tur.pa_vag, gren.uppdaterad), (haller, [] if haller else [351]))
                self.assertEqual(v.HANGD in rader[1], not haller)
                self.assertFalse([a for a in gh.anrop if a[0] == "PUT"], "ingen merge utan grön CI på exakt head")

    def test_avslutad_ny_kontroll_haller_inte_turen_at_en_hangd(self):
        """Qodo på 300acfea (Q3): bara kontroller som inte är klara räknas. En som körs sedan 190 min plus en som
        startade för 5 min sedan och är klar släpper turen."""
        ny = "c" * 40
        prs = {351: spr(351, mergeable_state="behind"), 360: spr(360)}
        prs[360]["head"]["sha"] = ny
        korande = [{"name": "CI", "status": "in_progress", "conclusion": None, "started_at": startad(190)},
                   {"name": "Lint", "status": "completed", "conclusion": "success", "started_at": startad(5)}]
        gh, z, gren, tur, rader = self.kor(prs, [sjalv_ja(351), sjalv_ja(360)], per_sha={ny: korande})
        self.assertEqual((tur.pa_vag, gren.uppdaterad), (set(), [351]))
        self.assertIn(v.HANGD, rader[1])
        self.assertFalse(v.startad_nyligen(korande, NU))

    def test_undantag_i_en_uppdatering_ger_turen_vidare(self):
        """M3 (granskningen av 5490cd2a): ett undantag för en PR loggas, nästa i tur prövas, ingen merge."""
        tur = v.Tur()

        def kastar():
            raise OSError("git saknas")
        tur.efter = {1: kastar, 2: lambda: "#2: main togs in (ccccccc); väntar på CI på den nya headen",
                     3: lambda: self.fail("bara en uppdatering per körning")}
        rader = tur.kor()
        self.assertEqual((tur.uppdaterad, tur.fel), (2, 1))
        self.assertIn("#1: uppdateringen gav ett fel (OSError: git saknas)", rader[0])
        self.assertIn("ingen merge", rader[0])

    def test_omappat_undantag_fran_git_ger_turen_vidare(self):
        prs = {351: spr(351, mergeable_state="behind"), 352: spr(352, mergeable_state="behind")}
        gh, z, gren, tur = FlerGitHub(prs), FakeZeus(), RegistreradGren(prs), v.Tur()
        orig = gren.uppdatera

        def uppdatera(nr, *a):
            if nr == 351:
                raise KeyError("ref")
            return orig(nr, *a)
        gren.uppdatera = uppdatera
        for f in (sjalv_ja(351), sjalv_ja(352)):
            v.hantera(gh, z, f, NU, gren, tur)
        rader = tur.kor()
        self.assertEqual((gren.uppdaterad, tur.uppdaterad, tur.fel), ([352], 352, 1))
        self.assertIn("#351: uppdateringen gav ett fel (KeyError", rader[0])
        self.assertEqual(z.skrivet, [])
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])

    def test_auto_mergens_lage_i_filen_haller_turen(self):
        for lage in ({"uppdaterad": 551, "pa_vag": []}, {"uppdaterad": None, "pa_vag": [552]}):
            with self.subTest(lage=lage):
                fil = Path(tempfile.mkdtemp()) / "tur.json"
                fil.write_text(json.dumps(lage), encoding="utf-8")
                prs = {351: spr(351, mergeable_state="behind")}
                _, _, gren, _, rader = self.kor(prs, [sjalv_ja(351)], v.Tur(str(fil)))
                self.assertEqual(gren.uppdaterad, [])
                self.assertIn("en uppdatering åt gången", rader[-1])

    def test_trasig_eller_saknad_fil_avgors_lokalt(self):
        for innehall in (None, "{inte json", "[1, 2]", '{"pa_vag": ["x"]}'):
            with self.subTest(innehall=innehall):
                fil = Path(tempfile.mkdtemp()) / "tur.json"
                if innehall is not None:
                    fil.write_text(innehall, encoding="utf-8")
                prs = {351: spr(351, mergeable_state="behind")}
                _, _, gren, _, _ = self.kor(prs, [sjalv_ja(351)], v.Tur(str(fil)))
                self.assertEqual(gren.uppdaterad, [351])

    def test_gransen_72_timmar_galler_fore_turen(self):
        prs = {351: spr(351, mergeable_state="behind")}
        gh, z, gren, tur, rader = self.kor(prs, [sjalv_ja(351, timmar=73)], v.Tur())
        self.assertEqual(z.skrivet[0][1], "misslyckad")
        self.assertEqual((gren.uppdaterad, tur.efter), ([], {}))

    def test_merge_kraver_fortfarande_gron_ci_pa_exakt_head_och_markerar_synk(self):
        prs = {351: spr(351)}
        roda = [{"name": "CI", "status": "completed", "conclusion": "failure"}]
        gh, z, _, _, _ = self.kor(prs, [sjalv_ja(351)], per_sha={HEAD: roda})
        self.assertFalse([a for a in gh.anrop if a[0] == "PUT"])
        out = Path(tempfile.mkdtemp()) / "out"
        with unittest.mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(out)}):
            gh, z, _, _, _ = self.kor(prs, [sjalv_ja(351)])
        self.assertEqual([a[1:] for a in gh.anrop if a[0] == "PUT"],
                         [("/pulls/351/merge", {"merge_method": "squash", "sha": HEAD})])
        self.assertEqual(out.read_text(encoding="utf-8"), "mergad=true\n")

    def test_utan_tur_som_forut(self):
        prs = {351: spr(351, mergeable_state="behind")}
        gh, z = FlerGitHub(prs), FakeZeus()
        gren = RegistreradGren(prs)
        ut = v.hantera(gh, z, sjalv_ja(351), NU, gren)
        self.assertEqual(gren.uppdaterad, [351])
        self.assertIn(v.UPPDATERAD, ut)

    def test_sjalv_pa_vag(self):
        ny = "c" * 40
        prs = {351: spr(351), 360: spr(360, mergeable_state="behind"), 361: spr(361), 362: spr(362, draft=True)}
        prs[351]["head"]["sha"] = ny
        korande = [{"name": "CI", "status": "queued", "conclusion": None, "started_at": startad(1)}]
        gh = FlerGitHub(prs, {ny: korande})
        fragor = [sjalv_ja(351), sjalv_ja(360), sjalv_ja(361), sjalv_ja(362), dict(fraga("vantar"), pr_nummer=351),
                  dict(fraga("ja"), pr_nummer=351)]
        self.assertEqual(v.sjalv_lage(gh, fragor, NU), ({351}, {360: NU - datetime.timedelta(hours=1)}))
        # M2: en ja-fråga efter main räknas bara inom sina 72 timmar (därefter ger verkställaren upp den).
        self.assertEqual(v.sjalv_lage(gh, [sjalv_ja(360, timmar=73)], NU), (set(), {}))
        # M1: hängd CI (senaste start för mer än 185 min sedan) håller inte turen.
        gh = FlerGitHub(prs, {ny: [dict(korande[0], started_at=startad(190))]})
        self.assertEqual(v.sjalv_lage(gh, [sjalv_ja(351)], NU), (set(), {}))


class WorkflowKostnad(unittest.TestCase):
    """Punkt 5 och 6: triggerna, synken efter merge, oförändrade rättigheter och pinnade actions."""

    WF = REPO / ".github" / "workflows"

    def test_agarbeslut_triggas_inte_av_check_suite(self):
        wf = (self.WF / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        on = wf.split("\non:\n")[1].split("\npermissions:")[0]
        self.assertNotIn("check_suite", on)
        self.assertIn("workflow_dispatch:", on)
        self.assertIn("workflows: ['Kontrakt']", on)
        self.assertIn("- cron: '*/10 * * * *'", on)

    def test_synken_startas_inte_av_agarbeslut_utan_merge(self):
        synk = (self.WF / "zeus-arbetslage-synk.yml").read_text(encoding="utf-8")
        on = synk.split("\non:\n")[1].split("\npermissions:")[0]
        self.assertIn("workflows: ['Kontrakt']\n", on)
        self.assertNotIn("ägarbeslut", on)
        wf = (self.WF / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        jobb = wf.split("\n  synk:\n")[1]
        self.assertIn("needs: verkstall", jobb)
        self.assertIn("needs.verkstall.outputs.mergad == 'true'", jobb)
        self.assertIn("github.ref == 'refs/heads/main'", jobb)
        self.assertIn("group: zeus-arbetslage-synk", jobb)
        self.assertIn("python3 scripts/arbetslage_synk.py", jobb)
        self.assertIn("mergad: ${{ steps.automerge.outputs.mergad == 'true' || "
                      "steps.verkstall.outputs.mergad == 'true' }}", wf)
        self.assertEqual(wf.count("ZEUS_UPPDATERINGSTUR: ${{ runner.temp }}/uppdateringstur.json"), 2)

    def test_synken_checkar_ut_main_efter_mergen(self):
        """Qodo på 300acfea (Q1): synken läser main efter mergen, inte körningens startversion github.sha."""
        wf = (self.WF / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        jobb = wf.split("\n  synk:\n")[1]
        self.assertIn("      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262\n"
                      "        with:\n          ref: refs/heads/main\n          persist-credentials: false\n", jobb)
        self.assertNotIn("${{ github.sha }}", jobb)
        self.assertEqual(jobb.count("actions/checkout@"), 1)

    def test_synkjobbens_lasrattigheter_och_hemligheter(self):
        import yaml

        synkratt = {"contents": "read", "pull-requests": "read", "checks": "read", "actions": "read"}
        for fil, jobbnamn in (("zeus-agarbeslut.yml", "synk"), ("zeus-arbetslage-synk.yml", "sync")):
            with self.subTest(workflow=fil, jobb=jobbnamn):
                text = (self.WF / fil).read_text(encoding="utf-8")
                workflow = yaml.safe_load(text)
                jobb = workflow["jobs"][jobbnamn]
                self.assertEqual(jobb.get("permissions", workflow["permissions"]), synkratt)

        wf = (self.WF / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        self.assertNotIn("actions: write", wf)
        topp = re.search(r"^permissions:\n((?:  .*\n)+)", wf, re.M).group(1)
        self.assertEqual(topp, "  contents: write\n  pull-requests: write\n  checks: read\n  actions: read\n")
        synk = (self.WF / "zeus-arbetslage-synk.yml").read_text(encoding="utf-8")
        hem = set(re.findall(r"secrets\.([A-Z_]+)", wf + synk))
        self.assertEqual(hem, {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_KEY"})

    def test_actions_pinnade_pa_full_sha(self):
        for namn in ("zeus-agarbeslut.yml", "zeus-arbetslage-synk.yml"):
            text = (self.WF / namn).read_text(encoding="utf-8")
            uses = re.findall(r"uses:\s*(\S+)", text)
            self.assertTrue(uses)
            for u in uses:
                self.assertRegex(u, r"^[\w.-]+/[\w.-]+@[0-9a-f]{40}$", (namn, u))


# ---------------------------------------------------------------- paus vid röd natt (Tobias 2026-11-17)

def natt(id_, slut, event="schedule", timmar=10, **kw):
    r = {"id": id_, "event": event, "head_branch": "main", "status": "completed", "conclusion": slut,
         "head_sha": "%040x" % id_, "run_attempt": 1,
         "html_url": "https://github.com/Carneteg/Project-Zeus/actions/runs/%d" % id_,
         "created_at": (NU - datetime.timedelta(hours=timmar)).isoformat().replace("+00:00", "Z")}
    r.update(kw)
    return r


MAIN = "e" * 40


class NattGitHub(FlerGitHub):
    """FlerGitHub med nattkörningarna av Kontrakt på main ({"schedule": [...]}), eller (kod, svar) för ett fel."""

    def __init__(self, prs, natten, pa_main=("ahead",), ref=None):
        super().__init__(prs)
        self.natten, self.pa_main, self.ref = natten, pa_main, ref

    def get(self, path):
        if path == "/git/ref/heads/main":
            self.anrop.append(("GET", path))
            return self.ref or (200, {"ref": "refs/heads/main", "object": {"type": "commit", "sha": MAIN}})
        m = re.match(r"^/compare/([0-9a-f]{40})\.\.\.([0-9a-f]{40})$", path)
        if m:
            self.anrop.append(("GET", path))
            return 200, {"status": self.pa_main[0]}
        if path == "/actions/workflows/kontrakt.yml/runs?event=schedule&branch=main&per_page=1":
            self.anrop.append(("GET", path))
            svar = self.natten.get("schedule", [])
            return svar if isinstance(svar, tuple) else (200, {"workflow_runs": svar[:1]})
        return super().get(path)


class PausVidRodNatt(unittest.TestCase):
    """Verkställaren mergar och tar in main i självbyggda PR:er: vid röd natt rörs de inte. Claudes PR:er med
    Tobias ja verkställs som förut."""

    def kor(self, natten, fragor, prs, nu=NU, pa_main=("ahead",), **kw):
        gh, z = NattGitHub(prs, natten, pa_main, **kw), FakeZeus()
        z.fragor = lambda: list(fragor)
        gren, tur = RegistreradGren(prs), v.Tur()
        ut = io.StringIO()
        with contextlib.redirect_stdout(ut):
            kod = v.kor(gh, z, nu, gren, tur)
        return kod, gh, z, gren, ut.getvalue()

    def sjalv(self, natten, state="clean", **kw):
        return self.kor(natten, [sjalv_ja(351)], {351: spr(351, mergeable_state=state)}, **kw)

    def puts(self, gh):
        return [a for a in gh.anrop if a[0] == "PUT"]

    def assert_pausad(self, natten, **kw):
        kod, gh, z, gren, ut = self.sjalv(natten, **kw)
        self.assertEqual((self.puts(gh), z.skrivet, z.mergade), ([], [], []), ut)
        self.assertIn("paus vid röd natt", ut)
        _, gh2, z2, gren2, ut2 = self.sjalv(natten, "behind", **kw)
        self.assertEqual((gren2.uppdaterad, self.puts(gh2)), ([], []), "ingen intagning av main")
        return ut

    def assert_mergad(self, natten, **kw):
        kod, gh, z, gren, ut = self.sjalv(natten, **kw)
        self.assertEqual(len(self.puts(gh)), 1, ut)
        self.assertEqual(z.mergade, [(ORDER, HEAD)])
        return ut

    def test_rod_natt_pausar_sjalvbyggda(self):
        for slut in ("failure", "cancelled", None):
            with self.subTest(slut=slut):
                self.assertIn("körning 7", self.assert_pausad({"schedule": [natt(7, slut)]}))

    def test_gron_natt(self):
        self.assertIn("natten är grön", self.assert_mergad({"schedule": [natt(7, "success")]}))

    def test_ingen_natt_an(self):
        self.assertIn("har ännu inte körts", self.assert_mergad({}))

    def test_api_fel_pausar(self):
        for svar in ((500, {}), (200, {}), (200, {"workflow_runs": [natt(7, "success", head_branch="x")]})):
            with self.subTest(svar=svar):
                self.assertIn("kunde inte läsas", self.assert_pausad({"schedule": svar}))

    def test_b1_omkord_rod_natt_som_blev_gron_haver(self):
        """B1: utan workflow_dispatch hävs pausen av en omkörning av den röda nattkörningen (samma id, nytt försök)."""
        self.assert_mergad({"schedule": [natt(7, "success", run_attempt=2)]})
        self.assertIn("pausen hävs av nästa gröna nattkörning, eller när Tobias kör om",
                      self.assert_pausad({"schedule": [natt(7, "failure", run_attempt=2)]}))

    def test_m1_pagaende_eller_koande_natt_pausar(self):
        """M1: under en omkörning (försök > 1) och under en ny natt räknas ingen äldre natt."""
        for status in ("in_progress", "queued", "waiting", "pending", "requested"):
            for forsok in (1, 2):
                with self.subTest(status=status, forsok=forsok):
                    ut = self.assert_pausad({"schedule": [natt(7, None, status=status, run_attempt=forsok)]})
                    self.assertIn("nattkörning 7 pågår eller köar (%s, försök %d)" % (status, forsok), ut)
        for falt in ({"status": None}, {"status": ""}, {"run_attempt": 0}, {"run_attempt": None},
                     {"run_attempt": "2"}):
            with self.subTest(falt=falt):
                self.assertIn("kunde inte läsas", self.assert_pausad({"schedule": [natt(7, "success", **falt)]}))

    def test_claudes_pr_med_tobias_ja_paverkas_inte_men_loggas(self):
        """L2: Claudes PR med Tobias ja mergas också vid röd natt, med en tydlig rad i loggen."""
        kod, gh, z, gren, ut = self.kor({"schedule": [natt(7, "failure")]}, [fraga()], {351: spr(351)})
        self.assertEqual(len(self.puts(gh)), 1)
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertIn("röd natt: mergar ändå på Tobias ja #351", ut)
        # Grön natt: ingen sådan rad. Ingen merge (röd CI): natten läses inte alls.
        _, _, _, _, ut = self.kor({"schedule": [natt(7, "success")]}, [fraga()], {351: spr(351)})
        self.assertNotIn("mergar ändå", ut)
        gh = NattGitHub({351: spr(351)}, {"schedule": [natt(7, "failure")]})
        gh.per_sha = {HEAD: [dict(GRONA[0], conclusion="failure")]}
        z = FakeZeus()
        z.fragor = lambda: [fraga()]
        with contextlib.redirect_stdout(io.StringIO()) as ut:
            v.kor(gh, z, NU, RegistreradGren({351: spr(351)}), v.Tur())
        self.assertNotIn("mergar ändå", ut.getvalue())
        self.assertFalse([a for a in gh.anrop if a[1].startswith("/actions/")], "natten läses inte i onödan")

    def test_m1_natten_maste_finnas_pa_main(self):
        gron = {"schedule": [natt(7, "success")]}
        self.assert_mergad(gron, pa_main=("identical",))
        for status in ("diverged", "behind"):
            with self.subTest(status=status):
                ut = self.assert_pausad(gron, pa_main=(status,))
                self.assertIn("som inte finns på main", ut)
                # L2: en omkörning av samma sha häver inte; raden lovar bara nästa natt.
                self.assertIn("pausen hävs av nästa gröna nattkörning", ut)
                for text in ("kör om", "manuell", "workflow_dispatch"):
                    self.assertNotIn(text, ut)

    def test_l1_natten_far_inte_vara_for_gammal(self):
        """L1: slutar natten gå räknas inte den sista gröna natten för alltid. Gränsen är 50 timmar."""
        self.assertEqual(v.NATT_MAX_ALDER, datetime.timedelta(hours=50))
        self.assert_mergad({"schedule": [natt(7, "success", timmar=50)]})
        ut = self.assert_pausad({"schedule": [natt(7, "success", timmar=50.01)]})
        self.assertIn("ingen nattkörning på 50 timmar (senaste: körning 7)", ut)
        self.assertIn("pausen hävs av nästa gröna nattkörning", ut)

    def test_l2_l3_loggraden_vid_rod_natt(self):
        """L2/L3: raden nämner varje jobb i Kontrakt och länken till körningen, aldrig en manuell körning."""
        import yaml
        jobb = yaml.safe_load((REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8"))["jobs"]
        self.assertEqual(v.NATT_JOBB, ", ".join(jobb))
        ut = self.assert_pausad({"schedule": [natt(7, "failure")]})
        self.assertIn("körning 7 av Kontrakt på main slutade failure; en röd natt i vilket jobb som helst i Kontrakt "
                      "(python, sites, databasvag, databasgrund, databasdel, databas, vaxel) pausar, och det röda jobbet syns i "
                      "https://github.com/Carneteg/Project-Zeus/actions/runs/7", ut)
        self.assertNotIn("manuell", ut)
        self.assertNotIn("workflow_dispatch", ut)
        # En oväntad länk skrivs inte ut.
        ut = self.assert_pausad({"schedule": [natt(7, "failure", html_url="https://example.com/x\nfalsk rad")]})
        self.assertIn("syns i körningen i GitHub", ut)
        self.assertNotIn("example.com", ut)

    def test_m1b_git_ref_misslyckas_ger_paus(self):
        for ref in ((404, {}), (200, {"ref": "refs/tags/main", "object": {"type": "commit", "sha": MAIN}})):
            with self.subTest(ref=ref):
                self.assertIn("refs/heads/main", self.assert_pausad({"schedule": [natt(7, "success")]}, ref=ref))

    def test_m1b_main_rorde_laser_commits_med_sha(self):
        gh = NattGitHub({}, {})
        v._main_rorde(gh)
        self.assertEqual(gh.anrop[:2], [("GET", "/git/ref/heads/main"), ("GET", "/commits/" + MAIN)])
        gh = NattGitHub({}, {}, ref=(500, {}))
        self.assertIsNone(v._main_rorde(gh))
        self.assertEqual(gh.anrop, [("GET", "/git/ref/heads/main")])

    def test_l5_redan_mergad_ger_ingen_loggrad(self):
        """L5: bara en merge i den här körningen ("#N mergad" exakt) ger raden, inte "#N redan mergad"."""
        kod, gh, z, gren, ut = self.kor({"schedule": [natt(7, "failure")]}, [fraga()], {351: spr(351, merged=True)})
        self.assertIn("#351 redan mergad", ut)
        self.assertNotIn("mergar ändå", ut)
        self.assertFalse([a for a in gh.anrop if a[1].startswith("/actions/")])

    def test_qodo_mergad_pr_rapporteras_under_paus(self):
        """Qodo på #883: Tobias mergar en självbyggd PR för hand under pausen; den rapporteras som förut."""
        rod = {"schedule": [natt(7, "failure")]}
        kod, gh, z, gren, ut = self.kor(rod, [sjalv_ja(351)], {351: spr(351, merged=True)})
        self.assertEqual(z.mergade, [(ORDER, HEAD)])
        self.assertEqual(z.skrivet[0][1], "verkstalld")
        self.assertEqual(self.puts(gh), [])
        self.assertIn("#351 redan mergad", ut)
        # Stängd utan merge: misslyckad som förut (inte på grund av tid).
        kod, gh, z, gren, ut = self.kor(rod, [sjalv_ja(351)], {351: spr(351, state="closed")})
        self.assertEqual(z.skrivet[0][1], "misslyckad")

    def test_qodo_ingen_merge_eller_intagning_under_paus(self):
        rod = {"schedule": [natt(7, "failure")]}
        for state in ("clean", "behind", "dirty"):
            with self.subTest(state=state):
                kod, gh, z, gren, ut = self.kor(rod, [sjalv_ja(351)], {351: spr(351, mergeable_state=state)})
                self.assertEqual((self.puts(gh), gren.uppdaterad, z.skrivet, z.mergade), ([], [], [], []), ut)
                self.assertFalse([a for a in gh.anrop if a[0] != "GET"])
                self.assertIn("#351: ingen merge och ingen intagning av main: paus vid röd natt", ut)

    def test_qodo_inte_misslyckad_pa_grund_av_tid_under_paus(self):
        """72-timmarsgränsen ger inte misslyckad medan pausen gäller (efter main, röd CI eller körande CI)."""
        rod = {"schedule": [natt(7, "failure")]}
        rod_ci = [dict(GRONA[0], conclusion="failure")]
        for state, ci in (("behind", None), ("dirty", None), ("clean", rod_ci)):
            with self.subTest(state=state):
                prs = {351: spr(351, mergeable_state=state)}
                gh, z = NattGitHub(prs, rod), FakeZeus()
                if ci:
                    gh.per_sha = {HEAD: ci}
                z.fragor = lambda: [sjalv_ja(351, timmar=200)]
                with contextlib.redirect_stdout(io.StringIO()):
                    v.kor(gh, z, NU, RegistreradGren(prs), v.Tur())
                self.assertEqual(z.skrivet, [])
                # Utan paus ger samma läge misslyckad efter 72 timmar, som förut.
                gh2, z2 = NattGitHub(prs, {"schedule": [natt(7, "success")]}), FakeZeus()
                if ci:
                    gh2.per_sha = {HEAD: ci}
                z2.fragor = lambda: [sjalv_ja(351, timmar=200)]
                with contextlib.redirect_stdout(io.StringIO()):
                    v.kor(gh2, z2, NU, RegistreradGren(prs), v.Tur())
                self.assertEqual([s[1] for s in z2.skrivet], ["misslyckad"])

    def test_l1_ingen_natt_efter_inforandet_ger_paus(self):
        self.assert_mergad({}, nu=v.NATT_INFORD_SENAST - datetime.timedelta(seconds=1))
        self.assertIn("ingen nattkörning på main efter 2026-11-24", self.assert_pausad({}, nu=v.NATT_INFORD_SENAST))


class KontraktNatten(unittest.TestCase):
    """Natt och paus (Tobias 2026-11-17): Kontrakt körs varje natt på main (schedule), med exakt samma jobb som vid
    push till main. nattlage läser schedule-körningarna av just den workflowen (NATT_WORKFLOW), inte jobbnamn."""

    def setUp(self):
        import yaml
        self.wf = yaml.safe_load((REPO / ".github" / "workflows" / v.NATT_WORKFLOW).read_text(encoding="utf-8"))
        self.on = self.wf.get("on", self.wf.get(True))

    def test_triggarna(self):
        self.assertEqual(self.wf["name"], "Kontrakt")
        self.assertEqual(self.on["push"], {"branches": ["main"]})
        self.assertIn("pull_request", self.on)
        self.assertEqual(self.on["schedule"], [{"cron": "41 2 * * *"}])

    def test_b1_ingen_workflow_dispatch(self):
        """B1 (granskningen av 61da4290): workflow_dispatch kan startas på en PR-gren och lägga nya kontroller med
        samma namn på PR-headen, utan publiceringsgrinden. Kontrakt startas bara av push till main, pull_request och
        schedule (som GitHub bara kör på standardgrenen)."""
        self.assertEqual(set(self.on), {"push", "pull_request", "schedule"})
        self.assertNotIn("workflow_dispatch", self.on)
        text = (REPO / ".github" / "workflows" / v.NATT_WORKFLOW).read_text("utf-8")
        self.assertIsNone(re.search(r"^[^#\n]*workflow_dispatch", text, re.M), "workflow_dispatch utanför en kommentar")

    def test_natten_kor_samma_jobb_som_push_till_main(self):
        """Inget jobb har ett villkor på händelsen: natten kör alla jobb, också hela DB-kedjan, och ingen obligatorisk
        check run på mainheaden blir "skipped". Det enda händelsevillkoret är PR-grinden i python-jobbet, som läser bara
        det en pull request lägger till."""
        villkor, jobbvillkor = [], {}
        for namn, jobb in self.wf["jobs"].items():
            if "if" in jobb:
                jobbvillkor[namn] = jobb["if"]
            villkor += [(namn, s["if"]) for s in jobb["steps"] if "if" in s]
        # Snabbspåret (2026-11-24, 2026-11-26 punkt 1) och delningen (2026-11-26): databaskedjans delar (matrisjobbet
        # databasdel) styrs av jobbet databasvag, som kan säga nej på en pull request och vid push till main. Natten kör
        # alltid hela kedjan (scripts/ci_databas_behovs.beslut). Det obligatoriska jobbet databas körs alltid (always()).
        # Z0: bara utfallet true kör delarna; på natten är det alltid true (cdb.vag nedan).
        # Basbilden (2026-12-08): grunden byggs bara när delarna ska köras, med samma villkor.
        self.assertEqual(jobbvillkor, {"databasgrund": "needs.databasvag.outputs.databas == 'true'",
                                       "databasdel": "needs.databasvag.outputs.databas == 'true'", "databas": "always()"})
        for v_ in jobbvillkor.values():
            self.assertNotIn("event", v_)
        bas = [v for v in villkor if v == ("databasdel", "matrix.del == 'bas'")]
        self.assertEqual(len(bas), 3)
        g0 = [v for v in villkor if v == ("databasdel", "matrix.del == 'slut-1a'")]
        self.assertEqual(len(g0), 1)
        self.assertEqual([v for v in villkor if v not in bas + g0], [("python", "github.event_name == 'pull_request'")])
        spec = importlib.util.spec_from_file_location("ci_databas_behovs", REPO / "scripts" / "ci_databas_behovs.py")
        cdb = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cdb)
        self.assertTrue(cdb.beslut("schedule", ["docs/zeus/AGARBESLUT.md"])[0])
        self.assertTrue(cdb.beslut("schedule", None)[0])
        self.assertTrue(cdb.beslut("push", ["supabase/migrations/351_x.sql"])[0])
        self.assertTrue(cdb.beslut("push", None)[0])
        self.assertFalse(cdb.beslut("push", ["docs/zeus/AGARBESLUT.md"])[0])
        # Natten frågar aldrig efter etikett eller bevis: hela kedjan, också med ett bevis för samma träd.
        for etiketter in ([], ["klar-for-merge"]):
            for har_bevis in (False, True):
                self.assertEqual(cdb.vag("schedule", True, etiketter, har_bevis), "true")

    def test_db_kontrollen_samlar_hela_kedjan(self):
        """Delningen 2026-11-26 (kedjan nådde 120 minuter): kontrollen med det obligatoriska namnet är ett samlande jobb.
        Kedjan körs i matrisjobbet databasdel, en del per rad; natten kör alla delar, eftersom snabbspåret alltid säger
        ja på schedule. Vilka prov som hör till vilken del prövas i tests/test_ci_databas_behovs.py (Delning)."""
        db = self.wf["jobs"]["databas"]
        self.assertEqual(db["name"], "Migrationer och självtester (Postgres 16 med Supabase-stubbar)")
        self.assertEqual(db["needs"], ["databasvag", "databasdel"])
        self.assertEqual(db["if"], "always()")
        delar = self.wf["jobs"]["databasdel"]
        self.assertLessEqual(delar["timeout-minutes"], 180)
        self.assertEqual(delar["strategy"]["matrix"]["del"], ["bas"] + ["slut-%d%s" % (d, b) for d in range(1, 5) for b in "abc"])
        korningar = [s["run"] for s in delar["steps"] if s.get("run", "").startswith("sh ")]
        self.assertEqual(korningar, ["sh tests/db/selftest.sh", "sh tests/db/samtidighet_099.sh",
                                     "sh tests/db/larande_kontroll.sh", "sh tests/db/budget_5000_parallel.sh"])
        # Qodo på #883: ingen token i git config medan PR-koden körs.
        for namn in ("databasvag", "databasdel"):
            checkout = [s for s in self.wf["jobs"][namn]["steps"] if s.get("uses", "").startswith("actions/checkout@")]
            self.assertEqual(len(checkout), 1)
            self.assertIs(checkout[0]["with"]["persist-credentials"], False)
        self.assertEqual([s for s in db["steps"] if "uses" in s], [])
        self.assertEqual([k for k in self.wf["jobs"] if k.startswith("databas")], ["databasvag", "databasgrund", "databasdel", "databas"])


class EtikettIgen(unittest.TestCase):
    """Tobias 2026-12-08: engångsetiketten. Verkställaren sätter klar-for-merge igen en gång per ny head, bara när
    kedjan väntar på etiketten, och aldrig när något annat är rött (ett prov, taket)."""

    class GH:
        def __init__(self, checks, ann):
            self.checks, self.ann, self.anrop = checks, ann, []

        def get(self, path):
            self.anrop.append(("GET", path))
            if "/annotations" in path:
                return 200, self.ann
            return 200, {"check_runs": self.checks}

        def call(self, method, path, body=None):
            self.anrop.append((method, path, body))
            return 200, {}

    def kor(self, checks, ann, etiketter=("klar-for-merge",)):
        gh = self.GH(checks, ann)
        skriv = self.GH([], [])
        pr = {"labels": [{"name": n} for n in etiketter]}
        return v.etikett_igen(gh, lambda: skriv, 1500, pr, HEAD), skriv.anrop

    def db(self, conclusion="failure", status="completed"):
        return {"id": 11, "name": v.DB_KONTROLL, "status": status, "conclusion": conclusion}

    def test_vantar_ger_ny_etikett(self):
        rad, anrop = self.kor([self.db(), {"name": "Växeln (Edge Function)", "status": "completed",
                                          "conclusion": "success"}],
                              [{"annotation_level": "failure", "title": v.VANTAR_TITEL}])
        self.assertIn("etiketten sattes igen", rad)
        self.assertEqual(anrop, [("DELETE", "/issues/1500/labels/klar-for-merge", None),
                                 ("POST", "/issues/1500/labels", {"labels": ["klar-for-merge"]})])

    def test_nekad_post_rapporteras_som_fel(self):
        gh = self.GH([self.db()], [{"title": v.VANTAR_TITEL}])

        class Nekad(self.GH):
            def call(self, method, path, body=None):
                self.anrop.append((method, path, body))
                return (403, {}) if method == "POST" else (200, {})
        rad = v.etikett_igen(gh, lambda: Nekad([], []), 1500, {"labels": [{"name": "klar-for-merge"}]}, HEAD)
        self.assertIn("kunde inte sättas igen", rad)
        self.assertIn("403", rad)

    def test_inget_annat_sattes_om(self):
        vantar = [{"annotation_level": "failure", "title": v.VANTAR_TITEL}]
        fall = {
            "utan etiketten": ([self.db()], vantar, ()),
            "taket": ([self.db()], [{"title": "Databaskedjan har nått taket"}], ("klar-for-merge",)),
            "rött prov": ([self.db()], [{"title": "Databaskedjan"}], ("klar-for-merge",)),
            "annan röd kontroll": ([self.db(), {"name": "x", "status": "completed", "conclusion": "failure"}], vantar,
                                   ("klar-for-merge",)),
            "något körs": ([self.db(), {"name": "x", "status": "in_progress", "conclusion": None}], vantar,
                           ("klar-for-merge",)),
            "databas grön": ([self.db("success")], vantar, ("klar-for-merge",)),
        }
        for namn, (checks, ann, et) in fall.items():
            with self.subTest(namn=namn):
                rad, anrop = self.kor(checks, ann, et)
                self.assertIsNone(rad)
                self.assertEqual(anrop, [])

    def test_kedja_extra_satts_aldrig_av_verkstallaren(self):
        text = (REPO / "scripts" / "agarbeslut_verkstall.py").read_text(encoding="utf-8")
        self.assertNotIn('"kedja-extra"', text)
        am = (REPO / "scripts" / "auto_merge.py").read_text(encoding="utf-8")
        self.assertNotIn('"kedja-extra"', am)


if __name__ == "__main__":
    unittest.main()
