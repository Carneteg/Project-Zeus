"""Utredningen 2026-11-17: en PROJEKTANALYS prövas av databasgrinden zeus_projektanalys_ur_uppdrag (319), inte av
LLM-verifieraren. Workern läser grindens utfall (projektanalys_nekad / projektanalys_sparad) efter completed och
loggar den fasta orsaken, och felorsaken för verification_failed visar verifierarens skäl (feedback)."""
import contextlib
import io
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB = base.worker, base.agent, base.FakeDB

PROJEKT = "14ba21a7-1037-47fc-9eba-d9390f8303c8"
MAL = f"[TEXTLÄGE] [PROJEKTANALYS {PROJEKT}] omgång 3 mall 3 Zeus Project Baseline Report för \"Prov\"."
ORSAK = "zeus_spärr: adminsidan beläggs inte med ett citat ur någon av sina sökvägar"


def handelse(typ, data, tid="2026-11-17T03:00:00+00:00", task="t1"):
    return {"task_id": task, "event_type": typ, "data": data, "created_at": tid}


class Provning(unittest.TestCase):
    def kor(self, db, goal=MAL):
        loggat = []
        ut = io.StringIO()
        with mock.patch.object(worker, "log_db_event",
                               side_effect=lambda c, typ, data=None, **k: loggat.append((typ, data, k))), \
             contextlib.redirect_stdout(ut):
            res = worker.logga_baslinje_provning(db, "t1", "w1", goal)
        return res, loggat, ut.getvalue()

    def test_nekad_loggar_den_fasta_orsaken(self):
        db = FakeDB()
        db.rows["agent_events"] = [handelse("projektanalys_nekad", {"project_id": PROJEKT, "kod": "P0001",
                                                                    "orsak": ORSAK}),
                                   handelse("projektanalys_nekad", {"orsak": "annat uppdrag"}, task="t2")]
        res, loggat, ut = self.kor(db)
        self.assertEqual(res, {"utfall": "nekad", "kod": "P0001", "orsak": ORSAK})
        self.assertEqual(loggat, [("projektanalys_provning", res, {"task_id": "t1", "worker_id": "w1"})])
        self.assertIn("NEKADES AV DATABASEN", ut)
        self.assertIn(ORSAK, ut)

    def test_sparad_loggas_som_sparad(self):
        db = FakeDB()
        db.rows["agent_events"] = [handelse("projektanalys_sparad", {"analys_id": "a1", "version": 2, "citat": 30})]
        res, loggat, ut = self.kor(db)
        self.assertEqual(res, {"utfall": "sparad", "analys_id": "a1", "version": 2})
        self.assertEqual(loggat[0][0], "projektanalys_provning")
        self.assertIn("sparades", ut)

    def test_det_senaste_utfallet_galler(self):
        db = FakeDB()
        db.rows["agent_events"] = [handelse("projektanalys_sparad", {"analys_id": "a1", "version": 1},
                                            tid="2026-11-17T02:00:00+00:00"),
                                   handelse("projektanalys_nekad", {"kod": "P0001", "orsak": ORSAK},
                                            tid="2026-11-17T03:00:00+00:00")]
        self.assertEqual(self.kor(db)[0]["utfall"], "nekad")

    def test_inget_utfall_och_lasfel_paverkar_inget(self):
        res, loggat, _ = self.kor(FakeDB())
        self.assertEqual(res, {"utfall": "okand"})
        self.assertEqual(loggat[0][1], {"utfall": "okand"})
        db = FakeDB()
        with mock.patch.object(db, "table", side_effect=RuntimeError("nät")):
            res, loggat, ut = self.kor(db)
        self.assertEqual(res, {"utfall": "fel", "fel": "RuntimeError"})
        self.assertIn("RuntimeError", ut)

    def test_bara_baslinjer_lases(self):
        db = FakeDB()
        with mock.patch.object(db, "table") as table:
            res, loggat, _ = self.kor(db, "[TEXTLÄGE] RESEARCH x")
        self.assertIsNone(res)
        self.assertEqual(loggat, [])
        table.assert_not_called()


