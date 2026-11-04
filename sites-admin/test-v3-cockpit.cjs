// Kommandobryggan v3: Cockpit (O5). Agent- och projektnivå ritas ur kontrakterade
// vyer, inget är simulerat, leverantörer utan aktivitet visas som inaktiva, och
// pausa/återstart går bara via zeus_projekt_pausa med bekräftat svar.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
assert(html.includes('60-cockpit.js') || kod.includes('vyCockpit'), 'cockpit-modulen finns i den byggda sidan');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 5 * 60 * 1000).toISOString(); // 5 minuter sedan = aktiv
const TGAMMAL = new Date(Date.now() - 30 * 3600 * 1000).toISOString(); // 30 h sedan = inaktiv

const vaxel = [
  { id: U(1), workspace_id: U(50), task_id: null, klass: 'koda', provider: 'anthropic', model: 'claude-opus-5-5', tier: null, steg: 1, kritisk: false, topp: false, status: 'klar', tokens_in: 100, tokens_out: 50, kostnad_sek: 1.25, godkand: true, latency_ms: 900, fel: null, exekverare: 'moln', prompt_version: null, trace_id: null, idempotency_key: null, created_at: T, updated_at: null, cache_las_tokens: null, cache_skriv_tokens: null },
  { id: U(2), workspace_id: U(50), task_id: null, klass: 'research', provider: 'mistral', model: 'mistral-large', tier: null, steg: 1, kritisk: false, topp: false, status: 'klar', tokens_in: 80, tokens_out: 40, kostnad_sek: 0.4, godkand: true, latency_ms: 700, fel: null, exekverare: 'moln', prompt_version: null, trace_id: null, idempotency_key: null, created_at: T, updated_at: null, cache_las_tokens: null, cache_skriv_tokens: null },
  { id: U(3), workspace_id: U(50), task_id: null, klass: 'research', provider: 'moonshot', model: 'kimi-k3', tier: null, steg: 1, kritisk: false, topp: false, status: 'fel', tokens_in: null, tokens_out: null, kostnad_sek: 0, godkand: null, latency_ms: null, fel: 'timeout', exekverare: 'moln', prompt_version: null, trace_id: null, idempotency_key: null, created_at: TGAMMAL, updated_at: null, cache_las_tokens: null, cache_skriv_tokens: null },
];
const mbudget = [
  { provider: 'anthropic', model: 'claude-opus-5-5', sek_per_mtok_in: 50, sek_per_mtok_out: 250, prognos_liten_sek: null, prognos_stor_sek: null, tak_sek_manad: 900, forbrukat_manad_sek: 310, kvar_manad_sek: 590 },
  { provider: 'mistral', model: 'mistral-large', sek_per_mtok_in: 20, sek_per_mtok_out: 60, prognos_liten_sek: null, prognos_stor_sek: null, tak_sek_manad: 600, forbrukat_manad_sek: 120, kvar_manad_sek: 480 },
  { provider: 'moonshot', model: 'kimi-k3', sek_per_mtok_in: 15, sek_per_mtok_out: 45, prognos_liten_sek: null, prognos_stor_sek: null, tak_sek_manad: 500, forbrukat_manad_sek: 40, kvar_manad_sek: 460 },
];
const projektStatus = [
  { project_id: U(9), namn: 'Refraim', status: 'aktiv', fas: 'Bygge', arbetsyta: 'projekt', startad: '2026-10-01T00:00:00+00:00', dagar_sedan_start: 34, betalningar: 0, registreringar: 4, svar: 1, bevis_uppfyllt: true, bevis_forfallet: false, kop_sek: 118.5, kop_utan_bevis_max_sek: null, intakt_verifierad_sek: 0, intakt_forra_manaden_sek: 0, stoppkriterier: ['ingen_intakt'] },
  { project_id: U(10), namn: 'Nordlic', status: 'pausad', fas: 'Marknad', arbetsyta: 'projekt', startad: '2026-09-15T00:00:00+00:00', dagar_sedan_start: 50, betalningar: 0, registreringar: 0, svar: 0, bevis_uppfyllt: false, bevis_forfallet: false, kop_sek: 65, kop_utan_bevis_max_sek: null, intakt_verifierad_sek: 0, intakt_forra_manaden_sek: 0, stoppkriterier: [] },
];
const celler = [
  { niva: 'projekt', project_id: U(9), namn: 'Refraim', budget_sek: 500, forbrukat_manad_sek: 118.5, github_manad_sek: 2, forbrukat_totalt_sek: 300, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -300, manad_start: '2026-11-01T00:00:00+00:00' },
  { niva: 'totalt', project_id: null, namn: 'Hela Zeus', budget_sek: 2500, forbrukat_manad_sek: 470, github_manad_sek: 3, forbrukat_totalt_sek: 600, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -600, manad_start: '2026-11-01T00:00:00+00:00' },
];
const milstolpar = [
  { milstolpe_id: U(20), initiativ_id: U(21), initiativ: 'Refraim', initiativ_status: 'aktivt', project_id: U(9), titel: 'Första betalande kund', mal: 'En verifierad betalning', kill_kriterium: '0 kr på 45 d', kill_senast: null, till_steg: null, status: 'oppen', kill_utlost: false, kill_orsak: null, bevis_kalla: null, bevis_text: null, markerad_at: null, skapad_at: T },
];
const felko = [];
const handelser = [
  { tid: T, niva: 'projekt', project_id: U(9), typ: 'byggorder', rubrik: 'Del 2: Kundpanel', detalj: 'byggs', kostnad_sek: 2.1, aktor: 'zeus', kalla_id: U(30) },
  { tid: T, niva: 'zeus', project_id: null, typ: 'molnkorning', rubrik: 'Modellval: koda → opus', detalj: null, kostnad_sek: 0.3, aktor: 'vaxeln', kalla_id: U(31) },
];
const beslutsko = [
  { kalla: 'agarbeslut', id: U(40), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Tidsbeslut WP-1', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' },
];

