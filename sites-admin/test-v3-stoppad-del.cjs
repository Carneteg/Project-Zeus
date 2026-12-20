// Kommandobryggan v3: "Öppna →" för en stoppad del (Tobias 2026-12-20: länken under Just nu i Arbetsrummet gick inte
// att öppna). En stoppad del ("Ta ställning till den stoppade del N", 308/313) leder till projektets Styrning, där
// byggordrarna står med utfall. En länk till sidan man redan står på visas inte.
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
vm.runInContext(kod + ';this.href=lageVantarHref;this.puls=pulsLang;this.arbLank=arbVantarLank;', ctx);
const P = '88e3febe-1804-4b0b-8b2f-d09e136b9068';
const stopp = { kalla: 'nasta_steg', id: null, rubrik: 'Ta ställning till den stoppade del 1: Intäktsmodell', skapad_at: null };
const mal = { kalla: 'nasta_steg', id: null, rubrik: 'Sätt ett mätbart mål', skapad_at: null };
// Vart länken leder.
assert.strictEqual(ctx.href(stopp, P), '#projekt/' + P + '/styrning');
assert.strictEqual(ctx.href(mal, P), '#projekt/' + P + '/arbetsrum');
assert.strictEqual(ctx.href(stopp, null), '#portfolj');
assert.strictEqual(ctx.href({ kalla: 'arende' }, P), '#cockpit');
assert.strictEqual(ctx.href({ kalla: 'agarbeslut' }, P), '#beslut');
// Just nu i Arbetsrummet (projektets läge blockerat hos ägaren med en stoppad del).
const lr = { project_id: P, lage: 'blockerad', vem: 'tobias', station: 'bygg', vantar_pa_dig: [], nasta_steg: stopp.rubrik, sedan: null, motsagelser: [] };
ctx.location.hash = '#projekt/' + P + '/arbetsrum';
let h = ctx.puls(P, { lageRad: lr, ko: [] });
assert.match(h, /Väntar på dig:<\/b> Ta ställning till den stoppade del 1/);
assert.match(h, new RegExp('<a href="#projekt/' + P + '/styrning">Öppna →</a>'), 'stoppad del leder till Styrning');
// Ett nästa steg som leder till sidan du står på får ingen död länk.
h = ctx.puls(P, { lageRad: { ...lr, lage: 'vantar_dig', vem: 'tobias', nasta_steg: mal.rubrik }, ko: [] });
assert.match(h, /Sätt ett mätbart mål/);
assert.doesNotMatch(h, /Öppna →/, 'ingen länk till samma sida');
ctx.location.hash = '#projekt/' + P;
h = ctx.puls(P, { lageRad: { ...lr, lage: 'vantar_dig', vem: 'tobias', nasta_steg: mal.rubrik }, ko: [] });
assert.doesNotMatch(h, /Öppna →/, '#projekt/<id> är också Arbetsrummet');
ctx.location.hash = '#projekt/00000000-0000-4000-8000-000000000001/arbetsrum';
h = ctx.puls(P, { lageRad: { ...lr, lage: 'vantar_dig', vem: 'tobias', nasta_steg: mal.rubrik }, ko: [] });
assert.match(h, /Öppna →/, 'ett annat projekts Arbetsrum är en annan sida');
ctx.location.hash = '#idag';
h = ctx.puls(P, { lageRad: { ...lr, lage: 'vantar_dig', vem: 'tobias', nasta_steg: mal.rubrik }, ko: [] });
assert.match(h, new RegExp('<a href="#projekt/' + P + '/arbetsrum">Öppna →</a>'), 'från en annan sida leder länken till Arbetsrum');
// Arbetsrummets egen rad: stoppad del får länk till Styrning, andra nästa steg ingen länk.
assert.match(ctx.arbLank(stopp, P), new RegExp('href="#projekt/' + P + '/styrning">Öppna Styrning →'));
assert.strictEqual(ctx.arbLank(mal, P), '');
// Väntar på dig-listan: texten och knappen säger båda Styrning för en stoppad del.
const v41 = fs.readFileSync(path.join(__dirname, 'v3/src/js/41c-vantar.js'), 'utf8');
assert.match(v41, /lageStoppadDel\(v\)\?'En del i bygget är stoppad\. Öppna projektets Styrning/);
console.log('test-v3-stoppad-del: OK');
