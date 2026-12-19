// Kommandobryggan v3: projektsidans översikt (63c-projekt-oversikt.js, Tobias 2026-12-19 "likt PandaOS", steg 4).
// Överst var projektet står (steg, läge, nästa steg, fyra tal), sedan arbete, beslut och det som händer. Okänt är okänt,
// aldrig 0; listan över beslut svarar inte på något utan öppnar Beslut och pekar ut kortet.
// Körs från test-v3-projektsidor.cjs (require), så att kontrakt.yml inte behöver ändras.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const element = {};
const el = id => (element[id] ||= { id, innerHTML: '', textContent: '', addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
let svar = {};
const fraga = t => {
  const f = []; const k = {
    select: () => k, order: () => k, limit: () => k,
    eq(c, v) { f.push(r => r[c] === v); return k; }, in(c, v) { f.push(r => v.includes(r[c])); return k; },
    then(ok, nej) { const s = svar[t]; return Promise.resolve(s === 'fel' ? { data: null, error: { message: 'nej' } } : { data: (s || []).filter(r => f.every(fn => fn(r))), error: null }).then(ok, nej); },
  }; return k;
};
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fraga, rpc: async () => ({}) }),
  document: { getElementById: el, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.ov=prOversiktHtml;this.steg=prOvStegLage;this.lasArbete=prOvLasArbete;this.rita=ritaBeslut;'
  + 'this.satt=(rader,ga)=>{beslutRader=rader;beslutGaEfter=ga;beslutFilter="zeus";};this.lage=()=>({filter:beslutFilter,valt:beslutValt,efter:beslutGaEfter});', ctx);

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
  svar.agent_tasks = 'fel';
  const halv = await ctx.lasArbete(P);
  assert.strictEqual(halv.ofullstandig, true, 'en källa med läsfel gör listan ofullständig');
  svar.zeus_byggorder = 'fel';
  assert.strictEqual(await ctx.lasArbete(P), null, 'båda källorna med läsfel: okänt');

  // 3. Översikten: tal, okänt som okänt, escaping, beslut som länkar utan svarsknappar.
  const bes = { id: '11111111-1111-4111-8111-111111111111', kalla: 'agarbeslut', niva: 'projekt', project_id: P, projekt: 'Refraim', rubrik: 'Godkänn <plan>', skapad_at: nu, prioritet: 'normal' };
  const o = { lr: lr(), farg: '#f0a24a', publicerad: false, besok: false, antal: 1, arbete: a, hand: [{ tid: nu, rubrik: 'Del 2 <startad>', aktor: 'zeus' }], verifierat: { fel: false, rad: null }, mina: [bes] };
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
  assert.match(h, new RegExp('href="#beslut" data-pr-beslut="' + bes.id + '"'));
  assert.doesNotMatch(h, /data-svar=/, 'översikten svarar inte på beslut');
  const okand = ctx.ov({ ...o, antal: null, arbete: null, verifierat: { fel: true }, hand: [], mina: [], lr: null });
  assert.match(okand, /Beslut som väntar<\/span><b class="dampad">okänt<\/b>/);
  assert.match(okand, /Arbete pågår<\/span><b class="dampad">okänt<\/b>/);
  assert.match(okand, /Verifierad leverans<\/span><b class="dampad">Kunde inte läsas<\/b>/);
  assert.match(okand, /Arbetet kunde inte läsas/);
  assert.match(okand, /Ägarbesluten kunde inte klassas fullständigt/);
  assert.match(okand, /Läget okänt/);
  assert.doesNotMatch(okand, />0<\/b>/, 'okänt blir aldrig 0');
  const halvH = ctx.ov({ ...o, arbete: { rader: [], ofullstandig: true } });
  assert.match(halvH, /Arbete pågår<\/span><b class="dampad">okänt<\/b>/, 'ofullständig läsning utan rader är okänt');

  // 4. Beslut öppnat från projektsidan: alla frågor visas och den valda pekas ut, en gång.
  const z = { ...bes, id: '22222222-2222-4222-8222-222222222222', niva: 'zeus', project_id: null, projekt: null };
  ctx.satt([z, bes], bes.id);
  ctx.rita();
  assert.deepStrictEqual(JSON.parse(JSON.stringify(ctx.lage())), { filter: 'alla', valt: bes.id, efter: null });
  assert.match(el('vy').innerHTML, new RegExp('data-id="' + bes.id + '"'));
  ctx.satt([z], bes.id);
  ctx.rita();
  assert.strictEqual(ctx.lage().filter, 'zeus', 'ett beslut som inte finns i kön ändrar inget filter');
  assert.strictEqual(ctx.lage().efter, null);

  // 5. Källan: projektsidan bygger översikten och behåller det äldre underlaget under "Mer om projektet".
  const src = fs.readFileSync(path.join(__dirname, 'v3/src/js/63-projektsidor.js'), 'utf8');
  assert.match(src, /prOversiktHtml\(\{lr,farg,publicerad,besok,antal,arbete,/);
  assert.match(src, /<details class="pr-mer"><summary>Mer om projektet/);
  console.log('test-v3-projekt-oversikt: ok');
})().catch(e => { console.error(e); process.exit(1); });
