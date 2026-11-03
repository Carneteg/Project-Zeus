"""183: workflowet zeus-agarbeslut verkställer bara ett ja, bara med grön CI och exakt head."""
import datetime
import importlib.util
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


class Sjalvbygget(unittest.TestCase):
    """211: en fråga om en självbyggd PR mergar bara den granskade headen och rapporterar mergen."""

    def kor(self, p, f, checks=GRONA, z=None):
        gh, z = FakeGitHub(p, checks), z or FakeZeus()
        return gh, z, v.hantera(gh, z, f, NU)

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


if __name__ == "__main__":
    unittest.main()
