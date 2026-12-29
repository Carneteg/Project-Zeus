import test from 'node:test';
import assert from 'node:assert/strict';
import { provHandler } from '../supabase/functions/support-prov/core.mjs';

const nyckel = 'pahittad-provnyckel-'.repeat(2), service = 'pahittad-service';
const id = '00000000-0000-4000-8000-000000000531', ref = '00000000-0000-4000-8000-000000000001';
const anrop = (kropp, auth = 'Bearer ' + nyckel) =>
  new Request('https://zeus.invalid', { method: 'POST', headers: { Authorization: auth }, body: typeof kropp === 'string' ? kropp : JSON.stringify(kropp) });
const giltig = (metod = 'las', args = { p_ref: ref }) => ({ provId: id, metod, args });
const med = (fetcher) => provHandler({ url: 'https://db.invalid', serviceKey: service, fetcher });

test('de tre metoderna når bara sina egna funktioner', async () => {
  const sett = [];
  const h = med(async (url, o) => { sett.push([url, JSON.parse(o.body), o.headers.apikey, o.redirect]); return Response.json({ lage: 'pagar' }); });
  for (const [m, a] of [['lamna', { p_ref: ref }], ['las', { p_ref: ref }], ['kvittera', { p_ref: ref, p_handelse: 'frigjord' }]]) {
    const r = await h(anrop(giltig(m, a)));
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('cache-control'), 'no-store');
  }
  assert.deepEqual(sett.map((s) => s[0].split('/rpc/')[1]), ['zeus_support_prov_lamna_531', 'zeus_support_prov_svar_531', 'zeus_support_prov_kvittera_531']);
  assert.deepEqual(sett[0].slice(1), [{ p_id: id, p_nyckel: nyckel, p_ref: ref }, service, 'manual']);
});

test('fel form når aldrig databasen', async () => {
  let antal = 0;
  const h = med(async () => { antal++; return Response.json({}); });
  for (const k of ['{', 'null', '[]', giltig('skapa'), giltig('constructor'), giltig('__proto__'), { ...giltig(), provId: 'x' }, { ...giltig(), provId: [id] }, { ...giltig(), extra: 1 },
    giltig('las', { p_ref: 'x' }), giltig('las', { p_ref: ref, p_id: id }), giltig('las', { p_ref: ref, p_nyckel: 'x' }), giltig('las', null),
    giltig('kvittera'), giltig('kvittera', { p_ref: ref, p_handelse: 1 }), 'x'.repeat(2049)]) {
    assert.equal((await h(anrop(k))).status, 400, JSON.stringify(k));
  }
  for (const a of ['', 'Bearer kort', 'Basic ' + nyckel, 'Bearer ' + 'x'.repeat(600)]) assert.equal((await h(anrop(giltig(), a))).status, 401);
  assert.equal((await h(new Request('https://zeus.invalid'))).status, 405);
  assert.equal(antal, 0);
});

test('fel ger fasta texter utan nycklar', async () => {
  const lacka = service + nyckel;
  for (const [fetcher, status] of [
    [async () => new Response(lacka, { status: 400 }), 403],
    ...[401, 404, 409, 429, 500].map((status) => [async () => new Response(lacka, { status }), 503]),
    [async () => new Response('', { status: 302, headers: { Location: 'https://annan.invalid' } }), 503],
    [async () => { throw new Error(lacka); }, 503],
    [async () => new Response('x'.repeat(8193)), 503],
    [async () => Response.json([1]), 503]]) {
    const r = await med(fetcher)(anrop(giltig()));
    const text = await r.text();
    assert.equal(r.status, status);
    assert.ok(!text.includes(service) && !text.includes(nyckel));
  }
  assert.equal((await provHandler({})(anrop(giltig()))).status, 503);
});
