"""Mockade resor; kör via tests.test_cockpit_live.ForenkladBrygga (en insamlingsplats)."""
import unittest
from urllib.parse import urlparse



SEED = r"""
const D=window.__ckD,T=new Date().toISOString();
const setting=(nyckel,varde,typ='heltal')=>({nyckel,varde,standard:varde,typ,min:null,max:null,monster:null,enhet:null,beskrivning:nyckel,updated_at:T});
D.zeus_installningar=[setting('budget.manadstak_totalt_sek',5000),setting('automerge.max_risk','lag','text'),setting('nodstopp',false,'bool')];
// 1 500 är Zeus egen drift. 5 000 är bara det gemensamma taket, så ett oläsligt tak inte kan dölja sig bakom driftbudgeten.
D.zeus_workspaces=[{id:U(1),slug:'zeus',name:'Zeus',mandate:'autonom',status:'aktiv',monthly_budget_sek:1500,tillatna_leverantorer:['anthropic'],vaxel_pa:true,is_test:false,purpose:'Zeus',phase:null,rules:null,repo_url:null,database_ref:null,site_url:null,updated_at:T}];
D.zeus_providers=[{id:'anthropic',namn:'Anthropic',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:true,anteckning:null,updated_at:T},
{id:'openai',namn:'OpenAI',region:'us',nyckelformat:'api_nyckel',personuppgifter_ok:true,aktiv:false,anteckning:null,updated_at:T}];
D.zeus_rad_katalog=[{id:'ekonom',namn:'Ekonom',roll:'expert',beskrivning:'Granskar ekonomin',aktiv:true,tillatna_arbetsytor:['zeus']}];
// K9 (#1153): en funktionsbeställning som inställningssökningen (#1149) ska hitta.
D.zeus_funktion_bestallning=[{id:U(900),vad:'Sökbar funktionsbeställning',varfor:'Svårt att hitta',prioritet:'hog',lage:'byggplan',byggplan_uppgift:'K7',pr_url:null,skapad_at:T,uppdaterad_at:null}];
"""


