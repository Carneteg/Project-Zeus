// Kommandobryggan v3: Hem · självständighet (migration 364, Tobias 2026-11-25: "ja enig, kör på detta", punkt 4).
// Kortet överst på Hem läser vyn zeus_sjalvstandighet_dygn med ägarens session, bara genom bakgrundsslingan (högst var
// 5:e minut, bara när Hem är öppen och fliken syns), prövar varje rad mot kontraktet och visar dygnets siffror. Provet
// kör den byggda sidans avsnitt i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'));
const avsnitt = (rubrik) => {
  const i = kod.indexOf('// ---------- ' + rubrik + ' ----------');
  assert(i >= 0, 'avsnittet ' + rubrik + ' finns i den byggda sidan');
  const j = kod.indexOf('\n// ---------- ', i + 10);
  return kod.slice(i, j < 0 ? undefined : j);
};
const sj = avsnitt('v3: Hem · självständighet');
assert(!sj.includes('@contract('), 'kontraktet är inbäddat');
const schema = fs.readFileSync(path.join(__dirname, 'v3/src/js/05-schema.js'), 'utf8');
const data = avsnitt('v3: data ur kontrakterade vyer');
const mc = avsnitt('v3: Mission Control, delade delar (O9, #496)');
const kontrakt = JSON.parse(fs.readFileSync(path.join(__dirname, '../contracts/views/zeus_sjalvstandighet_dygn.row.schema.json'), 'utf8'));
const mig = fs.readFileSync(path.join(__dirname, '../supabase/migrations/364_arbetsfordelare.sql'), 'utf8');
const hem = fs.readFileSync(path.join(__dirname, 'v3/src/js/40-hem.js'), 'utf8');
const atkomst = JSON.parse(fs.readFileSync(path.join(__dirname, '../contracts/sites-access.json'), 'utf8'));

const rad = (x = {}) => ({ dag: '2026-11-25', skapade: 17, klara: 10, fallerade: 5, avbrutna: 0, andel_fel: 0.333, tomma_platsminuter: 4100, platser: 4,
  agarbeslut: 3, zeus_beslut: 9, andel_zeus_beslut: 0.75, kostnad_modeller_sek: 41.5, kostnad_moln_sek: 2.25, kostnad_sek: 43.75, ...x });

function setup(vyer, { rutt = 'hem', dold = false } = {}) {
  const anrop = [], noder = new Map(), slingor = [];
  const nod = (n) => { if (!noder.has(n)) noder.set(n, { id: n, innerHTML: '', outerHTML: '', hidden: false }); return noder.get(n); };
  nod('app').hidden = dold;
  const fraga = (namn) => {
    const q = { namn, steg: [] };
    const svar = () => Promise.resolve(typeof vyer[namn] === 'function' ? vyer[namn]() : vyer[namn] ?? { data: null, error: { message: 'okänd' } });
    for (const m of ['select', 'order', 'limit', 'eq', 'in', 'gte']) q[m] = (...a) => { q.steg.push([m, ...a]); return q; };
    q.then = (ok, fel) => { anrop.push(q); return svar().then(ok, fel); };
    return q;
  };
  const ctx = {
    console, Intl, Date, Promise, Object, Array, Number, String, Error, JSON, Map, Set, RegExp, Math,
    $: (n) => noder.get(n) || null,
    esc: (v) => String(v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])),
    sb: { from: fraga, rpc: () => { throw new Error('ingen rpc i kortet'); } },
    document: { addEventListener() {} },
    LASRYTM: { VY_MS: 30000, BAKGRUND_MS: 300000 },
    lasSlinga: (namn, ms, kor) => { const s = { namn, ms, kor }; slingor.push(s); return s; },
    aktuellRutt: { id: rutt },
  };
  vm.createContext(ctx);
  vm.runInContext(schema + '\n' + data + '\n' + mc + '\n' + sj + ';this.api={schemaCheck,hemSjalvKort,lasSjalvstandighet,HEM_SJALV_SCHEMA,get hemSjalv(){return hemSjalv;}};', ctx);
  return { api: ctx.api, ctx, anrop, slingor, nod };
}

