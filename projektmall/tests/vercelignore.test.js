import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { granska, KATALOG } from './vercelignore.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const lasRepo = (f) => {
  const p = join(mall, f);
  return !existsSync(p) ? null : statSync(p).isFile() ? readFileSync(p, 'utf8') : KATALOG;
};
const S = '<link rel="stylesheet" href="s.css"><script src="a.js"></script><a href="https://x.invalid/">x</a><a href="#t">t</a>';
const L = '/*\n!/index.html\n!/s.css\n!/a.js\n';
const g = (extra = {}) => {
  const f = { '.vercelignore': L, 'index.html': S, 's.css': '', 'a.js': '', ...extra };
  return granska((p) => (Object.hasOwn(f, p) ? f[p] : null));
};
const fel = (extra) => g(extra).fel;
const ej = 'sidan laddar d.json, som inte släpps ut';

test('repots lista läcker inget; det provet inte kan avgöra skrivs som varning', () => {
  const r = granska(lasRepo);
  for (const v of r.varningar) console.warn('vercelignore:', v);
  assert.deepEqual(r.fel, []);
  assert.equal(lasRepo('tests'), KATALOG);
});

test('grönt: exakt lista, mappar och en katalog som referens', () => {
  assert.deepEqual(fel(), []);
  assert.deepEqual(fel({ '.vercelignore': L + '!/bilder/', 'index.html': S + '<img src="bilder/a.png"><a href="bilder">b</a>' }), []);
});

test('rött: läckor i .vercelignore', () => {
  assert.deepEqual(fel({ '.vercelignore': null }), ['.vercelignore saknas: Vercel serverar då hela repots rot']);
  assert.ok(fel({ '.vercelignore': L.slice(3) }).includes('.vercelignore börjar inte med /*'));
  for (const n of ['AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'package.json', 'package-lock.json',
    'docs', 'docs/zeus/BYGGJOURNAL.md', 'tests', '.zeus', '.github/', '.cursor', '.env', '*.md', 'node_modules']) {
    assert.deepEqual(fel({ '.vercelignore': L + '!/' + n }), [`.vercelignore släpper ut ${n.replace(/\/$/, '')}`], n);
  }
  assert.deepEqual(fel({ '.vercelignore': L + '# !/AGENTS.md' }), ['.vercelignore släpper ut AGENTS.md']);
});

for (const [namn, extra] of Object.entries({
  'fetch med backticks': { 'a.js': 'fetch(`d.json`);' },
  'import()': { 'a.js': 'import(`./d.json`);' },
  'import i inline-skript': { 'index.html': S + '<script type="module">import { x } from "./d.json";</script>' },
  srcset: { 'index.html': S + '<img srcset="d.json 1x, https://x.invalid/b 2x">' },
  'url() i style-attribut': { 'index.html': S + '<p style="background: url(\'d.json\')"></p>' },
  'url() i inline-style': { 'index.html': S + '<style>p { background: url(d.json) }</style>' },
  'new Worker': { 'a.js': 'new Worker("d.json");' },
  'serviceWorker.register': { 'a.js': 'navigator.serviceWorker.register("/d.json");' },
  '.src =': { 'a.js': 'b.src = "d.json";' },
})) {
  test(`rött: ${namn} till en fil som inte släpps ut`, () => assert.deepEqual(fel(extra), [ej]));
}

test('bortkommenterade referenser räknas inte', () => {
  assert.deepEqual(fel({ 'a.js': '// fetch("x")\n/* import("./y") */', 's.css': '/* url(z) */' }), []);
});

test('varning, inte rött: det provet inte kan avgöra', () => {
  for (const js of ['fetch(prisUrl(datum, omrade), { credentials: "omit" });', 'fetch(`${b}/d`);', 'new Worker(n);',
    'b.src = v;', 'el.innerHTML = x;', 'img.setAttribute("src", v);']) {
    const r = g({ 'a.js': js });
    assert.deepEqual(r.fel, [], js);
    assert.equal(r.varningar.length, 1, js);
    console.warn('varning (avsedd i provet):', r.varningar[0]);
  }
  assert.deepEqual(g({ 'a.js': 'var u = s.getAttribute("data-url"); fetch(u, {});' }).varningar, []);
});

test('PROJEKT.md har de fem rubrikerna i ordning', () => {
  assert.deepEqual([...(lasRepo('PROJEKT.md') ?? '').matchAll(/^## (.+)$/gm)].map((m) => m[1]), ['1. Vad kunden behöver',
    '2. Ägarens beslut, med datum', '3. Vad som kör i produktion', '4. Antaganden som återstår', '5. Nästa resultat som ska nås']);
});
