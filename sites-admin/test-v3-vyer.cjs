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

function setup(data, rpcFel = {}, lasFel = []) {
  const noder = new Map(), rpc = [], from = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, onclick: null, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const svar = (rows, error = null) => ({ select() { return this; }, eq() { return this; }, neq(c, v) { rows = rows.filter(r => r[c] !== v); return this; }, order() { return this; }, limit() { return this; }, in() { return this; }, then(f, r) { return Promise.resolve({ data: error ? null : rows, error }).then(f, r); } });
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: (v) => { from.push(v); return svar(data[v] || [], lasFel.includes(v) ? { message: 'nekad källa' } : null); },
    rpc: async (n, a) => { rpc.push([n, a]); if (rpcFel[n]) return { data: null, error: { message: rpcFel[n] } }; return n === 'board_ladder_status' ? { data: [{ step: 3, next_step: 4, next_threshold: 50000, net_this_month: 0 }], error: null } : { data: n === 'is_admin' ? false : { id: a?.p_id, status: a?.p_svar }, error: null }; },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyHem=vyHem;this.vyBeslut=vyBeslut;this.vyEkonomi=vyEkonomi;this.vyRoadmap=vyRoadmap;this.svaraBeslut=svaraBeslut;this.sorteraKo=sorteraKo;', ctx);
  return { ctx, nod, rpc, from };
}

