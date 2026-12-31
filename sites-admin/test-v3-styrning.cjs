// Kommandobryggan v3 skiva 4a: Projekt → Styrning (cellen #projekt/<id>/styrning).
// Samma källor och skrivningar som nuvarande sidas 24f, 19, 21, 24e, 17, 24 och 05, med v3-mönstret:
// varje källa läses för sig och prövas mot sitt kontrakt, okänt visas som okänt, varje skrivning kräver
// confirm(), gäller bara det visade projektet och raden, prövas mot args-kontraktet och räknas klar först
// när svaret följer response-kontraktet; ett obekräftat svar låser nya försök. Kör igen hittar projektets
// eget fastnade uppdrag oavsett arbetsyta. Inställningarna visas bara, och Zeus egna visas aldrig.
// Kör den byggda sidan i en vm med en låtsasklient.
// K3 (334): knappen Lägg till mandat lägger ett mandattillägg med zeus_projektmandat_tillagg_lagg; se sist i provet.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 36e5).toISOString(), SHA = 'a'.repeat(64);
const P = U(1), Q = U(2);
const [T1, T2, T3, T4, T5, T6] = [U(11), U(12), U(13), U(14), U(15), U(16)];
const [S1, S2, S3, S4] = [U(21), U(22), U(23), U(24)];
const steg = (id, x) => ({ steg_id: id, project_id: P, titel: 'Steg ' + id.slice(-2), lage: 'manuellt_godkant', lage_version: 1, status: 'oppen', redo: true, vantar_pa: [], version: 2, period: 1, agarbeslutat: true, forslag_vantar_pa: [], aterkommande: 'engang', instruktion: [], created_at: T, ...x });
const bas = () => ({
  board_projects: [{ id: P, name: 'Alfa <bygge>', status: 'aktiv', phase: 'Bygge', goal_metric: 'Tio köp', created_at: T }, { id: Q, name: 'Beta', status: 'pausad', created_at: T }],
  zeus_projekt_forlopp: [{ project_id: P, projekt: 'Alfa', budget_bygge_sek: 500, hojningar_sek: 100, forbrukat_bygge_sek: 450, bygg_uppdrag: 2, bygg_klara: 0, bygg_misslyckade: 2, pagaende: 0,
    komponenter_finns: 1, komponenter_delvis: 1, komponenter_saknas: 1, kvar: [{ namn: 'Betalning', status: 'saknas', atgard: 'Bygg <Stripe>' }], utanfor_scope: ['Blogg'], scope_instruktion: 'Bara kassan',
    senaste_fel: 'Kostnadstaket nått', uppdrag_kvar_uppskattning: 2, kostnad_per_uppdrag_uppskattning: 40, budget_kvar_sek: 50, trolig_total_sek: 530, kraver_atgard: 'Budgeten räcker inte.', url: 'javascript:alert(1)' }],
  zeus_projekt_infrastruktur: [{ project_id: P, slug: 'alfa', repo: 'Carneteg/zeus-produkter', team_id: 't', status: 'klar', retry_at: T, created_at: T, service: null, code: null, repo_id: null, repo_sha: null, vercel_project: 'alfa', checked_at: T, hinder: null, http_status: null }],
  zeus_projekt_drift: [{ project_id: P, projekt: 'Alfa', projekt_status: 'aktiv', mandat: ['publicera', 'salja'], budget_bygge_sek: 500, budget_verktyg_sek: 50, budget_annonser_sek: 0, budget_utskick_sek: 0, forbrukat_bygge_sek: 450, forbrukat_utskick_sek: 0, intakt_verifierad_sek: 0, bokat_annonser_sek: 0, stoppvillkor: 'Inga köp på 60 dagar', godkand_at: T }],
  zeus_projekt_mal: [{ project_id: P, projekt: 'Alfa', mal_text: 'Tio köp', deadline: '2026-12-31', mal: 10, enhet: 'betalda_kop', kalla: 'stripe', varde: 3, verifierad: true, senaste: null, matt_at: T }],
  zeus_projekt_produktkrav: [{ id: 1, project_id: P, version: 2, bestallda: ['Kassan tar kort via Stripe'], acceptans: [], forslag: ['Ett nyhetsbrev <senare>'], kalla: 'agaren', sha256: SHA, created_at: T }],
  zeus_leveranssteg_status: [
    steg(S1, { agarbeslutat: false, foreslaget_lage: 'automatiskt', forslag_motivering: 'Kan skötas av Zeus' }),
    steg(S2, { status: 'kvitterad' }),
    steg(S3, { lage: 'automatiskt', uppdrag_id: null }),
    steg(S4, { status: 'klar', aterkommande: 'veckovis', period: 1 }),
  ],
  zeus_projekt_utforande: [{ project_id: P, steg: 4, automatiskt: 1, manuellt_godkant: 3, blockerat: 0, sjalvstandig: false }],
  zeus_manuell_tid: [{ project_id: P, manuella_steg: 3, aterkommande_min_manad: 120, faktisk_min_30d: 30, faktisk_min_totalt: 90 }],
  agent_tasks: [
    { id: T1, board_project_id: P, status: 'failed', goal: 'Bygg kassan', budget_sek: 10, error: 'budget_spärr: uppdragets budget är slut', i_felko: true, cost_sek: 10, created_at: T },
    { id: T2, projekt_id: P, status: 'failed', goal: 'Bygg sidan', budget_sek: 10, error: 'timeout', i_felko: true, cost_sek: 2, created_at: T, projekt_typ: 'bygg' },
    { id: T3, projekt_id: P, status: 'running', goal: 'Marknadstest', budget_sek: 5, i_felko: false, cost_sek: 1, created_at: T, projekt_typ: 'marknad' },
    { id: T4, board_project_id: Q, status: 'failed', goal: 'Annat projekt', budget_sek: 5, i_felko: true, created_at: T },
    { id: T5, board_project_id: P, status: 'failed', goal: 'Inte i felkön', budget_sek: 5, i_felko: false, created_at: T },
    { id: T6, projekt_id: P, status: 'completed', goal: 'Klart uppdrag', budget_sek: 5, i_felko: false, created_at: T, projekt_typ: 'bygg' },
  ],
  zeus_felko: [
    { id: T1, arbetsyta: 'projekt', mal: 'Bygg kassan', forsok: 3, felko_orsak: 'Budgeten tog slut', senaste_fel: 'budget_spärr', cost_sek: 10, created_at: T, felko_at: T },
    { id: T2, arbetsyta: 'projekt', mal: 'Bygg sidan', forsok: 2, felko_orsak: 'Tidsgräns <nådd>', senaste_fel: null, cost_sek: 2, created_at: T, felko_at: T },
    { id: T4, arbetsyta: 'projekt', mal: 'Annat projekt', forsok: 1, felko_orsak: 'x', cost_sek: 0, created_at: T, felko_at: T },
  ],
  zeus_uppdrag_budget: [T1, T2, T3].map((id, i) => ({ task_id: id, arbetsyta: 'projekt', status: i === 2 ? 'running' : 'failed', budget_sek: 10, forbrukat_sek: 9.5, reserverat_sek: 0, kvar_sek: 0.5, anrop: 3, forsok: 1, created_at: T })),
  // 334: ett tillägg för Alfa (organiskt) och ett för Beta, som aldrig visas i Alfas styrning.
  zeus_projektmandat_tillagg: [
    { id: U(51), project_id: P, mandat: ['organiskt'], kommentar: 'Tidigare <ja>', skapad_av: 'agaren', godkand_at: T },
    { id: U(53), project_id: Q, mandat: ['salja'], kommentar: 'Annat projekt', skapad_av: 'agaren', godkand_at: T },
  ],
  zeus_installningar: [
    { nyckel: 'granskning.bygge', varde: true, standard: true, typ: 'bool', beskrivning: 'Oberoende granskning av leverans' },
    { nyckel: 'bygge.max_rattningar', varde: 2, standard: 2, typ: 'heltal', enhet: 'st', beskrivning: 'Antal rättningar' },
    { nyckel: 'projekt.repo', varde: 'Carneteg/zeus-produkter', standard: '', typ: 'text', beskrivning: 'Repo för projekt' },
    { nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', beskrivning: 'Zeus nödstopp' },
    { nyckel: 'vaxel.tak', varde: 500, standard: 500, typ: 'heltal', beskrivning: 'Zeus tak' },
  ],
});
const plan = () => ({ planer: [{ id: U(31), version: 2, status: 'forslag', delar: [{ nr: 1, titel: 'Kassan', mal: 'Bygg kassan med Stripe Checkout', klart_nar: ['Ett testköp går igenom'], sokvagar: ['src/kassa/'], uppskattad_sek: 40 }], total_sek: 40, sha256: SHA, motivering: 'Kassan först <viktigt>', created_at: T, beslutad_at: null },
  { id: U(32), version: 1, status: 'ersatt', delar: [], total_sek: 30, sha256: 'b'.repeat(64), motivering: 'Första planen', created_at: T, beslutad_at: T }],
  ordrar: [{ id: U(41), plan_id: U(32), del_nr: 1, forsok: 0, titel: 'Kassan v1', status: 'stoppad', budget_sek: 30, kostnad_sek: 12, utfall: 'Planen ersattes', task_id: null, created_at: T, uppdaterad_at: T }], kvar_sek: 50 });

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, version = true, planSvar = plan() } = {}) {
  const noder = new Map(), anrop = [], fragor = [], fragorDb = [], uppdateringar = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], limit: null, upd: null };
    const k = {
      select() { return k; }, order() { return k; }, limit(n) { q.limit = n; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; }, in(c, v) { q.filter.push(['in', c, v]); return k; }, or(s) { q.filter.push(['or', s]); return k; },
      update(v) { q.upd = v; return k; },
      then(f, r) {
        fragorDb.push([tabell, q]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'eq' ? x[c] === v
          : c.split(',').some((del) => { const m = /^(\w+)\.(eq|like)\.(.*)$/.exec(del); return m && (m[2] === 'eq' ? x[m[1]] === m[3] : String(x[m[1]]).startsWith(m[3].replace(/\*$/, ''))); }));
        let rader = (data[tabell] || []).filter(passar);
        if (q.upd) { uppdateringar.push([tabell, q.upd, q.filter]); rader = rader.map((x) => Object.assign(x, q.upd)).map((x) => ({ id: x.id, budget_sek: x.budget_sek })); }
        if (q.limit) rader = rader.slice(0, q.limit);
        return Promise.resolve({ data: rader, error: null }).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      if (n === 'zeus_contract_version') return { data: version ? { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 } : null, error: version ? null : { message: 'nej' } };
      if (n === 'zeus_byggplan_lage') return planSvar === null ? { data: null, error: { message: 'saknas' } } : { data: planSvar, error: null };
      // Tidslinjen (53b) läses vid varje omritning och provas i test-v3-styrkontroller.cjs.
      if (n === 'zeus_projekt_tidslinje') return { data: [], error: null };
      anrop.push([n, a]);
      if (Object.hasOwn(rpcSvar, n)) { const s = rpcSvar[n]; return typeof s === 'function' ? s(a) : s; }
      const svar = {
        zeus_projekt_pausa: { project_id: a.p_projekt, status: a.p_pausa ? 'pausad' : 'aktiv' },
        zeus_projektmal_satt: { project_id: a.p_projekt, mal: a.p_mal, enhet: a.p_enhet, kalla: a.p_kalla },
        zeus_projekt_hoj_budget: { project_id: a.p_projekt, belopp_sek: a.p_belopp_sek, budget_bygge_sek: 600 + a.p_belopp_sek },
        zeus_projekt_satt_scope: { project_id: a.p_projekt, utanfor_scope: a.p_utanfor_scope, instruktion: a.p_instruktion },
        zeus_projekt_satt_produktkrav: { project_id: a.p_projekt, version: 3, ny: true, sha256: SHA },
        zeus_felko_atgard: a.p_atgard,
        zeus_leveranssteg_besluta: { steg_id: a.p_steg, lage: a.p_lage, lage_version: 2, version: a.p_version + 1 },
        zeus_leveranssteg_kvittera: { steg_id: a.p_steg, kvitto_id: U(90), status: 'kvitterad', period: 1 },
        zeus_leveranssteg_verifiera: { steg_id: a.p_steg, status: a.p_ok ? 'klar' : 'oppen', avblockerade: [], period: 1 },
        zeus_leveranssteg_ny_period: { steg_id: a.p_steg, period: a.p_period, status: 'oppen', ny: true },
        zeus_leveranssteg_koppla_uppdrag: { steg_id: a.p_steg, period: 1, task_id: a.p_task, uppdrag_status: 'running', ny: true },
        zeus_projektmandat_tillagg_lagg: { id: U(52), project_id: a.p_projekt, mandat: a.p_mandat },
      }[n];
      return { data: svar ?? null, error: null };
    },
  };
  const lyssnare = {};
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(t, f) { (lyssnare[t] ||= []).push(f); }, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyStyrning;this.BYGGDA=BYGGDA;this.form=styrFormular;this.stopp=stoppText;this.igen=korIgenText;this.titel=uppdragTitel;this.egenBudget=styrBudgetStopp;this.atgard=styrAtgard;this.lage=()=>({osaker:styrOsaker,upptagen:styrUpptagen,meddelande:styrMeddelande});this.tillaggHtml=styrTillaggHtml;this.data=(f)=>{styrData=f(styrData);};this.rutt=(id,p)=>{aktuellRutt=id?{id}:null;valtProjekt=p??null;};', ctx);
  return { ctx, nod, anrop, fragor, fragorDb, uppdateringar, lyssnare, h: () => nbsp(nod('vy').innerHTML) };
}
// Ett låtsasformulär: fält efter namn och ikryssade rutor för scope.
const form = (typ, falt = {}, data = {}) => ({ dataset: { styrForm: typ, ...data }, querySelector: (q) => { const m = /\[name="(\w+)"\]/.exec(q); return m && Object.hasOwn(falt, m[1]) ? { value: falt[m[1]] } : null; }, querySelectorAll: () => (falt._kryss || []).map((value) => ({ value })) });
const knapp = (atgard, data = {}) => ({ disabled: false, dataset: { styrAtgard: atgard, ...data } });
const sektion = (h, id) => { const i = h.indexOf('id="' + id + '"'); assert(i >= 0, 'sektionen ' + id); return h.slice(i, h.indexOf('</section>', i)); };

