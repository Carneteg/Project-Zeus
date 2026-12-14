// Kommandobryggan v3: Global → Zeus just nu (56-karta.js).
// Ritningen hålls aktuell: KARTA.migration ska vara den senaste migrationen i drift enligt STATUS.json,
// så ett kvitto som flyttar en migration till i_drift måste också uppdatera kartan. Läget läses ur
// databasen: det som väntar på ägaren först, okänt är okänt (aldrig tomt), allt escapas och cellerna
// länkar till sin cell. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const agarlage = require('./fixtur-agarlage.cjs');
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
  // Projektens läge (308): det som väntar på dig per cell, samma rad som Arbetsrum och Portfölj.
  lage: [{ project_id: P, projekt: 'Polymorphic AI Engine', station: 'bygg', lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på: Zeus har stannat: Del 2', varfor: null, sedan: T,
    vantar_pa_dig: [{ kalla: 'agarbeslut', id: U(11), rubrik: 'Zeus har stannat: Del 2', skapad_at: T }], antal_vantar: 1, motsagelser: [] }],
  zeus_audit: [{ niva: 'zeus', kontroll: 'ci_main', rubrik: 'CI på main', lage: 'fel', bevis: 'röd', kalla: 'GitHub' }],
  board_projects: [{id:U(99),slug:'project-zeus'}],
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

