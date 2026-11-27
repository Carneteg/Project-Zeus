// Mallens prov: repot har det som byggflödet förutsätter. Byggaren lägger sina egna prov här.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import vm from 'node:vm';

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

test('index.html har väntelista med e-post, samtycke och avregistrering', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  assert.match(html, /id="vantelista"/);
  assert.match(html, /type="email"/);
  assert.match(html, /name="samtycke"/);
  assert.match(html, /samtycker till att ni sparar min e-post/i);
  assert.match(html, /id="vantelista-avregistrera"/);
  assert.match(html, /zeus-vantelista\.js/);
  assert.match(html, /example\.invalid\/zeus-vantelista/);
  const kommentarer = html.match(/<!--[\s\S]*?-->/g) || [];
  assert.ok(kommentarer.some((k) =>
    /får inte publiceras förrän riktig mottagare och avregistrering finns/.test(k)
    && /Publicering kräver eget ja/.test(k)));
  assert.doesNotMatch(html.replace(/<!--[\s\S]*?-->/g, ''), /får inte publiceras förrän/);
  assert.doesNotMatch(html, /id="vantelista-publicering"/);
});

test('väntelisteformuläret postar till låtsad adress utan skript', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  const form = html.match(/<form\b[^>]*\bid="vantelista"[^>]*>/);
  assert.ok(form, 'formuläret saknas');
  assert.match(form[0], /\bmethod="post"/i);
  assert.match(form[0], /\baction="https:\/\/example\.invalid\/zeus-vantelista"/);
});

function oppnaVantelista(url) {
  const statusEl = { textContent: '' };
  const box = { checked: false };
  const falt = { value: '' };
  let lyssnare = null;
  const form = {
    email: falt,
    samtycke: box,
    getAttribute(namn) {
      if (namn === 'data-url') return url;
      if (namn === 'data-projekt') return 'prov';
      return '';
    },
    addEventListener(typ, fn) {
      if (typ === 'submit') lyssnare = fn;
    },
  };
  const anrop = [];
  vm.runInNewContext(readFileSync(join(mall, 'zeus-vantelista.js'), 'utf8'), {
    document: {
      getElementById(id) {
        if (id === 'vantelista') return form;
        if (id === 'vantelista-status') return statusEl;
        return null;
      },
    },
    fetch(adress, opts) {
      anrop.push({ adress, opts });
      return Promise.resolve({ ok: true });
    },
  });
  assert.equal(typeof lyssnare, 'function');
  return {
    anrop,
    falt,
    box,
    submit() {
      lyssnare({ preventDefault() {} });
      return Promise.resolve().then(() => statusEl.textContent);
    },
  };
}

test('väntelistan gör 0 anrop utan samtycke och 1 med', async () => {
  const sida = oppnaVantelista('https://example.test/zeus-vantelista');
  sida.falt.value = 'a@b.co';
  sida.box.checked = false;
  assert.equal(await sida.submit(), 'E-post och samtycke krävs.');
  assert.equal(sida.anrop.length, 0);
  sida.box.checked = true;
  assert.equal(await sida.submit(), 'Du står på väntelistan.');
  assert.equal(sida.anrop.length, 1);
  const opts = sida.anrop[0].opts;
  assert.equal(opts.credentials, 'omit');
  assert.equal(opts.headers['content-type'], 'text/plain');
  const kropp = JSON.parse(opts.body);
  assert.equal(kropp.email, 'a@b.co');
  assert.equal(kropp.samtycke, true);
  assert.equal(kropp.typ, 'vantelista');
});

test('ogiltig e-post skickas inte', async () => {
  const sida = oppnaVantelista('https://example.test/zeus-vantelista');
  sida.falt.value = 'abc';
  sida.box.checked = true;
  assert.equal(await sida.submit(), 'Ange en giltig e-postadress.');
  assert.equal(sida.anrop.length, 0);
});

test('e-post längre än 254 tecken skickas inte', async () => {
  const sida = oppnaVantelista('https://example.test/zeus-vantelista');
  sida.box.checked = true;
  sida.falt.value = `${'a'.repeat(243)}@example.com`;
  assert.equal(sida.falt.value.length, 255);
  assert.equal(await sida.submit(), 'Ange en giltig e-postadress.');
  assert.equal(sida.anrop.length, 0);
  sida.falt.value = `${'a'.repeat(242)}@example.com`;
  assert.equal(sida.falt.value.length, 254);
  assert.equal(await sida.submit(), 'Du står på väntelistan.');
  assert.equal(sida.anrop.length, 1);
});

