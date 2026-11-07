// Cockpitens kartor, räknare och "Följ arbetet" använder samma uppdragsbild.
// Ren projektion: en leverantör är inte en agent, en molnkörning är inte ett extra uppdrag,
// och avslutad körning är aldrig i sig en verifierad leverans. Inga skrivningar eller modellanrop.
const CK_ARB_MAX=200,CK_ARB_EVENT_MAX=1000,CK_ARB_RECENT_MAX=30,CK_ARB_SIGNAL_MS=600000;
const CK_ARB_KOR=new Set(['claimed','running','startad']);
const CK_ARB_SLUT=new Set(['completed','done_test','failed','aborted','cancelled','klar','misslyckad','avbruten']);
const CK_ARB_KO=new Set(['pending','queued','begard','reserverad','planerad']);
const CK_ARB_EGEN_SIGNAL=new Set(['task_started','agent_decision','agent_result','agent_no_action','agent_bad_arguments','agent_verification_failed','agent_completed']);
// agent_completed avslutar agentens delsteg. Worker kan därefter leverera bygget och
// köra oberoende granskning innan själva uppdraget får sin slutstatus.
const CK_ARB_SLUT_EVENT=new Set(['agent_aborted','task_finished','task_failed','worker_stopped']);
const ckArbText=(v,max=140)=>String(v??'').trim().split(/\r?\n/)[0].slice(0,max);
const ckArbTitel=t=>ckArbText(String(t?.goal||'').replace(/^(\[[^\]]+\]\s*)+/,''))||'Uppdrag utan beskrivning';
const ckArbTid=t=>{const n=typeof t==='number'?t:Date.parse(t);return Number.isFinite(n)?n:null;};
const ckArbIso=t=>{const n=ckArbTid(t);return n===null?null:new Date(n).toISOString();};
// Samma observerade-anrop-filter i arbetsbilden och projektens modelluppgift.
// En reservation/överhoppning bevisar inte att modellen anropats. Ett fel behöver
// mätt latency eller tokens; en framtida eller ogiltig tidsstämpel godtas aldrig.
function ckArbObserveratAnrop(l,now=Date.now()){
 if(!l)return false;
 const invoked=l.status==='klar'||(l.status==='fel'&&(Number(l.latency_ms)>0||Number(l.tokens_in)>0||Number(l.tokens_out)>0));
 const at=ckArbTid(l.updated_at||l.created_at);
 return invoked&&at!==null&&at<=now;
}
const ckArbId=v=>typeof v==='string'&&v.length>0?v:null;
const ckArbUuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const ckArbTaskRow=t=>!!t&&ckArbUuid(t.id)&&typeof t.status==='string'&&typeof t.created_at==='string'
 &&['goal','completed_at','claimed_by','board_project_id','projekt_id','source','projekt_typ'].every(k=>t[k]==null||typeof t[k]==='string');
const ckArbEventRow=e=>!!e&&(typeof e.id==='string'||Number.isInteger(e.id))&&ckArbUuid(e.task_id)
 &&typeof e.event_type==='string'&&typeof e.created_at==='string'&&!!e.data&&typeof e.data==='object'&&!Array.isArray(e.data);
const ckArbOrderRow=o=>!!o&&ckArbUuid(o.id)&&(o.task_id==null||ckArbUuid(o.task_id))&&(o.plan_id==null||ckArbUuid(o.plan_id))
 &&(o.project_id==null||ckArbUuid(o.project_id))&&typeof o.status==='string'&&Number.isInteger(o.del_nr)&&Number.isInteger(o.forsok)
 &&(o.titel==null||typeof o.titel==='string')&&typeof o.uppdaterad_at==='string';

