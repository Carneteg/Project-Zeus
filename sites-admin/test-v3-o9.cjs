// Kommandobryggan v3, O9 (#496): paritet per vy mot docs/ux/mission-control/ F1–F4.
// Provet kör den byggda sidan i en vm och prövar de delar som O9 lägger till:
//  - count-up (35-mc.js) räknar från förra visade värdet, aldrig från ett påhittat, och står still vid reduced-motion;
//  - Beslutskön har en detaljlåda per kort med köns egna fält, escapade;
//  - Ekonomi: varningsglöd från EK_NARA_TAK (90 %) och rött vid taket, veckosummor ur kostnadsposterna,
//    modellfördelning per leverantör;
//  - Portfölj: en rad per projekt med fas-etikett, STÅR STILL ur pulsen, dödad dämpad och okänd budget som okänd;
//  - uttrycket ligger i skinnet (04), inte i vyerna.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>')).replace(/^import \{ createClient \} from .*$/m, '');
const skin = read('v3/src/css/04-mission-control.css');

function miljo({ rorelse = true } = {}) {
  const noder = new Map(), raf = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', addEventListener() {}, focus() {}, classList: { add() {}, remove() {}, toggle() {}, contains: () => false }, setAttribute() {}, removeAttribute() {}, querySelector: () => null, querySelectorAll: () => [] }); return noder.get(id); };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {} }, from() { const k = { select: () => k, order: () => k, limit: () => k, eq: () => k, in: () => k, gte: () => k, then: (ok) => Promise.resolve({ data: [], error: null }).then(ok) }; return k; }, rpc: async () => ({ data: null, error: null }) };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, confirm: () => false,
    setInterval() {}, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
    matchMedia: () => ({ matches: !rorelse }), requestAnimationFrame: (f) => raf.push(f), performance: { now: () => 0 } };
  vm.createContext(ctx);
  vm.runInContext(kod + ';Object.assign(this,{mcRaknaUpp,mcTalHtml,mcMat,ekCellRad,ekVeckoSummor,ekCellAndel,EK_NARA_TAK,ekMissionControl,pfProjRad,pfMissionControl,beslutDetaljHtml,'
    + 'satt:(k,v)=>{if(k==="pulsData")pulsData=v;if(k==="beslutVid")beslutVid=v;if(k==="beslutStanna")beslutStanna=v;}});', ctx);
  return { ctx, raf };
}
const el = (attrs) => ({ textContent: '', getAttribute: (k) => attrs[k] ?? null });
const rot = (els) => ({ querySelectorAll: () => els });
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');

// ---- count-up ----
{
  const { ctx, raf } = miljo();
  const a = el({ 'data-mc-tal': 'x', 'data-mc-varde': '1200', 'data-mc-fmt': 'kr' });
  ctx.mcRaknaUpp(rot([a]));
  assert.equal(raf.length, 1, 'första visningen räknar upp från 0');
  raf.shift()(600); assert(/1\s?200 kr/.test(a.textContent), 'slutar på det lästa värdet: ' + a.textContent);
  const b = el({ 'data-mc-tal': 'x', 'data-mc-varde': '1200', 'data-mc-fmt': 'kr' });
  ctx.mcRaknaUpp(rot([b]));
  assert.equal(raf.length, 0, 'samma värde igen räknas inte om');
  const c = el({ 'data-mc-tal': 'x', 'data-mc-varde': '', 'data-mc-fmt': 'kr' });
  ctx.mcRaknaUpp(rot([c]));
  assert.equal(raf.length, 0, 'ett okänt värde räknas aldrig');
  assert(ctx.mcTalHtml('k', NaN, 'kr').includes('>–<'), 'okänt visas som streck, inte 0');
}
{
  const { ctx, raf } = miljo({ rorelse: false });
  const a = el({ 'data-mc-tal': 'y', 'data-mc-varde': '7', 'data-mc-fmt': 'int' });
  ctx.mcRaknaUpp(rot([a]));
  assert.equal(raf.length, 0, 'reduced-motion: ingen animation');
  assert.equal(a.textContent, '7', 'reduced-motion: värdet sätts direkt');
}

