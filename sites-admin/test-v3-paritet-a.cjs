// Kommandobryggan v3 paritet A: Hem får Beställ (zeus_bestallning_skapa), Vad händer nu, förloppet
// från beställning till leverans och tidsloggen (zeus_tidslogg). Beslutskön besvarar beställningar
// (zeus_bygg_*), eskaleringar (zeus_eskalering_svara) och agenternas godkännanden (agent_approvals)
// i v3. Varje rad och varje svar prövas mot kontraktet; okänt visas som okänt; text escapas.
// Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00', SHA = 'a'.repeat(64);

const paritet = JSON.parse(read('v3/PARITET.json')).rader;
for (const id of ['hem.bestall', 'oversikt.vad-hander', 'oversikt.bestallning-till-leverans', 'oversikt.tidslogg', 'uppdrag.bestallningar', 'uppdrag.eskaleringar', 'kor.godkannanden'])
  assert.equal(paritet.find((r) => r.id === id)?.status, 'byggd', id + ' är byggd');
assert(!/'\/v2\/#tasks'/.test(html), 'beslutskön skickar inte längre till /v2/#tasks');
assert(!/service_role|sb_secret_/.test(html), 'inga serverroller i sidan');

const best = (n, status, extra = {}) => ({ bestallning_id: U(n), titel: 'Beställning ' + n, status, ronder_max: 3, ronder: 1, bedomning_id: null, utlatande_version: null, utlatande_kod: null, sakerhet: null, sha: null, godkannande_id: null, godkannande_status: null, budget_sek: null, bygguppdrag: 0, forbrukat_sek: 1.5, branch: null, commit_sha: null, tester_ok: null, kvitto_at: null, oppna_eskaleringar: 0, created_at: T, updated_at: T, ...extra });
const bestallningar = [
  best(10, 'vantar_godkannande', { titel: '<i>Rapportvy</i>', bedomning_id: U(11), sha: SHA, utlatande_version: 2, utlatande_kod: 'KÖR' }),
  best(12, 'godkand', { godkannande_id: U(13), godkannande_status: 'giltig', budget_sek: 20 }),
  best(14, 'levererad', { commit_sha: 'abc', tester_ok: true }),
  best(15, 'stoppad', { titel: 'Stoppad sak' }),
];
const eskaleringar = [{ eskalering_id: U(20), bestallning_id: U(12), titel: 'Beställning 12', task_id: null, kod: 'budget_slut', fraga: 'Fortsätt?', created_at: T }];
const ko = [
  { kalla: 'bestallning', id: U(10), niva: 'zeus', project_id: null, projekt: null, rubrik: '<i>Rapportvy</i>', beskrivning: 'Utlåtande KÖR', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_bygg_godkann' },
  { kalla: 'eskalering', id: U(20), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Eskalering: budget_slut', beskrivning: 'Fortsätt?', prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_eskalering_svara' },
  { kalla: 'godkannande', id: U(30), niva: 'projekt', project_id: U(9), projekt: 'Cell', rubrik: '<script>skicka</script>', beskrivning: 'Skicka mejlet', prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'agent_approvals' },
];
const katalog = [
  { id: 'ekonom', namn: 'Ekonom <b>', roll: 'expert', beskrivning: 'Räknar', aktiv: true, tillatna_arbetsytor: ['zeus'] },
  { id: 'pausad', namn: 'Pausad', roll: 'expert', beskrivning: 'Av', aktiv: false, tillatna_arbetsytor: ['zeus'] },
  { id: 'domare', namn: 'Domaren', roll: 'domare', beskrivning: 'Sammanfattar', aktiv: true, tillatna_arbetsytor: ['zeus'] },
];
const tidslogg = [{ id: 't1', datum: '2026-11-01', minuter: 45, vad: '<b>Granskning</b>', created_at: T }];
const OK = {
  zeus_beslutsko: ko, zeus_cell_ekonomi: [], zeus_audit: [], zeus_rad_katalog: katalog,
  agent_tasks: [{ id: 'a', status: 'running' }, { id: 'b', status: 'pending' }],
  agent_schedules: [{ id: 's', name: 'Natt <x>', enabled: true, run_at: '03:00:00', run_dow: null, run_dom: null, last_run_on: null }],
  zeus_installningar: [{ nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: T }],
  zeus_bestallning_status: bestallningar, zeus_eskaleringar_oppna: eskaleringar, zeus_tidslogg: tidslogg, zeus_agartid_vecka: [],
};

function setup(data, { svar = {}, fel = {}, trappa = [] } = {}) {
  const noder = new Map(), rpc = [], skriv = [];
  let ja = true;
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { tabell, ops: [] };
    const kedja = new Proxy({}, { get: (_, op) => op === 'then'
      ? (f, r) => {
        let res;
        if (fel[tabell]) res = { data: null, error: { message: 'nej' } };
        else if (q.ops.some(([o]) => o === 'insert' || o === 'update')) { skriv.push(q); res = svar[tabell] ? svar[tabell](q) : { data: null, error: { message: 'nej' } }; }
        else res = { data: data[tabell] || [], error: null };
        return Promise.resolve(res).then(f, r);
      }
      : (...a) => { q.ops.push([op, ...a]); return kedja; } });
    return kedja;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => { rpc.push([n, a]); if (n === 'board_ladder_status') return { data: trappa, error: null }; return svar[n] ? svar[n](a) : { data: null, error: { message: 'nej' } }; },
  };
  const ctx = { createClient: () => sb, confirm: () => ja, crypto: { randomUUID: () => U(77) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyHem=vyHem;this.vyBeslut=vyBeslut;this.hemBestall=hemBestall;this.hemLoggaTid=hemLoggaTid;this.levGodkannande=levGodkannande;this.utvAtgard=utvAtgard;this.utvFormular=utvFormular;this.levData=()=>levData;this.hemHanderNu=hemHanderNu;this.veckansMandag=veckansMandag;', ctx);
  return { ctx, nod, rpc, skriv, setJa: (v) => { ja = v; } };
}
const bocka = (s, ids) => { s.nod('hemBestallForm').querySelectorAll = () => ids.map((value) => ({ value })); };

(async () => {
  // ---- Hem ----
  let s = setup(OK);
  await s.ctx.vyHem();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Vad händer nu') && h.includes('2 uppdrag körs eller väntar') && h.includes('Nödstopp är av') && h.includes('Natt &lt;x&gt;'), 'vad händer nu ur sina källor, escapat');
  assert(h.includes('Vad ska Zeus leverera?') && h.includes('id="hemBestallForm"') && h.includes('value="ekonom"') && h.includes('Ekonom &lt;b&gt;') && !h.includes('value="pausad"'), 'Beställ visar bara tillgängliga expertgranskningar');
  assert(h.includes('Beställning till leverans') && h.includes('&lt;i&gt;Rapportvy&lt;/i&gt;') && !h.includes('<i>Rapportvy') && h.includes('Steg 4 av 5: Ditt versionsgodkännande') && h.includes('Steg 5 av 5: Bygge och leverans') && !h.includes('Stoppad sak'), 'förloppet per beställning, stoppade syns inte');
  assert(h.includes('3 beställningar · 1 levererade'), 'förloppet räknar');
  assert(h.includes('Tidslogg') && h.includes('&lt;b&gt;Granskning') && h.includes('Registrerad tid denna vecka: 0 min') && h.includes('id="hemTidForm"'), 'tidsloggen visas escapad med veckans tid');

  const vecka = s.ctx.veckansMandag();
  s = setup({ ...OK, zeus_agartid_vecka: [{ vecka, minuter: 365 }] }, { trappa: [{ step: 4, next_step: 5, next_threshold: 75000, net_this_month: 1234 }] });
  await s.ctx.vyHem();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Registrerad tid denna vecka: 365 min') && !h.includes('av 300 min'), 'tid över den gamla gränsen visas som registrerad tid');
  assert(h.includes('Netto denna månad · Board OS') && h.includes('1 234 kr') && h.includes('rätt att föreslå kvartalsmål') && !h.includes('75 000 kr') && !h.includes('Nästa Board OS-steg'), 'ekonomitalet och styrelsens kvartalsförslagsrätt visas utan det tidigare portföljmålet');
  s = setup(OK, { trappa: [{ step: 2, next_step: 3, next_threshold: 24000, net_this_month: 1234 }] });
  await s.ctx.vyHem();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Nästa Board OS-steg: 24 000 kr i månaden'), 'tidigare Board OS-steg använder aktuell tröskel från datakällan');

  // Okänt är okänt: läsfel och rader som bryter kontraktet.
  s = setup({ ...OK, zeus_tidslogg: [{ ...tidslogg[0], minuter: 0, vad: 'Fel rad' }], zeus_rad_katalog: [{ id: 'X Y', namn: 'Fel' }] }, { fel: { agent_tasks: true, agent_schedules: true, zeus_installningar: true, zeus_bestallning_status: true, zeus_agartid_vecka: true } });
  await s.ctx.vyHem();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('Fel rad') && /Okänt: zeus_tidslogg/.test(h), 'en tidsloggrad som bryter kontraktet visas aldrig');
  assert(!h.includes('id="hemBestallForm"') && h.includes('Okänt: expertgranskningarna kunde inte läsas'), 'utan verifierad katalog finns inget beställformulär');
  assert(!h.includes('Inget arbete pågår') && !h.includes('Nödstopp är av') && !h.includes('Ingen schemalagd körning') && (h.match(/Okänt:/g) || []).length >= 6, 'läsfel visas som okänt');
  assert(h.includes('Registrerad tid denna vecka: okänd') && h.includes('Beställningarna är okända, inte tomma'), 'vecka och förlopp okända');
  // Hem visar delarna även när beslutskön inte kan läsas.
  s = setup(OK, { fel: { zeus_beslutsko: true } });
  await s.ctx.vyHem();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('role="alert"') && h.includes('Vad händer nu') && h.includes('id="hemBestallForm"'), 'Hem visar beställ och nuläge när kön inte kan läsas');

  // Beställ: kontrollerade argument, bekräftelse, klart först när svaret följer kontraktet.
  const skapaOk = (a) => ({ data: { bestallning_id: U(40), rad_id: U(41), mapp: 'x', experter: a.p_skills.length, status: 'utvardering' }, error: null });
  s = setup(OK, { svar: { zeus_bestallning_skapa: skapaOk } });
  await s.ctx.vyHem();
  s.nod('hemBestallTitel').value = '  Rapportvy  '; s.nod('hemBestallFraga').value = 'Bygg en rapportvy för ägaren';
  bocka(s, ['pausad']); await s.ctx.hemBestall();
  bocka(s, []); await s.ctx.hemBestall();
  bocka(s, ['ekonom']); s.nod('hemBestallFraga').value = '[RÅD] smyg in en märkning'; await s.ctx.hemBestall();
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_bestallning_skapa').length, 0, 'ogiltiga beställningar stoppas före anropet');
  s.nod('hemBestallFraga').value = 'Bygg en rapportvy för ägaren';
  s.setJa(false); await s.ctx.hemBestall();
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_bestallning_skapa').length, 0, 'nej i bekräftelsen skickar inget');
  s.setJa(true); assert.equal(await s.ctx.hemBestall(), true);
  assert.deepEqual(s.rpc.filter(([n]) => n === 'zeus_bestallning_skapa'), [['zeus_bestallning_skapa', { p_titel: 'Rapportvy', p_fraga: 'Bygg en rapportvy för ägaren', p_skills: ['ekonom'] }]]);
  s = setup(OK, { svar: { zeus_bestallning_skapa: () => ({ data: { bestallning_id: 'fel' }, error: null }) } });
  await s.ctx.vyHem();
  s.nod('hemBestallTitel').value = 'Rapportvy'; s.nod('hemBestallFraga').value = 'Bygg en rapportvy för ägaren'; bocka(s, ['ekonom']);
  assert.equal(await s.ctx.hemBestall(), false, 'ett svar som bryter kontraktet räknas inte som klart');
  assert.equal(await s.ctx.hemBestall(), false);
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_bestallning_skapa').length, 1, 'efter ett obekräftat svar spärras nya försök');
  assert(nbsp(s.nod('hemBestallStatus').textContent).includes('kunde inte bekräftas'));

  // Tidslogg: insert med minuter och vad, svaret prövas mot radkontraktet.
  s = setup(OK, { svar: { zeus_tidslogg: (q) => { const r = q.ops.find(([o]) => o === 'insert')[1]; return { data: { id: 't2', datum: '2026-11-02', created_at: T, ...r }, error: null }; } } });
  await s.ctx.vyHem();
  s.nod('hemTidMinuter').value = '0'; await s.ctx.hemLoggaTid();
  s.nod('hemTidMinuter').value = '30'; s.nod('hemTidVad').value = 'x'.repeat(501); await s.ctx.hemLoggaTid();
  assert.equal(s.skriv.length, 0, 'ogiltig tid stoppas före skrivningen');
  s.nod('hemTidVad').value = ' Möte '; assert.equal(await s.ctx.hemLoggaTid(), true);
  assert.deepEqual(JSON.parse(JSON.stringify(s.skriv[0].ops.find(([o]) => o === 'insert'))), ['insert', { minuter: 30, vad: 'Möte' }]);
  assert.equal(s.skriv[0].tabell, 'zeus_tidslogg');
  s = setup(OK, { svar: { zeus_tidslogg: () => ({ data: { id: 't2', datum: '2026-11-02', minuter: 31, vad: null, created_at: T }, error: null }) } });
  await s.ctx.vyHem();
  s.nod('hemTidMinuter').value = '30';
  assert.equal(await s.ctx.hemLoggaTid(), false, 'ett svar som inte är exakt posten räknas inte');
  assert.equal(await s.ctx.hemLoggaTid(), false); assert.equal(s.skriv.length, 1, 'obekräftad post spärrar nya försök');

  // ---- Beslutskön ----
  s = setup(OK, { svar: {
    zeus_eskalering_svara: (a) => ({ data: { eskalering_id: a.p_id, svar: a.p_svar, status: 'godkand' }, error: null }),
    zeus_bygg_godkann: (a) => ({ data: { id: U(50), status: 'giltig', utlatande_kod: 'KÖR' }, error: null }),
    zeus_bygg_starta: () => ({ data: null, error: { message: 'nej' } }),
    agent_approvals: (q) => ({ data: [{ id: q.ops.find(([o, k]) => o === 'eq' && k === 'id')[2], status: q.ops.find(([o]) => o === 'update')[1].status }], error: null }),
  } });
  await s.ctx.vyBeslut();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('/v2/#tasks') && !h.includes('Svara i nuvarande sida'), 'de tre köerna besvaras i v3');
  assert(h.includes('data-lev-form="godkann" data-id="' + U(11) + '" data-sha="' + SHA + '"'), 'beställningen godkänns på raden i kön');
  assert(h.includes('data-lev-atgard="fortsatt" data-id="' + U(20) + '"') && h.includes('data-lev-atgard="esk-stoppa"'), 'eskaleringen besvaras på raden');
  assert(h.includes('data-lev-godk="approved" data-id="' + U(30) + '"') && h.includes('data-lev-godk="rejected"') && h.includes('&lt;script&gt;skicka') && !h.includes('<script>skicka'), 'agentens godkännande på raden, escapat');
  assert(h.includes('Beställningar och bygge') && h.includes('data-lev-form="starta" data-id="' + U(13) + '"') && h.includes('data-lev-atgard="aterkalla"'), 'godkända beställningar startas under kön');
  assert(!h.includes('data-utv-'), 'kön använder sina egna attribut, inte Utvecklings');
  assert(h.includes('id="beslutStatus"'));

  // Eskalering: zeus_eskalering_svara med kontrollerade argument och kontrollerat svar.
  assert.equal(await s.ctx.utvAtgard('fortsatt', U(99), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus'), false, 'okänd eskalering skickas inte');
  assert.equal(await s.ctx.utvAtgard('fortsatt', U(20), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus'), true);
  assert.deepEqual(s.rpc.filter(([n]) => n === 'zeus_eskalering_svara'), [['zeus_eskalering_svara', { p_id: U(20), p_svar: 'fortsatt', p_kommentar: null }]]);
  // Bygg-godkännande: exakt version och sha ur kontrakterad rad.
  const form = (typ, ds, falt) => ({ dataset: { levForm: typ, ...ds }, querySelector: (q) => ({ value: falt[q.match(/name="(\w+)"/)[1]] ?? '' }) });
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: 'b'.repeat(64) }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '12' }), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus');
  await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '900' }), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus');
  assert.equal(s.rpc.filter(([n]) => n === 'zeus_bygg_godkann').length, 0, 'fel sha eller budget över taket skickas inte');
  assert.equal(await s.ctx.utvFormular(form('godkann', { id: U(11), sha: SHA }, { omfattning: 'Bygg rapportvyn enligt utlåtandet', budget: '12' }), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus'), true);
  assert.deepEqual(s.rpc.filter(([n]) => n === 'zeus_bygg_godkann'), [['zeus_bygg_godkann', { p_bedomning_id: U(11), p_sha: SHA, p_omfattning: 'Bygg rapportvyn enligt utlåtandet', p_budget_sek: 12, p_motivering: null }]]);
  assert.equal(await s.ctx.utvFormular(form('starta', { id: U(13) }, { mal: 'Leverera rapportvyn', budget: '15' }), s.ctx.levData(), s.ctx.vyBeslut, 'beslutStatus'), false, 'ett fel från databasen räknas inte som startat');

  // Agentens godkännande: bekräftelse, bara väntande rad, svaret ska vara exakt raden.
  assert.equal(await s.ctx.levGodkannande(U(99), 'approved'), false, 'en rad som inte står i kön skrivs inte');
  assert.equal(await s.ctx.levGodkannande(U(30), 'kanske'), false);
  s.setJa(false); assert.equal(await s.ctx.levGodkannande(U(30), 'approved'), false);
  assert.equal(s.skriv.length, 0, 'inget skrivs utan ägarens bekräftelse');
  s.setJa(true); assert.equal(await s.ctx.levGodkannande(U(30), 'approved'), true);
  const g = s.skriv.find((q) => q.tabell === 'agent_approvals');
  assert.equal(g.ops.find(([o]) => o === 'update')[1].status, 'approved');
  assert(g.ops.some(([o, k, v]) => o === 'eq' && k === 'id' && v === U(30)) && g.ops.some(([o, k, v]) => o === 'eq' && k === 'status' && v === 'pending'), 'bara den väntande raden');
  s = setup(OK, { svar: { agent_approvals: () => ({ data: [], error: null }) } });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.levGodkannande(U(30), 'rejected'), false, 'ingen bekräftad rad räknas inte som klart');
  assert(nbsp(s.nod('beslutStatus').textContent).includes('kunde inte bekräftas'));

  // Läsfel i beställningarna: raden i kön visar okänt och inga knappar.
  s = setup({ ...OK, zeus_eskaleringar_oppna: [{ ...eskaleringar[0], kod: 'påhittad' }] }, { fel: { zeus_bestallning_status: true } });
  await s.ctx.vyBeslut();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!h.includes('data-lev-form') && !h.includes('data-lev-atgard') && (h.match(/Okänt:/g) || []).length >= 3, 'okänt underlag ger inga knappar');
  console.log('test-v3-paritet-a: ok');
})().catch((e) => { console.error(e); process.exit(1); });
