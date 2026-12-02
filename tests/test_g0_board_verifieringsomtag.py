"""Exercise the normal Board worker with local database and Växel fixtures."""

import contextlib
import io
import json
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

import cloud_runtime

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_ideer
from test_vaxel_klient import FakeResponse, TASK, WS, agent, svar, worker


AVSLAG = "Lägg till vem som mäter och skilj antagandet från verifierad fakta."
FEL = "ASSUMPTION: En källa kanske täcker badtemperatur."
RATT = (
    "ASSUMPTION: Kommunen kan ge en temperaturkälla.\n"
    "QUESTION: Vilken mätstation och mättid har kommunen publicerat?\n"
    "RECOMMENDATION: Vänta på källbelägg innan temperaturen visas."
)
FORE_SUMMARY = "VÄNTA (WAIT): Underlaget behöver källor."
EFTER_SUMMARY = (
    "ÄNDRA (CHANGE), låg säkerhet. Station och mättid saknar källbelägg.\n"
    "Budget: bygge 0 kr, verktyg 0 kr, annonser 0 kr.\n"
    "Stoppvillkor: Avbryt om mätstationen saknar en verifierbar källa.\n"
    "Nästa tre prov: identifiera stationen, kontrollera mättiden och pröva felvisningen.\n"
    "Effort: S — tre avgränsade källprov.\n"
    "Teknisk svårighet: Medel — station och tidsstämpel måste matcha.\n"
    "Affärspotential: Osäker — köpare, betalningsvilja och kanal saknar belägg."
)
WORKER = "syntetisk-worker"
VERIFIER = "strict independent task-completion verifier"


