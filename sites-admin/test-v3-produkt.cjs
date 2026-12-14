// Kommandobryggan v3: Öppna produkten (68-produkt.js, Tobias 2026-12-14). Knappen öppnar bara en https-adress ur
// zeus_projekt_drift.url, aldrig javascript:, http: eller en adress med inloggningsuppgifter. Saknas adressen står
// "Ingen produkt än"; kan vyn inte läsas står "Produktens adress okänd". Admin och testkund visas som "finns inte än".
// Kör den byggda sidan i en vm med en låtsasklient, som test-v3-beslut-klartext.cjs.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const platser = [];
let dialog = null, lyssnare = null;
const el = () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}), rpc: async () => ({}) }),
  document: { getElementById: id => (id === 'produktDialog' ? dialog : el()), addEventListener(t, f) { if (t === 'click') lyssnare = f; }, hidden: false, title: '', activeElement: null,
    body: { appendChild(d) { dialog = d; } }, createElement: () => ({ setAttribute() {}, classList: { add() {} }, showModal() { this.oppen = true; }, close() { this.oppen = false; } }),
    querySelectorAll: s => (s === '[data-produkt-plats]' ? platser : []) },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.saker=produktSakerUrl;this.plats=produktPlatsHtml;this.fyll=produktFyll;this.nollstall=()=>{produktUrler=null;produktLasning=null;produktFelTid=0;};'
  + 'this.lasVyStub=f=>{lasVy=f;};', ctx);

// 1. Bara https utan inloggningsuppgifter.
assert.strictEqual(ctx.saker('https://zeus-elpriskollen.vercel.app'), 'https://zeus-elpriskollen.vercel.app/');
for (const u of ['javascript:alert(1)', 'http://exempel.se', 'https://a:b@exempel.se', 'data:text/html,x', '', null, 42, 'inte en adress'])
  assert.strictEqual(ctx.saker(u), null, String(u));
// 2. Platshållaren escapar id:t.
assert.ok(!ctx.plats('"><script>').includes('<script>'));

