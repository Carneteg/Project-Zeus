// Den statiska mallens egna prov (besöksräknaren och formulären). Gemensamma prov: gemensam.test.js, arlighet.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import vm from 'node:vm';
import { hitta, markorer, skapaDokument } from './fakedom.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');

test('index.html laddar besöksräknaren med slug och Zeus besok-adress (alltid markören besok)', () => {
  // I Zeus-mallen står {{slug}}; i ett provisionerat projektrepo är sluggen redan insatt.
  const html = readFileSync(join(mall, 'index.html'), 'utf8');
  assert.match(html, /<script src="zeus-besok\.js" data-projekt="(?:\{\{slug\}\}|[a-z0-9][a-z0-9-]{0,30})" data-zeus-prov="besok"/);
  assert.match(html, /data-url="https:\/\/zxxxmxrhvhxpvgqebqhb\.supabase\.co\/functions\/v1\/besok" defer><\/script>/);
});

test('zeus-besok.js skickar sidvisning med sendBeacon text/plain utan cookies', () => {
  const js = readFileSync(join(mall, 'zeus-besok.js'), 'utf8');
  for (const re of [/navigator\.sendBeacon/, /type:\s*"text\/plain"/, /skicka\("sidvisning"\)/, /navigator\.doNotTrack === "1"/]) {
    assert.match(js, re);
  }
  assert.doesNotMatch(js, /document\.cookie|localStorage|sessionStorage/);
});

test('formulärskripten: text/plain, inga cookies, ingen lagring', () => {
  for (const f of ['zeus-vantelista.js', 'zeus-kontakt.js']) {
    const js = readFileSync(join(mall, f), 'utf8');
    assert.match(js, /credentials: "omit", headers: \{ "content-type": "text\/plain" \}/);
    assert.doesNotMatch(js, /document\.cookie|localStorage|sessionStorage|inte kopplat? än/i);
  }
});

// Formulärärlighet: väntelista och kontakt renderas bara när en riktig mottagare är registrerad.
function oppna(skript, id, data) {
  const doc = skapaDokument({ [id]: { projekt: 'prov', ...data } });
  const anrop = [];
  vm.runInNewContext(readFileSync(join(mall, skript), 'utf8'), {
    document: doc, fetch: (adress, opts) => { anrop.push({ adress, opts }); return Promise.resolve({ ok: true, status: 200, json: async () => ({ ok: true }) }); },
  });
  const plats = doc.getElementById(id);
  const form = hitta(plats, (e) => e.tagName === 'FORM');
  return {
    plats, form, anrop, falt: (n) => hitta(plats, (e) => e.name === n),
    async submit() {
      form.lyssnare.submit({ preventDefault() {} });
      await new Promise((r) => setImmediate(r));
      return hitta(plats, (e) => e.role === 'status').textContent;
    },
  };
}
const RIKTIG = 'https://formular.riktig.se/zeus';
const vantelista = (url, avregistreraUrl = RIKTIG + '/avreg') =>
  oppna('zeus-vantelista.js', 'vantelista-plats', { url, avregistreraUrl });
const kontakt = (url) => oppna('zeus-kontakt.js', 'kontakt-plats', { url });

test('index.html har tomma platser för väntelista och kontakt, inget färdigt formulär', () => {
  const html = readFileSync(join(mall, 'index.html'), 'utf8').replace(/<!--[\s\S]*?-->/g, '');
  assert.doesNotMatch(html, /<form\b|data-zeus-prov="(kontakt|vantelista)"/i);
  assert.match(html, /<div id="vantelista-plats"[^>]*data-url=""[^>]*data-avregistrera-url=""/);
  assert.match(html, /<div id="kontakt-plats"[^>]*data-url=""/);
  assert.match(html, /zeus-vantelista\.js[\s\S]*zeus-kontakt\.js/);
});

test('utan riktig mottagare renderas inget formulär', () => {
  for (const url of ['', `https://${['example', 'invalid'].join('.')}/x`, 'http://formular.riktig.se/x', 'https://localhost/x', 'https://10.0.0.1/x']) {
    assert.equal(vantelista(url).plats.children.length, 0, url);
    assert.equal(kontakt(url).plats.children.length, 0, url);
  }
  assert.equal(vantelista(RIKTIG, '').form, null, 'väntelistan kräver riktig avregistrering');
});

test('väntelistan med mottagare: markör, samtycke, avregistrering, 0 anrop utan samtycke och 1 med', async () => {
  const v = vantelista(RIKTIG);
  assert.equal(v.form.action, RIKTIG);
  assert.deepEqual(markorer(v.plats), ['vantelista']);
  assert.ok(hitta(v.plats, (e) => e.id === 'vantelista-avregistrera' && e.href === RIKTIG + '/avreg'));
  assert.ok(hitta(v.plats, (e) => /samtycker till att ni sparar min e-post/.test(e.textContent)));
  v.falt('email').value = 'a@b.co';
  assert.equal(await v.submit(), 'E-post och samtycke krävs.');
  v.falt('samtycke').checked = true;
  for (const fel of ['abc', `${'a'.repeat(243)}@example.com`]) {
    v.falt('email').value = fel;
    assert.equal(await v.submit(), 'Ange en giltig e-postadress.');
  }
  assert.equal(v.anrop.length, 0);
  v.falt('email').value = `${'a'.repeat(242)}@example.com`;
  assert.equal(await v.submit(), 'Du står på väntelistan.');
  assert.equal(v.anrop.length, 1);
  const { adress, opts } = v.anrop[0];
  assert.deepEqual([adress, opts.credentials, opts.headers['content-type']], [RIKTIG, 'omit', 'text/plain']);
  const k = JSON.parse(opts.body);
  assert.deepEqual([k.samtycke, k.typ, k.projekt], [true, 'vantelista', 'prov']);
});

test('kontakt med mottagare: markör, 0 anrop utan meddelande, 1 med', async () => {
  const k = oppna('zeus-kontakt.js', 'kontakt-plats', { url: RIKTIG, svar: 'epost' });
  assert.deepEqual(markorer(k.plats), ['kontakt']);
  k.falt('email').value = 'a@b.co';
  assert.equal(await k.submit(), 'E-post och meddelande krävs.');
  k.falt('meddelande').value = 'Hej';
  assert.equal(await k.submit(), 'Meddelandet är skickat.');
  k.falt('email').value = 'abc';
  assert.equal(await k.submit(), 'Ange en giltig e-postadress.');
  assert.equal(k.anrop.length, 1);
  const b = JSON.parse(k.anrop[0].opts.body);
  assert.deepEqual([b.email, b.meddelande, b.typ, k.anrop[0].opts.credentials], ['a@b.co', 'Hej', 'kontakt', 'omit']);
});

test('kontakt frågar normalt inte efter adress', async () => {
  const k = kontakt(RIKTIG);
  assert.ok(!k.falt('email'));
  k.falt('meddelande').value = 'Hej';
  await k.submit();
  assert.ok(!('email' in JSON.parse(k.anrop[0].opts.body)));
});
