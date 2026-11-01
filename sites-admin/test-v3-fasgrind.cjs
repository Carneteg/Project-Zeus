// Kommandobryggan v3 skiva 4: cellens Styrning → steg och fasgrind (migration 195).
// ritaStyrFasgrind(projekt) fyller <section id="styrFasgrind">. Provet kör den byggda sidan i en vm med en
// låtsasklient som spelar databasen: en cell går från steg 0 till 1 med grön grind, men bara via en fråga i
// beslutskön och ägarens ja. Okända källor (även när migrationen inte är i drift) visas som okända, aldrig som
// tomma eller gröna; varje skrivning kräver bekräftelse, kontrollerade argument och ett svar enligt kontraktet.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const P = U(50), ANNAN = U(51), INI = U(60), MS = U(61), KRAV = U(70), BEG = U(80), BES = U(81);
const T = new Date(Date.now() - 36e5).toISOString();

const cell = (o = {}) => ({
  project_id: P, projekt: 'Polymorphic <AI>', status: 'aktiv', fas: 'Idé', steg: 0, nasta_steg: 1, nasta_fas: 'Validering',
  krav_antal: 2, krav_uppfyllda: 2, grind_gron: true, kill_utlosta: [], begaran_id: null, beslut_id: null, begaran_status: null,
  begaran_till_steg: null, begaran_skapad_at: null, beslut_besvarad_at: null, ...o,
});
const krav = (o) => ({ project_id: P, steg: 0, till_steg: 1, nasta: true, obligatorisk: true, uppfylld: true, bevis: null, kalla: null, uppfylld_at: null, ...o });
const bas = () => ({
  zeus_cell_styrning: [cell()],
  zeus_fasgrind_status: [
    krav({ krav_id: U(1), typ: 'milstolpe_satt', rubrik: 'Ett aktivt initiativ med en milstolpe', bevis: '1 öppna eller nådda milstolpar <b>', kalla: 'zeus_milstolpar' }),
    krav({ krav_id: U(2), typ: 'inga_kill', rubrik: 'Inga utlösta kill-kriterier', bevis: 'Inga utlösta', kalla: 'zeus_milstolpar, zeus_projekt_status' }),
    krav({ krav_id: U(3), typ: 'efterfragebevis', till_steg: 2, nasta: false, uppfylld: false, rubrik: 'Efterfrågebevis med källa', bevis: 'Betalningar 0 av 3', kalla: 'zeus_efterfragebevis' }),
    krav({ krav_id: KRAV, typ: 'manuellt', till_steg: 2, nasta: false, uppfylld: false, rubrik: 'Landningssidan finns', bevis: 'Bevis saknas', kalla: null }),
  ],
  zeus_milstolpar_status: [{
    milstolpe_id: MS, initiativ_id: INI, initiativ: 'Prova betalviljan', initiativ_status: 'aktivt', project_id: P, titel: 'Fem intervjuer <i>',
    mal: 'Fem kunder bekräftar priset', kill_kriterium: 'Färre än två vill betala', kill_senast: '2026-12-31', till_steg: null, status: 'oppen',
    kill_utlost: false, kill_orsak: null, bevis_kalla: null, bevis_text: null, markerad_at: null, skapad_at: T,
  }],
  zeus_initiativ: [{ id: INI, project_id: P, titel: 'Prova betalviljan', hypotes: 'Kunder <script>betalar</script>', status: 'aktivt', skapad_at: T }],
  zeus_efterfragebevis: [
    { id: U(90), project_id: P, typ: 'svar', antal: 2, kalla: 'https://example.com/intervjuer', beskrivning: null, aktor: 'Tobias', created_at: T },
    { id: U(91), project_id: P, typ: 'betalningar', antal: 1, kalla: 'javascript:alert(1)', beskrivning: 'Prov', aktor: 'service', created_at: T },
  ],
});