(async () => {
  let s = setup(bas());
  assert.equal(typeof s.ctx.BYGGDA['projekt/styrning'], 'function', 'vyn är registrerad');
  assert(read('v3/src/js/10-rutter.js').includes("'projekt/styrning':(projekt)=>vyStyrning(projekt||valtProjekt)"), 'cellens projekt kommer som argument');
  await s.ctx.vy(null);
  assert(s.h().includes('href="#projekt"') && !s.anrop.length && !s.fragorDb.length, 'utan valt projekt: en länk till Portföljen och inga läsningar');

  let fasgrind = null;
  s.ctx.ritaStyrFasgrind = async (p) => { fasgrind = p; };
  await s.ctx.vy(P);
  let h = s.h();
  assert.equal(fasgrind, P, 'fasgrinden ritas efter vyn när funktionen finns');
  assert(h.includes('<section id="styrFasgrind"></section>'), 'en tom sektion för fasgrinden');
  assert(h.includes('<section class="kort" id="styrTidslinje"></section>') && s.nod('styrTidslinje').innerHTML.includes('Tidslinje och styrning'), 'tidslinjen ritas efter vyn');
  assert(h.includes('Alfa &lt;bygge&gt;') && !h.includes('Alfa <bygge>'), 'projektets namn escapas');
  for (const id of ['styrMal', 'styrForlopp', 'styrFastnade', 'styrUbudget', 'styrPlan', 'styrSteg', 'styrKrav', 'styrMandat', 'styrInst']) sektion(h, id);

  // Läsningar: bara projektets rader, och felkön utan arbetsytefilter.
  const tasks = s.fragorDb.find(([t]) => t === 'agent_tasks');
  assert.equal(tasks[1].filter[0][1], 'board_project_id.eq.' + P + ',projekt_id.eq.' + P, 'uppdragen läses via båda kopplingarna');
  const felko = s.fragorDb.find(([t]) => t === 'zeus_felko');
  assert(felko[1].filter.length === 1 && felko[1].filter[0][0] === 'in' && felko[1].filter[0][2].join() === [T1, T2, T5].join(), 'felkön läses för projektets misslyckade uppdrag, oavsett arbetsyta');
  for (const t of ['zeus_projekt_forlopp', 'zeus_projekt_infrastruktur', 'zeus_projekt_drift', 'zeus_projekt_mal', 'zeus_projekt_produktkrav', 'zeus_leveranssteg_status', 'zeus_projekt_utforande', 'zeus_manuell_tid'])
    assert(s.fragorDb.find(([x]) => x === t)[1].filter.some((f) => f[0] === 'eq' && f[1] === 'project_id' && f[2] === P), t + ' läses bara för projektet');

  // Fastnade uppdrag.
  const fast = sektion(h, 'styrFastnade');
  assert(fast.includes('Fastnade uppdrag · 2') && fast.includes('Bygg kassan') && fast.includes('Bygg sidan') && !fast.includes('Annat projekt') && !fast.includes('Inte i felkön'), 'bara projektets egna fastnade uppdrag');
  assert(fast.includes('data-styr-form="ubudget" data-styr-task="' + T1 + '"') && !fast.includes('data-task="' + T1 + '"'), 'ett budgetstoppat uppdrag höjs före Kör igen');
  assert(fast.includes('data-styr-atgard="korigen" data-task="' + T2 + '"') && fast.includes('Tidsgräns &lt;nådd&gt;'), 'Kör igen för det andra, felet escapat');
  // Kort klartext i listan, hela instruktionen och felet bara under Detaljer (Tobias 2026-12-26).
  {
    const d = bas(), lang = '[BYGGORDER ' + U(99) + '] Del 11: Helhetsprov och testprotokoll\n\n' + 'Lång instruktion. '.repeat(300);
    d.agent_tasks[1] = { ...d.agent_tasks[1], goal: lang, error: 'Bygget stoppades: kravprov: skribenten gav inte ett giltigt prov för varje krav (K3)' };
    d.zeus_felko[1] = { ...d.zeus_felko[1], mal: lang.slice(0, 200), felko_orsak: 'Felet går inte att lösa genom att köra igen.', senaste_fel: 'Bygget stoppades: kravprov: (K3)' };
    const l = setup(d); await l.ctx.vy(P);
    const post = sektion(l.h(), 'styrFastnade').split('data-styr-fastnat="').find((x) => x.startsWith(T2));
    const synligt = post.slice(0, post.indexOf('<details')), dolt = post.slice(post.indexOf('<details'));
    assert(synligt.includes('<b>Del 11: Helhetsprov och testprotokoll</b><p>Zeus fick inte fram giltiga prov för alla krav. Kör igen startar om uppdraget, men hjälper bara om felet har rättats.</p>'), 'rubrik och två meningar');
    assert(synligt.includes('data-styr-atgard="korigen"') && !/BYGGORDER|Lång instruktion|K3|försök/.test(synligt), 'inget tekniskt före Detaljer');
    assert(dolt.includes('Lång instruktion.') && dolt.includes('(K3)') && dolt.includes('2 försök'), 'hela texten ligger kvar under Detaljer');
    assert(!sektion(l.h(), 'styrUbudget').includes('Lång instruktion'), 'budgettabellen visar bara rubriken');
    await l.ctx.atgard(knapp('korigen', { task: T2 }));
    // Verkliga feltexter ur cloud/, växeln och databasen: rätt orsak, och okända fel gissas inte.
    for (const [fel, text] of [
      ['budget_spärr: uppdraget har förbrukat 9.5 av 10 kr; anropet skulle kosta upp till 2 kr', 'Uppdragets budget tog slut.'],
      ['växeln HTTP 402 budget_sparr: budget_spärr: gemensamt månadstak 500 kr', 'Månadens gemensamma budgetgräns är nådd.'],
      ['budget_spärr: Opus i skriva har dygnets tak 20 kr', 'En budgetgräns stoppade uppdraget.'],
      ['budget_spärr: rökprovets tak är 20 kr per natt', 'En budgetgräns stoppade uppdraget.'],
      ['budget_spärr: utredningens tak (261) är 5 kr', 'En budgetgräns stoppade uppdraget.'],
      ['budget_spärr: analysen av idén har kostat 5 av 5 kr i den här ronden', 'En budgetgräns stoppade uppdraget.'],
      ['budget_spärr: arbetsytan zeus har ingen budget (0 kr).', 'Arbetsytans budget räcker inte.'],
      ['budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr', 'Uppdragets budget tog slut.'],
      ['Bygget stoppades: orderns budget tog slut', 'Bygget nådde sin kostnadsgräns.'],
      ['Bygget stoppades: byggarens svar klipptes vid max_tokens 3 gånger', 'AI-svaret blev för långt och klipptes av.'],
      ['K1 stoppar leveransen. säkerhetsheaders', 'Produkten uppfyllde inte Zeus kvalitetskrav.'],
      ['Bygget stoppades: kravprov: orderns krav går inte igenom: K1', 'Det som byggdes klarade inte alla krav.'],
      ['Bygget stoppades: kravprov: byggaren ändrade låsta prov i tests/krav/', 'Byggaren ändrade prov som är låsta.'],
      ['Bygget stoppades: byggaren stoppade: ordern går inte att bygga: x', 'Byggaren kunde inte klara uppdraget som det är skrivet.'],
      ['Agenten blev inte godkänd i verifieringen: utredningen nämner CI är röd och budget_spärr', 'Resultatet klarade inte Zeus egen kontroll.'],
      ['växeln HTTP 400 ogiltigt_anrop: max_tokens 9000 är över klassens tak 8000', 'Uppdraget stannade av ett tekniskt fel.'],
      ['Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).', 'Zeus egen kontroll kunde inte köras, så resultatet är inte bedömt.'],
      ['Agenten avslutade med text i stället för att anropa ett verktyg. Sista svaret: CI är röd', 'Agenten svarade utan att spara något resultat.'],
      ['Bygget stoppades: byggaren stoppade: ordern går inte att bygga: K1 stoppar leveransen', 'Byggaren kunde inte klara uppdraget som det är skrivet.'],
      ['Server disconnected', 'Uppdraget stannade av ett tekniskt fel.'],
      [null, 'Uppdraget stannade av ett tekniskt fel.'],
    ]) assert.equal(l.ctx.stopp(fel), text, String(fel));
    for (const fel of ['gemensamt månadstak 500 kr', 'rökprovets tak är 20 kr per natt', 'utredningens tak (261) är 5 kr', 'analysen av idén har kostat 5 av 5 kr']) {
      assert(!l.ctx.egenBudget({ error: 'budget_spärr: ' + fel }, null), 'går inte att höja här: ' + fel);
      assert(l.ctx.igen('x', 'budget_spärr: ' + fel).includes('bara om den spärren'), fel);
    }
    assert(l.ctx.egenBudget({ error: 'budget_spärr: uppdraget har förbrukat 5 av 5 kr' }, null), 'uppdragets egen budget går att höja');
    const citat = 'Agenten blev inte godkänd i verifieringen: svaret nämner budget_spärr: uppdraget har förbrukat 5 av 5 kr';
    assert(!l.ctx.egenBudget({ error: citat }, null) && !l.ctx.igen('x', citat).includes('spärren'), 'ett citerat budgetfel ger inget budgetråd');
    assert.equal(l.ctx.titel('[TEXTLÄGE] [BYGGPLAN ' + P + '] [KLASS:skriva] Föreslå en byggplan för projektet "Alfa".'), 'Byggplan för Alfa');
    assert.equal(l.ctx.titel('[TEXTLÄGE] [ROLL:forslagspanel 88e3'), 'Granskning av produktförslaget', 'avklippt markör');
    assert(l.fragor.at(-1).startsWith('Kör igen: Del 11: Helhetsprov och testprotokoll?') && l.fragor.at(-1).length < 250, 'frågan efter Kör igen är kort');
  }
  assert(sektion(h, 'styrUbudget').includes('Marknadstest') && sektion(h, 'styrUbudget').includes('9,50 kr'), 'uppdragens budget mot förbrukning');

  // Förlopp, mål, plan, steg, krav, mandat och inställningar.
  const fl = sektion(h, 'styrForlopp');
  assert(fl.includes('Kräver åtgärd:') && fl.includes('Bygget misslyckades') && fl.includes('450 kr') && fl.includes('Trolig total') && !fl.includes('javascript:'), 'förloppet utan osäker länk');
  assert(fl.includes('value="Betalning"') && fl.includes('Bygg &lt;Stripe&gt;') && fl.includes('value="Blogg" checked'), 'scope: det som saknas och det som redan är utanför');
  assert(sektion(h, 'styrMal').includes('3 / 10 betalda köp') && sektion(h, 'styrMal').includes('verifierat via Stripe'), 'målet med mätvärde');
  const pl = sektion(h, 'styrPlan');
  assert(pl.includes('<b>Plan 2</b>') && pl.includes('Förslag, väntar på ditt ja') && pl.includes('href="#idag"') && pl.includes('Kassan först &lt;viktigt&gt;') && pl.includes('Kassan v1') && pl.includes('Tidigare versioner (1)'), 'byggplanen och ordrarna');
  const st = sektion(h, 'styrSteg');
  assert(st.includes('1 steg väntar på ditt godkännande') && st.includes('data-styr-atgard="godkann" data-steg="' + S1 + '" data-styr-projekt="' + P + '"') && st.includes('data-styr-atgard="period" data-steg="' + S4 + '" data-period="2"'), 'förslag och nästa period');
  assert(sektion(h, 'styrForlopp').includes('data-styr-form="hoj" data-styr-projekt="' + P + '"'), 'budgetformuläret bär projektet det ritades för');
  assert(st.includes('data-styr-atgard="godkann-alla" data-styr-projekt="' + P + '"'), 'Godkänn alla bär projektet');
  assert(st.includes('data-styr-form="verifiera" data-styr-steg="' + S2 + '"') && st.includes('data-styr-form="koppla" data-styr-steg="' + S3 + '"') && st.includes(T3) && !st.includes('value="' + T1 + '"'), 'verifiera och koppla ett projektuppdrag som inte misslyckats');
  assert(sektion(h, 'styrKrav').includes('Ett nyhetsbrev &lt;senare&gt;'), 'produktkraven escapas');
  const md = sektion(h, 'styrMandat');
  assert(md.includes('Publicera') && md.includes('Sälja och ta betalt') && md.includes('Inga köp på 60 dagar') && !md.includes('<form'), 'mandatet visas och kan inte ändras');
  const inst = sektion(h, 'styrInst');
  assert(inst.includes('granskning.bygge') && inst.includes('bygge.max_rattningar') && inst.includes('projekt.repo') && !inst.includes('nodstopp') && !inst.includes('vaxel.tak'), 'bara projektinställningarna, aldrig Zeus egna');
  assert(!/<form|<input|<select|<textarea/.test(inst), 'inställningarna är en läsvy');
  assert(!h.includes('Nödstopp') && !h.includes('Köragent'), 'ingen Zeus-hälsa i projektcellen');

  // ---- paus ----
  assert.equal(await s.ctx.atgard(knapp('paus', { pausa: 'false' })), false, 'ett aktivt projekt återstartas inte');
  assert.equal(await s.ctx.atgard(knapp('paus', { pausa: 'true' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projekt_pausa', { p_projekt: P, p_pausa: true }], 'paus med kontrollerade argument');
  assert(s.fragor.pop().includes('Pausa Alfa <bygge>?'), 'pausen bekräftades');
  s = setup(bas(), { version: false }); await s.ctx.vy(P);
  assert(s.h().includes('Paus och återstart är avstängda') && await s.ctx.atgard(knapp('paus', { pausa: 'true' })) === false && !s.anrop.length, 'ingen paus utan verifierad kontraktsversion');
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('paus', { pausa: 'true' })), false); assert.equal(s.anrop.length, 0, 'nej i bekräftelsen stoppar anropet');

  // Obekräftat svar låser vyn.
  s = setup(bas(), { rpcSvar: { zeus_projekt_pausa: { data: { project_id: Q, status: 'pausad' }, error: null } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('paus', { pausa: 'true' })), false, 'svar för fel projekt räknas inte');
  assert(s.ctx.lage().osaker && s.h().includes('kunde inte bekräftas') && s.h().includes('data-styr-atgard="kontrollerat"'), 'osäkert läge visas');
  assert.equal(await s.ctx.form(form('hoj', { belopp: '100', motivering: 'Bygg klart' }, { styrProjekt: P })), false);
  assert.equal(s.anrop.length, 1, 'ingen ny skrivning medan läget är oklart');
  await s.ctx.atgard(knapp('kontrollerat'));
  assert(!s.ctx.lage().osaker, 'låset släpps efter omläsning och ägarens intygande');

  // Databasens spärr visas och låser inte.
  s = setup(bas(), { rpcSvar: { zeus_projekt_hoj_budget: { data: null, error: { message: 'x zeus_spärr: bara ägaren höjer' } } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('hoj', { belopp: '100', motivering: 'Bygg klart' }, { styrProjekt: P })), false);
  assert(!s.ctx.lage().osaker && s.ctx.lage().meddelande === 'bara ägaren höjer', 'spärren visas som den är');

  // ---- höj budget, scope, mål, produktkrav ----
  s = setup(bas()); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('hoj', { belopp: '6000', motivering: 'För mycket' }, { styrProjekt: P })), false);
  assert.equal(await s.ctx.form(form('hoj', { belopp: '0', motivering: 'Noll' }, { styrProjekt: P })), false);
  assert.equal(s.anrop.length, 0, 'belopp utanför kontraktet skickas aldrig');
  assert.equal(await s.ctx.form(form('hoj', { belopp: '100', motivering: 'Bygg klart kassan' }, { styrProjekt: P })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projekt_hoj_budget', { p_projekt: P, p_belopp_sek: 100, p_motivering: 'Bygg klart kassan' }]);
  assert(s.fragor.pop().includes('Ny byggbudget blir 600 kr'), 'bekräftelsen visar den nya budgeten');
  assert.equal(await s.ctx.form(form('scope', { instruktion: '', _kryss: ['Betalning', 'Blogg'] })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projekt_satt_scope', { p_projekt: P, p_utanfor_scope: ['Betalning', 'Blogg'], p_instruktion: null }], 'scope med ikryssade komponenter');
  assert.equal(await s.ctx.form(form('mal', { kalla: 'besok', mal: '1 500' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projektmal_satt', { p_projekt: P, p_mal: 1500, p_enhet: 'besokare', p_kalla: 'besok' }], 'mål med rätt enhet för källan');
  assert.equal(await s.ctx.form(form('mal', { kalla: 'stripe', mal: '-1' })), false, 'mål måste vara större än 0');
  assert.equal(await s.ctx.atgard(knapp('malbort')), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projektmal_satt', { p_projekt: P, p_mal: null, p_enhet: null, p_kalla: null }], 'ta bort det mätbara målet');
  assert.equal(await s.ctx.form(form('krav', { bestallda: 'Kassan tar kort via Stripe\nKvitto skickas per mejl', acceptans: '', forslag: '', kalla: 'agaren' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projekt_satt_produktkrav', { p_projekt: P, p_bestallda: ['Kassan tar kort via Stripe', 'Kvitto skickas per mejl'], p_acceptans: [], p_forslag: [], p_kalla: 'agaren' }]);
  assert.equal(await s.ctx.form(form('krav', { bestallda: 'kort', acceptans: '', forslag: '', kalla: 'agaren' })), false, 'för korta krav skickas inte');

  // ---- Kör igen och uppdragets budget ----
  const fore = s.anrop.length;
  assert.equal(await s.ctx.atgard(knapp('korigen', { task: T1 })), false, 'ett budgetstoppat uppdrag körs inte igen utan höjd budget');
  assert.equal(await s.ctx.atgard(knapp('korigen', { task: T4 })), false, 'ett annat projekts uppdrag körs inte igen');
  assert.equal(await s.ctx.atgard(knapp('korigen', { task: T5 })), false, 'ett uppdrag utanför felkön körs inte igen');
  assert.equal(s.anrop.length, fore);
  assert.equal(await s.ctx.atgard(knapp('korigen', { task: T2 })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_felko_atgard', { p_task_id: T2, p_atgard: 'kor_igen' }], 'projektets uppdrag i arbetsytan projekt köas igen');
  assert.equal(await s.ctx.form(form('ubudget', { budget: '8' }, { styrTask: T1 })), false, 'den nya budgeten måste vara högre');
  assert.equal(await s.ctx.form(form('ubudget', { budget: '600' }, { styrTask: T1 })), false, 'högst 500 kr');
  assert.equal(await s.ctx.form(form('ubudget', { budget: '25' }, { styrTask: T2 })), false, 'bara ett budgetstoppat uppdrag får höjd budget här');
  assert.equal(await s.ctx.form(form('ubudget', { budget: '25' }, { styrTask: T1 })), true);
  const upd = s.uppdateringar.pop();
  assert(upd[0] === 'agent_tasks' && upd[1].budget_sek === 25 && upd[2].some((f) => f[1] === 'id' && f[2] === T1) && upd[2].some((f) => f[1] === 'status' && f[2] === 'failed'), 'budgeten höjs bara för det misslyckade uppdraget');
  assert.deepEqual(s.anrop.pop(), ['zeus_felko_atgard', { p_task_id: T1, p_atgard: 'kor_igen' }], 'och köas sedan igen');
  // Saknat produkt-repo stänger Kör igen.
  const utanRepo = bas(); utanRepo.zeus_projekt_forlopp[0].senaste_fel = 'ZEUS_PRODUKTER_REPO saknas'; utanRepo.zeus_projekt_infrastruktur = [];
  s = setup(utanRepo); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrFastnade').includes('produkt-repot saknas') && await s.ctx.atgard(knapp('korigen', { task: T2 })) === false && !s.anrop.length, 'Kör igen kräver produkt-repo');

  // ---- leveranssteg ----
  s = setup(bas()); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('godkann-alla', { styrProjekt: P })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_besluta', { p_steg: S1, p_lage: 'automatiskt', p_motivering: 'Tobias godkände Zeus förslag (Automatiskt) i Kommandobryggan.', p_version: 2 }], 'förslaget godkänns med Zeus motivering och stegets version');
  assert(s.fragor.pop().includes('• Steg 21: Automatiskt'), 'bekräftelsen listar stegen');
  assert.equal(await s.ctx.atgard(knapp('period', { steg: S4, period: '3' })), false, 'bara nästa period');
  assert.equal(await s.ctx.atgard(knapp('period', { steg: S4, period: '2' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_ny_period', { p_steg: S4, p_period: 2 }]);
  assert.equal(await s.ctx.form(form('verifiera', { ok: '1', hur: 'Kollade sidan' }, { styrSteg: S2, version: '2' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_verifiera', { p_steg: S2, p_ok: true, p_hur: 'Kollade sidan' }]);
  assert.equal(await s.ctx.form(form('verifiera', { ok: '1', hur: 'Kollade' }, { styrSteg: S1, version: '2' })), false, 'ett öppet steg utan kvitto verifieras inte');
  assert.equal(await s.ctx.form(form('koppla', { task: T1 }, { styrSteg: S3, version: '2' })), false, 'ett misslyckat uppdrag kopplas inte');
  assert.equal(await s.ctx.form(form('koppla', { task: T3 }, { styrSteg: S3, version: '2' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_koppla_uppdrag', { p_steg: S3, p_task: T3 }]);
  assert.equal(await s.ctx.form(form('kvittera', { min: '30', resultat: 'Klart', bevis: '' }, { styrSteg: S1, version: '2' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_kvittera', { p_steg: S1, p_faktisk_min: 30, p_resultat: 'Klart', p_bevis: null }]);
  assert.equal(await s.ctx.form(form('besluta', { lage: 'blockerat', motivering: 'Väntar på leverantören' }, { styrSteg: S1, version: '1' })), false, 'en gammal version av steget skickas inte');
  assert.equal(await s.ctx.form(form('besluta', { lage: 'blockerat', motivering: 'kort' }, { styrSteg: S1, version: '2' })), false, 'motiveringen prövas mot kontraktet');
  assert.equal(await s.ctx.form(form('besluta', { lage: 'blockerat', motivering: 'Väntar på leverantören' }, { styrSteg: S1, version: '2' })), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_leveranssteg_besluta', { p_steg: S1, p_lage: 'blockerat', p_motivering: 'Väntar på leverantören', p_version: 2 }]);
  assert.equal(await s.ctx.form(form('komplettera', { ansvarig: 'Tobias', instruktion: 'Ring kunden\nSkriv avtal', uppskattad_min: '45', aterkommande: 'veckovis', verifiering: 'Avtal finns', motivering: 'Det här görs för hand' }, { styrSteg: S3, version: '2' })), true);
  assert.deepEqual(s.anrop.pop()[1].p_detaljer, { ansvarig: 'Tobias', instruktion: ['Ring kunden', 'Skriv avtal'], uppskattad_min: 45, aterkommande: 'veckovis', verifiering: 'Avtal finns' }, 'kompletteringens underlag');
  // Ett svar för ett annat steg räknas inte.
  s = setup(bas(), { rpcSvar: { zeus_leveranssteg_ny_period: { data: { steg_id: S1, period: 2, status: 'oppen', ny: true }, error: null } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('period', { steg: S4, period: '2' })), false);
  assert(s.ctx.lage().osaker, 'svar för fel steg låser vyn');

  // ---- okänt är okänt ----
  s = setup(bas(), { felTabell: 'zeus_projekt_forlopp' }); await s.ctx.vy(P); h = s.h();
  assert(sektion(h, 'styrForlopp').includes('role="alert"') && sektion(h, 'styrForlopp').includes('okänt, inte tomt') && sektion(h, 'styrSteg').includes('Steg 21'), 'ett oläsbart förlopp är okänt; resten visas');
  assert(await s.ctx.form(form('hoj', { belopp: '100', motivering: 'Bygg klart' }, { styrProjekt: P })) === false && !s.anrop.length, 'ingen budgethöjning när förloppet är okänt');
  s = setup(bas(), { felTabell: 'agent_tasks' }); await s.ctx.vy(P); h = s.h();
  assert(sektion(h, 'styrFastnade').includes('role="alert"') && !sektion(h, 'styrFastnade').includes('Inga av projektets') && sektion(h, 'styrUbudget').includes('role="alert"'), 'oläsbara uppdrag gör felkön okänd, inte tom');
  s = setup(bas(), { felTabell: 'zeus_felko' }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrFastnade').includes('role="alert"'), 'en oläsbar felkö är okänd');
  s = setup(bas(), { planSvar: { ...plan(), ordrar: [{ id: 'x' }] } }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrPlan').includes('role="alert"') && !s.h().includes('Kassan v1'), 'en byggplan med oväntad form visas aldrig');
  s = setup({ ...bas(), zeus_projekt_mal: [{ ...bas().zeus_projekt_mal[0], mal: 0 }] }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrMal').includes('role="alert"'), 'ett mål som bryter exclusiveMinimum visas aldrig');
  s = setup({ ...bas(), zeus_leveranssteg_status: [{ steg_id: S1, project_id: P }] }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrSteg').includes('role="alert"'), 'ett steg som bryter kontraktet visas aldrig');
  s = setup(bas(), { felTabell: 'board_projects' }); await s.ctx.vy(P);
  assert(s.h().includes('Projektets läge är okänt') && !s.h().includes('id="styrForlopp"'), 'okänt projekt visar inga åtgärder');
  s = setup(bas()); await s.ctx.vy(U(99));
  assert(s.h().includes('finns inte i portföljen') && !s.h().includes('data-styr-form'), 'ett projekt som inte finns får inga åtgärder');

  // ---- källan ----
  const src = ['52a-styrning.js', '52b-styrning-vy.js', '52c-styrning-skriv.js'].map((f) => read('v3/src/js/' + f)).join('');
  assert.deepEqual([...src.matchAll(/\.update\(/g)].length, 1, 'den enda direkta tabellskrivningen är uppdragets budget');
  assert(/sb\.from\('agent_tasks'\)\.update\(\{budget_sek:ny\}\)\.eq\('id',id\)\.eq\('status','failed'\)/.test(src), 'med samma villkor som nuvarande sida');
  assert(!/\.insert\(|\.delete\(|\.upsert\(/.test(src), 'inga andra tabellskrivningar');
  const rpc = new Set([...src.matchAll(/'(zeus_[a-z_]+)'/g)].map((m) => m[1]).filter((n) => /pausa|satt|hoj|felko_atgard|leveranssteg_(besluta|kvittera|verifiera|ny_period|koppla)/.test(n)));
  assert.deepEqual([...rpc].sort(), ['zeus_felko_atgard', 'zeus_leveranssteg_besluta', 'zeus_leveranssteg_koppla_uppdrag', 'zeus_leveranssteg_kvittera', 'zeus_leveranssteg_ny_period', 'zeus_leveranssteg_verifiera', 'zeus_projekt_hoj_budget', 'zeus_projekt_pausa', 'zeus_projekt_satt_produktkrav', 'zeus_projekt_satt_scope', 'zeus_projektmal_satt'], 'samma RPC:er som nuvarande sida');
  assert(!/zeus_driftstatus|agent_workers|nodstopp'|zeus_moln_korningar/.test(src), 'projektnivån läser aldrig Zeus hälsa');
  assert(!/eq\('arbetsyta'/.test(src), 'felkön filtreras aldrig på arbetsyta');
  const paritet = JSON.parse(read('v3/PARITET.json')).rader;
  for (const id of ['uppdrag.budget', 'ideer.leveranssteg', 'projekt.paus', 'projekt.forlopp', 'projekt.hoj-budget', 'projekt.produktkrav', 'projekt.mandat', 'projekt.installningar', 'projekt.kor-igen', 'projekt.mal', 'projekt.byggplan'])
    assert.equal(paritet.find((r) => r.id === id).status, 'byggd', id + ' är byggd');

  // ---- mandattillägg (334, K3): knappen Lägg till mandat ----
  // bas(): basmandat publicera och sälja, ett tillägg med organiskt och annonsbudget 0 kr. mingle(): tomt basmandat
  // och inga tillägg, som Mingle efter importen.
  const mingle = () => { const d = bas(); d.zeus_projekt_drift[0].mandat = []; d.zeus_projektmandat_tillagg = []; return d; };
  const kryss = (k, kommentar = '', projekt = P) => form('tillagg', { kommentar, _kryss: k }, { styrProjekt: projekt });
  s = setup(bas()); await s.ctx.vy(P); h = s.h();
  let mt = sektion(h, 'styrTillagg');
  assert(s.fragorDb.find(([x]) => x === 'zeus_projektmandat_tillagg')[1].filter.some((f) => f[0] === 'eq' && f[1] === 'project_id' && f[2] === P), 'tilläggen läses bara för projektet');
  assert(mt.includes('Tillägg · 1') && mt.includes('Tidigare &lt;ja&gt;') && !mt.includes('Tidigare <ja>') && !mt.includes('Annat projekt'), 'projektets tillägg visas escapade');
  assert(/Gällande handlingar: .*Publicera.*Sälja och ta betalt.*Marknadsföra organiskt/.test(mt), 'gällande handlingar: basmandatet och tilläggen');
  assert.equal((mt.match(/redan givet/g) || []).length, 3, 'publicera, sälja och organiskt visas som redan givna');
  assert(mt.includes('basmandatet') && mt.includes('tillägg '), 'med varifrån de kom');
  assert(mt.includes('name="mandat" value="annonser" disabled') && mt.includes('Kräver annonsbudget i basmandatet') && mt.includes('annonsbudget är 0 kr'), 'annonser förklaras och går inte att kryssa utan annonsbudget');
  assert(mt.includes('Inga fler handlingar kan läggas till') && !mt.includes('data-styr-form="tillagg"'), 'utan något att välja finns ingen knapp');
  assert(sektion(h, 'styrMandat').includes('Basmandatet låstes') && !sektion(h, 'styrMandat').includes('<form'), 'basmandatet är fortfarande en läsvy');

  // Mingles läge: inget mandat, tre handlingar och annonser som kräver annonsbudget.
  let md2 = mingle();
  s = setup(md2, { rpcSvar: { zeus_projektmandat_tillagg_lagg: (a) => {
    md2.zeus_projektmandat_tillagg.unshift({ id: U(52), project_id: a.p_projekt, mandat: a.p_mandat, kommentar: a.p_kommentar, skapad_av: 'agaren', godkand_at: new Date().toISOString() });
    return { data: { id: U(52), project_id: a.p_projekt, mandat: a.p_mandat }, error: null };
  } } });
  await s.ctx.vy(P); h = s.h(); mt = sektion(h, 'styrTillagg');
  assert(mt.includes('data-styr-form="tillagg"') && mt.includes('<summary>Lägg till mandat</summary>') && mt.includes('>Lägg till mandat</button>'), 'knappen Lägg till mandat');
  for (const m of ['publicera', 'organiskt', 'salja']) assert(mt.includes('name="mandat" value="' + m + '">'), m + ' kan kryssas');
  assert(!/checked/.test(mt) && !mt.includes('redan givet'), 'inget är förvalt och inget är givet');
  assert(mt.includes('Gällande handlingar: <span class="dampad">inga') && mt.includes('Inga tillägg ännu'), 'Mingles mandat är tomt');
  assert(sektion(h, 'styrMandat').includes('Inget mandat registrerat'), 'utan tillägg och basmandat: inga externa handlingar');
  // Ett formulär som ritades för ett annat projekt skickas aldrig (byte av projekt medan vyn laddas).
  assert(mt.includes('data-styr-form="tillagg" data-styr-projekt="' + P + '"'), 'formuläret bär projektet det ritades för');
  assert.equal(await s.ctx.form(kryss(['publicera'], '', Q)), false);
  assert(!s.anrop.length && !s.fragor.length && s.ctx.lage().meddelande.includes('annat projekt'), 'fel projekt: inget anrop och ingen fråga');
  assert.equal(await s.ctx.form(form('tillagg', { kommentar: '', _kryss: ['publicera'] })), false);
  assert(!s.anrop.length && !s.fragor.length, 'formulär utan projekt: inget anrop');
  // Knappen kräver minst en vald handling, och bara de fyra.
  assert.equal(await s.ctx.form(kryss([])), false);
  assert(s.ctx.lage().meddelande === 'Välj minst en handling.' && !s.anrop.length && !s.fragor.length, 'utan vald handling: inget anrop och ingen fråga');
  assert.equal(await s.ctx.form(kryss(['publicera', 'utskick'])), false);
  assert(!s.anrop.length && s.ctx.lage().meddelande.includes('Bara publicera'), 'en okänd handling skickas aldrig');
  assert.equal(await s.ctx.form(kryss(['publicera'], 'x'.repeat(2001))), false);
  assert(!s.anrop.length && !s.fragor.length, 'en kommentar över 2000 tecken skickas inte');
  const lasningar = () => s.fragorDb.filter(([x]) => x === 'zeus_projektmandat_tillagg').length, lastFore = lasningar();
  assert.equal(await s.ctx.form(kryss(['salja', 'publicera', 'organiskt', 'publicera'], '  Tobias 17/11 (c) punkt 3  ')), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projektmandat_tillagg_lagg', { p_projekt: P, p_mandat: ['publicera', 'organiskt', 'salja'], p_kommentar: 'Tobias 17/11 (c) punkt 3' }], 'rätt RPC och args: fast ordning, inga dubbletter, trimmad kommentar');
  const fr = s.fragor.pop();
  assert(fr.includes('Ge Alfa <bygge> mandat att: Publicera, Marknadsföra organiskt, Sälja och ta betalt?') && fr.includes('kan inte ändras eller tas bort') && fr.includes('Kommentar: Tobias 17/11 (c) punkt 3'), 'bekräftelse före skrivningen');
  assert(lasningar() > lastFore && s.ctx.lage().meddelande === 'Mandatet är tillagt: Publicera, Marknadsföra organiskt, Sälja och ta betalt.', 'mandatet läses om efter lyckad skrivning');
  mt = sektion(s.h(), 'styrTillagg');
  assert(mt.includes('Tillägg · 1') && (mt.match(/redan givet/g) || []).length === 3 && mt.includes('Inga fler handlingar kan läggas till'), 'det omlästa mandatet visar de nya handlingarna som givna');
  assert(sektion(s.h(), 'styrMandat').includes('Handlingarna kommer från mandattilläggen nedan'), 'basmandatet hänvisar till tilläggen');
  // Utan kommentar skickas null; nej i bekräftelsen stoppar anropet.
  s = setup(mingle()); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(kryss(['organiskt'])), true);
  assert.deepEqual(s.anrop.pop(), ['zeus_projektmandat_tillagg_lagg', { p_projekt: P, p_mandat: ['organiskt'], p_kommentar: null }], 'utan kommentar skickas null');
  s = setup(mingle(), { confirmSvar: false }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(kryss(['publicera'])), false); assert.equal(s.anrop.length, 0, 'nej i bekräftelsen stoppar anropet');
  // Nekad skrivning: databasens spärr visas ordagrant och låser inte. Annonsbudgeten okänd: annonser kan kryssas och förklaras.
  const SPARR = 'annonser kräver att basmandatet har annonsbudget över 0 kr';
  const okandBudget = mingle(); delete okandBudget.zeus_projekt_drift[0].budget_annonser_sek;
  s = setup(okandBudget, { rpcSvar: { zeus_projektmandat_tillagg_lagg: { data: null, error: { message: 'P0001: zeus_spärr: ' + SPARR } } } }); await s.ctx.vy(P);
  mt = sektion(s.h(), 'styrTillagg');
  assert(mt.includes('name="mandat" value="annonser">') && mt.includes('Kräver annonsbudget i basmandatet') && mt.includes('databasen prövar den'), 'okänd annonsbudget: annonser kan kryssas och förklaras');
  assert.equal(await s.ctx.form(kryss(['annonser'])), false);
  assert(!s.ctx.lage().osaker && s.ctx.lage().meddelande === SPARR && s.h().includes(SPARR), 'spärren visas ordagrant');
  await s.ctx.form(kryss(['publicera']));
  assert.deepEqual(s.anrop.map((x) => x[0]), ['zeus_projektmandat_tillagg_lagg', 'zeus_projektmandat_tillagg_lagg'], 'en nekad skrivning låser inte vyn');
  // Annonsbudget i basmandatet: annonser kan väljas.
  const medAnnons = mingle(); medAnnons.zeus_projekt_drift[0].budget_annonser_sek = 300;
  s = setup(medAnnons); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrTillagg').includes('name="mandat" value="annonser">') && sektion(s.h(), 'styrTillagg').includes('annonsbudget är 300 kr'), 'annonser med annonsbudget');
  assert.equal(await s.ctx.form(kryss(['annonser'])), true);
  assert.deepEqual(s.anrop.pop()[1].p_mandat, ['annonser']);
  // Svar som inte kan bekräftas: fel project_id, fel handlingar eller fel form låser vyn.
  for (const [data, vad] of [[{ id: U(52), project_id: Q, mandat: ['publicera'] }, 'fel project_id'], [{ id: U(52), project_id: P, mandat: ['salja'] }, 'fel handlingar'], [{ project_id: P, mandat: ['publicera'] }, 'svar utan id']]) {
    s = setup(mingle(), { rpcSvar: { zeus_projektmandat_tillagg_lagg: { data, error: null } } }); await s.ctx.vy(P);
    assert.equal(await s.ctx.form(kryss(['publicera'])), false, vad + ' räknas inte');
    assert(s.ctx.lage().osaker && s.h().includes('kunde inte bekräftas') && s.h().includes('data-styr-atgard="kontrollerat"'), vad + ' låser vyn');
    assert.equal(await s.ctx.form(kryss(['organiskt'])), false); assert.equal(s.anrop.length, 1, vad + ': ingen ny skrivning medan läget är oklart');
  }
  // Okänt är okänt: ingen knapp och ingen skrivning.
  for (const fel of ['zeus_projektmandat_tillagg', 'zeus_projekt_drift']) {
    s = setup(mingle(), { felTabell: fel }); await s.ctx.vy(P); h = s.h();
    assert(sektion(h, 'styrTillagg').includes('role="alert"') && !h.includes('data-styr-form="tillagg"'), fel + ' oläsbar: tilläggen okända, ingen knapp');
    assert.equal(await s.ctx.form(kryss(['publicera'])), false); assert.equal(s.anrop.length, 0, fel + ' oläsbar: inget anrop');
  }
  assert(sektion(h, 'styrMandat').includes('role="alert"'), 'oläsbart basmandat visas som okänt');
  s = setup(mingle(), { felTabell: 'zeus_projektmandat_tillagg' }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrMandat').includes('Mandattilläggen är okända'), 'basmandatet säger inte att Zeus saknar handlingar när tilläggen är okända');
  const utanBas = mingle(); utanBas.zeus_projekt_drift = [];
  s = setup(utanBas); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrTillagg').includes('inget basmandat i drift') && !s.h().includes('data-styr-form="tillagg"'), 'utan basmandat ingen knapp');
  assert.equal(await s.ctx.form(kryss(['publicera'])), false); assert.equal(s.anrop.length, 0, 'utan basmandat inget anrop');
  const pausad = mingle(); pausad.board_projects[0].status = 'pausad';
  s = setup(pausad); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrTillagg').includes('Projektet är inte aktivt'), 'ett pausat projekt får inga handlingar förrän det återstartas');
  // Gemini på #904: ett svar som inte är listor, eller tillägg som saknas, ger okänt läge och ingen knapp, inte ett fel i vyn.
  s = setup(mingle()); await s.ctx.vy(P);
  const aktiv = { data: { status: 'aktiv' } }, driftRad = { project_id: P, mandat: [], budget_annonser_sek: 0 };
  for (const [d, vad] of [[{ drift: { data: { ...driftRad, mandat: null } }, tillagg: { data: [] }, projekt: aktiv }, 'basmandatet utan lista'],
    [{ drift: { data: driftRad }, tillagg: { data: null }, projekt: aktiv }, 'tilläggen utan lista'],
    [{ drift: { data: driftRad }, projekt: aktiv }, 'tilläggen saknas']]) {
    const html = s.ctx.tillaggHtml(d);
    assert(html.includes('role="alert"') && !html.includes('data-styr-form="tillagg"'), vad + ': okänt läge och ingen knapp');
  }
  for (const [andra, vad] of [[(d) => { const { tillagg, ...rest } = d; return rest; }, 'tilläggen saknas'], [(d) => ({ ...d, tillagg: { data: null } }), 'tilläggen utan lista']]) {
    s = setup(mingle()); await s.ctx.vy(P); s.ctx.data(andra);
    assert.equal(await s.ctx.form(kryss(['publicera'])), false, vad + ': inget tillägg skickas'); assert.equal(s.anrop.length, 0, vad + ': inget anrop');
  }
  // Qodo på #904: byter ägaren projekt medan skrivningen pågår läses det gamla projektet inte om i den nya vyn,
  // och beskedet skrivs inte i den nya vyns statusrad.
  {
    let slapp; const vantan = new Promise((r) => { slapp = r; });
    s = setup(mingle(), { rpcSvar: { zeus_projektmandat_tillagg_lagg: async (a) => { await vantan; return { data: { id: U(52), project_id: a.p_projekt, mandat: a.p_mandat }, error: null }; } } });
    s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    const skickat = s.ctx.form(kryss(['publicera']));
    s.ctx.rutt('projekt/styrning', Q); await s.ctx.vy(Q);
    const lasP = () => s.fragorDb.filter(([, q]) => q.filter.some((f) => f[0] === 'eq' && f[2] === P)).length, fore = lasP();
    slapp(); assert.equal(await skickat, true, 'tillägget för P är bekräftat');
    assert.equal(lasP(), fore, 'P läses inte om när Q visas');
    assert(!s.h().includes('data-styr-projekt="' + P + '"') && !s.h().includes('Mandatet är tillagt'), 'P:s formulär och besked hamnar inte i Q:s vy');
    // Samma projekt kvar: vyn läses om som förut.
    s = setup(mingle()); s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    const fore2 = s.fragorDb.length; assert.equal(await s.ctx.form(kryss(['publicera'])), true);
    assert(s.fragorDb.length > fore2 && s.h().includes('Mandatet är tillagt'), 'samma projekt: omläst och beskedet syns');
    // En annan vy när ett obekräftat svar kommer: vyn skrivs inte över, men låset gäller och syns i Styrning.
    let slapp2; const vantan2 = new Promise((r) => { slapp2 = r; });
    s = setup(mingle(), { rpcSvar: { zeus_projektmandat_tillagg_lagg: async () => { await vantan2; return { data: null, error: { message: 'nät' } }; } } });
    s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    const skickat2 = s.ctx.form(kryss(['publicera']));
    s.ctx.rutt('cockpit', P); s.nod('vy').innerHTML = 'COCKPIT';
    slapp2(); assert.equal(await skickat2, false);
    assert.equal(s.nod('vy').innerHTML, 'COCKPIT', 'en annan vy skrivs inte över');
    assert(s.ctx.lage().osaker, 'ett obekräftat svar låser ändå');
    s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    assert(s.h().includes('kunde inte bekräftas'), 'låset syns när Styrning visas igen');
  }
  // Qodo på #904: läsningen tar de senaste 100 tilläggen. Vid gränsen är handlingarna okända och ingen knapp visas.
  const manga = mingle(); manga.zeus_projektmandat_tillagg = Array.from({ length: 100 }, (_, i) => ({ id: U(1000 + i), project_id: P, mandat: ['organiskt'], kommentar: null, skapad_av: 'agaren', godkand_at: T }));
  s = setup(manga); await s.ctx.vy(P);
  assert(sektion(s.h(), 'styrTillagg').includes('role="alert"') && !s.h().includes('data-styr-form="tillagg"'), 'minst 100 tillägg: okänt och ingen knapp');
  assert.equal(await s.ctx.form(kryss(['publicera'])), false); assert.equal(s.anrop.length, 0, 'minst 100 tillägg: inget anrop');
  const nastan = mingle(); nastan.zeus_projektmandat_tillagg = manga.zeus_projektmandat_tillagg.slice(1);
  s = setup(nastan); await s.ctx.vy(P);
  assert(s.h().includes('data-styr-form="tillagg"'), '99 tillägg: knappen finns');
  // Källan: kontraktsfilerna, sites-access och ingen direkt läsning av basmandatets tabell.
  assert(src.includes('@contract("rpc/zeus_projektmandat_tillagg_lagg.args.schema.json")') && src.includes('@contract("rpc/zeus_projektmandat_tillagg_lagg.response.schema.json")') && src.includes('@contract("views/zeus_projektmandat_tillagg.row.schema.json")'), 'scheman är kontraktsfilerna');
  const access = JSON.parse(read('../contracts/sites-access.json'));
  assert.equal(access.rpc.zeus_projektmandat_tillagg_lagg, 'rpc/zeus_projektmandat_tillagg_lagg.args.schema.json', 'RPC:n finns i sites-access');
  assert(access.tables.includes('zeus_projektmandat_tillagg') && access.forbidden.includes('zeus_projektmandat') && !/'zeus_projektmandat'/.test(src), 'tilläggen läses; basmandatets tabell läses bara genom zeus_projekt_drift');
  assert(!/service_role|sb_secret_/.test(src), 'ingen serverroll eller hemlighet');
  assert.equal(paritet.find((r) => r.id === 'styr.mandat-tillagg')?.status, 'byggd', 'PARITET har knappen');

  // Uppföljning #904 L1–L3: samma projektvakt i budgethöjning och Godkänn förslag; omritning efter projektbyte.
  {
    s = setup(bas()); s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    assert.equal(await s.ctx.form(form('hoj', { belopp: '100', motivering: 'Bygg klart' }, { styrProjekt: Q })), false, 'budgetformulär från annat projekt skickas inte');
    assert.equal(s.anrop.length, 0);
    assert(s.ctx.lage().meddelande.includes('annat projekt'), 'budget: besked om fel projekt');
    assert.equal(await s.ctx.atgard(knapp('godkann', { steg: S1, styrProjekt: Q })), false, 'Godkänn-förslag från annat projekt skickas inte');
    assert.equal(await s.ctx.atgard(knapp('godkann-alla', { styrProjekt: Q })), false, 'Godkänn alla från annat projekt skickas inte');
    assert.equal(s.anrop.length, 0);
    assert(s.ctx.lage().meddelande.includes('annat projekt'), 'förslag: besked om fel projekt');
    assert.equal(await s.ctx.form(form('hoj', { belopp: '50', motivering: 'Rätt projekt' }, { styrProjekt: P })), true, 'rätt projekts budgetformulär går igenom');
    assert.deepEqual(s.anrop.pop(), ['zeus_projekt_hoj_budget', { p_projekt: P, p_belopp_sek: 50, p_motivering: 'Rätt projekt' }]);
    assert.equal(await s.ctx.atgard(knapp('godkann', { steg: S1, styrProjekt: P })), true, 'rätt projekts Godkänn-förslag går igenom');
    assert.equal(s.anrop.pop()[0], 'zeus_leveranssteg_besluta');
    // Omritning efter projektbyte: P:s knappar försvinner, och när P visas igen bär de P.
    s = setup(bas()); s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    assert(s.h().includes('data-styr-form="hoj" data-styr-projekt="' + P + '"') && s.h().includes('data-styr-atgard="godkann-alla" data-styr-projekt="' + P + '"'), 'P:s vy bär P');
    s.ctx.rutt('projekt/styrning', Q); await s.ctx.vy(Q);
    assert(!s.h().includes('data-styr-projekt="' + P + '"'), 'efter projektbyte ritas inte P:s budget- eller förslagsknapp');
    s.ctx.rutt('projekt/styrning', P); await s.ctx.vy(P);
    assert(s.h().includes('data-styr-form="hoj" data-styr-projekt="' + P + '"') && s.h().includes('data-styr-atgard="godkann" data-steg="' + S1 + '" data-styr-projekt="' + P + '"'), 'tillbaka till P: formulär och knappar bär P igen');
  }
  {
    const grund = plan();
    const order = grund.ordrar[0];
    const prov = [
      { ...order, status: 'stoppad' },
      { ...order, id: U(61), forsok: 1, status: 'godkand' },
      { ...order, id: U(62), plan_id: U(31), status: 'godkand' },
      { ...order, id: U(63), plan_id: U(31), del_nr: 2, status: 'underkand' },
      { ...order, id: U(64), plan_id: U(31), del_nr: 3, status: 'byggs' },
    ];
    async function lasMatt(ordrar) {
      const sida = setup(bas(), { planSvar: { ...grund, ordrar } });
      await sida.ctx.vy(P);
      return sektion(sida.h(), 'styrPlan');
    }
    const matt = await lasMatt(prov);
    assert(matt.includes('20 %') && matt.includes('Godkända direkt: 1 av 5 orderförsök'), 'ett senare godkännande räknas inte som första försök');
    assert(matt.includes('godkända 1, underkända 1, stoppade 1, pågående 1. Omförsök: 1'), 'samma delnummer i två planer och alla första utfall särredovisas');
    assert((await lasMatt([])).includes('Okänt. Projektet har inga byggorder'), 'tom historik saknar nämnare');
    assert((await lasMatt([prov[4]])).includes('Okänt tills ett första försök'), 'ett påbörjat försök har ännu inget utfall');
    assert((await lasMatt([prov[1]])).includes('Första försöket saknas'), 'föräldralöst omförsök kan inte bli ett utfall');
    assert((await lasMatt([prov[0], prov[0]])).includes('Orderhistoriken är inkonsekvent'), 'en dublett kan inte sänka andelen');
  }
  // 418: spärrad plan. Blandad historik (spärrad + nytt förslag) avvisas inte; förslaget visas, den spärrade utan knapp.
  {
    const sparrad = { ...plan().planer[1], id: U(33), version: 1, status: 'sparrad', motivering: 'Spärrade planen' };
    let sida = setup(bas(), { planSvar: { ...plan(), planer: [plan().planer[0], sparrad], ordrar: [{ ...plan().ordrar[0], plan_id: U(33), status: 'planerad' }] } });
    await sida.ctx.vy(P); let pl = sektion(sida.h(), 'styrPlan');
    assert(!pl.includes('role="alert"') && pl.includes('<b>Plan 2</b>') && pl.includes('Förslag, väntar på ditt ja') && pl.includes('Tidigare versioner (1)') && pl.includes('Version 1 · Spärrad av ägaren, bygger inget'), 'spärrad plan + nytt förslag: historiken läses och förslaget visas');
    assert(!/<button|data-styr-form/.test(pl), 'ingen handlingsknapp i byggplanen');
    // Bara den spärrade planen: den visas som spärrad, utan ja-hänvisning och utan knapp.
    sida = setup(bas(), { planSvar: { ...plan(), planer: [sparrad], ordrar: [] } });
    await sida.ctx.vy(P); pl = sektion(sida.h(), 'styrPlan');
    assert(!pl.includes('role="alert"') && pl.includes('Spärrad av ägaren, bygger inget') && pl.includes('class="chip fel"') && !pl.includes('href="#idag"') && !/<button|data-styr-form/.test(pl), 'ensam spärrad plan visas utan handling');
    // Okänd planstatus avvisas som förut.
    sida = setup(bas(), { planSvar: { ...plan(), planer: [{ ...sparrad, status: 'pausad' }], ordrar: [] } });
    await sida.ctx.vy(P);
    assert(sektion(sida.h(), 'styrPlan').includes('role="alert"') && !sida.h().includes('Spärrade planen'), 'okänd planstatus visas aldrig');
  }
  // 466 K1: Mål och mätkontrakt. Förifyllda förslag, inget sparas utan tryck och bekräftelse, void-svar räknas,
  // databasens nej (466:) visas utan att låsa vyn, och argumenten följer kontraktet.
  {
    const PUNKTER = ['besok', 'start', 'anmalan', 'konto', 'aktiv', 'utm', 'kalla'];
    const intakt = () => { const d = bas(); d.board_projects[0].projektklass = 'intakt'; return d; };
    const mm = (falt, projekt = P) => form('matmal', falt, { styrProjekt: projekt });
    const fyllt = (x = {}) => ({ modell: 'abonnemang', matt: '  Avstämda köp  ', mal: 'Ett köp i testläge', ...Object.fromEntries(PUNKTER.map((k) => ['k_' + k, ' Punkt ' + k + ' '])), ...x });
    let sida = setup(intakt(), { rpcSvar: { zeus_matmal_466: { data: null, error: null } } });
    await sida.ctx.vy(P);
    let mk = sektion(sida.h(), 'styrMatmal');
    assert(mk.includes('<h2>Mål och mätkontrakt</h2>') && mk.includes('data-styr-form="matmal" data-styr-projekt="' + P + '"'), 'rutan finns och bär projektet');
    assert(mk.includes('<option value="abonnemang" selected>') && mk.includes('Projektet är ett intäktsprojekt'), 'intäktsprojekt: abonnemang föreslås');
    for (const k of PUNKTER) assert(new RegExp('name="k_' + k + '" maxlength="300" rows="2">[^<]+</textarea>').test(mk), k + ' är förifylld');
    assert(mk.includes('value="Avstämda köp i Stripe"') && mk.includes('value="Ett köp går igenom i Stripes testläge"'), 'mått och mål är förifyllda');
    assert(!sida.anrop.some((x) => x[0] === 'zeus_matmal_466'), 'inget sparas när rutan visas');
    // Formulär för ett annat projekt, tomma fält och okänd modell skickas aldrig.
    assert.equal(await sida.ctx.form(mm(fyllt(), Q)), false);
    assert(!sida.anrop.length && !sida.fragor.length && sida.ctx.lage().meddelande.includes('annat projekt'), 'fel projekt: inget anrop');
    assert.equal(await sida.ctx.form(mm(fyllt({ k_utm: '   ', k_kalla: '' }))), false);
    assert(!sida.anrop.length && !sida.fragor.length && sida.ctx.lage().meddelande === 'Fyll i alla mätpunkter. Tomma: Kampanjmärkning (utm), Källa.', 'tomma mätpunkter: inget anrop, namnges');
    assert.equal(await sida.ctx.form(mm(fyllt({ modell: 'gratis' }))), false);
    assert(!sida.anrop.length && sida.ctx.lage().meddelande === 'Välj hur projektet tar betalt.', 'okänd modell skickas inte');
    assert.equal(await sida.ctx.form(mm(fyllt({ mal: 'x'.repeat(201) }))), false);
    assert(!sida.anrop.length && !sida.fragor.length, 'för långt mål skickas inte');
    // Nej i bekräftelsen stoppar anropet.
    let nej = setup(intakt(), { confirmSvar: false }); await nej.ctx.vy(P);
    assert.equal(await nej.ctx.form(mm(fyllt())), false); assert.equal(nej.anrop.length, 0, 'nej i bekräftelsen stoppar anropet');
    // Lyckad skrivning: trimmade argument, bekräftelse med klartext, void-svar räknas och vyn läses om.
    assert.equal(await sida.ctx.form(mm(fyllt())), true);
    assert.deepEqual(sida.anrop.pop(), ['zeus_matmal_466', { p_projekt: P, p_modell: 'abonnemang', p_matt: 'Avstämda köp', p_mal: 'Ett köp i testläge', p_kontrakt: Object.fromEntries(PUNKTER.map((k) => [k, 'Punkt ' + k])) }], 'rätt RPC och trimmade args');
    const fr = sida.fragor.pop();
    assert(fr.includes('Spara mål och mätkontrakt för Alfa <bygge>?') && fr.includes('Abonnemang (återkommande betalning)') && fr.includes('skrivs över') && fr.includes('Inga spärrar eller budgetar ändras'), 'bekräftelse i klartext');
    assert(sida.ctx.lage().meddelande === 'Mål och mätkontrakt är sparade för Alfa <bygge>.' && !sida.ctx.lage().osaker, 'void-svaret räknas som klart');
    // Ett oväntat svar (data i stället för void) låser vyn som andra obekräftade svar.
    let konst = setup(intakt(), { rpcSvar: { zeus_matmal_466: { data: { ok: true }, error: null } } }); await konst.ctx.vy(P);
    assert.equal(await konst.ctx.form(mm(fyllt())), false);
    assert(konst.ctx.lage().osaker, 'ett oväntat svar låser nya försök');
    // Prov-projekt: bara prov_saljs_ej föreslås, och databasens nej visas ordagrant utan att låsa.
    const provData = bas(); provData.board_projects[0].projektklass = 'prov';
    let prov = setup(provData, { rpcSvar: { zeus_matmal_466: { data: null, error: { message: '466: fel modell eller ofullständigt mål och mätkontrakt' } } } });
    await prov.ctx.vy(P); mk = sektion(prov.h(), 'styrMatmal');
    assert(mk.includes('<option value="prov_saljs_ej" selected>') && mk.includes('inte ett intäktsprojekt ännu'), 'prov-projekt: Prov, säljs inte föreslås och förklaras');
    assert.equal(await prov.ctx.form(mm(fyllt())), false);
    assert(prov.ctx.lage().meddelande === 'Databasen nekade: fel modell eller ofullständigt mål och mätkontrakt' && !prov.ctx.lage().osaker, 'databasens nej visas och låser inte');
    // Okänd klass: databasen får pröva modellen, och texten säger att klassen är okänd.
    let okand = setup(bas()); await okand.ctx.vy(P);
    assert(sektion(okand.h(), 'styrMatmal').includes('Projektets klass är okänd'), 'okänd klass sägs ut');
    // Kontraktet: Sites får anropa funktionen, och argumenten är de fem som 466 tar.
    const access = JSON.parse(read('../contracts/sites-access.json'));
    assert.equal(access.rpc.zeus_matmal_466, 'rpc/zeus_matmal_466.args.schema.json', 'zeus_matmal_466 står i sites-access');
    assert.deepEqual(Object.keys(JSON.parse(read('../contracts/rpc/zeus_matmal_466.args.schema.json')).properties.p_kontrakt.properties), PUNKTER, 'mätkontraktets sju nycklar');
  }
  await require('./test-v3-plan-sparr.cjs');
  require('./test-v3-planbild.cjs');
  console.log('test-v3-styrning: ok');
})().catch((e) => { console.error(e); process.exit(1); });
