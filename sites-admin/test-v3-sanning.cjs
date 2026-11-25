// Kommandobryggan v3, Cockpit A (Tobias 2026-11-06): sann status och data. Prövar det delade lagret
// (36-sanning.js) och hur Hem, Ekonomi och Portfölj använder det:
//  * ett jobb räknas som pågående bara med en livssignal yngre än 10 min; utan färsk signal ingen puls;
//  * datans ålder visas, och äldre än 60 s är "Inaktuellt";
//  * en källa som inte kan läsas visar "Källa otillgänglig" med senast kända data och deras ålder;
//  * en saknad budgetrad ger loggens summa, aldrig 0; okänd logg ger okänt;
//  * arkiverade celler döljs; Hem räknar projekt, produkter i produktion och jobb var för sig;
//  * Mottaget (underlag och idéer som inte är projekt än) visas bredvid projekten;
//  * routern startar ingen ny hämtning medan en pågår och läser direkt när fliken blir synlig.
// Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const min = (m) => new Date(Date.now() - m * 60000).toISOString();
const T = min(60);
const P1 = U(1), P2 = U(2), P3 = U(3);
const prj = (id, namn, status, fas) => ({ project_id: id, namn, status, fas, arbetsyta: 'projekt', startad: T, dagar_sedan_start: 3, betalningar: 0, registreringar: 0, svar: 0, bevis_uppfyllt: false, bevis_forfallet: false, kop_sek: 0, kop_utan_bevis_max_sek: null, intakt_verifierad_sek: 0, intakt_forra_manaden_sek: 0, stoppkriterier: [] });
const cell = (niva, id, namn, manad, totalt) => ({ niva, project_id: id, namn, budget_sek: 100, forbrukat_manad_sek: manad, github_manad_sek: 0, forbrukat_totalt_sek: totalt, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -totalt, manad_start: T });
const drift = (id, status, bygg, url) => ({ project_id: id, projekt: 'x', projekt_status: status, mandat: [], budget_bygge_sek: 100, forbrukat_bygge_sek: 1, intakt_verifierad_sek: 0, godkand_at: T, bygg_status: bygg, url });
const kort = { problem: 'abc', malgrupp: 'abc', efterfragan: [{ belagg: 'abc', kalla: 'x', url: 'https://x.se' }], konkurrenter: 'abc', intaktsmodell: 'abc', kostnad: 'abc', risker: 'abc', stoppvillkor: 'abc' };
const ide = (n, titel, status, project_id = null) => ({ ide_id: U(500 + n), titel, kalla: 'tobias', status, kort, project_id, created_at: min(n), updated_at: min(n), ronder: 1 });
const ul = (n, filnamn, lage, ide_id = null) => ({ underlag_id: U(600 + n), filnamn, typ: 'md', storlek: 10, status: lage === 'ide_skapad' ? 'ide_skapad' : lage === 'ofullstandigt' ? 'ofullstandigt' : 'vantar', saknas: lage === 'ofullstandigt' ? ['malgrupp', 'kostnad'] : null, ide_id, uppdrag_status: null, lage, created_at: min(n), updated_at: min(n), utkast: null });

