// Mallens prov: repot har det som byggflödet förutsätter. Byggaren lägger sina egna prov här.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const mall = join(here, '..');
const repo = join(mall, '..');

test('package.json har ett testskript', () => {
  const pkg = JSON.parse(readFileSync(join(mall, 'package.json'), 'utf8'));
  assert.equal(typeof pkg.scripts.test, 'string');
});

test('ORDER.md finns', () => {
  assert.ok(readFileSync(join(mall, 'ORDER.md'), 'utf8').length > 0);
});

test('ORDER.md nämner Zeus-formen Får ändras', () => {
  const md = readFileSync(join(mall, 'ORDER.md'), 'utf8');
  assert.match(md, /Får ändras/);
  assert.match(md, /backticks|`sokvag`|sökvägar/i);
});

test('ändring utanför ORDER.md fälls; tillåtna sökvägar går igenom', async () => {
  const { filerUtanforOrder, lasFarAndras } = await import('./orderfiler.js');
  const order =
    '# Byggorder\n\n## Får ändras\n\n- `index.html`\n- `src/`\n- `tests/*.test.js`\n\nAllt annat nekas.\n';
  assert.deepEqual(lasFarAndras(order), ['index.html', 'src/', 'tests/*.test.js']);
  assert.deepEqual(filerUtanforOrder(order, ['index.html', 'src/app.js']), []);
  assert.deepEqual(filerUtanforOrder(order, ['tests/mall.test.js']), []);
  // Negativt: fil utanför listan fälls (med filnamnet).
  assert.deepEqual(filerUtanforOrder(order, ['secret.env', 'index.html']), ['secret.env']);
  assert.deepEqual(filerUtanforOrder(order, ['.github/workflows/ci.yml']), ['.github/workflows/ci.yml']);
});

test('index.html laddar besöksräknaren med slug och Zeus besok-adress', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  assert.match(html, /<script src="zeus-besok\.js" data-projekt="\{\{slug\}\}"/);
  assert.match(
    html,
    /data-url="https:\/\/zxxxmxrhvhxpvgqebqhb\.supabase\.co\/functions\/v1\/besok"/,
  );
  assert.match(html, /defer><\/script>/);
});

test('zeus-besok.js skickar sidvisning med sendBeacon text/plain utan cookies', () => {
  const js = readFileSync(join(mall, 'zeus-besok.js'), 'utf8');
  assert.match(js, /navigator\.sendBeacon/);
  assert.match(js, /type:\s*"text\/plain"/);
  assert.match(js, /skicka\("sidvisning"\)/);
  assert.match(js, /navigator\.doNotTrack === "1"/);
  assert.doesNotMatch(js, /document\.cookie/);
  assert.doesNotMatch(js, /localStorage/);
  assert.doesNotMatch(js, /sessionStorage/);
});

test('mallen med insatt slug ryms under MALL_MAX i cloud/provision.py', () => {
  // Läser bara MALL_MAX / template_files; ändrar inte provisioneringen.
  const out = execFileSync(
    'python3',
    [
      '-c',
      'from cloud.provision import MALL_MAX, template_files\n'
      + 'files = template_files("elpriskollen")\n'
      + 'total = sum(len(t.encode()) for _, t in files)\n'
      + 'assert any(r == "zeus-besok.js" for r, _ in files)\n'
      + 'assert any("data-projekt=\\"elpriskollen\\"" in t for r, t in files if r == "index.html")\n'
      + 'print(MALL_MAX, total)\n'
      + 'assert total <= MALL_MAX, (total, MALL_MAX)\n',
    ],
    { cwd: repo, encoding: 'utf8' },
  );
  const [max, total] = out.trim().split(/\s+/).map(Number);
  assert.ok(Number.isFinite(max) && Number.isFinite(total));
  assert.ok(total <= max, `mall ${total} > MALL_MAX ${max}`);
});
