"""Offlinekontrakt för den schemalagda arbetslägessynken."""
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "zeus-arbetslage-synk.yml"


class ArbetslageWorkflow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = WORKFLOW.read_text(encoding="utf-8")
        cls.header, cls.jobs = cls.text.split("jobs:", 1)

    def test_only_default_branch_can_run_the_hourly_sync(self):
        self.assertNotIn("workflow_dispatch:", self.header)
        self.assertIn("schedule:", self.header)
        self.assertRegex(self.header, r"cron: ['\"]7 \* \* \* \*['\"]")
        # Forkvakten (2026-12-09) nämner pull_request_target i if-villkoret; workflowen har ingen sådan trigger.
        self.assertNotIn("pull_request_target", self.header)
        self.assertNotIn("\n  pull_request:", self.header)
        self.assertIn(
            "\n  push:\n"
            "    branches:\n"
            "      - main\n"
            "    paths:\n"
            "      - '.github/workflows/zeus-arbetslage-synk.yml'\n",
            self.header,
        )
        self.assertIn("if: >-\n      github.ref == 'refs/heads/main'\n", self.jobs)
        self.assertIn("github.event.workflow_run.head_repository.full_name == github.repository", self.jobs)

    def test_the_sync_follows_ci_and_the_decision_queue(self):
        # Actions-kostnad punkt 6 (Tobias ja 2026-11-17): synken följer Kontrakt; beslutskön synkar själv i sitt
        # jobb synk när den har mergat något, i stället för att starta den här workflowen efter varje körning.
        self.assertIn("\n  workflow_run:\n"
                      "    workflows: ['Kontrakt']\n"
                      "    types: [completed]\n", self.header)
        names = {p.name: re.search(r"^name: (.+)$", p.read_text(encoding="utf-8"), re.M).group(1)
                 for p in (ROOT / ".github" / "workflows").glob("*.yml")}
        self.assertIn("Kontrakt", names.values())
        agarbeslut = (ROOT / ".github" / "workflows" / "zeus-agarbeslut.yml").read_text(encoding="utf-8")
        synk = agarbeslut.split("\n  synk:\n", 1)[1]
        self.assertIn("needs.verkstall.outputs.mergad == 'true'", synk)
        self.assertIn("group: zeus-arbetslage-synk", synk)
        self.assertIn("run: python3 scripts/arbetslage_synk.py", synk)
        self.assertNotIn("--torr", synk)

    def test_permissions_and_credentials_are_minimal(self):
        permissions = self.header.split("permissions:", 1)[1].split("concurrency:", 1)[0]
        self.assertEqual(
            {line.strip() for line in permissions.splitlines() if line.strip()},
            {"contents: read", "pull-requests: read", "checks: read", "actions: read"},
        )
        self.assertEqual(self.text.count("SUPABASE_SERVICE_ROLE_KEY"), 2)
        self.assertIn("GITHUB_TOKEN: ${{ github.token }}", self.jobs)
        self.assertIn("environment: zeus-cloud", self.jobs)
        self.assertLess(self.jobs.index("actions/setup-python@"),
                        self.jobs.index("SUPABASE_SERVICE_ROLE_KEY:"))

    def test_checkout_is_pinned_and_does_not_persist_credentials(self):
        actions = re.findall(r"uses: ([^\s]+)", self.text)
        self.assertEqual(len(actions), 2)
        self.assertTrue(all(re.fullmatch(r"actions/[a-z-]+@[0-9a-f]{40}", action)
                            for action in actions))
        self.assertEqual(self.text.count("actions/checkout@"),
                         self.text.count("persist-credentials: false"))
        self.assertIn("ref: ${{ github.sha }}", self.jobs)

    def test_sync_is_serial_fail_closed_and_bounded(self):
        self.assertIn("group: zeus-arbetslage-synk", self.header)
        self.assertIn("cancel-in-progress: false", self.header)
        self.assertIn("timeout-minutes: 5", self.jobs)
        self.assertIn("run: python3 scripts/arbetslage_synk.py", self.jobs)
        self.assertNotIn("--torr", self.jobs)


if __name__ == "__main__":
    unittest.main()
