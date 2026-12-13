// 420 "En sanning" (Tobias 2026-12-06, fas 1): samma tal i alla vyer. Provet matar källan zeus_agarlage med stubbdata
// som medvetet skiljer sig från vyernas egna listor (beslutskön har 7 rader, felkölistan ger 50 rader men count(*) är
// 90, cellekonomin har ett annat tak) och underkänner bygget om menyn, startsidan (Zeus), System, Drift, Zeus just nu,
// Väntar på dig eller Ekonomi visar ett annat antal väntande, en annan felkö eller andra tak än källan. Det prövar
// också att okänd källa blir "?"/"okänt" (aldrig 0), att pulsen 1970 aldrig skrivs som ett datum, att Station och Fas
// har var sitt namn, att Drift/Läge inte markerar Inställningar och att Ekonomi inte hårdkodar "500 kr".
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const agarlage = require('./fixtur-agarlage.cjs');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>')).replace(/^import \{ createClient \} from .*$/m, '');
const nbsp = (s) => String(s).replace(/[  ]/g, ' ');
const U = agarlage.U;
const T = '2026-12-06T15:00:00+00:00';
const P = U(77);
const VANTAR = 5, FELKO = 90, TAK = 5000, ZEUS = 2000;

const driftstatus = {
  version: 1, genererad_at: T, granser: { version: 1, puls_s: 120, rapport_min: 15, commit_olika_min: 15, migrationer_h: 24, korning_d: 7, deployment_d: 7, sjalvtester_h: 36 },
  sammanfattning: { konfigurerad: 0, ok: 5, inaktuell: 1, fel: 0, saknas: 0 },
  delar: ['worker', 'commit', 'migrationer', 'verifierad_korning', 'deployment', 'sjalvtester'].map((del) => ({ del, lage: del === 'worker' ? 'inaktuell' : 'ok', varde: {},
    detalj: 'Prov ' + del, kalla: 'prov', kontrollerad_at: del === 'worker' ? '1970-01-01T00:00:00+00:00' : T })),
};
const felkoRad = (i) => ({ id: U(1000 + i), arbetsyta: i % 2 ? 'zeus' : 'projekt', kalla: 'schema', schedule_id: null, mal: 'Uppdrag ' + i, forsok: 3, felko_orsak: 'timeout', senaste_fel: null, cost_sek: 0, created_at: T, felko_at: T });
const koRad = (i) => ({ kalla: 'agarbeslut', id: U(2000 + i), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Fråga ' + i, beskrivning: 'Prov', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' });
const cell = (niva, budget, extra = {}) => ({ niva, project_id: null, namn: niva, budget_sek: budget, forbrukat_manad_sek: 100, github_manad_sek: 0, forbrukat_totalt_sek: 100, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -100, manad_start: T, ...extra });

function bas() {
  return {
    // Vyernas egna listor: 7 rader i kön och 50 i felkölistan (som .limit(50)). Källan säger 5 och 90.
    zeus_beslutsko: Array.from({ length: 7 }, (_, i) => koRad(i)),
    zeus_agarbeslut: Array.from({ length: 7 }, (_, i) => ({ id: U(2000 + i), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: 'Ja', vid_nej: 'Nej', fragat_av: 'zeus', bunt: null })),
    zeus_felko: Array.from({ length: 50 }, (_, i) => felkoRad(i)),
    // Cellekonomin: totalraden har taket 2 500 (en äldre siffra); källan säger 5 000 och 2 000.
    zeus_cell_ekonomi: [cell('totalt', 2500), cell('zeus', 1500)],
    board_projects: [{ id: P, slug: 'elpriskollen', name: 'Elpriskollen', status: 'aktiv', phase: 'Validering' }],
    agent_workers: [{ id: U(1), name: 'zeus-cloud', enabled: true, last_seen_at: '1970-01-01T00:00:00Z', version: 'b946bd9' }],
    zeus_installningar: [
      { nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: T },
      { nyckel: 'automerge.max_risk', varde: 'lag', standard: 'lag', typ: 'text', min: null, max: null, monster: '^(lag|medel|hog)$', enhet: null, beskrivning: 'Riskgräns', updated_at: T },
    ],
    agarlage: agarlage({ vantar: VANTAR, felko: FELKO, felkoZeus: 45, tak: TAK, zeus: ZEUS,
      projekt: [{ project_id: P, projekt: 'Elpriskollen', station: 'mal', station_nr: 5, stationer: 5, fas: 'Validering', fas_steg: 1, lage: 'zeus_arbetar', vem: 'zeus', antal_vantar: 0, nasta_steg: 'x',
        motsagelser: ['Station Mål (5 av 5) men fasen är Validering: stationen och fasen säger emot varandra.'] }] }),
  };
}

