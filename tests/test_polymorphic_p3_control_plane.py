"""P3 control-plane artefacts under docs/projekt/polymorphic/src/control-plane/."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CP = ROOT / "docs" / "projekt" / "polymorphic" / "src" / "control-plane"
README = ROOT / "docs" / "projekt" / "polymorphic" / "README.md"


class PolymorphicP3ControlPlane(unittest.TestCase):
    def test_required_files_exist(self) -> None:
        for name in (
            "patch-control-plane.ts",
            "proposal.ts",
            "revision-store.ts",
            "index.ts",
            "control-plane.smoke.ts",
        ):
            self.assertTrue((CP / name).is_file(), name)

    def test_proposal_gatekeeper_at03(self) -> None:
        src = (CP / "proposal.ts").read_text(encoding="utf-8")
        self.assertIn("CLARIFYING", src)
        self.assertIn("PROPOSED", src)
        self.assertIn("IntentGatekeeper", src)
        self.assertIn("isAmbiguousIntent", src)
        self.assertIn("assertNotCommitable", src)

    def test_patch_plane_cas_and_idempotency(self) -> None:
        src = (CP / "patch-control-plane.ts").read_text(encoding="utf-8")
        self.assertIn("STALE_BASE_REVISION", src)
        self.assertIn("IDEMPOTENCY_CONFLICT", src)
        self.assertIn("impactToken", src)
        self.assertIn("structuredClone(op.value)", src)
        self.assertIn("tmp_", src)

    def test_revision_store(self) -> None:
        src = (CP / "revision-store.ts").read_text(encoding="utf-8")
        self.assertIn("class RevisionStore", src)
        self.assertIn("contentHash", src)
        self.assertIn("parentRevision", src)

    def test_smoke_covers_at_03_08_11(self) -> None:
        smoke = (CP / "control-plane.smoke.ts").read_text(encoding="utf-8")
        for needle in (
            "AT-03",
            "AT-08",
            "AT-09",
            "AT-10",
            "AT-11",
            "STALE_BASE_REVISION",
            "IDEMPOTENCY_CONFLICT",
            "tmp_booking",
        ):
            self.assertIn(needle, smoke)

    def test_readme_mentions_p3(self) -> None:
        text = README.read_text(encoding="utf-8")
        self.assertIn("P3", text)
        self.assertIn("control-plane", text)


if __name__ == "__main__":
    unittest.main()
