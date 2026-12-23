"""Actions-loggen är publik: körningens utskrift bär aldrig uppdragets, modellens eller databasens text (Tobias 2026-12-23)."""
import contextlib
import io
import json
import subprocess
import sys
import types
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubbar skrivbordsmodulerna och laddar arbetaren

worker, agent = base.worker, base.agent
PID = "0277ee9e-1111-4222-8333-444455556666"
HEMLIG = "HEMLIGPLAN 4711 kr"
MAL = f"[TEXTLÄGE] [KLASS:skriva] [KRITISK] [BYGGPLAN {PID}] Del 1: {HEMLIG}, uppskattad_sek 4711"


def verktyg(namn, **args):
    return types.SimpleNamespace(stop_reason="tool_use", content=[
        types.SimpleNamespace(type="tool_use", id="t1", name=namn, input=args)])


def text(innehall):
    return types.SimpleNamespace(stop_reason="end_turn", content=[types.SimpleNamespace(type="text", text=innehall)])


class Databasfel(Exception):
    code = "23514"


class AgentensUtskrift(unittest.TestCase):
    def kor(self, svar, resultat=None, **kwargs):
        ut, handelser = io.StringIO(), []
        agent.ABORT.clear()
        with mock.patch.object(agent, "ask_agent", side_effect=svar), \
             mock.patch.object(agent, "execute_tool", return_value=resultat or {"success": True}), \
             mock.patch.object(agent, "_verifiera_med_omforsok", return_value={"verified": True, "feedback": ""}), \
             mock.patch.object(agent.time, "sleep"), contextlib.redirect_stdout(ut):
            utfall = agent._run_agent(MAL, on_event=lambda k, p: handelser.append((k, p)), **kwargs)
        self.assertNotIn("HEMLIGPLAN", ut.getvalue())
        self.assertNotIn("4711", ut.getvalue())
        return utfall, ut.getvalue(), json.dumps(handelser, ensure_ascii=False, default=str)

    def test_hel_korning_visar_steg_men_ingen_text(self):
        utfall, ut, handelser = self.kor(
            [text(HEMLIG), verktyg("repo_las", sokvag=HEMLIG), verktyg("finish_task", summary=HEMLIG)],
            {"success": True, "innehall": HEMLIG}, abort_check=lambda: False,
            nudge_check=mock.Mock(side_effect=[[HEMLIG], RuntimeError(HEMLIG), []]))
        # Leveransen och händelserna i databasen är oförändrade.
        self.assertEqual((utfall["status"], utfall["summary"]), ("completed", HEMLIG))
        self.assertIn(HEMLIG, handelser)
        # Loggen räcker fortfarande för att följa körningen.
        for rad in (f"GOAL: [TEXTLÄGE] [KLASS:skriva] [KRITISK] [BYGGPLAN {PID}] [totalt {len(MAL)} tecken]",
                    "DECISION: repo_las", "RESULT: ok", "DECISION: finish_task", "TASK COMPLETE",
                    "steering channel failed: RuntimeError"):
            self.assertIn(rad, ut)

    def test_nekat_verktyg_och_avbrott(self):
        _, ut, _ = self.kor([verktyg("repo_las", sokvag=HEMLIG), verktyg("finish_task", summary=HEMLIG)],
                            {"success": False, "message": HEMLIG}, abort_check=lambda: False)
        self.assertIn("RESULT: failed", ut)

        def avbryt():
            return True
        avbryt.last_reason = HEMLIG
        _, ut, handelser = self.kor([], abort_check=avbryt)
        self.assertIn("ABORTED", ut)
        self.assertIn(HEMLIG, handelser)

    def test_bara_kanda_taggar_foljer_med(self):
        for mal in (f"[{HEMLIG}] bygg", f"[Fri text] {HEMLIG}", HEMLIG):
            self.assertEqual(agent._goal_for_stdout(mal), f"[totalt {len(mal)} tecken]")


class ArbetarensUtskrift(unittest.TestCase):
    def test_fel_visas_med_typ_och_kod(self):
        self.assertEqual(agent.fel_for_stdout(Databasfel(HEMLIG)), "Databasfel 23514")
        fel = RuntimeError(HEMLIG)
        fel.code = HEMLIG
        self.assertEqual(agent.fel_for_stdout(fel), "RuntimeError")

    def test_nekad_handelse_skriver_inte_ut_raden(self):
        klient, ut = mock.Mock(), io.StringIO()
        klient.table.side_effect = Databasfel(f"Failing row contains ({HEMLIG})")
        with contextlib.redirect_stdout(ut):
            worker.log_db_event(klient, "task_started", {"goal": MAL})
        self.assertIn("Databasfel 23514", ut.getvalue())
        self.assertNotIn("HEMLIGPLAN", ut.getvalue())

    def test_ofangat_fel_i_molnkorningen_visar_inte_meddelandet(self):
        # validate_config kör före nät och databas; variabelns namn i meddelandet står för uppdragets text.
        r = subprocess.run([sys.executable, "cloud_runtime.py"], cwd=ROOT, env={"PATH": "/usr/bin:/bin"},
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 1)
        self.assertIn("ValueError", r.stderr)
        self.assertIn("validate_config", r.stderr)
        self.assertNotIn("Missing cloud settings: SUPABASE_URL", r.stderr + r.stdout)


if __name__ == "__main__":
    unittest.main()
