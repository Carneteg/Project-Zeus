"""Mockade resor; kör via tests.test_cockpit_live.ForenkladBrygga (en insamlingsplats)."""
import unittest
from urllib.parse import urlparse

# Som i test_cockpit_live: en omläsning av den öppna sidan, direkt eller med styrd klocka.
LAS_NU = "for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))"
LAS_MS = 35000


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
# Idag (Tobias 2026-12-24): beslut av de slag som kan vänta, med påhittat innehåll. Körs innan sidan läses om.
IDAG_JS = r"""() => { const D=window.__ckD,U=window.__ckU,min=m=>new Date(Date.now()-m*60000).toISOString(),P=U(9);
 const ko=(id,kalla,rubrik,x)=>({kalla,id:U(id),niva:'projekt',project_id:P,projekt:'Exempelprojektet',rubrik,beskrivning:null,prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:min(id-900),svar:'zeus_agarbeslut_svara',...x});
 D.zeus_beslutsko=[ko(960,'agarbeslut','Har testpersonerna provat hela flödet?',{beskrivning:'Nästa steg bygger på att flödet är provat.'}),
  ko(950,'produktforslag','Produktförslag version 3',{beskrivning:'En enkel tjänst för inbjudna testpersoner. Testet är stängt för allmänheten.',belopp_sek:20,svar:'zeus_produktforslag_svara'}),
  ko(940,'eskalering','Budgeten är slut',{niva:'zeus',project_id:null,projekt:null,svar:'zeus_eskalering_svara'}),
  ko(930,'ide','En ny idé',{niva:'zeus',project_id:null,projekt:null,svar:'zeus_ide_besluta'})];
 D.zeus_agarbeslut=[{id:U(960),typ:'ovrigt',status:'vantar',project_id:P,vid_ja:'Testet är gjort. Zeus går vidare.',vid_nej:'Testet återstår.',rekommendation:'Svara Ja när alla har provat.',fragat_av:'zeus',bunt:null}];
 D.zeus_produktforslag=[{id:U(950),project_id:P,version:3,status:'forslag',vad:'En enkel tjänst',for_vem:'Testpersoner',krav:[],kostnad_sek:20,tid_dagar:3,skapad_at:min(50)}];
 D.board_projects=[{id:U(99),slug:'project-zeus',name:'Zeus',status:'aktiv',phase:null},{id:P,slug:'exempel',name:'Exempelprojektet',status:'aktiv',phase:'Bygge'}];
 D.zeus_eskaleringar_oppna=[{eskalering_id:U(940),bestallning_id:U(941),titel:'Rapporten',kod:'budget_slut',fraga:'Budgeten är slut',created_at:min(40)}];
 D.zeus_pagar_nu=[{typ:'drift',nummer:999,agent:null,rubrik:'Migration 999 väntar på ditt ja',uppdaterad_at:min(30),kalla_at:min(2)}];
 if(!D.zeus_installningar.some(r=>r.nyckel==='vaxel.manadstak_sek'))D.zeus_installningar.push({...D.zeus_installningar[0],nyckel:'vaxel.manadstak_sek',varde:2000});
 window.__ckAgarlage=D=>{const p=D.zeus_beslutsko.map(r=>'ko-'+r.id).concat(D.zeus_pagar_nu.map(r=>'drift-'+r.nummer)).map(nyckel=>({nyckel,kalla:'ko',klass:'beslut',orsak:'',osaker:false}));
  const tak=n=>({kalla:'prov',forbrukat_sek:n,forbrukat_status:'faktisk',kvar_sek:1}),projekt=(id,projekt,lage,nasta_steg)=>({project_id:id,projekt,station:'bygg',station_nr:4,stationer:5,fas:'Bygge',fas_steg:2,motsagelser:[],lage,vem:'zeus',antal_vantar:0,nasta_steg});
  return {version:420,genererad_at:new Date().toISOString(),vantar:{antal:p.length,hanteras:0,kallor:{ko:4,lage:0,drift:1,arbete:0,arende:0},poster:p},felko:{antal:0,per_arbetsyta:{}},
   halsa:{regler:[{regel:'bygg',rubrik:'En byggorder står still',lage:'rott',antal:1,fynd:1,sedan:'2026-12-18T17:47:00Z'},{regel:'natt',rubrik:'Nattpasset är rött',lage:'ok',antal:0,fynd:0,sedan:null}],roda:1},
   drift:{delar:[],fel:null},projekt:[projekt(P,'Exempelprojektet','vantar_dig','Svara'),projekt(U(10),'Andra projektet','zeus_arbetar','Bygger del 2 av 4'),projekt(U(12),'Tredje projektet','pausad',null)],
   kostnad:{totaltak:{etikett:'Totaltak för hela Zeus',tak_sek:5000,...tak(980)},zeus_egen:{etikett:'Zeus egen drift',budget_sek:2000,...tak(600)},reserverad_sek:0,okand_kostnad_antal:0},omraden:{vakter:{},bygge:{},granskning:{}},motsagelser:[]};};
 // Ett sparat svar tar bort frågan ur kön, som i databasen.
 const klar=id=>{D.zeus_beslutsko=D.zeus_beslutsko.filter(r=>r.id!==id);};
 window.__ckRpcSvar={zeus_agarbeslut_svara:a=>{if(window.__nekat)return {data:null,error:{message:'zeus_spärr: frågan är redan besvarad'}};klar(a.p_id);return {data:null,error:null};},
  zeus_produktforslag_svara:a=>{klar(a.p_forslag);return {data:{forslag_id:a.p_forslag,version:3,status:{godkann:'godkand',nej:'avslagen',andra:'andring'}[a.p_svar]},error:null};},
  zeus_eskalering_svara:a=>{klar(a.p_id);return {data:{eskalering_id:a.p_id,svar:a.p_svar,status:'utvardering'},error:null};}};
}"""

# Projekt och projektsidan (Tobias 2026-12-24): påhittade projekt med plan, mål, byggda delar och händelser. Körs efter IDAG_JS.
PROJEKT_JS = r"""() => { const D=window.__ckD,U=window.__ckU,min=m=>new Date(Date.now()-m*60000).toISOString(),P=U(9);
 const pr=(n,slug,name,status,phase)=>({id:U(n),slug,name,status,phase,thesis:'Kort idé.'});
 D.board_projects=[pr(99,'project-zeus','Zeus','aktiv',null),pr(9,'exempel','Exempelprojektet','aktiv','Bygge'),pr(10,'andra','Andra projektet','aktiv','Analys'),pr(12,'tredje','Tredje projektet: en lång undertitel','pausad','Bygge'),pr(13,'gammalt','Avslutat projekt','dödad','Bygge')];
 const lr=(n,station,lage,vem,nasta,varfor,x)=>({project_id:U(n),projekt:'p'+n,station,lage,vem,vantar_pa_dig:[],antal_vantar:0,nasta_steg:nasta,varfor,motsagelser:[],sedan:min(60),...x});
 D.zeus_agarbeslut[0].beslutsklass='affar';
 const svar=(m,svar,svar_av)=>D.zeus_agarbeslut.push({id:U(m),project_id:P,status:'verkstalld',svar,svar_av,kommentar:null,beslutsklass:'affar'});
 svar(100,'ja','agare@example.se');svar(120,'nej','agare@example.se');svar(110,'ja','produktforslag_433: förslag 2');
 window.__ckLage=[lr(9,'bygg','vantar_dig','tobias','Svara på frågan om testet',null,{antal_vantar:1,vantar_pa_dig:[{kalla:'agarbeslut',id:U(960),rubrik:'x',skapad_at:min(60)}]}),
  lr(10,'baslinje','zeus_arbetar','zeus','Zeus skriver analysen',null),lr(12,'bygg','pausad','ingen','Återuppta projektet',null)];
 D.zeus_projekt_drift=[{project_id:P,projekt:'x',projekt_status:'aktiv',url:'https://exempel.test',publicerad_at:'2026-12-01T10:00:00Z',mandat:[],budget_bygge_sek:0,forbrukat_bygge_sek:0,intakt_verifierad_sek:0,godkand_at:min(900)}];
 D.zeus_malprofil=[{project_id:P,version:2,status:'gallande',kalla:'agare',skapad_at:min(300),
  profil:{format:'kort_v1',malkund:'Personer som provar',karaktar:'En enkel tjänst. Den växer senare.',intaktsmodell:{vem_betalar:'kunden',for_vad:'tjänsten',pris_ungefar:'10 kr i månaden'},intakt_3m_sek:0,intakt_12m_sek:100,aldrig:['ta betalt i testet','<b>göra</b> utskick']},
  gap:[{nr:1,steg:'Riktiga uppgifter sparas',typ:'zeus',utfall:'Uppgifterna finns kvar i morgon'},{nr:2,steg:'Inbjudningar',typ:'zeus',utfall:'En inbjuden kommer in'},{nr:3,steg:'Bjuda in testpersoner',typ:'agare',utfall:'De klarar flödet'}]}];
 const del=(nr,titel,gap_steg)=>({nr,titel,gap_steg});
 D.zeus_byggplaner=[{id:U(970),project_id:P,version:2,status:'godkand',delar:[del(1,'Startsidan',1),del(2,'Kontaktsidan',1)],created_at:min(200)},{id:U(971),project_id:P,version:1,status:'klar',delar:[del(1,'Grunden',2)],created_at:min(250)}];
 D.zeus_byggorder=[{id:U(980),plan_id:U(970),project_id:P,del_nr:1,titel:'Startsidan',status:'godkand',uppdaterad_at:min(20)},{id:U(981),plan_id:U(971),project_id:P,del_nr:1,titel:'Grunden',status:'godkand',uppdaterad_at:min(220)}];
 const h=(m,typ,rubrik,detalj,aktor)=>({tid:min(m),niva:'projekt',project_id:P,typ,rubrik,detalj,kalla_id:U(m),aktor});
 D.zeus_handelselogg=[h(20,'byggorder','Startsidan','godkand','zeus'),h(100,'beslut','Byggplan 2','Svar: ja','agaren'),h(110,'beslut','Byggplan 1','Svar: verkstalld','agaren'),h(120,'beslut','Något annat','Svar: verkstalld','agaren')];
 D.zeus_cell_ekonomi=[{niva:'projekt',project_id:P,namn:'Exempelprojektet',forbrukat_manad_sek:59.4,github_manad_sek:0,forbrukat_totalt_sek:80,intakt_verifierad_sek:0,intakt_antagen_sek:0,netto_sek:-80,manad_start:'2026-12-01T00:00:00Z'}];
 window.__ckRpcSvar.zeus_projektens_lage=()=>({data:window.__ckLage,error:null});
 window.__ckRpcSvar.zeus_projekt_pausa=a=>{const p=D.board_projects.find(r=>r.id===a.p_projekt);if(window.__obekraftat)return {data:null,error:null};p.status=a.p_pausa?'pausad':'aktiv';return {data:{status:p.status},error:null};};
 window.__ckRpcSvar.zeus_riktning_korrigera=()=>window.__obekraftat?{data:null,error:null}:{data:{overstyrning_id:1,project_id:P,uppdrag:U(990),galler_nu:null,status:'planering_lagd'},error:null};
 window.__ckRpcSvar.zeus_malprofil_satt=a=>{if(window.__nekat)return {data:null,error:{message:'zeus_spärr: målkund saknas'}};const g=D.zeus_malprofil[0],ny={...g,malprofil_id:3,version:3,profil:a.p_framtid,gap:a.p_gap,skapad_at:min(0)};g.status='ersatt';D.zeus_malprofil=[ny,g];return {data:ny,error:null};};
}"""


