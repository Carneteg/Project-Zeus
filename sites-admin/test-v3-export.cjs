// Kommandobryggan v3, paritet C etapp B: export av cellens data i Under huven (zeus_projekt_export, 219).
// Argument och svar prövas mot kontrakten, en fil skapas bara av ett svar för exakt det öppna projektet och
// aldrig med Stripe-kontots id. Kortet Baslinje i Under huven (zeus_projektanalys_igen, 237): anropet går bara
// ut efter bekräftelsen, med det öppna projektets id, och knappen är spärrad medan en läsning eller analys väntar. Kör den byggda sidan i en vm med samma låtsasklient som test-v3-paritet-b.cjs.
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

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, lage = 'skugga', lagring = {} } = {}) {
  const klickat = [], noder = new Map(), anrop = [], fragor = [], fragorDb = [], skrivningar = [], lagrat = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], limit: null, upd: null, kol: null, range: null, count: false };
    const k = {
      select(c, o) { if (q.kol === null) q.kol = c; if (o?.count) q.count = true; return k; }, order() { return k; }, limit(n) { q.limit = n; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; }, in(c, v) { q.filter.push(['in', c, v]); return k; },
      gte(c, v) { q.filter.push(['gte', c, v]); return k; }, lt(c, v) { q.filter.push(['lt', c, v]); return k; },
      ilike(c, v) { q.filter.push(['ilike', c, v]); return k; }, like(c, v) { q.filter.push(['like', c, v]); return k; }, range(a, b) { q.range = [a, b]; return k; },
      update(v) { q.upd = v; return k; },
      then(f, r) {
        fragorDb.push([tabell, q]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'eq' ? x[c] === v : op === 'gte' ? x[c] >= v : op === 'lt' ? x[c] < v
          : op === 'like' ? String(x[c]).startsWith(String(v).replace(/%$/, ''))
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
  const filer = [];
  const Blob = class { constructor(d, o) { this.text = d.join(''); this.type = o.type; } };
  const URL2 = { createObjectURL: (b) => { filer.push(b); return 'blob:x'; }, revokeObjectURL() {} };
  const ctx = { Blob, createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, createElement: () => { const a = { click() { klickat.push(a.download); }, remove() {} }; return a; }, body: { appendChild() {} } }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => REQ, subtle: { digest: async () => new Uint8Array(32).fill(171).buffer } }, URL: Object.assign(function () {}, URL2), Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, BigInt, Uint8Array, ArrayBuffer, Error, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.BYGGDA=BYGGDA;this.RUTT=RUTT;this.satt=(r)=>{aktuellRutt=RUTT[r];};this.drift=vyProjektDrift;this.uh=vyProjektUnderhuven;this.ekonomi=vyEkonomi;this.beslut=vyBeslut;'
    + 'this.anvand=uhAnvand;this.taBort=uhTaBort;this.ladda=uhLaddaUpp;this.rapport=uhOppnaRapport;this.uhLage=()=>({m:uhMeddelande});this.fdBeslut=fdBeslut;this.fdArgs=fdArgs;this.fdLage=()=>({osaker:fdOsaker,m:fdMeddelande});'
    + 'this.exHamta=exHamta;this.exLadda=exLaddaNer;this.exHtml=exHtml;this.exM=()=>exMeddelande;this.bst=bstSvara;this.summera=ekSummera;this.rapportHor=uhRapportHor;this.filnamn=uhFilnamn;'
    + 'this.blNy=blNy;this.blM=(p)=>blMeddelanden.get(p)||"";this.valj=(p)=>{valtProjekt=p;};', ctx);
  return { ctx, filer, klickat, nod, anrop, fragor, fragorDb, skrivningar, lagrat, h: () => nbsp(nod('vy').innerHTML) };
}


