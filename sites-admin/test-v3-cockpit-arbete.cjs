// Ett uppdrag, samma bevis i Zeus centrum, båda kartorna och Följ arbetet.
// Testar källkonflikter och gränsfall utan DOM, nätverk, modellanrop eller databasändringar.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const code=fs.readFileSync(path.join(__dirname,'v3/src/js/59e-cockpit-arbete.js'),'utf8');
const NOW=Date.parse('2026-11-07T10:00:00Z'),iso=minutes=>new Date(NOW-minutes*60000).toISOString();
const U=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const P=U(1),Z=U(2),A=U(11),B=U(12),C=U(13);
function env(sb={}){const ctx=vm.createContext({Date,Map,Set,Number,String,Array,Object,Infinity,sb});vm.runInContext(code+';this.project=ckArbetsbild;this.read=ckLasArbetsunderlag;this.observed=ckArbObserveratAnrop;',ctx);return ctx;}
function task(id,pid,status='running'){return {id,board_project_id:pid,projekt_id:null,status,goal:'[BYGG] Testa arbetet\nHemlig intern prompt ska inte bli titel',created_at:iso(20),completed_at:status==='completed'?iso(1):null,claimed_by:U(90)};}
function event(id,taskId,minutes=1,type='agent_result'){return {id,task_id:taskId,event_type:type,data:{step:2,result:{success:true}},created_at:iso(minutes)};}
function log(id,taskId,provider,model,minutes=2,status='klar'){return {id,task_id:taskId,provider,model,status,created_at:iso(minutes),updated_at:iso(minutes),latency_ms:status==='klar'?500:null};}
function run(taskId,pid,kalla='uppdrag',status='running'){return {korning_id:kalla==='moln'?U(100+Number(taskId.slice(-2))):taskId,task_id:taskId,project_id:pid,kalla,via:'byggorder',status,startad_at:iso(10),klar_at:null,modell:'wrong-provider/never-invoked'};}
function base(){const tt=[task(A,P),task(B,P),task(C,Z)];return {jobb:{uppdrag:tt,fel:null,signal:new Map(tt.map(t=>[t.id,NOW])),farska:new Set(tt.map(t=>t.id))},korningar:[run(A,P),run(B,P),run(C,Z)],vaxel:[log('l1',A,'anthropic','claude'),log('l2',B,'openai','gpt'),log('l3',C,'gemini_aistudio','gemini')],arbetsunderlag:{uppdrag:tt,handelser:[event(1,A),event(2,B),event(3,C)],order:[],fel:[],partiell:false,lastAt:NOW,taskSourceAvailable:true,eventSourceAvailable:true,orderSourceAvailable:true},gamla:{}};}
const ctx=env(),project=d=>ctx.project(d,NOW),by=(m,id)=>m.tasks.find(t=>t.taskId===id);
let count=0;function check(name,fn){fn();count++;console.log('OK '+name);}

