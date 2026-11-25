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
const P1 = U(9), P2 = U(10), P3 = U(11), P4 = U(12), P5 = U(13);
const lr = (id, projekt, x) => ({ project_id: id, projekt, station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Zeus arbetar', varfor: null, sedan: null, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [], ...x });
function data() {
  return {
    zeus_beslutsko: [
      { kalla: 'agarbeslut', id: U(40), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga <b>#1050</b>', beskrivning: 'Kort fråga.', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(90), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(41), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Drift-ja för 356', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: min(10), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'ide', id: U(42), niva: 'projekt', project_id: P1, projekt: 'Mallbutik: test', rubrik: 'Mallbutik för frisörer', beskrivning: 'KÖR. Bra idé.', prioritet: 'normal', forfaller_at: null, belopp_sek: 500, skapad_at: min(300), svar: 'zeus_ide_besluta' },
      { kalla: 'agarbeslut', id: U(43), niva: 'projekt', project_id: P2, projekt: 'Sites', rubrik: 'Godkänn byggplan v2', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(20), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(44), niva: 'projekt', project_id: P1, projekt: 'Mallbutik', rubrik: 'Utredning: varför står bygget', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(25), svar: 'zeus_agarbeslut_svara' },
    ],
    // Projektens läge (308/313): P1 väntar med ett beslut som bara läget har, P2 är blockerad hos ägaren, P3 väntar
    // utan poster (nästa steg), P5 är pausad med kvarstående poster (information, inte "väntar").
    lage: [
      lr(P1, 'Mallbutik: frisörer', { lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på frågorna', vantar_pa_dig: [
        { kalla: 'ide', id: U(42), rubrik: 'Mallbutik för frisörer', skapad_at: min(300) },
        { kalla: 'arende', id: U(80), rubrik: 'Repot kan inte läsas', skapad_at: min(1000) },
        { kalla: 'agarbeslut', id: U(45), rubrik: 'Beslut som bara <läget> har', skapad_at: min(35) }], antal_vantar: 3 }),
      lr(P2, 'Sites', { lage: 'blockerad', vem: 'tobias', nasta_steg: 'Nödstoppet är på', varfor: 'Bara du kan slå av det', sedan: min(5) }),
      lr(P3, 'Frisörbokning', { station: 'mal', lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Sätt ett mätbart mål', sedan: min(70) }),
      lr(P5, 'Vilande', { lage: 'pausad', vem: 'ingen', nasta_steg: 'Projektet är pausat', vantar_pa_dig: [{ kalla: 'agarbeslut', id: U(46), rubrik: 'Står kvar', skapad_at: min(70) }], antal_vantar: 1 }),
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
      { id: U(64), project_id: P5, version: 1, status: 'forslag', total_sek: 100, created_at: min(900) },
    ],
    board_projects: [{ id: P1, name: 'Mallbutik: frisörer', status: 'aktiv' }, { id: P2, name: 'Sites', status: 'aktiv' }, { id: P3, name: 'Frisörbokning', status: 'aktiv' },
      { id: P4, name: 'Avvecklat', status: 'dödad' }, { id: P5, name: 'Vilande', status: 'pausad' }],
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
      { nyckel: 'pr-1002', typ: 'pr', lage: 'vantar', sak: 'PR utan känt läge', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: 1002, pr_lage: null, lank: 'https://github.com/Carneteg/Project-Zeus/pull/1002', ordning: 8, kalla: 'github', andrad_at: min(55), synkad_at: min(5) },
      { nyckel: 'claude-steg', typ: 'steg', lage: 'vantar', sak: 'Claudes steg', ansvarig: 'claude', vantar_pa: null, nasta: null, pr: null, pr_lage: null, lank: null, ordning: 7, kalla: 'arbetslage.json', andrad_at: null, synkad_at: min(5) },
    ],
    zeus_arende: [
      { id: U(80), kalla: 'arende', ansvarig: 'agaren', status: 'oppen', rubrik: 'Repot kan inte läsas', nasta_atgard: 'Ge Zeus läsrätt', project_id: P1, skapad_at: min(1000), senast_sedd_at: min(5) },
      { id: U(81), kalla: 'utredning', ansvarig: 'agaren', status: 'oppen', rubrik: 'Speglas av frågan i kön', nasta_atgard: null, project_id: P1, skapad_at: min(500), senast_sedd_at: min(5) },
      { id: U(82), kalla: 'underlag_vakt', ansvarig: 'zeus', status: 'oppen', rubrik: 'Repot för Sites kan inte läsas', nasta_atgard: 'Felsök läsningen', project_id: P2, skapad_at: min(800), senast_sedd_at: min(5) },
      { id: U(83), kalla: 'arende', ansvarig: 'zeus', status: 'oppen', rubrik: 'Zeus eget ärende', nasta_atgard: null, project_id: P2, skapad_at: min(800), senast_sedd_at: min(5) },
    ],
  };
}
let D = data(), skrivningar = [], fel = {}, hang = {}, lasRpc = [];
function fraga(t) {
  const f = []; let lim = Infinity;
  const k = {
    select() { return k; }, order() { return k; }, limit(n) { lim = n; return k; },
    eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
    insert() { skrivningar.push(t); return k; }, update() { skrivningar.push(t); return k; }, upsert() { skrivningar.push(t); return k; }, delete() { skrivningar.push(t); return k; },
    then(ok, nej) { if (hang[t]) return new Promise(() => {}); return Promise.resolve(fel[t] ? { data: null, error: { message: 'nej' } } : { data: (D[t] || []).filter((r) => f.every((fn) => fn(r))).slice(0, lim), error: null }).then(ok, nej); },
  };
  return k;
}
const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
  from: fraga, rpc: async (n) => {
    // Bara läs-RPC:n för projektens läge är tillåten; allt annat räknas som en skrivning.
    if (n === 'zeus_projektens_lage') { lasRpc.push(n); return fel.lage ? { data: null, error: { message: 'nej' } } : { data: D.lage, error: null }; }
    skrivningar.push('rpc:' + n); return { data: null, error: { message: 'nej' } }; } };
const el = {};
const element = (id) => (el[id] ||= { id, innerHTML: '', textContent: '', hidden: false, attrs: {}, addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} },
  setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute() {}, getAttribute(k) { return this.attrs[k]; }, querySelector: () => null, querySelectorAll: () => [], focus() {} });
