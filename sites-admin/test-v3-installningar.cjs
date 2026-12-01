// Kommandobryggan v3 skiva 2d: Zeus · systemet → Inställningar och Så funkar Zeus.
// Hela registret (contracts/installningar.json) visas grupperat efter område, även inställningar utan
// skärm i nuvarande sida. Samma regler som nuvarande sida (02-thin-ui.js): bara Zeus arbetsyta, kontrakterade
// rader, optimistisk låsning, modellås inom 30 dagar med orsak, ändringslogg avgränsad till Zeus och Ångra
// avstängt så länge migration 039 inte är i drift. Varje skrivning kräver confirm() och databasens svar.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const register = JSON.parse(read('../contracts/installningar.json'));
const status = JSON.parse(read('../supabase/migrations/STATUS.json'));

// Samma primärnycklar, fältnamn och schemafält som nuvarande sida.
const gammal = read('src/js/02-thin-ui.js'), ny = read('v3/src/js/47-zeus-installningar.js');
const varde = (src, namn) => vm.runInNewContext('(' + src.match(new RegExp('const ' + namn + '\\s*=\\s*([^\\n]*?);\\n'))[1] + ')');
assert.deepEqual(varde(ny, 'INST_PK'), varde(gammal, 'THIN_PK'), 'primärnycklarna är desamma');
assert.deepEqual(varde(ny, 'INST_FALT'), varde(gammal, 'FIELD_LABELS'), 'fältnamnen är desamma');
assert.deepEqual(varde(ny, 'INST_SCHEMA_FALT'), varde(gammal, 'SCHEDULE_FIELDS'), 'schemafälten är desamma');
assert(gammal.includes('const UNDO_MIGRATION_READY=' + JSON.parse(read('../supabase/migrations/STATUS.json')).i_drift.includes('039') + ';'),
       'nuvarande sida har Ångra på bara när migration 039 är i drift');
