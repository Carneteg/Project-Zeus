// Lika i alla Zeus projektmallar. Verktygens egna prov och Zeus-provisionens: Project-Zeus projektmallar/prov/ och tests/.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { filerUtanforOrder, lasFarAndras } from './orderfiler.js';
import { exempelSomKravPreview, lasCi, mallTextfiler, OBLIGATORISK_CHECK, previewKravIText, readmeMergeBrister } from './mergekrav.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const las = (f) => readFileSync(join(mall, f), 'utf8');

test('package.json har ett testskript; ORDER.md har formen Får ändras', () => {
  assert.equal(typeof JSON.parse(las('package.json')).scripts.test, 'string');
  assert.match(las('ORDER.md'), /Får ändras/);
  assert.match(las('ORDER.md'), /backticks|`sokvag`|sökvägar/i);
});

test('ändring utanför ORDER.md fälls; tillåtna sökvägar går igenom', () => {
  const order = '# Byggorder\n\n## Får ändras\n\n- `index.html`\n- `src/`\n- `tests/*.test.js`\n\nAllt annat nekas.\n';
  assert.deepEqual(lasFarAndras(order), ['index.html', 'src/', 'tests/*.test.js']);
  assert.deepEqual(filerUtanforOrder(order, ['index.html', 'src/app.js', 'tests/mall.test.js']), []);
  assert.deepEqual(filerUtanforOrder(order, ['secret.env', 'index.html']), ['secret.env']);
  assert.deepEqual(filerUtanforOrder(order, ['.github/workflows/ci.yml']), ['.github/workflows/ci.yml']);
});

test('CI har bara jobbet test som kör npm test (Elpriskollen-prov)', () => {
  const yml = las('.github/workflows/ci.yml');
  const { jobs, harNpmTest } = lasCi(yml);
  assert.deepEqual(jobs, [OBLIGATORISK_CHECK]);
  assert.equal(harNpmTest, true);
  assert.doesNotMatch(yml, /^\s+run:.*vercel|uses:.*vercel|secrets\./im);
  assert.match(yml, /aldrig läggas till som required check|Enda obligatoriska mergekontrollen/i);
});

test('README och AGENTS.md: mergekrav utan Preview-krav; ingen mallfil kräver förhandsvisning', () => {
  assert.deepEqual(readmeMergeBrister(las('README.md')), []);
  const agents = las('AGENTS.md');
  assert.match(agents, /Vercel Preview/);
  assert.match(agents, /får aldrig krävas|aldrig.*blockera/i);
  assert.match(agents, /npm test/);
  assert.ok(previewKravIText(exempelSomKravPreview()).length > 0);
  const fel = mallTextfiler(mall).filter((f) => !f.includes(`${mall}/tests/`))
    .flatMap((f) => previewKravIText(readFileSync(f, 'utf8')).map((h) => `${f}: ${h}`));
  assert.deepEqual(fel, []);
});

test('mallens prov importerar inte Zeus-provision eller Project-Zeus cwd', () => {
  const forbjudet = /(?:^|[^\w/])from\s+cloud\.|require\(['"]cloud\.|cwd:\s*repo\b/m;
  const fel = mallTextfiler(join(mall, 'tests')).filter((f) => forbjudet.test(readFileSync(f, 'utf8')
    .split('\n').filter((r) => !/^\s*(\/\/|\*)/.test(r)).join('\n')));
  assert.deepEqual(fel, []);
});
