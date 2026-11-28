// #1110: Just nu — beslut med knappar, annars ägare ur läget, annars okänt.
// Tre lägen + två mutationer som blir röda utan rättningen.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date().toISOString();
const PID = U(1);
const BID = U(50);

function lage(extra = {}) {
  return {
    project_id: PID, projekt: 'Alfa', station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus',
    nasta_steg: 'Bygger del 2', varfor: null, sedan: T, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [],
    ...extra,
  };
}

function setup({ lageRader = null, ko = [], puls = [] } = {}) {
  const noder = new Map();
  const nod = (id) => {
    if (!noder.has(id)) noder.set(id, {
      id, innerHTML: '', textContent: '', hidden: id === 'pulsYta', value: '', className: '', dataset: {},
      addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [],
      classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
      setAttribute() {}, getAttribute: () => null, closest: () => null,
    });
    return noder.get(id);
  };
  // Sidans starta() kan köra async efter proven — ge den de noder den rör.
  ['app', 'meny', 'vy', 'vyRubrik', 'vyBeskrivning', 'vyNiva', 'projektRail', 'pulsYta', 'sekunderMeny', 'brodsmulaVy'].forEach(nod);
  const fraga = (t) => {
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; },
      then(ok, nej) {
        const data = t === 'zeus_beslutsko' ? ko : [];
        return Promise.resolve({ data, error: null }).then(ok, nej);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: { user: { id: 'a', email: 'a@b.se' } } } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: (t) => fraga(t),
    rpc: async (n) => {
      if (n === 'zeus_projekt_puls') return { data: puls, error: null };
      if (n === 'zeus_projektens_lage') {
        if (lageRader === null) return { data: null, error: { code: 'PGRST202', message: 'missing' } };
        return { data: lageRader, error: null };
      }
      if (n === 'is_admin') return { data: true, error: null };
      return { data: null, error: null };
    },
  };
  const lyss = {};
  const document = {
    getElementById: nod, addEventListener: (t, f) => { (lyss[t] = lyss[t] || []).push(f); },
    querySelectorAll: () => [], querySelector: () => null, body: { classList: { add() {}, remove() {}, toggle() {}, contains: () => false }, setAttribute() {} },
    hidden: false, title: '', activeElement: null, createElement: () => nod('el'),
  };
  const ctx = {
    createClient: () => sb, document,
    window: { addEventListener() {}, removeEventListener() {}, scrollY: 0, scrollTo() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) },
    location: { hash: '#projekt/' + PID + '/arbetsrum', href: 'https://kb.test/v3/' },
    localStorage: { getItem: () => null, setItem() {}, removeItem() {} },
    setInterval() { return 1; }, setTimeout: (f) => { f(); return 1; }, clearTimeout() {}, clearInterval() {},
    fetch: async () => ({ ok: false, json: async () => ({}) }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
  };
  vm.createContext(ctx);
  vm.runInContext(
    kod + ';this.pulsLang=pulsLang;this.pulsLista=pulsLista;this.pulsYtaRita=pulsYtaRita;this.lasPuls=lasPuls;this.lasProjektLage=lasProjektLage;this.beslutKort=beslutKort;this.lageData=null;'
    + 'Object.defineProperty(this,"lageDataRef",{get(){return lageData},set(v){lageData=v}});',
    ctx,
  );
  return { ctx, nod };
}

