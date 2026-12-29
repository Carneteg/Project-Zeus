import { paymentFixtureHandler } from "./vaxel-payment-fixture.mjs";
const SYNTHETIC_ROUTING_KEYS=['anthropic','mistral','gemini_vertex_eu','openai','jev','moonshot','deepseek','xiaomi_mimo'].map(kind=>({id:'synthetic-'+kind,kind,status:'fungerar',senast_kontrollerad:null,nyckel_satt_den:'2020-01-01T00:00:00Z'}));

// Existing accounting/recovery scenarios receive explicit routing evidence.
// The dedicated selection HTTP suite tests absent, stale and failed evidence.
function selectionFixture(url,init) {
  const u=new URL(url);
  if(u.origin !== 'https://db.invalid') return null;
  if(u.pathname.endsWith('/zeus_secrets')&&u.searchParams.get('limit')==='1')return Response.json(SYNTHETIC_ROUTING_KEYS.filter(k=>k.kind===u.searchParams.get('kind')?.slice(3)));
  if(u.pathname.endsWith('/agent_events') && init.method === 'POST') return new Response(null,{status:201});
  if(init.method || !u.pathname.endsWith('/zeus_vaxel_log') || !u.searchParams.has('limit')) return null;
  if(u.searchParams.get('status') === 'eq.reserverad') return Response.json([]);
  const eq=k=>u.searchParams.get(k)?.slice(3);
  return Response.json([{id:'synthetic-capability',workspace_id:eq('workspace_id'),provider:eq('provider'),
    model:eq('model'),klass:eq('klass'),status:'klar',created_at:new Date().toISOString(),
    tokens_out:2,kostnad_sek:0.01,godkand:null}]);
}
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { AVAILABILITY_REVISION, AVAILABILITY_SETTING, AVAILABILITY_SNAPSHOT_RPC } from '../supabase/functions/vaxel/availability.ts';
import { clearTokenCache, GOOGLE_TOKEN_URL } from '../supabase/functions/_shared/vertex.ts';
let handler;
let rawHandler;
globalThis.Deno = {env:{get:k=>({SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-only'})[k]},serve:h=>{rawHandler=h;handler=paymentFixtureHandler(h)}};
await import('../supabase/functions/vaxel/index.ts');
const invalidReservationReceipts = {
  'receipt-null': null,
  'receipt-object': {id:'log-id'},
  'receipt-empty': [],
  'receipt-missing-id': [{}],
  'receipt-null-row': [null],
  'receipt-number-id': [{id:42}],
  'receipt-empty-id': [{id:''}],
  'receipt-unsafe-id': [{id:'log-id&status=neq.klar'}],
  'receipt-ambiguous': [{id:'log-id'},{id:'other-id'}],
};

for(const scenario of ['ok','duplicate','lost-rpc','wrong-attempt','wrong-http','wrong-global-ordinal','wrong-model','zero-settlement',
  'wrong-settlement','lost-settlement','refusal-zero-settlement','fallback','same-route-retry',
  'v5-transport','v5-no-proof','rpc-budget','rpc-missing','m4-budget','m4-panel-stop']) {
  test(`payment chain: ${scenario}`,async()=>{
    const m4=scenario.startsWith('m4-');
    const opus='claude-opus-5-5';
    const reservations=[],patches=[],calls=[];let skipped=0;
    const price={provider:'anthropic',model:'test-model',tier:'standard',aktiv:true,
      sek_per_mtok_in:10,sek_per_mtok_out:30};
    const proofId='00000000-0000-4000-8000-000000000324';
    const policy={policy_version:1,generation:1,adapter_revision:AVAILABILITY_REVISION,mode:'enforce',attestations:[{
      workspace:'zeus',provider:'anthropic',model:'test-model',receipt_id:proofId,
      price_snapshot:{checked_at:new Date().toISOString(),source_ref:'https://example.invalid/324-price',price}}]};
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      const u=new URL(url),p=init.body?JSON.parse(init.body):{};
      if(u.origin!=='https://db.invalid') {
        calls.push(p.model);
        if(scenario==='v5-transport')throw new Error('unknown-provider-outcome');
        if((scenario==='fallback'||scenario==='same-route-retry'||scenario==='refusal-zero-settlement')&&calls.length===1)
          return Response.json({error:{type:'rate_limit_error'}},{status:429,
            headers:scenario==='same-route-retry'?{'retry-after-ms':'1'}:{}});
        return Response.json({content:[{type:'text',text:'OK'}],usage:{input_tokens:10,output_tokens:2}});
      }
      const path=u.pathname.split('/').pop();
      if(path===AVAILABILITY_SNAPSHOT_RPC)return Response.json({contract_version:1,workspace:'zeus',provider:'anthropic',model:'test-model',policy,prices:[price]});
      if(path==='zeus_vaxel_log'&&u.searchParams.get('id')===`eq.${proofId}`)return Response.json([{
        id:proofId,workspace_id:'ws',provider:'anthropic',model:'test-model',status:'klar',tokens_in:1,tokens_out:1,
        kostnad_sek:0.0001,fel:null,created_at:new Date(Date.now()-1000).toISOString()}]);
      if(path==='zeus_vaxel_reservera_324') {
        reservations.push(p);
        if(scenario==='m4-panel-stop')return Response.json({panel_stop:true});
        if(m4)return Response.json({message:'budget_spärr: dygnstak'}, {status:400});
        if(scenario==='rpc-budget'||scenario==='rpc-missing')return Response.json({message:scenario==='rpc-budget'?'budget_spärr: stop':'missing'}, {status:scenario==='rpc-budget'?400:404});
        if(scenario==='v5-no-proof'&&!p.p_v5_verified)return Response.json({message:'zeus_v5_prisbevis_saknas: verifierat pris krävs'},{status:400});
        if(scenario==='lost-rpc')throw new Error('unknown-INSERT-outcome');
        return Response.json({duplicate:scenario==='duplicate',request_key:p.p_request_key,
          request_sha256:p.p_request_sha256,forsok:p.p_forsok+(scenario==='wrong-attempt'?1:0),
          http_id:scenario==='wrong-http'?'other-http':p.p_http_id,ordinal:scenario==='wrong-global-ordinal'?0:p.p_forsok,
          v5:scenario.startsWith('v5-'),rad:{...p.p_rad,id:`log-${reservations.length}`,status:'reserverad',
            ...(scenario==='wrong-model'?{model:'different-model'}:{})}});
      }
      if(path==='zeus_vaxel_log'&&init.method==='PATCH') {
        patches.push(p);
        if(scenario==='lost-settlement')throw new Error('unknown-UPDATE-outcome');
        if(['zero-settlement','refusal-zero-settlement'].includes(scenario))return Response.json([]);
        return Response.json([{id:scenario==='wrong-settlement'?'other-id':u.searchParams.get('id').slice(3),...p}]);
      }
      if(path==='zeus_vaxel_log'&&init.method==='POST') {
        skipped++;assert.equal(p.status,'hoppad');assert.equal(p.kostnad_sek,0);
        return Response.json([{id:'skip-id',...p}]);
      }
      const data={zeus_installningar:scenario==='v5-transport'?[{nyckel:AVAILABILITY_SETTING,varde:policy}]:[],zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['anthropic']}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:[{ordning:1,provider:'anthropic',model:'test-model'},{ordning:2,provider:'anthropic',model:'second'}],
        zeus_model_locks:[],zeus_model_prices_idag:[price,{...price,model:'second'}],zeus_providers:[{id:'anthropic'}],
        zeus_secrets:SYNTHETIC_ROUTING_KEYS,zeus_edge_read_secret_bunden:'fake-only'};
      if(m4) {
        data.zeus_model_prices_idag.push({...price,model:opus});
        if(u.searchParams.get('klass')==='eq.topp')data.zeus_routing=[{ordning:1,provider:'anthropic',model:opus}];
      }
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const response=await rawHandler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},
      body:JSON.stringify({contract_version:2,workspace:'zeus',...(m4?{klass:'skriva',kritisk:true,underkannanden:1}:{klass:'granska'}),trace_id:'payment-test',prompt_version:'test',
        exekverare:'test',idempotency_key:'logical-request-324',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=await response.text();
    assert.ok(reservations.every(p=>p.p_request_key==='logical-request-324'));
    if(m4) {
      // Opus över dygnstaket hoppas över. En vanlig budgetspärr på nästa väg
      // stoppar före tredje modellen. En panelpaus stoppar redan vid Opus.
      const paus=scenario==='m4-panel-stop';
      assert.deepEqual(reservations.map(p=>p.p_rad.model),paus?[opus]:[opus,'test-model'],body);
      // Fable (kritisk planering) saknar pris här och ger därför alltid en hoppad rad först.
      assert.equal(skipped,paus?1:2);
      assert.deepEqual(calls,[]);
      assert.equal(JSON.parse(body).fel,'budget_sparr');
      assert.equal(response.ok,false);
    } else if(['ok','fallback','same-route-retry'].includes(scenario)) {
      assert.equal(response.status,200,body);
      assert.equal(calls.length,scenario==='ok'?1:2);
      assert.deepEqual(reservations.map(p=>p.p_forsok),scenario==='ok'?[1]:[1,2]);
      assert.equal(new Set(reservations.map(p=>p.p_request_sha256)).size,1);
    } else if(['duplicate','lost-rpc','wrong-attempt','wrong-http','wrong-global-ordinal','wrong-model','rpc-budget','rpc-missing','v5-no-proof'].includes(scenario)) {
      assert.equal(calls.length,0,'no provider after an unconfirmed reservation');
      assert.notEqual(response.status,200);
      if(scenario==='duplicate'){assert.equal(response.status,409,body);assert.equal(JSON.parse(body).fel,'redan_kort');}
      if(scenario==='v5-no-proof')assert.equal(patches.length,0,'an unverified V5 attempt must not reserve/consume/release a paid step');
    } else {
      assert.equal(calls.length,1,'no fallback after unconfirmed settlement/transport');
      assert.notEqual(response.status,200);
      if(scenario==='v5-transport')assert.ok(patches.some(p=>p.status==='osaker'&&p.kostnad_sek===undefined));
    }
  });
}
for (const mode of [...Object.keys(invalidReservationReceipts),'governance','governance-accounting','ok','accounting','provider-accounting','transport','json','usage','metadata','cache-negative','cache-fraction','openai-cache-over-prompt']) {
  test(mode==='transport' ? 'provider conformance: uncertain transport never retries another route' : mode==='provider-accounting'?'uncertain server reply keeps reservation even without recovery flag':mode, async()=>{
    let calls=0; let row; const patches=[];
    const openai=mode==='openai-cache-over-prompt';
    const provider=openai?'mistral':'anthropic';
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      if(!String(url).startsWith('https://db.invalid')) {
        calls++;
        if(mode==='transport'||mode==='metadata') throw new Error('secret-do-not-leak');
        if(mode==='json') return new Response('bad');
        if(mode==='provider-accounting') return Response.json({error:{type:'overloaded'}},{status:503});
        if(openai) return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2,prompt_tokens_details:{cached_tokens:11}}});
        const usage={input_tokens:10,output_tokens:2,cache_read_input_tokens:mode==='cache-negative'?-1:0,cache_creation_input_tokens:mode==='cache-fraction'?1.5:0};
        return Response.json({content:[{type:'text',text:mode.startsWith('governance')?'[GOVERNANCE_FLAG] budgetregel':'OK'}],stop_reason:'end_turn',...(mode==='usage'?{}:{usage})});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(init.method==='PATCH') {
        const patch=JSON.parse(init.body);patches.push(patch);
        if(mode==='accounting'&&patch.status==='klar') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(mode==='governance-accounting'&&patch.status==='fel') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(mode==='metadata') return Response.json({message:'secret-do-not-leak'},{status:400});
        Object.assign(row,patch);return new Response(null,{status:204});
      }
      if(path==='zeus_vaxel_log') {
        row={status:'reserverad',...JSON.parse(init.body),id:'log-id'};
        return Response.json(Object.hasOwn(invalidReservationReceipts,mode)?invalidReservationReceipts[mode]:[row]);
      }
      const data={
        zeus_installningar:[],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],
        zeus_routing:[{ordning:1,provider,model:'test-model'},{ordning:2,provider,model:'test-model'}],
        zeus_model_locks:[],
        zeus_model_prices_idag:[{provider,model:'test-model',tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30,sek_per_mtok_cache_las:1,sek_per_mtok_cache_skriv:12}],
        zeus_providers:[{id:provider}],zeus_secrets:SYNTHETIC_ROUTING_KEYS,zeus_edge_read_secret_bunden:'fake-only'
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'granska',trace_id:'test-trace',prompt_version:'test',exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=await res.text();
    if(Object.hasOwn(invalidReservationReceipts,mode)) {
      assert.equal(calls,0,'an unknown INSERT receipt must stop before every provider, including fallback');
      assert.equal(res.status,500,body);
      assert.equal(row.status,'reserverad','the INSERT may have committed; retain its reservation');
      assert.ok(row.kostnad_sek>0);
      assert.equal(patches.length,0,'never settle an unconfirmed row or release its cost');
      return;
    }
    assert.equal(calls,1);
    assert.ok(!body.includes('secret-do-not-leak'));
    if(mode==='ok'){assert.equal(res.status,200,body);assert.equal(row.status,'klar');assert.equal(row.cache_las_tokens,0);}
    else if(mode==='governance'){assert.equal(res.status,409,body);assert.equal(row.status,'fel');assert.ok(row.kostnad_sek>0);assert.match(row.fel,/governance_escalation/);}
    else if(mode==='provider-accounting') {
      assert.equal(res.status,502,body);assert.equal(row.status,'reserverad');assert.ok(row.kostnad_sek>0);
      assert.ok(patches.every(p=>p.status===undefined&&p.kostnad_sek===undefined),'no uncertain reservation is finalized or released');
      assert.equal(calls,1);
    }
    else {
      assert.equal(res.status,['accounting','governance-accounting'].includes(mode)?500:502,body);
      assert.equal(row.status,'reserverad');
      assert.ok(row.kostnad_sek>0);
      assert.ok(!patches.some(p=>p.kostnad_sek===0));
      if(['accounting','governance-accounting'].includes(mode)) assert.equal(patches.length,2);
      if(mode==='metadata'){assert.equal(patches.length,1);assert.ok(!('status' in patches[0]));}
      if(mode==='transport') {
        assert.equal(calls,1,'an uncertain provider call must not fall through to the second route');
        assert.equal(row.status,'reserverad');
        assert.ok(row.kostnad_sek>0,'unknown effect must retain the reservation');
      }
    }
  });
}

// A real synthetic signing key exercises Vertex OAuth without external calls.
for(const scenario of ['vertex-success','vertex-price-change-final-check','vertex-rpc-missing-after-reserve','vertex-refusal-402','vertex-refusal-429']) {
  test(`atomic availability: ${scenario}`, async()=>{
    clearTokenCache();
    const pair=await crypto.subtle.generateKey({name:'RSASSA-PKCS1-v1_5',modulusLength:2048,
      publicExponent:new Uint8Array([1,0,1]),hash:'SHA-256'},true,['sign','verify']);
    const der=await crypto.subtle.exportKey('pkcs8',pair.privateKey);
    const account={type:'service_account',project_id:'zeus-test-123',client_email:'test@zeus-test-123.iam.gserviceaccount.com',
      private_key:`-----BEGIN PRIVATE KEY-----\n${Buffer.from(der).toString('base64')}\n-----END PRIVATE KEY-----\n`};
    const refusal=scenario.startsWith('vertex-refusal-');
    const provider='gemini_vertex_eu',model='test-model',receiptId='00000000-0000-0000-0000-000000000002';
    const price={provider,model,tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30};
    const policy={policy_version:1,generation:1,adapter_revision:AVAILABILITY_REVISION,mode:'enforce',attestations:[{
      workspace:'zeus',provider,model,receipt_id:receiptId,price_snapshot:{checked_at:new Date().toISOString(),
        source_ref:'https://example.invalid/pricing',price:{...price}}}]};
    const settings=[{nyckel:AVAILABILITY_SETTING,varde:policy},{nyckel:'leverantor.gemini_vertex_eu.region',varde:'eu'}];
    let snapshots=0,separatePolicyReads=0,keys=0,oauth=0,reserves=0,providers=0,row;
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      if(String(url)===GOOGLE_TOKEN_URL) {oauth++;return Response.json({access_token:'synthetic-token',expires_in:3600});}
      if(!String(url).startsWith('https://db.invalid')) {
        providers++;
        if(refusal) return new Response('<html>denied</html>',{status:Number(scenario.slice(-3))});
        return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2}});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(path===AVAILABILITY_SNAPSHOT_RPC) {
        snapshots++;
        assert.deepEqual(JSON.parse(init.body),{p_workspace:'zeus',p_provider:provider,p_model:model});
        if(snapshots===4 && scenario==='vertex-price-change-final-check') price.sek_per_mtok_in=20;
        if(snapshots===4 && scenario==='vertex-rpc-missing-after-reserve') return Response.json({message:'missing'}, {status:404});
        return Response.json({contract_version:1,workspace:'zeus',provider,model,policy,prices:[price]});
      }
      // This old split-read fixture reproduces the reviewed race on 43cd2adf:
      // a price read already returned 10 when the last policy GET changes it.
      if(path==='zeus_installningar' && new URL(url).searchParams.has('nyckel')) {
        separatePolicyReads++;
        if(separatePolicyReads===4 && scenario==='vertex-price-change-final-check') price.sek_per_mtok_in=20;
        return Response.json([{nyckel:AVAILABILITY_SETTING,varde:policy}]);
      }
      if(path==='zeus_edge_read_secret_bunden') {keys++;return Response.json(JSON.stringify(account));}
      if(path==='zeus_vaxel_log') {
        if(init.method==='PATCH') {Object.assign(row,JSON.parse(init.body));return new Response(null,{status:204});}
        if(init.method==='POST') {
          const body=JSON.parse(init.body);
          if(body.status!=='hoppad') {reserves++;row={status:'reserverad',...body};}
          return Response.json([{id:'log-id'}]);
        }
        return Response.json([{id:receiptId,workspace_id:'ws',provider,model,status:'klar',tokens_in:10,tokens_out:2,
          kostnad_sek:0.0002,created_at:new Date(Date.now()-1000).toISOString(),fel:null}]);
      }
      const data={zeus_installningar:settings,zeus_model_prices_idag:[price],zeus_secrets:SYNTHETIC_ROUTING_KEYS,zeus_providers:[{id:provider}],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:[{ordning:1,provider,model}],zeus_model_locks:[]};
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},
      body:JSON.stringify({contract_version:2,workspace:'zeus',klass:refusal?'las-stor':'granska',trace_id:'test-trace',prompt_version:'test',
        exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=await res.text();
    assert.equal(keys,1);assert.equal(oauth,1);assert.equal(reserves,1);
    assert.equal(providers,scenario==='vertex-success'||refusal?1:0);
    assert.equal(res.status,refusal?503:scenario==='vertex-success'?200:409,body);
    assert.equal(row.status,refusal?'reserverad':scenario==='vertex-success'?'klar':'fel');
    if(refusal) {
      assert.ok(row.kostnad_sek>0,'las-stor preserves the previous conservative reservation on non-JSON errors');
      assert.equal(JSON.parse(body).leverantorsfel,undefined);
    } else if(scenario!=='vertex-success') assert.equal(row.kostnad_sek,0);
    assert.equal(snapshots,4);assert.equal(separatePolicyReads,0);
    clearTokenCache();
  });
}

// Run the pure policy checks in both Node's offline HTTP job and Deno's suite.
globalThis.Deno.test = test;
globalThis.Deno.readTextFile = path => readFile(path, 'utf8');
await import('../supabase/functions/vaxel/availability_test.ts');
await import('../supabase/functions/vaxel/provider_failure_test.ts');

for (const scenario of ['legacy', 'shadow', 'enforce-ok', 'budget-denied', 'missing', 'invalid-version',
  'old-revision', 'wrong-workspace', 'wrong-model', 'duplicate', 'bad-receipt', 'receipt-read-fails',
  'stale-price', 'changed-price', 'nonfinite-price', 'anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot',
  'expires-during-auth', 'expires-at-receipt', 'expires-at-reservation', 'revoke-at-receipt',
  'revoke-during-secret', 'revoke-at-reservation', 'generation-during-secret', 'same-generation-edit-during-secret',
  'snapshot-read-fails', 'snapshot-missing', 'snapshot-invalid-version', 'snapshot-wrong-route',
  'snapshot-duplicate-prices', 'snapshot-missing-price', 'snapshot-price-mismatch', 'price-changes-during-secret', 'cancel-finish-fails', 'openai', 'gemini_aistudio', 'deepinfra', 'nebius', 'jev']) {
  test(`availability HTTP: ${scenario}`, async () => {
    const provider = ['anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot', 'openai', 'gemini_aistudio',
      'deepinfra', 'nebius', 'jev'].includes(scenario) ? scenario : 'anthropic';
    const route = {ordning:1, provider, model:'test-model'};
    const price = {provider, model:route.model, tier:'standard', aktiv:true, sek_per_mtok_in:10, sek_per_mtok_out:30};
    const receiptId = '00000000-0000-0000-0000-000000000001';
    const a = {workspace:'zeus', provider, model:route.model, receipt_id:receiptId,
      price_snapshot:{checked_at:new Date().toISOString(), source_ref:'https://example.invalid/pricing', price:{...price}}};
    const policy = {policy_version:1, generation:1, adapter_revision:AVAILABILITY_REVISION, mode:'enforce', attestations:[a]};
    if (scenario==='shadow') {policy.mode='shadow'; policy.attestations=[];}
    if (['missing', 'anthropic', 'gemini_vertex_eu', 'mistral', 'moonshot', 'openai', 'gemini_aistudio'].includes(scenario)) policy.attestations=[];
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
      const selection=selectionFixture(url,init);if(selection)return selection;
      if (!String(url).startsWith('https://db.invalid')) {
        providers++;events.push('provider');assert.equal(reserves,1);assert.equal(keys,1);
        return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:2}});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(path==='zeus_edge_read_secret_bunden') {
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
      if(path===AVAILABILITY_SNAPSHOT_RPC) {
        policyReads++;
        assert.equal(init.method,'POST');
        assert.deepEqual(JSON.parse(init.body),{p_workspace:'zeus',p_provider:provider,p_model:route.model});
        if(scenario==='snapshot-read-fails') return Response.json({message:'unavailable'}, {status:503});
        if(scenario==='snapshot-missing') return Response.json({message:'function not found'}, {status:404});
        const snapshot={contract_version:1,workspace:'zeus',provider,model:route.model,policy,prices:[price]};
        if(scenario==='snapshot-invalid-version') snapshot.contract_version=2;
        if(scenario==='snapshot-wrong-route') snapshot.model='other';
        if(scenario==='snapshot-duplicate-prices') snapshot.prices.push(price);
        if(scenario==='snapshot-missing-price') snapshot.prices=[];
        if(scenario==='snapshot-price-mismatch') snapshot.prices=[{...price,sek_per_mtok_in:20}];
        return Response.json(snapshot);
      }
      assert.equal(path==='zeus_installningar' && new URL(url).searchParams.has('nyckel'),false,'policy must not be read separately from the current price');
      const data={
        zeus_installningar:scenario==='legacy'?[]:[{nyckel:AVAILABILITY_SETTING,varde:policy}],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:[route],zeus_model_locks:[],
        zeus_model_prices_idag:[price],zeus_providers:[{id:provider}],zeus_secrets:SYNTHETIC_ROUTING_KEYS,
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
      assert.equal(receiptReads,afterKey||['bad-receipt','receipt-read-fails','expires-at-receipt','revoke-at-receipt','snapshot-read-fails','snapshot-missing','snapshot-invalid-version',
        'snapshot-wrong-route','snapshot-duplicate-prices','snapshot-missing-price','snapshot-price-mismatch'].includes(scenario)?1:0);
    }
  });
}