# Zeus (skissen Tobias godkände 2026-12-24): modellerna, projekten och rollerna. Påhittad provdata ovanpå PROJEKT_JS.
ZEUS_JS = r"""() => { const D=window.__ckD,U=window.__ckU,min=m=>new Date(Date.now()-m*60000).toISOString();
 const lev=(id,namn,aktiv=true)=>({...D.zeus_providers[0],id,namn,aktiv});
 D.zeus_providers=[lev('anthropic','Anthropic (Claude)'),lev('deepseek','DeepSeek (Flash)'),lev('openai','OpenAI (GPT)'),lev('gemini_vertex_eu','Google Gemini (Vertex EU)'),lev('gemini_aistudio','Google Gemini (AI Studio)'),
  lev('moonshot','Moonshot (Kimi)'),lev('mistral','Mistral (EU)'),lev('xiaomi_mimo','Xiaomi MiMo (Pro)'),lev('jev','Jev (Beslut)',false)];
 const grund=D.zeus_vaxel_log[0],v=(n,provider,model,status,kostnad_sek,m)=>({...grund,id:U(1000+n),task_id:null,provider,model,status,kostnad_sek,created_at:min(m),updated_at:min(m)});
 D.zeus_vaxel_log=[v(1,'anthropic','claude-a','klar',10.4,300),v(2,'anthropic','claude-b','klar',2,2000),v(3,'anthropic','claude-a','hoppad',0,1),v(4,'openai','gpt-a','reserverad',0.5,2),
  v(5,'openai','gpt-a','klar',0.4,60),v(6,'mistral','mistral-a','osaker',null,90),v(7,'deepseek','flash','klar',5,60*24*8),v(8,'gemini_aistudio','gemini-a','klar',1,500),v(9,'gemini_vertex_eu','gemini-b','fel',1,700)];
 let n=0;const r=(p,roll,status,m,vad,x)=>({id:++n,projekt_id:U(p),roll,vad,varfor:'Kontrollerna var gröna',status,belagg:null,nasta_steg:'Nästa del i byggplanen',tid:min(m),kalla:'byggorder',...x});
 D.zeus_rollhandelse=[r(9,'em','klar',60,'Godkände startsidan'),r(9,'em','klar',600,'Godkände grunden'),r(9,'utvecklare','klar',80,'Lämnade startsidan till granskning'),r(9,'qa','hinder',30,'Kunde inte prova startsidan',{varfor:'Mätning saknas',nasta_steg:null}),
  r(9,'granskare','klar',60*24*9,'En gammal händelse'),r(10,'pm','klar',90,'Skrev ett förslag'),r(99,'em','klar',5,'Zeus eget prov')];
 D.zeus_arbetslage=[];
}"""


