// Slice 2 (docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md): en enda tokenkälla.
//   exakt en :root, i 00-tokens.css; ingen annan fil sätter variabler eller color-scheme;
//   varje var(--x) finns i tokens; inga hårdkodade färger i CSS utanför tokens;
//   de gamla temalagren finns inte; layout.html har inga stilattribut för färg, avstånd eller layout.
const fs = require('fs'), path = require('path'), assert = require('assert');
const SRC = path.join(__dirname, 'src');
const read = (p) => fs.readFileSync(p, 'utf8');
const utanKommentarer = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '');

const cssFiler = fs.readdirSync(path.join(SRC, 'css')).filter((f) => f.endsWith('.css')).sort();
const jsFiler = fs.readdirSync(path.join(SRC, 'js')).filter((f) => f.endsWith('.js')).sort();
const css = Object.fromEntries(cssFiler.map((f) => [f, utanKommentarer(read(path.join(SRC, 'css', f)))]));
const js = Object.fromEntries(jsFiler.map((f) => [f, read(path.join(SRC, 'js', f))]));
const layout = read(path.join(SRC, 'layout.html'));

// De gamla temalagren är borta och tokens och primitives laddas först.
for (const f of ['07-zeus-light-theme.css', '08-ux-system.css', '09-dimmig-mork.css', '10-projektflikar.css', '12-design-v2.css'])
  assert(!cssFiler.includes(f), `${f} ska vara borttagen`);
assert(cssFiler.includes('00-tokens.css') && cssFiler.includes('10-primitives.css'), 'tokens och primitives finns');
const ordning = [...layout.matchAll(/@include css\/([\w.-]+\.css)/g)].map((m) => m[1]);
assert.deepEqual(ordning.slice(0, 2), ['00-tokens.css', '10-primitives.css'], 'tokens och primitives laddas först');
assert.deepEqual([...ordning].sort(), cssFiler, 'varje CSS-fil inkluderas exakt en gång');

// Exakt en :root, i 00-tokens.css.
const roots = Object.entries(css).flatMap(([f, s]) => (s.match(/:root\b/g) || []).map(() => f));
assert.deepEqual(roots, ['00-tokens.css'], `exakt en :root (hittade ${roots.join(', ')})`);
for (const [f, s] of Object.entries(js)) assert(!/:root\b/.test(s), `${f} sätter inte :root`);

// Ingen annan fil definierar variabler, --accent eller color-scheme.
const tokens = css['00-tokens.css'];
const definierade = new Set([...tokens.matchAll(/(--[a-z0-9-]+)\s*:/g)].map((m) => m[1]));
for (const t of ['--background', '--secondary', '--border', '--primary', '--primary-ink', '--accent', '--text', '--muted', '--ok', '--warn', '--bad', '--radius', '--space-4', '--text-md', '--ease-out'])
  assert(definierade.has(t), `tokens definierar ${t}`);
for (const [f, s] of Object.entries(css)) {
  if (f === '00-tokens.css') continue;
  assert(!/(^|[{;\s])--[a-z0-9-]+\s*:/.test(s), `${f} definierar inga variabler`);
  assert(!/color-scheme\s*:/.test(s), `${f} sätter inte color-scheme`);
  assert(!/prefers-color-scheme/.test(s), `${f} har inget eget ljust eller mörkt tema`);
}
// I JS får bara komponentlokala variabler sättas (bygglogg: --bl-c), aldrig temats. Inga hårdkodade färger (slice 6).
for (const [f, s] of Object.entries(js)) {
  assert(!/color-scheme\s*:/.test(s), `${f} sätter inte color-scheme`);
  const hex = (s.match(/(?:fill|stroke|color|background|border)[^;"'`]*?(?<![\w-])#[0-9a-fA-F]{3,8}\b/g) || []);
  assert.deepEqual(hex, [], `${f} har hårdkodade färger: ${hex.slice(0, 3).join(' ')}`);
  for (const m of s.matchAll(/(--[a-z0-9-]+)\s*:/g)) assert(!definierade.has(m[1]), `${f} skriver inte över token ${m[1]}`);
}

// Varje var(--x) i CSS, JS och layout finns i tokens (eller är en komponentlokal variabel i samma fil).
const lokala = (s) => new Set([...s.matchAll(/(--[a-z0-9-]+)\s*:/g)].map((m) => m[1]));
for (const [namn, s] of [...Object.entries(css), ...Object.entries(js), ['layout.html', layout]]) {
  const egna = lokala(s);
  for (const m of s.matchAll(/var\((--[a-z0-9-]+)/g))
    assert(definierade.has(m[1]) || egna.has(m[1]), `${namn}: var(${m[1]}) finns inte i tokens`);
}

// Inga hårdkodade färger i CSS utanför tokens.
for (const [f, s] of Object.entries(css)) {
  if (f === '00-tokens.css') continue;
  const hex = s.match(/(?<![\w-])#[0-9a-fA-F]{3,8}\b(?![\w-])/g) || [];
  assert.deepEqual(hex, [], `${f} har hårdkodade färger: ${hex.slice(0, 5).join(' ')}`);
}
// Inte heller färgnamn (background:white gav vit yta med ljus text i Utskick; Codex på #297).
const FARGNAMN = /(?:^|[{;\s])(?:color|background(?:-color)?|border(?:-[a-z]+)?|outline(?:-color)?|fill|stroke|box-shadow|text-shadow|accent-color|caret-color)\s*:[^;}]*?\b(white|black|red|green|blue|gray|grey|silver|yellow|orange|purple|navy|teal|maroon|lime|aqua|fuchsia|olive|pink|brown|gold)\b/g;
for (const [f, s] of [...Object.entries(css).filter(([f]) => f !== '00-tokens.css'), ...Object.entries(js)]) {
  const namn = [...s.matchAll(FARGNAMN)].map((m) => m[1]);
  assert.deepEqual(namn, [], `${f} har färgnamn: ${namn.slice(0, 5).join(' ')}`);
}

// layout.html: inga stilattribut för färg, avstånd eller layout.
const stilar = [...layout.matchAll(/\sstyle="([^"]*)"/g)].map((m) => m[1]);
for (const st of stilar)
  assert(/^-webkit-text-security:\s*disc;?$/.test(st.trim()), `layout.html har ett stilattribut kvar: ${st}`);

// Primitives använder bara tokens och täcker grundelementen.
const prim = css['10-primitives.css'];
for (const sel of ['.card', '.statuschip', 'button', 'button.primary', 'table', 'input[type=text]', '.tomt', '.laddar', '.felruta'])
  assert(prim.includes(sel + '{') || prim.includes(sel + ',') || prim.includes(sel + ' '), `primitives har ${sel}`);
for (const s of ['klart', 'pagar', 'behover-dig', 'fastnat', 'avslagen']) assert(prim.includes(`.statuschip.${s}{`), `statuschip ${s}`);

console.log('test-tokens: ok', `(${cssFiler.length} CSS-filer, ${definierade.size} tokens)`);
