// Kommandobryggan v3 skiva 3b: Projekt → Idéer (idétratten).
// Tratten, idékortet, kostnadstak, systemkarta, Dina underlag och alla skrivningar ritas och skickas med samma
// regler som nuvarande sida (test-ideas, test-idekostnad, test-systemkarta). En källa som inte kan läsas eller
// bryter kontraktet visas som okänd, aldrig som tom; varje skrivning går bara ut efter bekräftelse, med
// kontrollerade argument och för en idé eller ett underlag som visas, och räknas klar först när svaret följer
// kontraktet. Ett obekräftat svar låser nya försök. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const SHA = 'a'.repeat(64), T = '2026-11-01T10:00:00+00:00', T2 = '2026-11-01T12:00:00+00:00';
const kort = { problem: 'Team <b>tappar</b> tid', malgrupp: 'Småföretag', konkurrenter: 'Retool', intaktsmodell: 'Abonnemang', kostnad: '100 kr', risker: 'Ingen köper', stoppvillkor: 'Ingen kund',
  efterfragan: [{ belagg: 'Kunder frågar', kalla: 'Forum', url: 'https://example.org/a', signal: 'kundproblem' }, { belagg: 'Elak länk', kalla: 'X', url: 'http://example.org/"><script>' }] };
const UTL = 'KÖR (BUILD). Säkerhet: medel.\nEFFORT: M — två veckor\nTEKNISK SVÅRIGHET: LÅG — känd teknik\nAFFÄRSPOTENTIAL: OSÄKER — oprövad\nBudget (förslag): totalt 400 kr.\nStoppvillkor: högst 900 kr totalt; ingen kund på 8 veckor.\nNästa 3 tester: (1) Tio kundintervjuer med team som betalar (2) En landningssida med pris och mätning\nProduktprov: Visar vattenståndet i centimeter.\nProduktprov: Visar orten och mätningens tid.\nProduktprov: Visar ett meddelande när mätvärdet saknas.';
const ide = (n, o) => ({ ide_id: U(n), titel: 'Idé ' + n, kalla: 'tobias', status: 'vantar_godkannande', kort, ronder: 1, max_ronder: 3, created_at: T, updated_at: T, domare_kod: 'KÖR', domare_utlatande: 'KÖR: rimligt', board_version: 2, board_kod: 'KÖR', board_sakerhet: 'medel', board_utlatande: UTL, board_sha: SHA, rond_uppdrag: [], ...o });
const bas = () => ({
  zeus_ide_status: [
    ide(1, { titel: '<img src=x onerror=alert(1)>' }),
    ide(2, { status: 'analys', board_kod: null, board_utlatande: null, board_sha: null, rond_uppdrag: [{ id: U(80), roll: 'expert', status: 'running', i_felko: false, andrad: T2 }] }),
    ide(3, { status: 'analys', board_kod: null, board_utlatande: null, board_sha: null, board_uppdrag_id: U(81), board_uppdrag_status: 'failed', board_uppdrag_i_felko: true,
      rond_uppdrag: [{ id: U(82), roll: 'domare', status: 'completed', andrad: T }, { id: U(81), roll: 'board', status: 'failed', i_felko: true, andrad: T2 }] }),
    ide(4, { status: 'godkand', project_id: U(50), budget_bygge_sek: 100, budget_verktyg_sek: 0, budget_annonser_sek: 0, budget_utskick_sek: 0, mandat: ['publicera'], acceptanskriterier: ['Köpknappen leder till <Stripe>', 'Mobilvyn har inga rullister', 'Priset syns ovanför vecket'], designreferens: 'javascript:alert(1)' }),
    ide(5, { status: 'avslagen' }),
    ide(6, { status: 'vantar_godkannande', ronder: 3, max_ronder: 3, kalla: 'github', kort: { ...kort, github: { repo: 'https://github.com/a/b', licens: 'MIT', trend: '100 stjärnor' } } }),
  ],
  zeus_ide_underlag_status: [
    { underlag_id: U(20), filnamn: 'plan.md', typ: 'md', storlek: 2048, status: 'ofullstandigt', lage: 'ofullstandigt', saknas: ['malgrupp', 'kostnad'], utkast: { malgrupp: 'Byråer med <i>få</i> anställda' }, created_at: T },
    { underlag_id: U(21), filnamn: 'trasig.pdf', typ: 'pdf', storlek: 4096, status: 'vantar', lage: 'misslyckad', uppdrag_status: 'failed', created_at: T },
    { underlag_id: U(22), filnamn: 'dyr.docx', typ: 'docx', storlek: 4096, status: 'vantar', lage: 'misslyckad', uppdrag_status: 'failed', created_at: T },
    { underlag_id: U(23), filnamn: 'pagar.txt', typ: 'txt', storlek: 10, status: 'vantar', lage: 'analyseras', uppdrag_status: 'running', created_at: T },
    { underlag_id: U(24), filnamn: 'klar.txt', typ: 'txt', storlek: 10, status: 'ide_skapad', lage: 'ide_skapad', ide_id: U(1), created_at: T },
  ],
  agent_tasks: [
    { id: U(30), goal: '[TEXTLÄGE] [IDÉUNDERLAG] ' + U(21) + ' trasig.pdf', result: 'Maximum 32 steps reached', error: null, i_felko: true, budget_sek: 10, status: 'failed' },
    { id: U(31), goal: '[TEXTLÄGE] [IDÉUNDERLAG] ' + U(22) + ' dyr.docx', result: null, error: 'budget_spärr: slut', i_felko: true, budget_sek: 10, status: 'failed' },
  ],
  zeus_ide_kostnad: [{ ide_id: U(1), kostnad_sek: 25, tak_sek: 25, eget_tak: true, motivering: 'Större <b>analys</b>' }],
  zeus_ide_systemkarta: [{ ide_id: U(1), ide: 'Idé 1', ide_status: 'vantar_godkannande', version: 1, ritad_at: T, uppdrag_status: 'completed',
    karta: { sammanfattning: 'En sida med betalning; nyhetsbrev saknas.', komponenter: [{ id: 'sida', namn: 'Landningssida <script>', lager: 'gransnitt', status: 'finns', kalla: 'publicering', utforande: 'automatiskt' }, { id: 'brev', namn: 'Nyhetsbrev', lager: 'distribution', status: 'saknas', atgard: 'Koppla in Resend', utforande: 'manuellt', manuellt_varfor: 'Konto <b>krävs</b>' }], kanter: [{ fran: 'sida', till: 'brev', text: 'anmälan' }, { fran: 'sida', till: 'okand' }] } }],
  zeus_systemkarta_status: [{ project_id: U(50), projekt: 'Projekt', version: 2, ritad_at: T, uppdrag_status: 'running', karta: null }],
});

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, rpcFel = {}, uppFel = null, dialog = null, lager = {} } = {}) {
  const noder = new Map(), anrop = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], skriv: null, range: null };
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; },
      neq(c, v) { q.filter.push(['neq', c, v]); return k; },
      range(a, b) { q.range = [a, b]; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; },
      like(c, v) { q.filter.push(['like', c, v]); return k; },
      update(p) { q.skriv = p; return k; },
      then(f, r) {
        anrop.push(['las', tabell]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'like' ? String(x[c]).startsWith(v.replace(/%$/, '')) : op === 'neq' ? x[c] !== v : x[c] === v);
        let rader = (data[tabell] || []).filter(passar);
        if (q.skriv) { anrop.push(['update', tabell, q.skriv, q.filter]); rader = rader.map((x) => ({ ...x, ...q.skriv })); }
        const count = rader.length;
        if (q.range) rader = rader.slice(q.range[0], q.range[1] + 1);
        return Promise.resolve({ data: JSON.parse(JSON.stringify(rader)), count, error: null }).then(f, r);
      },
    };
    return k;
  };
  const standard = {
    zeus_ide_besluta: (a) => ({ ide_id: a.p_ide, status: a.p_beslut === 'avslagen' ? 'avslagen' : 'analys' }),
    zeus_ide_godkann_kriterier: (a) => ({ ide_id: a.p_ide, project_id: U(60), status: 'godkand', budget_sek: a.p_budget_bygge_sek + a.p_budget_verktyg_sek + a.p_budget_annonser_sek + a.p_budget_utskick_sek, mandat: a.p_mandat }),
    zeus_ide_board_overstyr: (a) => ({ ide_id: a.p_ide, status: 'vantar_godkannande', board_sha: 'b'.repeat(64) }),
    zeus_ide_radera: (a) => ({ ide_id: a.p_ide, raderad: true, filer: [U(70) + '/plan.md'] }),
    zeus_ide_satt_tak: (a) => ({ ide_id: a.p_ide, tak_sek: a.p_tak_sek, kostnad_sek: 25 }),
    zeus_felko_atgard: (a) => a.p_atgard,
    zeus_systemkarta_rita_om_ide: (a) => ({ ide_id: a.p_ide, task_id: U(71), status: 'pending' }),
    zeus_systemkarta_rita_om: (a) => ({ project_id: a.p_projekt, task_id: U(72), status: 'pending' }),
    zeus_ide_underlag_skicka: () => ({ underlag_id: U(73), task_id: U(74), status: 'vantar' }),
    zeus_ide_skapa: () => ({ ide_id: U(75), rad_id: U(76), status: 'analys' }),
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    functions: { invoke: async (n, o) => { anrop.push(['invoke', n, JSON.parse(JSON.stringify(o.body))]); return dialog ? dialog(o.body) : { data: null, error: { message: 'av' } }; } },
    storage: { from: (hink) => ({
      upload: async (p, fil, o) => { anrop.push(['upload', hink, p, o]); return { data: uppFel ? null : { path: p }, error: uppFel }; },
      remove: async (p) => { anrop.push(['remove', hink, p]); return { data: [], error: null }; },
    }) },
    rpc: async (n, a) => {
      anrop.push(['rpc', n, JSON.parse(JSON.stringify(a))]);
      if (Object.hasOwn(rpcFel, n)) return { data: null, error: { message: rpcFel[n] } };
      if (Object.hasOwn(rpcSvar, n)) return { data: typeof rpcSvar[n] === 'function' ? rpcSvar[n](a) : rpcSvar[n], error: null };
      return { data: standard[n] ? standard[n](a) : null, error: null };
    },
  };
  let uuid = 0;
  const ctx = { createClient: () => sb, sessionStorage: { getItem: (k) => lager[k] ?? null, setItem: (k, v) => { lager[k] = String(v); }, removeItem: (k) => { delete lager[k]; } }, crypto: { randomUUID: () => U(200 + uuid++) }, Blob, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.int=intAtgard;this.intMed=(t)=>{ideUppMeddelande=t;};this.intForm=intFormular;this.intLage=()=>intLage;this.vy=vyIdeer;this.BYGGDA=BYGGDA;this.S=IDE_V3;this.atg=ideAtgard;this.formular=ideFormular;this.valj=ideValj;this.flik=ideByFlik;this.omkor=ideOmkor;this.kompOppna=ideKompOppna;this.korAnda=ideKorAnda;this.karta=ideRitaOmKarta;this.uppdatera=ideUppdatera;'
    + 'this.auto=ideAutoKriterier;this.kostnadHtml=ideKostnadHtml;this.kostnadSaknas=ideKostnadSaknas;this.kartaHtml=ideKartaHtml;this.kartaLayout=ideKartaLayout;this.valText=ideValText;this.filnamn=ideUppFilnamn;this.ekonomi=ideStyrelseEkonomi;this.bedomning=ideBedomning;this.process=ideProcess;'
    + 'this.tillstand=()=>({valdId:ideValdId,flik:ideFlik,osaker:ideOsaker,uppOsaker:ideUppOsaker,meddelande:ideMeddelande,uppMeddelande:ideUppMeddelande,komp:ideKomp});this.satt=(o)=>{if("valdId" in o)ideValdId=o.valdId;if("flik" in o){ideFlik=o.flik;ideFlikVald=true;}if("kompVal" in o)ideKompVal=o.kompVal;if("kompLage" in o)ideKompLage=o.kompLage;if("kalla" in o)ideUppKalla=o.kalla;};', ctx);
  const rpc = (n) => anrop.filter((a) => a[0] === 'rpc' && a[1] === n).map((a) => a[2]);
  return { ctx, nod, anrop, fragor, rpc, h: () => nbsp(nod('vy').innerHTML) };
}
// Låtsasformulär: fälten hittas på name, kryssrutor för mandat och motsägelse.
const form = (typ, dataset, varden = {}, { mandat = [], motsagelse = null, filer = {} } = {}) => ({
  dataset: { ideForm: typ, ...dataset }, reset() {},
  querySelector: (sel) => {
    const m = /\[name="(\w+)"\]/.exec(sel);
    if (m && m[1] === 'motsagelse') return motsagelse;
    if (m && Object.hasOwn(filer, m[1])) return { files: filer[m[1]] };
    return m && Object.hasOwn(varden, m[1]) ? { value: varden[m[1]] } : null;
  },
  querySelectorAll: (sel) => sel.includes('mandat') ? mandat.map((value) => ({ value })) : [],
});
const KRIT = 'Köpknappen leder till Stripe\nMobilvyn har inga rullister\nPriset syns ovanför vecket';
const godkannForm = (o = {}, x = {}) => form('godkann', { ideId: U(1), boardSha: SHA, mot: '0', ...x }, { bygge: '100', verktyg: '50', annonser: '0', utskick: '0', kriterier: KRIT, designref: '', kommentar: 'Kommentar', ...o }, x);

