"""Toppmenyn får inte täcka innehållet (Tobias 2026-12-24; ersätter provet för vänsterkolumnen #1091).

På 390, 1280, 1440 och 1920 px börjar innehållet under toppmenyn och sidan rullar inte i sidled. På 1920 är `#vy`
minst 1600 px på de breda vyerna (ägarkrav); Under huven är smal enligt skissen (960 px).
"""
from __future__ import annotations

import importlib.util
import os
import unittest
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
SIDA = ROOT / "sites-admin" / "v3" / "index.html"
PARITET = ROOT / "sites-admin" / "v3" / "PARITET.json"
HAR_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None
KRAV = os.environ.get("ZEUS_KRAV_WEBBLASARE", "").strip() in {"1", "true", "yes"}

STUB = b"""export function createClient(){
 return {auth:{getSession:async()=>({data:{session:{user:{email:'agare@example.se',id:'1'},access_token:'x'}}}),onAuthStateChange(){},signOut:async()=>({})},
  rpc:async(n)=>{if(n==='is_admin')return {data:true,error:null};if(n==='zeus_projektens_lage')return {data:[],error:null};return {data:null,error:null}},
  from(){const k={select(){return k},eq(){return k},in(){return k},order(){return k},limit(){return k},or(){return k},gte(){return k},lt(){return k},range(){return k},
   then(ok){return Promise.resolve({data:[],error:null}).then(ok)},insert(){return k},update(){return k},upsert(){return k},delete(){return k},maybeSingle:async()=>({data:null})};return k},
  functions:{invoke:async()=>({data:null,error:null})}};
}"""

BREDDER = (390, 1280, 1440, 1920)
HASHAR = ("#cockpit", "#arenden", "#ekonomi", "#zeus/installningar", "#under-huven")


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright saknas (sätt ZEUS_KRAV_WEBBLASARE=1 för att kräva testet)")
class ProjektRailOverlap(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from playwright.sync_api import sync_playwright

        cls.html = SIDA.read_bytes()
        cls.paritet = PARITET.read_bytes() if PARITET.exists() else b'{"rader":[]}'
        cls.pw = sync_playwright().start()
        try:
            channel = os.environ.get("ZEUS_WEBBLASARKANAL", "").strip()
            launch = {"headless": True, **({"channel": channel} if channel else {})}
            binary = os.environ.get("ZEUS_WEBBLASARE_BINAR", "").strip()
            if binary:
                launch["executable_path"] = binary
            cls.browser = cls.pw.chromium.launch(**launch)
        except Exception as e:
            cls.pw.stop()
            if KRAV:
                raise
            raise unittest.SkipTest(f"Chromium saknas: {e}")

    @classmethod
    def tearDownClass(cls):
        cls.browser.close()
        cls.pw.stop()

    def _svara(self, route):
        u = urlparse(route.request.url)
        if u.hostname == "esm.sh":
            return route.fulfill(content_type="application/javascript", body=STUB)
        if u.hostname == "kommandobryggan.test" and u.path == "/v3/":
            return route.fulfill(content_type="text/html", body=self.html)
        if u.hostname == "kommandobryggan.test" and u.path == "/v3/PARITET.json":
            return route.fulfill(content_type="application/json", body=self.paritet)
        return route.abort()

    def test_menyn_syns_efter_varje_sidbyte(self):
        """Fokus på innehållet efter ett klick får inte rulla toppmenyn och Stoppa Zeus ur bild."""
        for bredd in (390, 1440):
            page = self.browser.new_page(viewport={"width": bredd, "height": 700})
            page.route("**/*", self._svara)
            page.goto("https://kommandobryggan.test/v3/#idag", wait_until="domcontentloaded")
            page.wait_for_selector("#app:not([hidden])", timeout=15000)
            for h in ("#under-huven", "#zeus-nu", "#projekt", "#idag"):
                with self.subTest(bredd=bredd, h=h):
                    page.evaluate("window.scrollTo(0, 9999)")
                    page.locator(f'.topp a[href="{h}"]').last.evaluate("e => e.click()")
                    page.wait_for_function(
                        "h => document.body.dataset.vy === h.slice(1) && document.activeElement?.id === 'innehall'"
                        " && document.getElementById('vy').getAttribute('aria-busy') !== 'true'", arg=h, timeout=10000)
                    self.assertGreaterEqual(page.locator("#stoppaZeus").bounding_box()["y"], 0)
                    self.assertEqual(page.evaluate("scrollY"), 0)
                    page.evaluate("document.activeElement.blur()")
            page.close()

    def test_toppmenyn_tacker_inget(self):
        for bredd in BREDDER:
            with self.subTest(bredd=bredd):
                page = self.browser.new_page(viewport={"width": bredd, "height": 900})
                page.route("**/*", self._svara)
                page.goto("https://kommandobryggan.test/v3/#cockpit", wait_until="domcontentloaded")
                page.wait_for_selector("#app:not([hidden])", timeout=15000)
                for h in HASHAR:
                    with self.subTest(hash=h, bredd=bredd):
                        page.evaluate(f"() => {{ location.hash = {h!r}; }}")
                        page.wait_for_function("h => document.body.dataset.vy === h.slice(1)", arg=h, timeout=5000)
                        res = page.evaluate("""() => {
                          const r = s => document.querySelector(s).getBoundingClientRect();
                          return {topp: r('.topp').bottom, innehall: r('#innehall').top, vy: r('#vy').width,
                            sid: document.documentElement.scrollWidth, fot: r('.sidfot').top, slut: r('#innehall').bottom};
                        }""")
                        self.assertLessEqual(res["topp"], res["innehall"] + 0.5, msg=f"{bredd} {h}: {res}")
                        self.assertLessEqual(res["slut"], res["fot"] + 0.5, msg=f"{bredd} {h}: {res}")
                        self.assertLessEqual(res["sid"], bredd + 1, msg=f"{bredd} {h}: {res}")
                        if h == "#under-huven":
                            self.assertLessEqual(res["vy"], 960)
                        elif bredd == 1920:
                            self.assertGreaterEqual(res["vy"], 1600 - 1, msg=f"{h}: {res}")
                page.close()


if __name__ == "__main__":
    unittest.main()
