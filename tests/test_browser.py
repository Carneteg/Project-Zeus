"""B12: the browser tools run Playwright's sync API in one dedicated thread,
so a running asyncio loop in the caller's thread (the error that failed the
old research task) or a call from another thread cannot break them, and no
browser failure can fail a whole task."""
import asyncio
import importlib
import sys
import threading
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))


class FakePage:
    def __init__(self, owner):
        self.owner, self.url = owner, "about:blank"

    def _check(self):
        if threading.get_ident() != self.owner:
            raise RuntimeError("greenlet: cannot switch to a different thread")

    def goto(self, url, **kw):
        self._check()
        self.url = url

    def title(self):
        self._check()
        return "Titel"

    def is_closed(self):
        return False


class FakePlaywright:
    starts = []
    fail_start = False

    def start(self):
        # Like the real sync API: refuse inside a running asyncio loop.
        try:
            asyncio.get_running_loop()
            raise RuntimeError("It looks like you are using Playwright Sync API inside the asyncio loop.")
        except RuntimeError as e:
            if "Sync API" in str(e):
                raise
        if FakePlaywright.fail_start:
            raise RuntimeError("Executable doesn't exist")
        FakePlaywright.starts.append(threading.current_thread().name)
        owner = threading.get_ident()
        context = types.SimpleNamespace(pages=[], close=lambda: None,
                                        new_page=lambda: FakePage(owner))
        return types.SimpleNamespace(
            chromium=types.SimpleNamespace(launch_persistent_context=lambda **kw: context),
            stop=lambda: None)


class Browser(unittest.TestCase):
    def setUp(self):
        self.saved = {k: sys.modules.get(k) for k in ("playwright", "playwright.sync_api", "browser_controller")}
        sync_api = types.ModuleType("playwright.sync_api")
        sync_api.sync_playwright = FakePlaywright
        sys.modules["playwright"] = types.ModuleType("playwright")
        sys.modules["playwright.sync_api"] = sync_api
        sys.modules.pop("browser_controller", None)
        self.bc = importlib.import_module("browser_controller")
        FakePlaywright.starts, FakePlaywright.fail_start = [], False

    def tearDown(self):
        self.bc.stop_browser()
        self.bc._executor.shutdown(wait=True)
        for k, v in self.saved.items():
            if v is None:
                sys.modules.pop(k, None)
            else:
                sys.modules[k] = v

    def test_it_works_from_inside_a_running_asyncio_loop(self):
        async def research():
            return self.bc.browser_open("example.com")
        out = asyncio.run(research())
        self.assertTrue(out["success"], out)
        self.assertEqual(out["url"], "https://example.com")
        self.assertTrue(FakePlaywright.starts[0].startswith("zeus-browser"))

    def test_calls_from_different_threads_share_the_browser_thread(self):
        first = self.bc.browser_open("https://a.example")
        result = {}
        t = threading.Thread(target=lambda: result.update(self.bc.browser_open("https://b.example")))
        t.start()
        t.join()
        self.assertTrue(first["success"])
        self.assertTrue(result["success"], result)
        self.assertEqual(len(FakePlaywright.starts), 1)

    def test_a_browser_that_cannot_start_is_an_answer_not_an_exception(self):
        FakePlaywright.fail_start = True
        for call in (lambda: self.bc.browser_open("https://a.example"), self.bc.browser_state,
                     self.bc.browser_links, lambda: self.bc.browser_click("x")):
            out = call()
            self.assertFalse(out["success"])
            self.assertIn("Executable", out["error"])
        FakePlaywright.fail_start = False
        self.assertTrue(self.bc.browser_open("https://a.example")["success"])

    def test_the_old_error_gets_a_clear_hint(self):
        out = self.bc._guarded(lambda: (_ for _ in ()).throw(
            RuntimeError("It looks like you are using Playwright Sync API inside the asyncio loop.")))
        self.assertFalse(out["success"])
        self.assertIn("fetch_url", out["error"])


class WorkerStopsTheBrowser(unittest.TestCase):
    def test_run_task_closes_the_browser_after_every_task(self):
        import test_board_os as base
        worker, agent = base.worker, base.agent
        db = base.FakeDB()
        db.rows["agent_tasks"] = [{"id": "t1", "status": "claimed", "claimed_by": "w1"}]
        stopped = []
        saved = agent.run_agent, worker.sync_reports, worker.log_db_event, getattr(agent, "browser_controller", None)
        agent.run_agent = lambda goal, **kw: {"status": "completed", "summary": "ok"}
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None
        agent.browser_controller = types.SimpleNamespace(stop_browser=lambda: stopped.append(1))
        try:
            worker.run_task(db, "w1", {"id": "t1", "goal": "[TEXTLÄGE] RESEARCH x"}, 5)
        finally:
            agent.run_agent, worker.sync_reports, worker.log_db_event, agent.browser_controller = saved
        self.assertEqual(stopped, [1])


if __name__ == "__main__":
    unittest.main()
