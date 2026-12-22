// Kommandobryggan v3: vänsterkolumn + projektsida (#1091).
// Kör den byggda sidan i en vm: kolumnen finns bredvid, Zeus-vy-HTML ändras inte av rälen,
// klick på projekt öppnar projektsidan med kedja och återanvänt beslutKort, Alla projekt visar rutor,
// och rälen fylls ur samma Väntar-på-dig-läsning (inga egna timers).
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(html.includes('id="projektRail"'), 'layout har projektRail');
assert(html.includes(fs.readFileSync(path.join(__dirname, 'v3/src/js/63-projektsidor.js'), 'utf8').split('\n')[0]), '63-projektsidor.js finns i bygget');
assert(html.includes(fs.readFileSync(path.join(__dirname, 'v3/src/css/09-projekt-rail.css'), 'utf8').trim().slice(0, 40)), '09-projekt-rail.css finns i bygget');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const P1 = U(21), P2 = U(22), ZB = U(90);
const nu = Date.now(), min = (m) => new Date(nu - m * 60000).toISOString();
const lr = (id, projekt, x) => ({
  project_id: id, projekt, station: 'baslinje', lage: 'vantar_dig', vem: 'tobias',
  nasta_steg: 'Svara Proceed eller Adjust', varfor: null, sedan: min(30),
  vantar_pa_dig: [{ kalla: 'agarbeslut', id: ZB, rubrik: 'Baslinje Proceed', skapad_at: min(30) }],
  antal_vantar: 1, motsagelser: [], ...x,
});

