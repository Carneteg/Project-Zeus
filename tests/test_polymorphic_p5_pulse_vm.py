"""P5 Expression VM + Pulse Orchestrator."""

from __future__ import annotations

import unittest
from pathlib import Path

RS = Path(__file__).resolve().parents[1] / "docs" / "projekt" / "polymorphic" / "src" / "runtime-server"


class PolymorphicP5(unittest.TestCase):
    def test_files(self) -> None:
        for n in (
            "expression-vm.ts",
            "pulse-orchestrator.ts",
            "pulse.smoke.ts",
            "state-machine.ts",
            "state-machine.smoke.ts",
        ):
            self.assertTrue((RS / n).is_file(), n)

    def test_markers(self) -> None:
        vm = (RS / "expression-vm.ts").read_text(encoding="utf-8")
        self.assertIn("AT-06", vm)
        self.assertIn("UNKNOWN", vm)
        orch = (RS / "pulse-orchestrator.ts").read_text(encoding="utf-8")
        self.assertIn("MAX_CASCADE_DEPTH", orch)
        self.assertIn("AT-20", orch)
        self.assertIn("AT-21", orch)
        smoke = (RS / "pulse.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("PULSE_BUDGET_EXCEEDED", smoke)


if __name__ == "__main__":
    unittest.main()
