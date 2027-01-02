// Kommandobryggan v3: projektsidans översikt (63c-projekt-oversikt.js, Tobias 2026-12-19 "likt PandaOS", steg 4).
// Överst var projektet står (steg, läge, nästa steg, fyra tal), sedan arbete, beslut och det som händer. Okänt är okänt,
// aldrig 0. Besluten besvaras på sidan med samma kort och spärrar som i Beslut (Tobias 2026-12-22), och ett
// produktförslag som väntar på svar räknas som ett beslut.
// Körs från test-v3-projektsidor.cjs (require), så att kontrakt.yml inte behöver ändras.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const element = {};
const el = id => (element[id] ||= { id, innerHTML: '', textContent: '', addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
let svar = {};
const fraga = t => {
  const f = []; let lim = Infinity, sort = null; const k = {
    // Fejken följer order och limit som PostgREST, så att ett tak kan dölja rader i provet precis som i drift.
    select: () => k, order(c, o) { sort = [c, o?.ascending !== false]; return k; }, limit(n) { lim = n; return k; },
    eq(c, v) { f.push(r => r[c] === v); return k; }, in(c, v) { f.push(r => v.includes(r[c])); return k; },
    then(ok, nej) {
      const s = svar[t];
      if (s === 'fel') return Promise.resolve({ data: null, error: { message: 'nej' } }).then(ok, nej);
      let d = (s || []).filter(r => f.every(fn => fn(r)));
      if (sort) d = d.sort((a, b) => (a[sort[0]] < b[sort[0]] ? -1 : a[sort[0]] > b[sort[0]] ? 1 : 0) * (sort[1] ? 1 : -1));
      return Promise.resolve({ data: d.slice(0, lim), error: null }).then(ok, nej);
    },
  }; return k;
};
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, rpc: async () => ({}) }),
  document: { getElementById: el, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.ov=prOversiktHtml;this.steg=prOvStegLage;this.lasArbete=prOvLasArbete;this.lasForslag=prOvLasForslag;this.antal=prOvAntal;this.lasProdukt=prOvLasProdukt;this.rapportLast=id=>beslutRapportLast.has(id);this.baslinjeUtanLada=r=>{const f=document.getElementById;document.getElementById=id=>id.startsWith("mc")?null:f(id);beslutRader=[r];beslutBaslinje=new Set([r.id]);return oppnaBaslinjeRapport(r.id).finally(()=>{document.getElementById=f;});};this.rita=ritaBeslut;'
  , ctx);