test('låtsad adress anropas inte ens med giltig e-post och samtycke', async () => {
  const sida = oppnaVantelista('https://example.invalid/zeus-vantelista');
  sida.falt.value = 'a@b.co';
  sida.box.checked = true;
  assert.equal(await sida.submit(), 'Väntelistan är inte kopplad än.');
  assert.equal(sida.anrop.length, 0);
});

test('zeus-vantelista.js skickar text/plain utan cookies eller nycklar', () => {
  const js = readFileSync(join(mall, 'zeus-vantelista.js'), 'utf8');
  assert.match(js, /content-type.*text\/plain/);
  assert.match(js, /credentials:\s*"omit"/);
  assert.match(js, /typ:\s*"vantelista"/);
  assert.doesNotMatch(js, /service_role|SUPABASE_SERVICE|api[_-]?key|sk-[a-zA-Z0-9]/i);
  assert.doesNotMatch(js, /document\.cookie|localStorage|sessionStorage/);
});


test('index.html har kontaktformulär med e-post och meddelande', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  assert.match(html, /id="kontakt"/);
  assert.match(html, /name="meddelande"/);
  assert.match(html, /type="email"/);
  assert.match(html, /zeus-kontakt\.js/);
  assert.match(html, /example\.invalid\/zeus-kontakt/);
});

test('kontaktformuläret postar till låtsad adress utan skript', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  const form = html.match(/<form\b[^>]*\bid="kontakt"[^>]*>/);
  assert.ok(form, 'formuläret saknas');
  assert.match(form[0], /\bmethod="post"/i);
  assert.match(form[0], /\baction="https:\/\/example\.invalid\/zeus-kontakt"/);
});

function oppnaKontakt(url) {
  const statusEl = { textContent: '' };
  const email = { value: '' };
  const meddelande = { value: '' };
  let lyssnare = null;
  const form = {
    email,
    meddelande,
    getAttribute(namn) {
      if (namn === 'data-url') return url;
      if (namn === 'data-projekt') return 'prov';
      return '';
    },
    addEventListener(typ, fn) {
      if (typ === 'submit') lyssnare = fn;
    },
  };
  const anrop = [];
  vm.runInNewContext(readFileSync(join(mall, 'zeus-kontakt.js'), 'utf8'), {
    document: {
      getElementById(id) {
        if (id === 'kontakt') return form;
        if (id === 'kontakt-status') return statusEl;
        return null;
      },
    },
    fetch(adress, opts) {
      anrop.push({ adress, opts });
      return Promise.resolve({ ok: true });
    },
  });
  assert.equal(typeof lyssnare, 'function');
  return {
    anrop,
    email,
    meddelande,
    submit() {
      lyssnare({ preventDefault() {} });
      return Promise.resolve().then(() => statusEl.textContent);
    },
  };
}

test('kontakt gör 0 anrop utan meddelande och 1 med giltig e-post', async () => {
  const sida = oppnaKontakt('https://example.test/zeus-kontakt');
  sida.email.value = 'a@b.co';
  sida.meddelande.value = '';
  assert.equal(await sida.submit(), 'E-post och meddelande krävs.');
  assert.equal(sida.anrop.length, 0);
  sida.meddelande.value = 'Hej';
  assert.equal(await sida.submit(), 'Meddelandet är skickat.');
  assert.equal(sida.anrop.length, 1);
  const opts = sida.anrop[0].opts;
  assert.equal(opts.credentials, 'omit');
  assert.equal(opts.headers['content-type'], 'text/plain');
  const kropp = JSON.parse(opts.body);
  assert.equal(kropp.email, 'a@b.co');
  assert.equal(kropp.meddelande, 'Hej');
  assert.equal(kropp.typ, 'kontakt');
});

test('kontakt: ogiltig e-post skickas inte', async () => {
  const sida = oppnaKontakt('https://example.test/zeus-kontakt');
  sida.email.value = 'abc';
  sida.meddelande.value = 'Hej';
  assert.equal(await sida.submit(), 'Ange en giltig e-postadress.');
  assert.equal(sida.anrop.length, 0);
});

test('kontakt: e-post längre än 254 tecken skickas inte', async () => {
  const sida = oppnaKontakt('https://example.test/zeus-kontakt');
  sida.meddelande.value = 'Hej';
  sida.email.value = `${'a'.repeat(243)}@example.com`;
  assert.equal(sida.email.value.length, 255);
  assert.equal(await sida.submit(), 'Ange en giltig e-postadress.');
  assert.equal(sida.anrop.length, 0);
  sida.email.value = `${'a'.repeat(242)}@example.com`;
  assert.equal(sida.email.value.length, 254);
  assert.equal(await sida.submit(), 'Meddelandet är skickat.');
  assert.equal(sida.anrop.length, 1);
});

