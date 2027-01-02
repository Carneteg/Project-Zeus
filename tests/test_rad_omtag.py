import unittest
from tests import test_ideer as fixture


class BoardResume(unittest.TestCase):
    def setUp(self):
        old = fixture.TheBoard()
        old.setUp()
        self.addCleanup(old.tearDown)
        self.db = old.db
        self.root = old.root
        self.db.rows["zeus_ideer"] = [dict(id="i1", status="analys", workspace_id="w")]
        self.db.rows["zeus_rad"][0].update(workspace_id="w", created_at="1")
        for t in self.db.rows["agent_tasks"]:
            t.update(workspace_id="w")
        self.task = dict(self.db.rows["agent_tasks"][2], felklass="max_tokens")

    def resume(self):
        return fixture.worker.prepare_rad_task(self.db, self.task, self.root)[0]

    def test_retains_prior_work(self):
        goal = self.resume()
        self.assertIn("köpare finns", goal)
        self.assertIn("pröva priset", goal)
        self.assertEqual(len(self.db.rows["agent_tasks"]), 3)

    def test_previous_round_does_not_block_current_undecided_round(self):
        self.db.rows["zeus_rad"].append(dict(id="r0", ide_id="i1", created_at="0"))
        self.db.rows["zeus_ide_bedomningar"] = [dict(ide_id="i1", rad_id="r0", utlatande_kod="ÄNDRA")]
        self.assertIn("köpare finns", self.resume())
        self.db.rows["zeus_ide_bedomningar"].append(dict(ide_id="i1", rad_id="r1"))
        with self.assertRaises(ValueError):
            self.resume()

    def test_decided(self):
        self.db.rows["zeus_ide_bedomningar"] = [dict(ide_id="i1", rad_id="r1")]
        with self.assertRaises(ValueError):
            self.resume()

    def test_replaced(self):
        self.db.rows["zeus_rad"].append(dict(id="r2", ide_id="i1", created_at="2"))
        with self.assertRaises(ValueError):
            self.resume()

    def test_incomplete(self):
        for field, value in [("workspace_id", "other"), ("status", "failed"), ("result", " ")]:
            row = self.db.rows["agent_tasks"][1]
            old = row[field]
            row[field] = value
            with self.assertRaises(ValueError):
                self.resume()
            row[field] = old

    def test_decision_is_checked_even_after_the_error_class_changes(self):
        self.db.rows["zeus_ide_bedomningar"] = [dict(ide_id="i1", rad_id="r1")]
        self.db.rows["agent_events"] = [dict(task_id="b1", event_type="felko_kor_igen")]
        for reason in ("ovrigt", "verifiering", None):
            with self.subTest(reason=reason), self.assertRaises(ValueError):
                self.task["felklass"] = reason
                self.resume()

    def test_other_tasks_retry_does_not_change_fresh_board(self):
        self.task["felklass"] = None
        self.db.rows["agent_events"] = [dict(task_id="other", event_type="felko_kor_igen")]
        self.db.rows["agent_tasks"][1]["status"] = "failed"
        self.assertIn("DOMARENS", self.resume())
