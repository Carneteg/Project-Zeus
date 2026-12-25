// Kommandobryggan v3: Agenter (66b-agenter.js, mockup v7, Tobias 2026-12-19 "likt PandaOS", steg 2). En ruta per
// AI-modell ur Växelns anropslogg med läge, dagens anrop och kostnad, dagens logg och en sida per modell. Samma regler
// som Idag: hoppad är inget arbete, kostnad bara för avslutade anrop (klar, fel), okänt visas som okänt, aldrig 0.
process.env.TZ = 'Europe/Stockholm';
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const el = () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}), rpc: async () => ({}) }),
  document: { getElementById: el, addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }), querySelectorAll: () => [] },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.lista=agentLista;this.sida=agenterHtml;this.en=agentHtml;this.tolka=tolkaHash;this.GRANS=AGENT_GRANS;', ctx);

// Tiderna räknas mot NU, som skickas till alla anrop (lägena och dagens gräns räknas mot samma tidpunkt). Texten
// "senast … sedan" räknas mot den riktiga klockan och prövas inte här. Raderna ligger 1–3 minuter bakåt; strax efter
// midnatt hoppas provet över, eftersom de då skulle vara från i går.
const NU = Date.now();
const iso = minFore => new Date(NU - minFore * 60000).toISOString();
const rad = (provider, status, minFore, kostnad_sek, klass = 'skriva', model = 'm') => ({ provider, model, klass, status, kostnad_sek, created_at: iso(minFore), updated_at: iso(minFore) });
const idagMin = Math.min(4, Math.floor((NU - new Date(new Date(NU).setHours(0, 0, 0, 0)).getTime()) / 60000) - 1);
if (idagMin < 3) { console.log('test-v3-agenter: hoppar över (för nära midnatt)'); process.exit(0); }

const rader = [
  rad('anthropic', 'reserverad', 1, 3.4, 'granska', 'claude-opus'),   // pågår: reservationens maxbelopp, ingen kostnad
  rad('anthropic', 'klar', 2, 1.25, 'koda-liten'),
  rad('anthropic', 'fel', 3, 0.25, 'koda-liten'),
  rad('openai', 'osaker', 3, 2, 'skriva', 'gpt'),
  rad('openai', 'klar', 3, 0.5),
  rad('moonshot', 'hoppad', 1, 9),                                       // inget arbete: syns inte
];

// 1. Listan: en post per modell, läge, dagens antal och kostnad bara för klar och fel.
const l = ctx.lista(rader, NU);
const per = Object.fromEntries(l.map(x => [x.provider, x]));
assert.strictEqual(JSON.stringify(l.map(x => x.provider).sort()), JSON.stringify(['anthropic', 'openai']), 'hoppad syns inte');
assert.strictEqual(per.anthropic.lage, 'arbetar');
assert.strictEqual(per.anthropic.idagAntal, 3);
assert.strictEqual(per.anthropic.kostnad.summa, 1.5, '1,25 + 0,25; reservationens 3,40 räknas inte');
assert.strictEqual(per.anthropic.kostnad.reserverat, 3.4);
assert.strictEqual(per.openai.kostnad.summa, 0.5, 'osäkert utfall räknas inte');

// 2. Sidan: rutor med länk per modell, puls bara när den arbetar, loggen i dag med status i klartext.
const s = ctx.sida(rader, NU);
assert.match(s, /href="#agenter\/anthropic"/);
assert.match(s, /href="#agenter\/openai"/);
assert.strictEqual((s.match(/ay-nod-puls/g) || []).length, 1, 'puls bara på den som arbetar');
assert.match(s, /I dag: 3 anrop · 1,50 kr/);
assert.match(s, /Loggen i dag/);
assert.match(s, /osäkert utfall/);
assert.match(s, />reserverat</, 'pågående anrop visar reserverat, inte ett belopp');
assert.doesNotMatch(s, /Kimi/, 'hoppad syns inte i loggen');
assert.doesNotMatch(s, /<button/, 'sidan styr ingenting');

