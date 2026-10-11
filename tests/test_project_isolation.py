"""Zeus must only ever talk to the Zeus Supabase project.

The owner's Supabase account holds several unrelated projects and a single
connector can reach all of them, with nothing but an id to tell them apart.
These tests make a mix-up fail loudly instead of silently:

* the worker refuses any SUPABASE_URL that is not the Zeus project;
* every Supabase project reference ANYWHERE in the repo is the Zeus one —
  the test never names another project, so it imports no outside context.
"""
import pathlib
import re
import subprocess
import sys
import types
import unittest
import importlib.util
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
ZEUS_REF = "zxxxmxrhvhxpvgqebqhb"


def _load_worker():
    for name in ("supabase", "anthropic", "browser_controller"):
        if name not in sys.modules:
            m = types.ModuleType(name)
            if name == "supabase":
                m.create_client = lambda *a, **k: None
            if name == "anthropic":
                m.Anthropic = lambda *a, **k: types.SimpleNamespace(messages=None)
            sys.modules[name] = m
    sys.path.insert(0, str(REPO))
    spec = importlib.util.spec_from_file_location("w_iso", REPO / "worker_v1_2.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["w_iso"] = mod
    spec.loader.exec_module(mod)
    return mod


class WorkerRefusesTheWrongProject(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.worker = _load_worker()

    def test_zeus_url_is_accepted(self):
        self.assertTrue(self.worker.check_project_ref(
            f"https://{ZEUS_REF}.supabase.co"))

    def test_any_other_project_is_refused(self):
        for url in ("https://aaaaaaaaaaaaaaaaaaaa.supabase.co",
                    "https://zxxxmxrhvhxpvgqebqhc.supabase.co",   # one char off
                    f"https://evil.example/{ZEUS_REF}",             # id only in path
                    "", None):
            self.assertFalse(self.worker.check_project_ref(url), url)

    def test_get_client_exits_before_connecting(self):
        import os
        old = {k: os.environ.get(k) for k in
               ("SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "ANTHROPIC_API_KEY")}
        os.environ["SUPABASE_URL"] = "https://bbbbbbbbbbbbbbbbbbbb.supabase.co"
        os.environ["SUPABASE_SERVICE_ROLE_KEY"] = "x" * 40
        os.environ["ANTHROPIC_API_KEY"] = "x" * 20
        called = []
        self.worker.create_client = lambda *a, **k: called.append(1)
        try:
            with self.assertRaises(SystemExit):
                self.worker.get_client()
            self.assertEqual(called, [], "must not connect to the wrong project")
        finally:
            for k, v in old.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v


class RepoMentionsOnlyTheZeusProject(unittest.TestCase):
    def test_every_supabase_project_reference_is_zeus(self):
        files = subprocess.run(
            ["git", "ls-files"], cwd=REPO, capture_output=True, text=True
        ).stdout.splitlines()
        pattern = re.compile(r"\b([a-z0-9]{20})\.supabase\.co\b")
        offenders = []
        for rel in files:
            path = REPO / rel
            if not path.is_file() or path.suffix in (".pptx", ".png", ".jpg"):
                continue
            if path == pathlib.Path(__file__).resolve():
                continue  # this file holds deliberately foreign refs as fixtures
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for ref in pattern.findall(text):
                if ref != ZEUS_REF:
                    offenders.append(f"{rel}: {ref}")
        self.assertEqual(offenders, [], "foreign Supabase project in repo")


if __name__ == "__main__":
    unittest.main()
