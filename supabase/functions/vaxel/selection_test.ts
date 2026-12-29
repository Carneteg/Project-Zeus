
import assert from 'node:assert/strict';
import type { Price, Route } from './core.ts';
import {assess,rank,evidence,CAPABILITY_MAX_AGE_MS, UNACKNOWLEDGED_HOLD_MS, PROVBANK_REASON, UNVERIFIED_REASON, UNACKNOWLEDGED_REASON, type Evidence, timestampMicros, ingenModellText, ingenModellSkal, DRIFT_TILLFALLIGA_FEL, INNEHALL_TAK, INNEHALL_TAK_REASON} from './selection.ts';
const now=new Date('2026-11-09T12:00:00Z');
const request={max_tokens:100,messages:[{role:'user',content:'test'}]};
const route=(provider: string,ordning=1)=>({provider,model:'model',ordning});
const price=(r: ReturnType<typeof route>)=>({...r,aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:1});
const receipt=(r: ReturnType<typeof route>)=>({...r,id:'proof',workspace_id:'ws',klass:'skriva',status:'klar',created_at:now.toISOString(),tokens_out:1,kostnad_sek:1,godkand:null});
const candidate=(r: ReturnType<typeof route>,patch: Partial<Evidence>={})=>({route:r,assessment:assess(r,price(r),{history:[receipt(r)],active:0,blocker:null,...patch},request,'ws','skriva',now)});
Deno.test('permuting providers and ordning cannot change winner; cost then load decide',()=>{
  const a=candidate(route('anthropic',1)),b=candidate(route('mistral',99));
  b.assessment.expected_cost_sek=b.assessment.expected_cost_sek!/2;
  assert.equal(rank([a,b],'task')[0],b);
  assert.equal(rank([b,a],'task')[0],b);
  a.route.ordning=0;b.route.ordning=100000;
  assert.equal(rank([a,b],'task')[0],b);
  a.assessment.expected_cost_sek=b.assessment.expected_cost_sek;a.assessment.active=1;
  assert.equal(rank([a,b],'task')[0],b);
});
Deno.test('equal score tie break is stable per operation and not always Claude',()=>{
  const a=candidate(route('anthropic')),b=candidate(route('mistral'));
  const winners=new Set();
  for(let i=0;i<100;i++) {
    const seed=`task-${i}`,one=rank([a,b],seed)[0];
    assert.equal(rank([b,a],seed)[0],one);winners.add(one.route.provider);
  }
  assert.equal(winners.size,2);
});
Deno.test('incompatible, unavailable, unknown evidence and malformed cost never win',()=>{
  for(const blocker of ['missing_tools','connection_unavailable','evidence_read_failed']) {
    const bad=candidate(route('anthropic'),{blocker});assert.equal(rank([bad],'task').length,0);
  }
  const r=route('mistral');
  for(const cost of [null,NaN,Infinity,-1,'','NaN']) {
    const a=assess(r,{...price(r),sek_per_mtok_in:cost},{history:[receipt(r)],active:0,blocker:null},request,'ws','skriva',now);
    assert.equal(a.eligible,false);
  }
});
Deno.test('a key or completion alone is not fresh role capability or approved quality',()=>{
  const r=route('anthropic');
  for(const patch of [{workspace_id:'other'},{klass:'granska'},{provider:'mistral'},{status:'reserverad'},
    {created_at:new Date(now.getTime()-CAPABILITY_MAX_AGE_MS).toISOString()},
    {created_at:new Date(now.getTime()+1).toISOString()},{kostnad_sek:null},{tokens_out:0}]) {
    // Inte verifierad förmåga: valbar bara som obekräftad, efter de verifierade (Tobias 2026-11-13).
    const a=candidate(r,{history:[{...receipt(r),...patch}]}).assessment;
    assert.equal(a.reason,UNVERIFIED_REASON);assert.equal(a.receipt_id,null);
  }
  const a=candidate(r).assessment;assert.equal(a.approved,0);assert.equal(a.acceptance_probability,0.5);
  const good=candidate(r,{history:[{...receipt(r),godkand:true}]}).assessment;
  assert.ok(good.expected_cost_sek!<a.expected_cost_sek!);
});
Deno.test('load read failure and truncation fail closed; no partial snapshot treated idle',async()=>{
  const r=route('mistral');
  for(const db of [async()=>{throw new Error('no')},async (path: string)=>path.includes('limit=1001')?Array(1001).fill({id:'x'}):[receipt(r)]]) {
    const e=await evidence(db,r,'ws','skriva');assert.equal(e.blocker,'evidence_read_failed');
  }
});

