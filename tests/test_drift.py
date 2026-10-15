"""Migration 066: Claude queues drift commands from a fixed list and the
worker runs them between tasks: status, tidy the build worktrees, fetch
code now, restart. Every command is answered before anything that may end
the process, an unknown one is refused, and the status never carries a
secret."""
import os
import re
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, FakeDB, Res = base.worker, base.FakeDB, base.Res


class DriftDB(FakeDB):
    def __init__(self, kommandon):
        super().__init__()
        self.queue = [{"id": f"k{i}", "kommando": k} for i, k in enumerate(kommandon)]
        self.answers = []

    def rpc(self, name, args):
        if name == "zeus_driftkommando_hamta":
            rows = [self.queue.pop(0)] if self.queue else []
            return types.SimpleNamespace(execute=lambda: Res(rows))
        if name == "zeus_driftkommando_klar":
            self.answers.append(args)
            return types.SimpleNamespace(execute=lambda: Res(None))
        return super().rpc(name, args)


class Commands(unittest.TestCase):
    def setUp(self):
        self.saved = (worker.drift_status, worker.drift_stada, worker.restart_worker,
                      worker.check_code_update, worker.log_db_event)
        worker.log_db_event = lambda *a, **k: None

    def tearDown(self):
        (worker.drift_status, worker.drift_stada, worker.restart_worker,
         worker.check_code_update, worker.log_db_event) = self.saved

    def test_status_and_tidy_are_answered(self):
        worker.drift_status = lambda c, w: {"version": "abc"}
        worker.drift_stada = lambda c, w: {"borttagna": ["f94955fc"], "kvar": []}
        db = DriftDB(["status", "stada_arbetskopior"])
        worker.handle_drift_commands(db, "w1")
        self.assertEqual([(a["p_id"], a["p_ok"]) for a in db.answers], [("k0", True), ("k1", True)])
        self.assertEqual(db.answers[1]["p_resultat"]["borttagna"], ["f94955fc"])

    def test_an_unknown_command_is_refused(self):
        db = DriftDB(["kor_skal"])
        worker.handle_drift_commands(db, "w1")
        self.assertEqual((db.answers[0]["p_ok"], db.answers[0]["p_resultat"]["fel"]), (False, "okänt kommando"))

    def test_restart_is_answered_before_the_process_ends(self):
        order = []
        db = DriftDB(["starta_om", "status"])

        def restart(client, worker_id, orsak):
            order.append(("restart", len(db.answers)))
            raise SystemExit(3)
        worker.restart_worker = restart
        with self.assertRaises(SystemExit) as cm:
            worker.handle_drift_commands(db, "w1")
        self.assertEqual(cm.exception.code, 3)
        self.assertEqual(order, [("restart", 1)])
        self.assertEqual(len(db.queue), 1)  # the next command waits for the new process

    def test_fetch_code_checks_at_once(self):
        calls = []
        worker.check_code_update = lambda c, w: calls.append(worker._last_update_check)
        worker._last_update_check = 12345.0
        db = DriftDB(["hamta_kod"])
        worker.handle_drift_commands(db, "w1")
        self.assertEqual(calls, [0.0])
        self.assertTrue(db.answers[0]["p_ok"])

    def test_a_failing_command_is_an_answer_without_secrets(self):
        def boom(c, w):
            raise RuntimeError("fatal: https://user:hemlig@github.com/x")
        worker.drift_stada = boom
        db = DriftDB(["stada_arbetskopior"])
        worker.handle_drift_commands(db, "w1")
        self.assertFalse(db.answers[0]["p_ok"])
        self.assertNotIn("hemlig", db.answers[0]["p_resultat"]["fel"])

    def test_no_database_support_yet_is_quiet(self):
        class Old(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("function zeus_driftkommando_hamta does not exist")
        worker.handle_drift_commands(Old(), "w1")  # no exception


class StatusAndTidy(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name).resolve()
        self.bygg = t / "zeus-bygg"
        (self.bygg / "aaaaaaaa").mkdir(parents=True)
        (self.bygg / "bbbbbbbb").mkdir()
        self.saved = worker._byggmapp, worker.KONSOL_LOGG, worker._git_ut
        worker._byggmapp = lambda: self.bygg
        worker._git_ut = lambda *a: ""
        worker.KONSOL_LOGG = t / "worker-konsol.log"
        worker.KONSOL_LOGG.write_text(
            "rad 1\nfatal: https://tobias:ghp_hemligt123@github.com/x\nnyckel sk-ant-abcdefghijklmnop\n",
            encoding="utf-8")

    def tearDown(self):
        worker._byggmapp, worker.KONSOL_LOGG, worker._git_ut = self.saved
        self.tmp.cleanup()

    def test_status_lists_worktrees_and_redacts_the_console(self):
        st = worker.drift_status(FakeDB(), "w1")
        self.assertEqual(st["arbetskopior"], ["aaaaaaaa", "bbbbbbbb"])
        self.assertEqual(st["pid"], os.getpid())
        konsol = "\n".join(st["konsol"])
        self.assertIn("rad 1", konsol)
        self.assertNotIn("ghp_hemligt123", konsol)
        self.assertNotIn("abcdefghijklmnop", konsol)
        self.assertIn("tjanst", st)
        self.assertTrue(st["konsollogg_finns"])


    def test_tidy_keeps_the_active_build_only(self):
        db = FakeDB()
        db.rows["agent_tasks"] = [
            {"id": "aaaaaaaa-1111", "status": "running", "claimed_by": "w1"},
            {"id": "bbbbbbbb-2222", "status": "cancelled", "claimed_by": "w1"},
        ]
        saved = worker.leverans.Leverans
        worker.leverans.Leverans = lambda root, name: types.SimpleNamespace(cleanup=lambda: None)
        try:
            out = worker.drift_stada(db, "w1")
        finally:
            worker.leverans.Leverans = saved
        self.assertEqual(out, {"borttagna": ["bbbbbbbb"], "kvar": ["aaaaaaaa"]})
        self.assertTrue((self.bygg / "aaaaaaaa").exists())
        self.assertFalse((self.bygg / "bbbbbbbb").exists())


class SurvivesNetworkHiccups(unittest.TestCase):
    def test_a_502_in_the_main_loop_waits_and_retries(self):
        src = Path(worker.__file__).read_text(encoding="utf-8")
        loop = src[src.index("        while True:\n            try:\n                heartbeat(client, worker_id)"):]
        head = loop[:900]
        self.assertIn("row = read_own_row(client, worker_id)", head)
        self.assertIn("except Exception", head)
        self.assertIn("time.sleep(NETWORK_RETRY_SECONDS)", head)
        self.assertIn("continue", head)


class TestSuiteOnABranch(unittest.TestCase):
    def setUp(self):
        self.saved = worker.leverans.Leverans, worker.log_db_event
        worker.log_db_event = lambda *a, **k: None
        self.made = []
        test = self

        class Lev:
            base = "c" * 40

            def __init__(self, root, name):
                self.name, self.cleaned, self.ref = name, False, None
                test.made.append(self)

            def prepare_ref(self, ref):
                self.ref = ref

            def run_tests(self):
                return {"ok": False, "antal": 3, "misslyckade": 1, "fel_tester": ["test_a.K.test_b"]}

            def cleanup(self):
                self.cleaned = True
        worker.leverans.Leverans = Lev

    def tearDown(self):
        worker.leverans.Leverans, worker.log_db_event = self.saved

    def test_the_failing_tests_are_reported_and_the_worktree_removed(self):
        db = DriftDB([])
        db.queue = [{"id": "k1", "kommando": "testsvit", "argument": "zeus/b-e59017dc"}]
        worker.handle_drift_commands(db, "w1")
        svar = db.answers[0]
        self.assertTrue(svar["p_ok"])
        self.assertEqual(svar["p_resultat"]["fel_tester"], ["test_a.K.test_b"])
        self.assertEqual(svar["p_resultat"]["gren"], "zeus/b-e59017dc")
        self.assertEqual((self.made[0].ref, self.made[0].cleaned), ("zeus/b-e59017dc", True))

    def test_only_main_or_a_build_branch(self):
        for bad in (None, "", "main; del *", "feature/x", "zeus/b-xyz"):
            db = DriftDB([])
            db.queue = [{"id": "k1", "kommando": "testsvit", "argument": bad}]
            worker.handle_drift_commands(db, "w1")
            self.assertFalse(db.answers[0]["p_ok"], bad)
        self.assertEqual(self.made, [])


class OnlyTheFixedList(unittest.TestCase):
    def test_the_worker_and_the_database_share_one_list(self):
        sql = (Path(worker.__file__).with_name("supabase") / "migrations" / "068_drift_testsvit.sql").read_text(encoding="utf-8")
        m = re.search(r"kommando in \(([^)]*)\)", sql)
        self.assertEqual(sorted(re.findall(r"'([a-z_]+)'", m.group(1))), sorted(worker.DRIFT_KOMMANDON))
        self.assertEqual(len(worker.DRIFT_KOMMANDON), 5)


class WindowsTask(unittest.TestCase):
    """install-tjanst.bat: the worker starts at boot (before login) and is
    restarted when it dies; never two; no password in any file."""
    ROOT = Path(worker.__file__).resolve().parent

    def text(self, name):
        return (self.ROOT / name).read_text(encoding="utf-8-sig")

    def test_the_task_starts_at_boot_and_restarts(self):
        ps = self.text("tjanst.ps1")
        for needle in ("-AtStartup", "-AtLogOn", "-RepetitionInterval (New-TimeSpan -Minutes 5)",
                       "-MultipleInstances IgnoreNew", "-RestartCount 999",
                       "-ExecutionTimeLimit ([TimeSpan]::Zero)", "run-worker-loop.bat",
                       "logs\\worker-konsol.log", "Get-Credential", "-Verb RunAs"):
            self.assertIn(needle, ps)

    def test_no_password_is_written_anywhere(self):
        ps = self.text("tjanst.ps1")
        self.assertNotRegex(ps, r"(Set-Content|Out-File|Add-Content|>>?)[^\n]*Password")
        self.assertNotIn("ConvertFrom-SecureString", ps)
        self.assertIn("$cred = $null", ps)

    def test_the_bat_files_call_the_script(self):
        self.assertIn("tjanst.ps1", self.text("install-tjanst.bat"))
        self.assertIn("-Avinstallera", self.text("uninstall-tjanst.bat"))

    def test_the_loop_waits_without_a_console(self):
        loop = self.text("run-worker-loop.bat")
        self.assertIn("ping -n 61 127.0.0.1", loop)
        self.assertNotIn("timeout /t", loop)

    def test_powershell_reads_swedish_correctly(self):
        self.assertTrue((self.ROOT / "tjanst.ps1").read_bytes().startswith(b"\xef\xbb\xbf"))


class VercelSkipsBuildBranches(unittest.TestCase):
    """Builds commit as the worker, not a Vercel team member, so a preview
    of zeus/b-* was always blocked and showed red on the pull request
    (2026-10-15). The build branches never touch the admin pages."""
    def test_both_vercel_projects_skip_zeus_b_branches(self):
        import json
        root = Path(worker.__file__).resolve().parent
        for name in ("admin/vercel.json", "ship/vercel.json", "sites-admin/vercel.json"):
            conf = json.loads((root / name).read_text(encoding="utf-8"))
            self.assertIs(conf["git"]["deploymentEnabled"]["zeus/b-*"], False, name)
            self.assertNotIn("main", conf["git"]["deploymentEnabled"], name)


if __name__ == "__main__":
    unittest.main()
