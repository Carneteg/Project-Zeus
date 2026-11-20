"""P13 fault harness + state-machine markers."""

from __future__ import annotations

import unittest
from pathlib import Path

RS = (
    Path(__file__).resolve().parents[1]
    / "docs"
    / "projekt"
    / "polymorphic"
    / "src"
    / "runtime-server"
)


class PolymorphicP13(unittest.TestCase):
    def test_files(self) -> None:
        for n in (
            "state-machine.ts",
            "state-machine.smoke.ts",
            "fault-harness.ts",
            "fault-harness.smoke.ts",
        ):
            self.assertTrue((RS / n).is_file(), n)

    def test_markers(self) -> None:
        sm = (RS / "state-machine.ts").read_text(encoding="utf-8")
        self.assertIn("AT-20", sm)
        self.assertIn("AT-21", sm)
        self.assertIn("applyStateTransition", sm)
        fault = (RS / "fault-harness.ts").read_text(encoding="utf-8")
        self.assertIn("ST-08", fault)
        self.assertIn("runFaultSuite", fault)
        self.assertIn("double_submit", fault)
        self.assertIn("stale_cursor", fault)


if __name__ == "__main__":
    unittest.main()
