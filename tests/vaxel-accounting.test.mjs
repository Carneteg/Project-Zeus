import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { AVAILABILITY_REVISION, AVAILABILITY_SETTING } from '../supabase/functions/vaxel/availability.ts';
let handler;
globalThis.Deno = {env:{get:k=>({SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-only'})[k]},serve:h=>handler=h};
await import('../supabase/functions/vaxel/index.ts');
for (const mode of ['ok','accounting','provider-accounting','transport','json','usage','metadata','cache-negative','cache-fraction','openai-cache-over-prompt']) {
  test(mode, async()=>{
    let calls=0; let row; const patches=[];
    const openai=mode==='openai-cache-over-prompt';
    const provider=openai?'mistral':'anthropic';
    globalThis.fetch=async(url,init={})=>{
      if(!String(url).startsWith('https://db.invalid')) {
        calls++;
        if(mode==='transport'||mode==='metadata') throw new Error('secret-do-not-leak');
        if(mode==='json') return new Response('bad');
        if(mode==='provider-accounting') return Response.json({error:{type:'overloaded'}},{status:503});
        if(openai) return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2,prompt_tokens_details:{cached_tokens:11}}});
        const usage={input_tokens:10,output_tokens:2,cache_read_input_tokens:mode==='cache-negative'?-1:0,cache_creation_input_tokens:mode==='cache-fraction'?1.5:0};
        return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',...(mode==='usage'?{}:{usage})});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(init.method==='PATCH') {
        const patch=JSON.parse(init.body);patches.push(patch);
        if(mode==='accounting'&&patch.status==='klar') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(mode==='provider-accounting'&&patch.status==='fel') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(mode==='metadata') return Response.json({message:'secret-do-not-leak'},{status:400});
        Object.assign(row,patch);return new Response(null,{status:204});
      }
      if(path==='zeus_vaxel_log') {row={status:'reserverad',...JSON.parse(init.body),id:'log-id'};return Response.json([row]);}
      const data={
        zeus_installningar:[],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],
        zeus_routing:[{ordning:1,provider,model:'test-model'},{ordning:2,provider,model:'test-model'}],
        zeus_model_locks:[],
        zeus_model_prices_idag:[{provider,model:'test-model',tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30,sek_per_mtok_cache_las:1,sek_per_mtok_cache_skriv:12}],
        zeus_providers:[{id:provider}],zeus_secrets:[],zeus_edge_read_secret:'fake-only'
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'granska',trace_id:'test-trace',prompt_version:'test',exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=await res.text();
    assert.equal(calls,1);
    assert.ok(!body.includes('secret-do-not-leak'));
    if(mode==='ok'){assert.equal(res.status,200,body);assert.equal(row.status,'klar');assert.equal(row.cache_las_tokens,0);}
    else {
      assert.equal(res.status,['accounting','provider-accounting'].includes(mode)?500:502,body);
      assert.equal(row.status,'reserverad');
      assert.ok(row.kostnad_sek>0);
      if(mode==='provider-accounting') {
        assert.equal(patches[0].kostnad_sek,0);
        assert.equal(row.kostnad_sek>0,true);
      } else assert.ok(!patches.some(p=>p.kostnad_sek===0));
      if(['accounting','provider-accounting'].includes(mode)) assert.equal(patches.length,2);
      if(mode==='metadata'){assert.equal(patches.length,1);assert.ok(!('status' in patches[0]));}
    }
  });
}

// Run the pure policy checks in both Node's offline HTTP job and Deno's suite.
globalThis.Deno.test = test;
globalThis.Deno.readTextFile = path => readFile(path, 'utf8');
await import('../supabase/functions/vaxel/availability_test.ts');

for (const scenario of ['legacy', 'shadow', 'enforce-ok', 'budget-denied', 'missing', 'invalid-version',
  'old-revision', 'wrong-workspace', 'wrong-model', 'duplicate', 'bad-receipt', 'receipt-read-fails',
  'stale-price', 'changed-price', 'nonfinite-price', 'anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot',
  'expires-during-auth', 'expires-at-receipt', 'expires-at-reservation', 'revoke-at-receipt',
  'revoke-during-secret', 'revoke-at-reservation', 'generation-during-secret', 'same-generation-edit-during-secret',
  'policy-read-fails', 'price-changes-during-secret', 'cancel-finish-fails', 'openai', 'gemini_aistudio', 'deepinfra', 'nebius', 'jev', 'kain', 'openclaw']) {
  test(`availability HTTP: ${scenario}`, async () => {
    const provider = ['anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot', 'openai', 'gemini_aistudio',
      'deepinfra', 'nebius', 'jev', 'kain', 'openclaw'].includes(scenario) ? scenario : 'anthropic';
    const route = {ordning:1, provider, model:'test-model'};
    const price = {provider, model:route.model, tier:'standard', aktiv:true, sek_per_mtok_in:10, sek_per_mtok_out:30};
    const receiptId = '00000000-0000-0000-0000-000000000001';
    const a = {workspace:'zeus', provider, model:route.model, receipt_id:receiptId,
      price_snapshot:{checked_at:new Date().toISOString(), source_ref:'https://example.invalid/pricing', price:{...price}}};
    const policy = {policy_version:1, generation:1, adapter_revision:AVAILABILITY_REVISION, mode:'enforce', attestations:[a]};
    if (scenario==='shadow') {policy.mode='shadow'; policy.attestations=[];}
    if (['missing', 'anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot'].includes(scenario)) policy.attestations=[];
    if (scenario==='invalid-version') policy.policy_version=2;
    if (scenario==='old-revision') policy.adapter_revision='old';
    if (scenario==='wrong-workspace') a.workspace='elsewhere';
    if (scenario==='wrong-model') a.model='other';
    if (scenario==='duplicate') policy.attestations.push(a);
    if (scenario==='stale-price') a.price_snapshot.checked_at=new Date(Date.now()-24*60*60*1000).toISOString();
    if (scenario==='changed-price') a.price_snapshot.price.sek_per_mtok_in=11;
    if (scenario==='nonfinite-price') {price.sek_per_mtok_in='NaN';a.price_snapshot.price.sek_per_mtok_in='NaN';}
    let keys=0, reserves=0, providers=0, receiptReads=0, policyReads=0; const events=[];
    const NativeDate=Date;
    let clock=NativeDate.parse('2026-10-26T12:00:00.000Z');
    const expiring=['expires-at-receipt','expires-at-reservation','cancel-finish-fails'].includes(scenario);
    let reservedRow;
    if(expiring) {
      a.price_snapshot.checked_at=new NativeDate(clock-24*60*60*1000+50).toISOString();
      globalThis.Date=class extends NativeDate {
        constructor(...args) {super(...(args.length?args:[clock]));}
        static now() {return clock;}
      };
    }
    globalThis.fetch = async (url, init={}) => {
      if (!String(url).startsWith('https://db.invalid')) {
        providers++;events.push('provider');assert.equal(reserves,1);assert.equal(keys,1);
        return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:2}});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(path==='zeus_edge_read_secret') {
        keys++;events.push('key');
        if(scenario==='revoke-during-secret') policy.attestations=[];
        if(scenario==='generation-during-secret') policy.generation++;
        if(scenario==='same-generation-edit-during-secret') a.price_snapshot.source_ref='https://example.invalid/changed';
        if(scenario==='price-changes-during-secret') price.sek_per_mtok_in=20;
        if(scenario==='expires-during-auth') globalThis.Date=class extends NativeDate {
          constructor(...args) {super(...(args.length?args:[NativeDate.now()+24*60*60*1000]));}
        };
        return Response.json('fake-only');
      }
      if(path==='zeus_vaxel_log' && !init.method) {
        receiptReads++;events.push('receipt');assert.equal(keys,0);assert.equal(reserves,0);
        if(scenario==='expires-at-receipt') clock+=100;
        if(scenario==='revoke-at-receipt') policy.attestations=[];
        if(scenario==='receipt-read-fails') return Response.json({message:'unavailable'}, {status:503});
        return Response.json([{id:receiptId, workspace_id:'ws', provider, model:route.model,
          status:scenario==='bad-receipt'?'reserverad':'klar', tokens_in:10,tokens_out:2,kostnad_sek:0.0002,
          created_at:new Date(Date.now()-1000).toISOString(),fel:null}]);
      }
      if(path==='zeus_vaxel_log' && init.method==='POST') {
        const row=JSON.parse(init.body);
        if(row.status!=='hoppad') {
          reserves++;events.push('reservation');reservedRow={status:'reserverad',...row};
          if(['expires-at-reservation','cancel-finish-fails'].includes(scenario)) clock+=100;
          if(scenario==='revoke-at-reservation') policy.attestations=[];
          if(scenario==='budget-denied') return Response.json({message:'budget_spärr'}, {status:400});
        }
        return Response.json([{id:'log-id'}]);
      }
      if(init.method==='PATCH') {
        if(scenario==='cancel-finish-fails') return Response.json({message:'cannot finish'}, {status:503});
        if(reservedRow) Object.assign(reservedRow,JSON.parse(init.body));
        return new Response(null,{status:204});
      }
      if(path==='zeus_installningar' && new URL(url).searchParams.has('nyckel')) {
        policyReads++;
        if(scenario==='policy-read-fails') return Response.json({message:'unavailable'}, {status:503});
      }
      const data={
        zeus_installningar:scenario==='legacy'?[]:[{nyckel:AVAILABILITY_SETTING,varde:policy}],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:[route],zeus_model_locks:[],
        zeus_model_prices_idag:[price],zeus_providers:[{id:provider}],zeus_secrets:[],
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    let res;
    try { res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},
      body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'granska',trace_id:'test-trace',prompt_version:'test',
        exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    } finally {globalThis.Date=NativeDate;}
    const body=await res.text();
    if(['legacy','shadow','enforce-ok'].includes(scenario)) {
      assert.equal(res.status,200,body);assert.equal(providers,1);assert.equal(reserves,1);
      assert.deepEqual(events,scenario==='enforce-ok'?['receipt','key','reservation','provider']:['key','reservation','provider']);
      assert.equal(policyReads,scenario==='enforce-ok'?3:0);
    } else if(scenario==='budget-denied') {
      assert.equal(res.status,402,body);assert.equal(providers,0);assert.equal(reserves,1);assert.equal(receiptReads,1);
    } else if(['expires-at-reservation','revoke-at-reservation','cancel-finish-fails'].includes(scenario)) {
      assert.equal(res.status,scenario==='cancel-finish-fails'?500:409,body);
      assert.equal(keys,1);assert.equal(reserves,1);assert.equal(providers,0);assert.equal(policyReads,3);
      assert.equal(reservedRow.status,scenario==='cancel-finish-fails'?'reserverad':'fel');
      assert.equal(scenario==='cancel-finish-fails'?reservedRow.kostnad_sek>0:reservedRow.kostnad_sek===0,true);
    } else {
      const afterKey=['expires-during-auth','revoke-during-secret','generation-during-secret',
        'same-generation-edit-during-secret','price-changes-during-secret'].includes(scenario);
      assert.equal(res.status,409,body);assert.equal(keys,afterKey?1:0);assert.equal(reserves,0);assert.equal(providers,0);
      assert.equal(receiptReads,afterKey||['bad-receipt','receipt-read-fails','expires-at-receipt','revoke-at-receipt','policy-read-fails'].includes(scenario)?1:0);
    }
  });
}
