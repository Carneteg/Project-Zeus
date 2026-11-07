// Kommandobryggan v3: Portfölj → Importera projekt (zeus_projekt_importera, 237).
// De förberedda importerna (Mingle, Aurefold) är exakt filerna i docs/projekt/import/ och följer
// args-kontraktet; anropet går bara ut efter bekräftelsen; databasens spärr (zeus_spärr) visas i läsbar
// svenska; importen är idempotent på repot, så det andra klicket säger "Redan importerat" utan nytt anrop.
// Kör den byggda sidan i en vm med en låtsasklient; inget anrop når produktionen.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const IMPORT = path.join(__dirname, '..', 'docs', 'projekt', 'import');
const fil = (n) => JSON.parse(fs.readFileSync(path.join(IMPORT, n + '.import.json'), 'utf8'));
const kontrakt = (n) => JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'contracts', 'rpc', n), 'utf8'));
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 36e5).toISOString();
const bas = () => ({ board_projects: [{ id: U(1), name: 'Alfa', status: 'aktiv', phase: 'Bygge', phase_since: T, thesis: 'Alfa', created_at: T }] });

function setup({ confirmSvar = true, rpc = null, data = bas() } = {}) {
  const noder = new Map(), anrop = [], fragor = [], logg = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => { const k = { select() { return k; }, order() { return k; }, limit() { return k; }, range() { return k; }, eq() { return k; }, in() { return k; }, not() { return k; }, or() { return k; },
    then(f, r) { return Promise.resolve({ data: data[tabell] || [], error: null, count: (data[tabell] || []).length }).then(f, r); } }; return k; };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    // Bara importen räknas; vyns läsande RPC:er (pulsen) får ett tomt svar.
    rpc: async (n, a) => { if (n !== 'zeus_projekt_importera') return { data: null, error: { message: 'okänt anrop' } }; anrop.push([n, a]); logg.push('rpc:' + n); if (rpc) return rpc(n, a, anrop.length); return { data: null, error: null }; },
  };
  const lyssnare = {};
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(t, f) { (lyssnare[t] ||= []).push(f); }, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); logg.push('confirm'); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyPortfolj=vyPortfolj;this.pimImportera=pimImportera;this.pimFel=pimFel;this.pimFranFormular=pimFranFormular;this.pimLasFormular=pimLasFormular;'
    + 'this.PIM_FORBEREDDA=PIM_FORBEREDDA;this.PIM_V3=PIM_V3;this.schemaCheck=schemaCheck;this.pimSparrText=pimSparrText;this.valj=v=>{pimVal=v;};', ctx);
  return { ctx, nod, anrop, fragor, logg, lyssnare, status: () => nbsp(nod('pimStatus').innerHTML), h: () => nbsp(nod('vy').innerHTML) };
}
const svarFor = (a, ny = true) => ({ data: ny ? { project_id: U(77), repo: a.p.repo, slug: 'mingle', ny: true, fas: a.p.fas || 'Bygge', djup: 'standard', budget_sek: a.p.budget_sek ?? 500, nasta_steg: a.p.baslinje ? 'Rapporten är version 1 och ligger som fråga i beslutskön: svara Proceed eller Adjust där.' : 'Provisioneringen verifierar appens åtkomst till repot och läser underlaget. Baslinjen kommer som en fråga.' } : { project_id: U(77), repo: a.p.repo, ny: false }, error: null });
const kopia = (x) => JSON.parse(JSON.stringify(x));
// Det som får bäddas in ur filerna (build.mjs PROJEKTIMPORT_FALT); motiveringen skrivs i sidan.
// Tobias 2026-11-07: bara namn, repo och skyddade sökvägar (ett skydd, Qodo #620) ur filerna; resten av de
// förberedda valen är generiskt och lika för båda.
const GENERISKT = { mandat: 'Projektcell importerad av ägaren. Mandat enligt docs/zeus/AUTONOMI.md; inga handlingar som når andra människor förrän ägaren svarat Proceed på baslinjen.',
  motivering: 'Importerad av ägaren från Kommandobryggan.', las_forst: ['README.md'], fas: 'Bygge', budget_sek: 500 };
