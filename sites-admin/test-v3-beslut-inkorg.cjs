// Kommandobryggan v3: Beslut som inkorg (41-beslut.js, Tobias 2026-12-19 "likt PandaOS", steg 3). Listan till vänster
// pekar ut korten till höger; inget kort döljs och svaren ges på korten med samma spärrar som förut.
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
vm.runInContext(kod + ';this.index=beslutIndexHtml;this.kort=beslutKort;this.valj=id=>{beslutValt=id;};this.ga=gaTillBeslut;this.valt=()=>beslutValt;', ctx);

const rad = (id, rubrik, niva, extra = {}) => ({ id, rubrik, niva, kalla: 'agarbeslut', skapad_at: '2026-12-19T10:00:00Z', prioritet: 'normal', ...extra });
const a = rad('11111111-1111-4111-8111-111111111111', 'Merga kvitto 219', 'zeus');
const b = rad('22222222-2222-4222-8222-222222222222', 'Pant står <still>', 'projekt', { projekt: 'Pant:abc', prioritet: 'hog' });

// 1. En fråga: ingen lista, bara kortet.
assert.strictEqual(ctx.index([a]), '');
// 2. Två frågor: en rad per fråga, i given ordning, med nivå, källa och prioritet; texten escapas.
const h = ctx.index([b, a]);
assert.match(h, /2 frågor väntar/);
const ids = [...h.matchAll(/data-beslut-ga="([^"]+)"/g)].map(m => m[1]);
assert.strictEqual(JSON.stringify(ids), JSON.stringify([b.id, a.id]), 'samma ordning som korten');
assert.match(h, /Pant · Ägarbeslut/);
assert.match(h, /<b>hög<\/b>/);
assert.match(h, /&lt;still&gt;/);
assert.doesNotMatch(h, /<still>/);
assert.doesNotMatch(h, /aria-current/, 'inget valt från början');
assert.doesNotMatch(h, /data-svar/, 'listan svarar inte på något');
// 3. Den valda raden och det valda kortet markeras; kortets svarsknappar finns kvar.
ctx.valj(a.id);
assert.match(ctx.index([b, a]), new RegExp('data-beslut-ga="' + a.id + '" aria-current="true"'));
const k = ctx.kort(a);
assert.match(k, /class="beslut niva-zeus vald"/);
assert.match(k, /data-svar="ja"/);
assert.match(k, /data-svar="nej"/);
assert.doesNotMatch(ctx.kort(b), / vald"/);

// 4. Klicket i listan: rätt kort markeras och får fokus, rätt rad får aria-current; okänt id ändrar ingenting.
const klasser = () => { const s = new Set(); return { add: c => s.add(c), remove: c => s.delete(c), has: c => s.has(c) }; };
const h2 = () => ({ attr: {}, fokus: 0, setAttribute(k, v) { this.attr[k] = v; }, focus() { this.fokus++; } });
const fKort = id => ({ dataset: { id }, classList: klasser(), rubrik: h2(), rullad: 0, scrollIntoView() { this.rullad++; }, querySelector(q) { return q === 'h2' ? this.rubrik : null; } });
const fKnapp = id => ({ dataset: { beslutGa: id }, attr: {}, setAttribute(k, v) { this.attr[k] = v; }, removeAttribute(k) { delete this.attr[k]; } });
const kortA = fKort(a.id), kortB = fKort(b.id), knappA = fKnapp(a.id), knappB = fKnapp(b.id);
ctx.document.getElementById = id => id === 'vy' ? { querySelectorAll(q) {
  if (q === '.beslut-lista .beslut') return [kortB, kortA];
  if (q === '.beslut-lista .beslut.vald') return [kortB, kortA].filter(k => k.classList.has('vald'));
  if (q === '[data-beslut-ga]') return [knappB, knappA];
  return []; } } : el();
ctx.valj(null);
assert.strictEqual(ctx.ga('okänt-id'), false);
assert.strictEqual(ctx.valt(), null, 'okänt id väljer inget');
assert.strictEqual(ctx.ga(b.id), true);
assert.ok(kortB.classList.has('vald') && !kortA.classList.has('vald'));
assert.strictEqual(knappB.attr['aria-current'], 'true');
assert.strictEqual(kortB.rubrik.fokus, 1, 'fokus till kortets rubrik');
assert.strictEqual(kortB.rullad, 1);
assert.strictEqual(ctx.ga(a.id), true);
assert.ok(kortA.classList.has('vald') && !kortB.classList.has('vald'), 'det förra kortet tappar markeringen');
assert.strictEqual(knappA.attr['aria-current'], 'true');
assert.strictEqual(knappB.attr['aria-current'], undefined);
assert.strictEqual(ctx.valt(), a.id);
// 5. Klickhanteraren skickar listans klick till gaTillBeslut och inte till ett svar.
const src = fs.readFileSync(path.join(__dirname, 'v3/src/js/41-beslut.js'), 'utf8');
assert.match(src, /closest\?\.\('\[data-beslut-ga\]'\);if\(ga\)\{gaTillBeslut\(ga\.dataset\.beslutGa\);return;\}/);

console.log('test-v3-beslut-inkorg: ok');