// 3. En modell: tre rutor, uppgifter i dag och dess logg.
const e = ctx.en(rader, 'anthropic', NU);
assert.match(e, /<h2 id="agentRubrik">Claude<\/h2>/);
assert.match(e, /Anrop i dag<\/span><b>3<\/b>/);
assert.match(e, /Kostnad i dag<\/span><b>1,50 kr<\/b>/);
assert.match(e, /Kostnaden gäller avslutade anrop\. 1 anrop pågår och har ingen kostnad ännu\./);
assert.match(e, /<span>kodar \(liten ändring\)<\/span><b>2<\/b>/);
assert.match(e, /Det här har Claude gjort i dag/);
assert.doesNotMatch(e, /gpt/, 'bara den modellens rader');
assert.match(ctx.en(rader, 'mistral', NU), /har inga anrop/);

// 3b. Okänd kostnad visas aldrig som 0 kr: osäkert utfall och avslutade anrop utan läsbart belopp sägs ut.
const okand = [rad('deepseek', 'osaker', 2, 5), rad('mistral', 'klar', 2, 'abc')];
const so = ctx.sida(okand, NU);
assert.match(so, /I dag: 1 anrop · okänd</, 'bara osaker: kostnaden är okänd');
assert.doesNotMatch(so, /anrop · 0 kr</);
const eo = ctx.en(okand, 'deepseek', NU);
assert.match(eo, /Kostnad i dag<\/span><b>okänd<\/b>/);
assert.match(eo, /1 anrop har okänd kostnad/);
assert.match(eo, /osäkert utfall<\/span><span class="dampad ag-kr">kostnad okänd</, 'loggraden säger okänd kostnad, inte reserverat');
assert.match(ctx.en(okand, 'mistral', NU), /Kostnad i dag<\/span><b>okänd<\/b>/, 'klar utan läsbart belopp');
const blandat = ctx.en([rad('mistral', 'klar', 2, 0.5), rad('mistral', 'klar', 3, null)], 'mistral', NU);
assert.match(blandat, /Kostnad i dag<\/span><b>minst 0,50 kr<\/b>/, 'blandat: den kända summan är ett golv');

// 3c. En reservation äldre än 15 minuter pågår inte (Idags regel): den sägs inte avslutad och räknas inte som pågående.
if (NU - new Date(new Date(NU).setHours(0, 0, 0, 0)).getTime() > 18 * 60000) {
  const gammal = [rad('anthropic', 'reserverad', 16, 3), rad('anthropic', 'klar', 17, 1)];
  const lg = ctx.lista(gammal, NU)[0];
  assert.strictEqual(lg.pagar, 0, 'gammal reservation pågår inte');
  assert.strictEqual(lg.ejAvslutat, 1);
  const eg = ctx.en(gammal, 'anthropic', NU);
  assert.doesNotMatch(eg, /pågår/, 'varken loggen eller texten säger pågår');
  assert.match(eg, /1 anrop är inte avslutat och har ingen kostnad ännu\./);
  assert.match(eg, /data-status="inte-avslutat">inte avslutat<\/span>/, 'egen markör, inte grön som pågår');
}

// 4. Okänt när loggen inte går att läsa, aldrig 0 kr.
for (const h of [ctx.sida(null), ctx.en(null, 'anthropic')]) {
  assert.match(h, /kunde inte läsas, så agenternas läge, arbete och kostnad är okända/);
  assert.doesNotMatch(h, /0 kr/);
}

// 5. Taket: når läsningen taket och alla rader är från i dag blir antal och kostnad golv.
const full = Array.from({ length: ctx.GRANS }, () => rad('openai', 'klar', 2, 0.01));
assert.match(ctx.sida(full, NU), /I dag: minst 1000 anrop · minst /);

// 6. Adressen: #agenter/<leverantör> tas emot bara som enkelt namn; annat ger listan.
assert.strictEqual(ctx.tolka('#gammal/agenter/anthropic').detalj.id, 'anthropic');
assert.strictEqual(ctx.tolka('#gammal/agenter').rutt.id, 'agenter');
assert.notStrictEqual(ctx.tolka('#gammal/agenter/<img>').rutt.id, 'agenter');
assert.match(ctx.en(rader, 'x"><b>', NU), /x&quot;&gt;&lt;b&gt;/, 'namnet escapas');

console.log('test-v3-agenter: ok');
