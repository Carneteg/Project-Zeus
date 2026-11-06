"""228 (granskningen av #546): ett uppdrag som databasen har märkt som Zeus egen kod (agent_tasks.datakategori =
intern_kod) körs aldrig av arbetaren. Zeus egen cell byggs av zeus-sjalvbygge.yml. Arbetaren nekar uppdraget innan
något modellanrop, oavsett mål, verktyg eller källa, och växeln tar bara emot DeepSeek och MiMo från zeus-cloud."""
import re
import unittest
from pathlib import Path

from test_board_os import FakeDB, agent, worker

ROOT = Path(__file__).resolve().parents[1]


class InternKodIArbetaren(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["agent_tasks"] = [{"id": "t1", "status": "claimed", "claimed_by": "w1"}]
        self._run, self._sync, self._log = (agent.run_agent, worker.sync_reports, worker.log_db_event)
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None
        self.seen = None

        def run_agent(goal, **kw):
            self.seen = kw
            return {"status": "completed", "summary": "klart"}
        agent.run_agent = run_agent

    def tearDown(self):
        agent.run_agent, worker.sync_reports, worker.log_db_event = (self._run, self._sync, self._log)

    def test_intern_kod_kors_aldrig(self):
        for task in ({"goal": "[TEXTLÄGE] Bygg om sorteringen i cloud/x.py"},
                     {"goal": "[BYGGORDER x] Del 1", "projekt_id": "cell", "projekt_typ": "bygg", "source": "projekt"},
                     {"goal": "[UTSKICK] dagens utskick", "schedule_id": "s1"},
                     {"goal": "Läs https://example.com", "bygg_godkannande_id": "g"}):
            with self.subTest(task["goal"]):
                self.db.rows["agent_tasks"] = [{"id": "t1", "status": "claimed", "claimed_by": "w1"}]
                self.seen = None
                worker.run_task(self.db, "w1", {"id": "t1", "datakategori": "intern_kod", **task}, 5)
                rad = self.db.rows["agent_tasks"][0]
                self.assertEqual(rad["status"], "failed")
                self.assertIn("zeus-sjalvbygge.yml", rad["error"])
                self.assertIsNone(self.seen, "inget modellanrop, inga verktyg")

    def test_kunduppdrag_kors_som_forut(self):
        worker.run_task(self.db, "w1", {"id": "t1", "goal": "[TEXTLÄGE] Sammanfatta", "datakategori": "kund"}, 5)
        self.assertIsNotNone(self.seen)
        self.assertEqual(self.db.rows["agent_tasks"][0]["status"], "completed")

    def test_mutation_utan_nekandet_kor_arbetaren_intern_kod(self):
        # Riktig mutation: arbetaren laddas om med nekandet borttaget; då når intern kod modellen, så provet ovan fångar
        # en borttagning.
        import types
        src = (ROOT / "worker_v1_2.py").read_text(encoding="utf-8")
        rad = 'if task.get("datakategori") == "intern_kod":'
        self.assertEqual(src.count(rad), 1)
        muterad = types.ModuleType("w_muterad")
        muterad.__file__ = str(ROOT / "worker_v1_2.py")
        exec(compile(src.replace(rad, "if False:"), str(ROOT / "worker_v1_2.py"), "exec"), muterad.__dict__)
        muterad.sync_reports = lambda *a, **k: None
        muterad.log_db_event = lambda *a, **k: None
        muterad.agent = agent
        muterad.run_task(self.db, "w1", {"id": "t1", "goal": "[TEXTLÄGE] x", "datakategori": "intern_kod"}, 5)
        self.assertIsNotNone(self.seen, "utan nekandet körs intern kod i arbetaren")

    def test_nekandet_kommer_fore_verktyg_och_modell(self):
        src = (ROOT / "worker_v1_2.py").read_text(encoding="utf-8")
        run = src[src.index("def run_task("):]
        self.assertLess(run.index('if task.get("datakategori") == "intern_kod":'), run.index("prepare_rad_task("))
        self.assertLess(run.index('if task.get("datakategori") == "intern_kod":'), run.index("make_vaxel_client("))
        self.assertNotIn("make_intern_kod_policy", src, "ingen tillåtelselista: intern kod körs inte alls")


class VaxelnUtanKunddatasparr(unittest.TestCase):
    """241 (Tobias 2026-11-06): växeln har ingen kunddataspärr och ingen lista över tillåtna anropare för DeepSeek och
    MiMo; arbetaren kör ändå aldrig intern kod (proven ovan)."""

    def test_ingen_anropslista(self):
        src = (ROOT / "supabase" / "functions" / "vaxel" / "contract.ts").read_text(encoding="utf-8")
        self.assertNotIn("export const KUNDDATA_TILLATNA_ANROPARE", src)
        self.assertNotIn("export const KUNDDATASPARR", src)


if __name__ == "__main__":
    unittest.main()
