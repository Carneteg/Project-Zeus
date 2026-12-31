"""Ägarens ordinarie resa i Chromium med lokala Supabase-svar."""
import json
import subprocess
from pathlib import Path
import unittest
from urllib.parse import urlparse

from tests.test_company_map_browser import ChromiumFall, P1, P2, PROJEKT, RADER

BESLUT_ID = "00000000-0000-4000-8000-000000000033"
TID = "2026-11-29T11:00:00Z"
RUBRIK = "Välj villkor för kundprovet"


def underlag():
    beslut = {
        "id": BESLUT_ID, "project_id": P1, "typ": "ovrigt", "rubrik": RUBRIK,
        "forklaring": "Det sparade förslaget behöver ett affärsbeslut.",
        "rekommendation": "Genomför det avgränsade kundprovet.",
        "vid_ja": "Kundprovet kan beställas.", "vid_nej": "Provet skjuts fram.",
        "risk": "Litet urval", "alternativ": ["Avvakta"], "status": "vantar",
        "beslutsklass": "affar", "fragat_av": "Projektledaren", "skapad_at": TID,
    }
    return {
        "board_projects": PROJEKT,
        "zeus_rollhandelse": RADER,
        "zeus_projektledare_beslut": [{
            "id": 9, "project_id": P1, "fall": None, "lage": "skugga", "verkstalld": False,
            "kontroll": "godkand", "atgard": "avvakta", "created_at": TID,
            "belagg": [{"kalla": "zeus_arende", "ref": "kundprov <A>"},
                       {"kalla": "zeus_projektbyggen", "ref": 41}],
        }],
        "zeus_projektledare_arbete_390": [{
            "project_id": P1, "lage": "vantar_agare", "orsak": "Inväntar svaret",
            "agarbeslut_id": BESLUT_ID, "uppfoljning_at": None, "updated_at": TID,
        }],
        "zeus_agarbeslut": [beslut],
        "zeus_beslutsko": [{
            "kalla": "agarbeslut", "id": BESLUT_ID, "niva": "projekt", "project_id": P1,
            "projekt": "Elpriskollen", "rubrik": RUBRIK, "prioritet": "normal",
            "skapad_at": TID, "svar": "zeus_agarbeslut_svara",
        }],
        "zeus_projekt_leveranskvitton": [{
            "order_id": 41, "project_id": P1, "pr_nummer": 41, "mergad_sha": "a" * 40,
            "adress": "https://exempel.test/priser", "status": "klar", "klar_at": TID,
        }],
    }


SUPABASE = r"""
export function createClient() {
  const tables = window.ownerTables;
  return {
    auth: {
      getSession: async () => ({data: {session: {user: {id: '1', email: 'agare@example.test'}, access_token: 'fixture'}}}),
      onAuthStateChange() {},
      signOut: async () => ({})
    },
    rpc: async name => ({data: name === 'is_admin' ? true : name === 'zeus_projektens_lage' ? [] : null, error: null}),
    functions: {invoke: async () => ({data: null, error: null})},
    channel(name, options) {
      const channel = {
        on(type, filter, fn) {
          if (name === 'zeus-agarvy' && options?.config?.private === true &&
              type === 'broadcast' && filter.event === 'underlag_andrat') window.ownerSignal = fn;
          return channel;
        },
        subscribe() {return channel;}
      };
      return channel;
    },
    removeChannel: async () => {},
    from(table) {
      const filters = [], sorts = [];
      let limit = Infinity, one = false;
      const query = {
        select() {return query;},
        eq(key, value) {filters.push(r => r[key] === value); return query;},
        neq(key, value) {filters.push(r => r[key] !== value); return query;},
        in(key, values) {filters.push(r => values.includes(r[key])); return query;},
        is(key, value) {return query.eq(key, value);},
        order(key, {ascending = true} = {}) {sorts.push([key, ascending]); return query;},
        limit(n) {limit = n; return query;},
        or() {return query;}, gte() {return query;}, lt() {return query;}, range() {return query;},
        maybeSingle() {one = true; return query;}, single() {one = true; return query;},
        then(ok, fail) {
          let rows = (tables[table] || []).filter(r => filters.every(f => f(r)));
          for (const [key, asc] of [...sorts].reverse()) {
            rows.sort((a,b) => (a[key] > b[key] ? 1 : a[key] < b[key] ? -1 : 0) * (asc ? 1 : -1));
          }
          rows = rows.slice(0, limit);
          return Promise.resolve({data: one ? rows[0] ?? null : rows, error: null}).then(ok, fail);
        }
      };
      return query;
    }
  };
}
"""