Deno.test('key epochs preserve microseconds and do not renew previous-key capability',()=>{
 const r=route('mistral'),old={...receipt(r),created_at:'2026-11-09T11:00:00.123456Z'};
 assert.ok(timestampMicros(old.created_at)!<timestampMicros('2026-11-09T11:00:00.123457+00:00')!);
 assert.equal(timestampMicros(old.created_at),timestampMicros('2026-11-09 12:00:00.123456+01'));
 const a=candidate(r,{history:[old],capability_not_before:'2026-11-09T11:00:00.123457Z'}).assessment;
 assert.equal(a.reason,UNVERIFIED_REASON);assert.equal(a.receipt_id,null);
 assert.equal(candidate(r,{history:[old],capability_not_before:old.created_at}).assessment.reason,'eligible');
});
Deno.test('293: provbank lock may run without a receipt; nothing else is relaxed',()=>{
  const r=route('mistral');
  const utan=assess(r,price(r),{history:[],active:0,blocker:null},request,'ws','koda-liten',now);
  assert.equal(utan.eligible,true);assert.equal(utan.reason,UNVERIFIED_REASON);
  const prov=assess(r,price(r),{history:[],active:0,blocker:null,provbank:true},request,'ws','koda-liten',now);
  assert.equal(prov.eligible,true);assert.equal(prov.reason,PROVBANK_REASON);assert.equal(prov.receipt_id,null);
  assert.equal(prov.acceptance_probability,0.5);
  // A blocker, a missing price or an unknown load still stops it.
  assert.equal(assess(r,price(r),{history:[],active:0,blocker:'active_key_missing',provbank:true},request,'ws','koda-liten',now).eligible,false);
  assert.equal(assess(r,undefined,{history:[],active:0,blocker:null,provbank:true},request,'ws','koda-liten',now).eligible,false);
  assert.equal(assess(r,price(r),{history:[],active:-1,blocker:null,provbank:true},request,'ws','koda-liten',now).eligible,false);
  // With a fresh receipt the ordinary reason is kept.
  const med=assess(r,price(r),{history:[{...receipt(r),klass:'koda-liten'}],active:0,blocker:null,provbank:true},request,'ws','koda-liten',now);
  assert.equal(med.reason,'eligible');
});

