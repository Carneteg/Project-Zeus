// Kommandobryggan v3: Global → Zeus just nu (56-karta.js).
// Ritningen hålls aktuell: KARTA.migration ska vara den senaste migrationen i drift enligt STATUS.json,
// så ett kvitto som flyttar en migration till i_drift måste också uppdatera kartan. Läget läses ur
// databasen: det som väntar på ägaren först, okänt är okänt (aldrig tomt), allt escapas och cellerna
// länkar till sin cell. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 36e5).toISOString(), F = new Date(Date.now() + 864e5).toISOString();
const P = U(1);
const bas = () => ({
  zeus_beslutsko: [
    { kalla: 'agarbeslut', id: U(10), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga kvittot <b>', prioritet: 'normal', skapad_at: T, svar: 'zeus_agarbeslut_svara' },
    { kalla: 'agarbeslut', id: U(11), niva: 'projekt', project_id: P, projekt: 'Polymorphic AI Engine: patchar en graf', rubrik: 'Zeus har stannat: Del 2', prioritet: 'hog', forfaller_at: F, skapad_at: T, svar: 'zeus_agarbeslut_svara' },
  ],
  zeus_roadmap: [
    { niva: 'zeus', kolumn: 'pagar', rubrik: 'Skiva 6: Under huven', detalj: 'Versioner och export', ordning: 10, kalla: 'post' },
    { niva: 'projekt', project_id: P, kolumn: 'planerat', rubrik: 'Del 3: Fristående körare', ordning: 3, kalla: 'byggplan' },
    { niva: 'zeus', kolumn: 'byggt', rubrik: 'Skiva 5', ordning: 1, kalla: 'post' },
  ],
  zeus_audit: [{ niva: 'zeus', kontroll: 'ci_main', rubrik: 'CI på main', lage: 'fel', bevis: 'röd', kalla: 'GitHub' }],
  zeus_cell_ekonomi: [
    { niva: 'projekt', project_id: P, namn: 'Polymorphic AI Engine: patchar en graf', budget_sek: 500, forbrukat_manad_sek: 120, github_manad_sek: 1, forbrukat_totalt_sek: 125, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -125, manad_start: T },
    { niva: 'zeus', project_id: null, namn: 'Zeus', budget_sek: 2500, forbrukat_manad_sek: 300, github_manad_sek: 2, forbrukat_totalt_sek: 300, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -300, manad_start: T },
  ],
  zeus_cell_styrning: [{ project_id: P, projekt: 'Polymorphic', status: 'aktiv', fas: 'Idé', steg: 0, nasta_steg: 1, nasta_fas: 'Validering', krav_antal: 6, krav_uppfyllda: 2, grind_gron: false, kill_utlosta: [], begaran_id: null, begaran_status: null }],
  zeus_felko: [{ id: U(20), arbetsyta: 'projekt', mal: '[BYGGORDER] Del 1', forsok: 1, felko_orsak: 'x', created_at: T, felko_at: T }],
  zeus_handelselogg: [{ tid: T, niva: 'zeus', typ: 'verkstallt', rubrik: '197 i drift', detalj: 'självtest 6/6', aktor: 'claude', kalla_id: U(30) }],
  zeus_claude_instruktioner: [
    { id: U(40), request_id: U(41), kort: 'felko', rubrik: 'Felkön', text: 'Avfärda gamla <Del 1>', project_id: null, status: 'ny', svar: null, skapad_at: T, uppdaterad_at: T },
    { id: U(42), request_id: U(43), kort: 'vaxeln', rubrik: 'Växeln', text: 'Byt granskare', project_id: null, status: 'klar', svar: 'Klart, Gemini granskar nu.', skapad_at: T, uppdaterad_at: T },
  ],
});

function setup(data, felTabell = null, { confirmSvar = true, rpcSvar } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, removeAttribute() {} }); return noder.get(id); };
  const fraga = (tabell) => {
    const k = { select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; }, in() { return k; },
      then(f, r) { return Promise.resolve(tabell === felTabell ? { data: null, error: { message: 'nej' } } : { data: data[tabell] || [], error: null }).then(f, r); } };
    return k;
  };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, rpc: async (n, a) => { anrop.push([n, a]); return rpcSvar ? rpcSvar(n, a) : { data: { id: U(50), kort: a.p_kort, status: 'ny', ny: true }, error: null }; } };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, crypto: { randomUUID: () => U(99) }, fetch: async () => ({ ok: false }), URL, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyKarta=vyKarta;this.KARTA=KARTA;this.vagSteg=kartaVagSteg;this.oppna=kartaOppnaKort;this.skicka=kartaSkicka;this.BYGGDA=BYGGDA;this.RUTTER=RUTTER;', ctx);
  return { ctx, nod, anrop, fragor, h: () => nbsp(nod('vy').innerHTML), p: () => nbsp(nod('kartaPanel').innerHTML) };
}

