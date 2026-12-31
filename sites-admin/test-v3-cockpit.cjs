// Kommandobryggan v3: Cockpit (O5 + O7, #490). Agent- och projektnivå ritas ur kontrakterade vyer och
// live-lagret drivs av verkliga dataförändringar: första läsningen är baslinje (inga paket), en ny
// eller ändrad rad i växelloggen eller händelseloggen blir en händelse med riktning (order ut,
// resultat in), lägen (stoppad, står still, pausad, dödad) syns som klass OCH text, och ägarens
// knappar anropar bara RPC:er som finns (pausa, korrigera riktning). Webbläsarbeteendet (paket som
// rör sig, puls, glidande rader, reduced-motion, lådan över en omläsning) prövas i
// tests/test_cockpit_live.py. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const agarlage = require('./fixtur-agarlage.cjs'); // 420: källan för antalen
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const kalla = read('v3/src/js/60-cockpit.js').replace(/^\s*\/\/.*$/gm, ''), css = read('v3/src/css/04-mission-control.css'), arbetsCss = read('v3/src/css/05-cockpit-arbete.css');
assert(kod.includes('function ckDiff'), 'cockpit-modulen finns i den byggda sidan');

const CK_KOLUMNER = [250, 430, 610, 790];
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const min = (m) => new Date(Date.now() - m * 60000).toISOString();
const vrad = (i, prov, status, m, extra = {}) => ({ id: U(100 + i), workspace_id: U(50), task_id: null, klass: 'koda', provider: prov, model: prov + '-modell', tier: null, steg: 1, kritisk: false, topp: false, status, tokens_in: 1, tokens_out: 1, kostnad_sek: 1.25, godkand: status === 'klar', latency_ms: 900, fel: status === 'fel' ? 'timeout' : null, exekverare: 'moln', prompt_version: null, trace_id: null, idempotency_key: null, created_at: min(m), updated_at: min(m), cache_las_tokens: null, cache_skriv_tokens: null, ...extra });
const P1 = U(9), P2 = U(10), P3 = U(11), P4 = U(12);
const task = (id, project = P1, goal = 'Bygg kundpanelen', status = 'running') => ({ id, goal, status, cost_sek: null, result: null, error: null, created_at: min(40), completed_at: null, claimed_by: U(50), board_project_id: project, projekt_id: null, source: 'test', projekt_typ: null });
const event = (id, m = 1) => ({ id: 'event-' + id, task_id: id, event_type: 'agent_result', data: { step: 1 }, created_at: min(m) });
const prj = (id, namn, status, fas) => ({ project_id: id, namn, status, fas, arbetsyta: 'projekt', startad: '2026-10-01T00:00:00+00:00', dagar_sedan_start: 34, betalningar: 0, registreringar: 0, svar: 0, bevis_uppfyllt: false, bevis_forfallet: false, kop_sek: 10, kop_utan_bevis_max_sek: null, intakt_verifierad_sek: 0, intakt_forra_manaden_sek: 0, stoppkriterier: [] });
const puls = (id, lage, extra = {}) => ({ project_id: id, projekt: 'x', lage, rubrik: 'Rubrik ' + lage, del_nr: null, titel: null, delar: 4, klara: 1, sedan: null, kostnad_sek: null, vantande_beslut: 0, orsak: lage === 'star_still' ? 'Inget har hänt på 6 timmar' : null, senaste: [], ...extra });
function grund() {
  return {
    zeus_vaxel_log: [vrad(1, 'anthropic', 'klar', 3), vrad(2, 'mistral', 'klar', 4), vrad(3, 'openai', 'fel', 30)],
    zeus_kostnadsposter: [{ kalla: 'ai', post_id: U(101), tid: min(3), belopp_sek: 1.25, workspace_id: U(50), project_id: P1, i_budget: true }],
    zeus_modell_budget_status: [['anthropic', 900, 310], ['mistral', 600, 120], ['openai', 300, 300]].map(([p, t, f]) => ({ provider: p, model: 'x', sek_per_mtok_in: 1, sek_per_mtok_out: 1, prognos_liten_sek: null, prognos_stor_sek: null, tak_sek_manad: t, forbrukat_manad_sek: f, kvar_manad_sek: t - f })),
    zeus_projekt_status: [prj(P1, 'Refraim <b>x</b>', 'aktiv', 'Bygge'), prj(P2, 'Frisör', 'aktiv', 'Analys'), prj(P3, 'Nordlic', 'pausad', 'Idé'), prj(P4, 'Kain', 'dödad', 'Lansering')],
    board_projects: [{id:U(99),slug:'project-zeus'}],
    zeus_cell_ekonomi: [{ niva: 'projekt', project_id: P1, namn: 'Refraim', budget_sek: 500, forbrukat_manad_sek: 220, github_manad_sek: 0, forbrukat_totalt_sek: 300, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -300, manad_start: '2026-11-01T00:00:00+00:00' },
      { niva: 'totalt', project_id: null, namn: 'Hela Zeus', budget_sek: 2500, forbrukat_manad_sek: 470, github_manad_sek: 0, forbrukat_totalt_sek: 600, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -600, manad_start: '2026-11-01T00:00:00+00:00' }],
    zeus_milstolpar_status: [{ milstolpe_id: U(20), initiativ_id: U(21), initiativ: 'Refraim', initiativ_status: 'aktivt', project_id: P1, titel: 'Första betalande kund', mal: 'x', kill_kriterium: '0 kr på 45 d', kill_senast: null, till_steg: null, status: 'oppen', kill_utlost: false, kill_orsak: null, bevis_kalla: null, bevis_text: null, markerad_at: null, skapad_at: min(600) }],
    zeus_felko: [],
    zeus_handelselogg: [{ tid: min(2), niva: 'projekt', project_id: P1, typ: 'byggorder', rubrik: 'Del 2 <i>byggs</i>', detalj: null, kostnad_sek: 2.1, aktor: 'zeus', kalla_id: U(30) }],
    zeus_beslutsko: [{ kalla: 'agarbeslut', id: U(41), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga kvitto', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: min(5), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(40), niva: 'projekt', project_id: P2, projekt: 'Frisör', rubrik: 'Frisör står still', beskrivning: 'Inget har hänt', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(30), svar: 'zeus_agarbeslut_svara' }],
    zeus_agarbeslut: [{ id: U(40), typ: 'ovrigt', status: 'vantar', project_id: P2, vid_ja: null, vid_nej: null, fragat_av: 'stoppvakt' }, { id: U(41), typ: 'merge_pr', pr_nummer: 351, status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'claude' }],
    puls: [puls(P1, 'arbetar'), puls(P2, 'star_still'), puls(P3, 'pausad', { delar: 0, klara: 0 })],
  };
}

function setup(data, rpcSvar = {}, { bekrafta = true } = {}) {
  const noder = new Map(), rpc = [], from = [], toasts = [], lyssnare = { document: {}, window: {} };
  const lyssna = (dar) => (typ, fn) => { (lyssnare[dar][typ] = lyssnare[dar][typ] || []).push(fn); };
  const nod = (id) => {
    if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {}, contains: () => false }, setAttribute() {} });
    return noder.get(id);
  };
  const svar = (t) => { const f = [], orders = []; let first = 0, last = Infinity; const k = { select() { return k; }, order(c, o = {}) { orders.push([c, o]); return k; }, limit(n) { last = first + n; return k; }, range(a, b) { first = a; last = b + 1; return k; }, eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
    gte(c, v) { f.push((r) => Date.parse(r[c]) >= Date.parse(v)); return k; }, lt(c, v) { f.push((r) => Date.parse(r[c]) < Date.parse(v)); return k; },
    then(ok, nej) { from.push([t, f.length]); const rows = (data[t] || []).filter((r) => f.every((fn) => fn(r)));
      rows.sort((a, b) => { for (const [c, o] of orders) { if (a[c] === b[c]) continue; if (a[c] == null) return o.nullsFirst ? -1 : 1; if (b[c] == null) return o.nullsFirst ? 1 : -1; return (a[c] < b[c] ? -1 : 1) * (o.ascending === false ? -1 : 1); } return 0; });
      return Promise.resolve({ data: data.errors?.[t] ? null : rows.slice(first, last), error: data.errors?.[t] || null }).then(ok, nej); } }; return k; };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: svar,
    rpc: async (n, a) => { rpc.push([n, a]); if (n === 'zeus_projekt_puls') return { data: data.puls, error: null }; if (n === 'zeus_agarlage') return data.agarlage === null ? { data: null, error: { message: 'saknas' } } : { data: data.agarlage || agarlage({ felko: (data.zeus_felko || []).length }), error: null }; if (rpcSvar[n]) return rpcSvar[n](a); return { data: null, error: { message: 'okänt anrop' } }; },
  };
  const ctx = {
    createClient: () => sb,
    document: { getElementById: nod, addEventListener: lyssna('document'), hidden: false, title: '', activeElement: null },
    window: { addEventListener: lyssna('window') }, location: { hash: '', href: 'https://kb.test/v3/' },
    setInterval() {}, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
    confirm: () => bekrafta,
  };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyCockpit=vyCockpit;this.ckOppnaLada=ckOppnaLada;this.ckPausa=ckPausa;this.ckRiktning=ckRiktning;this.ckAggregera=ckAggregera;this.ckLevStatus=ckLevStatus;'
    + 'this.ckDiff=ckDiff;this.ckHandelserUr=ckHandelserUr;this.ckLive=ckLive;this.satt=(f)=>{ckFlik=f;ckLive.sig="";};this.ckOppnaModal=ckOppnaModal;this.ckData=()=>ckData;this.toastar=[];toast=(t)=>this.toastar.push(t);'
    + 'this.ckProjektModell=ckProjektModell;this.ckNodSvg=ckNodSvg;this.ckFasIndex=ckFasIndex;this.ckSenasteFas=ckSenasteFas;this.ckSenasteVaxelPerProjekt=ckSenasteVaxelPerProjekt;this.VY_MINNE=VY_MINNE;this.sattRutt=(id)=>{aktuellRutt=id?{id}:null;};', ctx);
  // Skicka en händelse till de lyssnare sidan registrerat (bara cockpitens, som filtrerar själva).
  const skicka = (dar, typ, e) => { for (const fn of lyssnare[dar][typ] || []) fn(e); };
  return { ctx, nod, rpc, from, skicka, h: () => nod('vy').innerHTML };
}