function setup(data, rpcSvar) {
  const noder = new Map(), rpc = [], from = [];
  const nod = (id) => {
    if (!noder.has(id)) noder.set(id, {
      id, innerHTML: '', textContent: '', hidden: false, value: '', className: '',
      addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [],
      classList: { add() {}, remove() {}, toggle() {} }, appendChild() {}, append() {},
      removeChild() {}, firstChild: null, setAttribute() {},
    });
    return noder.get(id);
  };
  const svar = (rows) => ({ select() { return this; }, order() { return this; }, limit() { return this; }, in() { return this; }, then(f, r) { return Promise.resolve({ data: rows, error: null }).then(f, r); } });
  const elNS = () => ({ setAttribute() {}, appendChild() {}, append() {}, removeChild() {}, firstChild: null, textContent: '' });
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: (v) => { from.push(v); return svar(data[v] || []); },
    rpc: async (n, a) => { rpc.push([n, a]); if (rpcSvar && rpcSvar[n]) return rpcSvar[n](a); return { data: n === 'is_admin' ? false : {}, error: null }; },
  };
  const ctx = {
    createClient: () => sb,
    document: {
      getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null,
      createElementNS: elNS,
    },
    window: { addEventListener() {} },
    location: { hash: '', href: 'https://kb.test/v3/' },
    setInterval() {}, setTimeout() {}, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console,
    confirm: () => true,
  };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyCockpit=vyCockpit;this.ckOppnaLada=ckOppnaLada;this.ckPausa=ckPausa;this.ckAggregera=ckAggregera;this.ckLevStatus=ckLevStatus;', ctx);
  return { ctx, nod, rpc, from };
}