Deno.test('Tobias 2026-11-13: an unverified model may work after verified ones; one that failed without acknowledging gets none',()=>{
  const v=route('anthropic'),u=route('mistral');
  const verified=candidate(v);
  const unverified={route:u,assessment:assess(u,price(u),{history:[],active:0,blocker:null},request,'ws','skriva',now)};
  assert.equal(unverified.assessment.eligible,true);assert.equal(unverified.assessment.reason,UNVERIFIED_REASON);
  // Even when cheaper, an unverified model ranks after a verified one; alone it is chosen.
  unverified.assessment.expected_cost_sek=verified.assessment.expected_cost_sek!/10;
  assert.deepEqual(rank([unverified,verified],'t').map(x=>x.route.provider),['anthropic','mistral']);
  assert.equal(rank([unverified],'t')[0],unverified);
  // Latest call in the window failed with no completion after: excluded, visible as a disturbance.
  const fel={...receipt(u),id:'f',status:'fel',tokens_out:0,kostnad_sek:0};
  const stoppad=assess(u,price(u),{history:[fel],active:0,blocker:null},request,'ws','skriva',now);
  assert.equal(stoppad.eligible,false);assert.equal(stoppad.reason,UNACKNOWLEDGED_REASON);
  assert.equal(rank([{route:u,assessment:stoppad}],'t').length,0);
  // A later completed call acknowledges the work again.
  const efter={...receipt(u),id:'k',created_at:new Date(now.getTime()-1000).toISOString()};
  const aldreFel={...fel,created_at:new Date(now.getTime()-60000).toISOString()};
  assert.equal(assess(u,price(u),{history:[aldreFel,efter],active:0,blocker:null},request,'ws','skriva',now).reason,'eligible');
  // A failure older than the window, or before the current key, does not block.
  const gammal={...fel,created_at:new Date(now.getTime()-CAPABILITY_MAX_AGE_MS-1).toISOString()};
  assert.equal(assess(u,price(u),{history:[gammal],active:0,blocker:null},request,'ws','skriva',now).reason,UNVERIFIED_REASON);
  const nyNyckel=new Date(now.getTime()-1).toISOString(),felFore={...fel,created_at:new Date(now.getTime()-5000).toISOString()};
  assert.equal(assess(u,price(u),{history:[felFore],active:0,blocker:null,capability_not_before:nyNyckel},request,'ws','skriva',now).reason,UNVERIFIED_REASON);
  // Codex/Qodo/Gemini på #785: ett äldre kvitto släpper inte förbi ett nyare fel.
  const kvittoForst={...receipt(u),id:'k0',created_at:new Date(now.getTime()-60000).toISOString()};
  const felSen={...fel,created_at:new Date(now.getTime()-1000).toISOString()};
  assert.equal(assess(u,price(u),{history:[kvittoForst,felSen],active:0,blocker:null},request,'ws','skriva',now).reason,UNACKNOWLEDGED_REASON);
  // Ett anrop som aldrig nådde leverantören räknas inte som modellens fel.
  const osant={...fel,fel:'availability_stopped_before_transport'};
  assert.equal(assess(u,price(u),{history:[osant],active:0,blocker:null},request,'ws','skriva',now).reason,UNVERIFIED_REASON);
  assert.equal(assess(u,price(u),{history:[kvittoForst,{...osant,created_at:felSen.created_at}],active:0,blocker:null},request,'ws','skriva',now).reason,'eligible');
  // Provbänkens lås: ett fallerat prov är ett mätresultat och stoppar inte provet.
  assert.equal(assess(u,price(u),{history:[fel],active:0,blocker:null,provbank:true},request,'ws','skriva',now).reason,PROVBANK_REASON);
  // En obekräftad toppmodell går inte före en verifierad vanlig modell; toppen först inom samma nivå.
  const topp={...route('openai'),topp:true};
  const obekraftadTopp={route:topp,assessment:{...assess(topp,price(topp),{history:[],active:0,blocker:null},request,'ws','skriva',now),topp:true}};
  assert.deepEqual(rank([obekraftadTopp,verified],'t').map(x=>x.route.provider),['anthropic','openai']);
  const verifieradTopp={route:topp,assessment:{...candidate(topp).assessment,topp:true}};
  assert.deepEqual(rank([verified,verifieradTopp],'t').map(x=>x.route.provider),['openai','anthropic']);
  // Other gates still stop an unverified model.
  assert.equal(assess(u,price(u),{history:[],active:0,blocker:'connection_unavailable'},request,'ws','skriva',now).eligible,false);
  assert.equal(assess(u,undefined,{history:[],active:0,blocker:null},request,'ws','skriva',now).eligible,false);
});

Deno.test('2026-11-25 kvittering: unacknowledged failure decays after HOLD; klar after failure still acknowledges',()=>{
  const u=route('mistral');
  // Within HOLD: still blocked (Tobias 2026-11-13).
  const inom={...receipt(u),id:'f1',status:'fel',tokens_out:0,kostnad_sek:0,
    created_at:new Date(now.getTime()-UNACKNOWLEDGED_HOLD_MS+60_000).toISOString()};
  assert.equal(assess(u,price(u),{history:[inom],active:0,blocker:null},request,'ws','skriva',now).reason,UNACKNOWLEDGED_REASON);
  // Past HOLD but inside CAPABILITY window: decays → unverified (no receipt) or eligible (older receipt).
  const avklingat={...inom,id:'f2',created_at:new Date(now.getTime()-UNACKNOWLEDGED_HOLD_MS-60_000).toISOString()};
  assert.equal(assess(u,price(u),{history:[avklingat],active:0,blocker:null},request,'ws','skriva',now).reason,UNVERIFIED_REASON);
  assert.equal(assess(u,price(u),{history:[avklingat],active:0,blocker:null},request,'ws','skriva',now).eligible,true);
  const aldreKvitto={...receipt(u),id:'k1',created_at:new Date(now.getTime()-UNACKNOWLEDGED_HOLD_MS-120_000).toISOString()};
  assert.equal(assess(u,price(u),{history:[aldreKvitto,avklingat],active:0,blocker:null},request,'ws','skriva',now).reason,'eligible');
  // Klar after failure still acknowledges immediately (kontrollprov / lyckad retry).
  const felSen={...inom,id:'f3',created_at:new Date(now.getTime()-30_000).toISOString()};
  const klarEfter={...receipt(u),id:'k2',created_at:new Date(now.getTime()-1_000).toISOString()};
  assert.equal(assess(u,price(u),{history:[felSen,klarEfter],active:0,blocker:null},request,'ws','skriva',now).reason,'eligible');
  // HOLD must be shorter than CAPABILITY so decay can happen inside the capability window.
  assert.ok(UNACKNOWLEDGED_HOLD_MS<CAPABILITY_MAX_AGE_MS);
});

