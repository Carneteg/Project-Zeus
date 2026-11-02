// Kommandobryggan v3 skiva 1: Hem, Beslutskö och Ekonomi ritas ur kontrakterade vyer (192/193),
// svar går bara via zeus_agarbeslut_svara med kontrollerade argument, och en rad som bryter
// kontraktet visas aldrig. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/\u00a0/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(read('v3/src/js/05-schema.js').includes(read('src/js/01-keys.js').slice(
  read('src/js/01-keys.js').indexOf('function schemaCheck(s,v) {'), read('src/js/01-keys.js').indexOf('function keyMessage('))),
  'schemaCheck i v3 är samma som i nuvarande sida');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00';
const ko = [
  { kalla: 'agarbeslut', id: U(1), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga 389', beskrivning: 'Prov', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' },
  { kalla: 'eskalering', id: U(2), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Eskalering: budget_slut', beskrivning: 'Fortsätt?', prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_eskalering_svara' },
  { kalla: 'agarbeslut', id: U(3), niva: 'projekt', project_id: U(9), projekt: 'Polymorphic AI Engine: AI', rubrik: '<b>Byggorder</b>', beskrivning: null, prioritet: 'normal', forfaller_at: '2026-11-08T12:00:00+00:00', belopp_sek: 5, skapad_at: T, svar: 'zeus_agarbeslut_svara' },
];
const celler = [
  { niva: 'projekt', project_id: U(9), namn: 'Polymorphic AI Engine: AI som patchar', budget_sek: 230, forbrukat_manad_sek: 115.67, github_manad_sek: 2.64, forbrukat_totalt_sek: 115.67, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -115.67, manad_start: T },
  { niva: 'zeus', project_id: null, namn: 'Zeus', budget_sek: 1500, forbrukat_manad_sek: 15.63, github_manad_sek: 0.96, forbrukat_totalt_sek: 506.28, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -506.28, manad_start: T },
  { niva: 'gemensamt', project_id: null, namn: 'Utan projekt', budget_sek: null, forbrukat_manad_sek: 0, github_manad_sek: 0, forbrukat_totalt_sek: 0, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: 0, manad_start: T },
  { niva: 'totalt', project_id: null, namn: 'Hela Zeus', budget_sek: 2500, forbrukat_manad_sek: 131.3, github_manad_sek: 3.6, forbrukat_totalt_sek: 622.5, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -622.5, manad_start: T },
];
const roadmap = [
  { niva: 'zeus', project_id: null, kolumn: 'byggt', rubrik: 'Skiva 0', detalj: 'mergad', ref: '#388', lank: 'https://github.com/Carneteg/Project-Zeus/pull/388', ordning: 1, kalla: 'post', tid: T },
  { niva: 'zeus', project_id: null, kolumn: 'vantar', rubrik: 'Merga 194', detalj: 'Väntar på ditt svar i beslutskön', ref: '#394', lank: null, ordning: 0, kalla: 'beslut', tid: T },
  { niva: 'projekt', project_id: U(9), kolumn: 'byggt', rubrik: 'Del 1: Bryggans behörighet', detalj: 'Godkänd · 31.75 kr', ref: 'plan v3', lank: null, ordning: 1, kalla: 'byggplan', tid: T },
  { niva: 'projekt', project_id: U(9), kolumn: 'planerat', rubrik: 'Del 2: Modelladapter', detalj: 'Planerad', ref: 'plan v3', lank: 'javascript:alert(1)', ordning: 2, kalla: 'byggplan', tid: T },
];
const audit = [
  { niva: 'zeus', project_id: null, kontroll: 'sjalvtester', rubrik: 'Självtester i databasen', lage: 'ok', bevis: '95 av 95 funktioner gröna', kalla: 'zeus_selftest_logg', kontrollerad_at: T },
  { niva: 'zeus', project_id: null, kontroll: 'stabil_drift', rubrik: 'Stabil drift', lage: 'fel', bevis: '0 av 3 senaste dygnen stabila', kalla: 'zeus_drift_dygn', kontrollerad_at: T },
  { niva: 'projekt', project_id: U(9), kontroll: 'budget', rubrik: 'Budget', lage: 'ok', bevis: '115.67 av 230 kr (50 %)', kalla: 'zeus_cell_ekonomi', kontrollerad_at: T },
];
const handelser = [{ tid: T, niva: 'projekt', project_id: U(9), typ: 'byggorder', rubrik: 'Del 1: Bryggans behörighet', detalj: 'godkand', kostnad_sek: 31.75, aktor: 'zeus', kalla_id: U(5) }];

function setup(data) {
  const noder = new Map(), rpc = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, onclick: null, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const svar = (rows) => ({ select() { return this; }, order() { return this; }, limit() { return this; }, then(f, r) { return Promise.resolve({ data: rows, error: null }).then(f, r); } });
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: (v) => svar(data[v] || []),
    rpc: async (n, a) => { rpc.push([n, a]); return n === 'board_ladder_status' ? { data: [{ step: 0, next_threshold: null, net_this_month: 0 }], error: null } : { data: n === 'is_admin' ? false : { id: a?.p_id, status: a?.p_svar }, error: null }; },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyHem=vyHem;this.vyBeslut=vyBeslut;this.vyEkonomi=vyEkonomi;this.vyRoadmap=vyRoadmap;this.svaraBeslut=svaraBeslut;this.sorteraKo=sorteraKo;', ctx);
  return { ctx, nod, rpc };
}

