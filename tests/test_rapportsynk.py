"""Rapportsynken laddar aldrig upp hemlighetsnamn eller det Tobias beslutat
bort (elpris, 071). Filerna på datorn får finnas kvar utan att komma tillbaka."""
import os
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # noqa: E402  (stubs the desktop modules and loads the worker)

worker = base.worker


class Klient:
    def __init__(self):
        self.rader = []

    def table(self, namn):
        klient = self

        class Tabell:
            def upsert(self, rad, on_conflict=None):
                klient.rader.append(rad)
                return types.SimpleNamespace(execute=lambda: None)
        return Tabell()


class Rapportsynk(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.cwd = os.getcwd()
        os.chdir(self.tmp.name)
        mapp = Path("docs/research")
        mapp.mkdir(parents=True)
        for namn in ("elprisjamforelse-2026-10-11.md", "elprisjämförelse-2026-10-12.md", "api_key-anteckning.md",
                     "frisorer-marknad.md"):
            (mapp / namn).write_text("# x\n", encoding="utf-8")
        self.saved = worker.log_db_event
        worker.log_db_event = lambda *a, **k: None

    def tearDown(self):
        worker.log_db_event = self.saved
        os.chdir(self.cwd)
        self.tmp.cleanup()

    def test_retired_and_secret_named_reports_are_never_synced(self):
        k = Klient()
        worker.sync_reports(k, 0, None, "w1")
        self.assertEqual([r["path"] for r in k.rader], ["docs/research/frisorer-marknad.md"])


if __name__ == "__main__":
    unittest.main()