check('3 uppdrag = 2 projekt + 1 Zeus, samma objekt i alla grupper',()=>{
 const d=base(),before=JSON.stringify(d),m=project(d);
 assert.equal(m.activeCount,3);assert.equal(m.byProject.get(P).filter(t=>t.active).length,2);assert.equal(m.byProject.get(Z).filter(t=>t.active).length,1);
 for(const t of m.tasks){assert(m.byProject.get(t.projectId).includes(t));assert(m.byProvider.get(t.provider).includes(t));}
 assert.equal(JSON.stringify(d),before,'projektionen får inte ändra indata');
 assert.equal(by(m,A).title,'Testa arbetet');assert.equal(by(m,A).next.state,'unknown');
});
check('två agenter hos samma leverantör är två uppdrag',()=>{
 const d=base();d.vaxel[1].provider='anthropic';d.vaxel[1].model='claude-other';const m=project(d);
 assert.equal(m.byProvider.get('anthropic').length,2);assert.equal(m.activeCount,3);assert.notEqual(by(m,A).model,by(m,B).model);
});
check('moln + uppdrag + dubbla meddelanden räknas bara en gång',()=>{
 const d=base();d.korningar.push(run(A,P,'moln'),{...run(A,P),meddelande_id:U(88)});const m=project(d);
 assert.equal(m.tasks.length,3);assert.equal(m.activeCount,3);assert.equal(by(m,A).runIds.length,2);
});
check('en gammal egen signal stoppar bara det uppdragets puls',()=>{
 const d=base();d.arbetsunderlag.handelser[1].created_at=iso(30);d.vaxel[1].created_at=d.vaxel[1].updated_at=iso(30);const m=project(d);
 assert.equal(m.activeCount,2);assert.equal(m.unknownCount,1);assert.equal(by(m,B).state,'unknown');assert(by(m,A).active&&by(m,C).active);
});
check('avslutat självbygge stoppar dess puls och lämnar projektarbetet aktivt',()=>{
 const d=base();d.arbetsunderlag.uppdrag=d.arbetsunderlag.uppdrag.map(t=>t.id===C?task(C,Z,'completed'):t);d.korningar.push(run(C,Z,'moln'));const m=project(d);
 assert.equal(m.activeCount,2);assert.equal(m.byProject.get(Z).filter(t=>t.active).length,0);assert.equal(by(m,C).state,'completed');assert.equal(by(m,C).orderStatus,null);
 assert.match(by(m,C).latest.text,/leverans ej verifierad/);
});
check('terminal uppdragsrad i körningsvyn slår gammalt running-jobb',()=>{
 const d=base();d.korningar[0]={...run(A,P),status:'failed',klar_at:iso(1)};const m=project(d);
 assert.equal(by(m,A).state,'failed');assert.equal(by(m,A).active,false);assert.equal(m.activeCount,2);
});
check('cachelagrad terminal körningsrad överröstar inte ett färskt återstartat uppdrag',()=>{
 const d=base();d.gamla.korningar=NOW-90000;d.korningar[0]={...run(A,P),status:'completed',klar_at:iso(100/60)};
 d.arbetsunderlag.handelser.push(event(40,A,5/60,'task_started'));const m=project(d);
 assert.equal(by(m,A).status,'running');assert.equal(by(m,A).state,'working');assert.equal(by(m,A).active,true);assert.equal(by(m,A).terminal,false);
 assert.equal(m.activeCount,null,'den oläsbara körningsvyn gör ändå totalantalet okänt');assert.equal(m.confirmedActiveCount,3);
});
check('cachelagrat avslut i arbetsunderlaget överröstar inte en färsk uppdragsstatus',()=>{
 const d=base();d.gamla.arbetsunderlag=NOW-90000;
 d.arbetsunderlag.uppdrag=d.arbetsunderlag.uppdrag.map(t=>t.id===A?task(A,P,'completed'):t);
 d.arbetsunderlag.handelser.push(event(40,A,100/60,'task_finished'));d.vaxel.push(log('new-attempt',A,'openai','current-model',2/60));const m=project(d);
 assert.equal(by(m,A).status,'running');assert.equal(by(m,A).state,'working');assert.equal(by(m,A).terminal,false);assert.equal(by(m,A).model,'current-model');
});
check('sen eller duplicerad arbetshändelse återöppnar inte avslutad körning',()=>{
 const d=base();d.arbetsunderlag.handelser.push(event(4,A,2,'task_finished'),event(5,A,0.5),event(5,A,0.5));const m=project(d);
 assert.equal(by(m,A).state,'completed');assert.equal(by(m,A).active,false);assert.equal(m.activeCount,2);
 const m2=project({...d,arbetsunderlag:{...d.arbetsunderlag,handelser:[...d.arbetsunderlag.handelser].reverse()}});
 assert.equal(JSON.stringify(m.tasks),JSON.stringify(m2.tasks),'leveransordningen får inte ändra slutläget');
});
check('ett nytt task_started efter avslut är ett nytt försök, inte en sen arbetshändelse',()=>{
 const d=base();d.arbetsunderlag.handelser.push(event(4,A,5,'task_finished'),event(5,A,1,'task_started'));const m=project(d);
 assert.equal(by(m,A).active,true);assert.equal(by(m,A).model,null,'föregående försöks modell är inte vald för det nya');
});
check('agent_completed avslutar bara delsteget; oberoende granskning kan fortfarande arbeta',()=>{
 const d=base();d.arbetsunderlag.handelser=[event(10,A,20/60,'task_started'),event(11,A,5/60,'agent_completed')];
 d.vaxel=[log('review-after-build',A,'openai','review-model',2/60)];let m=project(d);
 assert.equal(by(m,A).state,'working');assert.equal(by(m,A).active,true);assert.equal(by(m,A).terminal,false);assert.equal(by(m,A).model,'review-model');
 d.vaxel=[];m=project(d);assert.equal(by(m,A).state,'working');assert.match(by(m,A).latest.text,/delsteg avslutat/);
 assert.doesNotMatch(by(m,A).latest.text,/Körningen avslutad/);
 d.arbetsunderlag.handelser.push(event(12,A,1/60,'task_finished'));m=project(d);assert.equal(by(m,A).state,'completed');assert.equal(by(m,A).active,false);
});
check('hoppad eller reserverad modell skapar varken faktisk modell eller aktivitet',()=>{
 const d=base();d.arbetsunderlag.handelser=[];d.vaxel=[log('old',A,'anthropic','old',30),log('skip',A,'mistral','not-called',0,'hoppad'),log('reserved',B,'openai','not-called',0,'reserverad')];const m=project(d);
 assert.equal(by(m,A).model,'old');assert.equal(by(m,A).active,false);assert.equal(by(m,B).model,null);assert.equal(by(m,B).active,false);
 assert.equal(m.activeCount,0);assert.equal(m.unknownCount,3);
});
check('delat anropsfilter kräver faktisk anropsevidens och giltig tid',()=>{
 assert.equal(ctx.observed(log('ok',A,'p','m'),NOW),true);
 assert.equal(ctx.observed(log('skip',A,'p','m',0,'hoppad'),NOW),false);
 assert.equal(ctx.observed(log('reserve',A,'p','m',0,'reserverad'),NOW),false);
 assert.equal(ctx.observed(log('preflight',A,'p','m',0,'fel'),NOW),false);
 assert.equal(ctx.observed({...log('failure',A,'p','m',0,'fel'),latency_ms:15},NOW),true);
 assert.equal(ctx.observed(log('future',A,'p','m',-1),NOW),false);
 assert.equal(ctx.observed({...log('invalid',A,'p','m'),updated_at:'invalid'},NOW),false);
 assert.equal(ctx.observed(null,NOW),false);
});
check('worker-heartbeat ensam bevisar inte arbete eller modell',()=>{
 const d=base();d.arbetsunderlag.handelser=[];d.vaxel=[];const m=project(d);
 assert.equal(m.activeCount,0);assert.equal(m.unknownCount,3);assert.equal(by(m,A).signalAt,null);assert.equal(by(m,A).model,null);
});
check('framtida tid är aldrig färsk signal',()=>{
 const d=base();d.arbetsunderlag.handelser[0].created_at=iso(-1);d.vaxel[0].created_at=d.vaxel[0].updated_at=iso(-1);const m=project(d);
 assert.equal(by(m,A).active,false);assert.equal(by(m,A).signalAt,null);assert.equal(m.activeCount,2);
});
check('ägardirektiv är inte bevis på att en agent arbetar',()=>{
 const d=base();d.arbetsunderlag.handelser=[event(4,A,0,'owner_nudge')];d.vaxel=[];const m=project(d);
 assert.equal(by(m,A).active,false);assert.match(by(m,A).latest.text,/Ägardirektiv/);
});
check('gammal cache skapar inte puls eller ett falskt exakt antal',()=>{
 const d=base();d.gamla={arbetsunderlag:NOW-1000,korningar:NOW-1000,vaxel:NOW-1000};const m=project(d);
 assert.equal(m.confirmedActiveCount,0);assert.equal(m.activeCount,null);assert.equal(m.unknownCount,null);assert(m.unavailable.includes('agent_events'));
});
check('ett gammalt läskvitto upphör att bekräfta aktuellt arbete',()=>{
 const d=base();d.arbetsunderlag.lastAt=NOW-61000;d.vaxel=[];const m=project(d);
 assert.equal(m.confirmedActiveCount,0);assert.equal(m.activeCount,null);assert(m.unavailable.includes('agent_events'));
});
check('saknad källa och ofullständigt urval visas inte som noll',()=>{
 const empty=project({jobb:null,korningar:null,vaxel:[],arbetsunderlag:null});assert.equal(empty.activeCount,null);assert.equal(empty.unknownCount,null);
 const d=base();d.arbetsunderlag.partiell=true;const m=project(d);assert.equal(m.activeCount,null);assert.equal(m.confirmedActiveCount,3);assert(m.partial);
});
check('saknad eller motstridig projektkoppling blir aldrig Zeus',()=>{
 const d=base();d.korningar=d.korningar.filter(r=>r.task_id!==A);d.arbetsunderlag.uppdrag[0].board_project_id=null;let m=project(d);
 assert.equal(by(m,A).projectId,null);assert.equal(m.byProject.get(Z).length,1);
 d.korningar.push(run(A,P));d.arbetsunderlag.uppdrag[0].board_project_id=Z;m=project(d);assert.equal(by(m,A).projectId,null);assert.equal(by(m,A).active,false);
});
check('framtida plan är knuten till samma projekt och plan, aldrig tilldelad modell',()=>{
 const d=base(),order=(id,pid,plan,del,status,taskId=null)=>({id:U(id),project_id:pid,plan_id:U(plan),del_nr:del,forsok:0,status,task_id:taskId,titel:'Del '+del,uppdaterad_at:iso(1)});
 d.arbetsunderlag.order=[order(40,P,50,1,'byggs',A),order(41,P,50,2,'planerad'),order(42,Z,50,2,'planerad'),order(43,P,51,2,'planerad')];const m=project(d);
 assert.equal(by(m,A).next.state,'planned');assert.equal(by(m,A).next.model,null);assert.match(by(m,A).next.text,/ordning och modell ej bekräftade/);assert.equal(by(m,B).next.state,'unknown');
 assert.equal(m.upcoming.length,3);
});
check('modellbyte visar faktiskt anrop och dess historik, inte visningssträng från körningen',()=>{
 const d=base();d.vaxel.push(log('new',A,'openai','actual-new',0.2));const m=project(d);
 assert.equal(by(m,A).provider,'openai');assert.equal(by(m,A).model,'actual-new');assert.equal(by(m,A).modelHistory.length,2);
 assert.equal(m.byProvider.get('anthropic'),undefined);assert.equal(m.byProvider.get('openai').length,2);
});
check('klar körning ger inte verifierad leverans eller framtida modellval',()=>{
 const d=base();d.arbetsunderlag.uppdrag[0]=task(A,P,'completed');const m=project(d);
 assert.equal(by(m,A).state,'completed');assert.match(by(m,A).latest.text,/ej verifierad/);assert.equal(by(m,A).next.model,null);
});

