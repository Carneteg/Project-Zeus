// Kommandobryggan v3 skiva 2b: Zeus · systemet → Växeln och leverantörer.
// Nyckellistorna är desamma som i nuvarande sida (01-keys.js); ett nyckelvärde visas aldrig och töms innan
// anropet väntas in; bara kontrakterade argument skickas; Sätt först gäller bara en visad rekommendation.
// 510: Kontrollera ger synlig återkoppling vid raden (spärrad knapp, resultat och tid, detaljtext, tidsgräns).
// 248: Kopiera till arbetsyta skickar bara nyckelns och arbetsytornas id, bara till arbetsytor som tillåter
// leverantören, med samma begärans id tills kopieringen är bekräftad, och kontrollerar varje ny rad. Granskningen av
// PR #582: Ersätt nyckel byter i hela gruppen (zeus_nyckel_byt_varde), en ersatt eller trasig nyckel kopieras inte,
// en egen nyckel i målet ersätts bara med Ersätt, och raden visar vilka arbetsytor som delar nyckeln. Qodo på #582:
// gruppbytet är en egen åtgärd (Ersätt i alla arbetsytor) med bekräftelse, Spara krypterat gäller bara valda arbetsytor,
// valet prövas före båda, och låset hålls tills kontrollerna är klara.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

// Samma leverantörer, tjänster och tips som nuvarande sida.
const gammal = read('src/js/01-keys.js'), ny = read('v3/src/js/45-zeus-vaxeln.js');
const varde = (src, namn) => vm.runInNewContext('(' + src.match(new RegExp('const ' + namn + '\\s*=\\s*([^\\n]*?);\\n'))[1] + ')');
assert.deepEqual(varde(ny, 'NYCKEL_LEVERANTORER'), varde(gammal, 'KEY_PROVIDERS'), 'leverantörerna är desamma');
assert.deepEqual(varde(ny, 'NYCKEL_TJANSTER'), varde(gammal, 'KEY_SERVICE_PROVIDERS'), 'tjänsterna är desamma');
assert.deepEqual(varde(ny, 'NYCKEL_TIPS'), varde(gammal, 'KEY_SERVICE_HINTS'), 'tipsen är desamma');

