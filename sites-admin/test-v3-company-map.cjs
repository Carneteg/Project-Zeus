// Kommandobryggan v3: Company map (K6). Kör den byggda sidan i en vm med fejkad Supabase:
// tom roll-logg ("Inget just nu"), logg med rader (senaste raden per projekt och roll, texten ordagrant),
// tabellen saknas (375 är inte i drift: "Roll-loggen är inte i drift än", inget fel), läsfel, en rad i fel form som bara
// märker sin egen ruta, 200 tecken räknade som 375:s char_length (emoji är ett tecken),
// och att inte byggda roller står som "Inte byggd" i en egen grupp.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(html.includes(fs.readFileSync(path.join(__dirname, 'v3/src/js/63b-company-map.js'), 'utf8').split('\n')[0]), '63b-company-map.js finns i bygget');
assert(html.includes('id="v3-company-map"'), '09b-company-map.css finns i bygget');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const P1 = U(21), P2 = U(22);
const nu = Date.now(), min = (m) => new Date(nu - m * 60000).toISOString();
// Text med tecken som måste visas ordagrant (citat, <, &, dubbla blanksteg, emoji).
const VAD = 'Bygger del 3: <Prisgraf> & "tooltip"  för timpris 💡';
const VARFOR = "Ordern är nästa del i projektets byggplan; Tobias' mål är 1 000 besök.";
const rad = (id, x) => ({ id, projekt_id: P1, roll: 'utvecklare', vad: 'Äldre rad', varfor: 'Äldre varför', status: 'klar', belagg: null, nasta_steg: null, tid: min(60), kalla: 'roll', ...x });

let D, fel, saknas, ickeLista;
function grund() {
  D = {
    board_projects: [
      { id: P1, name: 'Elpriskollen', status: 'aktiv', slug: 'elpriskollen', phase: 'Bygg', created_at: min(900) },
      { id: P2, name: 'Mingle', status: 'aktiv', slug: 'mingle', phase: 'Baslinje', created_at: min(800) },
      { id: U(23), name: 'Avvecklat', status: 'dödad', slug: 'x', phase: 'Avvecklat', created_at: min(700) },
    ],
    zeus_rollhandelse: [],
  };
  fel = {}; saknas = false; ickeLista = false;
}
const fragor = [];
function fraga(t) {
  const f = []; let lim = Infinity; const q = { t, in: null, order: [], select: null };
  fragor.push(q);
  const k = {
    select(s) { q.select = s; return k; }, order(c, o) { q.order.push([c, o]); return k; }, limit(n) { lim = n; q.limit = n; return k; },
    eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { q.in = [c, v]; f.push((r) => v.includes(r[c])); return k; },
    or() { return k; },
    then(ok, nej) {
      if (t === 'zeus_rollhandelse' && saknas) return Promise.resolve({ data: null, error: { code: 'PGRST205', message: "Could not find the table 'public.zeus_rollhandelse' in the schema cache" } }).then(ok, nej);
      if (t === 'zeus_rollhandelse' && ickeLista) return Promise.resolve({ data: { inte: 'en lista' }, error: null }).then(ok, nej);
      if (fel[t]) return Promise.resolve({ data: null, error: { code: '500', message: 'nej' } }).then(ok, nej);
      return Promise.resolve({ data: (D[t] || []).filter((r) => f.every((fn) => fn(r))).slice(0, lim), error: null }).then(ok, nej);
    },
  };
  return k;
}
const elements = new Map();
function el(id) {
  if (!elements.has(id)) elements.set(id, {
    id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', style: {}, dataset: {},
    addEventListener() {}, focus() {}, querySelector() { return null; },
    querySelectorAll: () => [], closest: () => null, matches: () => false,
    classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
    setAttribute(k, v) { this[k] = String(v); }, getAttribute(k) { return this[k] ?? null; }, removeAttribute(k) { delete this[k]; },
    parentNode: { insertBefore() {} },
  });
  return elements.get(id);
}
const sb = {
  auth: { getSession: async () => ({ data: { session: { user: { id: 'agare', email: 'a@b.se' } } } }), onAuthStateChange() {}, signOut: async () => ({}) },
  from: (t) => fraga(t),
  rpc: async (namn) => (namn === 'is_admin' ? { data: true, error: null } : { data: null, error: null }),
  functions: { invoke: async () => ({ data: null, error: null }) },
};
const document = {
  getElementById: el, hidden: false, title: '', activeElement: null, body: { setAttribute() {} },
  addEventListener() {}, querySelectorAll: () => [], querySelector: () => null, createElement: () => el('el'),
};
const ctx = {
  document, window: { addEventListener() {}, removeEventListener() {}, scrollY: 0, scrollTo() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) },
  location: { hash: '#company-map', href: 'https://kb.test/v3/#company-map' },
  localStorage: { getItem: () => null, setItem() {}, removeItem() {} },
  navigator: {}, setInterval() { return 1; }, setTimeout: (f) => { f(); return 1; }, clearTimeout() {}, clearInterval() {},
  fetch: async () => ({ ok: false, json: async () => ({}) }),
  crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' },
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
  createClient: () => sb,
};
vm.createContext(ctx);
vm.runInContext(kod + ';this.BYGGDA=BYGGDA;this.RUTT=RUTT;this.tolkaHash=tolkaHash;this.RK_ROLLER=RK_ROLLER;this.rkSaknas=rkSaknas;Object.defineProperty(this,"aktuellRutt",{get(){return aktuellRutt},set(v){aktuellRutt=v}});', ctx);

