// Kommandobryggan v3 skiva 2b: Zeus · systemet → Växeln och leverantörer.
// Nyckellistorna är desamma som i nuvarande sida (01-keys.js); ett nyckelvärde visas aldrig och töms innan
// anropet väntas in; bara kontrakterade argument skickas; Sätt först gäller bara en visad rekommendation.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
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
  providers: [{ id: 'anthropic', name: 'Anthropic', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: true }, { id: 'deepinfra', name: 'DeepInfra', region: 'us', key_format: 'api_nyckel', personal_data_ok: false, active: true }, { id: 'openai', name: 'OpenAI', region: 'us', key_format: 'api_nyckel', personal_data_ok: true, active: false }],
  workspaces: [{ id: U(1), name: 'zeus', mandate: 'autonom', monthly_budget_sek: 2500, allowed_providers: ['anthropic', 'deepinfra'], vaxel_on: true }, { id: U(2), name: 'projekt', mandate: 'forslag', monthly_budget_sek: 500, allowed_providers: ['anthropic'], vaxel_on: true }],
  keys: [
    { id: U(3), workspace_id: U(1), provider: 'anthropic', label: 'Zeus', last4: 'abcd', status: 'working', checked_at: T, rotate_due: false },
    { id: U(4), workspace_id: U(1), provider: 'deepinfra', label: '<b>Kimi</b>', last4: 'wxyz', status: 'invalid', checked_at: T, rotate_due: false },
    { id: U(5), workspace_id: U(1), provider: 'github', label: 'GH', last4: '1234', status: 'unknown', checked_at: null, rotate_due: false },
    { id: U(6), workspace_id: U(2), provider: 'stripe', label: 'Projekt', last4: '9999', status: 'working', checked_at: T, rotate_due: false },
  ],
  audit: [{ actor_label: 'Ägaren', created_at: T, action_label: 'Nyckel sparad', workspace_name: 'zeus' }, { actor_label: 'Ägaren', created_at: T, action_label: 'Projektets nyckel', workspace_name: 'projekt' }],
};
const vaxel = {
  zeus_vaxel_rekommendation: [{ klass: 'skriva', nuvarande_provider: 'anthropic', nuvarande_model: 'dyr', rekommenderad_provider: 'deepinfra', rekommenderad_model: 'billig', rekommenderad_kostnad_per_godkant_sek: 0.02, underlag_godkanda: 12 }],
  zeus_routing: [{ id: U(7), klass: 'skriva', ordning: 1, provider: 'anthropic', model: 'dyr', verktyg: [], updated_at: T }],
  zeus_modell_godkannande: [{ klass: 'skriva', provider: 'deepinfra', model: 'billig', godkand: true, klarade: 9, totalt: 10, kontrollerad_at: T }],
  zeus_vaxel_statistik: [{ workspace_id: U(1), klass: 'skriva', provider: 'anthropic', model: 'dyr', anrop: 4, godkanda: 4, underkanda: 0, kostnad_sek: 1.25 }],
  zeus_model_locks: [], zeus_providers: [{ id: 'anthropic', namn: 'Anthropic', region: 'us', nyckelformat: 'api_nyckel', personuppgifter_ok: true, aktiv: true }],
  zeus_model_prices_idag: [], zeus_vaxel_log: [], zeus_workspaces: [{ id: U(1) }],
  zeus_modell_budget_status: [
    { provider: 'anthropic', model: 'claude-opus-5-5', sek_per_mtok_in: 44, sek_per_mtok_out: 220, prognos_liten_sek: 9.5, prognos_stor_sek: 32.8, tak_sek_manad: null, forbrukat_manad_sek: 120.5, kvar_manad_sek: null },
    { provider: 'anthropic', model: 'claude-fable-5-1', sek_per_mtok_in: 110, sek_per_mtok_out: 550, prognos_liten_sek: 23, prognos_stor_sek: 76, tak_sek_manad: 100, forbrukat_manad_sek: 100, kvar_manad_sek: 0 },
  ],
};