// Nyckelkontrollens svar prövas mot samma obligatoriska fält som kontraktet.
const svarKontrakt = JSON.parse(read('../contracts/nyckelkontroll/response.schema.json'));
assert.deepEqual(svarKontrakt.required, ['contract_version', 'kontrollerade']);
assert(/kontrollSvar:\{type:'object',required:\['contract_version','kontrollerade'\],properties:\{contract_version:\{const:2\}/.test(ny) && svarKontrakt.properties.contract_version.const === 2, 'svarsschemat följer kontraktet');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00';
const HEMLIG = 'sk-hemlig-0123456789abcdef';
const ui = {
  contract_version: 2, write_only: true,
  providers: [{ id: 'anthropic', name: 'Anthropic', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: true }, { id: 'mistral', name: 'Mistral', region: 'us', key_format: 'api_nyckel', personal_data_ok: false, active: true }, { id: 'openai', name: 'OpenAI', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: false }],
  workspaces: [{ id: U(1), name: 'zeus', mandate: 'autonom', monthly_budget_sek: 2500, allowed_providers: ['anthropic', 'mistral'], vaxel_on: true }, { id: U(2), name: 'projekt', mandate: 'forslag', monthly_budget_sek: 500, allowed_providers: ['anthropic'], vaxel_on: true }, { id: U(11), name: 'refraim', mandate: 'forslag', monthly_budget_sek: 0, allowed_providers: ['anthropic', 'mistral', 'moonshot'], vaxel_on: true }],
  keys: [
    { id: U(13), workspace_id: U(1), provider: 'anthropic', label: 'Gammal', last4: 'old1', status: 'working', checked_at: T, rotate_due: false, shared_with: [U(11)], superseded: true },
    { id: U(3), workspace_id: U(1), provider: 'anthropic', label: 'Zeus', last4: 'abcd', status: 'working', checked_at: T, rotate_due: false, shared_with: [], superseded: false },
    { id: U(12), workspace_id: U(1), provider: 'moonshot', label: 'Kimi K3', last4: 'mo12', status: 'working', checked_at: T, rotate_due: false },
    { id: U(4), workspace_id: U(1), provider: 'mistral', label: '<b>Kimi</b>', last4: 'wxyz', status: 'invalid', checked_at: T, rotate_due: false },
    { id: U(5), workspace_id: U(1), provider: 'github', label: 'GH', last4: '1234', status: 'unknown', checked_at: null, rotate_due: false },
    { id: U(6), workspace_id: U(2), provider: 'stripe', label: 'Projekt', last4: '9999', status: 'working', checked_at: T, rotate_due: false },
    { id: U(14), workspace_id: U(11), provider: 'anthropic', label: 'Gammal', last4: 'old1', status: 'working', checked_at: T, rotate_due: false, shared_with: [U(1)], superseded: false },
  ],
  audit: [{ actor_label: 'Ägaren', created_at: T, action_label: 'Nyckel sparad', workspace_name: 'zeus' }, { actor_label: 'Ägaren', created_at: T, action_label: 'Projektets nyckel', workspace_name: 'projekt' }],
};
const vaxel = {
  zeus_vaxel_rekommendation: [{ klass: 'skriva', nuvarande_provider: 'anthropic', nuvarande_model: 'dyr', rekommenderad_provider: 'mistral', rekommenderad_model: 'billig', rekommenderad_kostnad_per_godkant_sek: 0.02, underlag_godkanda: 12 }],
  zeus_routing: [{ id: U(7), klass: 'skriva', ordning: 1, provider: 'anthropic', model: 'dyr', verktyg: [], updated_at: T }],
  zeus_modell_godkannande: [{ klass: 'skriva', provider: 'mistral', model: 'billig', godkand: true, klarade: 9, totalt: 10, kontrollerad_at: T }],
  zeus_provbank_senaste: [
    { klass: 'koda-liten', provider: 'mistral', model: '<i>m</i>', korning: '77-1', godkanda: 3, underkanda: 0, fel: 0, uppgifter: 3, klarar: true, kostnad_sek: 0.42, provad_at: T },
    { klass: 'koda-liten', provider: 'moonshot', model: 'k3', korning: '77-1', godkanda: 1, underkanda: 2, fel: 0, uppgifter: 3, klarar: false, kostnad_sek: 0.3, provad_at: T },
    { klass: 'koda-stor', provider: 'mistral', model: 'q', korning: '77-1', godkanda: 2, underkanda: 0, fel: 1, uppgifter: 3, klarar: false, kostnad_sek: 0.1, provad_at: T },
  ],
  zeus_vaxel_statistik: [{ workspace_id: U(1), klass: 'skriva', provider: 'anthropic', model: 'dyr', anrop: 4, godkanda: 4, underkanda: 0, kostnad_sek: 1.25 }],
  zeus_model_locks: [], zeus_providers: [{ id: 'anthropic', namn: 'Anthropic', region: 'us', nyckelformat: 'api_nyckel', personuppgifter_ok: true, aktiv: true }],
  zeus_model_prices_idag: [], zeus_vaxel_log: [], zeus_workspaces: [{ id: U(1) }],
  zeus_modell_budget_status: [
    { provider: 'anthropic', model: 'claude-opus-5-5', sek_per_mtok_in: 44, sek_per_mtok_out: 220, prognos_liten_sek: 9.5, prognos_stor_sek: 32.8, tak_sek_manad: null, forbrukat_manad_sek: 120.5, kvar_manad_sek: null },
    { provider: 'anthropic', model: 'claude-fable-5-1', sek_per_mtok_in: 110, sek_per_mtok_out: 550, prognos_liten_sek: 23, prognos_stor_sek: 76, tak_sek_manad: 100, forbrukat_manad_sek: 100, kvar_manad_sek: 0 },
  ],
};

// invoke: ersätter nyckelkontrollens svar (en funktion som returnerar ett löfte). timers: samlar tidsgränserna
// i stället för att köra dem, så att provet själv avgör när tiden är ute.
function setup({ sparaFel = false, budgetFel = false, lat = false, invoke = null, timers = null, kopiera = null, uuid = null, data = ui, bekrafta = null, byt = null } = {}) {
  const noder = new Map(), anrop = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', open: false, disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (t) => { const k = { select: () => k, order: () => k, limit: () => k, eq: () => k, maybeSingle: async () => ({ data: (vaxel[t] || [])[0] || null, error: null }), then: (f, r) => Promise.resolve({ data: vaxel[t] || [], error: null }).then(f, r) }; return k; };
  let vantar = null;
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    functions: { invoke: async (n, o) => { anrop.push(['fn', n, JSON.parse(JSON.stringify(o.body))]); if (invoke) return invoke(n, o); return { data: { contract_version: 2, kontrollerade: 3 }, error: null }; } },
    rpc: (n, a) => {
      anrop.push(['rpc', n, a]);
      if (n === 'zeus_contract_version') return Promise.resolve({ data: { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 }, error: null });
      if (n === 'zeus_key_ui_state') return Promise.resolve({ data, error: null });
      if (n === 'zeus_modell_budget_satt') return Promise.resolve(budgetFel ? { data: null, error: { message: 'nej' } } : { data: { leverantor: a.p_provider, modell: a.p_model, tak_sek_manad: a.p_tak_sek_manad }, error: null });
      if (n === 'zeus_nyckel_till_arbetsyta') return Promise.resolve(kopiera ? kopiera(a) : { data: { copied: true, replaced: a.p_ersatt ? 1 : 0, keys: a.p_workspace_ids.map((w) => ({ id: U(8), workspace_id: w, check: true })) }, error: null });
      if (n === 'zeus_nyckel_byt_varde') { vantar = { varde: a.p_secret_value }; return Promise.resolve(byt ? byt(a) : { data: { rotated: true, keys: [{ id: a.p_secret_id, workspace_id: U(1), check: true }, { id: U(9), workspace_id: U(2), check: true }] }, error: null }); }
      if (n === 'zeus_routing_satt_forst') return Promise.resolve({ data: { klass: a.p_klass, forst: a.p_model }, error: null });
      if (n === 'zeus_save_workspace_secret') {
        const svar = () => (sparaFel ? { data: null, error: { message: 'nej' } } : { data: { saved: true }, error: null });
        // Som supabase-js: förfrågan byggs först när then() anropas och läser argumenten då.
        if (lat) return { then: (f, r) => { vantar = { varde: a.p_secret_value, fyllt: nod('nyckelVarde').value }; return Promise.resolve(svar()).then(f, r); } };
        vantar = { varde: a.p_secret_value }; return Promise.resolve(svar());
      }
      return Promise.resolve({ data: null, error: null });
    },
  };
  const stalltTimeout = timers ? (f, ms) => { timers.push({ f, ms }); return timers.length; } : () => {};
  const rensaTimeout = (n) => { if (timers && timers[n - 1]) timers[n - 1].rensad = true; };
  const ctx = { createClient: () => sb, crypto: { randomUUID: uuid || (() => U(99)) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout: stalltTimeout, clearTimeout: rensaTimeout, confirm: (t) => { if (bekrafta) bekrafta.push(t); return true; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Error, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyZeusVaxeln=vyZeusVaxeln;this.sparaNyckel=sparaNyckel;this.kontrolleraNycklar=kontrolleraNycklar;this.sattForst=sattForst;this.sattModellTak=sattModellTak;this.visaNyckelSyfte=visaNyckelSyfte;this.oppnaKopiera=oppnaKopiera;this.kopieraNyckel=kopieraNyckel;', ctx);
  return { ctx, nod, anrop, vantar: () => vantar };
}
const formular = (s, lev, namn, varde, ws = [U(1)]) => {
  s.nod('nyckelLev').value = lev; s.nod('nyckelNamn').value = namn; s.nod('nyckelVarde').value = varde;
  s.nod('nyckelForm').querySelectorAll = () => ws.map((value) => ({ value }));
};
const tick = () => new Promise((klar) => setImmediate(klar));

(async () => {
  let s = setup();
  await s.ctx.vyZeusVaxeln();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Fungerar') && h.includes('Fel nyckel') && h.includes('data-nyckel-kontroll="' + U(5) + '"'), 'nyckelstatus per leverantör');
  assert(!h.includes('Projektets nyckel') && !h.includes(U(6)), 'bara Zeus arbetsyta visas');
  assert(h.includes('value="openai" disabled') || h.includes('<option value="openai" disabled'), 'avstängd leverantör kan inte väljas');
  assert(h.includes('Sätt först') && h.includes('mistral / billig') && h.includes('9 av 10'), 'växeln visar rekommendation och godkännande');
  // 293: provbänken visas per klass och modell. Ett anrop som föll är varken godkänt eller underkänt.
  assert(h.includes('Provbänken: kodning per modell') && h.includes('mistral / &lt;i&gt;m&lt;/i&gt;') && h.includes('3 av 3') && h.includes('>Klarar proven<'), 'provbänken visar den som klarar proven, escapad');
  assert(h.includes('>Klarar inte proven<') && h.includes('Inte prövad fullt ut (1 anrop föll)'), 'underkänd och ofullständigt prövad hålls isär');

  // 225: DeepSeek och Xiaomi MiMo finns i rullgardinen med vänliga namn, och syftet står vid fältet. Qodo är borttagen (303).
  assert(!h.includes('<option value="qodo"') && !h.includes('data-nyckel-lagg="qodo"'), 'qodo går inte att välja');
  for (const [id, namn] of [['deepseek', 'DeepSeek (V4.1 Flash)'], ['xiaomi_mimo', 'Xiaomi MiMo (V2.6-Pro)']]) {
    assert(new RegExp('<option value="' + id + '"[^>]*>' + namn.replace(/[()]/g, '\\$&')).test(h), 'rullgardinen har ' + namn);
  }
  assert(/<p class="dampad nyckel-syfte" id="nyckelSyfte" role="status">[^<]+<\/p>/.test(h), 'syftet för det förvalda valet står där från början');
  assert(h.includes('<details id="nyckelFormular" class="nyckel-sektion">') && h.includes('<details class="nyckel-sektion"><summary>Ändringslogg'), 'sektionerna är tydliga hopfällbara rutor');
  assert(/<span class="nyckel-lage"><span class="chip hog">Saknas<\/span><button type="button" data-nyckel-lagg="anthropic">|data-nyckel-lagg="mistral">Ersätt nyckel<\/button>(<button type="button" data-nyckel-kopiera="[^"]+">Kopiera till arbetsyta<\/button>)?<\/span><\/div>/.test(h), 'knappen ligger i linje med statusbrickan');
  assert(h.includes('<span class="chip hog">Saknas</span>') && h.includes('<span class="chip projekt">Fungerar</span>') && h.includes('<span class="chip fel">Fel nyckel</span>'), 'statusbrickan har färg efter status');
  // Tobias 2026-11-12: Fel nyckel och Saldo slut kan kontrolleras igen (t.ex. efter påfyllda krediter), bredvid Ersätt nyckel.
  assert(h.includes('<button type="button" id="nyckelKnapp-' + U(4) + '" data-nyckel-kontroll="' + U(4) + '">Kontrollera</button><button type="button" data-nyckel-lagg="mistral">Ersätt nyckel</button>'), 'Fel nyckel: Kontrollera bredvid Ersätt nyckel');
  {
    const slut = setup({ data: { ...ui, keys: ui.keys.map((k) => (k.id === U(4) ? { ...k, status: 'exhausted' } : k)) } });
    await slut.ctx.vyZeusVaxeln();
    const hs = nbsp(slut.nod('vy').innerHTML);
    assert(hs.includes('<span class="chip fel">Saldo slut</span>') && hs.includes('data-nyckel-kontroll="' + U(4) + '">Kontrollera</button><button type="button" data-nyckel-lagg="mistral">Ersätt nyckel</button>'), 'Saldo slut: Kontrollera bredvid Ersätt nyckel');
    assert(!hs.includes('data-nyckel-kopiera="' + U(4) + '"'), 'en nyckel med Saldo slut kopieras fortfarande inte');
    assert.equal(await slut.ctx.kontrolleraNycklar(U(4)), true);
    assert.deepEqual(slut.anrop.filter((x) => x[0] === 'fn').map((x) => x[2]), [{ contract_version: 2, secret_id: U(4) }], 'kontrollen gäller nyckeln med Saldo slut');
  }
  assert(!h.includes('data-nyckel-kontroll="' + U(3) + '"'), 'en fungerande nyckel har ingen Kontrollera-knapp vid raden');
  for (const [id, ord] of [['deepseek', 'stora volymer'], ['xiaomi_mimo', 'Komplexa uppgifter']]) {
    s.nod('nyckelLev').value = id; s.ctx.visaNyckelSyfte();
    assert(s.nod('nyckelSyfte').textContent.includes(ord), 'syftet för ' + id + ' visas när det väljs');
  }
  // Rullgardinens lista är läsbar i båda temana: temats färgschema, yta och text; inaktiverade val dämpade.
  const css = read('v3/src/css/01-base.css');
  assert(html.includes(css.trim().slice(0, 200)), 'baskoden är inbyggd i sidan');
  assert(css.includes(':root[data-theme="dark"] select{color-scheme:dark}') && css.includes(':root:not([data-theme="light"]) select{color-scheme:dark}'), 'select följer mörkt tema (color-scheme dark)');
  assert(css.includes('select option,select optgroup{background-color:var(--yta);color:var(--text)}'), 'valen har temats yta och text');
  assert(css.includes('select option:disabled{color:var(--dampad)}'), 'inaktiverade val är dämpade men läsbara');

  // Spara: kontrakterade argument, fältet töms före svaret, sedan kontroll.
  formular(s, 'mistral', 'Ny', HEMLIG);
  await s.ctx.sparaNyckel();
  const spar = s.anrop.filter((a) => a[1] === 'zeus_save_workspace_secret');
  assert.equal(spar.length, 1);
  assert.equal(s.vantar().varde, HEMLIG, 'nyckeln skickades');
  assert.equal(spar[0][2].p_secret_value, HEMLIG, 'klientens egen kopia muteras inte efter anropet');
  assert(/sb\.rpc\('zeus_save_workspace_secret',\{[^}]*p_secret_value:args\.p_secret_value[^}]*\}\);\n\s*varde='';args\.p_secret_value='';/.test(ny), 'en egen kopia skickas, sedan töms de lokala argumenten');
  assert(/finally\{varde='';args\.p_secret_value='';/.test(ny), 'de lokala argumenten töms även vid fel');
  assert.equal(s.nod('nyckelVarde').value, '', 'fältet töms');
  assert.deepEqual(spar[0][2].p_workspace_ids, [U(1)]);
  assert(s.anrop.some((a) => a[0] === 'fn' && a[1] === 'nyckelkontroll'), 'kontroll efter sparande');
  assert(!nbsp(s.nod('vy').innerHTML).includes(HEMLIG), 'nyckeln visas aldrig');

  // Lat klient (som supabase-js): argumenten läses först vid then(). Nyckeln ska ändå komma fram, och fältet vara tomt då.
  s = setup({ lat: true }); await s.ctx.vyZeusVaxeln();
  formular(s, 'mistral', 'Ny', HEMLIG);
  await s.ctx.sparaNyckel();
  assert.equal(s.anrop.filter((a) => a[1] === 'zeus_save_workspace_secret').length, 1);
  assert(s.vantar(), 'den lata förfrågan skickades');
  assert.equal(s.vantar().varde, HEMLIG, 'nyckeln kommer fram fast förfrågan byggs lat');
  assert.equal(s.vantar().fyllt, '', 'fältet är tomt redan när förfrågan skickas');
  assert.equal(s.nod('nyckelVarde').value, '', 'fältet töms');
  assert(!s.nod('nyckelSpara').textContent.includes('kunde inte bekräftas'), 'sparandet bekräftas');
  assert(s.anrop.some((a) => a[0] === 'fn' && a[1] === 'nyckelkontroll'), 'kontroll efter lat sparande');

  // Stoppas före anropet: för kort, inte tillåten, okänd arbetsyta, trasig Vertex-JSON.
  s = setup(); await s.ctx.vyZeusVaxeln();
  for (const [lev, v, ws] of [['mistral', 'kort', [U(1)]], ['openai', HEMLIG, [U(1)]], ['mistral', HEMLIG, [U(2)]], ['gemini_vertex_eu', '{"type":"x"}', [U(1)]], ['anthropic', 'kort', [U(1)]]]) {
    formular(s, lev, 'Namn', v, ws); await s.ctx.sparaNyckel();
  }
  assert(!s.anrop.some((a) => a[1] === 'zeus_save_workspace_secret' || a[1] === 'zeus_nyckel_byt_varde'), 'ogiltiga nycklar skickas aldrig');

  // Ett sparande som inte bekräftas visas inte som klart.
  s = setup({ sparaFel: true }); await s.ctx.vyZeusVaxeln();
  formular(s, 'mistral', 'Ny', HEMLIG); await s.ctx.sparaNyckel();
  assert(s.nod('nyckelSpara').textContent.includes('kunde inte bekräftas') && s.nod('nyckelVarde').value === '');

  // Kontroll av en okänd nyckel skickas inte; en känd får sitt id.
  s = setup(); await s.ctx.vyZeusVaxeln();
  assert.equal(await s.ctx.kontrolleraNycklar(U(77)), false);
  await s.ctx.kontrolleraNycklar(U(5));
  assert.deepEqual(s.anrop.filter((a) => a[0] === 'fn').map((a) => a[2]), [{ contract_version: 2, secret_id: U(5) }]);

  // 510: knappen vid raden är spärrad och visar Kontrollerar… under anropet, och återställs efteråt.
  // Raden visar resultat och tid direkt efteråt, och probens detaljtext visas utan nyckeldata.
  assert(h.includes('id="nyckelKnapp-' + U(5) + '"') && h.includes('id="nyckelSvar-' + U(5) + '"'), 'raden har en egen knapp och ett eget svarsfält');
  const knappId = 'nyckelKnapp-' + U(5), svarId = 'nyckelSvar-' + U(5);
  let svara;
  const timers = [];
  s = setup({ timers, invoke: () => new Promise((klar) => { svara = klar; }) });
  await s.ctx.vyZeusVaxeln();
  const pagar = s.ctx.kontrolleraNycklar(U(5));
  await tick();
  assert.equal(s.nod(knappId).disabled, true, 'knappen är spärrad under anropet');
  assert.equal(s.nod(knappId).textContent, 'Kontrollerar…', 'knappen visar Kontrollerar…');
  assert.equal(s.nod('nyckelStatus').textContent, 'Kontrollerar…');
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), false, 'en andra kontroll under anropet avvisas');
  assert.equal(s.anrop.filter((a) => a[0] === 'fn').length, 1, 'bara ett anrop skickas');
  assert.equal(timers.length, 1, 'anropet har en tidsgräns');
  assert(timers[0].ms > 0 && timers[0].ms <= 60000, 'tidsgränsen är rimlig');
  svara({
    data: {
      contract_version: 2, kontrollerade: 1,
      resultat: [{ secret_id: U(5), provider: 'github', status: 'fel_nyckel', detalj: 'github: nyckeln avvisades (401) för ' + HEMLIG + ' Bearer ' + HEMLIG + ' ' + 'A1b2C3d4E5f6G7h8I9j0K1l2M3n4' }],
    }, error: null,
  });
  assert.equal(await pagar, true, 'kontrollen lyckades');
  assert.equal(timers[0].rensad, true, 'tidsgränsen rensas när anropet svarar');
  assert.equal(s.nod(knappId).disabled, false, 'knappen är fri igen');
  assert.equal(s.nod(knappId).textContent, 'Kontrollera', 'knappens text är återställd');
  let rad = nbsp(s.nod(svarId).textContent);
  assert(rad.includes('Fel nyckel'), 'raden visar resultatet');
  assert(/\d{1,2}:\d{2}/.test(rad), 'raden visar tiden');
  assert(rad.includes('nyckeln avvisades (401)'), 'probens detaljtext visas vid raden');
  assert(!rad.includes(HEMLIG) && !rad.includes('hemlig-0123') && !rad.includes('A1b2C3d4E5f6G7h8I9j0K1l2M3n4') && !/Bearer sk/.test(rad), 'detaljtexten innehåller aldrig nyckelvärden');
  assert(s.nod('nyckelStatus').textContent.includes('Fel nyckel'), 'statusraden följer med');
  // Efter omritningen ligger resultatet kvar vid raden.
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('id="' + svarId + '"') && h.includes('nyckeln avvisades (401)') && !h.includes(HEMLIG), 'resultatet står kvar vid raden efter omritning');
  // P2: omritningen var 20:e sekund kan landa mitt i anropet. Raden ritas då spärrad med Kontrollerar…,
  // inte som en klickbar knapp vars klick ignoreras, och det gamla resultatet är borta.
  const knappHtml = (html, id) => (html.match(new RegExp('<button[^>]*id="' + id + '"[^>]*>[^<]*</button>')) || [''])[0];
  let svara2, forsta = true;
  s = setup({ timers: [], invoke: () => (forsta ? (forsta = false, Promise.resolve({ data: { contract_version: 2, kontrollerade: 1 }, error: null })) : new Promise((klar) => { svara2 = klar; })) });
  await s.ctx.vyZeusVaxeln();
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), true);
  assert(nbsp(s.nod(svarId).textContent).includes('Kontroll klar'), 'ett första resultat finns vid raden');
  const mitt = s.ctx.kontrolleraNycklar(U(5));
  await tick();
  assert.equal(s.nod(svarId).textContent, '', 'det gamla resultatet töms när en ny kontroll startar');
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  let k = knappHtml(h, knappId);
  assert(/ disabled>Kontrollerar…<\/button>$/.test(k), 'omritad mitt i anropet: knappen är spärrad och visar Kontrollerar… (' + k + ')');
  assert(!/<span class="dampad nyckel-svar" role="status" id="[^"]+">Kontroll klar/.test(h), 'omritningen visar inte det gamla resultatet');
  assert(h.includes('id="nyckelStatus">Kontrollerar…<'), 'statusraden visar Kontrollerar… efter omritningen');
  svara2({ data: { contract_version: 2, kontrollerade: 1 }, error: null });
  assert.equal(await mitt, true);
  await s.ctx.vyZeusVaxeln();
  k = knappHtml(nbsp(s.nod('vy').innerHTML), knappId);
  assert(/[^d]>Kontrollera<\/button>$/.test(k) && !k.includes('disabled'), 'efter anropet ritas knappen klickbar igen (' + k + ')');
  // Kontrollera alla: både den knappen och radernas knappar ritas spärrade mitt i anropet och släpps efteråt.
  let svara3;
  s = setup({ timers: [], invoke: () => new Promise((klar) => { svara3 = klar; }) });
  await s.ctx.vyZeusVaxeln();
  const allaPagar = s.ctx.kontrolleraNycklar(null);
  await tick();
  assert.equal(s.nod(knappId).disabled, true, 'radens knapp spärras när alla kontrolleras');
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(/ disabled>Kontrollerar…<\/button>$/.test(knappHtml(h, 'nyckelKnappAlla')), 'Kontrollera alla ritas spärrad mitt i anropet');
  assert(/ disabled>Kontrollerar…<\/button>$/.test(knappHtml(h, knappId)), 'radens knapp ritas spärrad medan alla kontrolleras');
  svara3({ data: { contract_version: 2, kontrollerade: 3 }, error: null });
  assert.equal(await allaPagar, true);
  assert.equal(s.nod(knappId).disabled, false, 'radens knapp släpps efter Kontrollera alla');
  assert.equal(s.nod(knappId).textContent, 'Kontrollera');
  assert.equal(s.nod('nyckelKnappAlla').textContent, 'Kontrollera alla nycklar');
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(!knappHtml(h, 'nyckelKnappAlla').includes('disabled') && !knappHtml(h, knappId).includes('disabled'), 'efteråt ritas båda klickbara');
  // Utan detaljtext i svaret visas ändå resultat och tid.
  s = setup(); await s.ctx.vyZeusVaxeln();
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), true);
  rad = nbsp(s.nod(svarId).textContent);
  assert(rad.includes('Kontroll klar') && /\d{1,2}:\d{2}/.test(rad), 'resultat och tid även utan detaljtext');

  // 510: ett anrop som inte svarar ger ett synligt fel vid raden efter tidsgränsen, och nyckelUpptagen återställs.
  const tider = [];
  s = setup({ timers: tider, invoke: () => new Promise(() => {}) });
  await s.ctx.vyZeusVaxeln();
  const hangande = s.ctx.kontrolleraNycklar(U(5));
  await tick();
  assert.equal(s.nod(knappId).disabled, true, 'knappen är spärrad medan anropet hänger');
  assert.equal(tider.length, 1);
  tider[0].f();
  assert.equal(await hangande, false, 'kontrollen misslyckas efter tidsgränsen');
  assert(nbsp(s.nod(svarId).textContent).includes('svarade inte'), 'felet visas vid raden');
  assert(nbsp(s.nod('nyckelStatus').textContent).includes('svarade inte'), 'felet visas även i statusraden');
  assert.equal(s.nod(knappId).disabled, false, 'knappen är fri efter tidsgränsen');
  assert.equal(s.nod(knappId).textContent, 'Kontrollera');
  // nyckelUpptagen är återställd: en ny kontroll går att starta (och hänger igen på sin egen tidsgräns).
  const igen = s.ctx.kontrolleraNycklar(U(5));
  await tick();
  assert.equal(s.anrop.filter((a) => a[0] === 'fn').length, 2, 'en ny kontroll kan startas efter tidsgränsen');
  tider[1].f();
  assert.equal(await igen, false);
  // Ett fel från anropet visas också vid raden, utan serverns text.
  s = setup({ invoke: async () => ({ data: null, error: { message: HEMLIG } }) }); await s.ctx.vyZeusVaxeln();
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), false);
  rad = nbsp(s.nod(svarId).textContent);
  assert(rad.includes('kunde inte bekräftas') && !rad.includes(HEMLIG), 'fel vid raden utan serverns text');
  assert.equal(s.nod(knappId).disabled, false);

  // 248: Kopiera till arbetsyta. Knappen finns för en modellnyckel som en annan arbetsyta tillåter (anthropic i projekt),
  // moonshot (bara refraim tillåter den), inte för mistral (Fel nyckel), inte för en ersatt nyckel och inte för en tjänstehemlighet.
  s = setup(); await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('<button type="button" data-nyckel-kopiera="' + U(3) + '">Kopiera till arbetsyta</button>'), 'anthropic kan kopieras');
  assert(!h.includes('data-nyckel-kopiera="' + U(4) + '"'), 'en nyckel med Fel nyckel kopieras inte');
  assert(h.includes('data-nyckel-kopiera="' + U(12) + '"'), 'moonshot kan kopieras till refraim, som tillåter den');
  assert(!h.includes('data-nyckel-kopiera="' + U(13) + '"'), 'den ersatta nyckeln kopieras inte');
  assert.equal(s.ctx.oppnaKopiera(U(13)), false, 'den ersatta nyckeln öppnas inte');
  assert.equal(s.ctx.oppnaKopiera(U(4)), false, 'en nyckel med Fel nyckel öppnas inte');
  assert(!h.includes('data-nyckel-kopiera="' + U(5) + '"'), 'github (tjänst) kan inte kopieras');
  assert(h.includes('id="nyckelKopieraRuta"></div>'), 'rutan är stängd från början');
  let ruta;
  assert.equal(s.ctx.oppnaKopiera(U(5)), false, 'en tjänstehemlighet öppnas inte');
  {
    // Rutan ligger längst ned: den rullas fram och fokus flyttas till första valbara kryssrutan.
    const r = s.nod('nyckelKopieraRuta'); let rullad = null, fokus = null;
    r.scrollIntoView = (o) => { rullad = o; };
    r.querySelector = (sel) => (/checkbox/.test(sel) ? { focus() { fokus = sel; } } : null);
    assert.equal(s.ctx.oppnaKopiera(U(12)), true);
    assert.deepEqual(JSON.parse(JSON.stringify(rullad)), { block: 'nearest' }, 'rutan rullas in i vyn');
    assert(fokus && fokus.includes('checkbox') && fokus.includes(':not([disabled])'), 'fokus flyttas till första valbara kryssrutan');
    delete r.scrollIntoView; r.querySelector = () => null;
  }
  assert.equal(s.ctx.oppnaKopiera(U(12)), true);
  ruta = nbsp(s.nod('nyckelKopieraRuta').innerHTML);
  assert(ruta.includes('value="' + U(2) + '" disabled> projekt · leverantören är inte tillåten') && ruta.includes('value="' + U(11) + '"> refraim'), 'en arbetsyta som inte tillåter leverantören kan inte väljas');
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }];
  assert.equal(await s.ctx.kopieraNyckel(), false, 'moonshot skickas inte till projekt');
  assert.equal(s.ctx.oppnaKopiera(U(6)), false, 'en annan arbetsytas nyckel öppnas inte');
  assert.equal(s.ctx.oppnaKopiera('x'), false);
  assert.equal(s.ctx.oppnaKopiera(U(3)), true);
  ruta = nbsp(s.nod('nyckelKopieraRuta').innerHTML);
  assert(ruta.includes('<form id="kopieraForm"') && ruta.includes('Kopiera Anthropic (Claude) till arbetsyta'), 'rutan öppnas för nyckeln');
  assert(ruta.includes('<input type="checkbox" value="' + U(2) + '"> projekt'), 'projekt kan väljas med en kryssruta');
  assert(!ruta.includes('value="' + U(1) + '"'), 'Zeus egen arbetsyta står inte i listan');
  assert(!ruta.includes(U(6)) && !ruta.includes('Projekt') && !ruta.includes('9999') && !ruta.includes('abcd'), 'rutan visar ingen annan nyckel och inga sista fyra');
  // Kopiera: bara nyckelns id, arbetsytornas id och begärans id skickas, sedan kontrolleras den nya raden.
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }];
  assert.equal(await s.ctx.kopieraNyckel(), true, 'kopieringen bekräftas');
  let kop = s.anrop.filter((a) => a[1] === 'zeus_nyckel_till_arbetsyta');
  assert.deepEqual(kop.map((a) => a[2]), [{ p_secret_id: U(3), p_workspace_ids: [U(2)], p_request_id: U(99), p_ersatt: false }], 'bara kontrakterade id:n skickas');
  assert(!JSON.stringify(kop).includes('p_secret_value'), 'inget nyckelvärde skickas');
  assert.deepEqual(s.anrop.filter((a) => a[0] === 'fn').map((a) => a[2]), [{ contract_version: 2, secret_id: U(8) }], 'den nya raden kontrolleras för sig');
  assert(nbsp(s.nod('vy').innerHTML).includes('id="nyckelKopieraRuta"></div>'), 'rutan stängs efter kopieringen');
  // Stoppas före anropet: ingen arbetsyta, en arbetsyta som inte tillåter leverantören, en okänd arbetsyta, Zeus egen.
  s = setup(); await s.ctx.vyZeusVaxeln(); s.ctx.oppnaKopiera(U(3));
  for (const ws of [[], [U(1)], [U(77)], [U(2), U(2)]]) { s.nod('kopieraForm').querySelectorAll = () => ws.map((value) => ({ value })); assert.equal(await s.ctx.kopieraNyckel(), false); }
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_till_arbetsyta'), 'ogiltiga val skickas aldrig');
  assert(s.nod('kopieraStatus').textContent.includes('Välj minst en arbetsyta'), 'felet förklaras');
  // Ett obekräftat svar (fel eller ett svar för fel arbetsyta) visas inte som klart; nästa försök har samma begärans id,
  // och efter en bekräftad kopiering får nästa kopiering ett nytt.
  let nr = 0, svarNr = 0;
  s = setup({ uuid: () => U(200 + nr++), kopiera: (a) => (svarNr++ === 0 ? { data: null, error: { message: 'nej' } } : svarNr === 2 ? { data: { copied: true, replaced: 0, keys: [{ id: U(8), workspace_id: U(1), check: true }] }, error: null } : { data: { copied: true, replaced: 0, keys: [{ id: U(8), workspace_id: U(2), check: false }] }, error: null }) });
  await s.ctx.vyZeusVaxeln(); s.ctx.oppnaKopiera(U(3));
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }];
  assert.equal(await s.ctx.kopieraNyckel(), false, 'ett fel är inte en kopiering');
  assert(s.nod('kopieraStatus').textContent.includes('kunde inte bekräftas'));
  assert.equal(await s.ctx.kopieraNyckel(), false, 'ett svar för fel arbetsyta är inte en kopiering');
  s.ctx.oppnaKopiera(U(3));
  assert(nbsp(s.nod('nyckelKopieraRuta').innerHTML).includes('kunde inte bekräftas'), 'felet står kvar när rutan ritas om');
  assert.equal(await s.ctx.kopieraNyckel(), true);
  kop = s.anrop.filter((a) => a[1] === 'zeus_nyckel_till_arbetsyta').map((a) => a[2].p_request_id);
  assert.deepEqual(kop, [U(200), U(200), U(200)], 'samma begärans id tills kopieringen är bekräftad');
  assert(!s.anrop.some((a) => a[0] === 'fn'), 'en rad som inte väntar på kontroll kontrolleras inte');
  s.ctx.oppnaKopiera(U(3)); s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }];
  await s.ctx.kopieraNyckel();
  assert.equal(s.anrop.filter((a) => a[1] === 'zeus_nyckel_till_arbetsyta').pop()[2].p_request_id, U(201), 'en ny kopiering får ett nytt begärans id');
  // Ett ändrat val efter ett obekräftat försök är en ny begäran (annars skulle servern svara för det första valet).
  nr = 0;
  s = setup({ uuid: () => U(300 + nr++), kopiera: () => ({ data: null, error: { message: 'nej' } }), data: { ...ui, keys: ui.keys.filter((k) => k.id !== U(14)) } });
  await s.ctx.vyZeusVaxeln(); s.ctx.oppnaKopiera(U(3));
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }];
  await s.ctx.kopieraNyckel(); await s.ctx.kopieraNyckel();
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(2) }, { value: U(11) }];
  await s.ctx.kopieraNyckel();
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_nyckel_till_arbetsyta').map((a) => a[2].p_request_id), [U(300), U(300), U(301)], 'nytt val, ny begäran');
  // Den byggda sidan anropar RPC:n med exakt kontraktets argument.
  const kontrakt = JSON.parse(read('../contracts/rpc/zeus_nyckel_till_arbetsyta.args.schema.json'));
  const access = JSON.parse(read('../contracts/sites-access.json'));
  assert.equal(access.rpc.zeus_nyckel_till_arbetsyta, 'rpc/zeus_nyckel_till_arbetsyta.args.schema.json', 'RPC:n finns i sites-access');
  const skickat = (ny.match(/sb\.rpc\('zeus_nyckel_till_arbetsyta',\{([^}]*)\}/) || [])[1] || '';
  assert.deepEqual([...skickat.matchAll(/(p_[a-z_]+):/g)].map((m) => m[1]).sort(), Object.keys(kontrakt.properties).sort(), 'argumenten är kontraktets');
  assert(kontrakt.required.every((k) => skickat.includes(k + ':')), 'de obligatoriska argumenten skickas');

  // 248 (granskningen): en egen nyckel i målet. refraim har en egen anthropic-nyckel (U(14), delad med den ersatta U(13)
  // i zeus, alltså inte med U(3)). Utan Ersätt stoppas kopieringen före anropet; med Ersätt skickas p_ersatt och
  // bekräftelsen säger vilken nyckel som inaktiveras och vilken som gäller.
  let fragor = [];
  s = setup({ bekrafta: fragor }); await s.ctx.vyZeusVaxeln(); s.ctx.oppnaKopiera(U(3));
  ruta = nbsp(s.nod('nyckelKopieraRuta').innerHTML);
  assert(ruta.includes('value="' + U(11) + '"> refraim · har en egen nyckel "Gammal" (slutar på old1)'), 'målets egen nyckel visas med namn och sista fyra');
  assert(ruta.includes('id="kopieraErsatt"') && ruta.includes('den kopierade nyckeln gäller där, och den egna inaktiveras'), 'Ersätt kan väljas och säger vad som händer');
  s.nod('kopieraForm').querySelectorAll = () => [{ value: U(11) }];
  assert.equal(await s.ctx.kopieraNyckel(), false, 'utan Ersätt stoppas kopieringen');
  assert(s.nod('kopieraStatus').textContent.includes('refraim har en egen nyckel'), 'stoppet förklaras');
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_till_arbetsyta'), 'inget anrop utan Ersätt');
  s.nod('kopieraErsatt').checked = true;
  assert.equal(await s.ctx.kopieraNyckel(), true);
  kop = s.anrop.filter((a) => a[1] === 'zeus_nyckel_till_arbetsyta');
  assert.deepEqual(kop.map((a) => a[2].p_ersatt), [true], 'Ersätt skickas');
  assert(fragor.some((t) => t.includes('I refraim inaktiveras den egna nyckeln "Gammal" (slutar på old1), och den kopierade gäller.')), 'bekräftelsen säger vilken nyckel som gäller');
  assert(fragor.every((t) => !t.includes('inaktiveras för alla arbetsytor')), 'inget löfte om en inaktivering som ingen knapp gör');
  // Status och Kontrollera gäller den gällande nyckeln: en ersatt nyckel som fungerar visar aldrig leverantören som
  // fungerande, och Kontrollera skickar den gällande radens id.
  {
    const s2 = setup({ data: { ...ui, keys: ui.keys.map((k) => (k.id === U(3) ? { ...k, status: 'exhausted' } : k)) } });
    await s2.ctx.vyZeusVaxeln();
    const rad = nbsp(s2.nod('vy').innerHTML).split('<div class="nyckel-rad">').find((x) => x.includes("<b>Anthropic (Claude)</b>"));
    assert(rad && rad.includes('Saldo slut') && !rad.includes('>Fungerar<'), 'den ersatta, fungerande nyckeln gör inte leverantören fungerande');
    assert(rad.includes('data-nyckel-kontroll="' + U(3) + '"') && !rad.includes('data-nyckel-kontroll="' + U(13) + '"'), 'Kontrollera gäller den gällande nyckeln, inte den ersatta');
  }
  // En arbetsyta som redan har den här nyckeln kan inte väljas.
  s = setup({ data: { ...ui, keys: ui.keys.map((k) => (k.id === U(3) ? { ...k, shared_with: [U(2)] } : k)).concat([{ id: U(15), workspace_id: U(2), provider: 'anthropic', label: 'Zeus', last4: 'abcd', status: 'checking', checked_at: null, rotate_due: false, shared_with: [U(1)], superseded: false }]) } });
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('<span class="dampad nyckel-delad">Delas med projekt</span>'), 'raden visar vilka arbetsytor som delar nyckeln');
  s.ctx.oppnaKopiera(U(3));
  assert(nbsp(s.nod('nyckelKopieraRuta').innerHTML).includes('value="' + U(2) + '" disabled> projekt · har redan den här nyckeln'), 'en arbetsyta som redan har nyckeln kan inte väljas');

  // 248 (granskningen av PR #582, Qodo): att byta en delad nyckel i hela gruppen är en egen, uttrycklig åtgärd
  // (Ersätt i alla arbetsytor) som namnger varje arbetsyta och kräver bekräftelse. Spara krypterat gäller bara de valda
  // arbetsytorna och byter aldrig en delad nyckel. Valet av arbetsytor prövas före båda; inget valt ger ett fel.
  const delad = { ...ui, keys: ui.keys.map((k) => (k.id === U(3) ? { ...k, shared_with: [U(2)] } : k)) };
  fragor = [];
  s = setup({ bekrafta: fragor, data: delad });
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('<button type="button" id="nyckelBytAlla" data-nyckel-byt-alla>Ersätt i alla arbetsytor: zeus, projekt</button>'), 'gruppbytet är en egen knapp som namnger arbetsytorna');
  assert(h.includes('<button type="submit" class="primar">Spara krypterat</button>'), 'Spara krypterat finns kvar som egen åtgärd');
  s.nod('nyckelLev').value = 'anthropic'; s.ctx.visaNyckelSyfte();
  assert.equal(s.nod('nyckelByt').textContent, '"Zeus" (slutar på abcd) delas med projekt. Spara krypterat byter inte en delad nyckel; Ersätt i alla arbetsytor byter värdet i zeus, projekt.', 'formuläret säger vad som byts och var');
  assert.equal(s.nod('nyckelBytAlla').hidden, false); assert.equal(s.nod('nyckelBytAlla').disabled, false);
  assert.equal(s.nod('nyckelBytAlla').textContent, 'Ersätt i alla arbetsytor: zeus, projekt');
  s.nod('nyckelLev').value = 'mistral'; s.ctx.visaNyckelSyfte();
  assert.equal(s.nod('nyckelBytAlla').hidden, true, 'knappen döljs för en leverantör utan delad nyckel');
  assert.equal(s.nod('nyckelBytAlla').disabled, true); assert.equal(s.nod('nyckelByt').textContent, '');
  // Qodo: Spara krypterat med bara zeus vald byter inte längre den delade nyckeln (eller något alls).
  formular(s, 'anthropic', 'Zeus', HEMLIG);
  await s.ctx.sparaNyckel();
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_byt_varde' || a[1] === 'zeus_save_workspace_secret'), 'Spara krypterat byter aldrig en delad nyckel');
  // Även den ersatta nyckeln "Gammal" delas (med refraim): servern stoppar då också, så båda arbetsytorna nämns.
  assert.equal(s.nod('nyckelSpara').textContent, 'Nyckeln för Anthropic (Claude) delas med projekt, refraim. Använd Ersätt i alla arbetsytor, så får alla som delar den det nya värdet. Inget sparades.', 'felet säger vad som gäller');
  assert.equal(fragor.length, 0, 'ingen bekräftelse för en åtgärd som inte görs');
  // Ingen arbetsyta vald: varken sparande eller gruppbyte, och ett fel visas.
  for (const atgard of [undefined, 'alla']) {
    formular(s, 'anthropic', 'Zeus', HEMLIG, []);
    s.nod('nyckelSpara').textContent = '';
    await s.ctx.sparaNyckel(atgard);
    assert(s.nod('nyckelSpara').textContent.startsWith('Välj minst en arbetsyta.'), 'inget valt ger ett fel (' + (atgard || 'arbetsyta') + ')');
    // En arbetsyta som inte visas (projekt) räknas inte som ett val.
    formular(s, 'anthropic', 'Zeus', HEMLIG, [U(2)]);
    s.nod('nyckelSpara').textContent = '';
    await s.ctx.sparaNyckel(atgard);
    assert(s.nod('nyckelSpara').textContent.startsWith('Välj minst en arbetsyta.'), 'en okänd arbetsyta ger ett fel (' + (atgard || 'arbetsyta') + ')');
  }
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_byt_varde' || a[1] === 'zeus_save_workspace_secret'), 'inget anrop utan ett giltigt val');
  assert.equal(fragor.length, 0);
  // Den uttryckliga åtgärden: bekräftelsen namnger alla arbetsytor, sedan zeus_nyckel_byt_varde för den gällande nyckeln.
  formular(s, 'anthropic', 'Zeus', HEMLIG);
  await s.ctx.sparaNyckel('alla');
  assert(!s.anrop.some((a) => a[1] === 'zeus_save_workspace_secret'), 'ingen ny nyckel sparas bredvid den delade');
  const bytt = s.anrop.filter((a) => a[1] === 'zeus_nyckel_byt_varde');
  assert.deepEqual(bytt.map((a) => Object.keys(a[2]).sort()), [['p_label', 'p_request_id', 'p_secret_id', 'p_secret_value']], 'bara kontraktets argument');
  assert.equal(bytt[0][2].p_secret_id, U(3), 'den gällande nyckeln byts, inte den ersatta');
  assert.equal(s.vantar().varde, HEMLIG, 'det nya värdet skickades');
  assert.equal(s.nod('nyckelVarde').value, '', 'fältet töms');
  assert.equal(fragor.length, 1, 'gruppbytet kräver bekräftelse');
  assert(fragor[0].includes('Det nya värdet gäller i zeus, projekt.') && fragor[0].includes('skrivs över i Vault'), 'bekräftelsen namnger varje arbetsyta');
  assert.deepEqual(s.anrop.filter((a) => a[0] === 'fn').map((a) => a[2]), [{ contract_version: 2, secret_id: U(3) }, { contract_version: 2, secret_id: U(9) }], 'varje rad i gruppen kontrolleras');
  assert(!nbsp(s.nod('vy').innerHTML).includes(HEMLIG), 'nyckeln visas aldrig');
  assert(/sb\.rpc\('zeus_nyckel_byt_varde',\{[^}]*p_secret_value:args\.p_secret_value[^}]*\}\)/.test(ny), 'bytet skickar en egen kopia av argumenten');
  assert(/if\(e\.target\.closest\?\.\('\[data-nyckel-byt-alla\]'\)\)\{sparaNyckel\('alla'\);return;\}/.test(ny), 'knappen startar gruppbytet');
  assert(/if\(e\.target\?\.id==='nyckelForm'\)\{e\.preventDefault\(\);sparaNyckel\(\);\}/.test(ny), 'formulärets Spara krypterat är det avgränsade sparandet');
  // Gruppbytet kräver att arbetsytan där nyckeln finns är vald; en avbruten bekräftelse byter inget.
  s = setup({ data: delad }); await s.ctx.vyZeusVaxeln();
  s.ctx.confirm = () => false;
  formular(s, 'anthropic', 'Zeus', HEMLIG); await s.ctx.sparaNyckel('alla');
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_byt_varde') && s.nod('nyckelSpara').textContent === 'Inget byttes.', 'avbruten bekräftelse byter inget');
  // Utan delad nyckel finns inget gruppbyte: Spara krypterat sparar bara i de valda arbetsytorna.
  fragor = [];
  s = setup({ bekrafta: fragor }); await s.ctx.vyZeusVaxeln();
  assert(nbsp(s.nod('vy').innerHTML).includes('<button type="button" id="nyckelBytAlla" data-nyckel-byt-alla hidden disabled>'), 'gruppbytet döljs när nyckeln inte delas');
  // mistral har en egen nyckel i zeus (U(4)) som inte delas.
  formular(s, 'mistral', 'Kimi', HEMLIG); await s.ctx.sparaNyckel('alla');
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_byt_varde' || a[1] === 'zeus_save_workspace_secret') && s.nod('nyckelSpara').textContent.includes('delas inte'), 'gruppbytet görs inte för en egen nyckel');
  formular(s, 'mistral', 'Kimi', HEMLIG); await s.ctx.sparaNyckel();
  assert(!s.anrop.some((a) => a[1] === 'zeus_nyckel_byt_varde'), 'Spara krypterat byter aldrig i gruppen');
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_save_workspace_secret').map((a) => a[2].p_workspace_ids), [[U(1)]], 'sparandet gäller de valda arbetsytorna');
  assert.equal(fragor.length, 0);
  // Ett obekräftat byte (fel, eller ett svar utan nyckeln) visas inte som klart.
  for (const svar of [{ data: null, error: { message: 'nej' } }, { data: { rotated: true, keys: [{ id: U(9), workspace_id: U(2), check: true }] }, error: null }]) {
    s = setup({ byt: () => svar, data: delad }); await s.ctx.vyZeusVaxeln();
    formular(s, 'anthropic', 'Zeus', HEMLIG); await s.ctx.sparaNyckel('alla');
    assert(s.nod('nyckelSpara').textContent.includes('Bytet kunde inte bekräftas') && s.nod('nyckelVarde').value === '', 'obekräftat byte');
  }
  // Qodo (låset): nyckelUpptagen hålls medan bytets kontroller och omritningen pågår. Ett nytt sparande, en kopiering
  // eller en kontroll under tiden avvisas; låset släpps först när allt är klart.
  {
    let svaraKontroll; const kontroller = [];
    s = setup({ data: delad, invoke: () => new Promise((klar) => { kontroller.push(klar); svaraKontroll = klar; }) }); await s.ctx.vyZeusVaxeln();
    formular(s, 'anthropic', 'Zeus', HEMLIG);
    const pagar = s.ctx.sparaNyckel('alla');
    await tick(); await tick();
    assert.equal(kontroller.length, 1, 'bytets första kontroll pågår');
    assert.equal(await s.ctx.kontrolleraNycklar(U(5)), false, 'en kontroll under bytets kontroller avvisas');
    formular(s, 'mistral', 'Ny', HEMLIG); await s.ctx.sparaNyckel();
    assert(!s.anrop.some((a) => a[1] === 'zeus_save_workspace_secret'), 'ett sparande under bytets kontroller avvisas');
    assert.equal(s.ctx.oppnaKopiera(U(3)), true);
    assert.equal(await s.ctx.kopieraNyckel(), false, 'en kopiering under bytets kontroller avvisas');
    svaraKontroll({ data: { contract_version: 2, kontrollerade: 1 }, error: null });
    await tick(); await tick();
    assert.equal(kontroller.length, 2, 'nästa rad kontrolleras');
    svaraKontroll({ data: { contract_version: 2, kontrollerade: 1 }, error: null });
    await pagar;
    assert.equal(s.anrop.filter((a) => a[1] === 'zeus_nyckel_byt_varde').length, 1);
    const sista = s.ctx.kontrolleraNycklar(U(5));
    await tick();
    assert.equal(kontroller.length, 3, 'en kontroll efter bytet skickas');
    svaraKontroll({ data: { contract_version: 2, kontrollerade: 1 }, error: null });
    assert.equal(await sista, true, 'låset är släppt när bytet är klart');
  }
  // Sparandets kontroll körs inuti sparandets lås (kontrolleraNycklar(null,true)), och låset släpps bara i finally.
  assert(/\}else\{await kontrolleraNycklar\(null,true\);toast\('Nyckeln är sparad\.'\);\}/.test(ny), 'sparandets kontroll körs under låset');
  const sparKropp = ny.slice(ny.indexOf('async function sparaNyckel('), ny.indexOf('async function kopieraNyckel('));
  assert.equal((sparKropp.match(/nyckelUpptagen=false/g) || []).length, 1, 'sparandet släpper låset bara i finally');
  const kopKropp = ny.slice(ny.indexOf('async function kopieraNyckel('), ny.indexOf('// ---------- växeln ----------'));
  assert.equal((kopKropp.match(/nyckelUpptagen=false/g) || []).length, 1, 'kopieringen släpper låset bara i finally');
  const bytKontrakt = JSON.parse(read('../contracts/rpc/zeus_nyckel_byt_varde.args.schema.json'));
  assert.equal(access.rpc.zeus_nyckel_byt_varde, 'rpc/zeus_nyckel_byt_varde.args.schema.json', 'bytet finns i sites-access');
  const bytSkickat = (ny.match(/sb\.rpc\('zeus_nyckel_byt_varde',\{([^}]*)\}/) || [])[1] || '';
  assert.deepEqual([...bytSkickat.matchAll(/(p_[a-z_]+):/g)].map((m) => m[1]).sort(), [...bytKontrakt.required].sort(), 'bytets argument är kontraktets');

  // Sätt först: bara för en visad rekommendation.
  s = setup(); await s.ctx.vyZeusVaxeln();
  await s.ctx.sattForst('skriva', 'anthropic', 'dyr');
  await s.ctx.sattForst('skriva', 'mistral', 'billig');
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_routing_satt_forst').map((a) => a[2]), [{ p_klass: 'skriva', p_provider: 'mistral', p_model: 'billig' }]);
  // 201: budget per modell. Prognos, tak, förbrukat och kvar visas; taket sätts bara för en visad modell,
  // tomt fält tar bort taket, ett ogiltigt tak skickas aldrig och ett obekräftat svar låser formuläret.
  s = setup(); await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Budget per modell') && h.includes('anthropic / claude-fable-5-1') && h.includes('Inget tak') && h.includes('Prognos stor del'), 'budget per modell visas');
  const valj = (lev, mod, tak) => { s.nod('budgetModell').value = JSON.stringify([lev, mod]); s.nod('budgetTak').value = tak; };
  valj('anthropic', 'claude-fable-5-1', '500'); await s.ctx.sattModellTak();
  valj('anthropic', 'claude-opus-5-5', ''); await s.ctx.sattModellTak();
  valj('anthropic', 'okand-modell', '50'); await s.ctx.sattModellTak();
  valj('anthropic', 'claude-opus-5-5', '0'); await s.ctx.sattModellTak();
  valj('anthropic', 'claude-opus-5-5', 'abc'); await s.ctx.sattModellTak();
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_modell_budget_satt').map((a) => a[2]), [
    { p_provider: 'anthropic', p_model: 'claude-fable-5-1', p_tak_sek_manad: 500 },
    { p_provider: 'anthropic', p_model: 'claude-opus-5-5', p_tak_sek_manad: null }], 'bara giltiga tak för visade modeller skickas');
  s = setup({ budgetFel: true }); await s.ctx.vyZeusVaxeln();
  valj('anthropic', 'claude-opus-5-5', '200'); await s.ctx.sattModellTak();
  valj('anthropic', 'claude-opus-5-5', '300'); await s.ctx.sattModellTak();
  assert.equal(s.anrop.filter((a) => a[1] === 'zeus_modell_budget_satt').length, 1, 'ett obekräftat svar låser formuläret');
  assert(s.nod('budgetStatus').textContent.includes('kunde inte bekräftas'));
  // 303 (#516): sidan publiceras före migrationen, och raderna finns igen efter en rollback. Ett svar med en borttagen
  // leverantör och dess nycklar läses utan att nyckelregistret underkänns; de går inte att välja eller spara.
  {
    const kvar = {
      ...ui,
      providers: [...ui.providers, { id: 'deepinfra', name: 'DeepInfra (Kimi K3)', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: true }, { id: 'nebius', name: 'Nebius', region: 'eu', key_format: 'api_nyckel', personal_data_ok: true, active: true }],
      workspaces: ui.workspaces.map((w) => (w.id === U(1) ? { ...w, allowed_providers: [...w.allowed_providers, 'deepinfra', 'nebius'] } : w)),
      keys: [...ui.keys,
        { id: U(31), workspace_id: U(1), provider: 'deepinfra', label: 'Gammal DeepInfra', last4: 'di01', status: 'working', checked_at: T, rotate_due: false },
        { id: U(32), workspace_id: U(1), provider: 'composio', label: 'Gammal Composio', last4: 'co01', status: 'invalid', checked_at: T, rotate_due: false },
        { id: U(33), workspace_id: U(1), provider: 'glasser', label: 'Gammal Glasser', last4: 'gl01', status: 'unknown', checked_at: null, rotate_due: false },
        { id: U(34), workspace_id: U(1), provider: 'qodo', label: 'Gammal Qodo', last4: 'qo01', status: 'unknown', checked_at: null, rotate_due: false }],
    };
    const r = setup({ data: kvar });
    await r.ctx.vyZeusVaxeln();
    const hr = nbsp(r.nod('vy').innerHTML);
    assert(hr.includes('id="nyckelLev"') && hr.includes('Fungerar') && !hr.includes('följer inte kontraktet') && !hr.includes('kunde inte läsas'), 'nyckelregistret läses trots en borttagen leverantör');
    for (const id of ['deepinfra', 'nebius', 'composio', 'glasser', 'qodo']) {
      assert(!hr.includes('<option value="' + id + '"') && !hr.includes('data-nyckel-lagg="' + id + '"'), id + ' går inte att välja för en ny nyckel');
      formular(r, id, 'Namn', 'sk-test-0123456789'); await r.ctx.sparaNyckel();
    }
    assert(!r.anrop.some((a) => a[1] === 'zeus_save_workspace_secret'), 'en borttagen typ sparas aldrig');
    // Ett id som inget kontrakt känner till underkänns fortfarande.
    const f = setup({ data: { ...kvar, providers: [...kvar.providers, { ...ui.providers[0], id: 'okand_leverantor' }] } });
    await f.ctx.vyZeusVaxeln();
    assert(!nbsp(f.nod('vy').innerHTML).includes('id="nyckelLev"'), 'ett okänt id underkänner fortfarande svaret');
  }
  console.log('test-v3-vaxeln: ok');
})().catch((e) => { console.error(e); process.exit(1); });
