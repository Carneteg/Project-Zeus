// Kommandobryggan v3: menyn i tre nivåer, rutterna och inloggningen.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const ctx = { esc: (s) => String(s), $: () => null, window: { addEventListener() {} }, setInterval() {}, document: { addEventListener() {} } };
vm.createContext(ctx);
vm.runInContext(read('v3/src/js/10-rutter.js') + ';this.RUTTER=RUTTER;this.tolkaHash=tolkaHash;this.ruttHref=ruttHref;', ctx);
const { RUTTER, tolkaHash, ruttHref } = ctx;
const id = '7460b255-0000-4000-8000-000000000001';
let t0;

// Tre nivåer i fast ordning: global först, sedan projekt, sist Zeus.
const nivaer = RUTTER.map((r) => r.niva);
assert.deepEqual([...new Set(nivaer)], ['global', 'projekt', 'zeus']);
assert.deepEqual(nivaer, [...nivaer].sort((a, b) => ['global', 'projekt', 'zeus'].indexOf(a) - ['global', 'projekt', 'zeus'].indexOf(b)), 'nivåerna blandas inte');
for (const r of RUTTER) {
  if (r.niva === 'zeus') assert(r.id === 'zeus' || r.id.startsWith('zeus/'), `${r.id} är en Zeus-vy`);
  if (r.cell) assert(r.niva === 'projekt' && r.id.startsWith('projekt/'), `${r.id} är en cellvy`);
}
// Under huven ersätter Teknik (Tobias 2026-12-24); #teknik leder dit.
assert.deepEqual(RUTTER.filter((r) => r.niva === 'global').map((r) => r.id), ['idag', 'under-huven', 'bygguppdrag', 'planer', 'arenden', 'hem', 'karta', 'agenter', 'zeus-nu', 'cockpit', 'beslut', 'vantar', 'ekonomi', 'arkiv', 'fraga', 'roadmap-byggare', 'bygge-moln', 'granskning-pr', 'vakter']);
assert.equal(tolkaHash('#gammal/roadmap-byggare').rutt.id, 'roadmap-byggare');
// Gömda vyer (Tobias 2026-12-24, punkt 4 och 5): den gamla adressen öppnar den nya platsen, #gammal/ den gamla vyn.
for (const [gammal, ny] of [['hem', 'zeus-nu'], ['karta', 'zeus-nu'], ['agenter', 'zeus-nu'], ['agenter/anthropic', 'zeus-nu'], ['zeus/sa-funkar', 'zeus-nu'], ['alla-projekt', 'projekt'],
  ['portfolj', 'projekt'], ['byggkarta', 'bygguppdrag'], ['roadmap-byggare', 'bygguppdrag'], ['beslut', 'idag'], ['vantar', 'idag']]) {
  assert.equal(tolkaHash('#' + gammal).rutt.id, ny, gammal + ' leder till ' + ny);
  assert.equal(tolkaHash('#gammal/' + gammal).rutt.id, gammal.split('/an')[0], gammal + ' går att öppna i två veckor');
}
t0 = tolkaHash('#projekt/' + id + '/agent'); assert.equal(t0.rutt.id, 'projekt/teknik'); assert.equal(t0.projekt, id);
assert.equal(tolkaHash('#bygge-moln').rutt.id, 'bygge-moln');
assert.equal(tolkaHash('#granskning-pr').rutt.id, 'granskning-pr');
assert.equal(tolkaHash('#vakter').rutt.id, 'vakter');
assert.equal(tolkaHash('#gammal/alla-projekt').rutt.id, 'alla-projekt');
assert.equal(tolkaHash('#projektsida/' + id).rutt.id, 'projektsida');
assert.equal(tolkaHash('#projektsida/' + id).projekt, id);

