"""Utredningen 2026-11-17: en PROJEKTANALYS prövas av databasgrinden zeus_projektanalys_ur_uppdrag (319), inte av
LLM-verifieraren. Workern läser grindens utfall (projektanalys_nekad / projektanalys_sparad) efter completed och
loggar den fasta orsaken, och felorsaken för verification_failed är en fast text (L-städningen 2026-11-17, PA L3):
verifierarens skäl står bara i agent_events. Orsaken skrivs aldrig till stdout (PA L4), och baslinjemålet kräver
gemena hexsiffror som databasen (PA L2)."""
import contextlib
import re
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
        self.assertIn("NEKADES AV DATABASEN (319), felkod P0001.", ut)
        self.assertNotIn(ORSAK, ut)
        self.assertNotIn("adminsidan", ut)

    def test_orsaken_och_konstig_kod_skrivs_aldrig_till_stdout(self):
        # PA L4: en sökväg i orsaken, eller en kod som inte är en SQLSTATE, når inte Actions-loggen.
        sokvag = "zeus_spärr: src/hemlig/kund_ab/nycklar.py citeras inte"
        for kod, vantat in (("P0001", "felkod P0001."), (None, "felkod okänd."),
                            ("src/hemlig/x.py", "felkod okänd."), ("p0001\n" + sokvag, "felkod okänd.")):
            with self.subTest(kod=kod):
                db = FakeDB()
                db.rows["agent_events"] = [handelse("projektanalys_nekad", {"kod": kod, "orsak": sokvag})]
                res, loggat, ut = self.kor(db)
                self.assertEqual(res["orsak"], sokvag)  # orsaken finns kvar i agent_events
                self.assertIn(vantat, ut)
                self.assertNotIn("hemlig", ut)
                self.assertNotIn("nycklar", ut)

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
    def test_verification_failed_ger_en_fast_orsak_utan_citat(self):
        # PA L3: verifierarens text kan citera ägarens repo; error får bara en fast text.
        text = worker.agent_fel_orsak({"status": "verification_failed", "summary": "AGENTENS EGEN TEXT",
                                       "feedback": "FAILED: citatet 'src/hemlig/nyckel.py' är 19 tecken " + "x" * 500})
        self.assertEqual(text, "Agenten blev inte godkänd i verifieringen. Verifierarens skäl står i uppdragets agent_events.")
        self.assertNotIn("AGENTENS EGEN TEXT", text)
        self.assertNotIn("hemlig", text)
        self.assertNotIn("FAILED", text)

    def test_verifierare_som_inte_kunde_koras_ger_bara_undantagstypen(self):
        # Formen kommer från desktop_agent_v1_2.py (verification_unavailable); str(exc) följer aldrig med.
        feedback = ("Verifieringen kunde inte slutföras; agentens sammanfattning sparades: "
                    "RuntimeError: budget nådd för /home/ägare/repo/hemlig.py")
        text = worker.agent_fel_orsak({"status": "verification_failed", "summary": "s", "feedback": feedback})
        self.assertEqual(text, "Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras "
                               "(RuntimeError). Detaljerna står i uppdragets agent_events.")
        for falsk in ("Verifieringen kunde inte slutföras; agentens sammanfattning sparades: /etc/x: y",
                      "FAILED: Verifieringen kunde inte slutföras; agentens sammanfattning sparades: Hemlig: z"):
            with self.subTest(falsk=falsk):
                text = worker.agent_fel_orsak({"status": "verification_failed", "feedback": falsk})
                self.assertEqual(text, "Agenten blev inte godkänd i verifieringen. "
                                       "Verifierarens skäl står i uppdragets agent_events.")

    def test_verifierare_som_kraschar_far_omforsok_men_inte_stopp(self):
        # G0-körning 2 (2/12): verifieraren kraschade (RuntimeError) och uppdraget gick direkt till felkön.
        # Ett tekniskt fel ska ge uppdragsvaktens omförsök (382: zeus_tillfalligt_fel matchar exekverare.tillfalliga_fel,
        # standardvärdet i 042 och driftens värde 2026-12-03), också verifierarens styrflagga; budget, spärr och nödstopp inte.
        tillfalliga = re.compile(
            r"timeout|timed out|overloaded|rate.?limit|\b429\b|\b50[0234]\b|\b529\b|connection|temporar|tillfällig"
            r"|econnreset|remotedisconnected|server disconnected|slutade svara", re.IGNORECASE)
        stopp_db = re.compile(r"zeus_spärr|vaxel_spärr|budget_spärr|avbrutet av omstart|avvecklat schema", re.IGNORECASE)
        forled = "Verifieringen kunde inte slutföras; agentens sammanfattning sparades: "
        for fel in ("RuntimeError: växeln HTTP 502 leverantor_fel: claude: leverantorssvar_osakert",
                    "RuntimeError: växeln HTTP 409 internt_fel: governance_escalation: [GOVERNANCE_FLAG] Regel: x",
                    "RuntimeError: Verifierarmodellen avslutade inte sitt utlåtande.",
                    "URLError: <urlopen error [Errno 104] reset by peer>"):
            with self.subTest(fel=fel):
                text = worker.agent_fel_orsak({"status": "verification_failed", "feedback": forled + fel})
                self.assertIn("verifieraren kunde inte köras", text)
                self.assertTrue(tillfalliga.search(text), text)
                self.assertFalse(stopp_db.search(text), text)
                self.assertNotIn(fel.split(": ", 1)[1], text)  # str(exc) följer aldrig med
        for fel in ("RuntimeError: växeln HTTP 402 budget_sparr: Uppdragets tak är nått",
                    "RuntimeError: växeln HTTP 503 nodstopp: nödstoppet är på",
                    "RuntimeError: växeln HTTP 409 ingen_modell: zeus_spärr: research är spärrad"):
            with self.subTest(stopp=fel):
                text = worker.agent_fel_orsak({"status": "verification_failed", "feedback": forled + fel})
                self.assertFalse(tillfalliga.search(text), text)
                self.assertIn("verifieraren kunde inte köras (RuntimeError)", text)

    def test_utan_feedback_visas_ingen_sammanfattning(self):
        for outcome in ({"status": "verification_failed", "summary": "AGENTENS EGEN TEXT"},
                        {"status": "verification_failed", "summary": "AGENTENS EGEN TEXT", "feedback": "  "}):
            with self.subTest(outcome=outcome):
                self.assertEqual(worker.agent_fel_orsak(outcome), "Agenten blev inte godkänd i verifieringen.")


