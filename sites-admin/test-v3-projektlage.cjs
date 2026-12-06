// Kommandobryggan v3: projektens läge (308, projektresan etapp 1b). zeus_projektens_lage() är den enda källan
// för station, nästa steg, vem som agerar och det som väntar på ägaren. Samma projekt ska därför visa samma
// station och samma "väntar på dig" i Arbetsrum, Portfölj, Cockpit och Zeus just nu, även när board_projects
// säger något annat. Ett läsfel (308 inte i drift) ger "okänt", aldrig noll eller "inget väntar". Motsägelserna
// i data står som röda rader. Hemmets projektlista säger "Behöver dig" bara när läget är vantar_dig, aldrig för
// pulsens "vantar" (som betyder att projektet vilar). Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const min = (m) => new Date(Date.now() - m * 60000).toISOString();
const T = min(60);
const P = U(1), Q = U(2), BESLUT = U(70), ARENDE = U(71);
const lageRad = (id, namn, extra = {}) => ({ project_id: id, projekt: namn, station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Bygger del 2 av 3: Kassa', varfor: '1 av 3 delar är klara.', sedan: T, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [], ...extra });
// P: board_projects säger fas Bygge, inget väntar och ett eget nästa steg. Läget säger byggplan, väntar på dig.
const LAGE_P = lageRad(P, 'Alfa', { station: 'byggplan', lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på: Godkänn byggplanen', varfor: 'Stationen: Zeus tar fram ett förslag till byggplan.',
  vantar_pa_dig: [{ kalla: 'agarbeslut', id: BESLUT, rubrik: 'Godkänn byggplanen', skapad_at: T }, { kalla: 'arende', id: ARENDE, rubrik: 'Repot kan inte läsas', skapad_at: T }], antal_vantar: 2,
  motsagelser: ['Fasen är Bygge, men projektet har ingen godkänd byggplan.', 'Projektet är markerat som att inget väntar på dig, men 2 saker väntar.'] });
// Q: pulsen säger "vantar" (vilar), men inget väntar på ägaren.
const LAGE_Q = lageRad(Q, 'Beta', { station: 'mal', nasta_steg: 'Zeus tar fram nästa byggplan mot målet', varfor: '3 av 10 betalda köp' });
const pr = (id, namn, fas) => ({ project_id: id, namn, status: 'aktiv', fas, arbetsyta: 'projekt', startad: '2026-10-01T00:00:00+00:00', dagar_sedan_start: 34, betalningar: 0, registreringar: 0, svar: 0, bevis_uppfyllt: false, bevis_forfallet: false, kop_sek: 10, kop_utan_bevis_max_sek: null, intakt_verifierad_sek: 0, intakt_forra_manaden_sek: 0, stoppkriterier: [] });
const puls = (id, lage) => ({ project_id: id, projekt: 'x', lage, rubrik: 'Rubrik ' + lage, del_nr: null, titel: null, delar: 3, klara: 1, sedan: null, kostnad_sek: null, vantande_beslut: 0, orsak: null, senaste: [] });
const bas = () => ({
  board_projects: [
    { id: P, name: 'Alfa', status: 'aktiv', phase: 'Bygge', phase_since: T, waiting_on_owner: false, next_action: 'Gammalt nästa steg ur board_projects', created_at: T },
    { id: Q, name: 'Beta', status: 'aktiv', phase: 'Intäkt', phase_since: T, waiting_on_owner: true, next_action: 'Skriv till kunder', created_at: T },
  ],
  zeus_projekt_status: [pr(P, 'Alfa', 'Bygge'), pr(Q, 'Beta', 'Intäkt')],
  zeus_cell_ekonomi: [{ niva: 'projekt', project_id: P, namn: 'Alfa', budget_sek: 500, forbrukat_manad_sek: 120, github_manad_sek: 0, forbrukat_totalt_sek: 125, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -125, manad_start: T },
    { niva: 'projekt', project_id: Q, namn: 'Beta', budget_sek: 300, forbrukat_manad_sek: 20, github_manad_sek: 0, forbrukat_totalt_sek: 25, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -25, manad_start: T },
    { niva: 'totalt', project_id: null, namn: 'Hela Zeus', budget_sek: 2500, forbrukat_manad_sek: 140, github_manad_sek: 0, forbrukat_totalt_sek: 150, intakt_verifierad_sek: 0, intakt_antagen_sek: 0, netto_sek: -150, manad_start: T }],
  // Beslutskön innehåller samma beslut som läget; Q har inget i kön trots waiting_on_owner.
  zeus_beslutsko: [{ kalla: 'agarbeslut', id: BESLUT, niva: 'projekt', project_id: P, projekt: 'Alfa', rubrik: 'Godkänn byggplanen', beskrivning: null, prioritet: 'hog', forfaller_at: null, belopp_sek: null, skapad_at: T, svar: 'zeus_agarbeslut_svara' }],
  zeus_audit: [],
  puls: [puls(P, 'vantar'), puls(Q, 'vantar')],
  lage: [LAGE_P, LAGE_Q],
});

function setup(data) {
  const noder = new Map(), rpc = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {}, contains: () => false }, setAttribute() {}, removeAttribute() {} }); return noder.get(id); };
  // En tillåtande låtsasklient: eq, in och or filtrerar; övriga filter släpps igenom.
  const fraga = (t) => {
    const f = []; let lim = Infinity;
    const k = {
      select() { return k; }, order() { return k; }, limit(n) { lim = n; return k; }, range(a, b) { lim = b - a + 1; return k; },
      eq(c, v) { f.push((r) => r[c] === v); return k; }, in(c, v) { f.push((r) => v.includes(r[c])); return k; },
      or(s) { f.push((r) => s.split(/,(?![^(]*\))/).some((del) => { const m = /^(\w+)\.(eq|in)\.\(?([^)]*)\)?$/.exec(del); return m && (m[2] === 'eq' ? r[m[1]] === m[3] : m[3].split(',').includes(r[m[1]])); })); return k; },
      neq() { return k; }, not() { return k; }, gte() { return k; }, lt() { return k; }, is() { return k; }, maybeSingle: async () => ({ data: null, error: null }),
      then(ok, nej) { const rows = (data[t] || []).filter((r) => f.every((fn) => fn(r))).slice(0, lim); return Promise.resolve({ data: rows, error: null, count: rows.length }).then(ok, nej); },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n) => {
      rpc.push(n);
      if (n === 'zeus_projekt_puls') return { data: data.puls, error: null };
      // Utan data.lage är 308 inte i drift: funktionen saknas.
      if (n === 'zeus_projektens_lage') return data.lage ? { data: data.lage, error: null } : { data: null, error: { code: 'PGRST202', message: 'Could not find the function public.zeus_projektens_lage' } };
      return { data: null, error: { message: 'okänt anrop' } };
    },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' },
    setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: () => false, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => U(99) }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyArbetsrum=vyArbetsrum;this.vyPortfolj=vyPortfolj;this.vyCockpit=vyCockpit;this.vyKarta=vyKarta;this.vyByggkarta=vyByggkarta;this.oppna=kartaOppnaKort;this.flik=arbValjFlik;'
    + 'this.satt=(f)=>{ckFlik=f;ckLive.sig="";};this.ckData=()=>ckData;this.fkHem=fkHemSammanfattning;this.ckProjektModell=ckProjektModell;this.rutt=(id)=>{aktuellRutt=id?{id}:null;};', ctx);
  return { ctx, nod, rpc, h: () => nbsp(nod('vy').innerHTML), panel: () => nbsp(nod('kartaPanel').innerHTML) };
}
const sektion = (h, id) => { const i = h.indexOf('id="' + id + '"'); assert(i >= 0, 'sektionen ' + id); return h.slice(i, h.indexOf('</section>', i)); };
const radAv = (h, id) => { const i = h.indexOf('data-pf-projekt="' + id + '"'); assert(i >= 0, 'raden ' + id); return h.slice(i, h.indexOf('</tr>', i)); };
const kortAv = (h, id) => { const i = h.indexOf('data-ck-k="kort:prj:' + id + '"'); assert(i >= 0, 'kortet ' + id); return h.slice(i, h.indexOf('data-ck-lista="mini:prj:' + id + '"', i)); };
const fkRad = (h, namn) => { const r = h.split('class="fk-projektrad"').slice(1).map((x) => x.slice(0, x.indexOf('</a>'))).find((x) => x.includes('<b>' + namn + '</b>')); assert(r, 'hemraden ' + namn); return r; };

