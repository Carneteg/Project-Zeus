// Kommandobryggan v3, styrningsgrinden D: cellens Styrning → tidslinjen och Styr Zeus (migration 209 och 210).
// ritaStyrTidslinje(projekt) fyller <section id="styrTidslinje">. Provet kör den byggda sidan i en vm med en
// låtsasklient: varje stegtyp ritas kompakt och fälls ut till de åtta fälten som läsbara rader, elak text escapas,
// de fyra kontrollerna anropar rätt RPC med kontrakterade argument efter bekräftelse, för kort orsak stoppas i
// klienten, Återställ kan inte bekräftas när förhandsvisningen inte är giltig, och kontraktsbrott visas som okänt.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const P = U(50), O1 = U(41), O2 = U(42), PLAN = U(31), PLAN_GL = U(32), BES = U(60);
const T = (min) => new Date(Date.parse('2026-11-01T10:00:00Z') + min * 60000).toISOString();
const SHA = 'c'.repeat(40);
const ELAK = '<img src=x onerror=alert(1)>';

const mandat = (o = {}) => ({ budget_bygge_sek: 500, budget_kvar_sek: 320.5, autonomi: 'B', autonomi_last: false, handlingar: ['bygga', 'publicera'], avser: 'nu', regel: 'Inget byggs före ägarens ja.', ...o });
const res = (o = {}) => ({ utfall: 'godkand', tester: null, kostnad_sek: null, minuter: null, avvikelse: null, ...o });
const steg = (nr, typ, kalla_id, rubrik, o = {}) => ({
  steg_nr: nr, tid: T(nr), typ, kalla_id, rubrik, observation: {}, bedomning: {}, alternativ: {}, beslut: { av: 'zeus' }, atgard: { roll: 'bygg' },
  resultat: res(), nasta_steg: { regel: 'Nästa del i planen.', faktiskt: null }, mandat: mandat(), ...o,
});
const rader = () => [
  steg(1, 'planversion', PLAN, 'Byggplan version 2 (2 delar)', {
    observation: { version: 2, delar: 2, delplan: [{ nr: '1', titel: 'Skelett', uppskattad_sek: 5 }, { nr: '2', titel: 'Formulär', uppskattad_sek: 5 }] },
    bedomning: { motivering: 'Två delar <b>först</b>', total_sek: 10 }, alternativ: { tidigare_version: 1, vid_nej: 'Planen avslås och Zeus föreslår en ny version.' },
    beslut: { av: 'agaren', status: 'godkand', beslutad_at: T(1) }, atgard: { roll: 'planera', version: 2, sha256: 'a'.repeat(64) },
    resultat: res({ utfall: 'godkand', klara_delar: 1, kostnad_sek: 4.5 }), nasta_steg: { regel: 'Del 1: Skelett', faktiskt: { typ: 'byggorder', rubrik: 'Del 1: Skelett', tid: T(2) } },
  }),
  steg(2, 'byggorder', O1, 'Del 1: Skelett', {
    observation: { del_nr: 1, titel: 'Skelett', mal: 'Minsta sida', klart_nar: ['CI grön', 'Sidan svarar'], sokvagar: 2, rattning: 0, foregaende: null },
    bedomning: { valmotivering: 'Billigaste som klarar nivå 2', klass: 'koda-stor', forbedomningar: 1 },
    alternativ: { vid_godkant: 'Nästa del i planen.', vid_underkant: 'Rättningsorder, högst 2 rättningar.' },
    beslut: { av: 'zeus', status: 'byggs', bygg: 'openai/gpt-kod', granskare: 'anthropic/granskare', godkand_min: 60 },
    atgard: { roll: 'bygg', modell: 'gpt-kod', leverantor: 'openai', pr_nummer: 12, head_sha: SHA, verifierad_sha: null, korningar: 1 },
    resultat: res({ utfall: 'byggs', kostnad_sek: 2.25, tester: { grona: 10, roda: 0, ci_url: 'https://github.com/x/y/actions/runs/1', lage: 'gron' }, minuter: 4 }),
    mandat: mandat({ order_budget_sek: 200, order_kvar_sek: 197.75, tak: { sek: 30, min: 72, steg: 40 } }),
  }),
  steg(3, 'forsok', '7', 'Försök 7 på del 1: fel ' + ELAK, {
    observation: { del_nr: 1, titel: 'Skelett', rattning: 0, tidigare_forsok: 0, senaste_felsignatur: null, risk: ['tid'] },
    bedomning: { forbedomd: true, typ: 'kod', svarighet: 'medel', min_niva: 2, minuter: 6, dela: false, motivering: 'En del med tydlig prognos' },
    alternativ: { kostnad_per_niva: { '2': 1.5, '3': 4 }, delningsforslag: 0 },
    beslut: { av: 'zeus', bygg: true, val: 'openai/gpt-kod', niva: 2, prognos_sek: 1.5 },
    atgard: { roll: 'bygg', modell: 'gpt-kod', leverantor: 'openai', niva: 2, version: null, pr_nummer: null, head_sha: null, verifierad_sha: null },
    resultat: res({ utfall: 'fel', felsignatur: 'ci_rod', kostnad_sek: 1.25, minuter: 4, avvikelse: { kostnad: { procent: -17 } } }),
    nasta_steg: { regel: 'Fel: förbedömningen väljer nästa steg i trappan.', faktiskt: { typ: 'overstyrning', rubrik: 'Ägaren: överstyrde', tid: T(5) } },
  }),
  steg(4, 'agarbeslut', BES, 'Godkänn byggplanen', {
    observation: { rubrik: 'Godkänn byggplanen', forklaring: 'Två delar', fragat_av: 'zeus' }, bedomning: { rekommendation: 'Ja', risk: 'låg', kostnad_sek: 10 },
    alternativ: { alternativ: ['Godkänn', 'Avslå'], vid_ja: 'Planen gäller', vid_nej: 'Ny plan' },
    beslut: { av: 'agaren', status: 'ja', besvarad_at: T(4), kommentar: null }, atgard: { roll: 'agaren', byggplan_id: PLAN },
    resultat: res({ utfall: 'ja', kostnad_sek: 10 }),
  }),
  steg(5, 'overstyrning', '9', 'Ägaren: överstyrde byggordern – ' + ELAK, {
    observation: { kontroll: 'overstyr', kalla: 'byggorder', kalla_id: O1, order_id: O1, fran: { val: 'openai/gpt-kod', godkand_min: 30 } },
    bedomning: { orsak: '<script>elak()</script> fel modell' },
    beslut: { av: 'agaren', skapad_av: 'tobias', kontroll: 'overstyr', fran: { val: 'openai/gpt-kod', godkand_min: 30 }, till: { leverantor: 'anthropic', modell: 'kod-stor', godkand_min: 45 }, orsak: '<script>elak()</script> fel modell' },
    atgard: { roll: 'agaren', kontroll: 'overstyr' }, resultat: res({ utfall: 'galler', kvitto: { status: 'galler' } }),
  }),
  steg(6, 'byggorder', O2, 'Del 2: Formulär', {
    observation: { del_nr: 2, titel: 'Formulär', rattning: 0 }, beslut: { av: 'zeus', status: 'godkand', bygg: 'openai/gpt-kod', godkand_min: 60 },
    atgard: { roll: 'bygg', pr_nummer: 13, head_sha: SHA, verifierad_sha: SHA }, resultat: res({ utfall: 'godkand', kostnad_sek: 3 }),
  }),
];
const routing = [
  { id: U(201), klass: 'koda-stor', ordning: 1, provider: 'anthropic', model: 'kod-stor', verktyg: [], updated_at: T(0) },
  { id: U(202), klass: 'koda-liten', ordning: 1, provider: 'openai', model: 'gpt-kod', verktyg: [], updated_at: T(0) },
  { id: U(203), klass: 'koda-liten', ordning: 2, provider: 'anthropic', model: 'kod-stor', verktyg: [], updated_at: T(0) },
  { id: U(204), klass: 'skriva', ordning: 1, provider: 'mistral', model: 'skriv', verktyg: [], updated_at: T(0) },
];
const forhand = {
  kod: (mal) => mal === SHA
    ? { typ: 'kod', giltig: true, hinder: null, mal, fran: { senast_verifierad: { verifierad_sha: SHA, del_nr: 2 } }, till: { typ: 'kod', mal_sha: SHA, del_nr: 2, titel: 'Formulär', repo: 'zeus-projekt-prov/alfa', sa_gors: 'Molnet skapar en gren från main och öppnar en PR.' }, kandidater: [{ verifierad_sha: SHA, order_id: O2, del_nr: 2, titel: 'Formulär <b>', pr_nummer: 13, godkand_at: T(6) }] }
    : { typ: 'kod', giltig: false, hinder: 'målet är inte en sha med 40 tecken', mal, fran: { senast_verifierad: null }, till: null, kandidater: [{ verifierad_sha: SHA, order_id: O2, del_nr: 2, titel: 'Formulär <b>', pr_nummer: 13, godkand_at: T(6) }] },
  plan: (mal) => ({ typ: 'plan', giltig: false, hinder: 'planen kostar 40 kr men bara 20 kr återstår av byggbudgeten', mal, fran: { plan_id: PLAN, version: 2 }, till: mal ? { typ: 'plan', fran_plan_id: PLAN_GL, fran_version: 1, ny_version: 3, sa_gors: 'Planen blir ett nytt förslag.' } : null, kandidater: [{ plan_id: PLAN_GL, version: 1, delar: 3, total_sek: 40, beslutad_at: T(1) }] }),
  autonomi: () => ({ typ: 'autonomi', giltig: true, hinder: null, mal: 'bygg', fran: { niva: 'C', last: false }, till: { typ: 'autonomi', uppgiftstyp: 'bygg', niva: 'B', sjalvandring: 3, zeus_andrade: 'B → C', sa_gors: 'Zeus självändring ångras.' }, kandidater: [{ sjalvandring: 3, fran: 'B', till: 'C', skapad_at: T(3), motivering: 'Tre godkända <i>i rad</i>' }] }),
};

