// Kommandobryggan v3 skiva 2c: Zeus · systemet → Utveckling av Zeus.
// Bygglogg och arbetsläge, förslag och rådet, Zeus egna uppdrag, Utveckla Zeus, AI-arbete och systemhälsa ritas
// ur sina källor. En källa som inte kan läsas eller bryter kontraktet visas som okänd, aldrig som tom; bara Zeus
// egna rader visas (inga projektbeslut, ingen projektfelkö, inga uppdrag utanför Zeus arbetsyta); varje skrivning
// går bara ut efter bekräftelse, med kontrollerade argument och för en rad som visas, och räknas klar först när
// svaret följer kontraktet. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const SHA = 'a'.repeat(64);
const nu = new Date(), T = new Date(nu.getTime() - 36e5).toISOString(), GAMMAL = '2026-01-01T10:00:00+00:00';
const ZWS = U(100), PWS = U(101);
const status = {
  version: 1, genererad_at: T, granser: { version: 1, puls_s: 120, rapport_min: 15, commit_olika_min: 15, migrationer_h: 24, korning_d: 7, deployment_d: 7, sjalvtester_h: 36 },
  sammanfattning: { konfigurerad: 0, ok: 5, inaktuell: 1, fel: 0, saknas: 0 },
  delar: ['worker', 'commit', 'migrationer', 'verifierad_korning', 'deployment', 'sjalvtester'].map((del) => ({ del, lage: del === 'deployment' ? 'inaktuell' : 'ok', varde: {}, detalj: 'Prov ' + del, kalla: 'prov', kontrollerad_at: T })),
};
const ui = {
  contract_version: 2, write_only: true,
  providers: [{ id: 'anthropic', name: 'Anthropic', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: true }],
  workspaces: [{ id: ZWS, name: 'zeus', mandate: 'autonom', monthly_budget_sek: 2500, allowed_providers: ['anthropic'], vaxel_on: true }],
  keys: [{ id: U(90), workspace_id: ZWS, provider: 'anthropic', label: 'Zeus', last4: 'abcd', status: 'working', checked_at: T, rotate_due: false }],
  audit: [],
};
const al = (o) => ({ nyckel: 'k' + o.ordning, typ: 'pr', omrade: 'Kommandobryggan', vantar_pa: null, nasta: null, pr: null, pr_lage: null, ci: null, head_sha: null, lank: null, kalla: 'github', andrad_at: null, synkad_at: T, ...o });
const bas = () => ({
  board_projects: [{id:U(51),slug:'project-zeus'}],
  zeus_arbetslage: [
    al({ ordning: 1, lage: 'pagar', sak: 'Skiva <b>2c</b>', ansvarig: 'claude', pr: 401, pr_lage: 'oppen', ci: 'gron', lank: 'https://github.com/Carneteg/Project-Zeus/pull/401' }),
    al({ ordning: 2, lage: 'klar', sak: 'Skiva 2b', ansvarig: 'claude', pr: 399, pr_lage: 'mergad', lank: 'javascript:alert(1)', andrad_at: T }),
    al({ ordning: 3, typ: 'steg', lage: 'ej_paborjad', sak: 'Skiva 3', ansvarig: 'codex' }),
    al({ ordning: 4, lage: 'pagar', sak: 'Merga 402', ansvarig: 'claude', pr: 402 }),
  ],
  zeus_beslutsko: [
    {kalla:'agarbeslut',id:U(1),niva:'zeus',project_id:null,projekt:null,rubrik:'Merga 402',beskrivning:'Förklaring av beslutet',prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:T,svar:'zeus_agarbeslut_svara'},
    {kalla:'agarbeslut',id:U(2),niva:'zeus',project_id:null,projekt:null,rubrik:'Kör migration 199',beskrivning:'Förklaring av beslutet',prioritet:'normal',forfaller_at:null,belopp_sek:null,skapad_at:T,svar:'zeus_agarbeslut_svara'},
  ],
  zeus_agarbeslut: [
    { id: U(1), typ: 'merge_pr', rubrik: 'Merga 402', forklaring: 'Förklaring av beslutet', vid_ja: 'mergas', vid_nej: 'stängs', rekommendation:'Granska exakt version',risk:'Ändrad kod',alternativ:[{id:'ja',text:'Ja'},'Nej'],bunt:null, pr_nummer: 402, status: 'vantar', fragat_av: 'claude', skapad_at: T, project_id: null },
    { id: U(2), typ: 'drift_migration', rubrik: 'Kör migration 199', forklaring: 'Förklaring av beslutet', vid_ja: 'körs', vid_nej: 'väntar', status: 'vantar', fragat_av: 'claude', skapad_at: T, project_id: null },
    { id: U(3), typ: 'ovrigt', rubrik: 'Projektets hemliga beslut', forklaring: 'Förklaring av beslutet', vid_ja: 'a', vid_nej: 'b', status: 'vantar', fragat_av: 'zeus', skapad_at: T, project_id: U(50) },
  ],
  zeus_bestallning_status: [
    { bestallning_id: U(10), titel: 'Ny rapportvy', status: 'vantar_godkannande', ronder_max: 3, ronder: 1, bedomning_id: U(11), utlatande_version: 2, utlatande_kod: 'ÄNDRA', sakerhet: 'medel', sha: SHA, godkannande_id: null, godkannande_status: null, budget_sek: 12, bygguppdrag: 0, forbrukat_sek: 3.5, oppna_eskaleringar: 0, created_at: T, updated_at: T },
    { bestallning_id: U(12), titel: 'Godkänt bygge', status: 'godkand', ronder_max: 3, ronder: 2, bedomning_id: U(13), utlatande_version: 1, utlatande_kod: 'KÖR', sakerhet: 'hög', sha: SHA, godkannande_id: U(14), godkannande_status: 'giltig', budget_sek: 20, bygguppdrag: 0, forbrukat_sek: 1, oppna_eskaleringar: 0, created_at: T, updated_at: T },
    { bestallning_id: U(15), titel: 'Levererat', status: 'levererad', ronder_max: 3, ronder: 3, bygguppdrag: 1, forbrukat_sek: '9.75', oppna_eskaleringar: 0, commit_sha: 'abc123', tester_ok: true, branch: 'main', created_at: GAMMAL, updated_at: T },
    { bestallning_id: U(16), titel: 'Stoppad sak', status: 'stoppad', ronder_max: 3, ronder: 1, bygguppdrag: 0, forbrukat_sek: 0, oppna_eskaleringar: 0, created_at: T, updated_at: T },
  ],
  zeus_eskaleringar_oppna: [{ eskalering_id: U(20), bestallning_id: U(10), titel: 'Ny rapportvy', kod: 'budget_slut', fraga: 'Budgeten tog slut. Fortsätt?', task_id: null, created_at: T }],
  zeus_bygg_status: [{ bedomning_id: U(11), rad_id: U(21), version: 2, fraga: 'x', utlatande_kod: 'ÄNDRA', sakerhet: 'medel', utlatande: 'Rådet vill <i>ändra</i>', sha: SHA, created_at: T, uppdrag: 0, forbrukat_sek: 3.5 }],
  zeus_bygguppdrag: [
    { id: U(22), byggare: 'claude-code', titel: 'Förbättra loggen', status: 'skapad', github_nummer: 77, github_url: 'https://github.com/Carneteg/Project-Zeus/issues/77', fel: null, created_at: T, updated_at: T },
    { id: U(23), byggare: 'chatgpt', titel: 'Trasigt ärende', status: 'fel', github_nummer: null, github_url: 'https://evil.example/issues/1', fel: 'GitHub svarade 500', created_at: T },
  ],
  zeus_felko: [
    { id: U(24), arbetsyta: 'zeus', kalla: 'schema', schedule_id: null, mal: 'Nattlig rapport', forsok: 3, felko_orsak: 'timeout', senaste_fel: null, cost_sek: 1, created_at: T, felko_at: T },
    { id: U(25), arbetsyta: 'projekt', kalla: 'bygge', schedule_id: null, mal: 'Projektets fastnade bygge', forsok: 1, felko_orsak: 'granskning', senaste_fel: null, cost_sek: null, created_at: T, felko_at: T },
  ],
  zeus_rad_status: [{ id: U(26), arbetsyta: 'zeus', fraga: 'Ska vi bygga rapportvyn?', skills: ['ux'], mapp: 'docs/rad/2026-11-01-00000000', created_at: T, experter: [], domare_uppdrag: null, domare_status: 'completed', utlatande: 'KÖR med ändringar', utlatande_fil: 'docs/rad/x.md', status: 'klar' }],
  zeus_rad_katalog: [
    { id: 'ux', namn: 'UX-granskning', roll: 'expert', beskrivning: 'Prövar flödet', aktiv: true, tillatna_arbetsytor: ['zeus'] },
    { id: 'pausad', namn: 'Pausad skill', roll: 'expert', beskrivning: 'x', aktiv: false, tillatna_arbetsytor: ['zeus'] },
    { id: 'domaren', namn: 'Domaren', roll: 'domare', beskrivning: 'x', aktiv: true, tillatna_arbetsytor: ['zeus'] },
  ],
  agent_tasks: [
    { id: U(30), goal: 'Skriv veckorapporten', status: 'running', cost_sek: 0.4, created_at: T, result: null, error: null, i_felko: false, workspace_id: ZWS },
    { id: U(31), goal: 'Klar uppgift', status: 'completed', cost_sek: 1.2, created_at: T, result: 'Klart <script>', error: null, i_felko: false, workspace_id: ZWS },
    { id: U(32), goal: 'Projektets uppdrag', status: 'running', cost_sek: 9, created_at: T, result: null, error: null, i_felko: false, workspace_id: PWS },
    { id: U(34), goal: 'Underkänt bygge', status: 'completed', cost_sek: 2, created_at: T, result: 'x', error: null, i_felko: false, workspace_id: ZWS },
    { id: U(35), goal: 'Obedömd analys', status: 'completed', cost_sek: 1, created_at: T, result: 'x', error: null, i_felko: false, workspace_id: ZWS },
  ],
  // 292: avslutat är inte godkänt. U(35) saknar rad med flit: utan omdöme, aldrig godkänt.
  zeus_uppdrag_utfall: [
    { task_id: U(31), workspace_id: ZWS, projekt_typ: 'bygg', completed_at: T, utfall: 'godkand', kalla: 'byggorder' },
    { task_id: U(34), workspace_id: ZWS, projekt_typ: 'bygg', completed_at: T, utfall: 'underkand', kalla: 'byggorder' },
    { task_id: U(36), workspace_id: PWS, projekt_typ: 'bygg', completed_at: T, utfall: 'godkand', kalla: 'byggorder' },
  ],
  zeus_selftest_logg: [{ id: U(33), kord_at: T, funktion: 'zeus_selftest_a', ok: 4, totalt: 4, fel: [] }],
  zeus_cell_ekonomi: [
    { niva: 'zeus', project_id: null, namn: 'Zeus', budget_sek: 1500, forbrukat_manad_sek: 15.63, github_manad_sek: 0.96, forbrukat_totalt_sek: 506.28, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -506.28, manad_start: T },
    { niva: 'projekt', project_id: U(50), namn: 'Hemligt projekt', budget_sek: 230, forbrukat_manad_sek: 115.67, github_manad_sek: 0, forbrukat_totalt_sek: 115.67, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -115.67, manad_start: T },
  ],
  zeus_workspaces: [{ id: ZWS }],
});

