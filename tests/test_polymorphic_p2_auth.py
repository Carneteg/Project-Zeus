"""P2 Auth artefacts under docs/projekt/polymorphic/src/auth/."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUTH = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "auth"
SCHEMA = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "schema"
README = ROOT / "docs" / "projekt" / "polymorphic" / "README.md"
CLAUDE = ROOT / "docs" / "projekt" / "polymorphic" / "CLAUDE.md"


class PolymorphicP2Auth(unittest.TestCase):
    def test_required_files_exist(self) -> None:
        for name in (
            "principal.ts",
            "capabilities.ts",
            "data-policy-evaluator.ts",
            "audit.ts",
            "persona.ts",
            "authz.ts",
            "index.ts",
            "auth.smoke.ts",
        ):
            self.assertTrue((AUTH / name).is_file(), name)

    def test_exports_surface(self) -> None:
        index = (AUTH / "index.ts").read_text(encoding="utf-8")
        for mod in (
            "principal",
            "capabilities",
            "data-policy-evaluator",
            "audit",
            "persona",
            "authz",
        ):
            self.assertIn(f'from "./{mod}"', index)

    def test_principal_enforces_tenant_and_membership(self) -> None:
        src = (AUTH / "principal.ts").read_text(encoding="utf-8")
        self.assertIn("TENANT_MISMATCH", src)
        self.assertIn("WORKSPACE_NOT_MEMBER", src)
        self.assertIn("streamGeneration", src)
        self.assertIn("membershipFor", src)
        self.assertIn("Array.isArray(principal.memberships)", src)
        self.assertIn("membershipShapeOk", src)
        self.assertIn("subjectNodeIds", src)

    def test_capabilities_match_dna_schema(self) -> None:
        caps = (AUTH / "capabilities.ts").read_text(encoding="utf-8")
        dna = (SCHEMA / "dna-schema.ts").read_text(encoding="utf-8")
        for name in (
            "dna:read",
            "node:read",
            "property:read",
            "audit:read",
            "demo:persona_switch",
            "xray:read",
            "snapshot:export",
        ):
            self.assertIn(f'"{name}"', caps)
            self.assertIn(f'"{name}"', dna)
        self.assertIn("resolveCapabilities", caps)
        self.assertIn("requireCapabilities", caps)

    def test_data_policy_default_deny(self) -> None:
        src = (AUTH / "data-policy-evaluator.ts").read_text(encoding="utf-8")
        self.assertIn("default deny", src.lower())
        self.assertIn("authorizeNodeRead", src)
        self.assertIn("authorizePropertyRead", src)
        self.assertIn("authorizeEdgeRead", src)
        self.assertIn("RELATION_REQUIRED", src)
        self.assertIn("POLICY_DENIED", src)
        self.assertIn('visibility === "relation"', src)
        self.assertIn("fromNode.entityId !== edge.fromEntityId", src)
        self.assertIn("toNode.entityId !== edge.toEntityId", src)
        self.assertIn("workspaceWideRead", src)
        self.assertIn("filterRelationsForPrincipal", src)
        self.assertIn("subjectNodeIds.has(f.fromNodeId)", src)
        # baseline grants always required
        self.assertIn('Missing capability: node:read', src)
        self.assertIn('Missing capability: property:read', src)

    def test_audit_append_only_and_redaction(self) -> None:
        src = (AUTH / "audit.ts").read_text(encoding="utf-8")
        self.assertIn("AppendOnlyAuditLog", src)
        self.assertIn("append-only", src.lower())
        self.assertIn("audit:read", src)
        self.assertIn("DETAIL_ALLOWLIST", src)
        self.assertIn("rolesByWorkspace", src)
        self.assertIn("membershipFor", src)
        self.assertRegex(src, re.compile(r"delete\([^)]*\):\s*never"))
        self.assertRegex(src, re.compile(r"clear\(\):\s*never"))

    def test_persona_switch_at23(self) -> None:
        src = (AUTH / "persona.ts").read_text(encoding="utf-8")
        self.assertIn("switchPersona", src)
        self.assertIn("demo:persona_switch", src)
        self.assertIn("streamGeneration", src)
        self.assertIn("closeStreams", src)
        self.assertIn("clearClientCache", src)
        self.assertIn("acceptStreamGeneration", src)
        self.assertIn("STALE_STREAM_GENERATION", src)
        self.assertIn("Number.isSafeInteger", src)

    def test_authz_gate_wires_policy(self) -> None:
        src = (AUTH / "authz.ts").read_text(encoding="utf-8")
        self.assertIn("resolveSession", src)
        self.assertIn("authorizeAndFilterNodes", src)
        self.assertIn("authorizeWorkspaceOperation", src)
        self.assertIn("membershipFor", src)
        self.assertIn("resolveCapabilities", src)
        self.assertIn("filterRelationsForPrincipal", src)
        self.assertIn("workspaceWideRead", src)
        self.assertIn('caps.has("dna:read")', src)

    def test_smoke_covers_acceptance_tests(self) -> None:
        smoke = (AUTH / "auth.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("AT-22", smoke)
        self.assertIn("AT-23", smoke)
        self.assertIn("AT-24", smoke)
        self.assertIn("Kund B", smoke)
        self.assertIn("TENANT_MISMATCH", smoke)
        self.assertIn("switchPersona", smoke)
        self.assertIn("AppendOnlyAuditLog", smoke)
        self.assertIn("prop_secret_note", smoke)
        self.assertIn("entity mismatch", smoke)
        self.assertIn("Number.NaN", smoke)
        self.assertIn("null memberships", smoke)
        self.assertIn("Relation isolation", smoke)
        self.assertIn("foreign edge must not grant", smoke)
        self.assertIn("workspaceWideRead", smoke)
        self.assertIn("POSITIVE_INFINITY", smoke)

    def test_readme_and_claude_point_to_p2(self) -> None:
        readme = README.read_text(encoding="utf-8")
        self.assertIn("src/auth/", readme)
        self.assertIn("P2", readme)
        claude = CLAUDE.read_text(encoding="utf-8")
        self.assertIn("src/auth/", claude)
        self.assertIn("DataPolicy", claude)


if __name__ == "__main__":
    unittest.main()
