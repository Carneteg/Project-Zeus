// Slice 6 (docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md): sanering.
//   WCAG AA (4,5:1) för varje textfärg mot de ytor den används på, i både mörkt och ljust tema;
//   ägarens ord i den synliga texten (inte drift, felkö, växeln eller exekverare);
//   mobilfilen laddas sist och ger 44 px tryckytor och en menyrad under 700 px.
// Webbläsardelen (320/768/1280 px, tangentbord, reduced motion) finns i tests/test_resa_ide.py.
const fs = require('fs'), path = require('path'), assert = require('assert');
const SRC = path.join(__dirname, 'src');
const read = (p) => fs.readFileSync(path.join(SRC, p), 'utf8');

// ---------- kontrast ur tokens
const tokens = read('css/00-tokens.css');
const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const bas = (namn, tema) => {
  const m = tokens.match(new RegExp(`${namn}:\\s*light-dark\\((#[0-9a-f]{6}),\\s*(#[0-9a-f]{6})\\)`, 'i'));
  assert(m, `${namn} är en light-dark()-token`);
  return hex(tema === 'ljust' ? m[1] : m[2]);
};
const blanda = (a, b, andel) => a.map((x, i) => x * andel + b[i] * (1 - andel));
const farg = (namn, tema) => {
  const bg = bas('--background', tema);
  if (namn === '--raised') return blanda(bas('--secondary', tema), bas('--text', tema), 0.92);
  const m = namn.match(/^--(primary|accent|ok|warn|bad)-bg$/);
  if (m) {
    const andel = tokens.match(new RegExp(`${namn}:\\s*color-mix\\(in srgb, var\\(--${m[1]}\\) (\\d+)%, var\\(--background\\)\\)`));
    assert(andel, `${namn} blandas ur --${m[1]} och --background`);
    return blanda(bas('--' + m[1], tema), bg, +andel[1] / 100);
  }
  return bas(namn, tema);
};
const lum = (rgb) => { const [r, g, b] = rgb.map((x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; }); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
const kontrast = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
const PAR = [
  ...['--text', '--muted', '--accent', '--primary'].flatMap((t) => ['--background', '--secondary', '--raised'].map((y) => [t, y])),
  ...['ok', 'warn', 'bad', 'accent', 'primary'].map((s) => [`--${s}`, `--${s}-bg`]),
  ...['--ok', '--warn', '--bad'].map((t) => [t, '--secondary']),
  ['--primary-ink', '--primary'], ['--text', '--bad-bg'], ['--text', '--warn-bg'],
];
const svaga = [];
for (const tema of ['mörkt', 'ljust'])
  for (const [t, y] of PAR) {
    const k = kontrast(farg(t, tema), farg(y, tema));
    if (k < 4.5) svaga.push(`${tema}: ${t} på ${y} ${k.toFixed(2)}:1`);
  }
assert.deepEqual(svaga, [], 'textfärger under WCAG AA 4,5:1');

// Varje regel som sätter både bakgrund och textfärg med tokens klarar AA i båda teman. Fångar regler där en
// ljus yta fått ljus text (eller samma token på båda), även i vyer som inte syns i webbläsarproven.
const TOKENS_FARG = new Set(['--background','--secondary','--raised','--border','--primary','--primary-ink','--accent','--text','--muted','--ok','--warn','--bad','--primary-bg','--accent-bg','--ok-bg','--warn-bg','--bad-bg']);
const reglar = [];
for (const fil of fs.readdirSync(path.join(SRC, 'css')).filter((x) => x.endsWith('.css') && x !== '00-tokens.css')) {
  const text = read('css/' + fil).replace(/\/\*[\s\S]*?\*\//g, '');
  for (const m of text.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
    const bg = m[2].match(/background(?:-color)?:\s*var\((--[a-z-]+)\)\s*(?:!important)?\s*(?:;|$)/);
    const fg = m[2].match(/(?<![-\w])color:\s*var\((--[a-z-]+)\)/);
    if (!bg || !fg || !TOKENS_FARG.has(bg[1]) || !TOKENS_FARG.has(fg[1]) || bg[1] === '--border') continue;
    for (const tema of ['mörkt', 'ljust']) {
      const k = kontrast(farg(fg[1], tema), farg(bg[1], tema));
      if (k < 4.5) reglar.push(`${fil} ${m[1].trim().slice(0, 60)} (${tema}): ${fg[1]} på ${bg[1]} ${k.toFixed(2)}:1`);
    }
  }
}
assert.deepEqual(reglar, [], 'CSS-regler med text och yta under WCAG AA');

// ---------- ägarens ord i synlig text
// Bara text i strängliteraler och textnoder; id, klasser, nycklar och kontraktskopior (SETTING_REGISTRY,
// PROVIDER_CONTRACT) är inte synlig text. Filnamnet start-worker.bat är ett verkligt namn.
const SYSTEMORD = /\b(Drift|drift|Felkö\w*|felkö\w*|Växeln\w*|växeln\w*|Växelns|växelns|Exekverare\w*|exekverare\w*)\b/;
const synlig = (s) => s.replace(/<[^<>]*>/g, (tag) => [...tag.matchAll(/(?:aria-label|title|placeholder)=\\?["']([^"'\\]*)/g)].map((m) => ' ' + m[1]).join(''))
  .replace(/\$\{(?:[^{}]|\{[^{}]*\})*\}/g, ' ')
  .replace(/<[\w-]+(?:\s+[\w-]+(?:=\\?["'][^"'\\]*\\?["']?)?)*\s*[\w-]*=?\\?["']?[^"'<>]*$/, ' ')  // tagg som fortsätter i nästa literal
  .replace(/^[^<>]*?\\?["']?\s*(?:[\w-]+=\\?["'][^"'\\]*\\?["']\s*)*\/?>/, ' ');  // slutet på en tagg från förra literalen
const traffar = [];
for (const f of fs.readdirSync(path.join(SRC, 'js')).filter((f) => f.endsWith('.js'))) {
  read('js/' + f).split('\n').forEach((rad, i) => {
    if (/^const (SETTING_REGISTRY|PROVIDER_CONTRACT)=/.test(rad) || /^\s*\/\//.test(rad)) return;
    for (const m of rad.matchAll(/'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*"|`(?:[^`\\]|\\.)*`/g)) {
      const inne = m[0].slice(1, -1);
      if (/^[\w.#:=\[\]-]*$/.test(inne) && !/^(Drift|Felkö|Växeln)$/.test(inne)) continue; // nycklar och väljare
      const t = synlig(inne).replace(/start-worker\.bat|Project Zeus worker/g, '');
      const o = t.match(SYSTEMORD);
      if (o) traffar.push(`${f}:${i + 1} "${o[0]}"`);
    }
  });
}
const layoutText = synlig(read('layout.html').replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>/g, ''))
  .replace(/start-worker\.bat|Project Zeus worker/g, '');
for (const m of layoutText.matchAll(new RegExp(SYSTEMORD, 'g'))) traffar.push(`layout.html "${m[0]}"`);
assert.deepEqual(traffar, [], 'systemets ord i synlig text');

// ---------- mobil och tryckytor
const layout = read('layout.html');
const ordning = [...layout.matchAll(/@include css\/([\w.-]+\.css)/g)].map((m) => m[1]);
assert.equal(ordning.at(-1), '40-mobil.css', 'mobilfilen laddas sist');
const mobil = read('css/40-mobil.css').replace(/\/\*[\s\S]*?\*\//g, '');
assert(/@media \(max-width:900px\), \(pointer:coarse\)\{[\s\S]*min-height:44px!important/.test(mobil), '44 px tryckytor under 900 px och på pekskärm');
assert(/@media \(max-width:700px\)\{[\s\S]*\.sidebar nav\{position:fixed!important;[^}]*bottom:0;[^}]*grid-template-columns:repeat\(5,/.test(mobil), 'menyraden: fast längst ned med fem poster');
const prim = read('css/10-primitives.css');
assert(prim.includes(':focus-visible{outline:2px solid var(--accent)'), 'synligt fokus i primitives');
assert(prim.includes('@media (prefers-reduced-motion:reduce)'), 'reduced motion i primitives');
for (const f of fs.readdirSync(path.join(SRC, 'css'))) assert(!/outline:\s*(none|0)\b/.test(read('css/' + f)), `${f} tar inte bort fokusmarkeringen`);

console.log('test-sanering: ok', `(${PAR.length * 2} kontrastpar, ${fs.readdirSync(path.join(SRC, 'js')).length} JS-filer)`);
