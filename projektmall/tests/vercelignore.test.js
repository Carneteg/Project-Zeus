// .vercelignore i det här repot och PROJEKT.md. Granskarens egna prov: Project-Zeus projektmallar/prov/verktyg.test.mjs.
import { test } from 'node:test';
import { deepEqual as eq } from 'node:assert/strict';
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

test('repots lista läcker inget; det oavgjorda skrivs som varning', () => {
  const r = granska({ las, lista: (d) => readdirSync(join(mall, d)) });
  for (const v of r.varningar) console.warn('vercelignore:', v);
  eq(r.fel, []);
  eq(las('tests'), KATALOG);
});

test('PROJEKT.md har de fem rubrikerna i ordning', () => {
  eq([...(las('PROJEKT.md') ?? '').matchAll(/^## (.+)$/gm)].map((m) => m[1]), ['1. Vad kunden behöver',
    '2. Ägarens beslut, med datum', '3. Vad som kör i produktion', '4. Antaganden som återstår', '5. Nästa resultat som ska nås']);
});
