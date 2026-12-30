// Kommandobryggan v3, paritet C etapp A: händelseloggen i Läge och drift, versioner per cell i Under huven,
// besök, köpklick och annonser per cell i Drift och notiser för nya beslut. Varje rad prövas, okänt visas som
// okänt, text escapas, ett annat projekts data syns aldrig och inget skrivs till databasen. Kör den byggda
// sidan i en vm med en låtsasklient (samma som test-v3-paritet-b.cjs).
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 36e5).toISOString();
const P = U(1), Q = U(2), F1 = U(21), F2 = U(22), REQ = U(77), B1 = U(31), B2 = U(32), R1 = U(41), R2 = U(42), L1 = U(51);
const nuManad = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Europe/Stockholm', year: 'numeric', month: '2-digit' }).format(new Date());
const drift = (pid, namn, extra = {}) => ({ project_id: pid, projekt: namn, slug: pid === P ? 'alfa' : 'beta', projekt_status: 'aktiv', bygg_status: 'klar', url: 'https://alfa.example.se', publicerad_at: T, klar_at: T, sammanfattning: 'Byggde <kassan>', mandat: ['publicera', 'salja'], budget_bygge_sek: 500, budget_verktyg_sek: 50, budget_annonser_sek: 0, budget_utskick_sek: 100, forbrukat_bygge_sek: 120.5, forbrukat_utskick_sek: 10, intakt_verifierad_sek: 99, stoppvillkor: 'Stoppa vid 0 köp', senaste_uppdrag: T, godkand_at: T, bokat_annonser_sek: 0, erbjudanden: 2, ...extra });
const infra = (pid, slug) => ({ project_id: pid, slug, repo: 'Carneteg/zeus-produkter', team_id: 't', status: 'klar', retry_at: T, created_at: T, service: null, code: null, repo_id: null, repo_sha: 'abc', vercel_project: 'zeus-' + slug, checked_at: T, hinder: null, http_status: null });
const bas = () => ({
  zeus_projekt_drift: [drift(P, 'Alfa <b>butik</b>'), drift(Q, 'Beta', { url: 'https://beta.example.se', sammanfattning: 'Hemligt beta' })],
  zeus_projekt_infrastruktur: [infra(P, 'alfa'), infra(Q, 'beta')],
  zeus_projekt_forlopp: [{ project_id: P, projekt: 'Alfa', budget_bygge_sek: 500, forbrukat_bygge_sek: 120, uppdrag_kvar_uppskattning: 1, trolig_total_sek: 520, kravversion: 4 }],
  zeus_projektbygge_referens: [{ project_id: P, slug: 'alfa', senaste_commit: 'deadbeef12', url: 'https://alfa.example.se', referens: 'zeus://projekt/' + P + '/bygge/deadbeef12' }],
  zeus_projektfil_status: [
    { id: F1, project_id: P, storage_sokvag: P + '/' + U(91) + '/plan.md', filnamn: 'plan<1>.md', typ: 'md', storlek: 10, sha256: 'a'.repeat(64), anteckning: 'Vår <plan>', anvand_i_ai: true, radering_begard: false, referens: 'zeus://projekt/' + P + '/fil/' + F1, skapad: T },
    { id: F2, project_id: P, storage_sokvag: P + '/' + U(92) + '/krav.pdf', filnamn: 'krav.pdf', typ: 'pdf', storlek: 10, sha256: 'b'.repeat(64), anteckning: null, anvand_i_ai: false, radering_begard: false, referens: 'zeus://projekt/' + P + '/fil/' + F2, skapad: T },
  ],
  agent_reports: [
    { id: 1, path: 'docs/rapporter/alfa/vecka-44.md', title: 'Alfa <vecka>', updated_at: T, content: 'Sålde <2>' },
    { id: 2, path: 'docs/rapporter/projekt-2026-V44.md', title: 'Portföljen', updated_at: T, content: 'alla projekt' },
    { id: 3, path: 'docs/rapporter/alfabet/x.md', title: 'Fel projekt', updated_at: T, content: 'nej' },
  ],
  zeus_kostnadsposter: [
    { kalla: 'ai', post_id: U(61), tid: T, belopp_sek: 1.2345, workspace_id: null, project_id: P, i_budget: true },
    { kalla: 'kop', post_id: U(62), tid: T, belopp_sek: '10.0000', workspace_id: null, project_id: P, i_budget: true },
    { kalla: 'modul', post_id: U(63), tid: T, belopp_sek: 0.5, workspace_id: null, project_id: null, i_budget: true },
    { kalla: 'github', post_id: U(64), tid: T, belopp_sek: 2, workspace_id: null, project_id: P, i_budget: false },
  ],
  board_projects: [{ id: P, name: 'Alfa: butik', status: 'aktiv' }, { id: Q, name: 'Beta', status: 'aktiv' }],
  zeus_installningar: [{ nyckel: 'boardos.manadstak_sek', varde: 1000 }, { nyckel: 'fordelning.skugga_till', varde: '2026-12-01' }],
  zeus_budgetbegaran: [
    { id: B1, manad: nuManad + '-01', begart_sek: 300, motivering: 'Behöver <mer> för annonser i Alfa under månaden.', status: 'vantar', beviljat_sek: null, ursprungligt_beviljat_sek: null, kommentar: null, skapad_at: T },
    { id: B2, manad: '2026-01-01', begart_sek: 100, motivering: 'Gammal begäran från januari med lång motivering.', status: 'beviljad', beviljat_sek: 100, ursprungligt_beviljat_sek: null, kommentar: null, skapad_at: T },
  ],
  zeus_fordelning_forslag: [{ id: U(71), manad: nuManad + '-01', version: 1, lage: 'skugga', poster: [{ project_id: P, belopp_sek: 200, motivering: 'Säljer <bäst>' }], summa_sek: 200, tak_sek: 1000, risk_beslut: 'godkand', sammanfattning: 'Ge Alfa mer pengar i månaden.', skapad_at: T }],
  zeus_fordelning_beslut: [{ forslag_id: U(71), beslut: 'godkand', motivering: 'Rimligt förslag.', beslutad_at: T }],
  zeus_fordelning_utfall: [{ forslag_id: U(71), project_id: P, forbrukat_sek: 150, intakt_sek: 99, leveranser: 3, matt_at: T }],
  board_requests: [
    { id: R1, project_id: P, kind: 'beslut', title: 'Köp <domän>', status: 'öppen', ledger_id: L1, value_sek: 120, created_at: T },
    { id: R2, project_id: P, kind: 'beslut', title: 'Annat', status: 'öppen', ledger_id: null, created_at: T },
  ],
  board_ledger: [{ id: L1, project_id: P, kind: 'köp', amount_sek: 120, status: 'föreslagen' }],
  zeus_beslutsko: [
    { kalla: 'styrelse', id: R1, niva: 'projekt', project_id: P, projekt: 'Alfa: butik', rubrik: 'Köp <domän>', beskrivning: 'Styrelsen rekommenderar', prioritet: 'normal', forfaller_at: null, belopp_sek: 120, skapad_at: T, svar: 'board_requests' },
    { kalla: 'agarbeslut', id: U(81), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Merga', beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' },
  ],
  zeus_cell_ekonomi: [{ niva: 'totalt', project_id: null, namn: 'Hela Zeus', budget_sek: 2500, forbrukat_manad_sek: 13.7, github_manad_sek: 2, forbrukat_totalt_sek: 13.7, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -13.7, manad_start: T }],
  zeus_handelselogg: [],
});

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, lage = 'skugga', lagring = {}, notis = 'granted', utanFilter = null } = {}) {
  const noder = new Map(), anrop = [], fragor = [], fragorDb = [], skrivningar = [], lagrat = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], limit: null, upd: null, kol: null, range: null, count: false };
    const k = {
      select(c, o) { if (q.kol === null) q.kol = c; if (o?.count) q.count = true; return k; }, order() { return k; }, limit(n) { q.limit = n; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; }, in(c, v) { q.filter.push(['in', c, v]); return k; },
      gte(c, v) { q.filter.push(['gte', c, v]); return k; }, lt(c, v) { q.filter.push(['lt', c, v]); return k; },
      ilike(c, v) { q.filter.push(['ilike', c, v]); return k; }, range(a, b) { q.range = [a, b]; return k; },
      update(v) { q.upd = v; return k; },
      then(f, r) {
        fragorDb.push([tabell, q]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'eq' ? x[c] === v : op === 'gte' ? x[c] >= v : op === 'lt' ? x[c] < v
          : String(x[c]).toLowerCase().includes(String(v).replace(/%/g, '').toLowerCase()));
        let rader = (data[tabell] || []).filter((x) => tabell === utanFilter || passar(x));
        if (q.upd) { skrivningar.push([tabell, q.upd, q.filter]); rader = rader.map((x) => Object.assign(x, q.upd)).map((x) => ({ id: x.id, status: x.status })); }
        const count = rader.length;
        if (q.range) rader = rader.slice(q.range[0], q.range[1] + 1);
        if (q.limit) rader = rader.slice(0, q.limit);
        if (q.kol && q.kol !== '*' && !q.upd) { const kol = q.kol.split(','); rader = rader.map((x) => Object.fromEntries(Object.entries(x).filter(([c]) => kol.includes(c)))); }
        return Promise.resolve({ data: rader.map((x) => ({ ...x })), error: null, count: q.count ? count : null }).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    storage: { from: (b) => ({ upload: async (p, f, o) => { lagrat.push(['upload', b, p, o]); return lagring.upload || { data: { path: p }, error: null }; }, remove: async (p) => { lagrat.push(['remove', b, p]); return lagring.remove || { data: [], error: null }; } }) },
    rpc: async (n, a) => {
      anrop.push([n, a]);
      if (Object.hasOwn(rpcSvar, n)) { const s = rpcSvar[n]; return typeof s === 'function' ? s(a) : s; }
      if (n === 'zeus_fordelning_lage') return { data: lage, error: null };
      if (n === 'zeus_projektfil_anvand') return { data: { id: a.p_fil, anvand_i_ai: a.p_anvand_i_ai }, error: null };
      if (n === 'zeus_projektfil_registrera') return { data: { id: U(99), project_id: a.p_project }, error: null };
      if (n === 'zeus_projektfil_borttagning_borja') { const f = data.zeus_projektfil_status.find((x) => x.id === a.p_fil); return { data: { id: a.p_fil, project_id: f.project_id, storage_sokvag: f.storage_sokvag }, error: null }; }
      if (n === 'zeus_projektfil_borttagning_slutfor') return { data: { id: a.p_fil, borttagen: true }, error: null };
      if (n === 'zeus_budget_besluta') { const b = data.zeus_budgetbegaran.find((x) => x.id === a.p_id); Object.assign(b, { status: a.p_beviljat === 0 ? 'avslagen' : 'beviljad', beviljat_sek: a.p_beviljat }); return { data: null, error: null }; }
      if (n === 'zeus_budget_sank') { const b = data.zeus_budgetbegaran.find((x) => x.id === a.p_id); Object.assign(b, { status: 'sankt', beviljat_sek: a.p_nytt }); return { data: null, error: null }; }
      if (n === 'board_ladder_status') return { data: [], error: null };
      return { data: null, error: { message: 'okänt anrop' } };
    },
  };
  const notiser = [];
  class Notification { constructor(t, o) { notiser.push([t, o]); } static async requestPermission() { return Notification.permission; } }
  Notification.permission = notis;
  const lager = new Map();
  const localStorage = { getItem: (k) => lager.has(k) ? lager.get(k) : null, setItem: (k, v) => lager.set(k, String(v)), removeItem: (k) => lager.delete(k) };
  const ctx = { Notification, localStorage, createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => REQ, subtle: { digest: async () => new Uint8Array(32).fill(171).buffer } }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, BigInt, Uint8Array, ArrayBuffer, Error, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.BYGGDA=BYGGDA;this.RUTT=RUTT;this.satt=(r)=>{aktuellRutt=RUTT[r];};this.drift=vyProjektDrift;this.uh=vyProjektUnderhuven;this.ekonomi=vyEkonomi;this.beslut=vyBeslut;'
    + 'this.anvand=uhAnvand;this.taBort=uhTaBort;this.ladda=uhLaddaUpp;this.rapport=uhOppnaRapport;this.uhLage=()=>({m:uhMeddelande});this.fdBeslut=fdBeslut;this.fdArgs=fdArgs;this.fdLage=()=>({osaker:fdOsaker,m:fdMeddelande});'
    + 'this.bst=bstSvara;this.summera=ekSummera;this.rapportHor=uhRapportHor;this.filnamn=uhFilnamn;'
    + 'this.hlLas=pcLasHandelser;this.hlHtml=pcHandelserHtml;this.hl=()=>pcHl;this.notisKo=pcNotisKo;this.notisSatt=pcNotisSatt;this.notisHtml=pcNotisHtml;this.kallor=pcKallor;', ctx);
  return { ctx, nod, anrop, fragor, fragorDb, skrivningar, lagrat, notiser, lager, h: () => nbsp(nod('vy').innerHTML) };
}


