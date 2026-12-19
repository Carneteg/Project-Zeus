// Kommandobryggan v3: Idag i arbetsytan steg 3 (66-idag.js, Tobias 2026-12-14 "bra, kör på!" på mockupen).
// "Modellerna just nu" visar när modellerna arbetar, med puls, och när de senast var aktiva (Tobias 2026-12-13:
// "viktigt att visa när ai modellerna är aktiva med liv eller puls och när de senast var aktiva"). Källan är Växelns
// anropslogg zeus_vaxel_log. Överhoppade anrop (hoppad) är inget arbete. En reservation äldre än 15 minuter pågår inte.
// "Händer nu" visar de senaste raderna ur zeus_handelselogg. Kan en källa inte läsas står det, aldrig en tom lista.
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
vm.runInContext(kod + ';this.ofLage=ofLage;this.modeller=idagModeller;this.modellerHtml=idagModellerHtml;this.handerHtml=idagHanderHtml;this.pos=idagKartaPos;', ctx);

const NU = Date.parse('2026-12-14T12:00:00Z');
const iso = minFore => new Date(NU - minFore * 60000).toISOString();
const rad = (provider, status, minFore, model = 'm') => ({ provider, model, status, created_at: iso(minFore), updated_at: iso(minFore) });

// 1. Lägen: pågående reservation = arbetar; aktivitet inom 10 min = nyss; äldre = vilar. hoppad räknas inte.
const m = ctx.modeller([
  rad('anthropic', 'reserverad', 2, 'claude-opus'),
  rad('anthropic', 'klar', 30),
  rad('deepseek', 'klar', 5, 'deepseek-chat'),
  rad('openai', 'klar', 120, 'gpt'),
  rad('openai', 'reserverad', 40),          // gammal reservation: pågår inte
  rad('moonshot', 'hoppad', 1),             // överhoppat: inget arbete, syns inte alls
  rad('gemini_aistudio', 'klar', 60 * 30),  // äldre än ett dygn
], NU);
const per = Object.fromEntries(m.map(x => [x.provider, x]));
assert.strictEqual(JSON.stringify(m.map(x => x.provider)), JSON.stringify(['anthropic', 'deepseek', 'openai', 'gemini_aistudio']), 'sorterat på senast aktiv, utan hoppad');
assert.strictEqual(per.anthropic.lage, 'arbetar');
assert.strictEqual(per.anthropic.namn, 'Claude');
assert.strictEqual(per.anthropic.modell, 'claude-opus', 'modellen ur det senaste anropet');
assert.strictEqual(per.deepseek.lage, 'nyss');
assert.strictEqual(per.openai.lage, 'vilar', 'en reservation äldre än 15 min räknas inte som arbete');
assert.strictEqual(per.openai.senastIso, iso(40));
assert.strictEqual(per.anthropic.dygn, 2);
assert.strictEqual(per.gemini_aistudio.dygn, 0, 'äldre än ett dygn räknas inte i dygnet');
assert.ok(!per.moonshot, 'hoppad är inget arbete');
// Trasiga rader faller bort i stället för att krascha.
assert.strictEqual(ctx.modeller([null, { provider: 'x', status: 'klar', created_at: 'inte en tid' }, { status: 'klar', created_at: iso(1) }], NU).length, 0);