const P = '00000000-0000-4000-8000-000000000009', ANNAN = '00000000-0000-4000-8000-000000000010';
const lr = x => ({ project_id: P, projekt: 'Refraim', station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Bygger del 2', varfor: null, sedan: null, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [], ...x });
const nu = new Date().toISOString();

(async () => {
  // 1. Stegen: Zeus arbetar heter "Zeus arbetar", aldrig "Väntar på dig"; bara ägarens läge väntar på dig.
  assert.strictEqual(ctx.steg(3, lr(), false, false), 'arbetar');
  assert.strictEqual(ctx.steg(2, lr(), false, false), 'klar');
  assert.strictEqual(ctx.steg(4, lr(), false, false), 'senare');
  assert.strictEqual(ctx.steg(3, lr({ lage: 'vantar_dig', vem: 'tobias', vantar_pa_dig: [{ kalla: 'x', id: 'y' }], antal_vantar: 1 }), false, false), 'vantar');
  assert.strictEqual(ctx.steg(3, lr({ lage: 'pausad' }), false, false), 'pausad');
  assert.strictEqual(ctx.steg(3, lr({ lage: 'blockerad', vem: 'zeus', varfor: 'hinder' }), false, false), 'sparrad');
  assert.strictEqual(ctx.steg(3, null, false, false), 'senare', 'okänt läge gissar inget steg');

  // 2. Arbetet: bara detta projekt och bara pågående status; läsfel är okänt, inte tomt.
  svar = {
    zeus_byggorder: [
      { id: 'o1', project_id: P, status: 'byggs', del_nr: 2, titel: 'Kundpanel <b>', uppdaterad_at: nu },
      { id: 'o2', project_id: P, status: 'klar', del_nr: 1, titel: 'Klar del', uppdaterad_at: nu },
      { id: 'o3', project_id: ANNAN, status: 'byggs', del_nr: 1, titel: 'Annat projekt', uppdaterad_at: nu },
      { id: 'o4', project_id: P, status: 'planerad', del_nr: 3, titel: 'Betalning', uppdaterad_at: nu },
    ],
    agent_tasks: [{ id: 't1', goal: '[bygg] Skriv provet', status: 'running', created_at: nu, board_project_id: P }],
  };
  const a = await ctx.lasArbete(P);
  assert.strictEqual(a.ofullstandig, false);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(a.rader.map(r => [r.sak, r.igang]))), [['Del 2: Kundpanel <b>', true], ['Skriv provet', true], ['Del 3: Betalning', false]]);
  // Köade rader får aldrig tränga undan det som är igång (granskningen av #1677, fynd 1).
  const forr = m => new Date(Date.now() - m * 60000).toISOString();
  svar = { zeus_byggorder: [], agent_tasks: [{ id: 'gammal', goal: 'Gammalt jobb', status: 'running', created_at: forr(60), board_project_id: P },
    ...[1, 2, 3, 4, 5, 6].map(i => ({ id: 'k' + i, goal: 'Köat ' + i, status: 'pending', created_at: forr(i), board_project_id: P }))] };
  const ko = await ctx.lasArbete(P);
  assert.strictEqual(ko.rader.filter(r => r.igang).length, 1, 'det som är igång syns trots sex nyare i kö');
  assert.match(ctx.ov({ lr: lr(), farg: '#000', antal: 0, arbete: ko, hand: [], verifierat: { fel: false, rad: null }, mina: [] }), /Arbete pågår<\/span><b>1<\/b>/);
  svar.agent_tasks = [1, 2, 3, 4, 5, 6, 7].map(i => ({ id: 'r' + i, goal: 'Kör ' + i, status: 'running', created_at: forr(i), board_project_id: P }));
  const tak = await ctx.lasArbete(P);
  assert.strictEqual(tak.vidTak, true);
  assert.match(ctx.ov({ lr: lr(), farg: '#000', antal: 0, arbete: tak, hand: [], verifierat: { fel: false, rad: null }, mina: [] }), /Arbete pågår<\/span><b>minst 6<\/b>/, 'vid taket är talet minst');
  svar = { zeus_byggorder: [], agent_tasks: 'fel' };
  const utanUppdrag = await ctx.lasArbete(P);
  assert.match(ctx.ov({ lr: lr(), farg: '#000', antal: 0, arbete: utanUppdrag, hand: [], verifierat: { fel: false, rad: null }, mina: [] }), /Arbete pågår<\/span><b class="dampad">okänt<\/b>/, 'oläst igång-källa utan rader är okänt');
  svar.zeus_byggorder = [{ id: 'o9', project_id: P, status: 'byggs', del_nr: 1, titel: 'X', uppdaterad_at: nu }];
  assert.match(ctx.ov({ lr: lr(), farg: '#000', antal: 0, arbete: await ctx.lasArbete(P), hand: [], verifierat: { fel: false, rad: null }, mina: [] }), /Arbete pågår<\/span><b>minst 1<\/b>/);
  svar = { zeus_byggorder: [
      { id: 'o1', project_id: P, status: 'byggs', del_nr: 2, titel: 'Kundpanel <b>', uppdaterad_at: nu },
      { id: 'o4', project_id: P, status: 'planerad', del_nr: 3, titel: 'Betalning', uppdaterad_at: nu }], agent_tasks: 'fel' };
  const halv = await ctx.lasArbete(P);
  assert.strictEqual(halv.ofullstandig, true, 'en källa med läsfel gör listan ofullständig');
  svar.zeus_byggorder = 'fel';
  assert.strictEqual(await ctx.lasArbete(P), null, 'båda källorna med läsfel: okänt');

  // 3. Översikten: tal, okänt som okänt, escaping, beslut som länkar utan svarsknappar.
  const bes = { id: '11111111-1111-4111-8111-111111111111', kalla: 'agarbeslut', niva: 'projekt', project_id: P, projekt: 'Refraim', rubrik: 'Godkänn <plan>', skapad_at: nu, prioritet: 'normal' };
  const o = { pid: P, forslag: { vantar: null, fel: false }, lr: lr(), farg: '#f0a24a', publicerad: false, besok: false, antal: 1, arbete: a, hand: [{ tid: nu, rubrik: 'Del 2 <startad>', aktor: 'zeus' }], verifierat: { fel: false, rad: null }, mina: [bes] };
  const h = ctx.ov(o);
  assert.match(h, /Var projektet står/);
  assert.match(h, /class="pr-ov-status" data-lage="zeus_arbetar">Zeus arbetar</);
  assert.match(h, /Nästa: <b>Bygger del 2<\/b>/);
  assert.match(h, /<li data-lage="arbetar" aria-current="step">.*?<b>Bygge<\/b><small>Zeus arbetar<\/small>/);
  assert.doesNotMatch(h, /Väntar på dig<\/small>/, 'ingen steg säger väntar på dig när Zeus arbetar');
  assert.match(h, /Beslut som väntar<\/span><b>1<\/b>/);
  assert.match(h, /Arbete pågår<\/span><b>2<\/b>/);
  assert.match(h, /Verifierad leverans<\/span><b>Inget ännu<\/b>/);
  assert.match(h, /Kundpanel &lt;b&gt;/); assert.doesNotMatch(h, /Kundpanel <b>/);
  assert.match(h, /Del 2 &lt;startad&gt;/);
  assert.match(h, /Godkänn &lt;plan&gt;/);
  assert.match(h, new RegExp('<article class="beslut[^>]*data-id="' + bes.id + '"'), 'beslutskortet står på projektsidan');
  assert.match(h, /data-svar="ja"[^]*data-svar="nej"/, 'Ja och Nej ges direkt på projektsidan');
  // Steg och tal går att klicka på.
  assert.match(h, new RegExp('<a href="#projekt/' + P + '/forslag">.*?<b>Plan</b>'));
  assert.match(h, new RegExp('<a href="#projekt/' + P + '/styrning">.*?<b>Bygge</b>'));
  for (const mal of ['prOvBeslut', 'prOvArbete', 'prOvHander']) {
    assert.match(h, new RegExp('data-pr-hopp="' + mal + '"')); assert.match(h, new RegExp('id="' + mal + '"'));
  }
  assert.match(h, /data-pr-hopp="prMer"/);

  // Kommunradar 2026-12-22: förslaget väntade på ägaren, men sidan sa "Inga beslut väntar" och "Zeus arbetar".
  svar = { zeus_produktforslag: [
    { id: 'f1', project_id: P, version: 1, status: 'ersatt', skapad_at: nu }, { id: 'f2', project_id: P, version: 2, status: 'forslag', skapad_at: nu },
    { id: 'f3', project_id: ANNAN, version: 9, status: 'forslag', skapad_at: nu }] };
  const forslag = await ctx.lasForslag(P);
  assert.strictEqual(forslag.vantar.id, 'f2'); assert.strictEqual(forslag.fel, false);
  assert.strictEqual(ctx.antal(0, forslag), 1);
  assert.strictEqual(ctx.antal(null, forslag), null);
  const fh = ctx.ov({ ...o, mina: [], antal: 1, forslag });
  assert.match(fh, /data-lage="vantar_dig">Väntar på dig</);
  assert.match(fh, /Nästa: <b>Du svarar på produktförslaget<\/b>/);
  assert.match(fh, /<li data-lage="vantar" aria-current="step">.*?<b>Plan<\/b><small>Väntar på dig<\/small>/);
  assert.match(fh, new RegExp('href="#projekt/' + P + '/forslag">Läs och svara'));
  assert.doesNotMatch(fh, /Inga beslut väntar/);
  // 540: medan panelen läser väntar det inte på ägaren; när tiden gått ut gör det det.
  svar.zeus_forslagspanel_vantan_540 = [{ forslag_id: 'f2', project_id: P, lage: 'pm', startad_at: nu, senast_at: new Date(Date.now() + 6e5).toISOString() }];
  assert.strictEqual((await ctx.lasForslag(P)).vantar, null);
  svar.zeus_forslagspanel_vantan_540[0].senast_at = new Date(Date.now() - 16 * 6e4).toISOString();
  assert.strictEqual((await ctx.lasForslag(P)).vantar.id, 'f2');
  delete svar.zeus_forslagspanel_vantan_540;
  svar.zeus_produktforslag.push({ id: 'f4', project_id: P, version: 3, status: 'godkand', skapad_at: nu });
  assert.strictEqual((await ctx.lasForslag(P)).vantar, null, 'bara den senaste versionen väntar');
  svar = { zeus_produktforslag: 'fel' };
  const fel = await ctx.lasForslag(P);
  assert.strictEqual(ctx.antal(0, fel), null, 'ett läsfel är okänt, aldrig 0');
  assert.doesNotMatch(ctx.ov({ ...o, mina: [], antal: null, forslag: fel }), /Inga beslut väntar/);

  // Samma händelse i rad blir en rad med antal.
  const lika = ctx.ov({ ...o, hand: [1, 2, 3, 4].map(i => ({ tid: nu, rubrik: 'Projektet har inget nästa steg', aktor: i % 2 ? 'agaren' : 'stoppvakt' })).concat([{ tid: nu, rubrik: 'Annat', aktor: 'zeus' }]) });
  assert.strictEqual(lika.split('Projektet har inget nästa steg').length, 2);
  assert.match(lika, /4 gånger, senast /); assert.match(lika, /<b>Annat<\/b>/);
  const okand = ctx.ov({ ...o, antal: null, arbete: null, verifierat: { fel: true }, hand: [], mina: [], lr: null });
  assert.match(okand, /Beslut som väntar<\/span><b class="dampad">okänt<\/b>/);
  assert.match(okand, /Arbete pågår<\/span><b class="dampad">okänt<\/b>/);
  assert.match(okand, /Verifierad leverans<\/span><b class="dampad">Kunde inte läsas<\/b>/);
  assert.match(okand, /Arbetet kunde inte läsas/);
  assert.match(okand, /Ägarbesluten kunde inte klassas fullständigt/);
  assert.match(okand, /Läget okänt/);
  assert.doesNotMatch(okand, />0<\/b>/, 'okänt blir aldrig 0');
  // Läsfel i projektets logg är okänt, aldrig "inget" eller "lugnt" (fynd 2). Saknad tid är okänd, inte "aldrig".
  const loggFel = ctx.ov({ ...o, hand: null });
  assert.match(loggFel, /Senast hänt<\/span><b class="dampad">okänt<\/b>/);
  assert.match(loggFel, /logg kunde inte läsas/);
  assert.doesNotMatch(loggFel, /Lugnt just nu|inget i loggen/);
  assert.match(ctx.ov({ ...o, hand: [{ rubrik: 'Utan tid', aktor: 'zeus' }] }), /Zeus · okänd tid/);
  const halvH = ctx.ov({ ...o, arbete: { rader: [], ofullstandig: true, igangOkant: true } });
  assert.match(halvH, /Arbete pågår<\/span><b class="dampad">okänt<\/b>/, 'ofullständig läsning utan rader är okänt');

  // 4. En produkt som redan finns (Kommunradar, Mingle): bygget är klart och resten gäller nästa version.
  svar = { zeus_projektbyggen: [{ project_id: P, url: 'https://minglemingle.se/', status: 'vantar', publicerad_at: '2026-11-21T17:16:02Z' }],
    zeus_projekt_besok_7d: [{ project_id: P, sidvisningar: 0, kallor: {} }] };
  const pr = await ctx.lasProdukt(P);
  assert.strictEqual(pr.publicerad, true); assert.strictEqual(pr.besok, 0);
  const pausad = lr({ station: 'byggplan', lage: 'pausad', nasta_steg: 'Projektet är pausat' });
  const mh = ctx.ov({ ...o, mina: [], antal: 0, lr: pausad, publicerad: true, produkt: pr });
  assert.match(mh, /<b>Plan<\/b><small>Nästa version: pausad</); assert.match(mh, /<b>Bygge<\/b><small>Klar</);
  assert.match(mh, /<b>Besök<\/b><small>Inga besök mätta</); assert.match(mh, /Publicerad<\/span><b>/);
  assert.match(ctx.ov({ ...o, publicerad: true, besok: true, produkt: { ...pr, besok: 12 } }), /<b>Besök<\/b><small>12 på 7 dagar</);
  // Pant 2026-12-22: de enda sidvisningarna var Zeus leveransprov. De är inga besök.
  const besok = async (sidvisningar, kallor) => { svar.zeus_projekt_besok_7d = [{ project_id: P, sidvisningar, kallor }]; return (await ctx.lasProdukt(P)).besok; };
  assert.strictEqual(await besok(2, { 'zeus-leveranskvitto': 2 }), 0);
  assert.strictEqual(await besok(9, { direkt: 5, 'Claude-prov ': 1, 'zeus-leveranskvitto': 3 }), 5);
  assert.strictEqual(await besok(9, { 'zeus-leveranskvitto': 3 }), null, 'källor som inte syns är okända, inte noll');
  assert.strictEqual(await besok(3, null), null);
  svar.zeus_projektbyggen[0].publicerad_at = null;
  assert.strictEqual((await ctx.lasProdukt(P)).publicerad, false, 'en reserverad adress är inte publicerad');
  svar.zeus_projektbyggen = 'fel';
  assert.strictEqual((await ctx.lasProdukt(P)).fel, true);
  // Läsfel på produkten är okänt, aldrig "Senare" eller "Inget ännu".
  const of = ctx.ov({ ...o, mina: [], antal: 0, lr: pausad, produkt: { fel: true } });
  for (const steg of ['Bygge', 'Publicerad', 'Besök']) assert.match(of, new RegExp('<b>' + steg + '</b><small>Okänt<'));
  assert.match(of, /Verifierad leverans<\/span><b class="dampad">okänt</);
  assert.match(ctx.ov({ ...o, lr: lr(), publicerad: true, produkt: pr }), /<b>Bygge<\/b><small>Nästa version: Zeus arbetar</);
  assert.match(ctx.ov({ ...o, lr: null, publicerad: true, produkt: pr }), /<b>Plan<\/b><small>Okänt</);
  // Ett stopp säger varför.
  assert.match(ctx.ov({ ...o, lr: lr({ lage: 'blockerad', varfor: 'Del 2 är stoppad <x>' }) }), /Varför det står still:<\/b> Del 2 är stoppad &lt;x&gt;/);
  // Ett vilande förslag i ett pausat projekt väntar inte på ägaren.
  assert.match(ctx.ov({ ...o, mina: [], antal: 0, forslagVilar: true }), /väntar inte på dig, eftersom projektet inte är igång/);
  // Två läsfel samtidigt: båda syns.
  const tva = ctx.ov({ ...o, mina: [], antal: null, antalAgar: null, forslag: { vantar: null, fel: true } });
  assert.match(tva, /Produktförslaget kunde inte läsas/); assert.match(tva, /Ägarbesluten kunde inte klassas/);
  // Ja på en baslinje släpps aldrig när lådan med rapporten saknas.
  svar = { zeus_projekt_baslinje: [{ agarbeslut_id: bes.id, rapport: {} }] };
  assert.strictEqual(await ctx.baslinjeUtanLada(bes), false);
  assert.strictEqual(ctx.rapportLast(bes.id), false);

  // 5. Källan: projektsidan bygger översikten och behåller det äldre underlaget under "Mer om projektet".
  const src = fs.readFileSync(path.join(__dirname, 'v3/src/js/63-projektsidor.js'), 'utf8');
  assert.match(src, /mcLadaSkal\(\);/, 'detaljlådan finns på projektsidan');
  assert.match(src, /prOversiktHtml\(\{pid:id,forslag,forslagVilar,produkt,antalAgar:antal,lr,farg,publicerad,besok,antal:antalAllt,arbete,/);
  assert.match(src, /<details class="pr-mer" id="prMer"><summary>Mer om projektet/);
  assert.match(src, /hand:d\.hand\?\.fel\?null:handRader/, 'loggens läsfel når översikten som okänt');
  console.log('test-v3-projekt-oversikt: ok');
})().catch(e => { console.error(e); process.exit(1); });
