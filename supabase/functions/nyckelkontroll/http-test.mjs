// Node 22+: run with --experimental-strip-types. No network or real keys.
import assert from 'node:assert/strict';
let handler,mode='normal',reads=0;
globalThis.Deno={env:{get:k=>({SUPABASE_URL:'https://example.invalid',SUPABASE_SERVICE_ROLE_KEY:'synthetic-service',SUPABASE_ANON_KEY:'synthetic-anon'}[k])},serve:h=>handler=h};
globalThis.fetch=async(url,options)=>{
  if(mode==='vertex')return vertexFetch(url,options);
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
// Vertex: syntetiskt servicekonto med en nyckel som skapas här.
const pair=await crypto.subtle.generateKey({name:'RSASSA-PKCS1-v1_5',modulusLength:2048,publicExponent:new Uint8Array([1,0,1]),hash:'SHA-256'},true,['sign','verify']);
const der=new Uint8Array(await crypto.subtle.exportKey('pkcs8',pair.privateKey));
const PEM=`-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der))}\n-----END PRIVATE KEY-----\n`;
const SA=JSON.stringify({type:'service_account',project_id:'zeus-test-123',private_key:PEM,client_email:'zeus-vertex@zeus-test-123.iam.gserviceaccount.com'});
let vertexCount=0,vertexReport=null,countStatus=200;
async function vertexFetch(url,options){
  if(url.includes('/rpc/is_admin'))return new Response('true');
  if(url.includes('nyckel=eq.leverantor.gemini_vertex_eu.region'))return new Response(JSON.stringify([{varde:'eu'}]));
  if(url.includes('/rest/v1/zeus_installningar?'))return new Response('[]');
  if(url.includes('/rpc/zeus_edge_secrets_to_check'))return new Response(JSON.stringify([{id:'1b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b',workspace_slug:'zeus',kind:'gemini_vertex_eu'}]));
  if(url.includes('/rpc/zeus_edge_read_secret_for_check'))return new Response(JSON.stringify(SA));
  if(url.includes('/rpc/zeus_edge_report_check')){assert(!options.body.includes('PRIVATE'));vertexReport=JSON.parse(options.body);return new Response('null');}
  if(url==='https://oauth2.googleapis.com/token'){assert(!String(options.body).includes('PRIVATE'));return new Response(JSON.stringify({access_token:'ya29.synthetic',expires_in:3600}));}
  assert.equal(url,'https://aiplatform.eu.rep.googleapis.com/v1/projects/zeus-test-123/locations/eu/publishers/google/models/gemini-3.8-flash:countTokens');
  assert.equal(options.headers.Authorization,'Bearer ya29.synthetic');
  vertexCount++;return new Response('{}',{status:countStatus});
}
await import('./index.ts');
const origin='https://zeus-kommandobrygga.superisle32.chatgpt.site';
let r=await handler(new Request('https://example.invalid',{method:'OPTIONS',headers:{Origin:origin}}));
assert.equal(r.status,200);assert.equal(reads,0);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert(r.headers.get('Access-Control-Allow-Headers').includes('authorization'));
r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2})}));
assert.equal(r.status,200);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert.deepEqual(await r.json(),{contract_version:2,kontrollerade:1});assert.equal(reads,1);
r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2,secret_id:'0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b'})}));assert.equal(r.status,403);assert.equal(reads,1);
r=await handler(new Request('https://example.invalid',{method:'POST',headers:{Authorization:'Bearer synthetic-owner'},body:JSON.stringify({contract_version:2,secret_id:'0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b'})}));assert.equal(r.status,200);assert((await r.json()).resultat);
mode='error';r=await handler(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({contract_version:2})}));assert.equal(r.status,500);assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);assert(!(await r.text()).includes('SYNTHETIC-SECRET'));
const vercel='https://project-zeus-sites-admin.vercel.app';
mode='normal';r=await handler(new Request('https://example.invalid',{method:'OPTIONS',headers:{Origin:vercel}}));assert.equal(r.headers.get('Access-Control-Allow-Origin'),vercel);
r=await handler(new Request('https://example.invalid',{method:'OPTIONS',headers:{Origin:'https://evil.example'}}));assert.equal(r.headers.get('Access-Control-Allow-Origin'),origin);
mode='vertex';r=await handler(new Request('https://example.invalid',{method:'POST',headers:{Origin:vercel,Authorization:'Bearer synthetic-owner'},body:JSON.stringify({contract_version:2})}));
assert.equal(r.status,200);assert.equal(r.headers.get('Access-Control-Allow-Origin'),vercel);
let body=await r.text();assert(!body.includes('PRIVATE'));assert.equal(JSON.parse(body).resultat[0].status,'fungerar');
assert.equal(vertexCount,1);assert.equal(vertexReport.p_status,'fungerar');assert(vertexReport.p_detalj.includes('countTokens'));
countStatus=403;r=await handler(new Request('https://example.invalid',{method:'POST',headers:{Authorization:'Bearer synthetic-owner'},body:JSON.stringify({contract_version:2})}));
assert.equal(vertexReport.p_status,'fel_nyckel');assert(!JSON.stringify(vertexReport).includes('PRIVATE'));
console.log('PASS HTTP preflight, free provider check, owner-only targeted retry, CORS on errors and no secret echo, Vercel origin, Vertex countTokens check');