function setup(data, felTabell = null, { confirmSvar = true, rpcSvar, vanta } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, removeAttribute() {} }); return noder.get(id); };
  const fraga = (tabell) => {
    const k = { select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; }, in() { return k; },
      // vanta(tabell) kan hålla kvar en läsning: { vent: löfte, bild: data som läsningen ger när löftet släpps }.
      then(f, r) { const g = vanta ? vanta(tabell) : null, bild = g ? g.bild : data[tabell] || [];
        return Promise.resolve(g && g.vent).then(() => (tabell === felTabell ? { data: null, error: { message: 'nej' } } : { data: bild, error: null })).then(f, r); } };
    return k;
  };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, rpc: async (n, a) => {
    // Läsningen av projektens läge (308) räknas inte som ett anrop från vyn; utan data.lage är 308 inte i drift.
    if (n === 'zeus_projektens_lage') return data.lage ? { data: data.lage, error: null } : { data: null, error: { code: 'PGRST202', message: 'Could not find the function' } };
    // 420: källan för antalen (felkön som count(*), väntande beslut och stationerna). data.agarlage null: inte i drift.
    if (n === 'zeus_agarlage') return data.agarlage === null ? { data: null, error: { code: 'PGRST202', message: 'Could not find the function' } }
      : { data: data.agarlage || agarlage({ felko: (data.zeus_felko || []).length }), error: null };
    anrop.push([n, a]); return rpcSvar ? rpcSvar(n, a) : { data: { id: U(50), kort: a.p_kort, status: 'ny', ny: true }, error: null }; } };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, crypto: { randomUUID: () => U(99) }, fetch: async () => ({ ok: false }), URL, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyKarta=vyKarta;this.KARTA=KARTA;this.vagSteg=kartaVagSteg;this.oppna=kartaOppnaKort;this.skicka=kartaSkicka;this.BYGGDA=BYGGDA;this.RUTTER=RUTTER;this.hantRader=hantRader;this.hantTabell=hantTabell;this.svara=kartaSvara;this.rutt=(id)=>{aktuellRutt=id?{id}:null;};this.kort=(k,o)=>{kartaKort[k]=o;};', ctx);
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
  const kvalitetslage = vm.runInContext("kartaKortLage(KARTA.nat.find(x=>x.k==='tva-nycklar'), {audit:{data:[{kontroll:'nycklar',lage:'ok',bevis:'nycklar fungerar'}]}}).lage", s.ctx);
  assert.equal(kvalitetslage.niva, 'info', 'friska nycklar är inget bevis för verifierad kvalitet');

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
  assert(h.includes('data-karta-kort="cell:' + P + '"') && h.includes('<b>Polymorphic AI Engine') && h.includes('Fas Idé (0)') && !h.includes('Steg 0') && h.includes('2 av 6 krav'), 'cellen med fas (inte "steg") och grind');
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
  assert(/data-karta-kort="felko"[^>]*data-till-claude="1"/.test(h) && h.includes('1 till Codex'), 'en öppen instruktion syns på kortet');
  assert(h.includes('Avfärda gamla &lt;Del 1&gt;') && h.includes('Svar: Klart, Gemini granskar nu.'), 'listan Till Codex med svar, escapat');
  // Panelen: läget, administrera och Säg till Codex.
  s.ctx.oppna('cell:' + P);
  let p = s.p();
  assert(p.includes('href="#projekt/' + P + '/styrning"') && p.includes('href="#projekt/' + P + '/arbetsrum"') && p.includes('Säg till Codex') && p.includes('id="kartaText"'), 'cellens panel leder till Styrning och Arbetsrum');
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

  // Panelen har fasta sektioner i ordning: Läge, vad kortet är, (vad är fel), Det här kan du göra, Säg till Codex.
  const ordning = (p, delar) => { let i = -1; for (const d of delar) { const j = p.indexOf(d); assert(j > i, d + ' i ordning'); i = j; } };
  const KLAUDE = 'Skriv om du vill att Codex gör något annat. Instruktionen sparas i samordnarens kö. Svarstiden är inte verifierad. Granskning och ordinarie mandat gäller.';
  const lagen = (d) => { const t = setup(d); return t.ctx.vyKarta().then(() => t); };
  const audit = (kontroll, rubrik, bevis, lage = 'fel', pid = null) => ({ niva: pid ? 'projekt' : 'zeus', project_id: pid, kontroll, rubrik, lage, bevis, kalla: 'x' });
  {
    const d = bas();
    d.zeus_audit.push(audit('stabil_drift', 'Stabil drift', '0 av 3 senaste dygnen stabila · senast rött: exekveraren, växeln, felkön'),
      audit('nycklar', 'Nycklar och leverantörer', '4 av 7 aktiva fungerar · 3 med fel nyckel'),
      audit('molnet', 'Molnkörningar senaste dygnet', '2 klara, 16 misslyckade'),
      audit('senaste_bygge', 'Senaste bygge och granskning', 'Del 2 underkänd: <script>x</script>', 'fel', P));
    s = await lagen(d); h = s.h();
    // Rött: vad som är fel och nästa steg i klartext, ur auditradens bevis.
    s.ctx.oppna('audit:stabil_drift'); p = s.p();
    ordning(p, ['data-karta-lage="fel"', '>Läge<', 'Vad är fel', 'Driften är inte stabil: 0 av 3 senaste dygnen stabila · senast rött: exekveraren, växeln, felkön.', 'Nästa steg:', 'Det här kan du göra', 'href="#zeus">Öppna Läge och drift →', 'Säg till Codex', KLAUDE]);
    assert(!p.includes('Röd i audit.'), 'inte bara "Röd i audit"');
    s.ctx.oppna('vaxeln'); p = s.p();
    assert(p.includes('data-karta-lage="fel"') && p.includes('3 med fel nyckel') && p.includes('byt nyckeln') && p.includes('href="#zeus/vaxeln"'), 'Växeln är röd med fel nyckel och leder till nycklarna');
    s.ctx.oppna('cloud-run'); p = s.p();
    assert(p.includes('16 misslyckade') && p.includes('Nästa steg:') && p.includes('Mer än hälften misslyckades'), 'molnkörningarna förklaras');
    s.ctx.oppna('cell:' + P); p = s.p();
    assert(p.includes('data-karta-lage="fel"') && p.includes('Del 2 underkänd: &lt;script&gt;') && !p.includes('<script>x'), 'cellens röda bygge, escapat');
    assert(p.includes('Svara i beslutskön (1 väntar)') && p.includes('href="#projekt/' + P + '/arbetsrum"'), 'cellen leder till beslutskön och Arbetsrum');
    // Gult: väntar på dig, med antalet ur kön.
    s.ctx.oppna('beslutsko'); p = s.p();
    ordning(p, ['data-karta-lage="vantar"', 'Väntar på dig', '2 frågor väntar på ditt svar', 'Det här kan du göra', 'Öppna beslutskön (2 väntar) →', 'Säg till Codex']);
    // Felkön är röd med nästa steg, och åtgärden visar antalet.
    s.ctx.oppna('uppdrag'); p = s.p();
    assert(p.includes('data-karta-lage="fel"') && p.includes('Visa felkön (1 fastnade)') && p.includes('Stoppvakten frågar dig'), 'felkön: fel, nästa steg och antal');
    // Kommandobryggan: vad kortet är och vad man kan göra.
    s.ctx.oppna('bryggan'); p = s.p();
    ordning(p, ['data-karta-lage="ok"', 'Alla källor gick att läsa', 'Den här sidan.', 'Det här kan du göra', 'Öppna beslutskön (2 väntar)', 'href="#hem"', 'Säg till Codex']);
    assert(/placeholder="Till exempel: Visa kostnaden per cell[^"]*"/.test(p), 'exempeltexten passar kortet');
    // Ett kort utan åtgärder säger det.
    s.ctx.kort('x', { rubrik: 'X <i>', text: '', lage: { niva: 'ok', text: 'Grönt.' }, atgarder: [] }); s.ctx.oppna('x'); p = s.p();
    assert(p.includes('Inget behöver göras nu.') && p.includes('X &lt;i&gt;') && !p.includes('X <i>'), 'inga åtgärder: Inget behöver göras nu, escapat');
  }
  // Grönt när inget väntar; okänt när källan inte kan läsas.
  s = await lagen({ ...bas(), zeus_beslutsko: [], zeus_felko: [] });
  s.ctx.oppna('beslutsko'); assert(s.p().includes('data-karta-lage="ok"') && s.p().includes('Inget väntar på ditt svar.') && !s.p().includes('(0 väntar)'), 'grönt utan kö');
  s.ctx.oppna('uppdrag'); assert(s.p().includes('data-karta-lage="ok"') && !s.p().includes('Vad är fel'), 'grön felkö har ingen felsektion');
  // 420: antalet är källans count(*). Okänd källa ger okänt; en oläsbar lista med känt antal är inte grön.
  s = setup({ ...bas(), agarlage: null }); await s.ctx.vyKarta();
  s.ctx.oppna('uppdrag'); assert(s.p().includes('data-karta-lage="okand"') && s.p().includes('Okänt'), 'okänd källa ger okänd felkö, inte grön');
  s = setup(bas(), 'zeus_felko'); await s.ctx.vyKarta();
  s.ctx.oppna('uppdrag'); assert(s.p().includes('data-karta-lage="fel"') && s.p().includes('1 uppdrag har fastnat') && s.p().includes('Listan kunde inte läsas'), 'oläsbar felkölista med känt antal är inte grön');
  s.ctx.oppna('bryggan'); assert(s.p().includes('data-karta-lage="fel"') && s.p().includes('felkön') && s.p().includes('okänt, inte tomt'), 'bryggan säger vilken källa som inte kunde läsas');

  // Senast hänt: prefix bort, dubbletter ihop, svenska ord, korta tider och escaping.
  {
    const t1 = '2026-11-03T04:45:10Z', t2 = '2026-11-03T04:45:50Z', t3 = '2026-11-03T03:00:00Z';
    const rader = s.ctx.hantRader([
      { tid: t1, niva: 'projekt', typ: 'beslut', rubrik: '[BYGGORDER 1414d1d3-aaaa-4bbb-8ccc-000000000001] Del 1: Skelett', detalj: 'Svar: ja', aktor: 'agaren', kalla_id: U(1) },
      { tid: t2, niva: 'projekt', typ: 'verkstallt', rubrik: '[BYGGORDER 1414d1d3-aaaa-4bbb-8ccc-000000000001] Del 1: Skelett', detalj: 'misslyckad · bygge_fel i steg 2', aktor: 'zeus', kalla_id: U(2) },
      { tid: t3, niva: 'zeus', typ: 'verkstallt', rubrik: '197 <i>i drift</i>', detalj: 'verkstalld · självtest 6/6', aktor: 'claude', kalla_id: U(3) },
      { tid: t3, niva: 'zeus', typ: 'molnkorning', rubrik: 'Molnkörning 42', detalj: 'misslyckad · start_uteblev', aktor: 'molnet', kalla_id: U(4) },
    ]);
    assert.equal(rader.length, 3, 'samma rubrik och minut slås ihop');
    assert.equal(rader[0].vad, 'Del 1: Skelett', 'BYGGORDER-prefixet tas bort');
    assert(rader[0].bricka === 'Misslyckad' && rader[0].forklaring === 'byggfel i steg 2', 'det viktigaste utfallet behålls, på svenska');
    assert(rader[1].bricka === 'Verkställd' && rader[2].forklaring === 'starten uteblev', 'verkställd och översatt orsak');
    const tab = nbsp(s.ctx.hantTabell(rader));
    assert(/role="columnheader">Tid<.*role="columnheader">Vad<.*role="columnheader">Utfall</.test(tab), 'fasta kolumner Tid, Vad, Utfall');
    assert(tab.includes('>3 nov 05:45<'), 'kort tid: ' + /hant-tid" role="cell">([^<]*)/.exec(tab)[1]);
    assert(tab.includes('197 &lt;i&gt;i drift&lt;/i&gt;') && !tab.includes('<i>i drift'), 'rubriken escapas');
    assert(!tab.includes('bygge_fel') && !tab.includes('[BYGGORDER'), 'inga tekniska ord eller prefix');
    assert((tab.match(/class="hant-rad"/g) || []).length === 3, 'en rad per händelse');
  }

  // Byggordrarna: vem som bygger och granskar på en del i planen, och Senaste bygge ur den godkända planen.
  {
    const T2 = new Date(Date.now() - 72e5).toISOString();
    const order = (id, plan, del, status, x = {}) => ({ id: U(id), plan_id: U(plan), project_id: P, del_nr: del, status, kostnad_sek: null, utfall: null,
      bygg_leverantor: null, bygg_modell: null, granskare_leverantor: null, granskare_modell: null, created_at: T2, uppdaterad_at: T2, ...x });
    const d = bas();
    d.zeus_byggplaner = [{ id: U(60), project_id: P, version: 4, status: 'ersatt' }, { id: U(61), project_id: P, version: 5, status: 'godkand' }];
    d.zeus_byggorder = [
      // Den gamla stoppade ordern ur den ersatta planen är senast ändrad, men ska inte visas.
      order(70, 60, 1, 'stoppad', { utfall: 'Planen ersattes av version 5', uppdaterad_at: T, bygg_leverantor: 'anthropic', bygg_modell: 'claude-gammal-1' }),
      order(71, 61, 1, 'granskas', { kostnad_sek: 6.19, bygg_leverantor: 'anthropic', bygg_modell: 'claude-sonnet-9', granskare_leverantor: 'gemini_vertex_eu', granskare_modell: 'gemini-9-pro' }),
      order(72, 61, 3, 'planerad'),
    ];
    d.zeus_roadmap.push({ niva: 'projekt', project_id: P, kolumn: 'pagar', rubrik: 'Del 1: Skelett', detalj: 'Granskas · 6.19 kr', ref: 'plan v5', ordning: 1, kalla: 'byggplan' });
    d.zeus_audit.push(audit('senaste_bygge', 'Senaste bygge och granskning', 'Del 1 stoppad: Planen ersattes av version 5', 'fel', P));
    s = await lagen(d); h = s.h();
    const modeller = 'byggare Claude Sonnet 9 (Anthropic) · granskare Gemini 9 Pro (Vertex EU)';
    assert(h.includes('Granskas · 6.19 kr · ' + modeller), 'en order som granskas visar byggare och granskare på kortet');
    assert(/<b>Del 3: Fristående körare<\/b>(?!<span class="dampad">[^<]*byggare)/.test(h) && !/Del 3: Fristående körare<\/b><span[^>]*>[^<]*(byggare|granskare)/.test(h), 'en planerad order utan vald modell visar ingen modell');
    assert(!h.includes('Planen ersattes') && !h.includes('Gammal'), 'den ersatta planens stoppade order visas inte');
    s.ctx.oppna('roadmap:del-1:-skelett'); p = s.p();
    assert(p.includes(modeller) && p.includes('plan v5'), 'panelen visar samma rader');
    s.ctx.oppna('byggplan'); p = s.p();
    assert(p.includes('data-karta-lage="info"') && p.includes('Del 1 granskas · ' + modeller) && !p.includes('stoppad'), 'Senaste bygge visar den godkända planens order, som info medan den granskas');
    // En godkänd order i den godkända planen är grön.
    { const g = { ...d, zeus_byggorder: d.zeus_byggorder.map((o) => o.id === U(71) ? { ...o, status: 'godkand', utfall: 'Klar' } : o) };
      const t = await lagen(g); t.ctx.oppna('byggplan');
      assert(t.p().includes('data-karta-lage="ok"') && t.p().includes('Del 1 godkänd: Klar'), 'godkänd order är grön'); }
    s.ctx.oppna('cell:' + P); p = s.p();
    assert(!p.includes('Planen ersattes') && !p.includes('data-karta-lage="fel"'), 'cellen är inte röd av den ersatta planen');
    // Utan godkänd plan: senast ändrade ordern som inte hör till en ersatt plan. Okänd leverantör visas rått, escapat.
    d.zeus_byggplaner = [{ id: U(60), project_id: P, version: 4, status: 'ersatt' }, { id: U(61), project_id: P, version: 5, status: 'forslag' }];
    d.zeus_byggorder[1] = order(71, 61, 1, 'underkand', { utfall: 'Testerna <b>röda</b>', granskare_leverantor: '<i>lev' });
    s = await lagen(d); h = s.h();
    assert(h.includes('Del 1 underkänd: Testerna &lt;b&gt;röda&lt;/b&gt; · granskare &lt;i&gt;lev') && !h.includes('<i>lev') && !h.includes('Planen ersattes'), 'senaste icke ersatta ordern, escapat');
    // Bara ersatta planer: den stoppade auditraden blir info, inte röd.
    { const e = { ...d, zeus_byggplaner: [{ id: U(60), project_id: P, version: 4, status: 'ersatt' }, { id: U(61), project_id: P, version: 5, status: 'ersatt' }] };
      const t = await lagen(e); t.ctx.oppna('byggplan');
      assert(t.p().includes('data-karta-lage="info"') && t.p().includes('Ingen aktuell byggorder') && !t.p().includes('data-karta-lage="fel"'), 'bara ersatta planer ger ingen röd rad'); }
    // 418: en spärrad plan bygger inget. Dess order är aldrig aktuell, som en ersatt plans; okänd status räknas inte heller.
    { const sp = (st) => ({ ...d, zeus_byggplaner: [{ id: U(60), project_id: P, version: 4, status: st }], zeus_byggorder: [order(70, 60, 1, 'stoppad', { utfall: 'Planen spärrades', uppdaterad_at: T })] });
      const t = await lagen(sp('sparrad'));
      const senaste = (st) => vm.runInContext('kartaSenasteOrder(' + JSON.stringify(P) + ',{data:' + JSON.stringify({ planStatus: { [U(60)]: st }, galler: {}, ordrar: [order(70, 60, 1, 'stoppad')] }) + '})', t.ctx);
      assert(senaste('sparrad') === null, 'enda ordern hör till en spärrad plan: ingen aktuell order');
      assert(senaste('okand_status') === null && senaste(null) === null && senaste('ersatt') === null, 'okänd status och ersatt plan är fortsatt inte aktuella');
      assert(['godkand', 'forslag', 'klar', 'avslagen'].every((st) => senaste(st)?.id === U(70)), 'godkänd, föreslagen, klar och avslagen plan oförändrade');
      t.ctx.oppna('byggplan');
      assert(t.p().includes('data-karta-lage="info"') && t.p().includes('planen är spärrad av ägaren') && !t.p().includes('data-karta-lage="fel"') && !t.h().includes('Planen spärrades'), 'spärrad plan: ingen aktuell order, inget rött');
      // Spärrad gammal plan och en godkänd ny: den godkända planens order är aktuell även om den spärrade ändrats senare.
      const m = { ...d, zeus_byggplaner: [{ id: U(60), project_id: P, version: 4, status: 'sparrad' }, { id: U(61), project_id: P, version: 5, status: 'forslag' }],
        zeus_byggorder: [order(70, 60, 1, 'stoppad', { utfall: 'Planen spärrades', uppdaterad_at: T }), order(71, 61, 1, 'underkand', { utfall: 'Nya planens order' })] };
      const u = await lagen(m); u.ctx.oppna('byggplan');
      assert(u.p().includes('Nya planens order') && !u.p().includes('Planen spärrades'), 'blandad historik: nya planens order, inte den spärrade'); }
    // Första ordern granskas och auditen har ingen rad än: Senaste bygge visar ordern som info.
    { const f = { ...d, zeus_audit: d.zeus_audit.filter((a) => a.kontroll !== 'senaste_bygge'),
        zeus_byggplaner: [{ id: U(61), project_id: P, version: 5, status: 'godkand' }], zeus_byggorder: [order(71, 61, 1, 'granskas')] };
      const t = await lagen(f); t.ctx.oppna('byggplan');
      assert(t.p().includes('data-karta-lage="info"') && t.p().includes('Del 1 granskas'), 'första ordern visas innan auditen har en rad'); }
    // Leverantörens namn ur databasen behåller vilken Gemini-väg det är.
    { vm.runInContext("ckLevRader=new Map([['gemini_vertex_eu',{namn:'Google Gemini (Vertex AI, EU)'}],['gemini_aistudio',{namn:'Google Gemini (AI Studio)'}]]);this.levN=kartaLevNamn;", s.ctx);
      const v = s.ctx.levN('gemini_vertex_eu', 'Gemini 9 Pro'), a = s.ctx.levN('gemini_aistudio', 'Gemini 9 Pro');
      vm.runInContext('ckLevRader=new Map();', s.ctx);
      assert(v === 'Vertex AI, EU' && a === 'AI Studio', 'Vertex EU och AI Studio skiljs åt: ' + v + ' / ' + a); }
    // Byggordrarna som inte kan läsas: auditraden står kvar som den är och källan sägs ut.
    s = setup(d, 'zeus_byggorder'); await s.ctx.vyKarta();
    s.ctx.oppna('bryggan'); assert(s.p().includes('byggordrarna') && s.h().includes('Planen ersattes'), 'oläsbara byggordrar ändrar inget och sägs ut');
  }

  // Tom databas: inget väntar, inget påhittat.
  // Projektens läge (308) är läst och tomt; utan läget är det som väntar okänt, aldrig "inget väntar" (Codex på #815).
  const tom = { board_projects:[{id:U(99),slug:'project-zeus'}], zeus_beslutsko: [], zeus_roadmap: [], zeus_audit: [], zeus_cell_ekonomi: [], zeus_cell_styrning: [], zeus_felko: [], zeus_handelselogg: [], zeus_claude_instruktioner: [], lage: [] };
  s = setup(tom);
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Inget väntar på dig just nu') && h.includes('Inget pågår i roadmapen') && !h.includes('uppdrag i felkön'), 'tomt läge');
  s = setup({ ...tom, lage: undefined }); await s.ctx.vyKarta(); h = s.h();
  assert(!h.includes('Inget väntar på dig just nu') && h.includes('<b>Projektens läge</b>'), 'okänt läge: rutan säger okänt, inte att inget väntar');

  // En källa som inte kan läsas är okänd, inte tom, och resten ritas ändå.
  s = setup(bas(), 'zeus_beslutsko');
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Okänt') && h.includes('Beslutskön') && !h.includes('Inget väntar på dig'), 'kön som inte kan läsas är okänd');
  assert(h.includes('Skiva 6: Under huven'), 'resten ritas');
  s = setup(bas(), 'zeus_cell_ekonomi');
  await s.ctx.vyKarta(); h = s.h();
  assert(h.includes('Cellerna kunde inte läsas'), 'cellerna som inte kan läsas sägs ut');

  // Ja och Nej på frågor som väntar (56b-karta-svar.js, Tobias 2026-11-05): samma svar som i Beslutskön.
  {
    const med = (extra = {}) => { const d = bas();
      d.zeus_agarbeslut = [{ id: U(10), typ: 'merge_pr', status: 'vantar', project_id: null, vid_ja: 'Kvittot <mergas>', vid_nej: 'Inget mergas', fragat_av: 'claude' },
        { id: U(11), typ: 'ovrigt', status: 'vantar', project_id: P, vid_ja: 'Del 2 körs om', vid_nej: 'Del 2 stannar', fragat_av: 'stoppvakt' }];
      d.zeus_beslutsko[1].beskrivning = 'Del 1 väntar på ditt ja till tiden. ' + 'x'.repeat(200);
      d.zeus_beslutsko[0].belopp_sek = 250;
      return Object.assign(d, extra); };
    // Raden har inga knappar (raden öppnar panelen); den säger att svaret ges där, bara för ägarbeslut som väntar.
    let d = med(); d.zeus_beslutsko.push({ kalla: 'styrelse', id: U(12), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Styrelsen frågar', prioritet: 'normal', skapad_at: T, svar: 'board_requests' });
    s = setup(d); await s.ctx.vyKarta(); h = s.h();
    assert(!h.includes('data-karta-ja') && !/<li[^>]*role="button"[^>]*>(?:(?!<\/li>).)*<button/s.test(h), 'inga Ja/Nej och inga knappar i raderna');
    assert.equal((h.match(/Öppna för att svara Ja eller Nej\./g) || []).length, 2, 'två ägarbeslut säger hur man svarar');
    assert(h.includes('data-karta-svar-rad="' + U(11) + '"') && h.includes('data-karta-svar-rad="' + U(10) + '"') && !h.includes('data-karta-svar-rad="' + U(12) + '"'), 'inte styrelsen, felkön eller rött i audit');
    assert(h.includes('Del 1 väntar på ditt ja till tiden.') && h.includes('x'.repeat(100) + '…') && !h.includes('x'.repeat(141)), 'förklaringen kort på kortet');
    for (const k of ['felko', 'audit:ci_main', 'beslutsko', 'beslut:' + U(12), 'cell:' + P]) {
      s.ctx.oppna(k); p = s.p();
      assert(!p.includes('data-karta-ja') && !p.includes('svarar inte på frågan'), k + ': inga knappar och ingen hänvisning');
    }
    s.ctx.oppna('beslut:' + U(10)); p = s.p();
    ordning(p, ['data-karta-lage="vantar"', 'Ja betyder:', 'Kvittot &lt;mergas&gt;', 'Nej betyder:', 'Inget mergas', 'Belopp: <span class="num">', 'data-karta-ja="ja"', 'data-karta-ja="nej"', 'Det här kan du göra', 'Säg till Codex', 'id="kartaText"', 'Texten här svarar inte på frågan – använd Ja eller Nej.', 'data-karta-skicka']);
    assert(!p.includes('Kvittot <mergas>'), 'Ja betyder escapas');
    // Ja: zeus_agarbeslut_svara med frågans id och ja, knappen visar Sparar… medan det sparas, sedan läses vyn om.
    let underTiden = '';
    d = med();
    s = setup(d, null, { rpcSvar: (n, a) => { underTiden = s.p(); d.zeus_beslutsko = d.zeus_beslutsko.filter((r) => r.id !== a.p_id); return { data: { id: a.p_id, status: a.p_svar }, error: null }; } });
    await s.ctx.vyKarta(); s.ctx.rutt('karta'); s.ctx.oppna('beslut:' + U(11));
    await s.ctx.svara(U(11), 'ja');
    assert.deepEqual(s.anrop, [['zeus_agarbeslut_svara', { p_id: U(11), p_svar: 'ja', p_kommentar: null }]], 'Ja svarar frågan');
    assert(/data-karta-ja="ja" disabled>Sparar…</.test(underTiden) && /data-karta-ja="nej" disabled>Nej</.test(underTiden), 'avstängt med Sparar… medan det sparas');
    assert.equal(s.nod('toast').textContent, 'Ja sparat. Zeus verkställer.', 'resultatet visas');
    assert(!s.h().includes('data-karta-kort="beslut:' + U(11) + '"') && s.h().includes('data-karta-kort="beslut:' + U(10) + '"') && /id="kartaPanel"[^>]* hidden>/.test(s.h()), 'vyn läses om och kortet försvinner');
    await s.ctx.svara(U(11), 'ja');
    assert.equal(s.anrop.length, 1, 'ett besvarat kort svarar inte igen');
    // Nej: samma anrop med nej.
    d = med();
    s = setup(d, null, { rpcSvar: (n, a) => { d.zeus_beslutsko = d.zeus_beslutsko.filter((r) => r.id !== a.p_id); return { data: { id: a.p_id, status: a.p_svar }, error: null }; } });
    await s.ctx.vyKarta(); s.ctx.rutt('karta'); s.ctx.oppna('beslut:' + U(10)); await s.ctx.svara(U(10), 'nej');
    assert.deepEqual(s.anrop, [['zeus_agarbeslut_svara', { p_id: U(10), p_svar: 'nej', p_kommentar: null }]], 'Nej svarar frågan');
    assert(s.nod('toast').textContent === 'Nej sparat.' && !s.h().includes('data-karta-kort="beslut:' + U(10) + '"'), 'nej sparat och kortet borta');
    // Byter ägaren vy medan svaret sparas ritas Zeus just nu inte om över den nya vyn.
    d = med();
    s = setup(d, null, { rpcSvar: (n, a) => { s.ctx.rutt('hem'); s.nod('vy').innerHTML = 'HEM'; d.zeus_beslutsko = d.zeus_beslutsko.filter((r) => r.id !== a.p_id); return { data: { id: a.p_id, status: a.p_svar }, error: null }; } });
    await s.ctx.vyKarta(); s.ctx.rutt('karta'); s.ctx.oppna('beslut:' + U(11)); await s.ctx.svara(U(11), 'ja');
    assert(s.anrop.length === 1 && s.nod('toast').textContent === 'Ja sparat. Zeus verkställer.' && s.h() === 'HEM', 'ingen omritning efter bytt vy');
    // Fel: visas i panelen utan prefix, knapparna släpps och vyn står kvar.
    d = med();
    s = setup(d, null, { rpcSvar: () => ({ data: null, error: { message: 'zeus_spärr: frågan är redan besvarad (ja)' } }) });
    await s.ctx.vyKarta(); s.ctx.rutt('karta'); s.ctx.oppna('beslut:' + U(11)); await s.ctx.svara(U(11), 'ja');
    p = s.p();
    assert(p.includes('Svaret sparades inte: frågan är redan besvarad (ja)') && !p.includes('zeus_spärr') && /data-karta-ja="ja">Ja</.test(p) && !/data-karta-ja="[a-z]+" disabled/.test(p), 'felet visas och knapparna släpps');
    assert.equal(s.anrop.length, 1, 'inget nytt försök av sig självt');
    await s.ctx.vyKarta(); assert(s.p().includes('Svaret sparades inte'), 'felet står kvar medan frågan väntar');
    // Är frågan borta vid omläsningen glöms felet; kommer den tillbaka visas inget gammalt fel.
    const fragan = d.zeus_beslutsko[1]; d.zeus_beslutsko = [d.zeus_beslutsko[0]];
    await s.ctx.vyKarta(); d.zeus_beslutsko.push(fragan); await s.ctx.vyKarta(); s.ctx.oppna('beslut:' + U(11));
    assert(!s.p().includes('Svaret sparades inte') && s.p().includes('data-karta-ja="ja"'), 'gammalt fel rensas');
    // Ett anrop som kastar låser frågan: okänt om svaret sparades.
    s = setup(med(), null, { rpcSvar: () => { throw new Error('transport'); } });
    await s.ctx.vyKarta(); s.ctx.oppna('beslut:' + U(11)); await s.ctx.svara(U(11), 'nej');
    p = s.p();
    assert(p.includes('Okänt om svaret sparades') && /data-karta-ja="ja" disabled/.test(p), 'kastat anrop låser');
    await s.ctx.svara(U(11), 'ja'); assert.equal(s.anrop.length, 1, 'låst fråga svarar inte igen');
    // En fråga som redan är besvarad i zeus_agarbeslut får inga knappar; okänt id och kort utan fråga skickar inget.
    d = med(); d.zeus_agarbeslut[0].status = 'ja';
    s = setup(d); await s.ctx.vyKarta();
    assert(!s.h().includes('data-karta-svar-rad="' + U(10) + '"') && s.h().includes('data-karta-svar-rad="' + U(11) + '"'), 'besvarad fråga har inga knappar');
    await s.ctx.svara(U(10), 'ja'); await s.ctx.svara(U(20), 'ja'); await s.ctx.svara(U(11), 'kanske');
    assert.equal(s.anrop.length, 0, 'inget anrop utan väntande fråga eller med fel svar');
    // Kan zeus_agarbeslut inte läsas finns inga knappar, bara en väg till Beslutskön.
    s = setup(med(), 'zeus_agarbeslut'); await s.ctx.vyKarta(); h = s.h();
    assert(!h.includes('data-karta-ja') && (h.match(/Svara i Beslutskön\./g) || []).length === 2, 'oläst: raden hänvisar till Beslutskön');
    s.ctx.oppna('beslut:' + U(10)); p = s.p();
    assert(!p.includes('data-karta-ja') && p.includes('Svaren kunde inte läsas – svara i Beslutskön') && p.includes('href="#beslut"') && p.includes('svarar inte på frågan'), 'oläst: inga knappar i panelen, länk till Beslutskön');
    await s.ctx.svara(U(10), 'ja'); assert.equal(s.anrop.length, 0, 'oläst fråga kan inte besvaras här');
    // Saknas vid_nej visas inte heller några knappar.
    d = med(); d.zeus_agarbeslut[1].vid_nej = ''; s = setup(d); await s.ctx.vyKarta(); s.ctx.oppna('beslut:' + U(11));
    assert(!s.p().includes('data-karta-ja') && s.p().includes('Svaren kunde inte läsas'), 'utan Nej betyder inga knappar');
    // Ett sparat svar står kvar (låst) tills en ny bild visar att kortet är borta.
    d = med();
    s = setup(d, null, { rpcSvar: (n, a) => ({ data: { id: a.p_id, status: a.p_svar }, error: null }) });
    await s.ctx.vyKarta(); s.ctx.rutt('karta'); s.ctx.oppna('beslut:' + U(11)); await s.ctx.svara(U(11), 'ja');
    p = s.p();
    assert(p.includes('Ja sparat. Zeus verkställer.') && /data-karta-ja="ja" disabled/.test(p), 'sparat svar låst medan kortet syns');
    await s.ctx.svara(U(11), 'nej'); assert.equal(s.anrop.length, 1, 'inget andra svar');
    d.zeus_beslutsko = [d.zeus_beslutsko[0]]; await s.ctx.vyKarta(); d.zeus_beslutsko = med().zeus_beslutsko; await s.ctx.vyKarta(); s.ctx.oppna('beslut:' + U(11));
    assert(!s.p().includes('Ja sparat') && !/data-karta-ja="ja" disabled/.test(s.p()), 'låset släpps först när kortet varit borta');
    // Överlappande omläsningar: en äldre omläsning som blir klar sist ritar inte och ändrar inget läge.
    {
      let slapp, forsta = true; d = med();
      const gammalBild = d.zeus_beslutsko.slice(), vent = new Promise((r) => { slapp = r; });
      const vanta = (t) => (t === 'zeus_beslutsko' && forsta ? ((forsta = false), { vent, bild: gammalBild }) : null);
      s = setup(d, null, { vanta });
      const gammal = s.ctx.vyKarta();
      d.zeus_beslutsko = [d.zeus_beslutsko[0]];
      await s.ctx.vyKarta();
      assert(!s.h().includes('beslut:' + U(11)), 'nyare bilden ritad');
      slapp(); await gammal;
      assert(!s.h().includes('beslut:' + U(11)) && s.h().includes('beslut:' + U(10)), 'den gamla bilden ritar inte över den nya');
      // Har ägaren gått till en annan vy ritar en omläsning ingenting.
      s.ctx.rutt('hem'); s.nod('vy').innerHTML = 'HEM'; await s.ctx.vyKarta();
      assert.equal(s.h(), 'HEM', 'ingen omläsning över en annan vy');
    }
  }

  // Inga skrivningar och ingen hemlig nyckel. Vyn anropar exakt två RPC:er: instruktioner till Codex och
  // ägarens svar på en fråga (samma som Beslutskön).
  const src = read('v3/src/js/56-karta.js') + read('v3/src/js/56a-karta-lage.js') + read('v3/src/js/56b-karta-svar.js');
  assert(!/\.insert\(|\.update\(|\.delete\(|service_role/.test(src), 'vyn skriver bara via RPC och utan hemlig nyckel');
  assert.deepEqual((src.match(/sb\.rpc\(\s*'([a-z_]+)'/g) || []).sort(), ["sb.rpc('zeus_agarbeslut_svara'", "sb.rpc('zeus_claude_instruktion_skapa'"], 'bara zeus_claude_instruktion_skapa och zeus_agarbeslut_svara');
  assert.equal((src.match(/sb\.rpc\(/g) || []).length, 2, 'inga andra RPC-anrop');
  console.log('test-v3-karta: ok');
})().catch((e) => { console.error(e); process.exit(1); });
