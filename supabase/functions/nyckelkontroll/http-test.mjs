// Node 22+: run with --experimental-strip-types. No network or real keys.
import assert from 'node:assert/strict';
let handler,mode='normal',reads=0;
globalThis.Deno={env:{get:k=>({SUPABASE_URL:'https://example.invalid',SUPABASE_SERVICE_ROLE_KEY:'synthetic-service',SUPABASE_ANON_KEY:'synthetic-anon'}[k])},serve:h=>handler=h};
globalThis.fetch=async(url,options)=>{
  if(url.includes('/rest/v1/zeus_installningar?'))return new Response(JSON.stringify([{varde:'https://api.eu.mistral.ai/v1'}]));
  if(url.includes('/rpc/is_admin'))return new Response('true');
  if(url.includes('/rpc/zeus_edge_secrets_to_check')){
    if(mode==='error')return new Response('SYNTHETIC-SECRET-DO-NOT-ECHO',{status:500});
    return new Response(JSON.stringify([{id:'0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b',workspace_slug:'zeus',kind:'anthropic'}]));
  }
  if(url.includes('/rpc/zeus_edge_read_secret_for_check')){reads++;return new Response(JSON.stringify('SYNTHETIC-SECRET-DO-NOT-ECHO'));}
  if(url.includes('/rpc/zeus_edge_report_check')){assert(!options.body.includes('SYNTHETIC-SECRET'));return new Response('null');}
  assert.equal(url,'https://api.anthropic.com/v1/models');
  assert.equal(options.headers['x-api-key'],'SYNTHETIC-SECRET-DO-NOT-ECHO');
  return new Response('',{status:200});
};
await import('./index.ts');
const origin='https://zeus-kommandobrygga.superisle32.chatgpt.site';
let r=await handler(new Request('https://example.invalid',{method:'OPTIONS',headers:{Origin:origin}}));
assert.equal(r.status,200);assert.equal(reads,0);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert(r.headers.get('Access-Control-Allow-Headers').includes('authorization'));
r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2})}));
assert.equal(r.status,200);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert.deepEqual(await r.json(),{contract_version:2,kontrollerade:1});assert.equal(reads,1);
r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2,secret_id:'0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b'})}));assert.equal(r.status,403);assert.equal(reads,1);
r=await handler(new Request('https://example.invalid',{method:'POST',headers:{Authorization:'Bearer synthetic-owner'},body:JSON.stringify({contract_version:2,secret_id:'0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b'})}));assert.equal(r.status,200);assert((await r.json()).resultat);
mode='error';r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2})}));assert.equal(r.status,500);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert(!(await r.text()).includes('SYNTHETIC-SECRET'));
console.log('PASS HTTP preflight, free provider check, owner-only targeted retry, CORS on errors and no secret echo');