test('kontakt: låtsad adress anropas inte ens med giltig e-post och meddelande', async () => {
  const sida = oppnaKontakt('https://example.invalid/zeus-kontakt');
  sida.email.value = 'a@b.co';
  sida.meddelande.value = 'Hej';
  assert.equal(await sida.submit(), 'Kontaktformuläret är inte kopplat än.');
  assert.equal(sida.anrop.length, 0);
});

test('zeus-kontakt.js skickar text/plain utan cookies eller nycklar', () => {
  const js = readFileSync(join(mall, 'zeus-kontakt.js'), 'utf8');
  assert.match(js, /content-type.*text\/plain/);
  assert.match(js, /credentials:\s*"omit"/);
  assert.match(js, /typ:\s*"kontakt"/);
  assert.match(js, /E-post och meddelande krävs/);
  assert.match(js, /Ange en giltig e-postadress/);
  assert.doesNotMatch(js, /service_role|SUPABASE_SERVICE|api[_-]?key|sk-[a-zA-Z0-9]/i);
  assert.doesNotMatch(js, /document\.cookie|localStorage|sessionStorage/);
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
      + 'assert any(r == "zeus-vantelista.js" for r, _ in files)\n'
      + 'assert any(r == "zeus-kontakt.js" for r, _ in files)\n'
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

test('CI har bara jobbet test som kör npm test (Elpriskollen-prov)', async () => {
  const { lasCi, OBLIGATORISK_CHECK } = await import('./mergekrav.js');
  const yml = readFileSync(join(mall, '.github/workflows/ci.yml'), 'utf8');
  const { jobs, harNpmTest } = lasCi(yml);
  assert.deepEqual(jobs, [OBLIGATORISK_CHECK]);
  assert.equal(harNpmTest, true);
  // Inga deploy-/Vercel-steg; kommentaren får nämna att Preview aldrig krävs.
  assert.doesNotMatch(yml, /^\s+run:.*vercel/im);
  assert.doesNotMatch(yml, /uses:.*vercel/i);
  assert.match(yml, /aldrig läggas till som required check|Enda obligatoriska mergekontrollen/i);
});

test('README dokumenterar obligatoriska mergekontroller utan Preview-krav', async () => {
  const { readmeMergeBrister } = await import('./mergekrav.js');
  const md = readFileSync(join(mall, 'README.md'), 'utf8');
  assert.deepEqual(readmeMergeBrister(md), []);
});

test('AGENTS.md förbjuder Vercel Preview som klart-/mergekriterium', () => {
  const md = readFileSync(join(mall, 'AGENTS.md'), 'utf8');
  assert.match(md, /Vercel Preview/);
  assert.match(md, /får aldrig krävas|aldrig.*blockera/i);
  assert.match(md, /npm test/);
});

test('ingen mallfil kräver Vercel Preview eller förhandsvisning', async () => {
  const { mallTextfiler, previewKravIText, exempelSomKravPreview } = await import('./mergekrav.js');
  // Negativt: exempeltexten fälls.
  assert.ok(previewKravIText(exempelSomKravPreview()).length > 0);
  const fel = [];
  for (const fil of mallTextfiler(mall)) {
    // Proven nämner förbjudna formuleringar medvetet; kriterierna finns i övriga mallfiler.
    if (fil.includes(`${mall}/tests/`)) continue;
    const text = readFileSync(fil, 'utf8');
    const hit = previewKravIText(text);
    if (hit.length) fel.push(`${fil}: ${hit.join(' | ')}`);
  }
  assert.deepEqual(fel, []);
});

test('Elpriskollen-slug: liten ändring i mallen behåller grön npm test-yta', () => {
  // Prov: mallen med elpriskollen innehåller CI + testskript (det en ny zeus-projekt-cell får).
  const out = execFileSync(
    'python3',
    [
      '-c',
      'from cloud.provision import template_files\n'
      + 'files = dict(template_files("elpriskollen"))\n'
      +       'ci = files[".github/workflows/ci.yml"]\n'
      + 'assert "npm test" in ci\n'
      + 'assert not any("vercel" in l.lower() and (l.strip().startswith("run:") or "uses:" in l) for l in ci.splitlines())\n'
      + 'readme = files["README.md"]\n'
      + 'assert "Obligatoriska kontroller för merge" in readme\n'
      + 'assert "aldrig blockera" in readme or "får aldrig blockera" in readme\n'
      + 'pkg = __import__("json").loads(files["package.json"])\n'
      + 'assert pkg["scripts"]["test"]\n'
      + 'print("elpriskollen-ok")\n',
    ],
    { cwd: repo, encoding: 'utf8' },
  );
  assert.match(out, /elpriskollen-ok/);
});