function bas() {
  return {
    zeus_beslutsko: [],
    board_projects: [{id:U(99),slug:'project-zeus'}],
    zeus_cell_ekonomi: [cell('projekt', P1, 'Alfa: a', 10, 20), cell('projekt', P2, 'Lärande 146 paid-canary', 0, 5), cell('projekt', P3, 'Beta: b', 1, 1),
      { ...cell('totalt', null, 'Hela Zeus', 613.541, 1104.7479), budget_sek: 2500 }],
    zeus_projekt_status: [prj(P1, 'Alfa', 'aktiv', 'Bygge'), prj(P2, 'Lärande 146 paid-canary', 'dödad', 'Avvecklat'), prj(P3, 'Beta', 'aktiv', 'Idé')],
    zeus_projekt_drift: [drift(P1, 'aktiv', 'klar', 'https://alfa.example.se'), drift(P3, 'aktiv', 'bygger', null), drift(P2, 'dödad', 'klar', 'https://gammal.example.se')],
    agent_tasks: [{ id: U(71), status: 'running', claimed_by: null, board_project_id: P1, projekt_id: null }, { id: U(72), status: 'running', claimed_by: null, board_project_id: P3, projekt_id: null }],
    agent_events: [{ task_id: U(71), created_at: min(2) }, { task_id: U(72), created_at: min(45) }],
    agent_workers: [],
    zeus_handelselogg: [], zeus_audit: [], zeus_roadmap: [],
    zeus_modell_budget_status: [{ provider: 'anthropic', model: 'x', sek_per_mtok_in: 1, sek_per_mtok_out: 1, prognos_liten_sek: null, prognos_stor_sek: null, tak_sek_manad: 1000, forbrukat_manad_sek: 567, kvar_manad_sek: 433 }],
    zeus_vaxel_log: [{ provider: 'gemini_vertex_eu', kostnad_sek: 1.5, status: 'klar', created_at: min(5) }, { provider: 'gemini_vertex_eu', kostnad_sek: '0.4188', status: 'klar', created_at: min(9) }, { provider: 'gemini_vertex_eu', kostnad_sek: 7, status: 'reserverad', created_at: min(1) }],
    zeus_kostnadsposter: [],
    zeus_ide_status: [ide(1, 'Frisörbokning', 'analys'), ide(2, 'Väntande idé', 'vantar_godkannande'), ide(3, 'Redan projekt', 'godkand', P1), ide(4, 'Avslagen', 'avslagen')],
    zeus_ide_underlag_status: [ul(5, 'kund.md', 'ofullstandigt'), ul(6, 'blev-ide.md', 'ide_skapad', U(501)), ul(7, 'trasig.pdf', 'misslyckad')],
  };
}
function setup(data, { fel = new Set() } = {}) {
  const noder = new Map(), lyssnare = {}, from = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const q = (t) => { const f = []; const k = { select() { return k; }, order() { return k; }, limit() { return k; }, range() { return k; }, not() { return k; }, or() { return k; },
    eq(c, v) { f.push((r) => r[c] === v); return k; }, neq(c, v) { f.push((r) => r[c] !== v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
    gte(c, v) { f.push((r) => Date.parse(r[c]) >= Date.parse(v)); return k; }, lt(c, v) { f.push((r) => Date.parse(r[c]) < Date.parse(v)); return k; },
    then(ok, nej) { from.push(t); if (fel.has(t)) return Promise.resolve({ data: null, error: { message: 'nekad' } }).then(ok, nej); return Promise.resolve({ data: (data[t] || []).filter((r) => f.every((fn) => fn(r))), error: null }).then(ok, nej); } }; return k; };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: q,
    rpc: async (n) => (n === 'board_ladder_status' ? { data: [{ step: 0, next_threshold: null, net_this_month: 0 }], error: null } : n === 'zeus_projekt_puls' ? { data: [], error: null } : { data: null, error: { message: 'okänt' } }) };
  const intervall = [];
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(t, fn) { (lyssnare[t] ||= []).push(fn); }, hidden: false, title: '', activeElement: null },
    window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval(fn, ms) { intervall.push([fn, ms]); }, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyHem=vyHem;this.cockpitProjekt=()=>{ckFlik="projekt";aktuellRutt={id:"cockpit"};return vyCockpit();};this.vyEkonomi=vyEkonomi;this.lasJobbLage=lasJobbLage;this.jobbText=jobbText;this.jobbAntal=jobbAntal;this.levKostnad=levKostnad;this.lasVaxelManad=lasVaxelManad;'
    + 'this.farskText=farskText;this.farskStampla=farskStampla;this.SENAST_OK=SENAST_OK;this.kallaOtillganglig=kallaOtillganglig;this.arArkiverad=arArkiverad;this.lasMottaget=lasMottaget;this.mottagetHtml=mottagetHtml;'
    + 'this.sekvNy=sekvNy;this.sekvAktuell=sekvAktuell;this.omritaAktuell=omritaAktuell;this.BYGGDA=BYGGDA;this.sattRutt=(r)=>{aktuellRutt=r;aktuellNyckel=r.id+"|";};', ctx);
  return { ctx, nod, lyssnare, from, intervall, h: () => nbsp(nod('vy').innerHTML) };
}

