"""P9 ActionDispatcher (§8.6) + HealthProbe markers."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "docs" / "projekt" / "polymorphic"
CLIENT = ROOT / "src" / "client"
RS = ROOT / "src" / "runtime-server"
DEMO = ROOT / "demo"


class PolymorphicActionHealth(unittest.TestCase):
    def test_files(self) -> None:
        for path in (
            CLIENT / "action-dispatcher.ts",
            CLIENT / "action-dispatcher.smoke.ts",
            RS / "health.ts",
            RS / "health.smoke.ts",
        ):
            self.assertTrue(path.is_file(), str(path))

    def test_action_markers(self) -> None:
        src = (CLIENT / "action-dispatcher.ts").read_text(encoding="utf-8")
        self.assertIn("IDEMPOTENCY_CONFLICT", src)
        self.assertIn("STALE_NODE_VERSION", src)
        self.assertIn("COMMITTED", src)
        self.assertIn("expectedNodeVersion", src)
        smoke = (CLIENT / "action-dispatcher.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("IDEMPOTENCY_CONFLICT", smoke)
        self.assertIn("STALE_NODE_VERSION", smoke)

    def test_health_markers(self) -> None:
        src = (RS / "health.ts").read_text(encoding="utf-8")
        self.assertIn("schema-registry", src)
        self.assertIn("intent-gateway", src)
        self.assertIn("ready", src)
        smoke = (RS / "health.smoke.ts").read_text(encoding="utf-8")
        self.assertIn("503", smoke)

    def test_demo_wired(self) -> None:
        html = (DEMO / "index.html").read_text(encoding="utf-8")
        self.assertIn("panel-action", html)
        self.assertIn("panel-health", html)
        main = (DEMO / "main.ts").read_text(encoding="utf-8")
        self.assertIn("ActionDispatcher", main)
        self.assertIn("HealthProbe", main)
        self.assertIn("node:write", main)

    def test_exports(self) -> None:
        client_idx = (CLIENT / "index.ts").read_text(encoding="utf-8")
        self.assertIn("action-dispatcher", client_idx)
        rs_idx = (RS / "index.ts").read_text(encoding="utf-8")
        self.assertIn("health", rs_idx)


if __name__ == "__main__":
    unittest.main()
