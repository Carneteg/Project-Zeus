// Mallens prov för .vercelignore och PROJEKT.md: bara det som finns i ett fristående projektrepo.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { felIVercelignore, laddadeFiler, lasRegler, publiceras, STYRFILER } from './vercelignore.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const lasRepo = (f) => (existsSync(join(mall, f)) ? readFileSync(join(mall, f), 'utf8') : null);

test('.vercelignore släpper ut exakt det sidan laddar och inga styrfiler', () => {
  assert.deepEqual(felIVercelignore(lasRepo), []);
  const regler = lasRegler(lasRepo('.vercelignore'));
  for (const f of laddadeFiler(lasRepo)) assert.ok(publiceras(regler, f), f);
  for (const f of STYRFILER) assert.equal(publiceras(regler, f), false, f);
  assert.equal(publiceras(regler, 'tests/vercelignore.js'), false);
});

function syntetisk(filer) {
  return (f) => (Object.hasOwn(filer, f) ? filer[f] : null);
}

const SIDA = '<link rel="stylesheet" href="stil.css"><script src="app.js"></script>'
  + '<a href="https://example.invalid/x">x</a><a href="#topp">upp</a><!-- <script src="gammal.js"> -->';
const LISTA = '/*\n!/index.html\n!/stil.css\n!/app.js\n';

test('negativt: saknad .vercelignore fälls', () => {
  const fel = felIVercelignore(syntetisk({ 'index.html': SIDA, 'stil.css': '', 'app.js': '' }));
  assert.equal(fel.length, 1);
  assert.match(fel[0], /\.vercelignore saknas/);
});

test('positivt: syntetisk sida med exakt lista går igenom', () => {
  assert.deepEqual(
    felIVercelignore(syntetisk({ '.vercelignore': LISTA, 'index.html': SIDA, 'stil.css': '', 'app.js': '' })),
    [],
  );
});

test('negativt: fil som sidan laddar men som saknas i listan fälls', () => {
  const filer = { '.vercelignore': LISTA, 'index.html': SIDA, 'stil.css': '', 'app.js': 'import "./elpris.js";', 'elpris.js': '' };
  assert.deepEqual(felIVercelignore(syntetisk(filer)), ['sidan laddar elpris.js, som inte står i .vercelignore']);
});

test('negativt: rad som sidan inte laddar fälls', () => {
  const filer = { '.vercelignore': LISTA + '!/README.md\n', 'index.html': SIDA, 'stil.css': '', 'app.js': '' };
  assert.deepEqual(felIVercelignore(syntetisk(filer)), [
    '.vercelignore släpper ut /README.md, som sidan inte laddar',
    'styrfilen README.md skulle publiceras',
  ]);
});

test('negativt: styrfilerna publiceras utan /* först', () => {
  const filer = { '.vercelignore': '!/index.html\n!/stil.css\n!/app.js\n', 'index.html': SIDA, 'stil.css': '', 'app.js': '' };
  const fel = felIVercelignore(syntetisk(filer));
  assert.ok(fel.includes('.vercelignore börjar inte med /* (allt annat privat)'));
  for (const f of ['AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'package.json']) {
    assert.ok(fel.includes(`styrfilen ${f} skulle publiceras`), f);
  }
});

test('negativt: ett mönster som provet inte kan pröva exakt fälls', () => {
  const filer = { '.vercelignore': '/*\n!*.html\n', 'index.html': '' };
  assert.deepEqual(felIVercelignore(syntetisk(filer)), ['okänt mönster i .vercelignore: !*.html']);
});

test('PROJEKT.md har de fem rubrikerna i ordning', () => {
  const md = lasRepo('PROJEKT.md');
  assert.ok(md, 'PROJEKT.md saknas');
  const rubriker = [...md.matchAll(/^## (.+)$/gm)].map((m) => m[1]);
  assert.deepEqual(rubriker, [
    '1. Vad kunden behöver',
    '2. Ägarens beslut, med datum',
    '3. Vad som kör i produktion',
    '4. Antaganden som återstår',
    '5. Nästa resultat som ska nås',
  ]);
});
