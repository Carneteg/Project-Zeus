"""Verifieringens domslut: svenska svar räknas, allt annat underkänns.

Utredning 2026-11-20: Mistral-small svarade "VERIFIERAT ÅTGÄRD: ..." och
underkändes av startswith("VERIFIED"), vilket fällde alla misslyckade
utredningar sedan 2026-11-10.
"""
import unittest
from types import SimpleNamespace
from unittest import mock

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_board_os import agent  # noqa: E402  (samma miljö som övriga agentprov)


class VerdictTest(unittest.TestCase):
    def test_godkanda_svar(self):
        for text in ("VERIFIED", "VERIFIED: allt finns", "verified.",
                     "VERIFIERAT ÅTGÄRD: AVFÄRDA", "Verifierad – orsaken är känd",
                     "**VERIFIED**", "\n  VERIFIED", "VERIFIED - allt finns", "Verifierat. Orsaken är känd",
                     "VERIFIED\n\nAll good", "VERIFIED\nall requirements met",
                     "VERIFIERAT ÅTGÄRD: VÄNTA – underlaget räcker inte", "VERIFIED\r\nAll good"):
            with self.subTest(text=text):
                self.assertTrue(agent.verdict_verified(text))

    def test_underkanda_svar(self):
        for text in ("FAILED: källa saknas", "UNDERKÄND", "", None,
                     "UNVERIFIED", "NOT VERIFIED", "VERIFIEDX",
                     "Jag kan inte avgöra. VERIFIED", "FAILED, not VERIFIED",
                     "Verifierat att källan saknas", "VERIFIED but the citation is missing",
                     "Verified, however the test is red", "verifierad men ofullständig",
                     "VERIFIED NOT", "VERIFIED NO", "Verifierad: nej", "VERIFIED: nej", "VERIFIED - FAILED: x"):
            with self.subTest(text=text):
                self.assertFalse(agent.verdict_verified(text))

    def test_verify_completion_godkanner_svenskt_svar(self):
        client = mock.Mock()
        client.messages.create.return_value = SimpleNamespace(content=[
            SimpleNamespace(type="text", text="VERIFIERAT ÅTGÄRD: AVFÄRDA")])
        with mock.patch.object(agent, "_model_client", return_value=client), \
             mock.patch.object(agent, "_track_usage"):
            result = agent.verify_completion("utred ärendet", "sammanfattning", [], {})
        self.assertTrue(result["verified"])
        self.assertIn("exactly VERIFIED or FAILED", client.messages.create.call_args.kwargs["system"])

    def test_daglig_githubspaning_har_samma_rapportformat_i_bada_prompterna(self):
        goal = "[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] Gå igenom GitHub"
        client = mock.Mock()
        client.messages.create.return_value = SimpleNamespace(content=[
            SimpleNamespace(type="text", text="VERIFIED")])
        with mock.patch.object(agent, "_model_client", return_value=client), \
             mock.patch.object(agent, "_track_usage"):
            agent.ask_agent(goal, [], {})
            producer = client.messages.create.call_args.kwargs["system"]
            self.assertIn("zeus_formaga | source URL", producer[-1]["text"])
            for report in (
                "zeus_formaga | https://github.com/a/b | En snabbare metod för rapporter.",
                "Inga idéer. GitHub Trending granskades. Inga belägg för efterfrågan.",
            ):
                with self.subTest(report=report):
                    agent.verify_completion(goal, report, [], {})
                    request = client.messages.create.call_args.kwargs
                    self.assertIn(producer[-1]["text"], request["system"])
                    self.assertIn("must be supported by recorded evidence", request["system"])
                    self.assertIn(report, request["messages"][0]["content"])

            agent.verify_completion("[TEXTLÄGE] [IDÉBEVAKNING] Leta idéer", "rapport", [], {})
            self.assertNotIn("Inga idéer", client.messages.create.call_args.kwargs["system"])


if __name__ == "__main__":
    unittest.main()