const minimal = (n) => ({ namn: fil(n).namn, repo: fil(n).repo, skyddade_sokvagar: fil(n).skyddade_sokvagar, ...GENERISKT });
const rad = (o) => ({ namn: 'Nordlic', repo: 'Carneteg/Nordlic', mandat: 'Zeus bygger vidare på sajten.', motivering: 'Tobias vill ha in projektet.', las_forst: 'README.md\n docs/PLAN.md \n', fas: 'Validering', budget_sek: '300', djup: 'standard', skyddade_sokvagar: '', bkb: ['publicering', 'meddelanden', 'betalning', 'personuppgifter', 'kontakt'], publicering_vid_merge: true, ...o });

(async () => {
  // ---- de förberedda underlagen ----
  let s = setup();
  // Kontraktet och underlagen är inbäddade från repot, inte hämtade eller kopierade för hand.
  {
    const k = kontrakt('zeus_projekt_importera.args.schema.json');
    assert.deepEqual(kopia(s.ctx.PIM_V3.args), { type: k.type, additionalProperties: k.additionalProperties, required: k.required, properties: k.properties }, 'args-kontraktet är inbäddat ur contracts/ (utan toppnivåns texter)');
  }
  assert.deepEqual(kopia(s.ctx.PIM_V3.svar), kontrakt('zeus_projekt_importera.response.schema.json'), 'svarskontraktet är inbäddat ur contracts/');
  assert.deepEqual(Object.keys(s.ctx.PIM_FORBEREDDA), ['mingle', 'aurefold'], 'två förberedda val');
  for (const n of ['mingle', 'aurefold']) {
    const p = kopia(s.ctx.PIM_FORBEREDDA[n].data);
    assert.deepEqual(p, minimal(n), n + ': namn, repo och skyddade sökvägar ur docs/projekt/import/' + n + '.import.json, resten generiskt');
    for (const k of ['baslinje', 'bkb_kategorier', 'publicering_vid_merge', 'djup']) assert(!Object.hasOwn(p, k), n + ': ' + k + ' finns inte i sidan');
    assert.deepEqual(s.ctx.pimFel(p), [], n + ' följer args-kontraktet');
    assert(s.ctx.schemaCheck(s.ctx.PIM_V3.args, { p }), n + ' godtas av kontraktsgrinden som helhet');
    // Hela filen (med baslinjen) följer också kontraktet, så att den kan köras som den är vid behov.
    assert.deepEqual(s.ctx.pimFel(fil(n)), [], n + ': hela filen följer args-kontraktet');
    assert(fil(n).baslinje.gap.every((g) => g.typ !== 'agare' || g.klass === 'B'), n + ': ägarens gapsteg har klass B (if/then i kontraktet)');
    assert(p.budget_sek > 0 && p.budget_sek <= 2500, n + ': budgeten ryms i kontraktet');
  }
  assert.equal(s.ctx.PIM_FORBEREDDA.mingle.data.repo, 'Carneteg/Mingle');
  assert.equal(s.ctx.PIM_FORBEREDDA.aurefold.data.repo, 'Carneteg/Aurefold');
  assert.deepEqual(kopia(s.ctx.PIM_FORBEREDDA.mingle.data.mandat), kopia(s.ctx.PIM_FORBEREDDA.aurefold.data.mandat), 'samma generiska mandat för båda');

  // ---- inget om projektens innehåll i den statiska sidan ----
  // Inga strängar ur filernas mandat, las_forst eller bkb_kategorier, utom README.md. skyddade_sokvagar får finnas
  // (skyddet för plan- och ordervakterna, prövas nedan). Undantagen är
  // generiska och finns i sidan av andra skäl: de åtta BK-B-kategorierna är args-kontraktets enum (formuläret för ett
  // annat repo listar dem), "docs/" är början på docs/zeus/AUTONOMI.md i det generiska mandatet, och en sträng som
  // också är en skyddad sökväg i någon av filerna (till exempel CLAUDE.md) finns där som skydd.
  const KATEGORIER = kontrakt('zeus_projekt_importera.args.schema.json').properties.p.properties.bkb_kategorier.items.enum;
  const SKYDD = ['mingle', 'aurefold'].flatMap((n) => fil(n).skyddade_sokvagar);
  const UNDANTAG = new Set(['README.md', 'docs/', ...KATEGORIER, ...SKYDD]);
  for (const n of ['mingle', 'aurefold']) {
    const f = fil(n), strangar = [f.mandat, ...f.las_forst, ...(f.bkb_kategorier || [])];
    assert(strangar.length > 8, n + ': filen har strängar att pröva');
    assert(Array.isArray(f.skyddade_sokvagar) && f.skyddade_sokvagar.length > 0, n + ': filen har skyddade sökvägar');
    // Valets data utom sökvägarna får inte bära något ur filen (mandat, läs-först, kategorier).
    const { skyddade_sokvagar, ...ovrigt } = kopia(s.ctx.PIM_FORBEREDDA[n].data);
    const forb = JSON.stringify(ovrigt);
    for (const t of strangar) {
      if (!UNDANTAG.has(t)) assert(!html.includes(t) && !html.includes(JSON.stringify(t).slice(1, -1)), n + ': inte i sidan: ' + t);
      if (t !== 'README.md' && t !== 'docs/') assert(!forb.includes(JSON.stringify(t)), n + ': inte i de förberedda valen: ' + t);
    }
  }

  // ---- inget ur baslinjerna i den statiska sidan ----
  // Rubriken i Beslutskön (41-beslut.js) ritar en rapport som läses med ägarens session; den är den enda
  // förekomsten av rubriken som får finnas, och den bär ingen projekttext.
  const RUBRIK_BESLUT = "h+='<div class=\"cockpit-sektion\">⚡ Zeus Project Baseline Report v'+esc(a.version)+'</div>';";
  assert.equal(html.split(RUBRIK_BESLUT).length, 2, 'Beslutsköns rubrik finns en gång');
  const sida = html.split(RUBRIK_BESLUT).join('');
  assert(!sida.includes('Zeus Project Baseline Report') && !sida.includes('Baseline Report'), 'ingen baslinjerapport i sidan');
  const varianter = (t) => [t, JSON.stringify(t).slice(1, -1), JSON.stringify(t).slice(1, -1).replace(/</g, '\\u003c')];
  const texter = (x) => typeof x === 'string' ? [x] : x && typeof x === 'object' ? Object.values(x).flatMap(texter) : [];
  for (const n of ['mingle', 'aurefold']) {
    const f = fil(n);
    // Varje text i baslinjen (rapport, plan, framtid, gap, adminsida), i bitar om 40 tecken. Filernas motivering
    // börjar som sidans egen ("Tobias 2026-11-05: …"); dess unika del prövas nedan.
    const bitar = [...texter(f.baslinje)].filter((t) => t.length >= 40).flatMap((t) => { const ut = []; for (let i = 0; i + 40 <= t.length; i += 40) ut.push(t.slice(i, i + 40)); return ut; });
    assert(bitar.length > 100, n + ': baslinjen prövas i många bitar');
    const traff = bitar.filter((b) => varianter(b).some((v) => sida.includes(v)));
    assert.deepEqual(traff, [], n + ': ingen text ur baslinjen i sidan');
  }
  for (const unik of ['privat repo, `main`; senaste commit 43a8a4a', '13 Edge Functions', 'claude/interactive-house-map-rzboaq', 'AI生成', 'She went east', 'Gratisnivån pausar projektet', 'Proceed på baslinjen i chatten', 'Värdar för betalda event'])
    assert(!sida.includes(unik) && !sida.includes(JSON.stringify(unik).slice(1, -1)), 'inte i sidan: ' + unik);
  // Prövningen biter: varje avvikelse från kontraktet pekas ut.
  const m = () => kopia(fil('mingle'));
  const fel = (f) => { const p = m(); f(p); return s.ctx.pimFel(p); };
  assert.deepEqual(fel((p) => { delete p.mandat; }), ['mandat'], 'ett obligatoriskt fält saknas');
  assert.deepEqual(fel((p) => { p.budget_sek = 0; }), ['budget_sek'], 'budgeten måste vara över 0 (exclusiveMinimum)');
  assert.deepEqual(fel((p) => { p.budget_sek = 2501; }), ['budget_sek'], 'budgeten är högst 2 500');
  assert.deepEqual(fel((p) => { p.repo = 'Carneteg'; }), ['repo'], 'repot är ägare/namn');
  assert.deepEqual(fel((p) => { p.okand = 1; }), ['okand'], 'en okänd nyckel nekas');
  assert.deepEqual(fel((p) => { p.las_forst = []; }), ['las_forst'], 'minst en fil att läsa först');
  assert.deepEqual(fel((p) => { p.baslinje.gap[0].klass = 'A'; }), ['baslinje'], 'ett ägarsteg med klass A nekas (if/then)');
  assert.deepEqual(fel((p) => { p.baslinje.action_plan = ['a', 'b']; }), ['baslinje'], 'baslinjens delar prövas');

  // ---- kortet i Portföljen ----
  await s.ctx.vyPortfolj();
  let h = s.h();
  assert(h.includes('<details class="kort pim" id="pimKort"><summary>Importera projekt</summary>'), 'kortet Importera projekt står i Portföljen, hopfällt');
  assert(h.indexOf('id="pimKort"') < h.indexOf('data-pf-filter='), 'kortet står före projektlistan');
  assert(h.includes('value="mingle" checked> <b>Mingle</b> <span class="dampad">Carneteg/Mingle · förifyllt</span>') && h.includes('value="aurefold"> <b>Aurefold</b>') && h.includes('value="annat"> <b>Annat repo</b>'), 'två förberedda val och ett annat repo');
  assert(h.includes('<div id="pimAnnat" class="pim-annat" hidden>'), 'formuläret för ett annat repo är dolt tills det väljs');
  assert(h.includes('<label for="pim-namn">Namn') && h.includes('id="pim-las_forst"') && h.includes('<legend>Vilket repo?</legend>'), 'fälten har etiketter');
  assert(h.includes('id="pimStatus" role="status" aria-live="polite"'), 'svaret läses upp');
  // Ägarens eget öppna och stänga följer med när kortet ritas om (toggle fångas på document).
  assert(s.lyssnare.toggle && s.lyssnare.toggle.length === 1, 'toggle lyssnas på');
  s.lyssnare.toggle.forEach((f) => f({ target: { id: 'pimKort', open: true } }));
  await s.ctx.vyPortfolj();
  assert(s.h().includes('<details class="kort pim" id="pimKort" open>'), 'öppnat av ägaren: öppet efter omritningen');
  s.lyssnare.toggle.forEach((f) => f({ target: { id: 'annat', open: false } }));
  await s.ctx.vyPortfolj();
  assert(s.h().includes('id="pimKort" open>'), 'en annan details ändrar inte kortet');
  s.lyssnare.toggle.forEach((f) => f({ target: { id: 'pimKort', open: false } }));
  await s.ctx.vyPortfolj();
  assert(s.h().includes('<details class="kort pim" id="pimKort"><summary>'), 'stängt av ägaren: stängt efter omritningen');
  {
    const t = setup({ data: {} }); await t.ctx.vyPortfolj();
    assert(t.h().includes('id="pimKort"') && t.h().includes('Inga projekt ännu'), 'kortet finns också i en tom portfölj');
    const u = setup({ data: { board_projects: [{ id: 'fel' }] } }); await u.ctx.vyPortfolj();
    assert(u.h().includes('id="pimKort"') && u.h().includes('role="alert"'), 'och när projekten inte kan läsas');
  }

  // ---- bekräftelsen krävs före anropet ----
  s = setup({ confirmSvar: false });
  assert.equal(await s.ctx.pimImportera('mingle'), false);
  assert.equal(s.anrop.length, 0, 'nej i bekräftelsen: inget anrop');
  assert.equal(s.fragor.length, 1, 'bekräftelsen visades');
  assert(s.status().includes('Inget importerades.'));
  const q = s.fragor[0];
  for (const del of ['Importera Mingle (Carneteg/Mingle)?', 'bara läsning', 'baslinjerapport', 'EN fråga i beslutskön', 'Proceed eller Adjust', 'Inget byggs förrän du har svarat'])
    assert(q.includes(del), 'bekräftelsen säger: ' + del);
  assert(q.length < 300, 'bekräftelsen är kort');
  s = setup({ rpc: (n, a) => svarFor(a) });
  assert.equal(await s.ctx.pimImportera('aurefold'), 'ny');
  assert.deepEqual(s.logg, ['confirm', 'rpc:zeus_projekt_importera'], 'bekräftelsen kommer före anropet');
  assert.equal(s.anrop.length, 1);
  assert.deepEqual(kopia(s.anrop[0][1]), { p: kopia(s.ctx.PIM_FORBEREDDA.aurefold.data) }, 'argumentet är { p: importfälten }');
  assert(!Object.hasOwn(s.anrop[0][1].p, 'baslinje'), 'ingen baslinje skickas: Zeus skriver den ur repot');
  assert.deepEqual(kopia(s.anrop[0][1].p.skyddade_sokvagar), fil('aurefold').skyddade_sokvagar, 'Aurefolds skyddade sökvägar skickas exakt som i filen');
  {
    const t = setup({ rpc: (n, a) => svarFor(a) });
    await t.ctx.pimImportera('mingle');
    assert.deepEqual(kopia(t.anrop[0][1].p.skyddade_sokvagar), fil('mingle').skyddade_sokvagar, 'Mingles skyddade sökvägar skickas exakt som i filen');
    for (const k of ['baslinje', 'bkb_kategorier']) assert(!Object.hasOwn(t.anrop[0][1].p, k), 'Mingle skickar inte ' + k);
    assert.deepEqual(kopia(t.anrop[0][1].p.las_forst), ['README.md']);
    assert.equal(t.anrop[0][1].p.mandat, GENERISKT.mandat);
  }
  // Svaret visas: projekt-id, ny och status.
  let st = s.status();
  assert(st.includes('<b>Importerat.</b>') && st.includes('<code>' + U(77) + '</code>') && st.includes('ja (ny=true)') && st.includes('Bygge · Väntar på att repot verifieras och läses; Zeus skriver sedan baslinjen. Följ läget och eventuella hinder på projektet.') && !st.includes('analysen pågår'), 'svaret visar projekt-id, ny=true och status');
  assert(st.includes('Zeus läser repot och skriver baslinjen; frågan kommer i beslutskön när analysen är klar.') && !st.includes('Svara Proceed'), 'utan baslinje: frågan kommer efter analysen');
  assert(st.includes('<dt>Nästa steg</dt><dd>Provisioneringen verifierar appens åtkomst'), 'svarets nästa steg visas');
  assert(st.includes('href="#projekt/' + U(77) + '"') && !st.includes('href="#beslut"'), 'länk till projektet, inte till en fråga som inte finns än');
  {
    // Med en baslinje (237: rapporten ligger som fråga) pekar svaret till beslutskön.
    const t = setup({ rpc: () => ({ data: { project_id: U(78), repo: 'Carneteg/Mingle', ny: true, fas: 'Bygge', nasta_steg: 'Rapporten är version 1 och ligger som fråga i beslutskön: svara Proceed eller Adjust där.' }, error: null }) });
    await t.ctx.pimImportera('mingle');
    assert(t.status().includes('Svara Proceed eller Adjust i beslutskön.') && t.status().includes('href="#beslut"') && t.status().includes('frågan väntar i beslutskön'), 'frågan finns: länk till beslutskön');
  }

  // ---- idempotent: det andra klicket ----
  assert.equal(await s.ctx.pimImportera('aurefold'), 'redan');
  assert.equal(s.anrop.length, 1, 'det andra klicket skickar inget nytt anrop');
  assert.equal(s.fragor.length, 1, 'och frågar inte igen');
  st = s.status();
  assert(st.includes('<b>Redan importerat.</b>') && st.includes('nej (ny=false)') && st.includes('<code>' + U(77) + '</code>') && st.includes('redan importerat'), 'det andra klicket säger Redan importerat med samma projekt');
  await s.ctx.vyPortfolj();
  assert(s.h().includes('Carneteg/Aurefold · redan importerat'), 'valet märks som redan importerat');
  // Samma repo i formuläret är också redan importerat (idempotent på repot, skiftläget spelar ingen roll).
  assert.equal(await s.ctx.pimImportera('annat', rad({ repo: 'carneteg/aurefold' })), 'redan');
  assert.equal(s.anrop.length, 1);
  // Databasen svarar ny=false redan vid första klicket (importerat tidigare): Redan importerat.
  s = setup({ rpc: (n, a) => svarFor(a, false) });
  assert.equal(await s.ctx.pimImportera('mingle'), 'redan');
  assert(s.status().includes('<b>Redan importerat.</b>') && s.status().includes('Inget ändrades.') && s.status().includes('nej (ny=false)'), 'ny=false visas som Redan importerat');

  // ---- zeus_spärr i läsbar svenska ----
  const sparr = async (msg) => { const t = setup({ rpc: () => ({ data: null, error: { message: msg, code: 'P0001' } }) }); assert.equal(await t.ctx.pimImportera('mingle'), false); return t; };
  s = await sparr('zeus_spärr: repots ägare Annan är varken Carneteg eller projektorganisationen (projekt.github_org)');
  st = s.status();
  assert(st.includes('role="alert"') && st.includes('Importen nekades: Repot ägs av Annan. Bara repon som ägs av Carneteg eller projektorganisationen kan importeras. Inget importerades.'), 'fel ägare i klartext');
  assert(!st.includes('zeus_spärr'), 'prefixet syns inte');
  assert.equal(s.nod('pimKnapp').disabled, false, 'knappen går att använda igen efter en spärr');
  s = await sparr('zeus_spärr: fasen Bygge sätts bara av ägaren (057, 230); en import med driftmarkör börjar i Validering');
  assert(s.status().includes('Importen nekades: Fasen Bygge sätts bara av ägaren; en import med driftmarkör börjar i Validering.') && !s.status().includes('(057'), 'migrationsnummer tas bort');
  s = await sparr('zeus_spärr: bara ägaren importerar ett repo');
  assert(s.status().includes('Bara ägaren kan importera ett repo. Logga in med ägarkontot.'));
  s = await sparr('zeus_spärr: budgeten 500 kr ryms inte i totaltaket 2500 kr (aktiva projekt har redan 2200 kr)');
  assert(s.status().includes('Importen nekades: Budgeten 500 kr ryms inte i totaltaket 2500 kr (aktiva projekt har redan 2200 kr).'), 'en parentes som inte är ett migrationsnummer står kvar');
  // En spärr räknas inte som importerad: nästa klick frågar och anropar igen.
  assert.equal(await s.ctx.pimImportera('mingle'), false);
  assert.equal(s.anrop.length, 2, 'efter en spärr kan ägaren försöka igen');
  // Andra fel.
  s = setup({ rpc: () => ({ data: null, error: { message: 'Could not find the function public.zeus_projekt_importera(p) in the schema cache', code: 'PGRST202' } }) });
  await s.ctx.pimImportera('mingle');
  assert(s.status().includes('Importen finns inte i databasen än (migration 237).'), 'saknad funktion sägs rakt ut');
  s = setup({ rpc: () => ({ data: null, error: { message: 'permission denied for function zeus_projekt_importera', code: '42501' } }) });
  await s.ctx.pimImportera('mingle');
  assert(s.status().includes('bara ägaren kan importera'));
  s = setup({ rpc: () => { throw new Error('nätet föll'); } });
  assert.equal(await s.ctx.pimImportera('mingle'), false);
  assert(s.status().includes('Svaret kunde inte bekräftas. Importen kan ha gjorts. Ett nytt försök är säkert'), 'ett tappat svar är obekräftat');
  s = setup({ rpc: (n, a) => ({ data: { project_id: 'inte-ett-id', repo: a.p.repo, ny: true }, error: null }) });
  assert.equal(await s.ctx.pimImportera('mingle'), false);
  assert(s.status().includes('kunde inte bekräftas'), 'ett svar som bryter kontraktet räknas inte');
  s = setup({ rpc: () => ({ data: { project_id: U(5), repo: 'Carneteg/Annat', ny: true }, error: null }) });
  assert.equal(await s.ctx.pimImportera('mingle'), false);
  assert(s.status().includes('kunde inte bekräftas'), 'ett svar för ett annat repo räknas inte');

  // ---- ett annat repo ----
  s = setup({ rpc: (n, a) => svarFor(a) });
  assert.equal(await s.ctx.pimImportera('annat', rad({ namn: 'X', repo: 'inte ett repo', las_forst: '', budget_sek: '0' })), false);
  assert.equal(s.anrop.length + s.fragor.length, 0, 'ogiltiga fält: ingen fråga och inget anrop');
  assert(s.status().includes('Rätta: Namn (3–200 tecken), Repo (ägare/namn), Läs först (1–12 sökvägar, en per rad), Budget (över 0 och högst 2 500 kr). Inget skickades.'), 'felen pekas ut med kontraktets gränser');
  assert(s.ctx.pimFel(s.ctx.pimFranFormular(rad({ mandat: 'kort' }))).includes('mandat'));
  assert(s.ctx.pimFel(s.ctx.pimFranFormular(rad({ las_forst: '../hemligt' }))).includes('las_forst'), 'sökvägen följer mönstret');
  assert(s.ctx.pimFel(s.ctx.pimFranFormular(rad({ bkb: [] }))).includes('bkb_kategorier'), 'minst en BK-B-kategori');
  assert.equal(await s.ctx.pimImportera('annat', rad()), 'ny');
  assert.deepEqual(kopia(s.anrop[0][1]), { p: { namn: 'Nordlic', repo: 'Carneteg/Nordlic', mandat: 'Zeus bygger vidare på sajten.', motivering: 'Tobias vill ha in projektet.', las_forst: ['README.md', 'docs/PLAN.md'], fas: 'Validering', budget_sek: 300, djup: 'standard', bkb_kategorier: ['publicering', 'meddelanden', 'betalning', 'personuppgifter', 'kontakt'], publicering_vid_merge: true } }, 'formuläret blir argument enligt kontraktet');
  assert(s.fragor[0].startsWith('Importera Nordlic (Carneteg/Nordlic)?') && !s.fragor[0].includes('redan förberedd'));
  // Formuläret i DOM: värden, kryssrutor och listan läses som råvärden.
  const falt = { namn: 'A', repo: 'B/c', mandat: 'm', motivering: 'v', las_forst: 'x', fas: 'Bygge', budget_sek: '5', djup: 'djup', skyddade_sokvagar: '' };
  const form = { querySelector: (sel) => { const n = /name="(\w+)"/.exec(sel)[1]; return n === 'publicering_vid_merge' ? { checked: false } : { value: falt[n] }; },
    querySelectorAll: () => [{ value: 'kontakt', checked: true }, { value: 'annons', checked: false }] };
  const r = s.ctx.pimLasFormular(form);
  assert.deepEqual(kopia(r), { ...falt, bkb: ['kontakt'], publicering_vid_merge: false });
  // Inlämningen går genom samma väg.
  s = setup({ rpc: (n, a) => svarFor(a) });
  s.ctx.valj('mingle');
  let stoppad = false;
  s.lyssnare.submit.forEach((f) => f({ target: { closest: (q) => q === '[data-pim-form]' ? form : null }, preventDefault() { stoppad = true; } }));
  await new Promise((ok) => setImmediate(ok));
  assert(stoppad && s.fragor.length === 1 && s.anrop.length === 1 && s.anrop[0][0] === 'zeus_projekt_importera', 'formulärets inlämning frågar och anropar');

  // ---- källan ----
  const src = read('v3/src/js/49c-projektimport.js');
  assert.deepEqual([...src.matchAll(/sb\.rpc\('(\w+)'/g)].map((x) => x[1]), ['zeus_projekt_importera'], 'den enda skrivningen är importen');
  const utanKommentar = src.replace(/^\s*\/\/.*$/gm, '');
  assert(!/service_role|SERVICE_ROLE|sb_secret_|\.(insert|update|delete|upsert)\(|fetch\(|github\.com/.test(utanKommentar), 'ingen service_role, inga tabellskrivningar och inget hämtas från GitHub');
  assert(src.includes('@projektimport("mingle")') && src.includes('@projektimport("aurefold")'), 'underlagen bäddas in vid bygget');
  const paritet = JSON.parse(read('v3/PARITET.json')).rader.find((x) => x.id === 'projekt.importera');
  assert(paritet && paritet.status === 'byggd' && paritet.ny === '#portfolj', 'paritetslistan har raden');
  console.log('test-v3-projektimport: ok');
})().catch((e) => { console.error(e); process.exit(1); });
