// Kommandobryggan v3, Väntar på dig (Tobias 2026-11-25: "Ja väntar fliken"). Kör den byggda sidan i en vm med en
// låtsasklient: antal överst, en rad per sak med vad, när, vad ägaren gör och länk; dubbletter mellan källorna räknas
// en gång; läsfel visas som läsfel och räknas aldrig som noll; PR:er på C-listan utanför arbetsläget är "källa saknas";
// all text escapas; fliken läser bara och skriver aldrig.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(html.includes(fs.readFileSync(path.join(__dirname, 'v3/src/js/41c-vantar.js'), 'utf8').split('\n')[0]), 'fliken finns i den byggda sidan');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const nu = Date.now(), min = (m) => new Date(nu - m * 60000).toISOString();
const P1 = U(9), P2 = U(10);
function data() {
  return {
    zeus_beslutsko: [
      { kalla: 'agarbeslut', id: U(40), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga <b>#1050</b>', beskrivning: 'Kort fråga.', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(90), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(41), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Drift-ja för 356', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: min(10), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'ide', id: U(42), niva: 'projekt', project_id: P1, projekt: 'Mallbutik: test', rubrik: 'Mallbutik för frisörer', beskrivning: 'KÖR. Bra idé.', prioritet: 'normal', forfaller_at: null, belopp_sek: 500, skapad_at: min(300), svar: 'zeus_ide_besluta' },
      { kalla: 'agarbeslut', id: U(43), niva: 'projekt', project_id: P2, projekt: 'Sites', rubrik: 'Godkänn byggplan v2', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(20), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(44), niva: 'projekt', project_id: P1, projekt: 'Mallbutik', rubrik: 'Utredning: varför står bygget', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(25), svar: 'zeus_agarbeslut_svara' },
    ],
    zeus_agarbeslut: [
      { id: U(40), typ: 'merge_pr', status: 'vantar', pr_nummer: 1050, vid_ja: 'Claude mergar <i>exakt</i> head', vid_nej: 'PR:en står kvar', bunt: null },
      { id: U(41), typ: 'drift_migration', status: 'vantar', migration: '356', vid_ja: 'Kör 356', vid_nej: null, bunt: null },
      { id: U(43), typ: 'ovrigt', status: 'vantar', byggplan_id: U(61), bunt: null },
      { id: U(44), typ: 'ovrigt', status: 'vantar', bunt: 'utredning269:' + U(81) },
    ],
    zeus_byggplaner: [
      { id: U(60), project_id: P1, version: 3, status: 'forslag', total_sek: 450, created_at: min(120) },
      { id: U(62), project_id: P1, version: 2, status: 'forslag', total_sek: 400, created_at: min(400) },
      { id: U(61), project_id: P2, version: 2, status: 'forslag', total_sek: 300, created_at: min(30) },
      { id: U(63), project_id: P2, version: 1, status: 'godkand', total_sek: 300, created_at: min(900) },
    ],
    board_projects: [{ id: P1, name: 'Mallbutik: frisörer' }, { id: P2, name: 'Sites' }],
    zeus_pagar_nu: [
      { typ: 'drift', agent: null, nummer: 356, rubrik: 'Migration 356 väntar på ditt ja', uppdaterad_at: min(15), kalla_at: min(5) },
      { typ: 'drift', agent: null, nummer: 357, rubrik: 'Migration 357 väntar på ditt ja', uppdaterad_at: min(40), kalla_at: min(5) },
      { typ: 'drift', agent: null, nummer: 358, rubrik: 'Migration 358 är godkänd och väntar på installation', uppdaterad_at: min(40), kalla_at: min(5) },
      { typ: 'pr', agent: 'claude_code', nummer: 1062, rubrik: 'Annat arbete', uppdaterad_at: min(40), kalla_at: min(5) },
    ],
    zeus_arbetslage: [
      { nyckel: 'pr-1050', typ: 'pr', lage: 'vantar', sak: 'Samma PR som frågan', ansvarig: 'tobias', vantar_pa: 'Merge (Tobias)', nasta: null, pr: 1050, pr_lage: 'oppen', lank: 'https://github.com/Carneteg/Project-Zeus/pull/1050', ordning: 1, kalla: 'github', andrad_at: min(60), synkad_at: min(5) },
      { nyckel: 'pr-1046', typ: 'pr', lage: 'vantar', sak: 'Områdesflikar "M1–M3"', ansvarig: 'tobias', vantar_pa: 'Merge (Tobias), C-listan', nasta: 'Svara "1046 du mergar" eller merga själv', pr: 1046, pr_lage: 'oppen', lank: 'https://github.com/Carneteg/Project-Zeus/pull/1046', ordning: 2, kalla: 'github', andrad_at: min(200), synkad_at: min(5) },
      { nyckel: 'pr-1001', typ: 'pr', lage: 'vantar', sak: 'Felaktig länk', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: 1001, pr_lage: 'oppen', lank: 'javascript:alert(1)', ordning: 3, kalla: 'github', andrad_at: min(50), synkad_at: min(5) },
      { nyckel: 'pr-999', typ: 'pr', lage: 'vantar', sak: 'Mergad', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: 999, pr_lage: 'mergad', lank: 'https://github.com/Carneteg/Project-Zeus/pull/999', ordning: 4, kalla: 'github', andrad_at: min(50), synkad_at: min(5) },
      { nyckel: 'g0-kontrakt', typ: 'steg', lage: 'stoppad', sak: 'G0-kontrakt', ansvarig: 'tobias', vantar_pa: 'Ditt ja att starta', nasta: 'Egen draft-PR', pr: null, pr_lage: null, lank: null, ordning: 5, kalla: 'arbetslage.json', andrad_at: null, synkad_at: min(5) },
      { nyckel: 'klar-steg', typ: 'steg', lage: 'klar', sak: 'Klart steg', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: null, pr_lage: null, lank: null, ordning: 6, kalla: 'arbetslage.json', andrad_at: null, synkad_at: min(5) },
      { nyckel: 'claude-steg', typ: 'steg', lage: 'vantar', sak: 'Claudes steg', ansvarig: 'claude', vantar_pa: null, nasta: null, pr: null, pr_lage: null, lank: null, ordning: 7, kalla: 'arbetslage.json', andrad_at: null, synkad_at: min(5) },
    ],
    zeus_arende: [
      { id: U(80), kalla: 'arende', ansvarig: 'agaren', status: 'oppen', rubrik: 'Repot kan inte läsas', nasta_atgard: 'Ge Zeus läsrätt', project_id: P1, skapad_at: min(1000), senast_sedd_at: min(5) },
      { id: U(81), kalla: 'utredning', ansvarig: 'agaren', status: 'oppen', rubrik: 'Speglas av frågan i kön', nasta_atgard: null, project_id: P1, skapad_at: min(500), senast_sedd_at: min(5) },
    ],
  };
}
let D = data(), skrivningar = [], fel = {};
function fraga(t) {
  const f = []; let lim = Infinity;
  const k = {
    select() { return k; }, order() { return k; }, limit(n) { lim = n; return k; },
    eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
    insert() { skrivningar.push(t); return k; }, update() { skrivningar.push(t); return k; }, upsert() { skrivningar.push(t); return k; }, delete() { skrivningar.push(t); return k; },
    then(ok, nej) { return Promise.resolve(fel[t] ? { data: null, error: { message: 'nej' } } : { data: (D[t] || []).filter((r) => f.every((fn) => fn(r))).slice(0, lim), error: null }).then(ok, nej); },
  };
  return k;
}
const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
  from: fraga, rpc: async (n) => { skrivningar.push('rpc:' + n); return { data: null, error: { message: 'nej' } }; } };
