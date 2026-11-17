"""327 i workern: ett planeringsuppdrag utan bunden läsare (Zeus egen cell, Carneteg, läsfel) annonserar inte repo_lista
och repo_las, som bara kan nekas, och loggar repo_lasning_ej_bunden med orsaken. Med en läsare, och i andra uppdrag,
är allt som förut."""
import contextlib
import io
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_repo_lasning_250 as t250  # stubbar skrivbordsmodulerna och laddar workern

from cloud import repo_las

worker, agent, DB, GOAL = t250.worker, t250.agent, t250.DB, t250.GOAL
ALLA = {t["name"] for t in agent.TOOLS}


class Repoverktygen(unittest.TestCase):
    def setUp(self):
        self.loggat = []
        self.saved = agent.run_agent, worker.sync_reports, worker.log_db_event, repo_las.oppna
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: self.loggat.append((a, k))

    def tearDown(self):
        agent.run_agent, worker.sync_reports, worker.log_db_event, repo_las.oppna = self.saved

    def kor(self, db, goal=GOAL):
        seen = {}

        def run_agent(g, **kw):
            seen.update(kw)
            return {"status": "completed", "summary": "Planen."}
        db.rows["agent_tasks"] = [{"id": "k1", "goal": goal, "status": "claimed", "claimed_by": "w1"}]
        agent.run_agent = run_agent
        with contextlib.redirect_stdout(io.StringIO()):
            worker.run_task(db, "w1", {"id": "k1", "goal": goal}, 5)
        return seen

    def ej_bunden(self):
        return [a[2] for a, k in self.loggat if a[1] == "repo_lasning_ej_bunden"]

    def assertDolda(self, seen):
        tillatna = set(seen.get("allowed_tool_names") or ())
        self.assertEqual(tillatna, ALLA - {"repo_lista", "repo_las"})
        self.assertIn("finish_task", tillatna)

    def test_utan_kallrepo_doljs_verktygen_och_orsaken_loggas(self):
        repo_las.oppna = lambda *a: self.fail("ett repo lästes fast projektet inte har något")
        seen = self.kor(DB(repo=None))
        self.assertDolda(seen)
        self.assertIsNone(seen.get("board_ops"))
        self.assertEqual(self.ej_bunden(), [{"orsak": "inget_kallrepo", "dolda": ["repo_lista", "repo_las"]}])

    def test_ett_lasfel_doljer_verktygen_med_felklassen(self):
        def fel(*a):
            raise repo_las.RepoLasFel("ingen_nyckel", "appens nyckel finns inte")
        repo_las.oppna = fel
        seen = self.kor(DB())
        self.assertDolda(seen)
        self.assertEqual([e["orsak"] for e in self.ej_bunden()], ["lasfel:ingen_nyckel"])

    def test_utan_migration_250_doljs_verktygen(self):
        repo_las.oppna = lambda *a: t250.FakeLasare()
        seen = self.kor(DB(saknas="zeus_repo_for_uppdrag"))
        self.assertDolda(seen)
        self.assertEqual([e["orsak"] for e in self.ej_bunden()], ["repo_for_uppdrag_saknas"])

    def test_med_bunden_lasare_ar_allt_som_forut(self):
        repo_las.oppna = lambda *a: t250.FakeLasare()
        seen = self.kor(DB())
        self.assertIsNone(seen.get("allowed_tool_names"))
        self.assertEqual(set(seen["board_ops"]), {"repo_lista", "repo_las"})
        self.assertEqual(self.ej_bunden(), [])

    def test_andra_uppdrag_rors_inte(self):
        repo_las.oppna = lambda *a: self.fail("ett vanligt uppdrag läste ett repo")
        seen = self.kor(DB(repo=None), goal="[TEXTLÄGE] Skriv en sammanfattning.")
        self.assertIsNone(seen.get("allowed_tool_names"))
        self.assertEqual(self.ej_bunden(), [])

    def test_modellen_ser_inte_de_dolda_verktygen(self):
        """Begränsningen gäller både verktygslistan till modellen och utförandet (desktop_agent, allowed_tool_names)."""
        tillatna = tuple(n for n in ALLA if n not in worker.REPOVERKTYG)
        sparat = agent.RUN_CONFIG.get("allowed_tool_names")
        try:
            agent.RUN_CONFIG["allowed_tool_names"] = frozenset(tillatna)
            namn = {t["name"] for t in agent._anthropic_tools()}
        finally:
            agent.RUN_CONFIG["allowed_tool_names"] = sparat
        self.assertNotIn("repo_lista", namn)
        self.assertNotIn("repo_las", namn)
        self.assertIn("finish_task", namn)
        self.assertEqual(worker.REPOVERKTYG, ("repo_lista", "repo_las"))


class Migrationen(unittest.TestCase):
    def test_handelsen_och_orsakerna_i_327(self):
        sql = (Path(__file__).resolve().parents[1] / "supabase/migrations/327_byggplan_repovillkor.sql").read_text(encoding="utf-8")
        self.assertIn("'byggplan_utan_repo'", sql)
        for orsak in ("zeus_egen_cell", "repo_saknas", "repo_ej_klart", "organisation_utesluten", "repo_ogiltigt"):
            self.assertIn("'%s'" % orsak, sql)


if __name__ == "__main__":
    unittest.main()
