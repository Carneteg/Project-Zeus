// Kommandobryggan v3: Idag, korten "Pågår nu" och "Kostnad i dag" bredvid kartan (66-idag.js, Tobias 2026-12-19
// "vad kan vi göra mer för att det skall bli likt PandaOS?", mockup v7). Bara verkliga värden ur Växelns anropslogg:
// pågående = reserverat anrop yngre än 15 min; kostnad = summan av kostnad_sek för avslutade anrop (klar, fel) sedan
// midnatt i webbläsarens lokala tid (provet sätter svensk tid). Växeln skriver reservationens maxbelopp redan vid
// reservationen, så pågående anrop räknas för sig som reserverat; osäkert utfall och avslutade anrop utan läsbart belopp
// har okänd debitering. Okänt visas som okänt eller "minst", aldrig 0 kr, och når läsningen taket blir summan ett golv.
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
vm.runInContext(kod + ';this.pagar=idagPagar;this.pagarHtml=idagPagarHtml;this.kostnad=idagKostnad;this.kostnadHtml=idagKostnadHtml;', ctx);

// 12:00 svensk tid; midnatt = 23:00Z dagen före.
const NU = Date.parse('2026-12-19T11:00:00Z');
const iso = minFore => new Date(NU - minFore * 60000).toISOString();
const rad = (provider, status, minFore, kostnad_sek = null, klass = 'skriva') => ({ provider, model: 'm', klass, status, kostnad_sek, created_at: iso(minFore), updated_at: iso(minFore) });

// 1. Pågår nu: bara reserverade anrop yngre än 15 min, äldst först. hoppad och gamla reservationer räknas inte.
const p = ctx.pagar([
  rad('anthropic', 'reserverad', 2, null, 'granska'),
  rad('openai', 'reserverad', 9, null, 'koda-liten'),
  rad('deepseek', 'reserverad', 40),   // för gammal
  rad('moonshot', 'hoppad', 1),        // inget arbete
  rad('openai', 'klar', 20, 0.5),
  rad('anthropic', 'fel', 30, 0.01),
  rad('anthropic', 'klar', 50, 0.2),
  rad('anthropic', 'klar', 70, 0.2),
], NU);
assert.strictEqual(JSON.stringify(p.pagar.map(r => r.provider)), JSON.stringify(['openai', 'anthropic']), 'pågående, äldst först');
assert.strictEqual(JSON.stringify(p.senast.map(r => r.status)), JSON.stringify(['klar', 'fel', 'klar']), 'senast gjort: tre senaste avslutade, utan hoppad och reserverade');

const ph = ctx.pagarHtml([rad('anthropic', 'reserverad', 2, null, 'granska'), rad('openai', 'klar', 20, 0.5, 'koda-liten')], NU);
assert.match(ph, /<b>Claude granskar<\/b>/, 'modell och uppgift i klartext');
assert.match(ph, /<b>OpenAI kodar \(liten ändring\)<\/b>/);
assert.strictEqual((ph.match(/ay-pagar-stapel/g) || []).length, 1, 'stapel bara på det som pågår');
assert.match(ph, /Senast gjort/);
assert.match(ctx.pagarHtml([rad('openai', 'klar', 20, 0.5)], NU), /Inget anrop pågår just nu/);
const osaker = ctx.pagarHtml([rad('openai', 'osaker', 20, 2)], NU);
assert.match(osaker, /osäkert utfall, /, 'osaker visas inte som klar');
assert.doesNotMatch(osaker, />klar /);
assert.match(ctx.pagarHtml(null, NU), /kunde inte läsas, så det som pågår är okänt/, 'okänt när loggen inte går att läsa');
assert.match(ctx.pagarHtml([rad('x<b>', 'reserverad', 1, null, '<i>')], NU), /<b>x&lt;b&gt; &lt;i&gt;<\/b>/, 'texten escapas');

