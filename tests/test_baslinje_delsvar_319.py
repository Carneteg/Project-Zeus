"""318/319 (Qodo på #826, fynd 1): ett baslinjesvar som avbryts vid max_tokens eller slutar utan finish_task
skickas i sin helhet (utan 12 000-taket) till zeus_projektanalys_delsvar_spara innan uppdraget sätts till
failed. Ett fel i anropet loggas med feltypen och stoppar aldrig statusen; texten skrivs aldrig till loggen."""
import contextlib
import io
import sys
import types
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res

PROJEKT = "14ba21a7-1037-47fc-9eba-d9390f8303c8"
MAL = f"[TEXTLÄGE] [PROJEKTANALYS {PROJEKT}] omgång 3 mall 3 Zeus Project Baseline Report för \"Prov\"."
HEMLIG = "HELA-MODELLTEXTEN-319"
# Längre än 12 000 tecken: taket i summary får inte gälla texten till databasen.
LANG = '{"summary": "Kort motivering. ```json {\\"rapport\\": {\\"projektets_namn\\": \\"' + HEMLIG + "x" * 15000


def svar(stop_reason, *texter):
    return SimpleNamespace(stop_reason=stop_reason,
                           content=[SimpleNamespace(type="text", text=t) for t in texter])


class Agenten(unittest.TestCase):
    def setUp(self):
        agent.ABORT.clear()

    def tearDown(self):
        agent.ABORT.clear()

    def kor(self, goal, response):
        events = []
        with mock.patch.object(agent, "ask_agent", return_value=response), \
             mock.patch.object(agent, "execute_tool") as execute:
            outcome = agent._run_agent(goal, abort_check=lambda: False,
                                       on_event=lambda kind, payload: events.append((kind, payload)))
        execute.assert_not_called()
        return outcome, events

    def test_max_tokens_ger_hela_texten_utan_tak(self):
        outcome, events = self.kor(MAL, svar("max_tokens", LANG[:9000], LANG[9000:]))
        self.assertEqual(outcome["status"], "max_tokens")
        self.assertEqual(outcome[agent.DELSVAR_NYCKEL], LANG[:9000] + "\n" + LANG[9000:])
        self.assertGreater(len(outcome[agent.DELSVAR_NYCKEL]), 12000)
        # Texten står aldrig i en händelse, i summary eller i task_state.
        self.assertNotIn(HEMLIG, repr(events))
        self.assertNotIn(HEMLIG, outcome["summary"])
        self.assertNotIn(HEMLIG, repr(outcome["task_state"]))

    def test_utan_finish_task_ger_hela_texten_och_summary_behaller_taket(self):
        outcome, events = self.kor(MAL, svar("end_turn", "Kort motivering. " + HEMLIG + "y" * 20000))
        self.assertEqual(outcome["status"], "stopped")
        self.assertEqual(len(outcome[agent.DELSVAR_NYCKEL]), len("Kort motivering. " + HEMLIG) + 20000)
        self.assertLess(len(outcome["summary"]), 12200)
        self.assertNotIn(HEMLIG, repr(events))

    def test_ett_vanligt_uppdrag_far_ingen_text(self):
        outcome, _ = self.kor("[TEXTLÄGE] RESEARCH x", svar("max_tokens", LANG))
        self.assertNotIn(agent.DELSVAR_NYCKEL, outcome)


class DB(FakeDB):
    def __init__(self, fel=None):
        super().__init__()
        self.fel = fel
        self.ordning = []

    def rpc(self, name, args):
        if name == "zeus_projektanalys_delsvar_spara":
            self.ordning.append(("rpc", args))
            if self.fel is not None:
                raise self.fel
            svar = getattr(self, "rpc_svar", None) or {"kalla": "delsvar", "sparade": 2, "avsnitt": []}
            return types.SimpleNamespace(execute=lambda: Res(svar))
        return super().rpc(name, args)


