"""228 (Tobias 2026-11-05: DeepSeek och MiMo får aldrig kunddata): ett uppdrag som databasen har märkt som Zeus egen
kod (agent_tasks.datakategori = intern_kod) får aldrig verktyg som läser kunddata. Arbetaren nekar det utan
modellanrop och erbjuder inga kundverktyg."""
import unittest

from test_board_os import FakeDB, agent, worker

INTERN = {"id": "t1", "goal": "[TEXTLÄGE] Bygg om sorteringen i cloud/x.py", "datakategori": "intern_kod"}


class InternKodHinder(unittest.TestCase):
    def test_kunduppdrag_provas_inte_har(self):
        self.assertIsNone(worker.intern_kod_hinder({"goal": "[UTSKICK] dagens utskick", "schedule_id": "s"}))
        self.assertIsNone(worker.intern_kod_hinder({"goal": "x", "datakategori": "kund"}))

    def test_rent_intern_kod_uppdrag_godtas(self):
        self.assertIsNone(worker.intern_kod_hinder(INTERN))

    def test_varje_kundmarkor_falt_och_kalla_nekas(self):
        for m in worker.INTERN_KOD_NEKADE_MARKORER:
            self.assertIn(m, worker.intern_kod_hinder({**INTERN, "goal": m + " x"}) or "", m)
        for f in ("rad_id", "schedule_id", "projekt_id", "board_project_id"):
            self.assertIn(f, worker.intern_kod_hinder({**INTERN, f: "id"}) or "", f)
        for k in ("board", "ide_underlag", "stripe"):
            self.assertIn(k, worker.intern_kod_hinder({**INTERN, "source": k}) or "", k)
        self.assertEqual(set(worker.INTERN_KOD_NEKADE_MARKORER), {
            "[UTSKICK]", "[IDÉBEVAKNING]", "[IDÉUNDERLAG]", "[FORDELNING]", "[FORDELNING-BESLUT]", "[FORDELNING-UTFALL]",
            "[STYRELSE]", "[SYSTEMKARTA]"})


class InternKodKorning(unittest.TestCase):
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

    def test_utskick_som_intern_kod_kors_aldrig(self):
        worker.run_task(self.db, "w1", {**INTERN, "goal": "[UTSKICK] dagens utskick", "schedule_id": "s1"}, 5)
        rad = self.db.rows["agent_tasks"][0]
        self.assertEqual(rad["status"], "failed")
        self.assertIn("kunddata", rad["error"])
        self.assertIsNone(self.seen, "inget modellanrop")

    def test_intern_kod_far_inga_kundverktyg(self):
        worker.run_task(self.db, "w1", dict(INTERN), 5)
        self.assertIsNotNone(self.seen)
        self.assertIsNone(self.seen.get("board_ops"), "intern kod får inga kundverktyg")

    def test_mutation_utan_hindret_nar_utskicket_modellen(self):
        orig = worker.intern_kod_hinder
        worker.intern_kod_hinder = lambda task: None
        try:
            worker.run_task(self.db, "w1", {**INTERN, "goal": "[UTSKICK] dagens utskick"}, 5)
        finally:
            worker.intern_kod_hinder = orig
        self.assertIsNotNone(self.seen, "utan hindret når uppdraget modellen; provet ovan fångar det")


if __name__ == "__main__":
    unittest.main()
