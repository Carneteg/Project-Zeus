"""Mission Control-skinnet (O8, #495) i en riktig webbläsare.

Den byggda Kommandobryggan v3 körs i Chromium med samma fejkade Supabase som cockpitprovet
(tests/test_cockpit_live.py, radformer enligt kontrakten; inget når produktionen). Provet visar det
test-v3-design.cjs inte kan mäta:

  * kort har glas (backdrop-filter med blur) i mörkt tema och är platta i ljust tema;
    sidomeny och toppbar är platta i båda teman enligt den godkända designstudien 2026-11-07;
  * väntande beslut andas (animation på .beslut) i mörkt tema;
  * prefers-reduced-motion: inga animationer alls på Hem och i Beslutskön, och all text finns kvar;
  * mobil (390 px): ingen horisontell rullning, även i Ekonomi och Portfölj (O9);
  * O9 (#496): Beslutsköns detaljlåda öppnas, visar frågan och stängs med Esc; Hem och Ekonomi
    har mätraden, och count-up slutar på det lästa värdet.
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
        for tema in ("dark", "light"):
            p, fel = self._sida(HEM, tema)
            bf = p.eval_on_selector(".kort", "e => getComputedStyle(e).backdropFilter")
            if tema == "dark":
                self.assertIn("blur(", bf, f"kort är glas i mörkt tema ({bf})")
                self.assertNotIn("blur(0px)", bf)
            else:
                self.assertIn(bf, ("none", "blur(0px)"), f"kort är platta i ljust tema ({bf})")
            for sel in (".meny", ".topp"):
                bf = p.eval_on_selector(sel, "e => getComputedStyle(e).backdropFilter")
                self.assertEqual(bf, "none", f"{sel} är platt i {tema} enligt designstudien ({bf})")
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

    def test_matrad_och_count_up_slutar_pa_last_varde(self):
        # Portföljens mätrad prövas i test-v3-o9.cjs; provdatan här har inga board_projects.
        for url in (HEM, EKONOMI):
            p, fel = self._sida(url, "dark")
            self.assertGreaterEqual(p.locator(".matrad .mat").count(), 3, f"{url}: mätraden finns")
            p.wait_for_timeout(800)
            for el in p.query_selector_all("[data-mc-tal][data-mc-varde]:not([data-mc-varde=''])"):
                self.assertNotEqual(el.inner_text().strip(), "", f"{url}: talet syns")
            self.assertEqual(fel, [])
        p, _ = self._sida(EKONOMI, "dark")
        p.wait_for_timeout(800)
        self.assertEqual(p.inner_text("[data-mc-tal='ek-kost']").replace("\u00a0", " ").strip(), "958 kr")


if __name__ == "__main__":
    unittest.main()
