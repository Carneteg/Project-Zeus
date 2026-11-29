import { test } from 'node:test';
import { deepEqual as eq, ok } from 'node:assert/strict';
import { lstatSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { granska, KATALOG, LANK } from './vercelignore.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const las = (f) => {
  let s;
  try { s = lstatSync(join(mall, f)); } catch { return null; }
  return s.isSymbolicLink() ? LANK : s.isDirectory() ? KATALOG : readFileSync(join(mall, f), 'utf8');
};
const S = '<link rel="stylesheet" href="s.css"><script src="a.js"></script><a href="https://x.invalid/">x</a><a href="#t">t</a>';
const L = '/*\n!/index.html\n!/s.css\n!/a.js\n';
const g = (extra = {}) => {
  const f = { '.vercelignore': L, 'index.html': S, 's.css': '', 'a.js': '', ...extra };
  const k = Object.keys(f).filter((p) => f[p] !== null);
  return granska({
    las: (p) => (Object.hasOwn(f, p) ? f[p] : k.some((x) => x.startsWith(p + '/')) ? KATALOG : null),
    lista: (d) => [...new Set(k.filter((x) => !d || x.startsWith(d + '/')).map((x) => x.slice(d ? d.length + 1 : 0).split('/')[0]))],
  });
};
const fel = (extra) => g(extra).fel;
const ut = (n) => [`släpper ut ${n}`];

test('repots lista läcker inget; det oavgjorda skrivs som varning', () => {
  const r = granska({ las, lista: (d) => readdirSync(join(mall, d)) });
  for (const v of r.varningar) console.warn('vercelignore:', v);
  eq(r.fel, []);
  eq(las('tests'), KATALOG);
});

test('grönt: exakt lista, versaler, mappar och en katalog som referens', () => {
  eq(fel(), []);
  eq(fel({ '.vercelignore': L.replace('!/a.js', '!/A.js') }), []);
  eq(fel({ '.vercelignore': L + '!/bilder/', 'index.html': S + '<a href="bilder">b</a>', 'bilder/a.png': '', 'bilder/x/b.png': '' }), []);
});

test('rött: läckor i .vercelignore, också i versaler och bortkommenterade', () => {
  eq(fel({ '.vercelignore': null }), ['.vercelignore saknas']);
  ok(fel({ '.vercelignore': L.slice(3) }).includes('/* står inte först'));
  for (const n of ['AGENTS.md', 'Agents.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'readme.MD', 'Package.json',
    'package-lock.json', 'docs', 'DOCS', 'docs/zeus/BYGGJOURNAL.md', 'tests', '.zeus', '.github/', '.env', '*.md', 'node_modules']) {
    eq(fel({ '.vercelignore': L + '!/' + n }), ut(n.replace(/\/$/, '')), n);
  }
  eq(fel({ '.vercelignore': L + '# !/AGENTS.md' }), ut('AGENTS.md'));
});

test('rött: BOM, tabb, blanksteg och \\r', () => {
  ok(fel({ '.vercelignore': '﻿' + L }).includes('BOM först'));
  for (const v of ['\t' + L, L.replace('\n', '\r\n'), L + ' !/x.js', L + '!/a.js ']) {
    ok(fel({ '.vercelignore': v }).some((f) => f.startsWith('blanktecken')), JSON.stringify(v));
  }
});

test('rött: styrfiler, dolda filer och symlänkar i en utsläppt mapp, och utsläppta symlänkar', () => {
  for (const p of ['bilder/ORDER.md', 'bilder/.env', 'bilder/x/Docs', 'bilder/x/tests', 'bilder/l.png']) {
    eq(fel({ '.vercelignore': L + '!/bilder', 'bilder/a.png': '', [p + (p.includes('/x/') ? '/a' : '')]: p.endsWith('g') ? LANK : '' }), ut(p), p);
  }
  eq(fel({ '.vercelignore': L + '!/info.md', 'info.md': LANK }), ut('info.md')); // info.md -> AGENTS.md
  eq(fel({ '.vercelignore': L.replace('!/a.js', '!/A.JS'), 'a.js': LANK }), ut('a.js'));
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
  test(`rött: ${namn} till en fil som inte släpps ut`, () => eq(fel(extra), ['sidan laddar d.json, som inte släpps ut']));
}

test('grönt: bortkommenterade referenser; varning för det oavgjorda', () => {
  eq(fel({ 'a.js': '// fetch("x")\n/* import("./y") */', 's.css': '/* url(z) */' }), []);
  for (const js of ['fetch(prisUrl(datum, omrade), {});', 'fetch(`${b}/d`);', 'new Worker(n);', 'b.src = v;',
    'el.innerHTML = x;', 'img.setAttribute("src", v);']) {
    const r = g({ 'a.js': js });
    ok(r.fel.length === 0 && r.varningar.length === 1, js);
  }
  eq(g({ 'a.js': 'var u = s.getAttribute("data-url"); fetch(u, {});' }).varningar, []);
});

test('PROJEKT.md har de fem rubrikerna i ordning', () => {
  eq([...(las('PROJEKT.md') ?? '').matchAll(/^## (.+)$/gm)].map((m) => m[1]), ['1. Vad kunden behöver',
    '2. Ägarens beslut, med datum', '3. Vad som kör i produktion', '4. Antaganden som återstår', '5. Nästa resultat som ska nås']);
});
