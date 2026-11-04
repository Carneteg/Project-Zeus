// Kommandobryggan v3, Beslutskön: knappen Ja till alla larm. Larm från vakterna (fragat_av merge_vakt eller
// ddl_vakt, 217) får en gemensam knapp när två eller fler väntar. Den kräver confirm(), svarar ja ett i taget
// med zeus_agarbeslut_svara (samma spärr som ett enskilt svar) och stannar vid första fel. Andra ägarbeslut
// (merge_pr, stoppvakt) tas aldrig med. Kör den byggda sidan i en vm med en låtsasklient.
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

function setup({ kö = ko, rader = beslut, confirmSvar = true, felVid = null, kastVid = null, lasFel = false } = {}) {
  const noder = new Map(), rpc = [], fragor = [], toasts = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const f = [];
    const k = { select() { return k; }, order() { return k; }, limit() { return k; }, eq() { return k; }, in(c, v) { f.push([c, v]); return k; },
      then(ok, nej) {
        if (tabell === 'zeus_agarbeslut' && lasFel) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(ok, nej);
        const data = tabell === 'zeus_beslutsko' ? kö : tabell === 'zeus_agarbeslut' ? rader.filter((x) => f.every(([c, v]) => v.includes(x[c]))) : [];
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
  vm.runInContext(kod + ';this.vyBeslut=vyBeslut;this.allaLarm=svaraAllaLarm;this.satt=(v)=>{beslutFilter=v;ritaBeslut();};', ctx);
  const svar = () => rpc.filter(([n]) => n === 'zeus_agarbeslut_svara').map(([, a]) => a);
  return { ctx, nod, rpc, svar, fragor, h: () => nbsp(nod('vy').innerHTML) };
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
  assert(!s.h().includes('data-larm-alla') && s.h().includes('data-svar="ja"'), 'kan zeus_agarbeslut inte läsas visas ingen larmknapp, men Ja/Nej finns kvar');
  // Ett larm som inte syns i kön (annan rad i zeus_agarbeslut) tas aldrig med.
  s = setup({ kö: ko.slice(0, 1).concat(ko.slice(3)), rader: beslut.map((x) => ({ ...x })) });
  await s.ctx.vyBeslut();
  assert(!s.h().includes('data-larm-alla'), 'bara larm som finns i kön räknas');

  console.log('test-v3-beslut-larm: ok');
})().catch((e) => { console.error(e); process.exit(1); });
