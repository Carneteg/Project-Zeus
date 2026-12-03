// Kommandobryggan v3 skiva 3a: Projekt → Portfölj och Byggkarta, Global → Arkiv.
// Portföljen och byggkartan följer samma regler som nuvarande sidas test-portfoljtabell.cjs och
// test-byggkarta.cjs: det som väntar på ägaren först, okänt är okänt (aldrig 0 eller tomt), avvecklade
// projekt syns inte på kartan och raderna länkar till projektets cell. Arkivet läser fyra källor var
// för sig, söker bara i det som är läst, och Återuppta idé går bara ut efter bekräftelse, för en
// avslagen idé som visas, och räknas klar först när svaret följer kontraktet.
// Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const nu = Date.now(), T = new Date(nu - 36e5).toISOString(), D5 = new Date(nu - 5 * 864e5).toISOString();
const A = U(1), B = U(2), C = U(3), DD = U(4);
const kort = { problem: 'Frisörer tappar bokningar', malgrupp: 'Frisörer', efterfragan: [{ belagg: 'Tre samtal', kalla: 'Samtal', url: 'https://example.se' }], konkurrenter: 'Bokadirekt', intaktsmodell: 'Abonnemang', kostnad: 'Låg', risker: 'Konkurrens', stoppvillkor: 'Inga kunder' };
const lageRad = (id, namn, extra = {}) => ({ project_id: id, projekt: namn, station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Zeus arbetar', varfor: null, sedan: D5, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [], ...extra });
const bas = () => ({
  board_projects: [
    { id: A, name: 'Alfa bokning', status: 'aktiv', phase: 'Bygge', phase_since: D5, thesis: 'Bokning för frisörer', waiting_on_owner: false, created_at: T },
    { id: B, name: 'Beta <elpris>', status: 'aktiv', phase: 'Validering', phase_since: T, thesis: null, next_action: 'Tre pilotsamtal', goal_deadline: '2026-01-01', keep_alive_reason: 'Två piloter', created_at: T },
    { id: C, name: 'Pausad sak', status: 'pausad', phase: 'Pausat', phase_since: T, next_action: 'Skriv erbjudandet', updated_at: T, created_at: T },
    { id: DD, name: 'Gammal', status: 'dödad', phase: 'Avvecklat', phase_since: T, thesis: 'Lades ner', next_action: 'Inget', slug: 'gammal', closed_at: T, created_at: T },
  ],
  zeus_projekt_forlopp: [{ project_id: B, projekt: 'Beta', budget_bygge_sek: 500, forbrukat_bygge_sek: 120, uppdrag_kvar_uppskattning: 2, trolig_total_sek: 600, kraver_atgard: 'Godkänn produktkraven' }],
  agent_tasks: [
    { id: U(10), projekt_id: A, source: 'projekt', projekt_typ: 'marknad', status: 'running', goal: 'Annonstest', cost_sek: 2, created_at: T },
    { id: U(11), board_project_id: A, status: 'completed', goal: 'Klar sida', cost_sek: 3, created_at: T },
    { id: U(12), board_project_id: A, status: 'pending', goal: 'Nästa del', cost_sek: null, created_at: T },
    { id: U(13), board_project_id: A, status: 'failed', goal: 'Blockerad del', cost_sek: 1, created_at: T },
    { id: U(14), board_project_id: C, status: 'completed', goal: 'Pausad klar', cost_sek: 1, created_at: T },
    { id: U(15), board_project_id: DD, status: 'completed', goal: 'Stoppat får inte synas', cost_sek: 1, created_at: T },
    { id: U(16), board_project_id: null, status: 'aborted', goal: '[STYRELSE] Avbruten "sak"', cost_sek: 0.5, result: null, error: 'Avbröts <b>', created_at: T },
    { id: U(17), board_project_id: null, status: 'cancelled', goal: 'Skriv projektet "Gamma" RESEARCH', cost_sek: null, created_at: T },
  ],
  board_revenue: [{ project_id: A, amount_sek: 1200, kind: 'verifierad' }, { project_id: A, amount_sek: 99999, kind: 'antagen' }],
  zeus_ide_status: [
    { ide_id: U(20), titel: 'Avslagen <idé>', kalla: 'tobias', status: 'avslagen', kort, ronder: 1, created_at: T, board_kod: 'STOPPA', board_utlatande: 'EFFORT: M — Medelstort bygge\nTEKNISK SVÅRIGHET: LÅG — Enkel\nAFFÄRSPOTENTIAL: OSÄKER — Oklart\nStoppa.' },
    { ide_id: U(21), titel: 'Aktiv idé', kalla: 'tobias', status: 'analys', kort, ronder: 1, created_at: T },
  ],
  // Projektens läge (308): station, läge, nästa steg och det som väntar på ägaren. Ägs av RPC:n, inte board_projects.
  lage: [
    lageRad(A, 'Alfa bokning', { nasta_steg: 'Bygger del 1 av 2: Kassa' }),
    lageRad(B, 'Beta', { station: 'byggplan', lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på: Godkänn produktkraven', vantar_pa_dig: [{ kalla: 'agarbeslut', id: U(90), rubrik: 'Godkänn produktkraven', skapad_at: T }], antal_vantar: 1 }),
    lageRad(C, 'Pausad sak', { station: 'baslinje', lage: 'pausad', vem: 'ingen', nasta_steg: 'Projektet är pausat', varfor: 'Stationen när projektet återstartas: Zeus läser repot.' }),
  ],
  zeus_bestallning_status: [
    { bestallning_id: U(30), titel: 'Stoppad rapport', status: 'stoppad', ronder_max: 3, ronder: 2, bygguppdrag: 0, forbrukat_sek: '4.5', oppna_eskaleringar: 0, branch: 'rapport', created_at: T, updated_at: T },
    { bestallning_id: U(31), titel: 'Levererad', status: 'levererad', ronder_max: 3, ronder: 3, bygguppdrag: 1, forbrukat_sek: 9, oppna_eskaleringar: 0, created_at: T, updated_at: T },
  ],
});

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, rpcFel = null, antal = null } = {}) {
  const noder = new Map(), anrop = [], fragor = [], fragorDb = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], range: null, limit: null, opt: null };
    const k = {
      select(c, o) { q.opt = o || null; return k; }, order() { return k; },
      limit(n) { q.limit = n; return k; },
      range(a, b) { q.range = [a, b]; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; },
      neq(c, v) { q.filter.push(['neq', c, v]); return k; },
      in(c, v) { q.filter.push(['in', c, v]); return k; },
      not(c, op, v) { q.filter.push(['notnull', c]); return k; },
      or(s) { q.filter.push(['or', s]); return k; },
      then(f, r) {
        fragorDb.push([tabell, q]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'eq' ? x[c] === v : op === 'neq' ? x[c] !== v : op === 'notnull' ? x[c] != null
          : c.split(/,(?=\w+\.in\.)/).some((del) => { const m = /^(\w+)\.in\.\((.*)\)$/.exec(del); return m && m[2].split(',').includes(x[m[1]]); }));
        let rader = (data[tabell] || []).filter(passar);
        const totalt = rader.length;
        if (q.range) rader = rader.slice(q.range[0], q.range[1] + 1);
        if (q.limit) rader = rader.slice(0, q.limit);
        return Promise.resolve({ data: rader, error: null, count: antal ?? totalt }).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => { anrop.push([n, a]); if (rpcFel) return { data: null, error: { message: rpcFel } }; if (n === 'zeus_projektens_lage') return data.lage ? { data: data.lage, error: null } : { data: null, error: { code: 'PGRST202', message: 'Could not find the function' } }; return { data: Object.hasOwn(rpcSvar, n) ? rpcSvar[n] : n === 'zeus_ide_ateruppta' ? { ide_id: a.p_ide, status: 'vantar_godkannande' } : null, error: null }; },
  };
  const lyssnare = {};
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(t, f) { (lyssnare[t] ||= []).push(f); }, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyPortfolj=vyPortfolj;this.vyByggkarta=vyByggkarta;this.vyArkiv=vyArkiv;this.arkAteruppta=arkAteruppta;this.arkSokOm=arkSokOm;this.BYGGDA=BYGGDA;this.satt=v=>{pfFilter=v;};', ctx);
  return { ctx, nod, anrop, fragor, fragorDb, lyssnare, h: () => nbsp(nod('vy').innerHTML) };
}
const radAv = (h, id) => { const i = h.indexOf('data-pf-projekt="' + id + '"'); assert(i >= 0, 'raden ' + id + ' finns'); return h.slice(i, h.indexOf('</tr>', i)); };
const sektion = (h, id) => { const i = h.indexOf('id="ark-' + id + '"'); assert(i >= 0, 'sektionen ' + id); return h.slice(i, h.indexOf('</section>', i)); };

(async () => {
  let s = setup(bas());
  for (const r of ['portfolj', 'byggkarta', 'arkiv']) assert.equal(typeof s.ctx.BYGGDA[r], 'function', r + ' är registrerad');

  // Ett importprojekt har inte ett fullständigt idékort, men ska ligga kvar i projektportföljen.
  const medImport = bas();
  medImport.zeus_ide_status.push({ ...medImport.zeus_ide_status[0], ide_id: U(700), titel: 'Importerat projekt', kalla: 'import', status: 'godkand', project_id: A, kort: { problem: 'Befintligt projekt', import: { repo: 'https://github.com/Carneteg/importprov' } } });
  const importer = setup(medImport); await importer.ctx.vyPortfolj();
  assert(importer.h().includes('data-pf-projekt="' + A + '"') && !importer.h().includes('<b>Källa otillgänglig:</b> zeus_ide_status'), '237-importen visas som projekt och slår inte ut Portföljs Mottaget');

  // ---- Portfölj ----
  await s.ctx.vyPortfolj();
  let h = s.h();
  assert(h.includes('aria-pressed="true">Aktiva · 2<') && h.includes('Pausade · 1') && h.includes('Avvecklade · 1'), 'filtret räknar projekten per status');
  assert(!h.includes('Pausad sak') && !h.includes('>Gammal<'), 'standardfiltret visar bara aktiva');
  assert(h.includes('data-agarportfolj') && h.includes('Vad har Zeus levererat?'), 'befintlig Portfölj öppnar med ägarens slutsatser');
  assert(h.includes('Projektsteg som väntar på dig · 1') && h.includes('<b>Beta &lt;elpris&gt;:</b></a> Godkänn produktkraven'), 'det som väntar på dig står överst, escapat');
  assert(h.indexOf('data-pf-projekt="' + B + '"') < h.indexOf('data-pf-projekt="' + A + '"'), 'projektet som väntar på dig via förloppet sorteras först');
  assert(h.includes('<th scope="col">Projekt</th><th scope="col">Station</th><th scope="col">Läge</th><th scope="col" class="num">Budget bygge</th><th scope="col" class="num" title="Utfall mot prognos för byggförsöken">Mot prognos</th><th scope="col" class="num">Intäkt</th><th scope="col">Nästa steg</th>'), 'portföljens sju kolumner');
  const a = radAv(h, A);
  // 219: prognos mot utfall. Utan rad i vyn står ett streck (inte 0 %); med rad avvikelsen och underlaget i titeln.
  assert(radAv(h, A).includes('data-pf-prognos title="Inga försök med både prognos och utfall än">–<'), 'ingen prognos ger ett streck');
  {
    const d = bas(); d.zeus_prognos_utfall = [{ project_id: A, forsok: 3, jamforda: 2, prognos_sek: 20, utfall_sek: 26, avvikelse_procent: 30, prognos_min: 10, utfall_min: 12, kostnad_totalt_sek: 27, senast: new Date().toISOString() },
      { project_id: B, forsok: 1, jamforda: 1, prognos_sek: '10.0000', utfall_sek: '8.0000', avvikelse_procent: '-20.0', prognos_min: 1, utfall_min: 1, kostnad_totalt_sek: 8, senast: new Date().toISOString() }];
    const t = setup(d); await t.ctx.vyPortfolj(); const g = t.h();
    assert(radAv(g, A).includes('title="Prognos 20 kr, utfall 26 kr i 2 försök">+30 %<'), 'en överskriden prognos');
    assert(radAv(g, B).includes('>−20 %<'), 'en underskriden prognos med numeriska strängar');
    d.zeus_prognos_utfall[0].project_id = 'inte-ett-id';
    const u = setup(d); await u.ctx.vyPortfolj();
    assert(radAv(u.h(), A).includes('data-pf-prognos title="Prognosen kunde inte läsas">okänt<'), 'en rad som bryter kontraktet gör prognosen okänd');
    const v = setup(bas(), { felTabell: 'zeus_prognos_utfall' }); await v.ctx.vyPortfolj();
    assert(radAv(v.h(), A).includes('>okänt<') && v.h().includes('Beta'), 'en oläsbar prognos är okänd, portföljen visas ändå');
  }
  assert(a.includes('data-pf-station="bygg"><b>Bygg</b> sedan') && a.includes('class="klar"') && a.includes('class="nu"') && !a.includes('Bygge</b>'), 'stationen ur läget med stegen, inte fasen');
  assert(a.includes('data-halsa="pagar">Zeus arbetar<'), 'läget ur 308');
  assert(a.includes('>okänt</td>'), 'budget bygge utan förlopp är okänd, inte 0');
  assert(/>1 200 kr<\/td>/.test(a) && !a.includes('99'), 'bara verifierad intäkt räknas');
  assert(a.includes('Bygger del 1 av 2: Kassa') && a.includes('Körs nu: Annonstest'), 'nästa steg ur läget; ett 081-uppdrag med bara projekt_id är det som körs nu');
  assert(a.includes('<a href="#projektsida/' + A + '">Alfa bokning</a>'), 'namnet länkar till projektets cell');
  const b = radAv(h, B);
  assert(b.includes('pf-nasta du') && b.includes('Svara på: Godkänn produktkraven') && !b.includes('Tre pilotsamtal'), 'nästa steg ur läget, inte next_action');
  assert(b.includes('120 kr av 500 kr'), 'budget bygge ur förloppet');
  assert(b.includes('data-halsa="behover-dig">Väntar på dig<') && b.includes('Deadline passerad') && b.includes('Lever vidare trots missat mål: Två piloter'), 'läget ur 308; passerad deadline står som varning');
  assert(b.includes('Projektbeskrivning saknas.'), 'tomt är tomt, inget påhittat');
  const upp = s.fragorDb.find(([t, q]) => t === 'agent_tasks' && q.filter.some((f) => f[0] === 'or'));
  assert(upp && upp[1].filter[0][1] === 'board_project_id.in.(' + [A, B, C, DD].join(',') + '),projekt_id.in.(' + [A, B, C, DD].join(',') + ')' && upp[1].limit === 1000, 'uppdragen läses via båda kopplingarna för alla projekt, även avvecklade');
  const int = s.fragorDb.find(([t]) => t === 'board_revenue');
  assert(int[1].opt?.count === 'exact' && int[1].filter.some((f) => f[0] === 'eq' && f[1] === 'kind' && f[2] === 'verifierad'), 'intäkten läses verifierad med exakt antal');

  // Filter och klick.
  const klick = (t) => s.lyssnare.click.forEach((f) => f({ target: t }));
  klick({ closest: (q) => q === '[data-pf-filter]' ? { dataset: { pfFilter: 'pausad' } } : null });
  h = s.h();
  assert(h.includes('Pausad sak') && !h.includes('data-pf-projekt="' + A + '"') && h.includes('data-halsa="avslagen">Pausad<'), 'filtret byter urval');
  klick({ closest: (q) => q === '[data-pf-filter]' ? { dataset: { pfFilter: 'dödad' } } : null });
  assert(radAv(s.h(), DD).includes('>Avvecklat<'), 'ett avvecklat projekt har hälsan och nästa steg Avvecklat');
  klick({ closest: (q) => q === 'tr[data-pf-projekt]' ? { dataset: { pfProjekt: A } } : null });
  assert.equal(s.ctx.location.hash, '#projektsida/' + A, 'ett klick på raden öppnar projektets cell');
  klick({ closest: (q) => q === 'tr[data-pf-projekt]' ? { dataset: { pfProjekt: 'javascript:x' } } : null });
  assert.equal(s.ctx.location.hash, '#projektsida/' + A, 'en rad utan giltigt id navigerar inte');

  // Okänt är okänt.
  s = setup(bas(), { felTabell: 'agent_tasks' }); await s.ctx.vyPortfolj(); h = s.h();
  assert(radAv(h, A).includes('Bygger del 1 av 2') && !radAv(h, A).includes('Körs nu') && h.includes('Projektens uppdrag kunde inte läsas'), 'oläsbara uppdrag: pågående arbete okänt, nästa steg ur läget');
  s = setup(bas(), { felTabell: 'board_revenue' }); await s.ctx.vyPortfolj(); h = s.h();
  assert(radAv(h, A).includes('>okänt</td><td class="pf-nasta') && h.includes('Intäkterna kunde inte läsas'), 'en oläsbar intäkt är okänd');
  s = setup(bas(), { antal: 5000 }); await s.ctx.vyPortfolj(); h = s.h();
  assert(/minst 1 200 kr/.test(radAv(h, A)) && h.includes('summorna är minimivärden'), 'ett intäktsunderlag över svaret ger minst');
  s = setup(bas(), { felTabell: 'zeus_projekt_forlopp' }); await s.ctx.vyPortfolj(); h = s.h();
  assert(h.includes('Förloppet kunde inte läsas') && h.includes('Projektsteg som väntar på dig · 1'), 'det som väntar kommer ur läget, inte förloppet');
  // Okänt läge (308 inte i drift): okänt, aldrig noll och aldrig "inget väntar".
  { const d = bas(); delete d.lage; d.board_projects[1].waiting_on_owner = true;
    s = setup(d); await s.ctx.vyPortfolj(); h = s.h();
    assert(h.includes('Projektsteg som väntar på dig · okänt') && h.includes('Läget är okänt (308 är inte i drift eller kunde inte läsas)') && !h.includes('Projektsteg som väntar på dig · 0'), 'okänt läge ger okänd väntar-ruta');
    assert(radAv(h, A).includes('data-halsa="okand">Okänt<') && radAv(h, A).includes('Station okänd') && radAv(h, B).includes('Läget är okänt') && !radAv(h, B).includes('pf-nasta du'), 'raderna säger okänt, inte ett påhittat läge');
    const f = bas(); f.lage[0].antal_vantar = -1; s = setup(f); await s.ctx.vyPortfolj();
    assert(s.h().includes('Projektsteg som väntar på dig · okänt'), 'ett svar utanför kontraktet är okänt'); }
  s = setup({ ...bas(), zeus_projekt_forlopp: [{ project_id: B }] }); await s.ctx.vyPortfolj(); h = s.h();
  assert(h.includes('Förloppet kunde inte läsas') && radAv(h, B).includes('>okänt</td>'), 'en förloppsrad som bryter kontraktet visas aldrig');
  s = setup(bas(), { felTabell: 'board_projects' }); await s.ctx.vyPortfolj(); h = s.h();
  assert(h.includes('role="alert"') && h.includes('okänt, inte tomt') && !h.includes('<table'), 'en misslyckad läsning av projekten är okänd, inte tom');
  s = setup({ ...bas(), board_projects: [...bas().board_projects, { id: 'inte-ett-id', name: 'X', status: 'aktiv' }] }); await s.ctx.vyPortfolj();
  assert(s.h().includes('oväntad form') && !s.h().includes('<table'), 'ett projekt med oväntad form stoppar portföljen');
  s = setup({ ...bas(), board_projects: [] }); await s.ctx.vyPortfolj();
  assert(s.h().includes('Inga projekt ännu') && s.h().includes('href="#ideer"'), 'tom portfölj förklarar vägen dit');

  // ---- Byggkarta ----
  s = setup(bas()); await s.ctx.vyByggkarta(); h = s.h();
  for (const l of ['byggt', 'pagar', 'nasta', 'blockerat']) assert(h.includes('data-byggkarta-lage="' + l + '"'), 'kartan har fältet ' + l);
  assert(!h.includes('Stoppat får inte synas') && !h.includes('>Gammal<'), 'avvecklade projekt syns inte');
  assert(!h.includes('Annonstest'), 'kartan läser projektuppdrag via board_project_id, som nuvarande sida');
  assert(h.includes('Byggt · 2') && h.includes('Pågår · 0') && h.includes('Nästa · 3') && h.includes('Blockerat · 1'), 'fyra lägen räknas');
  assert(h.includes('Skriv erbjudandet') && h.includes('Pausad klar'), 'pausat projekt: klart uppdrag och nästa steg när inget pågår');
  assert(h.includes('href="#projektsida/' + A + '">Alfa bokning<') && h.includes('Beta &lt;elpris&gt;'), 'korten märks med projektet, escapat, och länkar till cellen');
  assert(h.includes('Tre pilotsamtal'), 'projekt utan uppdrag visar sitt nästa steg');
  assert(h.includes('Aktiva projekt: 3'), 'aktiva och pausade projekt räknas');
  const bk = s.fragorDb.find(([t]) => t === 'agent_tasks');
  assert(bk[1].filter.some((f) => f[0] === 'notnull' && f[1] === 'board_project_id') && bk[1].limit === 200, 'samma läsning som nuvarande sida');
  s = setup(bas(), { felTabell: 'agent_tasks' }); await s.ctx.vyByggkarta();
  assert(s.h().includes('role="alert"') && s.h().includes('okänt, inte tomt') && !s.h().includes('Inget registrerat'), 'oläsbara uppdrag visas som okända');
  s = setup(bas(), { felTabell: 'board_projects' }); await s.ctx.vyByggkarta();
  assert(s.h().includes('projektstatus är okänd'), 'oläsbara projekt visas som okända');

  // ---- Arkiv ----
  s = setup(bas()); await s.ctx.vyArkiv(); h = s.h();
  const ide = sektion(h, 'ideer');
  assert(ide.includes('Avslagna idéer · 1') && ide.includes('Avslagen &lt;idé&gt;') && !ide.includes('Aktiv idé'), 'bara avslagna idéer, escapade');
  assert(ide.includes('Styrelsen rekommenderade Stoppa') && ide.includes('Frisörer tappar bokningar') && ide.includes('<b>Medel</b>') && ide.includes('<b>osäker</b>'), 'orsak, problem och Styrelsens bedömning');
  assert(ide.includes('data-ark-ateruppta="' + U(20) + '"'), 'avslagen idé kan återupptas');
  const pr = sektion(h, 'projekt');
  assert(pr.includes('Stoppade projekt · 1') && pr.includes('Gammal') && pr.includes('Lades ner') && pr.includes('Sista noterade nästa steg') && !pr.includes('Alfa'), 'bara stoppade projekt');
  const be = sektion(h, 'bestallningar');
  assert(be.includes('Stoppade beställningar · 1') && be.includes('Stoppad rapport') && be.includes('4,50 kr') && !be.includes('Levererad'), 'bara stoppade beställningar med kostnad');
  const up = sektion(h, 'uppdrag');
  assert(up.includes('Avbrutna körningar · 2') && up.includes('Avbröts &lt;b&gt;') && up.includes('Gamma · Research') && up.includes('kostnad saknas') && !up.includes('Annonstest'), 'avbrutna uppdrag med titel, fel och kostnad');
  assert(s.fragorDb.filter(([t]) => t === 'zeus_ide_status').every(([, q]) => q.range && q.filter.some((f) => f[0] === 'in' && f[2].join() === 'avslagen')), 'arkivet läser i omgångar med statusfilter');

  // Sökning: bara det som är läst.
  const fore = s.fragorDb.length;
  s.ctx.arkSokOm('rapport'); h = s.h();
  assert(sektion(h, 'bestallningar').includes('1 av 1') && sektion(h, 'ideer').includes('0 av 1') && sektion(h, 'ideer').includes('Inga träffar') && s.nod('arkSokInfo').textContent === 'Visar 1 av 5 poster.', 'sökningen filtrerar och räknar');
  assert.equal(s.fragorDb.length, fore, 'sökningen läser inget nytt');
  s.ctx.arkSokOm('');

  // Återuppta.
  assert.equal(await s.ctx.arkAteruppta(U(21)), false, 'en idé som inte är avslagen återupptas inte');
  assert.equal(await s.ctx.arkAteruppta(U(99)), false, 'en idé som inte visas återupptas inte');
  assert.equal(s.anrop.length, 0);
  assert.equal(await s.ctx.arkAteruppta(U(20)), true);
  assert.deepEqual(s.anrop, [['zeus_ide_ateruppta', { p_ide: U(20) }]], 'rätt RPC med kontrollerade argument');
  assert(s.fragor.length === 1 && s.fragor[0].includes('Återuppta Avslagen <idé>?'), 'skrivningen bekräftades');
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vyArkiv();
  await s.ctx.arkAteruppta(U(20)); assert.equal(s.anrop.length, 0, 'nej i bekräftelsen stoppar anropet');
  s = setup(bas(), { rpcSvar: { zeus_ide_ateruppta: { ide_id: U(20), status: 'avslagen' } } }); await s.ctx.vyArkiv();
  assert.equal(await s.ctx.arkAteruppta(U(20)), false, 'ett svar som inte följer kontraktet räknas inte som klart');
  assert(s.h().includes('kunde inte bekräftas') && !s.h().includes('data-ark-ateruppta='), 'osäkert läge stänger av Återuppta');
  assert.equal(await s.ctx.arkAteruppta(U(20)), false); assert.equal(s.anrop.length, 1, 'ingen automatisk omsändning');
  s = setup(bas(), { rpcSvar: { zeus_ide_ateruppta: { ide_id: U(21), status: 'analys' } } }); await s.ctx.vyArkiv();
  assert.equal(await s.ctx.arkAteruppta(U(20)), false, 'svar för fel idé räknas inte');
  s = setup(bas(), { rpcFel: 'zeus_spärr: Idén är inte avslagen.' }); await s.ctx.vyArkiv();
  assert.equal(await s.ctx.arkAteruppta(U(20)), false);
  assert.equal(s.nod('arkStatus').textContent, 'Idén är inte avslagen.', 'databasens spärr visas som den är');

  // En källa som inte kan läsas är okänd, de andra visas.
  s = setup(bas(), { felTabell: 'zeus_bestallning_status' }); await s.ctx.vyArkiv(); h = s.h();
  assert(sektion(h, 'bestallningar').includes('role="alert"') && !sektion(h, 'bestallningar').includes('Inga stoppade') && sektion(h, 'projekt').includes('Gammal') && h.includes('1 av 4 delar kunde inte läsas'), 'en oläsbar källa är okänd, inte tom');
  s = setup({ ...bas(), zeus_ide_status: [{ ...bas().zeus_ide_status[0], kalla: 'okand' }] }); await s.ctx.vyArkiv();
  assert(sektion(s.h(), 'ideer').includes('role="alert"') && !s.h().includes('Avslagen &lt;idé&gt;'), 'en idé som bryter kontraktet visas aldrig');

  // Sidan som helhet.
  const src = read('v3/src/js/49-portfolj.js') + read('v3/src/js/49b-arkiv.js');
  assert(!/\.insert\(|\.update\(|\.delete\(|\.upsert\(/.test(src), 'vyerna skriver aldrig direkt i tabeller');
  assert.deepEqual([...src.matchAll(/sb\.rpc\('(\w+)'/g)].map((m) => m[1]), ['zeus_ide_ateruppta'], 'den enda skrivningen är Återuppta');
  assert(!/zeus_installningar|zeus_driftstatus|agent_workers/.test(read('v3/src/js/49-portfolj.js')), 'projektnivån läser aldrig Zeus inställningar eller hälsa');
  const paritet = JSON.parse(read('v3/PARITET.json')).rader;
  for (const id of ['projekt.portfoljtabell', 'byggkarta.vy', 'arkiv.ideer', 'arkiv.projekt', 'arkiv.bestallningar', 'arkiv.uppdrag', 'arkiv.sok', 'ideer.ateruppta'])
    assert.equal(paritet.find((r) => r.id === id).status, 'byggd', id + ' är byggd');
  console.log('test-v3-portfolj: ok');
})().catch((e) => { console.error(e); process.exit(1); });
