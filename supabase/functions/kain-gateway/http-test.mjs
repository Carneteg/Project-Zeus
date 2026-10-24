// Node 22+: node --experimental-strip-types supabase/functions/kain-gateway/http-test.mjs
// HTTP-nivåtest utan nätverk eller riktiga token: globalThis.Deno shimmas,
// fetch stubbas mot REST/RPC och hela handlern från index.ts körs.
// Täcker: fel/rätt token, token i URL, dubbel claim, CORS-absens, metodspärr,
// action-validering, RPC-mappning, secretredigering i loggar och svar.
import assert from 'node:assert/strict';

const TOKEN = 'zkain_' + 'e'.repeat(64);
const FEL_TOKEN = 'zkain_' + 'f'.repeat(64);
const tokenHash = async (t) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t)))].map((b) => b.toString(16).padStart(2, '0')).join('');
const TOKEN_ID = '11111111-2222-3333-4444-555555555555';
const JOBB = '3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b';

let handler;
const loggar = [];
globalThis.console = { ...console, warn: (...a) => { loggar.push(a.join(' ')); } };
globalThis.Deno = {
  env: { get: (k) => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_SERVICE_ROLE_KEY: 'synthetic-service' }[k]) },
  serve: (h) => { handler = h; },
};

const rpcAnrop = [];
let claimRaknare = 0, slutforSvar = { id: JOBB, status: 'completed' }, mode = 'normal';
globalThis.fetch = async (url, options = {}) => {
  const kropp = options.body ?? '';
  assert(!String(kropp).includes(TOKEN), 'token får aldrig skickas till RPC');
  assert(!String(kropp).includes(FEL_TOKEN), 'fel token får aldrig skickas till RPC');
  rpcAnrop.push({ url: String(url), body: JSON.parse(kropp || '{}') });

  if (String(url).includes('/rpc/kain_token_uppslag')) {
    const { p_sha256 } = JSON.parse(kropp);
    const ratt = await tokenHash(TOKEN);
    if (mode === 'error') return new Response('SYNTHETIC-DB-ERROR-DO-NOT-ECHO', { status: 500 });
    return new Response(JSON.stringify(p_sha256 === ratt ? [{ id: TOKEN_ID, token_sha256: ratt }] : []));
  }
  if (String(url).includes('/rpc/kain_claim')) {
    claimRaknare += 1;
    return new Response(JSON.stringify(claimRaknare === 1 ? [{
      id: JOBB, workspace_id: '22222222-3333-4444-5555-666666666666', agent_profile: 'kain-main',
      payload: { uppgift: 'testa' }, status: 'claimed', attempts: 1, max_attempts: 3, fence: 1,
      lease_until: '2030-01-01T00:00:00Z', priority: 100, run_after: '2026-10-24T07:00:00Z',
      claimed_at: '2026-10-24T07:00:01Z', claimed_by: 'kain-production',
      completed_at: null, cost_sek: '0.0000', created_at: '2026-10-24T07:00:00Z',
      error: null, heartbeat_at: '2026-10-24T07:00:01Z', idempotency_key: 'test',
      result: null, started_at: null, tokens_in: 0, tokens_out: 0,
    }] : []));
  }
  if (String(url).includes('/rpc/kain_slutfor')) return new Response(JSON.stringify(slutforSvar));
  if (String(url).includes('/rpc/kain_heartbeat')) return new Response(JSON.stringify({ id: JOBB, lease_until: '2030-01-01' }));
  if (String(url).includes('/rpc/kain_framsteg')) return new Response(JSON.stringify({ id: JOBB, event: 'framsteg' }));
  if (String(url).includes('/rpc/kain_frigor')) return new Response(JSON.stringify({ id: JOBB, status: 'pending' }));
  throw new Error('oväntad RPC: ' + url);
};

await import('./index.ts');
assert(handler, 'handlern registrerades');

const post = (body, { token = TOKEN, url = 'https://example.invalid', extraHeaders = {} } = {}) =>
  handler(new Request(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}), ...extraHeaders },
    body: JSON.stringify(body),
  }));

// 1. Machine-to-machine: ingen CORS, OPTIONS nekas, bara POST.
let r = await handler(new Request('https://example.invalid', { method: 'OPTIONS' }));
assert.equal(r.status, 405);
assert.equal(r.headers.get('Access-Control-Allow-Origin'), null);
r = await handler(new Request('https://example.invalid', { method: 'GET', headers: { Authorization: `Bearer ${TOKEN}` } }));
assert.equal(r.status, 405);

// 2. Token i URL nekas innan auth ens prövas.
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' }, { url: 'https://example.invalid?token=' + TOKEN });
assert.equal(r.status, 400);
assert((await r.json()).fel.meddelande.includes('frågesträng'));