(async () => {
  // Nekad identitet behåller kostnaden men ger aldrig en falsk 0%-budgetring.
  {const d=grund();d.errors={board_projects:'nekad'};d.puls=[];
   const z=setup(d);z.ctx.satt('projekt');await z.ctx.vyCockpit();
   const model=z.ctx.ckProjektModell(z.ctx.ckData()).projekt.find(x=>x.p.project_id===P1);
   assert.equal(model.b,220,'läst förbrukning bevaras');
   assert.strictEqual(model.t,null,'okänd budget är inte noll');
   assert.strictEqual(model.ring.andel,null,'okänd budget får ingen procent');
   assert.equal(model.ring.mitt,'okänt');
   const node=z.ctx.ckNodSvg({id:'test',x:1,y:1,r:30,farg:'red',namn:'test',ring:model.ring});
   assert(!node.includes('class="bage"')&&!node.includes('0%'),'ingen nollprocentbåge vid läsfel');
   assert(z.h().includes('Budget: okänt'),'projektkortet visar okänd budget');
   z.ctx.ckOppnaLada('prj:'+P1);
   assert(z.h().includes('okänt · kostnad 220'),'detaljen skiljer okänd budget från faktisk kostnad');
  }
  // ---- Ingen simulering i källan ----
  assert(!/Math\.random|setInterval\(/.test(kalla), 'cockpiten simulerar inget: inga slumpvärden och ingen egen klocka');
  assert(!/simuler|exempeldata|lorem/i.test(kalla), 'ingen simulerad data i koden');
  // ---- Mockupens keyframes finns, och reduced-motion stänger av all rörelse ----
  for (const k of ['mcRing', 'mcNodpuls', 'mcFlyt', 'mcTona', 'mcBeslutIn', 'mcBlinkaStark']) assert(new RegExp('@keyframes ' + k + '\\{').test(css), 'keyframe ' + k + ' finns (mockupens, i det delade skinnet 04)');
  // Vilande leverantörer simulerar inget arbete. Den godkända Zeus-andningen är ett separat redo-läge.
  assert(!/mcNodAndas|mcSnurr|mcStillapuls/.test(css), 'inga keyframes för dekorativ andning, snurr eller står-still-puls');
  assert(!/\.hub \.halo\{animation/.test(css) && !/\.stillast[^{]*\{[^}]*animation:mc/.test(css), 'navet och står-still-noden rör sig inte');
  assert(arbetsCss.includes('.hub.redo') && arbetsCss.includes('ckReadyBreath') && arbetsCss.includes('ckHubBreath'), 'Zeus har skilda animationer för redo och arbete');
  for (const stopp of ['.ck-rorelse-av', '.ck-inaktuell', '@media(prefers-reduced-motion:reduce)']) assert(arbetsCss.includes(stopp), 'nya kartans rörelse kan stoppas: ' + stopp);
  assert(/\.ck-inaktuell [^{]*\.flode\.aktiv[^{]*\{animation:none!important/.test(css), 'inaktuell data stoppar arbetsrörelsen');
  assert(!fs.existsSync(path.join(__dirname, 'v3/src/css/03-cockpit.css')), 'cockpitens stil ligger i det delade skinnet, inte i en egen fil');
  const rm = css.slice(css.indexOf('@media (prefers-reduced-motion:reduce)'));
  assert(rm.includes('animation:none!important') && rm.includes('transition:none!important') && rm.includes('.paket:not(#ckSkal.ck-motion-optin .paket){display:none}'), 'reduced-motion stänger av animation, övergångar och paket utan uttryckligt på-val');
  assert(/ckRorelse\(\)/.test(kalla) && /ckRorelse=\(\)=>ckMotionEnabled\(\)/.test(kalla) && read('v3/src/js/60a-cockpit-folja.js').includes("ckMotionChoice!=='av'&&mcRorelse()") && read('v3/src/js/35-mc.js').includes("prefers-reduced-motion: reduce"), 'JS respekterar både rörelseknappen och reduced-motion före paket och count-up');
  {
    const {ctx}=setup(grund());
    let frames=0;
    ctx.requestAnimationFrame=()=>{frames++;};ctx.performance={now:()=>0};ctx.provTal={textContent:''};
    for(const reduced of [true,false]) for(const choice of [null,'pa','av']) {
      const actual=vm.runInContext('this.matchMedia=()=>({matches:'+reduced+'});ckMotionChoice='+JSON.stringify(choice)+';ckMotionEnabled()',ctx);
      assert.equal(actual,choice==='pa'||(choice!=='av'&&!reduced),'rörelseval '+choice+' med systemets minskade rörelse '+reduced);
      assert.equal(vm.runInContext('mcRorelse()',ctx),!reduced,'cockpitens val ändrar inte andra vyers rörelse');
      frames=0;vm.runInContext('ckRaknaUpp(provTal,0,10,"int")',ctx);
      assert.equal(frames,actual?1:0,'cockpitens tal följer samma rörelseval');
      if(!actual)assert.equal(ctx.provTal.textContent,'10','utan rörelse visas det riktiga slutvärdet direkt');
      frames=0;vm.runInContext('mcRakna(provTal,0,10,"int")',ctx);
      assert.equal(frames,reduced?0:1,'andra vyers tal följer fortsatt systemet');
    }
  }
  assert(!/color:#fff\b/.test(css), 'ingen vit text på färgade etiketter (AA i mörkt tema)');

  // ---- Baslinje: första läsningen ger inga händelser men fyller loggen ----
  {
    const b = setup(grund()), g = grund();
    const dd = { vaxel: g.zeus_vaxel_log, handelser: g.zeus_handelselogg, vaxelProjekt: new Map() };
    assert.equal(b.ctx.ckDiff(dd).length, 0, 'första läsningen är baslinje: inga paket för gammal data');
    assert.equal(b.ctx.ckDiff(dd).length, 0, 'oförändrad data ger inga paket');
    dd.vaxel = [vrad(8, 'mistral', 'reserverad', 0), ...dd.vaxel];
    assert.equal(b.ctx.ckDiff(dd).length, 1, 'en ny rad ger exakt en händelse');
  }
  // Ett växelanrop med okänt utfall (status osaker, tillåtet i tabellen sedan 146) är vad en
  // modellanslutning i avstämning bygger på. Kartan med Zeus i mitten ska ritas ändå; tidigare föll
  // hela cockpiten till "Källa otillgänglig" och bara Modellanslutningar syntes.
  {
    const g = grund();
    g.zeus_vaxel_log = [vrad(9, 'gemini_vertex_eu', 'osaker', 1, { kostnad_sek: 0.01, godkand: false, idempotency_key: 'connection-probe:' + U(701) }), ...g.zeus_vaxel_log];
    const so = setup(g);
    await so.ctx.vyCockpit();
    const ho = so.h();
    assert(!ho.includes('kalla-otillganglig') && !ho.includes('följer inte kontraktet'), 'en osäker växelrad fäller inte cockpiten');
    assert(/<section class="ck-map-panel"[^>]*>[\s\S]*?<svg[\s\S]*?data-ck-k="hub"/.test(ho), 'systemkartan med Zeus-navet ritas när en anslutning stäms av');
  }
  const d = grund();
  let s = setup(d);
  await s.ctx.vyCockpit();
  let h = s.h();
  assert(!h.includes('kunde inte läsas'), 'alla källor läses');
  assert.equal(s.ctx.ckLive.init, true);
  assert(s.ctx.ckLive.logg.length >= 4, 'terminalen fylls med de senaste verkliga raderna');
  assert(!/class="flode[^"]*aktiv/.test(h) && !/class="nod [^"]*arbetar[^"]*" data-ck-k/.test(h), 'baslinjen animerar inget');
  // Cockpit A: statusraden ersätter SYSTEM LIVE, och navet arbetar inte när inget jobb körs.
  assert(!h.includes('SYSTEM LIVE'), 'ingen fast SYSTEM LIVE-text');
  for (const t of ['Webb ansluten', 'Schemaläggare: okänd', 'Inget aktivt jobb', 'uppdaterad för 0 s sedan', 'data-farsk="cockpit"']) assert(h.includes(t), 'statusraden: ' + t);
  assert(!/>Redo</.test(h), 'känd tomgång påstår inte verifierad API-beredskap');
  const okandManad = vm.runInContext('ckLevUppgift({pagar:[],lage:"aldrig",b:null})', s.ctx);
  assert(okandManad.includes('okänd') && !okandManad.includes('ingen förbrukning'), 'okänd månadskostnad får inte bli ett påstående om ingen förbrukning');
  assert(/<g class="nod redo hub"/.test(h) && !/class="nod arbetar hub"/.test(h), 'navet är redo men arbetar inte utan jobb');
  assert(!h.includes('prick pulserar'), 'ingen kortprick pulserar utan jobb (ett anrop för 3 min sedan är inget pågående jobb)');
  // Agentfliken: leverantörer som noder och kort, hubben är kontrollplanet.
  assert(h.includes('Anthropic (Claude)') && h.includes('Mistral') && h.includes('OpenAI (GPT)') && !/class="nod-namn"[^>]*>Codex/.test(h) && h.includes('>ZEUS</text>') && h.includes('>KONTROLLPLAN</text>'), 'leverantörer och kontrollplan (Codex är ingen leverantörsnod)');
  assert(/data-ck-linje="lev:anthropic"/.test(h) && /data-ck-paket="lev:anthropic"/.test(h), 'linje och paket per leverantör');
  assert(/class="nod stoppad"[^>]*data-ck-nodg="lev:openai"/.test(h) && h.includes('SENASTE ANROP: FEL') && h.includes('badge stopp">STOPPAD'), 'ett misslyckat senaste anrop märks som historiskt fel, budgetstoppet finns kvar i detaljkortet');
  assert(/class="flode stoppad" data-ck-linje="lev:openai"/.test(h), 'stoppad leverantör har dämpad linje');
  // 420: rubrikens antal och felkön är källans (zeus_agarlage), inte sidans egen räkning eller listans längd.
  assert(h.includes('ck-raknare har') && /<b><span[^>]*>3<\/span><\/b> beslut väntar/.test(h) && !h.includes('behöver min åtgärd'), 'antalet beslut är källans');
  assert(/FELKÖ <b><span[^>]*>/.test(h) && h.includes('href="#idag" class="ck-raknare'), 'felkön ur källan och antalet leder till Väntar på dig');
  { const g0 = grund(); g0.agarlage = null; const s0 = setup(g0); await s0.ctx.vyCockpit(); const h0 = s0.h();
    assert(/<b><span title="Källan zeus_agarlage kunde inte läsas[^"]*">\?<\/span><\/b> beslut väntar/.test(h0) && /FELKÖ <b><span title="Källan zeus_agarlage/.test(h0), 'utan källan är antalen okända, aldrig 0'); }
  // Beslutsstacken: stoppvaktens fråga överst trots lägre prioritet.
  const stack = h.slice(h.indexOf('id="ckAtgarder"'));
  assert(stack.includes('Frisör står still') && stack.includes('Merga kvitto') && stack.indexOf('Frisör står still') < stack.indexOf('Merga kvitto') && stack.includes('Kommande beslut'), 'stoppvaktens svarbara fråga kommer före PR-beslutet som saknar underlag');
  assert(stack.includes('href="#idag"') && !/data-ck-svar/.test(stack), 'beslut besvaras i Beslutskön, inte härifrån');
  // esc: data med HTML visas som text.
  assert(!h.includes('<i>byggs</i>') && h.includes('&lt;i&gt;byggs'), 'loggrader escapas');

  // ---- Diffmotorn: ny och ändrad rad ger händelser med riktning ----
  d.zeus_vaxel_log.unshift(vrad(9, 'anthropic', 'reserverad', 0));
  await s.ctx.vyCockpit();
  let nya = [...s.ctx.ckLive.logg].slice(-1)[0];
  assert.equal(nya.k, 'v:' + U(109) + ':reserverad');
  assert.equal(nya.riktning, 'ut', 'ett reserverat anrop är en order ut');
  d.zeus_vaxel_log[0] = { ...d.zeus_vaxel_log[0], status: 'klar', updated_at: new Date().toISOString() };
  const fore = s.ctx.ckLive.logg.length;
  const ev = s.ctx.ckDiff({ ...s.ctx.ckData(), vaxel: d.zeus_vaxel_log });
  assert.equal(ev.length, 1, 'samma anrop som blir klart ger en ny händelse');
  assert.equal(ev[0].riktning, 'in', 'ett klart anrop är ett resultat in');
  assert.equal(s.ctx.ckDiff({ ...s.ctx.ckData(), vaxel: d.zeus_vaxel_log }).length, 0, 'samma rad två gånger ger ingen ny händelse');
  assert(s.ctx.ckLive.logg.length <= 14 && s.ctx.ckLive.logg.length >= Math.min(14, fore), 'terminalen har högst 14 rader');
  // Ägarens handling i händelseloggen är en order ut, systemets resultat in.
  const hev = s.ctx.ckHandelserUr({ vaxel: [], vaxelProjekt: new Map(), handelser: [{ tid: min(0), niva: 'projekt', project_id: P1, typ: 'beslut', rubrik: 'Ja', detalj: null, kostnad_sek: null, aktor: 'agaren', kalla_id: U(1) }, { tid: min(0), niva: 'projekt', project_id: P1, typ: 'byggorder', rubrik: 'Klar', detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(2) }] });
  assert.deepEqual(hev.map((e) => e.riktning), ['ut', 'in']);
  // Växelanrop knyts till projekt via zeus_kostnadsposter (kalla ai), aldrig via arbetsyta.
  assert(s.from.some(([t, n]) => t === 'zeus_kostnadsposter' && n === 2), 'kostnadsposter läses filtrerat på kalla och post_id');
  assert.equal(s.ctx.ckData().vaxelProjekt.get(U(101)), P1);
  // Minilogg per nod: högst 4 rader.
  for (let i = 0; i < 6; i++) d.zeus_handelselogg.unshift({ tid: new Date(Date.now() + i * 1000).toISOString(), niva: 'projekt', project_id: P1, typ: 'byggorder', rubrik: 'Rad ' + i, detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(60 + i) });
  await s.ctx.vyCockpit();
  assert.equal(s.ctx.ckLive.mini.get('prj:' + P1).length, 4, 'miniloggen har högst 4 rader');

  // ---- Projektfliken: lägen, ring, agentprick ----
  s.ctx.satt('projekt');
  await s.ctx.vyCockpit();
  h = s.h();
  assert(h.includes('>ZEUS</text>') && h.includes('IDÉ') && h.includes('MARKNAD'), 'hubb och fasernas kolumner');
  assert(h.includes('Refraim &lt;b&gt;x&lt;/b&gt;') && !h.includes('<b>x</b>'), 'projektnamn escapas');
  assert(/class="nod [^"]*stillast[^"]*"[^>]*prj:00000000-0000-4000-8000-000000000010/.test(h) && h.includes('■ STÅR STILL') && h.includes('badge still">STÅR STILL'), 'står still ur pulsen (stoppvakt), med text');
  assert(/class="flode stillast" data-ck-linje="prj:00000000-0000-4000-8000-000000000010"/.test(h), 'står-still-linjen är orange och långsam');
  assert(h.includes('■ PAUSAD') && /class="flode pausad"/.test(h), 'pausat projekt dämpat med text');
  // Cockpit A: arkiverade och avvecklade celler döljs som standard; knappen visar dem.
  assert(!h.includes('Kain') && h.includes('data-ck-arkiv') && h.includes('Visa arkiverade (1)'), 'det dödade projektet döljs och knappen säger hur många');
  assert(/PROJEKT <b>.*?\/3<\/b> aktiva/.test(h) && h.includes('Pipeline med 3 projekt') && (h.match(/class="ck-kort[^"]*" data-ck-k="kort:prj:/g) || []).length === 3, 'rubriken, kartan och korten räknar samma urval (arkivfiltret)');
  s.skicka('document', 'click', { target: { closest: (v) => (v === 'button[data-ck-arkiv]' ? {} : null), matches: () => false } });
  h = s.h();
  assert(h.includes('■ DÖDAD') && /class="flode dodad"/.test(h) && h.includes('>✕</text>') && h.includes('Dölj arkiverade (1)'), 'med knappen: dödat projekt grått med ✕');
  assert(/PROJEKT <b>.*?\/4<\/b> aktiva/.test(h) && h.includes('Pipeline med 4 projekt'), 'rubriken följer urvalet');
  s.skicka('document', 'click', { target: { closest: (v) => (v === 'button[data-ck-arkiv]' ? {} : null), matches: () => false } });
  assert(!s.h().includes('Kain'), 'knappen döljer igen');
  assert(h.includes('1 av 4 delar klara (godkänd plan)'), 'ringen visar delar ur pulsen, märkt ärligt');
  assert(h.includes('Ingen budgetcell: köpt hittills 10') && !h.includes('Budget denna månad: 10'), 'utan delar och utan budgetcell säger ringen det ärligt');
  assert(h.includes('senaste modellanrop från') && h.includes('Ingen observerad modell i lästa källor'), 'historiska modellanrop förväxlas inte med vem som arbetar nu');
  assert(h.includes('data-ck-modal="riktning"') && h.includes('Planera steg'), 'kortet som står still har mockupens åtgärdsknappar');

  // ---- Faserna: bara Lansering, Intäkt och Skala är MARKNAD (Tobias 2026-11-05) ----
  for (const f of ['Lansering', 'Intäkt', 'Skala']) assert.equal(s.ctx.ckFasIndex(f), 3, f + ' ger MARKNAD');
  for (const f of ['Pausat', 'Stoppad', '', null, 'Avvecklat', 'Okänd', 'Marknad']) assert.equal(s.ctx.ckFasIndex(f), 0, JSON.stringify(f) + ' ger IDÉ utan känd fas, aldrig MARKNAD');
  assert.equal(s.ctx.ckFasIndex('Pausat', 'Bygge'), 2, 'Pausat ger senaste kända fas');
  assert.equal(s.ctx.ckFasIndex('Stoppad', 'Validering'), 1, 'Stoppad ger senaste kända fas (Validering är ANALYS, inte IDÉ)');
  assert.equal(s.ctx.ckFasIndex('Pausat', 'Pausat'), 0, 'en okänd senaste fas ger IDÉ');
  assert.equal(s.ctx.ckFasIndex('Idé'), 0); assert.equal(s.ctx.ckFasIndex('Validering'), 1); assert.equal(s.ctx.ckFasIndex('Bygge'), 2);
  // Ett projekt som pausas står kvar i sin senaste kända kolumn mellan läsningarna.
  {
    const PX = U(13), g = grund();
    g.zeus_projekt_status.push(prj(PX, 'Pausbart', 'aktiv', 'Bygge'));
    const sp = setup(g); sp.ctx.satt('projekt'); await sp.ctx.vyCockpit();
    g.zeus_projekt_status[4].fas = 'Pausat'; g.zeus_projekt_status[4].status = 'pausad';
    await sp.ctx.vyCockpit();
    assert.equal(sp.ctx.ckSenasteFas.get(PX), 'Bygge', 'senaste kända fas minns');
    assert(new RegExp('data-ck-nodg="prj:' + PX + '"[^>]*><circle class="statusring" cx="610"').test(sp.h()), 'pausat projekt står kvar i BYGGE');
  }
  // ---- Publicerat projekt som inte byggs står under MARKNAD (Tobias 2026-12-24, Elpriskollen) ----
  {
    const drift = (id, extra = {}) => ({ project_id: id, projekt: 'x', slug: 'x', projekt_status: 'aktiv', phase: 'Validering', bygg_status: 'klar', url: 'https://x.test', publicerad_at: min(60), klar_at: null, mandat: [], budget_bygge_sek: 0, forbrukat_bygge_sek: 0, intakt_verifierad_sek: 0, godkand_at: min(600), ...extra });
    const PUB = U(15), PROTO = U(16), RES = U(17), PAUS = U(18), PROV = 'c0a80343-7f3b-4d2e-9b1a-343000000001', g = grund();
    g.zeus_projekt_status.push(prj(PUB, 'Publicerat', 'aktiv', 'Validering'), prj(PROTO, 'Prototyp', 'aktiv', 'Bygge'), prj(RES, 'Reserverad', 'aktiv', 'Validering'), prj(PAUS, 'Vilar', 'pausad', 'Validering'), prj(PROV, 'Rökprovets sandlåda', 'aktiv', 'Validering'));
    g.zeus_projekt_drift = [drift(PUB), drift(PROTO), drift(RES, { publicerad_at: null }), drift(PAUS), drift(PROV)];
    const sm = setup(g); sm.ctx.satt('projekt'); await sm.ctx.vyCockpit();
    const kolumn = (x, id) => Number(x.h().match(new RegExp('data-ck-nodg="prj:' + id + '"[^>]*><circle class="statusring" cx="(\\d+)"'))[1]);
    assert.equal(kolumn(sm, PUB), 790, 'publicerat och inte under bygge: MARKNAD');
    assert(sm.h().includes('PUBLICERAD · ') && sm.h().includes('<span class="badge fas">Publicerad</span>'), 'kortet säger Publicerad, inte Validering');
    assert.equal(kolumn(sm, PROTO), 610, 'en publicerad prototyp som byggs står kvar i BYGGE');
    assert.equal(kolumn(sm, RES), 430, 'en adress utan publiceringstid är inte publicerad');
    assert.equal(kolumn(sm, PAUS), 430, 'ett pausat projekt flyttas inte');
    assert.equal(kolumn(sm, PROV), 430, 'Zeus eget testprojekt flyttas inte till MARKNAD');
    // Källan faller efter en lyckad läsning: senast kända läge står kvar, och statusraden nämner källan.
    g.errors = { zeus_projekt_drift: { message: 'nere' } }; await sm.ctx.vyCockpit();
    assert.equal(kolumn(sm, PUB), 790, 'senast kända publicering står kvar vid läsfel');
    assert(sm.h().includes('zeus_projekt_drift'), 'och källan nämns som otillgänglig');
    // Källan går inte att läsa: fasen gäller som förut och statusraden nämner källan.
    const go = grund(); go.zeus_projekt_status.push(prj(PUB, 'Publicerat', 'aktiv', 'Validering')); go.errors = { zeus_projekt_drift: { message: 'nere' } };
    const so = setup(go); so.ctx.satt('projekt'); await so.ctx.vyCockpit();
    assert.equal(kolumn(so, PUB), 430, 'utan källan visas fasen');
    assert(so.h().includes('zeus_projekt_drift'), 'den otillgängliga källan nämns');
  }
  // ---- Zeus egen cell går aldrig till marknaden: satellit vid hubben, inte en faskolumn ----
  {
    const PZ = U(14), g = grund();
    g.zeus_projekt_status.push(prj(PZ, 'Zeus', 'pausad', 'Pausat'));
    g.zeus_projekt_infrastruktur = [{ project_id: PZ, slug: 'project-zeus', repo: 'Carneteg/Project-Zeus', team_id: '', status: 'klar', retry_at: min(60), created_at: min(600), service: null, code: null, repo_id: null, repo_sha: null, vercel_project: null, checked_at: null, hinder: null, http_status: null }];
    g.puls.push(puls(PZ, 'pausad', { delar: 5, klara: 1 }));
    const sz = setup(g); sz.ctx.satt('projekt'); await sz.ctx.vyCockpit();
    const hz = sz.h(), nod = hz.match(new RegExp('<g class="nod ([^"]*)"[^>]*data-ck-nodg="prj:' + PZ + '"[^>]*><circle class="statusring" cx="(\\d+)" cy="(\\d+)"'));
    assert(nod, 'Zeus-cellen ritas');
    assert(!CK_KOLUMNER.includes(Number(nod[2])), 'Zeus-cellen står inte i någon faskolumn (x ' + nod[2] + ')');
    assert(nod[1].includes('sjalv') && nod[2] === '130', 'Zeus-cellen är satellit vid hubben Zeus Core (x 130)');
    assert(!hz.includes('PAUSAT · VÄNTAR'), 'ingen "PAUSAT · VÄNTAR" i MARKNAD');
    assert(hz.includes('>Självbygge</text>') && hz.includes('1 av 5 delar klara'), 'etiketten Självbygge och delarna som ring');
    assert(hz.includes('Pipeline med 3 projekt'), 'självbygget räknas inte som ett projekt i pipelinen (och det dödade är dolt)');
    assert(/PROJEKT <b>.*?\/3<\/b> aktiva \+ självbygget/.test(hz), 'rubrikens antal räknar samma tre vanliga projekt som pipelinen, utan självbygget (#553); självbygget nämns för sig');
    assert(hz.includes('data-ck-nod="prj:' + PZ + '"') && hz.includes('role="button"'), 'satelliten är klickbar');
    sz.ctx.ckOppnaLada('prj:' + PZ);
    assert(sz.h().includes('cockpit-lada oppna') && sz.h().includes('<h3>Zeus</h3>'), 'ett klick öppnar fortfarande cellen');
    // Utan infraraden (läsfel) finns inget som säger att cellen är Zeus: den ritas då som ett projekt i IDÉ, aldrig MARKNAD.
    const g2 = grund(); g2.zeus_projekt_status.push(prj(PZ, 'Zeus', 'pausad', 'Pausat'));
    const s2 = setup(g2); s2.ctx.satt('projekt'); await s2.ctx.vyCockpit();
    assert(new RegExp('data-ck-nodg="prj:' + PZ + '"[^>]*><circle class="statusring" cx="250"').test(s2.h()), 'utan känd fas: IDÉ');
    assert(sz.from.some(([t]) => t === 'zeus_projekt_infrastruktur'), 'infraraden läses');
    // Tre projekt i IDÉ med självbygget: kolumnens översta nod hålls under satellitens etiketter (y ≈ 192).
    const g3 = grund();
    g3.zeus_projekt_status.push(prj(PZ, 'Zeus', 'pausad', 'Pausat'), prj(U(15), 'Ett mycket långt idénamn x', 'aktiv', 'Idé'), prj(U(16), 'Andra idén', 'aktiv', 'Idé'));
    g3.zeus_projekt_infrastruktur = g.zeus_projekt_infrastruktur;
    const s3 = setup(g3); s3.ctx.satt('projekt'); await s3.ctx.vyCockpit();
    const ideY = [...s3.h().matchAll(/data-ck-nodg="prj:[^"]+"[^>]*><circle class="statusring" cx="250" cy="(\d+)"/g)].map((x) => Number(x[1]));
    assert.equal(ideY.length, 3, 'tre projekt i IDÉ');
    assert(Math.min(...ideY) >= 150, 'översta IDÉ-noden börjar under självbygget (y ' + Math.min(...ideY) + ')');
    assert(Math.max(...ideY) <= 490, 'nedersta IDÉ-noden ryms');
    // Utan självbygget får kolumnen använda hela höjden som förut.
    const g4 = grund(); g4.zeus_projekt_status.push(prj(U(15), 'Ett', 'aktiv', 'Idé'), prj(U(16), 'Två', 'aktiv', 'Idé'));
    const s4 = setup(g4); s4.ctx.satt('projekt'); await s4.ctx.vyCockpit();
    assert.equal(Math.min(...[...s4.h().matchAll(/data-ck-nodg="prj:[^"]+"[^>]*><circle class="statusring" cx="250" cy="(\d+)"/g)].map((x) => Number(x[1]))), 110);
  }
  // Kall laddning: ett projekt som redan är pausat har ingen känd fas. Det står i IDÉ men säger att fasen är okänd.
  {
    const PK = U(17), g = grund(); g.zeus_projekt_status.push(prj(PK, 'Kallpausad', 'pausad', 'Pausat'));
    const sk = setup(g); sk.ctx.satt('projekt'); await sk.ctx.vyCockpit();
    assert(new RegExp('data-ck-nodg="prj:' + PK + '"[^>]*><circle class="statusring" cx="250"').test(sk.h()), 'kall laddning: IDÉ-kolumnen');
    assert(sk.h().includes('■ PAUSAD · FAS OKÄND'), 'noden säger att fasen är okänd');
    assert(!sk.h().includes('Nordlic, ■ PAUSAD · FAS OKÄND'), 'ett pausat projekt med känd fas (Idé) märks inte okänt');
  }

  // ---- Lådan och ägarkontrollerna ----
  s.ctx.ckOppnaLada('prj:' + P1);
  h = s.h();
  assert(h.includes('cockpit-lada oppna') && h.includes('Första betalande kund') && h.includes('0 kr på 45 d'), 'lådan med milstolpar och kill-kriterium');
  for (const t of ['Korrigera riktning…', 'Ge auktoritet…', 'Pausa', 'Stoppa projektet…']) assert(h.includes(t), 'ägarkontroll ' + t);
  assert(h.includes('data-ck-pausa="' + P1 + '"'), 'pausa kopplad till projektet');
  await s.ctx.vyCockpit();
  assert(s.h().includes('cockpit-lada oppna'), 'lådan förblir öppen när vyn läses om');
  // Auktoritet och kill: bara länkar, ingen RPC.
  s.ctx.ckOppnaModal('auktoritet', P1);
  h = s.h();
  assert(h.includes('href="#ekonomi"') && h.includes('href="#projekt/' + P1 + '/styrning"') && h.includes('nu 500 kr'), 'auktoritet länkar till Ekonomi och Styrning med verkligt tak');
  s.ctx.ckOppnaModal('stoppa', P1);
  assert(s.h().includes('Öppna Styrning för att stoppa'), 'kill går via Styrning');
  const fore2 = s.rpc.filter(([n]) => !['zeus_projekt_puls', 'zeus_projektens_lage', 'zeus_agarlage'].includes(n)).length;
  assert.equal(fore2, 0, 'inga ägar-RPC:er anropade av att öppna låda och modaler');

  // ---- Korrigera riktning: kontrakterade argument, kort text nekas, svaret prövas ----
  s = setup(grund(), { zeus_riktning_korrigera: (a) => ({ data: { overstyrning_id: 7, project_id: a.p_projekt, uppdrag: U(77), galler_nu: null, status: 'planering_lagd' }, error: null }) });
  await s.ctx.vyCockpit();
  assert.equal(await s.ctx.ckRiktning(P1, 'kort'), false);
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_riktning_korrigera').length, 0, 'under 10 tecken anropas inget');
  assert.equal(await s.ctx.ckRiktning(P1, '  Bygg kassan före kundpanelen  '), true);
  assert.deepEqual(s.rpc.find(([n]) => n === 'zeus_riktning_korrigera'), ['zeus_riktning_korrigera', { p_projekt: P1, p_instruktion: 'Bygg kassan före kundpanelen' }]);
  s = setup(grund(), { zeus_riktning_korrigera: () => ({ data: { status: 'ok' }, error: null }) });
  await s.ctx.vyCockpit();
  assert.equal(await s.ctx.ckRiktning(P1, 'Bygg kassan före kundpanelen'), false, 'ett svar som inte följer kontraktet räknas inte som klart');
  s = setup(grund(), { zeus_riktning_korrigera: () => { throw new Error('ska inte anropas'); } }, { bekrafta: false });
  await s.ctx.vyCockpit();
  assert.equal(await s.ctx.ckRiktning(P1, 'Bygg kassan före kundpanelen'), false, 'avbrutet confirm skickar inget');

  // ---- Pausa: samma RPC som i #487, bekräftat svar ----
  s = setup(grund(), { zeus_projekt_pausa: (a) => ({ data: { project_id: a.p_projekt, status: 'pausad' }, error: null }) });
  await s.ctx.vyCockpit();
  await s.ctx.ckPausa(P1, true, 'Refraim');
  assert.deepEqual(s.rpc.find(([n]) => n === 'zeus_projekt_pausa'), ['zeus_projekt_pausa', { p_projekt: P1, p_pausa: true }]);
  s = setup(grund(), { zeus_projekt_pausa: () => ({ data: null, error: { message: 'nekad' } }) });
  await s.ctx.vyCockpit();
  await s.ctx.ckPausa(P1, true, 'Refraim');
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_projekt_pausa').length, 1, 'inget nytt försök efter nekat svar');

  // ---- Larmen (217: merge_vakt, ddl_vakt) hålls utanför cockpiten men finns kvar i Beslutskön ----
  {
    const g = grund();
    g.zeus_beslutsko.push({ kalla: 'agarbeslut', id: U(42), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merge utanför verkställaren: PR #9', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: min(1), svar: 'zeus_agarbeslut_svara' });
    g.zeus_agarbeslut.push({ id: U(42), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'merge_vakt' },
      { id: U(43), typ: 'ovrigt', status: 'ja', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'ddl_vakt' },
      { id: U(44), typ: 'merge_pr', status: 'ja', project_id: P1, vid_ja: null, vid_nej: null, fragat_av: 'claude' });
    g.zeus_handelselogg.push({ tid: min(1), niva: 'zeus', project_id: null, typ: 'beslut', rubrik: 'Schemaändring utanför driftflödet · Svar: ja', detalj: null, kostnad_sek: null, aktor: 'agaren', kalla_id: U(43) },
      { tid: min(1), niva: 'projekt', project_id: P1, typ: 'beslut', rubrik: 'Merga del 2 · Svar: ja', detalj: null, kostnad_sek: null, aktor: 'agaren', kalla_id: U(44) });
    const ls = setup(g);
    await ls.ctx.vyCockpit();
    const lh = ls.h();
    const texter = ls.ctx.ckLive.logg.map(e => e.text).join('|');
    assert(!texter.includes('Schemaändring utanför driftflödet'), 'ägarens svar på ett larm syns inte i cockpitens logg');
    assert(texter.includes('Merga del 2'), 'ett vanligt beslut syns i loggen');
    const st = lh.slice(lh.indexOf('id="ckAtgarder"'));
    assert(!st.includes('Merge utanför verkställaren') && st.includes('Frisör står still'), 'stacken utelämnar larm men visar stoppvaktens fråga');
    assert(lh.includes('1 larm på Idag</a>'), 'larmen har kvar sin länk till beslutskön');
    assert(lh.indexOf('id="ckAtgarder"') > lh.indexOf('ck-hoger'), 'åtgärderna ligger på samma plats i högerspalten');
  }

  // ---- En källa som inte går att läsa visas ärligt ----
  const trasig = grund(); trasig.zeus_vaxel_log = [{ id: 'inte-ett-id' }];
  s = setup(trasig);
  await s.ctx.vyCockpit();
  assert(s.h().includes('Källa otillgänglig.') && s.h().includes('följer inte kontraktet') && s.h().includes('inga tidigare data'), 'en rad som bryter kontraktet visar felet: källan otillgänglig, ingen tom vy');
  // Utan kostnadsposter blir kopplingen tom, och kortet säger ej tilldelad (ingen gissning).
  const utan = grund(); utan.zeus_kostnadsposter = [];
  s = setup(utan); s.ctx.satt('projekt');
  await s.ctx.vyCockpit();
  assert(!s.h().includes('senaste modellanrop från'), 'utan koppling gissas ingen agent');
  // Statusgränser oförändrade från #487.
  assert.equal(s.ctx.ckLevStatus(min(5)), 'aktiv');
  assert.equal(s.ctx.ckLevStatus(min(60)), 'vantar');
  assert.equal(s.ctx.ckLevStatus(min(60 * 30)), 'inaktiv');

  // Historiska projektetiketter får inte heller tillskriva en överhoppad eller reserverad modell arbete.
  {
    const g = grund();
    const skipped = vrad(90, 'openai', 'hoppad', 1, { model: 'aldrig-anropad' });
    const reserved = vrad(91, 'mistral', 'reserverad', 0, { model: 'bara-reserverad' });
    g.zeus_vaxel_log.unshift(reserved, skipped);
    g.zeus_kostnadsposter.push(...[skipped, reserved].map(r => ({ kalla: 'ai', post_id: r.id, tid: r.created_at, belopp_sek: 0, workspace_id: U(50), project_id: P1, i_budget: true })));
    const hs = setup(g); hs.ctx.satt('projekt'); await hs.ctx.vyCockpit();
    assert.equal(hs.ctx.ckSenasteVaxelPerProjekt(hs.ctx.ckData()).get(P1)?.id, U(101), 'senaste verkliga anropet står kvar bakom nya reservationer och överhoppade modeller');
    g.zeus_vaxel_log = [reserved, skipped];
    await hs.ctx.vyCockpit();
    assert.equal(hs.ctx.ckSenasteVaxelPerProjekt(hs.ctx.ckData()).has(P1), false, 'utan faktiskt anrop finns ingen historisk modell att tillskriva arbetet');
    assert(hs.h().includes('Ingen observerad modell i lästa källor'), 'detaljkortet beskriver vad underlaget faktiskt visar');
  }

  // ---- #506: modal och låda överlever inte ett vybyte, och en sen läsning ritar inte över en annan vy ----
  // Ett klickmål som bara matchar de angivna väljarna (cockpitens lyssnare frågar med closest/matches).
  const mal = (...valjare) => ({ closest: (v) => (valjare.includes(v) ? {} : null), matches: () => false });
  s = setup(grund()); s.ctx.sattRutt('cockpit'); s.ctx.satt('projekt');
  await s.ctx.vyCockpit();
  s.ctx.ckOppnaLada('prj:' + P1); s.ctx.ckOppnaModal('auktoritet', P1);
  s.ctx.VY_MINNE.set('cockpit|', s.h());
  assert(s.h().includes('ck-modal-bak'), 'modalen är öppen före länkklicket');
  s.skicka('document', 'click', { target: mal('.ck-modal a[href], #ckLada a[href]'), stopPropagation() {} });
  assert.equal(s.ctx.ckLive.modal, null, 'länk i modalen stänger modalen');
  assert.equal(s.ctx.ckLive.lada, null, 'länk i modalen stänger lådan');
  assert(!s.h().includes('ck-modal-bak') && !s.h().includes('cockpit-lada oppna'), 'cockpiten ritas utan modal och låda innan navigeringen');
  assert(!s.ctx.VY_MINNE.has('cockpit|'), 'minnesbilden med modalen tas bort');
  // Vybyte via adressen (bakåt, menyn, en länk i lådan) stänger också.
  s.ctx.ckOppnaModal('riktning', P1);
  s.ctx.location.hash = '#ekonomi'; s.skicka('window', 'hashchange', {});
  assert.equal(s.ctx.ckLive.modal, null, 'hashchange bort från cockpiten stänger modalen');
  s.ctx.ckOppnaModal('riktning', P1);
  s.ctx.location.hash = '#cockpit'; s.skicka('window', 'hashchange', {});
  assert.equal(s.ctx.ckLive.modal?.typ, 'riktning', 'hashchange till cockpiten rör inte en öppen modal');
  // En läsning som blir klar efter vybytet ritar inte cockpiten över den nya vyn.
  // (Egen uppsättning: hashchange ovan startar också routerns visaRutt, som ritar Ekonomi när den blir klar.)
  s = setup(grund()); s.ctx.sattRutt('ekonomi'); s.nod('vy').innerHTML = 'EKONOMI';
  await s.ctx.vyCockpit();
  assert.equal(s.h(), 'EKONOMI', 'en sen cockpitläsning skriver inte över Ekonomi');

  // ---- Godkänd arbetsbild: samma uppdrag/kort/antal i båda kartorna ----
  {
    const g = grund(), Z = U(14), ids = [U(801), U(802), U(803)];
    g.zeus_projekt_status.push(prj(Z, 'Zeus', 'aktiv', 'Bygge'));
    g.zeus_projekt_infrastruktur = [{ project_id: Z, slug: 'project-zeus', repo: 'Carneteg/Project-Zeus', team_id: '', status: 'klar', retry_at: min(60), created_at: min(600), service: null, code: null, repo_id: null, repo_sha: null, vercel_project: null, checked_at: null, hinder: null, http_status: null }];
    g.agent_tasks = [task(ids[0], P1, 'Bygg företagsmatchningen'), task(ids[1], P1, 'Granska sökningens grundfilter'), task(ids[2], Z, 'Verifiera leveransens status')];
    g.agent_events = ids.map(id => event(id));
    g.zeus_trad_korningar = g.agent_tasks.flatMap((t, i) => ['uppdrag', 'moln'].map((kalla, j) => ({ meddelande_id: U(900 + i * 2 + j), trad_id: U(690), project_id: t.board_project_id, kalla, via: 'byggorder', korning_id: j ? U(950 + i) : t.id, task_id: t.id, status: 'running', kostnad_sek: null, i_budget: true, modell: 'felaktig/visningsmodell', anrop: 1, startad_at: min(3), klar_at: null })));
    g.zeus_vaxel_log = ids.map((task_id, i) => vrad(750 + i, ['anthropic', 'openai', 'gemini_vertex_eu'][i], 'klar', 2, { task_id, model: ['claude-observerad', 'gpt-observerad', 'gemini-observerad'][i] }));
    const as = setup(g), cards = text => [...text.matchAll(/<button type="button" class="ck-work-card [\s\S]*?<\/button>/g)].map(x => x[0]);
    await as.ctx.vyCockpit();
    const agentCards = cards(as.h());
    assert.equal(agentCards.length, 3, 'moln + uppdrag ger tre kort, aldrig sex');
    assert.deepEqual([...as.h().matchAll(/data-task-id="([^"]+)"/g)].map(x => x[1]).sort(), ids, 'rätt tre uppdragsidentiteter');
    assert(as.h().includes('3 uppdrag arbetar'), 'centrum räknar samma tre som korten');
    assert(!agentCards.join('').includes('felaktig/visningsmodell'), 'kortens modell kommer från faktisk anropslogg');
    as.ctx.satt('projekt'); await as.ctx.vyCockpit();
    assert.deepEqual(cards(as.h()), agentCards, 'projektfliken återger exakt samma kort och data');
    assert(as.h().includes('3 uppdrag arbetar') && /class="nod sjalv [^"]*arbetar"/.test(as.h()), 'självbygget har eget arbete och ingår en gång i centrum');
    g.agent_tasks[2] = { ...g.agent_tasks[2], status: 'completed', completed_at: min(0) };
    await as.ctx.vyCockpit();
    assert(as.h().includes('2 uppdrag arbetar') && !/class="nod sjalv [^"]*arbetar"/.test(as.h()), 'avslutad uppdragsrad slår gammal körning och stoppar endast självbygget');
    assert(/class="nod arbetar"[^>]*data-ck-nodg="prj:00000000-0000-4000-8000-000000000009"/.test(as.h()), 'projektet fortsätter arbeta');
    assert(as.h().includes('Körningen avslutad · leverans ej verifierad'), 'ett avslut påstås inte vara verifierad leverans');
    g.zeus_projekt_status[0].status = 'dödad';
    await as.ctx.vyCockpit();
    assert(as.h().includes('data-ck-nodg="prj:' + P1 + '"') && as.h().includes('ARBETE RAPPORTERAT EFTER STOPP'), 'arbete i stoppad cell är synligt trots arkivfiltret och markerat som avvikelse');
    assert(as.h().includes('2 uppdrag arbetar'), 'arkivstatus ändrar inte antalet verkliga uppdrag');
  }

  // ---- O7d: alla leverantörer ur zeus_providers, med riktig status, och pågående körningar ----
  {
    const lev = (id, namn, aktiv, anteckning = null) => ({ id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: false, aktiv, anteckning, updated_at: min(60) });
    const kor = (i, status, startad, klar, modell, extra = {}) => ({ meddelande_id: U(700 + i), trad_id: U(690), project_id: P1, kalla: 'uppdrag', via: 'byggorder', korning_id: U(710 + i), task_id: U(710 + i), status, kostnad_sek: null, i_budget: true, modell, anrop: modell ? 1 : 0, startad_at: startad, klar_at: klar, ...extra });
    const g = grund();
    g.zeus_providers = [lev('anthropic', 'Anthropic (Claude)', true), lev('deepseek', 'DeepSeek (V4.1 Flash)', false, 'Nyckeln avvisas av DeepSeek. Pausad tills vidare.'),
      lev('gemini_aistudio', 'Google Gemini (AI Studio)', true), lev('gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)', true), lev('jev', 'Jev (TypeSafe AI)', true),
      lev('mistral', 'Mistral (EU)', true), lev('moonshot', 'Moonshot (Kimi K3)', true), lev('xiaomi_mimo', 'Xiaomi MiMo (V2.6-Pro)', false), lev('openai', 'OpenAI (GPT)', true)];
    // Gammalt anrop för Gemini (2 d), en pågående körning hos Jev, en klar och en för gammal (zombie) körning.
    g.zeus_vaxel_log.push(vrad(20, 'gemini_vertex_eu', 'klar', 60 * 48));
    g.zeus_trad_korningar = [kor(1, 'running', min(4), null, 'jev/jev-kod'), kor(1, 'running', min(4), null, 'jev/jev-kod', { meddelande_id: U(799) }),
      kor(2, 'completed', min(30), min(20), 'mistral/mistral-large'), kor(3, 'running', min(60 * 9), null, 'moonshot/kimi-k3'), kor(4, 'claimed', min(2), null, null)];
    // Cockpit A: en körning arbetar bara med en färsk livssignal. Jev och kör 4 har ett steg i agent_events för 1 min sedan.
    g.agent_tasks = [task(U(711)), task(U(714), P1, 'Inväntar modell', 'claimed')];
    g.agent_events = [event(U(711)), event(U(714))];
    g.zeus_vaxel_log.push(vrad(21, 'jev', 'klar', 2, { task_id: U(711), model: 'jev-kod' }));
    const ps = setup(g);
    await ps.ctx.vyCockpit();
    const ph = ps.h();
    const noder = [...ph.matchAll(/data-ck-nodg="lev:([a-z_]+)"/g)].map((x) => x[1]);
    assert.deepEqual([...noder].sort(), g.zeus_providers.map((r) => r.id).sort(), 'varje rad i zeus_providers ger exakt en nod');
    assert.equal(noder.length, 9, 'nio noder');
    assert(noder.indexOf('deepseek') > noder.indexOf('gemini_aistudio') && noder.slice(-2).sort().join() === 'deepseek,xiaomi_mimo', 'avstängda sist, efter aldrig använda');
    assert.equal(noder[0], 'jev', 'bara faktiskt pågående arbete sorteras först, historiska anrop är vilande');
    const pos = [...ph.matchAll(/<g class="nod [^"]*"[^>]*data-ck-nodg="lev:[a-z_]+"[^>]*>\s*<circle class="statusring" cx="(\d+)" cy="(\d+)"/g)].map((x) => x[1] + ',' + x[2]);
    assert.equal(new Set(pos).size, 9, 'nio olika positioner, ingen nod på en annan');
    // Avstängd: klass och text, anteckningens första mening i kort och låda.
    assert(/class="nod avstangd"[^>]*data-ck-nodg="lev:deepseek"/.test(ph) && /class="nod avstangd"[^>]*data-ck-nodg="lev:xiaomi_mimo"/.test(ph), 'aktiv=false ger avstängd-läge');
    assert(/class="flode avstangd" data-ck-linje="lev:xiaomi_mimo"/.test(ph), 'avstängd linje');
    assert(ph.includes('■ AVSTÄNGD') && ph.includes('badge avst">AVSTÄNGD') && ph.includes('AVSTÄNGD — Nyckeln avvisas av DeepSeek.') && !ph.includes('Pausad tills vidare'), 'anteckningens första mening');
    assert(ph.includes('AVSTÄNGD — avstängd'), 'utan anteckning står bara avstängd');
    // Avgränsat underlag kan inte bevisa att leverantören aldrig använts.
    assert(/class="nod alder-aldrig vilar"[^>]*data-ck-nodg="lev:gemini_aistudio"/.test(ph) && ph.includes('INGA ANROP VISAS'), 'tom historik avser läst underlag');
    assert(!ph.includes('ALDRIG ANVÄND') && ph.includes('API-tillgång är inte verifierad här'), 'historik är inte ett API-test eller en livstidslogg');
    // Namn ur zeus_providers; för långa namn kortas på kartan men står hela i kortet.
    assert(ph.includes('>Gemini (Vertex EU)</text>') && ph.includes('Google Gemini (Vertex AI, EU)') && ph.includes('Mistral (EU)'), 'namn ur zeus_providers, kort på kartan');
    // Blekning med ålder och "senast X sedan" i underraden.
    assert(/class="nod alder-gammal vilar"[^>]*data-ck-nodg="lev:gemini_vertex_eu"/.test(ph) && ph.includes('VILAR · 2 D SEDAN'), 'gammalt anrop bleknar och visar senast-tid');
    assert(/class="nod alder-nu vilar"[^>]*data-ck-nodg="lev:anthropic"/.test(ph) && ph.includes('VILAR · 3 MIN SEDAN'), 'ett färskt historiskt anrop betyder vilande, inte arbetar');
    // Pågående körning: linjen och noden arbetar redan vid baslinjen och tills körningen är klar.
    assert(/class="flode alder-nu aktiv" data-ck-linje="lev:jev"/.test(ph) && /class="nod alder-nu arbetar"[^>]*data-ck-nodg="lev:jev"/.test(ph), 'pågående körning ger arbetar-markering');
    assert(ph.includes('1 UPPDRAG ARBETAR') && ph.includes('Bygg kundpanelen') && ph.includes('jev-kod'), 'texten visar aktuellt uppdrag och observerad modell');
    assert(!/class="flode[^"]*aktiv" data-ck-linje="lev:(mistral|moonshot)"/.test(ph), 'klar körning och körning äldre än 6 h ger ingen markering');
    assert(ph.includes('2 uppdrag arbetar'), 'kontrollplanet räknar uppdrag en gång var, även ett med okänd modell (dubblett och gammal räknas inte)');
    assert.equal(ps.ctx.ckLive.pagar.has('lev:jev'), true);
    assert(ph.includes('Uppdateras automatiskt') && ph.includes('Följ arbetet'), 'kartan förklarar automatisk uppdatering och visar den gemensamma arbetsbilden');
    // Körningen blir klar: markeringen släpper vid nästa läsning.
    g.zeus_trad_korningar = g.zeus_trad_korningar.map((k) => ({ ...k, status: 'completed', klar_at: min(0) }));
    await ps.ctx.vyCockpit();
    assert(!/class="flode[^"]*aktiv" data-ck-linje="lev:jev"/.test(ps.h()) && !ps.ctx.ckLive.pagar.has('lev:jev') && ps.h().includes('>Inget aktivt jobb</text>'), 'klar körning släpper markeringen');
    assert(/class="nod alder-nu vilar"[^>]*data-ck-nodg="lev:jev"/.test(ps.h()), 'avslutat uppdrag blir vilande och dess historiska modellanrop finns kvar');
    // Lådan för en avstängd leverantör.
    ps.ctx.ckOppnaLada('lev:deepseek');
    assert(ps.h().includes('Avstängd i zeus_providers') && ps.h().includes('DeepSeek (V4.1 Flash)'), 'lådan säger avstängd');
    // Läsfel kraschar inte kartan, men blir aldrig tom data: statusraden säger vilka källor som är otillgängliga.
    const fel = grund(); fel.zeus_providers = [{ id: 'okand' }]; fel.zeus_trad_korningar = [{ trasig: true }];
    const fs2 = setup(fel); await fs2.ctx.vyCockpit();
    assert(fs2.h().includes('Anthropic (Claude)') && !fs2.h().includes('AVSTÄNGD'), 'kartan ritas med det övriga');
    assert(fs2.h().includes('Källa otillgänglig: zeus_providers, zeus_trad_korningar'), 'de otillgängliga källorna sägs i statusraden');

    // ---- Cockpit A: en inaktuell livssignal ger ingen puls ----
    {
      const gs = grund();
      gs.zeus_trad_korningar = [kor(1, 'running', min(40), null, 'jev/jev-kod')];
      gs.agent_tasks = [task(U(711))];
      gs.agent_workers = [{ id: U(50), name: 'zeus-cloud', last_seen_at: '1970-01-01T00:00:00+00:00' }];
      gs.agent_events = [event(U(711), 25)];
      const ss = setup(gs); await ss.ctx.vyCockpit();
      let sh = ss.h();
      assert(!/class="flode[^"]*aktiv"/.test(sh) && !/class="nod [^"]*arbetar/.test(sh) && !sh.includes('prick pulserar'), 'livssignal äldre än 10 min: ingen puls, ingen arbetar-nod');
      assert(!ss.ctx.ckLive.pagar.size && sh.includes('Ingen färsk arbetssignal · 1 utan färsk signal') && !/class="nod redo hub"/.test(sh), 'statusraden säger att jobbet saknar färsk signal; navet visar inte säker beredskap');
      ss.ctx.satt('projekt'); await ss.ctx.vyCockpit(); sh = ss.h();
      assert(sh.includes('INGEN FÄRSK SIGNAL') && !/class="nod [^"]*arbetar/.test(sh) && !/class="nod arbetar hub"/.test(sh), 'pulsen säger arbetar men utan signal: projektet står still och säger det');
      // Samma jobb med en färsk signal (ett växelanrop för uppdraget nyss) arbetar.
      gs.agent_events = [event(U(711))];
      await ss.ctx.vyCockpit(); sh = ss.h();
      assert(new RegExp('class="nod arbetar"[^>]*data-ck-nodg="prj:' + P1 + '"').test(sh) && /class="nod arbetar hub"/.test(sh) && sh.includes('1 uppdrag arbetar'), 'färsk signal: projektet och navet arbetar');
    }

    // ---- Cockpit A: en saknad budgetrad visar loggens summa, aldrig 0 ----
    {
      const gv = grund();
      gv.zeus_providers = [lev('gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)', true)];
      gv.zeus_vaxel_log.push(vrad(30, 'gemini_vertex_eu', 'klar', 10, { kostnad_sek: 1.5 }), vrad(31, 'gemini_vertex_eu', 'klar', 20, { kostnad_sek: 0.4188 }), vrad(32, 'gemini_vertex_eu', 'reserverad', 1, { kostnad_sek: 9 }));
      const vs = setup(gv); await vs.ctx.vyCockpit();
      const kort = vs.h().slice(vs.h().indexOf('data-ck-k="kort:lev:gemini_vertex_eu"'));
      assert(/data-ck-tal="1\.9188"/.test(kort.slice(0, 2000)) && kort.slice(0, 2000).includes('ur loggen'), 'Vertex utan budgetrad: månadens summa ur anropsloggen (reserverade räknas inte)');
    }
    // ---- Granskningen av #592: rubrikens modellkostnad summerar aldrig en okänd kostnad som 0 ----
    {
      const gk = grund(); gk.zeus_providers = [lev('anthropic', 'Anthropic (Claude)', true), lev('gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)', true)];
      const ks = setup(gk); ks.ctx.lasVaxelManad = async () => null; await ks.ctx.vyCockpit();
      let kh = ks.h(), huvud = kh.slice(kh.indexOf('data-ck-k="huvud"'), kh.indexOf('ck-status', kh.indexOf('data-ck-k="huvud"')));
      assert(huvud.includes('MODELLKOSTNAD DENNA MÅNAD') && huvud.includes('minst</span>') && /ck-budgetmini"[^>]*><i style="width:0%"/.test(huvud), 'en okänd leverantörskostnad: "minst" de kända, perioden i etiketten och ingen stapel ur en ofullständig summa');
      gk.zeus_modell_budget_status = [];
      await ks.ctx.vyCockpit(); kh = ks.h(); huvud = kh.slice(kh.indexOf('data-ck-k="huvud"'), kh.indexOf('ck-status', kh.indexOf('data-ck-k="huvud"')));
      assert(huvud.includes('>okänt</span>') && !huvud.includes('data-ck-fmt="kr">0 kr'), 'ingen kostnad känd: rubriken säger okänt, inte 0 kr');
      // Partiell logg (fler rader än gränsen): rubriken säger minst.
      const gp = grund(); gp.zeus_providers = [lev('gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)', true)]; gp.zeus_modell_budget_status = [];
      const pp = setup(gp); pp.ctx.lasVaxelManad = async () => ({ per: new Map([['gemini_vertex_eu', { summa: 1.5, anrop: 1 }]]), partiell: true }); await pp.ctx.vyCockpit();
      assert(pp.h().includes('minst</span> <span data-ck-tal="1.5"'), 'partiell logg: minst i rubriken');
      // En valfri källa som inte kan läsas den här gången behåller senast kända data, märkt med tiden.
      const go = grund(); go.zeus_agent_aktivitet = [{ agent: 'codex', oppna_pr: 1, senaste_aktivitet: min(5), senaste_pr: 9, senaste_titel: 'x', mergade_7d: 0 }];
      const os = setup(go); await os.ctx.vyCockpit();
      go.zeus_agent_aktivitet = [{ trasig: true }]; await os.ctx.vyCockpit();
      assert(os.h().includes('Senaste PR: #9 x') && /Källa otillgänglig: zeus_agent_aktivitet \(visar data från \d\d:\d\d\)/.test(os.h()), 'källan otillgänglig: senast kända data står kvar med sin tid');
      // Utan någon tidigare data: korten visar okända tal, inte 0.
      const gu = grund(); gu.zeus_agent_aktivitet = [{ trasig: true }]; const us = setup(gu); await us.ctx.vyCockpit();
      assert(us.h().includes('–</span>') || /<span>– öppna PR/.test(us.h()), 'okänd byggagentaktivitet: inga påhittade nollor');
    }
    // ---- Cockpit A: ett läsfel efter en lyckad läsning visar Källa otillgänglig med senast kända data ----
    {
      const gf = grund(); const fs4 = setup(gf); await fs4.ctx.vyCockpit();
      gf.zeus_vaxel_log = [{ id: 'trasig' }];
      await fs4.ctx.vyCockpit();
      const fh = fs4.h();
      assert(fh.includes('Källa otillgänglig.') && fh.includes('följer inte kontraktet') && fh.includes('Anthropic (Claude)') && fh.includes('Webb: källa otillgänglig'), 'senast kända data står kvar under rutan');
      assert(!fs4.ctx.ckLive.pagar.size, 'ingen nod arbetar när källan är otillgänglig');
    }
  }

  // ---- O7e: byggagenterna via GitHub (zeus_agent_aktivitet) ----
  {
    const BYGG = ['codex', 'claude_code', 'kimi', 'zeus_byggare'];
    const byggKort = (html) => [...html.matchAll(/class="ck-kort ck-bygg ([a-z-]+)" data-ck-k="kort:bygg:([a-z_]+)"/g)].map((x) => [x[2], x[1]]);
    // Utan rader: fyra fasta kort, alla "ingen aktivitet rapporterad".
    const tom = setup(grund()); await tom.ctx.vyCockpit();
    let th = tom.h();
    assert.deepEqual(byggKort(th).map((x) => x[0]), BYGG, 'fyra byggagentkort alltid, i fast ordning');
    assert(byggKort(th).every((x) => x[1] === 'alder-aldrig'), 'utan rad: aldrig-läge');
    assert.equal((th.match(/ck-bygg-status">INGEN AKTIVITET RAPPORTERAD/g) || []).length, 4, 'utan rad står ingen aktivitet rapporterad');
    for (const n of ['>Codex · samordnar<', '>Claude Code<', '>Koordinator (äldre källa)<', '>Zeus byggare<']) assert(th.includes(n), 'namn ' + n);
    assert(!th.includes('Kimi (koordinator)'), 'ägaren 2026-11-05: Claude är koordinator; grenprefixet koordinator/ visas som Claude');
    assert(th.includes('Byggagenter · GitHub') && th.includes('via GitHub · uppdateras var 10:e min'), 'källan och fördröjningen står på raden');
    assert(tom.from.some(([t]) => t === 'zeus_agent_aktivitet'), 'vyn läses');
    // Med rader: rätt antal, senaste PR, länk och ålder.
    const g = grund();
    const akt = (agent, oppna, m, pr, titel, merg) => ({ agent, oppna_pr: oppna, senaste_aktivitet: min(m), senaste_pr: pr, senaste_titel: titel, mergade_7d: merg });
    g.zeus_agent_aktivitet = [akt('claude_code', 2, 4, 522, 'Cockpit O7e: <b>byggagenter</b>', 5), akt('codex', 1, 60 * 30, 498, 'Codex-gren', 0),
      akt('kimi', 0, 60 * 3, 520, 'Koordinatorns plan', 1), akt('research', 3, 1, 600, 'Research', 2)];
    const bs = setup(g); await bs.ctx.vyCockpit();
    const bh = bs.h();
    assert.deepEqual(byggKort(bh), [['codex', 'alder-gammal'], ['claude_code', 'alder-nu'], ['kimi', 'alder-timmar'], ['zeus_byggare', 'alder-aldrig']], 'ålder ur senaste_aktivitet; research får ingen egen plats');
    assert(!bh.includes('kort:bygg:research') && !bh.includes('kort:bygg:annat'), 'research och annat har inget kort');
    assert(bh.includes('AKTIV · 4 MIN SEDAN') && bh.includes('VILAR · 3 H SEDAN') && bh.includes('VILAR · 1 D SEDAN'), 'status och senast X sedan');
    assert(bh.includes('Senaste PR: #522 Cockpit O7e: &lt;b&gt;byggagenter&lt;/b&gt;') && !bh.includes('<b>byggagenter</b>'), 'senaste PR med nummer och titel, escapad');
    assert(/data-ck-tal="2" data-ck-fmt="int">2<\/span> öppna PR/.test(bh) && /data-ck-tal="5" data-ck-fmt="int">5<\/span> mergade 7 d/.test(bh), 'öppna PR och mergade 7 d');
    assert.equal((bh.match(/ck-bygg-status">INGEN AKTIVITET RAPPORTERAD/g) || []).length, 1, 'bara Zeus byggare saknar rad');
    assert.equal([...bh.matchAll(/data-ck-nodg="lev:/g)].length, 3, 'leverantörsnoderna är oförändrade (inga byggagenter i kartan)');
    // Lådan: öppna PR, senaste PR med länk till GitHub, mergade 7 d, senast X sedan.
    bs.ctx.ckOppnaLada('bygg:claude_code');
    const lh = bs.h();
    assert(lh.includes('cockpit-lada oppna') && lh.includes('<h3>Claude Code</h3>'), 'lådan öppnas för byggagenten');
    assert(lh.includes('href="https://github.com/Carneteg/Project-Zeus/pull/522"') && lh.includes('target="_blank" rel="noopener noreferrer"'), 'länk till PR:en');
    assert(lh.includes('#522 Cockpit O7e: &lt;b&gt;byggagenter&lt;/b&gt;') && lh.includes('senast 4 min sedan'), 'senaste PR och senast-tid i lådan');
    assert(/Öppna PR<\/div><div class="v">2</.test(lh) && /Mergade 7 d<\/div><div class="v">5</.test(lh), 'öppna och mergade i lådan');
    assert(lh.includes('uppdateras var 10:e min'.toUpperCase()) && lh.includes('~10 min efter'), 'lådan säger att källan är GitHub med fördröjning');
    bs.ctx.ckOppnaLada('bygg:zeus_byggare');
    assert(bs.h().includes('Ingen aktivitet rapporterad.') && !bs.h().includes('github.com/Carneteg/Project-Zeus/pull/'), 'utan rad: ingen påhittad PR');
    // Läsfel (en rad som bryter kontraktet) ger tom lista, inte krasch.
    const fel = grund(); fel.zeus_agent_aktivitet = [{ agent: 'codex', oppna_pr: 'många' }];
    const fs3 = setup(fel); await fs3.ctx.vyCockpit();
    assert((fs3.h().match(/ck-bygg-status">KÄLLA OTILLGÄNGLIG/g) || []).length === 4 && !fs3.h().includes('INGEN AKTIVITET RAPPORTERAD') && fs3.h().includes('Anthropic (Claude)') && fs3.h().includes('Källa otillgänglig: zeus_agent_aktivitet'), 'trasig rad: källan otillgänglig, aldrig "ingen aktivitet"; kartan som förut');
    // Projektfliken visar inte byggagenterna.
    tom.ctx.satt('projekt'); await tom.ctx.vyCockpit();
    assert(!tom.h().includes('ck-byggrad'), 'byggagenterna hör till agentfliken');
    // Varje vy cockpiten läser med lasVy står i sites-access.json.
    const access = JSON.parse(read('../contracts/sites-access.json'));
    const vyer = [...new Set([...kalla.matchAll(/lasVy\('([a-z_]+)'/g)].map((x) => x[1]))];
    assert(vyer.includes('zeus_agent_aktivitet'));
    for (const v of vyer) assert(access.tables.includes(v), v + ' finns i sites-access.json');
    assert(JSON.parse(read('v3/PARITET.json')).rader.find((r) => r.id === 'cockpit.agenter').funktion.includes('zeus_agent_aktivitet'), 'PARITET nämner vyn');
  }

  // ---- 293 (#516): nio leverantörer efter borttaget, och upp till 19 får var sin plats ----
  // Den gamla koden tog CK_D_POS[i%9], så leverantör 10 och 11 hamnade ovanpå 1 och 2. Etiketternas rutor
  // räknas ur den ritade SVG:n med en bred uppskattning (DejaVu Sans, som i CI): namnet 8,2 och underraden
  // 7,4 enheter per tecken. Rutorna får inte överlappa varandra, någon nods kropp, navet eller händelseloggen.
  {
    const NIO = [['anthropic', 'Anthropic (Claude)'], ['openai', 'OpenAI (GPT)'], ['gemini_aistudio', 'Google Gemini (AI Studio)'], ['gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)'],
      ['moonshot', 'Moonshot (Kimi K3)'], ['mistral', 'Mistral (EU)'], ['jev', 'Jev (TypeSafe AI)'],
      ['deepseek', 'DeepSeek (V4 Flash)'], ['xiaomi_mimo', 'Xiaomi MiMo (V2.5 Pro)']];
    // zeus_providers.id är en enum (nya leverantörer kommer via migration); nummer 12–14 syns som i en
    // framtida migration före kontraktet: bara i budgeten, med id som namn (kortat till 20 tecken på kartan).
    const FRAMTIDA = ['framtida_leverantor_a', 'framtida_leverantor_b', 'framtida_leverantor_c'];
    const lev = ([id, namn], i) => ({ id, namn, api: 'openai_chat', region: 'eu', nyckelformat: 'api_nyckel', personuppgifter_ok: false, aktiv: i % 4 !== 3, anteckning: null, updated_at: min(60) });
    const rutor = (svg) => svg.split('<g class="nod').slice(1).map((g) => {
      const k = g.match(/<circle class="kropp[^"]*" cx="([\d.]+)" cy="([\d.]+)" r="([\d.]+)"/), [x, y, r] = k.slice(1).map(Number);
      const id = (g.match(/data-ck-nodg="([^"]+)"/) || [0, 'hub'])[1];
      const t = [...g.matchAll(/<text class="(nod-namn|nod-sub)[^"]*" x="([\d.]+)" y="([\d.]+)"[^>]*>([^<]*)<\/text>/g)].map(([, kl, tx, ty, txt]) => {
        const w = txt.replace(/&[a-z]+;|&#\d+;/g, '_').length * (kl === 'nod-namn' ? 8.2 : 7.4), h = kl === 'nod-namn' ? 14 : 11;
        return [+tx - w / 2, +ty - h, +tx + w / 2, +ty + 3];
      });
      return { id, pos: x + ',' + y, kropp: [x - r, y - r, x + r, y + r], t };
    });
    const over = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
    // 19: två fler än de 17 fasta platserna; de läggs på en extra rad och viewBox växer.
    for (const extra of [[], FRAMTIDA.concat(['framtida_d', 'framtida_e']), FRAMTIDA.concat(['framtida_d', 'framtida_e', 'framtida_f', 'framtida_g', 'framtida_h', 'framtida_i', 'framtida_j', 'framtida_k', 'framtida_l', 'framtida_m'])]) {
      const g = grund(), lista = NIO.concat(extra); g.zeus_providers = NIO.map(lev);
      for (const p of extra) g.zeus_modell_budget_status.push({ ...g.zeus_modell_budget_status[0], provider: p, forbrukat_manad_sek: 5, kvar_manad_sek: 895 });
      const es = setup(g); await es.ctx.vyCockpit();
      const svg = es.h().slice(es.h().indexOf('<svg class="ck-svg"'), es.h().indexOf('</svg>'));
      const vb = svg.match(/viewBox="0 0 (\d+) (\d+)"/).slice(1).map(Number);
      const r = rutor(svg), levr = r.filter((n) => n.id.startsWith('lev:'));
      assert.equal(levr.length, lista.length, lista.length + ' leverantörsnoder');
      assert(r.some((n) => n.id === 'hub') && r.some((n) => n.id === 'kp'), 'navet och händelseloggen finns med i prövningen');
      assert.equal(new Set(levr.map((n) => n.pos)).size, lista.length, lista.length + ' leverantörer: var sin plats, ingen nod på en annan');
      const krock = [];
      r.forEach((a, i) => r.forEach((b, j) => { if (i === j) return;
        for (const q of a.t) { if (over(q, b.kropp)) krock.push(a.id + ' etikett över ' + b.id); if (j > i) for (const q2 of b.t) if (over(q, q2)) krock.push(a.id + ' etikett mot ' + b.id); } }));
      assert.deepEqual(krock, [], lista.length + ' leverantörer: inga etiketter krockar');
      assert.equal(vb[1], lista.length > 17 ? 696 : 560, lista.length + ' leverantörer: viewBox växer bara efter 17');
      for (const n of r) for (const q of n.t.concat([n.kropp])) assert(q[0] >= 0 && q[2] <= vb[0] && q[1] >= 0 && q[3] <= vb[1], lista.length + ' leverantörer: ' + n.id + ' ryms i viewBox');
    }
  }

  require('./test-v3-cockpit-arbete.cjs');
  // The actual AI-models view uses a different projection from the Cockpit cards.
  {
    const {ctx}=setup(grund());
    const now=Date.parse('2026-12-27T18:00:00Z');
    const active=(status,offset)=>vm.runInContext(
      'znModeller('+JSON.stringify({lev:{data:[]},logg:{data:{rader:[{provider:'anthropic',model:'testmodell',status,created_at:new Date(now+offset*1000).toISOString(),kostnad_sek:0}]}},gammal:false})+','+now+').some(x=>x.arbetar)',ctx);
    const actual={ko:active('reserverad',-10), framtid:active('reserverad',120),gammal:active('reserverad',-601), avslutad:active('klar',-10)};
    assert.deepEqual(actual,{ko:false,framtid:false,gammal:false,avslutad:false},
      'Zeus → AI-modeller: reservation är inte ett startkvitto; framtid, gammal och terminal är inte pågående');
  }
  {
    const {ctx}=setup(grund());
    const now=Date.parse('2026-12-27T18:00:00Z');
    const card=(status,offset)=>vm.runInContext(
      'znModeller('+JSON.stringify({lev:{data:[]},logg:{data:{rader:[{provider:'anthropic',model:'testmodell',status,created_at:new Date(now+offset*1000).toISOString(),kostnad_sek:0}]}},gammal:false})+','+now+').find(x=>x.id==="anthropic")',ctx);
    assert.equal(card('reserverad',-10).lage,'Reserverat – start ej bekräftad');
    assert.equal(card('reserverad',-10).senast,0);
    assert.equal(card('klar',120).senast,0);
    assert.equal(card('klar',-10).senast,now-10000);
    assert.equal(card('klar',-10).arbetar,false);
  }
  {
    const {ctx}=setup(grund());
    const dag=Date.parse('2026-12-27T18:00:00Z');
    const card=vm.runInContext('znModeller({lev:{data:[]},logg:{data:{kapad:true,rader:[]}}},'+dag+')[0]',ctx);
    assert(card.lage.includes('Okänt – ofullständig logg'));
    assert.equal(card.rader[0][1],'Okänt – ofullständig logg');
    assert.match(read('v3/src/js/63e-zeus.js'),/\.lte\('created_at',new Date\(nu\)\.toISOString\(\)\)/);
  }
  console.log('test-v3-cockpit: ok');
})().catch((e) => { console.error('test-v3-cockpit: FEL', e.stack); process.exit(1); });
