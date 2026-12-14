"""Överlappsprov för vänsterkolumnen (#1091 / Tobias 2026-11-26; arbetsytan 2026-12-14).

Sedan arbetsytan (Tobias 2026-12-14, steg 2) står projekten som träd i sidomenyn och projektkolumnen är dold;
sidomenyn får då inte heller överlappa innehållet.

Ihopfälld räl (~56 px) får inte överlappa första innehållselementet vid
1280, 1440 och 1920 på cockpit, Väntar på dig, Ekonomi och Inställningar.
På 1920 ska `#vy` vara minst 1600 px (ägarkrav; `.innehall`-lådan räcker inte).
Ändrar inte tests.test_cockpit_live (layoutkontraktfilen orörd).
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

BREDDER = (1280, 1440, 1920)
HASHAR = ("#cockpit", "#vantar", "#ekonomi", "#zeus/installningar")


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

    def test_ihopfalld_rail_overlapp_noll(self):
        for bredd in BREDDER:
            with self.subTest(bredd=bredd):
                page = self.browser.new_page(viewport={"width": bredd, "height": 900})
                page.route("**/*", self._svara)
                page.goto("https://kommandobryggan.test/v3/#cockpit", wait_until="domcontentloaded")
                page.wait_for_selector("#app:not([hidden])", timeout=15000)
                page.wait_for_selector("#projektRail", state="attached")
                for h in HASHAR:
                    with self.subTest(hash=h, bredd=bredd):
                        page.evaluate(f"() => {{ location.hash = {h!r}; }}")
                        # Standardläge från JS: pr-rail-visa, ihopfälld (inte skjut/opp) på Zeus.
                        page.wait_for_function(
                            """() => document.body.classList.contains('pr-rail-visa')
                              && !document.body.classList.contains('pr-rail-skjut')
                              && !document.body.classList.contains('pr-rail-opp')""",
                            timeout=5000,
                        )
                        res = page.evaluate(
                            """() => {
                              const rail = document.querySelector('#projektRail');
                              const innehall = document.querySelector('#innehall');
                              const vy = document.querySelector('#vy');
                              if (!rail || !innehall) return {fel: 'saknar element'};
                              const rr = rail.getBoundingClientRect();
                              const sido = document.querySelector('.sidofalt').getBoundingClientRect();
                              const vyR = vy ? vy.getBoundingClientRect() : null;
                              const kandidater = [
                                '#vy', '#vyRubrik', '#vyBeskrivning', '#ckSkal',
                                '.vantar-topp', 'h1', 'section'
                              ];
                              let first = null, firstSel = null;
                              for (const sel of kandidater) {
                                const n = innehall.querySelector(sel);
                                if (!n) continue;
                                const s = getComputedStyle(n);
                                if (s.display === 'none' || s.visibility === 'hidden') continue;
                                const r = n.getBoundingClientRect();
                                if (r.width < 2 || r.height < 2) continue;
                                first = r; firstSel = sel; break;
                              }
                              if (!first) return {fel: 'saknar innehallsbarn'};
                              const xOverlap = Math.max(0, rr.right - first.left);
                              const covered = [];
                              for (const n of innehall.querySelectorAll(
                                '#vyRubrik,#vyBeskrivning,#vy,#ckSkal,h1,h2,section,.fk-arbete,.vantar-topp'
                              )) {
                                const r = n.getBoundingClientRect();
                                if (r.width < 2 || r.height < 2) continue;
                                const s = getComputedStyle(n);
                                if (s.display === 'none' || s.visibility === 'hidden') continue;
                                const ox = Math.max(0, Math.min(rr.right, r.right) - Math.max(rr.left, r.left));
                                const oy = Math.max(0, Math.min(rr.bottom, r.bottom) - Math.max(rr.top, r.top));
                                if (ox > 0.5 && oy > 0.5) covered.push((n.id ? '#' + n.id : n.tagName));
                              }
                              return {
                                sidoRight: sido.right,
                                railRight: rr.right, firstLeft: first.left, firstSel,
                                xOverlap, covered: covered.slice(0, 8), railWidth: rr.width,
                                vyWidth: vyR ? vyR.width : null,
                                bodyKlass: [...document.body.classList].filter(c => c.startsWith('pr-rail')).sort()
                              };
                            }"""
                        )
                        self.assertNotIn("fel", res, msg=str(res))
                        self.assertEqual(
                            res["bodyKlass"], ["pr-rail-visa"],
                            msg=f"JS-standardläge ska vara ihopfälld Zeus, fick {res['bodyKlass']} @ {bredd} {h}",
                        )
                        self.assertLessEqual(
                            res["railWidth"], 64,
                            msg=f"ihopfälld räl ska vara ~56 px, fick {res['railWidth']} @ {bredd} {h}",
                        )
                        self.assertLessEqual(
                            res["sidoRight"], res["firstLeft"] + 0.5,
                            msg=f"sidomenyn överlappar innehållet vid {bredd} {h}: {res}",
                        )
                        self.assertLessEqual(
                            res["xOverlap"], 0.5,
                            msg=f"överlapp {res['xOverlap']} px vid {bredd} {h}: {res}",
                        )
                        self.assertEqual(
                            res["covered"], [],
                            msg=f"täckta element vid {bredd} {h}: {res['covered']}",
                        )
                        if bredd == 1920 and res["vyWidth"] is not None:
                            self.assertGreaterEqual(
                                res["vyWidth"], 1600 - 1,
                                msg=f"#vy ska vara ≥1600 px på 1920, fick {res['vyWidth']} @ {h}",
                            )
                page.close()


if __name__ == "__main__":
    unittest.main()