Deno.test('G0 2026-12-02: ett innehållsomdöme (styrflagga, underkänt format) spärrar inte modellen för andra uppdrag',()=>{
  const now=new Date('2026-12-02T18:00:00Z');
  const route={provider:'openai',model:'gpt-6-luna',ordning:1} as Route;
  const price={provider:'openai',model:'gpt-6-luna',aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:1} as Price;
  const req={messages:[{role:'user',content:'x'}],max_tokens:100};
  const rad=(fel:string,task:string)=>({id:'r1',provider:'openai',model:'gpt-6-luna',workspace_id:'ws',klass:'skriva',
    status:'fel',created_at:'2026-12-02T17:50:00Z',tokens_out:10,kostnad_sek:0.01,godkand:null,fel,task_id:task});
  for (const fel of ['governance_escalation: [GOVERNANCE_FLAG] Regel: x','gpt-6-luna: ogiltigt strukturerat svar: inget JSON-block',
    'claude-fable-5-2: modellen avböjde (stop_reason refusal)']) {
    const annat=assess(route,price,{history:[rad(fel,'t1')],active:0,blocker:null,task_id:'t2'},req,'ws','skriva',now);
    assert.equal(annat.eligible,true,fel);
    const samma=assess(route,price,{history:[rad(fel,'t1')],active:0,blocker:null,task_id:'t1'},req,'ws','skriva',now);
    assert.equal(samma.reason,UNACKNOWLEDGED_REASON,fel);
  }
  // 2026-12-25: en granskning låst till en familj får svara igen efter sin flagga. Inget annat släpps igenom.
  const flagga='governance_escalation: [GOVERNANCE_FLAG] Regel: x';
  const igen=(fel:string,klass:string,enfamilj:boolean)=>assess(route,price,{history:[{...rad(fel,'t1'),klass}],active:0,
    blocker:null,task_id:'t1',enfamilj},req,'ws',klass,now).reason;
  assert.equal(igen(flagga,'granska',true),UNVERIFIED_REASON);
  assert.equal(igen(flagga,'granska',false),UNACKNOWLEDGED_REASON);
  assert.equal(igen(flagga,'koda-liten',true),UNACKNOWLEDGED_REASON);
  assert.equal(igen('gpt-6-luna: ogiltigt strukturerat svar: x','granska',true),UNACKNOWLEDGED_REASON);
  assert.equal(igen('gpt-6-luna: HTTP 500','granska',true),UNACKNOWLEDGED_REASON);
  // Ett driftfel spärrar som förut, också i andra uppdrag.
  const drift=assess(route,price,{history:[rad('gpt-6-luna: HTTP 500','t1')],active:0,blocker:null,task_id:'t2'},req,'ws','skriva',now);
  assert.equal(drift.reason,UNACKNOWLEDGED_REASON);
});

Deno.test('G0 2026-12-02: 409 ingen_modell anger varje kandidats skäl',()=>{
  const t=ingenModellText([{provider:'anthropic',model:'claude-sonnet-5-5',reason:'connection_unavailable'},
                           {provider:'mistral',model:'mistral-small-2603',reason:'output_config stöds inte i OpenAI-formatet'}]);
  assert.ok(t.startsWith('ingen kandidat har förmåga, tillgänglighet och kostnad ('));
  assert.ok(t.includes('anthropic/claude-sonnet-5-5: anslutning_ej_tillganglig'));
  assert.ok(!t.includes('kvitterat'));
});