# En omläsning tvingas som i test_cockpit_live.LAS_NU: lässlingorna åldras och fliken säger att den syns (09-lasrytm.js).
class ForenkladBryggaResor:
    """Journeys collected by test_cockpit_live; this mixin is not collected twice."""
    def _svara(self, route):
        from tests import test_cockpit_live as fixture
        if urlparse(route.request.url).hostname == "esm.sh":
            stub = fixture.STUB.replace("export function createClient(){", SEED + "\nexport function createClient(){")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_installning_angra')return {data:{angrad:true,andringar:1},error:null};if(n==='zeus_contract_version')return {data:{nycklar:2,arbetsytor:2,vaxel:2,installningar:2},error:null};if(n==='is_admin')")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_bestallning_skapa'){if(window.__fkOrderFail||window.__fkOrderError)return {data:null,error:{message:'unconfirmed'}};if(window.__fkDelay)await new Promise(r=>window.__fkResolve=r);return {data:{bestallning_id:U(700),rad_id:U(701),mapp:'prov',experter:1,status:'utvardering'},error:null};}if(n==='is_admin')")
            stub = stub.replace("let first=0,last=Infinity;const k={", "let first=0,last=Infinity,write=null;const k={update(p){write=p;return k},delete(){write='delete';return k},")
            stub = stub.replace("select(){return k}", "select(cols){window.__fkSelects=(window.__fkSelects||[]).concat([[t,cols]]);return k}")
            stub = stub.replace("then(ok,nej){", "then(ok,nej){window.__fkReads=(window.__fkReads||[]).concat([t]);")
            stub = stub.replace("rows.sort((a,b)=>", "if(write){window.__fkWrites=(window.__fkWrites||0)+1;window.__fkWriteTables=(window.__fkWriteTables||[]).concat([t]);if(write==='delete')window.__ckD[t]=(window.__ckD[t]||[]).filter(r=>!rows.includes(r));else rows.forEach(r=>Object.assign(r,write));}rows.sort((a,b)=>")
            return route.fulfill(content_type="application/javascript", body=stub)
        return fixture.CockpitLive._svara(self, route)

    def test_settings_search_finds_function_orders_and_links_to_beslut(self):
        # K9 (#1153) krav 4: sökningen (#1149) hittar beställningarna och leder till raden i Beslut.
        p, errors = self._sida()
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#zeus/installningar\"]')
        p.wait_for_selector('.fk-installningar')
        p.click('#fkAvancerat > summary')
        p.fill('#fkInstSok', 'sökbar funktionsbeställning')
        lank = p.locator('#fkBestTraffar a[data-fb-ga]')
        self.assertEqual(lank.count(), 1)
        self.assertEqual(lank.inner_text(), 'Sökbar funktionsbeställning')
        self.assertIn('I byggplanen', p.locator('#fkBestTraffar').inner_text())
        self.assertIn('1 funktionsbeställning matchar', p.locator('#fkInstAntal').inner_text())
        rad = p.evaluate('window.__ckU(900)')
        lank.click()
        p.wait_for_function("location.hash==='#beslut'")
        p.wait_for_function("document.activeElement?.getAttribute('data-fb-rad')===" + repr(rad))
        self.assertEqual(p.locator('#fbSektion input[type="search"]').count(), 0)
        self.assertFalse(errors, errors)

    def test_navigation_layout_and_both_themes(self):
        for theme in ("dark", "light"):
            with self.subTest(theme=theme):
                p, errors = self._sida(tema=theme)
                p.goto('https://kommandobryggan.test/v3/')
                # Roten öppnar Idag. Toppmenyn har tre val och Under huven (Tobias 2026-12-24). Idag bär antalet beslut ur
                # källan (okänt '?', dolt tills det lästs).
                p.wait_for_selector('#idagBeslut')
                # Arbetsytan steg 3 (Tobias 2026-12-14, mockupen): Beslut och Händer nu överst, modellerna med Pågår nu och Kostnad i dag bredvid (2026-12-19), projekten, Zeus.
                self.assertEqual(p.locator('.idag-del h2').all_text_contents(), ['Beslut', 'Händer nu', 'Modellerna just nu', 'Pågår nu', 'Kostnad i dag', 'Projekt', 'Zeus'])
                self.assertEqual(p.locator('#idagHalsa h3').all_text_contents(), ['Zeus-notiser', 'Drift och hälsa'])
                self.assertEqual(p.locator('#agarNotiser').count(), 0)
                p.wait_for_function("document.querySelector('#vantarAntal')?.textContent==='2'")
                self.assertEqual(p.locator('#meny a').evaluate_all("es=>es.map(e=>e.hash)"), ['#idag', '#portfolj', '#cockpit'])
                self.assertEqual(p.locator('#stoppaZeus').inner_text(), 'Stoppa Zeus')
                for lank in p.locator('.topp a, .topp button').all()[1:]:
                    self.assertGreaterEqual(lank.bounding_box()['height'], 44)
                p.click('#underHuven')
                p.wait_for_selector('.uh-rad')
                self.assertEqual(p.locator('.uh-rad').count(), 9)
                p.fill('#uhSok', 'nyckel')
                self.assertEqual(p.locator('.uh-rad b').all_text_contents()[0], 'Modeller och nycklar')
                self.assertEqual(p.locator('#uhSok').evaluate('e=>e===document.activeElement'), True)
                p.click('#meny a[href="#cockpit"]')
                p.wait_for_selector('#ckSkal')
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
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#zeus/installningar\"]')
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
        self.assertFalse(p.evaluate("window.__ckRpc.some(([n])=>!['is_admin','board_ladder_status','zeus_projekt_puls','zeus_projektens_lage','zeus_modellanslutningar_lista','zeus_contract_version','zeus_agarlage'].includes(n))"))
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
        p.evaluate("window.__ckErrors={zeus_installningar:'denied',agent_schedules:'denied'};for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))")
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
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#ekonomi\"]')
        p.wait_for_selector('#vyRubrik:has-text("Ekonomi")')
        p.evaluate("async()=>{window.__fkResolve();await new Promise(r=>setTimeout(r,0));}")
        self.assertEqual(p.locator('#hemBestall').count(), 0, 'Ett sent svar får inte rita Hem över Ekonomi')
        self.assertEqual(p.locator('#ckSkal').count(), 0)
        self.assertEqual(p.evaluate("window.__ckRpc.filter(([n])=>n==='zeus_bestallning_skapa').length"), 1)
        p.click('#meny a[href="#cockpit"]')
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
        p.evaluate("for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))")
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
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#zeus/installningar\"]')
        p.wait_for_selector('.fk-installningar')
        p.click('[data-fk-installning="budget.manadstak_totalt_sek"]')
        p.fill('#fkInstSok', 'budget.manadstak_totalt_sek')
        row=p.locator('[data-inst="budget.manadstak_totalt_sek"]')
        row.locator('input[data-column="varde"]').fill('5100')
        p.evaluate("window.confirm=()=>true;window.__fkOldForm=document.querySelector('[data-inst=\"budget.manadstak_totalt_sek\"] form')")
        row.locator('button[type="submit"]').click()
        p.wait_for_function("document.querySelector('.toast').textContent.includes('Sparad och loggad')")
        p.wait_for_function("(window.__fkWriteTables||[]).includes('zeus_installningar')&&document.querySelector('[data-inst=\"budget.manadstak_totalt_sek\"] form')!==window.__fkOldForm")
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
                p.click('#underHuven')
                p.click('.uh-rad[href=\"#zeus/installningar\"]')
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
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#zeus/installningar\"]')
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
        p.evaluate("for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))")
        p.wait_for_function("n=>window.__fkReads.filter(t=>t==='zeus_rad_katalog').length>n", arg=before)
        p.click('.fk-mer a[href="#beslut"]')
        p.wait_for_selector('#vyRubrik:has-text("Beslutskö")')
        self.assertFalse(errors, errors)


    def test_confirmed_setting_keeps_advanced_and_setting_open(self):
        p, errors = self._sida()
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#zeus/installningar\"]')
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
        p.click('#meny a[href="#cockpit"]')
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
    def test_new_draft_survives_an_older_successful_order_reply(self):
        p, errors = self._sida()
        p.fill('#hemBestallTitel', 'Den första leveransen')
        p.press('#hemBestallTitel', 'Enter')
        p.fill('#hemBestallFraga', 'Skapa en rapport med tydligt underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate('window.__fkDelay=true;window.confirm=()=>true')
        p.click('#hemBestallForm button[type="submit"]')
        p.wait_for_function("typeof window.__fkResolve==='function'")
        p.fill('#hemBestallTitel', 'Det nya oskickade utkastet')
        p.fill('#hemBestallFraga', 'Ny text som ska bevaras efter det gamla svaret')
        p.uncheck('#hemBestallForm input[name="skill"]')
        p.evaluate('window.__fkResolve()')
        p.wait_for_function("document.querySelector('.toast').textContent.includes('Beställningen är skapad')")
        p.evaluate("() => new Promise(resolve=>requestAnimationFrame(resolve))")
        self.assertEqual(p.input_value('#hemBestallTitel'), 'Det nya oskickade utkastet')
        self.assertEqual(p.input_value('#hemBestallFraga'), 'Ny text som ska bevaras efter det gamla svaret')
        self.assertFalse(p.is_checked('#hemBestallForm input[name="skill"]'))
        self.assertEqual(p.evaluate("window.__ckRpc.filter(([n])=>n==='zeus_bestallning_skapa').length"), 1)
        self.assertFalse(errors, errors)

    def test_landing_decision_count_refreshes_and_failure_is_unknown(self):
        p, errors = self._sida()
        p.wait_for_function("document.querySelector('#vantarAntal')?.textContent==='2'")
        self.assertTrue(p.locator('#vantarAntal').is_visible())
        p.click('#underHuven')
        p.click('.uh-rad[href=\"#ekonomi\"]')
        p.click('#meny a[href="#cockpit"]')
        p.wait_for_function("document.querySelector('#vantarAntal').textContent==='2'")
        p.evaluate("window.__ckErrors={zeus_beslutsko:'denied'};for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))")
        p.wait_for_function("document.querySelector('#vantarAntal').getAttribute('aria-label')?.includes('okänt')")
        self.assertTrue(p.locator('#vantarAntal').is_visible())
        self.assertEqual(p.locator('#vantarAntal').text_content(), '?')
        self.assertEqual(p.locator('#vantarAntal').get_attribute('title'), 'Antal beslut som väntar på dig är okänt')
        self.assertFalse(errors, errors)

    def test_late_read_error_after_navigation_keeps_current_count(self):
        # Qodo på #775: en äldre läsning som faller efter ett vybyte får inte skriva "?" över den nya vyns antal
        # eller rita över den nya vyn.
        for start, mal in (('hem', 'beslut'), ('beslut', 'hem')):
            with self.subTest(start=start, mal=mal):
                p, errors = self._sida()
                p.evaluate("window.__ckErrors={};window.__ckRelease=null;window.__ckGateOnce={zeus_beslutsko:new Promise(r=>window.__ckRelease=r)};location.hash='#"+start+"'")
                p.wait_for_function("typeof window.__ckRelease==='function' && !window.__ckGateOnce.zeus_beslutsko")
                p.evaluate("window.__ckD.zeus_beslutsko=window.__ckD.zeus_beslutsko.slice(0,1);location.hash='#"+mal+"'")
                p.wait_for_function("document.querySelector('#vantarAntal').textContent==='1'")
                p.evaluate("window.__ckErrors={zeus_beslutsko:'denied'};window.__ckRelease()")
                p.wait_for_timeout(300)
                self.assertEqual(p.locator('#vantarAntal').text_content(), '1')
                self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '1 beslut väntar på dig')
                self.assertEqual(p.evaluate("location.hash"), '#'+mal)
                # Den nya vyn står kvar: den äldre läsningen ritade inte över den.
                self.assertEqual(p.locator('#vy #beslutStatus' if mal == 'beslut' else '#vy #hemBestall').count(), 1)
                p.evaluate("window.__ckErrors={}")
                self.assertFalse(errors, errors)

    def test_late_success_after_navigation_keeps_current_view(self):
        # Även ett lyckat sent svar får inte skriva över det nyss verifierade antalet.
        for start, mal in (('hem', 'beslut'), ('beslut', 'hem')):
            with self.subTest(start=start, mal=mal):
                p, errors = self._sida()
                p.evaluate("window.__ckOldQueue=[...window.__ckD.zeus_beslutsko];window.__ckErrors={};window.__ckRelease=null;window.__ckGateOnce={zeus_beslutsko:new Promise(r=>window.__ckRelease=r)};location.hash='#"+start+"'")
                p.wait_for_function("typeof window.__ckRelease==='function' && !window.__ckGateOnce.zeus_beslutsko")
                p.evaluate("window.__ckD.zeus_beslutsko=window.__ckD.zeus_beslutsko.slice(0,1);location.hash='#"+mal+"'")
                p.wait_for_function("document.querySelector('#vantarAntal').textContent==='1'")
                p.evaluate("window.__ckD.zeus_beslutsko=window.__ckOldQueue;window.__ckErrors={};window.__ckRelease()")
                p.wait_for_timeout(300)
                self.assertEqual(p.locator('#vantarAntal').text_content(), '1')
                self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '1 beslut väntar på dig')
                self.assertEqual(p.evaluate("location.hash"), '#'+mal)
                # Den nya vyn står kvar: den äldre läsningen ritade inte över den.
                self.assertEqual(p.locator('#vy #beslutStatus' if mal == 'beslut' else '#vy #hemBestall').count(), 1)
                p.evaluate("window.__ckErrors={}")
                self.assertFalse(errors, errors)

    def test_decision_count_label_follows_home_queue_and_read_errors(self):
        p, errors = self._sida()
        # Fas 2+3: antalet står på Idag i menyn (#vantarAntal, källan zeus_agarlage); #beslutAntal finns inte längre.
        p.wait_for_function("document.querySelector('#vantarAntal')?.getAttribute('aria-label')==='2 beslut väntar på dig'")
        p.evaluate("window.__ckD.zeus_beslutsko=window.__ckD.zeus_beslutsko.slice(0,1);location.hash='#hem'")
        p.wait_for_selector('#hemBestall')
        # 420: antalet är källans och läses om efter vyns läsning.
        p.wait_for_function("document.querySelector('#vantarAntal').textContent==='1'")
        self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '1 beslut väntar på dig')
        p.evaluate("window.__ckD.zeus_beslutsko=[];location.hash='#beslut'")
        p.wait_for_function("document.querySelector('#vantarAntal').textContent==='0'")
        self.assertTrue(p.locator('#vantarAntal').is_hidden())
        self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '0 beslut väntar på dig')
        for route in ('hem', 'beslut'):
            with self.subTest(route=route):
                p.evaluate("window.__ckErrors={zeus_beslutsko:'denied'};location.hash='#"+route+"'")
                p.wait_for_function("document.querySelector('#vantarAntal').textContent==='?'")
                self.assertTrue(p.locator('#vantarAntal').is_visible())
                self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), 'Antal beslut som väntar på dig är okänt')
                p.evaluate("window.__ckErrors={};for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))")
                p.wait_for_function("document.querySelector('#vantarAntal').textContent==='0'")
                self.assertEqual(p.locator('#vantarAntal').get_attribute('title'), '0 beslut väntar på dig')
        self.assertFalse(errors, errors)


if __name__ == '__main__':
    unittest.main(module="tests.test_cockpit_live")
