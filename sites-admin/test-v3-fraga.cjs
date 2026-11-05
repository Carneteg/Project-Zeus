// Kommandobryggan v3: Fråga Zeus (zeus-dialog) och sidbyten. Frågan prövas mot request-kontraktet,
// svaret visas bara om det följer response-kontraktet och HTML i svaret visas som text. Sidbytet visar
// sparat innehåll direkt, och en äldre långsam vy får inte skriva över den nya.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

function setup(invoke) {
  const noder = new Map(), anrop = [], lyssnare = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: () => ({ select() { return this; }, order() { return this; }, limit() { return this; }, then(f, r) { return Promise.resolve({ data: [], error: null }).then(f, r); } }),
    rpc: async () => ({ data: null, error: null }),
    functions: { invoke: async (n, o) => { anrop.push([n, o.body]); return invoke(o.body); } },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(n, fn) { lyssnare.push([n, fn]); }, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.fragaSkicka=fragaSkicka;this.vyFraga=vyFraga;this.fragaLage=fragaLage;this.visaRutt=visaRutt;this.BYGGDA=BYGGDA;this.styrVaxel=(fn)=>{lasVaxeln=fn;};', ctx);
  return { ctx, nod, anrop, event(n, e) { for (const [k, fn] of lyssnare) if (k === n) fn(e); } };
}
const form = (text, kontexter) => ({
  querySelector: (s) => s === '[name="text"]' ? { value: text } : null,
  querySelectorAll: () => kontexter.map((value) => ({ value })),
});
const svar = { contract_version: 1, answer: 'Rekommendation: <b>nej</b>.', provider: 'anthropic', model: 'claude-sonnet-5-5', cost_sek: 0.42, contexts: ['zeus'], missing_contexts: [], hoppade: [], trace_id: 't1' };

(async () => {
  let s = setup(async () => ({ data: svar, error: null }));
  assert.equal(typeof s.ctx.BYGGDA.fraga, 'function', 'Fråga Zeus är en byggd vy');
  await s.ctx.vyFraga();
  assert(s.nod('vy').innerHTML.includes('data-fraga-form'));
  // För kort fråga och ingen kontext skickas aldrig.
  await s.ctx.fragaSkicka(form('kort', ['zeus']));
  await s.ctx.fragaSkicka(form('En fråga som är lång nog', []));
  assert.equal(s.anrop.length, 0);
  // En giltig fråga följer kontraktet och svaret visas som text.
  await s.ctx.fragaSkicka(form('Ska Del 5 köras nu?', ['zeus', 'projects']));
  assert.equal(s.anrop.length, 1);
  assert.equal(s.anrop[0][0], 'zeus-dialog');
  assert.deepEqual(Object.keys(s.anrop[0][1]).sort(), ['contexts', 'contract_version', 'idempotency_key', 'question']);
  const v = s.nod('vy').innerHTML;
  assert(v.includes('Rekommendation: &lt;b&gt;nej&lt;/b&gt;.') && !v.includes('<b>nej</b>'), 'svaret är escapat');
  assert(v.includes('claude-sonnet-5-5'));
  // Ett svar som bryter kontraktet visas inte.
  s = setup(async () => ({ data: { answer: 'x' }, error: null }));
  await s.ctx.fragaSkicka(form('Ska Del 5 köras nu?', ['zeus']));
  assert.equal(s.ctx.fragaLage.historik.length, 0);
  assert(s.nod('vy').innerHTML.includes('Zeus kunde inte svara'));

  // Sidbyten: den riktiga Växeln får ett sent svar medan nästa vy fortfarande laddar.
  s = setup(async () => ({ data: svar, error: null }));
  let slapp, slappKo;
  s.ctx.styrVaxel(() => new Promise((resolve) => { slapp = () => resolve({}); }));
  s.ctx.BYGGDA.beslut = () => new Promise((resolve) => { slappKo = () => { s.nod('vy').innerHTML = 'KÖ'; resolve(); }; });
  const forsta = s.ctx.visaRutt('#zeus/vaxeln');
  const andra = s.ctx.visaRutt('#beslut');
  slapp(); await forsta;
  assert(s.nod('vy').innerHTML.includes('Läser…'), 'ny vy behåller sin laddning när en äldre vy svarar');
  slappKo(); await andra;
  assert.equal(s.nod('vy').innerHTML, 'KÖ');
  let hoppad = false, fokuserad = false;
  s.nod('innehall').focus = () => { fokuserad = true; };
  s.event('click', { target: { closest: (sel) => sel === 'a.hoppa' ? {} : null }, preventDefault() { hoppad = true; } });
  assert(hoppad && fokuserad && s.nod('vy').innerHTML === 'KÖ', 'hopplänken fokuserar utan navigering');

  await s.ctx.visaRutt('#fraga');
  s.event('input', { target: { closest: (sel) => sel === '[data-fraga-form]' ? form('Oskickat utkast', ['costs']) : null } });
  s.ctx.BYGGDA.beslut = async () => { s.nod('vy').innerHTML = 'KÖ'; };
  await s.ctx.visaRutt('#beslut');
  await s.ctx.visaRutt('#fraga');
  assert(s.nod('vy').innerHTML.includes('Oskickat utkast') && s.nod('vy').innerHTML.includes('value="costs" checked'));
  assert.equal(s.anrop.length, 0, 'utkastet skickas aldrig');
  // Tillbaka till en besökt sida: sparat innehåll visas direkt.
  s.ctx.BYGGDA.hem = () => new Promise(() => {});
  s.ctx.visaRutt('#beslut'); await new Promise((r) => setImmediate(r));
  s.ctx.BYGGDA.beslut = () => new Promise(() => {});
  s.ctx.visaRutt('#hem');
  s.ctx.visaRutt('#beslut');
  assert.equal(s.nod('vy').innerHTML, 'KÖ', 'besökt sida visas direkt ur minnet');
  console.log('test-v3-fraga: ok');
})().catch((e) => { console.error(e); process.exit(1); });