function setup(data, { confirmSvar = true, felTabell = null, felKod = null, ignoreraFilter = false, rpcSvar = {}, rpcFel = {} } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  nod('styrFasgrind');
  const fraga = (tabell) => {
    const filter = [];
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; },
      eq(c, v) { filter.push([c, v]); return k; },
      then(f, r) {
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { code: felKod || 'XX000', message: felKod === 'PGRST205' ? "Could not find the table 'public." + tabell + "' in the schema cache" : 'nej' } }).then(f, r);
        const rader = (data[tabell] || []).filter((x) => ignoreraFilter || filter.every(([c, v]) => x[c] === v));
        return Promise.resolve({ data: JSON.parse(JSON.stringify(rader)), error: null }).then(f, r);
      },
    };
    return k;
  };
  // Låtsasdatabasen: begäran lägger en väntande fråga; höjningen kräver ja och höjer ett steg.
  const db = {
    zeus_steg_begar: (a) => {
      const c = data.zeus_cell_styrning[0];
      Object.assign(c, { begaran_id: BEG, beslut_id: BES, begaran_status: 'vantar', begaran_till_steg: c.steg + 1, begaran_skapad_at: T });
      return { begaran_id: BEG, beslut_id: BES, project_id: a.p_project_id, fran_steg: c.steg, till_steg: c.steg + 1, status: 'vantar' };
    },
    zeus_steg_verkstall: (a) => {
      const c = data.zeus_cell_styrning[0];
      if (c.begaran_status !== 'ja') return { error: { message: 'zeus_spärr: steget höjs bara efter ditt ja (beslutet är ' + c.begaran_status + ')' } };
      Object.assign(c, { steg: c.steg + 1, fas: 'Validering', nasta_steg: 2, nasta_fas: 'Bygge', begaran_status: 'verkstalld', grind_gron: false, krav_uppfyllda: 1 });
      for (const r of data.zeus_fasgrind_status) { r.steg = 1; r.nasta = r.till_steg === 2; }
      return { begaran_id: a.p_begaran_id, project_id: P, status: 'verkstalld', steg: 1, fas: 'Validering', resultat: 'Steget höjdes från 0 (Idé) till 1 (Validering).' };
    },
    zeus_initiativ_skapa: (a) => ({ id: U(100), project_id: a.p_project_id, titel: a.p_titel, status: 'aktivt' }),
    zeus_milstolpe_skapa: (a) => ({ id: U(101), initiativ_id: a.p_initiativ_id, project_id: P, status: 'oppen' }),
    zeus_milstolpe_markera: (a) => ({ id: a.p_milstolpe_id, project_id: P, status: a.p_status }),
    zeus_efterfragebevis_lagg_till: (a) => ({ id: U(102), project_id: a.p_project_id, typ: a.p_typ, antal: a.p_antal }),
    zeus_fasgrind_krav_lagg_till: (a) => ({ id: U(103), project_id: a.p_project_id, till_steg: a.p_till_steg, obligatorisk: a.p_obligatorisk }),
    zeus_fasgrind_krav_uppfyll: (a) => ({ id: a.p_krav_id, project_id: P, uppfylld: true }),
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      anrop.push([n, a]);
      if (Object.hasOwn(rpcFel, n)) return { data: null, error: rpcFel[n] };
      if (Object.hasOwn(rpcSvar, n)) return { data: rpcSvar[n], error: null };
      if (!db[n]) return { data: null, error: null };
      const s = db[n](a);
      return s.error ? { data: null, error: s.error } : { data: s, error: null };
    },
  };
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(300) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.rita=ritaStyrFasgrind;this.atgard=fasAtgard;this.formular=fasFormular;', ctx);
  const rpc = (n) => anrop.filter((a) => a[0] === n).map((a) => a[1]);
  return { ctx, nod, anrop, fragor, rpc, data, h: () => nbsp(nod('styrFasgrind').innerHTML) };
}
const knapp = (dataset) => ({ dataset });
const form = (typ, dataset, varden) => ({ dataset: { fasForm: typ, ...dataset }, querySelector: (sel) => { const m = /name="(\w+)"/.exec(sel); if (!m || !Object.hasOwn(varden, m[1])) return null; const v = varden[m[1]]; return typeof v === 'boolean' ? { checked: v, value: 'on' } : { value: v }; } });