(async () => {
  // Ritningen följer driften: senaste migrationen i i_drift.
  const status = JSON.parse(read('../supabase/migrations/STATUS.json'));
  const senaste = status.i_drift.map(Number).filter(Number.isFinite).sort((a, b) => b - a)[0];
  let s = setup(bas());
  assert.equal(Number(s.ctx.KARTA.migration), senaste,
    'KARTA.migration i v3/src/js/56-karta.js ska vara ' + senaste + ' (senaste i drift); uppdatera ritningen i samma kvitto');
  assert(/^\d{4}-\d{2}-\d{2}$/.test(s.ctx.KARTA.datum), 'kartan har ett datum');
  assert.equal(typeof s.ctx.BYGGDA.karta, 'function', 'vyn är registrerad');
  const r = s.ctx.RUTTER.find((x) => x.id === 'karta');
  assert(r && r.niva === 'global' && r.etikett === 'Zeus just nu', 'Zeus just nu ligger under Global');

  await s.ctx.vyKarta();
  let h = s.h();
  assert(h.includes('till och med migration ' + senaste), 'stämpeln visar vilken migration ritningen gäller');
  // Väntar på dig: hög prioritet först, escapat, med svarsdatum.
  assert(h.indexOf('Zeus har stannat: Del 2') < h.indexOf('Merga kvittot'), 'hög prioritet först');
  assert(h.includes('Merga kvittot &lt;b&gt;') && !h.includes('Merga kvittot <b>'), 'rubriker escapas');
  assert(h.includes('Svara senast'), 'förfallodatum visas');
  assert(h.includes('data-karta-kort="beslutsko"'), 'beslutskön är ett kort');
  // Pågår: roadmapens pagar, felkön och röd audit.
  assert(h.includes('Skiva 6: Under huven') && h.includes('1 uppdrag i felkön') && h.includes('CI på main'), 'pågår, felkö och rött');
  // Runt hörnet: planerat.
  assert(h.includes('Del 3: Fristående körare'), 'runt hörnet ur roadmapen');
  assert(!h.includes('<b>Skiva 5</b>'), 'byggt visas inte som pågående eller kommande');
  // Ritningen med cellerna ur databasen.
  for (const v of ['Du', 'Zeus · systemet', 'Molnet', 'Projektcellerna']) assert(h.includes('>' + v + '<'), 'våningen ' + v);
  assert(h.includes('data-karta-kort="cell:' + P + '"') && h.includes('<b>Polymorphic AI Engine') && h.includes('Steg 0 · Idé') && h.includes('2 av 6 krav'), 'cellen med steg och grind');
  assert(h.includes('Ett ärendes väg') && (h.match(/<li class="ja">/g) || []).length === 3, 'tre ja i ärendets väg');
  // Cellen visas där den står i ärendets väg: Polymorphic bygger (steg 0, grinden inte grön, ingen intäkt).
  assert(/<li class="har"><b>Byggorder<\/b><span>[^<]*<\/span><span class="karta-har">← Polymorphic AI Engine är här<\/span>/.test(h), 'cellen står vid Byggorder');
  assert((h.match(/class="karta-har"/g) || []).length === 1, 'bara en markering per cell');
  const vag = n => s.ctx.KARTA.vag.findIndex(v => v[0] === n);
  assert(s.ctx.vagSteg({ intakt_verifierad_sek: 0 }, { grind_gron: true }) === vag('Steg upp'), 'grön grind står vid Steg upp');
  assert(s.ctx.vagSteg({ intakt_verifierad_sek: 12 }, { grind_gron: false }) === vag('Lansering och intäkt'), 'intäkt står vid Lansering och intäkt');
  assert(s.ctx.vagSteg({ intakt_verifierad_sek: 0 }, undefined) === vag('Byggorder'), 'utan styrning står cellen vid Byggorder');
  assert(h.includes('Skyddsnäten') && h.includes('Stoppvakten'), 'skyddsnäten');
  assert(h.includes('197 i drift'), 'senast hänt ur händelseloggen');

  // Korten är klickbara och har en nyckel; öppna instruktioner syns på kortet.
  assert(h.includes('data-karta-kort="felko"') && h.includes('data-karta-kort="vaxeln"') && h.includes('data-karta-kort="cell:' + P + '"') && h.includes('data-karta-kort="beslut:' + U(11) + '"'), 'korten har nycklar');
  assert(/data-karta-kort="felko"[^>]*data-till-claude="1"/.test(h) && h.includes('1 till Claude'), 'en öppen instruktion syns på kortet');
  assert(h.includes('Avfärda gamla &lt;Del 1&gt;') && h.includes('Claude: Klart, Gemini granskar nu.'), 'listan Till Claude med svar, escapat');
  // Panelen: läget, administrera och Säg till Claude.
  s.ctx.oppna('cell:' + P);
  let p = s.p();
  assert(p.includes('href="#projekt/' + P + '/styrning"') && p.includes('href="#projekt/' + P + '/arbetsrum"') && p.includes('Säg till Claude') && p.includes('id="kartaText"'), 'cellens panel leder till Styrning och Arbetsrum');
  s.ctx.oppna('felko');
  p = s.p();
  assert(p.includes('href="#zeus"') && p.includes('Tidigare om det här kortet') && p.includes('Avfärda gamla &lt;Del 1&gt;'), 'felköns panel med tidigare instruktioner');
  // Skicka: bekräftelse, args enligt kontraktet, och svaret prövas.
  s.nod('kartaText').value = 'Avfärda gamla Del 1 och kör om Del 2';
  await s.ctx.skicka();
  assert.equal(s.fragor.length, 1, 'skickandet bekräftas');
  assert.deepEqual(s.anrop[0], ['zeus_claude_instruktion_skapa', { p_kort: 'felko', p_rubrik: '1 uppdrag i felkön', p_text: 'Avfärda gamla Del 1 och kör om Del 2', p_request_id: U(99) }]);
  s.ctx.oppna('cell:' + P); s.nod('kartaText').value = 'Kör del 3 direkt';
  await s.ctx.skicka();
  assert.equal(s.anrop[1][1].p_project_id, P, 'en cells instruktion bär projektet');
  // Nej i bekräftelsen skickar inget; för kort text skickas inte.
  s = setup(bas(), null, { confirmSvar: false }); await s.ctx.vyKarta(); s.ctx.oppna('vaxeln');
  s.nod('kartaText').value = 'Byt modell'; await s.ctx.skicka();
  assert.equal(s.anrop.length, 0, 'nej skickar inget');
  s.nod('kartaText').value = 'x'; await s.ctx.skicka();
  assert(s.p().includes('minst tre tecken') && s.anrop.length === 0, 'för kort text');
  // Ett svar som inte följer kontraktet låser fältet.
  s = setup(bas(), null, { rpcSvar: () => ({ data: { fel: 1 }, error: null }) }); await s.ctx.vyKarta(); s.ctx.oppna('vaxeln');
  s.nod('kartaText').value = 'Byt modell'; await s.ctx.skicka();
  p = s.p();
  assert(p.includes('gick inte att bekräfta') && /<textarea[^>]*disabled/.test(p) && /data-karta-skicka disabled/.test(p), 'obekräftat svar låser');
  s.nod('kartaText').value = 'Igen'; await s.ctx.skicka();
  assert.equal(s.anrop.length, 1, 'låst fält skickar inte igen');

  // Tom databas: inget väntar, inget påhittat.
  s = setup({ zeus_beslutsko: [], zeus_roadmap: [], zeus_audit: [], zeus_cell_ekonomi: [], zeus_cell_styrning: [], zeus_felko: [], zeus_handelselogg: [], zeus_claude_instruktioner: [] });
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Inget väntar på dig just nu') && h.includes('Inget pågår i roadmapen') && !h.includes('uppdrag i felkön'), 'tomt läge');

  // En källa som inte kan läsas är okänd, inte tom, och resten ritas ändå.
  s = setup(bas(), 'zeus_beslutsko');
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Okänt') && h.includes('Beslutskön') && !h.includes('Inget väntar på dig'), 'kön som inte kan läsas är okänd');
  assert(h.includes('Skiva 6: Under huven'), 'resten ritas');
  s = setup(bas(), 'zeus_cell_ekonomi');
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Cellerna kunde inte läsas'), 'cellerna som inte kan läsas sägs ut');

  // Inga skrivningar och ingen hemlig nyckel.
  const src = read('v3/src/js/56-karta.js');
  assert(!/\.insert\(|\.update\(|\.delete\(|service_role/.test(src) && (src.match(/sb\.rpc\(/g) || []).length === 1 && src.includes("sb.rpc('zeus_claude_instruktion_skapa'"), 'vyn läser och skriver bara instruktioner till Claude');
  console.log('test-v3-karta: ok');
})().catch((e) => { console.error(e); process.exit(1); });