const S1 = 'a'.repeat(40), S2 = 'b'.repeat(40), O1 = U(101), O2 = U(102), O3 = U(103), AN = U(111);
const hl = (n, niva, typ, extra = {}) => ({ tid: new Date(Date.now() - n * 6e4).toISOString(), niva, project_id: niva === 'projekt' ? P : null, typ, rubrik: 'Händelse ' + n, detalj: null, kostnad_sek: null, aktor: 'zeus', kalla_id: U(200 + n), ...extra });
const etappA = () => {
  const d = bas();
  d.zeus_handelselogg = [hl(1, 'zeus', 'installning', { rubrik: 'Ändrade <taket>', detalj: 'från 1 till 2', kostnad_sek: '1.5' }), hl(2, 'projekt', 'byggorder'), hl(3, 'projekt', 'beslut')];
  d.zeus_byggorder = [
    { id: O1, project_id: P, del_nr: 2, titel: 'Kassan <ny>', status: 'godkand', verifierad_sha: S1, pr_nummer: 9, uppdaterad_at: T },
    { id: O2, project_id: P, del_nr: 1, titel: 'Start', status: 'godkand', verifierad_sha: null, pr_nummer: null, uppdaterad_at: T },
    { id: O3, project_id: Q, del_nr: 1, titel: 'Betas hemliga del', status: 'godkand', verifierad_sha: S2, pr_nummer: 3, uppdaterad_at: T },
  ];
  d.zeus_kod_aterstallningar = [
    { id: 11, project_id: P, status: 'misslyckad', mal_sha: S1, pr_nummer: null, pr_url: null, fel: 'main har redan <målet>', skapad_at: T },
    { id: 12, project_id: P, status: 'klar', mal_sha: S1, pr_nummer: 41, pr_url: 'https://github.com/zeus-projekt/alfa/pull/41', fel: null, skapad_at: T },
  ];
  d.zeus_projekt_besok_7d = [
    { project_id: P, unika_besokare: 12, sidvisningar: 30, kopklick: 4, kop: 1, kop_fran_klick: 1, kallor: { 'google<x>': 7, direkt: 5 } },
    { project_id: Q, unika_besokare: 999, sidvisningar: 999, kopklick: 0, kop: 0, kop_fran_klick: 0, kallor: null },
  ];
  d.zeus_projekt_annonser = [{ id: AN, project_id: P, plattform: 'Meta <ads>', belopp_sek: '25.00', beskrivning: 'Test <kampanj>', status: 'bokad', created_at: T }];
  return d;
};