// Registret bäddas in ur kontraktet, men aldrig dess lista över serverns miljövariabler.
assert(ny.includes('@contract("installningar.json#installningar")'));
assert(!/SERVICE_ROLE|service_role|sb_secret_|infrastruktur_env/.test(html), 'serverns miljövariabler bäddas inte in');
// Varje inställning i nuvarande sida finns kvar i registret.
const gamlaId = JSON.parse(gammal.split('\n')[2].replace(/^const SETTING_REGISTRY=/, '').replace(/;$/, '')).map((i) => i.id);
for (const id of gamlaId) assert(register.installningar.some((i) => i.id === id), `${id} finns i registret`);

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00';
const ZEUS = U(1), PROJ = U(2);
const inst = (nyckel, v, typ = 'heltal', extra = {}) => ({ nyckel, varde: v, standard: v, typ, min: typ === 'heltal' ? 0 : null, max: typ === 'heltal' ? 100 : null, monster: null, enhet: null, beskrivning: 'Beskrivning av ' + nyckel, updated_at: T, ...extra });
const bas = () => ({
  zeus_workspaces: [
    { id: ZEUS, slug: 'zeus', name: 'zeus', mandate: 'autonom', status: 'aktiv', monthly_budget_sek: 500, tillatna_leverantorer: ['anthropic'], vaxel_pa: true, is_test: false, purpose: 'Zeus', phase: null, rules: null, repo_url: null, database_ref: null, site_url: null, updated_at: T },
    { id: PROJ, slug: 'projekt', name: 'Hemligt projekt', mandate: 'forslag', status: 'aktiv', monthly_budget_sek: 900, tillatna_leverantorer: [], vaxel_pa: false, is_test: false, updated_at: T },
  ],
  zeus_providers: [{ id: 'anthropic', namn: 'Anthropic', region: 'us', nyckelformat: 'api_nyckel', personuppgifter_ok: true, aktiv: true, anteckning: null, updated_at: T }],
  zeus_routing: [{ id: U(3), klass: 'skriva', ordning: 1, provider: 'anthropic', model: 'm1', verktyg: [], updated_at: T }],
  zeus_model_locks: [
    { id: U(4), workspace_id: ZEUS, klass: null, provider: 'anthropic', model: 'm1', orsak: 'Prov av lås', giltig_till: '2026-11-20T00:00:00+00:00', created_at: T },
    { id: U(5), workspace_id: PROJ, klass: null, provider: 'anthropic', model: 'projektlås', orsak: 'Projektets lås', giltig_till: '2026-11-20T00:00:00+00:00', created_at: T },
  ],
  zeus_model_prices: [{ provider: 'anthropic', model: 'm1', tier: 'mellan', sek_per_mtok_in: 30, sek_per_mtok_out: 150, sek_per_mtok_cache_las: null, sek_per_mtok_cache_skriv: null, lang_kontext_troskel: null, lang_kontext_faktor: null, aktiv: true, kalla: null, kontrollerad_den: null, kontext_tak_tokens: null, updated_at: T }],
  zeus_model_price_schedule: [],
  zeus_klasser: [{ klass: 'skriva', beskrivning: 'Skriva', max_tokens_tak: 4000, aktiv: true, updated_at: T }],
  zeus_installningar: [inst('nodstopp', false, 'bool'), inst('vaxel.max_forsok', 3), inst('modellas.max_dagar', 30), inst('utskick.instantly_konton', 'a@utskick.se', 'text'), inst('granskning.bygge', true, 'bool'), inst('fordelning.lage', '<b>skugga</b>', 'text'), inst('budget.manadstak_totalt_sek', 5000, 'heltal', { enhet: 'kr' }), inst('vaxel.manadstak_sek', 2000, 'heltal', { enhet: 'kr' })],
  agent_schedules: [
    { id: U(6), workspace_id: ZEUS, name: 'Morgon', goal: 'Rapport', run_at: '07:30:00', run_dow: null, run_dom: null, enabled: true, budget_gated: false, requires_capability: null },
    { id: U(7), workspace_id: PROJ, name: 'Projektets schema', goal: 'x', run_at: '08:00:00', run_dow: null, run_dom: null, enabled: true, budget_gated: false, requires_capability: null },
  ],
  zeus_cell_ekonomi: [
    { niva: 'totalt', namn: 'Hela Zeus', forbrukat_manad_sek: 120, github_manad_sek: 0, forbrukat_totalt_sek: 400, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -400, manad_start: '2026-11-01T00:00:00+01:00' },
    { niva: 'zeus', namn: 'Zeus', forbrukat_manad_sek: 40, github_manad_sek: 0, forbrukat_totalt_sek: 80, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -80, manad_start: '2026-11-01T00:00:00+01:00' },
  ],
  zeus_vaxel_log: [
    { kostnad_sek: 12.5, status: 'klar', created_at: '2026-11-02T00:00:00+01:00' },
    { kostnad_sek: 7.5, status: 'reserverad', created_at: '2026-11-03T00:00:00+01:00' },
    { kostnad_sek: 99, status: 'hoppad', created_at: '2026-11-03T00:00:00+01:00' },
    { kostnad_sek: 50, status: 'klar', created_at: '2026-10-01T00:00:00+01:00' },
  ],
  zeus_installning_logg: [
    { id: U(8), tabell: 'zeus_installningar', nyckel: { nyckel: 'vaxel.max_forsok' }, handling: 'update', fore: { varde: 2 }, efter: { varde: 3 }, andrade_falt: ['varde'], aktor: 'Ägaren', transaktion: 11, angrar: null, created_at: T },
    { id: U(9), tabell: 'zeus_workspaces', nyckel: { id: PROJ }, handling: 'update', fore: { id: PROJ, name: 'Gammalt' }, efter: { id: PROJ, name: 'Projektlogg' }, andrade_falt: ['name'], aktor: 'Ägaren', transaktion: 12, angrar: null, created_at: T },
    { id: U(10), tabell: 'zeus_model_locks', nyckel: { id: U(5) }, handling: 'insert', fore: null, efter: { id: U(5), workspace_id: PROJ, model: 'projektlås' }, andrade_falt: null, aktor: 'Ägaren', transaktion: 13, angrar: null, created_at: T },
  ],
});