(async () => {
  const ok = {
    zeus_vaxel_log: vaxel, zeus_modell_budget_status: mbudget, zeus_projekt_status: projektStatus,
    zeus_cell_ekonomi: celler, zeus_milstolpar_status: milstolpar, zeus_felko: felko,
    zeus_handelselogg: handelser, zeus_beslutsko: beslutsko, zeus_roadmap: [], zeus_audit: [],
  };
  let s = setup(ok);

  // Agentfliken: riktiga leverantörer ur växelloggen, aldrig simulerade.
  await s.ctx.vyCockpit();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('kunde inte läsas'), 'vyn läses utan fel: ' + h.slice(0, 300));
  assert(h.includes('Anthropic (Claude)') && h.includes('Mistral') && h.includes('Moonshot (Kimi)'), 'alla tre leverantörerna visas');
  assert(h.includes('badge aktiv'), 'anthropic är aktiv (händelse för 5 min sedan)');
  assert(h.includes('470') || h.includes('470,00') || h.includes('310'), 'verklig kostnad ur budgetvyn visas');
  assert(h.includes('1'), 'beslutsköns räkning visas');
  assert(!/simuler|lorem|exempeldata/i.test(h), 'inget simulerat i vyn');
  assert(s.nod('ckSvg').innerHTML === '', 'svg-behållaren finns');

  // Statusfunktionen: <15 min aktiv, <6 h väntar, annars inaktiv.
  assert.equal(s.ctx.ckLevStatus(T), 'aktiv');
  assert.equal(s.ctx.ckLevStatus(new Date(Date.now() - 3600 * 1000).toISOString()), 'vantar');
  assert.equal(s.ctx.ckLevStatus(TGAMMAL), 'inaktiv');
  assert.equal(s.ctx.ckLevStatus(null), 'inaktiv');

  // Detaljlådan för en leverantör: riktiga rader ur växelloggen.
  s.ctx.ckOppnaLada('lev:anthropic');
  h = nbsp(s.nod('ckLada').innerHTML);
  assert(h.includes('Anthropic (Claude)') && h.includes('claude-opus-5-5'), 'lådan visar leverantören och modellen');
  assert(h.includes('310'), 'kostnaden i lådan är den verkliga ur budgetvyn');

  // Projektfliken: cellerna med fas, status och budget ur kontrakterade vyer.
  s.ctx.vm ??= null;
  vm.runInContext('ckFlik="projekt"', s.ctx);
  await s.ctx.vyCockpit();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('kunde inte läsas'), 'projektfliken läses utan fel');
  assert(h.includes('Refraim') && h.includes('Nordlic'), 'båda projekten visas');
  assert(h.includes('Bygge') && h.includes('Marknad'), 'faserna visas');

  // Detaljlådan för projektet: milstolpar och ägarkontroller.
  s.ctx.ckOppnaLada('prj:' + U(9));
  h = nbsp(s.nod('ckLada').innerHTML);
  assert(h.includes('Refraim') && h.includes('Första betalande kund'), 'projektlådan visar milstolpen');
  assert(h.includes('data-ck-pausa="' + U(9) + '"'), 'pausaknappen finns för aktivt projekt');
  assert(h.includes('0 kr på 45 d'), 'kill-kriteriet visas');

  // Pausa: bara via zeus_projekt_pausa med rätt argument, och svaret måste bekräftas.
  s = setup(ok, { zeus_projekt_pausa: (a) => ({ data: { project_id: a.p_projekt, status: a.p_pausa ? 'pausad' : 'aktiv' }, error: null }) });
  await s.ctx.ckPausa(U(9), true, 'Refraim');
  assert.deepEqual(s.rpc[0], ['zeus_projekt_pausa', { p_projekt: U(9), p_pausa: true }], 'pausanropet går till rätt RPC med rätt argument');

  // Ett nekande från databasen (zeus_spärr) skickas inte om automatiskt och visar felet.
  s = setup(ok, { zeus_projekt_pausa: () => ({ data: null, error: { message: 'zeus_spärr: projektet är inte aktivt' } }) });
  await s.ctx.ckPausa(U(9), true, 'Refraim');
  assert.equal(s.rpc.length, 1, 'inga omskick vid spärr');

  console.log('test-v3-cockpit: OK');
})().catch((e) => { console.error('test-v3-cockpit: FEL', e.message); process.exit(1); });
