// Kommandobryggan v3 (plan: Zeus och Zeus projekt åtskilda, ingen funktion tappad).
// PARITET.json är listan som styr bytet: varje funktion i dagens sida har en ny plats och en status.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const { rader } = JSON.parse(read('v3/PARITET.json'));
const STATUS = ['ej_byggd', 'byggd', 'flyttad', 'struken'];
const NIVAER = ['global', 'projekt', 'zeus'];

// Rutterna i v3 läses ur källan, så listan och menyn kan inte glida isär.
const ctx = { esc: (s) => String(s), $: () => null, window: { addEventListener() {} }, setInterval() {}, document: { addEventListener() {} } };
vm.createContext(ctx);
vm.runInContext(read('v3/src/js/10-rutter.js') + ';this.RUTT=RUTT;this.GOMDA=GOMDA;', ctx);
const rutter = ctx.RUTT;

assert(rader.length >= 100, 'listan täcker hela inventeringen');
const ids = new Set();
for (const r of rader) {
  assert(/^[a-z0-9.-]+$/.test(r.id) && !ids.has(r.id), `unikt id: ${r.id}`); ids.add(r.id);
  assert(typeof r.funktion === 'string' && r.funktion.length > 3, `${r.id} har en funktion`);
  assert(STATUS.includes(r.status), `${r.id} har giltig status`);
  assert(NIVAER.includes(r.niva), `${r.id} har giltig nivå`);
  assert(Number.isInteger(r.skiva) && r.skiva >= 1 && r.skiva <= 9, `${r.id} har en skiva`);
  if (r.status === 'struken') assert(typeof r.motivering === 'string' && r.motivering.length > 10, `${r.id} är struken utan motivering`);
  const ny = r.ny.replace(/^#/, '');
  assert(!Object.hasOwn(ctx.GOMDA, ny), `${r.id}: ${r.ny} är gömd och kan inte vara en ny plats`);
  assert(Object.hasOwn(rutter, ny), `${r.id}: ${r.ny} finns inte i v3`);
  // Separationen: en rad på en projektvy hör till projekt, en rad på en Zeus-vy hör till Zeus.
  assert.equal(rutter[ny].niva, r.niva, `${r.id}: nivån stämmer inte med ${r.ny}`);
}

// Varje vy i dagens sida finns med i listan.
const gamla = read('src/js/15-nav.js').match(/const VYER=\{([\s\S]*?)\n\};/)[1];
for (const [, vy] of gamla.matchAll(/^ (\w+):\{/gm)) {
  const hash = vy === 'projekt' ? '#projekt/<id>' : '#' + vy;
  assert(rader.some((r) => r.idag === hash), `dagens vy ${hash} saknas i PARITET.json`);
}
// Varje v3-vy har minst en rad, så ingen vy står tom utan plan.
for (const id of Object.keys(rutter)) if (!Object.hasOwn(ctx.GOMDA, id)) assert(rader.some((r) => r.ny === '#' + id), `#${id} har inga rader`);

const antal = Object.fromEntries(STATUS.map((s) => [s, rader.filter((r) => r.status === s).length]));
console.log('test-v3-paritet: ok', JSON.stringify(antal));
