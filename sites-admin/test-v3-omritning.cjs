// Kommandobryggan v3: den schemalagda omritningen (var 20:e sekund) nollställer inte det ägaren gjort, och
// vybyte visar sparat innehåll direkt med en laddningsindikator utanför #vy (#509).
// Kör den byggda sidan i en vm med en liten låtsas-DOM: #vy tolkar <details> ur sin innerHTML så att
// open-läget kan läsas, sättas och följa med tillbaka ut i innerHTML.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

function setup() {
  const noder = new Map(), intervall = [], callbacks = new Map();
  const attr = () => { const a = new Map(); return { setAttribute: (k, v) => a.set(k, String(v)), removeAttribute: (k) => a.delete(k), getAttribute: (k) => (a.has(k) ? a.get(k) : null), harAttr: (k) => a.has(k) }; };
  const enkel = (id) => ({ id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} }, ...attr() });
  // #vy: <details> i innerHTML blir objekt med open, summary och en plats i texten.
  const vy = enkel('vy');
  let mall = '', kort = [];
  Object.defineProperty(vy, 'innerHTML', {
    get: () => mall.replace(/<details#(\d+)>/g, (_, i) => '<details' + (kort[i].open ? ' open' : '') + '>'),
    set: (h) => {
      kort = [];
      mall = String(h).replace(/<details([^>]*)>(?:<summary>(.*?)<\/summary>)?/g, (m, a, s) => {
        kort.push({ open: /\bopen\b/.test(a), summary: s || '' });
        return '<details#' + (kort.length - 1) + '>' + (s === undefined ? '' : '<summary>' + s + '</summary>');
      });
    },
  });
  vy.querySelectorAll = (sel) => (sel === 'details' ? kort.map((k) => Object.assign(k, { querySelector: (q) => (q === 'summary' ? { textContent: k.summary } : null) })) : []);
  vy.parentNode = { insertBefore(nod, fore) { assert.equal(fore, vy); noder.set(nod.id, nod); } };
  noder.set('vy', vy);
  const nod = (id) => {
    if (id === 'vyStatus') return noder.get(id) || null; // finns inte i layouten; skapas av koden
    if (!noder.has(id)) noder.set(id, enkel(id));
    return noder.get(id);
  };
  const window = { scrollY: 0, scrollX: 0, addEventListener() {}, scrollTo(x, y) { this.scrollX = x; this.scrollY = y; } };
  const document = { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, createElement: (t) => ({ tagName: t.toUpperCase(), ...enkel(''), ...attr() }) };
  const ctx = { document, window, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval: (f, ms) => {intervall.push(ms);callbacks.set(ms,f)}, setTimeout() {}, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
    createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({ select() { return this; }, order() { return this; }, limit() { return this; }, then(f, r) { return Promise.resolve({ data: [], error: null }).then(f, r); } }), rpc: async () => ({ data: null, error: null }), functions: { invoke: async () => ({}) } }) };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.visaRutt=visaRutt;this.BYGGDA=BYGGDA;this.VY_MINNE=VY_MINNE;this.omritaAktuell=omritaAktuell;', ctx);
  return { ctx, nod, vy, window, intervall, callbacks, kort: () => kort };
}
const tick = () => new Promise((r) => setImmediate(r));

