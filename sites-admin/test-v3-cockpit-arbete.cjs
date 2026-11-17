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
check('dialog utan task_id får aldrig en byggorder via två null-kopplingar',()=>{
 const d=base();d.korningar.push({...run(A,P),korning_id:'dialog-without-task',task_id:null,kalla:'dialog',via:'svar',status:'klar',klar_at:iso(1)});
 d.arbetsunderlag.order=[{id:U(40),project_id:P,plan_id:U(50),task_id:null,del_nr:1,forsok:0,status:'planerad',titel:'Första delen',uppdaterad_at:iso(0)},
  {id:U(41),project_id:P,plan_id:U(50),task_id:null,del_nr:2,forsok:0,status:'planerad',titel:'Andra delen',uppdaterad_at:iso(1/60)}];
 const dialog=project(d).tasks.find(t=>t.id==='run:dialog:dialog-without-task');
 assert(dialog);assert.equal(dialog.taskId,null);assert.equal(dialog.orderStatus,null);assert.equal(dialog.next.state,'unknown');assert.doesNotMatch(dialog.next.text,/Planerad del/);
});
check('klar körning ger inte verifierad leverans eller framtida modellval',()=>{
 const d=base();d.arbetsunderlag.uppdrag[0]=task(A,P,'completed');const m=project(d);
 assert.equal(by(m,A).state,'completed');assert.match(by(m,A).latest.text,/ej verifierad/);assert.equal(by(m,A).next.model,null);
});
check('kostnad är färskt explicit belopp; okänt blir aldrig noll',()=>{
 const noCalls=()=>{const d=base();d.vaxel=[];Object.assign(d.arbetsunderlag,{vaxel:[],logSourceAvailable:true,logCoverageComplete:true});return d;};
 for(const value of [null,undefined,'', '  ',-1,Infinity,'fel',false]){const d=noCalls();d.arbetsunderlag.uppdrag[0].cost_sek=value;assert.equal(by(project(d),A).costSek,null);}
 for(const [value,expected] of [[0,0],['0',0],[1.25,1.25],['2.50',2.5]]){const d=noCalls();d.arbetsunderlag.uppdrag[0].cost_sek=value;assert.equal(by(project(d),A).costSek,expected);}
 const d=noCalls();d.arbetsunderlag.uppdrag=d.arbetsunderlag.uppdrag.map(t=>({...t,cost_sek:17}));d.gamla.arbetsunderlag=NOW-90000;
 assert.equal(by(project(d),A).costSek,null,'ett gammalt belopp får inte bli färskt via jobbstatus utan kostnadsfält');
});
check('färsk databassumma prioriteras framför taskcost0 utan dubblering eller molnminuter',()=>{
 const d=base();d.arbetsunderlag.uppdrag[0].cost_sek=0;
 const aggregate={...run(A,P),i_budget:true,kostnad_sek:12.5};
 d.korningar[0]=aggregate;d.korningar.push({...aggregate,meddelande_id:U(99)},{...run(A,P,'moln'),i_budget:false,kostnad_sek:8});
 const m=project(d);assert.equal(by(m,A).costSek,12.5);assert.equal(m.tasks.filter(t=>t.taskId===A).length,1);
 d.korningar=d.korningar.filter(r=>r.task_id!==A||r.kalla==='moln');assert.equal(by(project(d),A).costSek,null,'molnkostnad är inte uppdragets modellkostnad');
});
check('gammal aggregatkostnad och ofullständig anropskälla blir aldrig taskcost0',()=>{
 const d=base();d.arbetsunderlag.uppdrag[0].cost_sek=0;d.korningar[0]={...run(A,P),i_budget:true,kostnad_sek:7};d.gamla.korningar=NOW-90000;
 assert.equal(by(project(d),A).costSek,null,'cachelagrad summa ska inte redovisas som färsk');
 d.korningar=[];d.gamla={};d.vaxel=[];
 for(const flags of [{},{vaxel:[],logSourceAvailable:true,logCoverageComplete:false},{vaxel:[],logSourceAvailable:false,logCoverageComplete:true}]){
  Object.assign(d.arbetsunderlag,flags);assert.equal(by(project(d),A).costSek,null,'ingen verifierad frånvaro av anrop, alltså ingen taskcostfallback');
 }
 Object.assign(d.arbetsunderlag,{vaxel:[log('exists',A,'openai','gpt')],logSourceAvailable:true,logCoverageComplete:true});
 assert.equal(by(project(d),A).costSek,null,'kända anrop utan totalsumma får inte ersättas av taskcost0');
});
check('dialog tar sin färska aggregerade kostnad en gång och ignorerar cache',()=>{
 const d=base(),dialog={...run(A,P),korning_id:'dialog-cost',task_id:null,kalla:'dialog',via:'svar',status:'klar',klar_at:iso(1),i_budget:true,kostnad_sek:3.75};
 d.korningar.push(dialog,{...dialog,meddelande_id:U(99)});let m=project(d);
 assert.equal(m.tasks.find(t=>t.id==='run:dialog:dialog-cost').costSek,3.75);
 d.gamla.korningar=NOW-90000;m=project(d);assert.equal(m.tasks.find(t=>t.id==='run:dialog:dialog-cost').costSek,null);
});