(async () => {
  // Kontraktet: samma kolumner som vyn i 364, och vyn är tillåten för sidan.
  {
    const kolumner = mig.slice(mig.indexOf('create or replace view public.zeus_sjalvstandighet_dygn'), mig.indexOf("comment on view public.zeus_sjalvstandighet_dygn"));
    const sista = kolumner.slice(kolumner.lastIndexOf('\nselect dag,'));
    for (const k of kontrakt.required) assert(new RegExp('\\b' + k + '\\b').test(sista), 'kolumnen ' + k + ' finns i vyns slutliga select');
    assert.equal(kontrakt.additionalProperties, false);
    assert(atkomst.tables.includes('zeus_sjalvstandighet_dygn'), 'vyn står i sites-access.json');
    const { api } = setup({});
    assert(api.schemaCheck(api.HEM_SJALV_SCHEMA, rad()), 'fixturen följer kontraktet');
    assert(api.schemaCheck(api.HEM_SJALV_SCHEMA, rad({ andel_fel: null, andel_zeus_beslut: null })), 'andelarna får vara null');
    assert(!api.schemaCheck(api.HEM_SJALV_SCHEMA, rad({ skapade: -1 })), 'negativt antal nekas');
    assert(!api.schemaCheck(api.HEM_SJALV_SCHEMA, { ...rad(), okand: 1 }), 'okänd kolumn nekas');
  }
  // Läsrytmen: en enda bakgrundsslinga på 5 minuter, som bara läser när Hem är öppen och fliken visar appen.
  {
    const s = setup({ zeus_sjalvstandighet_dygn: { data: [rad()], error: null } });
    assert.equal(s.slingor.length, 1, 'en slinga');
    assert.equal(s.slingor[0].namn, 'sjalvstandighet');
    assert.equal(s.slingor[0].ms, 300000, 'LASRYTM.BAKGRUND_MS');
    assert(/lasSlinga\('sjalvstandighet',LASRYTM\.BAKGRUND_MS,/.test(sj), 'slingan använder LASRYTM.BAKGRUND_MS');
    for (const [rutt, dold] of [['cockpit', false], ['beslut', false], ['hem', true]]) {
      const t = setup({ zeus_sjalvstandighet_dygn: { data: [rad()], error: null } }, { rutt, dold });
      assert.equal(t.slingor[0].kor(), undefined, rutt + (dold ? ' (dold)' : '') + ': slingan avstår');
      assert.equal(t.anrop.length, 0);
    }
    const p = s.slingor[0].kor();
    assert(p && typeof p.then === 'function', 'på Hem läser slingan');
    await p;
    assert.deepEqual(s.anrop.map((q) => q.namn), ['zeus_sjalvstandighet_dygn']);
    assert.deepEqual(s.anrop[0].steg, [['select', '*'], ['order', 'dag', { ascending: false }], ['limit', 14]]);
  }
  // Hem ritar kortet överst ur det senast lästa, utan egen läsning.
  {
    assert(hem.includes("h=hemSjalvKort()+'<div class=\"matrad\">'"), 'kortet står först på Hem');
    assert(!hem.includes('lasSjalvstandighet('), 'Hem läser inte vyn vid omritning');
    const s = setup({});
    assert(s.api.hemSjalvKort().includes('Måttet läses'), 'före första läsningen');
  }
  // Dygnets siffror, i går som jämförelse och 14 dygn.
  {
    const rader = [rad(), rad({ dag: '2026-11-24', skapade: 15, klara: 9, fallerade: 6, andel_fel: 0.4, tomma_platsminuter: 5000, zeus_beslut: 4, agarbeslut: 6, andel_zeus_beslut: 0.4, kostnad_sek: 30, kostnad_modeller_sek: 30, kostnad_moln_sek: 0 })];
    const s = setup({ zeus_sjalvstandighet_dygn: { data: rader.slice().reverse(), error: null } });
    s.nod('hemSjalv');
    await s.slingor[0].kor();
    const h = s.api.hemSjalvKort();
    assert(h.includes('id="hemSjalv"') && h.includes('Självständighet i dag') && h.includes('2026-11-25'), 'rubrik och dygn');
    assert(h.includes('data-mc-tal="hem-sjalv-skapade" data-mc-varde="17"'), 'uppdrag skapade');
    assert(h.includes('klara 10 · fallerade 5 · i går 15'), 'klara, fallerade och i går');
    assert(h.includes('data-mc-tal="hem-sjalv-fel" data-mc-varde="33"'), 'andel fel i procent');
    assert(h.includes('i går 40 %'), 'andel fel i går');
    assert(h.includes('data-mc-tal="hem-sjalv-tomma" data-mc-varde="4100"') && h.includes('av 4 byggplatser'), 'tomma platsminuter');
    assert(h.includes('data-mc-tal="hem-sjalv-beslut" data-mc-varde="9"') && h.includes('ägarbeslut 3 · Zeus andel 75 %'), 'beslut');
    assert(h.includes('data-mc-tal="hem-sjalv-kostnad" data-mc-varde="43.75"'), 'kostnad');
    assert(h.includes('14 dygn: 19 klara, 11 fallerade.'), 'summan över dygnen');
    assert(s.nod('hemSjalv').outerHTML.includes('Självständighet i dag'), 'kortet ritas om på plats efter läsningen');
  }
  // Uppdrag som arbetsfördelaren (364) avbröt visas i dygnets siffror; en rad utan kolumnen följer inte kontraktet.
  {
    const s = setup({ zeus_sjalvstandighet_dygn: { data: [rad({ avbrutna: 2 })], error: null } });
    await s.slingor[0].kor();
    assert(s.api.hemSjalvKort().includes('klara 10 · fallerade 5 · avbrutna 2'), 'avbrutna visas');
    const utan = rad(); delete utan.avbrutna;
    assert(!s.api.schemaCheck(s.api.HEM_SJALV_SCHEMA, utan), 'kolumnen avbrutna krävs');
  }
  // Ingen avslutad uppgift: andelen är okänd, inte noll.
  {
    const s = setup({ zeus_sjalvstandighet_dygn: { data: [rad({ klara: 0, fallerade: 0, andel_fel: null, andel_zeus_beslut: null })], error: null } });
    await s.slingor[0].kor();
    const h = s.api.hemSjalvKort();
    assert(h.includes('inga avslutade uppdrag ännu') && h.includes('data-mc-tal="hem-sjalv-fel" data-mc-varde="">–<'), 'okänd andel visas som –');
    assert(h.includes('Zeus andel –'));
  }
  // En rad som inte följer kontraktet, eller ett fel från databasen: inget visas som siffror, slingan får felet (backoff).
  for (const svar of [{ data: [{ ...rad(), skapade: '17' }], error: null }, { data: null, error: { message: '522' } }]) {
    const s = setup({ zeus_sjalvstandighet_dygn: svar });
    let kastade = false;
    await s.slingor[0].kor().catch(() => { kastade = true; });
    assert(kastade, 'felet går vidare till slingan');
    assert(s.api.hemSjalvKort().includes('Måttet kunde inte läsas just nu'));
    assert(!s.api.hemSjalvKort().includes('data-mc-tal'));
  }
  // Text från databasen escapas.
  {
    const s = setup({ zeus_sjalvstandighet_dygn: { data: [rad()], error: null } });
    await s.slingor[0].kor();
    assert(!/<script/i.test(s.api.hemSjalvKort()));
  }
  console.log('test-v3-sjalvstandighet: ok');
})().catch((e) => { console.error(e); process.exit(1); });