(async () => {
  const P1 = '00000000-0000-4000-8000-000000000001', P2 = '00000000-0000-4000-8000-000000000002', P3 = '00000000-0000-4000-8000-000000000003';
  const ny = pid => ({ isConnected: true, dataset: { produktPlats: pid }, innerHTML: '' });
  // 3. Läst vy: adress ger knapp, null eller osäker adress ger "Ingen produkt än".
  ctx.lasVyStub(async namn => { assert.strictEqual(namn, 'zeus_projekt_drift'); return [
    { project_id: P1, projekt: 'Elpriskollen: elpris per timme', url: 'https://zeus-elpriskollen.vercel.app' },
    { project_id: P2, projekt: 'Pant', url: null },
    { project_id: P3, projekt: 'Farlig', url: 'javascript:alert(1)' }]; });
  platser.push(ny(P1), ny(P2), ny(P3));
  await ctx.fyll();
  assert.match(platser[0].innerHTML, /data-produkt-oppna="00000000-0000-4000-8000-000000000001"/);
  assert.match(platser[0].innerHTML, /Öppna produkten/);
  assert.match(platser[1].innerHTML, /Ingen produkt än/);
  assert.doesNotMatch(platser[1].innerHTML, /data-produkt-oppna/);
  assert.match(platser[2].innerHTML, /Ingen produkt än/);
  // 4. Dialogen: besökarlänken öppnar adressen i ny flik utan opener; admin och testkund är inga länkar.
  lyssnare({ target: { closest: s => (s === '[data-produkt-oppna]' ? { dataset: { produktOppna: P1 } } : null) }, preventDefault() {} });
  assert.ok(dialog && dialog.oppen, 'dialogen öppnas');
  assert.match(dialog.innerHTML, /Öppna Elpriskollen</);
  assert.match(dialog.innerHTML, /href="https:\/\/zeus-elpriskollen\.vercel\.app\/" target="_blank" rel="noopener noreferrer"/);
  assert.strictEqual((dialog.innerHTML.match(/href=/g) || []).length, 1, 'bara besökarlänken är en länk');
  assert.match(dialog.innerHTML, /ingen adminingång registrerad/);
  assert.match(dialog.innerHTML, /Inga lösenord eller nycklar/);
  assert.match(dialog.innerHTML, /rel="noopener noreferrer" autofocus>/, 'besökarlänken får fokus');
  lyssnare({ target: { closest: s => (s === '[data-produkt-stang]' ? {} : null) } });
  assert.ok(!dialog.oppen, 'Stäng stänger');
  // Klick på bakgrunden (utanför rutan) stänger; klick inne i rutans egen ram gör det inte.
  dialog.getBoundingClientRect = () => ({ left: 100, right: 500, top: 100, bottom: 400 });
  dialog.showModal();
  lyssnare({ target: Object.assign(dialog, { closest: () => null }), clientX: 120, clientY: 120 });
  assert.ok(dialog.oppen, 'klick i rutans ram stänger inte');
  lyssnare({ target: dialog, clientX: 20, clientY: 20 });
  assert.ok(!dialog.oppen, 'klick på bakgrunden stänger');
  // 5. Kan vyn inte läsas är adressen okänd, inte "ingen produkt".
  ctx.nollstall();
  ctx.lasVyStub(async () => { throw new Error('zeus_projekt_drift: kunde inte läsas'); });
  platser.length = 0; platser.push(ny(P1));
  await ctx.fyll();
  assert.match(platser[0].innerHTML, /Produktens adress okänd/);
  // 5b. Efter ett fel läser omritningen inte om direkt (en minuts paus), så att varje omritning inte gör ett anrop.
  let anrop = 0;
  ctx.lasVyStub(async () => { anrop++; return []; });
  await ctx.fyll();
  assert.strictEqual(anrop, 0, 'ingen ny läsning inom en minut efter ett fel');
  assert.match(platser[0].innerHTML, /Produktens adress okänd/);
  // 6. Projekt som saknas i den lästa vyn: adressen är okänd, inte "ingen produkt".
  ctx.nollstall();
  ctx.lasVyStub(async () => [{ project_id: P2, projekt: 'Pant', url: null }]);
  platser.length = 0; platser.push(ny(P1));
  await ctx.fyll();
  assert.match(platser[0].innerHTML, /Produktens adress okänd/);
  // 7. Vit knapptext mot knappgradienten i 12-arbetsyta.css: minst 4,5 längs hela gradienten i båda teman.
  const css = fs.readFileSync(path.join(__dirname, 'v3/src/css/12-arbetsyta.css'), 'utf8');
  const par = namn => { const m = new RegExp('--' + namn + ':light-dark\\((#[0-9a-f]{6}),(#[0-9a-f]{6})\\)').exec(css); assert.ok(m, namn); return [m[1], m[2]]; };
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  const lum = c => { const l = c.map(x => { x /= 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; }); return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]; };
  const [a1, a2] = par('fk-knapp'), [b1, b2] = par('ay-knapp-2');
  assert.match(css, /linear-gradient\(135deg,var\(--fk-knapp\),var\(--ay-knapp-2\)\)/);
  for (const [x, y] of [[a1, b1], [a2, b2]]) for (let t = 0; t <= 1; t += 0.1) {
    const c = rgb(x).map((v, i) => v + (rgb(y)[i] - v) * t);
    const k = 1.05 / (lum(c) + 0.05);
    assert.ok(k >= 4.5, 'kontrast ' + k.toFixed(2) + ' mellan ' + x + ' och ' + y);
  }
  // 8. light-dark() bär bara färger: skuggvärden får inte stå i light-dark().
  assert.doesNotMatch(css, /light-dark\(0 /);
  console.log('test-v3-produkt: OK');
})().catch(e => { console.error(e); process.exit(1); });
