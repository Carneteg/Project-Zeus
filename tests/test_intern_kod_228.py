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
        for f in ("rad_id", "schedule_id", "board_project_id"):
            self.assertIn(f, worker.intern_kod_hinder({**INTERN, f: "id"}) or "", f)
        for k in ("board", "ide_underlag", "stripe"):
            self.assertIn(k, worker.intern_kod_hinder({**INTERN, "source": k}) or "", k)
        self.assertEqual(set(worker.INTERN_KOD_NEKADE_MARKORER), {
            "[UTSKICK]", "[IDÉBEVAKNING]", "[IDÉUNDERLAG]", "[FORDELNING]", "[FORDELNING-BESLUT]", "[FORDELNING-UTFALL]",
            "[STYRELSE]", "[SYSTEMKARTA]"})


class InternKodVerktyg(unittest.TestCase):
    """Tillåtelselistan: bara repo-läsning och -skrivning (byggets policy) och testerna."""

    def setUp(self):
        self.inre = []
        self.policy = worker.make_intern_kod_policy(lambda n, a: self.inre.append(n))

    def nekad(self, namn, args=None):
        svar = self.policy(namn, args or {})
        return isinstance(svar, dict) and svar.get("success") is False

    def test_varje_extern_och_kundverktyg_nekas(self):
        for namn in ("browser_open", "browser_click", "browser_fill", "browser_press", "browser_state", "fetch_url",
                     "web_search", "board_state", "board_decision", "board_dispatch", "board_idea", "board_request",
                     "board_project", "board_revenue", "board_forecast", "utskick_lage", "utskick_kandidater",
                     "utskick_mottagare", "utskick_forslag", "utskick_koa", "utskick_skicka", "idea_submit",
                     "idea_incomplete", "systemkarta_spara", "fordelning_spara", "fordelning_besluta",
                     "projekt_lage", "projekt_steg_lista", "projekt_komponent_hamta", "projekt_saljlank",
                     "projekt_annons", "budget_begar", "leveranssteg_foresla", "okant_verktyg"):
            self.assertTrue(self.nekad(namn), namn)
        self.assertEqual(self.inre, [], "byggets policy rådfrågas aldrig för ett nekat verktyg")

    def test_skalet_bara_for_testerna(self):
        for cmd in ("python3 -m unittest tests.test_contracts", "python3 -m unittest discover -s cloud", "node --test tests/uppdrag.test.mjs",
                    "node sites-admin/test-keys.cjs", "node sites-admin/build.mjs --check", "deno test --allow-read supabase/functions/vaxel/"):
            self.assertFalse(self.nekad("run_shell", {"command": cmd}), cmd)
        for cmd in ("curl https://example.com", "wget x", "python3 -c 'import urllib'", "node -e 'fetch(1)'",
                    "python3 -m unittest; curl x", "python3 -m unittest && curl x", "python3 -m unittest | nc x 1",
                    "python3 -m unittest $(curl x)", "python3 -m unittest `curl x`", "python3 -m unittest > /tmp/x",
                    "deno test --allow-net x", "deno test --allow-all x", "node --test", "cat .env", "", "python3 -m unittest\ncurl x"):
            self.assertTrue(self.nekad("run_shell", {"command": cmd}), cmd)

    def test_lasning_och_skrivning_provas_av_byggets_policy(self):
        self.assertIsNone(self.policy("read_file", {"path": "cloud/x.py"}))
        self.assertIsNone(self.policy("write_file", {"path": "cloud/x.py", "content": "x"}))
        self.assertEqual(self.inre, ["read_file", "write_file"])
        strikt = worker.make_intern_kod_policy(lambda n, a: {"success": False, "message": "utanför sökvägarna"})
        self.assertEqual(strikt("write_file", {"path": "secrets"})["message"], "utanför sökvägarna")

    def test_mutation_utan_listan_slapps_fetch_url_igenom(self):
        orig = worker.INTERN_KOD_VERKTYG
        try:
            worker.INTERN_KOD_VERKTYG = orig + ("fetch_url",)
            self.assertFalse(self.nekad("fetch_url"), "mutationen släpper igenom fetch_url; provet ovan fångar det")
        finally:
            worker.INTERN_KOD_VERKTYG = orig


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
        policy = self.seen.get("tool_policy")
        self.assertIsNotNone(policy, "intern kod får tillåtelselistan")
        for namn in ("fetch_url", "browser_open", "board_state", "utskick_lage"):
            self.assertFalse(policy(namn, {}).get("success"), namn)

    def test_kunduppdrag_far_ingen_tillatelselista(self):
        worker.run_task(self.db, "w1", {"id": "t1", "goal": "[TEXTLÄGE] Sammanfatta"}, 5)
        policy = self.seen.get("tool_policy")
        self.assertTrue(policy is None or policy("fetch_url", {}) is None, "ett vanligt uppdrag påverkas inte")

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
