// Kommandobryggan v3: zeus_audit läses högst en gång per 10 minuter per flik (30-data.js, lasAudit).
// Bakgrund 2026-11-25: vyn zeus_audit tog över 5 s per läsning med databasen på ~96 % CPU och stod för de flesta
// 5xx-svaren under dygnet; Hem läste den var 30:e sekund (09-lasrytm), Roadmap och Karta vid varje vybyte.
// Tobias: "ja glesare läsning". Provet kör den byggda sidan i en vm med en räknande låtsasklient och en simulerad
// klocka (samma mönster som test-v3-glesare-lasning.cjs) och prövar att:
//  - Hem öppen i 30 simulerade minuter läser zeus_audit högst 3 gånger (förut ~60),
//  - Hem, Roadmap och Karta delar läsningen, och samtidiga anrop delar en pågående läsning,
//  - ett fel (522) inte ger någon ny läsning inom 10 minuter, och att senast lästa data visas under tiden.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const START = Date.parse('2026-11-25T09:00:00Z'), MIN = 60000;
const AUDIT = [{ niva: 'zeus', kontroll: 'ci_main', rubrik: 'CI på main', lage: 'fel', bevis: 'röd', kalla: 'GitHub' }];

const HASH = (r) => (['hem', 'karta', 'agenter', 'beslut', 'vantar', 'portfolj'].includes(r) ? '#gammal/' : '#') + r; // gömda vyer (2026-12-24)
function setup({ rutt = 'hem' } = {}) {
  let nu = START, tid = 0;
  const timers = [], anrop = [];
  const RealDate = Date;
  class FDate extends RealDate { constructor(...a) { super(...(a.length ? a : [nu])); } static now() { return nu; } }
  const noder = new Map();
  const nod = (id) => {
    if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', style: {}, dataset: {},
      addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], closest: () => null,
      classList: { add() {}, remove() {}, toggle() {}, contains: () => false }, setAttribute() {}, getAttribute: () => null, removeAttribute() {},
      insertAdjacentHTML() {}, appendChild() {}, parentNode: { insertBefore() {} } });
    return noder.get(id);
  };
  // Databasen: 'ok' eller '522' för zeus_audit; övriga källor svarar alltid med en tom lista.
  const db = { audit: 'ok', auditRader: AUDIT, hangande: [] };
  const kedja = (t) => {
    const svar = () => {
      if (t === 'zeus_audit' && db.audit === 'hang') return new Promise((r) => db.hangande.push(r));
      const fel = t === 'zeus_audit' && db.audit === '522';
      return sb.rest.fetch('https://db.test/rest/v1/' + t, { status: fel ? 522 : 200 })
        .then((r) => (r.status >= 400 ? { data: null, error: { message: String(r.status) }, status: r.status }
          : { data: t === 'zeus_audit' ? db.auditRader.map((x) => ({ ...x })) : [], error: null, status: r.status }));
    };
    const p = new Proxy(function () {}, { get(_, k) { if (k === 'then') return (ok, nej) => svar().then(ok, nej); return () => p; }, apply() { return p; } });
    return p;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: { user: { id: 'agare', email: 'agare@test' } } } }), onAuthStateChange() {}, signOut: async () => ({}) },
    rest: { fetch: (_, o) => Promise.resolve({ status: o.status, ok: o.status < 400 }) },
    from: (t) => { anrop.push({ t: nu, k: 'from:' + t }); return kedja(t); },
    rpc: (r) => { anrop.push({ t: nu, k: 'rpc:' + r }); return r === 'is_admin' ? Promise.resolve({ data: true, error: null }) : kedja('rpc:' + r); },
    functions: { invoke: async () => ({ data: null, error: null }) },
  };
  const document = { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null,
    body: { setAttribute() {} }, querySelectorAll: () => [], querySelector: () => null, createElement: () => nod('el' + (++tid)) };
  const satt = (f, ms, upprepa) => { const id = ++tid; timers.push({ id, f, due: nu + (ms || 0), ms: ms || 0, upprepa }); return id; };
  const ta = (id) => { const i = timers.findIndex((x) => x.id === id); if (i >= 0) timers.splice(i, 1); };
  const ctx = {
    document, window: { addEventListener() {}, removeEventListener() {}, scrollY: 0, matchMedia: () => ({ matches: false, addEventListener() {} }) },
    location: { hash: HASH(rutt), href: 'https://kb.test/v3/' + HASH(rutt) },
    localStorage: { getItem: () => null, setItem() {}, removeItem() {} },
    navigator: {}, setInterval: (f, ms) => satt(f, ms, true), setTimeout: (f, ms) => satt(f, ms, false), clearTimeout: ta, clearInterval: ta,
    fetch: async () => ({ ok: false, json: async () => ({}) }), crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' },
    URL, Intl, Date: FDate, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity,
    console: { log() {}, warn() {}, error() {} }, createClient: () => sb,
  };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.lasAudit=lasAudit;this.vyKarta=vyKarta;this.AUDIT_CACHE_MS=AUDIT_CACHE_MS;this.rutt=(id)=>{aktuellRutt=id?{id}:null;};', ctx);
  const flush = async () => { for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r)); };
  const kor = async (ms) => {
    const slut = nu + ms;
    for (;;) {
      timers.sort((a, b) => a.due - b.due);
      const t = timers[0];
      if (!t || t.due > slut) break;
      nu = t.due;
      if (t.upprepa) t.due += t.ms || 1; else timers.shift();
      try { t.f(); } catch {}
      if (!(t.upprepa && t.ms <= 1000)) await flush();
    }
    nu = slut; await flush();
  };
  const audit = () => anrop.filter((a) => a.k === 'from:zeus_audit');
  return { ctx, db, anrop, audit, kor, flush, nu: () => nu, vy: () => nod('vy').innerHTML };
}