// 3. Saknad/fel token → 401 utan läckage.
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' }, { token: null });
assert.equal(r.status, 401);
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' }, { token: FEL_TOKEN });
assert.equal(r.status, 401);
assert.equal(rpcAnrop.filter((a) => a.url.includes('kain_token_uppslag')).length, 1, 'bara fel-token-fallet når uppslaget; saknad token stoppas före');

// 4. Rätt token: claim ger exakt envelope utan interna DB-fält; andra claimet ger null.
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim', lease_seconds: 300 });
assert.equal(r.status, 200);
let svar = await r.json();
assert.equal(svar.contract_version, 2);
assert.equal(svar.resultat.job.id, JOBB);
assert.equal(svar.resultat.job.agent_profile, 'kain-main');
assert.deepEqual(Object.keys(svar.resultat.job).sort(), [
  'agent_profile', 'attempts', 'fence', 'id', 'lease_until', 'max_attempts',
  'payload', 'priority', 'run_after', 'status', 'workspace_id',
]);
assert.equal('claimed_at' in svar.resultat.job, false, 'interna DB-fält får inte lämna gatewayn');
assert.equal('idempotency_key' in svar.resultat.job, false, 'idempotensnyckeln hör inte till agent-envelopen');
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' });
assert.equal((await r.json()).resultat.job, null);

// 5. Action-validering: heartbeat utan job_id, okänd action.
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'heartbeat' });
assert.equal(r.status, 400);
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'mystisk' });
assert.equal(r.status, 400);

// 6. complete mappas till kain_slutfor med rätt parametrar.
r = await post({
  contract_version: 2, instance: 'kain-prod-1', action: 'complete', job_id: JOBB,
  fence: 1, status: 'completed', result: { svar: 'klart' }, tokens_in: 10, tokens_out: 20, cost_sek: 0.5,
});
assert.equal(r.status, 200);
const slutfor = rpcAnrop.find((a) => a.url.includes('kain_slutfor'));
assert.equal(slutfor.body.p_token, TOKEN_ID);
assert.equal(slutfor.body.p_status, 'completed');
assert.equal(slutfor.body.p_tokens_in, 10);
assert.equal(slutfor.body.p_cost_sek, 0.5);
assert.equal(slutfor.body.p_fence, 1);

// 7. RPC-spärr passerar som 409 med spärrens meddelande; internt fel blir generiskt.
slutforSvar = null; mode = 'sparr';
globalThis.fetch = async (url, options = {}) => {
  if (String(url).includes('/rpc/kain_token_uppslag')) return new Response(JSON.stringify([{ id: TOKEN_ID, token_sha256: await tokenHash(TOKEN) }]));
  return new Response(JSON.stringify({ message: 'kain_spärr: leasen har gått ut' }), { status: 400 });
};
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'heartbeat', job_id: JOBB, fence: 1 });
assert.equal(r.status, 409);
svar = await r.json();
assert.equal(svar.fel.kod, 'sparr');
assert(svar.fel.meddelande.includes('leasen har gått ut'));

mode = 'internt';
globalThis.fetch = async (url, options = {}) => {
  if (String(url).includes('/rpc/kain_token_uppslag')) return new Response(JSON.stringify([{ id: TOKEN_ID, token_sha256: await tokenHash(TOKEN) }]));
  return new Response('connection to db failed at 10.0.0.1', { status: 500 });
};
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' });
assert.equal(r.status, 500);
const felsvar = await r.json();
assert.equal(felsvar.fel.kod, 'internt_fel');
assert(!felsvar.fel.meddelande.includes('10.0.0.1'), 'interna detaljer får inte läcka');

// 8. Tokenfelet vid uppslag (databas-fel) ger generiskt 500, aldrig råtext.
mode = 'error';
globalThis.fetch = async (url, options = {}) => {
  if (String(url).includes('/rpc/kain_token_uppslag')) return new Response('SYNTHETIC-DB-ERROR-DO-NOT-ECHO', { status: 500 });
  return new Response('[]');
};
r = await post({ contract_version: 2, instance: 'kain-prod-1', action: 'claim' });
assert.equal(r.status, 500);
assert(!(await r.text()).includes('SYNTHETIC-DB-ERROR'));

// 9. Ingen token i loggarna.
const alltLoggat = loggar.join('\n');
assert(!alltLoggat.includes(TOKEN));
assert(!alltLoggat.includes(FEL_TOKEN));

console.log('PASS kain-gateway: metod/CORS, token-i-URL, fel/rätt token, dubbel claim, validering, RPC-mappning, spärr/internt fel, inga läckage');
