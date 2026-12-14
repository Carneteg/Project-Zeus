"""Mission Control-skinnet (O8, #495) i en riktig webbläsare.

Den byggda Kommandobryggan v3 körs i Chromium med samma fejkade Supabase som cockpitprovet
(tests/test_cockpit_live.py, radformer enligt kontrakten; inget når produktionen). Provet visar det
test-v3-design.cjs inte kan mäta:

  * kort, sidomeny och toppbar är platta i båda teman enligt ägarens förenklade
    designreferenser 2026-11-12;
  * väntande beslut andas (animation på .beslut) i mörkt tema;
  * prefers-reduced-motion: inga animationer alls på Hem och i Beslutskön, och all text finns kvar;
  * mobil (390 px): ingen horisontell rullning, även i Ekonomi och Portfölj (O9);
  * O9 (#496): Beslutsköns detaljlåda öppnas, visar frågan och stängs med Esc; Hem och Ekonomi
    har mätraden, på Hem under Under huven, och count-up slutar på det lästa värdet.
"""
import unittest

# Modulen importeras, inte klassen, så att cockpitproven inte körs en gång till härifrån.
import tests.test_cockpit_live as live

HAR_PLAYWRIGHT, KRAV = live.HAR_PLAYWRIGHT, live.KRAV

