import test from 'node:test';import assert from 'node:assert/strict';
import {budgetHandler} from '../supabase/functions/kommunradar-budget/core.mjs';
const token='synthetic-capability-'.repeat(3),key='synthetic-service-secret',id='00000000-0000-4000-8000-000000000488';
const req=(method='budget_status',args={},extra={})=>new Request('https://example.test',{method:'POST',headers:{Authorization:'Bearer '+token},body:JSON.stringify({method,grantId:id,args,...extra})});
test('exact three commands; opaque identity fixed; no owner or arbitrary RPC',async()=>{
 let calls=0;const handler=budgetHandler({url:'https://synthetic.invalid',serviceKey:key,fetcher:async(url,o)=>{calls++;assert.ok(url.endsWith('/rpc/zeus_extern_budget_status_488'));assert.deepEqual(JSON.parse(o.body),{p_id:id,p_token:token});assert.equal(o.headers.apikey,key);return Response.json({status:'active'})}});
 for(const m of ['constructor','toString','__proto__','budget_skapa','budget_avsluta','rpc/other'])assert.equal((await handler(req(m))).status,400);
 for(const a of [{p_id:id},{p_token:token},{p_not_sent:true}])assert.equal((await handler(req('budget_status',a))).status,400);
 assert.equal(calls,0);assert.equal((await handler(req())).status,200);assert.equal(calls,1);
});
test('stream bounded before forwarding; secrets/upstream errors are not returned; redirects denied',async()=>{
 let calls=0;const handler=budgetHandler({url:'https://synthetic.invalid',serviceKey:key,fetcher:async()=>{calls++;return new Response(key+token,{status:403})}});
 const over=new Request('https://example.test',{method:'POST',headers:{Authorization:'Bearer '+token},body:'x'.repeat(4097)});assert.equal((await handler(over)).status,413);assert.equal(calls,0);
 const r=await handler(req());assert.equal(r.status,403);assert.equal(r.headers.get('cache-control'),'no-store');const text=await r.text();assert.ok(!text.includes(key)&&!text.includes(token));
 assert.equal((await handler(new Request('https://example.test'))).status,405);
 const large=budgetHandler({url:'https://synthetic.invalid',serviceKey:key,fetcher:async()=>new Response('x'.repeat(20001))});assert.equal((await large(req())).status,502);
 const redirect=budgetHandler({url:'https://synthetic.invalid',serviceKey:key,fetcher:async()=>new Response('',{status:302,headers:{Location:'https://other.invalid'}})});assert.equal((await redirect(req())).status,403);
});
