"""Runs the dashboard render test (tests/test_dashboard.mjs) under Node.

The dashboard logic lives in both admin pages — the Kommandobrygga in Sites
(sites-admin/index.html, the owner's place for decisions) and the Vercel
admin (admin/index.html) — and each is exercised as the browser runs it — extracted verbatim, given stub data and a fake DOM.
Skipped where Node is unavailable so the Python suite still passes.
"""
import shutil
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SCRIPT = Path(__file__).with_name("test_dashboard.mjs")
ADMIN_PAGES = ("sites-admin/index.html", "admin/index.html")


class DashboardRender(unittest.TestCase):
    @unittest.skipUnless(shutil.which("node"), "Node saknas på den här maskinen")
    def test_dashboard_renders_stub_data(self):
        for page in ADMIN_PAGES:
            with self.subTest(page=page):
                proc = subprocess.run(
                    ["node", str(SCRIPT), page], cwd=str(REPO),
                    capture_output=True, text=True, timeout=60,
                )
                self.assertEqual(proc.returncode, 0,
                                 msg=(page + "\n" + proc.stdout + proc.stderr)[-3000:])
                self.assertIn("OK", proc.stdout)


if __name__ == "__main__":
    unittest.main()
