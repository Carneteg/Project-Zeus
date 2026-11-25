// Kommandobryggan v3: Zeus · systemet → Händelser i koden (migration 361, Tobias 2026-11-25: "ja händelseloggen").
// Raderna läses ur de två kontrakterade vyerna med ägarens session, prövas mot kontrakten, visas med tid i svensk tid,
// larmraderna röda överst, filter per part och typ och en dygnssummering. Inga skrivningar och inga nycklar.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'));
const avsnitt = (rubrik) => {
  const i = kod.indexOf('// ---------- ' + rubrik + ' ----------');
  assert(i >= 0, 'avsnittet ' + rubrik + ' finns i den byggda sidan');
  const j = kod.indexOf('\n// ---------- ', i + 10);
  return kod.slice(i, j < 0 ? undefined : j);
};
const kh = avsnitt('v3: Zeus · systemet → Händelser i koden');
assert(!kh.includes('@contract('), 'kontrakten är inbäddade');
const schema = fs.readFileSync(path.join(__dirname, 'v3/src/js/05-schema.js'), 'utf8');
const data = avsnitt('v3: data ur kontrakterade vyer');

// Rutten och vyn.
const rutter = fs.readFileSync(path.join(__dirname, 'v3/src/js/10-rutter.js'), 'utf8');
assert(/\{id:'zeus\/kodhandelser',niva:'zeus',etikett:'Händelser i koden'/.test(rutter), 'fliken finns under Zeus · systemet');
assert(rutter.includes("'zeus/kodhandelser':()=>vyKodhandelser()"), 'fliken ritas av vyKodhandelser');

const T0 = Date.parse('2026-11-25T06:08:43Z');
const iso = (ms) => new Date(ms).toISOString();
let id = 0;
const rad = (x = {}) => ({
  id: ++id, github_id: 'pr:' + (46000000000 + id), tid: iso(T0), repo: 'Carneteg/Project-Zeus', pr: 1000 + id, handelse: 'stangd',
  aktor: 'Carneteg', aktor_part: null, via_app: null, gren: 'codex/x', gren_part: 'codex', gren_kalla: 'prefix', gren_reserv: null,
  head_sha: null, larm: [], mottagen_at: iso(T0), ...x,
});
const dygnRad = (x = {}) => ({ dag: '2026-11-25', handelser: 16, oppnade: 0, stangda: 13, oppnade_igen: 0, mergade: 1, pushar: 2, uppdaterade: 0,
  larm: 14, larm_annan_parts_pr: 0, larm_annan_parts_gren: 1, larm_massstangning: 13, av_claude: 1, av_codex: 0, av_cursor: 1, av_kimi: 0, av_okand: 14, ...x });

function setup(vyer) {
  const anrop = [], noder = new Map(), lyssnare = {};
  const nod = (n) => { if (!noder.has(n)) noder.set(n, { id: n, innerHTML: '' }); return noder.get(n); };
  nod('vy');
  const fraga = (namn) => {
    const q = { namn, steg: [] };
    const svar = () => Promise.resolve(typeof vyer[namn] === 'function' ? vyer[namn]() : vyer[namn] ?? { data: null, error: { message: 'okänd' } });
    for (const m of ['select', 'order', 'limit', 'eq', 'in', 'gte']) q[m] = (...a) => { q.steg.push([m, ...a]); return q; };
    q.then = (ok, fel) => { anrop.push(q); return svar().then(ok, fel); };
    return q;
  };
  const ctx = {
    console, Intl, Date, Promise, Object, Array, Number, String, Error, JSON, Map, Set, RegExp,
    $: (n) => noder.get(n) || null,
    esc: (v) => String(v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])),
    sb: { from: fraga, rpc: () => { throw new Error('ingen rpc i fliken'); } },
    document: { addEventListener: (namn, fn) => { (lyssnare[namn] ||= []).push(fn); } },
  };
  vm.createContext(ctx);
  vm.runInContext(schema + '\n' + data + '\n' + kh + ';this.api={schemaCheck,khTid,khFiltrera,khHtml,vyKodhandelser,KH_V3,get khFilter(){return khFilter;}};', ctx);
  const klick = (attr, varde) => lyssnare.click.forEach((fn) => fn({ target: { closest: () => ({ dataset: attr === 'part' ? { khPart: varde } : { khTyp: varde } }) } }));
  return { api: ctx.api, ctx, anrop, vy: () => noder.get('vy').innerHTML, setVy: (h) => { noder.get('vy').innerHTML = h; }, klick };
}
const ordning = (h, a, b) => { const i = h.indexOf(a), j = h.indexOf(b); assert(i >= 0 && j >= 0, a + ' och ' + b + ' finns'); return i < j; };
(async () => {
  // Svensk tid med sekunder, vinter och sommar, oberoende av datorns tidszon.
  {
    const { api } = setup({});
    assert.equal(api.khTid('2026-11-25T06:08:43Z'), '2026-11-25 07:08:43');
    assert.equal(api.khTid('2026-07-01T10:00:00Z'), '2026-07-01 12:00:00');
    assert.equal(api.khTid('inte en tid'), '–');
  }
  // Händelsen 2026-11-25: 13 stängningar på 5 sekunder (larm), en push med larm, en vanlig push och en merge.
  const massa = Array.from({ length: 13 }, (_, i) => rad({ tid: iso(T0 + Math.round(i * 5 / 12) * 1000), gren: ['claude/a', 'codex/b', 'cursor/c'][i % 3], gren_part: ['claude', 'codex', 'cursor'][i % 3], larm: ['massstangning'] }));
  const pushLarm = rad({ github_id: 'push:1', tid: iso(T0 + 33 * 60000), handelse: 'pushad', pr: null, aktor_part: 'cursor', via_app: 'cursor', gren: 'claude/routning-skriva-353', gren_part: 'claude', larm: ['annan_parts_gren'] });
  const pushOk = rad({ github_id: 'push:2', tid: iso(T0 + 40 * 60000), handelse: 'pushad', pr: null, aktor: '<script>x</script>', aktor_part: 'claude', gren: 'claude/kodhandelser', gren_part: 'claude', gren_kalla: 'uppdrag', gren_reserv: 'codex' });
  const merge = rad({ github_id: 'pr:9', tid: iso(T0 + 50 * 60000), handelse: 'mergad', aktor_part: 'claude', gren: 'cursor/z', gren_part: 'cursor' });
  const rader = [merge, pushOk, pushLarm, ...massa.slice().reverse()];
  { const { api } = setup({}); for (const r of rader) assert(api.schemaCheck(api.KH_V3.rad, r), 'fixturen följer kontraktet'); assert(api.schemaCheck(api.KH_V3.dygn, dygnRad())); }
  {
    const s = setup({ zeus_kodhandelser: { data: rader, error: null }, zeus_kodhandelse_dygn: { data: [dygnRad()], error: null } });
    await s.api.vyKodhandelser();
    const h = s.vy();
    // Bara de två kontrakterade vyerna, nyast först och med tak.
    assert.deepEqual(s.anrop.map((q) => q.namn).sort(), ['zeus_kodhandelse_dygn', 'zeus_kodhandelser']);
    const q = s.anrop.find((x) => x.namn === 'zeus_kodhandelser');
    assert.deepEqual(q.steg[1], ['order', 'tid', { ascending: false }]);
    assert.deepEqual(q.steg.at(-1), ['limit', 500]);
    // Larmen röda överst: 14 larmrader i den röda rutan, före alla andra händelser.
    assert(h.includes('class="fas-kill" role="alert"'), 'larmrutan är röd');
    assert(h.includes('<b>14 händelser med larm.</b>'));
    assert(ordning(h, 'id="khLarm"', 'id="khHandelser"'), 'larmen står överst');
    assert(ordning(h, 'id="khHandelser"', 'id="khDygn"'), 'dygnssummeringen sist');
    const larmdel = h.slice(h.indexOf('id="khLarm"'), h.indexOf('id="khHandelser"'));
    const ovriga = h.slice(h.indexOf('id="khHandelser"'), h.indexOf('id="khDygn"'));
    assert.equal((larmdel.match(/class="kh-larm"/g) || []).length, 14);
    assert.equal((ovriga.match(/data-kh-rad=/g) || []).length, 2, 'bara rader utan larm under Alla händelser');
    assert(!ovriga.includes('class="kh-larm"'));
    assert(ordning(larmdel, 'data-kh-rad="' + pushLarm.id + '"', 'data-kh-rad="' + massa[12].id + '"'), 'nyast först bland larmen');
    assert(larmdel.includes('Fler än en PR stängd inom 10 sekunder av samma aktör'));
    assert(larmdel.includes('Pushade till en annan parts gren'));
    // Tid i svensk tid, PR, gren, vems och vem.
    assert(larmdel.includes('2026-11-25 07:08:43') && larmdel.includes('2026-11-25 07:08:48'));
    assert(larmdel.includes('href="https://github.com/Carneteg/Project-Zeus/pull/' + massa[0].pr + '"'));
    assert(larmdel.includes('Carneteg <span class="dampad">via cursor</span> <span class="chip">Cursor</span>'));
    assert(larmdel.includes('<span class="chip hog">okänd part</span>'), 'okänd part syns');
    assert(ovriga.includes('enligt uppdragsraden, reserv Codex'));
    assert(ovriga.includes('&lt;script&gt;x&lt;/script&gt;') && !h.includes('<script>x'), 'aktören escapas');
    // Dygnssummeringen.
    assert(h.includes('<td>2026-11-25</td>') && h.includes('<span class="chip fel">14</span>'));
    // Filter per part: Cursor gjorde det eller äger grenen.
    s.klick('part', 'cursor');
    let f = s.vy();
    assert.equal(s.api.khFilter.part, 'cursor');
    const synliga = (x) => (x.match(/data-kh-rad="(\d+)"/g) || []).map((m) => Number(m.match(/\d+/)[0])).sort((a, b) => a - b);
    const vantat = rader.filter((r) => r.aktor_part === 'cursor' || r.gren_part === 'cursor').map((r) => r.id).sort((a, b) => a - b);
    assert.deepEqual(synliga(f), vantat);
    assert(f.includes('data-kh-part="cursor" aria-pressed="true"'));
    // Och per typ: bara pushar.
    s.klick('typ', 'pushad');
    f = s.vy();
    assert.deepEqual(synliga(f), [pushLarm.id]);
    s.klick('part', 'okand'); s.klick('typ', 'alla');
    assert.deepEqual(synliga(s.vy()), massa.map((r) => r.id).sort((a, b) => a - b));
    s.klick('part', 'alla'); s.klick('typ', 'mergad');
    f = s.vy();
    assert.deepEqual(synliga(f), [merge.id]);
    assert(f.includes('Inga larm bland de visade händelserna.'));
  }
  // En rad som inte följer kontraktet visas aldrig som om den vore rätt.
  {
    const s = setup({ zeus_kodhandelser: { data: [rad({ handelse: 'raderad' })], error: null }, zeus_kodhandelse_dygn: { data: [], error: null } });
    await s.api.vyKodhandelser();
    assert(s.vy().includes('Händelserna kunde inte läsas.') && !s.vy().includes('data-kh-rad'));
    assert(s.vy().includes('Inga händelser än.'));
  }
  // Ett fel i dygnet stoppar inte raderna, och ett okänt larm godtas inte.
  {
    const s = setup({ zeus_kodhandelser: { data: [rad({ larm: ['massstangning'] })], error: null }, zeus_kodhandelse_dygn: { data: null, error: { message: 'nekad' } } });
    await s.api.vyKodhandelser();
    assert(s.vy().includes('Dygnssummeringen kunde inte läsas.') && s.vy().includes('class="kh-larm"'));
    const t = setup({ zeus_kodhandelser: { data: [rad({ larm: ['okant'] })], error: null }, zeus_kodhandelse_dygn: { data: [], error: null } });
    await t.api.vyKodhandelser();
    assert(t.vy().includes('Händelserna kunde inte läsas.'));
  }
  // Ett sent svar ritar aldrig över ett nyare.
  {
    let slapp;
    const sen = new Promise((r) => { slapp = r; });
    let forsta = true;
    const s = setup({
      zeus_kodhandelser: () => (forsta ? (forsta = false, sen) : { data: [rad({ aktor: 'nyare' })], error: null }),
      zeus_kodhandelse_dygn: { data: [], error: null },
    });
    const a = s.api.vyKodhandelser();
    await s.api.vyKodhandelser();
    slapp({ data: [rad({ aktor: 'äldre' })], error: null });
    await a;
    assert(s.vy().includes('nyare') && !s.vy().includes('äldre'));
  }
  // Granskningen M1: ett sent svar eller ett filterklick ritar aldrig över en annan vy.
  {
    let slapp;
    const sen = new Promise((r) => { slapp = r; });
    const s = setup({ zeus_kodhandelser: () => sen, zeus_kodhandelse_dygn: { data: [], error: null } });
    s.ctx.aktuellRutt = { id: 'zeus/kodhandelser' };
    const p = s.api.vyKodhandelser();
    s.ctx.aktuellRutt = { id: 'zeus' };
    s.setVy('ANNAN VY');
    slapp({ data: [rad()], error: null });
    await p;
    assert.equal(s.vy(), 'ANNAN VY', 'sent svar ritade över en annan vy');
    s.klick('part', 'codex');
    assert.equal(s.vy(), 'ANNAN VY', 'filterklick ritade över en annan vy');
    s.ctx.aktuellRutt = { id: 'zeus/kodhandelser' };
    await s.api.vyKodhandelser();
    assert(s.vy().includes('data-kh-rad'), 'öppen flik ritas');
  }
  // Gemini (b): saknade rader (undefined) visas som läsfel, aldrig som ett krasch eller en tom lista.
  {
    const { api } = setup({});
    for (const d of [{ dygn: [] }, { rader: undefined, dygn: [] }, null, undefined]) {
      const h = api.khHtml(d);
      assert(h.includes('Händelserna kunde inte läsas.') && !h.includes('data-kh-rad'));
    }
  }
  // Gemini (a): Kimi är inte part sedan 2026-11-22 men har egen kolumn i dygnet och slås aldrig ihop med okänd part.
  {
    const { api } = setup({});
    const h = api.khHtml({ rader: [rad({ aktor_part: 'kimi', gren: 'kimi/x', gren_part: 'kimi' })], dygn: [dygnRad({ av_kimi: 3, av_okand: 5 })] });
    assert(h.includes('<th class="num">Kimi (utgått)</th><th class="num">Okänd part</th>'));
    assert(/<td class="num">3<\/td><td class="num">5<\/td><\/tr>/.test(h), 'Kimi och okänd part i var sin kolumn');
    assert(h.includes('Kimi (utgått 2026-11-22)'));
    assert(!h.includes('data-kh-part="kimi"'), 'Kimi har inget filter');
  }
  // Inga skrivningar, inga RPC:er och ingen nyckel i avsnittet.
  assert(!/sb\.rpc|\.insert\(|\.update\(|\.delete\(|service_role|sb_secret_/.test(kh));
  console.log('test-v3-kodhandelser: ok');
})().catch((e) => { console.error(e); process.exit(1); });
