"""384: byggregel 7 i planverifieringen och omplanering av en order som stoppats av en styrregel om sina krav.

Del 1 (planeraren): en plan där ett klart-när-krav kräver förhandsvisning underkänns i kod med regel 7 som skäl,
inom de tre befintliga försöken och utan verifierarens modellanrop, och den rättade planen går igenom.
Del 2–3 (databasen) prövas i tests/db/styrstopp_384.sql; här prövas att filen gör det den säger och inget mer.
"""
import json
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_vaxel_klient as vk  # laddar workern med stubbar och har planerarens testrigg

import planregler

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/384_styrstopp_omplanering.sql").read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback/384_styrstopp_omplanering.sql").read_text(encoding="utf-8")


def plan(*krav):
    return "```json\n" + json.dumps({"motivering": "Prov.", "delar": [
        {"nr": 1, "gap_steg": 1, "titel": "Visa extremer", "mal": "Visa dagens lägsta och högsta timpris.",
         "klart_nar": list(krav), "sokvagar": ["elpris.js"], "uppskattad_sek": 5, "klass": "koda-liten"}]},
        ensure_ascii=False) + "\n```"


ELPRIS = "npm test går igenom i CI och förhandsvisningen visar rutan överst"


class Regel7(unittest.TestCase):
    def test_elpriskollens_krav_underkanns_med_regel_7(self):
        text = planregler.granska_plan(plan("elpris.js exporterar extremer(timmar)", ELPRIS))
        self.assertIsNotNone(text)
        self.assertTrue(text.startswith("FAILED: Byggregel 7"))
        self.assertIn(ELPRIS, text)

    def test_varianter_kanns_igen(self):
        for krav in ("Vercel Preview är grön", "preview-deployen visar sidan", "Sidan publiceras på Vercel",
                     "Förhandsgranskningen visar rutan"):
            with self.subTest(krav=krav):
                self.assertTrue(planregler.regel7_traff(krav))

    def test_rattad_plan_och_annat_gar_igenom(self):
        self.assertIsNone(planregler.granska_plan(plan("elpris.js exporterar extremer(timmar)", "npm test går igenom i CI")))
        self.assertIsNone(planregler.granska_plan("Ingen plan alls"))  # formatet prövas av databasen
        self.assertIsNone(planregler.granska_plan("```json\n{trasig\n```"))
        # Ordet förekommer i målet men inte i ett krav: regel 7 gäller kraven.
        self.assertIsNone(planregler.granska_plan(plan("npm test går igenom").replace(
            "Visa dagens", "Utan förhandsvisning: visa dagens")))

    def test_samma_ord_som_databasen(self):
        m = re.search(r"p ~\* '\((.*?)\)'", SQL)
        self.assertIsNotNone(m)
        self.assertEqual(m.group(1).split("|"), ["förhandsvis", "förhandsgransk", r"\mpreview", r"\mvercel\M"])
        self.assertEqual(planregler.REGEL7.pattern,
                         r"(förhandsvis|förhandsgransk|\bpreview|\bvercel\b)")


class Planeraren(unittest.TestCase):
    # Planerarens testrigg från test_vaxel_klient, utan att ärva och köra om dess prov.
    setUp, tearDown = vk.AgentLoop.setUp, vk.AgentLoop.tearDown
    _finish, _run_planner, _VERIFIED = vk.AgentLoop._finish, vk.AgentLoop._run_planner, vk.AgentLoop._VERIFIED

    def test_regel7_underkanns_utan_verifierare_och_rattad_plan_gar_igenom(self):
        dalig, bra = plan(ELPRIS), plan("npm test går igenom i CI")
        # Ingen verifierarmodell anropas för det första svaret: tre anrop i stället för fyra.
        self.replies[:] = [self._finish(dalig), self._finish(bra), self._VERIFIED]
        task, events = self._run_planner("BYGGPLAN")
        self.assertEqual((task["status"], task["result"]), ("completed", bra))
        self.assertEqual(len(self.sent), 3)
        andra = json.dumps(self.sent[1]["request"]["messages"], ensure_ascii=False)
        self.assertIn("Byggregel 7", andra)
        fel = [p for k, p in events if k == "agent_verification_failed"]
        self.assertEqual(len(fel), 1)
        self.assertEqual(fel[0]["attempt"], 1)
        self.assertTrue(fel[0]["feedback"].startswith("FAILED: Byggregel 7"))
        self.assertIn(("agent_completed", {"summary": bra, "verification_attempt": 2}), events)

    def test_regel7_raknas_mot_de_tre_forsoken(self):
        self.replies[:] = [self._finish(plan(ELPRIS)) for _ in range(3)]
        task, events = self._run_planner("OMPLANERA")
        self.assertEqual(task["status"], "failed")
        self.assertTrue(task["error"].startswith("[planverifiering_uttomd] "))
        self.assertEqual(len(self.sent), 3)
        uttomd = [p for k, p in events if k == "agent_verification_exhausted"]
        self.assertEqual(len(uttomd), 1)
        self.assertEqual(uttomd[0]["attempts"], 3)
        self.assertTrue(uttomd[0]["feedback"].startswith("FAILED: Byggregel 7"))

    def test_andra_uppdrag_far_ingen_regelkontroll(self):
        self.replies[:] = [self._finish(plan(ELPRIS)), self._VERIFIED]
        c = vk.worker.VaxelClient("https://x.supabase.co", "k", "zeus", vk.TASK, "skriva", "zeus-cloud", 1000)
        out = vk.agent.run_agent("[TEXTLÄGE] svara", model_client=c, model="claude-haiku-5-5", max_verify_attempts=1)
        self.assertEqual(out["status"], "completed", out)


class Migration384(unittest.TestCase):
    def test_kalla_och_installation_kontrolleras(self):
        self.assertIn("to_regprocedure('public.zeus_byggorder_folj_uppdrag()')) is distinct from "
                      "'99f6f29e9c4fd001f84ae6b1e333c403'", SQL)
        self.assertIn("redan installerad", SQL)

    def test_ingen_ny_rattighet_eller_destruktiv_sql(self):
        low = SQL.lower()
        self.assertNotRegex(low, r"\bgrant\s")
        for ord_ in ("drop ", "delete ", "truncate", "alter table"):
            self.assertNotIn(ord_, low)
        self.assertNotIn("zeus_agarbeslut", low)  # ingen ägarfråga

    def test_svepet_ror_bara_stopp_efter_installationen(self):
        self.assertIn("migration_384_installerad", SQL)
        self.assertIn("coalesce(t.completed_at, t.created_at) >= v_fran", SQL)
        self.assertIn("'29 * * * *'", SQL)

    def test_aterstallningen_tar_bort_allt_384_skapar(self):
        for namn in ("zeus_byggorder_styrstopp_384", "zeus_styrstopp_svep_384()", "zeus_styrstopp_hantera_384(uuid)",
                     "zeus_regel7_ratta_384(text[])", "zeus_regel7_traff_384(text)", "zeus_selftest_styrstopp_384()",
                     "zeus-styrstopp-svep"):
            self.assertIn(namn, ROLLBACK)


if __name__ == "__main__":
    unittest.main()