const { ctx } = miljo();
// ---- Ekonomi ----
assert.equal(ctx.EK_NARA_TAK, 0.9, 'tröskeln för varningsglöd är dokumenterad i koden (90 %)');
assert(!/class="cellrad (nara|over)"/.test(ctx.ekCellRad('A', 0.89, '89 / 100 kr', 'projekt')), 'under 90 % ingen glöd');
assert(ctx.ekCellRad('A', 0.9, '90 / 100 kr', 'projekt').includes('class="cellrad nara"'), 'från 90 % varningsglöd');
assert(ctx.ekCellRad('A', 1.02, '102 / 100 kr', 'projekt').includes('class="cellrad over"'), 'vid taket rött');
assert(ctx.ekCellRad('<b>x</b>', null, '–', 'zeus').includes('&lt;b&gt;x'), 'cellnamn escapas');
assert.equal(ctx.ekCellAndel({ niva: 'projekt', budget_sek: 500, forbrukat_totalt_sek: 450, forbrukat_manad_sek: 10 }), 0.9, 'projekt räknas mot byggbudgeten');
assert.equal(ctx.ekCellAndel({ niva: 'zeus', budget_sek: 1000, forbrukat_totalt_sek: 9999, forbrukat_manad_sek: 250 }), 0.25, 'Zeus räknas på månaden');
assert.equal(ctx.ekCellAndel({ niva: 'zeus', budget_sek: null }), null, 'utan budget ingen andel');
{
  const nu = Date.parse('2026-11-04T12:00:00Z'), d = (dagar) => new Date(nu - dagar * 86400000).toISOString();
  const v = ctx.ekVeckoSummor([{ tid: d(1), belopp_sek: 2 }, { tid: d(2), belopp_sek: 3 }, { tid: d(8), belopp_sek: 5 }, { tid: d(200), belopp_sek: 99 }], nu);
  assert.equal(v.length, 12); assert.equal(v[11], 5, 'denna vecka'); assert.equal(v[10], 5, 'förra veckan'); assert.equal(v.reduce((s, x) => s + x, 0), 10, 'poster äldre än 12 veckor räknas inte');
}
{
  const celler = [{ niva: 'totalt', budget_sek: 2500, forbrukat_manad_sek: 1000, intakt_verifierad_sek: 0, namn: 'Hela' },
    { niva: 'projekt', project_id: U(1), namn: 'Frisör: x', budget_sek: 300, forbrukat_totalt_sek: 288, forbrukat_manad_sek: 50 },
    { niva: 'zeus', namn: 'Zeus', budget_sek: 1500, forbrukat_manad_sek: 600 }];
  const mb = { data: [{ provider: 'anthropic', tak_sek_manad: 900, forbrukat_manad_sek: 310 }, { provider: 'mistral', tak_sek_manad: 600, forbrukat_manad_sek: 120 }] };
  // 420: totaltaket och Zeus egen budget kommer ur källan (zeus_agarlage), här läst som stubbdata.
  vm.runInContext('AL.data=' + JSON.stringify(require('./fixtur-agarlage.cjs')({ tak: 2500, zeus: 1500 })) + ';AL.fel=null;AL.tid=Date.now();', ctx);
  const h = ctx.ekMissionControl(celler, mb, { data: [] });
  assert(h.includes('class="matrad"') && h.includes('Kostnad · månad') && h.includes('Netto · sedan start') && !h.includes('Netto · månad'), 'Ekonomi har mätraden, med perioden i varje etikett');
  // Cockpit A: en total per period. Toppens netto är totalradens netto_sek (sedan start), aldrig intäkt minus månadens kostnad.
  {
    const tot = { niva: 'totalt', budget_sek: 2500, forbrukat_manad_sek: 613.541, forbrukat_totalt_sek: 1104.7479, intakt_verifierad_sek: 0, netto_sek: -1104.7479, namn: 'Hela', manad_start: '2026-10-31T23:00:00+00:00' };
    const hp = ctx.ekMissionControl([tot], mb, { data: [] });
    assert(/data-mc-tal="ek-netto" data-mc-varde="-1104\.7479"/.test(hp) && !/data-mc-varde="-613\.541"/.test(hp), 'netto överst = netto sedan start (−1 104,75), inte −613,54');
    assert(hp.includes('Källa: zeus_cell_ekonomi') && hp.includes('Intäkt och netto räknas sedan start'), 'sidan säger varifrån talen kommer och vilken period');
    // En leverantör utan budgetrad visar månadens summa ur anropsloggen, aldrig 0.
    const hl = ctx.ekMissionControl([tot], mb, { data: [] }, { per: new Map([['gemini_vertex_eu', { summa: 1.9188, anrop: 52 }]]), partiell: false });
    assert(hl.includes('1,92 kr (ur loggen)') && hl.includes('summa ur zeus_vaxel_log'), 'Vertex utan budgetrad: loggens summa');
  }
  assert(/class="cellrad nara"><div class="namn" title="Frisör">/.test(h), 'Frisör nära taket glöder (288 av 300)');
  assert(/288 kr \/ 300 kr · sedan start/.test(h.replace(/[\u00a0\u202f]/g, ' ')) && /600 kr · Delar totaltaket 2 500 kr · Zeus egen drift 1 500 kr · i månaden/.test(h.replace(/[\u00a0\u202f]/g, ' ')), 'Kostnad per cell: varje rad säger sin period och Zeus delar det verkliga totaltaket');
  assert(!/600 kr \/ 1 500 kr/.test(h.replace(/[\u00a0\u202f]/g, ' ')), 'historisk Zeus-budget visas inte som aktivt celltak');
  assert(h.includes('Modellfördelning') && h.indexOf('Anthropic') < h.indexOf('Mistral'), 'modellfördelning sorterad på förbrukning');
  const fel = ctx.ekMissionControl(celler, { fel: 'nekad' }, { fel: 'nekad' });
  assert(fel.includes('Modellbudgeten kunde inte läsas') && fel.includes('veckorna är okända'), 'läsfel visas som okänt, inte 0');
}

