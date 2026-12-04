// HTTP-värden hålls lokal. Importen installerar 091:s riktiga Deno-handler inklusive logik.ts.
import assert from 'node:assert/strict';
import { createInterface } from 'node:readline';

const input = createInterface({ input: process.stdin, crlfDelay: Infinity })[Symbol.asyncIterator]();
async function read() {
  const { value, done } = await input.next();
  assert.equal(done, false);
  return JSON.parse(value);
}
function report(event) { process.stdout.write(JSON.stringify(event) + '\n'); }

const base = 'https://lokal-supabase.invalid';
const key = 'syntetisk-inskrankt-provtjanst';
let handler;
globalThis.Deno = {
  env: { get: name => ({ SUPABASE_URL: base, SUPABASE_SERVICE_ROLE_KEY: key })[name] },
  serve: callback => { assert.equal(handler, undefined); handler = callback; },
};
let count = 0;
globalThis.fetch = async (target, init) => {
  assert.equal(++count, 1);
  assert.equal(target, base + '/rest/v1/rpc/zeus_besok_registrera');
  assert.equal(init.method, 'POST');
  const headers = new Headers(init.headers);
  assert.equal(headers.get('apikey'), key);
  assert.equal(headers.get('authorization'), 'Bearer ' + key);
  assert.equal(headers.get('content-type'), 'application/json');
  report({ event: 'rpc', args: JSON.parse(init.body) });
  const reply = await read();
  assert.equal(reply.sparad, true);
  return Response.json(reply);
};
await import('/edge/index.ts');
assert.equal(typeof handler, 'function');
const { raw, browser } = await read();
const request = new Request(base + '/functions/v1/besok', { method: 'POST', body: raw,
  headers: { 'content-type': 'text/plain;charset=UTF-8', 'user-agent': browser,
             'x-forwarded-for': '198.51.100.87' } });
const response = await handler(request);
assert.equal(response.status, 204);
report({ event: 'response', status: response.status, calls: count });
