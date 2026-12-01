import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac, generateKeyPairSync, sign, randomBytes } from 'node:crypto';
import { EventEmitter } from 'node:events';
import { PROJECT, EVENT, MemoryRepository, freshState, change, applyTool, claimDelivery, installSubscription } from './core.mjs';
import { makeHandler } from './server.mjs';
import { makeSecretBox, makeAuthenticator, checkedUrl, publicIPv4, httpsPost, decodeWebhookSecret } from './security.mjs';
import { publicConfig,privateConfig } from './config.mjs';
const now=Date.parse('2026-12-01T10:00:00Z'), resource='https://bridge.example.test/mcp', issuer='https://preview.example.test/auth/v1', callback='https://events.example.test/receive', secret='whsec_'+Buffer.alloc(32,7).toString('base64');
const a='0123456789abcdef01234567', b='89abcdef0123456789abcdef';
const {privateKey,publicKey}=generateKeyPairSync('ec',{namedCurve:'P-256'}), jwk={...publicKey.export({format:'jwk'}),kid:'k',alg:'ES256',use:'sig'};
function token(client,extra={}){const enc=x=>Buffer.from(JSON.stringify(x)).toString('base64url'),h=enc({alg:'ES256',kid:'k'}),p=enc({iss:issuer,aud:resource,sub:'owner-test',role:'authenticated',zeus_pilot:PROJECT,scope:'openid',client_id:client,session_id:'00000000-0000-0000-0000-000000000001',exp:now/1000+3600,...extra});return `Bearer ${h}.${p}.${sign('sha256',Buffer.from(`${h}.${p}`),{key:privateKey,dsaEncoding:'ieee-p1363'}).toString('base64url')}`;}
function setup({responseOverride,repo=new MemoryRepository(freshState(now)),records=[],box=makeSecretBox(randomBytes(32)),checkAccess=async()=>true,checkRole=async()=>true,clock=()=>now,signingSecrets=[secret]}={}) {
 const post=async(url,hosts,body,headers)=>{assert.ok(hosts.has(new URL(url).hostname));const payload=JSON.parse(body);records.push({url,payload,headers});if(new URL(url).hostname==='events.example.test'){const received=headers['webhook-signature'].split(' '),expected=signingSecrets.map(s=>`v1,${createHmac('sha256',decodeWebhookSecret(s)).update(`${headers['webhook-id']}.${headers['webhook-timestamp']}.${body}`).digest('base64')}`);assert.ok(received.every(s=>expected.includes(s)));return responseOverride?.(payload)??{status:200,text:JSON.stringify(payload.type==='verification'?{challenge:payload.challenge}:{ok:true})};}assert.equal(url,'https://api.anthropic.com/v1/claude_code/routines/trig_test/fire');return {status:200,text:'{"type":"routine_fire","claude_code_session_id":"session_test"}'};};
 const authenticate=makeAuthenticator({issuer,audience:resource,ownerSub:'owner-test',clients:{chatgpt:'client-a',claude:'client-b'},getKeys:async()=>({keys:[jwk]}),clock});
 const handler=makeHandler({repo,authenticate,checkAccess,checkRole,secretBox:box,callbackHosts:new Set(['events.example.test']),routineUrl:'https://api.anthropic.com/v1/claude_code/routines/trig_test/fire',routineToken:'mock-only-not-a-real-credential',resourceUrl:resource,issuer,post,clock});
 const rpc=async(client,method,params={},authorization=token(client))=>{const r=await handler(new Request(resource,{method:'POST',headers:{authorization,'content-type':'application/json'},body:JSON.stringify({jsonrpc:'2.0',id:1,method,params})}));return {status:r.status,...await r.json()};};
 const tool=async(client,name,args={})=>{const r=await rpc(client,'tools/call',{name,arguments:{project:PROJECT,...args}});return r.result?.isError?{denied:r.result.content[0].text}:JSON.parse(r.result.content[0].text);};
 const sub=(u=callback,s=secret,ttlMs)=>rpc('client-a','events/subscribe',{name:EVENT,arguments:{project:PROJECT},delivery:{mode:'webhook',url:u,secret:s},...(ttlMs===undefined?{}:{ttlMs})});
 return {repo,records,rpc,tool,sub,handler,box};
}
test('authenticated protocol, persistent receipts and both independent directions',async()=>{
 const p=setup();assert.ok((await p.rpc('client-a','initialize',{protocolVersion:'2025-06-18'})).result.capabilities.events);assert.equal((await p.rpc('client-b','initialize')).result.capabilities.events,undefined);
 assert.deepEqual((await p.rpc('client-a','tools/list')).result.tools.map(t=>t.name),['send','receive','status','ack','reply']);
 assert.equal((await p.tool('client-a','send',{nonce:a})).denied,'subscription_required');
 assert.ok((await p.sub()).result.id);assert.ok((await p.sub()).result.id);assert.equal(p.records.filter(x=>x.payload.type==='verification').length,1);assert.equal((await p.repo.read()).state.subscription.sealedSecret.includes(secret),false);assert.equal((await p.repo.read()).state.subscription.sealedUrl.includes(callback),false);
 const m=await p.tool('client-a','send',{nonce:a});assert.equal(m.from,'chatgpt');
 // New handler instance, same durable repository: no process memory needed for the inbox.
 const restarted=setup({repo:p.repo,records:p.records,box:p.box});assert.deepEqual(await restarted.tool('client-b','receive'),[m]);await restarted.tool('client-b','ack',{id:m.id});
 const r=await restarted.tool('client-b','reply',{id:m.id,nonce:a});assert.equal(r.correlationId,m.id);assert.equal(p.records.filter(x=>x.payload.eventId===r.id).length,1);await p.tool('client-a','ack',{id:r.id});
 const m2=await p.tool('client-b','send',{nonce:b});assert.deepEqual(await p.tool('client-a','receive'),[m2]);await p.tool('client-a','ack',{id:m2.id});const r2=await p.tool('client-a','reply',{id:m2.id,nonce:b});await p.tool('client-b','ack',{id:r2.id});
 const s=(await p.repo.read()).state;assert.equal(s.messages.length,4);assert.ok(s.messages.every(x=>x.ackAt));assert.equal(s.deliveries.filter(d=>d.type==='routine').length,2);assert.equal(s.deliveries.filter(d=>d.type==='event').length,2);assert.ok(s.deliveries.every(d=>d.attempts===1&&d.status==='accepted'));assert.equal(r2.correlationId,m2.id);
});
test('rejects spoofed identity, wrong owner/project/audience, expiry, duplicate and loop',async()=>{
 const p=setup();assert.equal((await p.rpc('client-a','tools/list',{},'Bearer invalid')).status,401);for(const wrong of [{sub:'other'},{client_id:'other'},{aud:'https://other.example.test'},{aud:[resource,'https://other.example.test']},{exp:now/1000},{zeus_pilot:'other'},{session_id:'invalid'},{scope:'openid email'},{scope:undefined},{scope:'openid openid'}])assert.equal((await p.rpc('client-a','tools/list',{},token('client-a',wrong))).status,401);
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
test('unsubscribe wins over in-flight verification',async()=>{
 let resolveVerification,started;const ready=new Promise(r=>{started=r;});
 const p=setup({responseOverride:payload=>{if(payload.type==='verification'){started();return new Promise(r=>{resolveVerification=()=>r({status:200,text:JSON.stringify({challenge:payload.challenge})});});}}});
 const pending=p.sub();await ready;
 await p.rpc('client-a','events/unsubscribe',{name:EVENT,arguments:{project:PROJECT},delivery:{mode:'webhook',url:callback}});resolveVerification();
 assert.equal((await pending).error.message,'verification_cancelled');assert.equal((await p.repo.read()).state.subscription,null);
});
test('revoked subscription cannot receive a callback or invoke routine',async()=>{
 let enabled=true;const p=setup({checkAccess:async id=>id.role==='claude'||enabled});await p.sub();enabled=false;
 const m=await p.tool('client-b','send',{nonce:b});assert.ok(m.id);assert.equal(p.records.filter(x=>x.payload.eventId===m.id).length,0);
 const receipts=await p.tool('client-b','status',{nonce:b});assert.equal(receipts[0].delivery.status,'cancelled');
 assert.equal((await p.rpc('client-a','tools/list')).status,401);
});
test('lost receipt write returns committed message with unknown delivery, status prevents refire',async()=>{
 const repo=new MemoryRepository(freshState(now));const p=setup({repo});await p.sub();const cas=repo.cas.bind(repo);repo.cas=async(version,state)=>{if(state.deliveries.some(d=>d.status==='accepted'))throw new Error('receipt write failed');return cas(version,state);};
 const r=await p.rpc('client-a','tools/call',{name:'send',arguments:{project:PROJECT,nonce:a}});assert.ok(JSON.parse(r.result.content[0].text).id);assert.equal(JSON.parse(r.result.content[1].text).delivery,'unknown');
 const s=await p.tool('client-a','status',{nonce:a});assert.equal(s[0].delivery.status,'dispatching');assert.equal((await p.tool('client-a','send',{nonce:a})).denied,'duplicate_or_origin_cap');assert.equal(p.records.filter(x=>x.url.includes('anthropic.com')).length,1);
});
test('stop during awaited access check prevents both outbound routes',async()=>{
 for(const [client,nonce] of [['client-a',a],['client-b',b]]) {
   let unblock,arrived,blocking=false;const ready=new Promise(r=>arrived=r);
   const p=setup({checkRole:async()=>{if(blocking){arrived();return new Promise(r=>unblock=r);}return true;}});
   await p.sub();blocking=true;const sending=p.tool(client,'send',{nonce});await ready;
   await p.rpc('client-a','events/unsubscribe',{name:EVENT,arguments:{project:PROJECT},delivery:{mode:'webhook',url:callback}});unblock(true);await sending;
   assert.equal(p.records.filter(x=>x.payload.type!=='verification').length,0);assert.equal((await p.repo.read()).state.deliveries[0].status,'cancelled');
 }
});
test('disabled Claude target stops routine fire even with valid ChatGPT subscription',async()=>{
 const p=setup({checkRole:async role=>role!=='claude'});await p.sub();const m=await p.tool('client-a','send',{nonce:a});assert.ok(m.id);assert.equal(p.records.filter(x=>x.url.includes('anthropic.com')).length,0);assert.equal((await p.repo.read()).state.deliveries[0].status,'cancelled');
});
test('final database dispatch guard denial cannot cause outbound transport',async()=>{
 const repo=new MemoryRepository(freshState(now));const p=setup({repo});await p.sub();const cas=repo.cas.bind(repo);let gateChecks=0;
 repo.cas=async(version,state,gate)=>{if(gate){gateChecks++;assert.equal(gate.targetRole,'claude');assert.equal(gate.identity.role,'chatgpt');return false;}return cas(version,state);};
 const r=await p.rpc('client-a','tools/call',{name:'send',arguments:{project:PROJECT,nonce:a}});assert.ok(JSON.parse(r.result.content[0].text).id);assert.equal(JSON.parse(r.result.content[1].text).delivery,'unknown');assert.equal(p.records.filter(x=>x.url.includes('anthropic.com')).length,0);assert.equal(gateChecks,2);
});
test('secret rotation overlap, finite null TTL, expired subscription can be replaced',async()=>{
 let clock=now;const newSecret='whsec_'+Buffer.alloc(32,8).toString('base64');const p=setup({clock:()=>clock,signingSecrets:[secret,newSecret]});
 assert.ok((await p.sub(callback,secret,1000)).result.id);assert.ok((await p.sub(callback,newSecret,null)).result.id);
 const m=await p.tool('client-b','send',{nonce:b});const event=p.records.find(x=>x.payload.eventId===m.id);assert.equal(event.headers['webhook-signature'].split(' ').length,2);
 const q=setup({clock:()=>clock});assert.ok((await q.sub(callback,secret,1000)).result.id);clock+=1001;
 assert.ok((await q.sub('https://events.example.test/another',secret)).result.id);
});
test('HTTPS destination allowlist and private DNS rejection before network request',async()=>{
 const hosts=new Set(['events.example.test']);for(const url of ['http://events.example.test/','https://127.0.0.1/','https://events.example.test:8443/','https://events.example.test@evil.example.test/','https://evil.example.test/'])assert.throws(()=>checkedUrl(url,hosts));for(const ip of ['127.0.0.1','10.1.2.3','169.254.169.254','172.16.0.1','192.168.1.1','100.64.0.1','::1'])assert.equal(publicIPv4(ip),false);
 let called=false;await assert.rejects(httpsPost(callback,hosts,'{}',{}, {resolve:async()=>[{address:'127.0.0.1'}],request:()=>{called=true;}}));assert.equal(called,false);
 let requests=0;const res=await httpsPost(callback,hosts,'{}',{}, {resolve:async()=>[{address:'93.184.216.34'}],request:(url,opts,done)=>{requests++;assert.equal(opts.servername,'events.example.test');assert.equal(opts.rejectUnauthorized,true);opts.lookup('events.example.test',{},(err,addr,family)=>{assert.equal(addr,'93.184.216.34');assert.equal(family,4);});const req=new EventEmitter();req.end=()=>{const r=new EventEmitter();r.statusCode=302;r.headers={location:'http://127.0.0.1/'};done(r);r.emit('end');req.emit('close');};req.destroy=()=>{};return req;}});assert.equal(res.status,302);assert.equal(requests,1);
});
test('shared config rejects main, unrelated database, userinfo, and nonstandard URLs',()=>{
 const ref='abcdefghijklmnopqrst',id='00000000-0000-0000-0000-000000000001';const env={ZEUS_BRIDGE_MODE:'isolated-preview',ZEUS_BRIDGE_PREVIEW_REF:ref,ZEUS_BRIDGE_RESOURCE_URL:'https://preview.example.test/api/mcp',ZEUS_BRIDGE_AUTH_ISSUER:`https://${ref}.supabase.co/auth/v1`,ZEUS_BRIDGE_DATABASE_URL:`postgres://zeus_bridge_runtime:fake@db.${ref}.supabase.co:5432/postgres`,ZEUS_BRIDGE_OWNER_SUB:id,ZEUS_BRIDGE_CHATGPT_CLIENT_ID:'00000000-0000-0000-0000-000000000002',ZEUS_BRIDGE_CLAUDE_CLIENT_ID:'00000000-0000-0000-0000-000000000003'};
 assert.equal(privateConfig(env).ref,ref);for(const wrong of [{ZEUS_BRIDGE_PREVIEW_REF:'zxxxmxrhvhxpvgqebqhb'},{ZEUS_BRIDGE_RESOURCE_URL:'https://owner@preview.example.test/api/mcp'},{ZEUS_BRIDGE_AUTH_ISSUER:`https://${ref}.supabase.co:8443/auth/v1`},{ZEUS_BRIDGE_DATABASE_URL:'postgres://postgres:fake@db.zxxxmxrhvhxpvgqebqhb.supabase.co/postgres'}])assert.throws(()=>privateConfig({...env,...wrong}));
});