(async () => {
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(html), 'inga serverroller i sidan');
  assert(html.includes('async function ritaStyrFasgrind('), 'funktionen finns i den byggda sidan');

  // Grön grind: steg, krav, initiativ, milstolpe och bevis visas; text escapas och bara riktiga länkar länkas.
  let s = setup(bas());
  await s.ctx.rita(P);
  let h = s.h();
  assert(h.includes('Steg 0 · Idé') && h.includes('Nästa: steg 1 · Validering'), 'steget visas');
  assert(h.includes('Grinden till steg 1 · 2 av 2 krav uppfyllda') && h.includes('Ett aktivt initiativ med en milstolpe'), 'grindens krav visas');
  assert(!h.includes('Efterfrågebevis med källa') && !h.includes('Landningssidan finns</td>'), 'bara nästa stegs krav i grinden');
  assert(h.includes('1 öppna eller nådda milstolpar &lt;b&gt;') && h.includes('Fem intervjuer &lt;i&gt;') && h.includes('Kunder &lt;script&gt;'), 'text escapas');
  assert(h.includes('href="https://example.com/intervjuer"') && !h.includes('href="javascript:'), 'bara http(s) länkas');
  assert(h.includes('data-fas-atgard="begar"') && h.includes('Begär steg upp'), 'knappen visas med grön grind');
  assert(h.includes('Färre än två vill betala') && h.includes('sista datum 2026-12-31'), 'kill-kriteriet visas');
  assert(/<details class="fas-details"><summary>Ny milstolpe<\/summary><form/.test(h) && h.includes('data-fas-form="bevis"') && h.includes('data-fas-form="krav"'), 'formulären ligger i details');

  // Projektet kan ges som objekt; utan element eller med okänt id händer inget farligt.
  s = setup(bas()); await s.ctx.rita({ id: P }); assert(s.h().includes('Steg 0 · Idé'), 'projektet som objekt');
  s = setup(bas()); await s.ctx.rita('inte-ett-id'); assert(s.h().includes('Okänt – inget projekt är valt') && !s.h().includes('Begär'), 'okänt id');

  // Röd grind: ett krav saknas → ingen knapp, även om databasen säger grönt.
  let d = bas(); d.zeus_fasgrind_status[0].uppfylld = false; d.zeus_cell_styrning[0].krav_uppfyllda = 1; d.zeus_cell_styrning[0].grind_gron = false;
  s = setup(d); await s.ctx.rita(P); h = s.h();
  assert(h.includes('✕ Saknas') && !h.includes('data-fas-atgard="begar"') && h.includes('visas när alla obligatoriska krav'), 'röd grind ger ingen knapp');
  d = bas(); d.zeus_fasgrind_status[0].uppfylld = false;
  s = setup(d); await s.ctx.rita(P);
  assert(!s.h().includes('data-fas-atgard="begar"'), 'klienten litar inte på grind_gron ensam');
  d = bas(); d.zeus_fasgrind_status = d.zeus_fasgrind_status.filter((r) => !r.nasta); d.zeus_cell_styrning[0].krav_antal = 0;
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('Grinden har inga krav för nästa steg') && !s.h().includes('data-fas-atgard="begar"'), 'grind utan krav är inte grön');
  d = bas(); d.zeus_cell_styrning[0].krav_antal = 3;
  s = setup(d); await s.ctx.rita(P);
  assert(!s.h().includes('data-fas-atgard="begar"'), 'saknade kravrader stänger knappen');

  // Utlösta kill-kriterier syns och stänger grinden.
  d = bas(); d.zeus_cell_styrning[0].kill_utlosta = ['Milstolpe Fem intervjuer: markerat utlöst: <b>bara en</b>']; d.zeus_cell_styrning[0].grind_gron = false;
  d.zeus_milstolpar_status[0].kill_utlost = true; d.zeus_milstolpar_status[0].status = 'utlost'; d.zeus_milstolpar_status[0].kill_orsak = 'markerat utlöst';
  d.zeus_milstolpar_status[0].bevis_kalla = 'https://example.com/x';
  s = setup(d); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Utlösta kill-kriterier (1)') && h.includes('&lt;b&gt;bara en&lt;/b&gt;') && h.includes('Kill: markerat utlöst') && !h.includes('data-fas-atgard="begar"'), 'kill-kriterier syns och stänger grinden');

  d = bas(); d.zeus_cell_styrning[0].kill_utlosta = ['Stoppkriterium: ingen verifierad intäkt'];
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('Stoppkriterium: ingen verifierad intäkt') && !s.h().includes('data-fas-atgard="begar"'), 'ett utlöst kill-kriterium stänger knappen även om resten är grönt');

  // Migrationen inte i drift: okänt, aldrig tomt eller grönt.
  s = setup(bas(), { felTabell: 'zeus_cell_styrning', felKod: 'PGRST205' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – migration 195 är inte i drift') && h.includes('okända, inte gröna') && !h.includes('Begär steg upp') && !h.includes('Steg 0'), 'cellen okänd när 195 inte är i drift');
  s = setup(bas(), { felTabell: 'zeus_fasgrind_status', felKod: '42P01' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – migration 195 är inte i drift') && h.includes('visas inte som grönt') && !h.includes('data-fas-atgard="begar"'), 'grinden okänd');
  s = setup(bas(), { felTabell: 'zeus_milstolpar_status' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – zeus_milstolpar_status kunde inte läsas') && !h.includes('Inga initiativ än'), 'okända milstolpar är inte tomma');
  s = setup(bas(), { felTabell: 'zeus_efterfragebevis' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – zeus_efterfragebevis kunde inte läsas') && !h.includes('Inga efterfrågebevis'), 'okända bevis är inte tomma');
  d = bas(); d.zeus_cell_styrning[0].steg = 'noll';
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('följer inte kontraktet') && !s.h().includes('Begär'), 'en rad som bryter kontraktet gör cellen okänd');
  d = bas(); d.zeus_fasgrind_status.push(krav({ project_id: ANNAN, krav_id: U(9), typ: 'manuellt', rubrik: 'Annat projekt' }));
  s = setup(d, { ignoreraFilter: true }); await s.ctx.rita(P);
  assert(s.h().includes('zeus_fasgrind_status följer inte kontraktet') && !s.h().includes('Annat projekt'), 'rader för ett annat projekt gör källan okänd');
  d = bas(); d.zeus_cell_styrning = [];
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('Okänt – projektet finns inte i styrningen'), 'saknad cell är okänd');

  // Steg 0 → 1: begäran (bekräftad) lägger en fråga i kön; steget höjs inte förrän ägaren sagt ja.
  s = setup(bas(), { confirmSvar: false }); await s.ctx.rita(P);
  await s.ctx.atgard('begar', knapp({ projekt: P }));
  assert(s.fragor.length === 1 && s.rpc('zeus_steg_begar').length === 0, 'nej i bekräftelsen skickar inget');
  s = setup(bas()); await s.ctx.rita(P);
  await s.ctx.atgard('begar', knapp({ projekt: ANNAN }));
  assert.equal(s.rpc('zeus_steg_begar').length, 0, 'bara den visade cellen');
  await s.ctx.atgard('begar', knapp({ projekt: P }));
  assert.deepEqual(s.rpc('zeus_steg_begar'), [{ p_project_id: P }], 'begäran med kontrakterade argument');
  assert(s.fragor[0].includes('steg 0 (Idé) → 1 (Validering)') && s.fragor[0].includes('✓ Ett aktivt initiativ'), 'bekräftelsen visar steg och bevis');
  h = s.h();
  assert(h.includes('Väntar på ditt svar i beslutskön') && h.includes('href="#beslut"') && h.includes('Steg 0 · Idé'), 'frågan väntar och steget är oförändrat');
  assert(!h.includes('data-fas-atgard="begar"') && !h.includes('data-fas-atgard="verkstall"'), 'ingen ny begäran och ingen höjning före ja');
  await s.ctx.atgard('verkstall', knapp({ begaran: BEG }));
  assert.equal(s.rpc('zeus_steg_verkstall').length, 0, 'höjningen skickas inte före ja');
  // Ägaren svarar ja i beslutskön; Styrning läses om.
  s.data.zeus_cell_styrning[0].begaran_status = 'ja'; s.data.zeus_cell_styrning[0].beslut_besvarad_at = T;
  await s.ctx.rita(P); h = s.h();
  assert(h.includes('Du har sagt ja') && h.includes('data-fas-atgard="verkstall"') && h.includes('Höj steget till 1'), 'efter ja visas Höj steget');
  await s.ctx.atgard('verkstall', knapp({ begaran: U(999) }));
  assert.equal(s.rpc('zeus_steg_verkstall').length, 0, 'bara den visade begäran');
  await s.ctx.atgard('verkstall', knapp({ begaran: BEG }));
  assert.deepEqual(s.rpc('zeus_steg_verkstall'), [{ p_begaran_id: BEG }]);
  h = s.h();
  assert(h.includes('Steg 1 · Validering') && h.includes('Steget är höjt till 1 (Validering).') && h.includes('Steget är höjt'), 'cellen står på steg 1');

  // Ett utfall utan höjning visas som det är.
  d = bas(); Object.assign(d.zeus_cell_styrning[0], { begaran_id: BEG, beslut_id: BES, begaran_status: 'ja', begaran_till_steg: 1, begaran_skapad_at: T });
  s = setup(d, { rpcSvar: { zeus_steg_verkstall: { begaran_id: BEG, project_id: P, status: 'misslyckad', steg: 0, fas: 'Idé', resultat: 'Grinden är inte längre grön.' } } });
  await s.ctx.rita(P); await s.ctx.atgard('verkstall', knapp({ begaran: BEG }));
  assert(s.h().includes('Steget höjdes inte: Grinden är inte längre grön.'), 'misslyckad höjning sägs ut');

  // Spärr från databasen: meddelandet visas, inget låses.
  s = setup(bas(), { rpcFel: { zeus_steg_begar: { message: 'zeus_spärr: grinden är inte grön, bevis saknas: X' } } });
  await s.ctx.rita(P); await s.ctx.atgard('begar', knapp({ projekt: P }));
  assert(s.h().includes('grinden är inte grön, bevis saknas: X') && s.h().includes('data-fas-atgard="begar"') && !s.h().includes(' disabled>Begär'), 'spärren visas utan lås');
  // Funktionen finns inte (195 inte i drift): okänt, inget låses.
  s = setup(bas(), { rpcFel: { zeus_steg_begar: { code: 'PGRST202', message: 'Could not find the function public.zeus_steg_begar in the schema cache' } } });
  await s.ctx.rita(P); await s.ctx.atgard('begar', knapp({ projekt: P }));
  assert(s.h().includes('Okänt – migration 195 är inte i drift. Inget skickades.'), 'saknad funktion visas som ej i drift');

  // Obekräftat svar låser alla skrivningar tills ägaren läst om och kontrollerat.
  s = setup(bas(), { rpcSvar: { zeus_steg_begar: { ok: true } } });
  await s.ctx.rita(P); await s.ctx.atgard('begar', knapp({ projekt: P }));
  h = s.h();
  assert(h.includes('Svaret kunde inte bekräftas') && h.includes('data-fas-atgard="kontrollerat"') && h.includes(' disabled>Begär steg upp'), 'osäkert läge visas och knappen låses');
  await s.ctx.atgard('begar', knapp({ projekt: P }));
  await s.ctx.formular(form('initiativ', {}, { titel: 'Nytt initiativ', hypotes: '' }));
  assert.equal(s.anrop.length, 1, 'inget mer skickas medan läget är osäkert');
  await s.ctx.rita(P);
  assert(s.h().includes('Svaret kunde inte bekräftas'), 'en vanlig omritning släpper inte låset');
  await s.ctx.atgard('kontrollerat', knapp({}));
  assert(!s.h().includes('Svaret kunde inte bekräftas') && s.h().includes('Kontrollerat'), 'omläst och kontrollerat släpper låset');

  // Formulären: bara giltiga argument skickas, och bara för det som visas.
  s = setup(bas()); await s.ctx.rita(P);
  await s.ctx.formular(form('initiativ', {}, { titel: 'X', hypotes: '' }));
  await s.ctx.formular(form('milstolpe', {}, { initiativ: INI, titel: 'Tio registreringar', mal: '', kill: 'Färre än tre', senast: '', steg: '' }));
  await s.ctx.formular(form('milstolpe', {}, { initiativ: U(98), titel: 'Tio registreringar', mal: 'Tio registrerar sig', kill: 'Färre än tre', senast: '', steg: '' }));
  await s.ctx.formular(form('markera', { milstolpe: MS }, { status: 'nadd', kalla: '', text: '' }));
  await s.ctx.formular(form('markera', { milstolpe: U(97) }, { status: 'stoppad', kalla: '', text: '' }));
  await s.ctx.formular(form('bevis', {}, { typ: 'svar', antal: '0', kalla: 'https://example.com/svar', beskrivning: '' }));
  await s.ctx.formular(form('bevis', {}, { typ: 'svar', antal: '3', kalla: 'kort', beskrivning: '' }));
  await s.ctx.formular(form('krav', {}, { steg: '7', rubrik: 'Fel steg', obligatorisk: true }));
  await s.ctx.formular(form('uppfyll', { krav: U(1) }, { kalla: 'https://example.com', text: '' }));
  assert.equal(s.anrop.length, 0, 'ogiltiga formulär skickas aldrig');
  await s.ctx.formular(form('initiativ', {}, { titel: 'Prova priset', hypotes: '' }));
  await s.ctx.formular(form('milstolpe', {}, { initiativ: INI, titel: 'Tio registreringar', mal: 'Tio registrerar sig', kill: 'Färre än tre', senast: '2026-12-01', steg: '2' }));
  await s.ctx.formular(form('markera', { milstolpe: MS }, { status: 'nadd', kalla: 'https://example.com/intervjuer', text: 'Fem av fem' }));
  await s.ctx.formular(form('bevis', {}, { typ: 'betalningar', antal: '3', kalla: 'stripe:cs_test_1', beskrivning: '' }));
  await s.ctx.formular(form('krav', {}, { steg: '2', rubrik: 'Landningssidan finns', obligatorisk: false }));
  await s.ctx.formular(form('uppfyll', { krav: KRAV }, { kalla: 'https://example.com/landning', text: '' }));
  assert.deepEqual(s.anrop, [
    ['zeus_initiativ_skapa', { p_project_id: P, p_titel: 'Prova priset', p_hypotes: null }],
    ['zeus_milstolpe_skapa', { p_initiativ_id: INI, p_titel: 'Tio registreringar', p_mal: 'Tio registrerar sig', p_kill_kriterium: 'Färre än tre', p_kill_senast: '2026-12-01', p_till_steg: 2 }],
    ['zeus_milstolpe_markera', { p_milstolpe_id: MS, p_status: 'nadd', p_kalla: 'https://example.com/intervjuer', p_text: 'Fem av fem' }],
    ['zeus_efterfragebevis_lagg_till', { p_project_id: P, p_typ: 'betalningar', p_antal: 3, p_kalla: 'stripe:cs_test_1', p_beskrivning: null }],
    ['zeus_fasgrind_krav_lagg_till', { p_project_id: P, p_till_steg: 2, p_rubrik: 'Landningssidan finns', p_obligatorisk: false }],
    ['zeus_fasgrind_krav_uppfyll', { p_krav_id: KRAV, p_kalla: 'https://example.com/landning', p_text: null }],
  ], 'giltiga formulär skickas med kontrakterade argument');
  assert.equal(s.fragor.length, 6, 'varje skrivning bekräftades');

  // Arbetsflödet: testet körs i CI bland v3-testerna.
  assert(/node sites-admin\/test-v3-utveckling\.cjs\n\s+node sites-admin\/test-v3-fasgrind\.cjs/.test(fs.readFileSync(path.join(__dirname, '..', '.github', 'workflows', 'kontrakt.yml'), 'utf8')), 'testet körs i kontrakt.yml');
  console.log('test-v3-fasgrind: ok');
})().catch((e) => { console.error(e); process.exit(1); });