// 247: Jev genom växeln, bara klassen typat_beslut. Hela HTTP-flödet med falska databas- och Jev-svar.
const JEV_SCHEMA={type:'object',additionalProperties:false,required:['team'],properties:{team:{type:'string',
  description:'Vilket team ska hjälpa kunden?',oneOf:[{const:'billing',description:'Fakturor och betalningar'},
  {const:'technical',description:'Tekniska fel och integrationer'}]}}};
const JEV_OK={model:'jev-1.13.0',answers:{team:{type:'choice',choice:'billing'}},usage:{input_tokens:318,output_tokens:34}};
const {JEV_MAX_INDATA_BYTE,JEV_MAX_TOKENS,jevIndataByte,validateBeslutsschema}=await import('../supabase/functions/vaxel/jev.ts');
// Granskningen av 247 (P2-a): kontexten precis vid storleksgränsen, och en byte över den.
const JEV_ORD='Kunden ber om en kopia av sin senaste faktura. ';
const jevVid=(()=>{const n=JEV_MAX_INDATA_BYTE-jevIndataByte('',validateBeslutsschema(JEV_SCHEMA));
  return JEV_ORD.repeat(Math.ceil(n/JEV_ORD.length)).slice(0,n);})();
for (const scenario of ['ok','prat','fel-varde','extra-falt','utan-usage','http-401','utan-schema','schema-ogiltigt',
  'system','koda-liten','granska','skriva','koda-stor','las-annan','schema-i-koda','for-stor','vid-gransen']) {
  test(`jev typat_beslut HTTP: ${scenario}`, async()=>{
    let providers=0,keys=0,sent; const rows=[]; const patches=[];
    const klass=['koda-liten','granska','skriva','koda-stor','schema-i-koda'].includes(scenario)
      ? (scenario==='schema-i-koda'?'koda-liten':scenario) : 'typat_beslut';
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      if(!String(url).startsWith('https://db.invalid')) {
        providers++;
        sent={url:String(url),headers:init.headers,body:JSON.parse(init.body)};
        if(scenario==='http-401') return Response.json({error:{type:'unauthorized'}},{status:401});
        if(scenario==='prat') return new Response('Här är resultatet: '+JSON.stringify(JEV_OK),{status:200});
        if(scenario==='fel-varde') return Response.json({...JEV_OK,answers:{team:{type:'choice',choice:'approved'}}});
        if(scenario==='extra-falt') return Response.json({...JEV_OK,answers:{team:{type:'choice',choice:'billing',reasoning:'Jag tror fakturor.'}}});
        if(scenario==='utan-usage') return Response.json({...JEV_OK,usage:undefined});
        if(scenario==='vid-gransen') return Response.json({...JEV_OK,usage:{input_tokens:JEV_MAX_TOKENS,output_tokens:34}});
        return Response.json(JEV_OK);
      }
      const path=new URL(url).pathname.split('/').pop();
      if(path==='zeus_edge_read_secret_bunden') {keys++;return Response.json('fake-only');}
      if(path==='zeus_vaxel_log'&&init.method==='POST') {const row={status:'reserverad',...JSON.parse(init.body),id:'00000000-0000-0000-0000-0000000000a1'};rows.push(row);return Response.json([row]);}
      if(init.method==='PATCH') {const p=JSON.parse(init.body);patches.push(p);Object.assign(rows.at(-1),p);return new Response(null,{status:204});}
      const route=[{ordning:1,provider:'jev',model:'jev-1.13.0'}];
      const data={
        zeus_installningar:[],zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['jev','anthropic']}],
        zeus_klasser:[{max_tokens_tak:4000,aktiv:true}],zeus_routing:route,
        zeus_model_locks:scenario==='las-annan'?[{klass:'typat_beslut',provider:'anthropic',model:'test-model'}]:[],
        zeus_model_prices_idag:[{provider:'jev',model:'jev-1.13.0',tier:'billig',aktiv:true,sek_per_mtok_in:0.47,sek_per_mtok_out:0},
          {provider:'anthropic',model:'test-model',tier:'billig',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:50}],
        zeus_providers:[{id:'jev'},{id:'anthropic'}],zeus_secrets:SYNTHETIC_ROUTING_KEYS,
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const request={max_tokens:200,messages:[{role:'user',content:'Kunden ber om en kopia av sin senaste faktura.'}]};
    if(scenario!=='utan-schema' && klass==='typat_beslut' || scenario==='schema-i-koda') request.beslutsschema=JEV_SCHEMA;
    if(scenario==='schema-ogiltigt') request.beslutsschema={...JEV_SCHEMA,properties:{team:{type:'string',description:'x',enum:['a','b']}}};
    if(scenario==='system') request.system='Du är en assistent.';
    if(scenario==='vid-gransen') request.messages[0].content=jevVid;
    if(scenario==='for-stor') request.messages[0].content=jevVid+'x';
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},
      body:JSON.stringify({contract_version:2,workspace:'zeus',klass,trace_id:'test-trace-jev',prompt_version:'test',exekverare:'test',request})}));
    const body=JSON.parse(await res.text());
    const reserved=rows.filter(r=>r.status!=='hoppad');
    if(scenario==='ok') {
      assert.equal(res.status,200,JSON.stringify(body));
      assert.deepEqual(body.beslut,{team:'billing'});
      assert.deepEqual(body.content,[{type:'text',text:'{"team":"billing"}'}]);
      assert.equal(sent.url,'https://api.typesafe.ai/v1/systemone');
      assert.equal(sent.headers.Authorization,'Bearer fake-only');
      assert.deepEqual(sent.body,{model:'jev-1.13.0',state:'Kunden ber om en kopia av sin senaste faktura.',
        questions:{team:{type:'choice',instructions:'Vilket team ska hjälpa kunden?',criteria:{billing:'Fakturor och betalningar',technical:'Tekniska fel och integrationer'}}}});
      assert.ok(!JSON.stringify(sent.body).includes('ZEUS_GOVERNANCE'),'styrkontraktet skickas aldrig till Jev');
      assert.match(reserved[0].beslutsschema_sha256,/^[0-9a-f]{64}$/);
      assert.equal(reserved[0].klass,'typat_beslut');
      assert.equal(reserved[0].status,'klar');
      assert.equal(reserved[0].kostnad_sek,Math.round(318*0.47/1e6*10000)/10000,'utdata gratis');
      assert.equal(reserved[0].tokens_out,34);
      // P2-b: Jev får aldrig styrkontraktet, och raden säger det: ingen stämpel, undantaget i stället.
      assert.equal(reserved[0].styrkontrakt_version,null);assert.equal(reserved[0].styrkontrakt_sha256,null);
      assert.equal(reserved[0].styrkontrakt_undantag,'jev_typat_beslut');
    } else if(scenario==='vid-gransen') {
      assert.equal(res.status,200,JSON.stringify(body));assert.equal(providers,1);
      assert.equal(new TextEncoder().encode(JSON.stringify({state:sent.body.state,questions:sent.body.questions})).length,JEV_MAX_INDATA_BYTE);
      assert.equal(reserved[0].status,'klar','usage vid taket bokförs; ingen reservation blir kvar');
      assert.equal(reserved[0].tokens_in,JEV_MAX_TOKENS);
      assert.equal(reserved[0].kostnad_sek,Math.round(JEV_MAX_TOKENS*0.47/1e6*10000)/10000);
    } else if(scenario==='for-stor') {
      assert.equal(res.status,400,JSON.stringify(body));assert.equal(body.fel,'ogiltigt_anrop');assert.match(body.meddelande??JSON.stringify(body),/byte/);
      assert.equal(providers,0);assert.equal(keys,0);assert.equal(rows.length,0,'ingen reservation');
    } else if(['prat','utan-usage'].includes(scenario)) {
      assert.equal(res.status,502);assert.equal(body.beslut,undefined);assert.equal(providers,1);
      assert.equal(reserved[0].status,'reserverad','okänt utfall: reservationen ligger kvar');
      assert.equal(reserved[0].kostnad_sek,Math.ceil(JEV_MAX_TOKENS*0.47/1e6*10000)/10000,'reservationen täcker värsta fallet inom usage-taket');
      assert.ok(!JSON.stringify(body).includes('billing'),'inget ur svaret skickas vidare');
    } else if(['fel-varde','extra-falt'].includes(scenario)) {
      assert.equal(res.status,502);assert.equal(body.fel,'leverantor_fel');assert.equal(body.beslut,undefined);
      assert.equal(reserved[0].status,'fel');assert.equal(reserved[0].tokens_in,318);
      assert.equal(reserved[0].kostnad_sek,Math.round(318*0.47/1e6*10000)/10000,'verklig kostnad bokförs');
      assert.ok(!JSON.stringify(body).includes('approved')&&!JSON.stringify(body).includes('Jag tror'));
    } else if(scenario==='http-401') {
      assert.equal(res.status,502);assert.equal(providers,1,'ingen reserv: Jev är enda leverantören');
      assert.equal(reserved.length,1);assert.equal(reserved[0].status,'fel');assert.equal(reserved[0].kostnad_sek,0);
    } else if(['utan-schema','schema-ogiltigt','system','schema-i-koda'].includes(scenario)) {
      assert.equal(res.status,400,JSON.stringify(body));assert.equal(providers,0);assert.equal(keys,0);assert.equal(rows.length,0);
    } else {
      // Jev i en annan klass (koda-*, granska, skriva) eller ett lås till en annan leverantör i typat_beslut.
      assert.equal(res.status,409,JSON.stringify(body));assert.equal(providers,0);assert.equal(keys,0);assert.equal(reserved.length,0);
      assert.equal(rows.filter(r=>r.status==='hoppad').length,1);
      assert.match(body.hoppade[0].orsak,scenario==='las-annan'?/typat_beslut går bara till Jev/:/Jev används bara i klassen typat_beslut/);
      // Hoppade rader för andra leverantörer, och för jev i andra klasser, stämplas som förut.
      const hoppad=rows.find(r=>r.status==='hoppad');
      assert.equal(hoppad.styrkontrakt_version,'zeus-governance-v2');assert.match(hoppad.styrkontrakt_sha256,/^[0-9a-f]{64}$/);
      assert.equal(hoppad.styrkontrakt_undantag,undefined);
    }
  });
}

