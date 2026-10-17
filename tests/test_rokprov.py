"""ADR-002, andra omgången: projektsajten röktestas lokalt före publicering,
och ett bygge får aldrig göra ett rött test till ett överhoppat."""
import contextlib
import importlib.util
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, FakeDB, Res = base.worker, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import rokprov  # noqa: E402

SIDA = ('<!doctype html><html><head><title>Bokning</title><link rel="stylesheet" href="s.css">'
        '<link rel="stylesheet" href="https://fonts.example/x.css"></head><body>'
        '<a href="#top">Upp</a><a href="om/">Om</a><a href="mailto:a@b.se">Mejl</a>'
        '<a href="https://buy.stripe.com/test_1">Köp</a><img src="bild%20ett.svg"></body></html>')


class Statiskt(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.mapp = Path(self.tmp.name) / "frisor"
        (self.mapp / "om").mkdir(parents=True)
        (self.mapp / "index.html").write_text(SIDA, encoding="utf-8")
        (self.mapp / "s.css").write_text("body{}", encoding="utf-8")
        (self.mapp / "bild ett.svg").write_text("<svg/>", encoding="utf-8")
        (self.mapp / "om" / "index.html").write_text('<html><head><title>Om</title></head>'
                                                     '<body><a href="../index.html">Hem</a></body></html>', encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def test_a_whole_site_has_no_static_errors(self):
        self.assertEqual(rokprov.statiska_fel(self.mapp), [])

    def test_broken_links_escapes_foreign_checkout_and_missing_title(self):
        (self.mapp / "index.html").write_text(
            '<html><head></head><body><a href="saknas.html">x</a><a href="../annat/index.html">y</a>'
            '<a href="https://evil.example/checkout">Köp</a><a href="javascript:alert(1)">z</a></body></html>', encoding="utf-8")
        fel = " | ".join(rokprov.statiska_fel(self.mapp))
        for needle in ("saknar <title>", "saknas.html pekar på en fil som inte finns", "pekar ut ur projektets mapp",
                       "går inte till Stripe", "okänt schema"):
            self.assertIn(needle, fel)

    def test_no_index_no_site(self):
        (self.mapp / "index.html").unlink()
        self.assertEqual(rokprov.statiska_fel(self.mapp), ["index.html saknas"])


class Webblasaren(Statiskt):
    def test_a_missing_browser_never_passes(self):
        class PW:
            chromium = types.SimpleNamespace(launch=lambda **k: (_ for _ in ()).throw(RuntimeError("Executable doesn't exist")))
        res = rokprov.kontrollera(self.mapp, playwright_factory=lambda: contextlib.nullcontext(PW()))
        self.assertFalse(res["ok"])
        self.assertIn("Chromium gick inte att starta", res["fel"][0])

    def test_static_errors_stop_before_the_browser(self):
        (self.mapp / "s.css").unlink()
        res = rokprov.kontrollera(self.mapp, playwright_factory=lambda: self.fail("webbläsaren startades"))
        self.assertFalse(res["ok"])

    @unittest.skipUnless(importlib.util.find_spec("playwright"), "Playwright saknas i den här testmiljön")
    def test_a_script_error_is_caught_and_outside_calls_are_blocked(self):
        res = rokprov.kontrollera(self.mapp)
        if res["fel"] and "Chromium gick inte att starta" in res["fel"][0]:
            self.skipTest("Chromium saknas i den här testmiljön")
        self.assertEqual(res, {"ok": True, "fel": []}, "anropet till fonts.example avbryts och räknas inte")
        (self.mapp / "om" / "index.html").write_text('<html><head><title>Om</title></head>'
                                                     '<body><script>throw new Error("boom")</script></body></html>', encoding="utf-8")
        res = rokprov.kontrollera(self.mapp)
        self.assertFalse(res["ok"])
        self.assertIn("om/index.html: sidfel: boom", res["fel"])


class FakeProjektLev:
    slug = "frisor"
    mapp = Path("frisor")

    def __init__(self):
        self.committed = 0

    def kontroll(self):
        return {"ok": True, "fel": []}

    def commit(self):
        self.committed += 1
        return "a" * 40, ["frisor/index.html"]


class Projektet(unittest.TestCase):
    def test_a_failed_smoke_test_stops_before_commit_review_and_push(self):
        lev = FakeProjektLev()
        saved = worker.rokprov.kontrollera
        worker.rokprov.kontrollera = lambda mapp: {"ok": False, "fel": ["index.html: sidfel: boom"]}
        try:
            line = worker.leverera_projekt(FakeDB(), "t1", lev, granskare=lambda *a, **k: self.fail("granskades"))
        finally:
            worker.rokprov.kontrollera = saved
        self.assertEqual(lev.committed, 0)
        self.assertIn("Röktestet: index.html: sidfel: boom", line)

    def test_the_project_agent_is_told_about_the_smoke_test(self):
        self.assertIn("röktestar sajten", worker.PROJEKT_RAD)


if __name__ == "__main__":
    unittest.main()