(async () => {
  const s = setup();
  const { ctx, vy, window } = s;

  // En vy som håller flik, filter och modal i egna variabler (som de riktiga vyerna) och ritar upp allt på nytt.
  // Webbläsaren klämmer scrollen till 0 när innehållet byts ut, vilket vyn här gör efter sin skrivning.
  const tillst = { flik: 'a', filter: 'alla', modal: false };
  let ritningar = 0;
  s.ctx.BYGGDA.hem = async () => {
    ritningar++;
    vy.innerHTML = '<div role="tablist">'
      + ['a', 'b'].map((k) => '<button role="tab" aria-selected="' + (tillst.flik === k) + '">' + k + '</button>').join('') + '</div>'
      + '<p data-filter="' + tillst.filter + '">filter ' + tillst.filter + '</p>'
      + '<details><summary>Kort A</summary><p>a</p></details><details><summary>Kort B</summary><p>b</p></details>'
      + '<details open><summary>Kort C</summary><p>c</p></details>'
      + (tillst.modal ? '<div role="dialog" aria-modal="true">Modal</div>' : '');
    window.scrollY = 0;
  };
  await ctx.visaRutt('#hem');
  assert(s.intervall.includes(4000), 'cockpitens omritning har fyrasekunderstick');
  s.nod('app').hidden=false; // inloggad vy i schemaläggningsprovet
  const innanTick=ritningar;
  for(let i=0;i<4;i++){s.callbacks.get(4000)();await tick();}
  assert.equal(ritningar,innanTick,'övrig vy läses inte på de fyra första tickarna');
  s.callbacks.get(4000)();await tick();
  assert.equal(ritningar,innanTick+1,'övrig vy läses på femte tick: tjugo sekunder');

  // Ägaren väljer flik och filter, öppnar modal, fäller upp A, fäller ihop C och scrollar.
  tillst.flik = 'b'; tillst.filter = 'zeus'; tillst.modal = true;
  await s.ctx.BYGGDA.hem();
  s.kort()[0].open = true; s.kort()[2].open = false;
  window.scrollY = 420;
  const fore = ritningar;

  await ctx.omritaAktuell(); // tvingad omritning

  assert.equal(ritningar, fore + 1, 'vyn ritades om');
  const h = vy.innerHTML;
  assert(h.includes('aria-selected="true">b'), 'vald flik finns kvar');
  assert(h.includes('aria-selected="false">a'));
  assert(h.includes('data-filter="zeus"'), 'filtret finns kvar');
  assert(h.includes('role="dialog"'), 'öppen modal finns kvar');
  assert.deepEqual(s.kort().map((k) => k.open), [true, false, false], 'details[open] finns kvar, och ihopfällt kort förblir ihopfällt');
  assert.equal(window.scrollY, 420, 'scrollY finns kvar');
  assert(/<details open><summary>Kort A/.test(h), 'öppet läge syns i innerHTML');

  // Minnesbilden har samma tillstånd: byt vy och kom tillbaka.
  assert(ctx.VY_MINNE.get('hem|').includes('<details open><summary>Kort A'), 'VY_MINNE sparar uppfällt kort');

  // Ett kort som försvunnit eller tillkommit rörs inte; resten följer med.
  const gammal = s.kort().length;
  s.ctx.BYGGDA.hem = async () => { vy.innerHTML = '<details><summary>Kort B</summary></details><details><summary>Nytt</summary></details>'; window.scrollY = 0; };
  s.kort()[1].open = true; window.scrollY = 50;
  await ctx.omritaAktuell();
  assert.equal(gammal, 3);
  assert.deepEqual(s.kort().map((k) => k.open), [true, false], 'matchning på rubrik; nytt kort förblir stängt');
  assert.equal(window.scrollY, 50);

  // Laddningsindikator vid vybyte: sparat innehåll direkt, exakt som i VY_MINNE, med aria-busy och statusrad utanför #vy.
  const s2 = setup();
  let klar;
  s2.ctx.BYGGDA.hem = async () => { s2.vy.innerHTML = 'HEM <details><summary>x</summary></details>'; };
  s2.ctx.BYGGDA.beslut = async () => { s2.vy.innerHTML = 'KÖ'; };
  await s2.ctx.visaRutt('#hem');
  await s2.ctx.visaRutt('#beslut');
  assert.equal(s2.vy.getAttribute('aria-busy'), null, 'inte upptagen när vyn är ritad');
  assert(s2.nod('vyStatus').hidden, 'statusraden är dold när vyn är ritad');
  s2.ctx.BYGGDA.hem = () => new Promise((r) => { klar = () => { s2.vy.innerHTML = 'HEM NY'; r(); }; });
  const p = s2.ctx.visaRutt('#hem');
  assert.equal(s2.vy.innerHTML, 'HEM <details><summary>x</summary></details>', 'sparat innehåll visas direkt, exakt som i VY_MINNE');
  assert.equal(s2.vy.getAttribute('aria-busy'), 'true', 'vyn är märkt upptagen');
  const rad = s2.nod('vyStatus');
  assert(rad && !rad.hidden && /Läser in/.test(rad.textContent), 'synlig laddningsindikator medan nytt innehåll läses');
  assert(!s2.vy.innerHTML.includes(rad.textContent), 'indikatorn ligger utanför #vy');
  assert.equal(rad.getAttribute('role'), 'status');
  klar(); await p;
  assert.equal(s2.vy.innerHTML, 'HEM NY');
  assert.equal(s2.vy.getAttribute('aria-busy'), null, 'upptagen-märket tas bort när det nya innehållet är ritat');
  assert(rad.hidden && rad.textContent === '', 'indikatorn döljs när det nya innehållet är ritat');

  // Går inläsningen fel döljs indikatorn ändå, och en äldre vy döljer inte indikatorn för den nyare.
  s2.ctx.BYGGDA.hem = async () => { throw new Error('fel'); };
  await s2.ctx.visaRutt('#hem').then(() => assert.fail('förväntade fel'), () => {});
  assert.equal(s2.vy.getAttribute('aria-busy'), null);
  let slappA; s2.ctx.BYGGDA.hem = () => new Promise((r) => { slappA = r; });
  s2.ctx.BYGGDA.beslut = () => new Promise(() => {});
  const gamla = s2.ctx.visaRutt('#hem');
  s2.ctx.visaRutt('#beslut');
  slappA(); await gamla;
  assert.equal(s2.vy.getAttribute('aria-busy'), 'true', 'nyare vy läses fortfarande');
  assert(!s2.nod('vyStatus').hidden);
  console.log('test-v3-omritning: ok');
})().catch((e) => { console.error(e); process.exit(1); });
