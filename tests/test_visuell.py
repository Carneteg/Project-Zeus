"""101: visuell granskning av projektsajten före publicering, desktop och
mobil, med laddnings-, tom-, fel- och rolläge. En fungerande och flera
avsiktligt trasiga sajter körs i Chromium när Playwright finns; reglerna
prövas också utan webbläsare."""
import hashlib
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker = base.worker
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import granskning  # noqa: E402
import visuell  # noqa: E402

VIEWPORT = '<meta name="viewport" content="width=device-width, initial-scale=1">'
BRA = ('<!doctype html><html lang="sv"><head>' + VIEWPORT + '<title>Frisör</title>'
       '<style>body{font:16px sans-serif;margin:0;padding:16px}a.kop{display:inline-block;padding:12px 20px}</style></head>'
       '<body><main><h1>Boka tid hos frisören</h1><p>Enkel bokning för svenska frisörer, utan krångel.</p>'
       '<a class="kop" href="https://buy.stripe.com/test_1">Köp för 99 kr</a></main></body></html>')
FYRA = ('<!doctype html><html lang="sv"><head>' + VIEWPORT + '<title>Hittades inte</title></head>'
        '<body><main><h1>Sidan finns inte</h1><p>Tillbaka till <a href="/" style="display:inline-block;padding:12px">startsidan</a>.</p>'
        '</main></body></html>')
TRASIG = ('<!doctype html><html lang="sv"><head>' + VIEWPORT + '<title>Trasig</title>'
          '<style>.bred{width:1200px}@media (max-width:600px){a.kop{display:none}}</style></head>'
          '<body><div class="bred"><h1>Hej {{ namn }}</h1><p>Pris: undefined kr för hela året.</p><img src="saknas.png" alt="x">'
          '<a class="kop" href="https://buy.stripe.com/test_1">Köp</a><input type="password" aria-label="Lösenord"></div></body></html>')
BARA_JS = ('<!doctype html><html lang="sv"><head>' + VIEWPORT + '<title>Bara JS</title></head><body><div id="app"></div>'
           '<script>document.getElementById("app").innerHTML = "<h1>Boka</h1><p>Innehållet finns bara med JavaScript.</p>"</script>'
           '</body></html>')
UTAN_VIEWPORT = BRA.replace(VIEWPORT, "")


def webblasare_finns():
    try:
        from playwright.sync_api import sync_playwright
        with sync_playwright() as pw:
            pw.chromium.launch(headless=True).close()
        return True
    except Exception:
        return False


WEBBLASARE = webblasare_finns()


class Regler(unittest.TestCase):
    """bedom() utan webbläsare: vad som stoppar och vad som varnar."""
    BRA_MATNING = {"bredd": 390, "skarm": 390, "text": 120, "viewport": True, "rubrik": True, "bilder": [],
                   "kop": 1, "kop_syns": 1, "sma_ytor": 0, "liten_text": 0, "rester": [], "platshallare": False,
                   "laddar": 0, "losenord": 0, "persondata": 0}

    def test_a_good_page_has_neither_errors_nor_warnings(self):
        self.assertEqual(visuell.bedom("index.html", "mobil", self.BRA_MATNING), ([], []))

    def test_each_hard_error_stops(self):
        fall = {"viewport": False, "bredd": 900, "bilder": ["a.png"], "kop_syns": 0, "text": 3,
                "rester": ["{{"], "losenord": 1}
        for nyckel, varde in fall.items():
            fel, _ = visuell.bedom("index.html", "mobil", {**self.BRA_MATNING, nyckel: varde})
            self.assertEqual(len(fel), 1, nyckel)

    def test_soft_findings_only_warn(self):
        for nyckel, varde in {"rubrik": False, "sma_ytor": 3, "liten_text": 2, "laddar": 1, "platshallare": True}.items():
            fel, varn = visuell.bedom("index.html", "mobil", {**self.BRA_MATNING, nyckel: varde})
            self.assertEqual((fel, len(varn)), ([], 1), nyckel)
        fel, varn = visuell.bedom("index.html", "desktop", {**self.BRA_MATNING, "persondata": 2, "viewport": False})
        self.assertEqual((fel, len(varn)), ([], 1))

    def test_without_playwright_nothing_is_published(self):
        with tempfile.TemporaryDirectory() as t:
            (Path(t) / "index.html").write_text(BRA, encoding="utf-8")

            def saknas():
                raise RuntimeError("ingen Chromium")
            res = visuell.granska(t, Path(t) / "ut", playwright_factory=saknas)
        self.assertFalse(res["ok"])
        self.assertIn("avbröts", res["fel"][0])


