// Byggplanen som bild (52d, Tobias 2026-12-27). Den plan som gäller ritas alltid först, ett förslag bredvid den med vad Ja
// och Nej gör, och en del står bara som stillastående när det är känt. Påhittade delar och belopp.
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>')).replace(/^import \{ createClient \} from .*$/m, '');
const el = () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0'), P = U(1), T = '2026-12-27T08:00:00Z';
let svar = {};
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}),
    rpc: async (n, a) => { assert.equal(n, 'zeus_byggplan_lage'); return svar[a.p_projekt]; } }),
  document: { getElementById: el, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: el, querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.titel=planKortTitel;this.delar=planDelar;this.html=styrPlanHtml;this.beslut=planBeslut;this.las=planLasBeslut;this.satt=d=>{styrData=d;};', ctx);
const rent = (s) => s.replace(/[\u00a0\u202f]/g, ' ').replace(/<span class="num">([^<]*)<\/span>/g, '$1');

const del = (nr, titel) => ({ nr, titel, mal: 'Mål för ' + titel, klart_nar: ['Krav ' + nr], sokvagar: ['src/' + nr], uppskattad_sek: 10 });
const plan = (n, version, status, delar) => ({ id: U(n), version, status, delar, total_sek: delar.length * 10, sha256: 'a'.repeat(64), motivering: 'Motivering <' + version + '>', created_at: T, beslutad_at: null });
const order = (n, plan_id, del_nr, forsok, status, x = {}) => ({ id: U(n), plan_id, del_nr, forsok, titel: 'Order ' + n, status, budget_sek: 10, kostnad_sek: 3, utfall: null, task_id: U(n + 100), created_at: T, ...x });
const gammal = plan(31, 4, 'godkand', [del(1, 'Startsida: rubrik, text och bild'), del(2, 'Formulär'), del(3, 'Kontaktsida')]);
const ny = plan(32, 5, 'forslag', [del(1, 'Ny start'), del(2, '<b>Ny</b> meny')]);
const ordrar = (status, x) => [order(41, gammal.id, 1, 0, 'underkand'), order(42, gammal.id, 1, 1, 'godkand'), order(43, gammal.id, 2, 0, status, x)];
const data = (planer, o, x = {}) => { const d = { pid: P, projekt: { data: { id: P, status: 'aktiv' } }, version: { data: true }, plan: { data: { planer, ordrar: o, kvar_sek: 50 } }, uppdrag: { data: { rader: [] } }, felko: { data: [] }, forlopp: { data: null }, infra: { data: null }, ...x }; ctx.satt(d); return d; };
const visa = (...a) => rent(ctx.html(data(...a)));

// Titlar: det korta namnet före kolon, annars avkortat vid ett ord.
assert.equal(ctx.titel('Startsida: rubrik, text och bild'), 'Startsida');
assert.equal(ctx.titel('Skal: grunden för sidan'), 'Skal: grunden för sidan', 'ett för kort namn säger för lite');
assert.equal(ctx.titel('Del 3: Kontaktsida'), 'Kontaktsida');
assert(ctx.titel('Sidorna för frågor och svar med länkar till alla andra sidor').length <= 53);

// Delarnas läge kommer ur den senaste ordern, oavsett radernas ordning.
const lagen = (o, fast) => ctx.delar(gammal, o, fast).map((x) => x.lage + ':' + x.text).join('|');
assert.equal(lagen(ordrar('byggs').reverse(), new Map()), 'klar:Klar|nu:Byggs nu|kvar:Återstår');
assert.equal(lagen(ordrar('granskas'), new Map()).split('|')[1], 'nu:Granskas nu');
assert.equal(lagen(ordrar('planerad'), new Map()).split('|')[1], 'nu:På tur');
assert.equal(lagen(ordrar('planerad'), new Map([[U(143), {}]])).split('|')[1], 'fel:Står still');
assert.equal(lagen(ordrar('byggs'), null).split('|')[1], 'nu:Läget okänt', 'oläst felkö: det sägs inte att delen byggs');
assert.equal(lagen(ordrar('stoppad'), null).split('|')[1], 'fel:Stoppad');
assert.equal(lagen([order(44, U(77), 1, 0, 'godkand')], new Map()), 'kvar:Återstår|kvar:Återstår|kvar:Återstår', 'en annan plans order räknas inte');

assert.equal(ctx.delar({ ...gammal, status: 'sparrad' }, ordrar('planerad'), new Map())[1].text, 'Återstår', 'en spärrad plan startar inget');

// Styrning: den godkända planen först, förslaget efter, texten hopfälld.
let h = visa([ny, gammal], ordrar('byggs'));
assert(h.indexOf('<b>Plan 4</b>') > 0 && h.indexOf('<b>Plan 4</b>') < h.indexOf('Byt plan?') && h.includes('Gäller nu') && h.includes('1 av 3 delar klara'));
assert(h.includes('Ersätter plan 4, även de 2 delar som inte är klara. Zeus bygger sedan 2 nya delar, beräknat till 20 kr. Bytet kan få vänta på en del som byggs eller på mer budget.'));
assert(h.includes('Avslår förslaget. Plan 4 gäller fortfarande, med 2 delar kvar. Skriv i kommentaren vad som ska ändras') && h.includes('href="#idag"'));
assert(h.includes('2 försök · kostnad 6 kr · beräknat 10 kr') && h.includes('&lt;b&gt;Ny&lt;/b&gt;') && !h.includes('<b>Ny</b>'));
for (const t of ['Motivering &lt;4&gt;', 'Byggordrar · 3']) assert(h.indexOf(t) > h.indexOf('id="planHistorik"'), t + ' är hopfällt');
assert(!/id="planHistorik" open/.test(h) && !h.includes('data-styr-atgard'));
assert(/id="planDel-[^"]+-2" open/.test(h) && !/id="planDel-[^"]+-1" open/.test(h), 'bara den aktiva delen är öppen');

// En del som står still visar varför, och samma Kör igen som under Fastnade uppdrag.
const fast = (error) => ({ uppdrag: { data: { rader: [{ id: U(143), status: 'failed', error, goal: 'x', budget_sek: 5, created_at: T }] } }, felko: { data: [{ id: U(143), felko_orsak: '', senaste_fel: error }] } });
h = visa([gammal], ordrar('planerad'), fast('okänt'));
assert(h.includes('Står still') && h.includes('data-styr-atgard="korigen" data-task="' + U(143) + '"') && !h.includes('Byt plan?'));
h = visa([gammal], ordrar('planerad'), fast('budget_spärr: uppdraget har förbrukat 5 av 5 kr'));
assert(!h.includes('data-styr-atgard') && h.includes('under Fastnade uppdrag'), 'budgetstopp: Kör igen hjälper inte');
// Provarens stopp är ett fel i produkten, inget tekniskt fel.
h = visa([gammal], ordrar('stoppad').map((o) => (o.status === 'stoppad' ? { ...o, utfall: 'Provaren: Bokningen sparas två gånger.' } : o)));
assert(h.includes('Provaren hittade fel i den färdiga produkten.') && !h.includes('tekniskt fel'));

// Bara ett förslag, och ingen plan alls.
h = visa([ny], []);
assert(h.includes('2 nya delar, 20 kr') && h.includes('Förslag, väntar på ditt ja') && !h.includes('Gäller nu') && h.includes('href="#idag"'));
assert(visa([], []).includes('Ingen byggplan ännu'));

(async () => {
  // Beslutskortet: bilden bara för ett öppet förslag ur ett läst och giltigt planläge.
  const lage = { planer: [ny, gammal], ordrar: ordrar('byggs'), kvar_sek: 50 }, b = ctx.beslut(lage, ny.id);
  assert(b.bild.indexOf('Plan 4') < b.bild.indexOf('Plan 5') && b.foljd.ja.startsWith('Ersätter plan 4') && b.foljd.nej.includes('Utan kommentar är det inte säkert'));
  assert.equal(ctx.beslut({ ...lage, planer: [ny] }, ny.id).foljd, null, 'utan gällande plan står frågans egna ord kvar');
  assert.equal(ctx.beslut(lage, gammal.id), null);
  assert.equal(ctx.beslut(undefined, ny.id), null);
  const en = ctx.beslut({ ...lage, ordrar: [...ordrar('godkand'), order(45, gammal.id, 3, 0, 'byggs')] }, ny.id).foljd;
  assert(en.ja.includes('även del 3 som inte är klar') && en.nej.includes('med 1 del kvar'));
  svar = { [P]: { data: lage, error: null }, [U(2)]: { data: null, error: { message: 'nej' } }, [U(3)]: { data: { planer: [{}], ordrar: [], kvar_sek: 1 }, error: null } };
  const vid = new Map([1, 2, 3].map((n) => [U(60 + n), { byggplan: true, rad: { project_id: U(n) } }]).concat([[U(70), { byggplan: false, rad: { project_id: U(9) } }]]));
  assert.deepEqual([...(await ctx.las(vid)).keys()], [P], 'oläsbart eller trasigt läge ger ingen bild');
  console.log('test-v3-planbild: ok');
})().catch((e) => { console.error(e); process.exit(1); });
