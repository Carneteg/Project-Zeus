"""November 12 design: real browser, existing mocked reads, no production requests."""
import unittest
from urllib.parse import urlparse

from tests import test_cockpit_live as fixture


SEED = r"""
const D=window.__ckD,T=new Date().toISOString();
const setting=(nyckel,varde,typ='heltal')=>({nyckel,varde,standard:varde,typ,min:null,max:null,monster:null,enhet:null,beskrivning:nyckel,updated_at:T});
D.zeus_installningar=[setting('budget.manadstak_totalt_sek',5000),setting('automerge.max_risk','lag','text'),setting('nodstopp',false,'bool')];
D.zeus_workspaces=[{id:U(1),slug:'zeus',name:'Zeus',mandate:'autonom',status:'aktiv',monthly_budget_sek:5000,tillatna_leverantorer:['anthropic'],vaxel_pa:true,is_test:false,purpose:'Zeus',phase:null,rules:null,repo_url:null,database_ref:null,site_url:null,updated_at:T}];
D.zeus_providers=[{id:'anthropic',namn:'Anthropic',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:true,anteckning:null,updated_at:T},
{id:'openai',namn:'OpenAI',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:false,anteckning:null,updated_at:T}];
D.zeus_rad_katalog=[{id:'ekonom',namn:'Ekonom',roll:'expert',beskrivning:'Granskar ekonomin',aktiv:true,tillatna_arbetsytor:['zeus']}];
"""