class AgarvyBrowser(ChromiumFall):
    def oppna(self, hashdel, bredd=1280, tabeller=None, panelrad=None):
        context = self.browser.new_context(viewport={"width": bredd, "height": 900})
        self.addCleanup(context.close)
        page = context.new_page()
        page.add_init_script("window.ownerTables = " + json.dumps(underlag() if tabeller is None else tabeller) + ";")
        # Projektets underlag visar översikten överst och ägarvyns underlag under "Mer om projektet" (steg 4, 2026-12-19).
        # Proven här gäller underlaget, så de fäller ut den delen som ägaren gör med ett klick.
        page.add_init_script("""new MutationObserver(() => {
          for (const d of document.querySelectorAll('details.pr-mer:not([open])')) d.open = true;
        }).observe(document, {childList: true, subtree: true});""")

        def svara(route):
            url = urlparse(route.request.url)
            if url.hostname == "kommandobryggan.test" and url.path == "/api/kundprov":
                pid = url.query.removeprefix("projekt=")
                if route.request.headers.get("authorization") != "Bearer fixture":
                    return route.fulfill(status=401)
                reply = panelrad if panelrad and panelrad["projekt_id"] == pid else {"projekt_id": pid, "prov": None}
                return route.fulfill(content_type="application/json", body=json.dumps(reply))
            if url.hostname == "esm.sh":
                return route.fulfill(content_type="application/javascript", body=SUPABASE)
            if url.hostname == "kommandobryggan.test" and url.path == "/v3/":
                return route.fulfill(content_type="text/html", body=self.html)
            if url.hostname == "kommandobryggan.test" and url.path == "/v3/PARITET.json":
                return route.fulfill(content_type="application/json", body=self.paritet)
            return route.abort()

        page.route("**/*", svara)
        page.goto("https://kommandobryggan.test/v3/#" + hashdel, wait_until="domcontentloaded")
        page.wait_for_selector("#app:not([hidden])")
        return page

    def till_underlaget(self, page, pid):
        """Ägarens väg från projektsidan till teamens underlag (2026-12-25): Projektets teknik, sedan Underlag."""
        page.locator(f'.ps-fot a[href="#projekt/{pid}/teknik"]').click()
        page.locator(f'#vy a[href="#projekt/{pid}/underlag"]').click()

    def test_panelrapporten_ar_bunden_till_last_projekt(self):
        pid = "34892b56-244f-4bb0-b2f0-b39827af8644"
        team = "customer-intelligence"
        data = underlag()
        projekt = dict(PROJEKT[0], id=pid)
        data["board_projects"] = [projekt, PROJEKT[0]]
        api_test = Path(__file__).with_name("agarvy_kundprov.mjs")
        rad_fran_api = json.loads(subprocess.check_output(["node", str(api_test), "--json"]))
        page = self.oppna(f"projekt/{pid}/underlag", bredd=390, tabeller=data, panelrad=rad_fran_api)
        rad = page.locator(f'a[href="#projektsida/{pid}/team/{team}"]')
        self.assertIn("Fynd i kundprov", rad.locator("..").inner_text())
        rad.click()
        panel = page.locator("[data-kundprov]")
        self.assertIn("sju uppgifter", panel.inner_text())
        self.assertIn("404-svar för valt område saknas", panel.inner_text())
        fynd = page.locator("[data-kundfynd]")
        self.assertIn("Fel pris efter snabbt byte", fynd.inner_text())
        self.assertIn("Nästa steg", fynd.inner_text())
        self.assertIn("/pull/1253", fynd.locator("a").get_attribute("href"))
        self.assertIn("Koppling saknas", panel.inner_text())
        self.assertEqual(panel.locator("time").get_attribute("datetime"), "2026-12-01T18:09:32.817274+00:00")
        rapport = panel.get_by_role("link", name="Öppna rapporten med observationer och bilder")
        self.assertIn("/blob/78247a4b087483255f3080ab3f3a760676052199/", rapport.get_attribute("href"))
        self.assertEqual(panel.get_by_text("K1, K2, K3 och K5").count(), 1)
        self.assertEqual(panel.get_by_text("Öppna projektets styrning och mandat").get_attribute("href"), f"#projekt/{pid}/styrning")
        self.assertLessEqual(page.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth"), 1)

        for identifier, slug in [(P1, "elpriskollen"), (pid, "annat-projekt")]:
            with self.subTest(id=identifier, slug=slug):
                data["board_projects"] = [dict(projekt, id=identifier, slug=slug)]
                annat = self.oppna(f"projektsida/{identifier}/team/{team}", tabeller=data)
                annat.locator("[data-agarteam]").wait_for()
                self.assertEqual(annat.locator("[data-kundprov]").count(), 0)

    def test_portfolj_projekt_team_beslut_och_realtid(self):
        page = self.oppna("gammal/alla-projekt")
        oversikt = page.locator("[data-agarportfolj]")
        oversikt.wait_for()
        self.assertIn("Affärsnyttan är okänd", oversikt.inner_text())
        self.assertIn("PR #41", oversikt.inner_text())
        self.assertTrue(oversikt.get_by_role("link", name=RUBRIK).is_visible())

        page.locator(f'a.pr-alla-kort[href="#projektsida/{P1}"]').click()
        self.till_underlaget(page, P1)
        projekt = page.locator("[data-agarprojekt]")
        projekt.wait_for()
        self.assertEqual(projekt.locator("[data-agarteams] a").count(), 8)
        projekt.locator(f'a[href="#projektsida/{P1}/team/projektledare"]').first.click()
        team = page.locator('[data-agarteam="projektledare"]')
        belagg = team.get_by_text("Underlag", exact=True).locator("xpath=following-sibling::dd")
        self.assertEqual(belagg.text_content(), "zeus_arende · kundprov <A>\nzeus_projektbyggen · 41")
        team.locator(f'a[href="#projektsida/{P1}/beslut/{BESLUT_ID}"]').click()
        beslut = page.locator("[data-agarbeslut]")
        beslut.get_by_role("heading", name=RUBRIK, exact=True).wait_for()
        self.assertIn("Avvakta", beslut.inner_text())
        self.assertIn("Litet urval", beslut.inner_text())
        self.assertIn("Okänt", beslut.inner_text())

        page.evaluate("""() => {
            window.ownerTables.zeus_agarbeslut[0].rekommendation = 'Ny bedömning i källan.';
            window.ownerSignal({payload: {rekommendation: 'Främmande meddelandetext'}});
        }""")
        beslut.get_by_text("Ny bedömning i källan.", exact=True).wait_for(timeout=7000)
        self.assertNotIn("Främmande meddelandetext", beslut.inner_text())

    def test_verkstallaren_ar_okand_nar_loggen_bara_anger_fragestallaren(self):
        data = underlag()
        svarstid = "2026-11-29T11:05:00Z"
        verkstallighetstid = "2026-11-29T11:10:00Z"
        rad = data["zeus_agarbeslut"][0]
        rad.update(status="verkstalld", svar="ja", svar_av="Tobias", besvarad_at=svarstid,
                   verkstalld_at=verkstallighetstid, resultat="Villkoret tillämpades i projektet.")
        data["zeus_beslutsko"] = []
        data["zeus_projektledare_arbete_390"][0].update(lage="vantar_tid", updated_at=verkstallighetstid)
        loggrad = {"niva": "projekt", "project_id": P1, "rubrik": RUBRIK, "kalla_id": BESLUT_ID}
        data["zeus_handelselogg"] = [
            {**loggrad, "tid": svarstid, "typ": "beslut", "detalj": "Svar: verkstalld", "aktor": "agaren"},
            {**loggrad, "tid": verkstallighetstid, "typ": "verkstallt",
             "detalj": "verkstalld · Villkoret tillämpades i projektet.", "aktor": rad["fragat_av"]},
        ]

        page = self.oppna("gammal/alla-projekt")
        page.locator("[data-agarportfolj]").wait_for()
        page.evaluate("data => Object.assign(window.ownerTables, data)", data)
        page.locator(f'a.pr-alla-kort[href="#projektsida/{P1}"]').click()
        self.till_underlaget(page, P1)
        projekt = page.locator("[data-agarprojekt]")
        projekt.get_by_role("link", name="Öppna projektledarens underlag").click()
        page.locator('[data-agarteam="projektledare"]').get_by_role("link", name=RUBRIK).click()
        beslut = page.locator("[data-agarbeslut]")
        beslut.get_by_role("heading", name=RUBRIK, exact=True).wait_for()
        verkstallare = beslut.locator("dt").filter(has_text="Verkställare").locator("xpath=following-sibling::dd")
        self.assertEqual(verkstallare.inner_text(), "Okänt i sparat underlag")
        self.assertIn("Tobias", beslut.inner_text())
        self.assertIn(rad["resultat"], beslut.inner_text())
        self.assertEqual(beslut.locator("dd").get_by_text(rad["fragat_av"], exact=True).count(), 1)
        historik = beslut.locator("ol li")
        self.assertEqual(historik.count(), 3)
        verkstallning = historik.filter(has=page.locator(f'time[datetime="{verkstallighetstid}"]'))
        self.assertIn(rad["resultat"], verkstallning.inner_text())
        self.assertNotIn(rad["fragat_av"], verkstallning.inner_text())

    def test_mobil_okant_team_och_isolerat_beslut(self):
        page = self.oppna(f"projekt/{P1}/underlag", bredd=390)
        projekt = page.locator("[data-agarprojekt]")
        projekt.locator(f'a[href="#projektsida/{P1}/team/sales"]').click()
        sales = page.locator('[data-agarteam="sales"]')
        self.assertIn("Okänt", sales.inner_text())
        self.assertIn("Risk", sales.inner_text())
        self.assertLessEqual(page.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth"), 1)

        page.evaluate("(hash) => { location.hash = hash; }", f"projektsida/{P2}/beslut/{BESLUT_ID}")
        beslut = page.locator("[data-agarbeslut]")
        beslut.get_by_text("Beslutet finns inte i det här projektets lästa underlag.").wait_for()
        self.assertNotIn(RUBRIK, beslut.inner_text())

    def test_historiska_svar_visar_bara_det_som_finns_sparat(self):
        cases = (
            ("historiskt ja", "ja", "ja", "historik före 253", "Ja", "Svar sparades"),
            ("ägarroll utan namn", "nej", "nej", "agaren", "Nej", "Svar sparades"),
            ("historiskt verkställt", "verkstalld", None, None,
             "Okänt i sparat underlag", "Svarsdatum registrerades"),
        )
        page = self.oppna(f"projekt/{P1}/underlag")
        for fall, status, svar, svarare, besked, handelse in cases:
            with self.subTest(fall=fall):
                page.locator("[data-agarprojekt]").wait_for()
                page.evaluate("""([id, pid, status, svar, svarare, tid]) => {
                  const databas = window.ownerTables;
                  const rad = databas.zeus_agarbeslut[0];
                  Object.assign(rad, {status, svar, svar_av: svarare, besvarad_at: tid});
                  databas.zeus_beslutsko = [];
                  databas.zeus_handelselogg = [{niva: 'projekt', project_id: pid, kalla_id: id,
                    rubrik: rad.rubrik, typ: 'beslut', aktor: 'agaren', tid, detalj: 'Svar: ' + status}];
                }""", [BESLUT_ID, P1, status, svar, svarare, "2026-11-29T11:05:00Z"])
                page.evaluate("hash => { location.hash = hash; }", f"projektsida/{P1}/beslut/{BESLUT_ID}")
                beslut = page.locator("[data-agarbeslut]")
                beslut.get_by_role("heading", name=RUBRIK, exact=True).wait_for()
                self.assertNotIn("historik före 253", beslut.inner_text())
                self.assertNotIn(" · agaren", beslut.inner_text())
                self.assertNotIn("Svar: " + status, beslut.inner_text())
                for etikett, varde in (("Faktiskt beslut", besked), ("Sparad svarare", "Okänt i sparat underlag")):
                    dd = beslut.get_by_text(etikett, exact=True).locator("xpath=following-sibling::dd")
                    self.assertEqual(dd.inner_text(), varde)
                self.assertIn(handelse, beslut.locator("ol li").last.inner_text())
                beslut.get_by_role("link", name="Till projektöversikten").click()
                self.till_underlaget(page, P1)


if __name__ == "__main__":
    unittest.main()
