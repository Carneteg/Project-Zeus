// Kommandobryggan v3 skiva 2a: Zeus · systemet → Läge och drift.
// Nödstopp globalt och per köragent, körstatus, felkön, stabil körning, scheman och version ritas ur
// sina källor; en källa som inte kan verifieras visas aldrig som OK, pensionerade köragenter (PC-agenten)
// får ingen startknapp och varje skrivning går bara ut efter bekräftelse med kontrollerade argument.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00';
const status = {
  version: 1, genererad_at: T, granser: { version: 1, puls_s: 120, rapport_min: 15, commit_olika_min: 15, migrationer_h: 24, korning_d: 7, deployment_d: 7, sjalvtester_h: 36 },
  sammanfattning: { konfigurerad: 0, ok: 5, inaktuell: 0, fel: 1, saknas: 0 },
  delar: ['worker', 'commit', 'migrationer', 'verifierad_korning', 'deployment', 'sjalvtester'].map((del, i) => ({ del, lage: i === 2 ? 'fel' : 'ok', varde: {}, detalj: del === 'commit' ? 'zeus-cloud kör b946bd9' : 'Prov ' + del, kalla: 'prov', kontrollerad_at: T })),
};
const bas = () => ({
  agent_workers: [
    { id: U(1), name: 'zeus-cloud', enabled: true, last_seen_at: '1970-01-01T00:00:00Z', version: 'b946bd9' },
    { id: U(2), name: 'tobias-pc-1', enabled: false, last_seen_at: T, version: '1aa3124' },
    { id: U(3), name: 'kain-gateway', enabled: false, last_seen_at: null, version: 'retired-169' },
  ],
  zeus_moln_korningar: [{ status: 'klar', begard_at: T, startad_at: T, klar_at: T }],
  zeus_installningar: [{ nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: T }],
  zeus_felko: [
    { id: U(4), arbetsyta: 'zeus', kalla: 'schema', schedule_id: null, mal: 'Nattlig <b>rapport</b>', forsok: 3, felko_orsak: 'timeout', senaste_fel: 'tog för lång tid', cost_sek: 1.5, created_at: T, felko_at: T },
    { id: U(5), arbetsyta: 'polymorphic', kalla: 'bygge', schedule_id: null, mal: 'Del 2', forsok: 1, felko_orsak: 'granskning', senaste_fel: null, cost_sek: null, created_at: T, felko_at: T },
  ],
  zeus_drift_dygn: [{ dag: '2026-11-02', sjalvtester_ok: true, exekverare_ok: true, vaxel_ok: true, budget_ok: true, felko_ok: true, stabil: true, exekverare_lage: 'vilande' }, { dag: '2026-11-01', sjalvtester_ok: true, exekverare_ok: false, vaxel_ok: true, budget_ok: true, felko_ok: false, stabil: false }],
  zeus_selftest_logg: [
    { id: U(6), kord_at: T, funktion: 'zeus_selftest_roadmap_audit', ok: 4, totalt: 4, fel: [] },
    { id: U(7), kord_at: T, funktion: 'zeus_selftest_trasig', ok: 2, totalt: 3, fel: ['x'] },
  ],
  agent_schedules: [
    { id: U(8), name: 'Morgonrapport', goal: 'Rapport', run_at: '07:30:00', enabled: true, run_dow: null, run_dom: null, last_run_on: null },
    { id: U(9), name: 'Gammalt schema', goal: 'x', run_at: '03:00:00', enabled: false, run_dow: 1, run_dom: null, last_run_on: null },
  ],
  zeus_workspaces: [{ id: U(10) }],
});

function setup(data, { driftstatus = status, confirmSvar = true, uppdateraFel = false } = {}) {
  const noder = new Map(), anrop = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { tabell, filter: [], skriv: null };
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; }, is() { return k; },
      eq(c, v) { q.filter.push([c, v]); return k; },
      update(p) { q.skriv = ['update', p]; return k; },
      insert(p) { q.skriv = ['insert', p]; anrop.push(['insert', tabell, p]); return k; },
      maybeSingle() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); },
      then(f, r) {
        let rader = (data[tabell] || []).filter((x) => q.filter.every(([c, v]) => c === 'updated_at' || x[c] === v));
        if (q.skriv && q.skriv[0] === 'update') {
          anrop.push(['update', tabell, q.skriv[1], q.filter]);
          rader = uppdateraFel ? [] : rader.map((x) => ({ ...x, ...q.skriv[1] }));
        }
        return Promise.resolve({ data: q.skriv && q.skriv[0] === 'insert' ? null : rader, error: null }).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => { anrop.push(['rpc', n, a]); if (n === 'zeus_driftstatus') return { data: driftstatus, error: null }; if (n === 'zeus_felko_atgard') return { data: a.p_atgard, error: null }; return { data: null, error: null }; },
  };
  const fragor = [];
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: true, json: async () => ({ version: '2026-11-01-prov' }) }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyZeusDrift=vyZeusDrift;this.satNodstopp=satNodstopp;this.satWorker=satWorker;this.felkoAtgard=felkoAtgard;this.satSchema=satSchema;this.skapaSchema=skapaSchema;this.nastaSchema=nastaSchema;this.korlage=korlage;', ctx);
  return { ctx, nod, anrop, fragor };
}