// Samma uttryckliga kolumner som Arbetsrum (54a), plus claimed_by från jobbstatus (36).
// Aktiva/köade uppdrag läses separat så att en ström av avslutade jobb inte gömmer dem.
// extraIds kommer från körningsvyn: en avslutad uppdragsrad får då slå ut en gammal molnkörning.
async function ckLasArbetsunderlag(extraIds=[]){
 const ut={uppdrag:[],handelser:[],order:[],fel:[],partiell:false,lastAt:Date.now(),taskSourceAvailable:false,eventSourceAvailable:false,orderSourceAvailable:false};
 const ids=[...new Set((extraIds||[]).filter(ckArbUuid))];
 const columns='id,goal,status,cost_sek,result,error,created_at,completed_at,claimed_by,board_project_id,projekt_id,source,projekt_typ';
 const las=async(namn,q,valid,max)=>{try{const {data,error}=await q;if(error||!Array.isArray(data)||!data.every(valid))throw new Error();if(data.length>=max)ut.partiell=true;return data;}catch{ut.fel.push(namn);return null;}};
 if(ids.length>CK_ARB_MAX)ut.partiell=true;
 const [aktuella,kopplade,senaste,order]=await Promise.all([
  las('agent_tasks (aktuella)',sb.from('agent_tasks').select(columns).in('status',['pending','queued','claimed','running','waiting_approval']).order('created_at',{ascending:false}).limit(CK_ARB_MAX),ckArbTaskRow,CK_ARB_MAX),
  ids.length?las('agent_tasks (körningarnas uppdrag)',sb.from('agent_tasks').select(columns).in('id',ids.slice(0,CK_ARB_MAX)).limit(CK_ARB_MAX),ckArbTaskRow,CK_ARB_MAX):Promise.resolve([]),
  las('agent_tasks (senaste avslutade)',sb.from('agent_tasks').select(columns).in('status',['completed','done_test','failed','aborted','cancelled']).order('completed_at',{ascending:false,nullsFirst:false}).limit(CK_ARB_RECENT_MAX),ckArbTaskRow,Infinity),
  las('zeus_byggorder',sb.from('zeus_byggorder').select('id,plan_id,task_id,status,del_nr,forsok,titel,uppdaterad_at,project_id').in('status',['planerad','byggs','granskas']).order('uppdaterad_at',{ascending:false}).limit(CK_ARB_MAX),ckArbOrderRow,CK_ARB_MAX)
 ]);
 ut.taskSourceAvailable=aktuella!==null&&kopplade!==null;
 ut.orderSourceAvailable=order!==null;ut.order=order||[];
 const per=new Map();
 for(const t of [...(aktuella||[]),...(kopplade||[]),...(senaste||[])]){
  const fore=per.get(t.id);
  if(!fore||CK_ARB_SLUT.has(t.status)||!CK_ARB_SLUT.has(fore.status))per.set(t.id,t);
 }
 ut.uppdrag=[...per.values()];
 const eventIds=ut.uppdrag.map(t=>t.id).slice(0,CK_ARB_MAX);
 if(ut.uppdrag.length>eventIds.length)ut.partiell=true;
 const ev=eventIds.length?await las('agent_events',sb.from('agent_events').select('id,task_id,event_type,data,created_at').in('task_id',eventIds).order('created_at',{ascending:false}).limit(CK_ARB_EVENT_MAX),ckArbEventRow,CK_ARB_EVENT_MAX):[];
 ut.eventSourceAvailable=ev!==null;ut.handelser=(ev||[]).filter(e=>eventIds.includes(e.task_id));
 return ut;
}

function ckArbEventText(e){
 const names={task_started:'Uppdraget startade',agent_decision:'Arbetssteg',agent_result:'Resultat från arbetssteg',agent_no_action:'Arbetssteg utan verktyg',agent_bad_arguments:'Arbetssteg behöver rättas',agent_verification_failed:'Verifiering underkänd',agent_completed:'Agentens delsteg avslutat · uppdraget kan fortsätta',agent_aborted:'Uppdraget avbrutet',task_finished:'Körningen avslutad · leverans ej verifierad',task_failed:'Körningen misslyckades',worker_stopped:'Körningen stoppades',approval_requested:'Väntar på godkännande',approval_granted:'Godkännande registrerat',approval_denied:'Godkännande nekat',owner_nudge:'Ägardirektiv registrerat'};
 return (names[e.event_type]||'Uppdragshändelse')+(Number.isInteger(e.data?.step)?' · steg '+e.data.step:'');
}

