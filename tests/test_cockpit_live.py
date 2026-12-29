"""Cockpitens live-lager i en riktig webbläsare (O7, #490).

Sidan är den byggda Kommandobryggan v3 (sites-admin/v3/index.html). Supabase byts mot en fejkad
klient (page.route på esm.sh) med radformer enligt kontrakten; inget anrop når produktionen och
inga nycklar används. Testet visar det vm-provet (sites-admin/test-v3-cockpit.cjs) inte kan:

  * baslinjens Zeus-nav visar lugn beredskap, aldrig arbetspuls; en ny rad i växelloggen utan pågående
    jobb ger bara en ny terminalrad; ett jobb med färsk livssignal ger puls på rätt linje och nod och
    ett datapaket som faktiskt rör sig, och när livssignalen blir inaktuell stannar pulsen;
  * detaljlådan är öppen över läsningen (vyn uppdateras på plats, ritas inte om);
  * Esc stänger lådan;
  * auktoritetsmodalen (#506): "Planera nästa steg" byter till riktningsformuläret, Avbryt stänger och
    modalen kommer inte tillbaka vid nästa läsning, en länk i modalen navigerar och stänger, och vid
    återkomst till cockpiten är modal och låda borta, både i minnesbilden och efter läsningen;
  * reduced-motion som standard: inga animationer, inga paket, all text kvar; uttryckligt rörelseval
    gäller bara cockpit, sparas och skapar aldrig arbetspuls utan färsk signal;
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
# Läsrytmen (09-lasrytm.js) läser den öppna vyn var 30:e sekund, och när fliken blir synlig igen bara om
# läsningen då är äldre än så. Proven gör läsningen "för gammal" och säger att fliken syns, i stället för att
# vänta 30 s: LAS_NU åldrar sidans lässlingor (window.__lasSlingor, se setUpClass) och skickar visibilitychange.
LAS_NU = "for(const s of window.__lasSlingor)s.nasta=0;document.dispatchEvent(new Event('visibilitychange'))"
# Med installerad klocka: en omläsning hinner alltid ske (30 s intervall plus högst 5 s till nästa tick).
LAS_INTERVALL_MS = 35000
KRAV = os.environ.get("ZEUS_KRAV_WEBBLASARE") == "1"
HAR_PLAYWRIGHT = importlib.util.find_spec("playwright") is not None

# Fejkad Supabase-klient. Tiderna räknas relativt nu i webbläsaren; sidan själv simulerar inget.
STUB = r"""const U=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const min=m=>new Date(Date.now()-m*60000).toISOString();
function data(){
 const P1=U(9),P2=U(10),P3=U(11),P4=U(12);
 const lr=(id,projekt,x)=>({project_id:id,projekt,station:'bygg',lage:'zeus_arbetar',vem:'zeus',nasta_steg:'Zeus arbetar',varfor:null,sedan:null,vantar_pa_dig:[],antal_vantar:0,motsagelser:[],...x});
 const v=(i,prov,model,klass,status,kost,m,task)=>({id:U(100+i),workspace_id:U(50),task_id:task||null,klass,provider:prov,model,tier:null,steg:1,kritisk:false,topp:false,status,tokens_in:100,tokens_out:50,kostnad_sek:kost,godkand:status==='klar',latency_ms:900,fel:status==='fel'?'timeout':null,exekverare:'moln',prompt_version:null,trace_id:null,idempotency_key:null,created_at:min(m),updated_at:min(m),cache_las_tokens:null,cache_skriv_tokens:null});
 return {
  board_projects:[{id:U(99),slug:'project-zeus'}],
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
  // Projektens läge (308): Sites vilar (pulsen säger vantar) men inget väntar på ägaren; Frisörbokning väntar på ägaren.
  lage:[lr(P1,'Refraim',{station:'bygg',nasta_steg:'Bygger del 2 av 4: Kundpanel'}),lr(P2,'Sites',{station:'mal',nasta_steg:'Zeus tar fram nästa byggplan mot målet'}),
   lr(P3,'Frisörbokning',{station:'bygg',lage:'vantar_dig',vem:'tobias',nasta_steg:'Svara på: Frisörbokning står still',vantar_pa_dig:[{kalla:'agarbeslut',id:U(40),rubrik:'Frisörbokning står still',skapad_at:min(11)}],antal_vantar:1}),
   lr(P4,'Nordlic',{station:'ide',lage:'pausad',vem:'ingen',nasta_steg:'Projektet är pausat'})],
  puls:[{project_id:P1,projekt:'Refraim',lage:'arbetar',rubrik:'Del 2 av 4 byggs: Kundpanel',del_nr:2,titel:'Kundpanel',delar:4,klara:1,sedan:min(20),kostnad_sek:2.1,vantande_beslut:0,orsak:null,senaste:[]},{project_id:P2,projekt:'Sites',lage:'vantar',rubrik:'Väntar på ditt beslut',del_nr:null,titel:null,delar:3,klara:3,sedan:null,kostnad_sek:null,vantande_beslut:1,orsak:null,senaste:[]},{project_id:P3,projekt:'Frisörbokning',lage:'star_still',rubrik:'Står still sedan 6 h',del_nr:1,titel:'Bokningsflöde',delar:3,klara:0,sedan:min(360),kostnad_sek:null,vantande_beslut:1,orsak:'Inget har hänt på stoppvaktens 6 timmar',senaste:[]},{project_id:P4,projekt:'Nordlic',lage:'pausad',rubrik:'Pausad',del_nr:null,titel:null,delar:0,klara:0,sedan:null,kostnad_sek:null,vantande_beslut:0,orsak:null,senaste:[]}]
 };
}
window.__ckD=data();window.__ckU=U;
window.__ckTask=(id,project,goal,status='running')=>({id,goal,status,cost_sek:null,result:null,error:null,created_at:min(40),completed_at:null,claimed_by:U(50),board_project_id:project,projekt_id:null,source:'test',projekt_typ:null});
window.__ckEvent=(task,m=1)=>({id:'event-'+task,task_id:task,event_type:'agent_result',data:{step:1},created_at:min(m)});
export function createClient(){
 const q=(t)=>{const f=[],orders=[];let first=0,last=Infinity;const k={select(){return k},order(c,o={}){orders.push([c,o]);return k},limit(n){last=first+n;return k},range(a,b){first=a;last=b+1;return k},
  gte(c,v){f.push(r=>r[c]>=v);return k},lte(c,v){f.push(r=>r[c]<=v);return k},lt(c,v){f.push(r=>r[c]<v);return k},
  eq(c,v){f.push(r=>r[c]===v);return k},neq(c,v){f.push(r=>r[c]!==v);return k},in(c,v){f.push(r=>v.includes(r[c]));return k},maybeSingle:async()=>({data:null}),
  or(s){f.push(r=>s.split(',').some(x=>{const m=/^(\w+)\.eq\.(.*)$/.exec(x);return m&&r[m[1]]===m[2]}));return k},
  then(ok,nej){if(window.__ckHang?.[t])return new Promise(()=>{});
   const run=()=>{const rows=(window.__ckD[t]||[]).filter(r=>f.every(fn=>fn(r)));
   rows.sort((a,b)=>{for(const [c,o] of orders){if(a[c]===b[c])continue;if(a[c]==null)return o.nullsFirst?-1:1;if(b[c]==null)return o.nullsFirst?1:-1;return (a[c]<b[c]?-1:1)*(o.ascending===false?-1:1)}return 0});
   return {data:window.__ckErrors?.[t]?null:rows.slice(first,last),count:rows.length,error:window.__ckErrors?.[t]||null}};
   // __ckGateOnce[t]: nästa läsning av t väntar på löftet och läser data och fel först när det släpps.
   const g=window.__ckGateOnce?.[t];if(g){delete window.__ckGateOnce[t];return g.then(run).then(ok,nej);}
   return Promise.resolve(run()).then(ok,nej)}};return k};
 return {auth:{getSession:async()=>({data:{session:{user:{email:'agare@example.se',id:'1'},access_token:'x'}}}),onAuthStateChange(){},signOut:async()=>({})},
  rpc:async(n,a)=>{window.__ckRpc=(window.__ckRpc||[]).concat([[n,a]]);
   if(window.__ckRpcSvar?.[n])return window.__ckRpcSvar[n](a);
   if(n==='zeus_projekt_puls')return {data:window.__ckD.puls,error:null};
   // Utan __ckD.lage är 308 inte i drift: funktionen saknas.
   if(n==='zeus_projektens_lage')return window.__ckD.lage?{data:window.__ckD.lage,error:null}:{data:null,error:{code:'PGRST202',message:'Could not find the function public.zeus_projektens_lage'}};
   // 420: källan zeus_agarlage. Den falska källan räknar kön och felkön som servern gör (count, inte listlängd);
   // __ckAgarlage(D) kan ersätta svaret. Kan kön inte läsas kan inte källan heller.
   if(n==='zeus_agarlage'){const D=window.__ckD,E=window.__ckErrors||{};
    if(E.zeus_agarlage||E.zeus_beslutsko)return {data:null,error:{message:'denied'}};
    if(window.__ckAgarlage)return {data:window.__ckAgarlage(D),error:null};
    const ko=(D.zeus_beslutsko||[]).map(r=>({nyckel:'ko-'+r.id,kalla:'ko',klass:'beslut',orsak:'Väntar på ditt svar.',osaker:false})),f=D.zeus_felko||[];
    const tal=(n,s)=>({etikett:n,kalla:'prov',tak_sek:s,budget_sek:s,forbrukat_sek:0,forbrukat_status:'faktisk',kvar_sek:s});
    return {data:{version:420,genererad_at:new Date().toISOString(),vantar:{antal:ko.length,hanteras:0,kallor:{ko:ko.length,lage:0,drift:0,arbete:0,arende:0},poster:ko},
     felko:{antal:f.length,per_arbetsyta:{}},halsa:{regler:[],roda:0},drift:{delar:[],fel:null},projekt:[],
     kostnad:{totaltak:(({budget_sek,...x})=>x)(tal('Totaltak för hela Zeus',5000)),zeus_egen:(({tak_sek,...x})=>x)(tal('Zeus egen drift',2000)),reserverad_sek:0,okand_kostnad_antal:0},
     omraden:{vakter:{},bygge:{},granskning:{}},motsagelser:[]},error:null};}
   if(n==='is_admin')return {data:true,error:null};
   if(n==='board_ladder_status')return {data:[],error:null};
   return {data:null,error:{message:'okänt anrop'}}},
  from:q}}"""


# O7d: de nio leverantörerna i drift (zeus_providers) och en pågående körning hos Jev.
LEVERANTORER_JS = r"""() => { const D = window.__ckD, min = m => new Date(Date.now() - m * 60000).toISOString(), U = window.__ckU;
 const lev = (id, namn, aktiv, anteckning) => ({id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: false, aktiv, anteckning: anteckning || null, updated_at: min(60)});
 D.zeus_providers = [lev('anthropic','Anthropic (Claude)',true), lev('deepseek','DeepSeek (V4.1 Flash)',false,'Nyckeln avvisas. Pausad 2026-11-05.'),
  lev('gemini_aistudio','Google Gemini (AI Studio)',true), lev('gemini_vertex_eu','Google Gemini (Vertex AI, EU)',true), lev('jev','Jev (TypeSafe AI)',true),
  lev('mistral','Mistral (EU)',true), lev('moonshot','Moonshot (Kimi K3)',true), lev('xiaomi_mimo','Xiaomi MiMo (V2.6-Pro)',false,'Ingen nyckel.'), lev('openai','OpenAI (GPT)',true)];
 D.zeus_trad_korningar = [{meddelande_id: U(700), trad_id: U(690), project_id: U(9), kalla: 'uppdrag', via: 'byggorder', korning_id: U(710), task_id: U(710), status: 'running', kostnad_sek: null, i_budget: true, modell: 'jev/jev-kod', anrop: 1, startad_at: min(3), klar_at: null}];
 // Cockpit A: körningen har en färsk livssignal (ett steg för 1 min sedan); utan den arbetar inget.
 D.agent_tasks = [window.__ckTask(U(710), U(9), 'Bygg kundpanelen')];
 D.agent_events = [window.__ckEvent(U(710))];
 D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[0],id:U(198),task_id:U(710),provider:'jev',model:'jev-kod',created_at:min(2),updated_at:min(2)});
}"""


# 295 (#516): de nio leverantörerna i zeus_providers; med argumentet true kommer tre till ur budgeten
# (zeus_providers.id är en enum, så nummer 12–14 syns som efter en framtida migration: id som namn).
ELVA_JS = r"""(fjorton) => { const D = window.__ckD, min = m => new Date(Date.now() - m * 60000).toISOString();
 const lev = (id, namn, aktiv) => ({id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: true, aktiv, anteckning: null, updated_at: min(60)});
 D.zeus_providers = [lev('anthropic','Anthropic (Claude)',true), lev('deepseek','DeepSeek (V4 Flash)',false),
  lev('gemini_aistudio','Google Gemini (AI Studio)',true), lev('gemini_vertex_eu','Google Gemini (Vertex AI, EU)',true), lev('jev','Jev (TypeSafe AI)',true),
  lev('mistral','Mistral (EU)',true), lev('moonshot','Moonshot (Kimi K3)',true), lev('xiaomi_mimo','Xiaomi MiMo (V2.5 Pro)',false), lev('openai','OpenAI (GPT)',true)];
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
        # Lässlingorna exponeras för LAS_NU; sidan i övrigt serveras som den är byggd.
        html = SIDA.read_bytes()
        slut = html.rindex(b"</script>")
        cls.html = html[:slut] + b"\nwindow.__lasSlingor=LAS_SLINGOR;\n" + html[slut:]
        cls.paritet = PARITET.read_bytes()
        cls.pw = sync_playwright().start()
        try:
            channel = os.environ.get("ZEUS_WEBBLASARKANAL", "").strip()
            launch = {"headless": True, **({"channel": channel} if channel else {})}
            binary = os.environ.get("ZEUS_WEBBLASARE_BINAR", "").strip()
            if binary:
                launch["executable_path"] = binary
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

    def _kontext(self, tema="dark", dialog=None, **ctx):
        """En sida med den fejkade Supabase-klienten; delas med tests/test_mission_control.py."""
        c = self.browser.new_context(viewport=ctx.pop("viewport", {"width": 1440, "height": 1000}),
                                     color_scheme=tema, **ctx)
        self.addCleanup(c.close)
        # Mörkt är standard (Tobias 2026-12-24); proven väljer Följ systemet så att color_scheme styr temat.
        c.add_init_script("if(!localStorage.getItem('zeus.tema'))localStorage.setItem('zeus.tema','system')")
        p = c.new_page()
        fel = []
        p.on("pageerror", lambda e: fel.append(str(e)))
        p.on("dialog", dialog or (lambda d: d.dismiss()))
        p.route("**/*", self._svara)
        return p, fel

    def _sida(self, **ctx):
        p, fel = self._kontext(**ctx)
        p.goto(HEM)
        p.wait_for_selector("#ckSkal", timeout=10000)
        return p, fel

    def _detaljer(self, p):
        """Äldre ekonomi- och leverantörskort finns kvar under Fler detaljer."""
        if not p.locator('.ck-extra').evaluate('e => e.open'):
            p.click('.ck-extra > summary')

    def test_ideatgarder_fran_blockerad_till_ratt_budget_i_bada_teman(self):
        from tests.test_resa_ide import KORT

        bakgrund = "e => getComputedStyle(e).backgroundColor"
        rubrik = "Godkänn version 1 med budget och mandat"
        motivering = "Jag vill gå vidare till ett separat beslut om budget och mandat."
        # Arbetsytan (Tobias 2026-12-14): knappfärgen --fk-knapp i 12-arbetsyta.css, med en gradient ovanpå.
        for tema, lila in (("dark", "rgb(74, 80, 214)"), ("light", "rgb(69, 83, 230)")):
            with self.subTest(tema=tema):
                fragor = []

                def svara(dialog):
                    fragor.append(dialog.message)
                    if len(fragor) == 2:
                        dialog.accept()
                    else:
                        dialog.dismiss()

                p, fel = self._sida(tema=tema, dialog=svara)
                ide_id = p.evaluate("""kort => {
                    const D = window.__ckD, U = window.__ckU, tid = new Date().toISOString();
                    const bas = {kalla:'tobias', kort, ronder:1, created_at:tid, domare_utlatande:'Rimligt.'};
                    const blockerad = {...bas, status:'analys', rond_uppdrag:[
                        {roll:'domare',status:'completed'}, {roll:'board',status:'failed'}]};
                    const vantande = {...bas, status:'vantar_godkannande', board_version:1,
                        board_kod:'KÖR', board_utlatande:'Styrelsen rekommenderar idén.', board_sha:'a'.repeat(64)};
                    D.zeus_ide_status = [
                        {...vantande, ide_id:U(810), titel:'Tidigare väntande idé', created_at:'2025-02-01T00:00:00Z'},
                        {...blockerad, ide_id:U(809), titel:'Ytterligare blockerad idé'},
                        {...blockerad, ide_id:U(808), titel:'Idén som överstyrs', created_at:'2025-01-01T00:00:00Z'}];
                    D.zeus_ide_underlag_status = [{underlag_id:U(811), filnamn:'underlag.md', typ:'md',
                        storlek:100, status:'ofullstandigt', lage:'ofullstandigt', saknas:['kostnad'], created_at:tid}];
                    window.__ckRpcSvar = {zeus_ide_board_overstyr: ({p_ide, p_motivering}) => {
                        const rad = D.zeus_ide_status.find(r => r.ide_id === p_ide);
                        Object.assign(rad, {status:'vantar_godkannande', board_version:1, board_kod:'OKLAR',
                            board_utlatande:'ÄGARENS BESLUT: ' + p_motivering, board_sha:'b'.repeat(64)});
                        return {data:{ide_id:p_ide, status:rad.status, board_sha:rad.board_sha}, error:null};
                    }};
                    location.hash = '#ideer';
                    return U(808);
                }""", KORT)
                komp = p.get_by_role("button", name="Komplettera", exact=True)
                self.assertEqual(komp.evaluate(bakgrund), lila)
                # Den äldre idéns formulär ska först öppnas av ägaren.
                budget = p.get_by_text(rubrik, exact=True)
                gammalt_falt = p.locator('[data-ide-form="godkann"] input[name="bygge"]')
                self.assertFalse(gammalt_falt.is_visible())
                self.assertEqual(budget.evaluate(bakgrund), lila)
                budget.press("Shift+Tab")
                p.keyboard.press("Tab")
                self.assertTrue(budget.evaluate("e => e.matches(':focus-visible')"))
                p.keyboard.press("Enter")
                self.assertTrue(gammalt_falt.is_visible())
                budget.press("Space")
                self.assertFalse(gammalt_falt.is_visible())

                p.locator('[data-ide-flik="blockerad"]').click()
                p.locator(f'[data-ide-valj="{ide_id}"]').click()
                overstyr = p.get_by_text("Gå vidare utan Styrelsen", exact=True)
                self.assertEqual(overstyr.evaluate(bakgrund), lila)
                overstyr.press("Shift+Tab")
                p.keyboard.press("Tab")
                self.assertTrue(overstyr.evaluate("e => e.matches(':focus-visible')"))
                p.keyboard.press("Space")
                form = p.locator('[data-ide-form="overstyr"]')
                form.locator("textarea").fill(motivering)
                spara = form.get_by_role("button", name="Spara mitt beslut")
                spara.press("Enter")
                ideanrop = "() => window.__ckRpc.filter(([n]) => n.startsWith('zeus_ide_'))"
                self.assertEqual(p.evaluate(ideanrop), [])
                form.locator("textarea").fill(motivering)
                spara.press("Enter")

                aktuell = p.locator(f'[data-ide-kort="{ide_id}"][data-ide-status="vantar_godkannande"]')
                falt = aktuell.locator('[data-ide-form="godkann"] input[name="bygge"]')
                falt.wait_for(timeout=5000)
                self.assertEqual(p.locator('[data-ide-flik="vantar"]').get_attribute("aria-selected"), "true")
                self.assertEqual(aktuell.get_by_text(rubrik, exact=True).evaluate(bakgrund), lila)
                self.assertTrue(aktuell.locator('[data-ide-form="godkann"] [name="mandat"]').first.is_visible())
                p.wait_for_function("document.activeElement?.textContent === 'Ditt beslut'", timeout=5000)
                self.assertEqual(len(fragor), 2)
                self.assertTrue(all("Idén som överstyrs" in fraga for fraga in fragor))
                self.assertEqual(p.evaluate(ideanrop), [
                    ["zeus_ide_board_overstyr", {"p_ide": ide_id, "p_motivering": motivering}]])
                p.evaluate("location.hash = '#gammal/beslut'")
                detaljer = p.get_by_role("button", name="Detaljer →").first
                # I Beslut är Detaljer neutral, så att bara Ja och Nej framhävs (Tobias 2026-12-22).
                self.assertNotEqual(detaljer.evaluate(bakgrund), lila)
                self.assertEqual(fel, [])

    def test_arbetsrum_vantar_pa_agaren_utan_gron_tomgang(self):
        p, fel = self._sida()
        p.evaluate("""() => {
            const D=window.__ckD,U=window.__ckU,P=U(9),T=new Date().toISOString();
            const title='Polymorphic AI Engine: AI som patchar en DNA-graf i stället för att skriva källkod';
            D.board_projects=[{id:P,name:title,status:'aktiv',phase:'Validering',waiting_on_owner:true,created_at:T}];
            D.zeus_projekt_forlopp=[{project_id:P,projekt:title,budget_bygge_sek:500,budget_kvar_sek:80.87,
                uppdrag_kvar_uppskattning:5,trolig_total_sek:500,bygg_status:'stoppad'}];
            D.zeus_projekt_mal=[];D.zeus_systemkarta_status=[];D.zeus_projekt_tillagg_status=[];
            D.agent_tasks=[{id:U(71),board_project_id:P,status:'cancelled',goal:'Del 1: Skelett och nätläsning',created_at:T}];
            D.zeus_byggorder=[{id:U(72),project_id:P,plan_id:U(73),task_id:U(71),status:'stoppad',
                del_nr:1,forsok:0,titel:'Nätläsning',uppdaterad_at:T}];
            D.agent_events=[{id:1,task_id:U(71),event_type:'vaxel_reservation_slappt',data:{kostnad_sek:3.77},created_at:T}];
            D.zeus_moln_korningar=[];
            D.lage=[{project_id:P,projekt:title,station:'bygg',lage:'vantar_dig',vem:'tobias',nasta_steg:'Svara på: Ta ställning till den stoppade del 1',
                varfor:'Zeus startar ingen ny del medan en del i planen är stoppad.',sedan:T,
                vantar_pa_dig:[{kalla:'agarbeslut',id:U(74),rubrik:'Ta ställning till den stoppade del 1',skapad_at:T}],antal_vantar:1,
                motsagelser:['Fasen är Validering, men projektet har en godkänd byggplan.']}];
            D.puls=[{project_id:P,projekt:title,lage:'star_still',rubrik:'Del 1 har inte startat',del_nr:1,
                titel:'Nätläsning',delar:5,klara:0,sedan:T,kostnad_sek:null,vantande_beslut:1,
                orsak:'Nästa del har ingen byggorder än.',senaste:[]}];
            location.hash='#projekt/'+P+'/arbetsrum';
        }""")
        p.wait_for_selector('#arbHandelser')
        huvud = p.locator('#arbHuvud')
        self.assertIn('Väntar på dig', huvud.inner_text())
        self.assertIn('Station 4 av 5 · Bygg', huvud.inner_text())
        self.assertIn('Motsägelse i data: Fasen är Validering', huvud.locator('.lage-motsagelse').inner_text())
        self.assertNotIn('Inget körs eller väntar', huvud.inner_text())
        self.assertTrue(huvud.locator('a[href="#idag"]').is_visible())
        self.assertEqual(huvud.locator('.arb-nu-pagar').count(), 0)
        self.assertIn('Osäker kostnad registrerad', p.locator('#arbHandelser').inner_text())
        self.assertNotIn('vaxel_reservation_slappt', p.locator('#arbHandelser').inner_text())
        self.assertIn('bara avbrutna eller avslagna uppdrag', p.locator('#arbUppdrag').inner_text())
        self.assertNotIn('Projektet har inga uppdrag ännu', p.locator('#arbUppdrag').inner_text())
        for width in (2048, 1440, 1024, 768, 390):
            with self.subTest(width=width):
                p.set_viewport_size({'width': width, 'height': 1000})
                self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), width + 1)
                for selector in ('.arb-vanster', '.arb-mitten', '.arb-hoger'):
                    box = p.locator(selector).bounding_box()
                    self.assertGreaterEqual(box['x'], 0)
                    self.assertLessEqual(box['x'] + box['width'], width + 1)
        self.assertFalse(fel, fel)
        self.assertFalse(p.evaluate("window.__ckRpc.some(([n])=>!['is_admin','board_ladder_status','zeus_projekt_puls','zeus_projektens_lage','zeus_modellanslutningar_lista','zeus_agarlage'].includes(n))"),
                         'Visningen ska inte starta om något eller skicka en ägaråtgärd')

    def test_hem_behover_dig_bara_nar_laget_vantar_pa_agaren(self):
        """308: projektlistan säger Behöver dig bara för vantar_dig, aldrig för pulsens vilande "vantar"; okänt läge är okänt."""
        p, fel = self._sida()
        rad = lambda namn: p.locator('.fk-projektrad', has_text=namn)
        self.assertEqual(rad('Frisörbokning').locator('.fk-projektlage').inner_text(), 'Behöver dig')
        self.assertEqual(rad('Sites').locator('.fk-projektlage').inner_text(), 'Zeus arbetar')
        self.assertIn('Station 5 av 5 · Mål', rad('Sites').inner_text())
        p.evaluate("delete window.__ckD.lage;" + LAS_NU)
        p.wait_for_function("[...document.querySelectorAll('.fk-projektlage')].some(e=>e.textContent==='Läget okänt')")
        self.assertEqual(p.locator('.fk-projektlage', has_text='Behöver dig').count(), 0)
        self.assertEqual(rad('Sites').locator('.fk-projektlage').inner_text(), 'Läget okänt')
        self.assertIn('Station okänd', rad('Frisörbokning').inner_text())
        self.assertFalse(fel, fel)

    def test_ny_rad_ger_paket_som_ror_sig_och_ladan_overlever_lasningen(self):
        p, fel = self._sida()
        baslinje = p.evaluate("""() => ({aktiv: document.querySelectorAll('.flode.aktiv').length,
            arbetar: document.querySelectorAll('.nod.arbetar:not(.hub)').length})""")
        self.assertEqual(baslinje, {"aktiv": 0, "arbetar": 0}, "baslinjen animerar inget")
        self._detaljer(p)
        p.click('.ck-kort[data-ck-nod="lev:mistral"]')
        self.assertTrue(p.locator("#ckLada.oppna").is_visible(), "lådan öppnas från kortet")
        # Cockpit A: en ny rad utan pågående jobb ger en terminalrad men ingen puls.
        rader = p.locator(".ck-terminal > *").count()
        p.evaluate("""() => { const D = window.__ckD, t = new Date().toISOString();
            D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[1], provider: 'mistral', id: window.__ckU(198), status: 'klar',
              created_at: t, updated_at: t}); }""")
        p.evaluate(LAS_NU)
        p.wait_for_function(f"() => document.querySelectorAll('.ck-terminal > *').length > {rader} || document.querySelector('.ck-terminal .ck-ny')", timeout=30000)
        self.assertEqual(p.locator(".flode.aktiv, .nod.arbetar").count(), 0, "en ny rad utan jobb ger ingen puls")
        # Ett jobb med färsk livssignal hos Mistral: nästa rad ger puls och paket.
        p.evaluate("""() => { const D = window.__ckD, U = window.__ckU, t = new Date().toISOString(), min = m => new Date(Date.now() - m * 60000).toISOString();
            D.zeus_trad_korningar = [{meddelande_id: U(700), trad_id: U(690), project_id: U(9), kalla: 'uppdrag', via: 'byggorder', korning_id: U(720), task_id: U(720), status: 'running', kostnad_sek: null, i_budget: true, modell: 'mistral/mistral-large', anrop: 1, startad_at: min(2), klar_at: null}];
            D.agent_tasks = [window.__ckTask(U(720), U(9), 'Bygg kundpanelen')];
            D.agent_events = [window.__ckEvent(U(720),0)];
            D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[0], provider: 'mistral', model:'mistral-large',task_id:U(720), id: U(199), status: 'klar', created_at: t, updated_at: t}); }""")
        p.evaluate(LAS_NU)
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
        p.evaluate("() => { const D=window.__ckD; D.agent_events = [window.__ckEvent(window.__ckU(720),30)]; for(const l of D.zeus_vaxel_log)if(l.task_id===window.__ckU(720))l.created_at=l.updated_at=new Date(Date.now()-30*60000).toISOString(); }")
        p.evaluate(LAS_NU)
        p.wait_for_function("() => !document.querySelector('.flode.aktiv') && !document.querySelector('.nod.arbetar')", timeout=30000)
        self.assertEqual(fel, [])

    def test_bred_skarm_som_mockupen(self):
        """Fullbreddsinnehåll upp till 1800 px, linjerad layout och verklig arbetsstatus."""
        p, fel = self._sida(viewport={"width": 1920, "height": 1080})
        layout = p.evaluate("""() => {
            const rect = s => { const r = document.querySelector(s).getBoundingClientRect();
                return {left:r.left,right:r.right,width:r.width}; };
            const innehall = rect('.innehall');
            return {bredd:innehall.width, vanster:innehall.left,
                hoger:document.documentElement.clientWidth-innehall.right,
                delar:Object.fromEntries(['#ckSkal','#vyRubrik','.ck-overview','.ck-map-panel',
                    '.ck-hoger','.ck-work-grid'].map(s => [s,rect(s)]))}; }""")
        # Tobias 2026-11-24 flikar (överlämning §5): .innehall max-width 1800px; på 1920 px ≥1600 px.
        self.assertGreaterEqual(layout['bredd'], 1600 - 1,
                               msg="innehållet använder minst 1600 px på bred skärm")
        self.assertLessEqual(layout['bredd'], 1800 + 1,
                               msg="innehållet tar högst 1800 px")
        self.assertAlmostEqual(layout['vanster'], layout['hoger'], delta=1,
                               msg="inga ensidiga marginaler: fyller eller centrerar jämnt inom max-width")
        delar = layout['delar']
        for selector in ('#vyRubrik', '.ck-overview', '.ck-map-panel', '.ck-work-grid'):
            self.assertAlmostEqual(delar[selector]['left'], delar['#ckSkal']['left'], delta=1,
                                   msg=f"{selector}: rubrik, översikt, karta och kortrad har samma vänsterkant")
        for selector in ('#vyRubrik', '.ck-overview', '.ck-hoger', '.ck-work-grid'):
            self.assertAlmostEqual(delar[selector]['right'], delar['#ckSkal']['right'], delta=1,
                                   msg=f"{selector}: fullbreddsrader och högerspalt har samma högerkant")
        inom = p.evaluate("""() => { const s = document.querySelector('.ck-beslut-stack').getBoundingClientRect(),
            h = document.querySelector('.ck-hoger').getBoundingClientRect();
            return s.left >= h.left - 1 && s.right <= h.right + 1 && s.bottom <= h.bottom + 1; }""")
        self.assertTrue(inom, "beslutsstacken ligger över terminalen i högerspalten")
        self._detaljer(p)
        self.assertTrue(p.locator('.ck-kortrad .ck-kort').first.is_visible(), "fördjupningskorten går att öppna")
        andas = p.eval_on_selector('[data-ck-nodg="lev:mistral"] .kropp', "e => getComputedStyle(e).animationName")
        self.assertEqual(andas, "none", "Cockpit A: en vilande nod andas inte (O7b:s dekorativa andning är borttagen)")
        dod = p.eval_on_selector('[data-ck-nodg="lev:openai"] .kropp', "e => getComputedStyle(e).animationName")
        self.assertEqual(dod, "none", "en stoppad nod andas inte")
        self.assertEqual(p.locator('.nod.hub.redo').count(), 1, "Zeus är redo utan att påstå arbete")
        self.assertEqual(p.text_content('.hub .hubnamn'), 'Inget aktivt jobb',
                         'tomgång är inte en kvittens på verifierad API-tillgång')
        self.assertEqual(p.locator('.nod.hub.arbetar, .flode.aktiv').count(), 0)
        self.assertNotEqual(p.eval_on_selector('.hub .kropp', 'e => getComputedStyle(e).animationName'), 'none', "navets lugna beredskap är synlig")
        self.assertEqual(fel, [])

    def test_reduced_motion_inga_animationer_men_all_text(self):
        p, fel = self._sida(reduced_motion="reduce")
        p.click('[data-ck-flik="projekt"]')
        p.wait_for_selector('.nod.stillast')
        animationer = p.evaluate("() => document.getAnimations().length")
        self.assertEqual(animationer, 0, "reduced-motion stänger av all rörelse")
        self.assertEqual(p.evaluate("() => [...document.querySelectorAll('.paket')].filter(e => getComputedStyle(e).display !== 'none').length"), 0)
        text = p.inner_text("#ckSkal")
        for t in ("STÅR STILL", "PAUSAD", "Refraim"):
            self.assertIn(t, text, f"texten {t} finns kvar utan rörelse")
        # Den godkända layouten samlar teknisk källstatus under Fler detaljer.
        # Öppna den via samma synliga kontroll som ägaren använder.
        p.click('.ck-extra > summary')
        detaljer = p.inner_text('.ck-extra')
        for t in ("Webb ansluten", "Schemaläggare: okänd", "uppdaterad för"):
            self.assertIn(t, detaljer, f"detaljtexten {t} finns kvar utan rörelse")
        self.assertEqual(p.evaluate("() => document.getAnimations().length"), 0,
                         "reduced-motion gäller också efter att detaljer öppnats")
        self.assertEqual(p.evaluate("() => [...document.querySelectorAll('.paket')].filter(e => getComputedStyle(e).display !== 'none').length"), 0)
        self.assertEqual(fel, [])

    def test_mobil_utan_horisontell_rullning(self):
        p, fel = self._sida(viewport={"width": 390, "height": 844})
        for flik in ("agenter", "projekt"):
            p.click(f'[data-ck-flik="{flik}"]')
            p.wait_for_timeout(300)
            bredd = p.evaluate("() => document.documentElement.scrollWidth")
            self.assertLessEqual(bredd, 390, f"{flik}: sidan är {bredd} px bred")
        self.assertEqual(fel, [])

    def test_samma_uppdrag_i_kartor_och_folj_arbetet(self):
        """Tre uppdrag delas av båda kartorna, även efter modellbyte och avslutat självbygge."""
        p, fel = self._kontext()
        p.clock.install()
        p.goto(HEM)
        p.wait_for_selector('#ckSkal')
        p.evaluate("""() => { const D=window.__ckD,U=window.__ckU,min=m=>new Date(Date.now()-m*60000).toISOString(),Z=U(14),r=D.zeus_projekt_status[0];
          D.zeus_projekt_status.push({...r,project_id:Z,namn:'Zeus',status:'aktiv',fas:'Bygge'});
          D.board_projects=[{id:Z,slug:'project-zeus'}];
          D.zeus_projekt_infrastruktur=[{project_id:Z,slug:'project-zeus',repo:'Carneteg/Project-Zeus',team_id:'',status:'klar',retry_at:r.startad,created_at:r.startad,service:null,code:null,repo_id:null,repo_sha:null,vercel_project:null,checked_at:null,hinder:null,http_status:null}];
          D.agent_tasks=[window.__ckTask(U(801),U(9),'Bygg företagsmatchningen'),window.__ckTask(U(802),U(9),'Granska sökningens grundfilter'),window.__ckTask(U(803),Z,'Verifiera leveransens status')];
          D.agent_events=D.agent_tasks.map(t=>window.__ckEvent(t.id));
          D.zeus_trad_korningar=D.agent_tasks.flatMap((t,i)=>['uppdrag','moln'].map((kalla,j)=>({meddelande_id:U(900+i*2+j),trad_id:U(690),project_id:t.board_project_id,kalla,via:'byggorder',korning_id:j?U(950+i):t.id,task_id:t.id,status:'running',kostnad_sek:null,i_budget:true,modell:'felaktig/visningsmodell',anrop:1,startad_at:min(3),klar_at:null})));
          D.zeus_vaxel_log=D.agent_tasks.map((t,i)=>({...D.zeus_vaxel_log[0],id:U(850+i),task_id:t.id,provider:['anthropic','openai','gemini_vertex_eu'][i],model:['claude-observerad','gpt-observerad','gemini-observerad'][i],created_at:min(2),updated_at:min(2)}));
        }""")
        p.clock.run_for(LAS_INTERVALL_MS)
        p.wait_for_selector('#ckSkal > .ck-follow .ck-work-card.working')
        ids = [f'00000000-0000-4000-8000-{n:012d}' for n in (801, 802, 803)]
        cards = '#ckSkal > .ck-follow .ck-work-card'
        observed = []
        for tab in ('agenter', 'projekt'):
            p.click(f'[data-ck-flik="{tab}"]')
            snapshot = p.eval_on_selector_all(cards, 'es => es.map(e => ({id:e.dataset.taskId,text:e.innerText})).sort((a,b)=>a.id.localeCompare(b.id))')
            self.assertEqual([row['id'] for row in snapshot], ids, 'uppdrag och molnkörning ger ett gemensamt kort per task_id')
            self.assertEqual(p.locator(cards + '.working').count(), 3)
            self.assertEqual(p.text_content('.hub .hubnamn'), '3 uppdrag arbetar')
            self.assertNotIn('felaktig/visningsmodell', '\n'.join(row['text'] for row in snapshot), 'kort visar observerad modell')
            observed.append(snapshot)
        self.assertEqual(observed[0], observed[1], 'samma identitet, status, modell och uppgift i båda flikarna')
        p.click(f'{cards}[data-task-id="{ids[0]}"]')
        p.wait_for_selector('#ckLada.oppna')
        self.assertIn('Bygg företagsmatchningen', p.inner_text('#ckLada'))
        self.assertIn(ids[0], p.inner_text('#ckLada'), 'kortet öppnar samma spårbara uppdrag')
        p.keyboard.press('Escape')

        # Den observerade fallback-modellen flyttar samma uppdrag, utan extra kort eller dubbelräkning.
        p.evaluate("""() => { const D=window.__ckD,U=window.__ckU,t=new Date().toISOString();
          D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log[0],id:U(860),provider:'mistral',model:'mistral-fallback',created_at:t,updated_at:t});
        }""")
        p.clock.run_for(LAS_INTERVALL_MS)
        p.click('[data-ck-flik="agenter"]')
        self.assertIn('mistral-fallback', p.inner_text(f'{cards}[data-task-id="{ids[0]}"]'))
        self.assertEqual(p.locator('.flode.aktiv[data-ck-linje="lev:mistral"]').count(), 1)
        self.assertEqual(p.locator('.flode.aktiv[data-ck-linje="lev:anthropic"]').count(), 0)
        self.assertEqual(p.text_content('.hub .hubnamn'), '3 uppdrag arbetar')

        # Bara Zeus-uppdraget avslutas. Projektets två uppdrag och centrumets arbetsläge består.
        p.evaluate("""() => { const D=window.__ckD,id=window.__ckU(803),t=new Date().toISOString();
          Object.assign(D.agent_tasks.find(x=>x.id===id),{status:'completed',completed_at:t});
          for(const r of D.zeus_trad_korningar)if(r.task_id===id)Object.assign(r,{status:'completed',klar_at:t});
        }""")
        p.clock.run_for(LAS_INTERVALL_MS)
        p.click('[data-ck-flik="projekt"]')
        self.assertEqual(p.text_content('.hub .hubnamn'), '2 uppdrag arbetar')
        self.assertEqual(p.locator(cards + '.working').count(), 2)
        self.assertEqual(p.locator('.nod.arbetar[data-ck-nodg="prj:00000000-0000-4000-8000-000000000014"]').count(), 0)
        self.assertEqual(p.locator('.nod.arbetar[data-ck-nodg="prj:00000000-0000-4000-8000-000000000009"]').count(), 1)
        self.assertIn('Körningen avslutad · leverans ej verifierad', p.inner_text(f'{cards}[data-task-id="{ids[2]}"]'))
        # En stoppmarkering får aldrig gömma färskt rapporterat arbete bakom arkivfiltret.
        p.evaluate("() => { window.__ckD.zeus_projekt_status.find(x=>x.project_id===window.__ckU(9)).status='dödad'; }")
        p.clock.run_for(LAS_INTERVALL_MS)
        self.assertEqual(p.locator('.nod.arbetar[data-ck-nodg="prj:00000000-0000-4000-8000-000000000009"]').count(), 1)
        self.assertIn('ARBETE RAPPORTERAT EFTER STOPP', p.text_content('.ck-svg'), 'avvikelsen syns direkt utan Visa arkiverade')
        self.assertEqual(p.locator(cards + '.working').count(), 2)
        self.assertEqual(fel, [])

    def test_zoom_andrar_verklig_kartbredd_och_aterstalls(self):
        """Begränsad normalstorlek även på ultrabred skärm; zoom ändrar verklig bredd."""
        for viewport in (1712, 3114):
            with self.subTest(viewport=viewport):
                p, fel = self._sida(viewport={"width": viewport, "height": 1200})
                bredd = lambda: p.eval_on_selector('.ck-karta .ck-svg',
                                                 'e => parseFloat(getComputedStyle(e).width)')
                bas = bredd()
                self.assertGreater(bas, 620, "bredskärmsprovet är inte låst vid minbredden")
                self.assertLessEqual(bas, 1201,
                                     "100 % får inte förstora kartan obegränsat med skärmens bredd")
                hojd = p.eval_on_selector('.ck-karta .ck-svg',
                                         'e => parseFloat(getComputedStyle(e).height)')
                self.assertLessEqual(hojd, 800,
                                     "normal kartstorlek får inte skjuta Följ arbetet långt ned på bred skärm")
                p.click('[data-ck-zoom="in"]')
                p.click('[data-ck-zoom="in"]')
                p.wait_for_function("() => document.querySelector('[data-ck-zoom=reset]').textContent === '120%'")
                self.assertAlmostEqual(bredd() / bas, 1.2, delta=0.02,
                                       msg="120 % förstorar kartans faktiska bredd även vid storlekstaket")
                p.click('[data-ck-zoom="ut"]')
                p.wait_for_function("() => document.querySelector('[data-ck-zoom=reset]').textContent === '110%'")
                self.assertAlmostEqual(bredd() / bas, 1.1, delta=0.02,
                                       msg="Zooma ut minskar kartans faktiska bredd")
                p.click('[data-ck-zoom="reset"]')
                p.wait_for_function("() => document.querySelector('[data-ck-zoom=reset]').textContent === '100%'")
                self.assertAlmostEqual(bredd(), bas, delta=1,
                                       msg="återställningen återger ursprunglig begränsad kartbredd")
                self.assertEqual(fel, [])

    def test_rorelseknapp_ar_bestandig_utan_att_andra_arbetsstatus(self):
        p, fel = self._sida()
        self.assertEqual(p.locator('.hub.redo').count(), 1)
        p.click('[data-ck-rorelse]')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'false')
        self.assertEqual(p.evaluate('() => document.getAnimations().length'), 0)
        self.assertEqual(p.text_content('.hub .hubnamn'), 'Inget aktivt jobb', 'knappen ändrar presentation, inte registrerad status')
        p.reload()
        p.wait_for_selector('#ckSkal.ck-rorelse-av')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'false', 'rörelsevalet sparas')
        p.click('[data-ck-rorelse]')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'true')
        self.assertEqual(p.locator('.hub.arbetar,.flode.aktiv').count(), 0)
        self.assertEqual(fel, [])

    def test_rorelse_optin_vid_reduced_motion_ar_lokal_och_respekterar_signal(self):
        """Ägarens uttryckliga på-val gäller bara cockpit och skapar aldrig aktivitet."""
        p, fel = self._kontext(reduced_motion="reduce")
        p.clock.install()
        p.goto(HEM)
        p.wait_for_selector('#ckSkal')
        # 12 november: händelserna finns kvar i en hopfälld fördjupning.
        p.locator('.fk-arbete > summary').first.click()
        def ny_loggrad(nummer):
            p.evaluate("""n => { const D=window.__ckD, tid=new Date().toISOString();
                D.zeus_vaxel_log.unshift({...D.zeus_vaxel_log.find(r=>r.provider==='anthropic'),
                    id:window.__ckU(n),task_id:null,created_at:tid,updated_at:tid}); }""", nummer)
            p.clock.run_for(LAS_INTERVALL_MS)
            p.wait_for_selector('.ck-terminal .ck-ny')
        def nya_loggrader_synliga(lage):
            rader = p.eval_on_selector_all('.ck-terminal .ck-ny',
                "es => es.map(e => { const s=getComputedStyle(e);return [s.opacity,s.transform]; })")
            self.assertGreater(len(rader), 0, f'{lage}: nya riktiga loggrader ingår i provet')
            self.assertTrue(all(r == ['1', 'none'] for r in rader),
                            f'{lage}: loggtexten förblir fullt synlig utan animation: {rader}')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'false')
        self.assertEqual(p.evaluate('() => document.getAnimations().length'), 0,
                         'utan eget val respekteras operativsystemets minskade rörelse')
        p.click('[data-ck-rorelse]')
        p.wait_for_selector('#ckSkal.ck-motion-optin')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'true')
        p.wait_for_function("() => getComputedStyle(document.querySelector('.hub .kropp')).animationName !== 'none'")
        self.assertGreater(p.evaluate('() => document.getAnimations().length'), 0,
                           'ett uttryckligt på-val återger cockpitens rörelse')
        self.assertEqual(p.locator('.nod.arbetar,.flode.aktiv').count(), 0,
                         'lugnt Zeus-nav är fortfarande inte ett pågående uppdrag')
        self.assertTrue(p.evaluate("() => document.getAnimations().every(a => a.effect.target.closest('#ckSkal'))"),
                        'opt-in ger ingen rörelse utanför cockpit')
        p.reload()
        p.wait_for_selector('#ckSkal.ck-motion-optin')
        p.locator('.fk-arbete > summary').first.click()
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'true',
                         'ägarens på-val sparas över omladdning även med reduced-motion')
        p.wait_for_function("() => getComputedStyle(document.querySelector('.hub .kropp')).animationName !== 'none'")
        p.evaluate(LEVERANTORER_JS)
        p.evaluate(LAS_NU)
        p.wait_for_function("""() => document.querySelector('.nod.arbetar[data-ck-nodg="lev:jev"]')""", timeout=30000)
        self.assertNotEqual(p.eval_on_selector('.nod.arbetar[data-ck-nodg="lev:jev"] .kropp',
                                               'e => getComputedStyle(e).animationName'), 'none',
                            'färsk verklig arbetssignal får rörelse efter opt-in')
        p.evaluate(LAS_NU)
        p.wait_for_function("() => [...document.querySelectorAll('.paket')].some(e => getComputedStyle(e).display !== 'none')", timeout=30000)
        p.click('[data-ck-rorelse]')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'false')
        self.assertEqual(p.evaluate('() => document.getAnimations().length'), 0,
                         'av-knappen stänger fortfarande av all rörelse under pågående arbete')
        self.assertEqual(p.evaluate("() => [...document.querySelectorAll('.paket')].filter(e => getComputedStyle(e).display !== 'none').length"), 0)
        ny_loggrad(199)
        nya_loggrader_synliga('Rörelse av')
        p.click('[data-ck-rorelse]')
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'true')
        p.evaluate("""() => { const D=window.__ckD, id=window.__ckU(710);
            D.agent_events = [window.__ckEvent(id,30)];
            for(const l of D.zeus_vaxel_log)if(l.task_id===id)
                l.created_at=l.updated_at=new Date(Date.now()-30*60000).toISOString(); }""")
        p.evaluate(LAS_NU)
        p.wait_for_function("() => !document.querySelector('.flode.aktiv') && !document.querySelector('.nod.arbetar')", timeout=30000)
        self.assertEqual(p.get_attribute('[data-ck-rorelse]', 'aria-pressed'), 'true',
                         'gammal signal släcker arbetspuls även när opt-in står kvar')
        ny_loggrad(200)
        # En läsning som aldrig svarar lämnar senaste loggraderna kvar när datan åldras.
        p.evaluate("() => { window.__ckHang = {zeus_handelselogg:true}; }")
        p.clock.run_for(65000)
        p.wait_for_selector('#ckSkal.ck-inaktuell.ck-motion-optin')
        self.assertEqual(p.evaluate('() => document.getAnimations().length'), 0,
                         'inaktuell källa stoppar rörelsen även efter uttryckligt på-val')
        nya_loggrader_synliga('Inaktuell källa med rörelse på')
        # Sparat cockpitval får inte åsidosätta reduced-motion i andra vyer.
        p.evaluate("() => { window.__ckHang = {}; }")
        p.goto(HEM.replace('#cockpit', '#gammal/hem'))
        p.wait_for_selector('.matrad')
        self.assertEqual(p.evaluate('() => document.getAnimations().length'), 0,
                         'Hem respekterar systemets reduced-motion efter cockpitens opt-in')
        self.assertEqual(fel, [])

    def test_alla_leverantorer_och_pagaende_korning(self):
        """O7d: varje rad i zeus_providers blir en nod; en körning som pågår håller linjen aktiv tills den är klar."""
        for bredd, hojd in ((1280, 900), (390, 844)):
            p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
            p.clock.install()
            p.goto(HEM)
            p.wait_for_selector("#ckSkal", timeout=10000)
            p.evaluate(LEVERANTORER_JS)
            p.clock.run_for(LAS_INTERVALL_MS)
            p.wait_for_selector('[data-ck-nodg="lev:xiaomi_mimo"]', timeout=10000)
            self.assertEqual(p.locator('[data-ck-nodg^="lev:"]').count(), 9, "nio leverantörsnoder")
            self.assertEqual(p.locator('.nod.avstangd').count(), 2, "deepseek och xiaomi_mimo är avstängda")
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
            p.clock.run_for(LAS_INTERVALL_MS)
            p.wait_for_timeout(300)
            p.clock.run_for(4000)
            self.assertEqual(p.locator('.flode.aktiv[data-ck-linje="lev:jev"]').count(), 1, "linjen arbetar kvar efter nästa läsning och pulsens slut")
            self.assertEqual(p.locator('.nod.arbetar[data-ck-nodg="lev:jev"]').count(), 1)
            p.evaluate("() => { for (const k of window.__ckD.zeus_trad_korningar) { k.status = 'completed'; k.klar_at = new Date().toISOString(); } }")
            p.clock.run_for(LAS_INTERVALL_MS)
            p.wait_for_function("() => !document.querySelector('.flode.aktiv[data-ck-linje=\"lev:jev\"]')", timeout=10000)
            self.assertLessEqual(p.evaluate("() => document.documentElement.scrollWidth"), bredd)
            self.assertEqual(fel, [])

    def test_elva_och_fjorton_leverantorer_utan_krock(self):
        """Tobias 2026-11-06: med i%9 låg leverantör 10 och 11 ovanpå 1 och 2. Nu har var och en sin plats."""
        for antal in (9, 12):
            for bredd, hojd in ((1280, 900), (390, 844)):
                for bred_font in (False, True):
                    namn = f"{antal} leverantörer, {bredd} px{' DejaVu' if bred_font else ''}"
                    p, fel = self._kontext(viewport={"width": bredd, "height": hojd})
                    if bred_font:
                        p.add_init_script(BRED_FONT)
                    p.clock.install()
                    p.goto(HEM)
                    p.wait_for_selector("#ckSkal", timeout=10000)
                    p.evaluate(ELVA_JS, antal == 12)
                    p.clock.run_for(LAS_INTERVALL_MS)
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
                # Läs nu (inte efter 35 s): lådans "4 min sedan" räknas från BYGG_JS:s tidpunkter.
                p.evaluate(LAS_NU)
                self._detaljer(p)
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
                    D.board_projects = [{id:Z,slug:'project-zeus'}];
                    D.zeus_projekt_infrastruktur = [{project_id: Z, slug: 'project-zeus', repo: 'Carneteg/Project-Zeus', team_id: '', status: 'klar', retry_at: r.startad, created_at: r.startad, service: null, code: null,repo_id: null, repo_sha: null, vercel_project: null, checked_at: null, hinder: null, http_status: null}];
                    D.puls.push({...D.puls[3], project_id: Z, projekt: 'Zeus', delar: 5, klara: 1});
                    // Tre projekt i IDÉ, ett med långt namn (22 tecken ritas): etiketterna får inte nå satelliten.
                    D.zeus_projekt_status.push({...r, project_id: U(15), namn: 'Ett mycket långt idénamn med svans', fas: 'Idé'},
                      {...r, project_id: U(16), namn: 'Andra idén', fas: 'Idé'}); }""")
                p.clock.run_for(LAS_INTERVALL_MS)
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
        lasning = lambda: (p.clock.run_for(LAS_INTERVALL_MS), p.wait_for_timeout(400))
        def oppna_auktoritet():
            if p.locator("#ckLada.oppna").count():
                p.keyboard.press("Escape")  # lådan står med rätta kvar efter Avbryt i modalen
            p.click('button[data-ck-flik="projekt"]')
            self._detaljer(p)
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
        draft = 'Bevara min oskickade instruktion när kartans data blir inaktuell.'
        p.fill('#ckRiktningText', draft)
        p.eval_on_selector('#ckRiktningText', 'e => e.setSelectionRange(8, 20)')
        p.clock.run_for(65000)
        self.assertEqual(p.input_value('#ckRiktningText'), draft, 'färskhetens omritning får inte radera oskickad text')
        self.assertEqual(p.eval_on_selector('#ckRiktningText', 'e => [document.activeElement === e, e.selectionStart, e.selectionEnd]'), [True, 8, 20], 'fokus och markering bevaras över omritning')
        self.assertEqual(p.evaluate("() => (window.__ckRpc || []).filter(([n]) => n === 'zeus_riktning_korrigera').length"), 0, 'utkastet skickas inte av automatisk uppdatering')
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


    def test_cockpit_atgarder_granskning_ko_ja_och_lasfel(self):
        """Befintlig vy: tre lägen, #666, läsfel och ett återanvänt ja, utan skrivning."""
        for width in (1280, 390):
            with self.subTest(width=width):
                p, fel = self._kontext(viewport={"width": width, "height": 900})
                p.clock.install()
                p.goto(HEM)
                p.wait_for_selector('#ckSkal')
                p.evaluate("""() => {
                  const D=window.__ckD,U=window.__ckU,h='a'.repeat(40),at=new Date().toISOString();
                  const m={version:1,pr:666,head_sha:h,rubrik:'Baslinjefråga',kontrollerad_at:at,
                    ci:'gron',granskning:'saknas',granskning_url:null,agare_kravs:true,kallor_ok:true,
                    pr_lage:'oppen',merge_sha:null,merge_ci:'okand',redo:false,
                    lank:'https://github.com/Carneteg/Project-Zeus/pull/666',
                    ci_url:'https://github.com/Carneteg/Project-Zeus/commit/'+h+'/checks',
                    grupp:'vantar',ansvarig:'Gemini',blockerare:'Blockerad av granskning',nasta:'Gemini granskar exakt head',
                    konsekvens:'Projektet väntar',beslut_id:null,giltigt_ja:false,resultat_verifierat:false};
                  D.zeus_arbetslage=[{nyckel:'pr-666',typ:'pr',pr:666,sak:'Baslinjefråga',head_sha:h,pr_lage:'oppen',synkad_at:at,lank:m.lank}];
                  D.zeus_arende=[{id:U(910),pr_nummer:666,status:'oppen',kalla:'cockpit_arbetslage',underlag:m,uppdaterad_at:at}];
                }""")
                refresh = lambda: (p.clock.run_for(LAS_INTERVALL_MS), p.wait_for_timeout(200))
                refresh()
                # Zeus-väntan är hopfälld (Tobias 2026-11-24); fäll ut innan kortet läses.
                vantar = p.locator('details.ck-atgard-vantar')
                if vantar.count() and not vantar.first.evaluate('e => e.open'):
                    vantar.first.locator('> summary').click()
                card = p.locator('#ck-atgard-pr-666')
                self.assertIn('Blockerad av granskning', card.locator('summary').inner_text())
                self.assertEqual(card.locator('a.bk-knapp').count(), 0)
                for label in ('Behöver min åtgärd nu', 'Väntar på Zeus eller extern part', 'Kommande beslut'):
                    self.assertIn(label, p.locator('#ckAtgarder').inner_text())
                card.locator('summary').click()
                for label in ('Ansvarig', 'Blockerare', 'Konsekvens', 'Nästa steg', 'Bevis'):
                    self.assertIn(label, card.inner_text())
                p.evaluate("() => { window.__ckErrors={zeus_arende:'denied'}; }")
                refresh()
                self.assertIn('Okänt', p.locator('#ckAtgarder [role=alert]').inner_text())
                # 420: översiktens antal är källans (zeus_agarlage), inte åtgärdslistans; listan nås från översikten.
                self.assertNotIn('behöver min åtgärd', p.locator('.ck-overview').inner_text())
                self.assertIn('Åtgärdslistan', p.locator('.ck-overview').inner_text())
                p.evaluate("""() => {
                  window.__ckErrors={};const D=window.__ckD,U=window.__ckU,m=D.zeus_arende[0].underlag;
                  Object.assign(m,{grupp:'nu',ansvarig:'Du',blockerare:'',granskning:'klar',
                    granskning_url:m.lank+'#pullrequestreview-1',redo:true,beslut_id:U(911)});
                  D.zeus_agarbeslut.push({id:U(911),pr_nummer:666,status:'vantar',typ:'ovrigt',fragat_av:'cockpit_atgard',
                    bunt:'cockpit272:666:'+m.head_sha,vid_ja:'Manuell merge',vid_nej:'Avstå'});
                  D.zeus_beslutsko.push({kalla:'agarbeslut',id:U(911),niva:'zeus',project_id:null,projekt:null,
                    rubrik:'Skyddad merge #666',beskrivning:'Verifierat underlag',prioritet:'normal',forfaller_at:null,
                    belopp_sek:null,skapad_at:new Date().toISOString(),svar:'zeus_agarbeslut_svara'});
                }""")
                refresh()
                # Mergen gör ägaren på GitHub; frågan på Idag har inga svar (1720).
                self.assertEqual(card.locator('a.bk-knapp').get_attribute('href'), 'https://github.com/Carneteg/Project-Zeus/pull/666')
                p.evaluate("""() => {const D=window.__ckD,U=window.__ckU;
                  D.zeus_agarbeslut.find(q=>q.id===U(911)).status='ja';D.zeus_arende[0].underlag.giltigt_ja=true;
                  D.zeus_beslutsko=D.zeus_beslutsko.filter(q=>q.id!==U(911));}""")
                refresh()
                self.assertIn('giltigt ja finns', card.locator('a.bk-knapp').inner_text())
                self.assertEqual(card.locator('a.bk-knapp').get_attribute('href'), 'https://github.com/Carneteg/Project-Zeus/pull/666')
                p.evaluate("() => {window.__ckD.zeus_arbetslage[0].head_sha='b'.repeat(40);}")
                refresh()
                self.assertEqual(card.locator('a.bk-knapp').count(), 0)
                self.assertEqual(p.evaluate("() => (window.__ckRpc||[]).filter(([n])=>n==='zeus_agarbeslut_svara').length"), 0)
                self.assertLessEqual(p.evaluate('() => document.documentElement.scrollWidth'), width+1)
                self.assertEqual(fel, [])


    def test_driftlarm_underlag_syns_i_behover_min_atgard_nu(self):
        """306: ett öppet larm om att repot inte kan läsas syns under "Behöver min åtgärd nu"; ett stängt syns inte."""
        p, fel = self._kontext(viewport={"width": 1280, "height": 900})
        p.clock.install()
        p.goto(HEM)
        p.wait_for_selector('#ckSkal')
        p.evaluate("""() => {
          const D=window.__ckD,U=window.__ckU,at=new Date().toISOString();
          D.zeus_arende=(D.zeus_arende||[]).concat([
            {id:U(920),kalla:'underlag_vakt',status:'oppen',rubrik:'Repot kan inte läsas: Mingle',senast_sedd_at:at,
             hinder:'nätverket svarade inte',forsok:'294'},
            {id:U(921),kalla:'underlag_vakt',status:'stangd',rubrik:'Repot kan inte läsas: Gammalt projekt',senast_sedd_at:at,
             hinder:'repot saknas',forsok:'40'}]);
        }""")
        p.clock.run_for(LAS_INTERVALL_MS)
        p.wait_for_timeout(200)
        nu = p.locator('#ckAtgarder section.ck-atgard-grupp[aria-label="Behöver min åtgärd nu"]')
        kort = nu.locator('#ck-atgard-larm-' + p.evaluate("() => window.__ckU(920)"))
        self.assertEqual(kort.count(), 1)
        kort.locator('summary').click()
        text = kort.inner_text()
        for del_ in ('Repot kan inte läsas: Mingle', 'nätverket svarade inte', '294',
                     'Felsök läsningen av repot (workern), eller pausa projektet'):
            self.assertIn(del_, text)
        self.assertNotIn('Gammalt projekt', p.locator('#ckAtgarder').inner_text())
        self.assertEqual(fel, [])

    def test_agarens_arende_syns_i_behover_min_atgard_nu(self):
        """Codex på #815: ägarens öppna ärende (308:s urval, ansvarig agaren) syns under "Behöver min åtgärd nu", så att
        läget länkar #cockpit till något som syns. Underlagsvaktens larm står där en gång; ett läsfel är okänt."""
        p, fel = self._kontext(viewport={"width": 1280, "height": 900})
        p.clock.install()
        p.goto(HEM)
        p.wait_for_selector('#ckSkal')
        p.evaluate("""() => {
          const D=window.__ckD,U=window.__ckU,at=new Date().toISOString();
          D.zeus_arende=(D.zeus_arende||[]).concat([
            {id:U(930),kalla:'agarfraga',ansvarig:'agaren',status:'oppen',rubrik:'Välj värd för Refraim',nasta_atgard:'Bestäm värd',
             project_id:U(9),skapad_at:at,senast_sedd_at:at},
            {id:U(931),kalla:'underlag_vakt',ansvarig:'agaren',status:'oppen',rubrik:'Repot kan inte läsas: Mingle',project_id:U(9),
             skapad_at:at,senast_sedd_at:at,hinder:'nätverket svarade inte',forsok:'12'},
            {id:U(932),kalla:'agarfraga',ansvarig:'agaren',status:'lost',rubrik:'Gammal fråga',project_id:U(9),skapad_at:at,senast_sedd_at:at}]);
          // Uppföljning till #815: ärendena gate:as av läget, så läget för Refraim säger att det väntar på dig.
          D.lage=D.lage.map(r=>r.project_id===U(9)?{...r,lage:'vantar_dig',vem:'tobias',nasta_steg:'Svara på: Välj värd för Refraim',
            vantar_pa_dig:[{kalla:'arende',id:U(930),rubrik:'Välj värd för Refraim',skapad_at:at}],antal_vantar:1}:r);
        }""")
        p.clock.run_for(LAS_INTERVALL_MS)
        p.wait_for_timeout(200)
        nu = p.locator('#ckAtgarder section.ck-atgard-grupp[aria-label="Behöver min åtgärd nu"]')
        kort = nu.locator('#ck-atgard-arende-' + p.evaluate("() => window.__ckU(930)"))
        self.assertEqual(kort.count(), 1)
        kort.locator('summary').click()
        self.assertIn('Bestäm värd', kort.inner_text())
        self.assertEqual(nu.locator('[data-ck-r$="' + p.evaluate("() => window.__ckU(931)") + '"]').count(), 1, 'larmet en gång')
        self.assertNotIn('Gammal fråga', p.locator('#ckAtgarder').inner_text())
        self.assertEqual(fel, [])

# One canonical CI/discovery entry. The journey mixin is not a second TestCase module.
from tests.test_forenklad_brygga import ForenkladBryggaResor


@unittest.skipUnless(HAR_PLAYWRIGHT or KRAV, "Playwright krävs")
class ForenkladBrygga(ForenkladBryggaResor, unittest.TestCase):
    setUpClass = classmethod(CockpitLive.setUpClass.__func__)
    tearDownClass = classmethod(CockpitLive.tearDownClass.__func__)
    _kontext = CockpitLive._kontext
    _sida = CockpitLive._sida


if __name__ == "__main__":
    unittest.main()
