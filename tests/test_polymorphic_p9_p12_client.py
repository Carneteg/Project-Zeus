"""P9–P12 client artefacts under docs/projekt/polymorphic/src/client/."""

from __future__ import annotations

import unittest
from pathlib import Path

CLIENT = Path(__file__).resolve().parents[1] / "docs/projekt/polymorphic/src/client"


class PolymorphicP9P12(unittest.TestCase):
    def test_files(self) -> None:
        for name in (
            "view-model-renderer.ts",
            "intent-correction-ui.ts",
            "migration-guard-modal.ts",
            "version-scrubber.ts",
            "xray-inspector.ts",
            "persona-switcher-ui.ts",
            "client.smoke.ts",
            "index.ts",
        ):
            self.assertTrue((CLIENT / name).is_file(), name)

    def test_markers(self) -> None:
        xray = (CLIENT / "xray-inspector.ts").read_text(encoding="utf-8")
        self.assertIn("AT-27", xray)
        self.assertIn("never invent", xray)
        self.assertNotIn("1.2s", xray)
        self.assertNotIn('"0ms"', xray)
        persona = (CLIENT / "persona-switcher-ui.ts").read_text(encoding="utf-8")
        self.assertIn("AT-23", persona)
        self.assertIn("streamGeneration", persona)
        scrub = (CLIENT / "version-scrubber.ts").read_text(encoding="utf-8")
        self.assertIn("AT-28", scrub)
        self.assertIn("AT-29", scrub)
        smoke = (CLIENT / "client.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("client.smoke OK", smoke)


if __name__ == "__main__":
    unittest.main()
