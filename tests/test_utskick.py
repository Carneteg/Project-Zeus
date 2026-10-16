"""Migration 077 in the worker: the daily outreach task proposes a target
group and three e-mails per campaign through the database, and nothing else."""
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]


class Outreach(unittest.TestCase):
    def setUp(self):
        self.saved = worker.idempotent
        worker.idempotent = lambda client, task_id, name, fn: fn

    def tearDown(self):
        worker.idempotent = self.saved

    def test_the_proposal_goes_to_the_database_with_the_task(self):
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                data = [{"kampanj_id": "k1", "status": "utkast"}] if name == "zeus_utskick_lage" else {"status": "vantar_granskning"}
                return types.SimpleNamespace(execute=lambda: Res(data))
        ops = worker.make_utskick_ops(DB(), "t1")
        lage = ops["utskick_lage"]({})
        self.assertEqual(lage["kampanjer"][0]["kampanj_id"], "k1")
        out = ops["utskick_forslag"]({"kampanj_id": "k1", "malgrupp": {"beskrivning": "x"}, "utkast": [{}, {}, {}]})
        self.assertTrue(out["success"])
        self.assertIn("granskning", out["message"])
        self.assertEqual([c[0] for c in calls], ["zeus_utskick_lage", "zeus_utskick_forslag"])
        self.assertEqual(calls[1][1]["p_task"], "t1")

    def test_a_refusal_is_an_answer(self):
        class DB(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("zeus_spärr: varje utkast måste innehålla {{avregistrera}}")
        out = worker.make_utskick_ops(DB(), "t1")["utskick_forslag"]({})
        self.assertFalse(out["success"])
        self.assertIn("avregistrera", out["message"])

    def test_the_agent_has_the_tools_and_routes_them(self):
        names = [t["name"] for t in agent.TOOLS]
        self.assertIn("utskick_lage", names)
        self.assertIn("utskick_forslag", names)
        src = Path(agent.__file__).read_text(encoding="utf-8")
        self.assertIn('name in ("idea_submit", "utskick_lage", "utskick_forslag")', src)

    def test_only_the_scheduled_outreach_task_gets_the_tools(self):
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn('if UTSKICK_MARKER in goal and task.get("schedule_id")', src)
        sql = (REPO / "supabase" / "migrations" / "077_utskick.sql").read_text(encoding="utf-8")
        self.assertIn("'[TEXTLÄGE] [UTSKICK] ", sql)

    def test_no_sending_tool_exists_yet(self):
        names = [t["name"] for t in agent.TOOLS]
        for n in names:
            self.assertNotRegex(n, r"skicka|send_mail|utskick_koa", n)


if __name__ == "__main__":
    unittest.main()
