const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const code=fs.readFileSync(path.join(__dirname,'v3/src/js/60d-modellfordelning.js'),'utf8');
const NOW=Date.parse('2026-11-09T12:00:00Z'),ISO=new Date(NOW).toISOString();
class FixedDate extends Date{constructor(...args){super(...(args.length?args:[NOW]));}static now(){return NOW;}}
function setup({routing=[],events=[],catalogue=[],fail=false,catalogueFail=false}={}){
 const nodes=new Map(),auth=[];let owner='owner',base=0;
 const node=id=>{if(!nodes.has(id))nodes.set(id,{id,innerHTML:'',setAttribute(){},appendChild(e){nodes.set(e.id,e);},remove(){nodes.delete(id);}});return nodes.get(id);};node('vy');
 const ctx={Date:FixedDate,Intl,Set,Map,Number,Object,String,Array,Promise,Error,console,
  esc:v=>String(v).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  maTime:t=>t||'Okänt',maAmount:n=>String(n),maStatus:r=>r.status==='available'?'Tillgänglig efter kontrollprov':r.status,ckArbObserveratAnrop:l=>['klar','fel'].includes(l.status),ckArbetsbild:d=>({tasks:d.tasks||[]}),
  maState:{rows:[],error:null},ckData:{leverantorer:[{id:'anthropic',aktiv:true}]},aktuellRutt:{id:'cockpit'},$:(id)=>nodes.get(id)||null,
  document:{createElement:()=>({innerHTML:'',setAttribute(){}})},ckApplicera:()=>{},BYGGDA:{cockpit:async()=>{base++;}},
  sb:{auth:{getSession:async()=>({data:{session:owner?{user:{id:owner}}:null}}),onAuthStateChange:f=>auth.push(f)},from:t=>{const q={select:()=>q,order:()=>q,limit:()=>q,eq:()=>q,then:(a,b)=>Promise.resolve(fail||t==='zeus_model_prices_idag'&&catalogueFail?{error:{}}:{data:t==='zeus_routing'?routing:t==='zeus_model_prices_idag'?catalogue:events}).then(a,b)};return q;}}};
 vm.createContext(ctx);vm.runInContext(code+';this.api={mfProjection,mfHTML,mfRead,mfState,mfClear};',ctx);
 return {api:ctx.api,ctx,nodes,logout:()=>{owner=null;auth.forEach(f=>f('SIGNED_OUT',null));},base:()=>base};
}
const route={provider:'anthropic',model:'test',klass:'skriva'};
const candidate={provider:'anthropic',model:'test',eligible:true,reason:'eligible',receipt_id:'receipt',receipt_at:ISO,expected_cost_sek:0.2,active:0,approved:2,rejected:1,outcome:'selected'};
const event=(patch={})=>({id:'event',task_id:'task',event_type:'modellval',created_at:ISO,data:{version:'objective-routing-1',workspace_id:'ws',klass:'skriva',candidates:[candidate]},...patch});
const log=(patch={})=>({id:'log',provider:'anthropic',model:'test',task_id:'task',status:'klar',created_at:ISO,kostnad_sek:0.1,...patch});
let n=0;const check=(name,fn)=>{fn();console.log('ok mf '+ ++n+' - '+name);};
check('distribution cards cannot collide with connection card selectors',()=>{
 const h=setup().api.mfHTML({},[route],[event()]);
 assert.match(h, /class="mf-card"/);
 assert.match(h, /class="mf-state"/);
 assert.doesNotMatch(h, /class="[^"]*\bma-(?:card|state)\b/);
});
check('registered idle model is not callable without evidence',()=>{const s=setup(),r=s.api.mfProjection({},[route],[])[0];assert.equal(r.registered,true);assert.equal(r.verified,false);assert.equal(r.status,'Ej verifierad');});
check('fresh current task AND model run required for active',()=>{const s=setup(),task={taskId:'task',active:true,provider:'anthropic',model:'test',title:'Bygg',projectId:'p'};
 for(const logs of [[],[log({created_at:new Date(NOW-600001).toISOString()})]])assert.notEqual(s.api.mfProjection({tasks:[task],vaxel:logs},[route],[event()])[0].status,'Aktiv');
 assert.equal(s.api.mfProjection({tasks:[task],vaxel:[log()]},[route],[event()])[0].status,'Aktiv');
 assert.notEqual(s.api.mfProjection({tasks:[{...task,active:false}],vaxel:[log()]},[route],[event()])[0].status,'Aktiv');
});
check('quota, tools and uncertain connection remain distinct',()=>{const s=setup();
 const r=s.api.mfProjection({},[route],[event()],[{...route,workspace:'zeus',access_path:'vaxel',status:'unavailable',reason:'quota'}])[0];assert.equal(r.status,'Kvotstopp');assert.equal(r.verified,false);
 assert.equal(s.api.mfProjection({},[route],[event({data:{version:'objective-routing-1',klass:'skriva',candidates:[{...candidate,eligible:false,reason:'missing_tools',outcome:'excluded'}]}})])[0].status,'Saknar verktyg');
 assert.equal(s.api.mfProjection({},[route],[event()],[{...route,workspace:'zeus',access_path:'vaxel',status:'reconcile'}])[0].status,'Blockerad');
});
check('available connection and an excluded writing selection are both visible',()=>{
 const s=setup();
 s.ctx.maState.rows=[{...route,workspace:'zeus',access_path:'vaxel',status:'available'}];
 const blocked=event({data:{version:'objective-routing-2',klass:'skriva',candidates:[
  {...candidate,eligible:false,reason:'unacknowledged_recent_failure',outcome:'excluded'}
 ]}});
 const h=s.api.mfHTML({},[route],[blocked]);
 assert.match(h,/Anslutningskort: zeus \/ vaxel: Tillgänglig efter kontrollprov/);
 assert.match(h,/Senaste sparade urval: Hoppades över · skriva/);
 assert.match(h,/Vid det sparade urvalet hoppade Växeln över modellen/);
 s.ctx.maState.error=true;
 assert.match(s.api.mfHTML({},[route],[blocked]),/Anslutningskort: Okänd i utsnittet/);
});
check('a later pause preserves the saved eligible selection and reason',()=>{
 const s=setup();
 s.ctx.maState.rows=[{...route,workspace:'zeus',access_path:'vaxel',status:'paused'}];
 const h=s.api.mfHTML(s.ctx.ckData,[route],[event()]);
 assert.match(h,/Anslutningskort: zeus \/ vaxel: paused/);
 assert.match(h,/Anropbar vid senaste urval: Ja/);
 assert.match(h,/Urvalsorsak: Verifierad rollförmåga/);
 assert.match(h,/Aktuellt läge: Anslutningen väntar på åtgärd/);
});
check('queue assignment requires latest selected model, not last used model',()=>{const s=setup(),task={taskId:'task',state:'queued',provider:'anthropic',model:'test'};
 assert.equal(s.api.mfProjection({tasks:[task]},[route],[])[0].queued.length,0);
 assert.equal(s.api.mfProjection({tasks:[task]},[route],[event()])[0].queued.length,1);
});
check('DB builder decisions explain candidates and bind queued orders without inventing task activity',()=>{const s=setup(),db=event({task_id:null,data:{version:'objective-db-routing-1',source:'byggorder',order_id:'order',project_id:'p',klass:'skriva',selected:{leverantor:'anthropic',modell:'test'},candidates:[{leverantor:'anthropic',modell:'test',receipt_id:'receipt',receipt_at:ISO,expected_cost_sek:0.2,active:0}],excluded:[],budget_excluded:[{leverantor:'mistral',modell:'other',reason:'budget_or_price_ceiling'}],failed_models:[]}});
 const d={leverantorer:[{id:'anthropic',aktiv:true}],arbetsunderlag:{lastAt:NOW,order:[{id:'order',project_id:'p',task_id:null,status:'planerad',titel:'Byggdel'}]}};
 const rows=s.api.mfProjection(d,[route],[db]);assert.equal(rows[0].queued.length,1);assert.equal(rows[0].active.length,0);assert.equal(rows[0].verified,true);assert.equal(rows[1].latest.candidate.reason,'budget_or_price_ceiling');
 d.arbetsunderlag.order[0].project_id='other';assert.equal(s.api.mfProjection(d,[route],[db])[0].queued.length,0);
});
check('unbound DB investigation and recovery rationale never invent running or queued work',()=>{const s=setup();for(const source of ['utredning','reserv']){
 const db=event({task_id:null,data:{version:'objective-db-routing-1',source,selected:{provider:'anthropic',model:'test'},assessments:[{...candidate,reason:'metadata_and_fresh_role_receipt'}]}});
 const r=s.api.mfProjection({leverantorer:[{id:'anthropic',aktiv:true}]},[route],[db])[0];assert.equal(r.active.length,0);assert.equal(r.queued.length,0);assert.equal(r.latest.candidate.outcome,'selected');
}});
check('paid-build assessment source is accepted without exposing checkpoint or inventing active work',()=>{const s=setup(),db=event({task_id:'task',data:{version:'objective-db-routing-1',source:'forbedomning',order_id:'order',project_id:'p',klass:'skriva',selected:{leverantor:'anthropic',modell:'test'},assessments:[{...candidate,reason:'metadata_and_fresh_role_receipt'}],checkpoint:{bedomning:{prompt:'PRIVATE_CHECKPOINT_CONTENT'}}}});
 const d={leverantorer:[{id:'anthropic',aktiv:true}]},r=s.api.mfProjection(d,[route],[db])[0];assert.equal(r.latest.candidate.outcome,'selected');assert.equal(r.active.length,0);const h=s.api.mfHTML(d,[route],[db]);assert(h.includes('Förbedömning'));assert(!h.includes('PRIVATE_CHECKPOINT_CONTENT'));
 const waiting={...db,data:{...db.data,selected:null,reason:'cost_reconciliation_required'}};const w=s.api.mfProjection(d,[route],[waiting])[0];assert.equal(w.active.length,0);assert.equal(w.queued.length,0);assert.equal(w.latest.candidate.outcome,'excluded');assert.equal(w.latest.candidate.reason,'cost_reconciliation_required');assert.equal(w.status,'Blockerad');assert.equal(w.verified,false);
});
check('missing active key has an explicit inactivity reason',()=>{const s=setup(),e=event({data:{version:'objective-routing-1',klass:'skriva',candidates:[{...candidate,eligible:false,reason:'active_key_missing',outcome:'excluded'}]}});const r=s.api.mfProjection({},[route],[e])[0];assert.equal(r.status,'Blockerad');assert.equal(r.reason,'Aktiv nyckel saknas');assert.equal(r.verified,false);});
check('catalogue registration is distinct from a current role and API availability',()=>{const s=setup(),d={leverantorer:[{id:'anthropic',aktiv:true}]};
 for(const tier of ['standard','abonnemang']){const catalogue=[{provider:'anthropic',model:'test',aktiv:true,tier}],r=s.api.mfProjection(d,[],[event()],[],NOW,catalogue)[0];assert.equal(r.registered,true);assert.equal(r.roleRouted,false);assert.equal(r.verified,false);assert.equal(r.status,'Blockerad');assert(/arbetsroll|anropsadapter/.test(r.reason));}
 const r=s.api.mfProjection(d,[route],[event()],[],NOW,[{provider:'anthropic',model:'test',aktiv:false,tier:'standard'}])[0];assert.equal(r.verified,false);assert.equal(r.status,'Otillgänglig');
});
check('tracked connection without a route stays registered and explicitly not callable',()=>{const s=setup(),r=s.api.mfProjection({},[],[],[{provider:'moonshot',model:'kimi-tracked',workspace:'zeus',access_path:'vaxel',status:'unavailable'}])[0];assert.equal(r.registered,true);assert.equal(r.roleRouted,false);assert.equal(r.verified,false);assert(r.reason.includes('arbetsroll'));
 assert.equal(s.api.mfProjection({},[],[],[{provider:'moonshot',workspace:'zeus',access_path:'vaxel',status:'unavailable'}]).length,0);
});
check('unread or capped catalogue cannot falsely deny registration outside the sample',()=>{const s=setup();s.api.mfState.catalogue=null;s.api.mfState.catalogueError=true;let h=s.api.mfHTML({},[],[event()]);assert(h.includes('Modellkatalogen kunde inte läsas'));assert(h.includes('Registrerad: Okänd'));
 s.api.mfState.catalogue=Array.from({length:1000},(_,i)=>({provider:'mistral',model:'catalogue-'+i,aktiv:true,tier:'standard'}));s.api.mfState.catalogueError=null;h=s.api.mfHTML({},[],[event()]);assert(h.includes('Modellkatalogen är ofullständigt läst'));assert(h.includes('Registrerad: Okänd'));
});
check('disabled or removed registration cannot appear callable',()=>{const s=setup();for(const d of [{leverantorer:[{id:'anthropic',aktiv:false}]},{gamla:{leverantorer:true},leverantorer:[{id:'anthropic',aktiv:true}]}])assert.equal(s.api.mfProjection(d,[route],[event()])[0].verified,false);assert.equal(s.api.mfProjection({leverantorer:[{id:'anthropic',aktiv:true}]},[],[event()])[0].verified,false);});
check('expired or future decision cannot prove availability',()=>{const s=setup();for(const at of [NOW+1,NOW-86400000])assert.equal(s.api.mfProjection({},[route],[event({created_at:new Date(at).toISOString()})])[0].verified,false);});
check('an older receipt expires independently of a newer selection event',()=>{const s=setup(),d={leverantorer:[{id:'anthropic',aktiv:true}]};for(const age of [86400000,86400001]){const e=event({data:{version:'objective-routing-1',klass:'skriva',candidates:[{...candidate,receipt_at:new Date(NOW-age).toISOString()}]}});assert.equal(s.api.mfProjection(d,[route],[e])[0].verified,false);}const e=event({data:{version:'objective-routing-1',klass:'skriva',candidates:[{...candidate,receipt_at:new Date(NOW-86399999).toISOString()}]}});assert.equal(s.api.mfProjection(d,[route],[e])[0].verified,true);});
check('cost missing stays unknown and duplicate log counted once',()=>{const s=setup();const d={vaxel:[log()],arbetsunderlag:{vaxel:[log()]}};let r=s.api.mfProjection(d,[route],[])[0];assert.equal(r.successful,1);assert.equal(r.cost,0.1);
 r=s.api.mfProjection({vaxel:[log({kostnad_sek:null})]},[route],[])[0];assert.equal(r.cost,null);
});
check('unread model-call source is unknown rather than zero successes and zero cost',()=>{const s=setup(),r=s.api.mfProjection({vaxel:null},[route],[event()])[0];assert.equal(r.successful,null);assert.equal(r.failed,null);assert.equal(r.cost,null);});
check('text is escaped; sample limits and unread sources stay explicit',()=>{const s=setup();s.api.mfState.error=null;const h=s.api.mfHTML({},[{...route,model:'<img>'}],[]);assert(!h.includes('<img>'));assert(h.includes('&lt;img&gt;'));assert(h.includes('Ofullständigt utsnitt'));assert(h.includes('inte hela historiken'));
 s.api.mfState.error=true;assert(s.api.mfHTML({},[route],[]).includes('Status är okänd'));
});
(async()=>{const s=setup({routing:[route],events:[event()]});await s.ctx.BYGGDA.cockpit();assert.equal(s.base(),1);assert(s.nodes.get('modellfordelning').innerHTML.includes('Verifierad'));s.logout();assert.equal(s.api.mfState.routing,null);console.log('ok mf '+ ++n+' - integrated read and logout clear');
 const f=setup({fail:true});await f.api.mfRead();assert.equal(f.api.mfState.error,true);assert(f.nodes.get('modellfordelning').innerHTML.includes('okänd'));console.log('ok mf '+ ++n+' - failure is unknown');
 const c=setup({routing:[route],catalogueFail:true});await c.api.mfRead();assert.equal(c.api.mfState.error,null);assert.equal(c.api.mfState.catalogueError,true);assert(c.nodes.get('modellfordelning').innerHTML.includes('Modellkatalogen kunde inte läsas'));console.log('ok mf '+ ++n+' - catalogue failure is independent unknown source');
})().catch(e=>{console.error(e);process.exitCode=1;});
