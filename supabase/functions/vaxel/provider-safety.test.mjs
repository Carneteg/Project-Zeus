// Actual Edge handler, simulated HTTP/DB only. No network or real keys.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { validUsage, providerPayload, moonshotPriceReady, boundedAttempts, reservationCost, knownRejection } from './provider_safety.ts';
import { fromOpenAIChat, actualCostSek } from './core.ts';

let handler;
globalThis.Deno = { env: { get: n => ({ SUPABASE_URL: 'https://db.invalid',
  SUPABASE_SERVICE_ROLE_KEY: 'fixture-key' })[n] }, serve: h => { handler = h; } };
await import('./index.ts');
const body = { contract_version: 2, workspace: 'zeus', klass: 'granska',
  task_id: '22222222-2222-4222-8222-222222222222', trace_id: 'safety-proof',
  prompt_version: 'p1', exekverare: 'zeus-cloud', idempotency_key: 'safety-proof-key',
  request: { messages: [{ role: 'user', content: 'Synthetic evidence only' }], max_tokens: 100 } };
const price = { provider: 'mistral', model: 'test-model', aktiv: true,
  sek_per_mtok_in: 10, sek_per_mtok_out: 20, sek_per_mtok_cache_las: 1, sek_per_mtok_cache_skriv: 15 };
const good = { choices: [{ finish_reason: 'stop', message: { content: 'Finding' } }],
  usage: { prompt_tokens: 10, completion_tokens: 5 } };
const response = (data, status = 200) => new Response(JSON.stringify(data), { status });

async function exercise({ provider = 'mistral', output = () => response(good),
  patchFail = false, missingCache = false, request = body } = {}) {
  const calls = [], rows = [], patches = []; let reads = 0;
  const model = provider === 'moonshot' ? 'kimi-k3' : 'test-model';
  const original = globalThis.fetch;
  globalThis.fetch = async (url, init = {}) => {
    const u = String(url);
    if (!u.startsWith('https://db.invalid/rest/v1/')) {
      calls.push({ url: u, ...init, payload: JSON.parse(init.body) });
      return output(calls.length);
    }
    const path = u.split('/rest/v1/')[1];
    if (path.startsWith('zeus_installningar')) return response([{ nyckel: 'vaxel.max_forsok', varde: 99 }]);
    if (path.startsWith('zeus_workspaces')) return response([{ id: 'workspace', status: 'aktiv', vaxel_pa: true, tillatna_leverantorer: [provider] }]);
    if (path.startsWith('zeus_klasser')) return response([{ aktiv: true, max_tokens_tak: 2048 }]);
    if (path.startsWith('zeus_routing')) return response([1, 2, 3].map(ordning => ({ ordning, provider, model })));
    if (path.startsWith('zeus_model_locks')) return response([]);
    if (path.startsWith('zeus_model_prices_idag')) return response([{ ...price, provider, model,
      sek_per_mtok_cache_skriv: missingCache ? null : 15 }]);
    if (path.startsWith('zeus_providers')) return response([{ id: provider }]);
    if (path.startsWith('zeus_secrets')) return response([]);
    if (path === 'rpc/zeus_edge_read_secret') { reads++; return response('fixture-provider-key'); }
    if (path === 'zeus_vaxel_log') {
      const row = { id: `log-${rows.length + 1}`, status: 'reserverad', ...JSON.parse(init.body) };
      rows.push(row); return response([{ id: row.id }]);
    }
    if (path.startsWith('zeus_vaxel_log?')) {
      const fields = JSON.parse(init.body); patches.push(fields);
      const id = path.split('eq.')[1];
      const row = rows.find(r => r.id === id);
      // Production guard rejects changes to terminal settlements.
      if (row.status !== 'reserverad') return response({ error: 'immutable terminal row' }, 400);
      Object.assign(row, fields);
      // Simulate a committed PATCH whose acknowledgement was lost.
      if (patchFail && fields.status === 'klar') throw new Error('SECRET acknowledgement');
      return response(null);
    }
    throw new Error('Unexpected fixture path');
  };
  try {
    const res = await handler(new Request('https://edge.invalid', { method: 'POST',
      headers: { Authorization: 'Bearer fixture-key' }, body: JSON.stringify(request) }));
    return { status: res.status, data: await res.json(), calls, rows, patches, reads };
  } finally { globalThis.fetch = original; }
}

