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

SIDA = ('<!doctype html><html lang="sv"><head><title>Bokning</title><link rel="stylesheet" href="s.css">'
        '<link rel="stylesheet" href="https://fonts.example/x.css"></head><body>'
        '<a href="#top">Upp</a><a href="om/">Om</a><a href="mailto:a@b.se">Mejl</a>'
        '<main><h1>Bokning</h1><a href="https://buy.stripe.com/test_1">Köp</a><img src="bild%20ett.svg" alt="Bild"></main></body></html>')


class Statiskt(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.mapp = Path(self.tmp.name) / "frisor"
        (self.mapp / "om").mkdir(parents=True)
        (self.mapp / "index.html").write_text(SIDA, encoding="utf-8")
        (self.mapp / "s.css").write_text("body{}", encoding="utf-8")
        (self.mapp / "bild ett.svg").write_text("<svg/>", encoding="utf-8")
        (self.mapp / "om" / "index.html").write_text('<html lang="sv"><head><title>Om</title></head>'
                                                     '<body><main><h1>Om</h1><a href="../index.html">Hem</a></main></body></html>',
                                                     encoding="utf-8")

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
        self.assertEqual((res["ok"], res["fel"]), (True, []), "anropet till fonts.example avbryts och räknas inte")
        (self.mapp / "om" / "index.html").write_text('<html lang="sv"><head><title>Om</title></head>'
                                                     '<body><script>throw new Error("boom")</script></body></html>', encoding="utf-8")
        res = rokprov.kontrollera(self.mapp)
        self.assertFalse(res["ok"])
        self.assertIn("om/index.html: sidfel: boom", res["fel"])
        # axe-core: en bild utan alt-text stoppar (critical); en sida utan h1 är en varning.
        (self.mapp / "om" / "index.html").write_text('<html lang="sv"><head><title>Om</title></head>'
                                                     '<body><main><img src="../bild%20ett.svg"></main></body></html>', encoding="utf-8")
        res = rokprov.kontrollera(self.mapp)
        self.assertFalse(res["ok"])
        self.assertTrue(any("(critical) image-alt" in f for f in res["fel"]), res)
        self.assertTrue(any("page-has-heading-one" in v for v in res["varningar"]), res)


class Axe(unittest.TestCase):
    def test_the_vendored_axe_is_unchanged_and_licensed(self):
        js, sv, fel = rokprov.axe_filer()
        self.assertIsNone(fel)
        self.assertTrue(js.startswith("/*! axe v4.14.0"))
        self.assertIn("Mozilla Public", js[:600])
        self.assertEqual(sv["lang"], "sv")
        for f in ("LICENSE", "LICENSE-3RD-PARTY.txt", "KALLA.md"):
            self.assertTrue((rokprov.AXE_DIR / f).is_file(), f)
        self.assertIn("Mozilla Public License", (rokprov.AXE_DIR / "LICENSE").read_text(encoding="utf-8"))

    def test_a_changed_or_missing_axe_never_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            kopia = Path(tmp)
            (kopia / "axe.min.js").write_text("/*! axe v4.14.0 */ ändrad", encoding="utf-8")
            (kopia / "sv.json").write_text('{"lang": "sv"}', encoding="utf-8")
            saved = rokprov.AXE_DIR
            rokprov.AXE_DIR = kopia
            try:
                self.assertIn("är ändrad", rokprov.axe_filer()[2])
                (kopia / "axe.min.js").unlink()
                self.assertIn("saknas", rokprov.axe_filer()[2])
                self.assertIn("saknas", rokprov.i_webblasare(kopia, playwright_factory=lambda: self.fail("startades"))[0])
            finally:
                rokprov.AXE_DIR = saved

    def test_critical_and_serious_stop_the_rest_warn(self):
        res = {"violations": [
            {"id": "image-alt", "impact": "critical", "help": "Bilder måste ha alternativ text", "nodes": [{"target": ["img"]}]},
            {"id": "color-contrast", "impact": "serious", "help": "Kontrast", "nodes": []},
            {"id": "region", "impact": "moderate", "help": "Landmärken", "nodes": [{"target": ["div"]}]}]}
        fel, varn = rokprov.axe_utfall("index.html", res, best_practice=False)
        self.assertEqual(len(fel), 2)
        self.assertIn("index.html: tillgänglighet (critical) image-alt: Bilder måste ha alternativ text [img]", fel)
        self.assertEqual(len(varn), 1)
        fel, varn = rokprov.axe_utfall("index.html", res, best_practice=True)
        self.assertEqual((len(fel), len(varn)), (0, 3), "best-practice stoppar aldrig")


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
        self.assertIn("WCAG 2.1 AA", worker.PROJEKT_RAD)

    def test_the_project_agent_is_asked_for_meaningful_product_tests(self):
        # #104/#105: tester i zeus_tests/<slug>/ som prövar ägarens produktkrav och faller vid ett produktfel.
        for text in ("zeus_tests/<mappens namn>/test_", "produktkrav", "Ett fel i produkten ska få testet att falla",
                     "Kör inte testerna", "Bara filer som heter test_*.py"):
            self.assertIn(text, worker.PROJEKT_RAD)

    def test_the_reviewer_sees_both_project_folders(self):
        lev = FakeProjektLev()
        lev.mappar = ("frisor", "zeus_tests/frisor")
        sett = {}

        def granskare(lev_, sha, filer, tester, mapp=None):
            sett["mapp"] = mapp
            raise RuntimeError("stopp efter granskarens anrop")
        saved = (worker.rokprov.kontrollera, worker.visuell_steg)
        worker.rokprov.kontrollera = lambda mapp: {"ok": True, "fel": []}
        worker.visuell_steg = lambda steg, lev_, sha: {"ok": True, "vyer": ["desktop", "mobil"]}
        try:
            worker.leverera_projekt(FakeDB(), "t1", lev, granskare=granskare, worker_id="w1")
        finally:
            worker.rokprov.kontrollera, worker.visuell_steg = saved
        self.assertEqual(sett["mapp"], ("frisor", "zeus_tests/frisor"))


if __name__ == "__main__":
    unittest.main()
