// Kommandobryggan v3 skiva 2a: Zeus · systemet → Läge och drift.
// Nödstopp globalt och per köragent, körstatus, felkön, stabil körning, scheman och version ritas ur
// sina källor; en källa som inte kan verifieras visas aldrig som OK, pensionerade köragenter (PC-agenten)
// får ingen startknapp och varje skrivning går bara ut efter bekräftelse med kontrollerade argument.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const agarlage = require('./fixtur-agarlage.cjs'); // 420: källan för felköns antal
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
  zeus_installningar: [
    { nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: T },
    { nyckel: 'automerge.max_risk', varde: 'lag', standard: 'lag', typ: 'text', min: null, max: null, monster: '^(lag|medel|hog)$', enhet: null, beskrivning: 'Riskgräns', updated_at: T },
  ],
  // Rutinmandatet (#1, utan automerge) och ett återkallat automerge-mandat: automerge är av.
  zeus_mandat: [
    { id: 1, namn: 'Rutinmandat', atgarder: ['merge', 'migration_icke_destruktiv'], omfang: 'alla', giltig_fran: T, giltig_till: null, aterkallad_at: null },
    { id: 7, namn: 'Gammalt', atgarder: ['merge', 'automerge'], omfang: 'alla', giltig_fran: T, giltig_till: null, aterkallad_at: T },
  ],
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

