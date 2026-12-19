// Kommandobryggan v3: skalet likt PandaOS (69b-skal.js, steg 5, Tobias 2026-12-19 "gör det"). Ikonraden bär alla
// områden, temaknappen och Inställningar; brödsmulan säger var du är och länkar alla led utom det sista; växeln
// leder till Zeus-nivån eller det öppna projektet. Projektnamn escapas och okänt namn sägs som "Projekt".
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
vm.runInContext(kod + ';this.smulor=skalSmulorHtml;this.vaxel=skalVaxelHtml;this.rad=skalIkonradHtml;this.RUTT=RUTT;'
  + 'this.satt=m=>{prRailModell=m;};', ctx);
const P = '00000000-0000-4000-8000-000000000009', Q = '00000000-0000-4000-8000-000000000003';
const R = ctx.RUTT;
ctx.satt({ projekt: [{ id: P, name: 'Refraim: bolagets sida', farg: '#4a72f5' }, { id: Q, name: '<b>Pant</b>', farg: '#e5783a' }] });

// Brödsmulan på Zeus-nivå: Zeus › sidan, där bara Zeus är länk.
let h = ctx.smulor(R.idag, null);
assert.match(h, /<a href="#idag">Zeus<\/a>/);
assert.match(h, /<span aria-current="page">Idag<\/span>/);
assert.strictEqual((h.match(/<li>/g) || []).length, 2, 'Idag har inget områdesled utöver sig själv');
h = ctx.smulor(R.beslut, null);
assert.match(h, /<span aria-current="page">Beslut<\/span>/);
assert.strictEqual((h.match(/aria-current/g) || []).length, 1, 'bara sista ledet är aktuell sida');
h = ctx.smulor(R.cockpit, null);
assert.match(h, /aria-current="page">Zeus live</);
// Projektnivå: Zeus › Projekt › namn › Översikt, namnet utan undertitel efter kolon.
h = ctx.smulor(R.projektsida, P);
assert.match(h, /<a href="#idag">Zeus<\/a>.*<a href="#portfolj">Projekt<\/a>.*<a href="#projektsida\/00000000-0000-4000-8000-000000000009">Refraim<\/a>.*aria-current="page">Översikt</s);
assert.ok(!h.includes('bolagets sida'));
h = ctx.smulor(R.projektsida, Q);
assert.ok(!h.includes('<b>Pant</b>'), 'namnet escapas');
assert.match(h, /&lt;b&gt;Pant&lt;\/b&gt;/);
h = ctx.smulor(R.projektsida, '00000000-0000-4000-8000-0000000000ff');
assert.match(h, /#projektsida\/00000000-0000-4000-8000-0000000000ff">Projekt<\/a>/, 'okänt namn sägs som Projekt');

// Växeln.
h = ctx.vaxel(R.idag, P);
assert.match(h, /role="group" aria-label="Nivå"/);
assert.match(h, /<a href="#idag" aria-current="true">Zeus<\/a>/);
assert.match(h, /href="#projektsida\/00000000-0000-4000-8000-000000000009">.*Refraim<\/a>/);
assert.match(h, /--pr-farg:#4a72f5/);
h = ctx.vaxel(R.projektsida, P);
assert.match(h, /<a href="#idag">Zeus<\/a>/);
assert.match(h, /href="#projektsida\/[^"]+" aria-current="true">/);
h = ctx.vaxel(R.idag, null);
assert.match(h, /<a href="#portfolj">Projekt<\/a>/, 'utan öppnat projekt leder växeln till alla projekt');

// Ikonraden: alla områden, tema och inställningar, med namn för skärmläsare och aktuell sida markerad.
h = ctx.rad(R.agenter);
for (const [href, namn] of [['#idag', 'Idag'], ['#cockpit', 'Zeus live'], ['#beslut', 'Beslut'], ['#portfolj', 'Projekt'],
  ['#agenter', 'Agenter'], ['#ekonomi', 'Ekonomi'], ['#teknik', 'Teknik'], ['#zeus/installningar', 'Inställningar']])
  assert.ok(h.includes('href="' + href + '" aria-label="' + namn + '"'), namn + ' finns i ikonraden');
assert.match(h, /data-skal-tema aria-label="Byt mellan ljust och mörkt"/);
assert.strictEqual((h.match(/aria-current=/g) || []).length, 1);
assert.match(h, /href="#agenter" aria-label="Agenter" title="Agenter" aria-current="page"/);

// Ägarens krav (tests/test_projekt_rail_overlap.py): innehållet minst 1600 px brett på 1920. Ikonrad + meny ska
// alltså lämna plats: 1920 − ikonrad − meny − sidmarginal ≥ 1600.
const css = fs.readFileSync(path.join(__dirname, 'v3/src/css/12-arbetsyta.css'), 'utf8');
const ikon = +css.match(/--ikonrad:(\d+)px/)[1], sido = +css.match(/--ikonrad:\d+px;--sidobredd:(\d+)px/)[1];
assert.ok(1920 - ikon - sido - 56 >= 1600, 'ikonrad ' + ikon + ' + meny ' + sido + ' lämnar för lite plats');
console.log('test-v3-skal: OK');