// ---- Portfölj ----
{
  ctx.satt('pulsData', new Map([[U(2), { lage: 'star_still' }]]));
  const r = { budget_bygge_sek: 500, forbrukat_bygge_sek: 380 };
  // Etiketten är stationen ur projektens läge (308); pulspricken har fortfarande fasens färg.
  const lr = { station: 'bygg', lage: 'zeus_arbetar', vantar_pa_dig: [], motsagelser: [] };
  const bygg = ctx.pfProjRad({ id: U(1), name: 'Refraim', status: 'aktiv', phase: 'Bygge' }, r, lr);
  assert(bygg.includes('faschip bygge">Bygg<') && bygg.includes('mc-puls moln') && bygg.includes('76 procent'), 'aktivt projekt: stationsetikett, pulsprick i fasfärg och budgetstapel');
  // Utan läst läge är stationen okänd; board_projects.phase visas inte som station (Codex på #815, samma som tabellen).
  const utanLage = ctx.pfProjRad({ id: U(1), name: 'Refraim', status: 'aktiv', phase: 'Bygge' }, r, undefined);
  assert(utanLage.includes('>Station okänd<') && !utanLage.includes('>Bygge<'), 'okänt läge: station okänd, inte fasen');
  const still = ctx.pfProjRad({ id: U(2), name: 'Frisör', status: 'aktiv', phase: 'Analys' }, r);
  assert(still.includes('class="projrad stillast"') && still.includes('faschip stilla">Står still<'), 'står still ur pulsen, med text');
  const dod = ctx.pfProjRad({ id: U(3), name: 'Kain', status: 'dödad', phase: 'Bygge' }, r);
  assert(dod.includes('class="projrad dodad"') && dod.includes('mc-puls vilar') && dod.includes('Avvecklad'), 'dödad är dämpad och pulsar inte');
  const okand = ctx.pfProjRad({ id: U(4), name: '<i>x</i>', status: 'aktiv', phase: 'Bygge' }, undefined);
  assert(okand.includes('budget okänd') && okand.includes('&lt;i&gt;x'), 'utan förlopp är budgeten okänd; namnet escapas');
  ctx.satt('pulsData', null);
  const mc = ctx.pfMissionControl({ forlopp: { fel: 'x' } }, [{ id: U(1), status: 'aktiv' }], () => null);
  assert(mc.includes('pulsen kunde inte läsas') && mc.includes('förloppet kunde inte läsas'), 'okända källor sägs, inga nollor');
}

