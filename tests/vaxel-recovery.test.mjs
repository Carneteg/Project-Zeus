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
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {RECOVERY_SETTING, providerResetAt, recoveryReason, probeRequest, probeCapabilityOK, probeForm, probeStopp, PROBE_MAX_TOKENS} from '../supabase/functions/vaxel/recovery.ts';
let handler;
globalThis.Deno={env:{get:k=>({SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-only'})[k]},serve:h=>handler=paymentFixtureHandler(h)};
await import('../supabase/functions/vaxel/index.ts');
const id='00000000-0000-4000-8000-000000000001';
const claim={probe_id:id,connection_id:id,workspace:'zeus',workspace_id:'ws',provider:'anthropic',model:'test-model',klass:'skriva',capability:'text',idempotency_key:`connection-probe:${id}`};
test('provider time is evidence without double margin; missing/invalid stays unknown',()=>{
  const now=Date.parse('2026-11-08T10:00:00Z');
  assert.equal(providerResetAt(new Headers({'Retry-After':'60'}),now),'2026-11-08T10:01:00.000Z');
  assert.equal(providerResetAt(new Headers(),now),null);
  assert.equal(providerResetAt(new Headers({'Retry-After':'tomorrow'}),now),null);
  assert.equal(providerResetAt(new Headers({'Retry-After':'-1'}),now),null);
  assert.equal(recoveryReason(429,{error:{code:'insufficient_quota'}}),'credits');
  assert.equal(recoveryReason(429,{}),'quota');
});
test('synthetic relevant capability must return exact nonce and correct tool',()=>{
  const c={...claim,capability:'tools'},r=probeRequest(c);
  assert.equal(PROBE_MAX_TOKENS,1000);assert.equal(r.request.max_tokens,1000);assert.equal(probeRequest(claim).request.max_tokens,1000);assert.equal(r.task_id,undefined);
  assert.ok(probeCapabilityOK(c,[{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]));
  // Inget tvingat verktyg: Opus 5.5, Sonnet 5.5 och Fable 5.1/5.2 avvisar tool_choice tool/any med 400.
  assert.deepEqual(r.request.tool_choice,{type:'auto',disable_parallel_tool_use:true});
  assert.ok(r.request.messages[0].content.includes('recovery_echo'));
  // Tankeblock före svaret räknas inte; två verktygsanrop gör det.
  assert.ok(probeCapabilityOK(c,[{type:'thinking',thinking:''},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]));
  assert.ok(probeCapabilityOK(c,[{type:'redacted_thinking',data:'x'},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]));
  // Responses store:false: opaque reasoning-item före tool_use (sol/astra/terra).
  assert.ok(probeCapabilityOK(c,[{type:'openai_responses_item',item:{type:'reasoning',encrypted_content:'x'}},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]));
  assert.equal(probeCapabilityOK(c,[{type:'tool_use',name:'recovery_echo',input:{nonce:id}},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]),false);
  assert.equal(probeCapabilityOK(c,[{type:'thinking',thinking:''}]),false);
  assert.ok(probeCapabilityOK(claim,[{type:'thinking',thinking:''},{type:'text',text:`RECOVERY_OK:${id}`}]));
  for(const body of [[{type:'text',text:'OK'}],[{type:'tool_use',name:'other',input:{nonce:id}}],[{type:'tool_use',name:'recovery_echo',input:{nonce:id,extra:true}}]]) assert.equal(probeCapabilityOK(c,body),false);
  // Kimi K3: text bredvid exakt ett korrekt verktygsanrop godkänns; text ensam, fel anrop, två anrop eller okänd blocktyp underkänns.
  assert.ok(probeCapabilityOK(c,[{type:'text',text:'Jag anropar verktyget.'},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}]));
  assert.ok(probeCapabilityOK(c,[{type:'thinking',thinking:''},{type:'text',text:'x'},{type:'tool_use',name:'recovery_echo',input:{nonce:id}},{type:'text',text:'klart'}]));
  for(const body of [[{type:'text',text:'x'},{type:'tool_use',name:'other',input:{nonce:id}}],[{type:'text',text:'x'},{type:'tool_use',name:'recovery_echo',input:{nonce:'fel'}}],
    [{type:'text',text:'x'},{type:'tool_use',name:'recovery_echo',input:{nonce:id}},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}],
    [{type:'image',source:{}},{type:'tool_use',name:'recovery_echo',input:{nonce:id}}],[{type:'text',text:`{"nonce":"${id}"}`}]]) assert.equal(probeCapabilityOK(c,body),false);
  // Textprovet är oförändrat: extra text bredvid RECOVERY_OK underkänns.
  assert.equal(probeCapabilityOK(claim,[{type:'text',text:'Här:'},{type:'text',text:`RECOVERY_OK:${id}`}]),false);
  // Formen i loggen bär bara blocktyper och verktygsnamn, aldrig innehåll.
  const form=probeForm([{type:'thinking',thinking:'hemligt'},{type:'text',text:'hemligt'},{type:'tool_use',name:'recovery_echo',input:{nonce:'hemligt'}},{type:'tool_use',name:'hemligt namn',input:{}}]);
  assert.equal(form,'thinking+text+tool_use(recovery_echo)+tool_use(annat)');assert.ok(!form.includes('hemligt'));
  assert.equal(probeForm([{type:'secretprompttext'},{type:'text',text:'x'},null]),'annat+text+annat');
  assert.equal(probeForm(null),'ingen-lista');assert.equal(probeForm([]),'tomt');
  assert.equal(probeStopp('tool_use'),'tool_use');assert.equal(probeStopp('hemlig prompttext'),'annat');assert.equal(probeStopp(null),'inget');
});
for (const scenario of ['quota-fallback','credit-fallback','fallback-unverified','locked-quota-fallback','locked-already-unavailable','locked-uncertain','other-operation-uncertain','standalone-uncertain','gate-unavailable','gate-read-failed','pause-before-reserve','pause-before-transport',
  'transport-unknown','server-uncertain','refusal-with-usage','probe-success','probe-thinking-success','probe-bad-request','probe-wrong-output','probe-consume-replay','probe-wrong-id','probe-refusal','probe-operation-blocked','probe-operation-uncertain','probe-disabled','probe-route-removed','probe-route-removed-late','probe-reservation-refused','probe-low-cap','probe-class-inactive','probe-planering-avbojer','report-failed']) {
  test(`actual Edge recovery: ${scenario}`,async()=>{
    const probe=scenario.startsWith('probe'),locked=scenario.startsWith('locked');let providerCalls=0,gates=0,consumes=0;const rows=[],reports=[],completed=[],sent=[],transfers=[],aborted=[];
    globalThis.fetch=async(url,init={})=>{
      const selection=selectionFixture(url,init);if(selection)return selection;
      const u=new URL(url),path=u.pathname.split('/').pop(),b=init.body?JSON.parse(init.body):{};
      if(u.origin!=='https://db.invalid'){
        providerCalls++;sent.push(b);
        if(scenario==='transport-unknown')throw new Error('sensitive-transport-value');
        if(scenario==='server-uncertain')return Response.json({error:{type:'overloaded'}},{status:503});
        if(scenario==='refusal-with-usage')return Response.json({error:{type:'rate_limit'},usage:{input_tokens:10,output_tokens:3}},{status:429});
        if(scenario==='probe-bad-request')return Response.json({type:'error',error:{type:'invalid_request_error',message:'tool_choice: type "tool" and "any" are not supported for this model.'}},{status:400});
        if((['quota-fallback','credit-fallback','fallback-unverified','locked-quota-fallback','report-failed'].includes(scenario)&&providerCalls===1)||scenario==='probe-refusal')return Response.json({error:{type:'rate_limit'}},{status:scenario==='credit-fallback'?402:429,headers:{'Retry-After':'120'}});
        const text=scenario==='probe-wrong-output'?'Not the nonce':probe?`RECOVERY_OK:${id}`:'OK';
        if(scenario==='probe-planering-avbojer')return Response.json({content:[],stop_reason:'refusal',usage:{input_tokens:10,output_tokens:3}});
        if(b.model==='second-model')return Response.json({choices:[{message:{content:text},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:3}});
        return Response.json({content:[...(scenario==='probe-thinking-success'?[{type:'thinking',thinking:''}]:[]),{type:'text',text}],stop_reason:'end_turn',usage:{input_tokens:10,output_tokens:3}});
      }
      if(path==='zeus_modellanslutning_prov_las')return Response.json({...claim,...(scenario==='probe-planering-avbojer'?{model:'claude-fable-5-2'}:{}),probe_id:scenario==='probe-wrong-id'?'wrong':id});
      if(path==='zeus_modellanslutning_kandidat')return Response.json({allowed:scenario!=='fallback-unverified'});
      if(path==='zeus_modellanslutning_opgate')return Response.json({allowed:!['locked-uncertain','standalone-uncertain','probe-operation-blocked','probe-operation-uncertain'].includes(scenario)});
      if(path==='zeus_modellanslutning_avbryt'){aborted.push(b);return Response.json({unsent:scenario!=='probe-operation-uncertain'});}
      if(path==='zeus_modellanslutning_reserv'){transfers.push(b);return Response.json({provider:'mistral',model:'second-model',ordning:2,head_sha:'same-head'});}
      if(path==='zeus_modellanslutning_gate'){
        gates++;
        if(['locked-already-unavailable','locked-uncertain','other-operation-uncertain','standalone-uncertain'].includes(scenario)&&b.p_provider==='anthropic')return Response.json({allowed:false,status:scenario==='locked-already-unavailable'?'unavailable':'reconcile',last_anrop_id:id});
        if(scenario==='gate-read-failed')return Response.json({message:'missing'},{status:500});
        return Response.json({allowed:!(scenario==='gate-unavailable'||scenario==='pause-before-reserve'&&gates>=3||['pause-before-transport','probe-route-removed-late'].includes(scenario)&&gates>=4)});
      }
      if(path==='zeus_modellanslutning_prov_starta'){consumes++;return Response.json({accepted:scenario!=='probe-consume-replay'});}
      if(path==='zeus_modellanslutning_rapport'){
        reports.push(b);if(scenario==='report-failed')return Response.json({message:'unavailable'},{status:503});
        return Response.json({id});
      }
      if(path==='zeus_modellanslutning_slutfor'){completed.push(b);return Response.json({available:b.p_capability_ok});}
      if(path==='zeus_vaxel_log'){
        if(init.method==='POST'&&scenario==='probe-reservation-refused')return Response.json({message:'zeus_spärr: budget_spärr: arbetsytans budget räcker inte'},{status:400});
        if(init.method==='POST'){const row={...b,id:`log-${rows.length}`,status:b.status??'reserverad'};rows.push(row);return Response.json([row]);}
        if(init.method==='PATCH'){Object.assign(rows.find(x=>'eq.'+x.id===u.searchParams.get('id')),b);return new Response(null,{status:204});}
      }
      const data={zeus_installningar:[{nyckel:RECOVERY_SETTING,varde:scenario!=='probe-disabled'}],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:['anthropic','mistral']}],
        zeus_klasser:[{max_tokens_tak:scenario==='probe-low-cap'?96:1000,aktiv:scenario!=='probe-class-inactive'}],zeus_model_locks:[],zeus_secrets:SYNTHETIC_ROUTING_KEYS,
        zeus_byggorder:locked?[{status:'byggs',bygg_leverantor:'anthropic',bygg_modell:'test-model'}]:[],zeus_utredning:[],
        zeus_routing:scenario==='probe-route-removed'?[]:[{ordning:1,provider:'anthropic',model:'test-model'},{ordning:2,provider:'mistral',model:'second-model'}],
        zeus_model_prices_idag:[{provider:'anthropic',model:'claude-fable-5-2',tier:'topp',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30},{provider:'anthropic',model:'test-model',tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30},{provider:'mistral',model:'second-model',tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30}],
        zeus_providers:[{id:'anthropic'},{id:'mistral'}],zeus_edge_read_secret_bunden:'synthetic'};
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const request={contract_version:2,workspace:'zeus',klass:locked?'koda-liten':'skriva',...(locked?{task_id:id}:{}),trace_id:'recovery-test',prompt_version:'test',exekverare:'test',idempotency_key:'same-task-step',request:{max_tokens:100,messages:[{role:'user',content:'original work state and findings'}]},...(probe?{recovery_probe_id:id}:{})};
    const loggat=[],origLog=console.log;console.log=(...a)=>loggat.push(a.join(' '));
    let res;try{res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify(request)}));}finally{console.log=origLog;}
    const body=await res.text();assert.ok(!body.includes('sensitive-transport-value'));
    if(scenario==='other-operation-uncertain'){
      assert.equal(res.status,200,body);assert.equal(providerCalls,1);assert.equal(sent[0].model,'second-model');assert.equal(transfers.length,0);
    } else if(['probe-operation-blocked','probe-operation-uncertain','probe-disabled','probe-route-removed','probe-route-removed-late'].includes(scenario)){
      assert.equal(res.status,409,body);assert.equal(providerCalls,0);assert.equal(consumes,0);assert.equal(aborted.length,1);
      if(scenario==='probe-route-removed-late')assert.equal(rows[0].kostnad_sek,0);
    } else if(scenario==='probe-low-cap'){
      // Klasstak 96 (tillåtet i 038): provet skickas med klassens tak i stället för att nekas och lämnas claimed.
      assert.equal(res.status,200,body);assert.equal(providerCalls,1);assert.equal(consumes,1);assert.equal(aborted.length,0);
      assert.equal(sent[0].max_tokens,96);assert.equal(completed.length,1);
    } else if(scenario==='probe-class-inactive'){
      // Avstängd klass före transport: provet avbryts som oskickat exakt en gång.
      assert.equal(res.status,400,body);assert.equal(providerCalls,0);assert.equal(consumes,0);
      assert.equal(aborted.length,1);assert.equal(aborted[0].p_reason,'class_inactive_before_transport');
    } else if(scenario==='probe-reservation-refused'){
      // Reservationen nekas före leverantören: provet avbryts som oskickat, exakt en gång, och inget anrop görs.
      assert.notEqual(res.status,200,body);assert.equal(providerCalls,0);assert.equal(consumes,0);assert.equal(rows.length,0);
      assert.equal(aborted.length,1);assert.equal(aborted[0].p_reason,'reservation_refused_before_transport');assert.equal(completed.length,0);
    } else if(scenario==='locked-quota-fallback'||scenario==='locked-already-unavailable'){
      assert.equal(res.status,200,body);assert.equal(providerCalls,scenario==='locked-quota-fallback'?2:1);assert.equal(transfers.length,1);
      assert.equal(transfers[0].p_task,id);assert.equal(transfers[0].p_klass,'koda-liten');assert.equal(rows.at(-1).task_id,id);
      assert.ok(sent.at(-1).messages.some(m=>m.content==='original work state and findings'));assert.equal(rows.at(-1).idempotency_key,'same-task-step');
    } else if(['quota-fallback','credit-fallback'].includes(scenario)){
      assert.equal(res.status,200,body);assert.equal(providerCalls,2);assert.equal(reports[0].p_reason,scenario==='credit-fallback'?'credits':'quota');
      assert.equal(rows[0].status,'fel');assert.equal(rows[1].status,'klar');assert.equal(rows[0].idempotency_key,rows[1].idempotency_key);
      assert.deepEqual(sent[0].messages,sent[1].messages.filter(m=>m.role!=='system'));
    } else if(scenario==='fallback-unverified'){
      assert.equal(providerCalls,1);assert.notEqual(res.status,200);assert.ok(body.includes('verifierad behörighet'));
    } else if(['transport-unknown','server-uncertain','refusal-with-usage','report-failed'].includes(scenario)){
      assert.equal(providerCalls,1);assert.notEqual(res.status,200);assert.equal(rows[0].status,scenario==='report-failed'?'fel':'reserverad');
      if(scenario!=='report-failed')assert.ok(rows[0].kostnad_sek>0);
      assert.equal(aborted.length,0); // uncertain provider/accounting outcomes remain locked
    } else if(['probe-success','probe-thinking-success','probe-wrong-output'].includes(scenario)){
      assert.equal(res.status,200,body);assert.equal(providerCalls,1);assert.equal(consumes,1);
      assert.equal(completed.length,1);assert.equal(completed[0].p_capability_ok,scenario!=='probe-wrong-output');assert.ok(!JSON.stringify(sent).includes('original work state'));
      // Underkänt prov loggar bara formen (blocktyper), aldrig svarets text; godkänt prov loggar inget.
      const formrader=loggat.filter(x=>x.includes('kontrollprov'));
      if(scenario==='probe-wrong-output'){assert.equal(formrader.length,1);assert.equal(JSON.parse(formrader[0]).form,'text');assert.equal(JSON.parse(formrader[0]).stop_reason,'end_turn');assert.ok(!formrader[0].includes('Not the nonce'));}
      else assert.equal(formrader.length,0);
    } else if(scenario==='probe-planering-avbojer'){
      // Planeringsmodellen avböjer kontrollprovet: provet avslutas en gång som underkänt och ingen reserv anropas.
      assert.equal(providerCalls,1,body);assert.equal(sent[0].model,'claude-fable-5-2');
      assert.equal(completed.length,1);assert.equal(completed[0].p_capability_ok,false);assert.equal(aborted.length,0);
    } else if(scenario==='probe-refusal'||scenario==='probe-bad-request'){
      // Varje avvisat prov avslutas exakt en gång med bokfört fel (0 kr), även ett oklassat 400; ingen annan väg prövas.
      assert.equal(providerCalls,1);assert.equal(completed.length,1);assert.equal(completed[0].p_capability_ok,false);assert.notEqual(res.status,200);
      assert.equal(rows[0].status,'fel');assert.equal(rows[0].kostnad_sek,0);assert.equal(aborted.length,0);
    } else {
      assert.equal(providerCalls,0);assert.notEqual(res.status,200);
      if(scenario==='pause-before-transport')assert.equal(rows[0].kostnad_sek,0);
    }
  });
}
