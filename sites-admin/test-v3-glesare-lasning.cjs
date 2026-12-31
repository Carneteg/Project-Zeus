// Kommandobryggan v3: glesare läsning (Tobias 2026-11-25: "ja glesare läsning", 09-lasrytm.js).
// Bakgrund: 2026-11-25 08:34–10:00 svarade databasen inte; Disk IO-budgeten tog slut medan en webbläsare med
// flera flikar läste om Cockpit (~35 källor) var fjärde sekund. Provet kör den byggda sidan i en vm med en
// låtsasklient och en simulerad klocka, och räknar varje sb.from och sb.rpc. Det prövar att:
//  - en dold flik inte läser något, och att fliken läser om en gång när den syns igen (bara om läsningen är för gammal),
//  - en öppen flik läser högst N gånger per simulerade 10 minuter (N motiveras nedan),
//  - fel (522, nätverksfel, en läsning som hänger) ger exponentiell väntan 60 s → 120 s → … → 10 min,
//  - samma källa aldrig läses parallellt, och att samma inloggade ägare inte startar om sidan när fliken syns.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const START = Date.parse('2026-11-25T09:00:00Z'), MIN = 60000;

const HASH = (r) => (['hem', 'karta', 'agenter', 'beslut', 'vantar', 'portfolj'].includes(r) ? '#gammal/' : '#') + r; // gömda vyer (2026-12-24)
function setup({ rutt = 'cockpit', hidden = false, notis = false } = {}) {
  let nu = START, tid = 0;
  const timers = [], anrop = [], lyss = {}, auth = [];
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
  // Databasen: 'ok', '522', 'natfel' eller 'hang' (svarar först när provet släpper den).
  const db = { lage: 'ok', hangande: [], hangandeK: [] };
  const basFetch = (url) => {
    if (db.lage === 'natfel') return Promise.reject(new TypeError('Failed to fetch'));
    if (db.lage === 'hang') return new Promise((r) => { db.hangande.push(r); db.hangandeK.push(decodeURIComponent(String(url).split('?k=')[1] || '?')); });
    return Promise.resolve({ status: db.lage === '522' ? 522 : 200, ok: db.lage === 'ok' });
  };
  // Som supabase-js: varje sb.from/sb.rpc går till sb.rest.fetch när frågan väntas in, och fel blir {error}.
  const kedja = (k) => {
    const svar = () => sb.rest.fetch('https://db.test/rest/v1/x?k=' + encodeURIComponent(k)).then((r) => (r.status >= 400 ? { data: null, error: { message: String(r.status) }, status: r.status } : { data: [], error: null, status: r.status }),
      (e) => ({ data: null, error: { message: String(e.message) } }));
    const p = new Proxy(function () {}, { get(_, k) { if (k === 'then') return (ok, nej) => svar().then(ok, nej); return () => p; }, apply() { return p; } });
    return p;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: { user: { id: 'agare', email: 'agare@test' } } } }), onAuthStateChange(f) { auth.push(f); }, signOut: async () => ({}) },
    rest: { fetch: basFetch },
    from: (t) => { anrop.push({ t: nu, k: 'from:' + t }); return kedja('from:' + t); },
    rpc: (r) => { anrop.push({ t: nu, k: 'rpc:' + r }); return r === 'is_admin' ? Promise.resolve({ data: true, error: null }) : kedja('rpc:' + r); },
    functions: { invoke: async () => ({ data: null, error: null }) },
  };
  const document = { getElementById: nod, addEventListener: (t, f) => { (lyss[t] = lyss[t] || []).push(f); }, hidden, title: '', activeElement: null,
    body: { setAttribute() {} }, querySelectorAll: () => [], querySelector: () => null, createElement: () => nod('el' + (++tid)) };
  const satt = (f, ms, upprepa) => { const id = ++tid; timers.push({ id, f, due: nu + (ms || 0), ms: ms || 0, upprepa }); return id; };
  const ta = (id) => { const i = timers.findIndex((x) => x.id === id); if (i >= 0) timers.splice(i, 1); };
  const ctx = {
    document, window: { addEventListener() {}, removeEventListener() {}, scrollY: 0, matchMedia: () => ({ matches: false, addEventListener() {} }) },
    location: { hash: HASH(rutt), href: 'https://kb.test/v3/' + HASH(rutt) },
    localStorage: { getItem: (k) => (notis && k === 'zeus.v3.notiser' ? '1' : null), setItem() {}, removeItem() {} },
    Notification: notis ? Object.assign(function () {}, { permission: 'granted' }) : undefined,
    navigator: {}, setInterval: (f, ms) => satt(f, ms, true), setTimeout: (f, ms) => satt(f, ms, false), clearTimeout: ta, clearInterval: ta,
    fetch: async () => ({ ok: false, json: async () => ({}) }), crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' },
    URL, Intl, Date: FDate, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity,
    console: { log() {}, warn() {}, error() {} }, createClient: () => sb,
  };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.BYGGDA=BYGGDA;this.LASRYTM=LASRYTM;this.VY_SLINGA=VY_SLINGA;this.VANTAR_SLINGA=VANTAR_SLINGA;', ctx);
  const flush = async () => { for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r)); };
  // Kör den simulerade klockan ms framåt: varje timer i tidsordning, och väntar in löftena efter varje läsning.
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
  const synlighet = async (dold) => { document.hidden = dold; for (const f of lyss.visibilitychange || []) f(); await flush(); };
  return { ctx, sb, db, anrop, kor, flush, synlighet, auth, nu: () => nu, app: () => nod('app') };
}
// En provvy som läser exakt en källa och minns när; ersätter den riktiga vyn för tidsproven.
function provvy(s, rutt = 'hem') {
  const tider = [];
  s.ctx.BYGGDA[rutt] = async () => { tider.push(s.nu()); await s.sb.from('provkalla').select('*'); };
  return tider;
}
const sek = (ms) => Math.round(ms / 1000);