function setup(data, { driftstatus = status, confirmSvar = true, uppdateraFel = false, rpcSvar = {}, felTabell = null } = {}) {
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
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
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
    rpc: async (n, a) => { anrop.push(['rpc', n, JSON.parse(JSON.stringify(a ?? null))]); if (Object.hasOwn(rpcSvar, n)) { const v = rpcSvar[n]; return typeof v === 'function' ? v(a) : v; } if (n === 'zeus_driftstatus') return { data: driftstatus, error: null }; if (n === 'zeus_agarlage') return { data: agarlage({ felko: (data.zeus_felko || []).length, felkoZeus: (data.zeus_felko || []).filter((r) => r.arbetsyta === 'zeus').length }), error: null }; if (n === 'zeus_felko_atgard') return { data: a.p_atgard, error: null }; return { data: null, error: null }; },
  };
  const fragor = [];
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: true, json: async () => ({ version: '2026-11-01-prov' }) }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyZeusDrift=vyZeusDrift;this.automergeMandatAlla=automergeMandatAlla;this.satNodstopp=satNodstopp;this.satWorker=satWorker;this.felkoAtgard=felkoAtgard;this.satSchema=satSchema;this.skapaSchema=skapaSchema;this.nastaSchema=nastaSchema;this.korlage=korlage;this.geAutomerge=geAutomerge;this.aterkallaAutomerge=aterkallaAutomerge;this.satAutomergeRisk=satAutomergeRisk;this.automergeMandat=automergeMandat;this.DRIFT_V3=DRIFT_V3;', ctx);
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
  // ---- Automerge (286, Tobias 2026-11-12): mandat och riskgräns i Läge och drift ----
  {
    const P = { namn: 'Automerge inom kvalitetsgränsen', atgarder: ['merge', 'automerge'], omfang: 'alla', kontroller: ['ci_gron_pa_exakt_head', 'kvalitetskvitto_exakt_head', 'risk_hogst_automerge_max_risk', 'inom_totaltaket'], policy_version: '286 automerge 2026-11-12', beslut_ref: 'Tobias 2026-11-12 i Claude Code: automerge upp till hög risk, tills vidare', motivering: 'Tobias 2026-11-12: automerge upp till hög risk, tills vidare.' };
    const mandatAnrop = (x) => x.anrop.filter((a) => a[0] === 'rpc' && a[1] === 'zeus_mandat_satt').map((a) => a[2]);
    const pa = (extra = {}) => { const d = bas(); d.zeus_mandat.push({ id: 9, namn: 'Automerge inom kvalitetsgränsen', atgarder: ['merge', 'automerge'], omfang: 'alla', giltig_fran: T, giltig_till: null, aterkallad_at: null, ...extra }); return d; };
    // Argumenten och svaret prövas mot kontrakten; argumentschemat är kontraktets (utan beskrivningen).
    const args = JSON.parse(fs.readFileSync(path.join(__dirname, '../contracts/rpc/zeus_mandat_satt.args.schema.json'), 'utf8'));
    const svar = JSON.parse(fs.readFileSync(path.join(__dirname, '../contracts/rpc/zeus_mandat_satt.response.schema.json'), 'utf8'));
    const inb = JSON.parse(JSON.stringify(s.ctx.DRIFT_V3));
    assert.deepEqual(inb.mandatArgs, { type: args.type, additionalProperties: args.additionalProperties, required: args.required, properties: args.properties }, 'argumentschemat är kontraktets');
    assert.deepEqual(inb.mandatSvar, svar, 'svarsschemat är kontraktets');
    const access = JSON.parse(fs.readFileSync(path.join(__dirname, '../contracts/sites-access.json'), 'utf8'));
    assert(access.rpc.zeus_mandat_satt === 'rpc/zeus_mandat_satt.args.schema.json' && access.tables.includes('zeus_mandat'), 'mandatet finns i sites-access');

    // Av: rutinmandatet och ett återkallat mandat räcker inte.
    s = setup(bas());
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(h.indexOf('id="nodstopp"') < h.indexOf('id="automerge"') && h.indexOf('id="automerge"') < h.indexOf('Läget i korthet'), 'automerge-kortet ligger direkt efter nödstoppet');
    assert(h.includes('Automerge är av: inget mandat') && h.includes('data-automerge="ge"') && !h.includes('data-automerge="aterkalla"') && !h.includes('Automerge är på'), 'av utan automerge-mandat');
    assert(h.includes('Riskgräns: <b>låg (bara dokument)</b>') && h.includes('<option value="lag" selected>') && h.includes('data-automerge="risk"'), 'riskgränsen i klartext');
    assert(h.includes('Kritisk risk mergas aldrig automatiskt') && h.includes('Grön CI och kvalitetskvitto på exakt samma head krävs alltid'), 'villkoren står i klartext');

    // Ge: bara efter bekräftelse, exakt p, inget giltig_till, och ett dubbelklick ger ett anrop.
    s = setup(bas(), { confirmSvar: false });
    await s.ctx.vyZeusDrift();
    await s.ctx.geAutomerge();
    assert.equal(mandatAnrop(s).length, 0, 'nej i bekräftelsen skickar inget');
    s = setup(bas(), { rpcSvar: { zeus_mandat_satt: { data: { mandat_id: 9, aterkallat: null }, error: null } } });
    await s.ctx.vyZeusDrift();
    const knapp = { disabled: false };
    await Promise.all([s.ctx.geAutomerge(knapp), s.ctx.geAutomerge(knapp)]);
    assert.deepEqual(mandatAnrop(s), [{ p: P }], 'exakt det beslutade mandatet, en gång');
    assert(!Object.hasOwn(mandatAnrop(s)[0].p, 'giltig_till'), 'gäller tills vidare');
    assert(s.fragor.some((t) => t.includes('Ge Zeus mandat att automerga') && t.includes('Kritisk risk mergas aldrig') && t.includes('tills vidare')), 'bekräftelsen i klartext');
    assert.equal(knapp.disabled, false, 'knappen släpps efter anropet');
    assert(!s.nod('automergeStatus').textContent.includes('kunde inte'), 'ett giltigt svar godtas');
    // Svar med fel form eller fel: aldrig som klart.
    for (const fel of [{ data: { mandat_id: 9 }, error: null }, { data: { mandat_id: '9', aterkallat: null }, error: null }, { data: { mandat_id: 9, aterkallat: null, extra: 1 }, error: null }, { data: { mandat_id: null, aterkallat: null }, error: null }, { data: null, error: { message: 'zeus_spärr: nej' } }]) {
      s = setup(bas(), { rpcSvar: { zeus_mandat_satt: fel } });
      await s.ctx.vyZeusDrift();
      await s.ctx.geAutomerge();
      assert.equal(mandatAnrop(s).length, 1);
      assert(s.nod('automergeStatus').textContent.includes('Mandatet kunde inte bekräftas'), 'fel svar visas som obekräftat: ' + JSON.stringify(fel));
    }

    // På: mandat #9 gäller tills vidare; Återkalla skickar aterkalla och rör aldrig rutinmandatet.
    // Svaret från zeus_mandat_satt sätter aterkallad_at i låtsasdatabasen, så omläsningen ser det verkliga läget.
    const aterkallaI = (d, vagra = []) => (a) => {
      if (vagra.includes(a.p.aterkalla)) return { data: null, error: { message: 'nej' } };
      const m = d.zeus_mandat.find((x) => x.id === a.p.aterkalla); if (m) m.aterkallad_at = T;
      return { data: { mandat_id: null, aterkallat: a.p.aterkalla }, error: null };
    };
    let d1 = pa();
    s = setup(d1, { rpcSvar: { zeus_mandat_satt: aterkallaI(d1) } });
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(h.includes('✓ Automerge är på inom mandat #9 (gäller tills vidare)') && h.includes('data-automerge="aterkalla"') && !h.includes('data-automerge="ge"') && !h.includes('mandat ger automerge just nu'), 'på inom mandatet');
    await s.ctx.geAutomerge();
    assert.equal(mandatAnrop(s).length, 0, 'inget nytt mandat när ett finns');
    await s.ctx.aterkallaAutomerge();
    assert.deepEqual(mandatAnrop(s), [{ p: { aterkalla: 9, motivering: 'Återkallat av Tobias i Kommandobryggan.' } }], 'bara automerge-mandatet, aldrig rutinmandatet #1');
    assert(s.fragor.some((t) => t.includes('Återkalla automerge-mandat #9') && t.includes('Rutinmandatet rörs inte')));
    assert(s.nod('automergeStatus').textContent.includes('Automerge är av: inget automerge-mandat finns kvar'), 'av först efter omläsning');
    assert(nbsp(s.nod('vy').innerHTML).includes('Automerge är av: inget mandat'), 'vyn ritas om från databasen');

    // Två giltiga mandat (#8 och #9): kortet säger det, återkallelsen tar båda, och av sägs först när inget finns kvar.
    const tva = () => { const d = pa(); d.zeus_mandat.push({ id: 8, namn: 'Automerge (annan flik)', atgarder: ['merge', 'automerge'], omfang: 'alla', giltig_fran: T, giltig_till: null, aterkallad_at: null }); return d; };
    d1 = tva();
    s = setup(d1, { rpcSvar: { zeus_mandat_satt: aterkallaI(d1) } });
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(h.includes('2 mandat ger automerge just nu: #9, #8') && h.includes('Återkalla automerge (alla 2 mandat)'), 'flera aktiva mandat visas');
    await s.ctx.aterkallaAutomerge();
    assert.deepEqual(mandatAnrop(s).map((x) => x.p.aterkalla), [9, 8], 'båda återkallas');
    assert(s.fragor.some((t) => t.includes('alla 2 automerge-mandat (#9, #8)')), 'bekräftelsen listar båda');
    assert.deepEqual(s.ctx.automergeMandatAlla(d1.zeus_mandat), [], 'inget automerge-mandat kvar i databasen');
    assert(s.nod('automergeStatus').textContent.includes('Automerge är av'), 'av efter verifierad omläsning');

    // Negativt: återkallelsen av #8 går inte igenom. Sidan lovar inget stopp och visar att #8 finns kvar.
    d1 = tva();
    s = setup(d1, { rpcSvar: { zeus_mandat_satt: aterkallaI(d1, [8]) } });
    await s.ctx.vyZeusDrift();
    await s.ctx.aterkallaAutomerge();
    const st = s.nod('automergeStatus').textContent;
    assert(st.includes('Automerge är fortfarande på: #8 finns kvar') && st.includes('#8 kunde inte bekräftas') && !st.includes('Automerge är av'), 'kvarvarande mandat visas, inget falskt stopp');
    assert(nbsp(s.nod('vy').innerHTML).includes('✓ Automerge är på inom mandat #8'), 'kortet visar mandatet som fortfarande gäller');

    // Fel form i svaret räknas som obekräftat; omläsningen avgör läget.
    d1 = pa();
    s = setup(d1, { rpcSvar: { zeus_mandat_satt: { data: { mandat_id: null, aterkallat: 1 }, error: null } } });
    await s.ctx.vyZeusDrift();
    await s.ctx.aterkallaAutomerge();
    assert(s.nod('automergeStatus').textContent.includes('Automerge är fortfarande på: #9 finns kvar'), 'obekräftad återkallelse visas som kvarvarande');
    s = setup(pa(), { confirmSvar: false });
    await s.ctx.vyZeusDrift();
    await s.ctx.aterkallaAutomerge();
    assert.equal(mandatAnrop(s).length, 0, 'nej i bekräftelsen återkallar inget');

    // Giltigheten bedöms med databasens klocka (genererad_at), inte webbläsarens. Datorn efter servern: ett mandat
    // som enligt datorn ännu inte börjat gäller ändå, och inget nytt mandat erbjuds.
    const fram = { ...status, genererad_at: '2031-01-01T00:00:00+00:00' };
    s = setup(pa({ giltig_fran: '2030-12-31T23:59:00+00:00' }), { driftstatus: fram });
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(h.includes('✓ Automerge är på inom mandat #9') && !h.includes('data-automerge="ge"'), 'datorn efter servern: mandatet räknas som på');
    // Datorn före servern: ett mandat som enligt datorn redan gått ut gäller fortfarande i databasen.
    s = setup(pa({ giltig_till: '2026-11-01T16:00:00+00:00' }));
    await s.ctx.vyZeusDrift();
    assert(nbsp(s.nod('vy').innerHTML).includes('✓ Automerge är på inom mandat #9'), 'datorn före servern: mandatet räknas fortfarande som på');
    // Och ett mandat som gått ut enligt databasen visas som av.
    s = setup(pa({ giltig_till: '2026-11-01T14:00:00+00:00' }));
    await s.ctx.vyZeusDrift();
    assert(nbsp(s.nod('vy').innerHTML).includes('Automerge är av: inget mandat'), 'utgånget enligt databasen är av');
    // Okänd databasklocka: giltighetstiden prövas inte, oåterkallade mandat räknas som på, och inget mandat ges.
    s = setup(pa({ giltig_fran: '2031-01-01T00:00:00+00:00' }), { driftstatus: { trasig: true } });
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(h.includes('Databasens klocka kunde inte läsas') && h.includes('✓ Automerge är på inom mandat #9'), 'okänd klocka: aldrig av när det kan vara på');
    s = setup(bas(), { driftstatus: { trasig: true } });
    await s.ctx.vyZeusDrift();
    h = nbsp(s.nod('vy').innerHTML);
    assert(!h.includes('data-automerge="ge"') && h.includes('Mandatet kan ges först när databasens klocka har kunnat läsas'), 'okänd klocka: ingen ge-knapp');
    await s.ctx.geAutomerge();
    assert.equal(mandatAnrop(s).length, 0, 'okänd klocka: handlern ger inget mandat');

    // Slutdatum, utgånget mandat och mandat utan merge.
    s = setup(pa({ giltig_till: '2099-01-01T00:00:00Z' }));
    await s.ctx.vyZeusDrift();
    assert(/Automerge är på inom mandat #9 \(gäller till [^)]+\)/.test(nbsp(s.nod('vy').innerHTML)), 'slutdatumet visas');
    assert.equal(s.ctx.automergeMandat(pa({ giltig_till: '2020-01-01T00:00:00Z' }).zeus_mandat), null, 'ett utgånget mandat gäller inte');
    assert.equal(s.ctx.automergeMandat(pa({ atgarder: ['automerge'] }).zeus_mandat), null, 'automerge utan merge räcker inte');
    assert.equal(s.ctx.automergeMandat(pa({ giltig_fran: '2099-01-01T00:00:00Z' }).zeus_mandat), null, 'ett mandat som inte börjat gälla räknas inte');

    // Läsfel: okänt, aldrig av eller på, och inga knappar.
    for (const [namn, d, opt] of [['tabellen', bas(), { felTabell: 'zeus_mandat' }], ['formen', (() => { const x = pa(); x.zeus_mandat[2].id = '9'; return x; })(), {}]]) {
      s = setup(d, opt);
      await s.ctx.vyZeusDrift();
      h = nbsp(s.nod('vy').innerHTML);
      assert(h.includes('Automergens läge kunde inte verifieras') && h.includes('Okänt:') && !h.includes('Automerge är av') && !h.includes('Automerge är på') && !h.includes('data-automerge="ge"') && !h.includes('data-automerge="aterkalla"'), 'läsfel i ' + namn + ' visas som okänt');
      await s.ctx.geAutomerge();
      assert.equal(mandatAnrop(s).length, 0, 'inget mandat ges utan verifierat läge');
    }
    const utanRisk = bas(); utanRisk.zeus_installningar = utanRisk.zeus_installningar.filter((r) => r.nyckel !== 'automerge.max_risk');
    const okandRisk = bas(); okandRisk.zeus_installningar[1].varde = 'kritisk';
    for (const d of [utanRisk, okandRisk]) {
      s = setup(d);
      await s.ctx.vyZeusDrift();
      h = nbsp(s.nod('vy').innerHTML);
      assert(h.includes('Riskgräns: okänd') && !h.includes('id="automergeRisk"') && !h.includes('Riskgräns: <b>'), 'okänd riskgräns visas som okänd');
      await s.ctx.satAutomergeRisk('hog');
      assert(!s.anrop.some((a) => a[0] === 'update'), 'okänd riskgräns skrivs inte');
      assert(!h.includes('data-automerge="ge"') && h.includes('Mandatet kan ges först när riskgränsen har kunnat läsas'), 'ingen ge-knapp med okänd riskgräns');
      await s.ctx.geAutomerge();
      assert.equal(mandatAnrop(s).length, 0, 'handlern ger inget mandat med okänd riskgräns');
      assert(!s.fragor.some((t) => t.includes('okänd')), 'ingen bekräftelse med okänd riskgräns');
    }

    // Riskgränsen: samma skrivväg som nödstoppet, bara efter bekräftelse och bara giltiga värden.
    s = setup(bas());
    await s.ctx.vyZeusDrift();
    await s.ctx.satAutomergeRisk('kritisk');
    await s.ctx.satAutomergeRisk('lag');
    assert(!s.anrop.some((a) => a[0] === 'update'), 'kritisk och oförändrat värde skrivs inte');
    await s.ctx.satAutomergeRisk('hog');
    const rw = s.anrop.filter((a) => a[0] === 'update' && a[1] === 'zeus_installningar');
    assert.equal(rw.length, 1);
    assert.deepEqual(rw[0][2], { varde: 'hog' });
    assert(rw[0][3].some(([c, v]) => c === 'nyckel' && v === 'automerge.max_risk') && rw[0][3].some(([c]) => c === 'updated_at'), 'bara automerge.max_risk och bara oförändrad rad');
    assert(s.fragor.some((t) => t.includes('Ändra riskgränsen för automerge till hög')));
    s = setup(bas(), { confirmSvar: false });
    await s.ctx.vyZeusDrift();
    await s.ctx.satAutomergeRisk('medel');
    assert(!s.anrop.some((a) => a[0] === 'update'), 'nej i bekräftelsen skriver inget');
    s = setup(bas(), { uppdateraFel: true });
    await s.ctx.vyZeusDrift();
    await s.ctx.satAutomergeRisk('medel');
    assert(s.nod('automergeStatus').textContent.includes('kunde inte bekräftas'), 'obekräftad ändring visas inte som klar');
  }
  console.log('test-v3-drift: ok');
})().catch((e) => { console.error(e); process.exit(1); });