(async () => {
  let s = setup(bas());
  await s.ctx.vyZeusDrift();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('id="nodstopp"') && h.includes('Nödstoppet är av') && h.includes('data-nodstopp="pa"'), 'nödstoppet visas med sitt läge och en knapp');
  assert(h.includes('data-worker="' + U(1) + '"'), 'molnet har sin stoppknapp');
  assert(!h.includes('data-worker="' + U(2) + '"') && !h.includes('data-worker="' + U(3) + '"') && h.includes('Pensionerade köragenter (2)'), 'PC-agenten och Kain får ingen startknapp');
  assert(h.includes('Molnet startar vid behov'), 'körläget läses ur molnet');
  assert(h.includes('1 av 2 röda') && h.includes('zeus_selftest_trasig'), 'röda självtester syns');
  assert(h.includes('2 väntar på Kör igen eller Avfärda') && h.includes('polymorphic') && h.includes('&lt;b&gt;rapport'), 'felkön visar båda arbetsytorna och escapar');
  assert(h.includes('Morgonrapport') && h.includes('Pausade scheman (1)') && h.includes('Skapa pausat schema'), 'scheman');
  assert(h.includes('Migrationer') && h.includes('Fel') && h.includes('zeus-cloud kör b946bd9') && h.includes('2026-11-01-prov'), 'körstatus och version');
  assert(h.includes('>Vilar</span>') && (h.match(/>Vilar</g) || []).length === 1, '218: ett vilande dygn visas som Vilar, inte som fel');

  // Nödstopp: bara efter bekräftelse, bara nyckeln nodstopp, och bara när ändringen bekräftas.
  await s.ctx.satNodstopp(true);
  const nd = s.anrop.filter((a) => a[0] === 'update' && a[1] === 'zeus_installningar');
  assert.equal(nd.length, 1);
  assert.deepEqual(nd[0][2], { varde: true });
  assert(nd[0][3].some(([c, v]) => c === 'nyckel' && v === 'nodstopp') && nd[0][3].some(([c]) => c === 'updated_at'), 'skrivningen gäller bara nodstopp och kräver oförändrad rad');
  assert(s.fragor.some((t) => t.includes('Aktivera nödstopp för hela Zeus')));

  // Pensionerad köragent kan inte startas ens via ett handgjort anrop.
  await s.ctx.satWorker(U(2), true);
  assert(!s.anrop.some((a) => a[0] === 'update' && a[1] === 'agent_workers' && a[2].enabled === true), 'PC-agenten startas aldrig');
  await s.ctx.satWorker(U(1), false);
  assert(s.anrop.some((a) => a[0] === 'update' && a[1] === 'agent_workers' && a[2].enabled === false), 'molnet kan nödstoppas');

  // Felkön: kontrakterade argument, bara rader som syns.
  await s.ctx.felkoAtgard(U(4), 'kor_igen');
  await s.ctx.felkoAtgard(U(99), 'kor_igen');
  await s.ctx.felkoAtgard(U(4), 'radera');
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_felko_atgard').map((a) => a[2]), [{ p_task_id: U(4), p_atgard: 'kor_igen' }]);

  // Scheman: pausa och skapa (alltid pausat, i Zeus arbetsyta).
  await s.ctx.satSchema(U(8), false);
  assert(s.anrop.some((a) => a[0] === 'update' && a[1] === 'agent_schedules' && a[2].enabled === false));
  Object.assign(s.nod('schNamn'), { value: 'Nytt' }); Object.assign(s.nod('schTid'), { value: '25:00' }); Object.assign(s.nod('schMal'), { value: 'Gör x' }); Object.assign(s.nod('schDag'), { value: '' });
  await s.ctx.skapaSchema();
  assert(!s.anrop.some((a) => a[0] === 'insert'), 'fel tid stoppas');
  s.nod('schTid').value = '08:15';
  await s.ctx.skapaSchema();
  const ins = s.anrop.find((a) => a[0] === 'insert');
  assert(ins && ins[2].enabled === false && ins[2].workspace_id === U(10) && ins[2].run_at === '08:15', 'nytt schema skapas pausat i Zeus arbetsyta');

  // Avböjd bekräftelse skriver ingenting.
  s = setup(bas(), { confirmSvar: false });
  await s.ctx.vyZeusDrift();
  await s.ctx.satNodstopp(true);
  await s.ctx.felkoAtgard(U(4), 'avfarda');
  assert(!s.anrop.some((a) => a[0] === 'update' || a[1] === 'zeus_felko_atgard'), 'nej i bekräftelsen skriver inget');

  // En ändring som inte bekräftas av databasen visas inte som klar.
  s = setup(bas(), { uppdateraFel: true });
  await s.ctx.vyZeusDrift();
  await s.ctx.satNodstopp(true);
  assert(s.nod('nodstoppStatus').textContent.includes('kunde inte bekräftas'));

  // Overifierad körstatus och okänt nödstopp visas aldrig som OK.
  const trasig = bas(); trasig.zeus_installningar = [];
  s = setup(trasig, { driftstatus: { ...status, granser: { ...status.granser, puls_s: 999 } } });
  await s.ctx.vyZeusDrift();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Nödstoppets läge kunde inte verifieras') && !h.includes('Nödstoppet är av') && !h.includes('data-nodstopp'), 'okänt nödstopp får ingen knapp');
  assert(h.includes('Körstatus kunde inte verifieras'), 'overifierad körstatus visas som okänd');

  // Körläge och nästa schema.
  assert.equal(s.ctx.korlage([{ name: 'zeus-cloud', enabled: false }], null).text, 'Alla köragenter är nödstoppade');
  assert.equal(s.ctx.nastaSchema([{ name: 'A', enabled: true, run_at: '07:00:00', run_dow: null, run_dom: null }], new Date('2026-11-01T05:00:00Z')).nar, '2026-11-01 07:00');
  assert.equal(s.ctx.nastaSchema([{ name: 'A', enabled: false, run_at: '07:00:00' }]), null);
  console.log('test-v3-drift: ok');
})().catch((e) => { console.error(e); process.exit(1); });