function setup(data, { confirmSvar = true, felTabell = null, ignoreraFilter = false, rpcSvar = {}, rpcFel = new Set() } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, open: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], skriv: null };
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; },
      is(c, v) { q.filter.push(['is', c, v]); return k; },
      in(c, v) { q.filter.push(['in', c, v]); return k; },
      update(p) { q.skriv = p; return k; },
      maybeSingle() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); },
      then(f, r) {
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => ignoreraFilter || q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'is' ? (x[c] ?? null) === v : x[c] === v);
        let rader = (data[tabell] || []).filter(passar);
        if (q.skriv) { anrop.push(['update', tabell, q.skriv, q.filter]); rader = rader.map((x) => ({ ...x, ...q.skriv })); }
        return Promise.resolve({ data: rader, error: null }).then(f, r);
      },
    };
    return k;
  };
  const standard = {
    zeus_agarlage: require('./fixtur-agarlage.cjs')({ felko: 9, felkoZeus: 7 }), // 420: källan för felköns antal
    zeus_contract_version: { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 }, zeus_key_ui_state: ui, zeus_driftstatus: status,
    zeus_bestallning_skapa: { bestallning_id: U(40), rad_id: U(41), mapp: 'docs/rad/x', experter: 1, status: 'utvardering' },
    zeus_bygg_godkann: { id: U(42), status: 'giltig', utlatande_kod: 'ÄNDRA' },
    zeus_bygg_starta: { task_id: U(43), budget_sek: 15, kvar_sek: 15 },
    zeus_bygg_aterkalla: { id: U(14), status: 'aterkallad' },
    zeus_bestallning_stoppa: { bestallning_id: U(10), status: 'stoppad', avbrutna_uppdrag: 1 },
    zeus_bestallning_andra: { bestallning_id: U(10), status: 'utvardering', rond: 2 },
    zeus_eskalering_svara: { eskalering_id: U(20), svar: 'fortsatt', status: 'utvardering' },
    zeus_bygguppdrag_skapa: { id: U(44), status: 'skapad', github_nummer: 78, github_url: 'https://github.com/Carneteg/Project-Zeus/issues/78' },
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => { anrop.push(['rpc', n, a]); if (rpcFel.has(n)) return { data: null, error: { message: 'nej' } }; return { data: Object.hasOwn(rpcSvar, n) ? rpcSvar[n] : standard[n] ?? null, error: null }; },
  };
  let uuid = 0;
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(200 + uuid++) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyZeusUtveckling;this.skickaForslag=skickaForslag;this.utvFormular=utvFormular;this.utvAtgard=utvAtgard;this.skapaBygguppdrag=skapaBygguppdrag;this.avbryt=avbrytZeusUppdrag;this.BYGGDA=BYGGDA;this.lasCeller=lasCeller;this.cellBudgetText=cellBudgetText;this.ckArSjalv=ckArSjalv;', ctx);
  const rpc = (n) => anrop.filter((a) => a[0] === 'rpc' && a[1] === n).map((a) => a[2]);
  return { ctx, nod, anrop, fragor, rpc, h: () => nbsp(s_vy(nod)) };
}
const s_vy = (nod) => nod('vy').innerHTML;
const form = (typ, dataset, varden) => ({ dataset: { utvForm: typ, ...dataset }, querySelector: (sel) => { const m = /name="(\w+)"/.exec(sel); return m && Object.hasOwn(varden, m[1]) ? { value: varden[m[1]] } : null; } });

