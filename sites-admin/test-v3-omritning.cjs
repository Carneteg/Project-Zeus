// Kommandobryggan v3: den schemalagda omritningen (var 30:e sekund) nollställer inte det ägaren gjort, och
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
  vy.firstChild = null;
  Object.defineProperty(vy, 'innerHTML', {
    get: () => mall.replace(/<details#(\d+)>/g, (_, i) => '<details' + (kort[i].open ? ' open' : '') + '>'),
    set: (h) => {
      if(vy.firstChild)vy.firstChild.parentNode=null;
      vy.firstChild=String(h)?{parentNode:vy}:null;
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
  const lyssnare = new Map();
  const window = { scrollY: 0, scrollX: 0,
    addEventListener(typ,fn) { if(!lyssnare.has(typ))lyssnare.set(typ,new Set());lyssnare.get(typ).add(fn); },
    removeEventListener(typ,fn) { lyssnare.get(typ)?.delete(fn); },
    scrollTo(x, y) { this.scrollX = x; this.scrollY = y; },
    scrollHandelse(y) { this.scrollY=y;for(const fn of [...(lyssnare.get('scroll')||[])])fn(); },
    antalScrollLyssnare() { return lyssnare.get('scroll')?.size||0; }
  };
  const document = { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, createElement: (t) => ({ tagName: t.toUpperCase(), ...enkel(''), ...attr() }) };
  const ctx = { document, window, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval: (f, ms) => {intervall.push(ms);callbacks.set(ms,f)}, setTimeout() {}, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
    createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({ select() { return this; }, order() { return this; }, limit() { return this; }, then(f, r) { return Promise.resolve({ data: [], error: null }).then(f, r); } }), rpc: async () => ({ data: null, error: null }), functions: { invoke: async () => ({}) } }) };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.visaRutt=visaRutt;this.BYGGDA=BYGGDA;this.VY_MINNE=VY_MINNE;this.omritaAktuell=omritaAktuell;this.VY_SLINGA=VY_SLINGA;', ctx);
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
  await ctx.visaRutt('#gammal/hem');
  // Läsrytmen (09-lasrytm.js) tickar var femte sekund; vyn läses först när 30 s gått sedan vybytet.
  // Tidsstyrningen i sig prövas med simulerad klocka i test-v3-glesare-lasning.cjs.
  assert(s.intervall.includes(5000), 'läsrytmens tick är registrerad');
  assert(!s.intervall.includes(4000), 'ingen fyrasekundersläsning finns kvar');
  s.nod('app').hidden=false; // inloggad vy i schemaläggningsprovet
  const innanTick=ritningar;
  for(let i=0;i<4;i++){s.callbacks.get(5000)();await tick();}
  assert.equal(ritningar,innanTick,'vyn läses inte om direkt efter vybytet');
  s.ctx.VY_SLINGA.nasta=0;
  s.callbacks.get(5000)();await tick();
  assert.equal(ritningar,innanTick+1,'vyn läses när intervallet gått');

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
  await s2.ctx.visaRutt('#gammal/hem');
  await s2.ctx.visaRutt('#gammal/beslut');
  assert.equal(s2.vy.getAttribute('aria-busy'), null, 'inte upptagen när vyn är ritad');
  assert(s2.nod('vyStatus').hidden, 'statusraden är dold när vyn är ritad');
  s2.ctx.BYGGDA.hem = () => new Promise((r) => { klar = () => { s2.vy.innerHTML = 'HEM NY'; r(); }; });
  const p = s2.ctx.visaRutt('#gammal/hem');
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
  await s2.ctx.visaRutt('#gammal/hem').then(() => assert.fail('förväntade fel'), () => {});
  assert.equal(s2.vy.getAttribute('aria-busy'), null);
  let slappA; s2.ctx.BYGGDA.hem = () => new Promise((r) => { slappA = r; });
  s2.ctx.BYGGDA.beslut = () => new Promise(() => {});
  const gamla = s2.ctx.visaRutt('#gammal/hem');
  s2.ctx.visaRutt('#gammal/beslut');
  slappA(); await gamla;
  assert.equal(s2.vy.getAttribute('aria-busy'), 'true', 'nyare vy läses fortfarande');
  assert(!s2.nod('vyStatus').hidden);

  // Användaren hinner ändra kort och scroll under nätväntan. När svaret ersätter DOM får
  // dess scroll-reset inte räknas som en ny användarscroll, ens om renderingen väntar igen.
  const s3=setup();
  const innehall='<details><summary>A</summary>a</details><details open><summary>B</summary>b</details>';
  s3.ctx.BYGGDA.hem=async()=>{s3.vy.innerHTML=innehall;};
  await s3.ctx.visaRutt('#gammal/hem');s3.window.scrollY=420;
  let rita,slut;
  s3.ctx.BYGGDA.hem=()=>new Promise(r=>{
    rita=()=>{s3.vy.innerHTML=innehall;s3.window.scrollHandelse(0);};slut=r;
  });
  const vantan=s3.ctx.omritaAktuell();
  assert.equal(s3.ctx.omritaAktuell(),vantan,'dubbelt anrop återanvänder samma hämtning');
  const underVantan=s3.window.antalScrollLyssnare();
  s3.kort()[0].open=true;s3.kort()[1].open=false;s3.window.scrollHandelse(850);
  rita();slut();await vantan;
  assert.deepEqual(s3.kort().map(k=>k.open),[true,false],'senaste öppning och stängning följer med');
  assert.equal(s3.window.scrollY,850,'senaste användarscroll bevaras trots renderarens reset');
  assert.equal(underVantan,1,'en scroll-lyssnare under hämtningen');
  assert.equal(s3.window.antalScrollLyssnare(),0,'lyssnaren tas bort efter svar');
  assert(s3.ctx.VY_MINNE.get('hem|').includes('<details open><summary>A'),'minnesbilden har senaste kortläget');

  // Delvis omritning behåller roten: det senaste läget ska bevaras även utan DOM-byte.
  s3.ctx.BYGGDA.hem=()=>new Promise(r=>{slut=r;});
  const delvis=s3.ctx.omritaAktuell();s3.kort()[0].open=false;s3.window.scrollHandelse(630);slut();await delvis;
  assert.equal(s3.kort()[0].open,false);assert.equal(s3.window.scrollY,630);
  assert.equal(s3.window.antalScrollLyssnare(),0);

  // Fel och vybyte lämnar inte kvar lyssnare; gammal återställning får inte scrolla den nya vyn.
  s3.ctx.BYGGDA.hem=()=>{throw new Error('synkront fel');};
  assert.throws(()=>s3.ctx.omritaAktuell(),/synkront fel/);
  assert.equal(s3.window.antalScrollLyssnare(),0);
  s3.ctx.BYGGDA.hem=async()=>{throw new Error('async fel');};
  await assert.rejects(s3.ctx.omritaAktuell(),/async fel/);
  assert.equal(s3.window.antalScrollLyssnare(),0);
  s3.ctx.BYGGDA.hem=()=>new Promise(r=>{slut=r;});
  const gammalVy=s3.ctx.omritaAktuell();
  s3.ctx.BYGGDA.beslut=async()=>{s3.vy.innerHTML='NY VY';s3.window.scrollY=77;};
  await s3.ctx.visaRutt('#gammal/beslut');
  assert.equal(s3.window.antalScrollLyssnare(),0,'vybyte kopplar bort den gamla lyssnaren direkt');
  slut();await gammalVy;
  assert.equal(s3.window.scrollY,77,'den nya vyns scroll skrivs inte över');
  console.log('test-v3-omritning: ok');
})().catch((e) => { console.error(e); process.exit(1); });
