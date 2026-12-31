// Kommandobryggan v3, Beslutskön: knappen Ja till alla larm. Larm från vakterna (fragat_av merge_vakt eller
// ddl_vakt, 217) får en gemensam knapp när två eller fler väntar. Den kräver confirm(), svarar ja ett i taget
// med zeus_agarbeslut_svara (samma spärr som ett enskilt svar) och stannar vid första fel. Andra ägarbeslut
// (merge_pr, stoppvakt) tas aldrig med. Kör den byggda sidan i en vm med en låtsasklient.
// 237 (Qodo #560, fynd 3): en baslinje är förkortad i frågan. Knappen Hela rapporten läser vyn zeus_projekt_baslinje
// med sidans egen klient (ägarens session) och visar hela rapporten med citaten; Ja (Proceed) släpps först då.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = (m) => '2026-11-04T1' + m + ':00:00+00:00';
const rad = (id, rubrik, t) => ({ kalla: 'agarbeslut', id, niva: 'zeus', project_id: null, projekt: null, rubrik, beskrivning: null, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: t, svar: 'zeus_agarbeslut_svara' });
const ko = [rad(U(1), 'Merge utanför verkställaren: PR #473', T(0)), rad(U(2), 'Merge utanför verkställaren: PR #<b>434</b>', T(1)),
  rad(U(3), 'Schemaändring utanför flödet', T(2)), rad(U(4), 'Merga kvittot 219', T(3)), rad(U(5), 'Zeus har stannat', T(4))];
const beslut = [
  { id: U(1), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'merge_vakt' },
  { id: U(2), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'merge_vakt' },
  { id: U(3), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'ddl_vakt' },
  { id: U(4), typ: 'merge_pr', status: 'vantar', project_id: null, vid_ja: 'Mergas', vid_nej: null, fragat_av: 'claude' },
  { id: U(5), typ: 'ovrigt', status: 'vantar', project_id: null, vid_ja: null, vid_nej: null, fragat_av: 'stoppvakt' },
];

function setup({ kö = ko, rader = beslut, confirmSvar = true, felVid = null, kastVid = null, lasFel = false, vy = [], vyFel = false } = {}) {
  const noder = new Map(), rpc = [], fragor = [], toasts = [], lasningar = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, setAttribute() {}, removeAttribute() {}, querySelector: () => null, querySelectorAll: () => [], classList: ((k) => ({ add: (x) => k.add(x), remove: (x) => k.delete(x), toggle() {}, contains: (x) => k.has(x) }))(new Set()) }); return noder.get(id); };
  const fraga = (tabell) => {
    const f = [], lika = [];
    const k = { select(c) { lasningar.push([tabell, c, lika]); return k; }, order() { return k; }, limit() { return k; }, eq(c, v) { lika.push([c, v]); return k; }, in(c, v) { f.push([c, v]); return k; },
      then(ok, nej) {
        if (tabell === 'zeus_agarbeslut' && lasFel) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(ok, nej);
        if (tabell === 'zeus_projekt_baslinje' && vyFel) return Promise.resolve({ data: null, error: { message: 'permission denied' } }).then(ok, nej);
        const data = tabell === 'zeus_beslutsko' ? kö : tabell === 'zeus_agarbeslut' ? rader.filter((x) => f.every(([c, v]) => v.includes(x[c])))
          : tabell === 'zeus_projekt_baslinje' ? vy.filter((x) => lika.every(([c, v]) => x[c] === v)) : [];
        return Promise.resolve({ data: data.map((x) => ({ ...x })), error: null }).then(ok, nej);
      } };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      rpc.push([n, a]);
      if (n === 'zeus_agarbeslut_svara') {
        if (kastVid !== null && rpc.filter(([m]) => m === n).length === kastVid) throw new Error('transport bortkopplad');
        if (felVid !== null && rpc.filter(([m]) => m === n).length === felVid) return { data: null, error: { message: 'zeus_spärr: frågan är redan besvarad (ja)' } };
        const b = rader.find((x) => x.id === a.p_id); if (b) b.status = a.p_svar;
        return { data: { id: a.p_id, status: a.p_svar }, error: null };
      }
      return { data: null, error: { message: 'okänt anrop' } };
    },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => nod('x' + Math.random()) }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyBeslut=vyBeslut;this.allaLarm=svaraAllaLarm;this.satt=(v)=>{beslutFilter=v;ritaBeslut();};'
    + 'this.rapport=oppnaBaslinjeRapport;this.svaraBeslut=svaraBeslut;'
    + 'this.karta=(vid,o,panel)=>{kartaSvarVid=vid;return {status:kartaSvarStatus(o),id:kartaSvarId(o),html:kartaSvarHtml(o,panel)};};', ctx);
  const svar = () => rpc.filter(([n]) => n === 'zeus_agarbeslut_svara').map(([, a]) => a);
  return { ctx, nod, rpc, svar, fragor, lasningar, h: () => nbsp(nod('vy').innerHTML) };
}