class VerifieringStdout(unittest.TestCase):
    def test_verifierarens_text_nar_inte_stdout_men_agent_events(self):
        # L-städningen 2026-11-17 (som PA L4): COMPLETION REJECTED skriver bara en fast text till stdout.
        from types import SimpleNamespace
        skal = "FAILED: citatet ur src/hemlig/kund_ab/nycklar.py saknas"
        svar = SimpleNamespace(stop_reason="tool_use", content=[SimpleNamespace(
            type="tool_use", name="finish_task", input={"summary": "klar"})])
        handelser, ut = [], io.StringIO()
        with mock.patch.object(agent, "ask_agent", return_value=svar), \
             mock.patch.object(agent, "verify_completion", return_value={"verified": False, "feedback": skal}), \
             contextlib.redirect_stdout(ut):
            utfall = agent._run_agent("ordinary task", max_verify_attempts=1,
                                      on_event=lambda n, d: handelser.append((n, d)))
        ut = ut.getvalue()
        self.assertIn("COMPLETION REJECTED (försök 1); verifierarens skäl står i agent_events.", ut)
        for bit in ("hemlig", "nycklar", "FAILED", skal):
            self.assertNotIn(bit, ut)
        self.assertIn(("verification_failed", {"feedback": skal, "attempt": 1}), handelser)
        self.assertEqual(utfall["feedback"], skal)


class Baslinjemal(unittest.TestCase):
    def test_bara_gemena_hexsiffror_som_databasen(self):
        # PA L2: databasen (237/319) läser [0-9a-f-]{36}; versala siffror ska inte ta baslinjevägen.
        self.assertTrue(agent._is_baseline_goal(MAL))
        self.assertFalse(agent._is_baseline_goal(MAL.replace(PROJEKT, PROJEKT.upper())))
        self.assertFalse(agent._is_baseline_goal(MAL.replace("14ba21a7", "14BA21a7")))


if __name__ == "__main__":
    unittest.main()
