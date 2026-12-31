// Kommandobryggan v3: projektpulsen (206). Varje läge får rätt text, text från databasen visas som text,
// ett svar som bryter kontraktet eller en funktion som saknas visas som "Okänt", och cellerna får pulsen överst.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(html.includes('<div id="pulsYta" hidden></div>'), 'ytan för pulsen finns ovanför vyn');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date().toISOString();
const rad = (n, lage, extra = {}) => ({ project_id: U(n), projekt: 'Projekt ' + n + ': test', lage, rubrik: 'Rubrik ' + n, del_nr: 4, titel: 'Mätbänk',
  delar: 5, klara: 3, sedan: T, kostnad_sek: null, vantande_beslut: 0, orsak: null, senaste: [], ...extra });

function setup(svar) {
  const noder = new Map(), rpc = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: () => ({ select() { return this; }, order() { return this; }, limit() { return this; }, eq() { return this; }, then(f, r) { return Promise.resolve({ data: [], error: null }).then(f, r); } }),
    rpc: async (n, a) => { rpc.push([n, a]); return n === 'zeus_projekt_puls' ? svar() : { data: null, error: null }; },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.lasPuls=lasPuls;this.pulsKort=pulsKort;this.pulsLang=pulsLang;this.pulsLista=pulsLista;this.pulsYtaRita=pulsYtaRita;this.visaRutt=visaRutt;this.BYGGDA=BYGGDA;', ctx);
  return { ctx, nod, rpc };
}

(async () => {
  const rader = [
    rad(1, 'arbetar', { rubrik: 'Bygger del 4 av 5: Mätbänk', kostnad_sek: 3.2, vantande_beslut: 1 }),
    rad(2, 'vantar', { rubrik: '1 beslut väntar på dig', vantande_beslut: 1 }),
    rad(3, 'star_still', { rubrik: 'Del 5 har inte startat', orsak: '<b>Budgeten</b> räcker inte' }),
    rad(4, 'koar', { rubrik: 'Del 5 står på tur' }),
    rad(5, 'klar', { rubrik: 'Alla 5 delar är klara', klara: 5 }),
    rad(6, 'pausad', { rubrik: 'Pausad', delar: 0, klara: 0, del_nr: null, titel: null,
      senaste: [{ tid: T, rubrik: 'Del 3 <i>godkänd</i>', detalj: 'godkand', kostnad_sek: 31.75 }] }),
  ];
  let s = setup(() => ({ data: rader, error: null }));
  await s.ctx.lasPuls();
  assert.equal(s.rpc[0][0], 'zeus_projekt_puls');
  assert.equal(s.rpc[0][1], undefined, 'pulsen tar inga argument');
  const k1 = s.ctx.pulsKort(U(1));
  assert(k1.includes('Zeus arbetar') && k1.includes('Bygger del 4 av 5: Mätbänk') && k1.includes('3,20 kr hittills') && k1.includes('sedan '), k1);
  assert(k1.includes('1 beslut väntar på dig'), 'ett väntande beslut syns även när Zeus arbetar');
  assert(k1.includes('3 av 5 delar klara') && k1.includes('width:60%'));
  assert(s.ctx.pulsKort(U(2)).includes('Väntar på dig'));
  const k3 = s.ctx.pulsKort(U(3));
  assert(k3.includes('Står still') && k3.includes('Orsak: &lt;b&gt;Budgeten&lt;/b&gt; räcker inte') && !k3.includes('<b>Budgeten'), k3);
  assert(s.ctx.pulsKort(U(4)).includes('Står på tur'));
  assert(s.ctx.pulsKort(U(5)).includes('Klar') && s.ctx.pulsKort(U(5)).includes('width:100%'));
  const k6 = s.ctx.pulsKort(U(6));
  assert(k6.includes('Pausad') && !k6.includes('delar klara'), 'utan plan visas ingen stapel');
  assert(s.ctx.pulsKort(U(9)).includes('Okänt'), 'ett projekt som saknas i pulsen är okänt');
  const lang = s.ctx.pulsLang(U(6));
  assert(lang.includes('Just nu') && lang.includes('Del 3 &lt;i&gt;godkänd&lt;/i&gt;') && lang.includes('31,75 kr'), lang);
  assert(s.ctx.pulsLang(U(2)).includes('href="#idag"'), 'väntar på dig länkar till beslutskön');
  assert.equal((s.ctx.pulsLista().match(/<li>/g) || []).length, 6, 'Portföljen får en rad per projekt');

  // Kontraktsbrott och saknad funktion visas som Okänt, aldrig som ett läge.
  s = setup(() => ({ data: [rad(1, 'flyger')], error: null }));
  await s.ctx.lasPuls();
  assert(s.ctx.pulsKort(U(1)).includes('Okänt – pulsen följer inte kontraktet'));
  s = setup(() => ({ data: null, error: { code: 'PGRST202', message: 'Could not find the function public.zeus_projekt_puls' } }));
  await s.ctx.lasPuls();
  assert(s.ctx.pulsKort(U(1)).includes('Okänt – migration 206 är inte i drift'));
  assert(s.ctx.pulsLista().includes('migration 206 är inte i drift'));

  // Cellen får Just nu överst (#1110: läge/okänt); utanför cellerna är ytan tom och dold.
  s = setup(() => ({ data: rader, error: null }));
  s.ctx.BYGGDA['projekt/arbetsrum'] = async () => { s.nod('vy').innerHTML = 'ARB'; };
  s.ctx.BYGGDA.hem = async () => { s.nod('vy').innerHTML = 'HEM'; };
  await s.ctx.visaRutt('#projekt/' + U(1) + '/arbetsrum');
  assert(!s.nod('pulsYta').hidden && s.nod('pulsYta').innerHTML.includes('Just nu'), 'cellen visar Just nu');
  // Utan 308 i stubben: okänt (aldrig tomt / "inget att göra").
  assert(/okänt|Okänt|okand/i.test(s.nod('pulsYta').innerHTML), 'utan läge: okänt i Just nu');
  await s.ctx.visaRutt('#gammal/hem');
  assert(s.nod('pulsYta').hidden && s.nod('pulsYta').innerHTML === '', 'Hem visar inte cellens yta');
  console.log('test-v3-puls: ok');
})().catch((e) => { console.error(e); process.exit(1); });

// Projektens läge (308) bredvid pulsen: körs här så att CI-listan i kontrakt.yml tar med det.
require('./test-v3-projektlage.cjs');