(async () => {
  let s = setup(bas());
  assert.equal(typeof s.ctx.BYGGDA['zeus/utveckling'], 'function', 'vyn är registrerad');
  await s.ctx.vy();
  let h = s.h();

  // Bygglogg och arbetsläge.
  assert(h.includes('id="bygglogg"') && h.includes('Skiva &lt;b&gt;2c&lt;/b&gt;') && !h.includes('Skiva <b>2c</b>'), 'arbetsläget visas och texten escapas');
  assert(h.includes('href="https://github.com/Carneteg/Project-Zeus/pull/401"') && !h.includes('javascript:alert'), 'bara github-länkar visas');
  assert(h.includes('Väntar på dig · 2') && h.includes('Kör migration 199') && h.includes('Merga 402'), 'Zeus ägarbeslut ligger ovanpå arbetsläget');
  assert(!h.includes('Projektets hemliga beslut'), 'projektets ägarbeslut visas aldrig');
  assert(h.includes('Nattlig rapport') && !h.includes('Projektets fastnade bygge'), 'bara Zeus felkö');
  assert(h.includes('Levererat senaste 7 dagarna · 2'), 'levererat räknar arbetsläge och byggkedja med leveranstid');
  assert(h.includes('Backlogg · 4') && h.includes('Skiva 3'), 'backloggen visas');

  // Rådet.
  assert(h.includes('Ny rapportvy') && h.includes('data-utv-form="godkann"') && h.includes('data-utv-form="starta"') && h.includes('data-utv-atgard="aterkalla"'), 'beställningar med sina åtgärder');
  const radet = h.slice(h.indexOf('id="radet"'), h.indexOf('id="zeusUppdrag"'));
  assert(!radet.includes('Stoppad sak') && h.includes('Stoppad sak'), 'stoppade beställningar visas bara som blockerade i byggloggen');
  assert(h.includes('Budgeten tog slut') && h.includes('data-utv-atgard="fortsatt"'), 'eskaleringar visas');
  assert(h.includes('Rådet vill &lt;i&gt;ändra&lt;/i&gt;') && h.includes('KÖR med ändringar'), 'frysta versioner och utlåtanden escapas');
  assert(h.includes('value="ux"') && /value="pausad" disabled/.test(h), 'bara tillgängliga expertskills kan väljas');

  // Zeus egna uppdrag: bara Zeus arbetsyta, och Avbryt bara för pågående.
  assert(h.includes('Skriv veckorapporten') && !h.includes('Projektets uppdrag'), 'bara Zeus egna uppdrag');
  assert(h.includes('data-utv-avbryt="' + U(30) + '"') && !h.includes('data-utv-avbryt="' + U(31) + '"'), 'bara pågående uppdrag kan avbrytas');
  assert(h.includes('Klart &lt;script&gt;'), 'resultat escapas');
  // 292: tre avslutade, ett godkänt. Ett underkänt uppdrag heter inte Klart, och ett utan omdöme är inte godkänt.
  assert(h.includes('3 avslutade, varav 1 godkända'), 'avslutade och godkända räknas var för sig');
  assert(h.includes('Avslutat, underkänt') && h.includes('Avslutat, inget omdöme') && h.includes('>Godkänt<'), 'omdömet visas per uppdrag');
  assert(!/<span class="chip [a-z]*">Klart<\/span>/.test(h), 'ett avslutat uppdrag kallas inte Klart utan omdöme');

  // Utveckla Zeus, AI-arbete och systemhälsa.
  assert(h.includes('href="https://github.com/Carneteg/Project-Zeus/issues/77"') && !h.includes('evil.example'), 'bara Zeus-ärenden länkas');
  assert(h.includes('Verifierade modellkopplingar') && h.includes('Inaktuell: Publicering') && /15,63\s?kr denna månad/.test(h)&&h.includes('Delar totaltaket'), 'AI-arbete och systemhälsa ur sina källor');
  assert(!h.includes('Hemligt projekt') && !h.includes('115,67'), 'ingen projektekonomi på Zeus-nivån');
  assert(!/service_role|sb_secret_/.test(html), 'inga serverroller i sidan');

  // Okända källor visas som okända, aldrig som tomma.
  s = setup(bas(), { felTabell: 'zeus_uppdrag_utfall' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('3 avslutade (omdömena kunde inte läsas)') && h.includes('Avslutat, omdöme okänt') && !h.includes('>Godkänt<'), 'okänt omdöme är aldrig godkänt');
  { const trasig = bas(); trasig.zeus_uppdrag_utfall[0].utfall = 'klar'; s = setup(trasig); await s.ctx.vy(); h = s.h();
    assert(h.includes('Avslutat, omdöme okänt') && !h.includes('>Godkänt<'), 'en rad utanför kontraktet ger okänt omdöme'); }
  // 331: en baslinje som databasgrinden nekade (kalla baslinjegrind) är underkänd, inte klar och inte okänd.
  { const nekad = bas(); nekad.zeus_uppdrag_utfall[1].kalla = 'baslinjegrind'; s = setup(nekad); await s.ctx.vy(); h = s.h();
    assert(h.includes('Avslutat, underkänt') && !h.includes('Avslutat, omdöme okänt'), 'en nekad baslinje visas som underkänd'); }
  s = setup(bas(), { felTabell: 'zeus_arbetslage' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Arbetsläget kunde inte läsas') && h.includes('Pågår · okänt') && h.includes('Väntar på dig · 2') && !h.includes('Inget pågår just nu'), 'okänt arbetsläge är inte tomt');
  s = setup(bas(), { felTabell: 'zeus_bestallning_status' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Beställningarna är okända, inte tomma') && h.includes('byggkedja kunde inte läsas'), 'okänd byggkedja');
  s = setup(bas(), { felTabell: 'zeus_felko' }); await s.ctx.vy(); h = s.h();
  // 420: listan kunde inte läsas, men antalet är källans count(*) (7 av Zeus egna), aldrig listans längd.
  assert(h.includes('Blockerat · minst 2') && h.includes('7 i felkön (Zeus egna uppdrag)') && !h.includes('Inga i felkön'), 'okänd felkö är inte noll');
  s = setup(bas(), { rpcFel: new Set(['zeus_agarlage']) }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Okänt: Källan zeus_agarlage (420) kunde inte läsas') && !h.includes('i felkön (Zeus'), 'okänd källa ger okänt antal, aldrig 0');
  const trasig = bas(); trasig.zeus_rad_katalog[0].roll = 'okand';
  s = setup(trasig); await s.ctx.vy(); h = s.h();
  assert(h.includes('Expertgranskningarna kunde inte hämtas') && !h.includes('id="utvForslag"'), 'en katalograd som bryter kontraktet stänger förslaget');
  s = setup(bas(), { ignoreraFilter: true }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Zeus uppdrag har oväntad form') && !h.includes('Projektets uppdrag'), 'ett uppdrag utanför Zeus arbetsyta gör källan okänd');
  s = setup(bas(), { rpcFel: new Set(['zeus_key_ui_state', 'zeus_driftstatus']) }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Okänt: Nyckelregistret kunde inte läsas') && h.includes('Okänt: Körstatus kunde inte verifieras'), 'okända nycklar och körstatus');

  // Nytt förslag: kontrollerade argument, bara tillgängliga skills, bekräftelse krävs.
  const valj = (s, titel, fraga, skills) => { s.nod('utvForslagTitel').value = titel; s.nod('utvForslagFraga').value = fraga; s.nod('utvForslag').querySelectorAll = () => skills.map((value) => ({ value })); };
  s = setup(bas()); await s.ctx.vy();
  valj(s, 'Rapportvy', 'Ska vi bygga en rapportvy för ägaren?', []); await s.ctx.skickaForslag();
  valj(s, 'Rapportvy', 'Ska vi bygga en rapportvy för ägaren?', ['pausad']); await s.ctx.skickaForslag();
  valj(s, 'Rapportvy', '[RÅD] försök smyga in en roll', ['ux']); await s.ctx.skickaForslag();
  assert.equal(s.rpc('zeus_bestallning_skapa').length, 0, 'ogiltiga förslag skickas aldrig');
  valj(s, 'Rapportvy', 'Ska vi bygga en rapportvy för ägaren?', ['ux']); await s.ctx.skickaForslag();
  assert.deepEqual(s.rpc('zeus_bestallning_skapa'), [{ p_titel: 'Rapportvy', p_fraga: 'Ska vi bygga en rapportvy för ägaren?', p_skills: ['ux'] }]);
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy();
  valj(s, 'Rapportvy', 'Ska vi bygga en rapportvy för ägaren?', ['ux']); await s.ctx.skickaForslag();
  assert(s.fragor.length === 1 && !s.rpc('zeus_bestallning_skapa').length, 'nej i bekräftelsen skickar inget');
  s = setup(bas(), { rpcSvar: { zeus_bestallning_skapa: { ok: true } } }); await s.ctx.vy();
  valj(s, 'Rapportvy', 'Ska vi bygga en rapportvy för ägaren?', ['ux']); await s.ctx.skickaForslag(); await s.ctx.skickaForslag();
  assert.equal(s.rpc('zeus_bestallning_skapa').length, 1, 'ett obekräftat förslag låser nya försök');
  assert(s.h().includes('kunde inte bekräftas') && s.h().includes('forslag-kontrollerat'), 'osäkert läge visas');

  // Godkänn exakt version: motivering när rådet inte säger KÖR, budget enligt kontraktet, bara visad version.
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '12', motivering: '' }));
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '900', motivering: 'Ok' }));
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: 'b'.repeat(64) }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '12', motivering: 'Ok' }));
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '0', motivering: 'Ok' }));
  assert.equal(s.rpc('zeus_bygg_godkann').length, 0, 'ogiltiga godkännanden skickas aldrig');
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '12', motivering: 'Ändringarna är små' }));
  assert.deepEqual(s.rpc('zeus_bygg_godkann'), [{ p_bedomning_id: U(11), p_sha: SHA, p_omfattning: 'Bygg rapportvyn enligt utlåtandet', p_budget_sek: 12, p_motivering: 'Ändringarna är små' }]);

  // Starta, återkalla, ändra, stoppa och eskalering: bara för visade rader.
  await s.ctx.utvFormular(form('starta', { id: U(99) }, { mal: 'Leverera rapportvyn', budget: '15' }));
  await s.ctx.utvFormular(form('starta', { id: U(14) }, { mal: '[BYGGE] smyg', budget: '15' }));
  await s.ctx.utvFormular(form('starta', { id: U(14) }, { mal: 'Leverera det godkända bygget', budget: '15' }));
  assert.deepEqual(s.rpc('zeus_bygg_starta'), [{ p_godkannande_id: U(14), p_mal: 'Leverera det godkända bygget', p_budget_sek: 15 }]);
  await s.ctx.utvAtgard('aterkalla', U(99)); await s.ctx.utvAtgard('aterkalla', U(14));
  assert.deepEqual(s.rpc('zeus_bygg_aterkalla'), [{ p_godkannande_id: U(14) }]);
  await s.ctx.utvFormular(form('andra', { id: U(12) }, { fraga: 'Pröva igen med lägre budget' }));
  await s.ctx.utvFormular(form('andra', { id: U(10) }, { fraga: 'Pröva igen med lägre budget' }));
  assert.deepEqual(s.rpc('zeus_bestallning_andra'), [{ p_id: U(10), p_fraga: 'Pröva igen med lägre budget' }]);
  await s.ctx.utvAtgard('stoppa', U(15)); await s.ctx.utvAtgard('stoppa', U(10));
  assert.deepEqual(s.rpc('zeus_bestallning_stoppa'), [{ p_id: U(10) }], 'en levererad beställning kan inte stoppas');
  await s.ctx.utvAtgard('fortsatt', U(98)); await s.ctx.utvAtgard('fortsatt', U(20));
  assert.deepEqual(s.rpc('zeus_eskalering_svara'), [{ p_id: U(20), p_svar: 'fortsatt', p_kommentar: null }]);
  assert(s.fragor.length >= 6 && s.fragor.every((t) => typeof t === 'string' && t.length > 10), 'varje skrivning bekräftades');
  // Ett svar som inte följer kontraktet räknas inte som klart.
  s = setup(bas(), { rpcSvar: { zeus_bygg_aterkalla: { id: U(14), status: 'giltig' } } }); await s.ctx.vy();
  assert.equal(await s.ctx.utvAtgard('aterkalla', U(14)), false);
  assert(s.nod('utvRadStatus').textContent.includes('kunde inte bekräftas'));
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy();
  await s.ctx.utvAtgard('stoppa', U(10)); assert.equal(s.rpc('zeus_bestallning_stoppa').length, 0, 'nej i bekräftelsen stoppar inget');

  // Utveckla Zeus: samma request-id vid nytt försök med samma text.
  s = setup(bas(), { rpcFel: new Set(['zeus_bygguppdrag_skapa']) }); await s.ctx.vy();
  s.nod('utvByggare').value = 'claude-code'; s.nod('utvByggTitel').value = 'Ny logg'; s.nod('utvByggBeskrivning').value = 'Beskrivning';
  await s.ctx.skapaBygguppdrag(); await s.ctx.skapaBygguppdrag();
  let b = s.rpc('zeus_bygguppdrag_skapa');
  assert(b.length === 2 && b[0].p_request_id === b[1].p_request_id && b[0].p_byggare === 'claude-code' && b[0].p_titel === 'Ny logg', 'samma request-id vid nytt försök');
  s.nod('utvByggTitel').value = 'Annan titel'; await s.ctx.skapaBygguppdrag();
  b = s.rpc('zeus_bygguppdrag_skapa'); assert.notEqual(b[2].p_request_id, b[0].p_request_id, 'ny text ger nytt request-id');
  s.nod('utvByggare').value = 'okand'; await s.ctx.skapaBygguppdrag();
  assert.equal(s.rpc('zeus_bygguppdrag_skapa').length, 3, 'okänd byggare skickas aldrig');

  // Avbryt: bara ett pågående uppdrag i Zeus arbetsyta, med filter i själva skrivningen.
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.avbryt(U(31)); await s.ctx.avbryt(U(32));
  assert.equal(s.anrop.filter((a) => a[0] === 'update').length, 0, 'klara uppdrag och projektuppdrag avbryts inte');
  assert.equal(await s.ctx.avbryt(U(30)), true);
  const upd = s.anrop.filter((a) => a[0] === 'update');
  assert(upd.length === 1 && upd[0][1] === 'agent_tasks' && upd[0][2].status === 'cancelled', 'uppdraget avbryts');
  assert.deepEqual(upd[0][3].map((f) => f.slice(0, 2).join(':')), ['eq:id', 'eq:workspace_id', 'in:status']);
  assert.equal(upd[0][3][1][2], ZWS, 'skrivningen gäller bara Zeus arbetsyta');
  // En tom faktisk kö slår ut sex gamla arbetsrader med ägarstatus.
  {const d=bas();d.zeus_beslutsko=[];d.zeus_agarbeslut=[];
   d.zeus_arbetslage=Array.from({length:6},(_,i)=>al({ordning:i,lage:'stoppad',sak:'Gammal ägarrad '+i,ansvarig:'tobias'}));
   const z=setup(d);await z.ctx.vy();const h=z.h();
   assert(h.includes('Väntar på dig · 0')&&!h.includes('Väntar på dig · 6')&&!h.includes('6 saker väntar på dig')&&h.includes('Gammal ägarrad 0')&&h.includes('Stoppat eller ägarberoende arbete'),'arbetsrader är inte frågor och detaljerna bevaras');}
  {const z=setup(bas(),{felTabell:'zeus_beslutsko'});await z.ctx.vy();
   assert(z.h().includes('Väntar på dig · okänt'),'köläsfel är okänt, aldrig noll eller arbetsradernas antal');}
  {const d=bas();d.board_projects=[{id:U(51),slug:'project-zeus'}];
   d.zeus_cell_ekonomi.push({...d.zeus_cell_ekonomi[1],project_id:U(51),namn:'Zeus',budget_sek:75});
   const z=setup(d),c=await z.ctx.lasCeller();
   assert(c.find(x=>x.project_id===U(51)).egen_cell&&c.find(x=>x.project_id===U(51)).budget_sek===null,'gammal planbudget är inget celltak');
   assert.equal(c.find(x=>x.project_id===U(50)).budget_sek,230,'andra projekts historiska budgetdata skrivs inte om');
   assert.equal(d.zeus_cell_ekonomi.find(x=>x.project_id===U(51)).budget_sek,75,'en läsvy skriver inte om historiken');}
  // Ingen gissad cellidentitet/budget, men redan lästa celler överlever metadatafel.
  for(const identities of [[],[{id:U(51),slug:'project-zeus'},{id:U(52),slug:'project-zeus'}],[{id:U(51),slug:'annat-projekt'}],[{slug:'project-zeus'}]]){
    const d=bas();d.board_projects=identities;
    const z=setup(d,{ignoreraFilter:true});
    const c=await z.ctx.lasCeller();
    assert.equal(c.length,d.zeus_cell_ekonomi.length,'saknad, tvetydig eller felaktig identitet tappar inga lästa celler');
    assert(c.every(x=>x.identitet_ok===false&&!x.egen_cell),'ingen gissad cellidentitet');
    assert(c.filter(x=>['projekt','zeus'].includes(x.niva)).every(x=>x.budget_sek===null&&z.ctx.cellBudgetText(x,c).includes('okänt')),'ingen gissad cellbudget');
  }
  {const z=setup(bas(),{felTabell:'board_projects'});
   const c=await z.ctx.lasCeller();
   assert(c.length>0&&c.every(x=>x.identitet_ok===false&&!x.egen_cell),'metadata-läsfel bevarar celler utan gissad identitet');
   assert(c.filter(x=>x.niva==='projekt').every(x=>x.budget_sek===null),'metadata-läsfel gissar inga projektbudgetar');
   await z.ctx.vy();assert(!z.h().includes('Zeus cellidentitet kunde inte verifieras</div>'),'vyn behåller övrigt verifierat underlag');}
  {const z=setup(bas(),{felTabell:'zeus_cell_ekonomi'});
   await assert.rejects(z.ctx.lasCeller(),/kunde inte läsas/,'själva cellkällans läsfel blir aldrig en tom lista');}
  // Oväntade svarstyper får inget påhittat nollvärde eller gissad Zeus-identitet.
  {const z=setup(bas()),rows=[{niva:'totalt',budget_sek:5000}];
   // 420 (granskningen av #1389): totaltaket tas ur källan, aldrig ur cellraden; utan läst källa är det okänt.
   assert.equal(z.ctx.cellBudgetText({niva:'zeus',budget_sek:75},rows).replace(/\u00a0/g,' '),'Delar totaltaket (okänt belopp)','utan källan är totaltaket okänt, aldrig cellens');
   await z.ctx.lasAgarlage({tvinga:true});
   assert.equal(z.ctx.cellBudgetText({niva:'zeus',budget_sek:75},[{niva:'totalt',budget_sek:2500}]).replace(/\u00a0/g,' '),'Delar totaltaket 5 000 kr · Zeus egen drift 2 000 kr','källans totaltak och Zeus egen budget gäller före cellraden och historisk cellbudget');
   for(const wrong of [null,{data:rows,fel:null}]){
    assert.throws(()=>z.ctx.cellBudgetText({niva:'zeus'},wrong),/underlag kunde inte verifieras/);
    assert.throws(()=>z.ctx.ckArSjalv({project_id:U(51)},[],wrong),/identitet kunde inte verifieras/);
   }
   assert(z.ctx.ckArSjalv({project_id:U(51)},[],[{project_id:U(51),egen_cell:true}]),'råa verifierade cellrader identifierar Zeus');}
  console.log('test-v3-utveckling: ok');
})().catch((e) => { console.error(e); process.exit(1); });
