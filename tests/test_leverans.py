"""B8 (migration 061): an approved build is delivered on its own branch
zeus/b-<task8> from a separate worktree; the worker runs the tests, commits,
pushes that branch only and records a receipt. Red tests and an exhausted
budget become a question for the owner instead of a silent failure."""
import os
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
import leverans

TASK = "8e8e8e8e-3333-4333-8333-333333333333"
OK_TEST = "import unittest\n\nclass T(unittest.TestCase):\n    def test_ok(self):\n        self.assertTrue(True)\n"
BAD_TEST = "import unittest\n\nclass U(unittest.TestCase):\n    def test_bad(self):\n        self.assertTrue(False)\n"


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


class GitRepo(unittest.TestCase):
    """A bare origin and the worker's checkout of main, in a temp dir."""
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        # resolve(): Windows hands out short 8.3 temp paths (TOBIAS~1).
        t = Path(self.tmp.name).resolve()
        self.origin = t / "origin.git"
        git(t, "init", "-q", "--bare", "-b", "main", str(self.origin))
        # Ingen bakgrunds-gc i origin efter push: den kan skriva i mappen medan testet städar.
        git(self.origin, "config", "receive.autogc", "false")
        git(self.origin, "config", "gc.auto", "0")
        git(self.origin, "config", "maintenance.auto", "false")
        self.repo = t / "project-zeus"
        git(t, "clone", "-q", str(self.origin), str(self.repo))
        git(self.repo, "checkout", "-q", "-B", "main")
        (self.repo / "tests").mkdir()
        (self.repo / "tests" / "test_ok.py").write_text(OK_TEST, encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "start")
        git(self.repo, "push", "-q", "origin", "main")
        self.main_sha = git(self.repo, "rev-parse", "HEAD")
        self.cwd = os.getcwd()

    def tearDown(self):
        os.chdir(self.cwd)
        self.tmp.cleanup()