@unittest.skipUnless(WEBBLASARE, "Playwright eller Chromium saknas i testmiljön")
class IWebblasaren(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.rot = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def sajt(self, **sidor):
        mapp = self.rot / "sajt"
        mapp.mkdir()
        for namn, html in sidor.items():
            (mapp / (namn.replace("_", "") + ".html")).write_text(html, encoding="utf-8")
        return visuell.granska(mapp, self.rot / "ut")

    def test_a_working_site_passes_with_versioned_screenshots_in_both_views(self):
        res = self.sajt(index=BRA, _404=FYRA)
        self.assertTrue(res["ok"], res["fel"])
        self.assertEqual(res["varningar"], [])
        self.assertEqual(res["tillstand"]["404"], "finns")
        self.assertGreater(res["tillstand"]["utan_js_tecken"], 20)
        self.assertEqual(sorted((s["sida"], s["vy"]) for s in res["skarmbilder"]),
                         [("404.html", "desktop"), ("404.html", "mobil"), ("index.html", "desktop"), ("index.html", "mobil")])
        for s in res["skarmbilder"]:
            data = (self.rot / "ut" / s["fil"]).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), s["sha256"])
            self.assertTrue(data.startswith(b"\x89PNG"))

    def test_a_broken_site_is_stopped_for_every_fault(self):
        res = self.sajt(index=TRASIG)
        self.assertFalse(res["ok"])
        text = "\n".join(res["fel"])
        for vantat in ("(mobil): sidan är bredare än skärmen", "(mobil): köpknappen till Stripe syns inte",
                       "bilden saknas.png laddas inte", "mallrester syns", "lösenordsfält"):
            self.assertIn(vantat, text)
        self.assertNotIn("(desktop): köpknappen", text)
        self.assertIn("404.html saknas", "\n".join(res["varningar"]))

    def test_a_page_that_is_empty_without_javascript_is_stopped(self):
        res = self.sajt(index=BARA_JS)
        self.assertIn("index.html: sidan är tom utan JavaScript (laddningsläget)", res["fel"])
        self.assertFalse(res["ok"])

    def test_a_page_without_a_mobile_viewport_is_stopped(self):
        res = self.sajt(index=UTAN_VIEWPORT)
        self.assertFalse(res["ok"])
        self.assertTrue(any("(mobil): saknar <meta name=\"viewport\"" in f for f in res["fel"]), res["fel"])

    def test_nothing_outside_the_site_is_fetched(self):
        res = self.sajt(index=BRA.replace("</head>", '<link rel="stylesheet" href="https://fonts.example/x.css"></head>'))
        self.assertTrue(res["ok"], res["fel"])


class Leveransen(unittest.TestCase):
    def test_a_visual_fault_stops_the_project_before_review_and_publishing(self):
        from test_granskning import FakeLev, RecordingDB
        saved = worker.rokprov.kontrollera, worker.visuell.granska, worker.publicera_projekt
        worker.rokprov.kontrollera = lambda mapp: {"ok": True, "fel": []}
        worker.visuell.granska = lambda mapp, ut: {"ok": False, "fel": ["index.html (mobil): köpknappen till Stripe syns inte"]}
        worker.publicera_projekt = lambda task_id: self.fail("publicerades")
        try:
            line = worker.leverera_projekt(RecordingDB(), "t1", FakeLev(), granskare=lambda *a, **k: self.fail("granskades"))
        finally:
            worker.rokprov.kontrollera, worker.visuell.granska, worker.publicera_projekt = saved
        self.assertIn("publicerades inte. Visuella granskningen: index.html (mobil): köpknappen", line)

    def test_a_saved_visual_step_of_the_same_commit_is_reused(self):
        class Steg:
            def __init__(self):
                self.sparade = {}
            def hamta(self, steg, indata):
                return self.sparade.get((steg, indata["sha"]))
            def spara(self, steg, indata, res):
                self.sparade[(steg, indata["sha"])] = res
        steg, anrop = Steg(), []
        lev = type("L", (), {"mapp": Path("x"), "slug": "frisor"})()
        saved = worker.visuell.granska
        worker.visuell.granska = lambda mapp, ut: anrop.append(str(ut)) or {"ok": False, "fel": ["x"]}
        try:
            a = worker.visuell_steg(steg, lev, "a" * 40)
            b = worker.visuell_steg(steg, lev, "a" * 40)
            worker.visuell_steg(steg, lev, "b" * 40)
        finally:
            worker.visuell.granska = saved
        self.assertEqual(a, b)
        self.assertEqual(len(anrop), 2)
        self.assertTrue(anrop[0].replace("\\", "/").endswith("zeus-granskningar/frisor/" + "a" * 12))
        self.assertEqual(a["commit"], "a" * 40)

    def test_the_reviewer_sees_the_visual_result_as_data(self):
        text = granskning.underlag("Bygg sajten", {"visuell": {"ok": True, "vyer": ["desktop", "mobil"],
                                                               "varningar": ["index.html (mobil): 2 tryckytor är mindre än 24 px"]}},
                                   ["frisor/index.html"], "+<h1>", False, "projekt")
        self.assertIn("röktest och visuell granskning gröna (desktop, mobil); varningar: index.html (mobil): 2 tryckytor", text)
        self.assertIn("inte körda", granskning.underlag("x", None, [], "", False, "projekt"))


if __name__ == "__main__":
    unittest.main()