# En omläsning tvingas som i test_cockpit_live.LAS_NU: lässlingorna åldras och fliken säger att den syns (09-lasrytm.js).
class ForenkladBryggaResor:
    """Journeys collected by test_cockpit_live; this mixin is not collected twice."""
    def _svara(self, route):
        from tests import test_cockpit_live as fixture
        if urlparse(route.request.url).hostname == "esm.sh":
            stub = fixture.STUB.replace("export function createClient(){", SEED + "\nexport function createClient(){")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_installning_angra')return {data:{angrad:true,andringar:1},error:null};if(n==='zeus_contract_version')return {data:{nycklar:2,arbetsytor:2,vaxel:2,installningar:2},error:null};if(n==='is_admin')")
            stub = stub.replace("if(n==='is_admin')", "if(n==='zeus_bestallning_skapa'){if(window.__fkOrderFail||window.__fkOrderError)return {data:null,error:{message:'unconfirmed'}};if(window.__fkDelay)await new Promise(r=>window.__fkResolve=r);return {data:{bestallning_id:U(700),rad_id:U(701),mapp:'prov',experter:1,status:'utvardering'},error:null};}if(n==='is_admin')")
            stub = stub.replace("let first=0,last=Infinity;const k={", "let first=0,last=Infinity,write=null;const k={is(c,v){f.push(r=>(r[c]??null)===v);return k},update(p){write=p;return k},delete(){write='delete';return k},")
            stub = stub.replace("return {auth:{", "return {functions:{invoke:async(n,o)=>{window.__fkFragor=(window.__fkFragor||[]).concat([[n,o.body]]);return window.__fkSvar||{data:null,error:{}}}},auth:{", 1)
            stub = stub.replace("select(){return k}", "select(cols){window.__fkSelects=(window.__fkSelects||[]).concat([[t,cols]]);return k}")
            stub = stub.replace("then(ok,nej){", "then(ok,nej){window.__fkReads=(window.__fkReads||[]).concat([t]);")
            stub = stub.replace("rows.sort((a,b)=>", "if(write){window.__fkWrites=(window.__fkWrites||0)+1;window.__fkWriteTables=(window.__fkWriteTables||[]).concat([t]);if(write==='delete')window.__ckD[t]=(window.__ckD[t]||[]).filter(r=>!rows.includes(r));else rows.forEach(r=>Object.assign(r,write));}rows.sort((a,b)=>")
            return route.fulfill(content_type="application/javascript", body=stub)
        return fixture.CockpitLive._svara(self, route)

    def test_settings_search_finds_function_orders_and_links_to_beslut(self):
        # K9 (#1153) krav 4: sökningen (#1149) hittar beställningarna och leder till raden under Bygguppdrag.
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
        p.wait_for_function("location.hash==='#bygguppdrag'")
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
                # Skissen Idag (Tobias 2026-12-24): beslutskorten till vänster, felen, kostnaden och projekten till höger.
                self.assertEqual(p.locator('#vyRubrik').inner_text(), '2 beslut väntar på dig')
                self.assertEqual(p.locator('.idag-kort').count(), 2)
                self.assertRegex('|'.join(p.locator('.idag-sida h2').all_text_contents()), r'^Fel som lagas utan dig\|AI-kostnad i [a-z]+\|Projekt$')
                self.assertEqual(p.locator('#agarNotiser').count(), 0)
                p.wait_for_function("document.querySelector('#vantarAntal')?.textContent==='2'")
                self.assertEqual(p.locator('#meny a').evaluate_all("es=>es.map(e=>e.hash)"), ['#idag', '#projekt', '#zeus-nu'])
                self.assertEqual(p.locator('#stoppaZeus').inner_text(), 'Stoppa Zeus')
                for lank in p.locator('.topp a, .topp button').all()[1:]:
                    self.assertGreaterEqual(lank.bounding_box()['height'], 44)
                p.click('#underHuven')
                p.wait_for_selector('.uh-rad')
                self.assertEqual(p.locator('.uh-rad').count(), 9)
                p.fill('#uhSok', 'nyckel')
                self.assertEqual(p.locator('.uh-rad b').all_text_contents()[0], 'Modeller och nycklar')
                self.assertEqual(p.locator('#uhSok').evaluate('e=>e===document.activeElement'), True)
                p.evaluate("location.hash='#cockpit'")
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

    def _idag(self, klocka=False, fore=None, **ctx):
        """Idag med IDAG_JS. klocka: sidans tid styrs av provet."""
        p, errors = self._kontext(**ctx)
        if klocka:
            p.clock.install()
        p.goto('https://kommandobryggan.test/v3/#under-huven')
        p.wait_for_selector('.uh-rad')
        p.evaluate(IDAG_JS)
        if fore:
            p.evaluate(fore)
        p.click('#meny a[href="#idag"]')
        p.wait_for_selector('.idag-kort')
        return p, errors

    @staticmethod
    def _kort(p, text):
        return p.locator('.idag-kort', has_text=text)

    @staticmethod
    def _svar(p):
        return p.evaluate("window.__ckRpc.filter(([n])=>/_svara$|_pausa/.test(n))")

    def test_idag_kort_och_lage_som_i_skissen(self):
        p, errors = self._idag()
        self.assertEqual(p.locator('#vyRubrik').inner_text(), '5 beslut väntar på dig')
        self.assertEqual(p.locator('#vantarAntal').inner_text(), '5')
        fraga = self._kort(p, 'Har testpersonerna provat hela flödet?')
        self.assertEqual(fraga.locator('.idag-plats').inner_text(), 'Exempelprojektet')
        self.assertEqual(fraga.locator('.idag-betyder').inner_text().split('\n'),
                         ['Ja', 'Testet är gjort. Zeus går vidare.', 'Nej', 'Testet återstår.', 'Råd', 'Svara Ja när alla har provat.'])
        for kort in ('Har testpersonerna', 'produktförslag version 3', 'fortsätta med'):
            self.assertEqual(self._kort(p, kort).locator('.idag-knappar').first.locator('button').all_inner_texts(), ['Ja', 'Nej', 'Inte nu'])
        # Drift-ja och idéer besvaras någon annanstans: inga svarsknappar som inte gör något, i stället vägen dit.
        drift = self._kort(p, 'Ska ändring 999 slås på')
        self.assertEqual(drift.locator('button').all_inner_texts(), ['Inte nu'])
        self.assertIn('Kortet har inga svarsknappar. Svara Claude i chatten: \u201dJa till ändring 999\u201d', drift.inner_text())
        # Tobias 2026-12-25: ett färgat Ja och Nej utan knapp gick inte att skilja från en knapp.
        self.assertEqual(drift.locator('.idag-betyder b').all_inner_texts(), ['Om ja', 'Om nej', 'Råd'])
        self.assertEqual(drift.locator('.idag-betyder .ja, .idag-betyder .nej').count(), 0)
        self.assertEqual(self._kort(p, 'En ny idé').locator('button').all_inner_texts(), ['Inte nu'])
        self.assertTrue(self._kort(p, 'En ny idé').locator('a').first.get_attribute('href').startswith('#ideer/'))
        sida = p.locator('.idag-sida').inner_text().replace('\u00a0', ' ')
        self.assertIn('Ett bygge i Zeus står still\nClaude ansvarar. Sedan 18 december.', sida)
        self.assertNotIn('Nattprov', sida)
        self.assertIn('980 kr', sida)
        self.assertIn('av 2 000 kr', sida)
        self.assertEqual(p.locator('.idag-stapel').get_attribute('aria-label'), '49 procent av månadens tak är använt')
        self.assertIn('Exempelprojektet\nVäntar på ditt svar', sida)
        self.assertIn('Andra projektet\nZeus arbetar: Bygger del 2 av 4', sida)
        self.assertIn('Tredje projektet\nPausad', sida)
        for b in p.locator('.idag-kort button:visible').all():
            self.assertGreaterEqual(b.bounding_box()['height'], 44)
        for width in (320, 390, 761, 1000, 1440):
            p.set_viewport_size({'width': width, 'height': 900})
            self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), width)
        self.assertFalse(errors, errors)

    LAS_OM = "for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))"

    def test_idag_andringens_nummer_star_i_rubriken(self):
        # Utan förklaring i docs/zeus/driftfragor/ finns ingen fråga att besvara: numret behövs för att svara i chatten.
        p, errors = self._idag()
        p.evaluate("window.__ckD.zeus_pagar_nu[0].nummer=482;" + self.LAS_OM)
        kort = p.locator('[data-idag-kort="drift-482"]')
        kort.wait_for()
        self.assertEqual(kort.locator('h2').inner_text(), 'Ska ändring 482 slås på i Zeus databas?')
        self.assertIn('\u201dNej till ändring 482\u201d', kort.inner_text())
        self.assertFalse(errors, errors)

    def test_idag_databasandring_besvaras_med_knappar(self):
        # Tobias 2026-12-25, "Ja, bygg knapparna": frågan från scripts/agent_aktivitet.py ersätter raden utan knappar.
        p, errors = self._idag(klocka=True, fore="""() => { const D=window.__ckD,U=window.__ckU,sedan=m=>new Date(Date.now()-m*60000).toISOString();
          D.zeus_agarbeslut.push({id:U(970),typ:'drift_migration',migration:'999',status:'vantar',project_id:null,fragat_av:'driftfraga',bunt:null,
           rubrik:'Ändring 999: ska provet visa en fråga?',forklaring:'Provet behöver en fråga.',vid_ja:'Claude installerar ändringen.',vid_nej:'Inget ändras nu.',rekommendation:'Nej, inte nu.',detaljer:'Svaret gäller bara den här versionen.'});
          D.zeus_beslutsko.push({kalla:'agarbeslut',id:U(970),niva:'zeus',project_id:null,projekt:null,rubrik:'Ändring 999: ska provet visa en fråga?',beskrivning:'Provet behöver en fråga.',prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:sedan(5),svar:'zeus_agarbeslut_svara'});}""")
        kort = self._kort(p, 'Ändring 999: ska provet visa en fråga?')
        for text in ('Provet behöver en fråga.', 'Claude installerar ändringen.', 'Inget ändras nu.', 'Nej, inte nu.'):
            self.assertIn(text, kort.inner_text())
        self.assertEqual(p.locator('[data-idag-kort="drift-999"]').count(), 0, 'frågan ersätter raden utan knappar')
        kort.locator('[data-idag-gor="ja"]').click()
        p.clock.run_for(LAS_MS)
        self.assertEqual(self._svar(p), [['zeus_agarbeslut_svara', {'p_id': p.evaluate('window.__ckU(970)'), 'p_svar': 'ja', 'p_kommentar': None}]])
        # Raden står kvar i databasen tills nästa rapport. Då sägs det att frågan är besvarad, inte att den ska besvaras.
        p.evaluate("""() => { const q=window.__ckD.zeus_agarbeslut.find(r=>r.id===window.__ckU(970));Object.assign(q,{status:'ja',svar:'ja',besvarad_at:new Date().toISOString()});""" + self.LAS_OM + "}")
        p.clock.run_for(LAS_MS)
        rad = p.locator('[data-idag-kort="drift-999"]')
        rad.wait_for()
        self.assertEqual(rad.locator('h2').inner_text(), 'Ändring 999: du har svarat Ja')
        self.assertNotIn('Svara Claude i chatten', rad.inner_text())
        self.assertFalse(errors, errors)

    def test_idag_svar_skickas_efter_angertiden_och_kan_angras(self):
        p, errors = self._idag(klocka=True)
        kort = self._kort(p, 'Har testpersonerna')
        kort.locator('[data-idag-gor="ja"]').click()
        self.assertIn('Du svarade Ja. Skickas om tio sekunder.', kort.inner_text())
        self.assertEqual(p.evaluate('document.activeElement.textContent'), 'Ångra')
        p.clock.run_for(9000)
        self.assertEqual(self._svar(p), [])
        kort.locator('[data-idag-gor="angra"]').click()
        self.assertEqual(p.evaluate('document.activeElement.textContent'), 'Ja')
        p.clock.run_for(LAS_MS)
        self.assertEqual(self._svar(p), [], 'ett ångrat svar skickas aldrig')
        # Kommentaren följer med svaret och finns kvar när sidan ritas om.
        kort.locator('summary').click()
        kort.locator('textarea').fill('Alla utom en')
        kort.locator('textarea').blur()
        p.clock.run_for(LAS_MS)
        self.assertEqual(kort.locator('textarea').input_value(), 'Alla utom en')
        kort.locator('[data-idag-gor="nej"]').click()
        p.clock.run_for(10500)
        p.wait_for_function("document.querySelector('#vyRubrik').textContent==='4 beslut väntar på dig'")
        fraga = p.evaluate('window.__ckU(960)')
        self.assertEqual(self._svar(p), [['zeus_agarbeslut_svara', {'p_id': fraga, 'p_svar': 'nej', 'p_kommentar': 'Alla utom en'}]])
        self.assertEqual(kort.count(), 0)
        self.assertFalse(errors, errors)

    def test_idag_svar_skickas_direkt_nar_sidan_lamnas(self):
        p, errors = self._idag()
        self._kort(p, 'produktförslag version 3').locator('[data-idag-gor="ja"]').click()
        self._kort(p, 'fortsätta med').locator('[data-idag-gor="nej"]').click()
        self.assertEqual(self._svar(p), [])
        p.click('#meny a[href="#projekt"]')
        p.wait_for_function("window.__ckRpc.filter(([n])=>/_svara$/.test(n)).length===2")
        ids = p.evaluate('[window.__ckU(950),window.__ckU(940)]')
        self.assertEqual(self._svar(p), [['zeus_produktforslag_svara', {'p_forslag': ids[0], 'p_svar': 'godkann', 'p_kommentar': None}],
                                         ['zeus_eskalering_svara', {'p_id': ids[1], 'p_svar': 'stoppa', 'p_kommentar': None}]])
        self.assertEqual(p.evaluate('location.hash'), '#projekt')
        self.assertFalse(errors, errors)

    def test_idag_nekat_svar_syns_pa_kortet(self):
        p, errors = self._idag(klocka=True, fore='window.__nekat=true')
        kort = self._kort(p, 'Har testpersonerna')
        kort.locator('[data-idag-gor="ja"]').click()
        p.clock.run_for(10500)
        kort.locator('[role="alert"]').wait_for()
        self.assertIn('Svaret sparades inte: frågan är redan besvarad', kort.inner_text())
        self.assertEqual(kort.locator('.idag-knappar').first.locator('button').all_inner_texts(), ['Ja', 'Nej', 'Inte nu'])
        self.assertFalse(errors, errors)

    def test_idag_har_beslutskons_sparrar(self):
        # Frågans uppgifter gick inte att läsa: Ja är spärrat, Nej går. Samma regel som i Beslutskön (beslutHinder).
        p, errors = self._idag(fore="window.__ckErrors={zeus_agarbeslut:'denied'}")
        kort = self._kort(p, 'Har testpersonerna')
        self.assertTrue(kort.locator('[data-idag-gor="ja"]').is_disabled())
        self.assertFalse(kort.locator('[data-idag-gor="nej"]').is_disabled())
        self.assertIn('Ja är spärrat', kort.inner_text())
        # Ett startunderlag kräver att rapporten har lästs, och Zeus frågor måste besvaras före ett ja till förslaget.
        p, errors2 = self._idag(fore="""() => { const D=window.__ckD,U=window.__ckU;D.zeus_agarbeslut[0].bunt='baslinje';
          D.zeus_produktforslag_fraga=[{id:U(951),project_id:U(9),svar:null}];
          D.zeus_projekt_baslinje=[{analys_id:U(961),projekt:'Exempelprojektet',version:1,omgang:1,status:'forslag',citat:2,rapport:{format:'markdown',text:'Rapporttext'},framtid:{},gap:[],intakt_db:null,agarbeslut_id:U(960)}]; }""")
        kort = self._kort(p, 'Exempelprojektet').first
        self.assertTrue(kort.locator('[data-idag-gor="ja"]').is_disabled())
        kort.locator('[data-idag-gor="rapport"]').click()
        p.wait_for_selector('#mcLada.oppna .baslinje-md')
        p.wait_for_function("!document.querySelector('[data-idag-kort$=\"000960\"] [data-idag-gor=ja]').disabled")
        self.assertIn('Rapporttext', p.locator('#mcLadaKropp').inner_text(), 'rapporten ligger kvar när kortet ritas om')
        forslag = self._kort(p, 'produktförslag version 3')
        self.assertTrue(forslag.locator('[data-idag-gor="ja"]').is_disabled())
        self.assertIn('Svara på 1 fråga från Zeus', forslag.inner_text())
        self.assertEqual(self._svar(p), [])
        self.assertFalse(errors + errors2, errors + errors2)

    def test_idag_visar_fragans_hela_text(self):
        # Ägarens avsikt (265) har sina numrerade frågor i detaljer. De ska synas innan han svarar.
        p, errors = self._idag(fore="window.__ckD.zeus_agarbeslut[0].detaljer='1. Vem betalar?\\n2. <b>Vad</b> får aldrig hända?'")
        kort = self._kort(p, 'Har testpersonerna')
        self.assertTrue(kort.locator('.idag-heltext').is_visible())
        self.assertEqual(kort.locator('.idag-heltext').inner_text(), '1. Vem betalar?\n2. <b>Vad</b> får aldrig hända?')
        self.assertTrue(kort.locator('textarea').is_visible())
        self.assertFalse(errors, errors)

    # Byggplanen som bild (Tobias 2026-12-27): en plan som gäller och ett förslag. Påhittade delar.
    PLAN_JS = """() => { const D=window.__ckD,U=window.__ckU,P=U(9),T=new Date().toISOString();
      const del=(nr,titel)=>({nr,titel,mal:'Målet med '+titel,klart_nar:['Kravet är uppfyllt'],sokvagar:['src/'+nr],uppskattad_sek:10});
      const plan=(n,version,status,titlar)=>({id:U(n),version,status,delar:titlar.map((t,i)=>del(i+1,t)),total_sek:titlar.length*10,sha256:'a'.repeat(64),motivering:'Lång motivering',created_at:T,beslutad_at:null});
      const order=(n,nr,status)=>({id:U(n),plan_id:U(971),del_nr:nr,forsok:0,titel:'Order '+nr,status,budget_sek:10,kostnad_sek:3,utfall:null,task_id:U(n+5),created_at:T});
      const planer=[plan(972,5,'forslag',['Ny startsida','Ny meny']),plan(971,4,'godkand',['Startsida: rubrik, text och bild','Formulär för intresseanmälan från besökare','Kontaktsida'])];
      window.__ckRpcSvar.zeus_byggplan_lage=()=>window.__planFel?{data:null,error:{message:'nej'}}:{data:{planer,ordrar:[order(973,1,'godkand'),order(974,2,'byggs')],kvar_sek:50},error:null};
      Object.assign(D.zeus_agarbeslut[0],{byggplan_id:U(972),project_id:P}); }"""

    def test_idag_byggplan_som_bild(self):
        p, errors = self._idag(fore=self.PLAN_JS)
        kort = self._kort(p, 'Har testpersonerna')
        self.assertEqual(kort.locator('.plan-ruta strong').all_inner_texts(), ['Plan 4', 'Plan 5'], 'den plan som gäller står först')
        self.assertIn('Ersätter plan 4, även de 2 delar som inte är klara', kort.inner_text())
        self.assertIn('Plan 4 gäller fortfarande', kort.inner_text())
        self.assertIn('Skriv i kommentaren vad som ska ändras', kort.inner_text())
        self.assertTrue(kort.locator('[data-idag-gor="ja"]').is_enabled())
        for width in (320, 390, 1280):
            p.set_viewport_size({'width': width, 'height': 900})
            self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), width + 1)
        pid = p.evaluate('window.__ckU(9)')
        p.evaluate("h=>{location.hash=h}", f'#projekt/{pid}/styrning')
        p.wait_for_selector('#styrPlan .plan-vag')
        for width in (320, 390, 1280):
            p.set_viewport_size({'width': width, 'height': 900})
            self.assertLessEqual(p.evaluate("document.querySelector('#styrPlan').scrollWidth-document.querySelector('#styrPlan').clientWidth"), 1)
        # Går planläget inte att läsa visas kortet som förut, med frågans egna ord.
        p, errors2 = self._idag(fore="()=>{(" + self.PLAN_JS + ")();window.__planFel=true}")
        kort = self._kort(p, 'Har testpersonerna')
        self.assertEqual(kort.locator('.plan-ruta').count(), 0)
        self.assertIn('Testet är gjort. Zeus går vidare.', kort.inner_text())
        self.assertFalse(errors + errors2, errors + errors2)

    def test_idag_svar_sparas_fore_utloggning(self):
        p, errors = self._idag()
        self._kort(p, 'Har testpersonerna').locator('[data-idag-gor="ja"]').click()
        # signOut går i provet direkt till omladdning; ordningen avgörs av om svaret redan är sparat då.
        p.evaluate("""() => { const f=window.__ckRpcSvar.zeus_agarbeslut_svara;
          window.__ckRpcSvar.zeus_agarbeslut_svara=async a=>{await new Promise(r=>setTimeout(r,200));sessionStorage.setItem('sparat',a.p_svar);return f(a);};
          addEventListener('beforeunload',()=>sessionStorage.setItem('fore',sessionStorage.getItem('sparat')||'inget')); }""")
        with p.expect_navigation():
            p.click('#loggaUt')
        self.assertEqual(p.evaluate("sessionStorage.getItem('fore')"), 'ja')
        self.assertFalse(errors, errors)

    def test_idag_nekat_svar_stoppar_utloggning(self):
        p, errors = self._idag(fore='window.__nekat=true')
        kort = self._kort(p, 'Har testpersonerna')
        kort.locator('[data-idag-gor="ja"]').click()
        p.click('#loggaUt')
        kort.locator('[role="alert"]').wait_for()
        self.assertTrue(p.locator('#loggaUt').is_visible())
        self.assertFalse(errors, errors)

    def test_idag_sparat_innehall_kan_inte_ge_ett_andra_svar(self):
        # Kortet sparas med Ångra av en omläsning. Vid återkomst medan läsningen hänger är svaret redan skickat.
        p, errors = self._idag()
        kort = self._kort(p, 'Har testpersonerna')
        kort.locator('[data-idag-gor="ja"]').click()
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        p.click('#meny a[href="#projekt"]')
        p.wait_for_function("window.__ckRpc.some(([n])=>n==='zeus_agarbeslut_svara')")
        p.evaluate("window.__ckHang={zeus_beslutsko:true}")
        p.click('#meny a[href="#idag"]')
        kort.wait_for()
        self.assertIn('Svaret är sparat.', kort.inner_text())
        self.assertEqual(kort.locator('button').count(), 0)
        self.assertEqual(len(self._svar(p)), 1)
        self.assertFalse(errors, errors)

    def test_idag_inte_nu_ligger_kvar_och_raknas(self):
        p, errors = self._idag()
        kort = p.locator('[data-idag-kort="drift-999"]')
        kort.locator('[data-idag-gor="intenu"]').click()
        self.assertIn('Ligger kvar till i morgon.', kort.inner_text())
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        self.assertIn('Ligger kvar till i morgon.', kort.inner_text())
        self.assertEqual(p.locator('#vyRubrik').inner_text(), '5 beslut väntar på dig')
        kort.locator('[data-idag-gor="angra"]').click()
        self.assertEqual(kort.locator('button').all_inner_texts(), ['Inte nu'])
        # Valet gäller till midnatt.
        p.evaluate("localStorage.setItem('zeus.idag.intenu',JSON.stringify({'drift-999':Date.now()-1}))")
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        self.assertEqual(kort.locator('button').all_inner_texts(), ['Inte nu'])
        self.assertEqual(self._svar(p), [])
        self.assertFalse(errors, errors)

    def _projekt(self, hashdel='#projekt', fore=None, **ctx):
        p, errors = self._kontext(**ctx)
        p.goto('https://kommandobryggan.test/v3/#under-huven')
        p.wait_for_selector('.uh-rad')
        p.evaluate(IDAG_JS)
        p.evaluate(PROJEKT_JS)
        if fore:
            p.evaluate(fore)
        p.evaluate('window.confirm=t=>{window.__fraga=t;return true}')
        p.evaluate('h=>{location.hash=h}', hashdel)
        p.wait_for_selector('.pj' if hashdel == '#projekt' else '.ps')
        return p, errors

    def _pid(self, p, n=9):
        return p.evaluate('n=>window.__ckU(n)', n)

    def _projektsida(self, **kw):
        # U(9) i provdatat (test_cockpit_live.STUB).
        return self._projekt('#projektsida/00000000-0000-4000-8000-000000000009', **kw)

    def _rpc(self, p, namn):
        return p.evaluate("namn=>window.__ckRpc.filter(([n])=>n===namn).map(([,a])=>a)", namn)

    def test_projekt_som_i_skissen(self):
        p, errors = self._projekt()
        self.assertEqual(p.locator('#vyRubrik').inner_text(), 'Två projekt är igång')
        self.assertEqual(p.locator('.pj-ny').get_attribute('href'), '#ideer')
        rader = p.locator('.pj-rad').all_inner_texts()
        self.assertEqual(len(rader), 2)
        self.assertRegex(rader[0], r'(?s)Exempelprojektet.*Bygge\. Publicerad.*Nästa steg.*Svara på frågan om testet.*Väntar på.*Dig')
        self.assertRegex(rader[1], r'(?s)Andra projektet.*Analys.*Zeus skriver analysen.*Zeus')
        self.assertEqual(p.locator('.pj-paus').inner_text().split('\n')[0], 'Tredje projektet')
        self.assertIn('Zeus egna arbetsytor: Zeus', p.locator('.pj-fot').inner_text())
        self.assertNotIn('Avslutat projekt', p.locator('.pj').inner_text())
        for bredd in (390, 820, 1440):
            p.set_viewport_size({'width': bredd, 'height': 900})
            self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), bredd + 1)
        p.click('.pj-paus button')
        p.wait_for_function("document.querySelector('#vyRubrik').textContent==='Tre projekt är igång'")
        self.assertEqual(self._rpc(p, 'zeus_projekt_pausa'), [{'p_projekt': self._pid(p, 12), 'p_pausa': False}])
        self.assertFalse(errors, errors)

    def test_projekt_okand_kalla_ar_okand(self):
        p, errors = self._projekt(fore="window.__ckRpcSvar.zeus_projektens_lage=()=>({data:null,error:{message:'denied'}})")
        self.assertIn('Projektens läge kunde inte läsas', p.locator('.pj').inner_text())
        self.assertRegex(p.locator('.pj-rad').first.inner_text(), r'(?s)Nästa steg.*Okänt.*Väntar på.*Okänt')
        p, errors2 = self._projekt(fore="window.__ckErrors={board_projects:'denied'}")
        self.assertIn('Vad som är igång är okänt', p.locator('.pj').inner_text())
        self.assertEqual(p.locator('#vyRubrik').inner_text(), 'Projekt')
        self.assertFalse(errors + errors2, errors + errors2)

    def test_projektsidan_som_i_skissen(self):
        p, errors = self._projektsida()
        self.assertEqual(p.locator('#vyRubrik').inner_text(), 'Exempelprojektet')
        self.assertEqual(p.locator('.smulor a').inner_text(), 'Alla projekt')
        self.assertEqual(p.locator('.ps-oppna').get_attribute('href'), 'https://exempel.test/')
        self.assertEqual(p.locator('.ps-steg li').evaluate_all('l=>l.map(e=>e.dataset.lage)'), ['klar', 'klar', 'nu', 'sen'])
        # Beslutet står först med samma kort och svar som i Beslut.
        self.assertEqual(p.locator('.ps-huvud > :first-child [data-svar="ja"]').count(), 1)
        self.assertIn('Har testpersonerna provat hela flödet?', p.locator('.ps-huvud > :first-child').inner_text())
        # Kvar av den godkända planen, sedan stegen i målet som ingen färdig plan har byggt.
        self.assertEqual(p.locator('.ps-kommer b').all_inner_texts(), ['1. Kontaktsidan', '2. Riktiga uppgifter sparas', '3. Du: Bjuda in testpersoner'])
        self.assertEqual(p.locator('#psByggt li').all_inner_texts(), ['Startsidan', 'Grunden'])
        self.assertEqual(p.locator('.ps-hant dd').all_inner_texts(), ['Byggt: Startsidan', 'Du svarade ja: Byggplan 2', 'Zeus svarade ja inom ditt mandat: Byggplan 1', 'Du svarade nej: Något annat', 'Du sparade en ny målbeskrivning'])
        self.assertIn('Personer som provar.', p.locator('#psMal').inner_text())
        self.assertIn('Pris: 10 kr i månaden.', p.locator('#psMal').inner_text())
        self.assertEqual(p.locator('#psAldrig li').all_inner_texts(), ['ta betalt i testet', '<b>göra</b> utskick'])
        self.assertEqual(p.locator('.ps-belopp').inner_text().replace('\u00a0', ' '), '59 kr')
        for bredd in (390, 820, 1440):
            p.set_viewport_size({'width': bredd, 'height': 900})
            self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), bredd + 1)
        self.assertFalse(errors, errors)

    def test_projektsidan_andring_paus_och_nytt_mal(self):
        p, errors = self._projektsida()
        pid = self._pid(p)
        # En påbörjad ändring överlever en omläsning, och ett obekräftat svar behåller texten.
        p.fill('#psAndra', 'Lägg till en sida med vanliga frågor')
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        self.assertEqual(p.input_value('#psAndra'), 'Lägg till en sida med vanliga frågor')
        p.evaluate('window.__obekraftat=true')
        p.click('.ps-andra button')
        p.wait_for_function("window.__ckRpc.some(([n])=>n==='zeus_riktning_korrigera')")
        p.wait_for_function("!document.querySelector('.ps-andra button').disabled")
        self.assertEqual(p.input_value('#psAndra'), 'Lägg till en sida med vanliga frågor')
        p.evaluate('window.__obekraftat=false')
        p.click('.ps-andra button')
        p.wait_for_function("document.querySelector('#psAndra').value===''")
        self.assertEqual(self._rpc(p, 'zeus_riktning_korrigera')[-1], {'p_projekt': pid, 'p_instruktion': 'Lägg till en sida med vanliga frågor'})
        # Målet: ifyllt med det som gäller, stegen följer med oförändrade och ett nekat svar syns på sidan.
        p.click('.ps-mal summary')
        self.assertEqual(p.input_value('[name=malkund]'), 'Personer som provar')
        p.fill('[name=malkund]', 'Föreningar')
        p.evaluate('window.__nekat=true')
        p.click('.ps-mal button')
        p.wait_for_function("document.querySelector('.ps-mal .ps-fel').textContent.includes('målkund saknas')")
        self.assertIn('Den ersätter den som gäller i dag', p.evaluate('window.__fraga'))
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        self.assertEqual(p.input_value('[name=malkund]'), 'Föreningar', 'en omläsning får inte kasta det ägaren skriver')
        p.evaluate('window.__nekat=false')
        p.click('.ps-mal button')
        p.wait_for_function("document.querySelector('#psMal').textContent.includes('Föreningar.')")
        sparat = self._rpc(p, 'zeus_malprofil_satt')[-1]
        self.assertEqual((sparat['p_projekt'], sparat['p_framtid']['malkund'], len(sparat['p_gap'])), (pid, 'Föreningar', 3))
        self.assertNotIn('format', sparat['p_framtid'])
        # Målet är en ny version, men stegen är desamma: det som redan är byggt kommer inte tillbaka.
        self.assertEqual(p.locator('.ps-kommer b').all_inner_texts(), ['1. Kontaktsidan', '2. Riktiga uppgifter sparas', '3. Du: Bjuda in testpersoner'])
        p.click('#psPaus')
        p.wait_for_function("document.querySelector('#psPaus').textContent==='Återuppta'")
        self.assertIn('Projektet är pausat.', p.locator('#psNu').inner_text())
        self.assertEqual(p.locator('.ps-andra').count(), 0)
        self.assertFalse(errors, errors)

    def test_projektsidan_okanda_kallor_sags(self):
        p, errors = self._projektsida(fore="window.__ckErrors={zeus_malprofil:'denied',zeus_byggorder:'denied',zeus_cell_ekonomi:'denied',zeus_handelselogg:'denied',zeus_projekt_drift:'denied'}")
        text = p.locator('.ps').inner_text()
        for bit in ('Målet kunde inte läsas', 'Gränserna kunde inte läsas', 'det som kommer är okänt', 'Det som är byggt kunde inte läsas', 'Händelserna kunde inte läsas', 'Produktens adress kunde inte läsas', 'Okänd'):
            self.assertIn(bit, text)
        self.assertNotIn('0 kr', text)
        self.assertFalse(errors, errors)
        # Ett godkänt förslag utan plan: ägaren godkänner varje plan själv tills vidare (527).
        p, errors = self._projektsida(fore="window.__ckD.zeus_produktforslag[0].status='godkand';window.__ckD.zeus_byggplaner=[]")
        self.assertRegex(p.locator('.ps-kommer li').first.inner_text(), r'(?s)1\. Ny byggplan.*Inget byggs förrän du har godkänt den\.')
        self.assertFalse(errors, errors)
        # Utan läst publicering kan ett projekt i Analys vara publicerat, så steget är okänt.
        fore = "window.__ckD.board_projects[1].phase='Validering';window.__ckErrors={zeus_projekt_drift:'denied'}"
        p, errors = self._projektsida(fore=fore)
        self.assertEqual(p.locator('.ps-steg [data-lage="okant"]').count(), 4)
        p, errors2 = self._projekt(fore=fore)
        self.assertIn('Steget är okänt', p.locator('.pj-rad').first.inner_text())
        self.assertIn('Vilka produkter som är publicerade kunde inte läsas.', p.locator('.pj').inner_text())
        self.assertFalse(errors + errors2, errors + errors2)

    def _zeus(self, fore=None, **ctx):
        p, errors = self._kontext(**ctx)
        p.goto('https://kommandobryggan.test/v3/#under-huven')
        p.wait_for_selector('.uh-rad')
        for js in (IDAG_JS, PROJEKT_JS, ZEUS_JS, fore):
            if js:
                p.evaluate(js)
        p.click('.meny-val:has-text("Zeus")')
        p.wait_for_selector('.zn-karta .zn-yta')
        return p, errors

    def _zeus_val(self, p, nod):
        p.click('[data-zn-nod="' + nod + '"]')
        return dict(zip(p.locator('.zn-info dt').all_inner_texts(), p.locator('.zn-info dd').all_inner_texts()))

    def test_zeus_tre_diagram_som_i_skissen(self):
        p, errors = self._zeus()
        rubrik = p.locator('#vyRubrik')
        self.assertEqual(rubrik.inner_text(), 'Modellerna Zeus använder')
        self.assertEqual(p.locator('[data-zn-vy]').all_inner_texts(), ['AI-modeller', 'Projekt', 'Roller'])
        self.assertEqual(p.locator('.zn-text b').all_inner_texts(), ['OpenAI', 'Moonshot', 'DeepSeek', 'Mistral', 'Jev', 'Gemini', 'Xiaomi MiMo', 'Anthropic'])
        # En reservation är inte ett kvitto på att anropet har startat.
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertIn('Aktiva modeller kan inte verifieras', p.locator('.zn-hub').inner_text())
        self.assertIn('Reserverat – start ej bekräftad', p.locator('[data-zn-nod="m:openai"]').inner_text())
        self.assertEqual(self._zeus_val(p, 'm:openai')['Klara anrop, 7 dagar'], '1')
        a = self._zeus_val(p, 'm:anthropic')
        self.assertEqual((a['Klara anrop, 7 dagar'], a['Kostnad, 7 dagar'].replace('\u00a0', ' '), a['Modeller']), ('2', '12 kr', 'claude-a, claude-b'))
        self.assertEqual(self._zeus_val(p, 'm:gemini')['Kostnad, 7 dagar'].replace('\u00a0', ' '), '2 kr')
        self.assertEqual(self._zeus_val(p, 'm:mistral')['Kostnad, 7 dagar'], 'Okänd')
        d = self._zeus_val(p, 'm:deepseek')
        self.assertEqual((d['Senast bekräftat anrop'], d['Klara anrop, 7 dagar'], d['Modeller']), ('Inget de senaste 7 dagarna', '0', 'Flash'))
        p.click('[data-zn-vy="p"]')
        self.assertEqual(rubrik.inner_text(), 'Var projekten är')
        self.assertEqual(p.locator('.zn-kolumner section h2').all_inner_texts(), ['Idé', 'Analys', 'Bygge', 'Marknad'])
        self.assertEqual(p.locator('.zn-kolumner section').nth(2).locator('b').all_inner_texts(), ['Exempelprojektet', 'Tredje projektet'])
        self.assertEqual(self._zeus_val(p, 'p:' + self._pid(p)), {'Läge': 'Väntar på dig', 'Steg': 'Bygge', 'Nästa steg': 'Svara på frågan om testet', 'Vem har nästa steg': 'Du'})
        self.assertEqual(p.locator('.zn-info > a').get_attribute('href'), '#projektsida/' + self._pid(p))
        p.click('[data-zn-vy="r"]')
        self.assertEqual(rubrik.inner_text(), 'Vad rollerna gör')
        # Bara roller med händelser de senaste sju dagarna; Zeus eget prov är inget projekt.
        self.assertEqual(p.locator('.zn-roll b').all_inner_texts(), ['Byggledare', 'Utvecklare', 'Provare', 'Produktledare'])
        self.assertEqual(p.locator('.zn-roll .zn-text > span').all_inner_texts(), ['2 händelser', '1 händelse', 'Hinder', '1 händelse'])
        self.assertEqual(p.locator('.zn-projektnav b').all_inner_texts(), ['Exempelprojektet', 'Andra projektet'])
        self.assertEqual(p.locator('.zn-info h2').inner_text(), 'Provare')
        for vy in 'mpr':
            p.click('[data-zn-vy="' + vy + '"]')
            for bredd in (390, 820, 1440):
                p.set_viewport_size({'width': bredd, 'height': 900})
                self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), bredd + 1)
        self.assertFalse(errors, errors)

    def test_zeus_kundvag_foljer_valt_projekt(self):
        p, errors = self._zeus(fore="""()=>{
          const d=window.__ckD, id=window.__ckU;
          d.board_projects.find(r=>r.id===id(9)).slug='elpriskollen';
          d.board_projects.find(r=>r.id===id(10)).slug='lokal-pantinsamling';
          const rad=d.zeus_projekt_drift[0];
          rad.url='https://zeus-elpriskollen.vercel.app/';
          d.zeus_projekt_drift.push({...rad,project_id:id(10)});
        }""")
        p.click('[data-zn-vy="p"]')
        info = p.locator('.zn-info')
        self._zeus_val(p, 'p:' + self._pid(p))
        link = info.get_by_role('link', name='Öppna tjänsten')
        self.assertEqual(link.get_attribute('href', timeout=3000), 'https://zeus-elpriskollen.vercel.app/')
        self.assertIn('Aktuell kundversion ej verifierad', info.inner_text())
        self._zeus_val(p, 'p:' + p.evaluate('window.__ckU(10)'))
        self.assertEqual(link.count(), 0)
        self.assertIn('Det som testas', info.inner_text())
        self.assertFalse(errors, errors)

    def test_zeus_omlasning_behaller_val_och_fokus(self):
        p, errors = self._zeus()
        p.click('[data-zn-nod="m:openai"]')
        p.evaluate("()=>{window.__nod=document.querySelector('[data-zn-nod=\"m:openai\"]')}")
        # Oförändrat underlag ritar inte om, så pulsen börjar inte om.
        p.evaluate(LAS_NU)
        p.wait_for_timeout(300)
        self.assertTrue(p.evaluate('window.__nod.isConnected'))
        p.evaluate("()=>{const r=window.__ckD.zeus_vaxel_log.find(r=>r.status==='reserverad');r.status='klar'}")
        p.evaluate(LAS_NU)
        p.wait_for_function("""!document.querySelector('[data-zn-nod="m:openai"]').innerText.includes('Reserverat')""")
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertEqual(p.evaluate('document.activeElement.dataset.znNod'), 'm:openai')
        self.assertEqual(self._zeus_val(p, 'm:openai')['Klara anrop, 7 dagar'], '2')
        self.assertIn('Aktiva modeller kan inte verifieras', p.locator('.zn-hub').inner_text())
        self.assertFalse(errors, errors)

    def test_zeus_puls_foljer_lasningen_med_markoren_i_faltet(self):
        p, errors = self._zeus()
        p.fill('#znText', 'En påbörjad text')
        p.evaluate("()=>{window.__ckD.zeus_vaxel_log.find(r=>r.status==='reserverad').status='klar'}")
        p.evaluate(LAS_NU)
        p.wait_for_function("""!document.querySelector('[data-zn-nod="m:openai"]').innerText.includes('Reserverat')""")
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertEqual(p.evaluate("[document.activeElement.id,document.activeElement.value]"), ['znText', 'En påbörjad text'])
        self.assertFalse(errors, errors)

    def test_zeus_puls_stannar_nar_lasningen_stannat(self):
        p, errors = self._zeus()
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertIn('Reserverat – start ej bekräftad', p.locator('[data-zn-nod="m:openai"]').inner_text())
        p.evaluate("()=>{window.__ckHang={zeus_vaxel_log:true};const f=Date.now;Date.now=()=>f()+61000}")
        p.wait_for_function("""!document.querySelector('[data-zn-nod="m:openai"]').innerText.includes('Reserverat')""")
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertIn('Vad som pågår nu är okänt', p.locator('.zn-info').inner_text())
        self.assertIn('Okänt vem som arbetar', p.locator('.zn-hub').inner_text())
        self.assertFalse(errors, errors)

    def test_hem_bestallning_kan_inte_skickas_igen_under_omlasningen(self):
        p, errors = self._kontext()
        p.goto('https://kommandobryggan.test/v3/#gammal/hem')
        p.wait_for_selector('#hemBestallForm', state='attached')
        p.evaluate("()=>{window.confirm=()=>true;document.querySelector('#hemBestall details').open=true}")
        p.fill('#hemBestallTitel', 'En tydlig leverans')
        p.fill('#hemBestallFraga', 'Skapa en rapport med tydligt underlag')
        p.check('#hemBestallForm input[name="skill"]')
        p.evaluate("()=>{window.__ckHang={zeus_bestallning_status:true}}")
        for _ in range(3):
            p.click('#hemBestallForm button[type="submit"]')
            p.wait_for_timeout(100)
        self.assertEqual(len(self._rpc(p, 'zeus_bestallning_skapa')), 1)
        self.assertFalse(errors, errors)

    def test_zeus_okanda_kallor_sags(self):
        p, errors = self._zeus(fore="()=>{window.__ckErrors={zeus_vaxel_log:'denied',zeus_rollhandelse:'denied'}}")
        self.assertIn('Vad modellerna gör är okänt', p.locator('.zn-info').inner_text())
        self.assertEqual(p.locator('.zn-info dd').all_inner_texts()[:3], ['Okänt', 'Okänt', 'Okänd'])
        self.assertEqual(p.locator('.zn-nod.arbetar').count(), 0)
        self.assertIn('Okänt vem som arbetar', p.locator('.zn-hub').inner_text())
        p.click('[data-zn-vy="r"]')
        self.assertIn('Rollernas logg kunde inte läsas', p.locator('.zn-info').inner_text())
        p, errors2 = self._zeus(fore="()=>{window.__ckErrors={board_projects:'denied'}}")
        p.click('[data-zn-vy="p"]')
        self.assertIn('Var de är är okänt', p.locator('.zn-info').inner_text())
        self.assertFalse(errors + errors2, errors + errors2)

    def test_zeus_fraga_och_bestallning_fran_samma_falt(self):
        p, errors = self._zeus()
        skicka = '.zn-form form button'
        p.fill('#znText', 'Kort')
        p.click(skicka)
        self.assertIn('minst 10 tecken', p.locator('.zn-not').inner_text())
        text = 'Bygg en sida om priser. Den ska vara enkel.'
        p.fill('#znText', text)
        p.click(skicka)
        # Skicka i sig sänder inget: ägaren väljer om det är en fråga eller en beställning.
        self.assertEqual(self._rpc(p, 'zeus_bestallning_skapa'), [])
        p.click('[data-zn-gor="bestall"]')
        p.click('[data-zn-gor="skicka"]')
        self.assertIn('Välj en till åtta experter', p.locator('.zn-not').inner_text())
        self.assertEqual(self._rpc(p, 'zeus_bestallning_skapa'), [])
        p.check('[data-zn-expert]')
        # Ett obekräftat svar spärrar nya försök tills ägaren har kontrollerat.
        p.evaluate('window.__fkOrderFail=true')
        p.click('[data-zn-gor="skicka"]')
        p.wait_for_selector('[data-hem-kontrollerat]')
        self.assertEqual(p.locator('[data-zn-gor="skicka"]').count(), 0)
        self.assertEqual(p.input_value('#znText'), text)
        p.evaluate('()=>{window.__fkOrderFail=false;window.confirm=()=>true}')
        p.click('[data-hem-kontrollerat]')
        p.click('[data-zn-gor="skicka"]')
        p.wait_for_function("document.querySelector('.zn-not').textContent.startsWith('Beställningen är skickad')")
        self.assertEqual(self._rpc(p, 'zeus_bestallning_skapa')[-1], {'p_titel': 'Bygg en sida om priser.', 'p_fraga': text, 'p_skills': ['ekonom']})
        self.assertEqual(p.input_value('#znText'), '')
        self.assertFalse(errors, errors)

    def test_zeus_fraga_besvaras_pa_sidan(self):
        p, errors = self._zeus()
        fraga = 'Hur går det för projekten?'
        p.fill('#znText', fraga)
        p.press('#znText', 'Enter')
        p.click('[data-zn-gor="fraga"]')
        # Utan svar står texten kvar, och felet sägs.
        p.wait_for_function("document.querySelector('.zn-not').textContent.includes('kunde inte svara')")
        self.assertEqual(p.input_value('#znText'), fraga)
        p.evaluate("""()=>{window.__fkSvar={error:null,data:{contract_version:1,answer:'Två är <b>igång</b>.',provider:'openai',model:'gpt-a',cost_sek:0.2,contexts:['zeus'],missing_contexts:[],hoppade:[],trace_id:'t'}}}""")
        p.click('.zn-form form button')
        p.click('[data-zn-gor="fraga"]')
        p.wait_for_selector('.zn-svar')
        self.assertIn('Två är <b>igång</b>.', p.locator('.zn-svar').inner_text())
        namn, body = p.evaluate('window.__fkFragor.at(-1)')
        self.assertEqual((namn, body['question']), ('zeus-dialog', fraga))
        self.assertEqual(self._rpc(p, 'zeus_bestallning_skapa'), [])
        self.assertFalse(errors, errors)

    def test_zeus_fragar_ut_en_ny_ide(self):
        for bredd in (1280, 390):
            with self.subTest(bredd=bredd):
                p, errors = self._sida(viewport={'width': bredd, 'height': 844})
                p.evaluate("""()=>{const svar=intervju=>({error:null,data:{contract_version:1,answer:'x',provider:'openai',model:'gpt-a',cost_sek:0.01,contexts:[],missing_contexts:[],hoppade:[],trace_id:'t',intervju}});
                 window.__fraga=svar({klar:false,fraga:'Ska de boende kunna boka en tid?',varfor:'Det avg\u00f6r vad sidan ska kunna.',forslag:'Ja, boka en ledig tid.',sammanfattning:null});
                 window.__klar=svar({klar:true,fraga:null,varfor:null,forslag:null,sammanfattning:{titel:'Tv\u00e4ttider',problem:'Ingen ser lediga tider.',malgrupp:'Boende',mal:'Se och boka en tid.',intaktsmodell:'Avgift',ingar_inte:['P\u00e5minnelser'],klart_nar:['En tid g\u00e5r att boka.'],stoppvillkor:'Efter en m\u00e5nad',antaganden:['Priset']}});
                 window.__fkSvar=window.__fraga;location.hash='#ideer'}""")
                p.click('.ide-ny > summary')
                p.fill('[data-int-falt="ide"]', 'En sida f\u00f6r tv\u00e4ttider i f\u00f6reningen')
                p.click('[data-int-form="ide"] button[type=submit]')
                p.wait_for_selector('[data-int-form="svar"]')
                self.assertIn('Fr\u00e5ga 1 av h\u00f6gst 8', p.locator('.ide-intervju').inner_text())
                # En omritning medan \u00e4garen skriver tappar inte svaret, och sidan f\u00e5r inte bli bredare \u00e4n sk\u00e4rmen.
                p.fill('[data-int-falt="utkast"]', 'Ja, men bara boende')
                p.evaluate(LAS_NU)
                self.assertEqual(p.input_value('[data-int-falt="utkast"]'), 'Ja, men bara boende')
                self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), bredd)
                # Text i sidans andra formulär står kvar när nästa fråga visas.
                p.evaluate("document.querySelector('[data-ide-form=\"skapa\"] [name=titel]').value='Påbörjad'")
                p.click('[data-int-form="svar"] button[type=submit]')
                p.wait_for_function("document.querySelector('.ide-intervju').textContent.includes('Fr\u00e5ga 2')")
                self.assertEqual(p.input_value('[data-ide-form="skapa"] [name=titel]'), 'Påbörjad')
                p.evaluate('window.__fkSvar=window.__klar')
                p.click('[data-int="forslag"]')
                p.wait_for_selector('[data-int-form="skicka"]')
                self.assertIn('Svar: Ja, men bara boende', p.input_value('[data-int-falt="text"]'))
                namn, body = p.evaluate('window.__fkFragor.at(-1)')
                self.assertEqual((namn, body['contexts'], len(body['intervju']['svar'])), ('zeus-dialog', [], 2))
                self.assertEqual(self._rpc(p, 'zeus_ide_underlag_skicka'), [])
                self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), bredd)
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
        p.evaluate("location.hash='#cockpit'")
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
        p.click('.fk-mer a[href="#idag"]')
        p.wait_for_selector('#vyRubrik:has-text("väntar på dig")')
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
        p.evaluate("location.hash='#gammal/hem'")
        p.wait_for_selector('[data-hem-kontrollerat="bestall"]')
        p.evaluate("location.hash='#cockpit'")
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
        p.evaluate("location.hash='#cockpit'")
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
        for start, mal in (('gammal/hem', 'gammal/beslut'), ('gammal/beslut', 'gammal/hem')):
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
                self.assertEqual(p.locator('#vy #beslutStatus' if mal == 'gammal/beslut' else '#vy #hemBestall').count(), 1)
                p.evaluate("window.__ckErrors={}")
                self.assertFalse(errors, errors)

    def test_late_success_after_navigation_keeps_current_view(self):
        # Även ett lyckat sent svar får inte skriva över det nyss verifierade antalet.
        for start, mal in (('gammal/hem', 'gammal/beslut'), ('gammal/beslut', 'gammal/hem')):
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
                self.assertEqual(p.locator('#vy #beslutStatus' if mal == 'gammal/beslut' else '#vy #hemBestall').count(), 1)
                p.evaluate("window.__ckErrors={}")
                self.assertFalse(errors, errors)

    # Gömda vyer och deras nya platser (Tobias 2026-12-24, punkt 4 och 5).
    BESTALLNING = r"""() => { const D=window.__ckD,U=window.__ckU,T=new Date().toISOString();
     const b=(n,status,x)=>({bestallning_id:U(n),titel:'Beställning '+n,status,ronder_max:3,ronder:1,bedomning_id:null,utlatande_version:null,utlatande_kod:null,sakerhet:null,sha:null,godkannande_id:null,godkannande_status:null,budget_sek:null,bygguppdrag:0,forbrukat_sek:1.5,branch:null,commit_sha:null,tester_ok:null,kvitto_at:null,oppna_eskaleringar:0,created_at:T,updated_at:T,...x});
     D.zeus_bestallning_status=[b(600,'vantar_godkannande',{titel:'Rapportvyn',bedomning_id:U(601),sha:'a'.repeat(64),utlatande_version:2,utlatande_kod:'KÖR'}),b(602,'godkand',{godkannande_id:U(603),godkannande_status:'giltig',budget_sek:20})];
     D.zeus_beslutsko=[{kalla:'bestallning',id:U(600),niva:'zeus',project_id:null,projekt:null,rubrik:'Rapportvyn',beskrivning:'Utlåtande KÖR',prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:T,svar:'zeus_bygg_godkann'}]; }"""

    def test_gomd_vy_oppnar_den_nya_platsen_och_gar_att_na_i_tva_veckor(self):
        p, errors = self._sida()
        for gammal, rubrik in (('vantar', 'väntar på dig'), ('byggkarta', 'Bygguppdrag'), ('portfolj', 'Projekt'), ('agenter/anthropic', 'Modellerna Zeus använder')):
            p.evaluate("h=>location.hash=h", '#' + gammal)
            p.wait_for_function("t=>document.querySelector('#vyRubrik').textContent.includes(t)", arg=rubrik)
        p.evaluate("location.hash='#gammal/portfolj'")
        p.wait_for_selector('#smulor:has-text("gömd och tas bort")')
        self.assertEqual(p.locator('#smulor a').get_attribute('href'), '#projekt')
        self.assertFalse(errors, errors)

    def test_bygggodkannande_pa_idag_behaller_det_ifyllda(self):
        p, errors = self._sida()
        p.evaluate(self.BESTALLNING)
        p.evaluate("window.__ckD.zeus_beslutsko.push({...window.__ckD.zeus_beslutsko[0],kalla:'godkannande',id:window.__ckU(700),rubrik:'En till'});location.hash='#idag'")
        kort = p.locator('[data-idag-kort$="000600"]')
        kort.locator('summary:has-text("Ja, godkänn och sätt en budget")').click()
        kort.locator('input[name="budget"]').fill('25')
        self.assertFalse(kort.locator('.utv-sha').is_visible(), 'kontrollsumman visas inte för ägaren')
        self.assertEqual(kort.locator('a[href="#idag"]').count(), 0, 'kortet leder inte till sig självt')
        # Ett tryck på ett annat kort ritar om hela sidan medan formuläret är ifyllt.
        p.click('[data-idag-kort$="000700"] [data-idag-gor="intenu"]')
        p.wait_for_selector('[data-idag-kort$="000700"]:has-text("Ligger kvar till i morgon")')
        # Inte nu och Ångra på formulärets eget kort tar inte bort det ifyllda.
        kort.locator('[data-idag-gor="intenu"]').click()
        kort.locator('[data-idag-gor="angra"]').click()
        if not kort.locator('input[name="budget"]').is_visible():
            kort.locator('summary:has-text("Ja, godkänn och sätt en budget")').click()
        self.assertEqual(p.locator('input[name="budget"]').input_value(), '25')
        self.assertTrue(p.locator('input[name="budget"]').is_visible(), 'formuläret är fortfarande utfällt')
        self.assertFalse(errors, errors)

    def test_ny_version_av_en_bestallning_borjar_med_tomma_formular(self):
        # En redan skickad begäran om ändring får inte ligga ifylld på nästa version.
        p, errors = self._sida()
        p.evaluate(self.BESTALLNING)
        p.evaluate("location.hash='#idag'")
        om = "for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))"
        text = p.locator('form[data-lev-form="andra"] textarea')
        for via_tom_ko in (True, False):
            with self.subTest(via_tom_ko=via_tom_ko):
                p.locator('summary:has-text("Be om en ändring")').click()
                self.assertEqual(text.input_value(), '')
                text.fill('Lägg till en sida om priser')
                p.evaluate("()=>{document.activeElement.blur();for(const d of document.querySelectorAll('#vy details'))d.open=false;}")
                if via_tom_ko:
                    p.evaluate("()=>{window.__ko=window.__ckD.zeus_beslutsko;window.__ckD.zeus_beslutsko=[];" + om + "}")
                    p.wait_for_function("!document.querySelector('[data-idag-kort]')")
                p.evaluate("()=>{const D=window.__ckD,U=window.__ckU,n=window.__n=(window.__n||610)+1;D.zeus_beslutsko=window.__ko;Object.assign(D.zeus_bestallning_status[0],{bedomning_id:U(n),sha:'b'.repeat(61)+n,utlatande_version:n});" + om + "}")
                p.wait_for_function("()=>document.querySelector('[data-lev-form=\"godkann\"]')?.dataset.sha.endsWith(window.__n)")
                self.assertEqual(text.input_value(), '')
        self.assertFalse(errors, errors)

    def test_fraga_som_inte_raknas_gar_att_besvara_fran_lanken_i_arenden(self):
        # En teknisk fråga klassas som hanterad av källan. Svaret får inte bara finnas i den gömda Beslutskön.
        p, errors = self._sida()
        p.evaluate(IDAG_JS)
        p.evaluate(r"""() => { const D=window.__ckD,U=window.__ckU,rad=D.zeus_beslutsko.find(r=>r.id===U(960));
         D.zeus_beslutsko=[{...rad,rubrik:'Teknisk fråga: Exempel',niva:'zeus',project_id:null,projekt:null}];
         D.zeus_agarbeslut=[{...D.zeus_agarbeslut[0],typ:'ovrigt',project_id:null,bunt:null,beslutsklass:'teknisk'}];D.zeus_pagar_nu=[];
         const f=window.__ckAgarlage;window.__ckAgarlage=x=>{const l=f(x);l.vantar.poster.forEach(q=>{q.klass='hanteras';q.orsak='x';});l.vantar.hanteras=l.vantar.antal;l.vantar.antal=0;return l;};
         location.hash='#arenden'; }""")
        p.click('#vy a[href="#idag"]')
        p.click('#idagOvriga > summary')
        self.assertEqual(p.locator('#vyRubrik').inner_text(), 'Inget väntar på dig')
        kort = p.locator('#idagOvriga [data-idag-kort$="000960"]')
        kort.locator('[data-idag-gor="nej"]').click()
        kort.locator('text=Du svarade Nej.').wait_for()
        p.evaluate("location.hash='#projekt'")
        p.wait_for_function("window.__ckD.zeus_beslutsko.length===0")
        self.assertFalse(errors, errors)

    def test_skyddad_merge_ar_en_rad_med_lank_utan_ja_och_nej(self):
        # Tobias 2026-12-29 (ärende 1720): bara mergen på GitHub räknas, så raden har en länk och inga svarsknappar.
        p, errors = self._sida()
        p.evaluate(IDAG_JS)
        p.evaluate(r"""() => { const D=window.__ckD,U=window.__ckU,rad=D.zeus_beslutsko.find(r=>r.id===U(960));
         D.zeus_beslutsko=[rad,{...rad,id:U(961),rubrik:'Skyddad merge: #666 <b>Exempel</b>',niva:'zeus',project_id:null,projekt:null}];
         D.zeus_agarbeslut=[D.zeus_agarbeslut[0],{...D.zeus_agarbeslut[0],id:U(961),fragat_av:'cockpit_atgard',rubrik:'Skyddad merge: #666 <b>Exempel</b>',vid_ja:'Mergen väntar på giltigt kvalitetsbevis',project_id:null,bunt:'cockpit272:666:'+'a'.repeat(40),pr_nummer:666}];D.zeus_pagar_nu=[];
         const f=window.__ckAgarlage;window.__ckAgarlage=x=>{const l=f(x);l.vantar.poster.filter(q=>q.nyckel==='ko-'+U(961)).forEach(q=>{q.klass='hanteras';q.orsak='x';});l.vantar.hanteras=1;l.vantar.antal--;return l;};
         location.hash='#arenden'; }""")
        p.click('#vy a[href="#idag"]')
        p.wait_for_selector('#idagInlagg')
        rad = p.locator('#idagInlagg li')
        self.assertEqual(rad.count(), 1)
        self.assertIn('<b>Exempel</b> (nr 666)', rad.inner_text())
        self.assertIn('inget fullständigt provbevis', rad.inner_text())
        self.assertEqual(rad.locator('a').get_attribute('href'), 'https://github.com/Carneteg/Project-Zeus/pull/666')
        self.assertEqual(p.locator('#idagInlagg button').count(), 0)
        self.assertEqual(p.locator('[data-idag-kort$="000961"]').count(), 0, 'inget svarskort för mergen')
        self.assertEqual(p.locator('#idagOvriga').count(), 0)
        self.assertEqual(p.locator('#vyRubrik').inner_text(), '1 beslut väntar på dig', 'raden räknas inte som beslut')
        self.assertEqual(p.locator('[data-idag-kort$="000960"] [data-idag-gor="ja"]').count(), 1, 'andra frågor har kvar Ja')
        self.assertFalse(errors, errors)

    def test_bygguppdrag_visar_bestallningar_och_sag_till_codex(self):
        p, errors = self._sida()
        p.evaluate(self.BESTALLNING)
        p.evaluate("""() => { window.confirm=()=>true; window.__ckRpcSvar={...window.__ckRpcSvar,zeus_claude_instruktion_skapa:a=>{window.__instr=a;return {data:null,error:{message:'nej'}};}}; location.hash='#bygguppdrag'; }""")
        p.wait_for_selector('#beslutBestallningar:has-text("Beställning 602")')
        self.assertIn('Rapportvyn', p.locator('#hemForlopp').inner_text())
        self.assertEqual(p.locator('#hemForlopp a').evaluate_all("l=>l.map(a=>a.getAttribute('href'))"), ['#idag'])
        p.click('#bygCodex > summary')
        p.fill('#kartaText', 'Kör provet igen')
        p.click('[data-karta-skicka]')
        p.wait_for_selector('#bygCodexYta:has-text("Det gick inte att bekräfta")')
        self.assertEqual(p.evaluate("[window.__instr.p_kort,window.__instr.p_text]"), ['allmant', 'Kör provet igen'])
        self.assertTrue(p.locator('[data-karta-skicka]').is_disabled(), 'inget nytt försök förrän listan är kontrollerad')
        self.assertFalse(errors, errors)

    def test_kostnader_visar_projektens_budget(self):
        p, errors = self._sida()
        p.evaluate(IDAG_JS)
        p.evaluate(PROJEKT_JS)
        p.evaluate("location.hash='#ekonomi'")
        p.wait_for_selector('#ekProjektbudget tbody tr')
        tabell = p.locator('#ekProjektbudget').inner_text()
        self.assertIn('Exempelprojektet', tabell)
        self.assertNotIn('Avslutat projekt', tabell)
        self.assertIn('okänt', p.locator('#ekMal').inner_text(), 'utan källa är nettot okänt, inte noll')
        self.assertFalse(errors, errors)

    def test_decision_count_label_follows_home_queue_and_read_errors(self):
        p, errors = self._sida()
        # Fas 2+3: antalet står på Idag i menyn (#vantarAntal, källan zeus_agarlage); #beslutAntal finns inte längre.
        p.wait_for_function("document.querySelector('#vantarAntal')?.getAttribute('aria-label')==='2 beslut väntar på dig'")
        p.evaluate("window.__ckD.zeus_beslutsko=window.__ckD.zeus_beslutsko.slice(0,1);location.hash='#gammal/hem'")
        p.wait_for_selector('#hemBestall')
        # 420: antalet är källans och läses om efter vyns läsning.
        p.wait_for_function("document.querySelector('#vantarAntal').textContent==='1'")
        self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '1 beslut väntar på dig')
        p.evaluate("window.__ckD.zeus_beslutsko=[];location.hash='#gammal/beslut'")
        p.wait_for_function("document.querySelector('#vantarAntal').textContent==='0'")
        self.assertTrue(p.locator('#vantarAntal').is_hidden())
        self.assertEqual(p.locator('#vantarAntal').get_attribute('aria-label'), '0 beslut väntar på dig')
        for route in ('gammal/hem', 'gammal/beslut'):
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
