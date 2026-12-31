// Kommandobryggan v3, Väntar på dig (Tobias 2026-11-25: "Ja väntar fliken"). Kör den byggda sidan i en vm med en
// låtsasklient: antal överst, en rad per sak med vad, när, vad ägaren gör och länk; dubbletter mellan källorna räknas
// en gång; läsfel visas som läsfel och räknas aldrig som noll; PR:er på C-listan utanför arbetsläget är "källa saknas";
// all text escapas; fliken läser bara och skriver aldrig.
// Tobias 2026-11-26 ("det är ju helt galet för många saker"): bara beslut räknas. Posterna klassas av vantarKlass som
// "Beslut för dig" eller "Zeus och assistenterna hanterar" (hopfälld, räknas inte); ägarens exempel med 15 poster
// ger 3 beslut och 12 i den hopfällda gruppen (bara serverns fasta text får gömma något: Mingle omgång 1:s långa utredningstext,
// som bara säger "avfärda uppdraget" i löptext, står som beslut).
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const agarlage = require('./fixtur-agarlage.cjs');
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
    // 420: källan zeus_agarlage är också en läs-RPC. D.agarlage saknas: 420 är inte i drift.
    if (n === 'zeus_agarlage') { lasRpc.push(n); return fel.agarlage || !D.agarlage ? { data: null, error: { message: 'nej' } } : { data: D.agarlage, error: null }; }
    skrivningar.push('rpc:' + n); return { data: null, error: { message: 'nej' } }; } };
const el = {};
const element = (id) => (el[id] ||= { id, innerHTML: '', textContent: '', hidden: false, attrs: {}, addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} },
  setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute() {}, getAttribute(k) { return this.attrs[k]; }, querySelector: () => null, querySelectorAll: () => [], focus() {} });
