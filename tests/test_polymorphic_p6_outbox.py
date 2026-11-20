"""P6 outbox + bridge."""

from __future__ import annotations

import unittest
from pathlib import Path

RS = Path(__file__).resolve().parents[1] / "docs/projekt/polymorphic/src/runtime-server"


class PolymorphicP6(unittest.TestCase):
    def test_files(self) -> None:
        self.assertTrue((RS / "outbox.ts").is_file())
        self.assertTrue((RS / "outbox.smoke.ts").is_file())

    def test_at_markers(self) -> None:
        src = (RS / "outbox.ts").read_text(encoding="utf-8")
        self.assertIn("AT-17", src)
        self.assertIn("AT-18", src)
        self.assertIn("AT-19", src)
        self.assertIn("MOCK_BADGE", src)


if __name__ == "__main__":
    unittest.main()
