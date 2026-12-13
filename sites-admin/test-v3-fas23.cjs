// Fas 2+3 (Tobias 2026-12-07, "starta fas 2+3"; uppdraget "Förenkla och laga ägarvyn i sites-admin"): en startsida i
// tre delar (Beslut, Projekt, Hälsa), en meny med exakt fyra val (Idag, Projekt, Ekonomi, Teknik), ett projekt med
// flikarna Översikt och Teknik, Vakter, Bygge och moln och Granskning och PR ihopslagna under Teknik, ingen
// "Behöver dig i X", och "ta inte bort någon funktion eller data, bara synligheten": varje tidigare rutt nås fortfarande
// (IDAG_NAS i 66-idag.js, prövad mot den ritade menyn, Teknik och projektets Teknik). Talen är källans (zeus_agarlage).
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
  vm.runInContext(kod + `;this.api={RUTTER,NAS:IDAG_NAS,href:ruttHref,valj:p=>{valtProjekt=p;},idag:vyIdag,teknik:vyTeknik,projektTeknik:vyProjektTeknik,ofKropp,ofMeta:ofOmradeMeta,parse:tolkaHash,meny:ritaMeny,rutt:RUTT,omrade:menyOmrade,vantar:vyVantar,menyAntal:vantarAntalHtml,satBeslut:satBeslutAntal,drift:vyZeusDrift,karta:vyKarta,
    cockpit:vyCockpit,idag:vyIdag,ckData:()=>ckData,fkHem:fkHemSammanfattning,omradeKort:(id,bas)=>ofKortFor(id,ofOmradeMeta(id),bas),omradeMatt:(id,bas)=>ofMattFor(id,ofOmradeMeta(id),bas),
    lasAgarlage,AL,cellBudgetText,prStegText,satRutt:r=>{aktuellRutt=r;},lugnSedan,lugnModeller,lugnKortLista,lugnHalsa};`, ctx);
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

  // 1. Roten öppnar Idag. Lugn startsida (Tobias 2026-12-13): fyra delar, Att göra, Just nu, Projekt och Zeus.
  assert.equal(api.parse('').rutt.id, 'idag');
  api.satRutt(api.rutt.idag); await api.idag();
  const idag = nbsp(nod('vy').innerHTML);
  const delar = [...idag.matchAll(/<section class="kort idag-del[^"]*" id="(\w+)"[^>]*><h2[^>]*>([^<]+)<\/h2>/g)].map((m) => m[2]);
  assert.deepEqual(delar, ['Att göra', 'Just nu', 'Projekt', 'Zeus'], 'startsidan har exakt fyra delar: ' + delar);
  assert.equal((idag.match(/<section /g) || []).length - (idag.match(/<section class="kort idag-del/g) || []).length, 0, 'inga andra delar på startsidan');
  assert(idag.includes('<span class="num">5</span> beslut väntar på dig'), 'Beslut: källans antal');
  assert(idag.includes('href="#projektsida/' + P + '"') && idag.includes('Station 5 av 5 · Mål · Fas Validering (1)') && idag.includes('Motsägelse i data'), 'Projekt: station, fas och motsägelse ur källan');
  assert(idag.includes('<b>Felkön</b> <span class="num">90</span>') && idag.includes('vilar eller okänd puls') && !/1 jan/.test(idag), 'Hälsa: felkön och pulsen ur källan');
  assert(idag.includes('väntar på dig: 2'), 'Projekt: projektets antal väntande ur källan (2)');
  assert(/<b>Röda regler i hälsan<\/b> <span class="num">1<\/span> av 1: Nattpasset är rött|<b>Röda regler i hälsan<\/b> <span class="num">1<\/span> av 1/.test(idag), 'Hälsa: röda regler ur källan (1)');
  assert(!idag.includes('Behöver dig i'), 'ingen "Behöver dig i" på startsidan');

  // 1b. Lugn startsida: modellernas puls och senast aktiv, grupperade drift-ja och hälsans mening (rena funktioner).
  const NU = Date.parse('2026-12-13T17:00:00Z');
  const m = api.lugnModeller([
    { provider: 'anthropic', model: 'claude-x', status: 'klar', created_at: '2026-12-13T16:59:00Z' },
    { provider: 'anthropic', model: 'claude-x', status: 'klar', created_at: '2026-12-12T10:00:00Z' },
    { provider: 'openai', model: 'gpt-x', status: 'reserverad', created_at: '2026-12-13T16:45:00Z' },
    { provider: 'deepseek', model: 'ds', status: 'klar', created_at: '2026-12-13T16:30:00Z' },
    { provider: 'mistral', model: 'm', status: 'reserverad', created_at: '2026-12-12T16:30:00Z' },
  ], NU);
  assert.deepEqual(m.map((x) => [x.namn, x.aktiv]), [['Claude', true], ['OpenAI', true], ['DeepSeek', false], ['Mistral', false]], 'aktiv: klar inom 3 min eller reserverad inom 30 min');
  assert.equal(m[0].dygn, 1, 'anrop senaste dygnet räknas per modell');
  assert.equal(api.lugnSedan(NU - 30 * 60000, NU), 'för 30 min sedan');
  assert.equal(api.lugnSedan(NU - 20000, NU), 'nyss');
  assert.equal(api.lugnSedan(NaN, NU), 'okänt när');
  const kort = api.lugnKortLista({ beslut: [
    { id: 'drift-383', kalla: 'Drift-ja', rubrik: 'Migration 383 väntar på ditt ja', lankar: [] },
    { id: 'drift-391', kalla: 'Drift-ja', rubrik: 'Migration 391 väntar på ditt ja', lankar: [] },
    { id: 'ko-1', kalla: 'Beslut', rubrik: 'Godkänn planen', lankar: [] },
    { id: 'ko-2', kalla: 'Beslut', rubrik: 'Osäker', osaker: true, lankar: [] },
  ] });
  assert.deepEqual(kort.map((k) => k.rubrik), ['Godkänn planen', '2 tekniska ändringar i databasen väntar på ditt ja'], 'drift-ja blir ett kort, osäkra visas inte');
  const grupp = kort.find((k) => k.id === 'drift-grupp');
  assert(grupp && grupp.ja === null && grupp.nej === null && !/383/.test(grupp.gor), 'gruppkortet ärver inte första migrationens ja/nej eller gör-text');
  assert.equal(api.lugnKortLista({ beslut: [null, { id: 'x', kalla: 'Beslut', rubrik: 'A' }] }).length, 1, 'null-rader hoppas över');
  assert.equal(api.lugnModeller([null, { provider: 'openai', status: 'ok', created_at: new Date(NU - 1000).toISOString() }], NU).length, 1, 'null-rader i loggen hoppas över');
  assert.equal(api.lugnHalsa(null).lage, 'okand', 'okänd källa är aldrig "mår bra"');
  assert.equal(api.lugnHalsa({ halsa: { regler: [{ lage: 'gron' }] }, drift: { delar: [{ del: 'worker', lage: 'ok' }] } }).lage, 'ok');
  assert.equal(api.lugnHalsa({ halsa: { regler: [{ lage: 'rott', rubrik: 'Nattpasset' }] }, drift: { delar: [{ del: 'worker', lage: 'ok' }] } }).lage, 'tillsyn');
  assert.equal(api.lugnHalsa({ halsa: { regler: [] }, drift: { delar: [] } }).lage, 'okand', 'ingen driftdel är okänt, inte "mår bra"');
  assert.equal(api.lugnHalsa({ halsa: { regler: [] }, drift: { delar: [{ del: 'worker', lage: 'ok' }], fel: 'tidsgräns' } }).lage, 'okand', 'driftens läsfel är okänt');
  assert.equal(api.lugnHalsa({ halsa: { regler: [] }, drift: { delar: [{ del: 'worker', lage: 'saknas' }] } }).lage, 'tillsyn', 'saknas är tillsyn');
  assert.equal(api.lugnHalsa({ halsa: { regler: [] }, drift: { delar: [{ del: 'commit', lage: 'inaktuell' }] } }).lage, 'tillsyn', 'inaktuell utan vilopuls är tillsyn');
  assert.equal(api.lugnHalsa({ halsa: { regler: [] }, drift: { delar: [{ del: 'worker', lage: 'inaktuell', puls: 'vilar_eller_okand' }] } }).lage, 'ok', 'en vilande del är inte tillsyn');
  assert(idag.includes('id="idagJustNu"') && idag.includes('lugnKort'), 'Just nu och frågekortet ritas');

  // 2. Menyn har exakt tre val (Idag, Projekt, Zeus), och varje rutt hör till ett av dem. Ekonomi ligger under Zeus.
  api.meny(api.rutt.idag);
  const meny = nod('meny').innerHTML;
  const primar = links(meny.slice(meny.indexOf('class="meny-primar"')));
  assert.deepEqual(primar, ['#idag', '#portfolj', '#teknik'], 'menyn har exakt tre val: ' + primar);
  assert.deepEqual([...meny.matchAll(/<span>([^<]+)<\/span>/g)].map((m) => m[1]), ['Idag', 'Projekt', 'Zeus']);
  assert(meny.includes('id="vantarAntal"'), 'Idag bär antalet beslut');
  for (const r of api.RUTTER) assert(['idag', 'portfolj', 'teknik'].includes(api.omrade(r)), r.id + ' hör till ett av de tre valen');

  // 3. Varje tidigare rutt och funktion nås: listan IDAG_NAS täcker alla rutter, och varje påstående prövas mot det som ritas.
  const pid = P;
  assert.deepEqual(Object.keys(api.NAS).sort(), api.RUTTER.map((r) => r.id).sort(), 'IDAG_NAS listar exakt alla rutter');
  api.satRutt(api.rutt.teknik); await api.teknik();
  const teknik = nod('vy').innerHTML;
  const syns = { meny: new Set(primar), 'undermeny:idag': new Set(), 'undermeny:teknik': new Set(), portfolj: new Set(), 'projekt:oversikt': new Set(), 'projekt:teknik': new Set() };
  for (const [omr, rutt] of [['undermeny:idag', 'vantar'], ['undermeny:teknik', 'zeus']]) { api.meny(api.rutt[rutt]); for (const h of links(nod('sekunderMeny').innerHTML)) syns[omr].add(h); }
  for (const h of links(teknik)) syns['undermeny:teknik'].add(h);
  api.valj(null); api.meny(api.rutt.portfolj); for (const h of links(nod('sekunderMeny').innerHTML)) syns.portfolj.add(h);
  api.valj(pid); api.meny(api.rutt.projektsida);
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
    const href = api.href(r, pid), dar = api.NAS[r.id];
    const omr = dar.startsWith('projekt:') ? dar : dar;
    const mangd = omr === 'projekt:oversikt' ? syns['projekt:oversikt'] : syns[omr];
    if (!mangd || !mangd.has(href)) saknas.push(r.id + ' (' + dar + ', ' + href + ')');
    assert.equal(api.parse(href).rutt.id, r.id, 'adressen leder till samma vy: ' + r.id);
  }
  assert.deepEqual(saknas, [], 'varje rutt nås där listan säger');

  // 4. Teknik: Vakter, Bygge och moln och Granskning och PR på en sida, ur källan, utan "Behöver dig i".
  const tdelar = [...teknik.matchAll(/<section class="teknik-del" data-teknik="([^"]+)"><h2>([^<]+)<\/h2>/g)].map((m) => m[2]);
  assert.deepEqual(tdelar, ['Vakter', 'Bygge och moln', 'Granskning och PR'], 'Teknik slår ihop de tre områdena: ' + tdelar);
  assert(nbsp(teknik).includes('Öppna ärenden 53') && nbsp(teknik).includes('I dag 4') && nbsp(teknik).includes('Röd 1'), 'Teknikens tal ur källan');
  assert(!teknik.includes('Behöver dig i'), 'ingen "Behöver dig i" under Teknik');
  for (const id of ['vakter', 'bygge-moln', 'granskning-pr', 'ekonomi', 'ideer', 'portfolj']) {
    const k = api.ofKropp(id, api.ofMeta(id), { ko: [{ kalla: 'budget', niva: 'projekt', id: P, rubrik: 'Ett beslut i kön' }], handelser: [], celler: [], agarlage: api.AL.data, fel: [] });
    assert(!k.includes('Behöver dig i') && !k.includes('Ett beslut i kön'), id + ': "Behöver dig i" är borttagen');
  }

  // 5. Okänd källa: Idag säger "okänt", aldrig 0.
  const o = setup({ ...bas(), agarlage: null, agarlageFel: { message: 'permission denied' } });
  await o.api.lasAgarlage({ tvinga: true });
  o.api.satRutt(o.api.rutt.idag); await o.api.idag();
  const oi = nbsp(o.nod('vy').innerHTML);
  assert(oi.includes('<span class="num">okänt</span> beslut väntar på dig') && oi.includes('<b>Felkön</b> <span class="num">okänt</span>') && oi.includes('Projektens läge är okänt'), 'okänd källa ger okänt');
  assert(!oi.includes('Inget väntar på dig'), 'okänd källa: aldrig "Inget väntar på dig"');
  assert(!/<span class="num">0<\/span>/.test(oi), 'aldrig 0 när källan är okänd');
  const kostnad = /<li class="idag-kostnad">([\s\S]*?)<\/li>/.exec(oi);
  assert(kostnad && kostnad[1].includes('okänt förbrukat') && kostnad[1].includes('Totaltak för hela Zeus okänt'), 'okänd källa: kostnaden är "okänt förbrukat", aldrig 0: ' + (kostnad && kostnad[1]));

  // 6. Reserven (420 inte i drift): felkön är count och märks "räknat i sidan, 420 inte i drift".
  const r = setup({ ...bas(), agarlage: null, agarlageFel: { code: 'PGRST202', message: 'Could not find the function' }, felkoCount: 90 });
  await r.api.lasAgarlage({ tvinga: true });
  r.api.satRutt(r.api.rutt.idag); await r.api.idag();
  const ri = nbsp(r.nod('vy').innerHTML);
  assert(/<b>Felkön<\/b> <span class="num">90<\/span> uppdrag · <span class="dampad">räknat i sidan, 420 inte i drift<\/span>/.test(ri), 'reserven märker felkön på Idag');
  klart = true;
  console.log('test-v3-fas23: ok (Idag i fyra delar, tre menyval, ' + api.RUTTER.length + ' rutter nås, Teknik slår ihop tre områden, projektets flikar Översikt och Teknik)');
})().catch((e) => { console.error(e); process.exit(1); });
let klart = false;
process.on('exit', () => { if (!klart) { console.error('test-v3-fas23: FEL, provet blev inte klart'); process.exitCode = 1; } });
