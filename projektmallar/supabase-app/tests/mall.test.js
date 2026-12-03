// Mallen supabase-app. Supabase-klienten och nätverket är mockade; inga nycklar behövs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { hitta, markorer, skapaDokument } from './fakedom.js';
import { rlsFel } from './rls.js';
import konfigHandler, { konfig, publik } from '../api/konfig.js';
import { starta } from '../app.js';

const mall = join(dirname(fileURLToPath(import.meta.url)), '..');
const jwt = (roll) => ['eyJhbGciOiJIUzI1NiJ9', Buffer.from(JSON.stringify({ role: roll })).toString('base64url'), 'x'].join('.');
const URL_ = 'https://abcdefgh.supabase.co';

test('/api/konfig: bara från process.env, bara publik nyckel, 503 utan konfiguration', () => {
  assert.equal(konfig({}), null);
  assert.equal(konfig({ SUPABASE_URL: 'http://abc.supabase.co', SUPABASE_ANON_KEY: jwt('anon') }), null);
  assert.equal(konfig({ SUPABASE_URL: URL_, SUPABASE_ANON_KEY: jwt('service_' + 'role') }), null, 'hemlig nyckel lämnas aldrig ut');
  assert.equal(publik('sb_' + 'secret_abcdefgh'), false);
  assert.equal(publik('sb_publishable_abc'), true);
  assert.deepEqual(konfig({ SUPABASE_URL: URL_ + '/', SUPABASE_ANON_KEY: jwt('anon') }),
    { supabaseUrl: URL_, supabaseAnonKey: jwt('anon') });
  const res = { h: {}, setHeader(k, v) { res.h[k] = v; }, status(k) { res.kod = k; return res; }, json: () => res };
  delete process.env.SUPABASE_URL;
  konfigHandler({ method: 'GET' }, res);
  assert.equal(res.kod, 503);
  assert.equal(res.h['cache-control'], 'no-store');
  assert.match(readFileSync(join(mall, 'api/konfig.js'), 'utf8'), /env = process\.env/);
});

test('migrationerna har RLS på varje tabell; öppna policyer och anon-rättigheter fälls', () => {
  const dir = join(mall, 'supabase/migrations');
  const filer = readdirSync(dir).filter((f) => f.endsWith('.sql'));
  assert.ok(filer.length > 0);
  for (const f of filer) assert.deepEqual(rlsFel(readFileSync(join(dir, f), 'utf8'), f), [], f);
  const t = 'create table public.x (id int, user_id uuid);\nalter table public.x enable row level security;\n';
  const p = (rest) => `${t}create policy "a" on public.x ${rest};`;
  const ratt = p('for all to authenticated using ((select auth.uid()) = user_id) with check (user_id = auth.uid())');
  assert.deepEqual(rlsFel(ratt), []);
  assert.deepEqual(rlsFel('create table private.y (id int);'), [], 'private exponeras inte av API:t');
  for (const [sql, ord] of [[t.split('\n')[0], 'enable row'], [t, 'saknar policy'],
    [p('for select to authenticated using (true)'), 'using'],
    [p('for select to authenticated, anon using (auth.uid() is not null)'), 'exakt authenticated'],
    [p('for select to authenticated using (auth.uid() is not null)'), 'using'],
    [p('for select using (auth.uid() = user_id)'), 'exakt authenticated'],
    [p('for update to authenticated using (auth.uid() = user_id)'), 'with check'],
    [p('for insert to authenticated with check (auth.uid() = user_id or true)'), 'with check'],
    [`${t}create policy "a" on private.x for select to authenticated using (auth.uid() = user_id);`, 'saknar policy'],
    [t + 'grant select on public.x to anon;', 'anon']]) {
    assert.ok(rlsFel(sql).some((f) => f.includes(ord)), `${ord}: ${sql}`);
  }
});

function klient({ session = null, rader = [] } = {}) {
  const logg = [];
  const q = (tabell) => ({
    select: (k) => (logg.push(['select', tabell, k]), q(tabell)),
    order: async () => ({ data: rader, error: null }),
    insert: async (r) => (logg.push(['insert', tabell, r]), rader.unshift(r), { error: null }),
  });
  const sb = { from: q, auth: {
    getSession: async () => ({ data: { session } }),
    signInWithOtp: async (a) => (logg.push(['otp', a]), { error: null }),
    signOut: async () => logg.push(['ut']),
    onAuthStateChange: (fn) => { sb.byt = fn; },
  } };
  return { sb, logg };
}

async function sida(konfigSvar, k = klient()) {
  const doc = skapaDokument({ status: {}, 'inloggning-plats': {}, 'data-plats': {} });
  const skapade = [];
  await starta({ document: doc, fetch: async () => ({ ok: konfigSvar !== null, json: async () => konfigSvar }),
    location: { origin: 'https://projekt.riktig.se' }, skapaKlient: async (u, n) => (skapade.push([u, n]), k.sb) });
  return { skapade, plats: (id) => doc.getElementById(id), ...k };
}

test('utan konfiguration: ingen klient, ingen inloggning, inga data', async () => {
  const s = await sida(null);
  assert.deepEqual([s.skapade.length, s.plats('inloggning-plats').children.length, s.plats('data-plats').children.length], [0, 0, 0]);
  assert.equal(s.plats('status').textContent, 'Inloggningen är inte konfigurerad ännu.');
});

test('konfigurerad utan session: inloggningsformulär med markör, e-postlänk via signInWithOtp', async () => {
  const s = await sida({ supabaseUrl: URL_, supabaseAnonKey: 'publik' });
  assert.deepEqual(s.skapade, [[URL_, 'publik']]);
  const login = s.plats('inloggning-plats');
  assert.deepEqual(markorer(login), ['inloggning']);
  for (const adress of ['abc', 'a@b.co']) {
    hitta(login, (e) => e.name === 'email').value = adress;
    await hitta(login, (e) => e.tagName === 'FORM').lyssnare.submit({ preventDefault() {} });
  }
  assert.deepEqual(s.logg, [['otp', { email: 'a@b.co', options: { emailRedirectTo: 'https://projekt.riktig.se' } }]]);
  assert.equal(s.plats('data-plats').children.length, 0);
});

test('inloggad: egna rader visas med markören data och en ny rad sparas', async () => {
  const s = await sida({ supabaseUrl: URL_, supabaseAnonKey: 'publik' }, klient({ session: { user: { id: 'u1' } }, rader: [{ text: 'Första' }] }));
  const data = s.plats('data-plats');
  assert.deepEqual(markorer(data), ['data']);
  assert.equal(s.plats('inloggning-plats').children.length, 0);
  assert.ok(hitta(data, (e) => e.tagName === 'LI' && e.textContent === 'Första'));
  hitta(data, (e) => e.name === 'text').value = 'Andra';
  await hitta(data, (e) => e.id === 'ny-anteckning').lyssnare.submit({ preventDefault() {} });
  assert.deepEqual(s.logg.find((l) => l[0] === 'insert'), ['insert', 'anteckningar', { text: 'Andra' }]);
  assert.ok(hitta(s.plats('data-plats'), (e) => e.tagName === 'LI' && e.textContent === 'Andra'));
  await s.sb.byt('SIGNED_OUT', null);
  assert.deepEqual(markorer(s.plats('inloggning-plats')), ['inloggning']);
  assert.equal(s.plats('data-plats').children.length, 0);
});