test('valid live-shaped success records measured usage; request rejects redirects', async () => {
  const r = await exercise();
  assert.equal(r.status, 200); assert.equal(r.rows[0].status, 'klar');
  assert.equal(r.calls.length, 1); assert.equal(r.calls[0].redirect, 'error');
});
for (const [name, output] of [
  ['timeout', () => { throw new Error('SECRET prompt'); }],
  ['server error', () => response({ error: { type: 'SECRET' } }, 500)],
  ['rate limit without provider envelope', () => response({}, 429)],
  ['gateway 400 without provider envelope', () => response({ message: 'bad gateway' }, 400)],
  ['bad JSON', () => new Response('not json')],
  ['missing usage', () => response({ choices: good.choices })],
  ['negative usage', () => response({ ...good, usage: { prompt_tokens: -1, completion_tokens: 5 } })],
]) test(`${name} retains reservation and makes no fallback call`, async () => {
  const r = await exercise({ output });
  assert.equal(r.status, 502); assert.equal(r.calls.length, 1);
  assert.equal(r.rows[0].status, 'osaker'); assert(r.rows[0].kostnad_sek > 0);
  assert(!JSON.stringify(r.data).includes('SECRET'));
  assert(!r.patches.some(p => 'kostnad_sek' in p));
});
for (const [name, data] of [
  ['Anthropic-shaped 429', { type: 'error', error: { type: 'rate_limit_error', message: 'slow down' } }],
  ['OpenAI-shaped 429', { error: { message: 'Rate limit reached', type: 'requests' } }],
  ['Mistral-shaped 429', { object: 'error', message: 'Requests rate limit exceeded', type: 'rate_limited' }],
]) test(`${name} is a known rejection: 0 kr, then at most two attempts`, async () => {
  const r = await exercise({ output: () => response(data, 429) });
  assert.equal(r.calls.length, 2);
  assert(r.rows.every(row => row.status === 'fel' && row.kostnad_sek === 0));
});
test('known rejection needs the provider envelope, not just the status', () => {
  assert.equal(knownRejection(429, {}), false);
  assert.equal(knownRejection(429, { error: 'text' }), false);
  assert.equal(knownRejection(429, { error: { message: 'x' } }), true);
  assert.equal(knownRejection(500, { error: { message: 'x' } }), false);
  assert.equal(knownRejection(402), true);
});
test('lost settlement acknowledgement preserves immutable measured settlement', async () => {
  const r = await exercise({ patchFail: true });
  assert.equal(r.status, 502); assert.equal(r.calls.length, 1);
  assert.equal(r.rows[0].status, 'klar');
  assert.equal(r.rows[0].kostnad_sek, actualCostSek(fromOpenAIChat(good).usage, price));
});
test('known payment rejection may fall back but never exceeds two attempts', async () => {
  const r = await exercise({ output: () => response({}, 402) });
  assert.equal(r.calls.length, 2); assert(r.rows.every(r => r.kostnad_sek === 0));
});
test('Kimi missing cache price blocks before reading provider key', async () => {
  const r = await exercise({ provider: 'moonshot', missingCache: true });
  assert.equal(r.status, 409); assert.equal(r.calls.length, 0); assert.equal(r.reads, 0);
});
test('actual Kimi transport uses new limit and separates cache writes', async () => {
  const u = { prompt_tokens: 373, completion_tokens: 112, total_tokens: 485,
    completion_tokens_details: { reasoning_tokens: 90 }, prompt_tokens_details: { cache_write_tokens: 256 } };
  const r = await exercise({ provider: 'moonshot', output: () => response({ ...good, usage: u }) });
  assert.equal(r.status, 200); assert.equal(r.calls[0].payload.max_completion_tokens, 100);
  assert(!('max_tokens' in r.calls[0].payload));
  assert.deepEqual(r.calls[0].payload.prompt_cache_options, { mode: 'implicit', ttl: '5m' });
  assert.equal(r.rows[0].cache_skriv_tokens, 256); assert.equal(r.rows[0].tokens_in, 373);
  assert.equal(r.rows[0].tokens_out, 112);
  assert.deepEqual(fromOpenAIChat({ ...good, usage: u }).usage,
    { input_tokens: 117, output_tokens: 112, cache_creation_input_tokens: 256 });
});
test('offline request cannot reach database or provider', async () => {
  const r = await exercise({ request: { ...body, prompt_version: 'kimi-analysis-offline-v1' } });
  assert.equal(r.status, 409); assert.equal(r.reads, 0); assert.equal(r.rows.length, 0); assert.equal(r.calls.length, 0);
});
test('raw token evidence rejects nonfinite, bool, string and inconsistent counts', () => {
  for (const invalid of [null, true, '10', -1, NaN, Infinity, 1.2]) {
    assert.equal(validUsage({ usage: { prompt_tokens: invalid, completion_tokens: 5 } }, true), false);
  }
  assert.equal(validUsage({ usage: { prompt_tokens: 10, completion_tokens: 5,
    prompt_tokens_details: { cached_tokens: 8, cache_write_tokens: 4 } } }, true), false);
  assert.equal(validUsage({ usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 99 } }, true), false);
  assert.equal(validUsage({ usage: { input_tokens: 1, output_tokens: 2 } }, false), true);
  assert.equal(validUsage({}, false), false);
  assert.equal(validUsage(good, true), true);
});
test('price and attempt settings fail closed', () => {
  for (const invalid of [null, undefined, NaN, Infinity, -1, '', true])
    assert.equal(moonshotPriceReady({ ...price, sek_per_mtok_cache_skriv: invalid }), false);
  assert.equal(moonshotPriceReady(price), true);
  assert.equal(boundedAttempts(99), 2); assert.equal(boundedAttempts(NaN), 1);
  assert.deepEqual(providerPayload('mistral', { max_tokens: 5 }), { max_tokens: 5 });
});
test('Kimi reserves full context at highest input component, including cache premium', async () => {
  const bound = reservationCost('moonshot', 'kimi-k3', body.request, price);
  assert(bound >= (1048576 * 15 + 100 * 20) / 1e6);
  const r = await exercise({ provider: 'moonshot', output: () => { throw new Error('timeout'); } });
  assert.equal(r.rows[0].kostnad_sek, bound);
  assert.equal(r.calls.length, 1);
});
test('Kimi reservation includes catalog long-context multiplier', () => {
  const p = { ...price, lang_kontext_troskel: 100000, lang_kontext_faktor: '5' };
  const bound = reservationCost('moonshot', 'kimi-k3', body.request, p);
  const actual = actualCostSek({ input_tokens: 0, output_tokens: 100, cache_creation_input_tokens: 1048476 }, p);
  assert(bound >= actual);
  for (const factor of [0, -1, NaN, Infinity, true, ''])
    assert.equal(moonshotPriceReady({ ...price, lang_kontext_faktor: factor }), false);
});
