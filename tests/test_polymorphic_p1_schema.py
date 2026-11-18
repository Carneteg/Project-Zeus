"""P1 Schema Registry artefacts under docs/projekt/polymorphic/src/schema/."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCHEMA = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "schema"


class PolymorphicP1Schema(unittest.TestCase):
    def test_required_files_exist(self) -> None:
        for name in (
            "dna-schema.ts",
            "semantic-compiler.ts",
            "dna-workspace.schema.ts",
            "schema-registry.ts",
            "index.ts",
        ):
            self.assertTrue((SCHEMA / name).is_file(), name)

    def test_canonical_version_locked(self) -> None:
        dna = (SCHEMA / "dna-schema.ts").read_text(encoding="utf-8")
        self.assertIn('schemaVersion: "2.0.0"', dna)
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn('CANONICAL_VERSION = "2.0.0"', reg)
        js = (SCHEMA / "dna-workspace.schema.ts").read_text(encoding="utf-8")
        self.assertIn('const: "2.0.0"', js)
        self.assertIn("dna-workspace/2.0.0", js)

    def test_registry_wires_compiler(self) -> None:
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn("SemanticCompiler.compile", reg)
        self.assertIn("validateStructure", reg)
        self.assertRegex(reg, re.compile(r"export class SchemaRegistry"))


if __name__ == "__main__":
    unittest.main()