@unittest.skipUnless(fixture.HAR_PLAYWRIGHT, "Playwright krävs")
class ForenkladBrygga(unittest.TestCase):
    setUpClass = classmethod(fixture.CockpitLive.setUpClass.__func__)
    tearDownClass = classmethod(fixture.CockpitLive.tearDownClass.__func__)
    _kontext = fixture.CockpitLive._kontext
    _sida = fixture.CockpitLive._sida

    def _svara(self, route):
        if urlparse(route.request.url).hostname == "esm.sh":
            stub = fixture.STUB.replace("export function createClient(){", SEED + "\nexport function createClient(){")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_contract_version')return {data:{nycklar:2,arbetsytor:2,vaxel:2,installningar:2},error:null};if(n==='is_admin')")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_bestallning_skapa'){if(window.__fkDelay)await new Promise(r=>window.__fkResolve=r);return {data:{bestallning_id:U(700),rad_id:U(701),mapp:'prov',experter:1,status:'utvardering'},error:null};}if(n==='is_admin')")
            stub = stub.replace("if(n==='zeus_bestallning_skapa'){", "if(n==='zeus_bestallning_skapa'){if(window.__fkOrderError)return {data:null,error:'unconfirmed'};")
            stub = stub.replace("const f=[],orders=[];", "let patch=null;const f=[],orders=[];")
            stub = stub.replace("select(){return k}", "select(){return k},update(v){patch=v;return k}")
            stub = stub.replace("rows.sort((a,b)=>", "if(patch){rows.forEach(r=>Object.assign(r,patch));window.__fkWrites=(window.__fkWrites||0)+1;}rows.sort((a,b)=>")
            return route.fulfill(content_type="application/javascript", body=stub)
        return fixture.CockpitLive._svara(self, route)

    def test_navigation_layout_and_both_themes(self):
        for theme in ("dark", "light"):
            with self.subTest(theme=theme):
                p, errors = self._sida(tema=theme)
                p.goto('https://kommandobryggan.test/v3/')
                p.wait_for_selector('#ckSkal')
                self.assertEqual(p.locator('.meny-primar a').all_text_contents(), ['◎Zeus', '▦Projekt', '↗Ekonomi', '⚙Inställningar'])
                self.assertEqual(p.locator('.meny-primar a').evaluate_all("es=>es.map(e=>e.hash)"), ['#cockpit', '#portfolj', '#ekonomi', '#zeus/installningar'])
                p.click('.fk-mer [data-ck-nod="kp"]')
                self.assertIn('Händelseloggen', p.locator('#ckLada h3').inner_text())
                p.keyboard.press('Escape')
                for width in (390, 768, 1280):
                    p.set_viewport_size({'width': width, 'height': 900})
                    self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), width + 1)
                    self.assertGreater(p.locator('#ckAtgarder').bounding_box()['y'], p.locator('.ck-map-panel').bounding_box()['y'])
                    self.assertGreater(p.locator('#hemBestall').bounding_box()['y'], p.locator('#ckAtgarder').bounding_box()['y'])
                self.assertFalse(errors, errors)

    def test_settings_shortcuts_search_and_no_write(self):
        p, errors = self._sida()
        p.click('.meny-primar a[href="#zeus/installningar"]')
        p.wait_for_selector('.fk-installningar')
        self.assertIn('5\u00a0000', p.locator('.fk-installningar').inner_text())
        self.assertIn('1 av 2 på', p.locator('.fk-installningar').inner_text())
        self.assertFalse(p.locator('#fkAvancerat').evaluate('e=>e.open'))
        p.click('[data-fk-installning="budget.manadstak_totalt_sek"]')
        self.assertTrue(p.locator('[data-inst="budget.manadstak_totalt_sek"]').evaluate('e=>e.open'))
        summary = p.locator('[data-inst="budget.manadstak_totalt_sek"] > summary')
        self.assertTrue(summary.evaluate('e=>e===document.activeElement'))
        self.assertGreaterEqual(summary.evaluate('e=>e.tabIndex'), 0)
        p.fill('#fkInstSok', 'automerge')
        self.assertTrue(p.locator('[data-inst="automerge.max_risk"]').is_visible())
        self.assertFalse(p.locator('[data-inst="budget.manadstak_totalt_sek"]').is_visible())
        p.evaluate("window.__fkSearchBefore=document.querySelector('#fkInstSok');window.dispatchEvent(new HashChangeEvent('hashchange'))")
        p.wait_for_function("document.querySelector('#fkInstSok')!==window.__fkSearchBefore&&document.querySelector('#fkInstSok')?.value==='automerge'")
        p.click('[data-fk-logg]')
        self.assertTrue(p.locator('#instLogg').is_visible())
        self.assertFalse(p.evaluate("window.__ckRpc.some(([n])=>!['is_admin','board_ladder_status','zeus_projekt_puls','zeus_modellanslutningar_lista','zeus_contract_version'].includes(n))"))
        self.assertFalse(errors, errors)

    def test_confirmed_setting_keeps_advanced_and_setting_open(self):
        p, errors = self._sida()
        p.click('.meny-primar a[href="#zeus/installningar"]')
        p.wait_for_selector('.fk-installningar')
        p.click('[data-fk-installning="budget.manadstak_totalt_sek"]')
        form = p.locator('[data-inst-form="budget.manadstak_totalt_sek"]')
        form.locator('input').first.fill('4500')
        p.evaluate('window.confirm=()=>true')
        form.locator('button[type="submit"]').click()
        p.wait_for_function("window.__fkWrites===1&&document.querySelector('.fk-installningar').textContent.includes('4\\u00a0500')")
        self.assertTrue(p.locator('#fkAvancerat').evaluate('e=>e.open'))
        self.assertTrue(p.locator('[data-inst="budget.manadstak_totalt_sek"]').evaluate('e=>e.open'))
        self.assertTrue(form.is_visible())
        self.assertFalse(errors, errors)

    def test_unconfirmed_order_ack_never_draws_home_in_cockpit(self):
        p, errors = self._sida()
        p.fill('#hemBestallTitel', 'En osäker leverans')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Skapa en rapport med tydligt underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate('window.__fkOrderError=true;window.confirm=()=>true')
        p.click('#hemBestallForm button[type="submit"]')
        p.wait_for_selector('#hemBestallStatus:has-text("kunde inte bekräftas")')
        p.click('.fk-mer a[href="#hem"]')
        p.wait_for_selector('[data-hem-kontrollerat="bestall"]')
        p.click('.meny-primar a[href="#cockpit"]')
        p.wait_for_selector('#ckSkal [data-hem-kontrollerat="bestall"]', state='attached')
        if not p.locator('[data-hem-kontrollerat="bestall"]').is_visible():
            p.locator('#hemBestallForm details > summary').click()
        p.evaluate("""window.__fkHomeDraws=0;
          new MutationObserver(()=>{if(document.querySelector('#handerNu,#hemForlopp'))window.__fkHomeDraws++;})
            .observe(document.querySelector('#vy'),{childList:true,subtree:true});""")
        p.click('[data-hem-kontrollerat="bestall"]')
        p.wait_for_function("!document.querySelector('[data-hem-kontrollerat=bestall]')")
        self.assertEqual(p.evaluate('window.__fkHomeDraws'), 0)
        self.assertTrue(p.locator('#ckSkal').is_visible())
        self.assertEqual(p.evaluate('location.hash'), '#cockpit')
        self.assertEqual(p.evaluate("window.__ckRpc.filter(([n])=>n==='zeus_bestallning_skapa').length"), 1)
        self.assertFalse(errors, errors)

    def test_order_draft_survives_full_map_redraw_and_cancel(self):
        p, errors = self._sida()
        p.fill('#hemBestallTitel', 'En tydlig leverans')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Bygg en tydlig rapport med underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.click('[data-ck-zoom="in"]')
        self.assertEqual(p.input_value('#hemBestallTitel'), 'En tydlig leverans')
        self.assertEqual(p.input_value('#hemBestallFraga'), 'Bygg en tydlig rapport med underlag')
        self.assertTrue(p.is_checked('#hemBestallForm input[name="skill"]'))
        p.click('#hemBestallForm button[type="submit"]')  # fixture dismisses the cost confirmation
        self.assertFalse(p.evaluate("window.__ckRpc.some(([n])=>n==='zeus_bestallning_skapa')"))
        self.assertEqual(p.input_value('#hemBestallTitel'), 'En tydlig leverans')
        self.assertFalse(errors, errors)

    def test_unknown_summary_and_read_only_protected_routes(self):
        p, errors = self._sida()
        p.evaluate("window.__ckErrors={zeus_installningar:'denied',agent_schedules:'denied'};document.dispatchEvent(new Event('visibilitychange'))")
        p.wait_for_function("document.querySelector('.fk-system').textContent.includes('Nödstopp: okänt')")
        self.assertIn('Okänt', p.locator('.fk-system').inner_text())
        self.assertEqual(p.locator('.fk-system [data-nodstopp],.fk-system [data-automerge]').count(), 0)
        p.evaluate("location.hash='#zeus/installningar'")
        p.wait_for_selector('.fk-installningar')
        self.assertIn('Okänt', p.locator('.fk-installningar').inner_text())
        self.assertNotIn('5\u00a0000', p.locator('.fk-installningar').inner_text())
        self.assertFalse(errors, errors)

    def test_confirmed_order_keeps_current_view_and_does_not_duplicate(self):
        p, errors = self._sida()
        p.fill('#hemBestallTitel', 'En bekräftad leverans')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Skapa en tydlig leverans med underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate("window.__fkDelay=true;window.confirm=()=>true")
        p.click('#hemBestallForm button[type="submit"]')
        p.wait_for_function("typeof window.__fkResolve==='function'")
        p.click('.meny-primar a[href="#ekonomi"]')
        p.wait_for_selector('#vyRubrik:has-text("Ekonomi")')
        p.evaluate("async()=>{window.__fkResolve();await new Promise(r=>setTimeout(r,0));}")
        self.assertEqual(p.locator('#hemBestall').count(), 0, 'Ett sent svar får inte rita Hem över Ekonomi')
        self.assertEqual(p.locator('#ckSkal').count(), 0)
        self.assertEqual(p.evaluate("window.__ckRpc.filter(([n])=>n==='zeus_bestallning_skapa').length"), 1)
        p.click('.meny-primar a[href="#cockpit"]')
        p.wait_for_selector('#ckSkal')
        p.fill('#hemBestallTitel', 'Nästa tydliga leverans')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Skapa nästa rapport med tydligt underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate('window.__fkDelay=false')
        p.click('#hemBestallForm button[type="submit"]')
        p.wait_for_function("document.querySelector('#hemBestallTitel')?.value===''")
        self.assertTrue(p.locator('#ckSkal').is_visible())
        self.assertEqual(p.evaluate("window.__ckRpc.filter(([n])=>n==='zeus_bestallning_skapa').length"), 2)
        self.assertFalse(errors, errors)


if __name__ == '__main__':
    unittest.main()