(async () => {
  // ---- Läge 1: väntar på dig med beslut + knappar ----
  const ko = [{
    kalla: 'agarbeslut', id: BID, niva: 'projekt', project_id: PID, projekt: 'Alfa',
    rubrik: 'Godkänn plan v6', beskrivning: 'Kort.', prioritet: 'hog', forfaller_at: null,
    belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara',
  }];
  const lrVantar = lage({
    lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på: Godkänn plan v6',
    vantar_pa_dig: [{ kalla: 'agarbeslut', id: BID, rubrik: 'Godkänn plan v6', skapad_at: T }],
    antal_vantar: 1,
  });
  let s = setup({ lageRader: [lrVantar], ko });
  // Sätt läget direkt (undviker schemaCheck i enhetstestet); pulsLang prövas i isolation.
  s.ctx.lageDataRef = new Map([[PID, lrVantar]]);
  const html1 = s.ctx.pulsLang(PID, { lageRad: lrVantar, ko });
  assert(html1.includes('data-jn="beslut"') || html1.includes('Godkänn plan v6'), html1);
  assert(html1.includes('data-svar="ja"') || html1.includes('class="ja"'), 'svarsknappar via beslutKort: ' + html1.slice(0, 400));
  assert(!html1.includes('Nästa del har ingen byggorder'), 'pulsorsak ska inte styra när läget väntar');

  // ---- Läge 2: står still utan ägarbeslut → vem äger ----
  const lrStill = lage({
    lage: 'blockerad', vem: 'zeus', nasta_steg: 'Behöver ny plan',
    varfor: 'Del 1 stoppades', vantar_pa_dig: [], antal_vantar: 0,
  });
  s = setup({ lageRader: [lrStill], ko: [] });
  const html2 = s.ctx.pulsLang(PID, { lageRad: lrStill, ko: [] });
  assert(html2.includes('data-jn="fastnat"') && html2.includes('Del 1 stoppades'), html2);
  assert(html2.includes('Zeus') || html2.includes('ligger hos'), html2);
  assert(!html2.includes('Nästa del har ingen byggorder'), html2);

  // ---- Läge 3: Zeus arbetar ----
  s = setup({ lageRader: [lage()], ko: [] });
  const html3 = s.ctx.pulsLang(PID, { lageRad: lage(), ko: [] });
  assert(html3.includes('data-jn="zeus"') && html3.includes('Bygger del 2'), html3);

  // ---- Okänt när läget saknas ----
  const htmlOk = s.ctx.pulsLang(PID, { lageRad: undefined, ko: [] });
  assert(htmlOk.includes('data-jn="okand"') || /okänt|Okänt|okand/i.test(htmlOk), htmlOk);
  assert(!/inget att göra/i.test(htmlOk), 'aldrig "inget att göra"');

  // ---- Mutation 1: utan lageRad-opts faller vi tillbaka till puls (bakåtkompat) ----
  s = setup({
    lageRader: [lrStill],
    puls: [{
      project_id: PID, projekt: 'Alfa', lage: 'star_still', rubrik: 'Del 1 har inte startat',
      del_nr: 1, titel: 'X', delar: 3, klara: 0, sedan: T, kostnad_sek: null, vantande_beslut: 0,
      orsak: 'Nästa del har ingen byggorder än', senaste: [],
    }],
  });
  await s.ctx.lasPuls();
  const bakat = s.ctx.pulsLang(PID);
  assert(bakat.includes('puls-rad') || bakat.includes('Står still'), 'utan opts: äldre pulsform');

  // ---- Mutation 2: Portföljlista styrs av läget + beslutKort (#1110 Exact) ----
  s = setup({});
  const beta = lage({ project_id: U(2), projekt: 'Beta', lage: 'zeus_arbetar', nasta_steg: 'Ritar karta' });
  s.ctx.lageDataRef = new Map([[PID, lrVantar], [U(2), beta]]);
  const lista = s.ctx.pulsLista(s.ctx.lageDataRef, ko);
  assert(lista.includes('Zeus arbetar'), lista);
  assert(lista.includes('data-jn="beslut"') || lista.includes('Godkänn plan v6'), 'Portfölj: beslut syns: ' + lista.slice(0, 500));
  assert(lista.includes('data-svar="ja"') || lista.includes('class="ja"'), 'Portfölj: svarsknappar via beslutKort');
  assert(lista.includes('#projekt/' + PID + '/arbetsrum'), 'länk till arbetsrum');

  // ---- Mutation 2b: pausad/klar i Portfölj Just nu = Pausad./Klar., aldrig Fastnat (#1128 Exact) ----
  const gamma = lage({ project_id: U(3), projekt: 'Gamma', lage: 'klar', nasta_steg: 'Levererat', vem: 'ingen', vantar_pa_dig: [] });
  const delta = lage({ project_id: U(4), projekt: 'Delta', lage: 'pausad', nasta_steg: 'Vilande', vem: 'ingen', vantar_pa_dig: [] });
  const block = lage({ project_id: U(5), projekt: 'Epsilon', lage: 'blockerad', nasta_steg: 'Stopp', varfor: 'Del 1 stoppades', vem: 'claude', vantar_pa_dig: [] });
  s.ctx.lageDataRef = new Map([[U(3), gamma], [U(4), delta], [U(5), block]]);
  const listaEtikett = s.ctx.pulsLista(s.ctx.lageDataRef, []);
  assert(listaEtikett.includes('data-jn="klar"') && listaEtikett.includes('<b>Klar.</b>'), 'klar → Klar.: ' + listaEtikett.slice(0, 400));
  assert(listaEtikett.includes('data-jn="pausad"') && listaEtikett.includes('<b>Pausad.</b>'), 'pausad → Pausad.: ' + listaEtikett.slice(0, 400));
  assert(listaEtikett.includes('data-jn="fastnat"') && listaEtikett.includes('Fastnat'), 'blockerad → Fastnat: ' + listaEtikett.slice(0, 400));
  assert(!/Gamma[\s\S]{0,200}Fastnat/i.test(listaEtikett), 'klar får inte bli Fastnat');
  assert(!/Delta[\s\S]{0,200}Fastnat/i.test(listaEtikett), 'pausad får inte bli Fastnat');

  // ---- Mutation 3: tom pulsData → okänt, aldrig tom sträng ----
  s = setup({ puls: [] });
  s.ctx.lageDataRef = null;
  // Töm pulsData explicit (lasPuls sätter Map).
  await s.ctx.lasPuls();
  const tom = s.ctx.pulsLista(null);
  assert(tom.length > 0 && /okänt|Okänt|okand/i.test(tom), 'aldrig tom Portfölj Just nu: ' + tom);
  assert(!/inget att göra/i.test(tom));

  // ---- Mutationer som blir röda om #1110-ordningen tas bort ----
  const src = fs.readFileSync(path.join(__dirname, 'v3/src/js/59-puls.js'), 'utf8');
  assert(src.includes('data-jn="beslut"') || src.includes("data-jn=\"beslut\""), 'mutation: beslut-gren finns');
  assert(/pulsLageRadHtml|data-jn="fastnat"|data-jn='fastnat'/.test(src), 'mutation: fastnat-gren finns');
  assert(src.includes('lasProjektLage'), 'mutation: Just nu läser läget');
  assert(src.includes('pulsBeslutFranKo') && src.includes('pulsLista(lageKarta,ko)'), 'mutation: Portfölj får ko');
  const pf = fs.readFileSync(path.join(__dirname, 'v3/src/js/49-portfolj.js'), 'utf8');
  assert(pf.includes('pulsLista(pfLageKartaForFilter(),pfPulsKo)') && pf.includes('function pfLageKartaForFilter'), 'mutation: Portfölj skickar beslutsko filtrerad på pfFilter');

  console.log('test-v3-just-nu: ok');
})().catch((e) => { console.error(e); process.exit(1); });
