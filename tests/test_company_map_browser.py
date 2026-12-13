"""Company map (K6) i en riktig webbläsare, Supabase fejkad i testet. Inga produktionsanrop.

Tom roll-logg, logg med rader, tabellen saknas (375 inte i drift) och att texten visas ordagrant (textContent är
exakt vad och varfor ur raden). Ljust och mörkt tema, och mobilbredd utan sidledes scroll.
Kör i CI med ZEUS_KRAV_WEBBLASARE=1 så att provet aldrig hoppas över.
"""
from __future__ import annotations

import importlib.util
import json
import os
import unittest
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
SIDA = ROOT / "sites-admin" / "v3" / "index.html"
PARITET = ROOT / "sites-admin" / "v3" / "PARITET.json"
HAR_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None
KRAV = os.environ.get("ZEUS_KRAV_WEBBLASARE", "").strip() in {"1", "true", "yes"}

P1 = "00000000-0000-4000-8000-000000000021"
P2 = "00000000-0000-4000-8000-000000000022"
VAD = 'Bygger del 3: <Prisgraf> & "tooltip"  för timpris'
VARFOR = "Ordern är nästa del i projektets byggplan; Tobias' mål är 1 000 besök."
PROJEKT = [
    {"id": P1, "name": "Elpriskollen", "status": "aktiv", "slug": "elpriskollen", "phase": "Bygg", "created_at": "2026-11-20T10:00:00Z"},
    {"id": P2, "name": "Mingle", "status": "aktiv", "slug": "mingle", "phase": "Baslinje", "created_at": "2026-11-19T10:00:00Z"},
]
RADER = [
    {"id": 1, "projekt_id": P1, "roll": "utvecklare", "vad": "Äldre rad", "varfor": "Äldre varför", "status": "klar",
     "belagg": None, "nasta_steg": None, "tid": "2026-11-29T08:00:00Z", "kalla": "roll"},
    {"id": 2, "projekt_id": P1, "roll": "utvecklare", "vad": VAD, "varfor": VARFOR, "status": "pagar",
     "belagg": "PR #12, commit abc123", "nasta_steg": "Lämna en PR för granskning.", "tid": "2026-11-29T09:00:00Z", "kalla": "byggorder"},
    {"id": 3, "projekt_id": P1, "roll": "granskare", "vad": "Granskade bygget vid commit abc123: godkänd.", "varfor": "Inga fynd.",
     "status": "klar", "belagg": "https://github.com/Carneteg/elpriskollen/pull/12", "nasta_steg": None,
     "tid": "2026-11-29T09:30:00Z", "kalla": "granskning"},
]

# Fejkad Supabase: window.__rkLage styr roll-loggen ("rader" eller "saknas"), window.__rkRader är raderna.
STUB_MALL = r"""
window.__rkLage='rader';window.__rkRader=__RADER__;window.__rkFragor=[];
export function createClient(){
 return {auth:{getSession:async()=>({data:{session:{user:{email:'agare@example.se',id:'1'},access_token:'x'}}}),onAuthStateChange(){},signOut:async()=>({})},
  rpc:async(n)=>{if(n==='is_admin')return {data:true,error:null};if(n==='zeus_projektens_lage')return {data:[],error:null};return {data:null,error:null}},
  from(t){const f=[];const k={select(){return k},eq(c,v){f.push(r=>r[c]===v);return k},in(c,v){f.push(r=>v.includes(r[c]));return k},order(){return k},limit(){return k},or(){return k},gte(){return k},lt(){return k},range(){return k},
   then(ok){
    let svar={data:[],error:null};
    if(t==='board_projects')svar={data:__PROJEKT__,error:null};
    if(t==='zeus_rollhandelse'){window.__rkFragor.push(t);svar=window.__rkLage==='saknas'
      ?{data:null,error:{code:'PGRST205',message:"Could not find the table 'public.zeus_rollhandelse' in the schema cache"}}
      :{data:window.__rkRader.filter(r=>f.every(fn=>fn(r))),error:null};}
    return Promise.resolve(svar).then(ok)},insert(){return k},update(){return k},upsert(){return k},delete(){return k},maybeSingle:async()=>({data:null})};return k},
  functions:{invoke:async()=>({data:null,error:null})}};
}"""


def stub(rader) -> bytes:
    return (STUB_MALL.replace("__RADER__", json.dumps(rader, ensure_ascii=False))
            .replace("__PROJEKT__", json.dumps(PROJEKT, ensure_ascii=False))).encode("utf-8")


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright saknas (sätt ZEUS_KRAV_WEBBLASARE=1 för att kräva testet)")
class ChromiumFall(unittest.TestCase):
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