function setup({ sparaFel = false, budgetFel = false, lat = false, invoke = null } = {}) {
  const noder = new Map(), anrop = [], timers = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', open: false, disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (t) => { const k = { select: () => k, order: () => k, limit: () => k, eq: () => k, maybeSingle: async () => ({ data: (vaxel[t] || [])[0] || null, error: null }), then: (f, r) => Promise.resolve({ data: vaxel[t] || [], error: null }).then(f, r) }; return k; };
  let vantar = null;
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    functions: { invoke: (n, o) => { anrop.push(['fn', n, JSON.parse(JSON.stringify(o.body))]); return invoke ? invoke(n, o) : Promise.resolve({ data: { contract_version: 2, kontrollerade: 3 }, error: null }); } },
    rpc: (n, a) => {
      anrop.push(['rpc', n, a]);
      if (n === 'zeus_contract_version') return Promise.resolve({ data: { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 }, error: null });
      if (n === 'zeus_key_ui_state') return Promise.resolve({ data: ui, error: null });
      if (n === 'zeus_modell_budget_satt') return Promise.resolve(budgetFel ? { data: null, error: { message: 'nej' } } : { data: { leverantor: a.p_provider, modell: a.p_model, tak_sek_manad: a.p_tak_sek_manad }, error: null });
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
  // Timers styrs av testet: setTimeout samlar, clearTimeout tar bort, ingenting går av av sig självt.
  const setTimeoutStyrd = (f, ms) => { const t = { f, ms }; timers.push(t); return t; };
  const clearTimeoutStyrd = (t) => { const i = timers.indexOf(t); if (i >= 0) timers.splice(i, 1); };
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(99) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout: setTimeoutStyrd, clearTimeout: clearTimeoutStyrd, confirm: () => true, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, Error, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyZeusVaxeln=vyZeusVaxeln;this.sparaNyckel=sparaNyckel;this.kontrolleraNycklar=kontrolleraNycklar;this.sattForst=sattForst;this.sattModellTak=sattModellTak;this.visaNyckelSyfte=visaNyckelSyfte;', ctx);
  return { ctx, nod, anrop, timers, upptagen: () => vm.runInContext('nyckelUpptagen', ctx), vantar: () => vantar };
}
const formular = (s, lev, namn, varde, ws = [U(1)]) => {
  s.nod('nyckelLev').value = lev; s.nod('nyckelNamn').value = namn; s.nod('nyckelVarde').value = varde;
  s.nod('nyckelForm').querySelectorAll = () => ws.map((value) => ({ value }));
};
// Radens knapp och svarsrad som sidan hittar dem med querySelector i vyn.
const radNoder = (s, id) => {
  const knapp = { textContent: 'Kontrollera', disabled: false, setAttribute() {} }, svar = { textContent: '' };
  s.nod('vy').querySelector = (sel) => (sel === '[data-nyckel-kontroll="' + id + '"]' ? knapp : sel === '[data-nyckel-svar="' + id + '"]' ? svar : null);
  return { knapp, svar };
};

(async () => {
  let s = setup();
  await s.ctx.vyZeusVaxeln();
  let h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('Fungerar') && h.includes('Fel nyckel') && h.includes('data-nyckel-kontroll="' + U(5) + '"'), 'nyckelstatus per leverantör');
  assert(!h.includes('Projektets nyckel') && !h.includes(U(6)), 'bara Zeus arbetsyta visas');
  assert(h.includes('value="openai" disabled') || h.includes('<option value="openai" disabled'), 'avstängd leverantör kan inte väljas');
  assert(h.includes('Sätt först') && h.includes('deepinfra / billig') && h.includes('9 av 10'), 'växeln visar rekommendation och godkännande');

  // 225: DeepSeek, Xiaomi MiMo och Qodo finns i rullgardinen med vänliga namn, och syftet står vid fältet.
  for (const [id, namn] of [['deepseek', 'DeepSeek (V4.1 Flash)'], ['xiaomi_mimo', 'Xiaomi MiMo (V2.6-Pro)'], ['qodo', 'Qodo (testarbetare, pilot)']]) {
    assert(new RegExp('<option value="' + id + '"[^>]*>' + namn.replace(/[()]/g, '\\$&')).test(h), 'rullgardinen har ' + namn);
  }
  assert(/<p class="dampad nyckel-syfte" id="nyckelSyfte" role="status">[^<]+<\/p>/.test(h), 'syftet för det förvalda valet står där från början');
  assert(h.includes('<details id="nyckelFormular" class="nyckel-sektion">') && h.includes('<details class="nyckel-sektion"><summary>Ändringslogg'), 'sektionerna är tydliga hopfällbara rutor');
  assert(/<span class="nyckel-lage"><span class="chip hog">Saknas<\/span><button type="button" data-nyckel-lagg="anthropic">|data-nyckel-lagg="deepinfra">Ersätt nyckel<\/button><\/span><\/div>/.test(h), 'knappen ligger i linje med statusbrickan');
  assert(h.includes('<span class="chip hog">Saknas</span>') && h.includes('<span class="chip projekt">Fungerar</span>') && h.includes('<span class="chip fel">Fel nyckel</span>'), 'statusbrickan har färg efter status');
  for (const [id, ord] of [['deepseek', 'stora volymer'], ['xiaomi_mimo', 'Komplexa uppgifter'], ['qodo', 'Mergar aldrig']]) {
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
  formular(s, 'anthropic', 'Ny', HEMLIG);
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
  formular(s, 'anthropic', 'Ny', HEMLIG);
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
  for (const [lev, v, ws] of [['anthropic', 'kort', [U(1)]], ['openai', HEMLIG, [U(1)]], ['anthropic', HEMLIG, [U(2)]], ['gemini_vertex_eu', '{"type":"x"}', [U(1)]]]) {
    formular(s, lev, 'Namn', v, ws); await s.ctx.sparaNyckel();
  }
  assert(!s.anrop.some((a) => a[1] === 'zeus_save_workspace_secret'), 'ogiltiga nycklar skickas aldrig');

  // Ett sparande som inte bekräftas visas inte som klart.
  s = setup({ sparaFel: true }); await s.ctx.vyZeusVaxeln();
  formular(s, 'anthropic', 'Ny', HEMLIG); await s.ctx.sparaNyckel();
  assert(s.nod('nyckelSpara').textContent.includes('kunde inte bekräftas') && s.nod('nyckelVarde').value === '');

  // Kontroll av en okänd nyckel skickas inte; en känd får sitt id.
  s = setup(); await s.ctx.vyZeusVaxeln();
  assert.equal(await s.ctx.kontrolleraNycklar(U(77)), false);
  await s.ctx.kontrolleraNycklar(U(5));
  assert.deepEqual(s.anrop.filter((a) => a[0] === 'fn').map((a) => a[2]), [{ contract_version: 2, secret_id: U(5) }]);

  // 510: radknappen är spärrad och visar Kontrollerar… under anropet och återställs efteråt; resultat, tid och
  // probens detaljtext står vid raden och innehåller aldrig nyckelvärden.
  assert(/Promise\.race\(\[sb\.functions\.invoke\('nyckelkontroll'/.test(ny) && /NYCKEL_TIDSGRANS_MS=\d+/.test(ny), 'anropet har en tidsgräns');
  let klara;
  s = setup({ invoke: () => new Promise((ok) => { klara = ok; }) }); await s.ctx.vyZeusVaxeln();
  let rad = radNoder(s, U(5));
  const pagar = s.ctx.kontrolleraNycklar(U(5));
  assert.equal(rad.knapp.disabled, true, 'knappen är spärrad under anropet');
  assert.equal(rad.knapp.textContent, 'Kontrollerar…', 'knappen visar Kontrollerar…');
  assert.equal(rad.svar.textContent, 'Kontrollerar…', 'raden visar att kontrollen pågår');
  assert.equal(s.upptagen(), true, 'nyckelUpptagen är satt under anropet');
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), false, 'ett andra anrop under kontrollen skickas inte');
  assert.equal(s.anrop.filter((a) => a[0] === 'fn').length, 1, 'bara ett anrop skickades');
  await s.ctx.vyZeusVaxeln(); // en omritning mitt i anropet behåller spärren och texten
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('data-nyckel-kontroll="' + U(5) + '" disabled aria-busy="true">Kontrollerar…</button>'), 'omritad knapp är spärrad medan anropet pågår');
  klara({ data: { contract_version: 2, kontrollerade: 1, resultat: [{ secret_id: U(5), provider: 'github', status: 'fungerar', detalj: 'github: modellistan svarade 200 ' + HEMLIG }] }, error: null });
  assert.equal(await pagar, true);
  assert.equal(rad.knapp.disabled, false, 'knappen återställs');
  assert.equal(rad.knapp.textContent, 'Kontrollera', 'knappens text återställs');
  assert.equal(s.upptagen(), false, 'nyckelUpptagen återställs');
  assert(rad.svar.textContent.startsWith('Fungerar · kontrollerad ') && /kontrollerad \d/.test(rad.svar.textContent), 'resultat och tid visas vid raden: ' + rad.svar.textContent);
  assert(rad.svar.textContent.includes('modellistan svarade 200'), 'probens detaljtext visas vid raden');
  assert(!rad.svar.textContent.includes(HEMLIG) && !rad.svar.textContent.includes('0123456789'), 'detaljtexten innehåller aldrig nyckelvärden');
  s.nod('vy').querySelector = () => null;
  await s.ctx.vyZeusVaxeln();
  h = nbsp(s.nod('vy').innerHTML);
  assert(h.includes('data-nyckel-svar="' + U(5) + '"') && h.includes('modellistan svarade 200') && !h.includes('disabled aria-busy'), 'resultatet står kvar vid raden efter omritning');
  assert(!h.includes(HEMLIG), 'nyckeln visas aldrig i vyn');

  // Ett fel från anropet visas vid raden och spärren släpps.
  s = setup({ invoke: () => Promise.resolve({ data: null, error: { message: 'nej' } }) }); await s.ctx.vyZeusVaxeln();
  rad = radNoder(s, U(5));
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), false);
  assert(rad.svar.textContent.includes('Kontrollen kunde inte bekräftas'), 'felet visas vid raden');
  assert(!rad.knapp.disabled && rad.knapp.textContent === 'Kontrollera' && !s.upptagen(), 'knappen och nyckelUpptagen återställs efter fel');

  // Ett anrop som aldrig svarar ger ett synligt fel vid raden efter tidsgränsen, och nyckelUpptagen släpps.
  let svarar = false;
  s = setup({ invoke: () => (svarar ? Promise.resolve({ data: { contract_version: 2, kontrollerade: 1 }, error: null }) : new Promise(() => {})) }); await s.ctx.vyZeusVaxeln();
  rad = radNoder(s, U(5));
  const hangande = s.ctx.kontrolleraNycklar(U(5));
  assert.equal(s.upptagen(), true);
  assert.equal(rad.knapp.disabled, true);
  const gräns = s.timers.filter((t) => t.ms >= 1000 && t.ms <= 120000);
  assert.equal(gräns.length, 1, 'en tidsgräns är satt');
  assert(gräns[0].ms <= 60000, 'tidsgränsen för en rad är högst en minut');
  gräns[0].f();
  assert.equal(await hangande, false, 'kontrollen misslyckas efter tidsgränsen');
  assert(rad.svar.textContent.includes('inte i tid'), 'ett synligt fel visas vid raden: ' + rad.svar.textContent);
  assert.equal(s.upptagen(), false, 'nyckelUpptagen återställs efter tidsgränsen');
  assert(!rad.knapp.disabled && rad.knapp.textContent === 'Kontrollera', 'knappen återställs efter tidsgränsen');
  assert.equal(s.timers.length, 0, 'tidsgränsen städas');
  svarar = true;
  assert.equal(await s.ctx.kontrolleraNycklar(U(5)), true, 'en ny kontroll går att starta efter tidsgränsen');
  assert.equal(s.anrop.filter((a) => a[0] === 'fn').length, 2);

  // Sätt först: bara för en visad rekommendation.
  s = setup(); await s.ctx.vyZeusVaxeln();
  await s.ctx.sattForst('skriva', 'anthropic', 'dyr');
  await s.ctx.sattForst('skriva', 'deepinfra', 'billig');
  assert.deepEqual(s.anrop.filter((a) => a[1] === 'zeus_routing_satt_forst').map((a) => a[2]), [{ p_klass: 'skriva', p_provider: 'deepinfra', p_model: 'billig' }]);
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
  console.log('test-v3-vaxeln: ok');
})().catch((e) => { console.error(e); process.exit(1); });
