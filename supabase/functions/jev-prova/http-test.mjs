import { test } from 'node:test';
import { strict as assert } from 'node:assert';
import { createHandler } from './handler.ts';
import { MODEL } from './trial.ts';
import { kontrollFor } from '../nyckelkontroll/kontroll.ts';
const ORIGIN='https://project-zeus-sites-admin.vercel.app';
const secret='PRIVATE-NEVER-RETURN';
const decision={model:MODEL,answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}};
function setup(opts={}) {
 const calls=[];
 let patchFailed=false;
 const handler=createHandler({url:'https://db.invalid',serviceKey:'SERVER-SECRET',anonKey:'PUBLIC'},async (input,init={})=>{
  const req=input instanceof Request?input:new Request(input,init);
  const body=req.method==='POST'||req.method==='PATCH'?await req.clone().json():null;
  calls.push({url:req.url,method:req.method,body,authorization:req.headers.get('Authorization')});
  const json=(data,status=200)=>new Response(JSON.stringify(data),{status});
  if(req.url.startsWith('https://api.typesafe.ai/')){
   assert(calls.some(c=>c.method==='POST'&&c.url.endsWith('/zeus_vaxel_log')),'reserve before provider');
   if(opts.timeout)throw new DOMException(secret,'TimeoutError');
   return json(opts.decision??decision,opts.providerStatus??200);
  }
  if(req.url.endsWith('/rpc/is_admin'))return json(opts.owner!==false);
  if(req.url.includes('zeus_installningar?'))return json([{varde:opts.stop??false}]);
  if(req.url.includes('zeus_workspaces?'))return json([{id:'ws',status:opts.workspace??'aktiv',vaxel_pa:opts.switchOn??true,tillatna_leverantorer:['jev']}]);
  if(req.url.includes('zeus_providers?'))return json([{aktiv:opts.providerActive??true}]);
  if(req.url.includes('zeus_model_prices_idag?'))return json([{aktiv:true,sek_per_mtok_in:'price' in opts?opts.price:0.47,sek_per_mtok_out:0}]);
  if(req.method==='POST'&&req.url.endsWith('/zeus_vaxel_log')){
   if(opts.daily)return json({message:'vaxel_spärr: dygnets Jev-tak (jev.prov_per_dygn) '+secret},400);
   if(opts.duplicate)return json({code:'23505',message:'duplicate key value violates unique constraint "zeus_vaxel_log_idempotency" '+secret},409);
   return json([{id:'log-1'}]);
  }
  if(req.url.endsWith('/rpc/zeus_edge_read_secret'))return opts.keyError?json({message:secret},500):json(opts.key??secret);
  if(req.method==='PATCH'){
   if(opts.patchFailOnce&&!patchFailed){patchFailed=true;return json({message:secret},500);}
   return new Response(null,{status:204});
  }
  throw Error('Unexpected fake request '+req.url);
 });
 const invoke=async ({auth='Bearer OWNER',origin=ORIGIN,method='POST',body={contract_version:1}}={})=>{
  const r=await handler(new Request('https://edge.invalid/jev-prova',{method,headers:{...(auth?{Authorization:auth}:{}),...(origin?{Origin:origin}:{}),'Content-Type':'application/json'},...(method==='OPTIONS'?{}:{body:JSON.stringify(body)})}));
  const text=await r.text();assert(!text.includes(secret));assert(!text.includes('SERVER-SECRET'));
  assert(!JSON.stringify(calls.filter(c=>c.method==='PATCH')).includes(secret));
  return {status:r.status,headers:r.headers,text};
 };
 return {calls,invoke};
}
const providerCalls=a=>a.calls.filter(c=>c.url.startsWith('https://api.typesafe.ai/'));
const patches=a=>a.calls.filter(c=>c.method==='PATCH').map(c=>c.body);
test('anonymous and non-owner denied without privileged reads/provider call',async()=>{
 for(const [opts,request,status]of[[{},{auth:null},401],[{owner:false},{},403]]){
  const a=setup(opts);assert.equal((await a.invoke(request)).status,status);assert.equal(providerCalls(a).length,0);assert.equal(a.calls.filter(c=>!c.url.endsWith('/rpc/is_admin')).length,0);
 }
});
test('emergency stop, paused workspace, switch off and paused provider are denied',async()=>{
 for(const opts of [{stop:true},{workspace:'pausad'},{switchOn:false},{providerActive:false}]){
  const a=setup(opts);assert([403,503].includes((await a.invoke()).status));assert.equal(providerCalls(a).length,0);assert.equal(patches(a).length,0);
 }
});
test('exact CORS allows Vercel, rejects arbitrary origins including preflight',async()=>{
 const a=setup();const r=await a.invoke({method:'OPTIONS'});assert.equal(r.headers.get('Access-Control-Allow-Origin'),ORIGIN);
 for(const method of ['OPTIONS','POST']){const r=await a.invoke({origin:'https://evil.invalid',method});assert.equal(r.status,403);assert.equal(r.headers.get('Access-Control-Allow-Origin'),null);}
 assert.equal(a.calls.length,0);
});
test('fixed request and database price validation happen before reservation',async()=>{
 for(const body of [{contract_version:2},{contract_version:1,state:'injected'}]){const a=setup();assert.equal((await a.invoke({body})).status,400);assert.equal(providerCalls(a).length,0);}
 for(const price of [2,-1,null,'',true]){const a=setup({price});assert.equal((await a.invoke()).status,503);assert.equal(providerCalls(a).length,0);}
});
test('successful trial reserves first, uses database price and rounds upwards',async()=>{
 const a=setup({price:0.4});const r=await a.invoke();assert.equal(r.status,200);assert.equal(providerCalls(a).length,1);
 assert.equal(patches(a)[0].kostnad_sek,0.0002);assert.equal(patches(a)[0].status,'klar');
 assert.equal(providerCalls(a)[0].authorization,'Bearer '+secret);assert.equal(a.calls[0].authorization,'Bearer OWNER');
 assert.equal(JSON.parse(r.text).cost_sek,0.0002);
});
test('missing credential/read failure and 401/403 settle failed row at zero',async()=>{
 for(const opts of [{keyError:true},{key:''},{key:'bad\nheader'},{providerStatus:401},{providerStatus:403}]){
  const a=setup(opts);assert.equal((await a.invoke()).status,503);assert.equal(patches(a).at(-1).status,'fel');assert.equal(patches(a).at(-1).kostnad_sek,0);
  assert.equal(providerCalls(a).length,opts.providerStatus?1:0);
 }
});
test('unknown provider timeout/500/invalid response retains reservation',async()=>{
 for(const opts of [{timeout:true},{providerStatus:500},{decision:{model:'wrong'}},{decision:{...decision,usage:{input_tokens:21001,output_tokens:1}}}]){
  const a=setup(opts);assert.equal((await a.invoke()).status,503);assert.equal(patches(a).at(-1).kostnad_sek,0.01);assert.equal(patches(a).at(-1).status,'fel');
 }
});
test('known usage remains real cost if final log confirmation fails',async()=>{
 const a=setup({patchFailOnce:true});assert.equal((await a.invoke()).status,503);assert.equal(patches(a).at(-1).kostnad_sek,0.0002);assert.equal(patches(a).at(-1).tokens_in,318);
});
test('database daily guard returns clear response and prevents provider/key reads',async()=>{
 const a=setup({daily:true});const r=await a.invoke();assert.equal(r.status,429);assert(r.text.includes('Dagens Jev-prov'));assert.equal(providerCalls(a).length,0);assert(!a.calls.some(c=>c.url.includes('zeus_edge_read_secret')));
});

