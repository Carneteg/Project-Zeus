"""183: workflowet zeus-agarbeslut verkställer bara ett ja, bara med grön CI och exakt head."""
import datetime
import importlib.util
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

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
        self.assertIn("if: github.ref == 'refs/heads/main'", wf)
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
BYGG_MJS = """import { readFileSync, readdirSync, writeFileSync } from "node:fs";
const T = [["sites-admin/src", "sites-admin/index.html"], ["sites-admin/v3/src", "sites-admin/v3/index.html"]];
const check = process.argv.includes("--check");
let fel = false;
for (const [s, o] of T) {
  const h = readdirSync(s).sort().map((f) => readFileSync(s + "/" + f, "utf8")).join("");
  if (check) { if (readFileSync(o, "utf8") !== h) fel = true; } else writeFileSync(o, h);
}
if (fel) process.exit(1);
"""
GREN = "zeus/s-11111111-42"


def _git(cwd, *args):
    env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
               GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    return subprocess.run(["git", *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()


@unittest.skipUnless(shutil.which("node") and shutil.which("git"), "node och git krävs")
class SjalvbyggetEfterMain(unittest.TestCase):
    """211: verkställaren tar själv in main i en självbyggd PR, bara med de granskade ändringarna."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="zeus-test-verk-")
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
        self.assertIn("ändringen i app.js är inte den granskade", z.skrivet[0][2])

    def test_ny_fil_eller_felbyggd_sida_ger_misslyckad(self):
        _git(self.dev, "checkout", "-q", GREN)
        self.skriv("ny.txt", "ny\n")
        ny = self.commit("ny fil")
        _git(self.dev, "push", "-q", "origin", GREN)
        _, z, _ = self.kor(ny, "clean")
        self.assertIn("andra filer än de granskade", z.skrivet[0][2])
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


if __name__ == "__main__":
    unittest.main()
