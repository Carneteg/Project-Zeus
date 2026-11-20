"""P4 GraphRepository + Lens Query under docs/projekt/polymorphic/src/runtime-server/."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RS = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "runtime-server"


class PolymorphicP4GraphLens(unittest.TestCase):
    def test_files(self) -> None:
        for name in (
            "graph-repository.ts",
            "lens-query.ts",
            "runtime-server.smoke.ts",
            "index.ts",
            "state-graph-store.ts",
        ):
            self.assertTrue((RS / name).is_file(), name)

    def test_graph_cardinality_and_clone(self) -> None:
        src = (RS / "graph-repository.ts").read_text(encoding="utf-8")
        self.assertIn("CARDINALITY_VIOLATION", src)
        self.assertIn("class GraphRepository", src)

    def test_lens_at16_at30(self) -> None:
        src = (RS / "lens-query.ts").read_text(encoding="utf-8")
        self.assertIn("stale", src)
        self.assertIn("childLenses", src)
        self.assertIn("authorize", src)
        smoke = (RS / "runtime-server.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("AT-16", smoke)
        self.assertIn("AT-30", smoke)


if __name__ == "__main__":
    unittest.main()