Deno.test('Granskning 399: 409-texten matchar inte driftens exekverare.tillfalliga_fel (042 gav annars omförsök)',()=>{
  // Värdet i zeus_installningar i drift 2026-12-03, ordagrant (Postgres ~*, \m/\M = ordgräns).
  const drift='timeout|timed out|overloaded|rate.?limit|\\m429\\M|\\m50[0234]\\M|\\m529\\M|connection|temporar|tillfällig|econnreset|remotedisconnected|server disconnected|slutade svara';
  const pg=new RegExp(drift.replaceAll('\\m','\\b').replaceAll('\\M','\\b'),'i');
  assert.equal(pg.source,DRIFT_TILLFALLIGA_FEL.source);
  // Före rättningen matchade skälet: connection_unavailable.
  assert.ok(pg.test('växeln HTTP 409 ingen_modell: x (anthropic/claude-sonnet-5-5: connection_unavailable)'));
  const skal=['connection_unavailable',UNACKNOWLEDGED_REASON,UNVERIFIED_REASON,PROVBANK_REASON,INNEHALL_TAK_REASON,
    'evidence_read_failed','active_key_missing','key_epoch_unknown','policy_lock_excludes_candidate',
    'class_constraint_excludes_candidate','utanför las_familjer','active_price_missing','load_unknown','cost_unknown',
    'output_config stöds inte i OpenAI-formatet','leverantören är avstängd','modellen saknar aktivt pris',
    'anthropic saknar krediter; prövas igen efter 60 min eller vid Kontrollera igen','governance_flag',
    'ogiltigt_strukturerat_svar','',
    // Fri text som matchar ersätts.
    'leverantören är tillfälligt otillgänglig','HTTP 503 timeout'];
  const t=ingenModellText(skal.map((reason,i)=>({provider:'anthropic',model:`claude-${i}`,reason})));
  assert.ok(!pg.test('växeln HTTP 409 ingen_modell: '+t),t);
  assert.ok(t.includes('claude-0: anslutning_ej_tillganglig') && t.includes('claude-1: tillfalligt_spärrad'),t);
  assert.equal(ingenModellSkal('HTTP 503 timeout'),'skäl_utelämnat');
  assert.equal(ingenModellSkal('evidence_read_failed'),'evidence_read_failed');
  // Ett modellnamn som matchar ger texten utan lista.
  assert.ok(!pg.test(ingenModellText([{provider:'x',model:'temporary-1',reason:'cost_unknown'}])));
});

Deno.test('Granskning 399: tre innehållsomdömen på 24 timmar spärrar modellen i klassen tills de klingat av',()=>{
  const now=new Date('2026-12-03T12:00:00Z');
  const route={provider:'openai',model:'gpt-6-luna',ordning:1} as Route;
  const price={provider:'openai',model:'gpt-6-luna',aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:1} as Price;
  const req={messages:[{role:'user',content:'x'}],max_tokens:100};
  const omdome=(n:number,timmar:number,fel='governance_escalation: [GOVERNANCE_FLAG] Regel: x',klass='skriva')=>({id:'o'+n,
    provider:'openai',model:'gpt-6-luna',workspace_id:'ws',klass,status:'fel',
    created_at:new Date(now.getTime()-timmar*3600_000).toISOString(),tokens_out:10,kostnad_sek:0.01,godkand:null,fel,task_id:'t'+n});
  const kvitto={id:'k',provider:'openai',model:'gpt-6-luna',workspace_id:'ws',klass:'skriva',status:'klar',
    created_at:new Date(now.getTime()-60_000).toISOString(),tokens_out:10,kostnad_sek:0.01,godkand:null,fel:null,task_id:'k'};
  const bed=(history: unknown[],extra: Partial<Evidence>={})=>assess(route,price,{history:history as Evidence['history'],active:0,
    blocker:null,task_id:'nytt',...extra},req,'ws','skriva',now);
  assert.equal(INNEHALL_TAK,3);
  // Två omdömen (flagga och format) i andra uppdrag: valbar, också med ett nyare kvitto.
  assert.equal(bed([kvitto,omdome(1,2),omdome(2,5,'gpt-6-luna: ogiltigt strukturerat svar: inget JSON-block')]).eligible,true);
  // Tre inom 24 timmar, blandat flagga och format, oavsett uppdrag och nyare kvitto: spärrad.
  const tre=[kvitto,omdome(1,2),omdome(2,5,'gpt-6-luna: ogiltigt strukturerat svar: inget JSON-block'),omdome(3,23)];
  const a=bed(tre);
  assert.equal(a.eligible,false); assert.equal(a.reason,INNEHALL_TAK_REASON);
  // Det äldsta klingar av ur fönstret: åter valbar.
  assert.equal(bed([kvitto,omdome(1,2),omdome(2,5),omdome(3,24.01)]).eligible,true);
  // Driftfel räknas inte; provbänken undantas.
  assert.equal(bed([kvitto,omdome(1,2,'gpt-6-luna: HTTP 500'),omdome(2,3,'gpt-6-luna: HTTP 500'),omdome(3,4,'gpt-6-luna: HTTP 500')]).reason,'eligible');
  assert.equal(bed(tre,{provbank:true}).eligible,true);
  // Deltagranskningen av 1114a393: en låst väg (byggorder, utredning, lås) spärras aldrig av taket.
  assert.equal(bed(tre,{last:true}).eligible,true);
  // Taket gäller klassen: omdömen i en annan klass räknas inte (evidence läser per klass; assess filtrerar också).
  assert.equal(bed([kvitto,omdome(1,2,undefined,'granska'),omdome(2,3,undefined,'granska'),omdome(3,4,undefined,'granska')]).eligible,true);
});

