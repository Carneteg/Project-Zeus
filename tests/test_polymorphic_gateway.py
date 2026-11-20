"""Intent gateway markers (AT-02 / LLM_UNAVAILABLE)."""

from __future__ import annotations

import unittest
from pathlib import Path

GW = (
    Path(__file__).resolve().parents[1]
    / "docs"
    / "projekt"
    / "polymorphic"
    / "src"
    / "gateway"
)
DEMO = (
    Path(__file__).resolve().parents[1]
    / "docs"
    / "projekt"
    / "polymorphic"
    / "demo"
)


class PolymorphicGateway(unittest.TestCase):
    def test_files(self) -> None:
        self.assertTrue((GW / "intent-gateway.ts").is_file())
        self.assertTrue((GW / "intent-gateway.smoke.ts").is_file())

    def test_markers(self) -> None:
        text = (GW / "intent-gateway.ts").read_text(encoding="utf-8")
        self.assertIn("AT-02", text)
        self.assertIn("LLM_UNAVAILABLE", text)
        self.assertIn("IntentGateway", text)

    def test_no_admin_escalation_in_switch(self) -> None:
        host = (DEMO / "lab-host.ts").read_text(encoding="utf-8")
        self.assertIn("Never substitutes another bundled principal", host)
        self.assertNotIn("adminSeatPrincipal()", host)
        self.assertIn("bootstrapSampleSession", host)


if __name__ == "__main__":
    unittest.main()