function fakeDb(data,{fail=new Set(),invalid=new Set()}={}){
 const calls=[];
 return {calls,from(name){const filters=[];let max=Infinity,sort=null,call=null;const q={select(columns){call={name,columns};calls.push(call);return q;},in(k,values){filters.push(r=>values.includes(r[k]));return q;},order(k,opts){sort=[k,opts];if(call)call.order=k;return q;},limit(n){max=n;if(call)call.limit=n;return q;},then(resolve,reject){
  if(fail.has(name))return Promise.resolve({error:{message:'unavailable'},data:null}).then(resolve,reject);
  let rows=(data[name]||[]).filter(r=>filters.every(f=>f(r)));if(sort)rows.sort((a,b)=>String(a[sort[0]]||'').localeCompare(String(b[sort[0]]||''))*(sort[1].ascending?1:-1));rows=rows.slice(0,max);
  if(invalid.has(name))rows=[{invalid:true}];return Promise.resolve({error:null,data:rows}).then(resolve,reject);
 }};return q;}};
}
check('327: repot kunde inte läsas visas som varning med orsaken',()=>{
 for(const [type,orsak,text] of [['byggplan_utan_repo','zeus_egen_cell','Varning: repot kunde inte läsas: Zeus egen kod läses inte av planeringen'],
   ['repo_lasning_ej_bunden','utan_kallrepo','Varning: repot kunde inte läsas: projektet har inget läsbart repo'],
   ['byggplan_utan_repo','okand_x','Varning: repot kunde inte läsas: okand_x']]){
  const d=base();d.arbetsunderlag.handelser[0]={id:9,task_id:A,event_type:type,data:{orsak},created_at:iso(0.5)};
  const m=project(d);assert.equal(by(m,A).latest.text,text);
 }
});
check('327 L-c: repovarningen står kvar tills planen finns, också när senare steg är senaste händelse',()=>{
 const varning='Varning: repot kunde inte läsas: Zeus egen kod läses inte av planeringen';
 const d=base();d.arbetsunderlag.handelser=[{id:9,task_id:A,event_type:'byggplan_utan_repo',data:{orsak:'zeus_egen_cell'},created_at:iso(5)},event(10,A,1),event(2,B),event(3,C)];
 let m=project(d);
 assert.equal(by(m,A).latest.text,'Resultat från arbetssteg · steg 2','senaste händelsen är ett senare steg');
 assert.equal(by(m,A).repoWarning.text,varning);assert.equal(by(m,A).repoWarning.time,iso(5));
 assert.equal(by(m,B).repoWarning,null,'ett uppdrag utan varning får ingen');
 const klar=base();klar.arbetsunderlag.handelser=d.arbetsunderlag.handelser;klar.jobb.uppdrag[0]=task(A,P,'completed');klar.arbetsunderlag.uppdrag[0]=task(A,P,'completed');
 m=project(klar);assert.equal(by(m,A).terminal,true);assert.equal(by(m,A).repoWarning,null,'när planen finns bär arbetsrummet och ägarfrågan varningen');
});
(async()=>{
 const db=fakeDb({agent_tasks:[task(A,P),task(B,P,'pending'),task(C,Z,'completed')],agent_events:[event(1,A),event(2,C)],zeus_byggorder:[]}),c=env(db),r=await c.read([C]);
 assert(r.taskSourceAvailable&&r.eventSourceAvailable&&r.orderSourceAvailable);assert.equal(r.uppdrag.length,3);assert.equal(r.uppdrag.find(t=>t.id===C).status,'completed');
 assert(db.calls.some(q=>q.name==='agent_tasks'&&q.columns.includes('claimed_by')));assert(!db.calls.some(q=>/(^|,)(secret|api_key|access_token|refresh_token)(,|$)/.test(q.columns)));count++;console.log('OK läsaren läser även avslutade explicit kopplade uppdrag utan skrivning');
 const failed=await env(fakeDb({}, {fail:new Set(['agent_tasks','agent_events','zeus_byggorder'])})).read([A]);
 assert.equal(failed.taskSourceAvailable,false);assert.equal(failed.orderSourceAvailable,false);assert(failed.fel.includes('agent_tasks (aktuella)'));count++;console.log('OK läsfel behålls som okänd källa');
 const malformed=await env(fakeDb({}, {invalid:new Set(['agent_tasks'])})).read([A]);assert.equal(malformed.taskSourceAvailable,false);count++;console.log('OK felaktig källform accepteras inte');
 const many=Array.from({length:200},(_,i)=>task(U(1000+i),P));const limited=await env(fakeDb({agent_tasks:many,agent_events:[],zeus_byggorder:[]})).read();assert.equal(limited.partiell,true);count++;console.log('OK full läsgräns signalerar ett ofullständigt urval');
 {
  const order=(id,del,status,taskId)=>({id:U(id),project_id:P,plan_id:U(60),del_nr:del,forsok:1,status,task_id:taskId,titel:'Del '+del,uppdaterad_at:iso(1)});
  const rr=await env(fakeDb({agent_tasks:[task(A,P,'completed')],agent_events:[],zeus_byggorder:[order(40,1,'godkand',A),order(41,2,'planerad',null)]})).read();
  assert.equal(rr.order.length,2);assert(rr.orderCoverageComplete);const d={...base(),jobb:{uppdrag:[],fel:null},korningar:[],vaxel:[],arbetsunderlag:{...rr,lastAt:NOW}},m=project(d);
  assert.equal(by(m,A).state,'completed');assert.equal(by(m,A).next.state,'planned');assert.match(by(m,A).next.text,/Planerad del 2/);assert.equal(by(m,A).orderStatus,'godkand');count++;console.log('OK avslutad orders plan kopplar nästa planerade del');
 }
 {
  const foreign=Array.from({length:120},(_,i)=>log('foreign'+i,U(80),'foreign','other',0.5));
  const target={...log('long-call',A,'openai','actual-long-call',90),updated_at:iso(0.1)},previous=log('previous-call',A,'anthropic','previous',5);
  const targetDb=fakeDb({agent_tasks:[task(A,P)],agent_events:[event(5,A)],zeus_byggorder:[],zeus_vaxel_log:[...foreign,previous,target]});
  const rr=await env(targetDb).read();assert(rr.logSourceAvailable&&rr.logCoverageComplete);assert.equal(rr.vaxel.length,2);assert.equal(rr.vaxel[0].id,'long-call');
  const d={...base(),korningar:[run(A,P)],jobb:{uppdrag:[task(A,P)],fel:null},vaxel:[...foreign,{...target,status:'reserverad',updated_at:iso(2)}],arbetsunderlag:{...rr,lastAt:NOW}},m=project(d);
  assert.equal(by(m,A).model,'actual-long-call');assert.equal(by(m,A).modelHistory.length,2);assert.equal(by(m,A).historyPartial,false);assert.equal(by(m,A).active,true);
  assert(targetDb.calls.some(q=>q.name==='zeus_vaxel_log'&&q.order==='updated_at'&&q.limit===1000));assert(targetDb.calls.length<=7,'antal frågor ska inte växa per uppdrag');count++;console.log('OK riktad logg hittar modell utanför globala 120 och väljer uppdaterad lång körning utan dublett');
  d.gamla.vaxel=NOW-90000;assert.equal(by(project(d),A).active,true,'färsk riktad logg kan användas trots gammal global logg');
  d.gamla={arbetsunderlag:NOW-90000};d.vaxel=[{...target,model:'fresh-global',updated_at:iso(0.2)}];assert.equal(by(project(d),A).model,'fresh-global','färsk rad vinner över cache även om dess tidsstämpel är tidigare');
 }
 {
  const busy=Array.from({length:1000},(_,i)=>event(i+10,B,1));const hiddenEnd=event(1,A,2,'task_finished');
  const rr=await env(fakeDb({agent_tasks:[task(A,P),task(B,P),task(C,Z,'completed')],agent_events:[...busy,hiddenEnd],zeus_byggorder:[],zeus_vaxel_log:[log('recent-A',A,'openai','gpt',0.1),log('recent-B',B,'anthropic','claude',0.1)]})).read();
  assert.equal(rr.handelser.length,1000);assert.equal(rr.eventCoverageComplete,false);assert(rr.partiell);
  const m=project({...base(),arbetsunderlag:{...rr,lastAt:NOW}});assert.equal(m.activeCount,null);assert.equal(m.confirmedActiveCount,0);
  for(const id of [A,B]){assert.equal(by(m,id).state,'unknown');assert.equal(by(m,id).active,false);assert.equal(by(m,id).reason,'Ofullständig händelsetäckning');}
  assert.equal(by(m,C).state,'completed');count++;console.log('OK begränsad händelselista kan dölja avslut och får därför inte skapa arbetspuls');
 }
 {
  const logs=Array.from({length:1000},(_,i)=>log('call'+i,A,'openai','gpt',1));
  const rr=await env(fakeDb({agent_tasks:[task(A,P)],agent_events:[event(1,A)],zeus_byggorder:[],zeus_vaxel_log:logs})).read();
  assert.equal(rr.logCoverageComplete,false);assert(rr.partiell);const m=project({...base(),arbetsunderlag:{...rr,lastAt:NOW}});assert.equal(by(m,A).historyPartial,true);assert.equal(m.activeCount,null);count++;console.log('OK begränsad modellhistorik märks ofullständig');
  const bad=await env(fakeDb({agent_tasks:[task(A,P)],agent_events:[event(1,A)],zeus_byggorder:[]},{fail:new Set(['zeus_vaxel_log'])})).read();assert.equal(bad.logSourceAvailable,false);assert.equal(bad.logCoverageComplete,false);assert(bad.partiell);count++;console.log('OK fel vid riktad loggläsning märks ofullständigt');
 }
 {
  const empty=await env(fakeDb({agent_tasks:[],agent_events:[],zeus_byggorder:[],zeus_vaxel_log:[]})).read();assert(empty.eventCoverageComplete&&empty.logCoverageComplete&&empty.orderCoverageComplete);assert.equal(empty.partiell,false);count++;console.log('OK bekräftat tom källa är komplett');
 }
 console.log(count+' tester godkända');
})().catch(e=>{console.error(e);process.exitCode=1;});
