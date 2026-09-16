"""The .env loader must announce WHAT it found — names only, never values.

A silent return on a missing file made a misnamed .env.txt look exactly
like a perfect load (owner hit this 2026-09-16).
"""
import importlib.util
import io
import os
import sys
import tempfile
import types
import unittest
from contextlib import redirect_stdout
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def _load_worker():
    for name in ("supabase", "anthropic", "mss", "mss.tools", "pyautogui",
                 "pyperclip", "pywinauto", "browser_controller", "mcp_client"):
        if name not in sys.modules:
            m = types.ModuleType(name)
            if name == "supabase":
                m.create_client = lambda *a, **k: None
            if name == "anthropic":
                m.Anthropic = lambda *a, **k: types.SimpleNamespace(messages=None)
            if name == "pywinauto":
                m.Desktop = lambda *a, **k: None
            if name == "mcp_client":
                m.McpServer = object
            sys.modules[name] = m
    sys.modules.setdefault("mss", sys.modules["mss"])
    sys.modules["mss"].tools = sys.modules["mss.tools"]
    sys.path.insert(0, str(REPO))
    spec = importlib.util.spec_from_file_location("w_dotenv", REPO / "worker_v1_2.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["w_dotenv"] = mod
    spec.loader.exec_module(mod)
    return mod


class DotenvLoader(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.worker = _load_worker()

    def test_missing_file_says_so_and_names_the_path(self):
        with tempfile.TemporaryDirectory() as d:
            missing = Path(d) / ".env"
            out = io.StringIO()
            with redirect_stdout(out):
                names = self.worker.load_dotenv(missing)
            text = out.getvalue()
            self.assertEqual(names, [])
            self.assertIn("HITTADES INTE", text)
            self.assertIn(str(missing), text)
            self.assertIn(".env.txt", text)       # the actual Windows trap

    def test_reports_names_and_never_values(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / ".env"
            # BOM, CRLF, a comment, a blank line, quotes and stray spaces —
            # everything Notepad on Windows produces.
            p.write_bytes(
                "﻿SUPABASE_URL=https://example.supabase.co\r\n"
                "# en kommentar\r\n"
                "\r\n"
                'SUPABASE_SERVICE_ROLE_KEY="supersecret-value-123"\r\n'
                "  STRIPE_KEY_REFRAIM_MAIN = rk_test_hemligt  \r\n"
                .encode("utf-8")
            )
            out = io.StringIO()
            with redirect_stdout(out):
                names = self.worker.load_dotenv(p)
            text = out.getvalue()

            self.assertEqual(names, ["SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY",
                                     "STRIPE_KEY_REFRAIM_MAIN"])
            self.assertIn("Innehåller 3 rader", text)
            for name in names:
                self.assertIn(name, text)
            # the whole point: no value may ever be printed
            for secret in ("supersecret-value-123", "rk_test_hemligt",
                           "example.supabase.co"):
                self.assertNotIn(secret, text)
            # but the values must still reach the environment, unquoted
            self.assertEqual(os.environ["SUPABASE_SERVICE_ROLE_KEY"],
                             "supersecret-value-123")
            self.assertEqual(os.environ["STRIPE_KEY_REFRAIM_MAIN"],
                             "rk_test_hemligt")
            self.assertEqual(os.environ["SUPABASE_URL"],
                             "https://example.supabase.co")

    def test_empty_file_is_reported_as_empty(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / ".env"
            p.write_text("# bara kommentarer\n\n", encoding="utf-8")
            out = io.StringIO()
            with redirect_stdout(out):
                names = self.worker.load_dotenv(p)
            self.assertEqual(names, [])
            self.assertIn("inga KEY=VARDE-rader", out.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)