// Rutter: okänt leder till Idag; cellvyer kräver ett projekt-id.
// Fas 2+3: roten öppnar Idag (Beslut, Projekt, Hälsa). Menyvalet Zeus är #zeus-nu; den förra sidan nås på #cockpit under Under huven.
assert.equal(tolkaHash('').rutt.id, 'idag', 'roten öppnar Idag');
assert.equal(tolkaHash('#zeus-nu').rutt.id, 'zeus-nu', 'Zeus med diagrammet');
assert.equal(tolkaHash('#cockpit').rutt.id, 'cockpit', 'Zeus förra startsida finns kvar');
assert.equal(tolkaHash('#teknik').rutt.id, 'under-huven', 'den gamla adressen leder till Under huven');
t0 = tolkaHash('#projekt/' + id + '/teknik'); assert.equal(t0.rutt.id, 'projekt/teknik'); assert.equal(t0.projekt, id);
assert.equal(tolkaHash('#nonsens').rutt.id, 'idag');
assert.equal(tolkaHash('#zeus/vaxeln').rutt.id, 'zeus/vaxeln');
assert.equal(tolkaHash('#projekt/arbetsrum').rutt.id, 'idag', 'en cellvy utan projekt finns inte');
let t = tolkaHash('#projekt/' + id);
assert.equal(t.rutt.id, 'projekt/arbetsrum'); assert.equal(t.projekt, id);
t = tolkaHash('#projekt/' + id + '/styrning');
assert.equal(t.rutt.id, 'projekt/styrning'); assert.equal(t.projekt, id);
assert.equal(tolkaHash('#projekt/' + id + '/okand').rutt.id, 'idag');
assert.equal(ruttHref(RUTTER.find((r) => r.id === 'projekt/drift'), id), '#projekt/' + id + '/drift');
assert.equal(ruttHref(RUTTER.find((r) => r.id === 'projekt/drift'), null), '#projekt');

// Byggd sida: samma klient och åtkomstkontroll som nuvarande sida, länken tillbaka till /v3/,
// ingen hemlig nyckel och delad kod istället för kopior.
const html = read('v3/index.html');
assert(html.includes("sb.rpc('is_admin')"), 'åtkomst kontrolleras med is_admin');
assert(html.includes("new URL('/v3/',location.href)"), 'inloggningslänken leder till /v3/');
assert(html.includes(read('src/js/00-start.js')), '00-start.js delas med nuvarande sida');
assert(!/service_role|sb_secret_/.test(html), 'ingen hemlig nyckel i sidan');
for (const idn of ['toast', 'meny', 'vy', 'inloggning', 'epost', 'losenord', 'loggaIn', 'skickaLank', 'loggaUt', 'underHuven', 'stoppaZeus', 'smulor'])
  assert(html.includes('id="' + idn + '"'), `#${idn} finns`);
const layout = read('v3/src/layout.html');
assert(!/style="/.test(layout), 'inga stilattribut i layouten');
// v3 är standard (Tobias 2026-11-02): / går till /v3/, den gamla sidan nås på /v2/, och inga länkar pekar på den gamla roten.
const vercel = JSON.parse(read('vercel.json'));
assert.deepEqual(vercel.redirects, [{ source: '/', destination: '/v3/', permanent: false }], '/ går till /v3/ (tillfällig omdirigering)');
for (const k of ['/v2', '/v2/']) assert(vercel.rewrites.some((r) => r.source === k && r.destination === '/index.html'), k + ' visar den gamla sidan');
assert(!/href="\/#/.test(html) && !/'\/#[a-z]/.test(html), 'v3 länkar inte till den gamla roten /#…');
assert(html.includes("'/v2/#projects'") && html.includes('href="/v2/'), 'v3 länkar till den gamla sidan på /v2/');
const gammal = read('index.html');
assert(gammal.includes('new URL("/v2/", window.location.href)'), 'den gamla sidans inloggningslänk leder tillbaka till /v2/');
console.log('test-v3-nav: ok');
// Navigationsprovet körs i ordinarie CI. Ta också med omritningens asynkrona regressionsprov.
require('node:child_process').execFileSync(process.execPath,[path.join(__dirname,'test-v3-omritning.cjs')],{stdio:'inherit'});
