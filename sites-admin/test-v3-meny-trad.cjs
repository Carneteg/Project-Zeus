// Kommandobryggan v3: sidomenyn som träd (69-meny-trad.js, arbetsytan steg 2, Tobias 2026-12-14). Zeus-nivån står
// överst med de fyra valen; projekten står under som träd. Bara det öppna projektet fälls ut med Översikt, Teknik,
// Produktförslag och platsen för Öppna produkten. Okänt antal visas som "?", aldrig 0. Namn escapas.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const el = () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}), rpc: async () => ({}) }),
  document: { getElementById: el, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.trad=menyTradProjektHtml;this.RUTT=RUTT;', ctx);
const P1 = '00000000-0000-4000-8000-000000000001', P2 = '00000000-0000-4000-8000-000000000002';
const m = { zeusAntal: 1, fel: false, projekt: [
  { id: P1, name: 'Elpriskollen: elpris per timme', farg: '#4a72f5', steg: 'Station 4 av 5 · Bygg', antal: 2 },
  { id: P2, name: '<b>Pant</b>', farg: '#e5783a', steg: 'Station 1 av 5', antal: null }] };

// Zeus-nivå: inga projekt fällda ut, men alla listade med namn utan undertitel efter kolon.
let h = ctx.trad(m, ctx.RUTT.idag, null);
assert.match(h, /href="#projektsida\/00000000-0000-4000-8000-000000000001"/);
assert.match(h, /<strong>Elpriskollen<\/strong>/);
assert.doesNotMatch(h, /meny-trad-under/);
assert.ok(!h.includes('<b>Pant</b>'), 'namnet escapas');
assert.match(h, /aria-label="Antal okänt"[^>]*>\?</, 'okänt antal är ?, inte 0');
// Projektnivå: bara det valda projektet fälls ut, med aktuell sida markerad.
h = ctx.trad(m, ctx.RUTT.projektsida, P1);
assert.strictEqual((h.match(/meny-trad-under/g) || []).length, 1);
assert.match(h, /class="meny-trad-projekt oppen"/);
assert.match(h, /href="#projektsida\/[^"]+" aria-current="page">Översikt/);
assert.strictEqual((h.match(/aria-current="page"/g) || []).length, 1, 'bara Översikt är aktuell sida, inte raden också');
assert.match(h, /aria-label="Elpriskollen: elpris per timme, Station 4 av 5 · Bygg, 2 beslut väntar"/, 'raden bär hela namnet och antalet för skärmläsare');
assert.match(h, /aria-label="&lt;b&gt;Pant&lt;\/b&gt;, Station 1 av 5, Antal okänt"/, 'okänt antal sägs som okänt, namnet escapas');
assert.match(h, /href="#projekt\/00000000-0000-4000-8000-000000000001\/teknik">Teknik/);
assert.match(h, /data-produkt-plats="00000000-0000-4000-8000-000000000001"/);
h = ctx.trad(m, ctx.RUTT['projekt/arbetsrum'], P1);
assert.match(h, /\/teknik" aria-current="true">Teknik/, 'en teknisk vy markerar Teknik');
// Tomt, fel och laddning.
assert.match(ctx.trad(null, ctx.RUTT.idag, null), /Läser projekten/);
assert.match(ctx.trad({ fel: true, projekt: [] }, ctx.RUTT.idag, null), /kunde inte läsas/);
assert.match(ctx.trad({ fel: false, projekt: [] }, ctx.RUTT.idag, null), /Inga aktiva projekt/);
console.log('test-v3-meny-trad: OK');
require('./test-v3-skal.cjs');
require('./test-v3-stoppad-del.cjs');