test('invalid decision with verified usage charges the real known amount on error',async()=>{
 const a=setup({decision:{...decision,answers:{team:{type:'choice',choice:'invalid'}}}});
 assert.equal((await a.invoke()).status,503);assert.equal(patches(a).at(-1).kostnad_sek,0.0002);assert.equal(patches(a).at(-1).status,'fel');
});

test('Jev key verification uses the free models endpoint and header-only credential',()=>{
 const r=kontrollFor('jev',secret);assert.equal(r.url,'https://api.typesafe.ai/v1/models');assert.equal(r.headers.Authorization,'Bearer '+secret);assert(!r.url.includes(secret));
});
test('247: the reservation is in class typat_beslut with the fixed questions fingerprint',async()=>{
 const a=setup();assert.equal((await a.invoke()).status,200);
 const row=a.calls.find(c=>c.method==='POST'&&c.url.endsWith('/zeus_vaxel_log')).body;
 assert.equal(row.klass,'typat_beslut');assert.match(row.beslutsschema_sha256,/^[0-9a-f]{64}$/);
});
test('247: a second trial the same day after a finished one is 429 already used, not 503',async()=>{
 const a=setup({duplicate:true});const r=await a.invoke();assert.equal(r.status,429);assert(r.text.includes('redan använt'));
 assert.equal(providerCalls(a).length,0);assert(!a.calls.some(c=>c.url.includes('zeus_edge_read_secret')));assert.equal(patches(a).length,0);
});
test('247: the trial row carries the governance exemption and no stamp',async()=>{
 const a=setup();assert.equal((await a.invoke()).status,200);
 const row=a.calls.find(c=>c.method==='POST'&&c.url.endsWith('/zeus_vaxel_log')).body;
 assert.equal(row.styrkontrakt_undantag,'jev_typat_beslut');assert.equal(row.styrkontrakt_version,undefined);assert.equal(row.styrkontrakt_sha256,undefined);
});