function setup(data, klocka = null) {
  const noder = new Map(), rpc = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, attrs: {}, disabled: false, addEventListener() {}, focus() {},
    querySelector: () => null, querySelectorAll: () => [], insertAdjacentHTML(pos, h) { this.innerHTML = pos === 'afterbegin' ? h + this.innerHTML : this.innerHTML + h; },
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } }, setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute() {}, getAttribute(k) { return this.attrs[k]; }, closest: () => null, scrollIntoView() {} }); return noder.get(id); };
  const fromAnrop = [];
  const fraga = (tabell) => {
    let huvud = false;
    const k = { select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; }, in() { return k; }, is() { return k; }, gte() { return k; }, lte() { return k; }, gt() { return k; }, lt() { return k; }, neq() { return k; }, not() { return k; }, or() { return k; }, like() { return k; }, ilike() { return k; }, filter() { return k; }, range() { return k; }, abortSignal() { return k; },
      maybeSingle() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); }, single() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); },
      then(f, r) { if (huvud && tabell === 'zeus_felko' && data.felkoHang) return new Promise(() => {}); /* ett count som aldrig svarar */ return Promise.resolve(huvud ? { data: null, count: tabell === 'zeus_felko' ? data.felkoCount ?? null : null, error: null } : { data: data[tabell] || [], error: null }).then(f, r); } };
    k.select = (kol, opt) => { fromAnrop.push([tabell, kol, opt]); if (opt && opt.head) huvud = true; return k; };
    return k;
  };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, channel: () => ({ on() { return this; }, subscribe() { return this; } }), removeChannel() {},
    rpc: async (n) => { rpc.push(n); if (n === 'zeus_agarlage' && data.rpcHang) return new Promise(() => {});
      if (n === 'zeus_agarlage' && data.rpcGrindar?.length) await data.rpcGrindar.shift(); // provet släpper svaren i en vald ordning
      if (n === 'zeus_agarlage') return data.agarlage ? { data: data.agarlage, error: null, status: 200 }
        : { data: null, error: data.agarlageFel || { message: 'permission denied' }, status: data.agarlageFel?.code === '404' ? 404 : 400 };
      if (n === 'zeus_driftstatus') return { data: driftstatus, error: null };
      if (n === 'zeus_projektens_lage') return { data: [], error: null };
      return { data: null, error: { message: 'inte i provet' } }; } };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {}, setAttribute() {}, classList: { add() {}, remove() {}, toggle() {} } }, documentElement: { setAttribute() {}, dataset: {} },
      createElement: () => ({ setAttribute() {}, classList: { add() {} }, style: {} }), querySelector: () => null, querySelectorAll: () => [] },
    window: { addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) }, location: { hash: '', href: 'https://kb.test/v3/' }, localStorage: { getItem: () => null, setItem() {} },
    setInterval() {}, clearInterval() {},
    // Kontrollerad klocka: timrarna körs bara när provet säger till (klocka.fram(ms)).
    setTimeout: klocka ? (f, ms) => { klocka.timrar.push({ f, ms, kvar: true }); return klocka.timrar.length; } : () => 0,
    clearTimeout: klocka ? (id) => { if (klocka.timrar[id - 1]) klocka.timrar[id - 1].kvar = false; } : () => {}, requestAnimationFrame() {}, confirm: () => false, fetch: async () => ({ ok: true, json: async () => ({ version: 'prov', rader: [] }) }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, NaN, console };
  vm.createContext(ctx);
  vm.runInContext(kod + `;this.api={meny:ritaMeny,rutt:RUTT,omrade:menyOmrade,vantar:vyVantar,menyAntal:vantarAntalHtml,satBeslut:satBeslutAntal,drift:vyZeusDrift,karta:vyKarta,
    cockpit:vyCockpit,idag:vyIdag,ckData:()=>ckData,fkHem:fkHemSammanfattning,omradeKort:(id,bas)=>ofKortFor(id,ofOmradeMeta(id),bas),omradeMatt:(id,bas)=>ofMattFor(id,ofOmradeMeta(id),bas),
    lasAgarlage,AL,cellBudgetText,prStegText,satRutt:r=>{aktuellRutt=r;}};`, ctx);
  return { api: ctx.api, nod, rpc, from: fromAnrop };
}
const tal = (re, s, vad) => { const m = re.exec(nbsp(s)); assert(m, vad + ': hittades inte'); return m[1]; };