(async () => {
  const ok = { zeus_beslutsko: ko, zeus_cell_ekonomi: celler, zeus_handelselogg: handelser, zeus_roadmap: roadmap, zeus_audit: audit };
  let s = setup(ok);
  // Beslutskön: hög prioritet först, sedan förfallodatum; HTML i rubriken visas som text.
  assert.deepEqual(s.ctx.sorteraKo(ko).map((r) => r.id), [U(2), U(3), U(1)]);
  await s.ctx.vyBeslut();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.indexOf(U(2)) < h.indexOf(U(3)) && h.indexOf(U(3)) < h.indexOf(U(1)), 'kön sorteras');
  assert(h.includes('Alla · 3') && h.includes('Projekt · 1') && h.includes('Zeus · 2'), 'filtren räknar per nivå');
  assert(!h.includes('<b>Byggorder</b>') && h.includes('&lt;b&gt;Byggorder'), 'rubriken escapas');
  assert(h.includes('href="/v2/#tasks"'), 'en eskalering besvaras i den gamla sidan på /v2/');
  assert.equal((h.match(/data-svar="ja"/g) || []).length, 2, 'bara ägarbeslut får Ja/Nej här');

  // Svar: bara zeus_agarbeslut_svara, med argument som följer kontraktet.
  const status = { textContent: '' }, knappar = [{ disabled: false }, { disabled: false }];
  const kort = { dataset: { id: U(1) }, querySelector: (q) => q === 'textarea' ? { value: '  Kör  ' } : status, querySelectorAll: () => knappar };
  await s.ctx.svaraBeslut(kort, 'ja');
  assert.deepEqual(s.rpc.filter(([n]) => n === 'zeus_agarbeslut_svara'), [['zeus_agarbeslut_svara', { p_id: U(1), p_svar: 'ja', p_kommentar: 'Kör' }]]);
  const lang = { ...kort, querySelector: (q) => q === 'textarea' ? { value: 'x'.repeat(1001) } : status };
  await s.ctx.svaraBeslut(lang, 'nej');
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_agarbeslut_svara').length, 1, 'för lång kommentar stoppas före anropet');

  // Ekonomi: cellerna, taket och kostnaden per händelse.
  await s.ctx.vyEkonomi();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Hela Zeus') && h.includes('2 500 kr') && h.includes('131,30 kr') && h.includes('230 kr'), 'ekonomin visar taket, totalen och projektets budget');
  assert(h.includes('Del 1: Bryggans behörighet') && h.includes('31,75 kr'), 'händelser med kostnad');

  // Hem: kön, Zeus separat och projektkortet.
  await s.ctx.vyHem();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('class="antal-stort">3<') && h.includes('1 från projekten · 2 från Zeus'), 'hem räknar beslut per nivå');
  assert(h.includes('Zeus eget arbete') && h.includes('15,63 kr') && h.includes('av taket 2 500 kr'), 'Zeus visas för sig');
  assert(h.includes('#projekt/' + U(9)) && h.includes('Polymorphic AI Engine'), 'projektkortet länkar till cellen');
  assert(h.includes('50 000 kr'), 'trappan har 50 000-steget');

  assert(h.includes('href="#zeus/roadmap"') && h.includes('Stabil drift'), 'en röd kontroll syns på Hem');

  // Roadmap och audit: Zeus visar bara Zeus, projektet bara sitt eget; röda kontroller först.
  await s.ctx.vyRoadmap('zeus', null);
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Skiva 0') && h.includes('Merga 194') && !h.includes('Del 1: Bryggans'), 'Zeus roadmap visar bara Zeus');
  assert(h.indexOf('Stabil drift') < h.indexOf('Självtester i databasen') && !h.includes('115.67'), 'audit sorterar fel först och visar inte projektets rader');
  await s.ctx.vyRoadmap('projekt', U(9));
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Del 1: Bryggans') && h.includes('Del 2: Modelladapter') && !h.includes('Skiva 0') && !h.includes('Stabil drift'), 'projektets roadmap och audit visar bara projektet');
  assert(!h.includes('javascript:'), 'en osäker länk visas aldrig');

  // En rad som bryter kontraktet visas aldrig.
  s = setup({ ...ok, zeus_beslutsko: [{ ...ko[0], niva: 'okand' }] });
  await s.ctx.vyBeslut();
  assert(s.nod('vy').innerHTML.includes('role="alert"') && !s.nod('vy').innerHTML.includes('Merga 389'), 'felaktig rad stoppas');
  console.log('test-v3-vyer: ok');
})().catch((e) => { console.error(e); process.exit(1); });
