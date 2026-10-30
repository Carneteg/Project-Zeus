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
    def __init__(self):
        self.skrivet = []

    def verkstall(self, fraga_id, status, resultat):
        self.skrivet.append((fraga_id, status, resultat))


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


if __name__ == "__main__":
    unittest.main()