(async () => {
  // ---- 1. händelseloggen ----
  let s = setup(etappA());
  await s.ctx.hlLas();
  let h = nbsp(s.ctx.hlHtml());
  assert(h.includes('Ändrade &lt;taket&gt;') && !h.includes('<taket>') && h.includes('från 1 till 2') && h.includes('1,50 kr'), 'händelsen escapas med detalj och kostnad');
  assert(h.includes('Händelse 2') && h.includes('Händelse 3') && h.includes('#projekt/' + P + '/arbetsrum'), 'alla nivåer och länk till projektet');
  s.ctx.hl().niva = 'zeus'; h = nbsp(s.ctx.hlHtml());
  assert(h.includes('Ändrade') && !h.includes('Händelse 2'), 'filtret på nivå');
  s.ctx.hl().niva = ''; s.ctx.hl().typ = 'beslut'; h = nbsp(s.ctx.hlHtml());
  assert(h.includes('Händelse 3') && !h.includes('Händelse 2') && !h.includes('Ändrade'), 'filtret på typ');
  s.ctx.hl().typ = 'molnkorning'; assert(nbsp(s.ctx.hlHtml()).includes('Inga händelser med det filtret'), 'tomt filter sägs ut');
  let d = etappA(); d.zeus_handelselogg = Array.from({ length: 60 }, (_, i) => hl(i + 1, 'zeus', 'beslut'));
  s = setup(d); await s.ctx.hlLas(); h = nbsp(s.ctx.hlHtml());
  assert(h.includes('Visa fler (10 till)') && h.includes('Händelse 50') && !h.includes('Händelse 51<'), 'de 50 första och Visa fler');
  d = etappA(); d.zeus_handelselogg[0].typ = 'hemlig';
  s = setup(d); await s.ctx.hlLas(); h = nbsp(s.ctx.hlHtml());
  assert(h.includes('role="alert"') && h.includes('okänt, inte tomt') && !h.includes('Händelse 2'), 'en rad som bryter kontraktet gör loggen okänd');
  s = setup(etappA(), { felTabell: 'zeus_handelselogg' }); await s.ctx.hlLas();
  assert(nbsp(s.ctx.hlHtml()).includes('okänt, inte tomt'), 'en logg som inte kan läsas är okänd');

  // ---- 2. versioner per cell ----
  s = setup(etappA()); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  h = s.h();
  assert(h.includes('id="pcVersioner"') && h.includes('Kassan &lt;ny&gt;') && h.includes('aaaaaaaaaaaa') && h.includes('PR #9') && h.includes('Senaste'), 'den verifierade versionen');
  assert(!h.includes('Del 1</b> · Start'), 'en del utan verifierad version listas inte');
  assert(!h.includes('Betas hemliga del') && !h.includes('bbbbbbbbbbbb'), 'ett annat projekts versioner syns aldrig');
  assert(h.includes('main har redan &lt;målet&gt;') && h.includes('Misslyckades') && h.includes('href="https://github.com/zeus-projekt/alfa/pull/41"'), 'återställningarna med felet escapat och PR-länk');
  assert(h.includes('#projekt/' + P + '/styrning'), 'återställningen begärs i Styrning');
  assert(s.fragorDb.filter(([t]) => t === 'zeus_byggorder' || t === 'zeus_kod_aterstallningar').every(([, q]) => q.filter.some(([op, c, v]) => op === 'eq' && c === 'project_id' && v === P)), 'versionerna läses filtrerade på projektet');
  // Även om databasen skulle lämna ut ett annat projekts rad (filtret ignoreras) visas den aldrig.
  for (const t of ['zeus_byggorder']) {
    s = setup(etappA(), { utanFilter: t }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
    assert(s.h().includes('har oväntad form') && !s.h().includes('Betas hemliga del'), t + ': en främmande rad gör listan okänd');
  }
  d = etappA(); d.zeus_kod_aterstallningar.push({ id: 13, project_id: Q, status: 'klar', mal_sha: S2, pr_nummer: 5, pr_url: null, fel: null, skapad_at: T });
  s = setup(d, { utanFilter: 'zeus_kod_aterstallningar' }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(s.h().includes('Återställningarna har oväntad form') && !s.h().includes('bbbbbbbbbbbb'), 'en främmande återställning visas aldrig');
  for (const t of ['zeus_projekt_besok_7d', 'zeus_projekt_annonser']) {
    d = etappA(); d.zeus_projekt_annonser.push({ ...d.zeus_projekt_annonser[0], id: U(112), project_id: Q, plattform: 'Betas annons' });
    d.zeus_projekt_besok_7d.reverse(); // Betas rad först, så att limit(1) skulle ge den
    s = setup(d, { utanFilter: t }); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
    assert(s.h().includes('har oväntad form') && !s.h().includes('999') && !s.h().includes('Betas annons'), t + ': en främmande rad gör källan okänd');
  }
  d = etappA(); d.zeus_byggorder[0].verifierad_sha = 'inte-en-sha';
  s = setup(d); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(s.h().includes('Versionerna har oväntad form'), 'en felaktig rad gör versionerna okända');
  s = setup(etappA(), { felTabell: 'zeus_kod_aterstallningar' }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(s.h().includes('Återställningarna kunde inte läsas') && s.h().includes('Kassan &lt;ny&gt;'), 'okända återställningar, versionerna ändå');
  d = etappA(); d.zeus_kod_aterstallningar[1].pr_url = 'javascript:alert(1)';
  s = setup(d); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(!s.h().includes('javascript:'), 'en osäker PR-adress blir aldrig en länk');

  // ---- 3. besök, köpklick och annonser ----
  s = setup(etappA()); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  h = s.h();
  assert(h.includes('id="pcForsaljning"') && h.includes('>12<') && h.includes('>30<') && h.includes('>4<'), 'besök, sidvisningar och köpklick');
  assert(h.includes('google&lt;x&gt; (7), direkt (5)'), 'källorna escapas och sorteras');
  assert(!h.includes('999'), 'ett annat projekts besök syns aldrig');
  assert(h.includes('Meta &lt;ads&gt;') && h.includes('25 kr') && h.includes('Test &lt;kampanj&gt;'), 'annonserna escapas');
  assert(h.indexOf('pcForsaljning') < h.indexOf('pdInfra'), 'besöken står före publiceringen');
  d = etappA(); d.zeus_projekt_besok_7d = []; d.zeus_projekt_annonser = [];
  s = setup(d); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(s.h().includes('Inga besök registrerade') && s.h().includes('Inga annonser bokade'), 'tomt sägs ut ärligt');
  s = setup(etappA(), { felTabell: 'zeus_projekt_besok_7d' }); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(s.h().includes('Besöken kunde inte läsas') && s.h().includes('okända, inte noll'), 'okända besök är inte noll');
  d = etappA(); d.zeus_projekt_annonser[0].project_id = Q;
  s = setup(d); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(!s.h().includes('Meta &lt;ads&gt;'), 'en annan cells annons visas aldrig');
  assert.deepEqual(JSON.parse(JSON.stringify(s.ctx.kallor([{ kalla: 'x', antal: 2 }, { kalla: '', antal: 9 }, { kalla: 'y', antal: 'z' }]))), [['x', 2]], 'källor i listform');

  // ---- 4. notiser ----
  s = setup(etappA());
  const ko = (ids) => ids.map((id) => ({ id, rubrik: 'Beslut <' + id + '>' }));
  assert.equal(await s.ctx.notisSatt(true), true);
  assert.equal(s.lager.get('zeus.v3.notiser'), '1');
  assert.equal(s.ctx.notisKo(ko(['a', 'b'])), 0, 'första läsningen ger ingen notis');
  assert.equal(s.ctx.notisKo(ko(['a', 'b'])), 0, 'samma kö ger ingen notis');
  assert.equal(s.ctx.notisKo(ko(['a', 'b', 'c'])), 1, 'ett nytt beslut ger en notis');
  assert.deepEqual(JSON.parse(JSON.stringify(s.notiser)), [['Nytt beslut i Kommandobryggan', { body: 'Beslut <c>', tag: 'zeus-beslut' }]]);
  // En ändring att lägga in på GitHub räknas inte som ett beslut (1720).
  const merge = { id: 'm', rubrik: 'Skyddad merge: #7 Prov' };
  s.ctx.notisKo([...ko(['a', 'b', 'c', 'e']), merge]);
  assert.deepEqual(JSON.parse(JSON.stringify(s.notiser[1])), ['Nytt beslut i Kommandobryggan', { body: 'Beslut <e>', tag: 'zeus-beslut' }]);
  s.ctx.notisKo([{ ...merge, id: 'm2' }]);
  assert.equal(s.notiser[2][0], 'Ändring att lägga in på GitHub');
  assert.equal(await s.ctx.notisSatt(false), true);
  assert.equal(s.ctx.notisKo(ko(['a', 'b', 'c', 'd'])), 0, 'avstängt ger ingen notis');
  s = setup(etappA(), { notis: 'denied' });
  assert.equal(await s.ctx.notisSatt(true), false, 'nekad behörighet slår inte på notiser');
  assert(!s.lager.has('zeus.v3.notiser') && s.ctx.notisHtml().includes('blockerade'), 'blockerad sägs ut');
  s = setup(etappA());
  assert(s.ctx.notisHtml().includes('data-pc-notis="pa"'), 'knappen för att slå på');
  s.ctx.satt('beslut'); await s.ctx.beslut();
  assert(s.h().includes('id="pcNotis"'), 'notisvalet står i Beslutskön');

  // Etapp A skriver aldrig.
  assert(!s.skrivningar.length, 'inget skrivs');
  console.log('test-v3-paritet-c: ok');
})().catch((e) => { console.error(e); process.exit(1); });