// 2. Html (räknar mot klockan nu): puls och läge per modell, "okänt" när loggen inte kunde läsas, tom lista med egen text.
const radNu = (provider, status, minFore) => ({ provider, model: 'm', status, created_at: new Date(Date.now() - minFore * 60000).toISOString(), updated_at: new Date(Date.now() - minFore * 60000).toISOString() });
const h = ctx.modellerHtml([radNu('anthropic', 'reserverad', 0), radNu('deepseek', 'klar', 60 * 5)]);
assert.match(h, /<div class="ay-karta ay-karta-(glest|tat)"/, 'modellerna som karta runt Zeus (mockup v7)');
assert.match(h, /<li class="ay-nod" data-lage="arbetar"[^>]*><span class="ay-nod-cirkel"[^>]*><span class="ay-nod-puls"/, 'en modell som arbetar pulserar');
assert.strictEqual((h.match(/class="ay-flod"/g) || []).length, 3, 'flöden bara från modellen som arbetar');
assert.doesNotMatch(h.slice(h.indexOf('class="ay-nod" data-lage="vilar"')), /ay-nod-puls/, 'en vilande modell pulserar inte');
assert.match(h, /1 modell arbetar/, 'navet säger hur många som arbetar');
assert.strictEqual((h.match(/<line /g) || []).length, 2, 'en linje per modell');
assert.match(h, /Arbetar nu/);
assert.match(h, /Vilar · senast /);
assert.match(ctx.modellerHtml(null), /kunde inte läsas, så modellernas läge är okänt/);
assert.doesNotMatch(ctx.modellerHtml(null), /ay-live/, 'ingen live-prick när loggen inte kunde läsas');
assert.match(h, /max-width:calc\(/, 'noden begränsas till utrymmet på sin sida');
assert.match(ctx.modellerHtml([rad('moonshot', 'hoppad', 1)]), /Inga anrop i loggen/);
assert.ok(!ctx.modellerHtml([{ ...rad('<b>x</b>', 'klar', 1), model: '<i>y</i>' }]).match(/<b>x<\/b>|<i>y<\/i>/), 'namn och modell escapas');

// 2b. Taket: når svaret taket inom ett dygn är antalet ett golv ("minst"); under taket är det exakt.
const full = Array.from({ length: 500 }, (_, i) => radNu('anthropic', 'klar', 1 + i));
assert.match(ctx.modellerHtml(full), /minst 500 anrop senaste dygnet/);
assert.match(ctx.modellerHtml(full), /antalen är golv/);
assert.doesNotMatch(ctx.modellerHtml(full.slice(0, 499)), /minst /);
const gammal = Array.from({ length: 500 }, (_, i) => radNu('anthropic', 'klar', i * 5));
assert.doesNotMatch(ctx.modellerHtml(gammal), /minst /, 'äldsta raden äldre än ett dygn: dygnet är helt läst');

// 3. Händer nu.
const hn = ctx.handerHtml([{ tid: iso(3), niva: 'zeus', rubrik: 'Bygge klart', aktor: 'zeus' }, { tid: iso(8), niva: 'projekt', typ: 'deploy', rubrik: '<script>' }]);
assert.match(hn, /<ol class="ay-flode">/);
assert.match(hn, /Bygge klart/);
assert.ok(!hn.includes('<script>'), 'rubriken escapas');
assert.match(ctx.handerHtml(null), /kunde inte läsas, så det som händer nu är okänt/);
assert.match(ctx.handerHtml([]), /Inga händelser i loggen/);
assert.match(ctx.handerHtml([{ niva: 'zeus', rubrik: 'x', aktor: 'zeus', tid: null }]), /tid okänd/);
// 4. Områdessidorna (steg 4): utan läsfel står bara talen; vid läsfel står felraderna kvar som en synlig varning.
const lugn = ctx.ofLage([], [['kostnad', 5]], false);
assert.match(lugn, /<h2>Läget i dag<\/h2>/);
assert.doesNotMatch(lugn, /<ul/, 'inga standardrader när allt är läst');
const fel = ctx.ofLage(['Vissa källor kunde inte läsas (x).'], [['kostnad', null]], true);
assert.match(fel, /<div class="of-varning" role="status"><ul><li>Vissa källor kunde inte läsas/, 'rollen på ett omslutande element, listan behåller sin semantik');
assert.match(fel, /<strong>okänt<\/strong>/, 'okänt tal, aldrig 0');
assert.match(ctx.ofLage(['x'], []), /of-varning/, 'standardvärdet visar varningen');
// 3. Gränsen för listläget beror på antalet modeller (granskningen av #1664): högst fyra = glest (lista under 820 px
// kartbredd), fler = tätt (lista under 1050 px). Två modeller ovan är glest; fem är tätt.
assert.match(h, /class="ay-karta ay-karta-glest"/);
const fem = ctx.modellerHtml(['anthropic', 'openai', 'deepseek', 'mistral', 'moonshot'].map(p => radNu(p, 'klar', 3)));
assert.match(fem, /class="ay-karta ay-karta-tat"/);
const css = html;
assert.match(css, /@container \(max-width:1050px\)\{\n \.ay-karta\.ay-karta-tat\{/, 'tät karta blir lista under 1050 px');
assert.match(css, /@container \(max-width:820px\)\{\n \.ay-karta\.ay-karta-glest\{/, 'gles karta blir lista under 820 px');
// En gles karta står bredvid sidokorten och är smalare: sidonoderna står 17 % från mitten i stället för 28 %, så att
// texten får plats (granskningen av #1664). Höger nod av fyra: x = 50 + 17; av fem (tät) ligger den första till höger på 28 %.
assert.strictEqual(ctx.pos(1, 4).x, 67);
assert.strictEqual(ctx.pos(3, 4).x, 33);
assert.strictEqual(ctx.pos(1, 5).x, +(50 + 28 * Math.cos(-Math.PI / 2 + 2 * Math.PI / 5)).toFixed(2));
console.log('test-v3-idag-levande: OK');
