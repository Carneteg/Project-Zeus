"""B1 (migration 059, Tobias 2026-10-13): Zeus may propose and research
ideas but never starts a project itself. The board dispatches research and
valuation only, for an active project or an idea."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker

worker, FakeDB = base.worker, base.FakeDB


class NoSelfStart(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["board_projects"] = [
            {"id": "p1", "name": "Elprisjämförelse", "status": "aktiv"},
            {"id": "p2", "name": "Avslutat", "status": "dödad"},
        ]
        self.db.rows["board_ideas"] = [{"id": "i1", "name": "Mallpaket för föreningar"}]
        self.ops = worker.make_board_ops(self.db, "worker-1", "task-1")

    def test_the_board_cannot_start_a_project(self):
        self.assertFalse(worker.ALLOW_BOARD_PROJECT_CREATE)
        out = self.ops["board_project"]({"name": "Nytt", "goal_metric": "m",
                                         "goal_deadline": "2027-01-01", "stop_criteria": "s"})
        self.assertFalse(out["success"])
        self.assertIn("B1", out["message"])
        self.assertEqual(len(self.db.rows["board_projects"]), 2)

    def test_only_research_and_valuation_are_dispatched(self):
        for goal_type in ("utkast", "test", "bygge", "skicka mejl"):
            out = self.ops["board_dispatch"]({"project_id": "p1", "goal_type": goal_type,
                                              "instruction": "Gör något konkret med projektet nu"})
            self.assertFalse(out["success"], goal_type)
            self.assertIn("B1", out["message"])
        self.assertNotIn("agent_tasks", self.db.rows)

    def test_research_on_an_active_project_and_on_an_idea(self):
        ok = self.ops["board_dispatch"]({"project_id": "p1", "goal_type": "värdering",
                                         "instruction": "Bedöm vilka elbolag som har affiliate"})
        self.assertTrue(ok["success"], ok)
        ok = self.ops["board_dispatch"]({"idea_id": "i1", "goal_type": "research",
                                         "instruction": "Undersök vad föreningar betalar för mallar"})
        self.assertTrue(ok["success"], ok)
        project_task, idea_task = self.db.rows["agent_tasks"]
        self.assertTrue(project_task["goal"].startswith("[TEXTLÄGE] VÄRDERING för projektet"))
        self.assertEqual(project_task["board_project_id"], "p1")
        self.assertTrue(idea_task["goal"].startswith('[TEXTLÄGE] RESEARCH för idén "Mallpaket'))
        self.assertNotIn("board_project_id", idea_task)

    def test_no_dispatch_to_a_closed_project_or_without_a_target(self):
        for args in ({"project_id": "p2"}, {}, {"project_id": "p1", "idea_id": "i1"}, {"idea_id": "okänd"}):
            out = self.ops["board_dispatch"]({**args, "goal_type": "research",
                                              "instruction": "Undersök marknaden ordentligt nu"})
            self.assertFalse(out["success"], args)

    def test_the_gate_is_in_the_database(self):
        sql = (Path(__file__).resolve().parents[1] / "supabase" / "migrations"
               / "059_ingen_sjalvstart.sql").read_text(encoding="utf-8")
        self.assertIn("create trigger zeus_projekt_start_guard before insert or update on board_projects", sql)
        self.assertIn("create trigger zeus_uppdrag_styrelse_guard before insert on agent_tasks", sql)
        self.assertIn("^\\[TEXTLÄGE\\] (RESEARCH|VÄRDERING) ", sql)
        self.assertNotIn("delete from", sql.lower())


if __name__ == "__main__":
    unittest.main()
