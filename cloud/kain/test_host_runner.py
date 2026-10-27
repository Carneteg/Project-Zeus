"""Exercise the observed host adapter with a synthetic OpenClaw process."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from cloud.kain import host_runner


class HostRunnerTests(unittest.TestCase):
    def run_adapter(self, reply, *, returncode=0, profile="kain-main"):
        with tempfile.TemporaryDirectory() as temp:
            envelope = Path(temp) / "job-11111111-2222-3333-4444-555555555555.json"
            envelope.write_text(json.dumps({"id":"11111111-2222-3333-4444-555555555555",
                "agent_profile":profile,"payload":{"goal":"synthetic repo maintenance"},
                "attempts":1,"max_attempts":1}), encoding="utf-8")
            process = subprocess.CompletedProcess([], returncode,
                stdout=json.dumps({"finalAssistantRawText":reply}), stderr="")
            with mock.patch.object(host_runner.sys, "argv", ["runner.py", str(envelope)]), \
                 mock.patch.object(host_runner, "_hitta_openclaw", return_value="/fixed/openclaw"), \
                 mock.patch.object(host_runner, "_fellogg"), \
                 mock.patch.object(host_runner.subprocess, "run", return_value=process) as run:
                self.assertEqual(host_runner.main(), 0)
                result = json.loads(envelope.with_name("result-11111111-2222-3333-4444-555555555555.json").read_text())
                calls = run.call_count
            return result, calls

    def test_process_success_and_any_model_claim_never_prove_delivery(self):
        for reply in ("STOPP: EROFS, inga filer andrade", "klart", 
                      '{"verified":true,"outcome":"delivered"}'):
            with self.subTest(reply=reply):
                result, calls = self.run_adapter(reply)
                self.assertEqual(calls, 1)
                self.assertEqual(result["status"], "failed")
                self.assertIn("delivery_unverified", result["error"])
                self.assertEqual(result["result"]["svar"], reply)
                self.assertIsNone(result["cost_sek"])

    def test_wrong_profile_never_starts_openclaw(self):
        result, calls = self.run_adapter("ignored", profile="other")
        self.assertEqual(calls, 0)
        self.assertEqual(result["status"], "failed")
        self.assertIsNone(result["cost_sek"])

    def test_nonzero_exit_is_failed_even_with_model_reply(self):
        result, calls = self.run_adapter("klar", returncode=1)
        self.assertEqual(calls, 1)
        self.assertEqual(result["status"], "failed")
        self.assertNotIn("result", result)
        self.assertIsNone(result["cost_sek"])

    def test_unverified_report_stays_failed_through_poller_and_restart(self):
        from cloud.kain.poller import Poller
        from cloud.kain.test_kain_poller import jobb, JOBB
        from cloud.kain.envelope import validera
        from cloud.kain.test_kain_poller import PollerTest
        result, _ = self.run_adapter("STOPP: no delivery")
        validated = Poller._validera_resultat(result)
        fixture = PollerTest()
        try:
            config, spool = fixture.sattupp()
            poller = Poller(config)
            envelope, error = validera(jobb(), config.tillatna_workspaces, config.tillatna_profiler)
            self.assertIsNone(error)
            state = poller._skriv_state(envelope)
            poller._uppdatera_state(state, phase="result_ready", resultat=validated)
            # A new Poller object replays only the terminal report, never the model.
            restarted = Poller(config)
            with mock.patch.object(restarted.gateway, "complete") as complete, \
                 mock.patch.object(restarted.gateway, "release") as release, \
                 mock.patch("cloud.kain.poller.subprocess.Popen") as popen:
                restarted.aterstall_omstart()
            self.assertEqual(complete.call_args.args[2], "failed")
            self.assertIsNone(complete.call_args.kwargs["cost_sek"])
            self.assertIn("delivery_unverified", complete.call_args.kwargs["fel"])
            release.assert_not_called()
            popen.assert_not_called()
            self.assertFalse(state.exists())
        finally:
            fixture.doCleanups()


if __name__ == "__main__":
    unittest.main()
