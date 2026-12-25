// Idag, toppmenyn, Under huven och att varje vy nås (Tobias 2026-12-24, som ersätter fas 2+3:s menyer 2026-12-07):
// tre val (Idag, Projekt, Zeus), nio områden med sök under Under huven, och varje rutt nås där IDAG_NAS i 66-idag.js
// säger, prövat mot det som ritas. Talen är källans (zeus_agarlage).
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const agarlage = require('./fixtur-agarlage.cjs');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>')).replace(/^import \{ createClient \} from .*$/m, '');
const nbsp = (s) => String(s).replace(/[  ]/g, ' ');
const U = agarlage.U;
const T = '2026-12-06T15:00:00+00:00';
const P = U(77);
const VANTAR = 5, FELKO = 90, TAK = 5000, ZEUS = 2000;

const driftstatus = {
  version: 1, genererad_at: T, granser: { version: 1, puls_s: 120, rapport_min: 15, commit_olika_min: 15, migrationer_h: 24, korning_d: 7, deployment_d: 7, sjalvtester_h: 36 },
  sammanfattning: { konfigurerad: 0, ok: 5, inaktuell: 1, fel: 0, saknas: 0 },
  delar: ['worker', 'commit', 'migrationer', 'verifierad_korning', 'deployment', 'sjalvtester'].map((del) => ({ del, lage: del === 'worker' ? 'inaktuell' : 'ok', varde: {},
    detalj: 'Prov ' + del, kalla: 'prov', kontrollerad_at: del === 'worker' ? '1970-01-01T00:00:00+00:00' : T })),
};
const felkoRad = (i) => ({ id: U(1000 + i), arbetsyta: i % 2 ? 'zeus' : 'projekt', kalla: 'schema', schedule_id: null, mal: 'Uppdrag ' + i, forsok: 3, felko_orsak: 'timeout', senaste_fel: null, cost_sek: 0, created_at: T, felko_at: T });
const koRad = (i) => ({ kalla: 'agarbeslut', id: U(2000 + i), niva: 'zeus', project_id: null, projekt: null, rubrik: 'Fråga ' + i, beskrivning: 'Prov', prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' });
const cell = (niva, budget, extra = {}) => ({ niva, project_id: null, namn: niva, budget_sek: budget, forbrukat_manad_sek: 100, github_manad_sek: 0, forbrukat_totalt_sek: 100, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -100, manad_start: T, ...extra });

function bas() {
  return {
    // Vyernas egna listor: 7 rader i kön och 50 i felkölistan (som .limit(50)). Källan säger 5 och 90.
    zeus_beslutsko: Array.from({ length: 7 }, (_, i) => koRad(i)),
    zeus_agarbeslut: Array.from({ length: 7 }, (_, i) => ({ id: U(2000 + i), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: 'Ja', vid_nej: 'Nej', fragat_av: 'zeus', bunt: null })),
    zeus_felko: Array.from({ length: 50 }, (_, i) => felkoRad(i)),
    // Cellekonomin: totalraden har taket 2 500 (en äldre siffra); källan säger 5 000 och 2 000.
    zeus_cell_ekonomi: [cell('totalt', 2500), cell('zeus', 1500)],
    board_projects: [{ id: P, slug: 'elpriskollen', name: 'Elpriskollen', status: 'aktiv', phase: 'Validering' }],
    agent_workers: [{ id: U(1), name: 'zeus-cloud', enabled: true, last_seen_at: '1970-01-01T00:00:00Z', version: 'b946bd9' }],
    zeus_installningar: [
      { nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', min: null, max: null, monster: null, enhet: null, beskrivning: 'Nödstopp', updated_at: T },
      { nyckel: 'automerge.max_risk', varde: 'lag', standard: 'lag', typ: 'text', min: null, max: null, monster: '^(lag|medel|hog)$', enhet: null, beskrivning: 'Riskgräns', updated_at: T },
    ],
    agarlage: agarlage({ vantar: VANTAR, felko: FELKO, felkoZeus: 45, tak: TAK, zeus: ZEUS,
      projekt: [{ project_id: P, projekt: 'Elpriskollen', station: 'mal', station_nr: 5, stationer: 5, fas: 'Validering', fas_steg: 1, lage: 'zeus_arbetar', vem: 'zeus', antal_vantar: 0, nasta_steg: 'x',
        motsagelser: ['Station Mål (5 av 5) men fasen är Validering: stationen och fasen säger emot varandra.'] }] }),
  };
}

function setup(data, klocka = null) {
  const noder = new Map(), rpc = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, attrs: {}, disabled: false, addEventListener() {}, focus() {},
    querySelector: () => null, querySelectorAll: () => [], insertAdjacentHTML(pos, h) { this.innerHTML = pos === 'afterbegin' ? h + this.innerHTML : this.innerHTML + h; },
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } }, setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute() {}, getAttribute(k) { return this.attrs[k]; }, closest: () => null, scrollIntoView() {} }); return noder.get(id); };
  const fromAnrop = [];
  const fraga = (tabell) => {
    let huvud = false;
    const k = { select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; }, in() { return k; }, is() { return k; }, gte() { return k; }, lte() { return k; }, gt() { return k; }, lt() { return k; }, neq() { return k; }, not() { return k; }, or() { return k; }, like() { return k; }, ilike() { return k; }, filter() { return k; }, range() { return k; }, abortSignal() { return k; },
      maybeSingle() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); }, single() { return Promise.resolve({ data: (data[tabell] || [])[0] || null, error: null }); },
      then(f, r) { if (huvud && tabell === 'zeus_felko' && data.felkoHang) return new Promise(() => {}); /* ett count som aldrig svarar */ return Promise.resolve(huvud ? { data: null, count: tabell === 'zeus_felko' ? data.felkoCount ?? null : null, error: null } : { data: data[tabell] || [], error: null }).then(f, r); } };
    k.select = (kol, opt) => { fromAnrop.push([tabell, kol, opt]); if (opt && opt.head) huvud = true; return k; };
    return k;
  };
  const sb = { auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, channel: () => ({ on() { return this; }, subscribe() { return this; } }), removeChannel() {},
    rpc: async (n) => { rpc.push(n); if (n === 'zeus_agarlage' && data.rpcHang) return new Promise(() => {});
      if (n === 'zeus_agarlage' && data.rpcGrindar?.length) await data.rpcGrindar.shift(); // provet släpper svaren i en vald ordning
      if (n === 'zeus_agarlage') return data.agarlage ? { data: data.agarlage, error: null, status: 200 }
        : { data: null, error: data.agarlageFel || { message: 'permission denied' }, status: data.agarlageFel?.code === '404' ? 404 : 400 };
      if (n === 'zeus_driftstatus') return { data: driftstatus, error: null };
      if (n === 'zeus_projektens_lage') return { data: [], error: null };
      return { data: null, error: { message: 'inte i provet' } }; } };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {}, setAttribute() {}, classList: { add() {}, remove() {}, toggle() {} } }, documentElement: { setAttribute() {}, dataset: {} },
      createElement: () => ({ setAttribute() {}, classList: { add() {} }, style: {} }), querySelector: () => null, querySelectorAll: () => [] },
    window: { addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) }, location: { hash: '', href: 'https://kb.test/v3/' }, localStorage: { getItem: () => null, setItem() {} },
    setInterval() {}, clearInterval() {},
    // Kontrollerad klocka: timrarna körs bara när provet säger till (klocka.fram(ms)).
    setTimeout: klocka ? (f, ms) => { klocka.timrar.push({ f, ms, kvar: true }); return klocka.timrar.length; } : () => 0,
    clearTimeout: klocka ? (id) => { if (klocka.timrar[id - 1]) klocka.timrar[id - 1].kvar = false; } : () => {}, requestAnimationFrame() {}, confirm: () => false, fetch: async () => ({ ok: true, json: async () => ({ version: 'prov', rader: [] }) }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, NaN, console };
  vm.createContext(ctx);
  vm.runInContext(kod + `;this.api={RUTTER,GOMDA,NAS:IDAG_NAS,href:ruttHref,valj:p=>{valtProjekt=p;},idag:vyIdag,projekt:vyProjekt,huven:vyUnderHuven,UH:[...UH_OMRADEN],uhLista:uhListaHtml,tillbaka:tillbakaHtml,projektTeknik:vyProjektTeknik,ofKropp,ofMeta:ofOmradeMeta,parse:tolkaHash,meny:ritaMeny,rutt:RUTT,omrade:menyOmrade,vantar:vyVantar,menyAntal:vantarAntalHtml,satBeslut:satBeslutAntal,drift:vyZeusDrift,karta:vyKarta,
    cockpit:vyCockpit,idag:vyIdag,ckData:()=>ckData,fkHem:fkHemSammanfattning,omradeKort:(id,bas)=>ofKortFor(id,ofOmradeMeta(id),bas),omradeMatt:(id,bas)=>ofMattFor(id,ofOmradeMeta(id),bas),
    lasAgarlage,AL,cellBudgetText,prStegText,satRutt:r=>{aktuellRutt=r;}};`, ctx);
  return { api: ctx.api, nod, rpc, from: fromAnrop };
}