function setup({ data = bas(), version = { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 }, fel = {}, svar = {}, bekrafta = true } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', open: false, disabled: false, dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (t) => {
    const st = { t, op: 'select', patch: null, filter: [] };
    const k = {
      select: () => k, order: () => k, limit: () => k,
      eq: (c, v) => { st.filter.push(['eq', c, v]); return k; }, is: (c, v) => { st.filter.push(['is', c, v]); return k; },
      gte: (c, v) => { st.filter.push(['gte', c, v]); return k; }, lt: (c, v) => { st.filter.push(['lt', c, v]); return k; },
      in: (c, v) => { st.filter.push(['in', c, v]); return k; },
      update: (p) => { st.op = 'update'; st.patch = p; return k; }, insert: (p) => { st.op = 'insert'; st.patch = p; return k; }, delete: () => { st.op = 'delete'; return k; },
      maybeSingle: async () => ({ data: (data[t] || []).find((r) => st.filter.every(([, c, v]) => r[c] === v)) || null, error: null }),
      then: (f, r) => {
        let res;
        if (st.op === 'select') { fragor.push(t); res = fel[t] ? { data: null, error: fel[t] } : { data: (data[t] || []).filter((r) => st.filter.every(([op, c, v]) => op === 'is' ? r[c] === null : op === 'gte' ? r[c] >= v : op === 'lt' ? r[c] < v : op === 'in' ? v.includes(r[c]) : r[c] === v)), error: null }; }
        else { anrop.push([st.op, t, st.patch, st.filter]); res = svar[st.op + ':' + t] ? svar[st.op + ':' + t](st) : { data: [], error: null }; }
        return Promise.resolve(res).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: (n, a) => { anrop.push(['rpc', n, a]); return Promise.resolve(n === 'zeus_contract_version' ? { data: version, error: null } : svar['rpc:' + n] ? svar['rpc:' + n](a) : { data: null, error: null }); },
  };
  const bekraftelser = [];
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(99) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { bekraftelser.push(t); return bekrafta; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyZeusInstallningar;this.spara=instSpara;this.taBort=instTaBortLas;this.angra=instAngra;this.saFunkar=vySaFunkar;this.reg=INST_REGISTER;this.angraPa=INST_ANGRA_PA;this.BYGGDA=BYGGDA;this.instFalt=instFalt;this.oppna=fkOppnaInstallning;this.kort=instKortVarde;', ctx);
  const skrivningar = () => anrop.filter((a) => a[0] !== 'rpc' || a[1] !== 'zeus_contract_version');
  return { ctx, nod, anrop, skrivningar, fragor, bekraftelser };
}
// Ett formulär som det ritas: data-inst-form, data-inst-rad och ett fält per kolumn.
function formular(itemId, rad, falt) {
  const status = { textContent: '' }, knapp = { disabled: false };
  return {
    dataset: { instForm: itemId, instRad: rad }, status,
    querySelector: (s) => (s.includes('status') ? status : knapp),
    querySelectorAll: () => Object.entries(falt).map(([column, value]) => ({ dataset: { column }, value: Array.isArray(value) ? '' : String(value), selectedOptions: Array.isArray(value) ? value.map((v) => ({ value: v })) : [] })),
  };
}

(async () => {
  let s = setup();
  assert.deepEqual(JSON.parse(JSON.stringify(s.ctx.reg)), register.installningar, 'registret är kontraktets');
  assert.equal(typeof s.ctx.BYGGDA['zeus/installningar'], 'function');
  assert.equal(typeof s.ctx.BYGGDA['zeus/sa-funkar'], 'function');
  // Ångra är på precis när 039 står i drift.
  const angraPa = status.i_drift.includes('039');
  assert.equal(s.ctx.angraPa, angraPa, 'Ångra följer migration 039 i STATUS.json');

  await s.ctx.vy();
  let h = nbsp(s.nod('vy').innerHTML);
  for (const i of register.installningar) assert(h.includes('data-inst="' + i.id + '"'), `${i.id} visas`);
  for (const o of new Set(register.installningar.map((i) => i.omrade))) assert(h.includes('>' + o.charAt(0).toUpperCase() + o.slice(1) + ' · '), `området ${o} har en rubrik`);
  assert(h.includes('Ny här') && h.includes('data-inst-form="fordelning.lage"'), 'inställningar utan skärm i dag får ett formulär');
  assert(h.includes('Avsändarkonton ska använda utskicksdomänen') && h.includes('data-inst-form="utskick.instantly_konton"'), 'utskicksinställningarna finns');
  assert(h.includes('data-inst-form="granskning.bygge"'), 'projektgrindarna visas');
  assert(!h.includes('data-inst-form="nycklar"') && h.includes('href="#zeus/vaxeln"'), 'nycklar ändras under Växeln');
  assert(!h.includes('data-inst-form="beslutskon"') && h.includes('href="#beslut"'), 'beslut fattas i Beslutskön');
  assert(!h.includes('data-inst-form="nodstopp"'), 'nödstoppet ändras under Läge och drift');
  assert(!h.includes('data-inst-form="uppdrag.budget"') && !s.fragor.includes('agent_tasks') && !s.fragor.includes('zeus_workspace_moduler'), 'uppdragens budget och moduler läses inte');
  assert(!h.includes('<b>skugga</b>') && h.includes('&lt;b&gt;skugga&lt;/b&gt;'), 'värden escapas');
  // Bara Zeus arbetsyta: inget från projektets arbetsyta, lås, schema eller logg.
  for (const x of ['Hemligt projekt', 'projektlås', 'Projektets schema', 'Projektlogg', PROJ]) assert(!h.includes(x), `${x} visas inte på Zeus-nivån`);
  if (angraPa) assert(h.includes('Ändringslogg · 1') && h.includes('data-inst-angra="' + U(8) + '"') && !h.includes('Avstängd')
                     && !h.includes('data-inst-angra="' + U(9) + '"') && h.includes('Ångra återställer hela transaktionen'), 'loggen avgränsas och Ångra finns för Zeus rad');
  else assert(h.includes('Ändringslogg · 1') && h.includes('Avstängd') && !h.includes('data-inst-angra'), 'loggen avgränsas och Ångra är avstängt');
  assert(h.includes('✓ Ansluten') && !h.includes(' disabled>Spara'), 'redigering är på');
  {
    const data = bas();
    const gammalStandard = 'Intäktstrappan steg 5, planens mål: nettovinst en hel kalendermånad.';
    const steg5 = inst('trappa.steg5_sek', 75000, 'heltal', { min: 1, max: 10000000, enhet: 'kr per månad', beskrivning: gammalStandard });
    const steg4 = inst('trappa.steg4_sek', 50000, 'heltal', { min: 1, max: 10000000, beskrivning: 'Ägarens beskrivning för steg 4' });
    data.zeus_installningar.push(steg4, steg5);
    const brygga = setup({ data });
    await brygga.ctx.vy();
    const standard = nbsp(brygga.nod('vy').innerHTML);
    assert(standard.includes('Board OS steg 5 · tröskel för styrelsens kvartalsförslag') && !standard.includes(gammalStandard), 'den äldre standardbeskrivningen visas som Board OS-inställning');
    assert(standard.includes('Ägarens beskrivning för steg 4') && standard.includes('value="75000"'), 'det mätta steget och övriga beskrivningar förändras inte');
    assert.equal(steg5.beskrivning, gammalStandard, 'den lästa raden skrivs inte om');
    steg5.beskrivning = 'Ägarens <egen> beskrivning för steg 5';
    await brygga.ctx.vy();
    const egen = nbsp(brygga.nod('vy').innerHTML);
    assert(egen.includes('Ägarens &lt;egen&gt; beskrivning för steg 5') && !egen.includes('Board OS steg 5 · tröskel för styrelsens kvartalsförslag'), 'ägarens text behålls och escapas');
    assert.deepEqual(brygga.skrivningar(), [], 'textnormaliseringen kräver inga skrivningar');
  }
  // K7: kortet Pengar visar de tre taken med värde, förbrukat och Ändra. Zeus egen drift kommer från arbetsytan.
  const pengar = h.slice(h.indexOf('id="fkPengar"'), h.indexOf('Vad Zeus får göra själv'));
  assert(pengar.includes('Zeus egen drift') && pengar.includes('500 kr') && pengar.includes('Förbrukat denna månad: 40 kr'), 'Zeus egen drift syns med värde och förbrukat');
  assert(pengar.includes('Gemensamt månadstak') && /5[\u00a0\u202f ]?000 kr/.test(pengar) && pengar.includes('Förbrukat denna månad: 120 kr'), 'gemensamt tak syns med 5 000 kr och förbrukat');
  assert(pengar.includes('Modelltrafik genom Växeln') && pengar.includes('Förbrukat denna månad: 20 kr'), 'modelltrafiken räknar reserverad och klar, inte hoppad eller förra månaden');
  assert(pengar.includes('data-fk-installning="arbetsyta.budget"') && pengar.includes('data-fk-installning="budget.manadstak_totalt_sek"') && pengar.includes('data-fk-installning="vaxel.manadstak_sek"'), 'varje tak har Ändra');
  assert(pengar.includes('slår först') && pengar.includes('stoppar inte'), 'ordningen mellan taken står under dem');
  const budgetRad = h.slice(h.indexOf('data-inst="arbetsyta.budget"'), h.indexOf('data-inst="arbetsyta.budget"') + 700);
  assert(budgetRad.includes('500 kr') && budgetRad.includes('data-inst-andra="arbetsyta.budget"'), 'söklistan visar driftbudgetens värde och Ändra direkt');
  const beskrivning = h.slice(h.indexOf('data-inst="arbetsyta.beskrivning"'), h.indexOf('data-inst="arbetsyta.beskrivning"') + 450);
  assert(beskrivning.includes('Öppna') && beskrivning.includes('→') && !beskrivning.includes('data-inst-andra'), 'en rad utan ett enda värde visar Öppna, inte Ändra');
  // Ändra öppnar formuläret i ett steg, också när det ligger i en inre utfällning.
  {
    const input = { tagName: 'INPUT', focus() { input.fokuserad = true; } };
    const summary = { tagName: 'SUMMARY', focus() { summary.fokuserad = true; } };
    const form = { querySelector: (sel) => String(sel).includes('input') ? input : null };
    const inre = { open: false, querySelector: (sel) => sel === 'form' ? form : null };
    const post = { dataset: { inst: 'arbetsyta.budget' }, open: false, scrollIntoView() {}, querySelector: (sel) => sel === 'form' ? form : String(sel).includes('summary') ? summary : null, querySelectorAll: (sel) => sel === 'details.inst-rad' ? [inre] : [] };
    const vy = { querySelectorAll: (sel) => sel === '[data-inst]' ? [post] : sel === '.inst-omrade' ? [] : [] };
    const avancerat = { open: false }, sok = { value: 'budget' }, antal = { textContent: '' };
    const gammal = s.ctx.document.getElementById;
    s.ctx.document.getElementById = (id) => id === 'vy' ? vy : id === 'fkAvancerat' ? avancerat : id === 'fkInstSok' ? sok : id === 'fkInstAntal' ? antal : gammal(id);
    post.hidden = false;
    s.ctx.oppna('arbetsyta.budget', false);
    assert(avancerat.open && post.open && inre.open && summary.fokuserad && !input.fokuserad && sok.value === 'budget', 'Ändra öppnar formuläret och lämnar fokus på summary');
    summary.fokuserad = false; inre.open = false; post.open = false;
    s.ctx.oppna('arbetsyta.budget', true);
    assert(sok.value === '' && inre.open && summary.fokuserad && !input.fokuserad, 'Ändra i kortet öppnar samma formulär och visar hela listan');
    s.ctx.document.getElementById = gammal;
  }
  assert.equal(s.ctx.kort({ kalla: { kolumner: ['namn'] } }, [{ namn: undefined }]), 'tomt', 'saknad kolumn visas inte som undefined');
  assert.equal(s.ctx.kort({ kalla: { kolumner: ['monthly_budget_sek'] } }, [{}]), 'tomt', 'saknat belopp visas inte som Okänt på raden');
  assert.equal(s.ctx.kort({ kalla: { nyckel: 'x' } }, [{ varde: undefined }]), 'tomt', 'saknat nyckelvärde visas som tomt');
  {
    const satt = [];
    const summary = { tagName: 'SUMMARY', setAttribute: (n, v) => satt.push([n, v]), focus() { summary.fokuserad = true; } };
    const post = { dataset: { inst: 'utan-form' }, open: false, scrollIntoView() {}, querySelector: (sel) => sel === 'form' ? null : String(sel).includes('summary') ? summary : null, querySelectorAll: () => [] };
    const vy = { querySelectorAll: (sel) => sel === '[data-inst]' ? [post] : [] };
    const avancerat = { open: false };
    const gammal = s.ctx.document.getElementById;
    s.ctx.document.getElementById = (id) => id === 'vy' ? vy : id === 'fkAvancerat' ? avancerat : id === 'fkInstSok' ? null : gammal(id);
    s.ctx.oppna('utan-form', false);
    assert(summary.fokuserad && satt.length === 0, 'summary behåller sin tabbordning');
    const h2 = { tagName: 'H2', setAttribute(n, v) { h2.satt = [n, v]; }, focus() { h2.fokuserad = true; } };
    const logg = { scrollIntoView() {}, querySelector: (sel) => String(sel).includes('h2') ? h2 : null };
    s.ctx.document.getElementById = (id) => id === 'vy' ? vy : id === 'fkAvancerat' ? avancerat : id === 'instLogg' ? logg : gammal(id);
    s.ctx.oppna(null, false);
    assert(h2.fokuserad && h2.satt[0] === 'tabindex' && h2.satt[1] === '-1', 'rubriken i loggen kan fokuseras');
    s.ctx.document.getElementById = gammal;
  }

  // Spara en inställning: bekräftelse, bara värdet, rätt nyckel och optimistisk låsning.
  s.skrivningar().length = 0;
  let svar = { 'update:zeus_installningar': (st) => ({ data: [{ ...inst('vaxel.max_forsok', st.patch.varde), updated_at: '2026-11-01T16:00:00+00:00' }], error: null }) };
  s = setup({ svar }); await s.ctx.vy();
  assert.equal(await s.ctx.spara(formular('vaxel.max_forsok', 'null', { varde: 5 })), false, 'en rad utan nyckel hittas inte');
  assert.equal(await s.ctx.spara(formular('vaxel.max_forsok', '[' + JSON.stringify('vaxel.max_forsok') + ']', { varde: 5 })), true);
  let w = s.skrivningar().filter((a) => a[0] === 'update');
  assert.equal(w.length, 1);
  assert.deepEqual(w[0][2], { varde: 5 });
  assert.deepEqual(w[0][3], [['eq', 'nyckel', 'vaxel.max_forsok'], ['eq', 'updated_at', T]]);
  assert.equal(s.bekraftelser.length, 1, 'skrivningen bekräftades först');

  // Ogiltiga värden och nej i bekräftelsen skickas aldrig.
  s = setup({ svar }); await s.ctx.vy();
  const rad = (n) => '[' + JSON.stringify(n) + ']';
  for (const [id, f] of [['vaxel.max_forsok', { varde: 101 }], ['vaxel.max_forsok', { varde: '' }], ['vaxel.max_forsok', { varde: 2.5 }], ['modellas.max_dagar', { varde: 31 }]]) {
    const x = formular(id, rad(id), f);
    assert.equal(await s.ctx.spara(x), false); assert(x.status.textContent.length > 5, 'felet förklaras');
  }
  // Modellås: sluttid inom 30 dagar och en orsak krävs, även för ett nytt lås.
  const om = (d) => new Date(Date.now() + d * 86400000).toISOString();
  const las = (till, orsak) => ({ workspace_id: ZEUS, klass: '', provider: 'anthropic', model: 'm1', orsak, giltig_till: till });
  for (const f of [las(om(40), 'Prov av lås'), las(om(-1), 'Prov av lås'), las(om(5), '   ')]) assert.equal(await s.ctx.spara(formular('modellas', 'ny', f)), false);
  assert.equal(s.skrivningar().length, 0, 'inget skickades');
  s = setup({ bekrafta: false, svar }); await s.ctx.vy();
  assert.equal(await s.ctx.spara(formular('vaxel.max_forsok', rad('vaxel.max_forsok'), { varde: 5 })), false);
  assert.equal(s.skrivningar().length, 0, 'nej i bekräftelsen skickar inget');

  // Ett nytt modellås i Zeus arbetsyta: id och workspace_id sätts av sidan.
  s = setup({ svar: { 'insert:zeus_model_locks': (st) => ({ data: [{ ...st.patch, created_at: T }], error: null }) } }); await s.ctx.vy();
  assert.equal(await s.ctx.spara(formular('modellas', 'ny', las(om(5), 'Prov av lås'))), true);
  w = s.skrivningar().filter((a) => a[0] === 'insert');
  assert.equal(w[0][2].workspace_id, ZEUS); assert.equal(w[0][2].id, U(99)); assert.equal(w[0][2].klass, null);

  // Ett svar utan rad (raden ändrad eller åtkomst saknas) räknas inte som sparat.
  s = setup(); await s.ctx.vy();
  let x = formular('vaxel.max_forsok', rad('vaxel.max_forsok'), { varde: 5 });
  assert.equal(await s.ctx.spara(x), false); assert(x.status.textContent.includes('Raden har ändrats'));
  s = setup({ svar: { 'update:zeus_installningar': () => ({ data: null, error: { message: 'zeus_spärr' } }) } }); await s.ctx.vy();
  x = formular('vaxel.max_forsok', rad('vaxel.max_forsok'), { varde: 5 });
  assert.equal(await s.ctx.spara(x), false); assert(x.status.textContent.includes('avvisade'));

  // Utan optimistisk låskolumn låses de gamla värdena (scheman saknar updated_at).
  s = setup({ svar: { 'update:agent_schedules': (st) => ({ data: [{ ...bas().agent_schedules[0], ...st.patch }], error: null }) } }); await s.ctx.vy();
  const schema = { name: 'Morgon', goal: 'Ny rapport', run_at: '07:30:00', run_dow: '', run_dom: '', enabled: 'true', budget_gated: 'false', requires_capability: '', workspace_id: ZEUS };
  assert.equal(await s.ctx.spara(formular('scheman', U(6), schema)), true);
  w = s.skrivningar().filter((a) => a[0] === 'update');
  assert.equal(w[0][2].workspace_id, ZEUS);
  assert(w[0][3].some((f) => f[0] === 'eq' && f[1] === 'goal' && f[2] === 'Rapport') && w[0][3].some((f) => f[0] === 'is' && f[1] === 'run_dow'), 'gamla värden låses');
  // Projektets schema och lås kan inte ändras härifrån.
  assert.equal(await s.ctx.spara(formular('scheman', U(7), schema)), false);
  assert.equal(await s.ctx.taBort(U(5)), false);

  // Ta bort ett lås: bekräftelse, id, arbetsyta och sluttid i villkoret, databasen bekräftar.
  s = setup({ svar: { 'delete:zeus_model_locks': () => ({ data: [{ id: U(4) }], error: null }) } }); await s.ctx.vy();
  assert.equal(await s.ctx.taBort(U(4)), true);
  w = s.skrivningar().filter((a) => a[0] === 'delete');
  assert.deepEqual(w[0][3], [['eq', 'id', U(4)], ['eq', 'workspace_id', ZEUS], ['eq', 'giltig_till', '2026-11-20T00:00:00+00:00']]);
  assert(s.bekraftelser.length === 1);

  if (!angraPa) {
    // Ångra skickas aldrig medan det är avstängt.
    assert.equal(await s.ctx.angra(U(8)), false);
    assert(!s.anrop.some((a) => a[1] === 'zeus_installning_angra'));
  } else {
    const angrar = (x) => x.anrop.filter((a) => a[0] === 'rpc' && a[1] === 'zeus_installning_angra');
    // Bekräftat: rätt argument enligt kontraktet, och ett svar enligt kontraktet godtas.
    s = setup({ svar: { 'rpc:zeus_installning_angra': () => ({ data: { angrad: true, andringar: 1 }, error: null }) } }); await s.ctx.vy();
    assert.equal(await s.ctx.angra(U(8)), true, 'Ångra med giltigt svar lyckas');
    assert.deepEqual(angrar(s).map((a) => JSON.parse(JSON.stringify(a[2]))), [{ p_logg_id: U(8) }], 'Ångra skickar bara loggradens id');
    assert(s.bekraftelser.some((t) => t.includes('transaktion 11')), 'Ångra kräver bekräftelse för transaktionen');
    // Inte bekräftat: inget anrop.
    s = setup({ bekrafta: false, svar: { 'rpc:zeus_installning_angra': () => ({ data: { angrad: true, andringar: 1 }, error: null }) } }); await s.ctx.vy();
    assert.equal(await s.ctx.angra(U(8)), false);
    assert.equal(angrar(s).length, 0, 'Ångra utan bekräftelse skickas inte');
    // En rad utanför Zeus logg (projektets) eller ett okänt id: inget anrop.
    s = setup({ svar: { 'rpc:zeus_installning_angra': () => ({ data: { angrad: true, andringar: 1 }, error: null }) } }); await s.ctx.vy();
    assert.equal(await s.ctx.angra(U(9)), false);
    assert.equal(await s.ctx.angra(U(77)), false);
    assert.equal(angrar(s).length, 0, 'Ångra för en rad utanför Zeus logg skickas inte');
    // Fel eller ett svar som inte följer kontraktet: avvisas och sägs inte vara klart.
    for (const svarAngra of [() => ({ data: null, error: { message: 'already undone' } }), () => ({ data: { angrad: true }, error: null })]) {
      s = setup({ svar: { 'rpc:zeus_installning_angra': svarAngra } }); await s.ctx.vy();
      assert.equal(await s.ctx.angra(U(8)), false, 'Ångra med fel eller ogiltigt svar avvisas');
      assert(s.nod('instLoggStatus').textContent.includes('Ångra avvisades'));
    }
  }

  // Fel kontraktsversion: värden visas, men inget kan sparas.
  s = setup({ version: { nycklar: 2, arbetsytor: 2, vaxel: 2 }, svar }); await s.ctx.vy();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Redigering avstängd') && h.includes(' disabled>Spara ändring'));
  assert.equal(await s.ctx.spara(formular('vaxel.max_forsok', rad('vaxel.max_forsok'), { varde: 5 })), false);
  assert.equal(s.skrivningar().length, 0);

  // En källa som inte kan läsas visas som okänd, aldrig som tom; övriga visas.
  const trasig = bas(); trasig.zeus_routing = [{ id: U(3), klass: 'okänd', ordning: 0 }];
  s = setup({ data: trasig, fel: { zeus_installning_logg: { code: 'PGRST205' } } }); await s.ctx.vy();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('zeus_routing: en rad följer inte kontraktet') && !h.includes('data-inst-form="routning"'));
  assert(h.includes('zeus_installning_logg finns inte i databasen än') && h.includes('Inget visas som OK'));
  assert(h.includes('data-inst-form="vaxel.max_forsok"'));
  // Utan verifierad Zeus-arbetsyta avgränsas inget till Zeus: arbetsyta, lås och scheman visas inte.
  const utan = bas(); utan.zeus_workspaces = [];
  s = setup({ data: utan }); await s.ctx.vy();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Redigering avstängd') && h.includes('kan inte avgränsas till Zeus') && !h.includes('Prov av lås'));

  // Så funkar Zeus: samma innehåll som nuvarande sidas flödesvy, ingen databas.
  s = setup(); s.ctx.saFunkar();
  h = nbsp(s.nod('vy').innerHTML);
  const flode = read('src/layout.html').match(/<section id="view-flow"[\s\S]*?\n<\/section>/)[0];
  const texter = (x) => [...x.replace(/<[^>]+>/g, '\n').split('\n')].map((t) => t.trim()).filter((t) => t.length > 1);
  for (const t of texter(flode)) assert(h.includes(t.replace(/&amp;/g, '&')), `"${t}" finns i Så funkar Zeus`);
  assert.equal(s.fragor.length + s.anrop.length, 0, 'ingen databas');
  // 303 (#516): läskontrakten godtar de borttagna leverantörerna (raderna finns i drift tills migrationen har körts),
  // men formulären erbjuder dem inte; en rad som fortfarande bär en av dem visar sitt värde.
  {
    const ny = s.ctx.instFalt('zeus_routing', 'provider', { provider: 'anthropic' }, true, U(1));
    const gammal = s.ctx.instFalt('zeus_routing', 'provider', { provider: 'nebius' }, true, U(1));
    assert(ny.includes('value="anthropic" selected') && !ny.includes('deepinfra') && !ny.includes('nebius'), 'routningen erbjuder inte de borttagna');
    assert(gammal.includes('value="nebius" selected') && !gammal.includes('deepinfra'), 'en kvarvarande rad visar sitt värde');
    const lista = s.ctx.instFalt('zeus_workspaces', 'tillatna_leverantorer', { tillatna_leverantorer: ['anthropic', 'deepinfra'] }, true, U(1));
    assert(lista.includes('value="deepinfra" selected') && !lista.includes('nebius'), 'arbetsytans lista visar bara en borttagen som redan står där');
  }
  console.log('test-v3-installningar: ok');
})().catch((e) => { console.error(e); process.exit(1); });
