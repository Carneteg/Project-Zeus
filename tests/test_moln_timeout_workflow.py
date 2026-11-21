"""343 L1: GitHub-jobbets timeout i zeus-project-build får inte överstiga Zeus tidsgräns.

Zeus (207): zeus_moln_order_timeout_min = max(30, tid_tak(godkand_min) + 15),
tid_tak högst 200 → Zeus max 215. En hängd körning med timeout-minutes: 240
kunde kosta ~15,84 kr (PR #988). Jobbet ska läsa timeout_min från dispatch-indata
och ha ett fast övre tak på 215.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WF = ROOT / ".github" / "workflows" / "zeus-project-build.yml"
ZEUS_MOLN_TIMEOUT_MAX = 215  # tid_tak 200 + 15 CI/granskning


class MolnTimeoutWorkflow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.src = WF.read_text(encoding="utf-8")

    def test_timeout_indata_finns_med_tak_215(self):
        self.assertIn("timeout_min:", self.src)
        self.assertRegex(
            self.src,
            r"(?m)^\s*default:\s*215\s*$",
            msg="default ska vara Zeus max 215 tills dispatch skickar orderns timeout",
        )
        self.assertIn("inputs.timeout_min", self.src)
        self.assertIn(str(ZEUS_MOLN_TIMEOUT_MAX), self.src)

    def test_ingen_fast_240(self):
        self.assertNotRegex(
            self.src,
            r"(?m)^\s*timeout-minutes:\s*240\s*$",
            msg="fast 240 överstiger Zeus tidsgräns (343 L1)",
        )
        # NumberToken: fromJSON kring inputs.timeout_min (inte rå strängoperand).
        self.assertRegex(
            self.src,
            r"(?m)^\s*timeout-minutes:\s*\$\{\{\s*fromJSON\(\s*inputs\.timeout_min\s*\)",
        )
        self.assertGreaterEqual(
            self.src.count("fromJSON(inputs.timeout_min)"),
            3,
            msg="jämförelser och slutoperand ska använda fromJSON",
        )

    def test_validering_avvisar_over_tak(self):
        # Kräv jämförelsen mot TARGET_TIMEOUT_MIN (inte bara en ensam 215 i kommentaren).
        self.assertRegex(self.src, r"TARGET_TIMEOUT_MIN\s*>\s*215")


if __name__ == "__main__":
    unittest.main()