HEM = "https://kommandobryggan.test/v3/#hem"
BESLUT = "https://kommandobryggan.test/v3/#beslut"
EKONOMI = "https://kommandobryggan.test/v3/#ekonomi"
PORTFOLJ = "https://kommandobryggan.test/v3/#portfolj"


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright saknas (sätt ZEUS_KRAV_WEBBLASARE=1 för att kräva testet)")
class MissionControl(unittest.TestCase):
    setUpClass = classmethod(live.CockpitLive.setUpClass.__func__)
    tearDownClass = classmethod(live.CockpitLive.tearDownClass.__func__)
    _svara = live.CockpitLive._svara
    _kontext = live.CockpitLive._kontext

    def _sida(self, url, tema="dark", **ctx):
        p, fel = self._kontext(tema, **ctx)
        p.goto(url)
        p.wait_for_selector("#vy *", timeout=10000)
        p.wait_for_timeout(600)
        return p, fel

    def test_kort_ar_glas_i_morkt_tema_och_skalet_ar_platt(self):
        # Provnamnet och båda temafallen bevaras. 12 november ersatte glas med platta kort; arbetsytan
        # (Tobias 2026-12-14, mockupen med PandaOS som förebild, 12-arbetsyta.css) gör korten till glas i båda teman.
        for tema in ("dark", "light"):
            p, fel = self._sida(HEM, tema)
            bf = p.eval_on_selector(".kort", "e => getComputedStyle(e).backdropFilter")
            self.assertTrue(bf.startswith("blur("), f"kort är glas i {tema} enligt arbetsytan 2026-12-14 ({bf})")
            for sel in (".meny", ".topp"):
                bf = p.eval_on_selector(sel, "e => getComputedStyle(e).backdropFilter")
                self.assertEqual(bf, "none", f"{sel} är platt i {tema} enligt designstudien ({bf})")
            self.assertEqual(fel, [])

    def test_huvudmenyns_lankar_och_ideformular(self):
        # Fas 2+3 (Tobias 2026-12-07): Idéer nås under Projekt och har ingen egen flikrad. Flikraden hör till Teknik
        # (Teknik, Zeus, Drift, Växeln, Roadmap och byggare); Vakter, Bygge och moln och Granskning och PR står på Teknik.
        for tema, bredd in (("dark", 360), ("light", 1280)):
            with self.subTest(tema=tema, bredd=bredd):
                p, fel = self._sida("https://kommandobryggan.test/v3/#ideer", tema,
                                    viewport={"width": bredd, "height": 900})
                p.locator(".of-lage").wait_for()
                self.assertEqual(p.locator("nav.of-flikar").count(), 0)
                ny = p.locator(".ide-ny > summary")
                ny.press("Enter")
                self.assertTrue(p.locator("#ideLadda").is_visible())
                ny.press("Space")
                self.assertFalse(p.locator("#ideLadda").is_visible())

                p.evaluate("location.hash='#zeus'")
                meny = p.get_by_role("navigation", name="Teknik")
                meny.locator('[aria-current="page"]').wait_for()
                lankar = meny.get_by_role("link")
                self.assertEqual(lankar.count(), 5)
                self.assertEqual(meny.locator('[aria-current="page"]').inner_text(), "Drift")
                for lank in lankar.all():
                    ruta = lank.bounding_box()
                    self.assertGreaterEqual(ruta["height"], 44)
                    self.assertGreaterEqual(ruta["x"], 0)
                    self.assertLessEqual(ruta["x"] + ruta["width"], bredd)
                meny.get_by_role("link", name="Drift", exact=True).focus()
                p.keyboard.press("Tab")
                self.assertEqual(p.locator(":focus").inner_text(), "Växeln")
                self.assertGreaterEqual(p.locator(":focus").evaluate(
                    "e => parseFloat(getComputedStyle(e).outlineWidth)"), 2)
                p.keyboard.press("Enter")
                p.get_by_role("navigation", name="Teknik").locator('a[href="#zeus/vaxeln"][aria-current="page"]').wait_for()
                self.assertEqual(fel, [])

    def test_sen_omradeslasning_bevarar_paborjat_ideunderlag(self):
        p, fel = self._kontext()
        # Fyll de verkliga fälten när formuläret har ritats men innan översikten läggs till.
        p.add_init_script("""new MutationObserver((_, observer) => {
            const form = document.querySelector('#ideLadda');
            if (!form) return;
            observer.disconnect();
            form.closest('details').open = true;
            const files = new DataTransfer();
            files.items.add(new File(['Prov'], 'badplatser.txt', {type: 'text/plain'}));
            form.elements.fil.files = files.files;
            form.elements.not.value = 'Kontrollera tre badplatser';
            form.elements.not.focus();
        }).observe(document, {subtree: true, childList: true})""")
        p.goto("https://kommandobryggan.test/v3/#ideer")
        # Fas 2+3: "Behöver dig i Idéer" är borttagen; översikten börjar med "Läget i dag".
        p.locator(".of-lage").wait_for()
        self.assertEqual(p.locator("#ideLadda [name=fil]").evaluate("e => e.files[0]?.name"), "badplatser.txt")
        self.assertEqual(p.locator(":focus").input_value(), "Kontrollera tre badplatser")
        self.assertEqual(fel, [])

    def test_vantande_beslut_andas(self):
        p, fel = self._sida(BESLUT, "dark")
        namn = p.eval_on_selector(".beslut", "e => getComputedStyle(e).animationName")
        self.assertEqual(namn, "mcAndning")
        self.assertEqual(fel, [])

    def test_reduced_motion_inga_animationer_men_all_text(self):
        for url, texter in ((HEM, ("Hem", "beslut väntar på dig")), (BESLUT, ("Beslutskö", "Frisörbokning står still", "Merga kvitto 219"))):
            p, fel = self._sida(url, "dark", reduced_motion="reduce")
            self.assertEqual(p.evaluate("() => document.getAnimations().length"), 0, f"{url}: ingen rörelse")
            text = p.inner_text("body")
            for t in texter:
                self.assertIn(t, text, f"{url}: texten {t} finns kvar")
            self.assertEqual(fel, [])

    def test_mobil_utan_horisontell_rullning(self):
        for url in (HEM, BESLUT, EKONOMI, PORTFOLJ):
            p, fel = self._sida(url, "dark", viewport={"width": 390, "height": 844})
            bredd = p.evaluate("() => document.documentElement.scrollWidth")
            self.assertLessEqual(bredd, 390, f"{url}: sidan är {bredd} px bred")
            self.assertEqual(fel, [])

    def test_beslut_detaljlada_oppnas_och_esc_stanger(self):
        p, fel = self._sida(BESLUT, "dark")
        p.click("[data-beslut-detalj]")
        p.wait_for_selector("#mcLada.oppna", timeout=3000)
        self.assertEqual(p.get_attribute("#mcLada", "aria-hidden"), "false")
        self.assertIn("Frisörbokning står still", p.inner_text("#mcLada"))
        p.keyboard.press("Escape")
        p.wait_for_selector("#mcLada:not(.oppna)", state="attached", timeout=3000)
        self.assertEqual(p.get_attribute("#mcLada", "aria-hidden"), "true")
        self.assertEqual(fel, [])

    def test_hem_visar_ovriga_block_nar_pagar_nu_inte_svarar(self):
        p, fel = self._sida(EKONOMI)
        p.clock.install()
        p.evaluate("""() => {
            window.__ckHang = {zeus_pagar_nu:true};
            location.hash = '#hem';
        }""")
        p.clock.run_for(6200)
        self.assertTrue(p.get_by_role("heading", name="Väntar på dig", exact=True).is_visible())
        self.assertTrue(p.get_by_role("heading", name="Pengar", exact=True).is_visible())
        self.assertTrue(p.get_by_text("Agenternas arbete och driftkön kunde inte läsas.", exact=False).is_visible())
        self.assertEqual(fel, [])

    def test_hem_bevarar_oavhangig_kalla_nar_schema_inte_svarar(self):
        p, fel = self._sida(EKONOMI)
        p.clock.install()
        p.evaluate("""() => {
            window.__ckHang = {agent_schedules:true};
            location.hash = '#hem';
        }""")
        p.clock.run_for(6200)
        p.get_by_text("Under huven", exact=True).click()
        self.assertTrue(p.get_by_text("Okänt: Källan svarade inte i tid", exact=True).is_visible())
        self.assertTrue(p.get_by_text("Ingen tid loggad.", exact=True).is_visible())
        self.assertEqual(fel, [])

    def test_matrad_och_count_up_slutar_pa_last_varde(self):
        # Portföljens mätrad prövas i test-v3-o9.cjs; provdatan här har inga board_projects.
        for url in (HEM, EKONOMI):
            p, fel = self._sida(url, "dark")
            if url == HEM:
                detaljer = p.locator("details").filter(has=p.get_by_text("Under huven", exact=True))
                self.assertIsNone(detaljer.get_attribute("open"))
                self.assertFalse(detaljer.get_by_role("region", name="Nyckeltal").is_visible())
                detaljer.get_by_text("Under huven", exact=True).click()
                self.assertTrue(detaljer.get_by_role("region", name="Nyckeltal").is_visible())
            self.assertGreaterEqual(p.locator(".matrad .mat").count(), 3, f"{url}: mätraden finns")
            p.wait_for_timeout(800)
            for el in p.query_selector_all("[data-mc-tal][data-mc-varde]:not([data-mc-varde=''])"):
                self.assertNotEqual(el.inner_text().strip(), "", f"{url}: talet syns")
            self.assertEqual(fel, [])
        p, _ = self._sida(EKONOMI, "dark")
        p.wait_for_timeout(800)
        self.assertEqual(p.inner_text("[data-mc-tal='ek-kost']").replace("\u00a0", " ").strip(), "958 kr")

    def test_senaste_kort_och_scroll_under_vantande_omritning(self):
        # Routern har module-scope. Bryggan finns bara i detta provs fejkade HTML-svar.
        original = self.html
        marker = '// ---------- v3: inloggning och åtkomst ----------'.encode()
        self.assertEqual(original.count(marker), 1)
        self.html = original.replace(marker, b'window.__testOmritning={BYGGDA,visaRutt,omritaAktuell};\n' + marker)
        try:
            p, fel = self._sida(HEM)
        finally:
            self.html = original
        # Riktig DOM och native summary-klick/scroll-event, isolerad vy och inget produktionsanrop.
        p.evaluate("""async () => {
          const {BYGGDA,visaRutt,omritaAktuell}=window.__testOmritning;
          const vy=document.getElementById('vy');
          const html='<div style="height:600px"></div>'
            +'<details id="flight-open"><summary>Öppna under väntan</summary>Innehåll</details>'
            +'<details id="flight-close" open><summary>Stäng under väntan</summary>Innehåll</details>'
            +'<div style="height:3000px"></div>';
          BYGGDA.hem=async()=>{vy.innerHTML=html;};
          await visaRutt('#hem');window.scrollTo(0,420);
          BYGGDA.hem=()=>new Promise(resolve=>{
            window.__flightDone=()=>{vy.innerHTML=html;window.scrollTo(0,0);resolve();};
          });
          window.__flightPromise=omritaAktuell();
        }""")
        p.click('#flight-open summary')
        p.click('#flight-close summary')
        p.mouse.move(700, 500)
        p.mouse.wheel(0, 650)
        p.wait_for_function('window.scrollY > 600')
        # Låt webbläsaren leverera scroll-eventet innan nätväntan avslutas.
        p.evaluate('() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))')
        fore = p.evaluate('window.scrollY')
        self.assertGreater(fore, 600)
        p.evaluate('async () => { window.__flightDone(); await window.__flightPromise; }')
        self.assertTrue(p.locator('#flight-open').evaluate('e => e.open'))
        self.assertFalse(p.locator('#flight-close').evaluate('e => e.open'))
        self.assertAlmostEqual(p.evaluate('window.scrollY'), fore, delta=1)
        self.assertEqual(fel, [])


if __name__ == "__main__":
    unittest.main()