function setup({ tidslinje = rader(), paus = [], confirmSvar = true, rpcSvar = {}, rpcFel = {}, felTabell = null } = {}) {
  const noder = new Map(), anrop = [], fragor = [], toasts = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  nod('styrTidslinje');
  const data = { tidslinje, zeus_projekt_paus: paus, zeus_routing: routing };
  const fraga = (tabell) => {
    const filter = [];
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; },
      eq(c, v) { filter.push([c, v]); return k; },
      then(f, r) {
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const x = (data[tabell] || []).filter((y) => filter.every(([c, v]) => y[c] === v));
        return Promise.resolve({ data: JSON.parse(JSON.stringify(x)), error: null }).then(f, r);
      },
    };
    return k;
  };
  const db = {
    zeus_projekt_tidslinje: () => data.tidslinje,
    zeus_riktning_korrigera: (a) => ({ overstyrning_id: 11, project_id: a.p_projekt, uppdrag: U(70), galler_nu: PLAN, status: 'planering_lagd' }),
    zeus_beslut_overstyr: (a) => ({ overstyrning_id: 12, order_id: a.p_id, fran: { val: 'openai/gpt-kod' }, till: a.p_nytt, ersatter: null }),
    zeus_projekt_pausa_checkpoint: (a) => { data.zeus_projekt_paus = [{ project_id: a.p_projekt, lage: 'pausar', fas_fore: 'Bygge', begard_at: T(9), pausad_at: null, upptagen_at: null, overstyrning_id: 13 }]; return { overstyrning_id: 13, project_id: a.p_projekt, lage: 'pausar', pagaende: { ordrar: [O1], korningar: 1, uppdrag: 0 } }; },
    zeus_projekt_ateruppta: (a) => { data.zeus_projekt_paus = [{ project_id: a.p_projekt, lage: 'aktiv', fas_fore: 'Bygge', begard_at: T(9), pausad_at: T(10), upptagen_at: T(11), overstyrning_id: 13 }]; return { overstyrning_id: 14, project_id: a.p_projekt, lage: 'aktiv', nasta_order: U(43) }; },
    zeus_aterstall_forhandsvisa: (a) => forhand[a.p_typ](a.p_mal),
    zeus_aterstall: (a) => a.p_typ === 'kod' ? { overstyrning_id: 15, typ: 'kod', aterstallning_id: 1, status: 'begard', gren: 'zeus/aterstall-1', mal_sha: a.p_mal }
      : { overstyrning_id: 16, typ: 'autonomi', status: 'klar', sjalvandring: 3, angrad: {}, niva_nu: 'B' },
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      anrop.push([n, JSON.parse(JSON.stringify(a))]);
      if (Object.hasOwn(rpcFel, n)) return { data: null, error: rpcFel[n] };
      if (Object.hasOwn(rpcSvar, n)) return { data: rpcSvar[n], error: null };
      if (!db[n]) return { data: null, error: null };
      return { data: JSON.parse(JSON.stringify(db[n](a))), error: null };
    },
  };
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(300) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.rita=ritaStyrTidslinje;this.atgard=tlAtgard;this.formular=tlFormular;this.lage=()=>({meddelande:tlMeddelande,osaker:tlOsaker.has(tlProjektId),ater:tlAter});this.TL_V3=TL_V3;', ctx);
  const rpc = (n) => anrop.filter((x) => x[0] === n).map((x) => x[1]);
  const skriv = () => anrop.filter((x) => x[0] !== 'zeus_projekt_tidslinje' && x[0] !== 'zeus_aterstall_forhandsvisa');
  return { ctx, nod, anrop, fragor, rpc, skriv, data, h: () => nbsp(nod('styrTidslinje').innerHTML), meddelande: () => ctx.lage().meddelande };
}
const knapp = (dataset) => ({ dataset });
const form = (typ, varden = {}, dataset = {}) => ({ dataset: { tlForm: typ, ...dataset }, querySelector: (sel) => { const m = /name="(\w+)"/.exec(sel); return m && Object.hasOwn(varden, m[1]) ? { value: varden[m[1]] } : null; } });
const ORSAK = 'Fel modell för delen, byt till den stora.';

