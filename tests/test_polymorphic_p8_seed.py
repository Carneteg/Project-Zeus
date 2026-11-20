"""P8 seed import."""

from __future__ import annotations

import unittest
from pathlib import Path

RS = Path(__file__).resolve().parents[1] / "docs/projekt/polymorphic/src/runtime-server"


class PolymorphicP8(unittest.TestCase):
    def test_files(self) -> None:
        self.assertTrue((RS / "seed-import.ts").is_file())
        self.assertTrue((RS / "seed-import.smoke.ts").is_file())

    def test_markers(self) -> None:
        src = (RS / "seed-import.ts").read_text(encoding="utf-8")
        self.assertIn("AT-25", src)
        self.assertIn("AT-26", src)
        self.assertIn("provenance", src)


if __name__ == "__main__":
    unittest.main()