class Workern(unittest.TestCase):
    def kor(self, db, goal, outcome):
        handelser = []
        saved = worker.set_task_status, worker.log_db_event
        worker.set_task_status = lambda c, tid, f, owner=None: db.ordning.append(("status", dict(f)))
        worker.log_db_event = lambda c, typ, data=None, **k: handelser.append((typ, data))
        ut = io.StringIO()
        try:
            with contextlib.redirect_stdout(ut):
                worker.run_task(db, "w1", {"id": "t1", "goal": goal}, 5, runner=lambda *a, **k: dict(outcome))
        finally:
            worker.set_task_status, worker.log_db_event = saved
        return handelser, ut.getvalue()

    def utfall(self, status="max_tokens"):
        return {"status": status, "summary": "Modellsvaret stoppades av max_tokens.", "task_state": {},
                agent.DELSVAR_NYCKEL: LANG}

    def test_hela_texten_skickas_fore_statusen(self):
        db = DB()
        handelser, ut = self.kor(db, MAL, self.utfall())
        steg = [s for s, _ in db.ordning]
        self.assertIn("rpc", steg)
        rpc = steg.index("rpc")
        statusar = [i for i, (s, f) in enumerate(db.ordning) if s == "status" and f.get("status") == "failed"]
        self.assertTrue(statusar, db.ordning)
        self.assertLess(rpc, statusar[0])
        self.assertEqual(db.ordning[rpc][1], {"p_task": "t1", "p_text": LANG, "p_worker": "w1"})
        self.assertNotIn(HEMLIG, ut)
        self.assertNotIn(HEMLIG, repr(handelser))
        # Statusen och resultatet är som förut (summary, inte den hela texten).
        f = db.ordning[statusar[0]][1]
        self.assertNotIn(HEMLIG, f.get("result") or "")

    def test_utan_finish_task_skickas_texten_ocksa(self):
        db = DB()
        self.kor(db, MAL, self.utfall("stopped"))
        self.assertEqual([a for s, a in db.ordning if s == "rpc"], [{"p_task": "t1", "p_text": LANG, "p_worker": "w1"}])

    def test_ett_fel_i_anropet_stoppar_aldrig_statusen_och_texten_loggas_inte(self):
        db = DB(fel=RuntimeError("PostgREST: " + LANG[:200]))
        handelser, ut = self.kor(db, MAL, self.utfall())
        self.assertTrue(any(s == "status" and f.get("status") == "failed" for s, f in db.ordning), db.ordning)
        self.assertIn(("projektanalys_delsvar_fel", {"fel": "RuntimeError", "tecken": len(LANG)}), handelser)
        self.assertIn("RuntimeError", ut)
        self.assertNotIn(HEMLIG, ut)
        self.assertNotIn(HEMLIG, repr(handelser))

    def test_inget_anrop_for_ett_vanligt_uppdrag_eller_utan_text(self):
        for goal, outcome in (("[TEXTLÄGE] RESEARCH x", self.utfall()),
                              (MAL, {**self.utfall(), agent.DELSVAR_NYCKEL: "  "}),
                              (MAL, {"status": "max_tokens", "summary": "x", "task_state": {}})):
            with self.subTest(goal=goal[:30]):
                db = DB()
                self.kor(db, goal, outcome)
                self.assertNotIn("rpc", [s for s, _ in db.ordning])
                self.assertTrue(any(s == "status" and f.get("status") == "failed" for s, f in db.ordning))

    def test_ett_utfall_som_inte_ar_en_dict_ger_inget_anrop_och_inget_fel(self):
        # Gemini på #832: outcome.get skyddas med isinstance(outcome, dict).
        for outcome in (None, "max_tokens", [LANG], ("status", LANG), 3, SimpleNamespace(get=lambda k: LANG)):
            with self.subTest(outcome=type(outcome).__name__):
                db = DB()
                self.assertIsNone(worker.spara_baslinje_delsvar(db, "t1", "w1", MAL, outcome))
                self.assertNotIn("rpc", [s for s, _ in db.ordning])

    def test_workern_skickar_sin_identitet_och_ett_nej_stoppar_inte_statusen(self):
        # Codex på #832: workerns identitet (samma som owner i set_task_status) följer med, och ett nej från databasen
        # (uppdraget hålls av en annan worker) stoppar aldrig statusen och loggar aldrig texten.
        db = DB()
        db.rpc_svar = {"kalla": "delsvar", "sparade": 0, "avsnitt": [], "status": "nekad",
                       "orsak": "uppdraget hålls inte av den här workern"}
        handelser, ut = self.kor(db, MAL, self.utfall())
        anrop = [a for s, a in db.ordning if s == "rpc"]
        self.assertEqual(anrop, [{"p_task": "t1", "p_text": LANG, "p_worker": "w1"}])
        self.assertIn("nekades", ut)
        self.assertNotIn(HEMLIG, ut)
        self.assertTrue(any(s == "status" and f.get("status") == "failed" for s, f in db.ordning))
        worker_ids = []
        db2 = DB()
        with mock.patch.object(db2, "rpc", side_effect=lambda n, a: (worker_ids.append(a.get("p_worker")),
                                                                     types.SimpleNamespace(execute=lambda: Res({})))[1]):
            worker.spara_baslinje_delsvar(db2, "t9", "worker-xyz", MAL, self.utfall())
        self.assertEqual(worker_ids, ["worker-xyz"])

    def test_ett_lyckat_uppdrag_skickar_inget(self):
        db = DB()
        self.kor(db, MAL, {"status": "completed", "summary": "klar", "task_state": {}, agent.DELSVAR_NYCKEL: LANG})
        self.assertNotIn("rpc", [s for s, _ in db.ordning])


if __name__ == "__main__":
    unittest.main()
