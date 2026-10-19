"""Generalrepetitionen 2026-10-14: a worker started before .env was saved
kept running beside the new one. Both had the same name and so the same
worker id, which the database lock (042) cannot tell apart, and the old one
took the build with the old WRITE_ALLOWLIST. Now one worker per PC holds an
OS lock, the start event says which process it is and which write prefixes
it has, and a build is told that the worker runs the test suite."""
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB = base.worker, base.agent, base.FakeDB


class OneWorkerPerPC(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "worker.lock"

    def tearDown(self):
        self.tmp.cleanup()

    def test_a_second_worker_does_not_get_the_lock(self):
        first = worker.take_instance_lock(self.path, wait_s=0)
        self.assertIsNotNone(first)
        try:
            self.assertIsNone(worker.take_instance_lock(self.path, wait_s=0))
        finally:
            first.close()

    def test_the_lock_is_free_again_when_the_first_worker_ends(self):
        worker.take_instance_lock(self.path, wait_s=0).close()
        again = worker.take_instance_lock(self.path, wait_s=0)
        self.assertIsNotNone(again)
        again.close()

    def test_main_stops_before_touching_the_database(self):
        held = worker.take_instance_lock(self.path, wait_s=0)
        saved = worker.INSTANCE_LOCK, worker.take_instance_lock.__defaults__, worker.get_client
        worker.take_instance_lock.__defaults__ = (self.path, 0)
        worker.get_client = lambda: self.fail("a second worker must not connect")
        try:
            worker.main()
        finally:
            _, worker.take_instance_lock.__defaults__, worker.get_client = saved
            held.close()

    def test_the_lock_file_stays_out_of_git(self):
        gitignore = (Path(worker.__file__).with_name(".gitignore")).read_text(encoding="utf-8")
        self.assertIn("worker.lock", gitignore.splitlines())


class StartEventNamesTheProcess(unittest.TestCase):
    def test_worker_started_has_pid_and_write_allowlist(self):
        src = Path(worker.__file__).read_text(encoding="utf-8")
        start = src.index('"worker_started"')
        event = src[start:start + 200]
        self.assertIn('"pid": os.getpid()', event)
        self.assertIn('"write_allowlist": list(get_write_allowlist())', event)


class BuildLeavesTheSuiteToTheWorker(unittest.TestCase):
    def setUp(self):
        self.saved = (agent.run_agent, worker.sync_reports, worker.log_db_event,
                      worker.bygg_godkannande_status, worker.leverans.Leverans,
                      worker.leverera_bygge)
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None
        worker.bygg_godkannande_status = lambda client, gid: "giltig"
        worker.leverera_bygge = lambda client, task_id, lev, **kw: "levererat"

        class Lev:
            def __init__(self, root, task_id): pass
            def prepare(self): return None
            def build_policy(self): return lambda name, args: None
            def inside(self):
                import contextlib
                return contextlib.nullcontext()
            def cleanup(self): pass
        worker.leverans.Leverans = Lev

    def tearDown(self):
        (agent.run_agent, worker.sync_reports, worker.log_db_event,
         worker.bygg_godkannande_status, worker.leverans.Leverans,
         worker.leverera_bygge) = self.saved

    def test_the_build_goal_says_the_worker_runs_the_suite(self):
        seen = {}

        def run_agent(goal, **kw):
            seen["goal"] = goal
            return {"status": "completed", "summary": "ok"}
        agent.run_agent = run_agent
        db = FakeDB()
        db.rows["agent_tasks"] = [{"id": "t1", "status": "claimed", "claimed_by": "w1"}]
        db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        worker.run_task(db, "w1", {"id": "t1", "goal": "[BYGGE] Bygg x.",
                                   "bygg_godkannande_id": "g1"}, 5)
        self.assertTrue(seen["goal"].startswith("[BYGGE] Bygg x."))
        self.assertIn(worker.BYGG_TESTRAD.strip(), seen["goal"])
        self.assertIn("workern kör den", worker.BYGG_TESTRAD)


if __name__ == "__main__":
    unittest.main()