(async () => {
  const matt = {};
  // ---- 1. Hem öppen i 30 minuter: högst 3 läsningar av zeus_audit ----
  {
    const s = setup({ rutt: 'hem' });
    await s.flush(); await s.kor(1000);
    assert.equal(s.ctx.AUDIT_CACHE_MS, 10 * MIN, 'cachetiden är 10 minuter');
    assert.equal(s.audit().length, 1, 'första Hem-läsningen läser zeus_audit en gång');
    assert(s.vy().includes('CI på main'), 'Hem visar den röda kontrollen ur zeus_audit');
    const hemLasningar = s.anrop.filter((a) => a.k === 'from:zeus_beslutsko').length;
    // Hem öppen i 30 minuter räknat från sidans start, [0, 30 min). Läsningarna kommer vid 0, 10 och 20 min;
    // nästa kommer först vid 30:00 och hör till nästa halvtimme.
    await s.kor(30 * MIN - 1000 - 1);
    const n = s.audit().length;
    matt.hem30min = n;
    assert(s.anrop.filter((a) => a.k === 'from:zeus_beslutsko').length - hemLasningar >= 50, 'Hem läses fortfarande om var 30:e sekund');
    assert(n <= 3, 'Hem i 30 min: högst 3 läsningar av zeus_audit (första inräknad), fick ' + n);
    const glapp = s.audit().slice(1).map((a, i) => a.t - s.audit()[i].t);
    assert(glapp.every((g) => g >= 10 * MIN), 'minst 10 min mellan läsningarna: ' + glapp.map((g) => g / 1000));
    matt.hemPerTimme = (await (async () => { const f = s.audit().length; await s.kor(60 * MIN); return s.audit().length - f; })());
    assert(matt.hemPerTimme <= 6, 'högst 6 läsningar per timme, fick ' + matt.hemPerTimme);
  }

  // ---- 2. Samtidiga anrop delar en läsning; Hem, Roadmap och Karta delar cachen ----
  {
    const s = setup({ rutt: 'beslut' });
    await s.flush();
    const fore = s.audit().length;
    const [a, b, c] = await Promise.all([s.ctx.lasAudit(), s.ctx.lasAudit(), s.ctx.lasAudit()]);
    assert.equal(s.audit().length - fore, 1, 'tre samtidiga anrop ger en läsning');
    assert.deepEqual([a.length, b.length, c.length], [1, 1, 1]);
    a.length = 0;
    assert.equal((await s.ctx.lasAudit()).length, 1, 'en vy som ändrar sin lista ändrar inte cachen');
    s.ctx.rutt('karta'); await s.ctx.vyKarta();
    assert.equal(s.audit().length - fore, 1, 'Karta inom 10 min använder cachen');
    await s.kor(10 * MIN + 1000);
    await s.ctx.lasAudit();
    assert.equal(s.audit().length - fore, 2, 'efter 10 min läses vyn igen');
  }

  // ---- 3. Fel (522): ingen ny läsning inom 10 min, och senast lästa data visas ----
  {
    const s = setup({ rutt: 'hem' });
    await s.flush(); await s.kor(1000);
    assert.equal(s.audit().length, 1);
    s.db.audit = '522';
    await s.kor(10 * MIN);           // cachen blir 10 min gammal; Hems nästa läsning försöker igen och får 522
    assert.equal(s.audit().length, 2, 'en ny läsning efter 10 min, som får 522');
    const felTid = s.audit()[1].t;
    await s.kor(31000);              // Hem har ritats om efter felet
    assert(s.vy().includes('CI på main'), 'efter 522: Hem visar senast lästa kontroller');
    const rader = await s.ctx.lasAudit();
    assert.equal(rader[0].rubrik, 'CI på main', 'lasAudit ger senast lästa data efter felet');
    await s.kor(felTid + 10 * MIN - 1 - s.nu());
    assert.equal(s.audit().length, 2, 'ingen ny läsning av zeus_audit inom 10 min efter felet (Hem ritades om ~20 gånger)');
    assert(s.vy().includes('CI på main'), 'gammal data visas fortfarande');
    s.db.audit = 'ok';
    await s.kor(3 * MIN);
    assert.equal(s.audit().length, 3, 'efter 10 min görs nästa försök');
    assert(s.audit()[2].t - felTid >= 10 * MIN);
  }

  // ---- 4. Fel utan tidigare data: felet ges vidare, och ingen omläsning inom 10 min ----
  {
    const s = setup({ rutt: 'beslut' });
    await s.flush();
    s.db.audit = '522';
    await assert.rejects(s.ctx.lasAudit(), /zeus_audit/);
    await s.kor(5 * MIN);
    await assert.rejects(s.ctx.lasAudit(), /zeus_audit/, 'inom 10 min ges samma fel utan ny läsning');
    assert.equal(s.audit().length, 1, 'en läsning, ingen omedelbar omläsning');
    s.db.audit = 'ok';
    await s.kor(5 * MIN + 1000);
    assert.equal((await s.ctx.lasAudit()).length, 1);
    assert.equal(s.audit().length, 2);
  }

  // ---- 5. En läsning som aldrig svarar släpps efter 20 s: gammal data, och nästa försök först efter 10 min ----
  {
    const s = setup({ rutt: 'beslut' });
    await s.flush();
    assert.equal((await s.ctx.lasAudit()).length, 1, 'första läsningen lyckas');
    await s.kor(10 * MIN + 1000);
    s.db.audit = 'hang';
    let svar = null;
    s.ctx.lasAudit().then((r) => { svar = r; }, (e) => { svar = e; });
    const hangStart = s.nu();
    await s.kor(19000);
    assert.equal(svar, null, 'före tidsgränsen väntar anroparen');
    assert.equal(s.db.hangande.length, 1, 'exakt en begäran hänger');
    await s.kor(2000);
    assert(Array.isArray(svar) && svar[0].rubrik === 'CI på main', 'efter 20 s ges senast lästa data');
    const n = s.audit().length;
    s.db.audit = 'ok';
    await s.ctx.lasAudit();
    assert.equal(s.audit().length, n, 'direkt efter tidsgränsen: ingen ny läsning');
    await s.kor(hangStart + 20000 + 10 * MIN - 1 - s.nu());
    await s.ctx.lasAudit();
    assert.equal(s.audit().length, n, 'ingen ny läsning inom 10 min efter tidsgränsen');
    await s.kor(2);
    await s.ctx.lasAudit();
    assert.equal(s.audit().length, n + 1, 'efter 10 min görs nästa försök');
    // Utan tidigare data ges tidsgränsen vidare som fel.
    const t = setup({ rutt: 'beslut' });
    await t.flush();
    t.db.audit = 'hang';
    let fel = null;
    t.ctx.lasAudit().catch((e) => { fel = e; });
    await t.kor(21000);
    assert(fel && /tidsgräns/.test(fel.message), 'utan data: felet zeus_audit: tidsgräns');
  }

  // ---- 6. Inget annat ställe läser zeus_audit förbi lasAudit ----
  {
    const src = path.join(__dirname, 'v3/src/js');
    for (const f of fs.readdirSync(src)) {
      const t = fs.readFileSync(path.join(src, f), 'utf8');
      const traffar = (t.match(/['"]zeus_audit['"]/g) || []).length;
      if (f === '30-data.js') assert.equal(traffar, 1, '30-data.js läser zeus_audit på ett ställe (lasAuditKalla)');
      else assert.equal(traffar, 0, f + ' läser zeus_audit utan lasAudit');
    }
  }

  console.log('test-v3-audit-cache: ok', JSON.stringify(matt));
})().catch((e) => { console.error(e); process.exit(1); });