// signalAt och lastAt är millisekunder. latest.time är ISO. Alla textfält är vanlig text,
// inte HTML. Vyn måste använda esc. Projekt/leverantör som saknas har nyckeln null i respektive Map.
function ckArbetsbild(d={},now=Date.now()){
 const a=d.arbetsunderlag||null,g=d.gamla||{},unavailable=[];
 const readAt=ckArbTid(a?.lastAt),oldA=!!g.arbetsunderlag||(readAt!==null&&(readAt>now||now-readAt>60000));
 const addUnavailable=n=>{if(!unavailable.includes(n))unavailable.push(n);};
 const oldRuns=!!g.korningar,oldLogs=!!g.vaxel;
 const taskRead=!!a&&a.taskSourceAvailable!==false&&!oldA&&Array.isArray(a.uppdrag);
 const jobRead=!!d.jobb&&!d.jobb.fel&&!g.jobb&&Array.isArray(d.jobb.uppdrag);
 if(!taskRead&&!jobRead)addUnavailable('agent_tasks');
 if(!Array.isArray(d.korningar)||oldRuns)addUnavailable('zeus_trad_korningar');
 if(!Array.isArray(d.vaxel)||oldLogs)addUnavailable('zeus_vaxel_log');
 if(!a||a.eventSourceAvailable===false||oldA)addUnavailable('agent_events');
 if(!a||a.orderSourceAvailable===false||oldA)addUnavailable('zeus_byggorder');
 for(const f of a?.fel||[])addUnavailable(f);
 const tasksById=new Map(),runsById=new Map(),eventsById=new Map(),logsById=new Map();
 const rows=[...(d.jobb?.uppdrag||[]),...(a?.uppdrag||[])];
 for(const t of rows){
  if(!t||!ckArbId(t.id))continue;
  const prev=tasksById.get(t.id);
  if(!prev||CK_ARB_SLUT.has(t.status)||!CK_ARB_SLUT.has(prev.status))tasksById.set(t.id,t);
 }
 // Behåll beskrivningen ur cache, men låt en färsk aktuell uppdragsrad äga statusen.
 if(oldA&&jobRead)for(const t of d.jobb.uppdrag)if(t&&ckArbId(t.id))tasksById.set(t.id,{...(tasksById.get(t.id)||{}),...t});
 const runs=Array.isArray(d.korningar)?d.korningar:[];
 for(const r of runs){
  if(!r||!ckArbId(r.korning_id))continue;
  const id=ckArbId(r.task_id)||(r.kalla==='uppdrag'?ckArbId(r.korning_id):null)||'run:'+r.kalla+':'+r.korning_id;
  if(!runsById.has(id))runsById.set(id,[]);
  const same=runsById.get(id).findIndex(x=>x.kalla===r.kalla&&x.korning_id===r.korning_id);
  if(same<0)runsById.get(id).push(r);
  else if(CK_ARB_SLUT.has(r.status)||(!CK_ARB_SLUT.has(runsById.get(id)[same].status)&&String(r.klar_at||r.startad_at)>String(runsById.get(id)[same].klar_at||runsById.get(id)[same].startad_at)))runsById.get(id)[same]=r;
 }
 for(const e of a?.handelser||[]){
  if(!e||!ckArbId(e.task_id)||ckArbTid(e.created_at)===null)continue;
  if(!eventsById.has(e.task_id))eventsById.set(e.task_id,new Map());
  eventsById.get(e.task_id).set(String(e.id??e.event_type+':'+e.created_at),e);
 }
 for(const l of Array.isArray(d.vaxel)?d.vaxel:[]){
  if(!l)continue;
  const id=ckArbId(l.task_id);
  if(id){if(!logsById.has(id))logsById.set(id,[]);logsById.get(id).push(l);}
 }
 const validTime=t=>{const n=ckArbTid(t);return n!==null&&n<=now?n:null;};
 const fresh=t=>t!==null&&now-t>=0&&now-t<=CK_ARB_SIGNAL_MS;
 const taskIds=new Set([...tasksById.keys(),...runsById.keys()]),tasks=[];
 for(const id of taskIds){
  const t=tasksById.get(id)||null,rr=runsById.get(id)||[];
  const authoritative=rr.filter(r=>r.kalla==='uppdrag');
  const terminalTask=t&&CK_ARB_SLUT.has(t.status)?t:null;
  // En cachelagrad körningsvy får inte skriva över en färsk uppdragsrad.
  const terminalRun=!oldRuns?authoritative.find(r=>CK_ARB_SLUT.has(r.status)):null;
  const row=terminalTask||terminalRun||t||authoritative[0]||rr.slice().sort((x,y)=>(ckArbTid(y.startad_at)||0)-(ckArbTid(x.startad_at)||0))[0];
  let status=String(row?.status||'unknown');
  const taskId=t?.id||ckArbId(rr.find(r=>r.task_id)?.task_id)||(authoritative[0]?.korning_id)||null;
  const scopeRuns=oldRuns&&t?[]:rr;
  const scopeCandidates=[...new Set([t?.board_project_id,t?.projekt_id,...scopeRuns.map(r=>r.project_id)].filter(ckArbId))];
  // Två olika explicita projekt får aldrig tyst väljas bort. Visa kopplingen som okänd.
  const scopeConflict=scopeCandidates.length>1,projectId=scopeConflict?null:scopeCandidates[0]||null;
  const ev=[...(eventsById.get(taskId)?.values()||[])].filter(e=>validTime(e.created_at)!==null).sort((x,y)=>ckArbTid(y.created_at)-ckArbTid(x.created_at));
  const latestStart=ev.find(e=>e.event_type==='task_started'),end=ev.find(e=>CK_ARB_SLUT_EVENT.has(e.event_type));
  const ended=!oldA&&!!end&&(!latestStart||ckArbTid(end.created_at)>=ckArbTid(latestStart.created_at));
  if(!CK_ARB_SLUT.has(status)&&ended){status=end.event_type==='task_failed'?'failed':end.event_type==='agent_aborted'||end.event_type==='worker_stopped'?'cancelled':String(end.data?.status||'completed');if(!CK_ARB_SLUT.has(status))status='completed';}
  const terminal=CK_ARB_SLUT.has(status)||!!row?.klar_at;
  const ll=(taskId?logsById.get(taskId)||[]:(Array.isArray(d.vaxel)?d.vaxel:[]).filter(l=>rr.some(r=>r.kalla==='dialog'&&(l.id===r.korning_id||l.trace_id===r.korning_id))));
  const actual=ll.filter(l=>ckArbObserveratAnrop(l,now)).sort((x,y)=>(ckArbTid(y.updated_at||y.created_at)||0)-(ckArbTid(x.updated_at||x.created_at)||0));
  // Återanvänd inte föregående försöks modell när samma task_id har startats om.
  const currentActual=latestStart?actual.filter(l=>ckArbTid(l.updated_at||l.created_at)>=ckArbTid(latestStart.created_at)):actual;
  const lastModel=currentActual.find(l=>ckArbId(l.provider)&&ckArbId(l.model))||null;
  const modelHistory=actual.map(l=>({id:l.id,provider:l.provider,model:l.model,status:l.status,time:ckArbIso(l.updated_at||l.created_at)}));
  // Det äldre jobb-lagrets signal/farska blandar agent_workers-puls med egna händelser.
  // Det används därför aldrig som bevis här; bara detta uppdrags lästa händelser/anrop.
  const ownEvent=!oldA&&a?.eventSourceAvailable!==false?ev.find(e=>CK_ARB_EGEN_SIGNAL.has(e.event_type)):null;
  const eventSignal=ownEvent?validTime(ownEvent.created_at):null;
  const logSignal=!oldLogs&&actual[0]?validTime(actual[0].updated_at||actual[0].created_at):null;
  const signalAt=eventSignal===null?logSignal:logSignal===null?eventSignal:Math.max(eventSignal,logSignal);
  const currentTask=taskRead&&!!t||jobRead&&(d.jobb.uppdrag||[]).some(x=>x.id===taskId)||!oldRuns&&authoritative.length>0;
  const currentRun=!oldRuns&&rr.length>0;
  const current=taskId?currentTask:currentRun;
  const working=CK_ARB_KOR.has(status);
  const active=working&&!terminal&&current&&fresh(signalAt)&&!scopeConflict;
  const state=active?'working':terminal?(status==='failed'||status==='misslyckad'?'failed':['aborted','cancelled','avbruten'].includes(status)?'cancelled':'completed')
   :['waiting_approval','pausad','paused','blocked','stoppad'].includes(status)?'waiting':CK_ARB_KO.has(status)?'queued':'unknown';
  const latestEvent=ev[0],latestLog=actual[0];
  const lastEventTime=latestEvent?ckArbTid(latestEvent.created_at):null,lastLogTime=latestLog?ckArbTid(latestLog.updated_at||latestLog.created_at):null;
  let latest=lastEventTime!==null&&(lastLogTime===null||lastEventTime>=lastLogTime)?{text:ckArbEventText(latestEvent),time:ckArbIso(latestEvent.created_at)}
   :latestLog?{text:latestLog.status==='klar'?'Modellanrop avslutat':'Modellanrop misslyckades',time:ckArbIso(latestLog.updated_at||latestLog.created_at)}
   :{text:'Inget arbetssteg registrerat i lästa källor',time:null};
  if(terminal)latest={text:state==='failed'?'Körningen misslyckades':state==='cancelled'?'Körningen avbröts':'Körningen avslutad · leverans ej verifierad',time:ckArbIso(t?.completed_at||row?.klar_at||end?.created_at)||latest.time};
  const ownOrder=(a?.order||[]).filter(o=>o.task_id===taskId&&o.project_id===projectId).sort((x,y)=>String(y.uppdaterad_at).localeCompare(String(x.uppdaterad_at)))[0];
  const later=ownOrder&&!oldA?(a?.order||[]).filter(o=>o.project_id===projectId&&o.plan_id&&o.plan_id===ownOrder.plan_id&&o.del_nr>ownOrder.del_nr&&o.status==='planerad').sort((x,y)=>x.del_nr-y.del_nr)[0]:null;
  const next=later?{text:'Planerad del '+later.del_nr+': '+ckArbText(later.titel||'Utan titel')+' · ordning och modell ej bekräftade',state:'planned',model:null,taskId:later.task_id||null}
   :{text:'Nästa uppgift är inte verifierad',state:'unknown',model:null};
  const via=rr.find(r=>r.via)?.via,role={planering:'Planering',tillagg:'Projektarbete',byggorder:'Bygguppdrag',svar:'Dialog'}[via]||'Uppdrag';
  const reason=scopeConflict?'Motstridiga projektkopplingar':!current?'Källan är inaktuell eller uppdragets status är okänd':working&&!active?'Uppdraget saknar en färsk egen arbetssignal':null;
  tasks.push({id:taskId?'task:'+taskId:id,taskId,projectId,title:t?ckArbTitel(t):via==='svar'?'Svar i projektdialog':ownOrder?.titel?ckArbText(ownOrder.titel):'Uppdrag utan beskrivning',provider:lastModel?.provider||null,model:lastModel?.model||null,modelState:lastModel?'observed':'unknown',modelHistory,role,status,state,active,terminal,signalAt,latest,next,source:t?'agent_tasks':'zeus_trad_korningar',sources:[...(t?['agent_tasks']:[]),...(rr.length?['zeus_trad_korningar']:[]),...(ev.length?['agent_events']:[]),...(actual.length?['zeus_vaxel_log']:[])],stale:!current||working&&!fresh(signalAt),reason,orderStatus:ownOrder?.status||null,runIds:[...new Set(rr.map(r=>r.kalla+':'+r.korning_id))]});
 }
 const rank={working:0,unknown:1,waiting:2,queued:3,failed:4,completed:5,cancelled:6};
 tasks.sort((x,y)=>rank[x.state]-rank[y.state]||(ckArbTid(y.latest.time)||0)-(ckArbTid(x.latest.time)||0)||x.id.localeCompare(y.id));
 const byProject=new Map(),byProvider=new Map();
 for(const t of tasks){for(const [map,key] of [[byProject,t.projectId],[byProvider,t.provider]]){if(!map.has(key))map.set(key,[]);map.get(key).push(t);}}
 const confirmedActiveCount=tasks.filter(t=>t.active).length,knownUnknownCount=tasks.filter(t=>t.state==='unknown').length;
 const partial=!!a?.partiell||(d.jobb?.uppdrag?.length||0)>=CK_ARB_MAX||runs.length>=CK_ARB_MAX;
 const coverage=!!taskRead&&!oldRuns&&Array.isArray(d.korningar)&&!partial;
 const uncertainSignals=knownUnknownCount>0&&(oldA||a?.eventSourceAvailable===false||!Array.isArray(d.vaxel)||oldLogs);
 const activeCount=coverage&&!uncertainSignals?confirmedActiveCount:null;
 const upcoming=tasks.filter(t=>t.state==='queued').map(t=>({id:t.id,taskId:t.taskId,projectId:t.projectId,text:t.title,state:'queued',model:null}));
 for(const o of a?.order||[]){if(o.status!=='planerad'||!o.project_id||upcoming.some(t=>t.taskId&&t.taskId===o.task_id))continue;upcoming.push({id:'order:'+o.id,taskId:o.task_id||null,projectId:o.project_id,text:ckArbText(o.titel)||'Planerad byggdel',state:'planned',model:null});}
 return {tasks,byProject,byProvider,activeCount,confirmedActiveCount,unknownCount:coverage?knownUnknownCount:null,knownUnknownCount,unavailable,partial,lastAt:ckArbTid(a?.lastAt),upcoming};
}