const avkoda = (s) => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, '&');
// Rutan för en roll i ett projekt, ur den ritade HTML:en.
function ruta(h, pid, roll) {
  const gren = h.slice(h.indexOf('data-projekt="' + pid + '"'));
  const slut = gren.indexOf('</section>');
  const g = gren.slice(0, slut);
  const i = g.indexOf('data-roll="' + roll + '"');
  assert(i >= 0, `rutan ${roll} finns för ${pid}`);
  return g.slice(g.lastIndexOf('<article', i), g.indexOf('</article>', i));
}
const fält = (r, klass) => { const m = r.match(new RegExp('class="' + klass + '[^"]*">([\\s\\S]*?)</dd>')); return m ? avkoda(m[1]) : null; };
async function rita() {
  ctx.aktuellRutt = ctx.RUTT['company-map'];
  await ctx.BYGGDA['company-map']();
  return el('vy').innerHTML;
}

(async () => {
  el('app').hidden = false;
  // Sidans egen start (inloggning och första ritningen) får gå klart först, så att den inte ritar över provet.
  for (let i = 0; i < 50; i++) await new Promise((r) => setImmediate(r));
  // ---- rutten ----
  assert.equal(ctx.tolkaHash('#company-map').rutt.id, 'company-map');
  assert.equal(ctx.RUTT['company-map'].niva, 'projekt');
  assert.deepEqual(ctx.RK_ROLLER.map((r) => r.id), ['utvecklare', 'qa', 'granskare', 'drift', 'pm', 'em'], 'de delade rollerna');

  // ---- tom logg ----
  grund();
  let h = await rita();
  assert(h.includes('rk-agare') && h.includes('<strong>Tobias</strong>'), 'Tobias överst');
  assert(h.indexOf('Tobias') < h.indexOf('data-projekt='), 'Tobias före projekten');
  assert(h.includes('data-projekt="' + P1 + '"') && h.includes('data-projekt="' + P2 + '"'), 'en gren per aktivt projekt');
  assert(!h.includes('Avvecklat'), 'avvecklade projekt visas inte');
  const lr = fragor.find((q) => q.t === 'zeus_rollhandelse');
  assert(lr, 'roll-loggen läses');
  assert.equal(lr.select, 'id,projekt_id,roll,vad,varfor,status,belagg,nasta_steg,tid,kalla', '375:s kolumner');
  assert.deepEqual(lr.in, ['projekt_id', [P1, P2]], 'bara de visade projektens rader');
  assert.deepEqual(lr.order[0], ['tid', { ascending: false }]);
  for (const pid of [P1, P2]) {
    const g = h.slice(h.indexOf('data-projekt="' + pid + '"'));
    assert(g.indexOf('data-roll="projektledare"') < g.indexOf('rk-delade'), 'projektledaren före de delade rollerna');
    const u = ruta(h, pid, 'utvecklare');
    assert.equal(fält(u, 'rk-vad'), 'Inget just nu', 'tom logg: Gör nu = Inget just nu');
    assert.equal(fält(u, 'rk-varfor'), 'Inget just nu', 'tom logg: Varför = Inget just nu');
    assert(!u.includes('Inte byggd'), 'utvecklaren är byggd');
    assert(ruta(h, pid, 'granskare').includes('Inget just nu'));
    for (const r of ['projektledare', 'qa', 'drift', 'pm', 'em']) {
      const x = ruta(h, pid, r);
      assert(x.includes('rk-inte-byggd') && x.includes('Inte byggd'), `${r} står som Inte byggd`);
      assert(!x.includes('Gör nu'), `${r}: ingen gissad text när rollen inte är byggd`);
    }
    // Inte byggda står i en egen grupp efter de byggda.
    const gren = g.slice(0, g.indexOf('</section>'));
    const ej = gren.indexOf('rk-ej-byggda');
    assert(ej > gren.indexOf('data-roll="granskare"'), 'Inte byggda efter de byggda');
    for (const r of ['qa', 'drift', 'pm', 'em']) assert(gren.indexOf('data-roll="' + r + '"') > ej, `${r} i gruppen Inte byggda`);
    for (const r of ['utvecklare', 'granskare']) assert(gren.indexOf('data-roll="' + r + '"') < ej, `${r} bland de delade, byggda`);
  }
  assert(!h.includes('inte i drift'), 'ingen driftbanner när tabellen finns');

  // ---- logg med rader: senaste per projekt och roll, texten ordagrant ----
  grund();
  D.zeus_rollhandelse = [
    rad(1, { tid: min(120) }),
    rad(2, { vad: VAD, varfor: VARFOR, status: 'pagar', belagg: 'PR #12, commit abc123, byggorder ' + U(70), tid: min(5), kalla: 'byggorder' }),
    rad(3, { roll: 'granskare', vad: 'Granskade bygget vid commit abc123: godkänd.', varfor: 'Inga fynd.', status: 'klar', belagg: 'https://github.com/Carneteg/elpriskollen/pull/12', tid: min(3), kalla: 'granskning' }),
    rad(4, { roll: 'em', vad: 'Planerade del 4: Export', varfor: 'Byggplanens del 4 ska uppfylla: CSV.', status: 'planerad', belagg: 'byggorder ' + U(71), tid: min(2), kalla: 'byggorder' }),
    rad(5, { projekt_id: P2, roll: 'utvecklare', vad: 'Mingle bygger', varfor: 'Mingle varför', status: 'hinder', tid: min(1) }),
    rad(6, { roll: 'qa', vad: 'javascript:alert(1)', varfor: 'x', status: 'hinder', belagg: 'javascript:alert(1)', tid: min(1), kalla: 'rokprov' }),
  ];
  h = await rita();
  let u = ruta(h, P1, 'utvecklare');
  assert.equal(fält(u, 'rk-vad'), VAD, 'Gör nu är vad ordagrant');
  assert.equal(fält(u, 'rk-varfor'), VARFOR, 'Varför är varfor ordagrant');
  assert(!u.includes('Äldre rad'), 'den senaste raden visas, inte en äldre');
  assert(u.includes('Pågår') && u.includes('datetime="' + D.zeus_rollhandelse[1].tid + '"'), 'status och tid');
  assert(u.includes('href="#bygge-moln"') && avkoda(u).includes('>PR #12, commit abc123, byggorder ' + U(70) + '</a>'), 'belägg ordagrant som länk till byggordrarna');
  assert(!u.includes('<Prisgraf>'), 'texten är escapad, aldrig HTML');
  const gr = ruta(h, P1, 'granskare');
  assert(gr.includes('href="https://github.com/Carneteg/elpriskollen/pull/12"') && gr.includes('rel="noopener noreferrer"'), 'belägg som är en adress länkas dit');
  assert.equal(fält(gr, 'rk-vad'), 'Granskade bygget vid commit abc123: godkänd.');
  // EM är inte byggd, men raden ur byggorder-triggern visas ordagrant och märkt.
  const em = ruta(h, P1, 'em');
  assert(em.includes('Inte byggd') && fält(em, 'rk-vad') === 'Planerade del 4: Export', 'inte byggd roll med rad: raden ordagrant');
  assert(em.includes('Raden skrevs av byggordern, inte av en byggd roll.'), 'källan anges för en inte byggd roll');
  const qa = ruta(h, P1, 'qa');
  assert(!qa.includes('href="javascript:'), 'en belägg-text blir aldrig en javascript-länk');
  assert(qa.includes('href="#bygge-moln"'));
  const m2 = ruta(h, P2, 'utvecklare');
  assert.equal(fält(m2, 'rk-vad'), 'Mingle bygger', 'projekten blandas inte');
  assert(m2.includes('Hinder') && m2.includes('Belägg: Inget just nu'), 'tomt belägg visas som Inget just nu');
  assert.equal(fält(ruta(h, P2, 'granskare'), 'rk-vad'), 'Inget just nu', 'roll utan rad i projektet: Inget just nu');
  assert(!ruta(h, P1, 'projektledare').includes('Gör nu'), 'projektledaren har ingen roll i loggen än');

  // ---- tabellen saknas (375 inte i drift) ----
  grund(); saknas = true;
  h = await rita();
  assert(h.includes('Roll-loggen är inte i drift än'), 'driftbannern');
  assert(!h.includes('role="alert"'), 'inget fel när tabellen saknas');
  assert(!h.includes('kunde inte läsas'), 'inget läsfel');
  assert(!h.includes('Inget just nu'), 'aldrig "Inget just nu" när loggen inte finns');
  assert(ruta(h, P1, 'utvecklare').includes('Roll-loggen är inte i drift än'), 'rutan säger att loggen inte är i drift');
  assert(h.includes('data-projekt="' + P1 + '"') && h.includes('Tobias'), 'schemat ritas ändå');
  assert(ctx.rkSaknas({ code: '42P01', message: 'relation "public.zeus_rollhandelse" does not exist' }));
  assert(!ctx.rkSaknas({ code: '42501', message: 'permission denied for table zeus_rollhandelse' }), 'saknad behörighet är ett fel, inte "inte i drift"');

  // ---- läsfel och rad i fel form ----
  grund(); fel.zeus_rollhandelse = true;
  h = await rita();
  assert(h.includes('Roll-loggen kunde inte läsas.') && !h.includes('inte i drift') && !h.includes('Inget just nu'), 'läsfel visas som fel');
  // En rad i fel form märker bara sin egen ruta; övriga rutor och projekt visas som vanligt (Gemini c, granskningen).
  grund();
  // 200 tecken räknade som 375:s char_length: 199 tecken och en emoji (201 UTF-16-enheter) är en giltig rad.
  const LANG = 'å'.repeat(199) + '💡';
  assert.equal([...LANG].length, 200); assert.equal(LANG.length, 201);
  D.zeus_rollhandelse = [
    rad(1, { vad: 'x'.repeat(201), tid: min(1) }),
    rad(2, { roll: 'granskare', vad: LANG, varfor: ' Inledande blanksteg räknas som text. ', tid: min(2) }),
    rad(3, { projekt_id: P2, vad: 'Mingle visas', varfor: 'Opåverkat projekt', tid: min(2) }),
    rad(4, { roll: 'drift', vad: 'Äldre giltig rad', tid: min(30) }),
    rad(5, { roll: 'drift', status: 'okand', tid: min(1) }),
  ];
  h = await rita();
  assert(!h.includes('Roll-loggen kunde inte läsas.') && !h.includes('rk-banner-fel'), 'ingen läsfelsbanner för en rad i fel form');
  u = ruta(h, P1, 'utvecklare');
  assert(u.includes('En rad kunde inte läsas.') && !u.includes('xxxxx'), 'rutan med den felaktiga raden märks, och raden visas inte');
  assert(!u.includes('Äldre rad') && !u.includes('Gör nu'), 'ingen äldre rad visas som aktuell när den senaste har fel form');
  const gl = ruta(h, P1, 'granskare');
  assert.equal(fält(gl, 'rk-vad'), LANG, 'giltig rad med 200 tecken inklusive emoji visas ordagrant');
  assert.equal(fält(gl, 'rk-varfor'), ' Inledande blanksteg räknas som text. ');
  assert(!gl.includes('En rad kunde inte läsas.'), 'grannrutan märks inte');
  assert.equal(fält(ruta(h, P2, 'utvecklare'), 'rk-vad'), 'Mingle visas', 'andra projekt visas som vanligt');
  const dr = ruta(h, P1, 'drift');
  assert(dr.includes('En rad kunde inte läsas.') && !dr.includes('Äldre giltig rad'), 'senaste raden i fel form döljer inte felet bakom en äldre');
  // Den senaste raden giltig och en äldre i fel form: raden visas och rutan märks.
  grund();
  D.zeus_rollhandelse = [rad(1, { vad: 'Ny giltig', tid: min(1) }), rad(2, { vad: ' ', tid: min(5) })];
  u = ruta(await rita(), P1, 'utvecklare');
  assert.equal(fält(u, 'rk-vad'), 'Ny giltig'); assert(u.includes('En rad kunde inte läsas.'), 'äldre fel märker rutan');
  // En rad som inte går att knyta till en ruta räknas överst, utan läsfel.
  grund(); D.zeus_rollhandelse = [rad(1, { roll: 'okand' }), rad(2, { vad: 'Visas ändå', tid: min(1) })];
  h = await rita();
  assert(h.includes('1 rad i roll-loggen kunde inte knytas') && !h.includes('Roll-loggen kunde inte läsas.'), 'okänd roll: egen rad, inget läsfel');
  assert.equal(fält(ruta(h, P1, 'utvecklare'), 'rk-vad'), 'Visas ändå');
  // Svaret är inte en lista: hela vyn visar läsfel.
  grund(); ickeLista = true;
  h = await rita();
  assert(h.includes('Roll-loggen kunde inte läsas.') && !h.includes('Inget just nu'), 'svaret är inte en lista: läsfel');

  // ---- projekten kan inte läsas ----
  grund(); fel.board_projects = true;
  h = await rita();
  assert(h.includes('role="alert"') && h.includes('Projekten kunde inte läsas'), 'projektlistan fel');

  console.log('test-v3-company-map: ok');
})().catch((e) => { console.error(e); process.exit(1); });
