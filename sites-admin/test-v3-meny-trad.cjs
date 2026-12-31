// Kommandobryggan v3: Stoppa Zeus i toppmenyn (44-zeus-drift.js, Tobias 2026-12-24). Projektträdet i sidomenyn är
// borttaget; filen behåller sitt namn för att kontrakt.yml kör den. Knappen läser läget på nytt före varje tryck,
// frågar innan den skriver, släpper aldrig ett stopp den inte har visat och skriver inget när läget är oläsbart.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
function setup({ varde = false, lasFel = false, ja = true, skrivFel = false } = {}) {
  const noder = new Map(), lyssnare = [], logg = { skriv: [], fragor: [], las: 0 };
  const db = { varde };
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', dataset: {}, klasser: new Set(), addEventListener() {}, setAttribute() {}, removeAttribute() {},
    classList: { add() {}, remove() {}, toggle(k, pa) { pa ? noder.get(id).klasser.add(k) : noder.get(id).klasser.delete(k); } }, querySelector: () => null, querySelectorAll: () => [] }); return noder.get(id); };
  const rad = () => ({ nyckel: 'nodstopp', varde: db.varde, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: '2026-12-25T00:00:00+00:00' });
  const from = (t) => {
    let skriv = null;
    const k = new Proxy({}, { get(_, n) {
      if (n === 'then') return (ok, nej) => {
        if (t !== 'zeus_installningar') return Promise.resolve({ data: [], error: null }).then(ok, nej);
        if (skriv) { logg.skriv.push(skriv); if (skrivFel) return Promise.resolve({ data: null, error: { message: 'x' } }).then(ok, nej); db.varde = skriv.varde; } else logg.las++;
        const svar = lasFel ? { data: null, error: { message: 'x' } } : { data: [rad()], error: null };
        return Promise.resolve(db.vanta).then(() => svar).then(ok, nej);
      };
      if (n === 'update') return (v) => { skriv = v; return k; };
      return () => k;
    } });
    return k;
  };
  const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from, rpc: async () => ({ data: null, error: { message: 'x' } }) }),
    document: { getElementById: (id) => id === 'nodstoppStatus' ? null : nod(id), documentElement: { dataset: {} }, addEventListener(t, f) { if (t === 'click') lyssnare.push(f); }, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [], querySelector: () => null },
    window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: (t) => { logg.fragor.push(t); return ja; }, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';aktuellRutt=RUTT.idag;this.las=stoppLas;this.tryck=stoppTryck;this.satt=stoppSatt;this.SLINGA=STOPP_SLINGA;this.lasSlingaKor=lasSlingaKor;this.toastText=()=>$("toast").textContent;', ctx);
  return { ctx, db, logg, knapp: nod('stoppaZeus'), lyssnare };
}
let klart = false;
(async () => {
  // Stoppa: läs, visa, fråga, skriv, visa det nya läget. Vyn man står på ritas inte om till Drift.
  let s = setup(); await s.ctx.las();
  assert.equal(s.knapp.textContent, 'Stoppa Zeus');
  await s.ctx.tryck();
  assert.deepEqual(s.logg.skriv.map((x) => x.varde), [true]); assert.equal(s.logg.fragor.length, 1);
  assert.equal(s.knapp.textContent, 'Zeus är stoppad. Starta igen'); assert(s.knapp.klasser.has('pa'));
  assert.equal(s.ctx.document.getElementById('vy').innerHTML, '', 'Idag skrivs inte över');
  // Starta igen, också med bekräftelse.
  await s.ctx.tryck(); assert.deepEqual(s.logg.skriv.map((x) => x.varde), [true, false]); assert.equal(s.knapp.textContent, 'Stoppa Zeus');
  // Nej i bekräftelsen skriver inget.
  s = setup({ ja: false }); await s.ctx.las(); await s.ctx.tryck(); assert.equal(s.logg.skriv.length, 0);
  // Läget har ändrats sedan det visades: inget skrivs, knappen visar det verkliga läget.
  s = setup(); await s.ctx.las(); s.db.varde = true; await s.ctx.tryck();
  assert.equal(s.logg.skriv.length, 0); assert.equal(s.logg.fragor.length, 0); assert.equal(s.knapp.textContent, 'Zeus är stoppad. Starta igen');
  assert.match(s.ctx.toastText(), /redan stoppad/);
  // Läget kan inte läsas: inget skrivs och det sägs.
  s = setup({ lasFel: true }); await s.ctx.las().catch(() => {}); await s.ctx.tryck();
  assert.equal(s.logg.skriv.length, 0); assert.match(s.ctx.toastText(), /inget ändrades/);
  assert.equal(s.knapp.textContent, 'Stoppa Zeus (läget okänt)', 'ett oläst läge visas inte som igång');
  // Skrivningen misslyckas: det sägs, och knappen påstår inte att Zeus är stoppad.
  s = setup({ skrivFel: true }); await s.ctx.las(); await s.ctx.tryck();
  assert.equal(s.knapp.textContent, 'Stoppa Zeus'); assert.match(s.ctx.toastText(), /kunde inte bekräftas/);
  // Ett svar som var på väg när läget ändrades får inte skriva över det nya läget.
  s = setup(); await s.ctx.las();
  let slapp; s.db.vanta = new Promise((ok) => { slapp = ok; });
  const vantar = s.ctx.las(); s.ctx.satt({ varde: true }); slapp(); await vantar;
  assert.equal(s.knapp.textContent, 'Zeus är stoppad. Starta igen', 'ett äldre svar kastas');
  // Läsrytmen: inget läses när sidan är utloggad, en läsning åt gången, och ett fel väntar minst en minut.
  s = setup({ lasFel: true }); s.ctx.document.getElementById('app').hidden = true;
  assert.equal(s.ctx.lasSlingaKor(s.ctx.SLINGA), null); assert.equal(s.logg.las, 0, 'utloggad: ingen läsning');
  s.ctx.document.getElementById('app').hidden = false;
  const p1 = s.ctx.lasSlingaKor(s.ctx.SLINGA); assert(p1); assert.equal(s.ctx.lasSlingaKor(s.ctx.SLINGA), null, 'ingen parallell läsning'); await p1;
  assert.equal(s.ctx.SLINGA.fel, 1); assert(s.ctx.SLINGA.nasta - Date.now() >= 59000, 'väntar efter fel'); assert.equal(s.ctx.lasSlingaKor(s.ctx.SLINGA), null); assert.equal(s.logg.las, 1);
  klart = true; console.log('test-v3-meny-trad: OK (Stoppa Zeus i toppmenyn)');
})().catch((e) => { console.error(e); process.exit(1); });
process.on('exit', () => { if (!klart) process.exitCode = 1; });
require('./test-v3-stoppad-del.cjs');