(async () => {
  // ---- 1. Anrop per öppen flik och 10 minuter, med de riktiga vyerna ----
  // N: den öppna vyn läses högst var 30:e sekund, alltså högst 20 gånger på 10 minuter, gånger det vyn läser per
  // gång (Cockpit, den tyngsta, ~35 källor), plus notiskön i bakgrunden högst var 5:e minut (2 läsningar).
  // Väntar på dig (#1068, Tobias 2026-11-25 "Ja väntar fliken") lägger menyns antal till: dess VANTAR_LAS källor
  // läses när menyn ritas första gången (räknas i den första läsningen nedan) och sedan genom läsrytmen högst var
  // 5:e minut, alltså 2 gånger till på 10 minuter. För Cockpit blir det högst 20 × 35 + 2 + 2 × 9 = 720; taket
  // N = 740 (74 per minut) lämnar plats för en källa till men inte för en enda extra omläsning (en omläsning av
  // Cockpit är 35, av menyns antal 9 utöver de två). Före glesare läsning läste samma flik 525 gånger per minut.
  // På Hem läses dessutom självständighetskortet (364, zeus_sjalvstandighet_dygn) i en egen bakgrundsslinga högst
  // var 5:e minut: 2 läsningar till på 10 minuter, alltså 4 bakgrundsläsningar på Hem (notiskön 2 och kortet 2).
  // Menyns antal läses på alla flikar och ryms redan i 20 × första läsningen. Cockpit läser inte kortet, så N ändras inte.
  // 420: menyns antal är källans (zeus_agarlage, en läsning); de nio källorna läses fortfarande för projektsidornas räl.
  // 2026-12-25: svaren på driftfrågorna är den elfte källan. För Cockpit 20 × 37 + 2 + 2 × 11 = 764, inom taket nedan.
  const VANTAR_LAS = 11;
  // 420: Cockpit läser källan zeus_agarlage en gång per läsning (36 källor): 20 × 36 + 2 + 2 × 10 = 742; taket höjs
  // med en källa per läsning till 760 (76 per minut), som fortfarande inte rymmer en extra omläsning (36).
  // 2026-12-25: Cockpit läser också zeus_projekt_drift (publicerad eller inte, 37 källor): 20 × 37 + 2 + 2 × 10 = 762;
  // taket höjs med en källa per läsning till 780 (78 per minut), som inte rymmer en extra omläsning (37).
  const N_COCKPIT = 780;
  // Stoppa Zeus i toppmenyn visar nödstoppets läge på alla sidor: en rad, högst en gång per minut, alltså 10 till på
  // 10 minuter. Tillsammans 790, som fortfarande inte rymmer en extra omläsning av Cockpit (37).
  const STOPP_LAS = 10;
  {
    // Menyns antal läser VANTAR_LAS källor, direkt efter inloggningen och genom läsrytmen (ingen egen timer).
    const s = setup({ rutt: 'hem' });
    provvy(s);
    await s.flush(); await s.kor(1000);
    const meny = s.anrop.filter((a) => a.k !== 'rpc:is_admin' && a.k !== 'from:provkalla' && a.k !== 'from:zeus_sjalvstandighet_dygn' && a.k !== 'from:zeus_installningar');
    // Stoppa Zeus i toppmenyn läser nödstoppets rad en gång; den räknas för sig.
    assert.equal(s.anrop.filter((a) => a.k === 'from:zeus_installningar').length, 1, 'stoppknappen läser läget en gång');
    assert.equal(meny.length, VANTAR_LAS, 'menyns antal läser ' + meny.length + ' källor: ' + meny.map((a) => a.k));
    assert(s.ctx.VANTAR_SLINGA && s.ctx.VANTAR_SLINGA.intervall >= s.ctx.LASRYTM.BAKGRUND_MS, 'menyns antal läses genom läsrytmen, högst var 5:e minut');
  }
  const matt = {};
  for (const rutt of ['cockpit', 'hem', 'beslut', 'portfolj', 'karta', 'ekonomi', 'zeus']) {
    const s = setup({ rutt, notis: true });
    await s.flush(); await s.kor(1000);
    const forsta = s.anrop.filter((a) => a.k !== 'rpc:is_admin').length;
    assert(forsta > 0, rutt + ': första läsningen gjordes');
    const fore = s.anrop.length;
    await s.kor(10 * MIN);
    const n = s.anrop.length - fore;
    matt[rutt] = { perLasning: forsta, tioMin: n, perMin: n / 10 };
    const bakgrund = rutt === 'hem' ? 4 : 2;
    assert(n <= 20 * forsta + bakgrund, rutt + ': högst 20 omläsningar och ' + bakgrund + ' bakgrundsläsningar på 10 min (' + n + ' anrop, ' + forsta + ' per läsning)');
    const sjalv = s.anrop.filter((a) => a.k === 'from:zeus_sjalvstandighet_dygn').length;
    assert(rutt === 'hem' ? sjalv >= 1 && sjalv <= 3 : sjalv === 0, rutt + ': självständighetskortet läses bara på Hem, högst var 5:e minut (' + sjalv + ')');
    if (rutt === 'cockpit') {
      const perGang = forsta - VANTAR_LAS - 1; // stoppknappen i toppmenyn läser sitt läge en gång, sedan högst en gång per minut
      assert(perGang * 20 + 2 + 2 * VANTAR_LAS <= N_COCKPIT, 'Cockpit läser ' + perGang + ' källor per gång (och menyns antal ' + VANTAR_LAS + '); justera N om den växt');
      assert(n <= N_COCKPIT + STOPP_LAS, 'Cockpit: högst ' + (N_COCKPIT + STOPP_LAS) + ' anrop per 10 min, fick ' + n);
    }
  }

  // ---- 2. Dold flik läser inget; synlig igen läser en gång, bara om läsningen är för gammal ----
  {
    const s = setup({ rutt: 'hem', notis: true });
    const tider = provvy(s);
    await s.flush(); await s.kor(1000);
    assert.equal(tider.length, 1, 'vybytet läser en gång');
    await s.synlighet(true);
    const fore = s.anrop.length;
    await s.kor(10 * MIN);
    assert.equal(s.anrop.length - fore, 0, 'ingen läsning alls (vy, notiskö) när fliken är dold i 10 min');
    await s.synlighet(false);
    assert.equal(tider.length, 2, 'fliken syns igen: vyn läses en gång direkt');
    // Notiskön och menyns antal (Väntar på dig) läser båda beslutskön; byggplanerna läses bara av menyns antal.
    assert.equal(s.anrop.filter((a) => a.t === s.nu() && a.k === 'from:zeus_byggplaner').length, 1, 'menyns antal (äldre än 5 min) läses en gång');
    assert.equal(s.anrop.filter((a) => a.t === s.nu() && a.k === 'from:zeus_beslutsko').length, 2, 'notiskön (äldre än 5 min) läses en gång, plus menyns antal');
    await s.synlighet(true); await s.kor(10000); await s.synlighet(false);
    assert.equal(tider.length, 2, 'dold i 10 s: ingen omläsning, senaste läsningen är inte äldre än 30 s');
    await s.kor(25000);
    assert.equal(tider.length, 3, 'nästa läsning kommer när 30 s gått');
    // Många visibilitychange i rad (flikbyten) läser inte mer än intervallet tillåter.
    for (let i = 0; i < 20; i++) { await s.synlighet(true); await s.kor(500); await s.synlighet(false); }
    assert.equal(tider.length, 3, 'tjugo flikbyten på 10 s ger ingen extra läsning');
  }

  // ---- 3. Öppen vy: var 30:e sekund, aldrig parallellt ----
  {
    const s = setup({ rutt: 'hem' });
    const tider = provvy(s);
    await s.flush(); await s.kor(10 * MIN);
    const glapp = tider.slice(1).map((t, i) => t - tider[i]);
    assert(glapp.every((g) => g >= s.ctx.LASRYTM.VY_MS), 'minst 30 s mellan läsningarna: ' + glapp.map(sek));
    assert(tider.length <= 21, 'högst 20 omläsningar på 10 min, fick ' + (tider.length - 1));
    assert(s.ctx.LASRYTM.VY_MS >= 30000 && s.ctx.LASRYTM.BAKGRUND_MS >= 300000, 'intervallen är minst 30 s och 5 min');
  }

  // ---- 4. Backoff vid 522 och nätverksfel, och tillbaka till 30 s när databasen svarar ----
  for (const lage of ['522', 'natfel']) {
    const s = setup({ rutt: 'hem' });
    const tider = provvy(s);
    await s.flush(); await s.kor(1000);
    s.db.lage = lage;
    const start = tider.length;
    await s.kor(40 * MIN);
    const fel = tider.slice(start - 1);
    const glapp = fel.slice(1).map((t, i) => sek(t - fel[i]));
    // Första felläsningen kommer efter 30 s; sedan 60, 120, 240, 480 och därefter högst 600 s (TICK_MS 5 s avrundning).
    const vant = [30, 60, 120, 240, 480, 600, 600];
    vant.forEach((v, i) => assert(glapp[i] >= v && glapp[i] <= v + 5, lage + ': väntan ' + i + ' är ' + glapp[i] + ' s, väntat ' + v + ' s'));
    assert(fel.length - 1 <= 10, lage + ': högst 10 läsningar på 40 min mot en sjuk databas, fick ' + (fel.length - 1));
    s.db.lage = 'ok';
    await s.kor(11 * MIN);
    const n = tider.length;
    await s.kor(2 * MIN);
    assert(tider.length - n >= 3, lage + ': efter en lyckad läsning gäller 30 s igen');
  }

  // ---- 5. En läsning som hänger: ingen parallell läsning, och den räknas som fel när den till slut svarar ----
  {
    const s = setup({ rutt: 'hem' });
    const tider = provvy(s);
    await s.flush(); await s.kor(1000);
    s.db.lage = 'hang';
    await s.kor(5 * MIN);
    assert.equal(tider.length, 2, 'medan läsningen hänger startar ingen ny läsning av samma vy');
    // Vyns begäran är den första som hänger. Menyns antal (Väntar på dig) och självständighetskortet (364) är egna
    // slingor som läser sina källor en gång när 5 minuter gått; de hänger också, men ingen källa läses två gånger.
    // Prövas per källa (L4): vyn har exakt en hängande begäran, kortet exakt en, och menyns antal exakt en läsning
    // (VANTAR_LAS begäranden; zeus_arende läses där med två olika frågor, så menyn prövas som en helhet).
    const perKalla = {};
    for (const k of s.db.hangandeK) perKalla[k] = (perKalla[k] || 0) + 1;
    const visa = JSON.stringify(perKalla);
    assert.equal(perKalla['from:provkalla'], 1, 'exakt en begäran från vyn väntar: ' + visa);
    assert.equal(perKalla['from:zeus_sjalvstandighet_dygn'], 1, 'exakt en begäran från självständighetskortet väntar: ' + visa);
    assert.equal(perKalla['from:zeus_agarnotis'], 1, 'exakt en begäran från ägarnotiserna väntar: ' + visa);
    const menyn = s.db.hangandeK.filter((k) => !['from:provkalla', 'from:zeus_sjalvstandighet_dygn', 'from:zeus_agarnotis', 'from:zeus_installningar'].includes(k));
    assert.equal(perKalla['from:zeus_installningar'], 1, 'exakt en begäran från stoppknappen väntar: ' + visa);
    assert.equal(menyn.length, VANTAR_LAS, 'menyns antal väntar med exakt en läsning: ' + visa);
    assert.equal(perKalla['from:zeus_byggplaner'], 1, 'menyns antal läses inte två gånger medan det hänger: ' + visa);
    assert.equal(s.db.hangande.length, 4 + VANTAR_LAS, 'vyn, kortet, ägarnotiserna, stoppknappen och menyns antal: en läsning var (' + visa + ')');
    s.db.lage = 'ok';
    while (s.db.hangande.length) s.db.hangande.shift()({ status: 200, ok: true });
    await s.flush();
    const slapptes = s.nu();
    await s.kor(59000);
    assert.equal(tider.length, 2, 'svaret tog över 20 s: räknas som fel, nästa läsning väntar 60 s');
    await s.kor(6000);
    assert.equal(tider.length, 3, 'och kommer efter 60 s');
    assert(tider[2] - slapptes >= 60000);
  }

  // ---- 6. Samma ägare: SIGNED_IN när en flik blir synlig startar inte om sidan ----
  {
    const s = setup({ rutt: 'hem' });
    const tider = provvy(s);
    await s.flush(); await s.kor(1000);
    const admin = () => s.anrop.filter((a) => a.k === 'rpc:is_admin').length;
    assert.equal(admin(), 1);
    for (const f of s.auth) f('SIGNED_IN', { user: { id: 'agare' } });
    await s.flush();
    assert.equal(admin(), 1, 'samma ägare: ingen ny åtkomstkontroll');
    assert.equal(tider.length, 1, 'samma ägare: vyn läses inte om');
    for (const f of s.auth) f('SIGNED_IN', { user: { id: 'annan' } });
    await s.flush();
    assert.equal(admin(), 2, 'en annan inloggning startar om och kontrollerar åtkomsten');
  }

  // ---- 7. Bakgrundsläsningen (notiskön) högst var 5:e minut och bara när fliken syns ----
  {
    const s = setup({ rutt: 'hem', notis: true });
    provvy(s);
    await s.flush(); await s.kor(1000);
    // Beslutskön läses av notiskön och av menyns antal (Väntar på dig); byggplanerna bara av menyns antal.
    const meny = () => s.anrop.filter((a) => a.k === 'from:zeus_byggplaner').length;
    const ko = () => s.anrop.filter((a) => a.k === 'from:zeus_beslutsko').length - meny();
    const agarnotiser = () => s.anrop.filter((a) => a.k === 'from:zeus_agarnotis').length;
    const fore = ko(), menyFore = meny(), agarFore = agarnotiser();
    await s.kor(30 * MIN);
    assert(ko() - fore <= 6 && ko() - fore >= 5, 'notiskön läses högst var 5:e minut: ' + (ko() - fore) + ' gånger på 30 min');
    assert(agarnotiser() - agarFore <= 6 && agarnotiser() - agarFore >= 5, 'ägarnotiser läses högst var 5:e minut');
    assert(meny() - menyFore <= 6 && meny() - menyFore >= 5, 'menyns antal läses högst var 5:e minut: ' + (meny() - menyFore) + ' gånger på 30 min');
  }

  console.log('test-v3-glesare-lasning: ok', JSON.stringify(matt));
})().catch((e) => { console.error(e); process.exit(1); });