(async () => {
  // ---- (a) samma station och samma "väntar på dig" i Arbetsrum, Portfölj, Cockpit och Zeus just nu ----
  let s = setup(bas());
  await s.ctx.vyArbetsrum(P);
  const arb = s.h(), huvud = sektion(arb, 'arbHuvud'), plan = sektion(arb, 'arbOmraden');
  assert(huvud.includes('Station 3 av 5 · Byggplan') && plan.includes('Station 3 av 5 · Byggplan'), 'Arbetsrum: station ur läget');
  assert(!/<b>[^<]*Bygge[^<]*<\/b>/.test(arb) && !arb.includes('Fas: ') && !arb.includes('Gammalt nästa steg'), 'Arbetsrum: inte board_projects.phase eller next_action');
  assert(plan.includes('Väntar på dig · 2') && plan.includes('Godkänn byggplanen') && plan.includes('Repot kan inte läsas') && /Plan <small>2 väntar på dig<\/small>/.test(plan), 'Arbetsrum: väntar på dig och flikens tal ur läget');
  assert(plan.includes('href="#beslut">Svara i beslutskön') && plan.includes('href="#cockpit">Öppna åtgärdslistan'), 'beslut leder till beslutskön, ärenden till åtgärdslistan');
  assert(huvud.includes('<b>Nästa steg:</b> Svara på: Godkänn byggplanen') && huvud.includes('Varför: Stationen: Zeus tar fram') && huvud.includes('<dt>Vem</dt><dd>Du <span class="chip hog">Behöver dig</span></dd>'), 'Arbetsrum: nästa steg, varför och vem');

  s = setup(bas());
  await s.ctx.vyPortfolj();
  const pf = s.h(), pfP = radAv(pf, P), pfQ = radAv(pf, Q);
  assert(pfP.includes('data-pf-station="byggplan"><b>Byggplan</b>') && pfQ.includes('data-pf-station="mal"><b>Mål</b>'), 'Portfölj: samma station');
  assert(pfP.includes('data-halsa="behover-dig">Väntar på dig<') && pfP.includes('Svara på: Godkänn byggplanen') && pfP.includes('pf-nasta du'), 'Portfölj: läget och nästa steg');
  assert(pf.includes('Projektsteg som väntar på dig · 2') && pf.includes('<b>Alfa:</b></a> Godkänn byggplanen') && pf.includes('<b>Alfa:</b></a> Repot kan inte läsas'), 'Portfölj: samma två saker väntar');
  assert(!pf.includes('<b>Beta:</b></a>') && pfQ.includes('data-halsa="pagar">Zeus arbetar<') && !pfQ.includes('pf-nasta du'), 'Portfölj: waiting_on_owner utan beslut är inte "väntar på dig"');
  assert(pf.includes('faschip analys">Byggplan<'), 'Portföljens projektrad visar stationen');

  s = setup(bas()); s.ctx.satt('projekt');
  await s.ctx.vyCockpit();
  const ck = s.h(), ckP = kortAv(ck, P), ckQ = kortAv(ck, Q);
  assert(ckP.includes('data-ck-lage="vantar_dig">Station 3 av 5 · Byggplan · <b>Väntar på dig</b> · 2 saker väntar på dig'), 'Cockpit: samma station och samma antal');
  assert(ckQ.includes('Station 5 av 5 · Mål · <b>Zeus arbetar</b>') && !ckQ.includes('väntar på dig'), 'Cockpit: inget väntar för Beta');
  const modell = s.ctx.ckProjektModell(s.ctx.ckData()).projekt;
  assert.strictEqual(modell.find((q) => q.p.project_id === P).behov, true, 'Cockpit: behov ur läget');
  assert.strictEqual(modell.find((q) => q.p.project_id === Q).behov, false, 'Cockpit: inget behov för Beta trots waiting_on_owner');
  assert(ck.includes('BEHÖVER DIG'), 'Cockpitkartan: Alfa behöver dig');

  s = setup(bas()); await s.ctx.vyKarta(); s.ctx.oppna('cell:' + P);
  const kp = s.panel();
  assert(kp.includes('data-karta-lage="vantar"') && kp.includes('2 saker i cellen väntar på dig: Godkänn byggplanen; Repot kan inte läsas.') && kp.includes('Svara i beslutskön (1 väntar)') && kp.includes('Öppna åtgärdslistan (1 ärende)'), 'Zeus just nu: samma två saker väntar');
  // Codex på #815: åtgärderna per källa. Ärendet leder till Cockpitens åtgärdslista, beslutet till beslutskön.
  assert(kp.includes('href="#cockpit">Öppna åtgärdslistan (1 ärende) →') && kp.includes('href="#beslut">Svara i beslutskön (1 väntar) →'), 'ärendet leder till #cockpit, beslutet till #beslut');
  {
    // Bara ett ärende: ingen länk till beslutskön, och sidans ruta "Väntar på dig" visar ärendet fast kön är tom.
    const d = bas(); d.zeus_beslutsko = [];
    d.lage = [{ ...LAGE_P, vantar_pa_dig: [LAGE_P.vantar_pa_dig[1]], antal_vantar: 1 }, LAGE_Q];
    const t = setup(d); await t.ctx.vyKarta(); const sida = t.h(); t.ctx.oppna('cell:' + P); const cp = t.panel();
    assert(cp.includes('Öppna åtgärdslistan (1 ärende)') && !cp.includes('Svara i beslutskön'), 'bara ärende: ingen beslutsköslänk');
    assert(!sida.includes('Inget väntar på dig just nu') && sida.includes('Repot kan inte läsas') && sida.includes('Ärende'), 'sidans ruta visar ärendet ur läget');
  }
  s.ctx.oppna('cell:' + Q);
  assert(s.panel().includes('data-karta-lage="ok"') && s.panel().includes('inget väntar på dig'), 'Zeus just nu: inget väntar för Beta');

  // ---- (b) ett läsfel ger "okänt", aldrig noll eller "inget väntar" ----
  for (const [namn, d] of [['308 saknas', (() => { const x = bas(); delete x.lage; return x; })()], ['fel form', (() => { const x = bas(); x.lage = [{ ...LAGE_P, antal_vantar: '2' }, LAGE_Q]; return x; })()],
    // Codex på #815: rätt typer men antal_vantar säger emot vantar_pa_dig (i SQL alltid längden). Hela läsningen är okänd,
    // också Beta, vars rad i sig är riktig.
    ['fel antal', (() => { const x = bas(); x.lage = [{ ...LAGE_P, antal_vantar: 1 }, LAGE_Q]; return x; })()],
    ['fel antal, tom lista', (() => { const x = bas(); x.lage = [LAGE_P, { ...LAGE_Q, antal_vantar: 1 }]; return x; })()]]) {
    s = setup(d); await s.ctx.vyArbetsrum(P);
    let h = s.h();
    assert(sektion(h, 'arbHuvud').includes('Läget är okänt (308 är inte i drift eller kunde inte läsas)') && /Plan <small>läget okänt<\/small>/.test(h), namn + ': Arbetsrum säger okänt');
    assert(!/Inget[^<]*väntar på dig/.test(h) && !h.includes('Väntar på dig · 0') && !h.includes('0 väntar'), namn + ': Arbetsrum säger aldrig att inget väntar');
    s = setup(d); await s.ctx.vyPortfolj(); h = s.h();
    assert(h.includes('Projektsteg som väntar på dig · okänt') && !h.includes('Projektsteg som väntar på dig · 0') && radAv(h, P).includes('data-halsa="okand">Okänt<') && radAv(h, P).includes('Station okänd'), namn + ': Portföljen säger okänt');
    s = setup(d); s.ctx.satt('projekt'); await s.ctx.vyCockpit(); h = s.h();
    assert(kortAv(h, P).includes('data-ck-lage="okand">Läget är okänt (308') && s.ctx.ckProjektModell(s.ctx.ckData()).projekt.every((q) => q.behov === null), namn + ': Cockpit säger okänt');
    assert(h.includes('LÄGE OKÄNT') && !h.includes('BEHÖVER DIG'), namn + ': kartan säger läge okänt');
    assert(fkRad(h, 'Alfa').includes('Läget okänt') && !h.includes('fk-projektlage">Behöver dig'), namn + ': hemlistan säger okänt');
    s = setup(d); await s.ctx.vyKarta(); s.ctx.oppna('cell:' + Q);
    assert(s.panel().includes('data-karta-lage="okand"') && !s.panel().includes('inget väntar på dig'), namn + ': Zeus just nu säger okänt, aldrig grönt');
  }

  // ---- (e) vantar_dig utan poster är giltigt (308: "Sätt ett mätbart mål", 313: baslinjens Proceed eller Adjust) ----
  // Nästa steg är då det som väntar: ingen vy säger "inget väntar" eller "Väntar på dig · 0" (Codex på #815).
  for (const [station, nasta] of [['mal', 'Sätt ett mätbart mål för projektet'], ['baslinje', 'Svara Proceed eller Adjust på Zeus baslinje']]) {
    const d = () => { const x = bas(); x.zeus_beslutsko = [];
      x.lage = [lageRad(P, 'Alfa', { station, lage: 'vantar_dig', vem: 'tobias', nasta_steg: nasta, varfor: null }), LAGE_Q]; return x; };
    const aldrigInget = (h, var_) => { assert(!/Inget[^<]*väntar på dig/i.test(h) && !h.includes('Väntar på dig · 0') && !/\b0 (sak|saker)? ?väntar/.test(h), station + ': ' + var_ + ' säger aldrig att inget väntar'); };
    s = setup(d()); await s.ctx.vyArbetsrum(P);
    let h = s.h(); const pl = sektion(h, 'arbOmraden');
    assert(pl.includes('Väntar på dig · 1') && pl.includes('<span>' + nasta + '</span>') && /Plan <small>1 väntar på dig<\/small>/.test(pl), station + ': Arbetsrummets Plan visar nästa steg som det som väntar');
    assert(sektion(h, 'arbHuvud').includes('<b>Väntar på dig.</b> ' + nasta), station + ': Arbetsrummets huvud visar nästa steg');
    assert(!pl.includes('Svara i beslutskön'), station + ': inget i beslutskön att svara på');
    aldrigInget(h, 'Arbetsrum');
    s = setup(d()); await s.ctx.vyPortfolj(); h = s.h();
    assert(h.includes('Projektsteg som väntar på dig · 1') && h.includes('<b>Alfa:</b></a> ' + nasta + ' <a href="#projekt/' + P + '/arbetsrum">Öppna Arbetsrum'), station + ': Portföljen visar nästa steg som det som väntar');
    assert(radAv(h, P).includes('data-halsa="behover-dig">Väntar på dig<') && radAv(h, P).includes(nasta), station + ': Portföljens rad');
    aldrigInget(h, 'Portföljen');
    s = setup(d()); s.ctx.satt('projekt'); await s.ctx.vyCockpit(); h = s.h();
    assert(kortAv(h, P).includes('<b>Väntar på dig</b> · 1 sak väntar på dig'), station + ': Cockpitkortet räknar nästa steg');
    const lada = nbsp(s.ctx.ckLadaHtml(s.ctx.ckData(), 'prj:' + P));
    assert(lada.includes('Väntar på dig: <a href="#projekt/' + P + '/arbetsrum">' + nasta + '</a>'), station + ': Cockpitens låda visar nästa steg');
    assert.strictEqual(s.ctx.ckProjektModell(s.ctx.ckData()).projekt.find((q) => q.p.project_id === P).behov, true, station + ': Cockpit behov');
    assert(fkRad(nbsp(s.ctx.fkHem(s.ctx.ckData())), 'Alfa').includes('fk-projektlage">Behöver dig<'), station + ': hemlistan säger Behöver dig');
    aldrigInget(kortAv(h, P), 'Cockpit');
    s = setup(d()); await s.ctx.vyKarta();
    // Sidans ruta "Väntar på dig": beslutskön är tom, men nästa steg väntar (Codex på #815).
    assert(s.h().includes('<b>' + nasta) && !s.h().includes('Inget väntar på dig just nu'), station + ': sidans ruta visar nästa steg');
    s.ctx.oppna('cell:' + P); h = s.panel();
    assert(h.includes('data-karta-lage="vantar"') && h.includes('1 sak i cellen väntar på dig: ' + nasta + '.') && h.includes('Nästa steg i Arbetsrum') && !h.includes('Svara i beslutskön'), station + ': Zeus just nu visar nästa steg');
    aldrigInget(h, 'Zeus just nu');
  }

  // ---- (f) kantfall (Codex på #815): kön okänd, rad saknas, avvecklat, blandade källor ----
  const ruta = (h) => { const i = h.indexOf('<h2>Väntar på dig'); /* 420: rubriken har källans antal */ assert(i >= 0, 'rutan Väntar på dig'); return h.slice(i, h.indexOf('</ul></div>', i)); };
  {
    // Kön kan inte läsas: kön står som okänd, ärendet ur läget visas som ärende, och beslutet görs inte om till "Nästa steg".
    const d = bas(); d.zeus_beslutsko = [{ trasig: true }];
    const t = setup(d); await t.ctx.vyKarta(); const r = ruta(t.h());
    assert(r.includes('<b>Beslutskön</b>') && r.includes('chip fel">Okänt<'), 'kön okänd: rutan säger att kön är okänd');
    assert(r.includes('dampad">Ärende<') && r.includes('Repot kan inte läsas'), 'kön okänd: ärendet ur läget visas som ärende');
    assert(!r.includes('Godkänn byggplanen') && !r.includes('dampad">Nästa steg<') && !r.includes('Inget väntar på dig just nu'), 'kön okänd: beslutet visas inte som nästa steg, och rutan säger inte att inget väntar');
  }
  {
    // Blandade källor med läst kö som saknar beslutet (olika lästillfällen): beslutet står som beslut, till #beslut.
    const d = bas(); d.zeus_beslutsko = [];
    const t = setup(d); await t.ctx.vyKarta(); const r = ruta(t.h());
    assert(r.includes('dampad">Beslut<') && r.includes('Godkänn byggplanen') && r.includes('dampad">Ärende<'), 'blandade källor: beslut och ärende klassas efter källan');
    t.ctx.oppna('lage:' + P + ':' + BESLUT);
    assert(t.panel().includes('href="#beslut">Svara i beslutskön'), 'beslutet leder till beslutskön');
    t.ctx.oppna('lage:' + P + ':' + ARENDE);
    assert(t.panel().includes('href="#cockpit">Öppna åtgärdslistan'), 'ärendet leder till åtgärdslistan');
  }
  {
    // En cell (projekt som inte är avvecklat) saknar rad i ett läge som klarar schemat: rutan och Portföljen säger okänt.
    const d = bas(); d.zeus_beslutsko = []; d.lage = [lageRad(P, 'Alfa')];
    let t = setup(d); await t.ctx.vyKarta(); const r = ruta(t.h());
    assert(r.includes('<b>Projektens läge</b>') && !r.includes('Inget väntar på dig just nu'), 'rad saknas: rutan säger okänt');
    t.ctx.oppna('cell:' + Q); assert(t.panel().includes('data-karta-lage="okand"') && t.panel().includes('Projektet saknas i läget'), 'rad saknas: cellen säger okänt');
    t = setup(d); await t.ctx.vyPortfolj(); const h = t.h();
    assert(h.includes('Projektsteg som väntar på dig · okänt') && !h.includes('Projektsteg som väntar på dig · 0'), 'rad saknas: Portföljen säger okänt');
  }
  {
    // Avvecklat projekt (status dödad) saknas i 308 med avsikt: Cockpit med arkiverade och Arbetsrum säger avvecklat, inte okänt.
    const R = U(3), d = bas(); d.zeus_projekt_status = d.zeus_projekt_status.concat([{ ...pr(R, 'Gamma', 'Bygge'), status: 'dödad' }]);
    d.board_projects = d.board_projects.concat([{ id: R, name: 'Gamma', status: 'dödad', phase: 'Avvecklat', phase_since: T, waiting_on_owner: false, next_action: null, created_at: T }]);
    let t = setup(d); vm.runInContext('ckVisaArkiv=true', t.ctx); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    const q = t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === R);
    assert(q && q.arkiv === true && q.behov === false, 'avvecklat: inget behov och inget okänt läge');
    const lada = nbsp(t.ctx.ckLadaHtml(t.ctx.ckData(), 'prj:' + R));
    assert(lada.includes('data-ck-lage="avvecklat"') && !lada.includes('saknas i läget'), 'avvecklat: Cockpitens låda säger avvecklat');
    assert(!nbsp(t.h()).includes('Projektet saknas i läget'), 'avvecklat: inget kort säger att projektet saknas i läget');
    t = setup(d); await t.ctx.vyPortfolj(); assert(t.h().includes('Projektsteg som väntar på dig · 2'), 'avvecklat räknas inte som saknad rad i Portföljen');
    t = setup(d); await t.ctx.vyArbetsrum(R); const ah = t.h();
    assert(ah.includes('data-arb-lage="avvecklat"') && !ah.includes('saknas i läget') && !ah.includes('läget okänt'), 'avvecklat: Arbetsrum säger avvecklat');
  }

  // ---- (g) Qodo på #815: en regel för ägarbehovet (vantar_dig, eller blockerad hos tobias) i alla vyer ----
  {
    const SPARR = 'Häv nödstoppet så att Zeus kan bygga';
    const d = () => { const x = bas(); x.zeus_beslutsko = [];
      x.lage = [lageRad(P, 'Alfa', { station: 'bygg', lage: 'blockerad', vem: 'tobias', nasta_steg: SPARR, varfor: 'Nödstoppet är på.' }), LAGE_Q]; return x; };
    let t = setup(d()); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    const q = t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === P);
    assert.strictEqual(q.behov, true, 'ägarspärr: Cockpit behov');
    assert(t.h().includes('BEHÖVER DIG') && fkRad(nbsp(t.ctx.fkHem(t.ctx.ckData())), 'Alfa').includes('fk-projektlage">Behöver dig<'), 'ägarspärr: noden och hemlistan säger Behöver dig, aldrig vilande');
    t = setup(d()); await t.ctx.vyPortfolj(); let h = t.h();
    assert(radAv(h, P).includes('pf-nasta du') && radAv(h, P).includes('data-halsa="behover-dig"'), 'ägarspärr: Portföljen säger att du agerar');
    t = setup(d()); await t.ctx.vyArbetsrum(P); h = t.h();
    assert(sektion(h, 'arbHuvud').includes('<dt>Vem</dt><dd>Du <span class="chip hog">Behöver dig</span></dd>'), 'ägarspärr: Arbetsrummets Vem');
    assert(sektion(h, 'arbOmraden').includes('Väntar på dig · 1') && sektion(h, 'arbOmraden').includes(SPARR) && !/Inget[^<]*väntar på dig/.test(h), 'ägarspärr: Plan visar spärren som det som väntar');
    t = setup(d()); await t.ctx.vyKarta(); t.ctx.oppna('cell:' + P);
    assert(t.panel().includes('data-karta-lage="vantar"') && t.panel().includes(SPARR), 'ägarspärr: kartcellen väntar på dig');
    // Blockerad hos Zeus är inget ägarbehov.
    const z = bas(); z.zeus_beslutsko = []; z.lage = [lageRad(P, 'Alfa', { lage: 'blockerad', vem: 'zeus', nasta_steg: 'Zeus försöker läsa repot igen' }), LAGE_Q];
    t = setup(z); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    assert.strictEqual(t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === P).behov, false, 'blockerad hos Zeus: inget behov');
  }

  // ---- (h) Qodo på #815: budgetvarningen ur förloppet står kvar, utan att räknas som något som väntar ----
  {
    const F = { project_id: P, projekt: 'Alfa', budget_bygge_sek: 500, forbrukat_bygge_sek: 120, budget_kvar_sek: 380, uppdrag_kvar_uppskattning: 2, trolig_total_sek: 640, kravversion: 3, url: null, bygg_status: 'pagar', kraver_atgard: 'Den troliga totalen är högre än budgeten.' };
    const d = bas(); d.zeus_projekt_forlopp = [F];
    let t = setup(d); await t.ctx.vyPortfolj(); let h = t.h();
    const rad = radAv(h, P);
    assert(rad.includes('data-budgetvarning') && rad.includes('Den troliga totalen är högre än budgeten.') && rad.includes('Trolig total 640') && rad.includes('href="#projekt/' + P + '/styrning">Höj byggbudgeten'), 'Portföljens rad: budgetvarningen med siffror och länk');
    assert(h.includes('Projektsteg som väntar på dig · 2'), 'budgetvarningen räknas inte i Väntar på dig');
    t = setup(d); await t.ctx.vyArbetsrum(P); h = t.h(); const pl = sektion(h, 'arbOmraden');
    assert(pl.includes('data-budgetvarning') && pl.includes('Trolig total 640') && pl.includes('Höj byggbudgeten') && pl.includes('Väntar på dig · 2') && /Plan <small>2 väntar på dig<\/small>/.test(pl), 'Arbetsrummets Plan: budgetvarningen, utan att ändra antalet');
    // Förloppet kan inte läsas: varningen är okänd, inte frånvarande.
    const f = bas(); f.zeus_projekt_forlopp = [{ project_id: P, projekt: 5 }];
    t = setup(f); await t.ctx.vyPortfolj(); assert(radAv(t.h(), P).includes('data-budgetvarning="okand"'), 'Portföljen: okänd budgetvarning');
    t = setup(f); await t.ctx.vyArbetsrum(P); assert(sektion(t.h(), 'arbOmraden').includes('data-budgetvarning="okand"'), 'Arbetsrum: okänd budgetvarning');
  }

  // ---- (i) Qodo på #815: dubbla project_id gör läsningen okänd; okänt läge döljer inte gult i audit ----
  {
    const d = bas(); d.lage = [LAGE_P, LAGE_Q, { ...LAGE_Q }];
    let t = setup(d); await t.ctx.vyPortfolj();
    assert(t.h().includes('Projektsteg som väntar på dig · okänt'), 'dubbla project_id: läget är okänt');
    const g = bas(); delete g.lage; g.zeus_audit = [{ niva: 'projekt', project_id: Q, kontroll: 'ci', rubrik: 'CI', lage: 'varning', bevis: 'långsam', kalla: 'GitHub' }];
    t = setup(g); await t.ctx.vyKarta(); t.ctx.oppna('cell:' + Q);
    assert(t.panel().includes('data-karta-lage="okand"') && t.panel().includes('Gult i audit: CI: långsam.'), 'okänt läge: gult i audit står kvar');
  }

  // ---- (j) sista varvet (Codex och Qodo på #815) ----
  {
    // Pausat med kvarstående poster: regeln går först. Inget väntar på dig (0), posterna står som information.
    const d = () => { const x = bas(); x.lage = [{ ...LAGE_P, lage: 'pausad', vem: 'ingen', nasta_steg: 'Återstarta projektet när du vill', motsagelser: [] }, LAGE_Q]; return x; };
    let t = setup(d()); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    const q = t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === P);
    assert.strictEqual(q.behov, false, 'pausat: inget behov (som noden)');
    assert(!kortAv(t.h(), P).includes('väntar på dig'), 'pausat: kortet räknar inget som väntar');
    const lada = nbsp(t.ctx.ckLadaHtml(t.ctx.ckData(), 'prj:' + P));
    assert(lada.includes('Står kvar till efter pausen (2): Godkänn byggplanen; Repot kan inte läsas.') && !lada.includes('Väntar på dig:'), 'pausat: lådan visar posterna som information');
    assert(!fkRad(nbsp(t.ctx.fkHem(t.ctx.ckData())), 'Alfa').includes('Behöver dig'), 'pausat: Hem säger inte Behöver dig');
    t = setup(d()); await t.ctx.vyPortfolj(); let h = t.h();
    assert(!h.includes('Projektsteg som väntar på dig · ') && !radAv(h, P).includes('pf-nasta du'), 'pausat: Portföljen räknar inget som väntar');
    t = setup(d()); await t.ctx.vyArbetsrum(P); h = t.h(); const pl = sektion(h, 'arbOmraden');
    assert(pl.includes('data-arb-vilande') && pl.includes('Står kvar till efter pausen (2)') && !pl.includes('Väntar på dig · ') && !/Plan <small>\d+ väntar/.test(pl), 'pausat: Plan visar information, inte Väntar på dig');
    assert(!pl.includes('Inget i projektet väntar på dig just nu'), 'pausat med poster: Plan säger inte att inget finns');
    t = setup(d()); await t.ctx.vyKarta(); t.ctx.oppna('cell:' + P);
    assert(t.panel().includes('data-karta-lage="ok"') && t.panel().includes('Står kvar till efter pausen (2)'), 'pausat: kartcellen säger inget väntar, med posterna som information');
  }
  {
    // Hem: okänt läge med pulsen "arbetar" säger Läget okänt; pulsen står bara som information.
    const d = bas(); delete d.lage; d.puls = [puls(P, 'arbetar'), puls(Q, 'vantar')];
    const t = setup(d); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    const rad = fkRad(nbsp(t.ctx.fkHem(t.ctx.ckData())), 'Alfa');
    assert(rad.includes('fk-projektlage">Läget okänt<') && /Puls: (arbetar|ingen färsk arbetssignal)/.test(rad), 'Hem: läget okänt, pulsen separat: ' + rad);
  }
  {
    // Arkiverat genom fasen Avvecklat (status aktiv, saknas i läget): samma som dödat i Cockpit, Hem, Portfölj och Arbetsrum.
    const R = U(4), d = bas(); d.zeus_projekt_status = d.zeus_projekt_status.concat([pr(R, 'Delta', 'Avvecklat')]);
    d.board_projects = d.board_projects.concat([{ id: R, name: 'Delta', status: 'aktiv', phase: 'Avvecklat', phase_since: T, waiting_on_owner: false, next_action: null, created_at: T }]);
    let t = setup(d); vm.runInContext('ckVisaArkiv=true', t.ctx); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    const q = t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === R);
    assert(q && q.arkiv === true && q.behov === false, 'fasen Avvecklat: arkiverat i Cockpit');
    assert(nbsp(t.ctx.ckLadaHtml(t.ctx.ckData(), 'prj:' + R)).includes('data-ck-lage="avvecklat"'), 'fasen Avvecklat: lådan säger avvecklat');
    const hem = nbsp(t.ctx.fkHem(t.ctx.ckData()));
    assert(fkRad(hem, 'Delta').includes('fk-projektlage">Avvecklat<'), 'fasen Avvecklat: Hem har samma etikett');
    t = setup(d); await t.ctx.vyPortfolj(); assert(t.h().includes('Projektsteg som väntar på dig · 2'), 'fasen Avvecklat: Portföljen räknar den inte som saknad rad');
    t = setup(d); await t.ctx.vyArbetsrum(R); assert(t.h().includes('data-arb-lage="avvecklat"') && !t.h().includes('saknas i läget'), 'fasen Avvecklat: Arbetsrum säger avvecklat');
  }
  {
    // Uppföljning till #815: portföljens filterhinkar följer arArkiverad (fasen Avvecklat med status aktiv är avvecklad, inte aktiv).
    const R = U(4), d = bas(); d.zeus_projekt_status = d.zeus_projekt_status.concat([pr(R, 'Delta', 'Avvecklat')]);
    d.board_projects = d.board_projects.concat([{ id: R, name: 'Delta', status: 'aktiv', phase: 'Avvecklat', phase_since: T, waiting_on_owner: false, next_action: null, created_at: T }]);
    let t = setup(d); await t.ctx.vyPortfolj(); let h = t.h();
    assert(h.includes('Aktiva · 2') && h.includes('Avvecklade · 1') && !h.includes('Aktiva · 3'), 'filterhinkarna: fasen Avvecklat räknas som avvecklad');
    // Qodo på #821: Mission Control räknar med samma hink som filtret.
    assert(h.includes('data-mc-tal="pf-aktiva" data-mc-varde="2"'), 'mission control: aktiva räknas med samma hink som filtret');
    assert(radAv(h, P) && !h.includes('data-pf-projekt="' + R + '"'), 'Aktiva-listan visar inte det avvecklade projektet');
    vm.runInContext("pfFilter='dödad'", t.ctx); t = setup(d); vm.runInContext("pfFilter='dödad'", t.ctx); await t.ctx.vyPortfolj(); h = t.h();
    assert(h.includes('data-pf-projekt="' + R + '"') && !h.includes('data-pf-projekt="' + P + '"'), 'Avvecklade-listan visar det');
    vm.runInContext("pfFilter='aktiv'", t.ctx);
  }
  {
    // Uppföljning till #821 (Qodo): ett projekt i fasen Avvecklat med status aktiv, kostnad och budget är arkiverat överallt:
    // Byggkartan, kostnadsmätaren (täljare och nämnare) och radens rubriker i Portföljen.
    const R = U(4), d = bas(); d.zeus_projekt_status = d.zeus_projekt_status.concat([pr(R, 'Delta', 'Avvecklat')]);
    d.board_projects = d.board_projects.concat([{ id: R, name: 'Delta', status: 'aktiv', phase: 'Avvecklat', phase_since: T, waiting_on_owner: false, next_action: 'Avveckla klart', thesis: 'Delta-tes', keep_alive_reason: 'Delta lever vidare', goal_deadline: '2020-01-01', created_at: T }]);
    const fl = (id, namn, budget, forb) => ({ project_id: id, projekt: namn, budget_bygge_sek: budget, forbrukat_bygge_sek: forb, uppdrag_kvar_uppskattning: 1, trolig_total_sek: budget, bygg_status: 'klar', pagaende: 0, bygg_klara: 1, bygg_misslyckade: 0, kraver_atgard: null });
    d.zeus_projekt_forlopp = [fl(P, 'Alfa', 500, 100), fl(R, 'Delta', 400, 300)];
    d.agent_tasks = [{ id: U(82), board_project_id: P, status: 'running', goal: 'Alfa-uppdrag', created_at: T }, { id: U(83), board_project_id: R, status: 'running', goal: 'Delta-uppdrag', created_at: T }];
    // Byggkartan: projektet räknas inte som aktivt och dess uppdrag syns inte; icke-arkiverade aktiva och pausade är kvar.
    d.board_projects[1] = { ...d.board_projects[1], status: 'pausad' };
    let t = setup(d); await t.ctx.vyByggkarta(); let h = t.h();
    assert(h.includes('Aktiva projekt: 2 ·') && h.includes('Alfa-uppdrag') && h.includes('>Alfa<') && h.includes('>Beta<'), 'Byggkartan: aktiva och pausade projekt är kvar');
    assert(!h.includes('Delta-uppdrag') && !h.includes('Delta') && !h.includes('Avveckla klart'), 'Byggkartan: arkiverat projekt och dess uppdrag syns inte');
    d.board_projects[1] = { ...d.board_projects[1], status: 'aktiv' };
    // Kostnadsmätaren: 100 av 500 (20 %), inte (100 + 300) av 500; samma population i täljare, nämnare och belopp.
    t = setup(d); await t.ctx.vyPortfolj(); h = t.h();
    const kost = h.slice(h.indexOf('data-mc-tal="pf-kost"'), h.indexOf('</section>', h.indexOf('data-mc-tal="pf-kost"')));
    assert(kost.includes('data-mc-varde="100"') && kost.includes('av 500 kr i byggbudget') && /aria-label="20 procent"/.test(kost), 'kostnadsmätaren: arkiverat projekts kostnad räknas inte, 100 av 500 = 20 %');
    // Rubriker: den arkiverade raden i Avvecklade har inga aktiva rubriker (deadline, "lever vidare", Körs nu) och säger Avvecklat.
    t = setup(d); vm.runInContext("pfFilter='dödad'", t.ctx); await t.ctx.vyPortfolj(); h = t.h(); const rad = radAv(h, R);
    assert(rad.includes('<b>Avvecklat</b>') && rad.includes('data-halsa="avslagen">Avvecklat<') && !rad.includes('deadline') && !rad.includes('Körs nu') && !rad.includes('Delta-uppdrag') && !rad.includes('Delta lever vidare') && !rad.includes('Lever vidare'), 'rubriker: den arkiverade raden visar inga aktiva rubriker');
    assert(h.includes('faschip dodad">Avvecklad<'), 'rubriker: projektraden har chippet Avvecklad');
    vm.runInContext("pfFilter='aktiv'", t.ctx);
  }
  {
    // Uppföljning till #815: Arbetsrummets "Väntar på ditt godkännande" följer läget, inte bara uppgiftens status.
    const g = (lageObj) => { const d = bas(); d.lage = [lageObj, LAGE_Q]; d.zeus_beslutsko = []; d.agent_tasks = [{ id: U(80), board_project_id: P, status: 'waiting_approval', goal: 'Bygg kassan', created_at: T }]; return d; };
    for (const [namn, l, ska] of [['pausad', lageRad(P, 'Alfa', { lage: 'pausad', vem: 'ingen' }), false], ['zeus arbetar', lageRad(P, 'Alfa'), false], ['väntar på dig', LAGE_P, true], ['blockerad hos dig', lageRad(P, 'Alfa', { lage: 'blockerad', vem: 'tobias', nasta_steg: 'Häv nödstoppet' }), true]]) {
      const t = setup(g(l)); await t.ctx.vyArbetsrum(P);
      assert.strictEqual(sektion(t.h(), 'arbHuvud').includes('Väntar på ditt godkännande'), ska, namn + ': godkännanderaden följer läget');
      // Qodo på #821: zeus_arbetar med ett uppdrag som väntar på godkännande är en motsägelse, aldrig "Inget väntar på dig".
      const motsag = namn === 'zeus arbetar';
      assert.strictEqual(sektion(t.h(), 'arbHuvud').includes('Motsägelse i data:</b> uppdraget'), motsag, namn + ': motsägelsen visas bara när läget säger att Zeus arbetar');
      assert(!sektion(t.h(), 'arbHuvud').includes('Inget väntar på dig'), namn + ': aldrig "Inget väntar på dig" när ett uppdrag väntar på godkännande');
      if (namn === 'pausad') assert(sektion(t.h(), 'arbHuvud').includes('Står kvar till efter pausen: Bygg kassan'), 'pausad: uppdraget står kvar till efter pausen');
    }
    // Codex på #821: ett uppdrag som körs samtidigt döljer inte motsägelsen eller pausen.
    for (const [namn, l, text] of [['zeus arbetar', lageRad(P, 'Alfa'), 'Motsägelse i data:</b> uppdraget'], ['pausad', lageRad(P, 'Alfa', { lage: 'pausad', vem: 'ingen' }), 'Står kvar till efter pausen: Bygg kassan']]) {
      const d = g(l); d.agent_tasks = d.agent_tasks.concat([{ id: U(81), board_project_id: P, status: 'running', goal: 'Skriv kassan', created_at: T }]);
      const t = setup(d); await t.ctx.vyArbetsrum(P);
      assert(sektion(t.h(), 'arbHuvud').includes(text) && !sektion(t.h(), 'arbHuvud').includes('Zeus arbetar nu med'), namn + ' med uppdrag som körs: ' + text);
    }
    const o = g(LAGE_P); delete o.lage; const t = setup(o); await t.ctx.vyArbetsrum(P);
    assert(sektion(t.h(), 'arbHuvud').includes('Väntar på ditt godkännande'), 'okänt läge: godkännanderaden gates inte');
  }
  {
    // Varningar som inte är 308:s, som före 1b: deadline inom 7 dagar och misslyckat bygge. De ändrar inte antalet.
    const om3 = new Date(Date.now() + 3 * 86400000).toISOString().slice(0, 10);
    const d = bas(); d.board_projects[0] = { ...d.board_projects[0], goal_deadline: om3 };
    d.zeus_projekt_forlopp = [{ project_id: P, projekt: 'Alfa', budget_bygge_sek: 500, uppdrag_kvar_uppskattning: 2, trolig_total_sek: 400, bygg_status: 'misslyckad', pagaende: 0, bygg_klara: 0, bygg_misslyckade: 1 }];
    const t = setup(d); await t.ctx.vyPortfolj(); const h = t.h(), rad = radAv(h, P);
    assert(rad.includes('data-varning="deadline-amber"') && /\d dagar kvar till deadline/.test(rad), 'Portföljen: gul deadlinevarning');
    assert(rad.includes('data-varning="bygge"') && rad.includes('Bygget misslyckades'), 'Portföljen: misslyckat bygge');
    assert(h.includes('Projektsteg som väntar på dig · 2') && rad.includes('data-halsa="behover-dig"'), 'varningarna ändrar inte antalet eller läget');
  }

  // ---- (k) matris: pausat, arkiverat (dödad och fasen Avvecklat), okänt, rad saknas, blockerad hos tobias i varje vy ----
  {
    const fall = {
      pausat: (x) => { x.lage = [{ ...LAGE_P, lage: 'pausad', vem: 'ingen', motsagelser: [] }, LAGE_Q]; },
      dodad: (x) => { x.board_projects[0] = { ...x.board_projects[0], status: 'dödad' }; x.zeus_projekt_status[0] = { ...x.zeus_projekt_status[0], status: 'dödad' };
        x.zeus_cell_ekonomi = x.zeus_cell_ekonomi.filter((c) => c.project_id !== P); x.zeus_beslutsko = []; x.lage = [LAGE_Q]; },
      avvecklat: (x) => { x.board_projects[0] = { ...x.board_projects[0], phase: 'Avvecklat' }; x.zeus_projekt_status[0] = { ...x.zeus_projekt_status[0], fas: 'Avvecklat' };
        x.zeus_beslutsko = []; x.lage = [lageRad(P, 'Alfa'), LAGE_Q]; },
      okant: (x) => { delete x.lage; },
      saknas: (x) => { x.zeus_beslutsko = []; x.lage = [LAGE_Q]; },
      sparr: (x) => { x.zeus_beslutsko = []; x.lage = [lageRad(P, 'Alfa', { lage: 'blockerad', vem: 'tobias', nasta_steg: 'Häv nödstoppet' }), LAGE_Q]; },
    };
    const inget = /Inget[^<]*väntar på dig/;
    for (const [namn, f] of Object.entries(fall)) {
      const d = () => { const x = bas(); f(x); return x; };
      const okand = namn === 'okant' || namn === 'saknas', arkiv = namn === 'dodad' || namn === 'avvecklat', vilar = arkiv || namn === 'pausat';
      // Arbetsrum
      let t = setup(d()); await t.ctx.vyArbetsrum(P); let h = t.h();
      if (okand) assert(!inget.test(h) && !h.includes('Väntar på dig · 0'), namn + ': Arbetsrum säger aldrig inget väntar');
      if (arkiv) assert(h.includes('data-arb-lage="avvecklat"') && !h.includes('saknas i läget') && !h.includes('läget okänt'), namn + ': Arbetsrum säger avvecklat');
      if (vilar) assert(!h.includes('Väntar på dig · ') && !h.includes('chip hog">Behöver dig'), namn + ': Arbetsrum säger inte att något väntar');
      if (namn === 'sparr') assert(h.includes('Väntar på dig · 1') && h.includes('chip hog">Behöver dig'), namn + ': Arbetsrum säger att spärren väntar på dig');
      // Portfölj
      t = setup(d()); await t.ctx.vyPortfolj(); h = t.h();
      if (okand) assert(h.includes('Projektsteg som väntar på dig · okänt') && !h.includes('Projektsteg som väntar på dig · 0'), namn + ': Portföljen säger okänt');
      if (vilar) assert(!h.includes('<b>Alfa:</b></a>'), namn + ': Portföljen listar inget som väntar för Alfa');
      if (namn === 'sparr') assert(h.includes('Projektsteg som väntar på dig · 1') && h.includes('<b>Alfa:</b></a> Häv nödstoppet'), namn + ': Portföljen listar spärren');
      // Cockpit, lådan och Hem
      t = setup(d()); vm.runInContext('ckVisaArkiv=true', t.ctx); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
      const q = t.ctx.ckProjektModell(t.ctx.ckData()).projekt.find((x) => x.p.project_id === P);
      assert(q, namn + ': Cockpit har Alfa');
      assert.strictEqual(q.behov, okand ? null : namn === 'sparr', namn + ': Cockpitens behov');
      assert.strictEqual(q.arkiv, arkiv, namn + ': Cockpitens arkiv');
      const lada = nbsp(t.ctx.ckLadaHtml(t.ctx.ckData(), 'prj:' + P)), hem = fkRad(nbsp(t.ctx.fkHem(t.ctx.ckData())), 'Alfa');
      if (arkiv) assert(lada.includes('data-ck-lage="avvecklat"') && hem.includes('fk-projektlage">Avvecklat<'), namn + ': Cockpit och Hem säger Avvecklat');
      if (okand) assert(lada.includes('data-ck-lage="okand"') && /fk-projektlage">(Läget okänt|Saknas i läget)</.test(hem), namn + ': Cockpit och Hem säger okänt');
      assert.strictEqual(hem.includes('fk-projektlage">Behöver dig<'), namn === 'sparr', namn + ': Hem säger Behöver dig bara för spärren');
      // Zeus just nu: rutan och cellen
      t = setup(d()); await t.ctx.vyKarta(); h = t.h();
      const r = h.slice(h.indexOf('<h2>Väntar på dig'), h.indexOf('</ul></div>', h.indexOf('<h2>Väntar på dig'))); /* 420: rubriken har källans antal */
      if (okand) assert(r.includes('<b>Projektens läge</b>') && !r.includes('Inget väntar på dig just nu'), namn + ': rutan säger okänt');
      if (namn === 'sparr') assert(r.includes('Häv nödstoppet'), namn + ': rutan visar spärren');
      if (namn !== 'dodad') { t.ctx.oppna('cell:' + P); const c = t.panel();
        if (okand) assert(c.includes('data-karta-lage="okand"'), namn + ': cellen säger okänt');
        if (namn === 'pausat' || namn === 'avvecklat') assert(!c.includes('data-karta-lage="vantar"'), namn + ': cellen väntar inte på dig');
        if (namn === 'sparr') assert(c.includes('data-karta-lage="vantar"'), namn + ': cellen väntar på dig'); }
    }
  }

  // ---- (c) motsägelserna står som röda rader, en per post ----
  s = setup(bas()); await s.ctx.vyArbetsrum(P);
  const mh = sektion(s.h(), 'arbHuvud');
  assert.equal((mh.match(/<p class="styr-fel lage-motsagelse" role="alert">Motsägelse i data: /g) || []).length, 2, 'två motsägelser, två röda rader');
  assert(mh.includes('Motsägelse i data: Fasen är Bygge, men projektet har ingen godkänd byggplan.') && mh.includes('Motsägelse i data: Projektet är markerat som att inget väntar på dig, men 2 saker väntar.'), 'motsägelsernas text');
  {
    const d = bas(); d.lage = [{ ...LAGE_P, motsagelser: ['<script>x</script>'] }, LAGE_Q];
    const t = setup(d); await t.ctx.vyArbetsrum(P);
    assert(t.h().includes('Motsägelse i data: &lt;script&gt;x&lt;/script&gt;') && !t.h().includes('<script>x'), 'motsägelsen escapas');
  }

  // ---- (d) Hem: "Behöver dig" bara när läget är vantar_dig ----
  s = setup(bas()); s.ctx.satt('projekt'); await s.ctx.vyCockpit();
  let hem = nbsp(s.ctx.fkHem(s.ctx.ckData()));
  assert(fkRad(hem, 'Alfa').includes('fk-projektlage">Behöver dig<') && fkRad(hem, 'Alfa').includes('<small>Station 3 av 5 · Byggplan</small>'), 'Alfa: vantar_dig ger Behöver dig, med stationen');
  assert(!fkRad(hem, 'Beta').includes('Behöver dig') && fkRad(hem, 'Beta').includes('fk-projektlage">Zeus arbetar<'), 'Beta: pulsens "vantar" (vilar) är inte Behöver dig');
  for (const lage of ['pausad', 'blockerad', 'zeus_arbetar', 'klar']) {
    const d = bas(); d.lage = [{ ...LAGE_P, lage, vem: 'zeus', vantar_pa_dig: [], antal_vantar: 0, motsagelser: [] }, LAGE_Q];
    const t = setup(d); t.ctx.satt('projekt'); await t.ctx.vyCockpit();
    assert(!nbsp(t.ctx.fkHem(t.ctx.ckData())).includes('Behöver dig'), lage + ' ger aldrig Behöver dig');
  }

  // ---- källan: en läsning, ett kontrakt, inga skrivningar ----
  const src = read('v3/src/js/59g-projekt-lage.js');
  assert.deepEqual([...src.matchAll(/sb\.rpc\('(\w+)'/g)].map((m) => m[1]), ['zeus_projektens_lage'], 'läget läses med en RPC');
  assert(src.includes('@contract("rpc/zeus_projektens_lage.response.schema.json")') && src.includes('schemaCheck(LAGE_V3.svar,data)'), 'svaret prövas mot kontraktet');
  assert(!/\.insert\(|\.update\(|\.delete\(|\.upsert\(/.test(src), 'läget skriver aldrig');
  assert(JSON.parse(read('../contracts/sites-access.json')).rpc.zeus_projektens_lage === null, 'RPC:n är registrerad i sites-access');
  assert(!read('v3/src/js/53-fasgrind.js').includes('lageRad'), 'fasgrinden följer fortfarande board_projects.phase');
  console.log('test-v3-projektlage: ok');
})().catch((e) => { console.error(e); process.exit(1); });
