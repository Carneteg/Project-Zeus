import { paymentFixtureHandler } from "./vaxel-payment-fixture.mjs";
import {test} from 'node:test';
globalThis.Deno={test};
await import('../supabase/functions/vaxel/selection_test.ts');
import assert from 'node:assert/strict';
let handler;
globalThis.Deno={test,env:{get:k=>({SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-only'})[k]},serve:h=>handler=paymentFixtureHandler(h)};
await import('../supabase/functions/vaxel/index.ts');
for (const scenario of ['cheaper','reversed','load','incompatible-tools','unavailable','stale','wrong-role','unacknowledged','history-failed','audit-failed','candidate-gate-failed','expires-after-ranking','expires-after-reservation','attempt-audit-failed','missing-secret','missing-key-metadata','recovered-key-flag','key-epoch-unknown','old-key-receipt','key-rotated-after-ranking','key-microepoch-changed','bound-read-changed','key-rotated-after-reservation','all-secret-reads-fail']) {
  test(`objective selection actual HTTP: ${scenario}`,async()=>{
    const NativeDate=Date;
    let clock=NativeDate.parse('2026-11-09T12:00:00Z');
    globalThis.Date=class extends NativeDate {constructor(...args){super(...(args.length?args:[clock]));}static now(){return clock;}};
    const audit=[],calls=[],reservations=[],patches=[];let rotated=false;
    const keyEpoch=provider=>scenario==='key-epoch-unknown'&&provider==='mistral'?undefined:
      scenario==='old-key-receipt'&&provider==='mistral'?new Date(clock-500).toISOString():
      scenario==='key-microepoch-changed'&&provider==='mistral'?'2026-11-09T11:00:00.123456Z':'2020-01-01T00:00:00Z';
    const routes=[{provider:'anthropic',model:'claude-test',ordning:1},
      {provider:'mistral',model:'mistral-test',ordning:99},
      // Modell utan Chat Completions-verktyg och utan Responses-väg hoppas över.
      // gpt-6.1-sol är anropbar via Responses (steg 3a) och ska inte användas här.
      ...(scenario==='incompatible-tools'?[{provider:'openai',model:'gpt-test-no-tools',ordning:0}]:[])];
    if(scenario==='reversed')routes.reverse();
    globalThis.fetch=async(url,init={})=>{
      const u=new URL(url),path=u.pathname.split('/').pop(),b=init.body?JSON.parse(init.body):{};
      if(u.origin!=='https://db.invalid') {
        calls.push(b.model);
        if(b.model==='mistral-test')return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2}});
        return Response.json({content:[{type:'text',text:'OK'}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:2}});
      }
      if(path==='agent_events') {audit.push(b);if(scenario==='expires-after-ranking')clock+=2;if(b.data.phase==='ranking'&&['key-rotated-after-ranking','key-microepoch-changed'].includes(scenario))rotated=true;
        return scenario==='audit-failed'||scenario==='attempt-audit-failed'&&b.data.phase==='attempt'?Response.json({message:'failed'},{status:503}):new Response(null,{status:201});}
      if(path==='zeus_secrets'&&u.searchParams.get('limit')==='1'){
        const provider=u.searchParams.get('kind').slice(3);
        return Response.json([{id:'synthetic-'+provider+(rotated&&provider==='mistral'&&scenario!=='key-microepoch-changed'?'-new':''),
          nyckel_satt_den:rotated&&provider==='mistral'&&scenario==='key-microepoch-changed'?'2026-11-09T11:00:00.123457Z':keyEpoch(provider)}]);
      }
      if(path==='zeus_modellanslutning_opgate')return Response.json({allowed:true});
      if(path==='zeus_modellanslutning_gate')return scenario==='candidate-gate-failed'&&b.p_provider==='anthropic'?Response.json({message:'unavailable'},{status:500}):Response.json({allowed:!(scenario==='unavailable'&&b.p_provider==='mistral'),status:scenario==='recovered-key-flag'?'available':undefined});
      if(path==='zeus_edge_read_secret_bunden'&&(scenario==='all-secret-reads-fail'||['missing-secret','bound-read-changed'].includes(scenario)&&b.p_kind==='mistral'))return Response.json({message:'missing'},{status:500});
      if(path==='zeus_modellanslutning_kandidat')return Response.json({allowed:true});
      if(path==='zeus_vaxel_log') {
        if(init.method==='POST') {reservations.push(b);if(scenario==='expires-after-reservation'&&b.status!=='hoppad')clock+=2;if(scenario==='key-rotated-after-reservation'&&b.status!=='hoppad')rotated=true;return Response.json([{id:'reservation'}]);}
        if(init.method==='PATCH'){patches.push(b);return new Response(null,{status:204});}
        const provider=u.searchParams.get('provider')?.slice(3),model=u.searchParams.get('model')?.slice(3);
        if(u.searchParams.get('status')==='eq.reserverad')return Response.json(scenario==='load'&&provider==='anthropic'?[{id:'busy'}]:[]);
        if(scenario==='history-failed')return Response.json({message:'read failed'},{status:500});
        if(scenario==='unacknowledged'&&provider==='mistral')return Response.json([{id:'failed-mistral',provider,model,workspace_id:'ws',klass:'skriva',
          status:'fel',tokens_out:0,kostnad_sek:0,godkand:null,created_at:new Date(Date.now()-1000).toISOString()}]);
        return Response.json([{id:`proof-${provider}`,provider,model,workspace_id:'ws',klass:scenario==='wrong-role'?'granska':'skriva',
          status:'klar',tokens_out:2,kostnad_sek:0.1,godkand:true,created_at:new Date(Date.now()-(scenario==='stale'?86400000:scenario.startsWith('expires-')?86400000-1:1000)).toISOString()}]);
      }
      const data={
        zeus_installningar:[{nyckel:'vaxel.connection_recovery.v1',varde:true}],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['anthropic','mistral','openai']}],
        zeus_klasser:[{aktiv:true,max_tokens_tak:1000}],zeus_routing:routes,zeus_model_locks:[],zeus_utredning:[],
        zeus_model_prices_idag:routes.map(r=>({...r,aktiv:true,tier:'standard',sek_per_mtok_in:scenario==='load'?10:r.provider==='anthropic'?20:1,sek_per_mtok_out:scenario==='load'?10:r.provider==='anthropic'?20:1})),
        zeus_providers:routes.map(r=>({id:r.provider})),zeus_secrets:routes.filter(r=>!(scenario==='missing-key-metadata'&&r.provider==='mistral')).map(r=>({id:'synthetic-'+r.provider,kind:r.provider,status:scenario==='recovered-key-flag'?'saldo_slut':'fungerar',senast_kontrollerad:new Date().toISOString(),nyckel_satt_den:keyEpoch(r.provider)})),zeus_edge_read_secret_bunden:'synthetic',
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const request={contract_version:2,workspace:'zeus',klass:'skriva',trace_id:'objective-test',prompt_version:'test',exekverare:'test',
      idempotency_key:'operation-step',request:{max_tokens:100,messages:[{role:'user',content:'OK'}],
        ...(scenario==='incompatible-tools'?{tools:[{name:'echo',description:'echo',input_schema:{type:'object',properties:{}}}]}:{})}};
    const response=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify(request)}));
    const body=await response.text();
    globalThis.Date=NativeDate;
    assert.ok(audit.length>=1);
    if(['history-failed','audit-failed','expires-after-ranking','expires-after-reservation','attempt-audit-failed','key-rotated-after-reservation','all-secret-reads-fail'].includes(scenario)) {
      assert.notEqual(response.status,200,body);assert.equal(calls.length,0);assert.equal(reservations.filter(x=>x.status!=='hoppad').length,['expires-after-reservation','key-rotated-after-reservation'].includes(scenario)?1:0);
      if(['expires-after-reservation','key-rotated-after-reservation'].includes(scenario))assert.ok(patches.some(p=>p.status==='fel'&&p.kostnad_sek===0&&p.fel==='availability_stopped_before_transport'));
      if(scenario==='all-secret-reads-fail'){assert.equal(audit.at(-1).data.phase,'blocked');assert.equal(audit.at(-1).data.selected,null);assert.ok(audit.at(-1).data.candidates.every(c=>!c.eligible&&c.reason==='key_read_unverified'));}
    } else {
      assert.equal(response.status,200,body);
      assert.deepEqual(calls,[['unavailable','unacknowledged','missing-secret','missing-key-metadata','key-epoch-unknown','old-key-receipt','key-rotated-after-ranking','key-microepoch-changed','bound-read-changed'].includes(scenario)?'claude-test':'mistral-test']);
      const d=audit.at(-1).data;assert.equal(d.phase,'attempt');assert.equal(d.selected.provider,['unavailable','unacknowledged','missing-secret','missing-key-metadata','key-epoch-unknown','old-key-receipt','key-rotated-after-ranking','key-microepoch-changed','bound-read-changed'].includes(scenario)?'anthropic':'mistral');
      assert.equal(d.candidates.length,routes.length);
      if(scenario==='incompatible-tools') assert.equal(d.candidates.find(x=>x.provider==='openai').outcome,'excluded');
      if(scenario==='unavailable')assert.equal(d.candidates.find(x=>x.provider==='mistral').reason,'connection_unavailable');
      // Tobias 2026-11-13: utan färskt kvitto får modellen arbeta som obekräftad; den som inte kvitterat får inget.
      if(['stale','wrong-role'].includes(scenario))assert.equal(d.selected.reason,'unverified_first_call');
      if(scenario==='unacknowledged'){const m=d.candidates.find(x=>x.provider==='mistral');assert.equal(m.reason,'unacknowledged_recent_failure');assert.equal(m.outcome,'excluded');}
    }
  });
}

