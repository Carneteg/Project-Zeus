// Mallen vercel-api: statisk sida + serverlösa funktioner i api/. Nätverket är mockat; inga nycklar behövs.
import { test, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { hitta, markorer, skapaDokument } from './fakedom.js';
import halsa from '../api/halsa.js';
import konfig from '../api/konfig.js';
import kontakt, { mottagare } from '../api/kontakt.js';
import { starta } from '../app.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const RIKTIG = 'https://hooks.riktig.se/kontakt';
const ursprung = globalThis.fetch;
afterEach(() => { delete process.env.KONTAKT_WEBHOOK_URL; globalThis.fetch = ursprung; });

function anropa(handler, req = {}) {
  const res = { koder: [], headers: {}, kropp: null };
  Object.assign(res, {
    setHeader(k, v) { res.headers[k] = v; },
    status(k) { res.koder.push(k); return res; },
    json(k) { res.kropp = k; return res; },
  });
  return Promise.resolve(handler({ method: 'GET', ...req }, res)).then(() => ({ kod: res.koder.at(-1), kropp: res.kropp, res }));
}

function natet(svar = { ok: true }) {
  const anrop = [];
  globalThis.fetch = async (url, opts) => { anrop.push({ url, opts }); return { ok: svar.ok, json: async () => ({}) }; };
  return anrop;
}

test('.vercelignore släpper ut api/ och sidan, inget annat', () => {
  const regler = readFileSync(join(mall, '.vercelignore'), 'utf8').split('\n').filter((r) => r && !r.startsWith('#'));
  assert.deepEqual(regler, ['/*', '!/index.html', '!/app.js', '!/zeus-besok.js', '!/api/', '!/stil.css', '!/ikon.svg', '!/delning.svg', '!/robots.txt', '!/datakallor.json', '!/vercel.json', '!/sitemap.xml', '!/om.html', '!/kontakt.html', '!/integritet.html']);
});

test('api/halsa svarar 200 ok utan konfiguration', async () => {
  const { kod, kropp } = await anropa(halsa);
  assert.equal(kod, 200);
  assert.deepEqual(kropp, { ok: true });
});

test('mottagaren läses bara från process.env och måste vara en riktig https-adress', async () => {
  assert.equal(mottagare({}), null);
  for (const fel of ['http://hooks.riktig.se/', 'https://localhost/x', `https://${['example', 'invalid'].join('.')}/x`,
    'https://127.0.0.1/x', 'https://169.254.169.254/x', 'https://[::1]/x', 'https://db.internal/x']) {
    assert.equal(mottagare({ KONTAKT_WEBHOOK_URL: fel }), null, fel);
  }
  assert.equal(mottagare({ KONTAKT_WEBHOOK_URL: RIKTIG }), RIKTIG);
  assert.deepEqual((await anropa(konfig)).kropp, { kontakt: false });
  process.env.KONTAKT_WEBHOOK_URL = RIKTIG;
  assert.deepEqual((await anropa(konfig)).kropp, { kontakt: true });
});

test('api/kontakt: 405 för GET, 503 utan mottagare och då inget nätanrop', async () => {
  const anrop = natet();
  assert.equal((await anropa(kontakt)).kod, 405);
  const r = await anropa(kontakt, { method: 'POST', body: { email: 'a@b.co', meddelande: 'Hej' } });
  assert.equal(r.kod, 503);
  assert.equal(anrop.length, 0);
});

test('api/kontakt med mottagare: validerar, skickar vidare en gång och svarar 202; 502 när mottagaren felar', async () => {
  process.env.KONTAKT_WEBHOOK_URL = RIKTIG;
  const anrop = natet();
  const post = (body) => anropa(kontakt, { method: 'POST', body });
  assert.equal((await post({ email: 'a@b.co' })).kod, 400);
  assert.equal((await post({ email: 'abc', meddelande: 'Hej' })).kod, 400);
  assert.equal(anrop.length, 0);
  assert.equal((await post(JSON.stringify({ email: 'a@b.co', meddelande: 'Hej' }))).kod, 202);
  assert.equal(anrop.length, 1);
  assert.equal(anrop[0].url, RIKTIG);
  assert.deepEqual(JSON.parse(anrop[0].opts.body), { typ: 'kontakt', email: 'a@b.co', meddelande: 'Hej' });
  assert.equal((await post({ email: 'a@b.co', meddelande: 'Hej', webbplats: 'http://spam' })).kod, 202, 'honungsfällan');
  assert.equal((await post({ email: 'a@b.co', meddelande: 'Hej', extra: 1 })).kod, 400, 'okänt fält');
  assert.equal((await post({ email: 'a@b.co', meddelande: 'x'.repeat(4001) })).kod, 400, 'för långt meddelande');
  assert.equal((await post(JSON.stringify({ email: 'a@b.co', meddelande: 'x'.repeat(9000) }))).kod, 413, 'för stor kropp');
  assert.equal(anrop.length, 1, 'inget av ovanstående skickas vidare');
  natet({ ok: false });
  assert.equal((await post({ email: 'a@b.co', meddelande: 'Hej' })).kod, 502);
});

function sida(konfigSvar) {
  const doc = skapaDokument({ 'api-status': {}, 'kontakt-plats': {} });
  const anrop = [];
  const fetch = async (url, opts) => {
    anrop.push({ url, opts });
    const data = url === '/api/halsa' ? { ok: true } : url === '/api/konfig' ? konfigSvar : { ok: true };
    return { ok: data !== null, json: async () => data };
  };
  return { doc, anrop, starta: () => starta({ document: doc, fetch }) };
}

test('sidan: utan konfigurerad mottagare renderas inget kontaktformulär', async () => {
  for (const svar of [{ kontakt: false }, null]) {
    const s = sida(svar);
    assert.deepEqual(await s.starta(), { kontakt: false });
    assert.equal(s.doc.getElementById('kontakt-plats').children.length, 0);
    assert.equal(s.doc.getElementById('api-status').textContent, 'Funktionen svarar.');
  }
});

test('sidan: med mottagare renderas formuläret med markören kontakt och postar till /api/kontakt', async () => {
  const s = sida({ kontakt: true });
  assert.deepEqual(await s.starta(), { kontakt: true });
  const plats = s.doc.getElementById('kontakt-plats');
  assert.deepEqual(markorer(plats), ['kontakt']);
  const form = hitta(plats, (e) => e.tagName === 'FORM');
  assert.equal(form.action, '/api/kontakt');
  assert.ok(!hitta(plats, (e) => e.name === 'email'));
  hitta(plats, (e) => e.name === 'meddelande').value = 'Hej';
  await form.lyssnare.submit({ preventDefault() {} });
  const sista = s.anrop.at(-1);
  assert.equal(sista.url, '/api/kontakt');
  assert.equal(sista.opts.credentials, 'omit');
  assert.equal(hitta(plats, (e) => e.id === 'kontakt-status').textContent, 'Meddelandet är skickat.');
});

test('funktionerna läser konfiguration bara från process.env', () => {
  for (const f of readdirSync(join(mall, 'api'))) {
    const js = readFileSync(join(mall, 'api', f), 'utf8');
    assert.doesNotMatch(js, /readFileSync|\.env['"]|dotenv/, f);
  }
  assert.match(readFileSync(join(mall, 'api/kontakt.js'), 'utf8'), /env = process\.env/);
});
