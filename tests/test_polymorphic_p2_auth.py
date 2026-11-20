"""P2 auth artefacts under docs/projekt/polymorphic/src/auth/."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUTH = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "auth"
README = ROOT / "docs" / "projekt" / "polymorphic" / "README.md"


class PolymorphicP2Auth(unittest.TestCase):
    def test_required_files_exist(self) -> None:
        for name in (
            "principal.ts",
            "data-policy.ts",
            "audit.ts",
            "persona.ts",
            "index.ts",
            "auth.smoke.ts",
        ):
            self.assertTrue((AUTH / name).is_file(), name)

    def test_principal_default_deny_membership(self) -> None:
        src = (AUTH / "principal.ts").read_text(encoding="utf-8")
        self.assertIn("resolveCapabilities", src)
        self.assertIn("Default deny", src)
        self.assertIn("WorkspaceMembership", src)
        self.assertIn("personaLabel?", src)

    def test_data_policy_default_deny_and_at_cases(self) -> None:
        src = (AUTH / "data-policy.ts").read_text(encoding="utf-8")
        self.assertIn("export function authorize", src)
        self.assertIn("default deny", src)
        self.assertIn("no DataPolicy for entity", src)
        self.assertIn("tenant mismatch (AT-24)", src)
        self.assertIn("machine-bound property cannot use generic SET (AT-20)", src)
        self.assertIn('visibility === "relation"', src)
        self.assertIn("filterAuthorized", src)

    def test_audit_append_only_and_secret_refusal(self) -> None:
        src = (AUTH / "audit.ts").read_text(encoding="utf-8")
        self.assertIn("class RevisionAuditLog", src)
        self.assertIn("assertNoSecrets", src)
        self.assertIn("audit:read", src)
        self.assertIn("FORBIDDEN_KEY_RE", src)
        self.assertRegex(src, re.compile(r"records\.push\(record\)"))

    def test_persona_switch_invalidates_streams(self) -> None:
        src = (AUTH / "persona.ts").read_text(encoding="utf-8")
        self.assertIn("createPersonaSwitcher", src)
        self.assertIn("streamGeneration", src)
        self.assertIn("closeStreams", src)
        self.assertIn("clearClientCache", src)
        self.assertIn("acceptStreamGeneration", src)
        principal = (AUTH / "principal.ts").read_text(encoding="utf-8")
        self.assertIn('"Admin"', principal)
        self.assertIn('"Kund A"', principal)
        self.assertIn('"Kund B"', principal)

    def test_smoke_covers_at_22_23_24_20(self) -> None:
        smoke = (AUTH / "auth.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("missing policy must deny", smoke)
        self.assertIn("without customer edge", smoke)
        self.assertIn("Kund B without owns-edge", smoke)
        self.assertIn("cross-tenant must deny", smoke)
        self.assertIn("machine-bound property must deny", smoke)
        self.assertIn("old generation messages discarded", smoke)
        self.assertIn("secret-bearing", smoke)

    def test_readme_marks_p2_next_or_done(self) -> None:
        text = README.read_text(encoding="utf-8")
        self.assertIn("src/auth/", text)
        self.assertIn("P2", text)


if __name__ == "__main__":
    unittest.main()
