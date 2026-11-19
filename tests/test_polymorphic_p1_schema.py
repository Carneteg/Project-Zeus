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
            "schema-registry.smoke.ts",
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

    def test_structure_rejects_null_array_members(self) -> None:
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn("must be an object", reg)
        self.assertIn("validateArrayItems", reg)

    def test_structure_enforces_metadata_enums(self) -> None:
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn("DOMAIN_SET", reg)
        self.assertIn("THEME_SET", reg)
        self.assertIn("Unsupported metadata.domain", reg)
        self.assertIn("Unsupported metadata.activeTheme", reg)
        js = (SCHEMA / "dna-workspace.schema.ts").read_text(encoding="utf-8")
        self.assertIn("DNA_DOMAIN_ENUM", js)
        self.assertIn("DNA_THEME_ENUM", js)
        self.assertIn('"Booking"', js)
        self.assertIn('"Nordic_Light"', js)

    def test_schema_defines_nested_required_fields(self) -> None:
        js = (SCHEMA / "dna-workspace.schema.ts").read_text(encoding="utf-8")
        self.assertIn('required: ["id", "name", "capabilities"]', js)
        self.assertIn('required: ["id", "name", "properties"]', js)
        self.assertIn('required: ["id", "properties"]', js)
        self.assertIn("ENTITY_PROPERTY", js)
        self.assertIn("SEED_RECORD", js)

    def test_structure_validates_seed_records_and_property_types(self) -> None:
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn("PROPERTY_TYPE_SET", reg)
        self.assertIn("Unsupported property type", reg)
        self.assertIn('requireObject(item, "properties"', reg)
        self.assertIn("seedData.", reg)

    def test_smoke_covers_qodo_cases(self) -> None:
        smoke = (SCHEMA / "schema-registry.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("entities: [null]", smoke)
        self.assertIn("roles: [{}]", smoke)
        self.assertIn("NotAType", smoke)
        self.assertIn("NotADomain", smoke)
        self.assertIn("NotATheme", smoke)
        self.assertIn("seedData:", smoke)
        self.assertIn("transitions: [null]", smoke)
        self.assertIn("guards: [null]", smoke)
        self.assertIn("projections: [null]", smoke)

    def test_nested_transition_and_expression_shapes(self) -> None:
        js = (SCHEMA / "dna-workspace.schema.ts").read_text(encoding="utf-8")
        self.assertIn("TRANSITION_ITEM", js)
        self.assertIn("EXPRESSION_ITEM", js)
        self.assertIn("PROJECTION_ITEM", js)
        self.assertIn(
            'required: ["id", "from", "to", "allowedRoles", "guards"]', js
        )
        reg = (SCHEMA / "schema-registry.ts").read_text(encoding="utf-8")
        self.assertIn('requireArray(tr, "allowedRoles"', reg)
        self.assertIn('requireArray(tr, "guards"', reg)
        self.assertIn('requireString(g, "kind"', reg)
        self.assertIn('requireString(p, "type"', reg)
        smoke = (SCHEMA / "schema-registry.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("transitions without guards key", smoke)


if __name__ == "__main__":
    unittest.main()
