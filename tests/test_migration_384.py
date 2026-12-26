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
import test_repo_lasning_250 as rl  # run_task för planeringsuppdrag, med repoläsningen stubbad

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
        for krav in ("Vercel Preview är grön", "preview-deployen visar sidan", "Förhandsgranskningen visar rutan",
                     ELPRIS, "Rutan syns i förhandsvisningen."):
            with self.subTest(krav=krav):
                self.assertTrue(planregler.regel7_traff(krav))

    def test_filnamn_och_paket_ar_inga_krav_pa_forhandsvisning(self):
        # Granskningen (fynd 4): ordet vercel ensamt tog bort giltiga krav om filer och paket.
        for krav in ("vercel.json har rätt rubriker", "@vercel/analytics är installerad och anropas en gång",
                     "src/preview.js exporterar visa()", "PreviewCard.tsx renderar rutan", "@vercel/preview finns inte",
                     "Sidan publiceras på Vercel", "npm test går igenom i CI"):
            with self.subTest(krav=krav):
                self.assertFalse(planregler.regel7_traff(krav))
        self.assertIsNone(planregler.granska_plan(plan("vercel.json har rätt rubriker", "npm test går igenom i CI")))

    def test_rattad_plan_och_annat_gar_igenom(self):
        self.assertIsNone(planregler.granska_plan(plan("elpris.js exporterar extremer(timmar)", "npm test går igenom i CI")))
        self.assertIsNone(planregler.granska_plan("Ingen plan alls"))  # formatet prövas av databasen
        self.assertIsNone(planregler.granska_plan("```json\n{trasig\n```"))
        # Ordet förekommer i målet men inte i ett krav: regel 7 gäller kraven.
        self.assertIsNone(planregler.granska_plan(plan("npm test går igenom").replace(
            "Visa dagens", "Utan förhandsvisning: visa dagens")))

    def test_samma_monster_som_databasen(self):
        m = re.search(r"p ~\* '(.*?)', false", SQL)
        self.assertIsNotNone(m)
        self.assertEqual(m.group(1), planregler.REGEL7.pattern)
        self.assertNotIn("vercel", planregler.REGEL7.pattern.lower())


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


class Workern(unittest.TestCase):
    """Granskningen (fynd 6): villkoret i run_task. Bara planerings- och omplaneringsuppdrag får regelkontrollen."""
    setUp, tearDown, kor = rl.Planeringen.setUp, rl.Planeringen.tearDown, rl.Planeringen.kor

    def _kw(self, goal):
        seen = {}
        rl.repo_las.oppna = lambda *a: rl.FakeLasare()

        def run_agent(_goal, **kw):
            seen.update(kw)
            return {"status": "completed", "summary": "```json\n{}\n```"}
        self.kor(rl.DB(), run_agent, goal)
        return seen

    def test_planering_och_omplanering_far_regelkontrollen(self):
        for goal in (rl.GOAL, rl.OMPLAN):
            with self.subTest(goal=goal[:30]):
                self.assertIs(self._kw(goal).get("plan_regelkontroll"), planregler.granska_plan)
                self.assertIs(self._kw(goal).get("plan_ur_svar"),
                              planregler.hel_plan if "[BYGGPLAN " in goal else None)

    def test_andra_uppdrag_far_ingen_regelkontroll(self):
        for goal in ("[TEXTLÄGE] RESEARCH x", "[TEXTLÄGE] Skriv en text om [BYGGPLAN x]"):
            with self.subTest(goal=goal):
                self.assertNotIn("plan_regelkontroll", self._kw(goal))
                self.assertNotIn("plan_ur_svar", self._kw(goal))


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

    def test_svepet_och_triggern_ror_bara_det_som_skapats_efter_installationen(self):
        # Granskningen (fynd 2): Elpriskollens uppdrag 5a3a44cf och order d4e291e7 rörs inte, inte heller efter Kör igen.
        self.assertIn("migration_384_installerad", SQL)
        self.assertIn("clock_timestamp());", SQL)
        self.assertIn("or t.created_at < zeus_styrstopp_fran_384() then", SQL)
        self.assertIn("if o.id is null or o.created_at < zeus_styrstopp_fran_384() then", SQL)
        self.assertIn("and t.created_at >= v_fran and o.created_at >= v_fran", SQL)
        self.assertIn("'29 * * * *'", SQL)

    def test_omplanering_kraver_regel_7_och_saker_rattning(self):
        # Granskningen (fynd 1 och 3).
        self.assertIn("v_regel7 := v_skal ~* 'regel\\s*7\\M';", SQL)
        self.assertIn("when not v_regel7 then 'stoppet gäller inte regel 7'", SQL)
        self.assertIn("when v_nya is null then 'rättningen är osäker'", SQL)

    def test_svepet_har_felskydd_per_rad_runt_arendet(self):
        # Granskningen (fynd 5).
        svep = SQL[SQL.index("create function public.zeus_styrstopp_svep_384()"):SQL.index("-- Markören bär")]
        self.assertIn("'del', 'svep_arende'", svep)
        self.assertEqual(svep.count("exception when others then"), 4)

    def test_aterstallningen_tar_bort_allt_384_skapar(self):
        for namn in ("zeus_byggorder_styrstopp_384", "zeus_styrstopp_svep_384()", "zeus_styrstopp_hantera_384(uuid)",
                     "zeus_regel7_ratta_384(text[])", "zeus_regel7_traff_384(text)", "zeus_selftest_styrstopp_384()",
                     "zeus_regel7_ratta_krav_384(text)", "zeus_regel7_led_384(text)", "zeus_styrstopp_fran_384()",
                     "zeus-styrstopp-svep"):
            self.assertIn(namn, ROLLBACK)


if __name__ == "__main__":
    unittest.main()
