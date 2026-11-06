"""Cockpitens live-lager i en riktig webbläsare (O7, #490).

Sidan är den byggda Kommandobryggan v3 (sites-admin/v3/index.html). Supabase byts mot en fejkad
klient (page.route på esm.sh) med radformer enligt kontrakten; inget anrop når produktionen och
inga nycklar används. Testet visar det vm-provet (sites-admin/test-v3-cockpit.cjs) inte kan:

  * baslinjen animerar inget; en ny rad i växelloggen utan pågående jobb ger bara en ny terminalrad
    (Cockpit A: ingen dekorativ puls); ett jobb med färsk livssignal ger puls på rätt linje och nod och
    ett datapaket som faktiskt rör sig, och när livssignalen blir inaktuell stannar pulsen;
  * detaljlådan är öppen över läsningen (vyn uppdateras på plats, ritas inte om);
  * Esc stänger lådan;
  * auktoritetsmodalen (#506): "Planera nästa steg" byter till riktningsformuläret, Avbryt stänger och
    modalen kommer inte tillbaka vid nästa läsning, en länk i modalen navigerar och stänger, och vid
    återkomst till cockpiten är modal och låda borta, både i minnesbilden och efter läsningen;
  * reduced-motion: inga animationer, inga paket, all text kvar;
  * mobil (390 px): ingen horisontell rullning.
  * O7d: alla nio leverantörer ur zeus_providers syns utan att etiketter överlappar (1280 och 390 px),
    avstängda är dämpade, och en pågående körning håller linjen arbetande över flera läsningar.
  * O7e: de fyra byggagentkorten (GitHub) syns under kartan vid 1280 och 390 px, även med ett bredare
    reservtypsnitt (DejaVu Sans, som i CI utan Inter), utan krockar och utan horisontell rullning.
  * Tobias 2026-11-06: elva leverantörer (efter 225, 228, 241 och 244) och fjorton får var sin plats
    utan att etiketter krockar med varandra, navet eller händelseloggen, och allt ryms i kartan.

Kräver Playwright med Chromium. Utan dem hoppas testet över, utom när ZEUS_KRAV_WEBBLASARE=1 (CI).
"""
import importlib.util
import os
import unittest
from pathlib import Path
from urllib.parse import urlparse

REPO = Path(__file__).resolve().parents[1]
SIDA = REPO / "sites-admin" / "v3" / "index.html"
PARITET = REPO / "sites-admin" / "v3" / "PARITET.json"
HEM = "https://kommandobryggan.test/v3/#cockpit"
KRAV = os.environ.get("ZEUS_KRAV_WEBBLASARE") == "1"
HAR_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None