(async () => {
  let s = setup(bas());
  assert.equal(typeof s.ctx.BYGGDA.ideer, 'function', 'vyn är registrerad');
  await s.ctx.vy();
  let h = s.h();

  // Tratten: flikar med antal, väntande först, underlag som analyseras räknas under Analyseras.
  assert(h.includes('data-ide-flik="vantar" aria-selected="true"') && /Väntar på dig · <span class="num">2<\/span>/.test(h), 'väntande idéer först');
  assert(/Analyseras · <span class="num">2<\/span>/.test(h) && /Blockerade · <span class="num">1<\/span>/.test(h) && /Godkända · <span class="num">1<\/span>/.test(h) && /Avslagna · <span class="num">1<\/span>/.test(h), 'en idé och ett underlag under Analyseras, blockerade för sig');
  assert(h.includes('&lt;img src=x onerror=alert(1)&gt;') && !h.includes('<img src=x'), 'titeln escapas');
  assert(h.includes('Team &lt;b&gt;tappar&lt;/b&gt; tid') && !h.includes('<b>tappar'), 'idékortet escapas');
  assert(h.includes('href="https://example.org/a"') && !h.includes('<script>') && !h.includes('href="http://example.org/"'), 'bara säkra länkar, inget skript');
  assert(h.includes('Arbetsinsats') && h.includes('Medel') && h.includes('låg') && h.includes('osäker'), 'Styrelsens bedömningar ur utlåtandet');
  assert(h.includes('Utlåtandet nämner olika totalbelopp: 400 kr, 900 kr') && h.includes('name="motsagelse"'), 'motsägande belopp markeras');
  assert(h.includes('<textarea name="kriterier" rows="4">Visar vattenståndet i centimeter.\nVisar orten och mätningens tid.\nVisar ett meddelande när mätvärdet saknas.</textarea>'), 'tre produktprov förifylls ordagrant');
  assert(/name="bygge"[^>]*value="500"/.test(h) && /name="utskick"[^>]*value="0"/.test(h) && h.includes('type="checkbox" name="mandat" value="publicera" checked') && !/name="mandat" value="(organiskt|annonser|salja|utskick)" checked/.test(h) && h.includes('Publicera är förvalt eftersom idén är din egen'), '500 kr bygge förvalt; publicera förkryssat för ägarens egen idé (388, B5), inget annat mandat');
  assert(h.includes('Mandatet låses vid godkännandet. Nya handlingar (mandattillägg)') && !h.includes('Mandatet ändras aldrig i efterhand'), '388: mandattillägg finns, mandatet ändras inte "aldrig"');
  assert(h.includes('Taket är nått') && h.includes('data-ide-kostnad-nadd="1"') && h.includes('Större &lt;b&gt;analys&lt;/b&gt;') && /class="ide-tak" open/.test(h), 'kostnadstaket: nått, escapad motivering, öppet formulär');
  assert(h.includes('<svg class="ide-karta-svg"') && h.includes('Landningssida &lt;script&gt;') && h.includes('Före beslutet: 1 del saknas') && h.includes('data-ide-karta-ide="' + U(1) + '"') && h.includes('stoppar inte godkännandet'), 'systemkartan före beslut');
  assert(h.includes('Signaler: Kundproblem: 1') && h.includes('Belägg för betalningsvilja saknas'), 'signaler och varning');
  assert(h.includes('Mer research (rond 2 av högst 3)') && h.includes('data-ide-form="research"'), 'mer research under taket');
  assert(h.includes('data-ide-atgard="avsla" data-ide-id="' + U(1) + '"'), 'avslå finns för den visade idén');
  // Dina underlag.
  assert.match(h, /<summary class="primar">Ny idé<\/summary>/, 'Ny idé använder primärknappens stil på den inbyggda utfällaren');
  assert(h.includes('plan.md') && h.includes('Saknas: målgrupp, kostnad') && h.includes('data-ide-komp="' + U(20) + '"') && h.includes('data-ide-kor-anda="' + U(20) + '"'), 'ofullständigt underlag kan kompletteras eller köras ändå');
  assert(h.includes('data-ide-omkor="' + U(30) + '"') && h.includes('32 steg'), 'analysera igen efter stegtaket');
  assert(h.includes('data-ide-hoj="' + U(31) + '"') && h.includes('Höj budget till 25 kr'), 'höj budget efter budgetspärr');
  assert(!h.includes('data-ide-omkor="' + U(31) + '"'), 'budgetfel körs inte om med samma budget');
  // Projektnivån: ingen läsning av Zeus egen hälsa.
  const lasta = new Set(s.anrop.filter((a) => a[0] === 'las').map((a) => a[1]));
  assert(!lasta.has('agent_workers') && !lasta.has('zeus_installningar') && !s.rpc('zeus_driftstatus').length, 'Zeus hälsa läses inte på projektnivån');
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(html), 'inga serverroller i sidan');

  // Övriga flikar: godkänd, avslagen, blockerad, github.
  await s.ctx.flik('godkand'); h = s.h();
  assert(h.includes('Låsta acceptanskriterier') && h.includes('&lt;Stripe&gt;') && !h.includes('javascript:alert') && h.includes('href="#projekt/' + U(50) + '/styrning"') && h.includes('Zeus ritar systemkartan just nu') && !h.includes('data-ide-karta-projekt'), 'godkänd: låst mandat, projektlänk, ingen dubbelritning');
  await s.ctx.flik('avslagen'); h = s.h();
  assert(h.includes('data-ide-atgard="radera"') && h.includes('href="#arkiv"') && !h.includes('data-ide-atgard="avsla"'), 'avslagen: radera här, återuppta i Arkiv');
  await s.ctx.flik('blockerad'); h = s.h();
  assert(h.includes('data-ide-atgard="styrelsen-igen"') && h.includes('data-ide-form="overstyr"') && h.includes('Styrelsens uppdrag misslyckades') === false && h.includes('Styrelsen misslyckades'), 'blockerad av Styrelsen: kör igen eller gå vidare');
  await s.ctx.flik('analys'); h = s.h();
  assert(h.includes('pagar.txt') && h.includes('Expertgranskningar pågår'), 'analyseras: underlag och pågående granskning');
  await s.ctx.valj(U(6)); h = s.h();
  assert(h.includes('Licens: MIT') && h.includes('högsta antalet ronder (3) är nått') && !h.includes('data-ide-form="research"'), 'github-kort och tak för ronder');

  // 385: ägarens underlag på en mening, med tom efterfrågan och Zeus antagande, följer kontraktet och visas.
  {
    const ant = 'Inte belagd; ägarens uppdrag, bevis krävs inte före bygget (ägarbeslut 2026-11-28)';
    const d = bas(); d.zeus_ide_status = [ide(7, { kort: { ...kort, efterfragan: [], antaganden: { efterfragan: ant } } })];
    const s7 = setup(d); await s7.ctx.vy(); const h7 = s7.h();
    assert(h7.includes('data-ide-valj="' + U(7) + '"') && h7.includes('data-antagande="efterfragan"') && h7.includes('<strong>Zeus antagande:</strong> ' + ant), '385: antagandet visas');
    assert(h7.indexOf('Belagd efterfrågan') < h7.indexOf('Zeus antagande:'), '385: under Belagd efterfrågan');
  }
  // 388 (B5): publicera är förvalt bara för ägarens egen idé (kalla tobias); en idé från bevakningen har inget förvalt.
  {
    const d = bas(); d.zeus_ide_status = [ide(8, { kalla: 'bevakning' })];
    const s8 = setup(d); await s8.ctx.vy(); const h8 = s8.h();
    assert(h8.includes('type="checkbox" name="mandat" value="publicera">') && !h8.includes('value="publicera" checked') && !h8.includes('Publicera är förvalt'), '388: bevakningens idé har inget förvalt mandat');
  }
  // Okända källor är okända, inte tomma.
  // 237 skapar ett projekt med ett kort som bara har problem och import.repo.
  // Det är ingen ny idé och ska inte slå ut de vanliga idékorten.
  const medImport = bas();
  medImport.zeus_ide_status.push(ide(700, { titel: 'Importerat projekt', kalla: 'import', status: 'godkand', project_id: U(50), kort: { problem: 'Ett befintligt projekt', import: { repo: 'https://github.com/Carneteg/importprov' } } }));
  s = setup(medImport); await s.ctx.vy(); h = s.h();
  assert(h.includes('data-ide-valj="' + U(1) + '"'), 'en riktig237-import får inte underkänna de vanliga idéerna');
  await s.ctx.flik('godkand'); h = s.h();
  assert(h.includes('data-ide-valj="' + U(4) + '"') && !h.includes('Importerat projekt'), 'vanliga godkända idéer finns kvar, importprojekt läses i Portfölj');
  // En enda trasig idé blir felrad; övriga visas som vanligt (tal-fel).
  const trasigtKort = bas();
  trasigtKort.zeus_ide_status[0].kort = { problem: 'Ofullständig vanlig idé' };
  s = setup(trasigtKort); await s.ctx.vy(); h = s.h();
  assert(h.includes('data-ide-kontrakt-fel="' + U(1) + '"') && h.includes('data-ide-kontrakt-falt="kort.malgrupp"') && /ide-felrad/.test(h), 'trasig idé visas som felrad med fält');
  assert(h.includes('&lt;img src=x onerror=alert(1)&gt;') && h.includes('kort.malgrupp'), 'felraden har escapad titel och fält');
  assert(h.includes('data-ide-flik="vantar"') && h.includes('data-ide-valj="' + U(6) + '"'), 'övriga giltiga idéer syns kvar');
  assert(!h.includes('En idé följer inte kontraktet') && !h.includes('Inget visas som OK'), 'en trasig rad stoppar inte hela sidan');

  s = setup(bas(), { felTabell: 'zeus_ide_status' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Idéerna kunde inte läsas') && h.includes('Inget visas som OK') && !h.includes('data-ide-flik') && !h.includes('Inga idéer väntar'), 'okända idéer');
  assert(h.includes('disabled>Skicka idékortet') && h.includes('disabled>Ladda upp och analysera'), 'inga skrivningar utan lästa idéer');
  s = setup(bas(), { felTabell: 'zeus_ide_underlag_status' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Underlagens status kunde inte hämtas') && h.includes('okänt, inte tomt') && !h.includes('Inga uppladdade underlag'), 'okända underlag');
  s = setup(bas(), { felTabell: 'zeus_ide_kostnad' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Kostnaden är okänd'), 'okänd kostnad');
  s = setup(bas(), { felTabell: 'zeus_ide_systemkarta' }); await s.ctx.vy(); h = s.h();
  assert(h.includes('Systemkartan kunde inte hämtas') && h.includes('data-ide-form="godkann"'), 'okänd karta stoppar inte beslutet');
  const trasig = bas(); trasig.zeus_ide_status[2].status = 'okand';
  s = setup(trasig); await s.ctx.vy(); h = s.h();
  assert(h.includes('data-ide-kontrakt-fel="' + U(3) + '"') && h.includes('data-ide-kontrakt-falt="status"') && h.includes('data-ide-flik'), 'ogiltig status blir felrad, tratten lever');
  assert(h.includes('data-ide-valj="' + U(1) + '"'), 'giltiga idéer syns trots en trasig rad');
  const trasigU = bas(); trasigU.zeus_ide_underlag_status[0].storlek = 0;
  s = setup(trasigU); await s.ctx.vy(); assert(s.h().includes('Underlagens status kunde inte hämtas'), 'ett underlag som bryter kontraktet');
  // Rökprovets sandlåda (343: idé …002 / projekt …001) filtreras bort från listan.
  const rok = bas();
  rok.zeus_ide_status.push(ide(800, {
    ide_id: 'c0a80343-7f3b-4d2e-9b1a-343000000002',
    titel: 'Rökprovets sandlåda',
    status: 'godkand',
    project_id: 'c0a80343-7f3b-4d2e-9b1a-343000000001',
    kort: { sammanfattning: 'sandlåda', beslut: 'auto', migration: '343' },
  }));
  s = setup(rok); await s.ctx.vy(); h = s.h();
  assert(!h.includes('Rökprovets sandlåda') && !h.includes('343000000002') && !h.includes('data-ide-kontrakt-fel="c0a80343'), 'rökprovets sandlåda visas inte i idétratten');
  assert(h.includes('data-ide-valj="' + U(1) + '"'), 'övriga idéer syns när sandlådan filtreras bort');
  const manga = { ...bas(), zeus_ide_status: Array.from({ length: 401 }, (_, i) => ide(1000 + i, {})) };
  s = setup(manga); await s.ctx.vy();
  assert.equal(s.anrop.filter((a) => a[0] === 'las' && a[1] === 'zeus_ide_status').length, 3, 'hela listan läses i sidor');
  assert(s.h().includes('Väntar på dig · <span class="num">401</span>'));

  // Godkänn: exakta argument, bara visad version, ogiltigt skickas aldrig.
  s = setup(bas()); await s.ctx.vy();
  for (const [o, x] of [[{}, { boardSha: 'b'.repeat(64) }], [{ bygge: '' }, {}], [{ bygge: '-1' }, {}], [{ bygge: '0.001' }, {}], [{}, { mandat: ['annonser'] }], [{}, { mandat: ['utskick'] }],
    [{ kriterier: 'kort\nMobilvyn har inga rullister\nPriset syns ovanför vecket' }, {}], [{ kriterier: KRIT + '\nA1234567890\nB1234567890\nC1234567890' }, {}], [{ designref: 'http://example.org/bild.png' }, {}], [{}, { motsagelse: { checked: false } }]]) {
    await s.ctx.formular(godkannForm(o, x));
  }
  await s.ctx.formular(godkannForm({}, { ideId: U(6) }));
  assert.equal(s.rpc('zeus_ide_godkann_kriterier').length, 0, 'ogiltiga eller icke visade godkännanden skickas aldrig');
  await s.ctx.formular(godkannForm({ utskick: '25', designref: 'https://example.org/ref.png' }, { mandat: ['utskick'], motsagelse: { checked: true } }));
  assert.deepEqual(s.rpc('zeus_ide_godkann_kriterier'), [{ p_ide: U(1), p_board_sha: SHA, p_budget_bygge_sek: 100, p_budget_verktyg_sek: 50, p_budget_annonser_sek: 0, p_budget_utskick_sek: 25, p_mandat: ['utskick'], p_acceptanskriterier: KRIT.split('\n'), p_designreferens: 'https://example.org/ref.png', p_kommentar: 'Kommentar' }]);
  const fg = nbsp(s.fragor.at(-1));
  assert(fg.includes('Total budget: 175 kr') && fg.includes('Utskick: 25 kr') && fg.includes('Designreferens: https://example.org/ref.png') && fg.includes('Version 2 · ' + SHA), 'bekräftelsen visar budget, mandat och version');
  assert(fg.includes('Mandatet låses vid godkännandet; nya handlingar läggs till som mandattillägg') && !fg.includes('kan inte ändras i efterhand'), '388: bekräftelsen säger att mandattillägg finns');
  assert(!s.ctx.tillstand().osaker && s.ctx.tillstand().meddelande.includes('Godkännandet är sparat'), 'bekräftat godkännande');
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy();
  await s.ctx.formular(godkannForm({}, { motsagelse: { checked: true } }));
  assert.equal(s.rpc('zeus_ide_godkann_kriterier').length, 0, 'nej i bekräftelsen skickar inget');
  // Ett svar som inte stämmer med budgeten är obekräftat och låser nya försök.
  s = setup(bas(), { rpcSvar: { zeus_ide_godkann_kriterier: { ide_id: U(1), project_id: U(60), status: 'godkand', budget_sek: 999, mandat: [] } } }); await s.ctx.vy();
  await s.ctx.formular(godkannForm({}, { motsagelse: { checked: true } }));
  assert(s.ctx.tillstand().osaker && s.h().includes('kunde inte bekräftas'), 'fel budget i svaret är obekräftat');
  await s.ctx.atg('avsla', U(1)); await s.ctx.formular(godkannForm({}, { motsagelse: { checked: true } }));
  assert.equal(s.anrop.filter((a) => a[0] === 'rpc').length, 1, 'inga nya skrivningar i osäkert läge');
  s.ctx.uppdatera && await s.ctx.uppdatera();
  assert(!s.ctx.tillstand().osaker, 'uppdatering och kontroll låser upp');
  // Databasens spärr visas utan prefix och är inte osäker.
  s = setup(bas(), { rpcFel: { zeus_ide_besluta: 'zeus_spärr: för många ronder' } }); await s.ctx.vy();
  await s.ctx.formular(form('research', { ideId: U(1) }, { fraga: 'Undersök betalningsviljan' }));
  assert(s.ctx.tillstand().meddelande === 'för många ronder' && !s.ctx.tillstand().osaker, 'spärren visas som klartext');

  // Mer research, avslå, radera, överstyr, kör Styrelsen igen, tak och karta.
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.formular(form('research', { ideId: U(1) }, { fraga: 'Kort' }));
  assert.equal(s.rpc('zeus_ide_besluta').length, 0, 'för kort fråga skickas inte');
  await s.ctx.formular(form('research', { ideId: U(1) }, { fraga: 'Undersök betalningsviljan' }));
  assert.deepEqual(s.rpc('zeus_ide_besluta'), [{ p_ide: U(1), p_beslut: 'mer_research', p_kommentar: 'Undersök betalningsviljan' }]);
  s = setup(bas()); await s.ctx.vy(); await s.ctx.valj(U(6));
  await s.ctx.formular(form('research', { ideId: U(6) }, { fraga: 'Undersök betalningsviljan' }));
  assert.equal(s.rpc('zeus_ide_besluta').length, 0, 'mer research stängd vid taket för ronder');
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.atg('avsla', U(2)); // inte visad
  await s.ctx.atg('radera', U(1)); // inte avslagen
  assert.equal(s.anrop.filter((a) => a[0] === 'rpc').length, 0, 'bara den visade idén, och radera bara avslagna');
  await s.ctx.atg('avsla', U(1));
  assert.deepEqual(s.rpc('zeus_ide_besluta'), [{ p_ide: U(1), p_beslut: 'avslagen', p_kommentar: null }]);
  assert(s.fragor.at(-1).startsWith('Avslå '), 'avslag bekräftas');
  s = setup(bas()); await s.ctx.vy(); await s.ctx.flik('avslagen');
  await s.ctx.atg('radera', U(5));
  assert.deepEqual(s.rpc('zeus_ide_radera'), [{ p_ide: U(5) }]);
  assert(s.fragor.at(-1).includes('permanent') && s.fragor.at(-1).includes('kan inte återställas'), 'radering bekräftas med konsekvensen');
  const rm = s.anrop.find((a) => a[0] === 'remove');
  assert(rm && rm[1] === 'zeus-ideunderlag' && rm[2][0] === U(70) + '/plan.md', 'underlagets filer tas bort ur lagringen');
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy(); await s.ctx.flik('avslagen');
  await s.ctx.atg('radera', U(5)); assert.equal(s.rpc('zeus_ide_radera').length, 0, 'nej raderar inget');
  s = setup(bas(), { rpcSvar: { zeus_ide_radera: { ide_id: U(5), raderad: false, filer: [] } } }); await s.ctx.vy(); await s.ctx.flik('avslagen');
  await s.ctx.atg('radera', U(5)); assert(s.ctx.tillstand().osaker && !s.anrop.some((a) => a[0] === 'remove'), 'obekräftad radering tar inte bort filer');
  s = setup(bas()); await s.ctx.vy(); await s.ctx.flik('blockerad');
  await s.ctx.formular(form('overstyr', { ideId: U(3) }, { motivering: 'För kort' }));
  assert.equal(s.rpc('zeus_ide_board_overstyr').length, 0, 'motiveringen kräver 20 tecken');
  await s.ctx.formular(form('overstyr', { ideId: U(3) }, { motivering: 'Domaren räcker för det här beslutet' }));
  assert.deepEqual(s.rpc('zeus_ide_board_overstyr'), [{ p_ide: U(3), p_motivering: 'Domaren räcker för det här beslutet' }]);
  s = setup(bas()); await s.ctx.vy(); await s.ctx.flik('blockerad');
  await s.ctx.atg('styrelsen-igen', U(3));
  assert.deepEqual(s.rpc('zeus_felko_atgard'), [{ p_task_id: U(81), p_atgard: 'kor_igen' }]);
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.formular(form('overstyr', { ideId: U(1) }, { motivering: 'Domaren räcker för det här beslutet' }));
  await s.ctx.atg('styrelsen-igen', U(1));
  assert.equal(s.anrop.filter((a) => a[0] === 'rpc').length, 0, 'överstyr och omkörning bara för en idé blockerad av Styrelsen');
  await s.ctx.formular(form('tak', { ideId: U(1) }, { tak: '900', motivering: 'Mer' }));
  await s.ctx.formular(form('tak', { ideId: U(1) }, { tak: '40', motivering: 'x' }));
  await s.ctx.formular(form('tak', { ideId: U(1) }, { tak: '', motivering: 'Behöver en skill till' }));
  assert.equal(s.rpc('zeus_ide_satt_tak').length, 0, 'taket 0–500 kr och en motivering');
  await s.ctx.formular(form('tak', { ideId: U(1) }, { tak: '40', motivering: 'Behöver en skill till' }));
  assert.deepEqual(s.rpc('zeus_ide_satt_tak'), [{ p_ide: U(1), p_tak_sek: 40, p_motivering: 'Behöver en skill till' }]);
  await s.ctx.karta('ide', U(6)); await s.ctx.karta('projekt', U(50));
  assert.equal(s.rpc('zeus_systemkarta_rita_om_ide').length + s.rpc('zeus_systemkarta_rita_om').length, 0, 'kartan ritas bara om för den visade idén');
  await s.ctx.karta('ide', U(1));
  assert.deepEqual(s.rpc('zeus_systemkarta_rita_om_ide'), [{ p_ide: U(1) }]);
  s = setup(bas()); await s.ctx.vy(); await s.ctx.flik('godkand');
  await s.ctx.karta('projekt', U(50));
  assert.deepEqual(s.rpc('zeus_systemkarta_rita_om'), [{ p_projekt: U(50) }]);

  // Uppladdning: privat i zeus-ideunderlag, sedan analysuppdraget; spärr tar bort filen igen.
  const fil = (name, size = 100) => ({ name, size, type: 'text/plain' });
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('virus.exe')] } }));
  await s.ctx.formular(form('ladda', {}, { not: 'x'.repeat(501) }, { filer: { fil: [fil('a.md')] } }));
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('a.md', 0)] } }));
  assert.equal(s.anrop.filter((a) => a[0] === 'upload').length, 0, 'fel typ, lång anteckning och tom fil laddas inte upp');
  await s.ctx.formular(form('ladda', {}, { not: 'Titta på priset' }, { filer: { fil: [fil('Min idé å.md')] } }));
  let up = s.anrop.filter((a) => a[0] === 'upload');
  assert(up.length === 1 && up[0][1] === 'zeus-ideunderlag' && up[0][2] === U(200) + '/Min_ide_a.md' && up[0][3].upsert === false && up[0][3].contentType === 'text/markdown', 'privat uppladdning med städat filnamn');
  assert.deepEqual(s.rpc('zeus_ide_underlag_skicka'), [{ p_sokvag: U(200) + '/Min_ide_a.md', p_anteckning: 'Titta på priset' }]);
  assert(s.fragor.length === 1 && s.ctx.tillstand().uppMeddelande.includes('mottaget'), 'uppladdningen bekräftas');
  s = setup(bas(), { rpcFel: { zeus_ide_underlag_skicka: 'zeus_spärr: dygnets tak för underlag (5) är nått' } }); await s.ctx.vy();
  s.ctx.satt({ kalla: 'text' }); await s.ctx.formular(form('ladda', {}, { text: 'Min idé om en app', not: '' }));
  assert(s.anrop.some((a) => a[0] === 'remove' && a[2][0] === U(200) + '/egen_ide.txt') && s.ctx.tillstand().uppMeddelande.includes('Dygnets tak är nått: högst 5') && !s.ctx.tillstand().uppOsaker, 'nekat uppdrag tar bort filen');
  // 388 (B13): samma innehåll var redan lämnat. Databasen ger samma underlag tillbaka; den nya kopian tas bort.
  s = setup(bas(), { rpcSvar: { zeus_ide_underlag_skicka: { underlag_id: U(73), task_id: U(74), status: 'ide_skapad', aterbrukad: true, sokvag: U(73) + '/egen_ide.txt' } } }); await s.ctx.vy();
  s.ctx.satt({ kalla: 'text' }); await s.ctx.formular(form('ladda', {}, { text: 'Min idé om en app', not: '' }));
  assert(s.anrop.some((a) => a[0] === 'remove' && a[2][0] === U(200) + '/egen_ide.txt') && s.ctx.tillstand().uppMeddelande.includes('Samma underlag var redan lämnat') && !s.ctx.tillstand().uppOsaker, '388: samma underlag tillbaka, ingen ny kopia, inget nytt uppdrag');
  // 388: en omsändning med samma filväg och begärande-ID: svarets sokvag är den uppladdade filen, som då inte tas bort.
  s = setup(bas(), { rpcSvar: { zeus_ide_underlag_skicka: { underlag_id: U(73), task_id: U(74), status: 'vantar', aterbrukad: true, sokvag: U(200) + '/egen_ide.txt' } } }); await s.ctx.vy();
  s.ctx.satt({ kalla: 'text' }); await s.ctx.formular(form('ladda', {}, { text: 'Min idé om en app', not: '' }));
  assert(!s.anrop.some((a) => a[0] === 'remove') && s.ctx.tillstand().uppMeddelande.includes('Samma underlag var redan lämnat') && !s.ctx.tillstand().uppOsaker, '388: underlagets egen fil tas aldrig bort');
  s = setup(bas(), { rpcSvar: { zeus_ide_underlag_skicka: { underlag_id: U(73), task_id: U(74), status: 'klar' } } }); await s.ctx.vy();
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('a.txt')] } }));
  assert(s.ctx.tillstand().uppOsaker, '388: en okänd status följer inte kontraktet och är obekräftad');
  s = setup(bas(), { rpcSvar: { zeus_ide_underlag_skicka: { ok: true } } }); await s.ctx.vy();
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('a.txt')] } }));
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('a.txt')] } }));
  assert(s.ctx.tillstand().uppOsaker && s.anrop.filter((a) => a[0] === 'upload').length === 1, 'obekräftad uppladdning låser nya försök');
  s = setup(bas(), { uppFel: { message: 'nekad' } }); await s.ctx.vy();
  await s.ctx.formular(form('ladda', {}, { not: '' }, { filer: { fil: [fil('a.txt')] } }));
  assert(!s.rpc('zeus_ide_underlag_skicka').length && s.ctx.tillstand().uppMeddelande.includes('Uppladdningen nekades'), 'nekad uppladdning skapar inget uppdrag');

  // Komplettera och kör ändå: anteckningen pekar ut underlaget.
  s = setup(bas()); await s.ctx.vy();
  assert(s.ctx.kompOppna(U(20)) && s.h().includes('data-ide-form="komplettera"') && s.h().includes('Godta Zeus förslag') && s.h().includes('Byråer med &lt;i&gt;få&lt;/i&gt;'), 'kompletteringen öppnas med Zeus förslag');
  await s.ctx.formular(form('komplettera', { underlag: U(20) }));
  assert.equal(s.anrop.filter((a) => a[0] === 'upload').length, 0, 'ett obesvarat fält skickas inte');
  s.ctx.satt({ kompVal: { malgrupp: { val: 'zeus_forslag' }, kostnad: { val: 'okant' } } });
  await s.ctx.formular(form('komplettera', { underlag: U(21) }));
  assert.equal(s.anrop.filter((a) => a[0] === 'upload').length, 0, 'bara det öppna underlaget');
  await s.ctx.formular(form('komplettera', { underlag: U(20) }));
  up = s.anrop.filter((a) => a[0] === 'upload');
  assert(up.length === 1 && up[0][2] === U(200) + '/komplettering-plan.md');
  assert.deepEqual(s.rpc('zeus_ide_underlag_skicka'), [{ p_sokvag: U(200) + '/komplettering-plan.md', p_anteckning: '[KOMPLETTERAR:' + U(20) + '] [KOR_ANDA]' }]);
  const vt = s.ctx.valText(bas().zeus_ide_underlag_status[0], { malgrupp: { val: 'std:0' }, kostnad: { val: 'egen', egen: 'Högst 300 kr' } });
  assert(vt.text.includes('## Målgrupp – vem köper?\nSmåföretagare utan kodkunskap') && vt.text.includes('Högst 300 kr') && !vt.saknar.length && !vt.korAnda, 'valen blir text under rubrikerna');
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.korAnda(U(20));
  assert.deepEqual(s.rpc('zeus_ide_underlag_skicka'), [{ p_sokvag: U(200) + '/komplettering-plan.md', p_anteckning: '[KOMPLETTERAR:' + U(20) + '] [KOR_ANDA]' }]);
  assert(s.fragor[0].startsWith('Kör ändå med plan.md'), 'kör ändå bekräftas');

  // Analysera igen och höj budget: samma uppdrag via felkön, budgeten bara för ett misslyckat uppdrag.
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.omkor(U(99)); await s.ctx.omkor(U(31)); await s.ctx.omkor(U(30), 25);
  assert.equal(s.anrop.filter((a) => a[0] === 'rpc' || a[0] === 'update').length, 0, 'okända uppdrag och fel åtgärd körs inte');
  await s.ctx.omkor(U(30));
  assert.deepEqual(s.rpc('zeus_felko_atgard'), [{ p_task_id: U(30), p_atgard: 'kor_igen' }]);
  await s.ctx.omkor(U(31), 25);
  const upd = s.anrop.filter((a) => a[0] === 'update');
  assert(upd.length === 1 && upd[0][1] === 'agent_tasks' && upd[0][2].budget_sek === 25 && JSON.stringify(upd[0][3]) === JSON.stringify([['eq', 'id', U(31)], ['eq', 'status', 'failed']]), 'budgeten höjs bara för det misslyckade uppdraget');
  assert.equal(s.rpc('zeus_felko_atgard').length, 2);

  // Fyll i själv: samma kontrakt (utan serverrollens beskrivning) och alltid null som bevakningsuppdrag.
  const utanBeskrivning = (x) => Array.isArray(x) ? x.map(utanBeskrivning) : x && typeof x === 'object' ? Object.fromEntries(Object.entries(x).filter(([k]) => !['description', '$schema', '$id'].includes(k)).map(([k, v]) => [k, utanBeskrivning(v)])) : x;
  assert.deepEqual(JSON.parse(JSON.stringify(s.ctx.S.skapaArgs)), utanBeskrivning(JSON.parse(read('../contracts/rpc/zeus_ide_skapa.args.schema.json'))), 'inline-schemat är lika med kontraktet');
  const sjalv = { titel: 'Min idé', problem: 'Problemet', malgrupp: 'Gruppen', konkurrenter: 'Andra', intaktsmodell: 'Abonnemang', kostnad: '100 kr', risker: 'Risker', stoppvillkor: 'Ingen kund', belagg: 'Kunder frågar', kalla: 'Forum', url: 'https://example.org', signal: 'kundproblem' };
  s = setup(bas()); await s.ctx.vy();
  await s.ctx.formular(form('skapa', {}, { ...sjalv, url: 'javascript:alert(1)' }));
  await s.ctx.formular(form('skapa', {}, { ...sjalv, signal: '' }));
  assert.equal(s.rpc('zeus_ide_skapa').length, 0, 'osäker källa och saknad signaltyp skickas inte');
  await s.ctx.formular(form('skapa', {}, sjalv));
  const sk = s.rpc('zeus_ide_skapa');
  assert(sk.length === 1 && sk[0].p_bevakning_task === null && sk[0].p_titel === 'Min idé' && sk[0].p_kort.efterfragan[0].signal === 'kundproblem', 'egen idé med ägarens RPC');

  // Kontrakten är inbäddade oförändrade.
  const karta = { godkannArgs: 'rpc/zeus_ide_godkann_kriterier.args', raderaSvar: 'rpc/zeus_ide_radera.response', takArgs: 'rpc/zeus_ide_satt_tak.args', skickaArgs: 'rpc/zeus_ide_underlag_skicka.args', rad: 'views/zeus_ide_status.row', underlag: 'views/zeus_ide_underlag_status.row' };
  for (const [k, p] of Object.entries(karta)) assert.deepEqual(JSON.parse(JSON.stringify(s.ctx.S[k])), JSON.parse(read('../contracts/' + p + '.schema.json')), k);

  // Rena regler från nuvarande sida.
  assert.deepEqual(Array.from(s.ctx.auto(UTL)), ["Visar vattenståndet i centimeter.","Visar orten och mätningens tid.","Visar ett meddelande när mätvärdet saknas."]);
  assert.equal(s.ctx.auto('KÖR: rimligt').length, 0);
  assert.equal(s.ctx.auto('Nästa 3 tester: (1) Tio kundintervjuer.').length, 0);
  assert(s.ctx.kostnadHtml(null, 'ej_installerad').includes('inte installerat än') && !s.ctx.kostnadHtml(null, 'ej_installerad').includes('data-ide-form'), 'saknad 128 är ett känt läge utan formulär');
  assert(s.ctx.kostnadSaknas({ code: 'PGRST205', message: 'Could not find the table' }) && !s.ctx.kostnadSaknas({ code: '42501', message: 'permission denied' }));
  const under = nbsp(s.ctx.kostnadHtml({ ide_id: U(1), kostnad_sek: 6.5, tak_sek: 25, eget_tak: false, motivering: null }));
  assert(under.includes('6,50 kr') && under.includes('(standardtaket)') && under.includes('aria-valuenow="26"') && !under.includes('ide-tak" open') && under.includes('value="25"'), 'kostnad under taket');
  const L = s.ctx.kartaLayout(bas().zeus_ide_systemkarta[0].karta);
  assert.equal(L.edges.length, 1, 'kopplingar till okända delar ritas inte');
  assert(s.ctx.kartaHtml({ ide_id: U(1), karta: null, uppdrag_status: 'pending' }).includes('ritar systemkartan just nu') && !s.ctx.kartaHtml({ ide_id: U(1), karta: null, uppdrag_status: 'pending' }).includes('<button'), 'pågående karta utan knapp');
  assert.equal(s.ctx.filnamn('rapport.EXE'), null); assert.equal(s.ctx.filnamn('Å ä.docx'), 'A_a.docx');
  assert.equal(s.ctx.process({ status: 'analys', rond_uppdrag: null }).lage, 'okand', 'okänt analysläge räknas inte som pågående');
  // Ägarens överstyrning: ett misslyckat Board-uppdrag går före en misslyckad expert; bara en expert ger roll expert.
  const bada = s.ctx.process({ status: 'analys', rond_uppdrag: [{ roll: 'expert', status: 'failed', i_felko: true }, { roll: 'domare', status: 'completed' }, { roll: 'board', status: 'failed', i_felko: true }] });
  assert.equal(bada.roll, 'board'); assert.equal(bada.fas, 'styrelsen'); assert(bada.nasta.includes('Kör Styrelsen igen'), bada.nasta);
  const expert = s.ctx.process({ status: 'analys', rond_uppdrag: [{ roll: 'expert', status: 'failed', i_felko: true }, { roll: 'expert', status: 'completed' }] });
  assert.equal(expert.roll, 'expert'); assert.equal(expert.fas, 'experter');
  // Codex motfall (#1270): överstyrning bara när den senaste Board har misslyckats och inget uppdrag i ronden är aktivt (122).
  assert.equal(bada.overstyr, true);
  // Codex P2 (review 6146860551): Domarens utlåtande ska höra till den senaste ronden (122:163).
  const gammal = s.ctx.process({ status: 'analys', domare_utlatande: 'VÄNTA från rond 1', domare_kod: 'VÄNTA', rond_uppdrag: [{ roll: 'expert', status: 'failed', i_felko: true }, { roll: 'domare', status: 'failed', i_felko: true }, { roll: 'board', status: 'failed', i_felko: true }] });
  assert.notEqual(gammal.overstyr, true, 'domslut från en äldre rond ger ingen överstyrning');
  const okand = s.ctx.process({ status: 'analys', domare_utlatande: 'x', board_uppdrag_status: 'failed', board_uppdrag_i_felko: true, rond_uppdrag: null });
  assert.equal(okand.lage, 'blockerad'); assert.equal(okand.overstyr, false, 'okänt rondläge ger ingen överstyrning');
  const giltig = s.ctx.process({ status: 'analys', domare_utlatande: 'VÄNTA', rond_uppdrag: [{ roll: 'expert', status: 'completed' }, { roll: 'domare', status: 'completed' }, { roll: 'board', status: 'failed', i_felko: true }] });
  assert.equal(giltig.overstyr, true); assert.equal(giltig.roll, 'board');
  for (const aktiv of ['pending', 'claimed', 'running']) {
    const q = s.ctx.process({ status: 'analys', rond_uppdrag: [{ roll: 'expert', status: aktiv }, { roll: 'domare', status: 'completed' }, { roll: 'board', status: 'failed', i_felko: true }] });
    assert.notEqual(q.overstyr, true, aktiv); assert(!q.nasta.startsWith('Kör Styrelsen igen'), q.nasta);
  }
  for (const ny of ['pending', 'claimed', 'running']) {
    const q = s.ctx.process({ status: 'analys', board_uppdrag_status: ny, rond_uppdrag: [{ roll: 'expert', status: 'completed' }, { roll: 'domare', status: 'completed' }, { roll: 'board', status: 'failed', i_felko: true }, { roll: 'board', status: ny }] });
    assert.notEqual(q.overstyr, true, ny); assert.notEqual(q.lage, 'blockerad', ny);
  }

  // Zeus frågar ut en ny idé: en fråga i taget, ägarens svar följer med, och inget skickas till analysen förrän ägaren trycker.
  const SAM = { titel: 'Tvättider & <b>bokning</b>', problem: 'Ingen ser lediga tider', malgrupp: 'Boende', mal: 'Se och boka en tid', intaktsmodell: 'Avgift', ingar_inte: ['Påminnelser'], klart_nar: ['En tid går att boka', 'Tiden blir upptagen'], stoppvillkor: 'Efter en månad', antaganden: ['Priset'] };
  const dsvar = (intervju) => ({ data: { contract_version: 1, answer: 'x', provider: 'openai', model: 'm', cost_sek: 0.01, contexts: [], missing_contexts: [], hoppade: [], trace_id: 't', intervju }, error: null });
  const fragan = (n) => dsvar({ klar: false, fraga: 'Fråga <i>' + n + '</i>?', varfor: 'Därför', forslag: 'Förslag ' + n, sammanfattning: null });
  const lager = {};
  let svara = (b) => b.intervju.avsluta ? dsvar({ klar: true, fraga: null, varfor: null, forslag: null, sammanfattning: SAM }) : fragan(b.intervju.svar.length + 1);
  const ivSetup = () => setup(bas(), { dialog: (b) => svara(b), lager });
  const iv = (x) => x.anrop.filter((a) => a[0] === 'invoke').map((a) => a[2]);
  s = ivSetup(); await s.ctx.vy();
  assert(s.h().includes('data-int-form="ide"') && s.h().includes('id="ideLadda"'), 'frågesteget först, uppladdningen kvar');
  s.ctx.intLage().ide = 'kort'; await s.ctx.intForm('ide');
  assert.equal(iv(s).length, 0, 'för kort idé skickas inte');
  s.ctx.intLage().ide = 'En sida för tvättider'; await s.ctx.intForm('ide');
  assert.deepEqual([iv(s)[0].question, iv(s)[0].contexts, iv(s)[0].intervju], ['En sida för tvättider', [], { svar: [], avsluta: false }]);
  assert(s.h().includes('Fråga &lt;i&gt;1&lt;/i&gt;?') && !s.h().includes('<i>1</i>') && s.h().includes('Fråga 1 av högst 8'), 'frågan visas som text');
  await s.ctx.intForm('svar');
  assert.equal(iv(s).length, 1, 'tomt svar skickas inte');
  s.ctx.intLage().utkast = 'Mitt svar'; await s.ctx.intForm('svar');
  await s.ctx.int('forslag'); await s.ctx.int('vetinte');
  assert.deepEqual(iv(s).at(-1).intervju.svar.map((x) => x.svar.slice(0, 9)), ['Mitt svar', 'Förslag 2', 'Vet inte.']);
  // Ett fel tappar inget, och en omladdning fortsätter där ägaren var.
  const bra = svara; svara = () => ({ data: null, error: { message: 'nere' } });
  s.ctx.intLage().utkast = 'Fjärde svaret'; await s.ctx.intForm('svar');
  assert.deepEqual([s.ctx.intLage().svar.length, s.ctx.intLage().utkast], [3, 'Fjärde svaret']);
  assert(s.h().includes('Det du skrivit står kvar'));
  svara = () => dsvar({ klar: true, fraga: null, varfor: null, forslag: null, sammanfattning: null }); await s.ctx.intForm('svar');
  assert.equal(s.ctx.intLage().steg, 'fraga', 'ett svar utan sammanfattning godtas inte');
  svara = bra; s = ivSetup(); await s.ctx.vy();
  assert.deepEqual([s.ctx.intLage().steg, s.ctx.intLage().svar.length, s.ctx.intLage().utkast], ['fraga', 3, 'Fjärde svaret']);
  await s.ctx.int('tillbaka');
  assert.deepEqual([s.ctx.intLage().svar.length, s.ctx.intLage().utkast.slice(0, 8)], [2, 'Vet inte']);
  assert(s.ctx.intLage().andrad, 'ett steg till bakåt frågar först, så att svaret inte kastas');
  s.ctx.intLage().utkast = 'Nytt tredje'; await s.ctx.int('avsluta');
  assert.deepEqual([iv(s).at(-1).intervju.avsluta, iv(s).at(-1).intervju.svar.length], [true, 3], 'påbörjat svar följer med');
  const txt = s.ctx.intLage().text;
  for (const del of ['## Problem\n\nIngen ser lediga tider\n- Mål: Se och boka en tid\n- Ingår inte: Påminnelser\n- Klart när 1: En tid går att boka\n- Klart när 2: Tiden blir upptagen\n\n## Målgrupp', '## Antaganden (inte bekräftade av ägaren)\n- Priset', 'Svar: Nytt tredje', 'En sida för tvättider']) assert(txt.includes(del), del);
  assert.equal(s.rpc('zeus_ide_underlag_skicka').length, 0, 'inget skickas före ägarens tryck');
  await s.ctx.intForm('skicka');
  const skickad = s.rpc('zeus_ide_underlag_skicka');
  assert.equal(skickad.length, 1);
  assert(skickad[0].p_sokvag.endsWith('/Tvattider_b_bokning_b.md') && skickad[0].p_anteckning.length <= 500 && skickad[0].p_anteckning.includes('klart när'));
  assert.deepEqual([s.ctx.intLage().steg, Object.keys(lager).length], ['ide', 0], 'samtalet töms när idén är mottagen');
  // Nekas uppladdningen står sammanfattningen kvar. Trasigt sparat läge ger ett tomt formulär, inte en trasig sida.
  lager['zeus-ide-intervju'] = JSON.stringify({ steg: 'klar', ide: 'En idé här', svar: [], nu: null, utkast: '', text: '# En idé med tillräcklig text', titel: '' });
  s = setup(bas(), { lager, uppFel: { message: 'nej' } }); await s.ctx.vy(); await s.ctx.intForm('skicka');
  assert(s.ctx.intLage().steg === 'klar' && s.h().includes('Uppladdningen nekades: nej'));
  s = setup(bas(), { lager, confirmSvar: false }); await s.ctx.vy(); await s.ctx.intForm('skicka');
  assert(s.ctx.intLage().steg === 'klar' && !s.anrop.some((a) => a[0] === 'upload'), 'avbruten bekräftelse skickar inget');
  // Ett gammalt "mottaget" visas inte som svar på ett avbrutet försök.
  s = setup(bas(), { lager, confirmSvar: false }); await s.ctx.vy(); s.ctx.intMed('Underlaget är mottaget. Gammalt.'); await s.ctx.intForm('skicka');
  assert.equal(s.ctx.intLage().fel, '');
  // Ägarens ändringar kastas inte utan en fråga, varken i sammanfattningen eller i ett påbörjat svar.
  for (const steg of ['klar', 'fraga']) {
    lager['zeus-ide-intervju'] = JSON.stringify({ steg, ide: 'En idé här', svar: [{ fraga: 'A?', svar: 'B' }], nu: { fraga: 'C?' }, utkast: 'halvt', text: 'rättad text', titel: '', andrad: true });
    s = setup(bas(), { lager, confirmSvar: false }); await s.ctx.vy(); await s.ctx.int('tillbaka');
    assert.deepEqual([s.ctx.intLage().steg, s.ctx.intLage().svar.length, s.ctx.intLage().utkast, s.ctx.intLage().text, s.fragor.length], [steg, 1, 'halvt', 'rättad text', 1]);
  }
  lager['zeus-ide-intervju'] = '{"steg":"fraga","svar":[1]}';
  s = setup(bas(), { lager }); await s.ctx.vy(); assert.equal(s.ctx.intLage().steg, 'ide');

  console.log('test-v3-ideer: ok');
})().catch((e) => { console.error(e); process.exit(1); });
