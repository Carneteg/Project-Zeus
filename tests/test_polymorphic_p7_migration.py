"""P7 Migration Guard."""

from __future__ import annotations

import unittest
from pathlib import Path

CP = Path(__file__).resolve().parents[1] / "docs/projekt/polymorphic/src/control-plane"


class PolymorphicP7(unittest.TestCase):
    def test_files(self) -> None:
        self.assertTrue((CP / "migration-guard.ts").is_file())
        self.assertTrue((CP / "migration-guard.smoke.ts").is_file())

    def test_markers(self) -> None:
        src = (CP / "migration-guard.ts").read_text(encoding="utf-8")
        self.assertIn("AT-12", src)
        self.assertIn("AT-15", src)
        self.assertIn("MIGRATION_IN_PROGRESS", src)


if __name__ == "__main__":
    unittest.main()