# Fejkad Supabase-klient. Tiderna räknas relativt nu i webbläsaren; sidan själv simulerar inget.
STUB = r"""const U=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const min=m=>new Date(Date.now()-m*60000).toISOString();
function data(){
 const P1=U(9),P2=U(10),P3=U(11),P4=U(12);
 const v=(i,prov,model,klass,status,kost,m,task)=>({id:U(100+i),workspace_id:U(50),task_id:task||null,klass,provider:prov,model,tier:null,steg:1,kritisk:false,topp:false,status,tokens_in:100,tokens_out:50,kostnad_sek:kost,godkand:status==='klar',latency_ms:900,fel:status==='fel'?'timeout':null,exekverare:'moln',prompt_version:null,trace_id:null,idempotency_key:null,created_at:min(m),updated_at:min(m),cache_las_tokens:null,cache_skriv_tokens:null});
 return {
  zeus_vaxel_log:[v(1,'anthropic','claude-modell','koda','klar',1.25,3),v(2,'mistral','mistral-large','research','klar',0.4,4),v(3,'moonshot','kimi-k3','granska','klar',0.3,6),v(4,'gemini_vertex_eu','gemini-3-pro','research','klar',0.2,9),v(5,'openai','codex','koda','fel',0,60*30)],
  zeus_kostnadsposter:[{kalla:'ai',post_id:U(101),tid:min(3),belopp_sek:1.25,workspace_id:U(50),project_id:P1,i_budget:true},{kalla:'ai',post_id:U(103),tid:min(6),belopp_sek:0.3,workspace_id:U(50),project_id:P2,i_budget:true}],
  zeus_modell_budget_status:[['anthropic',900,310],['mistral',600,120],['moonshot',500,40],['gemini_vertex_eu',400,60],['openai',300,300]].map(([p,t,f])=>({provider:p,model:'x',sek_per_mtok_in:1,sek_per_mtok_out:1,prognos_liten_sek:null,prognos_stor_sek:null,tak_sek_manad:t,forbrukat_manad_sek:f,kvar_manad_sek:t-f})),
  zeus_projekt_status:[['Refraim',P1,'aktiv','Bygge'],['Sites',P2,'aktiv','Lansering'],['Frisörbokning',P3,'aktiv','Analys'],['Nordlic',P4,'pausad','Idé']].map(([n,id,st,fas])=>({project_id:id,namn:n,status:st,fas,arbetsyta:'projekt',startad:'2026-10-01T00:00:00+00:00',dagar_sedan_start:34,betalningar:0,registreringar:4,svar:1,bevis_uppfyllt:true,bevis_forfallet:false,kop_sek:118.5,kop_utan_bevis_max_sek:null,intakt_verifierad_sek:0,intakt_forra_manaden_sek:0,stoppkriterier:[]})),
  zeus_cell_ekonomi:[{niva:'projekt',project_id:P1,namn:'Refraim',budget_sek:500,forbrukat_manad_sek:220,github_manad_sek:2,forbrukat_totalt_sek:300,intakt_verifierad_sek:0,intakt_antagen_sek:0,netto_sek:-300,manad_start:'2026-11-01T00:00:00+00:00'},{niva:'projekt',project_id:P2,namn:'Sites',budget_sek:300,forbrukat_manad_sek:90,github_manad_sek:0,forbrukat_totalt_sek:90,intakt_verifierad_sek:0,intakt_antagen_sek:0,netto_sek:-90,manad_start:'2026-11-01T00:00:00+00:00'},{niva:'totalt',project_id:null,namn:'Hela Zeus',budget_sek:2500,forbrukat_manad_sek:958,github_manad_sek:3,forbrukat_totalt_sek:1200,intakt_verifierad_sek:0,intakt_antagen_sek:0,netto_sek:-1200,manad_start:'2026-11-01T00:00:00+00:00'}],
  zeus_milstolpar_status:[{milstolpe_id:U(20),initiativ_id:U(21),initiativ:'Refraim',initiativ_status:'aktivt',project_id:P1,titel:'Första betalande kund',mal:'En verifierad betalning',kill_kriterium:'0 kr på 45 d',kill_senast:null,till_steg:null,status:'oppen',kill_utlost:false,kill_orsak:null,bevis_kalla:null,bevis_text:null,markerad_at:null,skapad_at:min(600)}],
  zeus_felko:[],
  zeus_handelselogg:[{tid:min(2),niva:'projekt',project_id:P1,typ:'byggorder',rubrik:'Del 2: Kundpanel',detalj:'byggs',kostnad_sek:2.1,aktor:'zeus',kalla_id:U(30)},{tid:min(8),niva:'zeus',project_id:null,typ:'molnkorning',rubrik:'Molnkörning klar',detalj:null,kostnad_sek:0.3,aktor:'molnet',kalla_id:U(31)},{tid:min(12),niva:'projekt',project_id:P3,typ:'eskalering',rubrik:'Stoppvakten: inget har hänt på 6 h',detalj:null,kostnad_sek:null,aktor:'stoppvakten',kalla_id:U(32)}],
  zeus_beslutsko:[{kalla:'agarbeslut',id:U(40),niva:'projekt',project_id:P3,projekt:'Frisörbokning',rubrik:'Frisörbokning står still',beskrivning:'Inget har hänt på 6 timmar. Planera nästa steg eller ge auktoritet.',prioritet:'hog',forfaller_at:null,belopp_sek:null,skapad_at:min(11),svar:'zeus_agarbeslut_svara'},{kalla:'agarbeslut',id:U(41),niva:'zeus',project_id:null,projekt:null,rubrik:'Merga kvitto 219',beskrivning:null,prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:min(30),svar:'zeus_agarbeslut_svara'}],
  zeus_agarbeslut:[{id:U(40),typ:'ovrigt',status:'vantar',project_id:P3,vid_ja:null,vid_nej:null,fragat_av:'stoppvakt'},{id:U(41),typ:'merge_pr',status:'vantar',project_id:null,vid_ja:null,vid_nej:null,fragat_av:'claude'}],
  puls:[{project_id:P1,projekt:'Refraim',lage:'arbetar',rubrik:'Del 2 av 4 byggs: Kundpanel',del_nr:2,titel:'Kundpanel',delar:4,klara:1,sedan:min(20),kostnad_sek:2.1,vantande_beslut:0,orsak:null,senaste:[]},{project_id:P2,projekt:'Sites',lage:'vantar',rubrik:'Väntar på ditt beslut',del_nr:null,titel:null,delar:3,klara:3,sedan:null,kostnad_sek:null,vantande_beslut:1,orsak:null,senaste:[]},{project_id:P3,projekt:'Frisörbokning',lage:'star_still',rubrik:'Står still sedan 6 h',del_nr:1,titel:'Bokningsflöde',delar:3,klara:0,sedan:min(360),kostnad_sek:null,vantande_beslut:1,orsak:'Inget har hänt på stoppvaktens 6 timmar',senaste:[]},{project_id:P4,projekt:'Nordlic',lage:'pausad',rubrik:'Pausad',del_nr:null,titel:null,delar:0,klara:0,sedan:null,kostnad_sek:null,vantande_beslut:0,orsak:null,senaste:[]}]
 };
}
window.__ckD=data();window.__ckU=U;
export function createClient(){
 const q=(t)=>{const f=[];const k={select(){return k},order(){return k},limit(){return k},range(){return k},gte(){return k},lt(){return k},
  eq(c,v){f.push(r=>r[c]===v);return k},in(c,v){f.push(r=>v.includes(r[c]));return k},maybeSingle:async()=>({data:null}),
  then(ok,nej){const rows=(window.__ckD[t]||[]).filter(r=>f.every(fn=>fn(r)));return Promise.resolve({data:rows,error:null}).then(ok,nej)}};return k};
 return {auth:{getSession:async()=>({data:{session:{user:{email:'agare@example.se',id:'1'},access_token:'x'}}}),onAuthStateChange(){},signOut:async()=>({})},
  rpc:async(n,a)=>{window.__ckRpc=(window.__ckRpc||[]).concat([[n,a]]);
   if(n==='zeus_projekt_puls')return {data:window.__ckD.puls,error:null};
   if(n==='is_admin')return {data:true,error:null};
   if(n==='board_ladder_status')return {data:[],error:null};
   return {data:null,error:{message:'okänt anrop'}}},
  from:q}}"""