Deno.test('G0 2026-12-02 (356): efter en styrflagga i planeringen går nästa anrop i samma uppdrag till en annan familj',()=>{
  const now=new Date('2026-12-02T18:00:00Z');
  const req={messages:[{role:'user',content:'planera'}],max_tokens:100};
  const pris=(r: Route)=>({provider:r.provider,model:r.model,aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:1} as Price);
  const luna={provider:'openai',model:'gpt-6-luna',ordning:1} as Route;
  const mistral={provider:'mistral',model:'mistral-medium',ordning:2} as Route;
  const flagga={id:'f1',provider:'openai',model:'gpt-6-luna',workspace_id:'ws',klass:'skriva',status:'fel',
    created_at:'2026-12-02T17:59:00Z',tokens_out:40,kostnad_sek:0.02,godkand:null,task_id:'plan-1',
    fel:'governance_escalation: [GOVERNANCE_FLAG] Regel: projektisolering krävs'};
  const kandidater=(task: string)=>[luna,mistral].map(r=>({route:r,assessment:assess(r,pris(r),
    {history:r.provider==='openai'?[flagga]:[],active:0,blocker:null,task_id:task},req,'ws','skriva',now)}));
  // I samma uppdrag är Luna utesluten efter sin flagga; i ett annat uppdrag är båda valbara.
  const samma=rank(kandidater('plan-1'),'plan-1:2');
  assert.deepEqual(samma.map(x=>x.route.provider),['mistral']);
  const annat=rank(kandidater('plan-2'),'plan-2:1');
  assert.deepEqual(annat.map(x=>x.route.provider).sort(),['mistral','openai']);
});

Deno.test('Deltagranskning 1114a393: taket gäller bara textklasser och aldrig en låst väg',()=>{
  const now=new Date('2026-12-03T12:00:00Z');
  const route={provider:'openai',model:'gpt-6-luna',ordning:1} as Route;
  const price={provider:'openai',model:'gpt-6-luna',aktiv:true,sek_per_mtok_in:1,sek_per_mtok_out:1} as Price;
  const req={messages:[{role:'user',content:'x'}],max_tokens:100};
  const rader=(klass:string)=>[1,2,3].map(n=>({id:'o'+n,provider:'openai',model:'gpt-6-luna',workspace_id:'ws',klass,
    status:'fel',created_at:new Date(now.getTime()-n*3600_000).toISOString(),tokens_out:10,kostnad_sek:0.01,godkand:null,
    fel:n===2?'gpt-6-luna: ogiltigt strukturerat svar: inget JSON-block':'governance_escalation: [GOVERNANCE_FLAG] Regel: x',
    task_id:'t'+n}));
  const bed=(klass:string,last=false)=>assess(route,price,{history:rader(klass),active:0,blocker:null,task_id:'nytt',last},
    req,'ws',klass,now);
  // Låst väg med tre omdömen: fortfarande vald.
  assert.equal(bed('skriva',true).eligible,true);
  // koda-liten (och övriga i STYRFLAGGA_ESKALERAR) med tre omdömen: fortfarande vald.
  for (const klass of ['koda-liten','koda-stor','granska']) assert.equal(bed(klass).eligible,true,klass);
  // skriva med tre omdömen: spärrad.
  const s=bed('skriva');
  assert.equal(s.eligible,false); assert.equal(s.reason,INNEHALL_TAK_REASON);
});