(async () => {
  // Knappen visas med rätt antal, bara för vakternas larm.
  let s = setup({ rader: beslut.map((x) => ({ ...x })) });
  await s.ctx.vyBeslut();
  let h = s.h();
  assert(h.includes('data-larm-alla') && h.includes('Ja till alla 3 larm') && h.includes('3 larm om merge eller schemaändring'), 'knappen räknar tre larm');
  assert(h.includes('Ja betyder känt och godkänt i efterhand'), 'vad ja betyder står vid knappen');
  assert.equal((h.match(/data-svar="ja"/g) || []).length, 5, 'varje fråga har kvar sin egen Ja-knapp');
  s.ctx.satt('projekt'); assert(!s.h().includes('data-larm-alla'), 'filtret Projekt visar ingen larmknapp');
  s.ctx.satt('alla');

  // Avbrutet confirm: inget anrop.
  s = setup({ rader: beslut.map((x) => ({ ...x })), confirmSvar: false });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.allaLarm(), 0);
  assert.equal(s.svar().length, 0, 'avbrutet confirm skickar inget');
  assert(s.fragor[0].includes('3 larm') && s.fragor[0].includes('PR #473') && s.fragor[0].includes('Schemaändring utanför flödet') && !s.fragor[0].includes('Merga kvittot'), 'confirm listar just larmen');

  // Ja: ett anrop per larm, i köns ordning, med kontrakterade argument; merge_pr och stoppvakt rörs aldrig.
  const r3 = beslut.map((x) => ({ ...x }));
  s = setup({ rader: r3 });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.allaLarm(), 3);
  assert.deepEqual(s.svar(), [U(1), U(2), U(3)].map((id) => ({ p_id: id, p_svar: 'ja', p_kommentar: null })), 'ett ja per larm');
  assert.equal(r3.find((x) => x.id === U(4)).status, 'vantar', 'merge_pr besvaras inte');
  assert.equal(r3.find((x) => x.id === U(5)).status, 'vantar', 'stoppvakten besvaras inte');
  assert(!s.h().includes('data-larm-alla'), 'efter omläsningen finns inga väntande larm och ingen knapp');

  // Fel på larm 2 av 3: loopen stannar, och statusraden säger var.
  s = setup({ rader: beslut.map((x) => ({ ...x })), felVid: 2 });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.allaLarm(), 1);
  assert.equal(s.svar().length, 2, 'inget tredje anrop efter felet');
  const st = nbsp(s.nod('larmStatus').textContent);
  assert(st.startsWith('1 av 3 sparade; stannade vid Merge utanför verkställaren: PR #<b>434</b>') && st.includes('redan besvarad') && !st.includes('zeus_spärr'), 'status visar var det stannade: ' + st);

  // Ett anrop som kastar på larm 2 av 3: inget tredje anrop, inget ohanterat fel, och larmet visas som okänt.
  s = setup({ rader: beslut.map((x) => ({ ...x })), kastVid: 2 });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.allaLarm(), 1, 'kastat fel stoppar utan undantag');
  assert.equal(s.svar().length, 2, 'inget nytt försök och inget tredje anrop');
  const st2 = nbsp(s.nod('larmStatus').textContent);
  assert(st2.startsWith('1 av 3 bekräftade; okänt om Merge utanför verkställaren: PR #<b>434</b> sparades') && !st2.includes('Sparar'), 'status visar okänt utfall: ' + st2);
  assert.equal(await s.ctx.allaLarm() >= 0, true, 'knappen kan användas igen efter felet');

  // Fel typ med en larmavsändare (merge_pr, drift_migration): räknas aldrig, listas aldrig och besvaras aldrig.
  for (const typ of ['merge_pr', 'drift_migration']) {
    const rx = beslut.map((x) => ({ ...x })); rx[0].typ = typ; rx[0].pr_nummer = 999;
    s = setup({ rader: rx });
    await s.ctx.vyBeslut();
    assert(s.h().includes('Ja till alla 2 larm'), typ + ' räknas inte som larm');
    assert.equal(await s.ctx.allaLarm(), 2);
    assert(!s.fragor[0].includes('PR #473'), typ + ' listas inte i confirm');
    assert(!s.svar().some((a) => a.p_id === U(1)) && rx[0].status === 'vantar', typ + ' besvaras aldrig');
  }

  // Bara ett larm, ett besvarat larm eller en läsning som inte går: ingen knapp.
  s = setup({ rader: beslut.map((x, i) => ({ ...x, status: i === 0 ? 'vantar' : i < 3 ? 'ja' : x.status })) });
  await s.ctx.vyBeslut();
  assert(!s.h().includes('data-larm-alla'), 'ett väntande larm ger ingen samlad knapp');
  assert.equal(await s.ctx.allaLarm(), 0);
  s = setup({ rader: beslut.map((x) => ({ ...x })), lasFel: true });
  await s.ctx.vyBeslut();
  h = s.h();
  // Granskningen av 0fdfbcde (P3): kan zeus_agarbeslut inte läsas syns det inte om en fråga är en baslinje, så Ja är
  // spärrat på varje ägarbeslut (inte öppet); Nej finns kvar.
  assert(!h.includes('data-larm-alla'), 'kan zeus_agarbeslut inte läsas visas ingen larmknapp');
  assert.equal((h.match(/data-svar="ja" disabled/g) || []).length, 5, 'Ja är spärrat på varje ägarbeslut när raderna inte kunde läsas');
  assert.equal((h.match(/data-svar="nej"/g) || []).length, 5, 'Nej finns kvar');
  assert(h.includes('Frågans uppgifter kunde inte läsas'), 'kortet säger varför Ja är spärrat');
  // Ett larm som inte syns i kön (annan rad i zeus_agarbeslut) tas aldrig med.
  s = setup({ kö: ko.slice(0, 1).concat(ko.slice(3)), rader: beslut.map((x) => ({ ...x })) });
  await s.ctx.vyBeslut();
  assert(!s.h().includes('data-larm-alla'), 'bara larm som finns i kön räknas');

  // Baslinjen (237, Qodo #560 fynd 3): hela rapporten med citaten innan Proceed.
  const B = U(6);
  const koB = ko.concat([{ ...rad(B, '⚡ Zeus Project Baseline Report: Mingle', T(5)), niva: 'projekt', project_id: U(9), projekt: 'Mingle', beskrivning: 'FRAMTIDSBILD (förslag): … Hela rapporten med alla filcitat: knappen Hela rapporten på frågan i beslutskön' }]);
  const beslutB = beslut.concat([{ id: B, typ: 'ovrigt', status: 'vantar', project_id: U(9), vid_ja: 'Proceed: framtidsbilden och gapet blir målprofilen.', vid_nej: 'Adjust: skriv vad som ska ändras.', fragat_av: 'zeus', bunt: 'baslinje' }]);
  const lang = Array.from({ length: 60 }, (_, i) => ({ text: 'Fynd nummer ' + i + ' i rapporten.', kallor: [{ sokvag: 'docs/STATUS.md', citat: 'Citat nummer ' + i + ' ur filen.' }] }));
  const vyB = [{ analys_id: U(7), agarbeslut_id: B, projekt: 'Mingle', version: 2, omgang: 3, status: 'vantar_svar', citat: 61, intakt_db: { verifierad_totalt_sek: 0 },
    framtid: { intaktsmodell: { vem_betalar: 'Lokala arrangörer', for_vad: 'Synlighet', pris_ungefar: '200 kr' }, intakt_3m_sek: 0, intakt_12m_sek: 5000, malkund: 'Unga vuxna', aldrig: ['En betalvägg'], karaktar: 'Gratis app.' },
    gap: [{ nr: 1, steg: 'Mät aktiva användare', flyttar: 'validering', utfall: 'Veckoaktiva', typ: 'agare' }],
    rapport: { projektets_namn: 'Mingle', primart_syfte: { text: 'En gratis social app.', kallor: [{ sokvag: 'docs/IMPLEMENTATION_STATUS.md', citat: 'No paywall: the app is free.' }] },
      risker: lang, nulage: { finns: [{ text: 'En app i pilot <img src=x onerror=1>.', kallor: [{ sokvag: 'README.md', citat: 'Pilot is live <script>x</script>' }] }] },
      oppna_fragor: ['SLUTET PÅ RAPPORTEN: vem äger datan?'] } }];
  const kortFor = (id) => { const st = { textContent: '' }; return { st, k: { dataset: { id }, querySelector: (q) => q === 'textarea' ? { value: '' } : st, querySelectorAll: () => [] } }; };
  s = setup({ kö: koB, rader: beslutB.map((x) => ({ ...x })), vy: vyB });
  await s.ctx.vyBeslut();
  h = s.h();
  const kortB = h.split('<article').find((x) => x.includes('data-id="' + B + '"'));
  assert(kortB && kortB.includes('data-baslinje-rapport') && kortB.includes('Hela rapporten med filcitat'), 'baslinjen har knappen Hela rapporten');
  assert(kortB.includes('data-svar="ja" disabled') && kortB.includes('Proceed (Ja) släpps när den är läst'), 'Ja är avstängd tills rapporten är läst');
  assert(kortB.includes('data-svar="nej"') && !kortB.includes('data-svar="nej" disabled'), 'Nej (Adjust) går alltid');
  assert(h.split('<article').filter((x) => x.includes('data-svar="ja" disabled')).length === 1, 'bara baslinjens Ja är avstängd');
  let kb = kortFor(B);
  await s.ctx.svaraBeslut(kb.k, 'ja', false);
  assert.equal(s.svar().length, 0, 'Ja före rapporten skickar inget');
  assert(kb.st.textContent.includes('Läs hela rapporten först'), 'säger varför: ' + kb.st.textContent);
  assert.equal(await s.ctx.rapport(B), true, 'rapporten lästes');
  const las = s.lasningar.find(([t]) => t === 'zeus_projekt_baslinje');
  assert(las && las[2].some(([c, v]) => c === 'agarbeslut_id' && v === B) && las[1].includes('rapport') && las[1].includes('gap') && las[1].includes('framtid'), 'vyn läses för just frågan');
  assert(!s.rpc.filter(([n]) => n !== 'zeus_agarlage').length, 'rapporten läses utan rpc (sidans klient och ägarens session); menyns antal läses ur källan 420');
  const lada = nbsp(s.nod('mcLadaKropp').innerHTML);
  assert(lada.includes('SLUTET PÅ RAPPORTEN') && lada.includes('Fynd nummer 59 i rapporten.') && lada.includes('Citat nummer 59 ur filen.'), 'hela rapporten med alla citat visas');
  assert(lada.includes('docs/IMPLEMENTATION_STATUS.md') && lada.includes('No paywall: the app is free.'), 'citatets sökväg och text visas');
  assert(lada.includes('Lokala arrangörer') && lada.includes('Mät aktiva användare') && lada.includes('Gapet') && lada.includes('Framtidsbild'), 'framtidsbilden och gapet visas');
  assert(!lada.includes('<img') && !lada.includes('<script>') && lada.includes('&lt;img'), 'rapportens text escapas');
  kb = kortFor(B);
  await s.ctx.svaraBeslut(kb.k, 'ja', false);
  assert.deepEqual(s.svar(), [{ p_id: B, p_svar: 'ja', p_kommentar: null }], 'efter rapporten går Proceed');
  // Lådan stängs medan rapporten läses (sidan ritas om): rapporten har inte visats, så Ja släpps inte.
  s = setup({ kö: koB, rader: beslutB.map((x) => ({ ...x })), vy: vyB });
  await s.ctx.vyBeslut();
  const pagar = s.ctx.rapport(B);
  s.nod('mcLada').classList.remove('oppna');
  assert.equal(await pagar, false, 'stängd låda räknas inte som läst');
  // Vyn kan inte läsas: Ja förblir avstängd, Nej går.
  s = setup({ kö: koB, rader: beslutB.map((x) => ({ ...x })), vy: vyB, vyFel: true });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.rapport(B), false);
  assert(nbsp(s.nod('mcLadaKropp').innerHTML).includes('Rapporten kunde inte läsas'), 'felet visas');
  kb = kortFor(B); await s.ctx.svaraBeslut(kb.k, 'ja', false);
  assert.equal(s.svar().length, 0, 'ingen Proceed utan läst rapport');
  kb = kortFor(B); await s.ctx.svaraBeslut(kb.k, 'nej', false);
  assert.deepEqual(s.svar(), [{ p_id: B, p_svar: 'nej', p_kommentar: null }], 'Adjust går utan rapporten');
  // En rapport för en annan fråga räknas inte.
  s = setup({ kö: koB, rader: beslutB.map((x) => ({ ...x })), vy: [{ ...vyB[0], agarbeslut_id: U(8) }] });
  await s.ctx.vyBeslut();
  assert.equal(await s.ctx.rapport(B), false, 'ingen rad för frågan: Ja släpps inte');
  // lasAgarbeslutRader misslyckas för en baslinje (granskningen av 0fdfbcde, P3): frågan syns inte som baslinje,
  // men Ja är ändå spärrat, både på kortet och i svaraBeslut. Nej (Adjust) går.
  s = setup({ kö: koB, rader: beslutB.map((x) => ({ ...x })), vy: vyB, lasFel: true });
  await s.ctx.vyBeslut();
  h = s.h();
  const kortF = h.split('<article').find((x) => x.includes('data-id="' + B + '"'));
  assert(kortF && kortF.includes('data-svar="ja" disabled') && kortF.includes('Ja är spärrat'), 'Ja är spärrat när baslinjens rad inte kunde läsas');
  assert(kortF.includes('data-svar="nej"') && !kortF.includes('data-svar="nej" disabled'), 'Nej går när raden inte kunde läsas');
  assert.equal(await s.ctx.rapport(B), false, 'rapportknappen släpper inte Ja för en oläst fråga');
  kb = kortFor(B); await s.ctx.svaraBeslut(kb.k, 'ja', false);
  assert.equal(s.svar().length, 0, 'inget Ja när raden inte kunde läsas');
  assert(kb.st.textContent.includes('Ja är spärrat'), 'säger varför: ' + kb.st.textContent);
  kb = kortFor(B); await s.ctx.svaraBeslut(kb.k, 'nej', false);
  assert.deepEqual(s.svar(), [{ p_id: B, p_svar: 'nej', p_kommentar: null }], 'Adjust går när raden inte kunde läsas');
  // En rad som saknas i svaret (men läsningen lyckades) spärrar också Ja för just den frågan.
  s = setup({ kö: koB, rader: beslut.map((x) => ({ ...x })), vy: vyB });
  await s.ctx.vyBeslut();
  h = s.h();
  assert(h.split('<article').find((x) => x.includes('data-id="' + B + '"')).includes('data-svar="ja" disabled'), 'en saknad rad spärrar Ja');
  assert.equal(h.split('<article').filter((x) => x.includes('data-svar="ja" disabled')).length, 1, 'bara den saknade radens Ja är spärrat');

  // Zeus just nu: baslinjen får inga knappar, bara vägen till beslutskön.
  const k1 = s.ctx.karta(new Map([[B, { ja: 'Proceed', nej: 'Adjust', status: 'vantar', bunt: 'baslinje' }]]), { svar: B, text: 'Baslinje' }, true);
  assert(k1.status === 'baslinje' && k1.id === null && k1.html.includes('href="#beslut"') && !k1.html.includes('data-karta-ja'), 'kartan svarar inte på en baslinje');
  const k2 = s.ctx.karta(new Map([[B, { ja: 'Ja', nej: 'Nej', status: 'vantar', bunt: null }]]), { svar: B, text: 'Annat' }, true);
  assert(k2.status === 'ok' && k2.html.includes('data-karta-ja'), 'andra frågor besvaras som förut på kartan');

  console.log('test-v3-beslut-larm: ok');
})().catch((e) => { console.error(e); process.exit(1); });

// Väntar på dig (Tobias 2026-11-25) ingår i samma obligatoriska klientkontroll.
require('./test-v3-vantar.cjs');