# O7d: de nio leverantörerna i drift (zeus_providers) och en pågående körning hos Jev.
LEVERANTORER_JS = r"""() => { const D = window.__ckD, min = m => new Date(Date.now() - m * 60000).toISOString(), U = window.__ckU;
 const lev = (id, namn, aktiv, anteckning) => ({id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: false, aktiv, anteckning: anteckning || null, updated_at: min(60)});
 D.zeus_providers = [lev('anthropic','Anthropic (Claude)',true), lev('deepinfra','DeepInfra (Kimi K3)',false,'Nyckeln avvisas. Pausad 2026-11-05.'),
  lev('gemini_aistudio','Google Gemini (AI Studio)',true), lev('gemini_vertex_eu','Google Gemini (Vertex AI, EU)',true), lev('jev','Jev (TypeSafe AI)',true),
  lev('mistral','Mistral (EU)',true), lev('moonshot','Moonshot (Kimi K3)',true), lev('nebius','Nebius Token Factory (Kimi K3, EU)',false,'Ingen nyckel.'), lev('openai','OpenAI (GPT)',true)];
 D.zeus_trad_korningar = [{meddelande_id: U(700), trad_id: U(690), project_id: U(9), kalla: 'uppdrag', via: 'byggorder', korning_id: U(710), task_id: U(710), status: 'running', kostnad_sek: null, i_budget: true, modell: 'jev/jev-kod', anrop: 1, startad_at: min(3), klar_at: null}];
 // Cockpit A: körningen har en färsk livssignal (ett steg för 1 min sedan); utan den arbetar inget.
 D.agent_events = [{task_id: U(710), created_at: min(1)}];
}"""


# Tobias 2026-11-06: de elva leverantörerna i zeus_providers; med argumentet true kommer tre till ur budgeten
# (zeus_providers.id är en enum, så nummer 12–14 syns som efter en framtida migration: id som namn).
ELVA_JS = r"""(fjorton) => { const D = window.__ckD, min = m => new Date(Date.now() - m * 60000).toISOString();
 const lev = (id, namn, aktiv) => ({id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: true, aktiv, anteckning: null, updated_at: min(60)});
 D.zeus_providers = [lev('anthropic','Anthropic (Claude)',true), lev('deepinfra','DeepInfra (Kimi K3)',false), lev('deepseek','DeepSeek (V4 Flash)',true),
  lev('gemini_aistudio','Google Gemini (AI Studio)',true), lev('gemini_vertex_eu','Google Gemini (Vertex AI, EU)',true), lev('jev','Jev (TypeSafe AI)',true),
  lev('mistral','Mistral (EU)',true), lev('moonshot','Moonshot (Kimi K3)',true), lev('nebius','Nebius Token Factory (Kimi K3, EU)',false), lev('openai','OpenAI (GPT)',true),
  lev('xiaomi_mimo','Xiaomi MiMo (V2.5 Pro)',true)];
 if (fjorton) for (const p of ['framtida_leverantor_a', 'framtida_leverantor_b', 'framtida_leverantor_c'])
  D.zeus_modell_budget_status.push({...D.zeus_modell_budget_status[0], provider: p, forbrukat_manad_sek: 5, kvar_manad_sek: 895});
}"""
# Var sin plats, och varje text och kropp ryms i kartans SVG (inget klipps i kanten).
PLATS_JS = """() => { const svg = document.querySelector('.ck-svg'), s = svg.getBoundingClientRect();
    const pos = [...svg.querySelectorAll('[data-ck-nodg^="lev:"] .kropp')].map(c => c.getAttribute('cx') + ',' + c.getAttribute('cy'));
    const utanfor = [...svg.querySelectorAll('.nod text, .nod .kropp')].filter(e => { const r = e.getBoundingClientRect();
      return r.left < s.left - 0.5 || r.right > s.right + 0.5 || r.top < s.top - 0.5 || r.bottom > s.bottom + 0.5; }).map(e => e.textContent || e.closest('.nod').dataset.ckNodg);
    return {pos, unika: new Set(pos).size, utanfor}; }"""