function fakeDb(data,{fail=new Set(),invalid=new Set()}={}){
 const calls=[];
 return {calls,from(name){const filters=[];let max=Infinity,sort=null;const q={select(columns){calls.push({name,columns});return q;},in(k,values){filters.push(r=>values.includes(r[k]));return q;},order(k,opts){sort=[k,opts];return q;},limit(n){max=n;return q;},then(resolve,reject){
  if(fail.has(name))return Promise.resolve({error:{message:'unavailable'},data:null}).then(resolve,reject);
  let rows=(data[name]||[]).filter(r=>filters.every(f=>f(r)));if(sort)rows.sort((a,b)=>String(a[sort[0]]||'').localeCompare(String(b[sort[0]]||''))*(sort[1].ascending?1:-1));rows=rows.slice(0,max);
  if(invalid.has(name))rows=[{invalid:true}];return Promise.resolve({error:null,data:rows}).then(resolve,reject);
 }};return q;}};
}
(async()=>{
 const db=fakeDb({agent_tasks:[task(A,P),task(B,P,'pending'),task(C,Z,'completed')],agent_events:[event(1,A),event(2,C)],zeus_byggorder:[]}),c=env(db),r=await c.read([C]);
 assert(r.taskSourceAvailable&&r.eventSourceAvailable&&r.orderSourceAvailable);assert.equal(r.uppdrag.length,3);assert.equal(r.uppdrag.find(t=>t.id===C).status,'completed');
 assert(db.calls.some(q=>q.name==='agent_tasks'&&q.columns.includes('claimed_by')));assert(!db.calls.some(q=>/secret|key|token/.test(q.columns)));count++;console.log('OK läsaren läser även avslutade explicit kopplade uppdrag utan skrivning');
 const failed=await env(fakeDb({}, {fail:new Set(['agent_tasks','agent_events','zeus_byggorder'])})).read([A]);
 assert.equal(failed.taskSourceAvailable,false);assert.equal(failed.orderSourceAvailable,false);assert(failed.fel.includes('agent_tasks (aktuella)'));count++;console.log('OK läsfel behålls som okänd källa');
 const malformed=await env(fakeDb({}, {invalid:new Set(['agent_tasks'])})).read([A]);assert.equal(malformed.taskSourceAvailable,false);count++;console.log('OK felaktig källform accepteras inte');
 const many=Array.from({length:200},(_,i)=>task(U(1000+i),P));const limited=await env(fakeDb({agent_tasks:many,agent_events:[],zeus_byggorder:[]})).read();assert.equal(limited.partiell,true);count++;console.log('OK full läsgräns signalerar ett ofullständigt urval');
 console.log(count+' tester godkända');
})().catch(e=>{console.error(e);process.exitCode=1;});