(async () => {
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(html), 'inga serverroller i sidan');
  assert(html.includes('async function ritaStyrTidslinje('), 'funktionen finns i den byggda sidan');

  // ---- ritning: varje stegtyp kompakt, senaste överst ----
  let s = setup();
  await s.ctx.rita(P);
  let h = s.h();
  assert(h.includes('<h2>Tidslinje och styrning</h2>') && h.includes('Tidslinje · 6 steg, senaste överst'), 'rubrik och antal');
  for (const t of ['Planversion', 'Byggorder', 'Försök', 'Ägarbeslut', 'Överstyrning']) assert(h.includes('<span class="tl-typ">' + t + '</span>'), t + ' har en etikett');
  const ordning = ['Del 2: Formulär', 'Ägaren: överstyrde', 'Godkänn byggplanen', 'Försök 7', 'Del 1: Skelett', 'Byggplan version 2'].map((t) => h.indexOf(t));
  assert(ordning.every((i, n) => i > 0 && (n === 0 || i > ordning[n - 1])), 'senaste steget överst');
  assert(h.includes('<span class="chip fel">Fel</span>') && h.includes('<span class="chip projekt">Godkänd</span>') && h.includes('<span class="chip hog">Byggs</span>') && h.includes('<span class="chip projekt">Gäller</span>'), 'utfallet visas');
  assert(h.includes('2,25 kr'), 'kostnaden visas');
  assert(!h.includes('<h4>Observation</h4>'), 'detaljerna är infällda från början');
  // Elak text i rubrik och orsak escapas.
  assert(!h.includes('<img') && !h.includes('<script') && h.includes('&lt;img src=x onerror=alert(1)&gt;') && h.includes('&lt;script&gt;elak()&lt;/script&gt; fel modell'), 'rubrik och orsak escapas');
  // Överstyrningen visar Från → Till och orsak kompakt.
  assert(h.includes('<span class="dampad">Från</span> Val: openai/gpt-kod · Godkänd tid (min): 30 → <span class="dampad">Till</span> Leverantör: anthropic · Modell: kod-stor · Godkänd tid (min): 45'), 'Från → Till');
  assert(h.includes('<span class="dampad">Orsak:</span> &lt;script&gt;'), 'orsaken visas');
  console.log('PASS varje stegtyp ritas kompakt, senaste överst, och elak text escapas');

  // ---- utfällt: de åtta fälten som nyckel/värde-rader, rådata bara i en detalj ----
  for (const x of rader()) {
    assert.equal(await s.ctx.atgard('visa', knapp({ nyckel: x.typ + ':' + x.kalla_id })), true);
  }
  h = s.h();
  for (const f of ['Observation', 'Bedömning', 'Alternativ', 'Beslut', 'Åtgärd', 'Resultat', 'Nästa steg', 'Mandat']) assert.equal(h.split('<h4>' + f + '</h4>').length - 1, 6, f + ' visas för varje steg');
  assert(h.includes('<dt>Budget kvar</dt><dd>320,50 kr</dd>') && h.includes('<dt>Autonominivå</dt><dd>B</dd>') && h.includes('<dt>Handlingar</dt><dd>bygga, publicera</dd>'), 'mandatet som läsbara rader');
  assert(h.includes('<dt>Klart när</dt><dd>CI grön, Sidan svarar</dd>') && h.includes('<dt>Gröna</dt><dd>10</dd>') && h.includes('href="https://github.com/x/y/actions/runs/1"'), 'listor, tester och CI-länk');
  assert(h.includes('<dt>Head</dt><dd><code title="' + SHA + '">cccccccccccc</code></dd>') && h.includes('<dt>PR</dt><dd>#12</dd>'), 'sha och PR kortas');
  assert(h.includes('<dt>Det som hände sedan</dt><dd><dl class="tl-dl">'), 'nästa steg visar det som faktiskt hände');
  assert(h.includes('<dt>Från</dt><dd><dl class="tl-dl">') && h.includes('<dt>Till</dt><dd><dl class="tl-dl">'), 'överstyrningens från och till i detaljen');
  assert(h.includes('Två delar &lt;b&gt;först&lt;/b&gt;'), 'motiveringen escapas');
  const forstaFalt = h.indexOf('<h4>Observation</h4>'), radata = h.indexOf('<summary>Visa rådata</summary>');
  assert(forstaFalt > 0 && radata > forstaFalt && /<details class="fas-details tl-ra"><summary>Visa rådata<\/summary><pre>/.test(h), 'rådata finns bara som en detalj efter fälten');
  assert(!/<pre>[^<]*<img/.test(h) && h.includes('&quot;steg_nr&quot;: 6'), 'rådata escapas');
  // Överstyr finns på försök och byggorder, inte på andra typer; en godkänd del kan inte överstyras.
  assert.equal(h.split('data-tl-form="overstyr"').length - 1, 2, 'överstyr på försöket och den pågående byggordern');
  assert(h.includes('data-nyckel="forsok:7"') && h.includes('data-nyckel="byggorder:' + O1 + '"') && !h.includes('data-tl-form="overstyr" data-nyckel="byggorder:' + O2 + '"'), 'rätt steg');
  assert(h.includes('Delen är godkänd; det finns inget nästa försök att styra.'), 'godkänd del');
  assert(h.includes('<option value="anthropic|kod-stor">anthropic / kod-stor</option>') && h.includes('<option value="openai|gpt-kod">') && !h.includes('mistral|skriv'), 'modellerna är routningens kodklasser, en gång var');
  await s.ctx.atgard('visa', knapp({ nyckel: 'forsok:7' }));
  assert(!s.h().includes('data-nyckel="forsok:7">'), 'steget fälls in igen');
  // Tre punkter (Hände, Varför, Nu) överst; de åtta fälten bara bakom "Visa hela underlaget".
  assert.equal(h.split('<ul class="tl-tre">').length - 1, 6, 'tre punkter för varje utfällt steg');
  for (const k of ['Hände', 'Varför', 'Nu']) assert.equal(h.split('<li><b>' + k + ':</b> ').length - 1, 6, k + ' för varje steg');
  assert(h.indexOf('<ul class="tl-tre">') < h.indexOf('<summary>Visa hela underlaget</summary>') && h.indexOf('<summary>Visa hela underlaget</summary>') < h.indexOf('<h4>Observation</h4>'), 'punkterna först, underlaget infällt');
  assert(h.includes('<li><b>Varför:</b> Zeus valde openai/gpt-kod (nivå 2)') && /<li><b>Hände:<\/b> Fel \(ci_rod\) · 1,25 kr, 4 min, −17 % mot prognos/.test(h), 'försökets punkter');
  assert(!/<li>[^<]*<b>[^<]*<\/b>[^<]*<(img|script)/.test(h), 'punkterna escapas');
  // Ett besvarat ägarbeslut har ingen svarslänk; en väntande fråga säger vad ja och nej betyder och länkar till kön.
  assert(!h.includes('Svara i beslutskön'), 'ingen svarslänk för ett besvarat beslut');
  {
    const v = setup({ tidslinje: [steg(1, 'agarbeslut', U(900), 'Del 5 stoppad vid kostnadstak', { beslut: { av: 'agaren', status: 'vantar' },
      alternativ: { vid_ja: 'Claude kör delen igen <b>nu</b>.', vid_nej: 'Delen står still.' }, atgard: { roll: 'agaren' } })] });
    await v.ctx.rita(P); await v.ctx.atgard('visa', knapp({ nyckel: 'agarbeslut:' + U(900) }));
    const hv = v.h();
    assert(hv.includes('<a href="#beslut">Svara i beslutskön →</a>') && hv.includes('<b>Ja betyder:</b> Claude kör delen igen &lt;b&gt;nu&lt;/b&gt;.') && hv.includes('<b>Nej betyder:</b> Delen står still.'), 'väntande fråga: ja, nej och länk till kön');
  }
  console.log('PASS tre punkter per steg; de åtta fälten och rådata bara bakom detaljer');

  // Begränsningen: 30 senaste och Visa fler.
  const manga = Array.from({ length: 45 }, (_, i) => steg(i + 1, 'agarbeslut', U(500 + i), 'Fråga ' + (i + 1), { beslut: { av: 'agaren', status: 'ja' }, atgard: { roll: 'agaren' } }));
  s = setup({ tidslinje: manga }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Fråga 45') && h.includes('Fråga 16') && !h.includes('Fråga 15<') && h.includes('Visa fler (15 till)'), '30 senaste');
  await s.ctx.atgard('fler'); h = s.h();
  assert(h.includes('Fråga 1<') && !h.includes('Visa fler'), 'Visa fler visar resten');
  s = setup({ tidslinje: [] }); await s.ctx.rita(P);
  assert(s.h().includes('Zeus har inte tagit några steg i projektet än.'), 'tom tidslinje sägs ut');
  console.log('PASS 30 senaste och Visa fler');

  // ---- kontraktsbrott och okänt ----
  let bruten = rader(); bruten[2].typ = 'nagot';
  s = setup({ tidslinje: bruten }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – tidslinjen följer inte kontraktet') && !h.includes('Försök 7'), 'okänd stegtyp gör tidslinjen okänd');
  bruten = rader(); delete bruten[0].mandat.autonomi;
  s = setup({ tidslinje: bruten }); await s.ctx.rita(P);
  assert(s.h().includes('Okänt – tidslinjen följer inte kontraktet'), 'saknat fält');
  s = setup({ rpcSvar: { zeus_projekt_tidslinje: { rader: [] } } }); await s.ctx.rita(P);
  assert(s.h().includes('Okänt – tidslinjen följer inte kontraktet'), 'fel form');
  s = setup({ rpcFel: { zeus_projekt_tidslinje: { code: 'PGRST202', message: 'Could not find the function public.zeus_projekt_tidslinje in the schema cache' } } }); await s.ctx.rita(P);
  assert(s.h().includes('Okänt – migration 209 och 210 är inte i drift'), 'migrationen inte i drift');
  s = setup({ rpcFel: { zeus_projekt_tidslinje: { message: 'zeus_spärr: bara ägaren läser projektets tidslinje' } } }); await s.ctx.rita(P);
  assert(s.h().includes('Okänt – Bara ägaren läser projektets tidslinje'), 'spärren visas utan prefix');
  s = setup({ paus: [{ project_id: P, lage: 'kanske', fas_fore: 'Bygge', begard_at: T(1) }] }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – pausläget har oväntad form') && !h.includes('data-tl-form="pausa"') && !h.includes('data-tl-form="ateruppta"'), 'okänt pausläge ger ingen pausknapp');
  s = setup({ felTabell: 'zeus_routing' }); await s.ctx.rita(P); await s.ctx.atgard('visa', knapp({ nyckel: 'forsok:7' }));
  assert(s.h().includes('Modellistan kunde inte läsas; skriv leverantör och modell.'), 'utan modellista: fritext');
  s = setup(); await s.ctx.rita('inte-ett-id');
  assert(s.h().includes('Okänt – inget projekt är valt') && !s.anrop.length, 'okänt id läser inget');
  console.log('PASS kontraktsbrott och saknade källor visas som okänt');

  // ---- Korrigera riktning ----
  s = setup(); await s.ctx.rita(P);
  assert(s.h().includes('data-tl-form="riktning"') && s.h().includes('inget byggs på den förrän du har sagt ja'), 'riktningen förklaras');
  await s.ctx.formular(form('riktning', { instruktion: 'För kort' }));
  assert(!s.skriv().length && !s.fragor.length && s.meddelande() === 'Instruktionen måste vara 10–2 000 tecken. Inget skickades.', 'för kort instruktion stoppas i klienten');
  await s.ctx.formular(form('riktning', { instruktion: 'x'.repeat(2001) }));
  assert(!s.skriv().length, 'för lång instruktion stoppas');
  await s.ctx.formular(form('riktning', { instruktion: '  Bygg betalningen före formuläret  ' }));
  assert.deepEqual(s.rpc('zeus_riktning_korrigera'), [{ p_projekt: P, p_instruktion: 'Bygg betalningen före formuläret' }], 'rätt RPC och argument');
  assert(s.fragor[0].includes('beslutskön') && s.fragor[0].includes('inget byggs på den nya riktningen före det'), 'bekräftelsen säger att inget byggs före ja');
  assert(s.meddelande().includes('Ett nytt planförslag kommer i beslutskön') && s.rpc('zeus_projekt_tidslinje').length === 2, 'tidslinjen läses om efter lyckat anrop');
  s = setup({ confirmSvar: false }); await s.ctx.rita(P);
  await s.ctx.formular(form('riktning', { instruktion: 'Bygg betalningen före formuläret' }));
  assert(s.fragor.length === 1 && !s.skriv().length, 'nej i bekräftelsen skickar inget');
  s = setup({ rpcFel: { zeus_riktning_korrigera: { message: 'zeus_spärr: ett planeringsuppdrag för projektet pågår redan; svara på dess förslag först' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('riktning', { instruktion: 'Bygg betalningen före formuläret' }));
  assert(s.meddelande() === 'Ett planeringsuppdrag för projektet pågår redan; svara på dess förslag först' && !s.ctx.lage().osaker && s.h().includes('Ett planeringsuppdrag för projektet pågår redan'), 'spärren visas som text utan prefix och låser inte');
  console.log('PASS Korrigera riktning');

  // ---- Överstyr ----
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('overstyr', { modellval: 'anthropic|kod-stor', godkand_min: '45', dela: 'nej', orsak: ORSAK }, { nyckel: 'forsok:7' }));
  assert.deepEqual(s.rpc('zeus_beslut_overstyr'), [{ p_kalla: 'byggorder', p_id: O1, p_nytt: { leverantor: 'anthropic', modell: 'kod-stor', godkand_min: 45, dela: false }, p_orsak: ORSAK }], 'försöket överstyrs via sin byggorder');
  assert(s.fragor[0].includes('Del 1: Skelett') && s.fragor[0].includes('Modell: anthropic / kod-stor') && s.fragor[0].includes('Orsak: ' + ORSAK), 'bekräftelsen visar order, val och orsak');
  assert(s.meddelande() === 'Överstyrningen gäller från nästa försök på delen.', 'klart');
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('overstyr', { modellval: 'annan', leverantor: 'gemini_vertex_eu', modell: 'pro-x', orsak: ORSAK }, { nyckel: 'byggorder:' + O1 }));
  assert.deepEqual(s.rpc('zeus_beslut_overstyr')[0], { p_kalla: 'byggorder', p_id: O1, p_nytt: { leverantor: 'gemini_vertex_eu', modell: 'pro-x' }, p_orsak: ORSAK }, 'byggordern med en egen modell');
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('overstyr', { dela: 'ja', orsak: ORSAK }, { nyckel: 'byggorder:' + O1 }));
  assert.deepEqual(s.rpc('zeus_beslut_overstyr')[0].p_nytt, { dela: true }, 'bara dela');
  for (const [varden, text] of [
    [{ orsak: ORSAK }, 'Välj minst en ändring'],
    [{ godkand_min: '181', orsak: ORSAK }, 'Godkänd tid måste vara 1–180 minuter.'],
    [{ godkand_min: '0', orsak: ORSAK }, 'Godkänd tid måste vara 1–180 minuter.'],
    [{ modellval: 'annan', leverantor: 'openai', orsak: ORSAK }, 'Ange både leverantör och modell-id'],
    [{ modellval: 'mistral|skriv', orsak: ORSAK }, 'Modellen finns inte i listan'],
    [{ dela: 'ja', orsak: 'kort' }, 'Orsaken måste vara 10–2 000 tecken. Inget skickades.'],
  ]) {
    s = setup(); await s.ctx.rita(P);
    await s.ctx.formular(form('overstyr', varden, { nyckel: 'byggorder:' + O1 }));
    assert(!s.skriv().length && !s.fragor.length && s.meddelande().startsWith(text), 'stoppas i klienten: ' + text);
  }
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('overstyr', { dela: 'ja', orsak: ORSAK }, { nyckel: 'byggorder:' + O2 }));
  await s.ctx.formular(form('overstyr', { dela: 'ja', orsak: ORSAK }, { nyckel: 'agarbeslut:' + BES }));
  assert(!s.skriv().length, 'godkänd del och andra stegtyper överstyrs inte');
  s = setup({ rpcSvar: { zeus_beslut_overstyr: { overstyrning_id: 12, order_id: O2, fran: {}, till: { dela: true }, ersatter: null } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('overstyr', { dela: 'ja', orsak: ORSAK }, { nyckel: 'byggorder:' + O1 }));
  assert(s.ctx.lage().osaker && s.h().includes('Svaret kunde inte bekräftas') && s.h().includes('data-tl-atgard="kontrollerat"'), 'svar för fel order låser');
  await s.ctx.formular(form('riktning', { instruktion: 'Bygg betalningen före formuläret' }));
  assert.equal(s.skriv().length, 1, 'inget nytt skickas medan läget är oklart');
  await s.ctx.atgard('kontrollerat');
  assert(!s.ctx.lage().osaker, 'låset släpps efter omläsning och ägarens intygande');
  console.log('PASS Överstyr');

  // ---- Paus och återuppta ----
  s = setup(); await s.ctx.rita(P); h = s.h();
  assert(h.includes('<span class="chip projekt">Zeus arbetar</span>') && h.includes('data-tl-form="pausa"') && !h.includes('data-tl-form="ateruppta"'), 'aktivt läge ger Pausa');
  await s.ctx.formular(form('pausa', { orsak: 'kort' }));
  assert(!s.skriv().length && s.meddelande().startsWith('Orsaken måste vara 10–2 000 tecken'), 'för kort orsak stoppas');
  await s.ctx.formular(form('ateruppta', { orsak: '' }));
  assert(!s.skriv().length, 'ett aktivt projekt återupptas inte');
  await s.ctx.formular(form('pausa', { orsak: '' }));
  assert.deepEqual(s.rpc('zeus_projekt_pausa_checkpoint'), [{ p_projekt: P }], 'paus utan orsak');
  assert(s.fragor[0].includes('Pausa projektet efter pågående del?'), 'bekräftelsen');
  h = s.h();
  assert(h.includes('<span class="chip hog">Pausas när pågående del är klar</span>') && h.includes('data-tl-form="ateruppta"') && s.meddelande().includes('pausas när pågående del är klar'), 'läget pausar visas efter omläsning');
  await s.ctx.formular(form('ateruppta', { orsak: 'Pausen behövs inte längre.' }));
  assert.deepEqual(s.rpc('zeus_projekt_ateruppta'), [{ p_projekt: P, p_orsak: 'Pausen behövs inte längre.' }], 'återuppta med orsak');
  assert(s.meddelande() === 'Projektet arbetar igen. Nästa del har fått sin order.' && s.h().includes('Zeus arbetar'), 'aktivt igen');
  s = setup({ paus: [{ project_id: P, lage: 'pausad', fas_fore: 'Bygge', begard_at: T(1), pausad_at: T(2), upptagen_at: null, overstyrning_id: 3 }] }); await s.ctx.rita(P);
  assert(s.h().includes('<span class="chip fel">Pausat</span>') && s.h().includes('Återuppta projektet'), 'pausat läge');
  s = setup({ rpcFel: { zeus_projekt_pausa_checkpoint: { message: 'zeus_spärr: projektet är inte aktivt (status pausad, fas Pausat)' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('pausa', {}));
  assert(s.meddelande() === 'Projektet är inte aktivt (status pausad, fas Pausat)' && !s.ctx.lage().osaker, 'spärren visas');
  s = setup({ rpcSvar: { zeus_projekt_pausa_checkpoint: { overstyrning_id: 13, project_id: P, lage: 'aktiv', pagaende: { ordrar: [], korningar: 0, uppdrag: 0 } } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('pausa', {}));
  assert(s.ctx.lage().osaker, 'kontraktsbrott i svaret låser');
  console.log('PASS Pausa efter denna del och Återuppta');

  // ---- Återställ ----
  s = setup(); await s.ctx.rita(P); h = s.h();
  assert(h.includes('data-tl-form="forhandsvisa"') && !h.includes('data-tl-form="aterstall"'), 'bara förhandsvisning före en förhandsvisning');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(!s.rpc('zeus_aterstall').length, 'ingen återställning utan förhandsvisning');
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod' }));
  assert.deepEqual(s.rpc('zeus_aterstall_forhandsvisa'), [{ p_projekt: P, p_typ: 'kod', p_mal: null }], 'förhandsvisningen utan mål ger kandidaterna');
  assert(!s.fragor.length, 'förhandsvisningen ändrar inget och kräver ingen bekräftelse');
  h = s.h();
  assert(h.includes('<option value="' + SHA + '">Del 2: Formulär &lt;b&gt; (PR #13) · ccccccc') && h.includes('Välj ett mål ur listan och förhandsvisa igen.'), 'kandidaterna som mål');
  assert(/<button type="submit" class="farlig" data-tl-bekrafta disabled>/.test(h), 'bekräfta är avstängd utan mål');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(!s.rpc('zeus_aterstall').length, 'och kan inte skickas');
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod', mal: SHA }));
  h = s.h();
  assert(h.includes('Det här händer om du bekräftar') && h.includes('<h4>Nu</h4>') && h.includes('<h4>Efter</h4>') && h.includes('Så görs det:</span> Molnet skapar en gren från main'), 'förhandsvisningen visar från, till och så görs det');
  assert(/<button type="submit" class="farlig" data-tl-bekrafta>Återställ koden<\/button>/.test(h), 'bekräfta är på när förhandsvisningen är giltig');
  await s.ctx.formular(form('aterstall', { orsak: 'kort' }));
  assert(!s.rpc('zeus_aterstall').length && s.meddelande().startsWith('Orsaken måste vara 10–2 000 tecken'), 'för kort orsak stoppas');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert.deepEqual(s.rpc('zeus_aterstall'), [{ p_projekt: P, p_typ: 'kod', p_mal: SHA, p_orsak: ORSAK }], 'återställ med förhandsvisat mål');
  assert(s.fragor[0].includes('Återställ koden?') && s.fragor[0].includes('Molnet skapar en gren'), 'bekräftelsen visar vad som görs');
  assert(s.meddelande().includes('Molnet öppnar en PR från grenen zeus/aterstall-1') && s.ctx.lage().ater === null && !s.h().includes('data-tl-form="aterstall"'), 'klart och förhandsvisningen nollställd');
  // Ogiltig förhandsvisning: hindret visas och bekräfta är avstängd.
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'plan' }));
  await s.ctx.formular(form('forhandsvisa', { typ: 'plan', mal: PLAN_GL }));
  assert.deepEqual(s.rpc('zeus_aterstall_forhandsvisa')[1], { p_projekt: P, p_typ: 'plan', p_mal: PLAN_GL });
  h = s.h();
  assert(h.includes('Går inte att återställa:</b> planen kostar 40 kr men bara 20 kr återstår') && /data-tl-bekrafta disabled>Återställ planen<\/button><span class="dampad">Avstängd: planen kostar/.test(h), 'giltig=false: hindret visas och bekräfta är avstängd');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(!s.rpc('zeus_aterstall').length && !s.fragor.length, 'ogiltig återställning skickas aldrig');
  // Byter ägaren typ används inte förra typens mål.
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod', mal: PLAN_GL }));
  assert.deepEqual(s.rpc('zeus_aterstall_forhandsvisa')[2], { p_projekt: P, p_typ: 'kod', p_mal: null }, 'nytt typval börjar utan mål');
  // Autonomi: målet är uppgiftstypen, inget val behövs.
  s = setup(); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'autonomi', mal: 'x' }));
  assert.deepEqual(s.rpc('zeus_aterstall_forhandsvisa')[0], { p_projekt: P, p_typ: 'autonomi', p_mal: null });
  assert(s.h().includes('Tre godkända &lt;i&gt;i rad&lt;/i&gt;') && /data-tl-bekrafta>Återställ autonominivån/.test(s.h()), 'Zeus ändringar listas och bekräfta är på');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert.deepEqual(s.rpc('zeus_aterstall')[0], { p_projekt: P, p_typ: 'autonomi', p_mal: null, p_orsak: ORSAK });
  assert(s.meddelande() === 'Autonominivån är återställd (nu B).', 'klart');
  // Kontraktsbrott i förhandsvisningen: okänt och avstängt.
  s = setup({ rpcSvar: { zeus_aterstall_forhandsvisa: { typ: 'kod', giltig: 'ja' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod' }));
  assert(s.h().includes('Okänt – förhandsvisningen följer inte kontraktet. Återställ är avstängd.') && !s.h().includes('data-tl-bekrafta'), 'kontraktsbrott ger ingen bekräftelse');
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(!s.rpc('zeus_aterstall').length, 'och inget skickas');
  s = setup({ rpcFel: { zeus_aterstall_forhandsvisa: { message: 'zeus_spärr: bara ägaren förhandsvisar en återställning' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod' }));
  assert(s.h().includes('Bara ägaren förhandsvisar en återställning'), 'spärren i förhandsvisningen visas');
  s = setup({ rpcFel: { zeus_aterstall: { message: 'zeus_spärr: en återställning av koden pågår redan' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod' })); await s.ctx.formular(form('forhandsvisa', { typ: 'kod', mal: SHA }));
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(s.meddelande() === 'En återställning av koden pågår redan' && !s.ctx.lage().osaker, 'spärren vid återställning');
  s = setup({ rpcSvar: { zeus_aterstall: { overstyrning_id: 15, typ: 'plan', status: 'forslag' } } }); await s.ctx.rita(P);
  await s.ctx.formular(form('forhandsvisa', { typ: 'kod' })); await s.ctx.formular(form('forhandsvisa', { typ: 'kod', mal: SHA }));
  await s.ctx.formular(form('aterstall', { orsak: ORSAK }));
  assert(s.ctx.lage().osaker && s.meddelande().startsWith('Svaret kunde inte bekräftas'), 'svar för fel typ låser');
  console.log('PASS Återställ visar förhandsvisningen före bekräftelsen');

  // ---- kontrakten ----
  const filer = { args: 'zeus_projekt_tidslinje.args', rader: 'zeus_projekt_tidslinje.response' };
  for (const [n, f] of [['riktning', 'zeus_riktning_korrigera'], ['overstyr', 'zeus_beslut_overstyr'], ['paus', 'zeus_projekt_pausa_checkpoint'], ['ateruppta', 'zeus_projekt_ateruppta'], ['forhand', 'zeus_aterstall_forhandsvisa'], ['aterstall', 'zeus_aterstall']]) {
    filer[n + 'Args'] = f + '.args'; filer[n + 'Svar'] = f + '.response';
  }
  const k = JSON.parse(JSON.stringify(s.ctx.TL_V3));
  for (const [n, f] of Object.entries(filer)) assert.deepEqual(k[n], JSON.parse(read('../contracts/rpc/' + f + '.schema.json')), n + ' är kontraktsfilen');
  assert.deepEqual(k.routing, JSON.parse(read('../contracts/views/zeus_routing.row.schema.json')));
  const access = JSON.parse(read('../contracts/sites-access.json'));
  for (const f of new Set(Object.values(filer).map((f) => f.split('.')[0]))) assert.equal(access.rpc[f], 'rpc/' + f + '.args.schema.json', f + ' finns i sites-access');
  for (const t of ['zeus_projekt_paus', 'zeus_routing']) assert(access.tables.includes(t), t + ' finns i sites-access');
  const src = read('v3/src/js/53b-tidslinje.js');
  assert(!/\.(insert|update|upsert)\(/.test(src) && !/sb\.from\([^)]*\)[^;\n]*\.delete\(/.test(src), 'inga tabellskrivningar');
  assert.deepEqual([...new Set([...src.matchAll(/sb\.from\('([a-z_]+)'\)/g)].map((m) => m[1]))].sort(), ['zeus_projekt_paus', 'zeus_routing'], 'bara pausläget och routningen läses som tabeller');
  const paritet = JSON.parse(read('v3/PARITET.json')).rader;
  for (const id of ['styr.tidslinje', 'styr.riktning', 'styr.overstyr', 'styr.paus-checkpoint', 'styr.aterstall'])
    assert.equal(paritet.find((r) => r.id === id)?.status, 'byggd', id + ' är byggd');
  console.log('PASS scheman är kontraktsfilerna, anropen finns i sites-access och PARITET är uppdaterad');
  console.log('test-v3-styrkontroller: ok');
})().catch((e) => { console.error(e); process.exit(1); });