(async () => {
  // Ägarbeslutens rader i zeus_agarbeslut: en fråga vars rad inte kan läsas får inget Ja (237, granskningen av 0fdfbcde).
  const agarRader = [{ id: U(1), typ: 'ovrigt', status: 'vantar', project_id: null }, { id: U(3), typ: 'ovrigt', status: 'vantar', project_id: U(9) }];
  const arbete = [{nyckel:'pr:664',typ:'pr',omrade:'Kommandobryggan',vantar_pa:'Gemini',nasta:'Granskning före merge',pr:664,pr_lage:'oppen',ci:'gron',head_sha:'ae0f9a0',lank:'https://github.com/Carneteg/Project-Zeus/pull/664',kalla:'github',andrad_at:T,synkad_at:T,ordning:1,lage:'pagar',sak:'Terminal utredning till beslutskön',ansvarig:'codex'}];
  const ok = { board_projects:[{id:U(99),slug:'project-zeus'}], zeus_beslutsko: ko, zeus_agarbeslut: agarRader, zeus_cell_ekonomi: celler, zeus_handelselogg: handelser, zeus_roadmap: roadmap, zeus_audit: audit, zeus_arbetslage:arbete };
  let s = setup(ok);
  // Beslutskön: hög prioritet först, sedan förfallodatum; HTML i rubriken visas som text.
  assert.deepEqual(s.ctx.sorteraKo(ko).map((r) => r.id), [U(2), U(3), U(1)]);
  await s.ctx.vyBeslut();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.indexOf(U(2)) < h.indexOf(U(3)) && h.indexOf(U(3)) < h.indexOf(U(1)), 'kön sorteras');
  assert(h.includes('Alla · 3') && h.includes('Projekt · 1') && h.includes('Zeus · 2'), 'filtren räknar per nivå');
  assert(!h.includes('<b>Byggorder</b>') && h.includes('&lt;b&gt;Byggorder'), 'rubriken escapas');
  assert(!h.includes('/v2/#tasks'), 'eskaleringar besvaras i v3, inte i den gamla sidan');
  assert.equal((h.match(/data-svar="ja"/g) || []).length, 2, 'bara ägarbeslut får Ja/Nej här');
  assert(!h.includes('Ja betyder') && !h.includes('Nej betyder'), 'utan vid_ja/vid_nej visas inget extra');

  // Svar: bara zeus_agarbeslut_svara, med argument som följer kontraktet.
  const status = { textContent: '' }, knappar = [{ disabled: false }, { disabled: false }];
  const kort = { dataset: { id: U(1) }, querySelector: (q) => q === 'textarea' ? { value: '  Kör  ' } : status, querySelectorAll: () => knappar };
  await s.ctx.svaraBeslut(kort, 'ja');
  assert.deepEqual(s.rpc.filter(([n]) => n === 'zeus_agarbeslut_svara'), [['zeus_agarbeslut_svara', { p_id: U(1), p_svar: 'ja', p_kommentar: 'Kör' }]]);
  const lang = { ...kort, querySelector: (q) => q === 'textarea' ? { value: 'x'.repeat(1001) } : status };
  await s.ctx.svaraBeslut(lang, 'nej');
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_agarbeslut_svara').length, 1, 'för lång kommentar stoppas före anropet');

  // Ett ja med kommentar på en byggplan: kommentaren ändrar inte planen, så ägaren får säga till en gång till (2026-12-22).
  const p = setup({ ...ok, zeus_agarbeslut: [{ ...agarRader[0], byggplan_id: U(77) }, agarRader[1]] }), fragor = [];
  let bekrafta = false; p.ctx.confirm = (x) => { fragor.push(x); return bekrafta; };
  await p.ctx.vyBeslut();
  const svarat = () => p.rpc.filter(([n]) => n === 'zeus_agarbeslut_svara').map(([, x]) => x.p_svar);
  await p.ctx.svaraBeslut(kort, 'ja'); assert.deepEqual(svarat(), []); assert(fragor[0].includes('kommentar ändrar den inte') && status.textContent.includes('Inget svar skickades'));
  await p.ctx.svaraBeslut(kort, 'nej'); assert.deepEqual(svarat(), ['nej']); assert.equal(fragor.length, 1, 'ett nej frågar inte');
  await p.ctx.svaraBeslut({ ...kort, querySelector: (q) => q === 'textarea' ? { value: ' ' } : status }, 'ja'); assert.equal(fragor.length, 1, 'utan kommentar ingen fråga');
  await p.ctx.svaraBeslut({ ...kort, dataset: { id: U(3) } }, 'ja'); assert.equal(fragor.length, 1, 'bara byggplaner');
  bekrafta = true; await p.ctx.svaraBeslut(kort, 'ja'); assert.deepEqual(svarat(), ['nej', 'ja', 'ja', 'ja']);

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
  assert(h.includes('Nästa Board OS-steg: 50 000 kr i månaden'), 'aktuell Board OS-milstolpe visas från datakällan');

  assert(h.includes('href="#zeus/roadmap"') && h.includes('Stabil drift'), 'en röd kontroll syns på Hem');

  // Roadmap och audit: Zeus visar bara Zeus, projektet bara sitt eget; röda kontroller först.
  await s.ctx.vyRoadmap('zeus', null);
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Skiva 0') && h.includes('Merga 194') && !h.includes('Del 1: Bryggans'), 'Zeus roadmap visar bara Zeus');
  assert(h.includes('Terminal utredning till beslutskön') && h.includes('Granskning före merge') && h.includes('/pull/664') && h.includes('byggd, inte driftsatt'), 'aktuellt arbete hämtas från synkad backlogg och skiljs från drift');
  assert(h.indexOf('Stabil drift') < h.indexOf('Självtester i databasen') && !h.includes('115.67'), 'audit sorterar fel först och visar inte projektets rader');
  await s.ctx.vyRoadmap('projekt', U(9));
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Del 1: Bryggans') && h.includes('Del 2: Modelladapter') && !h.includes('Skiva 0') && !h.includes('Stabil drift'), 'projektets roadmap och audit visar bara projektet');
  assert(!h.includes('javascript:'), 'en osäker länk visas aldrig');
  // En nekad auditkälla får inte dölja den läsbara planen, och får inte bli tom/grön.
  const nekadAudit = setup(ok, {}, ['zeus_audit']);
  await nekadAudit.ctx.vyRoadmap('zeus', null);
  h = nbsp(nekadAudit.nod('vy').innerHTML);
  assert(h.includes('Skiva 0') && h.includes('Merga 194'), 'läsbar roadmap finns kvar när audit nekas');
  assert(h.includes('Kontrollerna kunde inte läsas. Deras läge är okänt.') && !h.includes('Inga kontroller ännu.'), 'nekad audit är okänd, aldrig en tom frisk kontrollista');
  const trasigAudit = setup({ ...ok, zeus_audit: [{ ...audit[0], lage: 'ogiltigt' }] });
  await trasigAudit.ctx.vyRoadmap('projekt', U(9));
  h = nbsp(trasigAudit.nod('vy').innerHTML);
  assert(h.includes('Del 1: Bryggans') && h.includes('Kontrollerna kunde inte läsas.') && !h.includes('Stabil drift'), 'ogiltig audit släpps inte igenom och nivågränsen består');
  const nekadPlan = setup(ok, {}, ['zeus_roadmap']);
  await nekadPlan.ctx.vyRoadmap('zeus', null);
  h = nbsp(nekadPlan.nod('vy').innerHTML);
  assert(h.includes('Planen kunde inte läsas. Läget är okänt.') && h.includes('Stabil drift') && !h.includes('Byggt · 0'), 'läsbar audit finns kvar när planen nekas, utan påhittade nollor');
  const felRoad = setup({...ok,zeus_arbetslage:[{...arbete[0],lage:'ogiltigt'}]});
  await felRoad.ctx.vyRoadmap('zeus',null);
  assert(felRoad.nod('vy').innerHTML.includes('Pågående arbete är okänt') && !felRoad.nod('vy').innerHTML.includes('Terminal utredning till beslutskön'), 'felaktig arbetskälla visas som okänd, inte tom eller aktiv');

  // Del 3: Ja betyder / Nej betyder ovanför knapparna, ur vid_ja och vid_nej i zeus_agarbeslut, escapade.
  const vidRader = [
    { id: U(1), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: 'Zeus <i>verkställer</i> & går vidare', vid_nej: 'Inget händer "alls"' },
    { id: U(3), typ: 'ovrigt', status: 'vantar', project_id: U(9), vid_ja: '<script>alert(1)</script>', vid_nej: '' },
  ];
  s = setup({ ...ok, zeus_agarbeslut: vidRader });
  await s.ctx.vyBeslut();
  h = nbsp(s.nod('vy').innerHTML);
  const kortDel = (id) => h.slice(h.indexOf('data-id="' + id + '"'), h.indexOf('</article>', h.indexOf('data-id="' + id + '"')));
  const k1 = kortDel(U(1)), k3 = kortDel(U(3));
  assert(k1.includes('Ja betyder:</b> Zeus &lt;i&gt;verkställer&lt;/i&gt; &amp; går vidare'), 'Ja betyder visas och escapas');
  assert(k1.includes('Nej betyder:</b> Inget händer &quot;alls&quot;'), 'Nej betyder visas och escapas');
  assert(!k1.includes('<i>') && !h.includes('<script>'), 'HTML i texterna blir aldrig markup');
  assert(k1.indexOf('Ja betyder') < k1.indexOf('Nej betyder') && k1.indexOf('Nej betyder') < k1.indexOf('<button'), 'texterna ligger ovanför knapparna');
  assert(k3.includes('Ja betyder:</b> &lt;script&gt;alert(1)&lt;/script&gt;') && !k3.includes('Nej betyder'), 'en saknad text visar inget extra');
  assert(!kortDel(U(2)).includes('betyder'), 'bara ägarbeslut får texterna');
  // Texterna läses i zeus_agarbeslut utan ny vy, och Ja/Nej finns kvar när de inte kan läsas.
  assert(s.from.includes('zeus_agarbeslut') && !s.from.some((v) => /vid_/.test(v)), 'texterna läses ur zeus_agarbeslut');
  s = setup({ ...ok, zeus_agarbeslut: [{ id: U(1), typ: 'ovrigt', status: 'vantar', project_id: null }] });
  await s.ctx.vyBeslut();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('betyder') && h.includes('data-svar="nej"'), 'utan texter visas inget extra och knapparna finns kvar');

  // 215: Ja, och stanna efter denna del. Bara på en väntande fråga merge_pr med projekt (läses i zeus_agarbeslut).
  const agarbeslut = [
    { id: U(3), typ: 'merge_pr', status: 'vantar', project_id: U(9) },
    { id: U(4), typ: 'ovrigt', status: 'vantar', project_id: U(9) },
  ];
  const ko4 = [...ko, { ...ko[2], id: U(4), rubrik: 'Annan fråga' }];
  const stannaKort = (id, st) => ({ dataset: { id }, querySelector: (q) => q === 'textarea' ? { value: '' } : st, querySelectorAll: () => [{ disabled: false }] });
  const anrop = (x) => x.rpc.filter(([n]) => n === 'zeus_projekt_pausa_checkpoint' || n === 'zeus_agarbeslut_svara');
  s = setup({ ...ok, zeus_beslutsko: ko4, zeus_agarbeslut: agarbeslut });
  await s.ctx.vyBeslut();
  h = nbsp(s.nod('vy').innerHTML);
  assert.equal((h.match(/data-stanna="1"/g) || []).length, 1, 'bara frågan om merge med projekt får stanna-knappen');
  const kortHtml = (id) => h.slice(h.indexOf('data-id="' + id + '"'), h.indexOf('</article>', h.indexOf('data-id="' + id + '"')));
  assert(kortHtml(U(3)).includes('Ja, och stanna efter denna del') && !kortHtml(U(4)).includes('data-stanna') && !kortHtml(U(1)).includes('data-stanna'), 'knappen ligger på rätt kort');
  assert(s.from.includes('zeus_agarbeslut'), 'typen läses i zeus_agarbeslut');
  // Utan zeus_agarbeslut (läsfel eller annan typ) finns ingen stanna-knapp.
  let s2 = setup({ ...ok, zeus_beslutsko: ko4, zeus_agarbeslut: [{ ...agarbeslut[0], status: 'ja' }] });
  await s2.ctx.vyBeslut();
  assert(!s2.nod('vy').innerHTML.includes('data-stanna'), 'en besvarad fråga får ingen stanna-knapp');
  // Ordningen: pausen först, sedan ja.
  let st = { textContent: '' };
  await s.ctx.svaraBeslut(stannaKort(U(3), st), 'ja', true);
  assert.deepEqual(JSON.parse(JSON.stringify(anrop(s))), [
    ['zeus_projekt_pausa_checkpoint', { p_projekt: U(9), p_orsak: 'Ägaren stannar efter denna del (beslutskön).' }],
    ['zeus_agarbeslut_svara', { p_id: U(3), p_svar: 'ja', p_kommentar: null }]], 'pausen före ja');
  // En stanna-begäran på ett kort utan knappen skickar ingenting.
  s2 = setup({ ...ok, zeus_beslutsko: ko4, zeus_agarbeslut: agarbeslut });
  await s2.ctx.vyBeslut();
  await s2.ctx.svaraBeslut(stannaKort(U(4), { textContent: '' }), 'ja', true);
  assert.equal(anrop(s2).length, 0, 'ingen paus och inget ja för en fråga utan stanna-knapp');
  // Pausen är redan begärd: räknas som klar, ja skickas.
  s2 = setup({ ...ok, zeus_beslutsko: ko4, zeus_agarbeslut: agarbeslut }, { zeus_projekt_pausa_checkpoint: 'zeus_spärr: projektet pausas redan vid nästa säkra checkpoint' });
  await s2.ctx.vyBeslut();
  await s2.ctx.svaraBeslut(stannaKort(U(3), { textContent: '' }), 'ja', true);
  assert.deepEqual(anrop(s2).map(([n]) => n), ['zeus_projekt_pausa_checkpoint', 'zeus_agarbeslut_svara'], 'pausas redan räknas som klart');
  // Ett annat fel på pausen: inget ja skickas och ägaren ser varför.
  s2 = setup({ ...ok, zeus_beslutsko: ko4, zeus_agarbeslut: agarbeslut }, { zeus_projekt_pausa_checkpoint: 'zeus_spärr: projektet är inte aktivt (status pausad, fas Pausat)' });
  await s2.ctx.vyBeslut();
  st = { textContent: '' };
  await s2.ctx.svaraBeslut(stannaKort(U(3), st), 'ja', true);
  assert.deepEqual(anrop(s2).map(([n]) => n), ['zeus_projekt_pausa_checkpoint'], 'inget ja när pausen misslyckas');
  assert(st.textContent.includes('inget svar skickades') && st.textContent.includes('projektet är inte aktivt'), 'statusen säger att inget svar skickades');

  // En rad som bryter kontraktet visas aldrig.
  s = setup({ ...ok, zeus_beslutsko: [{ ...ko[0], niva: 'okand' }] });
  await s.ctx.vyBeslut();
  assert(s.nod('vy').innerHTML.includes('role="alert"') && !s.nod('vy').innerHTML.includes('Merga 389'), 'felaktig rad stoppas');
  console.log('test-v3-vyer: ok');
})().catch((e) => { console.error(e); process.exit(1); });