const exportSvar = (pid, extra = {}) => ({ schema: 1, project_id: pid, exporterad_at: '2026-11-04T10:00:00Z', projekt: { id: pid, name: 'Alfa', slug: 'alfa' },
  tabeller: Object.fromEntries(['mandat', 'byggplaner', 'byggordrar', 'forsok', 'tillagg', 'overstyrningar', 'kodaterstallningar', 'projektfiler', 'annonser', 'roadmap', 'styrelsearenden', 'kostnadsposter_styrelse', 'besok_7d'].map((k) => [k, k === 'forsok' ? [{ id: 1 }, { id: 2 }] : []])),
  trunkerade: [], tak_per_tabell: 2000, ...extra });
(async () => {
  // Knappen står i Under huven.
  let s = setup(bas()); s.ctx.satt('projekt/underhuven'); await s.ctx.uh(P);
  assert(s.h().includes('data-ex-export="' + P + '"') && s.h().includes('Stripe-kontots id och enskilda besökare tas inte med'), 'exportknappen och vad som inte tas med');

  // Ett giltigt svar blir en fil med projektets slug och datum.
  s = setup(bas(), { rpcSvar: { zeus_projekt_export: { data: exportSvar(P), error: null } } });
  assert.equal(await s.ctx.exLadda(P), true);
  assert.deepEqual(s.anrop.filter(([n]) => n === 'zeus_projekt_export').map(([, a]) => a), [{ p_projekt: P }], 'rätt RPC och argument');
  assert.deepEqual(s.klickat, ['zeus-alfa-2026-11-04.json'], 'filnamnet');
  assert.equal(s.filer[0].type, 'application/json');
  assert.equal(JSON.parse(s.filer[0].text).project_id, P);
  assert(s.ctx.exM().text.includes('2 rader'), 'antalet rader sägs ut');

  // Trunkerade delar sägs ut.
  s = setup(bas(), { rpcSvar: { zeus_projekt_export: { data: exportSvar(P, { trunkerade: ['forsok'] }), error: null } } });
  assert.equal(await s.ctx.exLadda(P), true);
  assert(s.ctx.exM().text.includes('ofullständiga') && s.ctx.exM().text.includes('forsok'), 'trunkerade delar');

  // Inget av detta får bli en fil.
  for (const [namn, svar] of [
    ['ett annat projekts svar', { data: exportSvar(Q), error: null }],
    ['Stripe-kontots id', { data: exportSvar(P, { projekt: { id: P, name: 'Alfa', stripe_account_id: U(9) } }), error: null }],
    ['ett svar som bryter kontraktet', { data: { ...exportSvar(P), extra: 1 }, error: null }],
    ['en saknad tabell', { data: (() => { const x = exportSvar(P); delete x.tabeller.forsok; return x; })(), error: null }],
    ['ett nekat anrop', { data: null, error: { message: 'zeus_spärr: bara ägaren exporterar ett projekt' } }],
  ]) {
    s = setup(bas(), { rpcSvar: { zeus_projekt_export: svar } });
    assert.equal(await s.ctx.exLadda(P), false, namn);
    assert(!s.filer.length && !s.klickat.length, namn + ' blir ingen fil');
  }
  assert(s.ctx.exM().text.includes('bara ägaren exporterar') && !s.ctx.exM().text.includes('zeus_spärr'), 'spärren sägs ut utan prefix');

  // Ett ogiltigt projekt-id skickas aldrig.
  s = setup(bas());
  assert.equal(await s.ctx.exLadda('javascript:x'), false);
  assert(!s.anrop.some(([n]) => n === 'zeus_projekt_export'), 'inget anrop med ogiltigt id');
  // Slug som inte är säker i ett filnamn ersätts.
  s = setup(bas(), { rpcSvar: { zeus_projekt_export: { data: exportSvar(P, { projekt: { id: P, name: 'x', slug: '../etc' } }), error: null } } });
  assert.equal(await s.ctx.exLadda(P), true);
  assert.deepEqual(s.klickat, ['zeus-' + P.slice(0, 8) + '-2026-11-04.json'], 'osäker slug byts mot id');
  assert(!s.skrivningar.length, 'exporten skriver aldrig');

  // ---- Baslinje: en ny baslinje med zeus_projektanalys_igen (237) ----
  const ko = (extra = {}) => ({ project_id: P, behovs: false, pagaende_omgang: null, omgang: 2, djup: 'djup', hinder: null, orsak: 'forsta', ...extra });
  const importerat = (pid, extra = {}) => ({ project_id: pid, repo: 'Carneteg/Polymorphic', slug: pid === P ? 'alfa' : 'beta', status: 'klar', importerad: true, sjalv: false, ...extra });
  const blData = (koRad = ko(), uppdrag = [], infraRad = importerat(P)) => ({ ...bas(), zeus_projekt_underlag_ko: koRad ? [koRad, { ...koRad, project_id: Q, behovs: true }] : [],
    zeus_projektanalys: [{ project_id: P, version: 3, mall_version: 1, status: 'godkand', skapad_at: T }], agent_tasks: uppdrag,
    zeus_projekt_infra: [...(infraRad ? [infraRad] : []), importerat(Q)] });
  const oppna = async (x, pid = P) => { x.ctx.satt('projekt/underhuven'); x.ctx.valj(pid); await x.ctx.uh(pid); };
  const igen = (x) => x.anrop.filter(([n]) => n === 'zeus_projektanalys_igen');
  const blKnapp = (x) => (x.h().match(/<button type="button" data-bl-ny="[^"]*"[^>]*>/) || [''])[0];
  const okSvar = (a) => ({ data: { project_id: a.p_projekt, status: 'underlag_begart' }, error: null });
  // Kortet står i Under huven med senaste rapporten och läsdjupet; knappen är öppen när inget väntar.
  s = setup(blData(), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert(s.h().includes('id="blBaslinje"') && s.h().includes('version <b>3</b> med mall v1, godkänd'), 'senaste baslinjen visas');
  assert(s.h().includes('Läsdjup: djup (alla textfiler)'), 'läsdjupet visas');
  assert(blKnapp(s).includes('data-bl-ny="' + P + '"') && !blKnapp(s).includes('disabled'), 'knappen är öppen');
  assert(s.h().includes('>Starta ny baslinje</button>'), 'knappens text');
  // Bekräftat: anropet går ut med projektets id, och bekräftelsen säger läsdjup, kostnad och när det startar.
  assert.equal(await s.ctx.blNy(P), true);
  assert.deepEqual(igen(s).map(([, a]) => a), [{ p_projekt: P }], 'rätt RPC och argument');
  assert.equal(s.fragor.length, 1, 'en bekräftelse');
  const fr = s.fragor[0];
  assert(fr.includes('läser repot igen med samma läsdjup (djup)') && fr.includes('ungefär 15 kr') && fr.includes('nästa körning (varje timme)') && fr.includes('aktiva mallen'), 'bekräftelsen: ' + fr);
  assert(s.ctx.blM(P).includes('En ny baslinje är beställd') && s.nod('toast').textContent === 'En ny baslinje är beställd.', 'kvittot och toasten');
  // Avbruten bekräftelse: inget anrop.
  s = setup(blData(), { confirmSvar: false, rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert.equal(await s.ctx.blNy(P), false);
  assert.equal(s.fragor.length, 1, 'frågan ställdes');
  assert.equal(igen(s).length, 0, 'avbruten bekräftelse anropar inte');
  assert(s.ctx.blM(P).includes('Ingen ny baslinje beställdes'), 'avbrottet sägs ut');
  // Spärrad medan en läsning är beställd, pågår eller en analys väntar: ingen fråga och inget anrop.
  for (const [namn, d, text] of [
    ['beställd läsning', blData(ko({ behovs: true })), 'startar vid nästa körning'],
    ['pågående läsning', blData(ko({ pagaende_omgang: 3 })), 'läser repot nu (omgång 3)'],
    ['väntande analys', blData(ko(), [{ id: U(88), goal: '[TEXTLÄGE] [PROJEKTANALYS ' + P + '] omgång 2 mall 2 …', status: 'pending' }]), 'Analysen av den senaste läsningen pågår'],
    ['projekt utan baslinje', blData(null), 'följer inte baslinjen'],
  ]) {
    s = setup(d, { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
    assert(blKnapp(s).includes('disabled') && s.h().includes(text), namn + ': spärrad med förklaring');
    assert.equal(await s.ctx.blNy(P), false);
    assert(!s.fragor.length && !igen(s).length, namn + ': ingen fråga och inget anrop');
  }
  // Ett annat projekts analysuppdrag eller ett avslutat uppdrag spärrar inte.
  s = setup(blData(ko(), [{ id: U(88), goal: '[TEXTLÄGE] [PROJEKTANALYS ' + Q + '] omgång 1', status: 'running' }, { id: U(89), goal: '[TEXTLÄGE] [PROJEKTANALYS ' + P + '] omgång 2', status: 'completed' }]));
  await oppna(s);
  assert(!blKnapp(s).includes('disabled'), 'bara projektets aktiva analys spärrar');
  // Kön går inte att läsa: knappen går att använda och databasens spärr gäller; spärrtexten visas utan prefix.
  s = setup(blData(), { felTabell: 'zeus_projekt_underlag_ko', rpcSvar: { zeus_projektanalys_igen: { data: null, error: { message: 'zeus_spärr: projektet följer inte baslinjen' } } } });
  await oppna(s);
  assert(!blKnapp(s).includes('disabled') && s.h().includes('Läsningskön kunde inte läsas'), 'okänt läge: öppen knapp och förklaring');
  assert.equal(await s.ctx.blNy(P), false);
  assert.equal(igen(s).length, 1);
  assert(s.ctx.blM(P) === 'Nekades: projektet följer inte baslinjen' && s.h().includes('Nekades: projektet följer inte baslinjen'), 'spärren utan prefix: ' + s.ctx.blM(P));
  // Ett svar som gäller ett annat projekt bekräftar inget.
  s = setup(blData(), { rpcSvar: { zeus_projektanalys_igen: { data: { project_id: Q, status: 'underlag_begart' }, error: null } } }); await oppna(s);
  assert.equal(await s.ctx.blNy(P), false);
  assert(s.ctx.blM(P).includes('kunde inte bekräftas'), 'obekräftat svar');
  // Ett ogiltigt projekt-id skickas aldrig.
  s = setup(blData());
  assert.equal(await s.ctx.blNy('javascript:x'), false);
  assert(!igen(s).length && !s.fragor.length, 'inget anrop med ogiltigt id');
  assert(!s.skrivningar.length, 'kortet skriver aldrig i tabeller');

  // ---- Qodo #634: ägaren byter projekt medan anropet pågår ----
  {
    let svara;
    s = setup(blData(), { rpcSvar: { zeus_projektanalys_igen: (a) => new Promise((r) => { svara = () => r(okSvar(a)); }) } });
    await oppna(s);
    const pagar = s.ctx.blNy(P);
    await new Promise((r) => setImmediate(r));
    assert.equal(igen(s).length, 1, 'anropet har gått ut');
    assert.equal(s.nod('blStatus').textContent, 'Beställer en ny baslinje…', 'status i det öppna projektets kort');
    await oppna(s, Q);
    assert(s.h().includes('data-bl-ny="' + Q + '"'), 'Beta visas');
    const lasningarP = () => s.fragorDb.filter(([t, q]) => t === 'zeus_projekt_underlag_ko' && q.filter.some(([, c, v]) => c === 'project_id' && v === P)).length;
    const fore = lasningarP();
    svara(); assert.equal(await pagar, true);
    assert(s.h().includes('data-bl-ny="' + Q + '"') && !s.h().includes('data-bl-ny="' + P + '"'), 'Betas vy står kvar, Alfa ritas inte över den');
    assert.equal(lasningarP(), fore, 'Alfa läses inte om när Beta visas');
    assert.equal(s.nod('blStatus').textContent, 'Beställer en ny baslinje…', 'Alfas kvitto skrivs inte i Betas kort');
    assert(!s.h().includes('En ny baslinje är beställd'), 'Betas kort har inte Alfas meddelande');
    assert(s.ctx.blM(P).startsWith('En ny baslinje är beställd') && s.ctx.blM(Q) === '', 'meddelandet sparas per projekt');
    // Tillbaka i Alfa: det sparade kvittot står i kortet.
    await oppna(s, P);
    assert(s.h().includes('id="blStatus">En ny baslinje är beställd'), 'Alfas kvitto visas när kortet ritas igen');
    // Samma sak när anropet nekas: Betas kort ritas inte om med Alfas fel.
    s = setup(blData(), { rpcSvar: { zeus_projektanalys_igen: (a) => new Promise((r) => { svara = () => r({ data: null, error: { message: 'zeus_spärr: bara ägaren begär en ny baslinje' } }); }) } });
    await oppna(s);
    const nekas = s.ctx.blNy(P);
    await new Promise((r) => setImmediate(r));
    await oppna(s, Q);
    svara(); assert.equal(await nekas, false);
    assert(!s.h().includes('Nekades') && s.h().includes('data-bl-ny="' + Q + '"'), 'felet hamnar inte i Betas kort');
    await oppna(s, P);
    assert(s.h().includes('Nekades: bara ägaren begär en ny baslinje'), 'felet står i Alfas kort');
  }

  const utanFiler = (d) => { d.zeus_projektfil_status.forEach((f) => { f.anvand_i_ai = false; }); return d; };
  // ---- Qodo #634 omgång 2: anropet som pågår spärrar bara sitt eget projekt ----
  {
    const svara = {};
    // Beta får en egen kö utan väntande läsning, så att bara anropet kan spärra knappen.
    const d = blData(); d.zeus_projekt_underlag_ko[1].behovs = false;
    s = setup(d, { rpcSvar: { zeus_projektanalys_igen: (a) => new Promise((r) => { svara[a.p_projekt] = () => r(okSvar(a)); }) } });
    await oppna(s);
    const pagar = s.ctx.blNy(P);
    await new Promise((r) => setImmediate(r));
    await oppna(s, Q);
    assert(!blKnapp(s).includes('disabled'), 'Betas knapp är öppen medan Alfas anrop pågår');
    // Betas egen beställning når bekräftelsen och anropet medan Alfas pågår (ingen global spärr i blNy).
    const betaPagar = s.ctx.blNy(Q);
    await new Promise((r) => setImmediate(r));
    assert.equal(s.fragor.length, 2, 'Betas beställning når bekräftelsen');
    assert.deepEqual(igen(s).map(([, a]) => a.p_projekt), [P, Q], 'Betas anrop går ut');
    svara[P](); assert.equal(await pagar, true);
    svara[Q](); assert.equal(await betaPagar, true);
    await oppna(s, Q);
    assert(!blKnapp(s).includes('disabled'), 'Betas knapp är öppen när Alfas anrop är klart');
    // Tillbaka i Alfa: knappen är öppen igen när anropet är klart.
    await oppna(s, P);
    assert(!blKnapp(s).includes('disabled'), 'Alfas knapp är öppen igen när dess anrop är klart');
  }
  // Under huven listar högst 100 filer; en äldre aktiv fil räknas ändå (egen fråga med filter).
  {
    const d = blData(ko(), [], null);
    d.zeus_projektfil_status = [...Array.from({ length: 100 }, (_, n) => ({ ...d.zeus_projektfil_status[1], id: U(500 + n), anvand_i_ai: false })), { ...d.zeus_projektfil_status[0], id: U(700) }];
    s = setup(d); await oppna(s);
    assert(!blKnapp(s).includes('disabled'), 'en aktiv fil efter de 100 första räknas');
    assert(s.fragorDb.some(([t, q]) => t === 'zeus_projektfil_status' && q.limit === 1 && q.filter.some(([, c, v]) => c === 'anvand_i_ai' && v === true) && q.filter.some(([, c, v]) => c === 'radering_begard' && v === false)), 'egen filtrerad fråga');
    // Frågan nekas: källan är okänd, knappen öppen och texten ärlig.
    s = setup(utanFiler(blData(ko(), [], null)), { felTabell: 'zeus_projektfil_status', rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
    assert(!blKnapp(s).includes('disabled') && s.h().includes('kunde inte avgöras'), 'filfrågan nekas: okänd källa');
  }
  // Ett möjligt eget repo: organisationen (projekt.github_org) läses inte i en projektvy, så källan är okänd,
  // inte klar. Knappen är öppen, och varken kortet eller frågan lovar nästa körning.
  for (const repo of ['zeus-org/alfa', 'annan-org/alfa', 'Carneteg/alfa']) {
    s = setup(utanFiler(blData(ko(), [], importerat(P, { repo, importerad: false }))), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
    assert(!blKnapp(s).includes('disabled') && s.h().includes('kunde inte avgöras'), repo + ': okänd källa, öppen med förklaring');
    assert.equal(await s.ctx.blNy(P), true);
    assert(s.fragor[0].includes('när det finns något att läsa') && s.ctx.blM(P).includes('när det finns något att läsa'), repo + ': ärlig fråga och kvitto');
  }
  assert(!s.fragorDb.some(([t]) => t === 'zeus_installningar'), 'kortet läser aldrig Zeus inställningar');

  // ---- Qodo #634: inget att läsa spärrar knappen; texten följer källan ----
  for (const [namn, infraRad] of [
    ['inget repo', null],
    ['det delade repot', importerat(P, { repo: 'Carneteg/zeus-produkter', importerad: false })],
    ['Zeus eget repo', importerat(P, { repo: 'zeus-org/alfa', importerad: false, sjalv: true })],
    ['eget repo som inte är klart', importerat(P, { repo: 'zeus-org/alfa', importerad: false, status: 'vantar' })],
  ]) {
    s = setup(utanFiler(blData(ko(), [], infraRad)), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
    assert(blKnapp(s).includes('disabled') && s.h().includes('Det finns inget att läsa'), namn + ': spärrad med skälet');
    assert.equal(await s.ctx.blNy(P), false);
    assert(!s.fragor.length && !igen(s).length, namn + ': ingen fråga och inget anrop');
  }
  // Ett möjligt eget repo spärrar inte (källan är okänd, se ovan).
  s = setup(utanFiler(blData(ko(), [], importerat(P, { repo: 'zeus-org/alfa', importerad: false }))), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert(!blKnapp(s).includes('disabled'), 'eget repo: öppen');
  // En aktiv projektfil och inget repo som säkert läses: öppen, och frågan är neutral om vad som läses.
  s = setup(blData(ko(), [], null), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert(!blKnapp(s).includes('disabled'), 'en aktiv ägarfil räcker');
  assert.equal(await s.ctx.blNy(P), true);
  assert(s.fragor[0].includes('läser projektet igen (repo och projektfiler)') && !s.fragor[0].includes('läser projektfilerna'), 'neutral fråga: ' + s.fragor[0]);
  // Importerat repo vars åtkomst inte är verifierad: ingen utfästelse om nästa körning.
  s = setup(blData(ko(), [], importerat(P, { status: 'vantar' })), { rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert.equal(await s.ctx.blNy(P), true);
  assert(s.fragor[0].includes('när appens åtkomst till repot är verifierad') && !s.fragor[0].includes('nästa körning'), 'frågan: ' + s.fragor[0]);
  assert(s.ctx.blM(P).includes('när appens åtkomst till repot är verifierad') && !s.ctx.blM(P).includes('nästa körning'), 'kvittot: ' + s.ctx.blM(P));
  // Byggplatsen går inte att läsa: öppen, och texten säger att läsningen kräver något att läsa.
  s = setup(utanFiler(blData()), { felTabell: 'zeus_projekt_infra', rpcSvar: { zeus_projektanalys_igen: okSvar } }); await oppna(s);
  assert(!blKnapp(s).includes('disabled') && s.h().includes('kunde inte avgöras'), 'okänd källa: öppen med förklaring');
  assert.equal(await s.ctx.blNy(P), true);
  assert(s.fragor[0].includes('när det finns något att läsa'), 'okänd källa: ärlig fråga');
  console.log('test-v3-export: ok');
})().catch((e) => { console.error(e); process.exit(1); });
