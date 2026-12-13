// Kommandobryggan v3, paritet B: Projekt → Drift och Under huven (repo, versioner, filer, rapporter),
// styrelseärenden i Beslutskön och Ekonomins kostnader, fördelning och begäran om mer pengar.
// Samma källor och skrivningar som gamla sidan (02, 19, 24b, 09, 07, 04, 29) med v3-mönstret: varje rad
// prövas, okänt visas som okänt, text escapas, skrivningar kräver confirm() och räknas klara först när
// svaret eller omläsningen bekräftar dem. Kör den byggda sidan i en vm med en låtsasklient.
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
  board_projects: [{ id: P, name: 'Alfa: butik', status: 'aktiv' }, { id: Q, name: 'Beta', status: 'aktiv' }, {id:U(99),slug:'project-zeus',name:'Zeus',status:'aktiv'}],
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

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, lage = 'skugga', lagring = {} } = {}) {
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
        let rader = (data[tabell] || []).filter(passar);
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
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => REQ, subtle: { digest: async () => new Uint8Array(32).fill(171).buffer } }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, BigInt, Uint8Array, ArrayBuffer, Error, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.BYGGDA=BYGGDA;this.RUTT=RUTT;this.satt=(r)=>{aktuellRutt=RUTT[r];};this.drift=vyProjektDrift;this.uh=vyProjektUnderhuven;this.ekonomi=vyEkonomi;this.beslut=vyBeslut;'
    + 'this.anvand=uhAnvand;this.taBort=uhTaBort;this.ladda=uhLaddaUpp;this.rapport=uhOppnaRapport;this.uhLage=()=>({m:uhMeddelande});this.fdBeslut=fdBeslut;this.fdArgs=fdArgs;this.fdLage=()=>({osaker:fdOsaker,m:fdMeddelande});'
    + 'this.bst=bstSvara;this.summera=ekSummera;this.rapportHor=uhRapportHor;this.filnamn=uhFilnamn;', ctx);
  return { ctx, nod, anrop, fragor, fragorDb, skrivningar, lagrat, h: () => nbsp(nod('vy').innerHTML) };
}

