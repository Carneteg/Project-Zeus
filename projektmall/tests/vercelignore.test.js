import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { felIVercelignore as fel, KATALOG, laddadeFiler } from './vercelignore.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const lasRepo = (f) => {
  const p = join(mall, f);
  return !existsSync(p) ? null : statSync(p).isFile() ? readFileSync(p, 'utf8') : KATALOG;
};
const eq = assert.deepEqual;
const S = '<link rel="stylesheet" href="s.css"><script src="a.js"></script><a href="https://x.invalid/">x</a>'
  + '<a href="#t">t</a><!-- <script src="g.js"> -->';
const L = '/*\n!/index.html\n!/s.css\n!/a.js\n';
const bas = (extra = {}) => {
  const f = { '.vercelignore': L, 'index.html': S, 's.css': '', 'a.js': '', ...extra };
  return (p) => (Object.hasOwn(f, p) ? f[p] : null);
};
const ej = (f) => `sidan laddar ${f}, som inte står i .vercelignore`;
const oklar = /^a\.js: .* har en sökväg som provet inte kan avgöra$/;

test('mallens lista släpper ut exakt det sidan laddar', () => {
  eq(fel(lasRepo), []);
  eq(laddadeFiler(lasRepo), ['index.html', 'zeus-besok.js', 'zeus-kontakt.js', 'zeus-vantelista.js']);
  assert.equal(lasRepo('tests'), KATALOG);
});

test('exakt lista och tom fil går igenom; saknad .vercelignore fälls', () => {
  eq(fel(bas()), []);
  eq(fel(bas({ '.vercelignore': null })), ['.vercelignore saknas: Vercel serverar då hela repots rot']);
});

for (const [namn, extra] of Object.entries({
  'fetch med backticks': { 'a.js': 'fetch(`d.json`);' },
  'import() med backticks': { 'a.js': 'import(`./d.json`);' },
  'import i inline-skript': { 'index.html': S + '<script type="module">import { x } from "./d.json";</script>' },
  srcset: { 'index.html': S + '<img srcset="d.json 1x, https://x.invalid/b 2x">' },
  'url() i style-attribut': { 'index.html': S + '<p style="background: url(\'d.json\')"></p>' },
  'url() i inline-style': { 'index.html': S + '<style>p { background: url(d.json) }</style>' },
  'new Worker': { 'a.js': 'new Worker("d.json");' },
  'serviceWorker.register': { 'a.js': 'navigator.serviceWorker.register("/d.json");' },
})) {
  test(`negativt: ${namn} fälls`, () => {
    eq(fel(bas({ ...extra, 'd.json': '' })), [ej('d.json')]);
    assert.ok(fel(bas(extra)).includes('sidan laddar d.json, som inte finns i repot'));
  });
}

test('bortkommenterade referenser i JS och CSS räknas inte', () => {
  eq(fel(bas({ 'a.js': '// fetch("x")\n/* import("./y") */ "https://x.invalid"; // "//"', 's.css': '/* url(z) */' })), []);
});

test('negativt: dynamisk sökväg fälls; data-url godtas bara extern', () => {
  for (const js of ['fetch(`${b}/d`);', 'fetch("d" + n);', 'fetch(adress);', 'new Worker(n);', 'b.src = v;']) {
    const f = fel(bas({ 'a.js': js }));
    assert.ok(f.length === 1 && oklar.test(f[0]), js + ': ' + f);
  }
  const js = 'var u = s.getAttribute("data-url"); fetch(u, {});';
  eq(fel(bas({ 'a.js': js })), []);
  eq(fel(bas({ 'a.js': js, 'index.html': S + '<p data-url="/api"></p>' })), ['index.html: data-url="/api" pekar på sajten']);
});

test('negativt: rad som sidan inte laddar, mapp och jokertecken fälls', () => {
  eq(fel(bas({ '.vercelignore': L + '!/README.md' })),
    ['.vercelignore släpper ut /README.md, som sidan inte laddar', 'styrfilen README.md skulle publiceras']);
  eq(fel(bas({ '.vercelignore': L + '!/m', 'index.html': S + '<img src="m/l.png">', 'm/l.png': '' })), [
    'sidan laddar m/l.png i en undermapp; listan godtar bara filer i roten',
    '.vercelignore släpper ut /m, som sidan inte laddar',
  ]);
  eq(fel(bas({ '.vercelignore': '/*\n!*.html' })), ['okänt mönster i .vercelignore: !*.html']);
});

test('negativt: !/docs och !/docs/zeus/BYGGJOURNAL.md fälls', () => {
  const j = 'docs/zeus/BYGGJOURNAL.md';
  eq(fel(bas({ '.vercelignore': L + '!/docs', 'a.js': `// fetch("${j}")` })),
    ['.vercelignore släpper ut /docs, som sidan inte laddar', 'styrfilen docs/ skulle publiceras']);
  assert.ok(fel(bas({ '.vercelignore': L + '!/docs', 'a.js': `fetch("${j}");`, [j]: '' })).includes('styrfilen docs/ skulle publiceras'));
  eq(fel(bas({ '.vercelignore': L + '!/' + j })), ['okänt mönster i .vercelignore: !/' + j]);
});

test('negativt: utan /* först publiceras styrfilerna', () => {
  const f = fel(bas({ '.vercelignore': L.slice(3) }));
  assert.ok(f.includes('.vercelignore börjar inte med /* (allt annat privat)'));
  for (const s of ['AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'package.json', 'docs/', '.cursor/']) {
    assert.ok(f.includes(`styrfilen ${s} skulle publiceras`), s);
  }
});

test('negativt: en laddad katalog ger ett fel, inte en krasch', () => {
  eq(fel(bas({ 'index.html': S + '<a href="m">m</a>', m: KATALOG })), ['sidan laddar m, som är en katalog', ej('m')]);
});

test('PROJEKT.md har de fem rubrikerna i ordning', () => {
  eq([...(lasRepo('PROJEKT.md') ?? '').matchAll(/^## (.+)$/gm)].map((m) => m[1]), ['1. Vad kunden behöver',
    '2. Ägarens beslut, med datum', '3. Vad som kör i produktion', '4. Antaganden som återstår', '5. Nästa resultat som ska nås']);
});
