"""Den ordinarie arbetaren möter Växelns HTTP-fel från vattenprojektets baslinje."""
import io
import json
import re
import sys
import unittest
import urllib.error
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_vaxel_klient as gateway

worker = gateway.worker
FORMAT = "output_config stöds inte i OpenAI-formatet"
RECONCILE = "uppdragets tidigare verkställighet eller debitering måste stämmas av före nytt anrop"


def skipped(provider, model, reason):
    return {"provider": provider, "model": model, "orsak": reason}


def refuse(body, status=409):
    return urllib.error.HTTPError("https://example.invalid", status, "", {}, io.BytesIO(json.dumps(body).encode()))


class NoModelTests(unittest.TestCase):
    def client_error(self, body, status=409):
        client = worker.VaxelClient("https://example.invalid", "synthetic", "zeus", gateway.TASK, "skriva", "test", 6000)
        with patch.object(worker.urllib.request, "urlopen", side_effect=refuse(body, status)) as transport:
            with self.assertRaises(RuntimeError) as caught:
                client.create(messages=[], max_tokens=20)
        transport.assert_called_once()
        self.assertEqual(client.total_sek, 0)
        return str(caught.exception)

    def test_connection_lost_after_ranking(self):
        body = {"fel": "ingen_modell", "hoppade": [skipped("a", "m", "anslutningen väntar på kontrollprov eller avstämning")]}
        self.assertIn("1x anslutning", self.client_error(body))

    def test_water_exclusions_reach_persisted_task_error(self):
        harness = gateway.RunTask()
        harness.setUp()
        self.addCleanup(harness.tearDown)
        harness.db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True}]
        body = {"fel": "ingen_modell", "meddelande": (
            "ingen kandidat har förmåga, tillgänglighet och kostnad; en modell som inte har kvitterat "
            "sitt senaste arbete får inget mer (driftstörning)"), "hoppade": [
            skipped("anthropic", "claude-opus-5-5", "connection_unavailable"),
            skipped("mistral", "mistral-small-2603", FORMAT), skipped("deepseek", "deepseek-flash", FORMAT),
            skipped("anthropic", "claude-sonnet-5-5", "connection_unavailable"),
            skipped("xiaomi_mimo", "mimo-v2.6-pro", FORMAT), skipped("openai", "gpt-6-luna", FORMAT),
        ]}
        task = {"id": gateway.TASK, "workspace_id": gateway.WS,
                "goal": f"[TEXTLÄGE] [PROJEKTANALYS {gateway.WS}] omgång 1 mall 5 [KORT_STARTUNDERLAG_332]"}
        with patch.object(worker.urllib.request, "urlopen", side_effect=refuse(body)) as transport, \
                patch.object(worker, "make_abort_check", return_value=lambda: False):
            worker.run_task(harness.db, "w1", task, 5)
        transport.assert_called_once()
        row = harness.db.rows["agent_tasks"][0]
        self.assertEqual(row["status"], "failed")
        self.assertEqual(row["error"], "växeln HTTP 409 ingen_modell: 2x anslutning, 4x format. Se Växelns logg.")
        self.assertEqual(worker.utfall_for_fel(row["error"]), ("misslyckad", "modell"))

    def test_unknown_text_and_broken_rows_cannot_supply_retry_or_log_text(self):
        raw = "uppgiftens innehåll, HTTP 429 timeout budget_spärr"
        body = {"fel": "ingen_modell", "meddelande": raw, "hoppade": [
            skipped(raw, raw, raw), None, {}, skipped(raw, raw, []),
            skipped(raw, raw, "unacknowledged_recent_failure"), skipped(raw, raw, "utanför las_familjer"),
        ]}
        message = self.client_error(body)
        self.assertEqual(message, "växeln HTTP 409 ingen_modell: 1x lås, 1x okvitterat, 4x okänd. Se Växelns logg.")
        self.assertEqual(worker.incident_runtime_error(RuntimeError(message)), "växeln HTTP 409: se Växelns logg")
        for broken in (None, {}, "svarstext", []):
            body["hoppade"] = broken
            self.assertEqual(self.client_error(body), "växeln HTTP 409 ingen_modell: hopporsaker saknas. Se Växelns logg.")
        body["hoppade"] = [{}] * 429
        self.assertNotRegex(self.client_error(body), re.compile(r"\b429\b"))

    def test_tool_quota_and_policy_are_counted_without_escalating_the_task_budget(self):
        body = {"fel": "ingen_modell", "hoppade": [
            skipped("p", "m", "ett verktygssvar innehåller annat än text"),
            skipped("p", "m", "budgeten räcker inte för toppmodellen"),
            skipped("p", "m", "class_constraint_excludes_candidate"),
        ]}
        self.assertEqual(self.client_error(body),
                         "växeln HTTP 409 ingen_modell: 1x kvot, 1x policy, 1x verktyg. Se Växelns logg.")

    def test_planning_budget_then_six_reserves_without_role_approval(self):
        denied = "reservmodellen saknar verifierad behörighet för arbetsrollen"
        body = {"fel": "ingen_modell", "hoppade": [
            skipped("p", "top", "budgeten räcker inte för toppmodellen"),
            *(skipped("p", "reserve", denied) for _ in range(6)),
        ]}
        message = self.client_error(body)
        self.assertEqual(message, "växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet. "
                                  "Se Växelns logg.")
        self.assertEqual(worker.utfall_for_fel(message), ("misslyckad", "modell"))
        body["hoppade"][-1]["orsak"] = denied + " 429"
        self.assertEqual(self.client_error(body), "växeln HTTP 409 ingen_modell: 1x kvot, 1x okänd, "
                                                 "5x saknad rollbehörighet. Se Växelns logg.")

    def test_other_gateway_failures_keep_their_own_classification(self):
        self.assertIn(RECONCILE, self.client_error({"fel": "ingen_modell", "meddelande": RECONCILE,
                                                    "hoppade": [skipped("m", "m", FORMAT)]}))
        for code, status in [("modell_last", 409), ("budget_sparr", 402), ("leverantor_fel", 502)]:
            with self.subTest(code=code):
                self.assertEqual(self.client_error({"fel": code, "meddelande": "annan felväg",
                                                    "hoppade": [skipped("m", "m", FORMAT)]}, status),
                                 f"växeln HTTP {status} {code}: annan felväg")
        self.assertEqual(self.client_error({"fel": "ingen_modell", "meddelande": RECONCILE}),
                         "växeln HTTP 409 ingen_modell: " + RECONCILE)

    def test_reservation_denial_remains_a_mandate_block_with_skipped_candidates(self):
        denial = "zeus_spärr: research otillgänglig: reservationen saknar prisvärden"
        body = {"fel": "ingen_modell", "meddelande": denial,
                "hoppade": [skipped("p", "m", "class_constraint_excludes_candidate")]}
        message = self.client_error(body)
        self.assertIn("1x policy", message)
        self.assertNotIn(denial, message)
        self.assertEqual(worker.utfall_for_fel(message), ("blockerad", "mandat"))


if __name__ == "__main__":
    unittest.main()