class G0BoardVerifieringsomtag(unittest.TestCase):
    def kor(self, *, ide=True, ratta_memot=True, ratta_summary=True):
        board = test_ideer.TheBoard()
        board.setUp()
        self.addCleanup(board.tearDown)
        db = board.db
        rond = db.rows["zeus_rad"][0]
        rond["fraga"] = "Syntetiskt test: visa badtemperatur och ange saknad mätning."
        if not ide:
            rond["ide_id"] = None
        task = db.rows["agent_tasks"][-1]
        task.update(id=TASK, claimed_by=WORKER, workspace_id=WS, kostnadsvag="vaxel", budget_sek=1,
                    goal="[TEXTLÄGE] Syntetiskt uppdrag för Styrelsen")
        db.rows["agent_workers"] = [{"id": WORKER, "enabled": True}]
        db.rows["zeus_workspaces"] = [{"id": WS, "slug": "zeus"}]
        db.rows["zeus_klasser"] = [{"klass": "skriva", "max_tokens_tak": 8000}]
        db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True}]
        db.rows["zeus_agarbeslut"] = [{"id": "annat-beslut", "status": "vantar"}]
        report = f"{rond['mapp']}/the-board.md"
        file_path = board.root / report
        requests = []
        verifieringar = []
        rpc_calls = []
        original_rpc = db.rpc

        def record_rpc(name, args):
            rpc_calls.append((name, args))
            return original_rpc(name, args)

        def model(request, timeout=None):
            self.assertEqual(request.full_url, "https://switchboard.invalid/functions/v1/vaxel")
            payload = json.loads(request.data)
            self.assertEqual(payload["task_id"], TASK)
            self.assertEqual(payload["trace_id"], f"{TASK}:{len(requests) + 1}")
            self.assertEqual(payload["exekverare"], "zeus-cloud")
            requests.append(payload["trace_id"])
            body = payload["request"]
            if len(requests) > 9:
                self.fail("Den begränsade modellsekvensen tog aldrig slut")
            steg = (len(requests) - 1) % 3
            number = (len(requests) - 1) // 3 + 1
            memo = RATT if number > 1 and ratta_memot else FEL
            summary = EFTER_SUMMARY if number > 1 and ratta_summary else FORE_SUMMARY
            is_verifier = VERIFIER in body.get("system", "")
            self.assertEqual(is_verifier, steg == 2)
            self.assertEqual(task["status"], "running")
            response = svar(kostnad=0)
            if steg == 2:
                written_memo = file_path.read_text(encoding="utf-8")
                self.assertEqual(written_memo, memo)
                verifier_prompt = body["messages"][0]["content"]
                goal_and_summary, history_and_state = verifier_prompt.split("\n\nACTION HISTORY:\n", 1)
                visible_summary = goal_and_summary.rsplit("\n\nAGENT SUMMARY:\n", 1)[1]
                self.assertEqual(visible_summary, summary)
                history, _ = json.JSONDecoder().raw_decode(history_and_state)
                writes = [entry for entry in history if entry["action"] == "write_file"]
                self.assertTrue(writes, "Verifieraren fick inget skrivkvitto för Styrelsens memo")
                last_write = writes[-1]
                self.assertEqual(last_write["arguments"]["path"], report)
                self.assertIs(last_write["execution_result"]["success"], True)
                self.assertEqual(last_write["execution_result"]["path"], report)
                visible_memo = last_write["arguments"]["content"]
                self.assertEqual(visible_memo, written_memo)
                verifieringar.append(number)
                corrected = visible_memo == RATT and visible_summary == EFTER_SUMMARY
                verdict = "VERIFIED" if corrected else "FAILED: " + AVSLAG
                response["content"] = [{"type": "text", "text": verdict}]
            else:
                if steg == 0 and number > 1:
                    self.assertIn(AVSLAG, json.dumps(body["messages"], ensure_ascii=False))
                    self.assertFalse(any(name == "zeus_ide_auto_rond" for name, _ in rpc_calls))
                action = "write_file" if steg == 0 else "finish_task"
                fields = {"path": report, "content": memo} if steg == 0 else {"summary": summary}
                response["content"] = [{"type": "tool_use", "name": action, "id": f"tool_{len(requests)}",
                                        "input": fields}]
                response["stop_reason"] = "tool_use"
            return FakeResponse(response)

        def cloud_text(goal, **options):
            options["tool_policy"] = cloud_runtime.task_tool_policy(board.root, "rad_text", options["tool_policy"])
            return agent.run_agent(goal, **options)

        with contextlib.redirect_stdout(io.StringIO()) as log, contextlib.chdir(board.root), \
             patch.dict(os.environ, {"SUPABASE_URL": "https://switchboard.invalid",
                                     "SUPABASE_SERVICE_ROLE_KEY": "syntetisk", "WORKER_NAME": "zeus-cloud"}, clear=True), \
             patch.object(worker, "__file__", str(board.root / "worker_v1_2.py")), \
             patch.object(worker, "sync_reports"), patch.object(db, "rpc", side_effect=record_rpc), \
             patch.object(worker.urllib.request, "urlopen", side_effect=model), \
             patch.object(worker.time, "sleep"):
            worker.run_task(db, WORKER, task, 5, runner=cloud_text)
        task["_logs"] = log.getvalue()
        self.assertEqual(db.rows["zeus_agarbeslut"], [{"id": "annat-beslut", "status": "vantar"}])
        events = {event["event_type"]: event["data"] for event in db.rows["agent_events"]}
        follows = [args for name, args in rpc_calls if name == "zeus_ide_auto_rond"]
        return task, file_path, requests, verifieringar, events, follows

    def test_semantic_rejection_reaches_a_corrected_board_memo_on_same_claim(self):
        task, report, requests, verifieringar, events, follows = self.kor()
        self.assertEqual((task["status"], task["result"]), ("completed", EFTER_SUMMARY), task["_logs"])
        self.assertEqual(task.get("cost_sek", 0), 0)
        self.assertEqual((len(requests), verifieringar), (6, [1, 2]))
        self.assertEqual(report.read_text(encoding="utf-8"), RATT)
        self.assertEqual(events["agent_verification_failed"], {"attempt": 1, "feedback": "FAILED: " + AVSLAG})
        self.assertEqual(events["agent_completed"]["verification_attempt"], 2)
        self.assertEqual(follows, [{"p_task": TASK}])

    def test_board_without_idea_stops_after_its_first_rejection(self):
        task, report, requests, verifieringar, events, follows = self.kor(ide=False)
        self.assertEqual(task["status"], "failed", task["_logs"])
        self.assertEqual((len(requests), verifieringar), (3, [1]))
        self.assertEqual(report.read_text(encoding="utf-8"), FEL)
        self.assertEqual(events["agent_verification_exhausted"]["attempts"], 1)
        self.assertFalse(follows)

    def test_idea_board_stops_on_third_semantic_rejection(self):
        for ratta_memot, ratta_summary in [(False, False), (True, False), (False, True)]:
            with self.subTest(ratta_memot=ratta_memot, ratta_summary=ratta_summary):
                task, _, requests, verifieringar, events, follows = self.kor(
                    ratta_memot=ratta_memot, ratta_summary=ratta_summary)
                self.assertEqual(task["status"], "failed", task["_logs"])
                self.assertEqual((len(requests), verifieringar), (9, [1, 2, 3]), task["_logs"])
                self.assertEqual(events["agent_verification_exhausted"]["attempts"], 3)
                self.assertFalse(follows)


if __name__ == "__main__":
    unittest.main()