class Delivery(GitRepo):
    def test_the_build_gets_its_own_worktree_and_branch_outside_the_checkout(self):
        lev = leverans.Leverans(self.repo, TASK)
        d = lev.prepare()
        self.assertEqual(lev.branch, "zeus/b-8e8e8e8e")
        self.assertEqual(d, self.repo.parent / "zeus-bygg" / "8e8e8e8e")
        self.assertEqual(git(d, "branch", "--show-current"), "zeus/b-8e8e8e8e")
        self.assertEqual(git(self.repo, "branch", "--show-current"), "main")
        with lev.inside():
            Path("ny.txt").write_text("x", encoding="utf-8")
        self.assertTrue((d / "ny.txt").exists())
        self.assertFalse((self.repo / "ny.txt").exists())
        self.assertEqual(git(self.repo, "status", "--porcelain", "--untracked-files=no"), "")

    def test_green_tests_commit_and_push_only_the_task_branch(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        (lev.dir / "products").mkdir()
        (lev.dir / "products" / "app.py").write_text("print('hej')\n", encoding="utf-8")
        tester = lev.run_tests()
        self.assertEqual((tester["ok"], tester["antal"], tester["misslyckade"]), (True, 1, 0))
        sha, files = lev.commit()
        self.assertEqual(files, ["products/app.py"])
        lev.push()
        self.assertEqual(git(self.origin, "rev-parse", "refs/heads/zeus/b-8e8e8e8e"), sha)
        self.assertEqual(git(self.origin, "rev-parse", "refs/heads/main"), self.main_sha)
        lev.cleanup()
        self.assertFalse(lev.dir.exists())
        self.assertEqual(git(self.repo, "rev-parse", "zeus/b-8e8e8e8e"), sha)

    def test_red_tests_are_reported_and_nothing_changed_gives_no_commit(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        self.assertIsNone(lev.commit())
        (lev.dir / "tests" / "test_bad.py").write_text(BAD_TEST, encoding="utf-8")
        tester = lev.run_tests()
        self.assertEqual((tester["ok"], tester["antal"], tester["misslyckade"]), (False, 2, 1))
        self.assertEqual(tester["fel_tester"], ["test_bad.U.test_bad"])
        self.assertTrue(tester["utdrag"])

    def test_a_pushed_branch_can_be_tested_in_a_detached_worktree(self):
        lev = leverans.Leverans(self.repo, "testsvit1")
        lev.prepare_ref("main")
        self.assertEqual(lev.base, self.main_sha)
        self.assertTrue((lev.dir / "tests" / "test_ok.py").exists())
        self.assertTrue(lev.run_tests()["ok"])
        lev.cleanup()
        self.assertFalse(lev.dir.exists())
        with self.assertRaises(RuntimeError):
            lev.prepare_ref("feature/x")

    def test_a_retry_starts_over_from_main(self):
        first = leverans.Leverans(self.repo, TASK)
        first.prepare()
        (first.dir / "a.txt").write_text("1", encoding="utf-8")
        again = leverans.Leverans(self.repo, TASK)
        again.prepare()
        self.assertFalse((again.dir / "a.txt").exists())

    def test_the_push_never_names_main(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        lev.branch = "main"
        with self.assertRaises(RuntimeError):
            lev.push()

    def test_writes_stay_inside_the_worktree_and_out_of_git(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        policy = lev.build_policy()
        self.assertIsNone(policy("write_file", {"path": "products/app.py", "content": "x"}))
        self.assertIsNone(policy("run_shell", {"command": "ls"}))  # left to the owner's approval gate
        for path in ("../project-zeus/worker_v1_2.py", str(self.repo / "worker_v1_2.py"),
                     ".git/config", "/etc/passwd"):
            self.assertFalse(policy("write_file", {"path": path, "content": "x"})["success"], path)


SKIP_TEST = ("import unittest\n\nclass S(unittest.TestCase):\n    @unittest.skip(\"trasig\")\n"
             "    def test_hoppad(self):\n        self.assertTrue(False)\n")


class SkippedTests(GitRepo):
    """ADR-002: a skipped test is never a delivered one."""
    def test_an_old_skip_is_reported_but_at_least_one_test_must_run(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        (lev.dir / "tests" / "test_skip.py").write_text(SKIP_TEST, encoding="utf-8")
        res = lev.run_tests()
        self.assertTrue(res["ok"])
        self.assertEqual((res["antal"], res["hoppade"]), (2, 1))
        self.assertEqual(res["hoppade_tester"], ["test_skip.S.test_hoppad"])
        (lev.dir / "tests" / "test_ok.py").unlink()
        res = lev.run_tests()
        self.assertFalse(res["ok"])
        self.assertIn("inget test kördes", res["fel"])
        lev.cleanup()

    def test_a_build_that_adds_a_skip_is_caught_in_its_diff(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        (lev.dir / "tests" / "test_skip.py").write_text(SKIP_TEST, encoding="utf-8")
        (lev.dir / "tests" / "app.spec.ts").write_text("test.fixme('köp', async () => {});\n", encoding="utf-8")
        sha, _ = lev.commit()
        hits = lev.nya_hoppningar(sha)
        self.assertEqual(len(hits), 2)
        self.assertTrue(any(h.startswith("tests/test_skip.py:4: @unittest.skip") for h in hits), hits)
        self.assertTrue(any(h.startswith("tests/app.spec.ts:1: test.fixme") for h in hits), hits)
        lev.cleanup()

    def test_the_worker_turns_a_new_skip_into_red_tests(self):
        class Lev(FakeLev):
            def nya_hoppningar(self, sha):
                return ["tests/test_x.py:3: @unittest.skip('trasig')"]
        db, lev = RecordingDB(), Lev({"ok": True, "kommando": "x", "antal": 3, "misslyckade": 0, "hoppade": 1})
        line = worker.leverera_bygge(db, TASK, lev)
        kv = [a for n, a in db.calls if n == "zeus_leverans_kvittera"][0]
        self.assertFalse(kv["p_tester"]["ok"])
        self.assertEqual(kv["p_tester"]["nya_hoppningar"], ["tests/test_x.py:3: @unittest.skip('trasig')"])
        self.assertIn("tester röda", line)


class ParseUnittest(unittest.TestCase):
    def test_skips_and_expected_failures(self):
        out = ("test_a (m.K.test_a) ... ok\ntest_b (m.K.test_b) ... skipped 'x'\n"
               "test_c (m.K.test_c)\nEn docstring ... skipped 'y'\n\nRan 3 tests in 0s\n\n"
               "OK (skipped=2, expected failures=1)")
        self.assertEqual(leverans.parse_hoppade(out), (2, 1, 0))
        self.assertEqual(leverans.parse_skipped(out), ["m.K.test_b", "m.K.test_c"])
        self.assertEqual(leverans.parse_hoppade("Ran 3 tests\n\nOK"), (0, 0, 0))

    def test_failed_test_names(self):
        out = ("FAIL: test_x (test_a.K.test_x)\n----\nERROR: test_y (test_b.L.test_y)\n"
               "FAIL: test_x (test_a.K.test_x)\nRan 9 tests in 1s\n\nFAILED (failures=2, errors=1)")
        self.assertEqual(leverans.parse_failures(out), ["test_a.K.test_x", "test_b.L.test_y"])
        self.assertEqual(leverans.tail("a\nfatal: https://user:hemlig@github.com/x", 1),
                         ["fatal: https://***@github.com/x"])

    def test_summary_lines(self):
        self.assertEqual(leverans.parse_unittest("...\nRan 12 tests in 0.1s\n\nOK\n"), (12, 0))
        self.assertEqual(leverans.parse_unittest("Ran 5 tests in 1s\n\nFAILED (failures=2, errors=1)"), (5, 3))
        self.assertEqual(leverans.parse_unittest("crash"), (0, 0))


class RecordingDB(FakeDB):
    def __init__(self):
        super().__init__()
        self.calls = []

    def rpc(self, name, args):
        self.calls.append((name, args))
        if name.startswith("zeus_sidoeffekt_"):
            return super().rpc(name, args)
        if name == "zeus_leverans_kvittera":
            return types.SimpleNamespace(execute=lambda: Res({"kvitto_id": "k1", "levererad": args["p_tester"]["ok"]}))
        return types.SimpleNamespace(execute=lambda: Res({"eskalerad": True}))


class FakeLev:
    branch = "zeus/b-8e8e8e8e"

    def __init__(self, tester, commit=("a" * 40, ["products/app.py"]), push_fails=False):
        self.tester, self._commit, self.push_fails = tester, commit, push_fails
        self.pushed = 0

    def run_tests(self):
        return self.tester

    def commit(self):
        return self._commit

    def push(self):
        if self.push_fails:
            raise RuntimeError("fatal: https://user:hemlig@github.com ...")
        self.pushed += 1


class WorkerDelivery(unittest.TestCase):
    def test_green_receipt(self):
        db, lev = RecordingDB(), FakeLev({"ok": True, "kommando": "x", "antal": 3, "misslyckade": 0})
        line = worker.leverera_bygge(db, TASK, lev)
        kv = [a for n, a in db.calls if n == "zeus_leverans_kvittera"][0]
        self.assertEqual((kv["p_branch"], kv["p_commit_sha"], kv["p_filer"]), (lev.branch, "a" * 40, ["products/app.py"]))
        self.assertIn("tester gröna", line)
        self.assertEqual(lev.pushed, 1)

    def test_the_push_is_done_once_per_commit(self):
        db, lev = RecordingDB(), FakeLev({"ok": True, "kommando": "x", "antal": 1, "misslyckade": 0})
        worker.leverera_bygge(db, TASK, lev)
        worker.leverera_bygge(db, TASK, lev)
        self.assertEqual(lev.pushed, 1)

    def test_red_tests_still_get_a_receipt(self):
        db, lev = RecordingDB(), FakeLev({"ok": False, "kommando": "x", "antal": 3, "misslyckade": 1})
        line = worker.leverera_bygge(db, TASK, lev)
        self.assertIn("eskalerad", line)
        self.assertTrue(any(n == "zeus_leverans_kvittera" for n, _ in db.calls))

    def test_a_failed_push_gives_no_receipt_and_leaks_no_git_output(self):
        db, lev = RecordingDB(), FakeLev({"ok": True, "kommando": "x", "antal": 1, "misslyckade": 0}, push_fails=True)
        with self.assertRaises(RuntimeError) as cm:
            worker.leverera_bygge(db, TASK, lev)
        self.assertNotIn("hemlig", str(cm.exception))
        self.assertFalse(any(n == "zeus_leverans_kvittera" for n, _ in db.calls))
        self.assertEqual(db.rows["zeus_sidoeffekter"], {})

    def test_no_change_no_receipt(self):
        db, lev = RecordingDB(), FakeLev({"ok": True, "kommando": "x", "antal": 1, "misslyckade": 0}, commit=None)
        self.assertIn("inga filer", worker.leverera_bygge(db, TASK, lev))
        self.assertEqual(db.calls, [])


class BudgetEscalation(unittest.TestCase):
    def setUp(self):
        self.saved = agent.run_agent, worker.sync_reports, worker.log_db_event
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None

    def tearDown(self):
        agent.run_agent, worker.sync_reports, worker.log_db_event = self.saved

    def test_a_budget_stop_is_escalated_and_the_task_fails(self):
        db = RecordingDB()
        db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]

        def run_agent(goal, **kw):
            raise RuntimeError("växeln HTTP 402 budget_spärr: uppdraget har förbrukat sin budget")
        agent.run_agent = run_agent
        worker.run_task(db, "w1", {"id": TASK, "goal": "[TEXTLÄGE] RESEARCH x"}, 5)
        self.assertEqual(db.rows["agent_tasks"][0]["status"], "failed")
        esk = [a for n, a in db.calls if n == "zeus_eskalera"]
        self.assertEqual(esk[0]["p_kod"], "budget_slut")




class ProjektTestkatalog(unittest.TestCase):
    """#104/#105: one derived folder per project, never a free string; Zeus keeps tests/."""

    def test_zeus_keeps_its_command(self):
        self.assertEqual(leverans.test_command(), leverans.TEST_COMMAND)

    def test_a_project_gets_exactly_zeus_tests_slug(self):
        self.assertEqual(leverans.projekt_testkatalog("lokala-ai-nyhetspoddar"), "zeus_tests/lokala-ai-nyhetspoddar")
        self.assertEqual(leverans.test_command("zeus_tests/frisor")[-1], "zeus_tests/frisor")

    def test_the_root_can_never_be_a_slug_and_odd_input_is_refused(self):
        for slug in ("zeus_tests", "tests/x", "-ab", "ab-", "a", "Frisor", "../x", "", None):
            with self.assertRaises(ValueError, msg=slug):
                leverans.projekt_testkatalog(slug)
        for katalog in ("zeus_tests/../x", "zeus_tests/frisor/x", "tests/frisor", "zeus_tests/frisor; rm -rf /",
                        "zeus_tests", None, 5):
            with self.assertRaises(ValueError, msg=katalog):
                leverans.test_command(katalog)

    def test_the_review_diff_takes_one_folder_or_several(self):
        anrop = []

        class L(leverans.Leverans):
            def git(self, *args):
                anrop.append(args)
                return "x" if args[0] == "merge-base" else ""
        lev = L("/tmp", "12345678-aaaa-bbbb-cccc-000000000000")
        lev.base = "a" * 40
        lev.diff("b" * 40, "frisor")
        lev.diff("b" * 40, ("frisor", "zeus_tests/frisor"))
        self.assertEqual(anrop[1][-2:], ("--", "frisor"))
        self.assertEqual(anrop[3][-3:], ("--", "frisor", "zeus_tests/frisor"))


if __name__ == "__main__":
    unittest.main()