// Actual handler regressions for the 402/429 incident observed in production on 2026-11-08.
for (const scenario of ['locked-402','locked-429','locked-401','locked-403','locked-402-empty','locked-429-html',
  'locked-401-html','locked-403-html','ordinary-429','fallback-402-ok','fallback-402-transport','locked-402-accounting']) {
  test(`provider refusal: ${scenario}`, async()=>{
    const locked=scenario.startsWith('locked-');
    const status=Number(scenario.match(/\d{3}/)[0]);
    const models=[{ordning:1,provider:'mistral',model:'first'},
      ...(scenario.startsWith('fallback-')?[{ordning:2,provider:'anthropic',model:'second'}]:[])];
    const calls=[],rows=[],checks=[];
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      if(!String(url).startsWith('https://db.invalid')) {
        const model=JSON.parse(init.body).model;calls.push(model);
        if(/locked-40[13]-html/.test(scenario)&&calls.length>1) {
          return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2}});
        }
        if(model==='second') {
          if(scenario.endsWith('-transport')) throw new Error('do-not-expose-secret');
          return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:2}});
        }
        if(scenario.endsWith('-empty')) return new Response('',{status});
        if(scenario.endsWith('-html')) return new Response('<html>denied</html>',{status});
        return Response.json({error:{type:status===429?'rate_limited':'insufficient_balance_error'}},{status});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(path==='zeus_vaxel_log'&&init.method==='POST') {
        const row={status:'reserverad',...JSON.parse(init.body),id:`log-${rows.length}`};rows.push(row);return Response.json([row]);
      }
      if(path==='zeus_vaxel_log'&&init.method==='PATCH') {
        const patch=JSON.parse(init.body);
        if(scenario.endsWith('-accounting')&&patch.status==='fel') return Response.json({message:'write unavailable'},{status:503});
        const id=new URL(url).searchParams.get('id').slice(3);Object.assign(rows.find(r=>r.id===id),patch);
        return new Response(null,{status:204});
      }
      if(path==='zeus_edge_report_check') {checks.push(JSON.parse(init.body));return Response.json(null);}
      const data={zeus_installningar:[],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['mistral','anthropic']}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:models,zeus_model_locks:[],
        zeus_utredning:locked?[{leverantor:'mistral',modell:'first'}]:[],
        zeus_model_prices_idag:models.map(r=>({...r,tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:r.model==='first'?30:60})),
        zeus_providers:[{id:'mistral'},{id:'anthropic'}],
        zeus_secrets:SYNTHETIC_ROUTING_KEYS,
        zeus_edge_read_secret_bunden:'fake-only'};
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const req=new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},
      body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'skriva',task_id:'11111111-1111-4111-8111-111111111111',
        trace_id:'provider-refusal',prompt_version:'test',exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})});
    const res=await handler(req.clone());
    const body=await res.json();
    if(scenario==='fallback-402-ok') {
      assert.equal(res.status,200,JSON.stringify(body));assert.deepEqual(calls,['first','second']);
      assert.equal(rows[0].kostnad_sek,0);assert.equal(rows[1].status,'klar');assert.equal(body.leverantorsfel,undefined);
    } else if(scenario==='fallback-402-transport') {
      assert.equal(res.status,502);assert.deepEqual(calls,['first','second']);assert.equal(body.leverantorsfel,undefined);
      assert.equal(rows[0].status,'fel');assert.equal(rows[1].status,'reserverad');assert.ok(rows[1].kostnad_sek>0);
      assert.ok(!JSON.stringify(body).includes('do-not-expose-secret'));
    } else if(scenario.endsWith('-accounting')) {
      assert.equal(res.status,500);assert.equal(body.leverantorsfel,undefined);assert.deepEqual(calls,['first']);
      assert.equal(rows[0].status,'reserverad');assert.ok(rows[0].kostnad_sek>0);
    } else if(/locked-40[13]-html/.test(scenario)) {
      assert.equal(res.status,502);assert.equal(body.leverantorsfel,undefined);
      assert.equal(rows[0].status,'reserverad');assert.ok(rows[0].kostnad_sek>0);
      assert.equal(checks.length,0,'an unreadable intermediary response must not demote a valid key');
      const again=await handler(req);
      assert.equal(again.status,200,await again.text());
      assert.deepEqual(calls,['first','first'],'later requests can still route to the same valid key');
      assert.equal(rows[1].status,'klar');
    } else {
      assert.equal(res.status,status,JSON.stringify(body));assert.deepEqual(calls,['first']);
      assert.equal(body.fel,'leverantor_fel');
      assert.deepEqual(body.leverantorsfel,{provider:'mistral',model:'first',http_status:status,
        orsak:status===429?'taktgrans':status===402?'saldo_slut':'fel_nyckel',byt_utredningsmodell:locked});
      assert.equal(rows[0].status,'fel');assert.equal(rows[0].kostnad_sek,0);
      assert.match(rows[0].fel,new RegExp(`HTTP ${status}`));
      assert.equal(checks.length,status===429?0:1,'rate limit must not mark a valid key as broken');
    }
  });
}

