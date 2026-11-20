"""AT-30 event stream + P6 capability register markers."""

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


class PolymorphicStreamBridge(unittest.TestCase):
    def test_files(self) -> None:
        for n in (
            "event-stream.ts",
            "event-stream.smoke.ts",
            "capability-register.ts",
            "capability-register.smoke.ts",
        ):
            self.assertTrue((RS / n).is_file(), n)

    def test_markers(self) -> None:
        stream = (RS / "event-stream.ts").read_text(encoding="utf-8")
        self.assertIn("AT-30", stream)
        self.assertIn("STALE_STREAM_GENERATION", stream)
        cap = (RS / "capability-register.ts").read_text(encoding="utf-8")
        self.assertIn("requiredCapability", cap)
        self.assertIn("MOCK_BADGE", cap)
        self.assertIn("_simulationBadge", cap)
        smoke = (RS / "capability-register.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("bridge:invoke", smoke)


if __name__ == "__main__":
    unittest.main()
