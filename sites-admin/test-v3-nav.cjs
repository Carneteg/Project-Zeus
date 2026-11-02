// Kommandobryggan v3: menyn i tre nivåer, rutterna och inloggningen.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const ctx = { esc: (s) => String(s), $: () => null, window: { addEventListener() {} }, setInterval() {}, document: { addEventListener() {} } };
vm.createContext(ctx);
vm.runInContext(read('v3/src/js/10-rutter.js') + ';this.RUTTER=RUTTER;this.tolkaHash=tolkaHash;this.ruttHref=ruttHref;', ctx);
const { RUTTER, tolkaHash, ruttHref } = ctx;
const id = '7460b255-0000-4000-8000-000000000001';

// Tre nivåer i fast ordning: global först, sedan projekt, sist Zeus.
const nivaer = RUTTER.map((r) => r.niva);
assert.deepEqual([...new Set(nivaer)], ['global', 'projekt', 'zeus']);
assert.deepEqual(nivaer, [...nivaer].sort((a, b) => ['global', 'projekt', 'zeus'].indexOf(a) - ['global', 'projekt', 'zeus'].indexOf(b)), 'nivåerna blandas inte');
for (const r of RUTTER) {
  if (r.niva === 'zeus') assert(r.id === 'zeus' || r.id.startsWith('zeus/'), `${r.id} är en Zeus-vy`);
  if (r.cell) assert(r.niva === 'projekt' && r.id.startsWith('projekt/'), `${r.id} är en cellvy`);
}
assert.deepEqual(RUTTER.filter((r) => r.niva === 'global').map((r) => r.id), ['hem', 'karta', 'beslut', 'ekonomi', 'arkiv', 'fraga']);

// Rutter: okänt leder till Hem; cellvyer kräver ett projekt-id.
assert.equal(tolkaHash('').rutt.id, 'hem');
assert.equal(tolkaHash('#nonsens').rutt.id, 'hem');
assert.equal(tolkaHash('#zeus/vaxeln').rutt.id, 'zeus/vaxeln');
assert.equal(tolkaHash('#projekt/arbetsrum').rutt.id, 'hem', 'en cellvy utan projekt finns inte');
let t = tolkaHash('#projekt/' + id);
assert.equal(t.rutt.id, 'projekt/arbetsrum'); assert.equal(t.projekt, id);
t = tolkaHash('#projekt/' + id + '/styrning');
assert.equal(t.rutt.id, 'projekt/styrning'); assert.equal(t.projekt, id);
assert.equal(tolkaHash('#projekt/' + id + '/okand').rutt.id, 'hem');
assert.equal(ruttHref(RUTTER.find((r) => r.id === 'projekt/drift'), id), '#projekt/' + id + '/drift');
assert.equal(ruttHref(RUTTER.find((r) => r.id === 'projekt/drift'), null), '#portfolj');

// Byggd sida: samma klient och åtkomstkontroll som nuvarande sida, länken tillbaka till /v3/,
// ingen hemlig nyckel och delad kod istället för kopior.
const html = read('v3/index.html');
assert(html.includes("sb.rpc('is_admin')"), 'åtkomst kontrolleras med is_admin');
assert(html.includes("new URL('/v3/',location.href)"), 'inloggningslänken leder till /v3/');
assert(html.includes(read('src/js/00-start.js')), '00-start.js delas med nuvarande sida');
assert(!/service_role|sb_secret_/.test(html), 'ingen hemlig nyckel i sidan');
for (const idn of ['toast', 'meny', 'vy', 'inloggning', 'epost', 'losenord', 'loggaIn', 'skickaLank', 'loggaUt'])
  assert(html.includes('id="' + idn + '"'), `#${idn} finns`);
const layout = read('v3/src/layout.html');
assert(!/style="/.test(layout), 'inga stilattribut i layouten');
console.log('test-v3-nav: ok');