class CompanyMapBrowser(ChromiumFall):
    def oppna(self, rader, lage="rader", bredd=1280, tema="dark"):
        context = self.browser.new_context(viewport={"width": bredd, "height": 900}, color_scheme=tema)
        # Ljust är standard sedan 2026-12-13; "Följ systemet" låter color_scheme styra temat i provet.
        context.add_init_script("try{localStorage.setItem('zeus.tema','system')}catch(e){}")
        self.addCleanup(context.close)
        page = context.new_page()
        kropp = stub(rader)

        def svara(route):
            u = urlparse(route.request.url)
            if u.hostname == "esm.sh":
                return route.fulfill(content_type="application/javascript", body=kropp)
            if u.hostname == "kommandobryggan.test" and u.path == "/v3/":
                return route.fulfill(content_type="text/html", body=self.html)
            if u.hostname == "kommandobryggan.test" and u.path == "/v3/PARITET.json":
                return route.fulfill(content_type="application/json", body=self.paritet)
            return route.abort()

        page.route("**/*", svara)
        page.goto("https://kommandobryggan.test/v3/#cockpit", wait_until="domcontentloaded")
        page.wait_for_selector("#app:not([hidden])", timeout=15000)
        page.evaluate("(l) => { window.__rkLage = l; location.hash = '#company-map'; }", lage)
        page.wait_for_selector(".rk-schema", timeout=10000)
        return page

    def ruta(self, page, pid, roll):
        return page.locator(f'.rk-gren[data-projekt="{pid}"] .rk-ruta[data-roll="{roll}"]')

    def test_logg_med_rader_visar_texten_ordagrant(self):
        page = self.oppna(RADER)
        u = self.ruta(page, P1, "utvecklare")
        # textContent, inte innerText: blanksteg och tecken exakt som i raden.
        self.assertEqual(u.locator(".rk-vad").evaluate("e => e.textContent"), VAD)
        self.assertEqual(u.locator(".rk-varfor").evaluate("e => e.textContent"), VARFOR)
        self.assertEqual(u.locator("a.rk-belagg").evaluate("e => e.textContent"), "PR #12, commit abc123")
        self.assertEqual(u.locator("a.rk-belagg").get_attribute("href"), "#bygge-moln")
        self.assertNotIn("Äldre rad", u.inner_text())
        self.assertEqual(page.locator(".rk-vad Prisgraf").count(), 0, "texten blev aldrig HTML")
        g = self.ruta(page, P1, "granskare")
        self.assertEqual(g.locator("a.rk-belagg").get_attribute("href"), "https://github.com/Carneteg/elpriskollen/pull/12")
        self.assertEqual(self.ruta(page, P2, "utvecklare").locator(".rk-vad").inner_text(), "Inget just nu")
        # Tobias överst, projektledaren före de delade rollerna.
        topp = page.locator(".rk-agare").bounding_box()
        led = self.ruta(page, P1, "projektledare").bounding_box()
        dev = u.bounding_box()
        self.assertLess(topp["y"] + topp["height"], led["y"])
        self.assertLess(led["y"], dev["y"])

    def test_tom_logg_inget_just_nu_och_inte_byggd_avskild(self):
        page = self.oppna([])
        for pid in (P1, P2):
            for roll in ("utvecklare", "granskare"):
                r = self.ruta(page, pid, roll)
                self.assertEqual(r.locator(".rk-vad").inner_text(), "Inget just nu")
                self.assertEqual(r.locator(".rk-varfor").inner_text(), "Inget just nu")
            for roll in ("projektledare", "qa", "drift", "pm", "em"):
                r = self.ruta(page, pid, roll)
                self.assertEqual(r.locator(".rk-inte-chip").text_content(), "Inte byggd")
                self.assertEqual(r.locator(".rk-vad").count(), 0)
                self.assertEqual(r.evaluate("e => getComputedStyle(e).borderTopStyle"), "dashed", f"{roll} är tydligt avskild")
            ej = page.locator(f'.rk-gren[data-projekt="{pid}"] .rk-ej-byggda')
            self.assertEqual(ej.locator(".rk-ruta").count(), 4)
        self.assertEqual(page.locator(".rk-banner").count(), 0)

    def test_tabellen_saknas_visar_inte_i_drift(self):
        page = self.oppna(RADER, lage="saknas")
        self.assertIn("Roll-loggen är inte i drift än", page.locator(".rk-banner").inner_text())
        self.assertEqual(page.locator("#vy [role=alert]").count(), 0, "inget fel när 375 inte är i drift")
        self.assertEqual(page.locator("#vy").get_by_text("Inget just nu").count(), 0)
        self.assertIn("Roll-loggen är inte i drift än", self.ruta(page, P1, "utvecklare").inner_text())

    def test_ljust_morkt_och_mobil(self):
        for tema in ("light", "dark"):
            for bredd in (390, 1280):
                with self.subTest(tema=tema, bredd=bredd):
                    page = self.oppna(RADER, bredd=bredd, tema=tema)
                    bg = page.evaluate("() => getComputedStyle(document.querySelector('.rk-gren')).backgroundColor")
                    text = page.evaluate("() => getComputedStyle(document.querySelector('.rk-vad')).color")
                    self.assertNotEqual(bg, text)
                    ljus = page.evaluate("""() => { const m = getComputedStyle(document.body).backgroundColor.match(/\\d+/g).map(Number);
                      return (m[0] + m[1] + m[2]) / 3; }""")
                    self.assertTrue(ljus > 128 if tema == "light" else ljus < 128, f"{tema}: bakgrunden följer temat ({ljus})")
                    bredare = page.evaluate("() => document.documentElement.scrollWidth - document.documentElement.clientWidth")
                    self.assertLessEqual(bredare, 1, f"ingen sidledes scroll vid {bredd}")
                    if bredd == 390:
                        a, b = (page.locator(f'.rk-gren[data-projekt="{p}"]').bounding_box() for p in (P1, P2))
                        self.assertLess(a["y"] + a["height"], b["y"] + 1, "projekten staplas på mobil")


if __name__ == "__main__":
    unittest.main()
