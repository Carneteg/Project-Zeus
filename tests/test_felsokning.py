"""Systematisk felsökning (Tobias 2026-10-18): en rättning i byggvägen får
felsökningens ordning efter målet. Andra uppdrag får den inte, och skillen
finns i repot."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker = base.worker
REPO = Path(__file__).resolve().parents[1]


class Felsokning(unittest.TestCase):
    def test_a_build_rework_task_gets_the_order(self):
        block = worker.felsokning_block({"ratt_av": "9f0c0000-0000-4000-8000-000000000001"}, object())
        self.assertEqual(block, worker.FELSOKNING_BLOCK)
        for steg in ("Reproducera", "Isolera", "minsta ändring", "samma test igen", "hela testsviten"):
            self.assertIn(steg, block)
        self.assertIn("hoppas aldrig över", block)

    def test_other_tasks_do_not(self):
        self.assertEqual(worker.felsokning_block({"ratt_av": None}, object()), "")
        self.assertEqual(worker.felsokning_block({"ratt_av": "x"}, None), "")
        self.assertEqual(worker.felsokning_block({}, object()), "")

    def test_the_block_is_appended_after_the_goal_in_run_task(self):
        src = (REPO / "worker_v1_2.py").read_text(encoding="utf-8")
        i = src.index("run_goal = goal + (underlag_block(underlag)")
        self.assertLess(i, src.index("run_goal += felsokning_block(task, lev)", i))
        # Stegkontrollens nyckel (agent_in) ändras inte av blocket.
        self.assertIn('agent_in = {"goal": goal, "ratt_av"', src)

    def test_the_skill_exists_with_the_order_and_the_never_list(self):
        skill = (REPO / ".claude/skills/felsokning/SKILL.md").read_text(encoding="utf-8")
        self.assertTrue(skill.startswith("---\nname: felsokning\n"))
        for ord_ in ("Reproducera", "Isolera", "Minsta rättning", "Samma kontroll grön", "Hela kedjan grön", "## Aldrig"):
            self.assertIn(ord_, skill)


if __name__ == "__main__":
    unittest.main()