// Ett löfte som aldrig blir klart får inte se ut som ett grönt prov: utan sista raden blir utfallet rött.
let klart = false;
process.on('exit', () => { if (!klart) { console.error('test-v3-en-sanning: FEL, provet blev inte klart (ett löfte hänger)'); process.exitCode = 1; } });
(async () => {
  const s = setup(bas());
  const { api, nod } = s;
  await api.lasAgarlage({ tvinga: true });

  // 1. Väntande beslut: menyn (Väntar på dig och Zeus), fliken, startsidan och Zeus just nu.
  api.meny(api.rutt.cockpit);
  const menyVantar = tal(/id="vantarAntal"[^>]*>([^<]*)</, api.menyAntal(), 'menyn Väntar på dig');
  api.satRutt(api.rutt.vantar); await api.vantar();
  const flik = tal(/<span class="num">([^<]*)<\/span> beslut väntar på dig/, nod('vy').innerHTML, 'fliken Väntar på dig');
  api.satRutt(api.rutt.cockpit); await api.cockpit();
  const start = nbsp(nod('vy').innerHTML);
  const startOversikt = tal(/<a href="#vantar"><i><\/i>([^<]*) behöver ditt beslut<\/a>/, start, 'startsidans översikt');
  const startRubrik = tal(/<b><span[^>]*>([^<]*)<\/span><\/b> beslut väntar/, start, 'startsidans rubrik');
  api.satRutt(api.rutt.karta); await api.karta();
  const karta = tal(/<h2>Väntar på dig · <span class="num"[^>]*>([^<]*)<\/span> beslut<\/h2>/, nod('vy').innerHTML, 'Zeus just nu');
  // Fas 2+3: startsidan är Idag. Beslut, Hälsa (felkön) och taken ur samma källa.
  api.satRutt(api.rutt.idag); await api.idag();
  const idagHtml = nbsp(nod('vy').innerHTML);
  const idag = tal(/<p class="idag-tal[^"]*"><span class="num">([^<]*)<\/span> beslut väntar på dig/, idagHtml, 'Idag, Beslut');
  // Fas 2+3: menyn har ett antal, på Idag (#vantarAntal); #beslutAntal ritas inte längre.
  const vantande = { menyVantar, flik, startOversikt, startRubrik, karta, idag };
  for (const [vy, v] of Object.entries(vantande)) assert.equal(v, String(VANTAR), 'väntande i ' + vy + ' är ' + v + ', källan säger ' + VANTAR + ' (' + JSON.stringify(vantande) + ')');

  // 2. Felkön: startsidan (FELKÖ), System, Drift (två ställen) och Zeus just nu visar count(*), aldrig listans 50.
  const ckFelko = tal(/FELKÖ <b><span[^>]*>([^<]*)<\/span><\/b>/, start, 'startsidans FELKÖ');
  const system = tal(/Fastnade uppdrag<\/span><span>([^<]*) i felkön/, api.fkHem(api.ckData()), 'System');
  api.satRutt(api.rutt.zeus); await api.drift();
  const drift = nbsp(nod('vy').innerHTML);
  const driftKort = tal(/<h2>Fastnade uppdrag · ([^<]*)<\/h2>/, drift, 'Drift, felkön');
  const driftKorthet = tal(/<b>Fastnade uppdrag<\/b><span class="chip [^"]*">([0-9?]+) väntar/, drift, 'Drift, läget i korthet');
  api.satRutt(api.rutt.karta); await api.karta();
  const kartaFelko = tal(/<b>([0-9]+) uppdrag i felkön/, nod('vy').innerHTML, 'Zeus just nu, felkön');
  const idagFelko = tal(/<b>Felkön<\/b> <span class="num">([^<]*)<\/span>/, idagHtml, 'Idag, Hälsa');
  const felko = { ckFelko, system, driftKort, driftKorthet, kartaFelko, idagFelko };
  for (const [vy, v] of Object.entries(felko)) assert.equal(v, String(FELKO), 'felkön i ' + vy + ' är ' + v + ', källan säger ' + FELKO + ' (' + JSON.stringify(felko) + ')');
  assert(drift.includes('Listan visar de 50 senaste av 90.'), 'Drift säger att listan är avkortad');

  // 3. Pulsen 1970 är "vilar eller okänd", aldrig ett datum (1 jan. 01:00).
  assert(!/1 jan\.?/.test(drift) && drift.includes('Vilar eller okänd puls'), 'pulsen 1970 skrivs inte som ett datum');

  // 4. Taken heter det de är och kommer ur källan: System, Ekonomi (kort och mått) och Zeus cellbudget.
  const fk = nbsp(api.fkHem(api.ckData()));
  assert(fk.includes('Totaltak för hela Zeus 5 000 kr') && fk.includes('Zeus egen drift 2 000 kr'), 'System visar båda taken med namn');
  assert(idagHtml.includes('Totaltak för hela Zeus 5 000 kr') && idagHtml.includes('Zeus egen drift 2 000 kr'), 'Idag visar båda taken ur källan');
  const ekBas = { celler: bas().zeus_cell_ekonomi, agarlage: bas().agarlage, ko: [], fel: [] };
  const ekKort = api.omradeKort('ekonomi', ekBas).map((k) => k.join(' | '));
  assert(!ekKort.join(' ').includes('500 kr)') && !ekKort.join(' ').includes('tak 500'), 'Ekonomi hårdkodar inget tak: ' + ekKort[0]);
  // Granskningen av #1389 (MEDEL 1): kortet tar tak, förbrukat och kvar ur källan (5000, 231,2, 4768,8), aldrig ur
  // cellraden (2500, 100).
  assert(ekKort[0].startsWith('Totaltak för hela Zeus') && ekKort[0].includes('Tak 5000 kr') && !ekKort[0].includes('2500')
    && ekKort[0].includes('Förbrukat 231.2 kr') && ekKort[0].includes('Kvar 4768.8 kr'), 'Totaltakets kort är källans, inte cellens: ' + ekKort[0]);
  const ekUtan = api.omradeKort('ekonomi', { ...ekBas, agarlage: null })[0].join(' | ');
  assert(ekUtan.includes('Tak okänt') && ekUtan.includes('Förbrukat okänt') && !ekUtan.includes('2500'), 'utan källan är totaltaket okänt: ' + ekUtan);
  assert(nbsp(api.cellBudgetText({ niva: 'zeus', budget_sek: null }, ekBas.celler)).startsWith('Delar totaltaket 5 000 kr'), 'Zeus cell delar källans totaltak, inte cellens');
  assert(fk.includes('231,2') && !/Kostnad denna månad<\/span><strong>100/.test(fk), 'System: förbrukat ur källan');
  assert(ekKort[0].startsWith('Totaltak för hela Zeus') && ekKort.some((k) => k.startsWith('Zeus egen drift') && k.includes('Budget 2000 kr (zeus_workspaces.monthly_budget_sek)')), 'Ekonomi har både totaltaket och Zeus egen drift: ' + ekKort.slice(0, 2).join(' / '));
  const ekMatt = Object.fromEntries(api.omradeMatt('ekonomi', ekBas));
  assert.equal(ekMatt.totaltak, TAK, 'Ekonomins mått totaltak är källans'); assert.equal(ekMatt['Zeus egen drift'], ZEUS, 'Ekonomins mått Zeus egen drift är källans');
  assert(!Object.hasOwn(ekMatt, 'projektbudget'), 'totaltaket kallas inte projektbudget');
  assert(nbsp(api.cellBudgetText({ niva: 'zeus', budget_sek: null }, ekBas.celler)).includes('Zeus egen drift 2 000 kr'), 'Zeus cell visar sin egen budget med namn');

  // 5. Station och Fas, ett ord per begrepp.
  assert(nbsp(api.prStegText({ project_id: P, station: 'mal', lage: 'zeus_arbetar', vem: 'zeus', vantar_pa_dig: [], motsagelser: [] })) === 'Station 5 av 5 · Mål · Fas Validering (1)', 'projektsidan: Station och Fas');
  assert(!/Steg [0-9]/.test(nod('vy').innerHTML.replace(/Steg upp/g, '')), 'Zeus just nu skriver inte "Steg N" om fas eller station');

  // 6. Menyn: Drift/Läge markerar inte Inställningar. Fas 2+3 (Tobias 2026-12-07): Inställningar är inget eget menyval
  // längre; Drift och Inställningar hör båda till Teknik och står i dess undermeny.
  assert.equal(api.omrade(api.rutt.zeus), 'teknik', 'Läge och drift hör till Teknik');
  api.meny(api.rutt.zeus);
  assert(!/href="#zeus\/installningar"[^>]*aria-current/.test(nod('meny').innerHTML + nod('sekunderMeny').innerHTML), 'Inställningar är inte markerad för Drift');
  assert(nod('sekunderMeny').innerHTML.includes('href="#zeus/installningar"'), 'Inställningar nås i Teknikens undermeny');
  assert.equal(api.omrade(api.rutt['zeus/installningar']), 'teknik', 'Inställningar hör till Teknik');

  // 7. Okänd källa (ett fel, inte en saknad funktion): allt är "?" eller "okänt", aldrig 0 eller listans längd.
  const o = setup({ ...bas(), agarlage: null, agarlageFel: { message: 'permission denied' } });
  await o.api.lasAgarlage({ tvinga: true });
  o.api.meny(o.api.rutt.cockpit); o.api.satBeslut();
  assert(o.api.menyAntal().includes('>?</span>') && o.nod('beslutAntal').textContent === '?', 'menyn säger ? utan källan');
  o.api.satRutt(o.api.rutt.cockpit); await o.api.cockpit();
  const oc = nbsp(o.nod('vy').innerHTML);
  assert(oc.includes('? behöver ditt beslut') && !/FELKÖ <b><span[^>]*>50</.test(oc), 'startsidan säger ? och visar aldrig listans längd');
  assert(nbsp(o.api.fkHem(o.api.ckData())).includes('okänt antal i felkön') && nbsp(o.api.fkHem(o.api.ckData())).includes('Totaltak för hela Zeus okänt'), 'System säger okänt');
  o.api.satRutt(o.api.rutt.zeus); await o.api.drift();
  assert(nbsp(o.nod('vy').innerHTML).includes('Fastnade uppdrag · okänt antal') && !nbsp(o.nod('vy').innerHTML).includes('Fastnade uppdrag · 50'), 'Drift säger okänt');
  // 9. Granskningen av #1389 (kommentar 7463983865): ett count som aldrig svarar hänger inte läsningen. Med kontrollerad
  // klocka: felkön blir null (inte 0) efter sin tidsgräns, sidans ägarantal behålls, AL.pagar släpps, en tvingad läsning
  // fungerar efteråt och medan en äldre hänger, och ett sent svar skriver inte över en nyare läsning.
  {
    const klocka = { timrar: [] };
    const tick = () => new Promise((ok) => setImmediate(ok));
    const flush = async () => { for (let i = 0; i < 20; i++) await tick(); };
    klocka.fram = async (ms) => { await flush(); for (const t of klocka.timrar.filter((x) => x.kvar && x.ms <= ms)) { t.kvar = false; t.f(); } await flush(); };
    const d = { ...bas(), agarlage: null, agarlageFel: { code: 'PGRST202', message: 'Could not find the function' }, felkoCount: 90, felkoHang: true };
    const h = setup(d, klocka);
    let klar = false;
    const forsta = h.api.lasAgarlage({ tvinga: true }).then((v) => { klar = true; return v; });
    await flush();
    assert.equal(klar, false, 'count hänger: läsningen väntar på sin tidsgräns');
    assert(h.api.AL.pagar, 'läsningen pågår');
    await klocka.fram(20000);
    const v1 = await forsta;
    assert(v1 && v1.reserv && v1.felko.antal === null && v1.vantar.antal === 7, 'felkön null efter tidsgränsen, ägarantalet (7) behålls: ' + JSON.stringify(v1 && v1.felko));
    assert.equal(h.api.AL.pagar, null, 'AL.pagar släpps');
    // En tvingad läsning efteråt fungerar (count svarar nu).
    d.felkoHang = false;
    const v2 = await h.api.lasAgarlage({ tvinga: true });
    assert.equal(v2.felko.antal, 90, 'tvingad läsning efteråt ger count');
    // En äldre läsning hänger, en tvingad nyare blir klar först; den äldres sena svar skriver inte över den.
    d.felkoHang = true;
    const gammal = h.api.lasAgarlage({ tvinga: true });
    await flush();
    d.felkoHang = false;
    const ny = await h.api.lasAgarlage({ tvinga: true });
    assert.equal(ny.felko.antal, 90, 'den tvingade läsningen väntar inte på den hängande');
    await klocka.fram(20000);
    await gammal;
    assert.equal(h.api.AL.data.felko.antal, 90, 'det sena svaret (felkö null) skriver inte över den nyare läsningen');
    assert.equal(h.api.AL.pagar, null, 'AL.pagar släpps också efter det sena svaret');
    // Också en RPC som aldrig svarar blir klar inom sin tidsgräns, som okänd.
    const k2 = { timrar: [] }; k2.fram = async (ms) => { await flush(); for (const t of k2.timrar.filter((x) => x.kvar && x.ms <= ms)) { t.kvar = false; t.f(); } await flush(); };
    const r = setup({ ...bas(), rpcHang: true }, k2);
    const rl = r.api.lasAgarlage({ tvinga: true });
    await k2.fram(20000);
    assert.equal(await rl, null, 'en RPC som aldrig svarar blir okänd efter sin tidsgräns');
    assert(r.api.AL.fel === 'tidsgräns' && r.api.AL.pagar === null, 'felet är tidsgräns och AL.pagar släpps');
  }

  // 10. Granskningen av d215b810: två tvingade läsningar, den första blir klar först. Den första lämnar sitt eget giltiga
  // svar (vyn visar talet, inte "?") utan att skriva AL, som den nyare äger. När alla läsningar är klara står inga
  // timrar kvar (alMedGrans städar med clearTimeout).
  {
    const klocka = { timrar: [] };
    const flush = async () => { for (let i = 0; i < 20; i++) await new Promise((ok) => setImmediate(ok)); };
    let slapp1, slapp2;
    const d = { ...bas(), rpcGrindar: [new Promise((ok) => { slapp1 = ok; }), new Promise((ok) => { slapp2 = ok; })] };
    const h = setup(d, klocka);
    h.api.satRutt(h.api.rutt.vantar);
    const vy = h.api.vantar(); // läsning 1 (tvingad)
    await flush();
    const andra = h.api.lasAgarlage({ tvinga: true }); // läsning 2 (tvingad) hinner upp läsning 1
    await flush();
    slapp1(); await vy;
    assert(h.nod('vy').innerHTML.includes('<span class="num">' + VANTAR + '</span> beslut väntar på dig'), 'den först klara läsningen visar sitt tal, inte "?": ' + h.nod('vy').innerHTML.slice(0, 200));
    assert.equal(h.api.AL.data, null, 'den överhunna läsningen skriver inte AL; den nyare äger den');
    slapp2(); const v2 = await andra;
    assert(v2 && v2.vantar.antal === VANTAR && h.api.AL.data === v2 && h.api.AL.pagar === null, 'den nyare läsningen skriver AL');
    // Ett överhunnet fel väntar på den nyare läsningen i stället för att ge null.
    let s3, s4;
    const d2 = { ...bas(), rpcGrindar: [new Promise((ok) => { s3 = ok; }), new Promise((ok) => { s4 = ok; })] };
    const h2 = setup(d2, { timrar: [] });
    const f1 = h2.api.lasAgarlage({ tvinga: true }); await flush();
    const f2 = h2.api.lasAgarlage({ tvinga: true }); await flush();
    d2.agarlage = null; s3(); await flush(); // läsning 1 får ett fel
    d2.agarlage = bas().agarlage; s4();
    const [r1, r2] = await Promise.all([f1, f2]);
    assert(r1 && r1.vantar.antal === VANTAR && r2 === r1, 'ett överhunnet fel ger den nyare läsningens svar, inte null');
    await flush();
    const kvar = klocka.timrar.filter((t) => t.kvar);
    assert.deepEqual(kvar.map((t) => t.ms), [], 'inga timrar står kvar efter klara läsningar (clearTimeout i alMedGrans)');
  }

  // 8. Reserven när 420 inte är i drift (PGRST202): felkön är count i databasen (head), väntande beslut är sidans
  // räkning märkt "räknat i sidan, 420 inte i drift", och allt annat är okänt.
  for (const fel of [{ code: 'PGRST202', message: 'Could not find the function public.zeus_agarlage without parameters' }, { code: '404', message: 'Not Found' }]) {
    const r = setup({ ...bas(), agarlage: null, agarlageFel: fel, felkoCount: 90 });
    await r.api.lasAgarlage({ tvinga: true });
    assert(r.api.AL.data && r.api.AL.data.reserv === true, 'reserven används vid ' + fel.code);
    assert(r.from.some((x) => x[0] === 'zeus_felko' && x[1] === 'id' && x[2] && x[2].count === 'exact' && x[2].head === true), 'felkön räknas med count exact och head');
    r.api.satRutt(r.api.rutt.cockpit); await r.api.cockpit();
    const rc = nbsp(r.nod('vy').innerHTML);
    assert(/FELKÖ <b><span[^>]*>90<\/span>/.test(rc), 'reserven: felkön är count(*), inte listans 50');
    assert(rc.includes('7 behöver ditt beslut · räknat i sidan, 420 inte i drift'), 'reserven: väntande räknas i sidan och märks');
    const rf = nbsp(r.api.fkHem(r.api.ckData()));
    assert(rf.includes('90 i felkön') && rf.includes('Totaltak för hela Zeus okänt') && rf.includes('Zeus egen drift okänt'), 'reserven: taken är okända');
    r.api.meny(r.api.rutt.cockpit); r.api.satBeslut();
    assert(r.nod('beslutAntal').attrs.title === '7 beslut väntar · räknat i sidan, 420 inte i drift', 'menyn märker reserven: ' + r.nod('beslutAntal').attrs.title);
    r.api.satRutt(r.api.rutt.vantar); await r.api.vantar();
    assert(nbsp(r.nod('vy').innerHTML).includes('Räknat i sidan, 420 inte i drift') && r.nod('vy').innerHTML.includes('<span class="num">7</span> beslut väntar på dig'), 'Väntar på dig märker reserven');
    const ek = r.api.omradeKort('ekonomi', { celler: bas().zeus_cell_ekonomi, agarlage: r.api.AL.data, ko: [], fel: [] })[0].join(' | ');
    assert(ek.includes('Tak okänt') && !ek.includes('2500'), 'reserven: Ekonomins totaltak är okänt');
  }
  klart = true;
  console.log('test-v3-en-sanning: ok (väntande ' + VANTAR + ', felkö ' + FELKO + ', tak ' + TAK + '/' + ZEUS + ' lika i menyn, startsidan, System, Drift, Zeus just nu, Väntar på dig och Ekonomi)');
})().catch((e) => { console.error(e); process.exit(1); });