(async () => {
  // ---- livssignaler: bara ett färskt jobb räknas ----
  let s = setup(bas());
  const j = await s.ctx.lasJobbLage();
  assert.equal(j.fel, null);
  assert(j.farska.has(U(71)) && !j.farska.has(U(72)), 'ett steg för 2 min sedan är färskt, 45 min är det inte');
  assert(j.projekt.has(P1) && !j.projekt.has(P3), 'bara projektet med färsk signal arbetar');
  assert.equal(s.ctx.jobbText(j), '1 jobb körs · 1 utan färsk signal');
  // Köragentens puls är en signal; molnets nollställda puls (1970) är det inte.
  {
    const d = bas(); d.agent_events = []; d.agent_tasks[0].claimed_by = U(90); d.agent_tasks[1].claimed_by = U(91);
    d.agent_workers = [{ id: U(90), name: 'pc', last_seen_at: min(1) }, { id: U(91), name: 'zeus-cloud', last_seen_at: '1970-01-01T00:00:00+00:00' }];
    const j2 = await setup(d).ctx.lasJobbLage();
    assert(j2.farska.has(U(71)) && !j2.farska.has(U(72)), 'köragentens färska puls räknas, molnets nollställda inte');
  }
  // Kan uppdragen inte läsas är antalet okänt, aldrig 0. Kan signalerna inte läsas är inget färskt.
  assert.equal(s.ctx.jobbText(await setup(bas(), { fel: new Set(['agent_tasks']) }).ctx.lasJobbLage()), 'Jobb: okänt (källa otillgänglig)');
  const j3 = await setup(bas(), { fel: new Set(['agent_events']) }).ctx.lasJobbLage();
  assert(!j3.farska.size && s.ctx.jobbText(j3) === 'Jobb: okänt (2 körs enligt kön, signalerna kunde inte läsas)', 'oläsbara signaler: inget räknas som pågående');
  assert.equal(s.ctx.jobbAntal(j3), null, 'oläsbara signaler med uppdrag som körs: antalet är okänt, inte 0');
  { const d = bas(); d.agent_tasks = []; const j4 = await setup(d, { fel: new Set(['agent_events']) }).ctx.lasJobbLage(); assert.equal(s.ctx.jobbAntal(j4), 0, 'inga uppdrag körs: 0 även utan signaler');
    const j5 = await setup(d, { fel: new Set(['agent_events']) }).ctx.lasJobbLage([U(71)]); assert.equal(s.ctx.jobbAntal(j5), null, 'körningar med uppdrag men oläsbara signaler: okänt'); }
  { const sh = setup(bas(), { fel: new Set(['agent_events']) }); await sh.ctx.vyHem();
    assert(!/data-mc-tal="hem-jobb"/.test(sh.h()) && sh.h().includes('signalerna kunde inte läsas'), 'Hem: okänt antal jobb när signalerna inte kan läsas'); }

  // ---- färskhet ----
  assert.equal(s.ctx.farskText('aldrig'), 'Inaktuellt · aldrig uppdaterad');
  s.ctx.farskStampla('x', '<p>gammalt</p>');
  assert.equal(s.ctx.farskText('x'), 'uppdaterad för 0 s sedan');
  assert.equal(s.ctx.farskText('x', Date.now() + 45000), 'uppdaterad för 45 s sedan');
  assert.equal(s.ctx.farskText('x', Date.now() + 61000), 'Inaktuellt · uppdaterad för 1 min sedan', 'äldre än 60 s är inaktuellt');
  // ---- Källa otillgänglig ----
  const ko = s.ctx.kallaOtillganglig('x', new Error('zeus_cell_ekonomi: kunde inte läsas'));
  assert(ko.includes('Källa otillgänglig.') && ko.includes('zeus_cell_ekonomi: kunde inte läsas') && ko.includes('Visar senast kända data') && ko.includes('<p>gammalt</p>') && ko.includes('role="alert"'), 'senast kända data med ålder');
  assert(s.ctx.kallaOtillganglig('ny', new Error('x')).includes('inga tidigare data'), 'utan tidigare data sägs det');

  // ---- kostnad: saknad budgetrad ger loggens summa ----
  const logg = await s.ctx.lasVaxelManad();
  assert(Math.abs(logg.per.get('gemini_vertex_eu').summa - 1.9188) < 1e-9 && logg.per.get('gemini_vertex_eu').anrop === 2, 'loggens summa utan reserverade anrop');
  assert.deepEqual(JSON.parse(JSON.stringify(s.ctx.levKostnad('gemini_vertex_eu', { anthropic: 567 }, logg))), { belopp: 1.9188, kalla: 'logg', minst: false }, 'saknad budgetrad: loggens summa');
  assert.equal(s.ctx.levKostnad('anthropic', { anthropic: 567 }, logg).kalla, 'budget');
  assert.equal(s.ctx.levKostnad('gemini_vertex_eu', {}, null).belopp, null, 'okänd logg och ingen budgetrad: okänt, inte 0');
  assert.equal(s.ctx.levKostnad('deepseek', {}, logg).belopp, 0, 'inga anrop i loggen: verkligen 0');

  // ---- arkiverade ----
  assert(s.ctx.arArkiverad({ status: 'dödad' }) && s.ctx.arArkiverad({ status: 'aktiv', fas: 'Avvecklat' }) && !s.ctx.arArkiverad({ status: 'pausad', fas: 'Pausat' }));

  // ---- Hem: tre skilda tal och samma urval ----
  s = setup(bas());
  await s.ctx.vyHem();
  let h = s.h();
  assert(!h.includes('Projekt i drift') && !h.includes('projektceller'), 'inget "Projekt i drift" som räknar celler');
  assert(/data-mc-tal="hem-projekt" data-mc-varde="2"/.test(h), 'Projekt: två registrerade utan det avvecklade');
  assert(/data-mc-tal="hem-produktion" data-mc-varde="1"/.test(h), 'I produktion: bara det aktiva och publicerade');
  assert(/data-mc-tal="hem-jobb" data-mc-varde="1"/.test(h) && h.includes('1 utan färsk signal'), 'Jobb körs: bara med färsk signal');
  assert(!h.includes('Lärande 146') && h.includes('Visa arkiverade (1)'), 'den avvecklade cellen döljs som standard');
  assert(h.includes('Netto sedan start, projekt') && !h.includes('Netto i månaden'), 'Hem blandar inte perioder');
  assert(h.includes('data-farsk="hem"') && h.includes('uppdaterad för 0 s sedan'), 'Hem visar datans ålder');
  for (const fn of s.lyssnare.click || []) fn({ target: { closest: (v) => (v === 'button[data-hem-arkiv]' ? {} : null) } });
  await new Promise((r) => setImmediate(r)); await new Promise((r) => setTimeout(r, 0));
  assert(s.h().includes('Lärande 146') && s.h().includes('Dölj arkiverade (1)'), 'knappen visar de arkiverade');
  assert(/data-mc-tal="hem-projekt" data-mc-varde="3"/.test(s.h()) && s.h().includes('med arkiverade'), 'Hem: Projekt-talet följer samma urval som korten');
  assert(s.h().includes('Zeus eget arbete · i månaden'), 'Zeus eget arbete säger sin period');
  // En källa som inte kan läsas ger okänt, inte 0.
  const sx = setup(bas(), { fel: new Set(['zeus_projekt_drift', 'agent_tasks']) }); await sx.ctx.vyHem();
  assert(sx.h().includes('zeus_projekt_drift kunde inte läsas') && sx.h().includes('uppdragen kunde inte läsas') && !/data-mc-tal="hem-produktion"/.test(sx.h()), 'okända tal visas som okänt');
  // Hem: läsfel efter en lyckad läsning visar Källa otillgänglig med senast kända Hem.
  {
    const d = bas(), t = setup(d); await t.ctx.vyHem();
    d.zeus_cell_ekonomi = [{ trasig: true }];
    await t.ctx.vyHem();
    assert(t.h().includes('Källa otillgänglig.') && t.h().includes('Visar senast kända data') && t.h().includes('inaktuell-data') && t.h().includes('Alfa'), 'Hem: senast kända data under rutan');
  }

  // ---- Ekonomi: en total per period, och Källa otillgänglig ----
  {
    const d = bas(), t = setup(d); await t.ctx.vyEkonomi();
    const eh = t.h();
    assert(eh.includes('Netto · sedan start') && eh.includes('Netto sedan start</th>') && eh.includes('Förbrukat i månaden</th>') && eh.includes('Förbrukat sedan start</th>'), 'varje kolumn och mätkort har sin period');
    assert(/data-mc-tal="ek-netto" data-mc-varde="-1104\.7479"/.test(eh), 'netto överst är detsamma som totalradens');
    assert(eh.includes('Källa: zeus_cell_ekonomi'), 'sidan säger varifrån talen kommer');
    assert(eh.includes('(ur loggen)') && eh.includes('1,92 kr'), 'Vertex utan budgetrad: loggens summa i modellfördelningen');
    const t2 = setup(bas(), { fel: new Set(['zeus_cell_ekonomi']) }); await t2.ctx.vyEkonomi();
    assert(t2.h().includes('Källa otillgänglig.') && t2.h().includes('inga tidigare data'), 'Ekonomi: läsfel säger källa otillgänglig');
  }

  // ---- Mottaget ----
  {
    const m = await s.ctx.lasMottaget();
    assert.deepEqual(m.rader.map((r) => r.titel).sort(), ['Frisörbokning', 'Väntande idé', 'kund.md'], 'idéer utan projekt och underlag som inte blivit idé; inte avslagna, misslyckade eller redan projekt');
    const mh = s.ctx.mottagetHtml(m);
    assert(mh.includes('Mottaget · inte projekt än') && mh.includes('saknar malgrupp, kostnad') && mh.includes('href="#ideer"'), 'Mottaget med läge och länk');
    const medImport = bas();
    medImport.zeus_ide_status.push({ ...ide(90, 'Importerat projekt', 'godkand', P1), kalla: 'import', kort: { problem: 'Befintligt projekt', import: { repo: 'https://github.com/Carneteg/importprov' } } });
    const importer = setup(medImport), mi = await importer.ctx.lasMottaget();
    assert.deepEqual(mi.fel, [], '237-importen får inte göra Mottagets idékälla otillgänglig');
    assert.deepEqual(mi.rader.map((r) => r.titel).sort(), ['Frisörbokning', 'Väntande idé', 'kund.md'], 'importen är ett projekt; vanliga idéer och underlag finns kvar');
    // Ekonomiproven använder avsiktligt partiella loggrader. Cockpit läser hela
    // loggkontraktet; i detta idéprov finns inga anrop eller modellbudgetrader.
    medImport.zeus_vaxel_log = []; medImport.zeus_modell_budget_status = [];
    await importer.ctx.cockpitProjekt();
    assert(importer.h().includes('Frisörbokning') && !importer.h().includes('<b>Källa otillgänglig:</b> zeus_ide_status'), 'Hem visar Mottaget även när ett237-projekt har importerats');
    const trasigtKort = bas(); trasigtKort.zeus_ide_status[0].kort = { problem: 'Ofullständig vanlig idé' };
    const mt = await setup(trasigtKort).ctx.lasMottaget();
    assert(mt.fel.includes('zeus_ide_status'), 'ett riktigt fel i ett vanligt idékort blir inte dolt');
    const m2 = await setup(bas(), { fel: new Set(['zeus_ide_underlag_status']) }).ctx.lasMottaget();
    const mh2 = s.ctx.mottagetHtml(m2);
    assert(mh2.includes('Källa otillgänglig') && mh2.includes('minst 2'), 'en oläsbar källa: minst, aldrig ett exakt tal');
    const stor = bas(); stor.zeus_ide_underlag_status = Array.from({ length: 200 }, (_, i) => ul(i + 10, 'u' + i + '.md', 'ofullstandigt'));
    const m3 = await setup(stor).ctx.lasMottaget();
    assert(m3.partiell && s.ctx.mottagetHtml(m3).includes('minst 202'), 'fler rader än gränsen: talet är ett minimum');
    assert(read('v3/src/js/49-portfolj.js').includes('mottagetHtml(mottaget)') && read('v3/src/js/60-cockpit.js').includes('mottagetHtml(d.mottaget)'), 'Mottaget står i Portfölj och Cockpit');
  }

  // ---- routern: ingen överlappande hämtning, och läsning när fliken blir synlig ----
  {
    const t = setup(bas());
    let anrop = 0, klar;
    t.ctx.BYGGDA.prov = () => { anrop++; return new Promise((r) => { klar = r; }); };
    t.ctx.sattRutt({ id: 'prov', cell: false });
    const a = t.ctx.omritaAktuell(), b = t.ctx.omritaAktuell();
    assert.equal(anrop, 1, 'en omritning som pågår startar ingen ny hämtning');
    assert.strictEqual(a, b, 'samma löfte lämnas tillbaka');
    klar(); await a;
    t.ctx.omritaAktuell(); assert.equal(anrop, 2, 'efter svaret kan nästa hämtning starta');
    assert((t.lyssnare.visibilitychange || []).length >= 1, 'routern lyssnar på visibilitychange');
    const n = t.ctx.sekvNy('v'), n2 = t.ctx.sekvNy('v');
    assert(!t.ctx.sekvAktuell('v', n) && t.ctx.sekvAktuell('v', n2), 'ett äldre sekvensnummer är inaktuellt');
    // Synlig flik läser om det som är äldre än sitt intervall (09-lasrytm.js); prövas i test-v3-glesare-lasning.cjs.
    assert(read('v3/src/js/09-lasrytm.js').includes("document.addEventListener('visibilitychange',()=>{if(!document.hidden)lasTick();})"), 'synlig flik läser det som är för gammalt');
    assert(read('v3/src/js/10-rutter.js').includes("lasSlinga('vy',LASRYTM.VY_MS,()=>omritaOmMojligt())"), 'den öppna vyn läses genom läsrytmen');
  }
  // ---- källan: inga hemliga nycklar, inga nya skrivningar ----
  const src = read('v3/src/js/36-sanning.js');
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(src) && !/\.(insert|update|delete|upsert)\(|sb\.rpc\(/.test(src), 'det delade lagret läser bara');
  console.log('test-v3-sanning: ok');
})().catch((e) => { console.error('test-v3-sanning: FEL', e); process.exit(1); });
