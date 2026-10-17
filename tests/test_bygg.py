"""B7 (migration 057): a build is anything that writes outside docs/ or runs
a shell command (Tobias 2026-10-12). Without the owner's build approval a run
gets text tools only; a build runs only while its approval is valid."""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker

worker, agent, FakeDB = base.worker, base.agent, base.FakeDB
TASK = "33333333-3333-3333-3333-333333333333"


class TextPolicy(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "docs").mkdir()
        self.policy = worker.make_text_policy(self.root)

    def tearDown(self):
        self.tmp.cleanup()

    def test_text_under_docs_is_left_to_the_normal_gate(self):
        self.assertIsNone(self.policy("write_file", {"path": "docs/rapport.md", "content": "x"}))
        self.assertIsNone(self.policy("write_file", {"path": "docs/bolan/2026-10-13.md", "content": "x"}))
        for name in ("read_file", "fetch_url", "note", "finish_task", "board_state", "board_dispatch"):
            self.assertIsNone(self.policy(name, {"path": "worker_v1_2.py"}), name)

    def test_code_shell_and_escapes_are_a_build(self):
        self.assertIn("B7", self.policy("run_shell", {"command": "python run.py"})["message"])
        for path in ("products/app/main.py", "worker_v1_2.py", "docsx/a.md", "docs/../products/a.py",
                     "/etc/passwd", str(self.root.parent / "utanfor.md"), "sites-admin/index.html"):
            out = self.policy("write_file", {"path": path, "content": "x"})
            self.assertIsNotNone(out, path)
            self.assertFalse(out["success"], path)

    def test_a_symlink_out_of_docs_is_refused(self):
        (self.root / "products").mkdir()
        try:
            (self.root / "docs" / "smyg").symlink_to(self.root / "products")
        except OSError:
            # Windows without developer mode may not create symlinks at all,
            # and then there is no symlink to escape through.
            self.skipTest("symlänkar kan inte skapas här")
        self.assertFalse(self.policy("write_file", {"path": "docs/smyg/a.py", "content": "x"})["success"])


class RunTask(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
        self.db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        self.saved = agent.run_agent, worker.sync_reports, worker.log_db_event
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None

    def tearDown(self):
        agent.run_agent, worker.sync_reports, worker.log_db_event = self.saved

    def run_task(self, task, model_called=True):
        seen = {}

        def run_agent(goal, **kw):
            if not model_called:
                self.fail("modellen anropades")
            seen.update(kw)
            return {"status": "completed", "summary": "klart"}
        agent.run_agent = run_agent
        worker.run_task(self.db, "w1", {"id": TASK, **task}, 5)
        return seen, self.db.rows["agent_tasks"][0]

    def test_an_ordinary_run_is_text_only(self):
        seen, row = self.run_task({"goal": "[TEXTLÄGE] RESEARCH x"})
        self.assertEqual(row["status"], "completed")
        self.assertFalse(seen["tool_policy"]("run_shell", {"command": "ls"})["success"])
        self.assertFalse(seen["tool_policy"]("write_file", {"path": "products/a.py", "content": "x"})["success"])

    def test_a_board_run_is_text_only_and_keeps_its_board_tools(self):
        seen, _ = self.run_task({"goal": "[TEXTLÄGE] [STYRELSE] x"})
        self.assertIsNotNone(seen["board_ops"])
        self.assertFalse(seen["tool_policy"]("run_shell", {"command": "ls"})["success"])

    def test_an_approved_build_gets_the_build_tools_in_its_own_worktree(self):
        """B8: the build works in a worktree on zeus/b-<task8>; delivery and
        cleanup are the worker's (tests/test_leverans.py covers git)."""
        self.db.rows["zeus_bygggodkannanden"] = [{"id": "g1", "status": "giltig"}]
        made = []

        class FakeLev:
            def __init__(self, root, task_id):
                self.branch, self.steps = "zeus/b-33333333", []
                made.append(self)
            def prepare(self): self.steps.append("prepare")
            def build_policy(self): return lambda name, args: "bygg"
            def inside(self):
                import contextlib
                self.steps.append("inside")
                return contextlib.nullcontext()
            def cleanup(self): self.steps.append("cleanup")

        saved = worker.leverans.Leverans, worker.leverera_bygge
        worker.leverans.Leverans = FakeLev
        worker.leverera_bygge = lambda client, task_id, lev, **kw: "B8: levererat"
        try:
            seen, row = self.run_task({"goal": "[BYGGE] bygg", "bygg_godkannande_id": "g1"})
        finally:
            worker.leverans.Leverans, worker.leverera_bygge = saved
        self.assertEqual(row["status"], "completed")
        self.assertEqual(seen["tool_policy"]("write_file", {}), "bygg")
        self.assertIsNone(seen["board_ops"])
        self.assertEqual(made[0].steps, ["prepare", "inside", "cleanup"])
        self.assertIn("B8: levererat", row["result"])

    def test_a_revoked_or_missing_approval_fails_without_a_model_call(self):
        for rows in ([{"id": "g1", "status": "aterkallad"}], []):
            self.db.rows["zeus_bygggodkannanden"] = rows
            self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
            _, row = self.run_task({"goal": "[BYGGE] bygg", "bygg_godkannande_id": "g1"}, model_called=False)
            self.assertEqual(row["status"], "failed")
            self.assertIn("B7", row["error"])


class TheGateIsInTheDatabase(unittest.TestCase):
    """The worker is one layer; the database refuses builds on its own."""
    def test_057_guards_every_build_path(self):
        sql = (Path(__file__).resolve().parents[1] / "supabase" / "migrations"
               / "057_bygggodkannande.sql").read_text(encoding="utf-8")
        for needle in ("create trigger zeus_uppdrag_bygg_guard before insert or update on agent_tasks",
                       "create trigger zeus_projekt_bygg_guard before insert or update on board_projects",
                       "create trigger zeus_bygg_guard before insert or update or delete on zeus_bygggodkannanden",
                       "create trigger zeus_bedomning_guard before insert or update or delete on zeus_bedomningar",
                       "BYGGE\\M", "if not public.is_admin() then"):
            self.assertIn(needle, sql)
        self.assertNotIn("delete from", sql.lower())


if __name__ == "__main__":
    unittest.main()
