"""Steg 3-tester: skribent, granskare och sidbyggare, med en låtsas-Claude.

Ingen riktig API-trafik. Varje väg genom granskningen prövas: godkänd
AI-text, AI-text med siffror, okänd platshållare, domaren säger nej,
API:t svarar inte, och en mall som smugglar in en siffra.
"""
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import review      # noqa: E402
import run         # noqa: E402
import sidbyggare  # noqa: E402
import writer      # noqa: E402

FIX = HERE / "fixtures"


def real_facts():
    out = Path(tempfile.mkdtemp()) / "facts.json"
    assert run.main(["--fixtures", str(FIX), "--out", str(out), "--zones", "SE1,SE3",
                     "--date", "2026-10-11", "--days", "0"]) == 0
    return json.loads(out.read_text(encoding="utf-8"))


GOOD = {
    "ingress": "Snittpriset i dag, {spot.ZZ.idag.datum_text}, är {spot.ZZ.idag.snitt}.",
    "analys": ("Under dagen varierar priset mellan {spot.ZZ.idag.lagst} och {spot.ZZ.idag.hogst}. "
               "Dagens snitt är {spot.ZZ.idag_mot_1d.riktning} än periodens snitt på "
               "{spot.ZZ.snitt_1d}."),
    "tips": "Den billigaste timmen i dag är {spot.ZZ.idag.billigaste_timme}.",
}


def good(zone):
    return {k: v.replace("ZZ", zone) for k, v in GOOD.items()}


def reply(obj, stop="end_turn"):
    return SimpleNamespace(stop_reason=stop,
                           content=[SimpleNamespace(type="text", text=json.dumps(obj))],
                           usage=SimpleNamespace(input_tokens=100, output_tokens=40))


class FakeClient:
    """Svarar som skribent eller domare beroende på systemprompten."""
    def __init__(self, write=None, verdict=None, fail=False):
        self.write, self.verdict, self.fail = write, verdict, fail
        self.calls = []
        self.messages = self

    def create(self, **kw):
        self.calls.append(kw)
        if self.fail:
            raise ConnectionError("nere")
        if kw["system"] == writer.SYSTEM:
            zone = kw["messages"][0]["content"].split()[1]
            return reply(self.write(zone) if callable(self.write) else self.write)
        return reply(self.verdict or {"godkand": True, "problem": []})


class Kodgranskaren(unittest.TestCase):
    keys = set()

    @classmethod
    def setUpClass(cls):
        cls.facts = real_facts()["facts"]
        cls.keys = set(sidbyggare.writer_facts(cls.facts, "SE3"))

    def test_good_text_passes(self):
        self.assertEqual(review.check_sections(good("SE3"), self.keys), [])

    def test_rejections(self):
        cases = {
            "siffra": dict(good("SE3"), tips="Elen är billig kring klockan tre, ca 30 öre."),
            "räkneord": dict(good("SE3"), tips="Priset är dubbelt så högt som igår på kvällen."),
            "okänd": dict(good("SE3"), tips="Den billigaste timmen är {spot.SE3.idag.okand}."),
            "fel område": dict(good("SE3"), tips="Den billigaste timmen är {spot.SE1.idag.billigaste_timme}."),
            "löfte": dict(good("SE3"), tips="Du kommer garanterat att spara på att vänta till natten."),
            "billigaste dagen": dict(good("SE3"), tips="Det här är veckans billigaste dag att tvätta på."),
            "länk": dict(good("SE3"), tips="Läs mer på www.exempel.se om elpriser och timmar."),
            "saknas": {"ingress": "x" * 50, "analys": "y" * 100},
        }
        for name, sections in cases.items():
            self.assertTrue(review.check_sections(sections, self.keys), name)

    def test_fallback_text_always_passes(self):
        facts = real_facts()["facts"]
        for zone in ("SE1", "SE3"):
            keys = set(sidbyggare.writer_facts(facts, zone))
            self.assertEqual(review.check_sections(writer.fallback_sections(facts, zone), keys), [])

    def test_page_check_finds_unsourced_digit_and_foreign_link(self):
        facts = self.facts
        html = sidbyggare.zone_page(facts, "SE3", writer.fallback_sections(facts, "SE3"))
        used = [v["display"] for v in writer.page_facts(facts, "SE3").values()]
        ok = review.check_page(html, used, sidbyggare.CONSTANTS, sidbyggare.ALLOWED_LINKS)
        self.assertEqual(ok, [])
        bad = html.replace("<h2>Så ligger priset</h2>", "<h2>Så ligger priset (17 % dyrare)</h2>")
        self.assertTrue(review.check_page(bad, used, sidbyggare.CONSTANTS, sidbyggare.ALLOWED_LINKS))
        bad = html.replace('href="metod.html"', 'href="https://annons.example"')
        self.assertTrue(review.check_page(bad, used, sidbyggare.CONSTANTS, sidbyggare.ALLOWED_LINKS))


