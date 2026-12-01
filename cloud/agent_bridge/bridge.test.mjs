import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac, generateKeyPairSync, sign, randomBytes } from 'node:crypto';
import { PROJECT, EVENT, MemoryRepository, freshState, change, applyTool, claimDelivery, installSubscription } from './core.mjs';
import { makeHandler } from './server.mjs';
import { makeSecretBox, makeAuthenticator, checkedUrl, publicIPv4, httpsPost, decodeWebhookSecret } from './security.mjs';
const now=Date.parse('2026-12-01T10:00:00Z'), resource='https://bridge.example.test/mcp', issuer='https://preview.example.test/auth/v1', callback='https://events.example.test/receive', secret='whsec_'+Buffer.alloc(32,7).toString('base64');
const a='0123456789abcdef01234567', b='89abcdef0123456789abcdef';
const {privateKey,publicKey}=generateKeyPairSync('ec',{namedCurve:'P-256'}), jwk={...publicKey.export({format:'jwk'}),kid:'k',alg:'ES256',use:'sig'};
function token(client,extra={}){const enc=x=>Buffer.from(JSON.stringify(x)).toString('base64url'),h=enc({alg:'ES256',kid:'k'}),p=enc({iss:issuer,aud:resource,sub:'owner-test',role:'authenticated',zeus_pilot:PROJECT,client_id:client,exp:now/1000+3600,...extra});return `Bearer ${h}.${p}.${sign('sha256',Buffer.from(`${h}.${p}`),{key:privateKey,dsaEncoding:'ieee-p1363'}).toString('base64url')}`;}
function setup({responseOverride,repo=new MemoryRepository(freshState(now)),records=[],box=makeSecretBox(randomBytes(32))}={}) {
 const post=async(url,hosts,body,headers)=>{assert.ok(hosts.has(new URL(url).hostname));const payload=JSON.parse(body);records.push({url,payload,headers});if(url===callback){assert.equal(headers['webhook-signature'],`v1,${createHmac('sha256',decodeWebhookSecret(secret)).update(`${headers['webhook-id']}.${headers['webhook-timestamp']}.${body}`).digest('base64')}`);return responseOverride?.(payload)??{status:200,text:JSON.stringify(payload.type==='verification'?{challenge:payload.challenge}:{ok:true})};}assert.equal(url,'https://api.anthropic.com/v1/claude_code/routines/trig_test/fire');return {status:200,text:'{"type":"routine_fire","claude_code_session_id":"session_test"}'};};
 const authenticate=makeAuthenticator({issuer,audience:resource,ownerSub:'owner-test',clients:{chatgpt:'client-a',claude:'client-b'},getKeys:async()=>({keys:[jwk]}),clock:()=>now});
 const handler=makeHandler({repo,authenticate,secretBox:box,callbackHosts:new Set(['events.example.test']),routineUrl:'https://api.anthropic.com/v1/claude_code/routines/trig_test/fire',routineToken:'mock-only-not-a-real-credential',resourceUrl:resource,issuer,post,clock:()=>now});
 const rpc=async(client,method,params={},authorization=token(client))=>{const r=await handler(new Request(resource,{method:'POST',headers:{authorization,'content-type':'application/json'},body:JSON.stringify({jsonrpc:'2.0',id:1,method,params})}));return {status:r.status,...await r.json()};};
 const tool=async(client,name,args={})=>{const r=await rpc(client,'tools/call',{name,arguments:{project:PROJECT,...args}});return r.result?.isError?{denied:r.result.content[0].text}:JSON.parse(r.result.content[0].text);};
 const sub=()=>rpc('client-a','events/subscribe',{name:EVENT,arguments:{project:PROJECT},delivery:{mode:'webhook',url:callback,secret}});
 return {repo,records,rpc,tool,sub,handler,box};
}
test('authenticated protocol, persistent receipts and both independent directions',async()=>{
 const p=setup();assert.ok((await p.rpc('client-a','initialize',{protocolVersion:'2025-06-18'})).result.capabilities.events);assert.equal((await p.rpc('client-b','initialize')).result.capabilities.events,undefined);
 assert.deepEqual((await p.rpc('client-a','tools/list')).result.tools.map(t=>t.name),['send','receive','ack','reply']);
 assert.equal((await p.tool('client-a','send',{nonce:a})).denied,'subscription_required');
 assert.ok((await p.sub()).result.id);assert.ok((await p.sub()).result.id);assert.equal((await p.repo.read()).state.subscription.sealedSecret.includes(secret),false);
 const m=await p.tool('client-a','send',{nonce:a});assert.equal(m.from,'chatgpt');
 // New handler instance, same durable repository: no process memory needed for the inbox.
 const restarted=setup({repo:p.repo,records:p.records,box:p.box});assert.deepEqual(await restarted.tool('client-b','receive'),[m]);await restarted.tool('client-b','ack',{id:m.id});
 const r=await restarted.tool('client-b','reply',{id:m.id,nonce:a});assert.equal(r.correlationId,m.id);assert.equal(p.records.filter(x=>x.payload.eventId===r.id).length,1);await p.tool('client-a','ack',{id:r.id});
 const m2=await p.tool('client-b','send',{nonce:b});assert.deepEqual(await p.tool('client-a','receive'),[m2]);await p.tool('client-a','ack',{id:m2.id});const r2=await p.tool('client-a','reply',{id:m2.id,nonce:b});await p.tool('client-b','ack',{id:r2.id});
 const s=(await p.repo.read()).state;assert.equal(s.messages.length,4);assert.ok(s.messages.every(x=>x.ackAt));assert.equal(s.deliveries.filter(d=>d.type==='routine').length,2);assert.equal(s.deliveries.filter(d=>d.type==='event').length,2);assert.ok(s.deliveries.every(d=>d.attempts===1&&d.status==='accepted'));assert.equal(r2.correlationId,m2.id);
});
test('rejects spoofed identity, wrong owner/project/audience, expiry, duplicate and loop',async()=>{
 const p=setup();assert.equal((await p.rpc('client-a','tools/list',{},'Bearer invalid')).status,401);for(const wrong of [{sub:'other'},{client_id:'other'},{aud:'https://other.example.test'},{exp:now/1000},{zeus_pilot:'other'}])assert.equal((await p.rpc('client-a','tools/list',{},token('client-a',wrong))).status,401);
 assert.ok((await p.sub()).result.id);assert.ok((await p.rpc('client-b','events/list')).error);assert.equal((await p.tool('client-a','send',{project:'other',nonce:a})).denied,'project_or_arguments_denied');assert.equal((await p.tool('client-a','send',{nonce:'do work'})).denied,'invalid_nonce');
 const m=await p.tool('client-a','send',{nonce:a});assert.equal((await p.tool('client-a','ack',{id:m.id})).denied,'message_denied');assert.equal((await p.tool('client-a','send',{nonce:a})).denied,'duplicate_or_origin_cap');assert.equal((await p.tool('client-b','reply',{id:m.id,nonce:a})).denied,'reply_denied');
 await p.tool('client-b','ack',{id:m.id});assert.equal((await p.tool('client-b','ack',{id:m.id})).denied,'duplicate_ack');const reply=await p.tool('client-b','reply',{id:m.id,nonce:a});assert.equal((await p.tool('client-b','reply',{id:m.id,nonce:a})).denied,'duplicate_reply');await p.tool('client-a','ack',{id:reply.id});assert.equal((await p.tool('client-a','reply',{id:reply.id,nonce:a})).denied,'reply_denied');assert.equal((await p.tool('client-b','send',{nonce:a})).denied,'duplicate_or_origin_cap');
 const expired=setup({repo:new MemoryRepository(freshState(now-1000,100))});assert.equal((await expired.tool('client-a','receive')).denied,'pilot_expired');
});
test('callback verification and unsubscribe; failures never produce retries',async()=>{
 const bad=setup({responseOverride:payload=>payload.type==='verification'?{status:200,text:'{"challenge":"wrong"}'}:undefined});assert.ok((await bad.sub()).error);assert.equal((await bad.repo.read()).state.subscription,null);
 await bad.sub();await bad.sub();assert.equal((await bad.sub()).error.message,'verification_cap');assert.equal(bad.records.length,3);
 const p=setup({responseOverride:payload=>payload.eventId?{status:503,text:''}:undefined});assert.ok((await p.sub()).result.id);
 const m=await p.tool('client-b','send',{nonce:b});const state=(await p.repo.read()).state;assert.equal(state.deliveries[0].status,'failed');assert.equal(await change(p.repo,s=>claimDelivery(s,m.id,now)),null);assert.equal(p.records.filter(x=>x.payload.eventId===m.id).length,1);
 await p.rpc('client-a','events/unsubscribe',{name:EVENT,arguments:{project:PROJECT},delivery:{mode:'webhook',url:callback}});assert.equal((await p.tool('client-a','send',{nonce:a})).denied,'subscription_required');
});
test('atomic CAS under simultaneous send and claim, no double claim',async()=>{
 const p=setup();await p.sub();const outcomes=await Promise.all([p.tool('client-a','send',{nonce:a}),p.tool('client-a','send',{nonce:b})]);assert.equal(outcomes.filter(x=>x.id).length,1);assert.equal(p.records.filter(x=>x.url.includes('anthropic.com')).length,1);
});
test('HTTPS destination allowlist and private DNS rejection before network request',async()=>{
 const hosts=new Set(['events.example.test']);for(const url of ['http://events.example.test/','https://127.0.0.1/','https://events.example.test:8443/','https://events.example.test@evil.example.test/','https://evil.example.test/'])assert.throws(()=>checkedUrl(url,hosts));for(const ip of ['127.0.0.1','10.1.2.3','169.254.169.254','172.16.0.1','192.168.1.1','100.64.0.1','::1'])assert.equal(publicIPv4(ip),false);
 let called=false;await assert.rejects(httpsPost(callback,hosts,'{}',{}, {resolve:async()=>[{address:'127.0.0.1'}],request:()=>{called=true;}}));assert.equal(called,false);
});
