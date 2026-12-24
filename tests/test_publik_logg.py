"""Actions-loggen är publik: körningens utskrift bär aldrig uppdragets, modellens eller databasens text (Tobias 2026-12-23)."""
import ast
import contextlib
import io
import json
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubbar skrivbordsmodulerna och laddar arbetaren

import safety_v2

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
        for mal in (f"[{HEMLIG}] bygg", f"[Fri text] {HEMLIG}", HEMLIG, "[HEMLIGPLAN] x", "[4711] [KR] x",
                    "[KUND:pantbolaget-4711-kr] x", "[KLASS:pantbolaget] x", "[BYGGPLAN 4711] x"):
            self.assertEqual(agent._goal_for_stdout(mal), f"[totalt {len(mal)} tecken]")


class Kallkoden(unittest.TestCase):
    """Varje print i molnkörningens moduler: undantag och innehållsvariabler får bara passera genom en av funktionerna."""
    MODULER = ("worker_v1_2.py", "desktop_agent_v1_2.py", "cloud_runtime.py", "safety_v2.py", "stegkontroll.py", "beslut.py",
               "cloud/v172_dispatch.py", "cloud/projektpr.py", "cloud/sjalvbygge.py", "cloud/forbedomning.py",
               "cloud/skydd.py", "cloud/github_app.py")
    INNEHALL = {"reason", "text", "summary", "args", "goal", "result", "description", "content", "p"}
    SAKRA = {"fel_for_stdout", "_langd_for_stdout", "_goal_for_stdout", "type", "len", "format_tb", "_langd"}
    STROMMAR = ("sys.stdout.write", "sys.stderr.write")
    # Fasta texter (inaktuella mallar respektive incident_runtime_error) och den lokala frågan, som inte finns i molnet.
    UNDANTAG = ("HOPPAR ÖVER:", "TASK REPORT FAILED:", "Action:", "Why:", "Details:")

    def namn(self, nod):
        if isinstance(nod, ast.Call):
            f = nod.func
            if (f.attr if isinstance(f, ast.Attribute) else getattr(f, "id", "")) in self.SAKRA:
                return
        if isinstance(nod, ast.Name):
            yield nod.id
        if isinstance(nod, ast.Subscript) and isinstance(nod.slice, ast.Constant):
            yield nod.slice.value
        # result.get("blocked") väljer bara mellan fasta ord
        for barn in ([nod.body, nod.orelse] if isinstance(nod, ast.IfExp) else ast.iter_child_nodes(nod)):
            yield from self.namn(barn)

    def lackor(self, kalla):
        trad = ast.parse(kalla)
        fel = {n.name for n in ast.walk(trad) if isinstance(n, ast.ExceptHandler) and n.name} | {"gr_fel"}
        for n in ast.walk(trad):
            if isinstance(n, ast.Call) and (getattr(n.func, "id", "") == "print" or ast.unparse(n.func) in self.STROMMAR):
                forsta = n.args[0].value if n.args and isinstance(n.args[0], ast.Constant) else ""
                if str(forsta).strip() in self.UNDANTAG:
                    continue
                traff = {x for a in n.args for x in self.namn(a)} & (fel | self.INNEHALL)
                if traff:
                    yield n.lineno, sorted(traff)

    def test_ingen_utskrift_bar_innehall_eller_felmeddelande(self):
        for modul in self.MODULER:
            self.assertEqual(list(self.lackor((ROOT / modul).read_text(encoding="utf-8"))), [], modul)

    def test_kontrollen_faller_for_kanda_lackor(self):
        for rad in ('print("TASK FAILED:", e)', 'print(f"x: {str(e)[:200]}")', 'print(f"  WAITING ({reason})")',
                    'print(args["summary"])', 'print("AGENT:", text)', 'sys.stderr.write(str(e))',
                    'print("Publicering: " + svar["text"])'):
            kalla = f"try:\n    pass\nexcept Exception as e:\n    {rad}\n"
            self.assertEqual(len(list(self.lackor(kalla))), 1, rad)


class ArbetarensUtskrift(unittest.TestCase):
    def test_fel_visas_med_typ_och_kod(self):
        self.assertEqual(safety_v2.fel_for_stdout(Databasfel(HEMLIG)), "Databasfel 23514")
        fel = RuntimeError(HEMLIG)
        fel.code = HEMLIG
        self.assertEqual(safety_v2.fel_for_stdout(fel), "RuntimeError")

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

    def test_databasfel_i_startprogrammet_visar_inte_meddelandet(self):
        """v172_dispatch är cloud_runtimes förälder och skriver i samma logg; både start och avslut anropar databasen."""
        for faller in ("zeus_moln_start", "zeus_moln_klar"):
            with self.subTest(faller), tempfile.TemporaryDirectory() as mapp:
                (Path(mapp) / "supabase.py").write_text(f"""
import os
class Databasfel(Exception):
    pass
class Fraga:
    def __init__(self, namn): self.namn = namn
    def __getattr__(self, _): return lambda *a, **k: self
    def execute(self):
        if self.namn == {faller!r}:
            raise Databasfel(os.environ["RADEN"])
        self.data = {PID!r} if self.namn == "zeus_moln_start" else []
        return self
class Klient:
    def rpc(self, namn, args): return Fraga(namn)
    def table(self, namn): return Fraga(namn)
def create_client(*a): return Klient()
""", encoding="utf-8")
                # Arbetsmappen är tom, så barnprocessen cloud_runtime.py finns inte och avslutas direkt.
                r = subprocess.run([sys.executable, str(ROOT / "cloud/v172_dispatch.py")], cwd=mapp, capture_output=True,
                                   text=True, timeout=60, env={
                                       "PATH": "/usr/bin:/bin", "PYTHONPATH": mapp, "ZEUS_KORNING_ID": PID,
                                       "GITHUB_RUN_ID": "1", "SUPABASE_URL": "x", "SUPABASE_SERVICE_ROLE_KEY": "x",
                                       "RADEN": f"Failing row contains ({HEMLIG})"})
                self.assertEqual(r.returncode, 1)
                self.assertIn("Databasfel", r.stderr)
                self.assertIn("in main", r.stderr)
                self.assertNotIn("HEMLIGPLAN", r.stderr + r.stdout)


if __name__ == "__main__":
    unittest.main()