class Bygget(unittest.TestCase):
    def setUp(self):
        self.facts = real_facts()
        self.out = Path(tempfile.mkdtemp()) / "site"

    def tearDown(self):
        shutil.rmtree(self.out.parent, ignore_errors=True)

    def build(self, client):
        report = sidbyggare.build(self.facts, self.out, client)
        return {r["zone"]: r for r in report}

    def test_approved_ai_text_is_published(self):
        client = FakeClient(write=good)
        r = self.build(client)
        self.assertEqual(r["SE3"]["text"], "ai")
        page = (self.out / "elpris-se3.html").read_text(encoding="utf-8")
        self.assertIn("Under dagen varierar priset mellan", page)
        writer_calls = [c for c in client.calls if c["system"] == writer.SYSTEM]
        self.assertEqual(writer_calls[0]["model"], writer.WRITER_MODEL)
        self.assertEqual(writer_calls[0]["output_config"]["format"]["type"], "json_schema")

    def test_judge_no_means_code_text(self):
        r = self.build(FakeClient(write=good, verdict={"godkand": False,
                                                       "problem": ["riktningen stämmer inte"]}))
        self.assertEqual(r["SE3"]["text"], "kod")
        self.assertIn("AI-granskning: riktningen stämmer inte", r["SE3"]["problem"])
        page = (self.out / "elpris-se3.html").read_text(encoding="utf-8")
        self.assertNotIn("Under dagen varierar priset mellan", page)

    def test_digits_in_ai_text_never_reach_the_judge(self):
        client = FakeClient(write=lambda z: dict(good(z), tips="Billigast kring klockan tre."))
        r = self.build(client)
        self.assertEqual(r["SE3"]["text"], "kod")
        self.assertFalse(any(c["system"] == review.JUDGE_SYSTEM for c in client.calls))

    def test_api_down_still_builds_with_code_text(self):
        r = self.build(FakeClient(fail=True))
        self.assertTrue(all(x["text"] == "kod" for x in r.values()))
        self.assertTrue((self.out / "index.html").exists())

    def test_failed_page_check_keeps_the_old_site(self):
        self.build(None)
        before = (self.out / "index.html").read_text(encoding="utf-8")
        original = sidbyggare.method_page
        sidbyggare.method_page = lambda: original().replace("<h2>Källa</h2>", "<h2>Källa sedan 2022</h2>")
        try:
            with self.assertRaises(RuntimeError):
                self.build(None)
        finally:
            sidbyggare.method_page = original
        self.assertEqual((self.out / "index.html").read_text(encoding="utf-8"), before)

    def test_every_built_page_links_only_inside_or_to_the_source(self):
        self.build(None)
        for page in self.out.glob("*.html"):
            for link in review.HREF.findall(page.read_text(encoding="utf-8")):
                self.assertIn(link, sidbyggare.ALLOWED_LINKS, page.name)


if __name__ == "__main__":
    unittest.main()