const ctx = { createClient: () => sb,
  document: { getElementById: element, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {}, setAttribute() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + `;this.api={bild:vantarBild,html:vantarHtml,las:vantarLas,lasGrans:vantarLasMedGrans,vy:vyVantar,menyAntal:vantarAntalHtml,bakgrund:vantarBakgrund,
 satAntal:vantarSatAntal,senast:()=>vantarSenast,cmp:vantarTidCmp,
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
  assert.equal(b.komplett, true, 'alla källor lästes: ' + b.fel.join('; '));
  assert.deepEqual([...ids].sort(), [
    'arbete-g0-kontrakt', 'arbete-pr-1001', 'arbete-pr-1002', 'arbete-pr-1046', 'arende-' + U(80), 'arende-' + U(82), 'drift-357',
    'ko-' + U(40), 'ko-' + U(41), 'ko-' + U(42), 'ko-' + U(43), 'ko-' + U(44),
    'lage-' + P1 + '-' + U(45), 'lage-' + P2 + '-nasta', 'lage-' + P3 + '-nasta'].sort());
  assert.equal(b.antal, 15);
  assert(!ids.includes('arbete-pr-1050'), 'en PR med fråga i kön räknas en gång');
  assert(!ids.includes('drift-356'), 'en migration med fråga i kön räknas en gång');
  assert(!ids.includes('drift-358'), 'en godkänd migration som väntar på installation väntar inte på ägaren');
  assert(!ids.includes('arende-' + U(81)), 'ett ärende som speglas av en fråga i kön räknas en gång');
  assert(!ids.includes('arende-' + U(83)), 'Zeus egna ärenden väntar inte på ägaren');
  assert(!ids.includes('lage-' + P1 + '-' + U(42)) && !ids.includes('lage-' + P1 + '-' + U(80)), 'läget dubblerar inte kön eller ärendena');
  assert(!ids.some((x) => x.startsWith('lage-' + P5)), 'ett pausat projekts poster väntar inte på ägaren nu');
  assert(!ids.includes('arbete-pr-999') && !ids.includes('arbete-klar-steg') && !ids.includes('arbete-claude-steg'), 'mergat, klart och annans ansvar väntar inte på ägaren');
  assert(!ids.some((x) => x.startsWith('plan-')), 'byggplaner utan fråga räknas inte i antalet');
  assert.deepEqual(b.kommer.map((r) => r.id), ['plan-' + U(60)], 'senaste planen utan fråga kommer; plan med fråga, äldre version och pausat projekt inte');
  assert.equal(ids[0], 'ko-' + U(41), 'hög prioritet först, äldst först');
  assert.equal(ids[1], 'lage-' + P2 + '-nasta', 'ägarspärren har hög prioritet');
  assert.equal(ids[2], 'arende-' + U(80), 'sedan äldst först');
  const rad = (id) => b.rader.find((r) => r.id === id);
  assert.deepEqual(rad('ko-' + U(40)).lankar.map((l) => l.url), ['#beslut', 'https://github.com/Carneteg/Project-Zeus/pull/1050'], 'ägarfråga: svara i Beslutskön, länk till PR:en');
  assert.equal(rad('ko-' + U(42)).lankar[0].url, '#ideer', 'idé: godkänns under Idéer');
  assert.equal(rad('lage-' + P3 + '-nasta').rubrik, 'Sätt ett mätbart mål');
  assert.equal(rad('lage-' + P3 + '-nasta').lankar[0].url, '#projekt/' + P3 + '/arbetsrum', 'nästa steg: Arbetsrum');
  assert.equal(rad('lage-' + P2 + '-nasta').kalla, 'Spärr');
  assert.equal(rad('lage-' + P1 + '-' + U(45)).lankar[0].url, '#beslut');
  assert.equal(b.kommer[0].lankar[0].url, '#projekt/' + P1 + '/styrning', 'byggplan: Styrning');
  assert.equal(b.kommer[0].projekt, 'Mallbutik');
  assert(rad('drift-357').gor.includes('"ja 357 <de första 8 tecknen i SQL-filens sha256>"'), 'drift-ja: exakt text att svara');
  assert.equal(rad('arbete-pr-1046').lankar[0].url, 'https://github.com/Carneteg/Project-Zeus/pull/1046');
  assert.deepEqual(rad('arbete-pr-1001').lankar, [], 'en länk som inte är repots PR visas inte');
  assert.equal(rad('arende-' + U(80)).lankar[0].url, '#cockpit', 'ärenden leder till Cockpitens åtgärdslista (lageVantarHref)');
  assert.equal(rad('arende-' + U(82)).kalla, 'Driftlarm', 'underlagsvaktens ärenden räknas (313)');

  // HTML: antal överst, okänd PR-källa, escapad text, inga osäkra länkar.
  const h = api.html(b);
  assert(h.indexOf('vantar-antal') < h.indexOf('vantar-lista'), 'antalet står överst');
  assert(h.includes('<span class="num">15</span> saker väntar på dig'));
  assert(h.includes('Kommer · räknas inte') && h.indexOf('vantar-kommer') > h.indexOf('vantar-lista'), 'det som kommer står för sig, efter listan');
  assert(h.includes('PR:er på C-listan utanför arbetsläget: källa saknas.') && h.includes('Okänt, inte noll'), 'PR-källan är okänd, inte noll');
  assert(h.includes('Merga &lt;b&gt;#1050&lt;/b&gt;') && !h.includes('<b>#1050</b>'), 'rubriken escapas');
  assert(h.includes('Beslut som bara &lt;läget&gt; har'), 'lägets text escapas');
  assert(h.includes('Claude mergar &lt;i&gt;exakt&lt;/i&gt; head'), 'Ja-texten escapas');
  assert(h.includes('Områdesflikar &quot;M1–M3&quot;'), 'citattecken escapas');
  assert(!h.includes('javascript:'), 'ingen osäker länk');
  assert(h.includes('Gör så här:') && h.includes('Väntar sedan'), 'vad ägaren gör och sedan när');
  assert(h.includes('target="_blank" rel="noopener noreferrer"'), 'externa länkar öppnas säkert');

  // 2. Okänt är aldrig noll.
  const minst = async (f, text, antal) => {
    fel = f; const x = api.bild(await api.las(), nu); fel = {};
    assert.equal(x.komplett, false, text);
    assert(api.html(x).includes('minst ' + antal), text + ': minst ' + antal + ' (' + x.antal + ')');
    return x;
  };
  const b2 = await minst({ zeus_arbetslage: true }, 'arbetsläget oläst', 11);
  assert.equal(b2.kallor.arbete.antal, null, 'okänt, inte 0');
  assert(api.html(b2).includes('PR:er och steg (arbetsläget): Arbetsläget kunde inte läsas'), 'läsfelet syns');
  await minst({ lage: true }, 'läget oläst', 12);
  await minst({ zeus_arende: true }, 'ärendena olästa', 13);
  const b3 = await minst({ zeus_beslutsko: true, lage: true, zeus_byggplaner: true, zeus_pagar_nu: true, zeus_arbetslage: true, zeus_arende: true }, 'allt oläst', 0);
  assert(!api.html(b3).includes('Inget väntar på dig i de lästa källorna'), 'allt oläst är aldrig "inget väntar"');
  const b4 = await minst({ zeus_agarbeslut: true }, 'ägarfrågorna olästa', 9);
  assert.equal(b4.rader.filter((r) => r.osaker).length, 9, 'möjliga dubbletter visas men räknas inte');
  assert.equal(b4.kallor.byggplan.ok, false);
  assert(b4.fel.some((f) => f.includes('dubbletter')), 'dubbletter kan inte uteslutas');
  // En ägarfråga som saknas i svaret (utan läsfel) gör också dubblettkontrollen okänd.
  D.zeus_agarbeslut = D.zeus_agarbeslut.filter((a) => a.id !== U(43));
  assert.equal(api.bild(await api.las(), nu).komplett, false, 'saknad ägarfråga ger minst');
  D = data();
  // Ett projekt som saknas i läget.
  D.board_projects.push({ id: U(14), name: 'Nytt', status: 'aktiv' });
  assert(api.bild(await api.las(), nu).fel.some((f) => f.includes('1 projekt saknas i läget')), 'projekt utan läge ger minst');
  D = data();
  // En avkortad kö (fler än 500 rader) är inte fullständig.
  D.zeus_beslutsko = Array.from({ length: 501 }, (_, i) => ({ ...data().zeus_beslutsko[2], id: U(1000 + i) }));
  assert.equal(api.bild(await api.las(), nu).kallor.ko.ok, false, 'avkortad kö är inte fullständig');
  D = data();
  // Inaktuell synk av arbetsläget ger minst och sägs överst.
  D.zeus_arbetslage.forEach((r) => { r.synkad_at = min(400); });
  const b5 = api.bild(await api.las(), nu);
  assert(!b5.komplett && b5.fel.some((f) => f.includes('inaktuellt')), 'gammal synk ger minst');
  D = data();

  // 3. Sortering utan NaN och tidsgräns.
  assert.equal(api.cmp(null, null), 0); assert(api.cmp(min(5), null) < 0); assert(api.cmp(null, min(5)) > 0); assert(api.cmp(min(10), min(5)) < 0);
  hang = { zeus_arende: true };
  const gammalTimeout = ctx.setTimeout;
  ctx.setTimeout = (f) => { f(); return 1; };
  await assert.rejects(api.lasGrans(5), /tog för lång tid/, 'en läsning som hänger ger okänt');
  ctx.setTimeout = gammalTimeout; hang = {};

  // 4. Vyn och menyns antal, utan någon skrivning.
  api.satRutt(api.rutt.vantar);
  await api.vy();
  assert(element('vy').innerHTML.includes('saker väntar på dig') && element('vy').innerHTML.includes('vantar-rad'), 'vyn ritas');
  assert(api.menyAntal().includes('>15</span>') && !api.menyAntal().includes('hidden'), 'menyns antal följer läsningen');
  fel = { zeus_arende: true };
  await api.vy();
  assert(api.menyAntal().includes('>13+</span>'), 'menyn säger minst när en källa fallerar');
  fel = {};
  // Ett sent bakgrundssvar skriver inte över ett nyare antal.
  api.satRutt(api.rutt.hem);
  element('app').hidden = false;
  hang = { zeus_arende: true };
  const p = api.bakgrund(Date.now() + 3600000);
  api.satAntal({ antal: 3, komplett: true });
  hang = {};
  // Bakgrundsläsningen hänger kvar (setTimeout är avstängd här); när den släpps får den inte skriva över antalet.
  assert.deepEqual({ ...api.senast() }, { n: 3, kant: true }, 'nyare antal står kvar');
  void p;
  api.satRutt(api.rutt.vantar);
  D = { zeus_beslutsko: [], zeus_agarbeslut: [], lage: [], zeus_byggplaner: [], board_projects: [], zeus_pagar_nu: [], zeus_arbetslage: [], zeus_arende: [] };
  await api.vy();
  assert(element('vy').innerHTML.includes('Inget väntar på dig i de lästa källorna.'), 'tomt när allt lästes: ' + element('vy').innerHTML.slice(0, 300));
  assert(api.menyAntal().includes(' hidden'), 'verifierat noll döljer menyns antal');
  assert.deepEqual(skrivningar, [], 'fliken skriver aldrig');
  assert(lasRpc.length > 0 && lasRpc.every((n) => n === 'zeus_projektens_lage'), 'bara läs-RPC:n för projektens läge');
  assert(!/sb\.rpc\(|\.insert\(|\.update\(|\.upsert\(|\.delete\(/.test(fs.readFileSync(path.join(__dirname, 'v3/src/js/41c-vantar.js'), 'utf8')), 'ingen skrivväg i källan');
  console.log('test-v3-vantar: ok');
})().catch((e) => { console.error(e); process.exit(1); });