function data() {
  return {
    zeus_beslutsko: [
      { kalla: 'agarbeslut', id: ZB, niva: 'projekt', project_id: P1, projekt: 'Mingle: test', rubrik: 'Baslinje Proceed', beskrivning: 'Kort.', prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: min(40), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'agarbeslut', id: U(91), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga PR', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: min(10), svar: 'zeus_agarbeslut_svara' },
      { kalla: 'ide', id: U(92), niva: 'projekt', project_id: P2, projekt: 'Polymorphic', rubrik: 'Godkänn idé', beskrivning: 'KÖR. Bra.', prioritet: 'normal', forfaller_at: null, belopp_sek: 100, skapad_at: min(80), svar: 'zeus_ide_besluta' },
    ],
    zeus_agarbeslut: [
      { id: ZB, typ: 'ovrigt', status: 'vantar', bunt: 'baslinje', project_id: P1, vid_ja: 'Proceed', vid_nej: 'Adjust', detaljer: 'Rapport' },
      { id: U(91), typ: 'merge_pr', status: 'vantar', pr_nummer: 1, vid_ja: 'Merga', vid_nej: 'Nej' },
    ],
    lage: [
      lr(P1, 'Mingle'),
      lr(P2, 'Polymorphic', { station: 'ide', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Zeus arbetar', vantar_pa_dig: [], antal_vantar: 0 }),
    ],
    board_projects: [
      { id: P1, name: 'Mingle', status: 'aktiv', slug: 'mingle', phase: 'Baslinje', created_at: min(900) },
      { id: P2, name: 'Polymorphic', status: 'aktiv', slug: 'polymorphic', phase: 'Idé', created_at: min(800) },
      { id: U(23), name: 'Avvecklat', status: 'dödad', slug: 'x', phase: 'Avvecklat', created_at: min(700) },
    ],
    zeus_projekt_forlopp: [
      { project_id: P1, projekt: 'Mingle', bygg_status: 'pagaar', url: null, budget_bygge_sek: 1000, hojningar_sek: 0, forbrukat_bygge_sek: 100, bygg_uppdrag: 1, bygg_klara: 0, bygg_misslyckade: 0, pagaende: 1, snitt_per_bygg_sek: null, senast: null, karta_ritad_at: null, komponenter_finns: 0, komponenter_delvis: 0, komponenter_saknas: 0, kvar: [], uppdrag_tak_sek: 50, utanfor_scope: [], scope_instruktion: null, senaste_fel: null, stoppad_av_kostnad: false, uppdrag_kvar_uppskattning: 1, kostnad_per_uppdrag_uppskattning: 10, budget_kvar_sek: 900, trolig_total_sek: 200, kraver_atgard: null, kravversion: null, levererad_kravversion: null, tillagg_vantar: 0, vantar_pa: null },
    ],
    zeus_handelselogg: [
      { tid: min(5), niva: 'projekt', project_id: P1, typ: 'byggorder', rubrik: 'Bygg startad', detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(50) },
      { tid: min(4), niva: 'zeus', project_id: null, typ: 'installning', rubrik: 'Zeus-global händelse', detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(51) },
      { tid: min(3), niva: 'projekt', project_id: P2, typ: 'byggorder', rubrik: 'Polymorphic bygg', detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(52) },
    ],
    zeus_byggplaner: [
      { id: U(70), project_id: P1, version: 3, status: 'godkand', repo_orsak: 'repo_ej_last', created_at: min(100) },
      { id: U(71), project_id: P2, version: 1, status: 'godkand', repo_orsak: null, created_at: min(90) },
    ],
    zeus_pagar_nu: [],
    zeus_arbetslage: [],
    zeus_arende: [],
  };
}

let D = data(), fel = {}, hang = {};
function fraga(t) {
  const f = []; let lim = Infinity;
  const k = {
    select() { return k; }, order() { return k; }, limit(n) { lim = n; return k; },
    eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
    or() { return k; },
    insert() { return k; }, update() { return k; }, upsert() { return k; }, delete() { return k; },
    then(ok, nej) {
      if (hang[t]) return new Promise(() => {});
      return Promise.resolve(fel[t] ? { data: null, error: { message: 'nej' } } : { data: (D[t] || []).filter((r) => f.every((fn) => fn(r))).slice(0, lim), error: null }).then(ok, nej);
    },
  };
  return k;
}
const elements = new Map();
function el(id) {
  if (!elements.has(id)) elements.set(id, {
    id, innerHTML: '', textContent: '', hidden: id === 'app' ? false : false, value: '', className: '', style: {}, dataset: {},
    addEventListener() {}, focus() {}, querySelector(sel) {
      if (sel === 'button') return null;
      return null;
    },
    querySelectorAll: () => [], closest: () => null, matches: () => false,
    classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
    setAttribute(k, v) { this[k] = String(v); }, getAttribute(k) { return this[k] ?? null; }, removeAttribute(k) { delete this[k]; },
    parentNode: { insertBefore() {} },
  });
  return elements.get(id);
}
const lyss = {};
const sb = {
  auth: { getSession: async () => ({ data: { session: { user: { id: 'agare', email: 'a@b.se' } } } }), onAuthStateChange() {}, signOut: async () => ({}) },
  from: (t) => fraga(t),
  rpc: async (namn) => {
    if (namn === 'is_admin') return { data: true, error: null };
    if (namn === 'zeus_projektens_lage') return fel.lage ? { data: null, error: { message: 'nej' } } : { data: D.lage, error: null };
    if (namn === 'zeus_projekt_puls') {
      if (fel.puls) return { data: null, error: { message: 'nej' } };
      // Minimal pulsrad per projekt (kontraktets required-fält).
      const rader = (D.lage || []).map((r) => ({
        project_id: r.project_id, projekt: r.projekt, lage: r.lage === 'zeus_arbetar' ? 'arbetar' : (r.lage === 'vantar_dig' ? 'vantar' : (r.lage === 'pausad' ? 'pausad' : (r.lage === 'klar' ? 'klar' : 'star_still'))),
        rubrik: r.nasta_steg || 'Puls', del_nr: null, titel: null, delar: 0, klara: 0, sedan: r.sedan,
        kostnad_sek: null, vantande_beslut: r.antal_vantar || 0, orsak: r.lage === 'blockerad' ? (r.varfor || 'hinder') : null,
        senaste: [],
      }));
      return { data: rader, error: null };
    }
    return { data: null, error: null };
  },
  functions: { invoke: async () => ({ data: null, error: null }) },
};
const document = {
  getElementById: el, hidden: false, title: '', activeElement: null, body: { setAttribute() {} },
  addEventListener: (t, f) => { (lyss[t] = lyss[t] || []).push(f); },
  querySelectorAll: () => [], querySelector: () => null, createElement: () => el('el'),
};
const ctx = {
  document, window: { addEventListener() {}, removeEventListener() {}, scrollY: 0, scrollTo() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) },
  location: { hash: '#cockpit', href: 'https://kb.test/v3/#cockpit' },
  localStorage: { getItem: () => null, setItem() {}, removeItem() {} },
  navigator: {}, setInterval() { return 1; }, setTimeout, clearTimeout, clearInterval() {},
  fetch: async () => ({ ok: false, json: async () => ({}) }),
  crypto: { randomUUID: () => '11111111-2222-4333-8444-555555555555' },
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
  createClient: () => sb,
};
vm.createContext(ctx);
vm.runInContext(kod + ';this.prRailFranVantar=prRailFranVantar;this.prRailHtml=prRailHtml;this.prRailRita=prRailRita;this.prRailOppna=prRailOppna;this.prFarg=prFarg;this.prKedjaLage=prKedjaLage;this.prHuvudHtml=prHuvudHtml;this.prLageKort=prLageKort;this.prLageKortKort=prLageKortKort;this.prPlanPreliminar=prPlanPreliminar;this.prPreliminarText=prPreliminarText;this.prSenasteHandelse=prSenasteHandelse;this.prHinderText=prHinderText;this.prAgerarIgenText=prAgerarIgenText;this.PR_LEDARBESLUT_PLATS=PR_LEDARBESLUT_PLATS;this.BYGGDA=BYGGDA;this.tolkaHash=tolkaHash;this.visaRutt=visaRutt;this.ritaMeny=ritaMeny;this.vantarLas=vantarLas;this.beslutKort=beslutKort;this.RUTT=RUTT;Object.defineProperty(this,"aktuellRutt",{get(){return aktuellRutt},set(v){aktuellRutt=v}});Object.defineProperty(this,"valtProjekt",{get(){return valtProjekt},set(v){valtProjekt=v}});Object.defineProperty(this,"prRailOpp",{get(){return prRailOpp},set(v){prRailOpp=!!v}});', ctx);

(async () => {
  el('app').hidden = false;
  el('meny'); el('vy'); el('vyRubrik'); el('vyBeskrivning'); el('vyNiva'); el('projektRail'); el('sekunderMeny'); el('brodsmulaVy'); el('pulsYta');
  // ---- rutter ----
  assert.equal(ctx.tolkaHash('#alla-projekt').rutt.id, 'alla-projekt');
  assert.equal(ctx.tolkaHash('#projektsida/' + P1).rutt.id, 'projektsida');
  assert.equal(ctx.tolkaHash('#projektsida/' + P1).projekt, P1);
  assert.equal(ctx.tolkaHash('#projektsida/inte-uuid').rutt.id, 'hem');

  // ---- färgpalett ----
  assert.equal(ctx.prFarg({ name: 'Mingle', slug: 'mingle' }), '#f0a24a');
  assert.equal(ctx.prFarg({ name: 'Polymorphic Demo', slug: 'polymorphic' }), '#4fc1b0');
  assert.equal(ctx.prFarg({ name: 'Elpriskollen', slug: 'elpriskollen' }), '#6fa8f5');

  // ---- kedjeläge: klar på aktuellt steg ska bli klar, inte vantar (Gemini på #1105) ----
  const lrKlar = { station: 'baslinje', lage: 'klar', vem: 'ingen', vantar_pa_dig: [], antal_vantar: 0, motsagelser: [] };
  assert.equal(ctx.prKedjaLage(1, lrKlar, false, false), 'klar');
  assert.equal(ctx.prKedjaLage(0, lrKlar, false, false), 'klar');
  assert.equal(ctx.prKedjaLage(2, lrKlar, false, false), 'senare');

  // ---- räl ur vantar-läsning ----
  const d = await ctx.vantarLas();
  const olastRalsiffror = ctx.prRailFranVantar(d);
  assert.equal(olastRalsiffror.zeusAntal, null, 'Zeus väntande utan läsbar klassning räknas inte');
  assert.equal(olastRalsiffror.projekt.find(p=>p.id===P1).antal, null, '308-raden ersätter inte saknad ägarklass');
  const klinje={...d,agar:{data:[
    { ...D.zeus_agarbeslut[0],beslutsklass:'affar' },
    { ...D.zeus_agarbeslut[1],project_id:null,beslutsklass:'agaratgard' },
  ]}};
  const m = ctx.prRailFranVantar(klinje);
  assert(m && m.projekt.length === 2, 'rälen visar aktiva projekt, inte avvecklade');
  assert.equal(m.zeusAntal, 1, 'Zeus-raden räknar läsbart klassade Zeus-beslut');
  assert(m.projekt.some(p=>p.id===P1&&p.antal===1), 'Mingle har en klassad fråga');
  const railHtml = ctx.prRailHtml(m, P1);
  assert(railHtml.includes('Zeus själv'), 'ZEUS-grupp');
  assert(railHtml.includes('Mingle') && railHtml.includes('Polymorphic'), 'projektrader');
  assert(railHtml.includes('Alla projekt'), 'knapp Alla projekt');
  assert(railHtml.includes('aria-current="page"'), 'aktiv projekt rad');
  assert(railHtml.includes('#projektsida/' + P1), 'länk till projektsida');
  assert(!railHtml.includes('Avvecklat'), 'avvecklade döljs');

  // ---- räl i DOM ----
  ctx.prRailRita(m, null);
  assert(el('projektRail').innerHTML.includes('Zeus själv'), 'rail ritas i DOM');

  // ---- projektläge (#1141/#1144): etiketter matchar data; ingen överclaim ----
  assert(typeof ctx.prLageKort === 'function', 'prLageKort finns');
  assert(ctx.prPlanPreliminar({ version: 3, status: 'godkand', repo_orsak: 'repo_ej_last' }), 'aktiv + repo_orsak → preliminär');
  assert(!ctx.prPlanPreliminar({ version: 1, status: 'godkand', repo_orsak: null }), 'null repo_orsak → inte preliminär');
  assert(!ctx.prPlanPreliminar({ version: 9, status: 'avslagen', repo_orsak: 'repo_ej_last' }), 'avslagen plan → inte preliminär');
  assert(!ctx.prPlanPreliminar({ version: 3, repo_orsak: 'repo_ej_last' }), 'utan status → inte preliminär');
  const lrP1 = D.lage.find((r) => r.project_id === P1);
  const lageHtml = ctx.prLageKort(lrP1, null, D.zeus_byggplaner[0], null, [{ tid: min(2), rubrik: 'Loggrad' }], null);
  assert(lageHtml.includes('Projektläge') && lageHtml.includes('Nästa åtgärd') && lageHtml.includes('Ansvarig'), 'läge-rubriker');
  assert(lageHtml.includes('Senaste händelse') && lageHtml.includes('Loggrad'), 'Senaste händelse = loggrad, inte verifierat');
  // K3: senaste verifierade resultat = senaste klara leveranskvittot (376); läsfel och inget kvitto syns olika.
  assert(lageHtml.includes('Senaste verifierade resultat') && lageHtml.includes('Kunde inte läsas.'), 'utan kvittoläsning: Kunde inte läsas');
  const SHA = 'a'.repeat(40);
  const kvitto = { order_id: U(60), project_id: P1, pr_nummer: 7, mergad_sha: SHA, adress: 'https://zeus-mingle.vercel.app', status: 'klar', klar_at: min(20) };
  const medKvitto = ctx.prLageKort(lrP1, null, null, null, [], null, { fel: false, rad: kvitto });
  assert(medKvitto.includes('Levererad PR #7') && medKvitto.includes('merge aaaaaaa') && medKvitto.includes('https://zeus-mingle.vercel.app'), 'klart kvitto visas');
  assert(ctx.prLageKort(lrP1, null, null, null, [], null, { fel: false, rad: null }).includes('Inget verifierat resultat ännu.'), 'inget kvitto');
  assert(ctx.prLageKortKort(lrP1, null, null, null, { fel: true, rad: null }).includes('Verifierat:</b> Kunde inte läsas.'), 'kompakt läsfel');
  assert(lageHtml.includes('Hinder') && lageHtml.includes('När Zeus agerar igen'), 'hinder och agerar igen');
  assert(lageHtml.includes('Projektledarens sparade förslag') && lageHtml.includes(ctx.PR_LEDARBESLUT_PLATS), 'plats för projektledare');
  assert(lageHtml.includes('preliminär') && lageHtml.includes('ingen läsning av repot registrerades'), 'preliminär med mänsklig orsak');
  assert(!lageHtml.includes('repo_ej_last'), 'rå repo_orsak-kod visas inte');
  assert((lageHtml.match(/preliminär/gi) || []).length === 1, 'preliminär bara en gång (inte i hinder)');
  const agerar = ctx.prAgerarIgenText(lrP1, null);
  assert(/Väntar på dig/.test(agerar) && /sedan /.test(agerar), 'agerar igen = lage + sedan ur datan');
  assert(!/var 10:e minut|När plats finns|stillaståendet|målet är nått/.test(agerar), 'inga hårdkodade schematexter');
  const agerarKlar = ctx.prAgerarIgenText({ ...lrP1, lage: 'klar', vem: 'ingen', vantar_pa_dig: [], antal_vantar: 0 }, null);
  assert(/^Klar · sedan /.test(agerarKlar), 'klar visar lage+sedan, inte mål-påstående');
  assert(!/målet är nått|Inget mer just nu/.test(agerarKlar), 'klar överclaimar inte');

  // ---- projektsida: 376 inte i drift (tabellen saknas) → Kunde inte läsas, sidan i övrigt hel ----
  fel.zeus_projekt_leveranskvitton = true;
  ctx.aktuellRutt = ctx.RUTT.projektsida;
  await ctx.BYGGDA.projektsida(P1);
  assert(el('vy').innerHTML.includes('pr-kedja') && el('vy').innerHTML.includes('Senaste verifierade resultat</dt><dd class="dampad">Kunde inte läsas.'), 'läsfel på kvittot fäller inte sidan');
  ctx.aktuellRutt = ctx.RUTT['alla-projekt'];
  await ctx.BYGGDA['alla-projekt']();
  assert(el('vy').innerHTML.includes('pr-alla-kort') && el('vy').innerHTML.includes('Verifierat:</b> Kunde inte läsas.'), 'läsfel på kvittot fäller inte Alla projekt');
  delete fel.zeus_projekt_leveranskvitton;
  // Ett ofullständigt kvitto räknas inte; ett klart gör det (filtret status=klar).
  D.zeus_projekt_leveranskvitton = [
    { order_id: U(61), project_id: P1, pr_nummer: 8, mergad_sha: 'b'.repeat(40), adress: 'https://zeus-mingle.vercel.app', status: 'ofullstandig', klar_at: null },
    kvitto,
  ];
  const tekniskt = U(93), oklassat = U(94);
  const originalKo = D.zeus_beslutsko.slice(), originalBeslut = D.zeus_agarbeslut.slice();
  const originalProjekt = D.board_projects[0], originalLage = D.lage[0];
  D.board_projects[0] = {...originalProjekt,phase:'Validering'};
  D.lage[0] = {...originalLage,antal_vantar:3,vantar_pa_dig:[...originalLage.vantar_pa_dig,
    {kalla:'agarbeslut',id:tekniskt,rubrik:'Teknikrad i gammal kö',skapad_at:min(1)},
    {kalla:'agarbeslut',id:oklassat,rubrik:'Oklassad rad i gammal kö',skapad_at:min(1)},
  ]};
  const baslinje = originalKo.find(r => r.id === ZB);
  D.zeus_beslutsko.push({...baslinje,id:tekniskt,rubrik:'Teknikrad i gammal kö'}, {...baslinje,id:oklassat,rubrik:'Oklassad rad i gammal kö'});
  D.zeus_agarbeslut = [
    {...originalBeslut[0],beslutsklass:'affar'}, ...originalBeslut.slice(1),
    { id:tekniskt,project_id:P1,status:'vantar',beslutsklass:'teknisk' },
    { id:oklassat,project_id:P1,status:'vantar',beslutsklass:null },
  ];
  ctx.aktuellRutt = ctx.RUTT.projektsida;
  const minglesBadge=()=>el('projektRail').innerHTML.split('href="#projektsida/'+P1+'"')[1]?.split('</a>')[0]||'';
  await ctx.visaRutt('#vantar');
  assert(minglesBadge().includes('Antal okänt')&&!minglesBadge().includes('3 beslut väntar'), 'Väntar på dig räknar inte råa 308-rader i rälen');
  await ctx.visaRutt('#projektsida/'+P1);
  assert(minglesBadge().includes('Antal okänt')&&!minglesBadge().includes('3 beslut väntar'), 'återkomst till projektet behåller okänt antal');
  const sida = el('vy').innerHTML;
  assert(sida.includes('Levererad PR #7') && !sida.includes('PR #8'), 'projektsidan visar klart kvitto, inte ofullständigt');
  assert(sida.includes('pr-sida') && sida.includes('pr-kedja'), 'projektsida med kedja');
  assert(sida.includes('pr-lage') && sida.includes('Svara Proceed eller Adjust'), 'projektläge med nästa åtgärd');
  assert(sida.includes('<dt>Fas</dt><dd>Validering</dd>') &&
    sida.includes('<dt>Kedjestation</dt><dd>Station 2 av 5 · Baslinje</dd>'), 'särskiljer registrerad fas och aktuell kedjestation');
  assert(sida.includes('preliminär') || sida.includes('Preliminär'), 'preliminär plan på projektsida');
  assert(sida.includes('Projektledarens sparade förslag'), 'projektledar-rad på sida');
  assert(sida.includes('Idé') && sida.includes('Baslinje') && sida.includes('Besök'), 'sex kedjesteg');
  assert(sida.includes('Baslinje Proceed'), 'P1-beslut syns');
  assert(!sida.includes('Godkänn idé'), 'P2-beslut saknas på P1 (M3)');
  assert(sida.indexOf('<article class="beslut') > sida.indexOf('id="prOvBeslut"') && sida.indexOf('<article class="beslut') < sida.indexOf('id="prMer"')
    && sida.split('<article class="beslut').length === 2, 'kortet står en gång, överst och inte i det hopfällda underlaget (Tobias 2026-12-22)');
  assert(sida.includes('Behöver dig') && sida.includes('Zeus gör nu') && sida.includes('Senast hänt'), 'sidopanel');
  assert(sida.includes('data-lage="vantar"') || sida.includes('Väntar på dig'), 'baslinjesteg väntar');
  assert(sida.includes('Bygg startad'), 'projektets händelse syns');
  assert(!sida.includes('Zeus-global händelse'), 'Zeus-global händelse filtreras bort (M4)');
  assert(!sida.includes('Polymorphic bygg'), 'annat projekts händelse filtreras bort (M4)');

  // ---- beslutKort återanvänds: exakt HTML från beslutKort ska finnas på sidan ----
  assert(typeof ctx.beslutKort === 'function', 'beslutKort finns');
  const p1Rad = D.zeus_beslutsko.find((r) => r.id === ZB);
  const kortHtml = ctx.beslutKort(p1Rad);
  assert(kortHtml && /class="[^"]*beslut/.test(kortHtml), 'beslutKort ger beslut-klass');
  assert(sida.includes(kortHtml), 'projektsidan bäddar in beslutKort-HTML oförändrad (M3)');
  assert(!sida.includes('Teknikrad i gammal kö')&&!sida.includes('Oklassad rad i gammal kö'), 'teknisk och oklassad rad visas inte som ägaråtgärd i kedjan');
  assert(sida.includes('Ägarbesluten kunde inte klassas fullständigt.')&&sida.includes('href="#beslut">Öppna beslutskön'), 'oklassad rad ger okänd täckning och fungerande källväg');
  fel.zeus_agarbeslut = true;
  await ctx.BYGGDA.projektsida(P1);
  const olast = el('vy').innerHTML;
  assert(olast.includes('Ägarbesluten kunde inte klassas fullständigt.')&&!olast.includes('Inga klassade öppna ägarbeslut'), 'läsfel räknas aldrig som tom beslutskö');
  assert(!olast.includes('Teknikrad i gammal kö')&&!olast.includes('Oklassad rad i gammal kö'));
  delete fel.zeus_agarbeslut;
  D.zeus_beslutsko = originalKo;
  D.zeus_agarbeslut = originalBeslut;
  D.board_projects[0] = originalProjekt;
  D.lage[0] = originalLage;

  // ---- esc runt projektnamn (M3) ----
  const xss = ctx.prHuvudHtml({ name: 'A <b>X</b>' }, '#f00', null, null, null, 0);
  assert(xss.includes('A &lt;b&gt;X&lt;/b&gt;'), 'projektnamn escapas');
  assert(!xss.includes('<b>X</b>'), 'rå <b> i namn syns inte');

  // ---- M5: fliken Projektsida dold utan valt projekt ----
  ctx.valtProjekt = null;
  ctx.ritaMeny(ctx.RUTT.portfolj);
  assert(!/Projektsida/.test(el('sekunderMeny').innerHTML), 'Projektsida dold utan valt projekt');
  ctx.valtProjekt = P1;
  ctx.ritaMeny(ctx.RUTT.portfolj);
  assert(/Projektsida/.test(el('sekunderMeny').innerHTML) && el('sekunderMeny').innerHTML.includes('#projektsida'),
    'Projektsida syns med valt projekt');

  // ---- alla projekt ----
  ctx.aktuellRutt = ctx.RUTT['alla-projekt'];
  await ctx.BYGGDA['alla-projekt']();
  const alla = el('vy').innerHTML;
  assert(alla.includes('pr-alla-rutnat') && alla.includes('pr-alla-kort'), 'rutnät');
  assert(alla.includes('Mingle') && alla.includes('Polymorphic'), 'båda projekten');
  assert(alla.includes('pr-stegstapel'), 'stegstapel');
  assert(alla.includes('pr-lage-kort') && alla.includes('Nästa:'), 'kompakt projektläge på Alla projekt');
  assert(alla.includes('Preliminär plan') || alla.includes('preliminär'), 'preliminär markering på Alla projekt');
  assert(!alla.includes('Avvecklat'), 'avvecklade visas inte');
  assert(alla.includes('Verifierat:</b> ') && alla.includes('Levererad PR #7') && alla.includes('Inget verifierat resultat ännu.'), 'Alla projekt: kvitto för Mingle, inget för Polymorphic');

  const oversikt=()=>el('vy').innerHTML.split('<h2>Projekt</h2>')[0];
  const ritaOversikt=async()=>{
    ctx.aktuellRutt=ctx.RUTT['alla-projekt'];
    await ctx.BYGGDA['alla-projekt']();
    return oversikt();
  };
  assert(oversikt().includes('data-agarportfolj') && oversikt().includes('Vad har Zeus levererat?'));
  assert(oversikt().includes('1</strong> projekt med verifierad leverans'));
  assert(oversikt().includes('Affärsnyttan är okänd.') && oversikt().includes('Kundupplevelse'));
  assert(oversikt().includes('Senast hämtat') && oversikt().includes('Senaste kända källhändelse'));
  assert(oversikt().includes('Minst 1</strong> ägarbeslut'), 'Klass saknas på äldre frågor. Idén har ett uttryckligt ägarbeslut.');
  const provaMerge=(krav,head,tidpunkt=min(1))=>{
    const sha='a'.repeat(40);
    const rad={status:'vantar',beslutsklass:'agaratgard',bunt:'cockpit272:42:'+sha};
    return ctx.apAgarklass(rad,new Map([['pr:42',{pr:42,head,kallor:true,krav,lage:'oppen',tid:tidpunkt}]]));
  };
  assert.strictEqual(provaMerge(true,'a'.repeat(40)),true);
  assert.strictEqual(provaMerge(false,'a'.repeat(40)),false);
  assert.strictEqual(provaMerge(true,'b'.repeat(40)),null);
  assert.strictEqual(provaMerge(true,'a'.repeat(40),min(240)),null);
  D.zeus_agarbeslut[0].beslutsklass='affar';
  D.zeus_agarbeslut[1].beslutsklass='teknisk';
  D.zeus_agarbeslut[1].project_id=null;
  const beslutat=await ritaOversikt();
  assert(beslutat.includes('2</strong> ägarbeslut i kön') && beslutat.includes('#projektsida/'+P1+'/beslut/'+ZB));
  assert(!beslutat.includes('Merga PR'), 'Den tekniska raden hamnar utanför ägarfrågorna.');
  fel.zeus_beslutsko=true;
  fel.zeus_projekt_leveranskvitton=true;
  const utanUnderlag=await ritaOversikt();
  assert(utanUnderlag.includes('Okänt</strong> ägarbeslut') && utanUnderlag.includes('Okänt</strong> projekt med verifierad leverans'));
  assert(utanUnderlag.includes('1</strong> projekt med pågående arbete'), 'Läsfel i två källor påverkar inte projektläget.');
  delete fel.zeus_beslutsko;
  delete fel.zeus_projekt_leveranskvitton;

  // ---- Alla projekt: läsfel ska synas, inte tom lista (Gemini på #1105) ----
  fel.board_projects = true;
  ctx.aktuellRutt = ctx.RUTT['alla-projekt'];
  await ctx.BYGGDA['alla-projekt']();
  assert(/kunde inte läsas|otillgänglig|fel/i.test(el('vy').innerHTML) || el('vy').innerHTML.includes('Projekten'), 'läsfel visas');
  delete fel.board_projects;

  // ---- Zeus-vy oförändrad: cockpit-byggaren finns kvar och rälen är separat DOM ----
  assert(typeof ctx.BYGGDA.cockpit === 'function', 'cockpit-vyn finns kvar');
  assert(html.includes('id="projektRail"') && html.includes('id="vy"'), 'rail och vy är skilda element');

  // ---- B1/ikonrad: räl synlig överallt; Zeus ~56 px i flödet; projektnivå utfälld ----
  const railCss = fs.readFileSync(path.join(__dirname, 'v3/src/css/09-projekt-rail.css'), 'utf8');
  const rutterSrc = fs.readFileSync(path.join(__dirname, 'v3/src/js/10-rutter.js'), 'utf8');
  const railJs = fs.readFileSync(path.join(__dirname, 'v3/src/js/63-projektsidor.js'), 'utf8');
  assert(rutterSrc.includes('prRailSatKlasser') || rutterSrc.includes("classList.add('pr-rail-visa')") || rutterSrc.includes("classList?.add?.('pr-rail-visa')"),
    'visaRutt sätter pr-rail-visa på alla vyer (B1)');
  assert(/--railikon\s*:\s*56px/.test(railCss), 'ihopfälld räl ~56 px (Tobias ikonrad)');
  assert(/body\.pr-rail-visa:not\(\.pr-rail-skjut\):not\(\.pr-rail-opp\)\s+#innehall\s*\{[^}]*padding-left\s*:\s*var\(--railikon\)/.test(railCss),
    'ihopfälld Zeus: padding-left = --railikon i #innehall (#vy ≥1600 på 1920)');
  assert(/body\.pr-rail-skjut\s+\.app\s*\{\s*padding-left\s*:\s*calc/.test(railCss),
    'räl-padding under pr-rail-skjut på projektnivå');
  assert(!/body\.pr-rail-visa\s+\.app\s*\{\s*padding-left\s*:\s*calc/.test(railCss),
    'ingen .app-padding under enbart pr-rail-visa');
  assert(!/pointer-events\s*:\s*none/.test(railCss.replace(/\/\*[\s\S]*?\*\//g, '')),
    'utfälld räl fångar klick (ingen pointer-events:none i CSS-regler)');
  assert(!/\.topp\s*\{[^}]*padding-left/.test(railCss) && !/\.topp\s*\{[^}]*margin-left\s*:\s*calc/.test(railCss),
    'rälen rör inte .topp (forenklad absolut)');
  assert(/aria-expanded/.test(railJs) && /data-pr-rail-toggle/.test(railJs),
    'utfällning har aria-expanded och toggle-knapp');
  assert(/aria-label="'\+\s*esc\(p\.name\)/.test(railJs) || railHtml.includes('aria-label="Mingle"'),
    'projektikoner har aria-label med namnet');
  assert(/Escape/.test(railJs) && /prRailOppna\(false\)/.test(railJs),
    'Escape och klick utanför fäller ihop');

  // ---- ihopfälld Zeus: aria-expanded false; utfälld true ----
  ctx.aktuellRutt = ctx.RUTT.cockpit;
  ctx.prRailOpp = false;
  const ihop = ctx.prRailHtml(m, 'zeus');
  assert(ihop.includes('aria-expanded="false"') && ihop.includes('data-pr-rail-toggle'),
    'ihopfälld Zeus har expand-knapp med aria-expanded=false');
  assert(ihop.includes('aria-label="Zeus själv"') && ihop.includes('aria-label="Mingle"'),
    'Zeus och projekt har aria-label');
  ctx.prRailOpp = true;
  const opp = ctx.prRailHtml(m, 'zeus');
  assert(opp.includes('aria-expanded="true"'), 'utfälld Zeus har aria-expanded=true');
  ctx.prRailOpp = false;
  ctx.aktuellRutt = ctx.RUTT.projektsida;
  const projRail = ctx.prRailHtml(m, P1);
  assert(!projRail.includes('data-pr-rail-toggle'), 'projektnivå har ingen expand-knapp (alltid utfälld)');

  console.log('test-v3-projektsidor: ok');
})().catch((e) => { console.error(e); process.exit(1); });

// Projektsidans översikt (steg 4, likt PandaOS) körs härifrån så att kontrakt.yml inte behöver ändras.
require('./test-v3-projekt-oversikt.cjs');
