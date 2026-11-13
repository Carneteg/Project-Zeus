"""Mockade resor; kör via tests.test_cockpit_live.ForenkladBrygga (en insamlingsplats)."""
import unittest
from urllib.parse import urlparse



SEED = r"""
const D=window.__ckD,T=new Date().toISOString();
const setting=(nyckel,varde,typ='heltal')=>({nyckel,varde,standard:varde,typ,min:null,max:null,monster:null,enhet:null,beskrivning:nyckel,updated_at:T});
D.zeus_installningar=[setting('budget.manadstak_totalt_sek',5000),setting('automerge.max_risk','lag','text'),setting('nodstopp',false,'bool')];
D.zeus_workspaces=[{id:U(1),slug:'zeus',name:'Zeus',mandate:'autonom',status:'aktiv',monthly_budget_sek:5000,tillatna_leverantorer:['anthropic'],vaxel_pa:true,is_test:false,purpose:'Zeus',phase:null,rules:null,repo_url:null,database_ref:null,site_url:null,updated_at:T}];
D.zeus_providers=[{id:'anthropic',namn:'Anthropic',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:true,anteckning:null,updated_at:T},
{id:'openai',namn:'OpenAI',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:false,anteckning:null,updated_at:T}];
D.zeus_rad_katalog=[{id:'ekonom',namn:'Ekonom',roll:'expert',beskrivning:'Granskar ekonomin',aktiv:true,tillatna_arbetsytor:['zeus']}];
"""