// ---- Beslutskön: detaljlådan ----
{
  ctx.satt('beslutVid', new Map([[U(9), { ja: 'Delen <b>mergas</b>', nej: 'Underkänns' }]]));
  ctx.satt('beslutStanna', new Set([U(9)]));
  const h = ctx.beslutDetaljHtml({ id: U(9), kalla: 'agarbeslut', niva: 'projekt', project_id: U(1), projekt: 'Refraim', rubrik: 'Merga <del 3>', beskrivning: 'CI grön', prioritet: 'hog', skapad_at: '2026-11-04T10:00:00Z', forfaller_at: null, belopp_sek: null, svar: 'zeus_agarbeslut_svara' });
  assert(h.includes('Merga &lt;del 3&gt;') && h.includes('Delen &lt;b&gt;mergas') && !h.includes('<b>mergas'), 'lådan escapar all data');
  assert(h.includes('Ja betyder:') && h.includes('Nej betyder:') && h.includes('Hög'), 'lådan visar vad svaret betyder och prioriteten');
  assert(h.includes('href="#projekt/' + U(1) + '/styrning"') && h.includes('stanna efter denna del'), 'länk till styrningen och stanna-förklaringen');
  assert(!/data-svar=/.test(h), 'lådan svarar inte; svaret ges på kortet');
}
const kalla49 = read('v3/src/js/49-portfolj.js');
assert(!kalla49.includes('pulsLista()+ritaPortfolj') && kalla49.split('ritaPortfolj(pfData,pulsLista(').length === 3 && /pfProjRad\(p,radFor\(p\.id\),lageFor\(p\.id\)\)\)\.join\(''\)\+'<\/div>';\n h\+=puls;/.test(kalla49), 'F4: mätrad och projektrader före pulsen');
const kalla41 = read('v3/src/js/41-beslut.js');
assert(kalla41.includes('data-beslut-detalj') && kalla41.includes('mcLadaSkal()') && kalla41.includes('class="beslut-lista"'), 'Beslutskön har kortlista, Detaljer-knapp och den delade lådan');
assert(read('v3/src/js/40-hem.js').includes('mcRaknaUpp(vy)') && read('v3/src/js/40-hem.js').includes('Svara i Beslutskön'), 'Hem räknar upp och länkar besluten till Beslutskön');

// ---- Uttrycket i skinnet, inte i vyerna ----
for (const sel of ['.matrad{', '.mat{', '.cellrad.nara .stapel>i{', '.projrad{', '.faschip.stilla{', '.spark{', '.spark i:last-child{', '.beslut-lista{'])
  assert(skin.includes(sel), 'skinnet har ' + sel);
assert(/\.cellrad\.nara \.stapel>i\{[^}]*box-shadow:0 0 8px var\(--varning\)/.test(skin), 'varningsglöden är skinnets');
assert(/\.cockpit-lada,\.mc-lada\{/.test(skin), 'detaljlådan är delad med cockpiten, ingen kopia');
for (const f of ['40-hem.js', '41-beslut.js', '42-ekonomi.js', '49-portfolj.js']) assert(!/Math\.random|setInterval\(/.test(read('v3/src/js/' + f)), f + ' simulerar inget');
console.log('test-v3-o9: ok');