# O7e: byggagenternas aktivitet (zeus_agent_aktivitet). Zeus byggare saknar rad: kortet säger det.
BYGG_JS = r"""() => { const D = window.__ckD, min = m => new Date(Date.now() - m * 60000).toISOString();
 const a = (agent, oppna, m, pr, titel, merg) => ({agent, oppna_pr: oppna, senaste_aktivitet: min(m), senaste_pr: pr, senaste_titel: titel, mergade_7d: merg});
 D.zeus_agent_aktivitet = [a('claude_code', 2, 4, 522, 'Cockpit O7e: byggagenterna via GitHub i agentfliken', 5),
  a('codex', 1, 60 * 30, 498, 'Codex: kontraktstest för leverantörsvyn', 0), a('kimi', 0, 60 * 3, 520, 'Koordinatorns plan för vecka 45', 1),
  a('research', 3, 1, 600, 'Research', 2)];
}"""
# CI har inte Inter och faller tillbaka på ett bredare typsnitt; samma tvång lokalt (#519 sprack så vid 390 px).
BRED_FONT = "document.addEventListener('DOMContentLoaded', () => { const s = document.createElement('style'); s.textContent = '*{font-family:\"DejaVu Sans\"!important}'; document.head.appendChild(s); });"

KROCK_JS = """() => { const g = [...document.querySelectorAll('.ck-svg .nod')];
    const lador = g.map(n => [...n.querySelectorAll('text')].map(t => t.getBoundingClientRect()));
    const ut = [];
    g.forEach((a, i) => g.forEach((b, j) => { if (j <= i) return;
      const kb = b.querySelector('.kropp').getBoundingClientRect();
      for (const r of lador[i]) for (const q of [...lador[j], kb])
        if (r.left < q.right && q.left < r.right && r.top < q.bottom && q.top < r.bottom) ut.push([a.dataset.ckNodg || 'hub', b.dataset.ckNodg || 'hub']);
      const ka = a.querySelector('.kropp').getBoundingClientRect();
      for (const r of lador[j]) if (r.left < ka.right && ka.left < r.right && r.top < ka.bottom && ka.top < r.bottom) ut.push([b.dataset.ckNodg || 'hub', a.dataset.ckNodg || 'hub']);
    })); return ut; }"""


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright saknas (sätt ZEUS_KRAV_WEBBLASARE=1 för att kräva testet)")
class CockpitLive(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from playwright.sync_api import sync_playwright
        cls.html = SIDA.read_bytes()
        cls.paritet = PARITET.read_bytes()
        cls.pw = sync_playwright().start()
        try:
            channel = os.environ.get("ZEUS_WEBBLASARKANAL", "").strip()
            launch = {"headless": True, **({"channel": channel} if channel else {})}
            cls.browser = cls.pw.chromium.launch(**launch)
        except Exception as e:  # Chromium saknas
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
        return route.abort()  # inget annat når nätet

    def _kontext(self, tema="dark", **ctx):
        """En sida med den fejkade Supabase-klienten; delas med tests/test_mission_control.py."""
        c = self.browser.new_context(viewport=ctx.pop("viewport", {"width": 1440, "height": 1000}),
                                     color_scheme=tema, **ctx)
        self.addCleanup(c.close)
        p = c.new_page()
        fel = []
        p.on("pageerror", lambda e: fel.append(str(e)))
        p.on("dialog", lambda d: d.dismiss())
        p.route("**/*", self._svara)
        return p, fel

    def _sida(self, **ctx):
        p, fel = self._kontext(**ctx)
        p.goto(HEM)
        p.wait_for_selector("#ckSkal", timeout=10000)
        return p, fel

    def test_ny_rad_ger_paket_som_ror_sig_och_ladan_overlever_lasningen(self):
        p, fel = self._sida()
        baslinje = p.evaluate("""() => ({aktiv: document.querySelectorAll('.flode.aktiv').length,
            arbetar: document.querySelectorAll('.nod.arbetar:not(.hub)').length})""")
        self.assertEqual(baslinje, {"aktiv": 0, "arbetar": 0}, "baslinjen animerar inget")
        p.click('.ck-kort[data-ck-nod="lev:mistral"]')
        self.assertTrue(p.locator("#ckLada.oppna").is_visible(), "lådan öppnas från kortet")
        # Cockpit A: en ny rad utan pågående jobb ger en terminalrad men ingen puls.
        rader = p.locator(".ck-terminal > *").count()
        p.evaluate("""() => { const D = window.__ckD, t = new Date().toISOString();
            D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[1], provider: 'mistral', id: window.__ckU(198), status: 'klar',
              created_at: t, updated_at: t}); }""")
        p.wait_for_function(f"() => document.querySelectorAll('.ck-terminal > *').length > {rader} || document.querySelector('.ck-terminal .ck-ny')", timeout=30000)
        self.assertEqual(p.locator(".flode.aktiv, .nod.arbetar").count(), 0, "en ny rad utan jobb ger ingen puls")
        # Ett jobb med färsk livssignal hos Mistral: nästa rad ger puls och paket.
        p.evaluate("""() => { const D = window.__ckD, U = window.__ckU, t = new Date().toISOString(), min = m => new Date(Date.now() - m * 60000).toISOString();
            D.zeus_trad_korningar = [{meddelande_id: U(700), trad_id: U(690), project_id: U(9), kalla: 'uppdrag', via: 'byggorder', korning_id: U(720), task_id: U(720), status: 'running', kostnad_sek: null, i_budget: true, modell: 'mistral/mistral-large', anrop: 1, startad_at: min(2), klar_at: null}];
            D.agent_events = [{task_id: U(720), created_at: t}];
            D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[0], provider: 'mistral', id: U(199), status: 'reserverad', created_at: t, updated_at: t}); }""")
        p.wait_for_function("() => document.querySelector('.flode.aktiv')", timeout=30000)
        aktiva = p.evaluate("() => [...document.querySelectorAll('.flode.aktiv')].map(e => e.dataset.ckLinje)")
        self.assertEqual(aktiva, ["lev:mistral"], "bara leverantören med ett pågående jobb pulserar")
        lagen = []
        for _ in range(4):
            lagen.append(p.evaluate("""() => { const c = document.querySelector('.paket.aktiv');
                return c ? c.getAttribute('cx') + ',' + c.getAttribute('cy') : null; }"""))
            p.wait_for_timeout(120)
        rorliga = [x for x in lagen if x]
        self.assertGreaterEqual(len(set(rorliga)), 2, f"paketet rör sig längs linjen: {lagen}")
        self.assertTrue(p.locator('.nod.arbetar[data-ck-nodg="lev:mistral"]').count() == 1, "noden arbetar")
        self.assertGreaterEqual(p.locator(".ck-terminal .ck-ny").count(), 1, "en ny terminalrad glider in")
        self.assertTrue(p.locator("#ckLada.oppna").is_visible(), "lådan är kvar öppen efter läsningen")
        p.keyboard.press("Escape")
        self.assertEqual(p.locator("#ckLada.oppna").count(), 0, "Esc stänger lådan")
        # Livssignalen blir inaktuell (senaste steget 30 min gammalt): pulsen stannar vid nästa läsning.
        p.evaluate("() => { window.__ckD.agent_events = [{task_id: window.__ckU(720), created_at: new Date(Date.now() - 30 * 60000).toISOString()}]; }")
        p.wait_for_function("() => !document.querySelector('.flode.aktiv') && !document.querySelector('.nod.arbetar')", timeout=30000)
        self.assertEqual(fel, [])

    def test_bred_skarm_som_mockupen(self):
        """O7b: full bredd bredvid menyn, stacken i högerspalten, korten på en rad. Cockpit A: inga noder andas."""
        p, fel = self._sida(viewport={"width": 1920, "height": 1080})
        hoger, kant = p.evaluate("""() => { const i = document.querySelector('.innehall');
            return [document.querySelector('#ckSkal').getBoundingClientRect().right,
                    document.documentElement.clientWidth - parseFloat(getComputedStyle(i).paddingRight)]; }""")
        self.assertGreaterEqual(hoger, kant - 1, f"cockpiten når fönstrets högerkant ({hoger} av {kant} px), inget tak på 1600 px")
        inom = p.evaluate("""() => { const s = document.querySelector('.ck-beslut-stack').getBoundingClientRect(),
            h = document.querySelector('.ck-hoger').getBoundingClientRect();
            return s.left >= h.left - 1 && s.right <= h.right + 1 && s.bottom <= h.bottom + 1; }""")
        self.assertTrue(inom, "beslutsstacken ligger över terminalen i högerspalten")
        rader = p.evaluate("() => new Set([...document.querySelectorAll('.ck-kortrad .ck-kort')].map(k => Math.round(k.getBoundingClientRect().top))).size")
        self.assertEqual(rader, 1, "alla kort på en rad")
        andas = p.eval_on_selector('[data-ck-nodg="lev:mistral"] .kropp', "e => getComputedStyle(e).animationName")
        self.assertEqual(andas, "none", "Cockpit A: en vilande nod andas inte (O7b:s dekorativa andning är borttagen)")
        dod = p.eval_on_selector('[data-ck-nodg="lev:openai"] .kropp', "e => getComputedStyle(e).animationName")
        self.assertEqual(dod, "none", "en stoppad nod andas inte")
        self.assertEqual(fel, [])

    def test_reduced_motion_inga_animationer_men_all_text(self):
        p, fel = self._sida(reduced_motion="reduce")
        p.click('[data-ck-flik="projekt"]')
        p.wait_for_selector('.nod.stillast')
        animationer = p.evaluate("() => document.getAnimations().length")
        self.assertEqual(animationer, 0, "reduced-motion stänger av all rörelse")
        self.assertEqual(p.evaluate("() => [...document.querySelectorAll('.paket')].filter(e => getComputedStyle(e).display !== 'none').length"), 0)
        text = p.inner_text("#ckSkal")
        for t in ("STÅR STILL", "PAUSAD", "Refraim", "Webb ansluten", "Schemaläggare: okänd", "uppdaterad för"):
            self.assertIn(t, text, f"texten {t} finns kvar utan rörelse")
        self.assertEqual(fel, [])

    def test_mobil_utan_horisontell_rullning(self):
        p, fel = self._sida(viewport={"width": 390, "height": 844})
        for flik in ("agenter", "projekt"):
            p.click(f'[data-ck-flik="{flik}"]')
            p.wait_for_timeout(300)
            bredd = p.evaluate("() => document.documentElement.scrollWidth")
            self.assertLessEqual(bredd, 390, f"{flik}: sidan är {bredd} px bred")
        self.assertEqual(fel, [])

    def test_alla_leverantorer_och_pagaende_korning(self):
        """O7d: varje rad i zeus_providers blir en nod; en körning som pågår håller linjen aktiv tills den är klar."""
        for bredd, hojd in ((1280, 900), (390, 844)):
            p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
            p.clock.install()
            p.goto(HEM)
            p.wait_for_selector("#ckSkal", timeout=10000)
            p.evaluate(LEVERANTORER_JS)
            p.clock.run_for(21000)
            p.wait_for_selector('[data-ck-nodg="lev:nebius"]', timeout=10000)
            self.assertEqual(p.locator('[data-ck-nodg^="lev:"]').count(), 9, "nio leverantörsnoder")
            self.assertEqual(p.locator('.nod.avstangd').count(), 2, "deepinfra och nebius är avstängda")
            krock = p.evaluate("""() => { const g = [...document.querySelectorAll('.ck-svg .nod')];
                const lador = g.map(n => [...n.querySelectorAll('text')].map(t => t.getBoundingClientRect()));
                const ut = [];
                g.forEach((a, i) => g.forEach((b, j) => { if (j <= i) return;
                  const kb = b.querySelector('.kropp').getBoundingClientRect();
                  for (const r of lador[i]) for (const q of [...lador[j], kb])
                    if (r.left < q.right && q.left < r.right && r.top < q.bottom && q.top < r.bottom) ut.push([a.dataset.ckNodg || 'hub', b.dataset.ckNodg || 'hub']);
                  const ka = a.querySelector('.kropp').getBoundingClientRect();
                  for (const r of lador[j]) if (r.left < ka.right && ka.left < r.right && r.top < ka.bottom && ka.top < r.bottom) ut.push([b.dataset.ckNodg || 'hub', a.dataset.ckNodg || 'hub']);
                })); return ut; }""")
            self.assertEqual(krock, [], f"{bredd} px: inga etiketter över andra noder eller etiketter")
            self.assertEqual(p.locator('.flode.aktiv[data-ck-linje="lev:jev"]').count(), 1, "pågående körning: linjen arbetar")
            p.clock.run_for(21000)
            p.wait_for_timeout(300)
            p.clock.run_for(4000)
            self.assertEqual(p.locator('.flode.aktiv[data-ck-linje="lev:jev"]').count(), 1, "linjen arbetar kvar efter nästa läsning och pulsens slut")
            self.assertEqual(p.locator('.nod.arbetar[data-ck-nodg="lev:jev"]').count(), 1)
            p.evaluate("() => { for (const k of window.__ckD.zeus_trad_korningar) { k.status = 'completed'; k.klar_at = new Date().toISOString(); } }")
            p.clock.run_for(21000)
            p.wait_for_function("() => !document.querySelector('.flode.aktiv[data-ck-linje=\"lev:jev\"]')", timeout=10000)
            self.assertLessEqual(p.evaluate("() => document.documentElement.scrollWidth"), bredd)
            self.assertEqual(fel, [])

    def test_elva_och_fjorton_leverantorer_utan_krock(self):
        """Tobias 2026-11-06: med i%9 låg leverantör 10 och 11 ovanpå 1 och 2. Nu har var och en sin plats."""
        for antal in (11, 14):
            for bredd, hojd in ((1280, 900), (390, 844)):
                for bred_font in (False, True):
                    namn = f"{antal} leverantörer, {bredd} px{' DejaVu' if bred_font else ''}"
                    p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
                    if bred_font:
                        p.add_init_script(BRED_FONT)
                    p.clock.install()
                    p.goto(HEM)
                    p.wait_for_selector("#ckSkal", timeout=10000)
                    p.evaluate(ELVA_JS, antal == 14)
                    p.clock.run_for(21000)
                    p.wait_for_selector('[data-ck-nodg="lev:xiaomi_mimo"]', timeout=10000)
                    self.assertEqual(p.locator('[data-ck-nodg^="lev:"]').count(), antal, f"{namn}: en nod per leverantör")
                    plats = p.evaluate(PLATS_JS)
                    self.assertEqual(plats["unika"], antal, f"{namn}: var sin plats ({plats['pos']})")
                    self.assertEqual(plats["utanfor"], [], f"{namn}: allt ryms i kartan")
                    self.assertEqual(p.evaluate(KROCK_JS), [], f"{namn}: inga etiketter över andra noder, navet, händelseloggen eller etiketter")
                    self.assertLessEqual(p.evaluate("() => document.documentElement.scrollWidth"), bredd, f"{namn}: ingen horisontell rullning")
                    if antal == 11 and bredd == 1280 and not bred_font and os.environ.get("ZEUS_SKARMDUMP"):
                        p.locator(".ck-karta").screenshot(path=os.environ["ZEUS_SKARMDUMP"])
                    self.assertEqual(fel, [])

    def test_byggagenter_via_github(self):
        """O7e: fyra byggagentkort under kartan; leverantörsnoderna behåller sina platser och etiketter."""
        for bredd, hojd in ((1280, 900), (390, 844)):
            for bred_font in (False, True):
                namn = f"{bredd} px{' DejaVu' if bred_font else ''}"
                p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
                if bred_font:
                    p.add_init_script(BRED_FONT)
                p.clock.install()
                p.goto(HEM)
                p.wait_for_selector("#ckSkal", timeout=10000)
                self.assertEqual(p.locator(".ck-bygg").count(), 4, f"{namn}: fyra byggagentkort även utan data")
                self.assertEqual(p.locator(".ck-bygg.alder-aldrig").count(), 4)
                p.evaluate(LEVERANTORER_JS)
                p.evaluate(BYGG_JS)
                p.clock.run_for(21000)
                p.wait_for_selector('.ck-bygg.alder-nu[data-ck-nod="bygg:claude_code"]', timeout=10000)
                if bred_font:
                    self.assertIn("DejaVu", p.eval_on_selector(".ck-bygg .namn", "e => getComputedStyle(e).fontFamily"))
                self.assertEqual(p.locator('[data-ck-nodg^="lev:"]').count(), 9, f"{namn}: nio leverantörsnoder kvar")
                self.assertEqual(p.evaluate(KROCK_JS), [], f"{namn}: inga etiketter över andra noder eller etiketter")
                kort = p.evaluate("""() => [...document.querySelectorAll('.ck-bygg')].map(k => { const r = k.getBoundingClientRect();
                    const ut = [...k.querySelectorAll('.huvud, .ck-bygg-status, .uppgift, .fot, .namn, .roll, .badge')].filter(e => {
                      const q = e.getBoundingClientRect(); return q.left < r.left - 0.5 || q.right > r.right + 0.5 || q.bottom > r.bottom + 0.5; }).map(e => e.className);
                    return {id: k.dataset.ckNod, r: [r.left, r.top, r.right, r.bottom], ut, syns: r.width > 120 && r.height > 60,
                      namn: k.querySelector('.namn').scrollWidth <= k.querySelector('.namn').clientWidth + 1}; })""")
                self.assertEqual([k["id"] for k in kort], ["bygg:codex", "bygg:claude_code", "bygg:kimi", "bygg:zeus_byggare"])
                for k in kort:
                    self.assertTrue(k["syns"], f"{namn}: {k['id']} syns")
                    self.assertEqual(k["ut"], [], f"{namn}: {k['id']}: inget sticker ut ur kortet")
                    self.assertTrue(k["namn"], f"{namn}: {k['id']}: namnet får plats utan att kortas")
                for i, a in enumerate(kort):
                    for b in kort[i + 1:]:
                        ra, rb = a["r"], b["r"]
                        self.assertFalse(ra[0] < rb[2] and rb[0] < ra[2] and ra[1] < rb[3] and rb[1] < ra[3], f"{namn}: {a['id']} och {b['id']} överlappar")
                karta = p.eval_on_selector(".ck-karta", "e => e.getBoundingClientRect().bottom")
                self.assertGreaterEqual(min(k["r"][1] for k in kort), karta, f"{namn}: byggagenterna ligger under kartan")
                self.assertIn("via GitHub · uppdateras var 10:e min", p.inner_text(".ck-byggtitel"))
                self.assertLessEqual(p.evaluate("() => document.documentElement.scrollWidth"), bredd, f"{namn}: ingen horisontell rullning")
                p.click('.ck-bygg[data-ck-nod="bygg:claude_code"]')
                p.wait_for_selector("#ckLada.oppna")
                lank = p.locator('#ckLada a[href="https://github.com/Carneteg/Project-Zeus/pull/522"]')
                self.assertEqual(lank.count(), 1, f"{namn}: lådan länkar till PR:en")
                self.assertIn("#522 Cockpit O7e", lank.inner_text())
                self.assertIn("4 min sedan", p.inner_text("#ckLada"))
                self.assertEqual(fel, [])

    def test_zeus_egen_cell_ar_sjalvbygge_vid_hubben(self):
        """Tobias 2026-11-05: Zeus egen cell går aldrig till marknaden. Satellit vid Zeus Core, utan krockar."""
        for bredd, hojd in ((1280, 900), (390, 844)):
            for bred_font in (False, True):
                namn = f"{bredd} px{' DejaVu' if bred_font else ''}"
                p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
                if bred_font:
                    p.add_init_script(BRED_FONT)
                p.clock.install()
                p.goto(HEM)
                p.wait_for_selector("#ckSkal", timeout=10000)
                p.click('[data-ck-flik="projekt"]')
                p.evaluate("""() => { const D = window.__ckD, U = window.__ckU, Z = U(14), r = D.zeus_projekt_status[0];
                    D.zeus_projekt_status.push({...r, project_id: Z, namn: 'Zeus', status: 'pausad', fas: 'Pausat'});
                    D.zeus_projekt_infrastruktur = [{project_id: Z, slug: 'project-zeus', repo: 'Carneteg/Project-Zeus', team_id: '', status: 'klar', retry_at: r.startad, created_at: r.startad, service: null, code: null, repo_id: null, repo_sha: null, vercel_project: null, checked_at: null, hinder: null, http_status: null}];
                    D.puls.push({...D.puls[3], project_id: Z, projekt: 'Zeus', delar: 5, klara: 1});
                    // Tre projekt i IDÉ, ett med långt namn (22 tecken ritas): etiketterna får inte nå satelliten.
                    D.zeus_projekt_status.push({...r, project_id: U(15), namn: 'Ett mycket långt idénamn med svans', fas: 'Idé'},
                      {...r, project_id: U(16), namn: 'Andra idén', fas: 'Idé'}); }""")
                p.clock.run_for(21000)
                sel = '[data-ck-nodg="prj:00000000-0000-4000-8000-000000000014"]'
                p.wait_for_selector(".ck-svg " + sel, timeout=10000)
                self.assertEqual(p.eval_on_selector(sel + " .statusring", "e => e.getAttribute('cx')"), "130", f"{namn}: satellit vid hubben, inte i en faskolumn")
                self.assertIn("Självbygge", p.eval_on_selector(".ck-svg " + sel, "e => e.textContent"))
                # Bara par med satelliten: att ett långt IDÉ-namn kan nå hubbens kropp fanns före självbygget.
                sat = "prj:00000000-0000-4000-8000-000000000014"
                self.assertEqual([k for k in p.evaluate(KROCK_JS) if sat in k], [], f"{namn}: inga etiketter över självbygget eller dess etiketter")
                p.click(".ck-svg " + sel)
                p.wait_for_selector(".cockpit-lada.oppna", timeout=5000)
                self.assertEqual(fel, [], namn)

    def test_auktoritetsmodal_hela_flodet(self):
        """#506: modalens val får effekt, och modalen återkommer inte efter svar eller navigation."""
        p, fel = self._kontext()
        p.clock.install()
        p.goto(HEM)
        p.wait_for_selector("#ckSkal", timeout=10000)
        kort = '.ck-kort[data-ck-nod="prj:00000000-0000-4000-8000-000000000011"]'
        lasning = lambda: (p.clock.run_for(21000), p.wait_for_timeout(400))
        def oppna_auktoritet():
            if p.locator("#ckLada.oppna").count():
                p.keyboard.press("Escape")  # lådan står med rätta kvar efter Avbryt i modalen
            p.click('button[data-ck-flik="projekt"]')
            p.wait_for_selector(kort)
            p.click(kort)
            p.wait_for_selector("#ckLada.oppna")
            p.click('#ckLada [data-ck-modal="auktoritet"]')
            p.wait_for_selector(".ck-modal h3:has-text('Ge auktoritet')")
        def traffas(sel):
            return p.eval_on_selector(sel, """e => { const r = e.getBoundingClientRect();
                const t = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
                return !!t && (t === e || e.contains(t)); }""")

        oppna_auktoritet()
        for sel in ('.ck-modal a.auk-rad[href="#ekonomi"]', '.ck-modal button.auk-rad[data-ck-modal="riktning"]', ".ck-modal [data-ck-modalstang]"):
            self.assertTrue(traffas(sel), f"klick på {sel} når knappen, inget ligger över")
        p.click('.ck-modal button.auk-rad[data-ck-modal="riktning"]')
        self.assertTrue(p.locator("#ckRiktningText").is_visible(), "Planera nästa steg byter till riktningsformuläret")
        p.click(".ck-modal [data-ck-modalstang]")
        self.assertEqual(p.locator(".ck-modal").count(), 0, "Avbryt stänger modalen")
        lasning()
        self.assertEqual(p.locator(".ck-modal").count(), 0, "modalen kommer inte tillbaka vid nästa läsning")

        oppna_auktoritet()
        lasning()  # minnesbilden sparas med modalen öppen, som i drift
        self.assertEqual(p.locator(".ck-modal").count(), 1, "modalen står kvar över en läsning medan den är öppen")
        p.click('.ck-modal a.auk-rad[href="#ekonomi"]')
        p.wait_for_function("() => location.hash === '#ekonomi'")
        p.wait_for_selector("#vyRubrik:has-text('Ekonomi')")
        self.assertEqual(p.locator(".ck-modal").count(), 0, "länken stänger modalen")
        lasning()
        self.assertEqual(p.locator(".ck-modal, #ckSkal").count(), 0, "en sen cockpitläsning ritar inte över Ekonomi")

        # Minnesbilden ritas och ersätts inom samma uppgift som läsningen; en observatör ser varje ögonblick.
        p.evaluate("""() => { window.__sett = []; const v = document.getElementById('vy');
            const titta = () => { if (v.querySelector('.ck-modal')) window.__sett.push('modal');
                                  if (v.querySelector('#ckLada.oppna')) window.__sett.push('lada'); };
            new MutationObserver(titta).observe(v, {childList: true, subtree: true, attributes: true});
            location.hash = '#cockpit'; }""")
        p.wait_for_selector("#ckSkal")
        p.wait_for_timeout(300)
        self.assertEqual(p.evaluate("() => [...new Set(window.__sett)]"), [], "minnesbilden visar varken modal eller öppen låda vid återkomst")
        lasning()
        self.assertEqual(p.locator(".ck-modal").count(), 0, "ingen modal efter läsningen")
        self.assertEqual(p.locator("#ckLada.oppna").count(), 0, "ingen öppen låda efter läsningen")
        self.assertEqual(fel, [])


if __name__ == "__main__":
    unittest.main()