const links = (h) => [...String(h).matchAll(/href="([^"]+)"/g)].map((m) => m[1]);
(async () => {
  const b0 = bas();
  b0.agarlage.projekt[0].antal_vantar = 2; // ett tal som inte är 0, så att Idag visar källans värde
  b0.agarlage.drift = { delar: [{ del: 'worker', lage: 'inaktuell', detalj: 'ingen puls', kalla: 'agent_workers', kontrollerad_at: null, puls: 'vilar_eller_okand', varde: {} }], genererad_at: null, fel: null, kalla: 'prov' };
  const s = setup(b0);
  const { api, nod } = s;
  await api.lasAgarlage({ tvinga: true });

  // 1. Roten öppnar Idag. Skissen Idag (Tobias 2026-12-24): rubriken bär antalet, besluten till vänster, och till höger
  // felen som lagas, månadens AI-kostnad och projekten. Inget annat. Korten prövas i tests/test_forenklad_brygga.py.
  assert.equal(api.parse('').rutt.id, 'idag');
  api.satRutt(api.rutt.idag); await api.idag();
  const idag = nbsp(nod('vy').innerHTML);
  const delar = [...idag.matchAll(/<section class="idag-lage[^"]*" id="\w+"><h2>([^<]+)<\/h2>/g)].map((m) => m[1].replace(/ i [a-z]+$/, ''));
  assert.deepEqual(delar, ['Fel som lagas utan dig', 'AI-kostnad', 'Projekt'], 'högerspaltens delar i skissens ordning: ' + delar);
  assert.equal((idag.match(/<section /g) || []).length, 4, 'inga andra delar på startsidan');
  assert.equal(nod('vyRubrik').textContent, '5 beslut väntar på dig', 'rubriken: källans antal');
  assert(idag.includes('href="#projektsida/' + P + '"') && idag.includes('Zeus arbetar: x') && idag.includes('Uppgifterna om läget går inte ihop.'), 'Projekt: läge, nästa steg och motsägelse ur källan');
  assert(/<b>[^<]+<\/b><br>Claude ansvarar\./.test(idag), 'ett fel ur hälsans röda regler');
  assert(!idag.includes('Behöver dig i'), 'ingen "Behöver dig i" på startsidan');

  // 2. Toppmenyn har exakt tre val, och varje rutt hör till ett av dem eller till Under huven (Tobias 2026-12-24).
  api.meny(api.rutt.idag);
  const meny = nod('meny').innerHTML, primar = links(meny);
  assert.deepEqual(primar, ['#idag', '#projekt', '#zeus-nu'], 'menyn har exakt tre val: ' + primar);
  assert.deepEqual([...meny.matchAll(/<a [^>]*>([^<]+?) ?</g)].map((m) => m[1]), ['Idag', 'Projekt', 'Zeus']);
  assert(meny.includes('id="vantarAntal"'), 'Idag bär antalet beslut');
  for (const r of api.RUTTER) assert(['idag', 'projekt', 'zeus-nu', 'under-huven'].includes(api.omrade(r)), r.id + ' hör till ett område');
  api.meny(api.rutt['zeus-nu']);
  assert(/href="#zeus-nu" aria-current="page"/.test(nod('meny').innerHTML), 'Zeus är markerad på #zeus-nu');
  api.meny(api.rutt.zeus);
  assert(!nod('meny').innerHTML.includes('aria-current') && nod('underHuven').attrs['aria-current'] === 'true', 'en teknisk vy markerar bara Under huven');

  // 3. Varje tidigare rutt och funktion nås: listan IDAG_NAS täcker alla rutter, och varje påstående prövas mot det som ritas.
  const pid = P;
  assert.deepEqual(Object.keys(api.NAS).sort(), api.RUTTER.map((r) => r.id).sort(), 'IDAG_NAS listar exakt alla rutter');
  const syns = { meny: new Set([...primar, ...links(html.slice(html.indexOf('<header class="topp">'), html.indexOf('</header>')))]), idag: new Set(links(idag)),
    sidfot: new Set(links(html.slice(html.indexOf('<footer class="sidfot">'), html.indexOf('</footer>')))), projekt: new Set(), 'projekt:oversikt': new Set(), 'projekt:teknik': new Set() };
  api.satRutt(api.rutt['under-huven']); await api.huven();
  const huven = nod('vy').innerHTML;
  // Skissens nio områden, i skissens ordning.
  assert.deepEqual([...huven.matchAll(/class="uh-rad"[^>]*><b>([^<]+)</g)].map((m) => m[1]),
    ['Drift', 'Prov och vakter', 'Bygge och granskning', 'Planer', 'Modeller och nycklar', 'Kostnader', 'Projektens teknik', 'Inställningar', 'Arkiv']);
  for (const o of api.UH) {
    const href = o.vyer.length === 1 && !o.projekt ? '#' + o.vyer[0] : '#under-huven/' + o.id;
    assert(links(huven).includes(href), o.namn + ' leder till ' + href);
    syns['huven:' + o.id] = new Set([href]);
    if (!href.startsWith('#under-huven/')) continue;
    const t = api.parse(href); assert.equal(t.detalj.id, o.id);
    await api.huven(t.detalj); for (const h of links(nod('vy').innerHTML)) syns['huven:' + o.id].add(h);
  }
  assert(syns['huven:projekt'].has('#projekt/' + P + '/teknik'), 'Projektens teknik leder till projektets tekniska sida');
  assert.equal(api.parse('#under-huven/finns-inte').detalj, undefined, 'ett okänt område visar hela listan');
  // Vägen tillbaka.
  assert.equal(api.tillbaka(api.rutt.idag), ''); assert.equal(api.tillbaka(api.rutt['zeus-nu']), ''); assert.equal(api.tillbaka(api.rutt['under-huven']), '');
  assert.deepEqual(links(api.tillbaka(api.rutt.zeus)), ['#under-huven']);
  assert.deepEqual(links(api.tillbaka(api.rutt['bygge-moln'])), ['#under-huven', '#under-huven/bygge']);
  // Sökningen: områden, funktioner och inställningar. Ingen träff säger det.
  assert(api.uhLista('nyckel').includes('Modeller och nycklar') && !api.uhLista('nyckel').includes('>Arkiv<'), 'nyckel hittar Modeller och nycklar');
  assert(api.uhLista('nyckelrotation').includes('>Inställningar<') && /Nyckelrotation/.test(api.uhLista('nyckelrotation')), 'en inställning hittas med sitt namn');
  assert(api.uhLista('TAK').includes('>Kostnader<'), 'versaler spelar ingen roll');
  assert(api.uhLista('zzzz').includes('Ingen träff. Prova ett annat ord') && !api.uhLista('<b>x').includes('<b>x'), 'ingen träff sägs');
  api.valj(null); api.satRutt(api.rutt.projekt); await api.projekt();
  for (const h of links(nod('vy').innerHTML)) syns.projekt.add(h);
  assert.deepEqual(links(api.tillbaka(api.rutt.projektsida)), ['#projekt']); assert.deepEqual(links(api.tillbaka(api.rutt.ideer)), ['#projekt']);
  api.valj(pid); api.meny(api.rutt.projektsida);
  assert(!nod('sekunderMeny').innerHTML.includes('projekt-flik'), 'projektsidan är en sida utan flikar');
  api.meny(api.rutt['projekt/teknik']);
  const flikar = nod('sekunderMeny').innerHTML;
  assert.deepEqual([...flikar.matchAll(/class="niva-projekt projekt-flik"[^>]*>([^<]+)</g)].map((m) => m[1]), ['Översikt', 'Teknik'], 'ett projekt har flikarna Översikt och Teknik');
  for (const h of links(flikar)) syns['projekt:oversikt'].add(h);
  api.meny(api.rutt['projekt/styrning']);
  assert(/projekt-flik" href="#projekt\/[^"]+\/teknik" aria-current="true">Teknik</.test(nod('sekunderMeny').innerHTML), 'en cellvy markerar fliken Teknik');
  for (const h of links(nod('sekunderMeny').innerHTML)) syns['projekt:teknik'].add(h);
  api.satRutt(api.rutt['projekt/teknik']); await api.projektTeknik(pid);
  for (const h of links(nod('vy').innerHTML)) syns['projekt:teknik'].add(h);
  const saknas = [];
  for (const r of api.RUTTER) {
    const href = api.href(r, pid), dar = api.NAS[r.id], gomd = api.GOMDA[r.id];
    // Gömda vyer (Tobias 2026-12-24): ingen länk leder dit, den gamla adressen öppnar den nya platsen och #gammal/ den gamla.
    assert.equal(dar === 'gomd', !!gomd, r.id + ' är gömd i både IDAG_NAS och GOMDA');
    if (gomd) {
      assert.equal(api.parse(href).rutt.id, gomd[0], r.id + ' leder till sin nya plats');
      assert.equal(api.parse('#gammal/' + r.id).rutt.id, r.id, r.id + ' går att öppna i två veckor');
      assert(api.tillbaka(r).includes('href="#' + gomd[0] + '"'), r.id + ' visar var innehållet finns nu');
      for (const [plats, m] of Object.entries(syns)) assert(!m.has(href), r.id + ' länkas inte från ' + plats);
      continue;
    }
    const omr = dar.startsWith('projekt:') ? dar : dar;
    const mangd = omr === 'projekt:oversikt' ? syns['projekt:oversikt'] : syns[omr];
    if (!mangd || !mangd.has(href)) saknas.push(r.id + ' (' + dar + ', ' + href + ')');
    assert.equal(api.parse(href).rutt.id, r.id, 'adressen leder till samma vy: ' + r.id);
  }
  assert.deepEqual(saknas, [], 'varje rutt nås där listan säger');

  // 4. Vakter, Bygge och moln och Granskning och PR: talen ur källan, utan "Behöver dig i".
  const o420 = ['vakter', 'bygge-moln', 'granskning-pr'].map((id) => api.ofKropp(id, api.ofMeta(id), { ko: null, handelser: [], celler: [], agarlage: api.AL.data, fel: [] })).join('');
  assert(nbsp(o420).includes('Öppna ärenden 53') && nbsp(o420).includes('I dag 4') && nbsp(o420).includes('Röd 1'), 'talen ur källan');
  for (const id of ['vakter', 'bygge-moln', 'granskning-pr', 'ekonomi', 'ideer', 'portfolj']) {
    const k = api.ofKropp(id, api.ofMeta(id), { ko: [{ kalla: 'budget', niva: 'projekt', id: P, rubrik: 'Ett beslut i kön' }], handelser: [], celler: [], agarlage: api.AL.data, fel: [] });
    assert(!k.includes('Behöver dig i') && !k.includes('Ett beslut i kön'), id + ': "Behöver dig i" är borttagen');
  }

  // 5. Okänd källa: Idag säger "okänt", aldrig 0.
  const o = setup({ ...bas(), agarlage: null, agarlageFel: { message: 'permission denied' } });
  await o.api.lasAgarlage({ tvinga: true });
  o.api.satRutt(o.api.rutt.idag); await o.api.idag();
  const oi = nbsp(o.nod('vy').innerHTML);
  assert.equal(o.nod('vyRubrik').textContent, 'Okänt antal beslut väntar på dig');
  assert(oi.includes('okänt, inte noll') && oi.includes('Projektens läge är okänt') && oi.includes('felen är okända'), 'okänd källa ger okänt');
  assert(/<div class="idag-belopp"><span>okänt<\/span>/.test(oi) && !oi.includes('0 kr') && !oi.includes('Inga kända fel') && !oi.includes('Inget väntar'), 'aldrig 0 eller tomt när källan är okänd');

  // 6. Reserven (420 inte i drift): antalet märks "räknat i sidan, 420 inte i drift".
  const r = setup({ ...bas(), agarlage: null, agarlageFel: { code: 'PGRST202', message: 'Could not find the function' }, felkoCount: 90 });
  await r.api.lasAgarlage({ tvinga: true });
  r.api.satRutt(r.api.rutt.idag); await r.api.idag();
  assert(nbsp(r.nod('vy').innerHTML).includes('Antalet är räknat i sidan, 420 inte i drift.'), 'reserven märker antalet på Idag');
  klart = true;
  console.log('test-v3-fas23: ok (tre menyval, Under huven i nio områden, ' + api.RUTTER.length + ' rutter nås, projektets flikar Översikt och Teknik)');
})().catch((e) => { console.error(e); process.exit(1); });
let klart = false;
process.on('exit', () => { if (!klart) { console.error('test-v3-fas23: FEL, provet blev inte klart'); process.exitCode = 1; } });