// Växeln v19 (2026-11-07): openai/gpt-6.1-sol avvisade skriva-anrop med HTTP 400 invalid_request_error och anropet
// slutade i 502 utan att nästa route prövades. Ett översatt anrop (OpenAI-format) som avvisas med 400/404/422 prövar
// nästa modell; ett anrop i Anthropics eget format gör det inte.
// Qodo #638 (Medium 2): ett felsvar med tom kropp eller HTML läses som text; ett avvisat översatt anrop avslutas
// ändå för 0 kr och prövar nästa modell. Anthropics format med en sådan kropp går som förut till den osäkra vägen.
for (const scenario of ['oversatt-400','oversatt-404','oversatt-422','anthropic-400','oversatt-400-sista','oversatt-400-utan-forsok',
  'oversatt-400-tom','oversatt-422-html','anthropic-400-html','oversatt-500-html']) {
  test(`avvisat anrop: ${scenario}`, async()=>{
    const forst=scenario.startsWith('anthropic')?'anthropic':'mistral';
    const status=Number(scenario.match(/\d{3}/)[0]);
    const routing=[{ordning:1,provider:forst,model:'forsta'},
      ...(scenario==='oversatt-400-sista'?[]:[{ordning:2,provider:'anthropic',model:'andra'}])];
    const anrop=[]; const rows=[];
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      if(!String(url).startsWith('https://db.invalid')) {
        const kropp=JSON.parse(init.body); anrop.push(kropp.model);
        if(kropp.model==='forsta'&&scenario.endsWith('-tom')) return new Response('',{status});
        if(kropp.model==='forsta'&&scenario.endsWith('-html')) return new Response('<html><body>Bad Request</body></html>',{status,headers:{'content-type':'text/html'}});
        if(kropp.model==='forsta') return Response.json({error:{message:'Function tools are not supported',type:'invalid_request_error',code:null}},{status});
        return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:2}});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(init.method==='PATCH') {const id=new URL(url).searchParams.get('id').slice(3);Object.assign(rows.find(r=>r.id===id),JSON.parse(init.body));return new Response(null,{status:204});}
      if(path==='zeus_vaxel_log') {const row={status:'reserverad',...JSON.parse(init.body),id:`log-${rows.length}`};rows.push(row);return Response.json([row]);}
      const pris=(provider,model)=>({provider,model,tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:model==='forsta'?30:60,sek_per_mtok_cache_las:1,sek_per_mtok_cache_skriv:12});
      const data={
        zeus_installningar:scenario==='oversatt-400-utan-forsok'?[{nyckel:'vaxel.max_forsok',varde:1}]:[],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['mistral','anthropic']}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],zeus_routing:routing,zeus_model_locks:[],
        zeus_model_prices_idag:[pris(forst,'forsta'),pris('anthropic','andra')],
        zeus_providers:[{id:'mistral'},{id:'anthropic'}],zeus_secrets:SYNTHETIC_ROUTING_KEYS,
        zeus_edge_read_secret_bunden:'fake-only',zeus_edge_report_check:null,
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'skriva',trace_id:'test-trace-avvisat',prompt_version:'test',exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=JSON.parse(await res.text());
    assert.ok(rows.length>0,JSON.stringify(body));
    if(['anthropic-400-html','oversatt-500-html'].includes(scenario)) {
      // Inte ett känt avvisat översatt anrop: osäkert svar, reservationen ligger kvar, ingen ny modell prövas.
      assert.equal(res.status,502,JSON.stringify(body));assert.deepEqual(anrop,['forsta']);
      assert.equal(rows.length,1);assert.equal(rows[0].status,'reserverad');assert.ok(rows[0].kostnad_sek>0);
      assert.match(body.meddelande,/leverantorssvar_osakert; reservation behålls; HTTP (400|500)$/);
      return;
    }
    // Den första modellen är markerad: loggraden är fel för 0 kr med HTTP-koden.
    assert.equal(rows[0].status,'fel');assert.equal(rows[0].kostnad_sek,0);
    assert.match(rows[0].fel,/-tom$|-html$/.test(scenario)?new RegExp(`^forsta: HTTP ${status}$`):new RegExp(`forsta: HTTP ${status} invalid_request_error`));
    if(['oversatt-400','oversatt-404','oversatt-422','oversatt-400-tom','oversatt-422-html'].includes(scenario)) {
      assert.equal(res.status,200,JSON.stringify(body));assert.deepEqual(anrop,['forsta','andra']);
      assert.equal(body.model,'andra');assert.equal(rows[1].status,'klar');
    } else {
      assert.equal(res.status,502,JSON.stringify(body));assert.equal(body.fel,'leverantor_fel');
      assert.deepEqual(anrop,['forsta'],'ingen ny modell prövas');assert.equal(rows.length,1);
    }
  });
}