class RunTask(unittest.TestCase):
    def kor(self, outcome, goal=MAL, skrevs=None):
        ordning = []
        db = FakeDB()
        db.rows["agent_events"] = [handelse("projektanalys_nekad", {"kod": "P0001", "orsak": ORSAK})]

        def status(c, tid, f, owner=None):
            ordning.append(("status", dict(f)))
            return skrevs if f.get("status") in ("completed", "failed", "cancelled") else None
        with mock.patch.object(worker, "set_task_status", side_effect=status), \
             mock.patch.object(worker, "log_db_event",
                               side_effect=lambda c, typ, data=None, **k: ordning.append((typ, data))), \
             contextlib.redirect_stdout(io.StringIO()):
            worker.run_task(db, "w1", {"id": "t1", "goal": goal}, 5, runner=lambda *a, **k: dict(outcome))
        return ordning

    def test_completed_baslinje_laser_grinden_efter_statusen(self):
        ordning = self.kor({"status": "completed", "summary": "rapport", "task_state": {}})
        steg = [s for s, _ in ordning]
        klar = next(i for i, (s, f) in enumerate(ordning) if s == "status" and f.get("status") == "completed")
        prov = steg.index("projektanalys_provning")
        self.assertLess(klar, prov)
        self.assertEqual(ordning[prov][1]["orsak"], ORSAK)

    def test_misslyckad_baslinje_eller_annat_uppdrag_laser_inte(self):
        for goal, outcome in ((MAL, {"status": "verification_failed", "summary": "s", "feedback": "f",
                                     "task_state": {}}),
                              ("[TEXTLÄGE] RESEARCH x", {"status": "completed", "summary": "s", "task_state": {}})):
            with self.subTest(goal=goal[:25]):
                self.assertNotIn("projektanalys_provning", [s for s, _ in self.kor(outcome, goal)])


    def test_inaktuell_worker_gar_inte_vidare_nar_statusen_inte_skrevs(self):
        """#864 M2: set_task_status gav 0 rader (owner-fencing). Ingen provning loggas, inget task_finished."""
        for outcome in ({"status": "completed", "summary": "rapport", "task_state": {}},
                        {"status": "verification_failed", "summary": "s", "feedback": "f", "task_state": {}}):
            with self.subTest(status=outcome["status"]):
                ordning = self.kor(outcome, skrevs=False)
                steg = [s for s, _ in ordning]
                self.assertNotIn("projektanalys_provning", steg)
                self.assertNotIn("task_finished", steg)
                self.assertEqual(steg[-1], "task_status_not_written")
                self.assertEqual(ordning[-1][1]["orsak"], "owner_fencing")

    def test_skriven_status_gar_vidare_som_forut(self):
        steg = [s for s, _ in self.kor({"status": "completed", "summary": "rapport", "task_state": {}}, skrevs=True)]
        self.assertIn("projektanalys_provning", steg)
        self.assertIn("task_finished", steg)
        self.assertNotIn("task_status_not_written", steg)


class FelOrsak(unittest.TestCase):
    def test_verification_failed_visar_verifierarens_skal(self):
        text = worker.agent_fel_orsak({"status": "verification_failed", "summary": "AGENTENS EGEN TEXT",
                                       "feedback": "FAILED: citatet är 19 tecken " + "x" * 500})
        self.assertTrue(text.startswith("Agenten blev inte godkänd i verifieringen: FAILED: citatet är 19 tecken"))
        self.assertNotIn("AGENTENS EGEN TEXT", text)
        self.assertLessEqual(len(text), len("Agenten blev inte godkänd i verifieringen: ") + 240)

    def test_utan_feedback_visas_ingen_sammanfattning(self):
        for outcome in ({"status": "verification_failed", "summary": "AGENTENS EGEN TEXT"},
                        {"status": "verification_failed", "summary": "AGENTENS EGEN TEXT", "feedback": "  "}):
            with self.subTest(outcome=outcome):
                self.assertEqual(worker.agent_fel_orsak(outcome), "Agenten blev inte godkänd i verifieringen.")


if __name__ == "__main__":
    unittest.main()