class ForenkladBryggaResor:
    """Journeys collected by test_cockpit_live; this mixin is not collected twice."""
    def _svara(self, route):
        from tests import test_cockpit_live as fixture
        if urlparse(route.request.url).hostname == "esm.sh":
            stub = fixture.STUB.replace("export function createClient(){", SEED + "\nexport function createClient(){")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_installning_angra')return {data:{angrad:true,andringar:1},error:null};if(n==='zeus_contract_version')return {data:{nycklar:2,arbetsytor:2,vaxel:2,installningar:2},error:null};if(n==='is_admin')")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_bestallning_skapa'){if(window.__fkOrderFail)return {data:null,error:{message:'unconfirmed'}};if(window.__fkDelay)await new Promise(r=>window.__fkResolve=r);return {data:{bestallning_id:U(700),rad_id:U(701),mapp:'prov',experter:1,status:'utvardering'},error:null};}if(n==='is_admin')")
            stub = stub.replace("let first=0,last=Infinity;const k={", "let first=0,last=Infinity,write=null;const k={update(p){write=p;return k},delete(){write='delete';return k},")
            stub = stub.replace("select(){return k}", "select(cols){window.__fkSelects=(window.__fkSelects||[]).concat([[t,cols]]);return k}")
            stub = stub.replace("then(ok,nej){", "then(ok,nej){window.__fkReads=(window.__fkReads||[]).concat([t]);")
            stub = stub.replace("rows.sort((a,b)=>", "if(write){window.__fkWrites=(window.__fkWrites||[]).concat([t]);if(write==='delete')window.__ckD[t]=(window.__ckD[t]||[]).filter(r=>!rows.includes(r));else rows.forEach(r=>Object.assign(r,write));}rows.sort((a,b)=>")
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
                for width in (390, 761, 820, 1000, 1280):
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
        p.fill('#fkInstSok', 'automerge')
        self.assertTrue(p.locator('[data-inst="automerge.max_risk"]').is_visible())
        self.assertFalse(p.locator('[data-inst="budget.manadstak_totalt_sek"]').is_visible())
        p.evaluate("window.__fkSearchBefore=document.querySelector('#fkInstSok');window.dispatchEvent(new HashChangeEvent('hashchange'))")
        p.wait_for_function("document.querySelector('#fkInstSok')!==window.__fkSearchBefore&&document.querySelector('#fkInstSok')?.value==='automerge'")
        p.click('[data-fk-logg]')
        self.assertTrue(p.locator('#instLogg').is_visible())
        self.assertFalse(p.evaluate("window.__ckRpc.some(([n])=>!['is_admin','board_ladder_status','zeus_projekt_puls','zeus_modellanslutningar_lista','zeus_contract_version'].includes(n))"))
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

    def test_unconfirmed_order_acknowledgement_never_renders_home(self):
        p, errors = self._sida()
        p.fill('#hemBestallTitel', 'En obekräftad leverans')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Skapa en rapport med tydligt underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate("window.confirm=()=>true;window.__fkOrderFail=true")
        p.click('#hemBestallForm button[type="submit"]')
        p.wait_for_function("document.querySelector('#hemBestallStatus').textContent.includes('kunde inte bekräftas')")
        p.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        p.wait_for_selector('[data-hem-kontrollerat="bestall"]')
        p.evaluate("""() => {window.__homeFlashes=[];new MutationObserver(()=>{
          if(document.querySelector('#handerNu,#hemForlopp'))window.__homeFlashes.push(true);
        }).observe(document.querySelector('#vy'),{childList:true,subtree:true});}""")
        p.click('[data-hem-kontrollerat="bestall"]')
        p.wait_for_function("!document.querySelector('[data-hem-kontrollerat]')")
        self.assertEqual(p.evaluate('window.__homeFlashes'), [])
        self.assertEqual(p.evaluate('location.hash'), '#cockpit')
        self.assertTrue(p.locator('#ckSkal').is_visible())
        self.assertFalse(errors, errors)

    def test_saved_setting_preserves_advanced_panel_search_and_focus(self):
        p, errors = self._sida()
        p.click('.meny-primar a[href="#zeus/installningar"]')
        p.wait_for_selector('.fk-installningar')
        p.click('[data-fk-installning="budget.manadstak_totalt_sek"]')
        p.fill('#fkInstSok', 'budget.manadstak_totalt_sek')
        row=p.locator('[data-inst="budget.manadstak_totalt_sek"]')
        row.locator('input[data-column="varde"]').fill('5100')
        p.evaluate("window.confirm=()=>true;window.__fkOldForm=document.querySelector('[data-inst=\"budget.manadstak_totalt_sek\"] form')")
        row.locator('button[type="submit"]').click()
        p.wait_for_function("document.querySelector('.toast').textContent.includes('Sparad och loggad')")
        p.wait_for_function("(window.__fkWrites||[]).includes('zeus_installningar')&&document.querySelector('[data-inst=\"budget.manadstak_totalt_sek\"] form')!==window.__fkOldForm")
        p.wait_for_function("document.querySelector('[data-inst=\"budget.manadstak_totalt_sek\"] input').value==='5100'")
        self.assertTrue(p.locator('#fkAvancerat').evaluate('e=>e.open'))
        self.assertTrue(row.evaluate('e=>e.open'))
        self.assertEqual(p.input_value('#fkInstSok'), 'budget.manadstak_totalt_sek')
        self.assertTrue(row.locator('button[type="submit"]').evaluate('e=>e===document.activeElement'))
        self.assertFalse(errors, errors)

    def test_delete_and_undo_preserve_advanced_panel(self):
        for action in ('delete', 'undo'):
            with self.subTest(action=action):
                p, errors = self._sida()
                p.evaluate("""() => {const U=window.__ckU,T=new Date().toISOString();
                  window.confirm=()=>true;
                  window.__ckD.zeus_model_locks=[{id:U(4),workspace_id:U(1),klass:null,provider:'anthropic',model:'m1',orsak:'Test',giltig_till:'2030-01-01T00:00:00Z',created_at:T}];
                  window.__ckD.zeus_installning_logg=[{id:U(8),tabell:'zeus_installningar',nyckel:{nyckel:'budget.manadstak_totalt_sek'},handling:'update',fore:{varde:4900},efter:{varde:5000},andrade_falt:['varde'],aktor:'Ägaren',transaktion:11,angrar:null,created_at:T}];
                }""")
                p.click('.meny-primar a[href="#zeus/installningar"]')
                p.wait_for_selector('.fk-installningar')
                p.click('#fkAvancerat > summary')
                if action == 'delete':
                    p.click('[data-inst="modellas"] > summary')
                    p.click('[data-inst="modellas"] .inst-rad > summary')
                    button=p.locator('[data-inst-tabort]')
                else:
                    button=p.locator('[data-inst-angra]')
                p.evaluate('window.__fkOldAdvanced=document.querySelector("#fkAvancerat")')
                button.click()
                p.wait_for_function('document.querySelector("#fkAvancerat")!==window.__fkOldAdvanced')
                self.assertTrue(p.locator('#fkAvancerat').evaluate('e=>e.open'))
                if action == 'delete':
                    self.assertTrue(p.locator('[data-inst="modellas"]').evaluate('e=>e.open'))
                    self.assertEqual(p.locator('[data-inst-tabort]').count(), 0)
                else:
                    self.assertTrue(p.evaluate("!!document.activeElement.closest('#instLogg')"))
                self.assertFalse(errors, errors)

    def test_setting_shortcut_retains_keyboard_tab_stop(self):
        p, errors = self._sida()
        p.click('.meny-primar a[href="#zeus/installningar"]')
        p.wait_for_selector('.fk-installningar')
        p.click('[data-fk-installning="budget.manadstak_totalt_sek"]')
        summary=p.locator('[data-inst="budget.manadstak_totalt_sek"] > summary')
        self.assertNotEqual(summary.get_attribute('tabindex'), '-1')
        self.assertTrue(summary.evaluate('e=>e===document.activeElement'))
        p.keyboard.press('Tab')
        p.keyboard.press('Shift+Tab')
        self.assertTrue(summary.evaluate('e=>e===document.activeElement'))
        self.assertFalse(errors, errors)

    def test_cockpit_reads_only_its_summary_sources_and_links_decisions(self):
        p, errors = self._sida()
        self.assertEqual(p.evaluate("window.__fkReads.filter(t=>['zeus_bestallning_status','zeus_tidslogg','zeus_agartid_vecka'].includes(t))"), [])
        self.assertEqual(p.evaluate("(window.__fkSelects||[]).filter(([t,c])=>t==='agent_tasks'&&c==='id,status')"), [])
        before=p.evaluate("window.__fkReads.filter(t=>t==='zeus_rad_katalog').length")
        p.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        p.wait_for_function("n=>window.__fkReads.filter(t=>t==='zeus_rad_katalog').length>n", arg=before)
        p.click('.fk-mer a[href="#beslut"]')
        p.wait_for_selector('#vyRubrik:has-text("Beslutskö")')
        self.assertFalse(errors, errors)


if __name__ == '__main__':
    unittest.main(module="tests.test_cockpit_live")
