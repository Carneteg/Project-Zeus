"""N1–N4 markers: HTTP API, durable store, LLM provider, React shell, Byggkö."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "docs" / "projekt" / "polymorphic"


class PolymorphicN1N4(unittest.TestCase):
    def test_files(self) -> None:
        for rel in (
            "src/server/http-api.ts",
            "src/server/http-api.smoke.ts",
            "src/runtime-server/durable-store.ts",
            "src/runtime-server/durable-store.smoke.ts",
            "src/gateway/llm-provider.ts",
            "src/gateway/llm-provider.smoke.ts",
            "client-app/main.tsx",
            "client-app/index.html",
            "reports/G1-baseline-2026-11-20.md",
        ):
            self.assertTrue((ROOT / rel).is_file(), rel)

    def test_readme_byggko(self) -> None:
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        self.assertIn("Byggkö", readme)
        self.assertIn("fortsätter automatiskt", readme)
        self.assertIn("N1", readme)
        self.assertIn("N4", readme)

    def test_http_routes(self) -> None:
        api = (ROOT / "src/server/http-api.ts").read_text(encoding="utf-8")
        self.assertIn("/health/live", api)
        self.assertIn("/health/ready", api)
        self.assertIn("intent-sessions", api)
        self.assertIn("STALE_STORE_VERSION", api)

    def test_llm_no_db(self) -> None:
        llm = (ROOT / "src/gateway/llm-provider.ts").read_text(encoding="utf-8")
        self.assertIn("Never receives DB", llm)
        self.assertIn("MockLlmProvider", llm)
        self.assertIn("POLY_LLM_API_KEY", llm)


if __name__ == "__main__":
    unittest.main()