(async () => {
  // ---- rutterna finns och leder till vyerna ----
  let s = setup(bas());
  assert.equal(typeof s.ctx.BYGGDA['projekt/drift'], 'function', 'Drift är byggd');
  assert.equal(typeof s.ctx.BYGGDA['projekt/underhuven'], 'function', 'Under huven är byggd');

  // ---- Drift ----
  s.ctx.satt('projekt/drift');
  await s.ctx.drift(P);
  let h = s.h();
  assert(h.includes('Alfa &lt;b&gt;butik') && !h.includes('<b>butik'), 'projektnamnet escapas');
  assert(h.includes('href="https://alfa.example.se"') && h.includes('Klart, marknadsförs'), 'publicerad adress och byggstatus');
  assert(h.includes('120,50 kr') && h.includes('av 500 kr') && h.includes('99 kr') && h.includes('2 erbjudanden'), 'budget per post och försäljning');
  assert(h.includes('Byggde &lt;kassan&gt;') && h.includes('Sälja och ta betalt') && h.includes('Stoppa vid 0 köp'), 'sammanfattning, mandat och stoppvillkor');
  assert(h.includes('zeus-alfa') && h.includes('#projekt/' + P + '/styrning'), 'Vercel-projektet och länken till pausknappen');
  assert(!h.includes('Hemligt beta') && !h.includes('beta.example.se'), 'ett annat projekts drift syns aldrig');
  assert(s.fragorDb.filter(([t]) => t === 'zeus_projekt_drift').every(([, q]) => q.filter.some(([op, c, v]) => op === 'eq' && c === 'project_id' && v === P)), 'driften läses filtrerad på projektet');
  // En osäker adress blir aldrig en länk; en rad som bryter kontraktet visas inte; en källa som inte kan läsas är okänd.
  let d = bas(); d.zeus_projekt_drift[0].url = 'javascript:alert(1)';
  s = setup(d); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(s.h().includes('role="alert"') && !s.h().includes('javascript:'), 'kontraktsbrott stoppas och osäker länk visas aldrig');
  d = bas(); d.zeus_projekt_drift[0].url = 'http://alfa.example.se';
  s = setup(d); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(!s.h().includes('href="http://'), 'bara https blir länk');
  s = setup(bas(), { felTabell: 'zeus_projekt_infrastruktur' }); s.ctx.satt('projekt/drift'); await s.ctx.drift(P);
  assert(s.h().includes('Publicering (GitHub och Vercel)') && s.h().includes('okänt, inte tomt') && s.h().includes('Alfa'), 'okänd byggplats visas som okänd, driften ändå');
  // Inga Zeus-inställningar i projektvyn.
  assert(!s.fragorDb.some(([t]) => t === 'zeus_installningar'), 'Drift läser aldrig Zeus inställningar');

  // ---- Under huven: repo, versioner, filer, rapporter ----
  s = setup(bas()); s.ctx.satt('projekt/underhuven');
  await s.ctx.uh(P);
  h = s.h();
  assert(h.includes('https://github.com/Carneteg/zeus-produkter/tree/main/alfa') && h.includes('Vercel: zeus-alfa'), 'repo-länk och Vercel');
  assert(h.includes('deadbeef12') && h.includes('Kravversion: <b>4</b>'), 'senaste commit och kravversion');
  assert(h.includes('plan&lt;1&gt;.md') && h.includes('Vår &lt;plan&gt;') && h.includes('1 av högst 5'), 'filerna escapas och räknas');
  assert(h.includes('Alfa &lt;vecka&gt;') && !h.includes('Portföljen') && !h.includes('Fel projekt'), 'bara projektets rapporter');
  assert(!s.fragorDb.some(([t]) => t === 'zeus_installningar'), 'Under huven läser aldrig Zeus inställningar');
  assert(s.ctx.rapportHor('docs/rapporter/alfa.md', 'alfa') && !s.ctx.rapportHor('docs/alfabet/x.md', 'alfa') && !s.ctx.rapportHor('x/alfa.md', 'Alfa<'), 'rapportens koppling till slug');
  // Öppna rapporten: innehållet escapas.
  assert.equal(await s.ctx.rapport('1'), true);
  assert(s.h().includes('Sålde &lt;2&gt;'), 'rapportens innehåll visas escapat');
  // Två utkast i samma projektmapp. Öppning, byte och omläsning ska vara skrivfria.
  {
    const data = bas();
    const draft = { id: U(66), path: 'docs/drafts/alfa/a.md', title: 'Prov A', updated_at: T, content: 'Alfa <provA>' };
    const week = { id: U(67), path: 'docs/drafts/alfa/b.md', title: 'Prov B', updated_at: T, content: 'Alfa <provB>' };
    data.agent_reports.push(draft, week);
    const v = setup(data);
    v.ctx.satt('projekt/underhuven');
    await v.ctx.uh(P);
    assert(v.h().includes('Prov A') && v.h().includes('Prov B') && !v.h().includes('provA'));
    assert.equal(await v.ctx.rapport(draft.id), true);
    assert(v.h().includes('&lt;provA&gt;') && !v.h().includes('<provA>'));
    assert.equal(await v.ctx.rapport(week.id), true);
    assert(v.h().includes('&lt;provB&gt;') && !v.h().includes('&lt;provA&gt;'));
    await v.ctx.uh(Q);
    assert.equal(await v.ctx.rapport(week.id), false);
    assert(!/Prov A|Prov B|provA|provB/.test(v.h()), 'Inget innehåll från föregående projekt');
    assert.equal(v.skrivningar.length + v.lagrat.length + v.fragor.length, 0);
    assert.equal(v.anrop.length, 0, 'Rapportvisning ska inte anropa RPC');
  }
  // AI-växeln: rätt RPC och argument enligt kontraktet.
  assert.equal(await s.ctx.anvand(F2, true), true);
  assert.deepEqual(s.anrop.filter(([n]) => n === 'zeus_projektfil_anvand').map(([, a]) => a), [{ p_fil: F2, p_anvand_i_ai: true }]);
  // Ett svar som inte bekräftar raden räknas inte som klart.
  s = setup(bas(), { rpcSvar: { zeus_projektfil_anvand: { data: { id: F1, anvand_i_ai: true }, error: null } } }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert.equal(await s.ctx.anvand(F2, true), false);
  assert(s.ctx.uhLage().m.includes('kunde inte bekräftas'), 'obekräftat svar sägs ut');
  // Borttagning: confirm, sedan börja → ta bort objektet → slutför.
  s = setup(bas()); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert.equal(await s.ctx.taBort(F1), true);
  assert.deepEqual(s.anrop.map(([n]) => n).filter((n) => n.startsWith('zeus_projektfil')), ['zeus_projektfil_borttagning_borja', 'zeus_projektfil_borttagning_slutfor']);
  assert.deepEqual(s.lagrat, [['remove', 'zeus-projektfiler', [P + '/' + U(91) + '/plan.md']]]);
  assert(s.fragor[0].includes('plan<1>.md'), 'borttagningen frågar först');
  s = setup(bas(), { confirmSvar: false }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert.equal(await s.ctx.taBort(F1), false);
  assert(!s.anrop.some(([n]) => n.startsWith('zeus_projektfil')) && !s.lagrat.length, 'nej i confirm skickar inget');
  // Uppladdning: sanerat namn, privat sökväg under projektet, sha256 och registrering enligt kontraktet.
  s = setup(bas()); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  const fil = { name: 'Årsplan räkenskaper.md', size: 10, arrayBuffer: async () => new ArrayBuffer(1) };
  const form = (filer) => ({ querySelector: (q) => q.includes('filer') ? { files: filer } : q.includes('anteckning') ? { value: ' Bakgrund ' } : null });
  assert.equal(await s.ctx.ladda(form([fil])), true);
  const reg = s.anrop.find(([n]) => n === 'zeus_projektfil_registrera')[1];
  assert.deepEqual(reg, { p_project: P, p_sokvag: P + '/' + REQ + '/Arsplan-rakenskaper.md', p_sha256: 'ab'.repeat(32), p_anteckning: 'Bakgrund', p_anvand_i_ai: true });
  assert.deepEqual(s.lagrat[0].slice(0, 3), ['upload', 'zeus-projektfiler', reg.p_sokvag]);
  assert.equal(s.lagrat[0][3].upsert, false);
  assert.throws(() => s.ctx.filnamn('.hemlig.md'), /Dolda/);
  assert.throws(() => s.ctx.filnamn('virus.exe'), /tillåtet/);
  // Fler än fem aktiva filer laddas aldrig upp.
  s = setup(bas()); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert.equal(await s.ctx.ladda(form([fil, fil, fil, fil, fil])), false);
  assert(!s.lagrat.length && !s.anrop.some(([n]) => n === 'zeus_projektfil_registrera'), 'taket på aktiva filer prövas före uppladdning');
  // Filer som inte kan läsas är okända.
  s = setup(bas(), { felTabell: 'zeus_projektfil_status' }); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(s.h().includes('Projektfilerna kunde inte läsas') && s.h().includes('okänt, inte tomt'), 'okända filer');
  // En fil från ett annat projekt gör listan okänd i stället för att visas.
  d = bas(); d.zeus_projektfil_status[0].project_id = Q;
  s = setup(d); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(!s.h().includes('plan&lt;1&gt;'), 'en annan projekts fil visas aldrig');

  // ---- Styrelseärenden i Beslutskön ----
  s = setup(bas()); s.ctx.satt('beslut');
  await s.ctx.beslut();
  h = s.h();
  assert(h.includes('data-bst-svar="godkänd"') && h.includes('data-bst-svar="frågad"') && h.includes('Köp &lt;domän&gt;'), 'styrelseärendet får knappar och escapas');
  assert(!h.includes('href="/v2/#projects"'), 'ingen länk till gamla sidan för styrelseärenden');
  const status = { textContent: '' };
  assert.equal(await s.ctx.bst(R1, 'godkänd', '', status), true);
  let w = s.skrivningar;
  assert.deepEqual(w[0][1].status, 'godkänd');
  assert(w[0][2].some(([op, c, v]) => op === 'eq' && c === 'status' && v === 'öppen'), 'bara ett öppet ärende uppdateras');
  assert.deepEqual([w[1][0], w[1][1].status], ['board_ledger', 'godkänd'], 'det föreslagna köpet bokas');
  assert(!w.some(([t]) => t === 'board_projects'), 'projektet väntar fortfarande när ett annat ärende är öppet');
  assert(s.fragor[0].includes('Köp <domän>') && s.fragor[0].includes('bokas'), 'confirm före svaret');
  // Avslag nekar köpet; sista öppna ärendet släpper projektet.
  assert.equal(await s.ctx.bst(R2, 'avslagen', 'För dyrt', status), true);
  w = s.skrivningar.slice(2);
  assert.deepEqual(w[0][1].answer, 'För dyrt');
  assert(w.some(([t, u]) => t === 'board_projects' && u.waiting_on_owner === false), 'projektet slutar vänta på ägaren');
  // En fråga kräver text; nej i confirm skickar inget; ett stängt ärende besvaras inte igen.
  s = setup(bas(), { confirmSvar: false });
  assert.equal(await s.ctx.bst(R1, 'frågad', '', status), false);
  assert(status.textContent.includes('minst 3 tecken'));
  assert.equal(await s.ctx.bst(R1, 'godkänd', '', status), false);
  assert(!s.skrivningar.length, 'nej i confirm skriver inget');
  d = bas(); d.board_requests[0].status = 'godkänd';
  s = setup(d);
  assert.equal(await s.ctx.bst(R1, 'godkänd', '', status), false);
  assert(!s.skrivningar.length && status.textContent.includes('inte längre öppet'));

  // ---- Ekonomi: kostnader per typ och projekt ----
  s = setup(bas()); s.ctx.satt('ekonomi');
  await s.ctx.ekonomi();
  h = s.h();
  assert(h.includes('Kostnader per månad') && h.includes('data-ek-manad'), 'månadsväljaren');
  assert(h.includes('11,73 kr') && h.includes('2 kr'), 'taket räknar 1,2345 + 10 + 0,5 och GitHub visas för sig');
  assert(h.includes('Alfa') && h.includes('Zeus och gemensamt') && h.includes('AI-anrop') && h.includes('Köp'), 'per projekt och per typ');
  const sum = s.ctx.summera(bas().zeus_kostnadsposter);
  assert.equal(sum.budget, 117345n); assert.equal(sum.github, 20000n);
  assert.equal(sum.projekt.get(P).summa, 112345n);
  const kq = s.fragorDb.find(([t]) => t === 'zeus_kostnadsposter')[1];
  assert(kq.filter.some(([op]) => op === 'gte') && kq.filter.some(([op]) => op === 'lt') && kq.range, 'poster läses per månad och sida för sida');
  d = bas(); d.zeus_kostnadsposter.push({ kalla: 'okand', post_id: U(65), tid: T, belopp_sek: 1, i_budget: true });
  s = setup(d); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  assert(s.h().includes('följer inte kontraktet') && s.h().includes('Totalen är okänd') && !s.h().includes('11,73 kr'), 'kontraktsbrott ger okänd total, ingen delsumma');

  // ---- Ekonomi: fördelning och begäran om mer pengar ----
  s = setup(bas()); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  h = s.h();
  assert(h.includes('Skuggläge till 2026-12-01') && h.includes('1 000 kr'), 'läge och tak');
  assert(h.includes('Behöver &lt;mer&gt;') && h.includes('data-fd-form="besluta"') && h.includes('Säljer &lt;bäst&gt;') && h.includes('Boarden godkände'), 'begäran, förslag och beslut');
  assert(h.includes('150 kr') && h.includes('>3<'), 'skuggjämförelsen');
  assert(!h.includes('data-fd-form="sank" data-id="' + B2), 'en gammal månads beviljade belopp kan inte sänkas');
  assert.deepEqual(s.ctx.fdArgs('besluta', B1, 'hela', '', null, 300), { p_id: B1, p_beviljat: 300, p_kommentar: null });
  assert.deepEqual(s.ctx.fdArgs('besluta', B1, 'avsla', '', ' nej ', 300), { p_id: B1, p_beviljat: 0, p_kommentar: 'nej' });
  assert.equal(s.ctx.fdArgs('besluta', B1, 'belopp', '301', '', 300), null);
  assert.equal(s.ctx.fdArgs('sank', B1, 'x', '100', '', 100), null);
  // Över det begärda stoppas före anropet.
  assert.equal(await s.ctx.fdBeslut('besluta', B1, 'belopp', '400', ''), false);
  assert(!s.anrop.some(([n]) => n === 'zeus_budget_besluta'));
  // Bevilja beloppet: rätt RPC och argument, confirm, och omläsning bekräftar.
  assert.equal(await s.ctx.fdBeslut('besluta', B1, 'belopp', '250', 'Kör'), true);
  assert.deepEqual(s.anrop.filter(([n]) => n === 'zeus_budget_besluta').map(([, a]) => a), [{ p_id: B1, p_beviljat: 250, p_kommentar: 'Kör' }]);
  assert(s.fragor.some((t) => t.includes('Bevilja 250 kr')));
  // Sänk: nu beviljad i månaden.
  assert(s.h().includes('data-fd-form="sank" data-id="' + B1), 'det beviljade beloppet kan sänkas');
  assert.equal(await s.ctx.fdBeslut('sank', B1, 'x', '100', ''), true);
  assert.deepEqual(s.anrop.filter(([n]) => n === 'zeus_budget_sank').map(([, a]) => a), [{ p_id: B1, p_nytt: 100, p_kommentar: null }]);
  // Ett svar som omläsningen inte bekräftar låser nya beslut.
  s = setup(bas(), { rpcSvar: { zeus_budget_besluta: { data: null, error: null } } }); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  assert.equal(await s.ctx.fdBeslut('besluta', B1, 'hela', '', ''), false);
  assert(s.ctx.fdLage().osaker && s.h().includes('data-fd-kontrollerat'), 'obekräftat låser');
  assert.equal(await s.ctx.fdBeslut('besluta', B1, 'hela', '', ''), false);
  assert.equal(s.anrop.filter(([n]) => n === 'zeus_budget_besluta').length, 1, 'inget nytt försök medan läget är oklart');
  // Databasens spärr visas som den är.
  s = setup(bas(), { rpcSvar: { zeus_budget_besluta: { data: null, error: { message: 'zeus_spärr: begäran gäller en annan månad' } } } }); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  assert.equal(await s.ctx.fdBeslut('besluta', B1, 'hela', '', ''), false);
  assert(s.ctx.fdLage().m.includes('begäran gäller en annan månad') && !s.ctx.fdLage().osaker);
  // Okänt läge och okänd begäran.
  s = setup(bas(), { lage: 'konstigt', felTabell: 'zeus_budgetbegaran' }); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  assert(s.h().includes('Fördelarens läge kunde inte läsas') && s.h().includes('Begäran om mer pengar kunde inte läsas') && s.h().includes('Boardens tak den här månaden: <b class="num">okänt'), 'okänt visas som okänt, aldrig 0');

  // Skuggläge utan begäran: kort rad, ingen rubrik för begäran, motiveringen hopfälld (Tobias 2026-11-12).
  d = bas(); d.zeus_budgetbegaran = [];
  s = setup(d); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  h = s.h();
  assert(h.includes('Fördelning av pengar') && !h.includes('Fördelning och mer pengar') && !h.includes('<h3>Begäran om mer pengar</h3>'), 'ingen rubrik för en begäran som inte finns');
  assert(h.includes('Senaste förslag (' + nuManad + '): <b class="num">200 kr</b> av 1 000 kr · Alfa: butik 200 kr.') && h.includes('Ingen begäran om mer pengar.'), 'senaste förslaget på en rad');
  assert(/<details><summary>Förslagen med motivering och skuggjämförelsen<\/summary>[\s\S]*Säljer &lt;bäst&gt;[\s\S]*150 kr[\s\S]*<\/details>/.test(h), 'motivering och skuggjämförelse hopfällda');
  assert(!h.includes('data-fd-form'), 'inget formulär utan begäran');
  // Ett läsfel i förslag, beslut eller utfall göms aldrig i den hopfällda delen: då visas allt som förut.
  for (const tabell of ['zeus_fordelning_forslag', 'zeus_fordelning_beslut', 'zeus_fordelning_utfall']) {
    s = setup(d, { felTabell: tabell }); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
    assert(s.h().includes('Fördelning och mer pengar') && !s.h().includes('<details><summary>Förslagen med motivering'), tabell + ' fel visas öppet');
  }
  // Skarpt läge utan begäran visar som förut.
  s = setup(d, { lage: 'skarp' }); s.ctx.satt('ekonomi'); await s.ctx.ekonomi();
  assert(s.h().includes('Fördelning och mer pengar') && s.h().includes('Boarden har inte begärt mer pengar'), 'skarpt läge oförändrat');

  // ---- paritetslistan ----
  const { rader } = JSON.parse(read('v3/PARITET.json'));
  for (const id of ['projekt.drift', 'projekt.rapporter', 'projekt.filer', 'projekt.repo', 'projekt.board', 'pengar.kostnader', 'pengar.fordelning', 'pengar.budgetbegaran'])
    assert.equal(rader.find((r) => r.id === id).status, 'byggd', id + ' är byggd');
  assert(!/service_role/.test(read('v3/src/js/59b-projekt-underhuven.js') + read('v3/src/js/42c-ekonomi-fordelning.js') + read('v3/src/js/41b-styrelse.js')), 'ingen nyckel i sidan');
  console.log('test-v3-paritet-b: ok');
})().catch((e) => { console.error(e); process.exit(1); });