const ctx = { createClient: () => sb,
  document: { getElementById: element, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {}, setAttribute() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + `;this.api={klartext:vantarKlartext,driftGrupp:vantarDriftGrupp,klass:vantarKlass,mergePr:vantarMergePr,bild:vantarBild,html:vantarHtml,las:vantarLas,lasGrans:vantarLasMedGrans,vy:vyVantar,menyAntal:vantarAntalHtml,bakgrund:vantarBakgrund,
 satAntal:vantarSatAntal,antalText:vantarAntalText,senast:()=>vantarSenast,cmp:vantarTidCmp,
 meny:ritaMeny,rutt:RUTT,parse:tolkaHash,byggda:BYGGDA,satRutt:r=>{aktuellRutt=r;}};`, ctx);
const { api } = ctx;

(async () => {
  // Rutten och menyn: eget primärval med eget antal, och vyn är byggd.
  assert.equal(api.parse('#gammal/vantar').rutt.id, 'vantar');
  assert.equal(typeof api.byggda.vantar, 'function', 'Väntar på dig ritas av sin egen funktion');
  api.meny(api.rutt.vantar);
  const meny = element('meny').innerHTML;
  // Väntar på dig hör till Idag, som bär antalet; sidan nås från Idag och har en väg tillbaka dit.
  assert(/<a class="meny-val" href="#idag" aria-current="true">/.test(meny), 'Idag är markerad när Väntar på dig är öppen');
  assert(meny.includes('id="vantarAntal" hidden'), 'antalet är dolt tills det har lästs, aldrig 0');
  assert.equal((meny.match(/aria-current/g) || []).length, 1, 'bara Idag är markerad');
  assert.equal(vm.runInContext('tillbakaHtml(RUTT.vantar)', ctx), '<span>Den här sidan är gömd och tas bort. Innehållet finns nu under</span><a href="#idag">Idag</a>');

  // 1. Alla källor lästa.
  const b = api.bild(await api.las(), nu);
  const ids = b.rader.map((r) => r.id);
  assert.equal(b.komplett, true, 'alla källor lästes: ' + b.fel.join('; '));
  assert.deepEqual([...ids].sort(), [
    'arbete-g0-kontrakt', 'arbete-pr-1001', 'arbete-pr-1002', 'arbete-pr-1046', 'arende-' + U(80), 'arende-' + U(82), 'drift-357',
    'ko-' + U(40), 'ko-' + U(41), 'ko-' + U(42), 'ko-' + U(43), 'ko-' + U(44),
    'lage-' + P1 + '-' + U(45), 'lage-' + P2 + '-nasta', 'lage-' + P3 + '-nasta'].sort());
  assert.equal(b.antal, 13, 'bara "Beslut för dig" räknas');
  assert.deepEqual(b.hanteras.map((r) => r.id).sort(), ['arbete-g0-kontrakt', 'arende-' + U(82)].sort(), 'startsignalen och Zeus eget larm hanteras av Zeus');
  assert.equal(b.beslut.length + b.hanteras.length, b.rader.length);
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
  assert.deepEqual(rad('ko-' + U(40)).lankar.map((l) => l.url), ['#idag', 'https://github.com/Carneteg/Project-Zeus/pull/1050'], 'ägarfråga: svara i Beslutskön, länk till PR:en');
  assert.equal(rad('ko-' + U(42)).lankar[0].url, '#ideer/' + U(42), 'idé: godkänns under Idéer, och länken pekar på idén');
  assert.equal(rad('lage-' + P3 + '-nasta').rubrik, 'Sätt ett mätbart mål');
  assert.equal(rad('lage-' + P3 + '-nasta').lankar[0].url, '#projekt/' + P3 + '/arbetsrum', 'nästa steg: Arbetsrum');
  assert.equal(rad('lage-' + P2 + '-nasta').kalla, 'Spärr');
  assert.equal(rad('lage-' + P1 + '-' + U(45)).lankar[0].url, '#idag');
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
  assert(h.includes('<span class="num">13</span> beslut väntar på dig'));
  assert(!/minst/i.test(h), 'inget "minst"');
  assert(h.includes('Kommer · räknas inte') && h.indexOf('vantar-kommer') > h.indexOf('vantar-lista'), 'det som kommer står för sig, efter listan');
  assert(h.includes('<details class="kort vantar-hanteras"><summary>Zeus och assistenterna hanterar (2)</summary>'), 'den hopfällda gruppen är stängd som standard');
  assert(h.indexOf('<h2>Beslut för dig</h2>') < h.indexOf('vantar-hanteras'), 'besluten står överst');
  const kallorDel = h.slice(h.indexOf('vantar-kallor'));
  assert(kallorDel.includes('PR:er på C-listan direkt från GitHub') && kallorDel.includes('Okänt, inte noll'), 'PR-källan är okänd, inte noll, under Källor');
  assert(h.includes('Merga &lt;b&gt;#1050&lt;/b&gt;') && !h.includes('<b>#1050</b>'), 'rubriken escapas');
  assert(h.includes('Beslut som bara &lt;läget&gt; har'), 'lägets text escapas');
  assert(h.includes('Claude mergar &lt;i&gt;exakt&lt;/i&gt; head'), 'Ja-texten escapas');
  assert(h.includes('Områdesflikar &quot;M1–M3&quot;'), 'citattecken escapas');
  assert(!h.includes('javascript:'), 'ingen osäker länk');
  assert(h.includes('Gör så här:') && h.includes('Väntar sedan'), 'vad ägaren gör och sedan när');
  assert(h.includes('target="_blank" rel="noopener noreferrer"'), 'externa länkar öppnas säkert');

  // 2. Okänt är aldrig noll.
  // Läsfel står överst som läsfel; rubriken säger aldrig "minst".
  const minst = async (f, text, antal) => {
    fel = f; const x = api.bild(await api.las(), nu); fel = {};
    assert.equal(x.komplett, false, text);
    const xh = api.html(x), topp = xh.slice(0, xh.indexOf('</section>'));
    assert(topp.includes('<span class="num">' + antal + '</span> beslut väntar på dig'), text + ': ' + antal + ' (' + api.antalText(x) + ')');
    assert(topp.includes('class="vantar-fel" role="alert"'), text + ': läsfelet står överst');
    assert(!/minst/i.test(xh), text + ': inget "minst"');
    return x;
  };
  const b2 = await minst({ zeus_arbetslage: true }, 'arbetsläget oläst', 10);
  assert.equal(b2.kallor.arbete.antal, null, 'okänt, inte 0');
  assert(api.html(b2).includes('PR:er och steg (arbetsläget): Arbetsläget kunde inte läsas'), 'läsfelet syns');
  await minst({ lage: true }, 'läget oläst', 10);
  await minst({ zeus_arende: true }, 'ärendena olästa', 12);
  const b3 = await minst({ zeus_beslutsko: true, lage: true, zeus_byggplaner: true, zeus_pagar_nu: true, zeus_arbetslage: true, zeus_arende: true }, 'allt oläst', '?');
  assert(!api.html(b3).includes('Inget väntar på dig just nu'), 'allt oläst är aldrig "inget väntar"');
  assert(api.html(b3).includes('class="vantar-agarfel" role="alert"'), 'oläst kö syns tydligt överst');
  const b4 = await minst({ zeus_agarbeslut: true }, 'ägarfrågorna olästa', 8);
  assert(api.html(b4).includes('Ägarfrågornas detaljer kunde inte läsas'), 'olästa ägarfrågor syns överst');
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
  // Inaktuell synk av arbetsläget: en dämpad rad i den hopfällda gruppen, inte i rubriken.
  D.zeus_arbetslage.forEach((r) => { r.synkad_at = min(400); });
  const b5 = api.bild(await api.las(), nu), h5 = api.html(b5);
  assert(b5.komplett && !b5.fel.some((f) => f.includes('inaktuell')), 'gammal synk är inget läsfel i rubriken');
  assert(h5.indexOf('vantar-inaktuell') > h5.indexOf('<details class="kort vantar-hanteras">') && !h5.slice(0, h5.indexOf('</section>')).includes('inaktuell'), 'gammal synk står i den hopfällda gruppen');
  D = data();

  // 2b. Ägarens exempel 2026-11-26: 15 poster. Ägaren såg två affärsbeslut; fliken visar tre, eftersom den långa
  // riktningsutredningen (Mingle omgång 1) bara säger "avfärda uppdraget" i fri text och därför hellre syns än göms.
  const EL = U(20), POLY = U(21), E1 = U(50), M1 = U(51), M2 = U(52), SHA = 'a'.repeat(40);
  const nyckel = 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.';
  const stopp = (i, nasta) => ({ id: U(300 + i), kalla: 'stoppvakt', ansvarig: 'agaren', status: 'oppen', rubrik: 'Zeus har stannat: uppdrag ' + i + ' ligger i felkön',
    nasta_atgard: nasta, project_id: null, skapad_at: new Date(Date.parse('2026-11-13T08:00:00Z') + i * 86400000).toISOString(), senast_sedd_at: min(5) });
  const agaren = () => ({
    zeus_beslutsko: [
      { kalla: 'agarbeslut', id: E1, niva: 'projekt', project_id: EL, projekt: 'Elpriskollen', rubrik: 'Projektet har inget nästa steg: Elpriskollen', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(600), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: M1, niva: 'zeus', project_id: null, projekt: null, rubrik: 'Skyddad merge #1100', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(500), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: M2, niva: 'zeus', project_id: null, projekt: null, rubrik: 'Skyddad merge #1101', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(400), svar: 'zeus_agarbeslut_svara' },
    ],
    zeus_agarbeslut: [
      { id: E1, typ: 'ovrigt', status: 'vantar', beslutsklass: 'agaratgard', kategori: 'aterupptagning', bunt: 'stoppvakt_nasta_steg:' + EL },
      { id: M1, typ: 'merge_pr', status: 'vantar', beslutsklass: 'agaratgard', kategori: 'mandat', pr_nummer: 1100, bunt: 'cockpit272:1100:' + SHA },
      { id: M2, typ: 'merge_pr', status: 'vantar', beslutsklass: 'agaratgard', kategori: 'mandat', pr_nummer: null, bunt: 'cockpit272:1101:' + SHA },
    ],
    lage: [
      lr(EL, 'Elpriskollen', { lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på frågan', vantar_pa_dig: [{ kalla: 'agarbeslut', id: E1, rubrik: 'Projektet har inget nästa steg: Elpriskollen', skapad_at: min(600) }], antal_vantar: 1 }),
      lr(POLY, 'Polymorphic', { lage: 'blockerad', vem: 'tobias', nasta_steg: 'Del 2 av 4 är stoppad', varfor: 'Spärren kan bara du häva', sedan: min(700) }),
    ],
    zeus_byggplaner: [],
    board_projects: [{ id: EL, name: 'Elpriskollen', status: 'aktiv' }, { id: POLY, name: 'Polymorphic', status: 'aktiv' }],
    zeus_pagar_nu: [],
    // Arbetsläget är äldre än tre timmar och har ingen rad för PR #1100 eller #1101.
    zeus_arbetslage: [{ nyckel: 'g0-kontrakt', typ: 'steg', lage: 'stoppad', sak: 'G0-kontrakt', ansvarig: 'tobias', vantar_pa: 'Ditt ja att starta', nasta: 'Egen draft-PR', pr: null, pr_lage: null, lank: null, ordning: 1, kalla: 'arbetslage.json', andrad_at: null, synkad_at: min(400) }],
    zeus_arende: [
      // Som i drift: sju falska nyckelfrågor, en "ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING" och en lång utredningstext som säger avfärda.
      ...[0, 1, 2, 3, 4, 5, 6].map((i) => stopp(i, nyckel)), stopp(7, 'Behöver ägaren (261, riktning): Utredningen är klar. ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING'),
      stopp(8, 'Behöver ägaren (261, riktning): ## Utredning ärende x. Uppdraget är fel; avfärda uppdraget. Orsaken är teknisk i uppdraget (ej BUDGET, NYCKEL eller RIKTNING).'),
      { id: U(320), kalla: 'moln_okvitterad', ansvarig: 'agaren', status: 'oppen', rubrik: 'Molnkörning utan GitHub-kvitto bokförd på sitt tak', nasta_atgard: 'Kontrollera i GitHub Actions om körningen startade och vad den kostade.', project_id: null, skapad_at: min(3000), senast_sedd_at: min(5) },
    ],
  });
  D = agaren();
  const e = api.bild(await api.las(), nu), eh = api.html(e), etopp = eh.slice(0, eh.indexOf('</section>'));
  assert.equal(e.rader.length, 15, 'alla 15 posterna läses');
  assert.deepEqual(e.beslut.map((r) => r.id).sort(), ['ko-' + E1, 'lage-' + POLY + '-nasta', 'arende-' + U(308)].sort(), 'tre beslut: Elpriskollens fråga, Polymorphics spärr och den fria riktningstexten');
  assert.equal(e.hanteras.length, 12, 'tolv i den hopfällda gruppen');
  const förv = { ['ko-' + M1]: 'Skyddad merge', ['ko-' + M2]: 'Skyddad merge', 'arbete-g0-kontrakt': 'startsignal', ['arende-' + U(320)]: 'Molnkörning utan kvitto' };
  for (let i = 0; i < 7; i++) förv['arende-' + U(300 + i)] = 'saknar en modell';
  förv['arende-' + U(307)] = 'avfärda';
  for (const [id, ord] of Object.entries(förv)) {
    const r = e.hanteras.find((x) => x.id === id);
    assert(r && r.klass === 'hanteras' && r.orsak.includes(ord), id + ' hanteras: ' + (r && r.orsak));
  }
  // Tobias 2026-12-29 (ärende 1720): en skyddad merge har länk till GitHub men varken Ja eller Nej. Andra frågor är som förut.
  for (const [id, nr] of [[M1, 1100], [M2, 1101]]) {
    const r = e.hanteras.find((x) => x.id === 'ko-' + id);
    assert.equal(r.merge, true); assert.equal(r.ja + r.nej, '');
    assert.deepEqual(Array.from(r.lankar, (l) => l.url), ['https://github.com/Carneteg/Project-Zeus/pull/' + nr]);
  }
  assert.equal(e.beslut.find((r) => r.id === 'ko-' + E1).merge, false);
  assert(e.beslut.find((r) => r.id === 'ko-' + E1).orsak.includes('Ägarfråga'), 'aterupptagning är ägarens fråga');
  assert(e.beslut.find((r) => r.id === 'lage-' + POLY + '-nasta').orsak.includes('Spärr'), 'spärren kan bara ägaren häva');
  assert.equal(e.antal, 3); assert.equal(e.komplett, true, e.fel.join('; '));
  assert(etopp.includes('<span class="num">3</span> beslut väntar på dig'), 'den stora siffran är 3');
  assert(!/minst/i.test(etopp) && !etopp.includes('Arbetsläget') && !etopp.includes('vantar-inaktuell'), 'inget "minst" och ingen synkvarning i rubriken');
  assert(eh.includes('<summary>Zeus och assistenterna hanterar (12)</summary>'));
  assert(eh.includes('Bara raderna med länk till GitHub är dina') && !eh.includes('Du behöver inte göra något.'));
  const utanMerge = api.html({ ...e, hanteras: e.hanteras.filter((r) => !r.merge) });
  assert(utanMerge.includes('Du behöver inte göra något.') && !utanMerge.includes('Bara raderna med länk'));
  const ed = eh.slice(eh.indexOf('<details class="kort vantar-hanteras">'));
  assert(ed.includes('vantar-inaktuell') && ed.includes('Arbetsläget är inaktuellt'), 'gammal synk står som dämpad rad i den hopfällda gruppen');
  assert(!ed.slice(0, ed.indexOf('</details>')).includes('bk-knapp ja'), 'inga uppmaningsknappar i den hopfällda gruppen');
  api.satAntal(e);
  assert.equal(api.menyAntal().match(/>([^<]*)<\/span>$/)[1], '3', 'fliketiketten räknar bara beslut');

  // Redan mergad PR: en "Skyddad merge"-fråga visas inte alls när arbetsläget säger mergad eller stängd.
  D = agaren();
  D.zeus_arbetslage.push({ nyckel: 'pr-1100', typ: 'pr', lage: 'klar', sak: 'Mandatet', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: 1100, pr_lage: 'mergad', lank: 'https://github.com/Carneteg/Project-Zeus/pull/1100', ordning: 2, kalla: 'github', andrad_at: min(60), synkad_at: min(400) },
    { nyckel: 'pr-1101', typ: 'pr', lage: 'klar', sak: 'Stängd', ansvarig: 'tobias', vantar_pa: null, nasta: null, pr: 1101, pr_lage: 'stangd', lank: 'https://github.com/Carneteg/Project-Zeus/pull/1101', ordning: 3, kalla: 'github', andrad_at: min(60), synkad_at: min(400) });
  const em = api.bild(await api.las(), nu);
  assert(!em.rader.some((r) => r.id === 'ko-' + M1 || r.id === 'ko-' + M2), 'mergad och stängd PR: frågan visas inte');
  assert.equal(em.avgjorda, 2); assert.equal(em.hanteras.length, 10); assert.equal(em.antal, 3);
  assert(api.html(em).includes('som redan är mergad eller stängd och visas inte'), 'Källor säger varför');
  assert.equal(api.mergePr({ pr_nummer: null, bunt: 'cockpit272:1101:' + SHA }), 1101, 'PR-numret ur bunten');
  // Saknas data om PR:en visas frågan i den hopfällda gruppen, inte överst (fallet ovan, utan rad för #1100).
  assert(e.hanteras.some((r) => r.id === 'ko-' + M1) && !e.beslut.some((r) => r.id === 'ko-' + M1), 'okänt PR-läge: hopfälld');

  // Okänd källa hamnar i "Beslut för dig" (hellre synlig än gömd).
  assert.deepEqual({ ...api.klass({ kalla: 'ny_kalla', rad: { rubrik: 'x' } }) }, { klass: 'beslut', orsak: 'Okänd källa: visas hellre än göms.' });
  assert.equal(api.klass(null).klass, 'beslut'); assert.equal(api.klass({}).klass, 'beslut');
  assert.equal(api.klass({ kalla: 'arende', rad: { kalla: 'helt_ny', ansvarig: 'agaren', rubrik: 'Okänt ärende' } }).klass, 'beslut', 'okänd ärendekälla med ägaren som ansvarig: beslut');
  assert.equal(api.klass({ kalla: 'agarbeslut', rad: null }).klass, 'beslut', 'ägarfråga utan detaljer: beslut');
  assert.equal(api.klass({ kalla: 'ko', rad: { kalla: 'eskalering' } }).klass, 'beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: 'Ditt svar på C-listan' } }).klass, 'beslut', 'ett steg utan startsignal: beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'pr' } }).klass, 'beslut');
  assert.equal(api.klass({ kalla: 'agarbeslut', rad: { beslutsklass: 'teknisk' } }).klass, 'hanteras');
  assert.equal(api.klass({ kalla: 'arende', rad: { kalla: 'arende', ansvarig: 'agaren', nasta_atgard: nyckel } }).klass, 'hanteras', 'falsk nyckelfråga ur utredningen');
  // Stoppvakten kan ställa riktiga ägarfrågor: källan eller rubriken räcker inte för att gömma ärendet.
  const sv = (nasta) => api.klass({ kalla: 'arende', rad: { kalla: 'stoppvakt', ansvarig: 'agaren', rubrik: 'Zeus har stannat: uppdrag', nasta_atgard: nasta } }).klass;
  assert.equal(sv('Behöver ägaren (261, nyckel): nyckeln till leverantören saknas. Lägg till nyckeln i Växeln.'), 'beslut', 'verklig nyckelbrist: beslut');
  assert.equal(sv('Behöver ägaren (261, budget): uppdraget ryms inte i månadstaket. ÅTGÄRD: ÄGAREN ORSAK: BUDGET'), 'beslut', 'stoppvakt med budgetfråga: beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): vilken målgrupp gäller?'), 'beslut', 'stoppvakt med riktningsfråga utan avfärda: beslut');
  assert.equal(sv(null), 'beslut', 'stoppvakt utan nästa åtgärd: beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): Klart. ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING'), 'hanteras', 'stoppvakt med AVFÄRDA: hanteras');
  assert.equal(sv('Behöver ägaren (261, riktning): ## Utredning. Uppdraget är fel; avfärda uppdraget.'), 'beslut', 'riktning med "avfärda uppdraget" i fri text: beslut');
  // Bara serverns fasta text gömmer (granskningen av eae91df5, M1, M2 och L1).
  assert.equal(sv('Behöver ägaren (261, riktning): Klart. ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING.  '), 'hanteras', 'fast svans med punkt och blanksteg: hanteras');
  assert.equal(sv('Behöver ägaren (261, riktning): Alternativ A: ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING. Alternativ B: byt målgrupp. Välj.'), 'beslut', 'svansen mitt i texten: beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): Ska vi avfärda uppdraget eller byta målgrupp? Ditt val.'), 'beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): Utredningen är klar. ÅTGÄRD: ÄGAREN ORSAK: RIKTNING'), 'beslut', 'ÄGAREN som åtgärd: beslut');
  assert.equal(sv('Behöver ägaren (261, nyckel): ingen modell kan anropas hos OpenAI; nyckeln har gått ut.'), 'beslut', 'början av den fasta texten räcker inte: beslut');
  assert.equal(sv('Behöver ägaren (261, nyckel): Kontot är spärrat. Loggen säger: ingen modell kan anropas för utredningen i arbetsytan zeus.'), 'beslut', 'fast nyckeltext efter annan inledning: beslut');
  assert.equal(sv('Behöver ägaren (261, nyckel): Kontot är spärrat. Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus.'), 'beslut', 'hela den fasta nyckeltexten mitt i en annan text: beslut');
  assert.equal(sv('Behöver ägaren (999, teknisk): okänt regelnummer'), 'beslut', 'okänt regelnummer i prefixet: beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): Rekommendation: Nej – avfärda.'), 'beslut', 'riktning med "avfärda" i fri text: beslut');
  assert.equal(sv('Sammanfattning först. Behöver ägaren (261, riktning): Klart. ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING'), 'beslut', 'prefix mitt i texten: beslut');
  assert.equal(sv('Kort: ' + nyckel), 'beslut', 'fast nyckeltext mitt i texten: beslut');
  assert.equal(sv('  ' + nyckel + '  '), 'hanteras', 'fast nyckeltext med blanksteg runt: hanteras');
  assert.equal(sv('Behöver ägaren (261, nyckel): nyckeln är spärrad, så ingen modell kan anropas hos OpenAI. Byt nyckel.'), 'beslut', 'verklig nyckelbrist i fri text: beslut');
  assert.equal(sv('Behöver ägaren (261, budget): Månadstaket är nått, så ingen modell kan anropas förrän taket höjs.'), 'beslut', 'budget med samma ord: beslut');
  // Ett ärende utan ansvarig är ett beslut (L3).
  for (const rad of [null, {}, { kalla: 'arende' }, { kalla: 'stoppvakt', ansvarig: null, nasta_atgard: nyckel }, { kalla: 'moln_okvitterad', ansvarig: '' }, { kalla: 'arende', ansvarig: '  ' }])
    assert.equal(api.klass({ kalla: 'arende', rad }).klass, 'beslut', 'utan ansvarig: ' + JSON.stringify(rad));
  assert.equal(sv(nyckel), 'hanteras', 'stoppvakt med falsk nyckeltext: hanteras');
  // Orsaken läses ur serverns prefix, aldrig ur modellens fria text (granskningen B1, sondfallen).
  assert.equal(sv('Behöver ägaren (261, budget): uppdraget kostar mer. Rekommendation: Nej – avfärda uppdraget om taket inte höjs.'), 'beslut', 'budget med "avfärda" i fri text: beslut');
  assert.equal(sv('Behöver ägaren (261, nyckel): nyckeln saknas. Alternativ: ÅTGÄRD: VÄNTA tills nyckeln finns.'), 'beslut', 'nyckel med VÄNTA i fri text: beslut');
  assert.equal(sv('Behöver ägaren (261, budget): det är inte ORSAK: TEKNISK utan pengar.'), 'beslut', 'budget med TEKNISK i fri text: beslut');
  assert.equal(sv('Behöver ägaren (335, konto): kontot hos leverantören saknas.'), 'beslut', 'konto (335): beslut');
  assert.equal(sv('Behöver ägaren (261, riktning): ÅTGÄRD: VÄNTA ORSAK: TEKNISK'), 'beslut', 'riktning utan avfärda: beslut');
  assert.equal(sv('Behöver ägaren (261, kör_igen): ÅTGÄRD: KÖR_IGEN'), 'hanteras', 'kör_igen i prefixet: hanteras');
  assert.equal(sv('Behöver ägaren (261, vänta): ÅTGÄRD: VÄNTA'), 'hanteras', 'vänta i prefixet: hanteras');
  assert.equal(sv('Behöver ägaren (261, teknisk): fel i uppdraget'), 'hanteras', 'teknisk i prefixet: hanteras');
  assert.equal(sv('Behöver ägaren (261, okand): något'), 'beslut', 'okänd orsak i prefixet: beslut');
  assert.equal(sv('Kör igen. ÅTGÄRD: KÖR_IGEN'), 'beslut', 'KÖR_IGEN i fri text utan prefix: beslut');
  assert.equal(sv('Klart. ÅTGÄRD: AVFÄRDA ORSAK: TEKNISK'), 'beslut', 'fri text utan prefix: beslut');
  // Arbetslägets startsignal är smal (granskningen M3); ett affärsbeslut om start är ett beslut.
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: 'Ditt beslut om att starta betalning via Stripe' } }).klass, 'beslut', 'Stripe: beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', nasta: 'Godkänn startkapital 20 000 kr' } }).klass, 'beslut', 'startkapital: beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: 'Ditt ja att starta' } }).klass, 'hanteras', 'startsignal: hanteras');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: '  Ditt ja att starta ' } }).klass, 'hanteras', 'hela fältet efter trim');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: 'Ditt ja att starta betalning via Stripe' } }).klass, 'beslut', 'frasen som delsträng: beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', vantar_pa: 'Godkänn startsignal för kampanj för 20 000 kr' } }).klass, 'beslut', 'startsignal för pengar: beslut');
  assert.equal(api.klass({ kalla: 'arbete', rad: { typ: 'steg', nasta: 'Ditt ja att starta' } }).klass, 'beslut', 'bara fältet "väntar på" räknas');
  // Källnamn som råkar vara egenskaper på Object (granskningen L1).
  for (const kn of ['constructor', 'toString', '__proto__', 'hasOwnProperty'])
    assert.equal(api.klass({ kalla: 'arende', rad: { kalla: kn, ansvarig: 'agaren', rubrik: 'x' } }).klass, 'beslut', kn + ': beslut');
  D = agaren();
  D.zeus_arende.push({ id: U(330), kalla: 'helt_ny', ansvarig: 'agaren', status: 'oppen', rubrik: 'Ny sorts ärende', nasta_atgard: null, project_id: null, skapad_at: min(5), senast_sedd_at: min(5) });
  assert(api.bild(await api.las(), nu).beslut.some((r) => r.id === 'arende-' + U(330)), 'okänd ärendekälla står bland besluten');

  // Läsfel: kunde ägarfrågorna inte läsas syns det tydligt överst, och Skyddad merge visas då hellre som beslut.
  D = agaren(); fel = { zeus_agarbeslut: true };
  const ef = api.bild(await api.las(), nu); fel = {};
  const efh = api.html(ef);
  assert(efh.indexOf('vantar-agarfel') > 0 && efh.indexOf('vantar-agarfel') < efh.indexOf('<h2>Beslut för dig</h2>'), 'läsfelet står överst');
  assert(ef.beslut.some((r) => r.id === 'ko-' + M1), 'utan detaljer: hellre synlig');
  D = agaren(); fel = { zeus_beslutsko: true };
  const ek = api.bild(await api.las(), nu); fel = {};
  assert.equal(api.antalText(ek), '?', 'oläst kö: okänt, aldrig 0');
  assert(!api.html(ek).includes('Inget väntar på dig just nu'), 'oläst kö är aldrig "inget väntar"');

  // Tomt läge: en lugn rad och den hopfällda gruppen under.
  D = agaren();
  D.zeus_beslutsko = D.zeus_beslutsko.filter((r) => r.id !== E1);
  D.lage = [lr(EL, 'Elpriskollen'), lr(POLY, 'Polymorphic')];
  D.zeus_arende = D.zeus_arende.filter((a) => a.id !== U(308));
  const et = api.bild(await api.las(), nu), eth = api.html(et);
  assert.equal(et.beslut.length, 0); assert.equal(et.komplett, true);
  assert(eth.includes('<p class="tom vantar-tom">Inget väntar på dig just nu.</p>'), 'lugn rad');
  assert(eth.indexOf('vantar-tom') < eth.indexOf('<summary>Zeus och assistenterna hanterar (12)</summary>'), 'den hopfällda gruppen under');
  assert(eth.includes('<span class="num">0</span> beslut väntar på dig'));
  api.satAntal(et);
  assert(api.menyAntal().includes(' hidden'), 'noll beslut döljer fliketiketten');
  // Noll beslut men en källa fallerade: "?" både i rubriken och i menyn, aldrig 0 (granskningen M2, L2).
  fel = { zeus_pagar_nu: true };
  const eo = api.bild(await api.las(), nu); fel = {};
  assert.equal(eo.antal, 0); assert.equal(eo.komplett, false);
  assert.equal(api.antalText(eo), '?');
  assert(api.html(eo).includes('<span class="num">?</span> beslut väntar på dig'), 'rubriken säger ?');
  assert(!api.html(eo).includes('Inget väntar på dig just nu'), 'inget lugnt tomt läge vid läsfel');
  api.satAntal(eo);
  assert(api.menyAntal().includes('>?</span>') && !api.menyAntal().includes(' hidden'), 'menyn säger ? och döljs inte');

  // XSS: rubrik, nästa åtgärd och projektnamn med <script> escapas, i båda grupperna.
  D = agaren();
  D.zeus_beslutsko[0].rubrik = '<script>alert(1)</script>';
  D.zeus_arende[0].rubrik = 'Zeus har stannat: <script>alert(2)</script>';
  D.zeus_arende[0].nasta_atgard = nyckel + ' <img src=x onerror=alert(3)>';
  D.lage[1].nasta_steg = '<script>alert(4)</script>';
  const ex = api.html(api.bild(await api.las(), nu));
  assert(!/<script|<img/i.test(ex), 'ingen rå tagg i sidan');
  for (const n of [1, 2, 4]) assert(ex.includes('&lt;script&gt;alert(' + n + ')&lt;/script&gt;'), 'escapad ' + n);
  assert(ex.includes('&lt;img src=x onerror=alert(3)&gt;'));
  D = data();

  // 3. Sortering utan NaN och tidsgräns.
  assert.equal(api.cmp(null, null), 0); assert(api.cmp(min(5), null) < 0); assert(api.cmp(null, min(5)) > 0); assert(api.cmp(min(10), min(5)) < 0);
  hang = { zeus_arende: true };
  const gammalTimeout = ctx.setTimeout;
  ctx.setTimeout = (f) => { f(); return 1; };
  await assert.rejects(api.lasGrans(5), /tog för lång tid/, 'en läsning som hänger ger okänt');
  ctx.setTimeout = gammalTimeout; hang = {};

  // 4. Vyn och menyns antal, utan någon skrivning. 420: antalet och klassningen är källans (zeus_agarlage); sidan räknar
  // inte själv. Källan byggs här med samma poster som sidans rader, så att paritet prövas.
  const kallaAv = (b, antal) => ({ ...agarlage(), vantar: { antal, hanteras: b.hanteras.length, osakra: 0, avgjorda: 0, agarfragor_lasta: true, projekt_utan_lage: 0,
    kallor: { ko: 0, lage: 0, drift: 0, arbete: 0, arende: 0 },
    poster: b.rader.map((r) => ({ nyckel: r.id, kalla: r.id.split('-')[0], klass: r.klass, orsak: r.orsak || '', osaker: !!r.osaker })) } });
  const b420 = api.bild(await api.las(), nu);
  D.agarlage = kallaAv(b420, b420.antal);
  api.satRutt(api.rutt.vantar);
  await api.vy();
  assert(element('vy').innerHTML.includes('<span class="num">13</span> beslut väntar på dig') && element('vy').innerHTML.includes('vantar-rad'), 'vyn ritas med källans antal');
  assert(!element('vy').innerHTML.includes('Inte i källan'), 'varje rad finns i källan');
  assert(api.menyAntal().includes('>13</span>') && !api.menyAntal().includes('hidden'), 'menyns antal är källans');
  // En av sidans egna listor fallerar: antalet är fortfarande källans, aldrig sidans egen räkning.
  fel = { zeus_arende: true };
  await api.vy();
  assert(api.menyAntal().includes('>13</span>') && element('vy').innerHTML.includes('<span class="num">13</span> beslut väntar på dig'), 'antalet följer källan, inte sidans listor');
  // En rad som källan inte har räknas inte.
  fel = {};
  D.agarlage = { ...D.agarlage, vantar: { ...D.agarlage.vantar, antal: 12, poster: D.agarlage.vantar.poster.filter((p) => p.nyckel !== 'drift-357') } };
  await api.vy();
  assert(element('vy').innerHTML.includes('Inte i källan · räknas inte') && api.menyAntal().includes('>12</span>'), 'en rad utanför källan räknas inte');
  fel = { agarlage: true };
  await api.vy();
  assert(api.menyAntal().includes('>?</span>') && element('vy').innerHTML.includes('<span class="num">?</span> beslut väntar på dig'), 'oläst källa ger "?" i menyn och fliken, aldrig 0');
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
  D = { zeus_beslutsko: [], zeus_agarbeslut: [], lage: [], zeus_byggplaner: [], board_projects: [], zeus_pagar_nu: [], zeus_arbetslage: [], zeus_arende: [], agarlage: agarlage({ vantar: 0, hanteras: 0 }) };
  await api.vy();
  assert(element('vy').innerHTML.includes('Inget väntar på dig just nu.'), 'tomt när allt lästes: ' + element('vy').innerHTML.slice(0, 300));
  assert(api.menyAntal().includes(' hidden'), 'verifierat noll döljer menyns antal');
  assert.deepEqual(skrivningar, [], 'fliken skriver aldrig');
  assert(lasRpc.length > 0 && lasRpc.every((n) => n === 'zeus_projektens_lage' || n === 'zeus_agarlage'), 'bara läs-RPC:erna för projektens läge och källan (420)');
  assert(!/sb\.rpc\(|\.insert\(|\.update\(|\.upsert\(|\.delete\(/.test(fs.readFileSync(path.join(__dirname, 'v3/src/js/41c-vantar.js'), 'utf8')), 'ingen skrivväg i källan');
  // Klartext (Tobias 2026-12-18: "these are impossible for me to understand"): rubrik i vardagsord, ID:n och
  // interna märkningar under Detaljer, originalet oförändrat där. Texterna nedan är de som stod på Idag i drift.
  {
    const st = api.klartext({ kalla: 'Ärende', rubrik: 'Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA] IDE 9d5cdb11-9614-401b-9e38-bdb822b3a3d2 Analysen är klar och idén väntar på ägarens beslut. Rita idéns systemkarta',
      gor: 'Rätta orsaken i Zeus och lös ärendet (zeus_utredning_klar eller zeus_arende_uppdatera): UTREDNING 261 — ärende 9c5b1f4e' });
    assert(!/TEXTLÄGE|SYSTEMKARTA|9d5cdb11|IDE /.test(st.rubrik), 'inga interna märkningar eller ID:n i rubriken: ' + st.rubrik);
    assert(st.rubrik.startsWith('Zeus har fastnat på ”Analysen är klar'), st.rubrik);
    assert(/Claudes uppgift/.test(st.varfor) && /^Inget för dig/.test(st.gor), 'ett fel i Zeus sägs vara Claudes, inte ägarens');
    assert(!/zeus_|261/.test(st.gor), 'inga funktionsnamn i Gör så här');
    const sf = api.klartext({ kalla: 'Ärende', rubrik: 'Styrningsflagga i Växeln', gor: 'Utred händelsen och välj nästa åtgärd inom mandatet.' });
    assert(/AI-modell stoppade/.test(sf.rubrik), 'styrningsflaggan i klartext');
    const dr = api.klartext({ kalla: 'Drift-ja', rubrik: 'Migration 383 väntar på ditt ja', gor: 'Läs migrationens SQL och svara i chatten: "ja 383 <sha>"' });
    assert(dr.rubrik.includes('(nr 383)') && !/sha|SQL/.test(dr.gor), 'drift-ja utan sha och SQL: ' + dr.gor);
    const pr = api.klartext({ kalla: 'PR', rubrik: '#1644 · DRIFT_JA: drift-ja för 483 (städning av Cockpits PR-ärenden)', gor: 'x' });
    assert(/^Godkänn ändring i Zeus – Tillstånd att installera/.test(pr.rubrik), pr.rubrik);
    const rad = (n) => ({ id: 'drift-' + n, kalla: 'Drift-ja', klass: 'beslut', niva: 'zeus', rubrik: 'Migration ' + n + ' väntar på ditt ja', gor: 'ja ' + n, tid: min(n), lankar: [] });
    const gh = api.driftGrupp([rad(383), rad(391), { ...rad(1), id: 'arende-x', kalla: 'Ärende', rubrik: 'Zeus har stannat: <b>x</b>' }]);
    assert.equal((gh.match(/data-vantar=/g) || []).length, 2, 'två drift-ja blir ett kort, ärendet sitt eget');
    assert(gh.includes('2 färdiga ändringar i Zeus databas') && gh.includes('Nummer: 383, 391'), 'gruppen nämner antal och nummer');
    assert(gh.includes('Originaltext: Zeus har stannat: &lt;b&gt;x&lt;/b&gt;') && !gh.includes('<b>x</b>'), 'originalet under Detaljer, escapat');
    assert.equal((api.driftGrupp([rad(383)]).match(/data-vantar="drift-383"/g) || []).length, 1, 'en ensam drift-ja är ett vanligt kort');
    const go = api.driftGrupp([{ ...rad(383), osaker: true, ejIKallan: true }, rad(391), rad(1003)]);
    assert(go.includes('data-vantar="drift-383"') && go.includes('Inte i källan · räknas inte'), 'en osäker drift-ja grupperas inte och behåller sitt märke');
    assert(go.includes('2 färdiga ändringar') && go.includes('Nummer: 391, 1003'), 'gruppen räknar bara säkra rader, fyrsiffriga nummer hela');
    assert(api.klartext({ id: 'drift-1003', kalla: 'Drift-ja', rubrik: 'Migration 1003 väntar på ditt ja' }).rubrik.includes('(nr 1003)'), 'fyrsiffrigt nummer');
    assert.equal(api.klartext({ kalla: 'Byggplan', rubrik: 'Byggplan version 2 är föreslagen', beskrivning: 'Planen är på 30 kr.', gor: 'x' }).varfor, 'Planen är på 30 kr.', 'beskrivningen står kvar som varför');
    assert(api.klartext({ kalla: 'PR', rubrik: '#12 · X5: något', beskrivning: 'Väntar på: Ditt ja', gor: 'Granska och merga.' }).gor.includes('Granska'), 'PR:ens eget nästa steg visas');
  }
  console.log('test-v3-vantar: ok');
})().catch((e) => { console.error(e); process.exit(1); });