const el = {};
const element = (id) => (el[id] ||= { id, innerHTML: '', textContent: '', hidden: false, attrs: {}, addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} },
  setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute() {}, getAttribute(k) { return this.attrs[k]; }, querySelector: () => null, querySelectorAll: () => [], focus() {} });
const ctx = { createClient: () => sb,
  document: { getElementById: element, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {}, setAttribute() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + `;this.api={bild:vantarBild,html:vantarHtml,las:vantarLas,vy:vyVantar,menyAntal:vantarAntalHtml,
 meny:ritaMeny,rutt:RUTT,parse:tolkaHash,byggda:BYGGDA,satRutt:r=>{aktuellRutt=r;}};`, ctx);
const { api } = ctx;

(async () => {
  // Rutten och menyn: eget primärval med eget antal, och vyn är byggd.
  assert.equal(api.parse('#vantar').rutt.id, 'vantar');
  assert.equal(typeof api.byggda.vantar, 'function', 'Väntar på dig ritas av sin egen funktion');
  api.meny(api.rutt.vantar);
  const meny = element('meny').innerHTML;
  assert(/<a class="niva-global meny-val orange aktiv-grupp" href="#vantar" aria-current="page">/.test(meny), 'Väntar på dig är markerad när den är öppen');
  assert(meny.includes('id="vantarAntal" hidden'), 'antalet är dolt tills det har lästs, aldrig 0');
  assert(!/href="#cockpit" class|meny-val violett aktiv-grupp/.test(meny), 'Zeus är inte markerad när Väntar på dig är öppen');

  // 1. Alla källor lästa.
  const b = api.bild(await api.las(), nu);
  const ids = b.rader.map((r) => r.id);
  assert.equal(b.komplett, true, 'alla källor lästes');
  assert.deepEqual([...ids].sort(), [
    'arbete-g0-kontrakt', 'arbete-pr-1001', 'arbete-pr-1046', 'arende-' + U(80), 'drift-357',
    'ko-' + U(40), 'ko-' + U(41), 'ko-' + U(42), 'ko-' + U(43), 'ko-' + U(44), 'plan-' + U(60)].sort());
  assert.equal(b.antal, 11);
  assert(!ids.includes('arbete-pr-1050'), 'en PR med fråga i kön räknas en gång');
  assert(!ids.includes('drift-356'), 'en migration med fråga i kön räknas en gång');
  assert(!ids.includes('drift-358'), 'en godkänd migration som väntar på installation väntar inte på ägaren');
  assert(!ids.includes('plan-' + U(61)) && !ids.includes('plan-' + U(62)), 'plan med fråga och äldre version räknas inte');
  assert(!ids.includes('arende-' + U(81)), 'ett ärende som speglas av en fråga i kön räknas en gång');
  assert(!ids.includes('arbete-pr-999') && !ids.includes('arbete-klar-steg') && !ids.includes('arbete-claude-steg'), 'mergat, klart och annans ansvar väntar inte på ägaren');
  assert.equal(ids[0], 'ko-' + U(41), 'hög prioritet först');
  assert.equal(ids[1], 'arende-' + U(80), 'sedan äldst först');
  const rad = (id) => b.rader.find((r) => r.id === id);
  assert.deepEqual(rad('ko-' + U(40)).lankar.map((l) => l.url), ['#beslut', 'https://github.com/Carneteg/Project-Zeus/pull/1050'], 'ägarfråga: svara i Beslutskön, länk till PR:en');
  assert.equal(rad('ko-' + U(42)).lankar[0].url, '#ideer', 'idé: godkänns under Idéer');
  assert.equal(rad('plan-' + U(60)).lankar[0].url, '#projekt/' + P1 + '/styrning', 'byggplan: Styrning');
  assert.equal(rad('plan-' + U(60)).projekt, 'Mallbutik');
  assert(rad('drift-357').gor.includes('"ja 357 <de första 8 tecknen i SQL-filens sha256>"'), 'drift-ja: exakt text att svara');
  assert.equal(rad('arbete-pr-1046').lankar[0].url, 'https://github.com/Carneteg/Project-Zeus/pull/1046');
  assert.deepEqual(rad('arbete-pr-1001').lankar, [], 'en länk som inte är repots PR visas inte');
  assert.equal(rad('arende-' + U(80)).lankar[0].url, '#projekt/' + P1 + '/arbetsrum');

  // HTML: antal överst, okänd PR-källa, escapad text, inga osäkra länkar.
  const h = api.html(b);
  assert(h.indexOf('vantar-antal') < h.indexOf('vantar-lista'), 'antalet står överst');
  assert(h.includes('<span class="num">11</span> saker väntar på dig'));
  assert(h.includes('PR:er på C-listan utanför arbetsläget: källa saknas.') && h.includes('Okänt, inte noll'), 'PR-källan är okänd, inte noll');
  assert(h.includes('Merga &lt;b&gt;#1050&lt;/b&gt;') && !h.includes('<b>#1050</b>'), 'rubriken escapas');
  assert(h.includes('Claude mergar &lt;i&gt;exakt&lt;/i&gt; head'), 'Ja-texten escapas');
  assert(h.includes('Områdesflikar &quot;M1–M3&quot;'), 'citattecken escapas');
  assert(!h.includes('javascript:'), 'ingen osäker länk');
  assert(h.includes('Gör så här:') && h.includes('Väntar sedan'), 'vad ägaren gör och sedan när');
  assert(h.includes('target="_blank" rel="noopener noreferrer"'), 'externa länkar öppnas säkert');

  // 2. En källa som inte kan läsas: läsfel, "minst", aldrig noll.
  fel = { zeus_arbetslage: true };
  const b2 = api.bild(await api.las(), nu);
  assert.equal(b2.komplett, false);
  assert.equal(b2.kallor.arbete.ok, false);
  assert.equal(b2.kallor.arbete.antal, null, 'okänt, inte 0');
  const h2 = api.html(b2);
  assert(h2.includes('minst 8') && h2.includes('Läsfel · PR:er och steg (arbetsläget): Arbetsläget kunde inte läsas'), 'läsfelet syns och antalet är minst');
  fel = { zeus_beslutsko: true, zeus_byggplaner: true, zeus_pagar_nu: true, zeus_arbetslage: true, zeus_arende: true };
  const b3 = api.bild(await api.las(), nu);
  const h3 = api.html(b3);
  assert(h3.includes('minst 0') && !h3.includes('Inget väntar på dig i de lästa källorna'), 'allt oläst är aldrig "inget väntar"');
  // Ägarfrågornas detaljer går inte att läsa: kön visas, men byggplanerna och dubblettkontrollen är okända.
  fel = { zeus_agarbeslut: true };
  const b4 = api.bild(await api.las(), nu);
  assert.equal(b4.komplett, false);
  assert.equal(b4.kallor.byggplan.ok, false);
  assert(b4.fel.some((f) => f.includes('dubbletter')), 'dubbletter kan inte uteslutas');
  fel = {};

  // 3. Inaktuell synk av arbetsläget sägs.
  D.zeus_arbetslage.forEach((r) => { r.synkad_at = min(400); });
  assert(api.bild(await api.las(), nu).kallor.arbete.not.includes('Inaktuellt'), 'gammal synk märks');
  D = data();

  // 4. Vyn och menyns antal, utan någon skrivning.
  api.satRutt(api.rutt.vantar);
  await api.vy();
  assert(element('vy').innerHTML.includes('saker väntar på dig') && element('vy').innerHTML.includes('vantar-rad'), 'vyn ritas');
  assert(api.menyAntal().includes('>11</span>') && !api.menyAntal().includes('hidden'), 'menyns antal följer läsningen');
  fel = { zeus_arende: true };
  await api.vy();
  assert(api.menyAntal().includes('>10+</span>'), 'menyn säger minst när en källa fallerar');
  fel = {};
  D = { zeus_beslutsko: [], zeus_agarbeslut: [], zeus_byggplaner: [], board_projects: [], zeus_pagar_nu: [], zeus_arbetslage: [], zeus_arende: [] };
  await api.vy();
  assert(element('vy').innerHTML.includes('Inget väntar på dig i de lästa källorna.'), 'tomt när allt lästes');
  assert(api.menyAntal().includes(' hidden'), 'verifierat noll döljer menyns antal');
  assert.deepEqual(skrivningar, [], 'fliken skriver aldrig');
  assert(!/sb\.rpc\(|\.insert\(|\.update\(|\.upsert\(|\.delete\(/.test(fs.readFileSync(path.join(__dirname, 'v3/src/js/41c-vantar.js'), 'utf8')), 'ingen skrivväg i källan');
  console.log('test-v3-vantar: ok');
})().catch((e) => { console.error(e); process.exit(1); });