// Kommandobryggans modellfördelning måste kunna läsa det Växeln skriver (Codex P1 på #785): ett enda oläsbart
// modellval får inte göra hela avsnittet okänt, och de nya skälen ska ha svensk text.
test('Kommandobryggan läser objective-routing-2', async()=>{
  const {readFileSync}=await import('node:fs');
  const {runInNewContext}=await import('node:vm');
  const {SELECTION_VERSION,UNVERIFIED_REASON,UNACKNOWLEDGED_REASON,PROVBANK_REASON}=await import('../supabase/functions/vaxel/selection.ts');
  const src=readFileSync(new URL('../sites-admin/v3/src/js/60d-modellfordelning.js',import.meta.url),'utf8');
  const ctx={};runInNewContext(src+'\n;globalThis.__mf={mfEvent,mfReason,MF_REASON};',ctx);
  const ev=(reason,eligible,outcome)=>({id:'e1',event_type:'modellval',created_at:'2026-11-13T07:00:00Z',task_id:null,
    data:{version:SELECTION_VERSION,klass:'kod',candidates:[{provider:'mistral',model:'m',eligible,reason,outcome}]}});
  assert.equal(ctx.__mf.mfEvent(ev(UNVERIFIED_REASON,true,'selected')),true);
  assert.equal(ctx.__mf.mfEvent(ev(UNACKNOWLEDGED_REASON,false,'excluded')),true);
  for(const r of [UNVERIFIED_REASON,UNACKNOWLEDGED_REASON,PROVBANK_REASON])assert.ok(ctx.__mf.MF_REASON[r],r);
  assert.match(ctx.__mf.mfReason({reason:UNACKNOWLEDGED_REASON}),/Vid det sparade urvalet.*senaste anropet hade misslyckats/);
});