// 2. Kostnad i dag: summa sedan midnatt (svensk tid), per modell, utan hoppad. Pågående anrop räknas för sig som
// reserverat; anrop med okänd debitering (osaker, eller avslutat utan läsbart belopp) gör summan ofullständig.
const k = ctx.kostnad([
  rad('anthropic', 'klar', 10, 1.25),
  rad('anthropic', 'klar', 60, '0.75'),
  rad('openai', 'klar', 30, 0.5),
  rad('openai', 'reserverad', 1, 3.4),        // reservationens maxbelopp: ingen verklig kostnad
  rad('anthropic', 'osaker', 20, 2),          // osäkert utfall: behåller reservationen
  rad('openai', 'fel', 40, 0.25),             // misslyckat anrop debiteras
  rad('openai', 'klar', 45, 'abc'),           // trasigt värde: räknas inte, inte som 0
  rad('deepseek', 'hoppad', 5, 9),            // hoppad räknas inte
  rad('openai', 'klar', 11 * 60 + 30, 4),     // 00:30 i dag: räknas
  rad('openai', 'klar', 12 * 60 + 30, 100),   // 23:30 i går: räknas inte
], NU);
assert.strictEqual(k.summa, 6.75, '1,25 + 0,75 + 0,5 + 0,25 + 4; reserverat och osäkert räknas inte');
assert.strictEqual(k.antal, 8);
assert.strictEqual(k.oklara, 1, 'bara det pågående anropet');
assert.strictEqual(k.reserverat, 3.4, 'osäkert utfall är inte reserverat, utan okänt');
assert.strictEqual(k.utan, 2, 'osaker + trasigt belopp');
assert.strictEqual(k.kanda, 5);
assert.strictEqual(k.minst, false);
assert.strictEqual(JSON.stringify(k.per.map(x => [x.provider, x.sek, x.utan])), JSON.stringify([['openai', 4.75, 1], ['anthropic', 2, 1]]));
assert.match(ctx.kostnadHtml([rad('anthropic', 'klar', 10, 1.25), rad('anthropic', 'osaker', 20, 2)], NU), /<b>minst 1,25 kr<\/b>/);

const kh = ctx.kostnadHtml([rad('anthropic', 'klar', 10, 1.25), rad('openai', 'reserverad', 1, 3.4)], NU);
assert.match(kh, /<b>1,25 kr<\/b>/, 'reservationens 3,40 kr ingår inte i summan');
assert.match(kh, /\(1 anrop\)/);
assert.match(kh, /1 anrop är inte avslutat och räknas inte \(3,40 kr reserverat\)/);
assert.match(kh, /href="#ekonomi"/);
assert.match(ctx.kostnadHtml(null, NU), /dagens kostnad är okänd/, 'okänt, aldrig 0 kr');
assert.doesNotMatch(ctx.kostnadHtml(null, NU), /0 kr/);
assert.match(ctx.kostnadHtml([], NU), /Inga anrop sedan midnatt/);

// 2b. Okänt är aldrig 0 kr (Codex efterkontroll av #1664, kommentar 7863413407).
const bara = ctx.kostnadHtml([rad('openai', 'klar', 10, null)], NU);
assert.match(bara, /ay-kostnad-summa"><b>okänd<\/b>/, 'bara saknad kostnad: summan är okänd');
assert.match(bara, /<span>OpenAI<\/span><b>okänd<\/b>/, 'modellens rad är också okänd');
assert.doesNotMatch(bara, /0 kr/);
assert.match(bara, /1 anrop har okänd kostnad/);
const blandad = ctx.kostnadHtml([rad('openai', 'klar', 10, 0.5), rad('openai', 'klar', 12, null), rad('anthropic', 'klar', 14, 1)], NU);
assert.match(blandad, /ay-kostnad-summa"><b>minst 1,50 kr<\/b>/, 'blandat: den kända summan är ett golv');
assert.match(blandad, /<span>OpenAI<\/span><b>minst 0,50 kr<\/b>/);
assert.match(blandad, /<span>Claude<\/span><b>1 kr<\/b>/, 'en modell utan saknade belopp visar sin summa');
assert.match(ctx.kostnadHtml([rad('anthropic', 'osaker', 20, 2)], NU), /<b>okänd<\/b>/, 'bara osäkert utfall: okänd');
// Ett känt belopp på 0 kr plus ett okänt: både summan och modellens rad säger minst 0 kr (samma villkor, granskningen av c2e670a3).
const noll = ctx.kostnadHtml([rad('openai', 'klar', 10, 0), rad('openai', 'klar', 12, null)], NU);
assert.match(noll, /ay-kostnad-summa"><b>minst 0 kr<\/b>/);
assert.match(noll, /<span>OpenAI<\/span><b>minst 0 kr<\/b>/);

// 3. Taket: 500 rader som alla är från i dag ger "minst".
const full = Array.from({ length: 500 }, (_, i) => rad('openai', 'klar', i % 600, 0.01));
const kf = ctx.kostnad(full, NU);
assert.strictEqual(kf.minst, true);
assert.match(ctx.kostnadHtml(full, NU), /<b>minst /);
const fullIgar = full.concat([]); fullIgar[499] = rad('openai', 'klar', 13 * 60, 0.01);
assert.strictEqual(ctx.kostnad(fullIgar, NU).minst, false, 'äldsta raden från i går: dagen är komplett');

console.log('test-v3-idag-pagar: ok');
