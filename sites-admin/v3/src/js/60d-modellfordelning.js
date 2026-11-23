// Modellfördelning på befintlig Cockpit. Registret är inte anropsbevis.
// Återanvänder samma uppdragsprojektion som kartan och läser endast ägarens data.
const MF_MAX=1000,MF_SIGNAL_MS=600000,MF_CAPABILITY_MS=86400000;
const mfState={routing:null,events:null,catalogue:null,catalogueError:null,error:null,readAt:null,owner:null,epoch:0,inflight:null};
const MF_REASON={eligible:'Verifierad rollförmåga, jämförd kostnad och belastning',unverified_first_call:'Inget färskt kvitto än: får ett första anrop efter verifierade modeller',unacknowledged_recent_failure:'Vid det sparade urvalet hoppade Växeln över modellen eftersom det senaste anropet hade misslyckats',provbank_without_receipt:'Provbänkens kontrollprov utan tidigare kvitto',active_price_missing:'Aktuellt pris saknas',bounded_attempts_or_operation_blocked:'Försöksgräns eller spärr för uppdraget',transport_result_unknown:'Osäkert leverantörsutfall måste stämmas av',active_key_missing:'Aktiv nyckel saknas',key_epoch_unknown:'Nyckelversionen kunde inte verifieras',key_read_unverified:'Nyckelläsningen kunde inte bindas till verifierad version',load_unknown:'Belastningen är okänd',fresh_role_receipt_missing:'Färskt förmågekvitto för arbetsrollen saknas',cost_unknown:'Förväntad kostnad är okänd',evidence_read_failed:'Förmåga eller belastning kunde inte läsas',connection_unavailable:'Anslutningen är otillgänglig',missing_tools:'Verktygsstöd saknas',tools_incompatible:'Verktygsstöd saknas',metadata_and_fresh_role_receipt:'Verifierad rollförmåga, jämförd kostnad och belastning',budget_or_price_ceiling:'Ryms inte i budget eller gällande pristak',previous_attempt_failed:'Tidigare försök med modellen misslyckades',provider_unavailable:'Leverantören är avstängd',key_unavailable:'Verifierad nyckel saknas',adapter_missing:'Anropsväg saknas',provider_not_allowed:'Leverantören är inte tillåten i arbetsytan',workspace_unavailable:'Arbetsytan är inte körbar',no_verified_capable_model:'Ingen verifierad modell klarar uppdragets samlade krav',cost_reconciliation_required:'Tidigare kostnad eller verkställighet måste stämmas av',selection_constraint:'Ingen modell vald efter uppdragets övriga villkor'};
const mfKey=r=>JSON.stringify([r.provider,r.model]);
const mfTime=t=>{const n=typeof t==='number'?t:Date.parse(t);return Number.isFinite(n)?n:null;};
const mfFresh=(t,now,max)=>{const n=mfTime(t);return n!==null&&n<=now&&now-n<max;};
const mfName=x=>typeof x==='string'&&x.length>0&&x.length<=200;
const mfCatalogue=r=>!!r&&mfName(r.provider)&&mfName(r.model)&&typeof r.aktiv==='boolean'&&(r.tier==null||typeof r.tier==='string');
const mfConnection=r=>!!r&&mfName(r.provider)&&mfName(r.model)&&mfName(r.workspace)&&mfName(r.access_path)&&['unavailable','ready_to_probe','probing','paused','uncertain','reconcile','available'].includes(r.status);
const mfRoute=r=>!!r&&mfName(r.provider)&&mfName(r.model)&&mfName(r.klass);
const mfCandidate=c=>!!c&&mfName(c.provider)&&mfName(c.model)&&typeof c.eligible==='boolean'&&typeof c.reason==='string'
 &&['selected','excluded','lower_rank'].includes(c.outcome);
// Both selectors use the same event ledger. Normalize their documented field
// names without turning a proposal without task/order binding into live work.
function mfNormalize(e){
 if(!e||(typeof e.id!=='string'&&!Number.isInteger(e.id))||e.event_type!=='modellval'||mfTime(e.created_at)===null
   ||(e.task_id!=null&&typeof e.task_id!=='string')||!e.data||typeof e.data!=='object')return null;
 const d=e.data;
 // objective-routing-2 (Växeln, kvittoregeln) har samma kandidatform som -1; bara skälen är fler.
 if(d.version==='objective-routing-1'||d.version==='objective-routing-2')return mfName(d.klass)&&Array.isArray(d.candidates)&&d.candidates.every(mfCandidate)?e:null;
 if(d.version!=='objective-db-routing-1'||!['byggorder','utredning','reserv','forbedomning'].includes(d.source))return null;
 const selected=d.selected&&{provider:d.selected.provider||d.selected.leverantor,model:d.selected.model||d.selected.modell};
 if(selected&&(!mfName(selected.provider)||!mfName(selected.model)))return null;
 const rows=new Map(),groups=[[d.candidates||d.assessments||[],false],[d.excluded||[],true],[d.budget_excluded||[],true],[d.failed_models||[],true]];
 for(const [items,excluded]of groups){
  if(!Array.isArray(items))return null;
  for(const c of items){
   if(!c||typeof c!=='object')return null;
   const provider=c.provider||c.leverantor,model=c.model||c.modell;if(!mfName(provider)||!mfName(model))return null;
   const noChoice=d.selected===null,eligible=!noChoice&&!excluded&&(typeof c.eligible==='boolean'?c.eligible:!!c.receipt_id);
   const reason=noChoice?(typeof d.reason==='string'?d.reason:'selection_constraint'):typeof c.reason==='string'?c.reason:eligible?'metadata_and_fresh_role_receipt':'fresh_role_receipt_missing';
   const normalized={...c,provider,model,eligible,reason,outcome:!eligible?'excluded':selected&&mfKey(selected)===mfKey({provider,model})?'selected':'lower_rank'};
   rows.set(mfKey(normalized),normalized);
  }
 }
 return {...e,data:{...d,origin_version:d.version,version:'objective-routing-1',klass:mfName(d.klass)?d.klass:d.source==='forbedomning'?'förbedömning':'utredning',candidates:[...rows.values()]}};
}
const mfEvent=e=>mfNormalize(e)!==null;
const mfNumber=v=>typeof v==='number'&&Number.isFinite(v)&&v>=0?v:null;
const mfReason=c=>MF_REASON[c?.reason]||(/verktyg|tools?/.test(c?.reason?.toLowerCase()||'')?'Verktygsstöd saknas':'Annat dokumenterat behörighets- eller kompatibilitetshinder');
function mfClear(){mfState.epoch++;mfState.routing=null;mfState.events=null;mfState.catalogue=null;mfState.catalogueError=null;mfState.error=null;mfState.readAt=null;mfState.owner=null;mfState.inflight=null;$('modellfordelning')?.remove?.();}
function mfProjection(d={},routing=[],events=[],connections=[],now=Date.now(),catalogue=[]){
 const jobs=typeof ckArbetsbild==='function'?ckArbetsbild(d,now).tasks:[];
 const validEvents=events.map(mfNormalize).filter(e=>e&&mfTime(e.created_at)<=now).sort((a,b)=>mfTime(b.created_at)-mfTime(a.created_at));
 const registry=new Map();
 const model=r=>{const k=mfKey(r);if(!registry.has(k))registry.set(k,{provider:r.provider,model:r.model,classes:new Set(),registered:false,catalogue:null,connections:[]});return registry.get(k);};
 for(const r of routing.filter(mfRoute)){const row=model(r);row.registered=true;row.classes.add(r.klass);}
 for(const r of (catalogue||[]).filter(mfCatalogue)){const row=model(r);row.registered=true;row.catalogue=r;}
 for(const r of connections.filter(mfConnection)){const row=model(r);row.registered=true;row.connections.push(r);}
 // Observed models remain visible even after registry removal. An incomplete
 // catalogue never establishes that a model is unregistered.
 for(const e of validEvents)for(const c of e.data.candidates)model(c);
 const modelLogs=[...(Array.isArray(d.vaxel)?d.vaxel:[]),...(d.arbetsunderlag?.vaxel||[])],seenLogs=new Map();
 for(const l of modelLogs)if(l&&typeof l.id==='string')seenLogs.set(l.id,{...(seenLogs.get(l.id)||{}),...l});
 return [...registry.values()].map(r=>{
  const key=mfKey(r),decisions=validEvents.map(e=>({event:e,candidate:e.data.candidates.find(c=>mfKey(c)===key)})).filter(x=>x.candidate);
  const latest=decisions[0]||null,logs=[...seenLogs.values()].filter(l=>mfKey(l)===key&&typeof ckArbObserveratAnrop==='function'&&ckArbObserveratAnrop(l,now));
  const lastLog=logs.slice().sort((a,b)=>(mfTime(b.updated_at||b.created_at)||0)-(mfTime(a.updated_at||a.created_at)||0))[0];
  const signal=lastLog?.updated_at||lastLog?.created_at||null;
  const active=jobs.filter(t=>t.active&&t.provider===r.provider&&t.model===r.model&&logs.some(l=>l.task_id===t.taskId&&mfFresh(l.updated_at||l.created_at,now,MF_SIGNAL_MS)));
  const selectedByTask=new Map();for(const e of validEvents)if(e.task_id&&!selectedByTask.has(e.task_id))selectedByTask.set(e.task_id,e.data.candidates.find(c=>c.outcome==='selected'));
  const queued=jobs.filter(t=>t.state==='queued'&&mfKey(selectedByTask.get(t.taskId)||{})===key);
  const freshOrders=!d.gamla?.arbetsunderlag&&mfFresh(d.arbetsunderlag?.lastAt,now,60000);
  if(freshOrders){
   const orderDecisions=new Map();for(const e of validEvents)if(e.data.source==='byggorder'&&e.data.order_id&&!orderDecisions.has(e.data.order_id))orderDecisions.set(e.data.order_id,e);
   for(const o of d.arbetsunderlag?.order||[]){const saved=orderDecisions.get(o.id),chosen=saved?.data.candidates.find(c=>c.outcome==='selected');
    if(o.status==='planerad'&&saved&&saved.data.project_id===o.project_id&&mfKey(chosen||{})===key&&!queued.some(t=>t.taskId&&t.taskId===o.task_id))queued.push({taskId:o.task_id||null,title:o.titel||'Planerad byggdel',projectId:o.project_id,orderId:o.id});
   }
  }
  const connection=r.connections.find(c=>c.status!=='available')||r.connections[0],blocked=connection&&connection.status!=='available';
  const provider=(d.leverantorer||[]).find(p=>p.id===r.provider),providerDisabled=provider?.aktiv===false,catalogueDisabled=r.catalogue?.aktiv===false,subscription=r.catalogue?.tier==='abonnemang',registered=r.registered,roleRouted=r.classes.size>0,registrationKnown=registered||Array.isArray(catalogue)&&catalogue.length<MF_MAX;
  // An eligibility decision is a dated observation, never an ongoing availability promise.
  const verified=registered&&roleRouted&&!catalogueDisabled&&!subscription&&provider?.aktiv===true&&!d.gamla?.leverantorer&&!!latest?.candidate.eligible&&!!latest.candidate.receipt_id&&mfFresh(latest.candidate.receipt_at,now,MF_CAPABILITY_MS)&&mfFresh(latest.event.created_at,now,MF_CAPABILITY_MS)&&!blocked;
  let status=active.length?'Aktiv':providerDisabled||catalogueDisabled?'Otillgänglig':subscription?'Blockerad':!registered?(registrationKnown?'Ej registrerad':'Registrering okänd'):!roleRouted?'Blockerad':blocked?connection.reason==='quota'?'Kvotstopp':['paused','reconcile','uncertain'].includes(connection.status)?'Blockerad':'Otillgänglig':latest&&!latest.candidate.eligible?mfReason(latest.candidate).includes('Verktyg')?'Saknar verktyg':'Blockerad':verified?'Ledig':'Ej verifierad';
  const reason=active.length?'Färskt modellanrop och pågående uppdrag':providerDisabled?'Leverantören är avstängd i det lästa registret':catalogueDisabled?'Modellen saknar aktivt pris i den lästa katalogen':subscription?'Registrerad abonnemangsmodell; anropsadapter och aktuell arbetsroll är inte verifierade':!registered?(registrationKnown?'Modellen saknar aktuell registrering':'Modellens registrering kunde inte verifieras'):!roleRouted?(r.catalogue?.tier==='abonnemang'?'Registrerad abonnemangsmodell; anropsadapter och aktuell arbetsroll är inte verifierade':'Registrerad modell utan aktuell arbetsroll i den lästa routningen'):blocked?(connection.reason==='quota'?'Leverantörens kvot stoppar anslutningen':connection.status==='reconcile'?'Osäker verkställighet eller debitering måste stämmas av':'Anslutningen väntar på åtgärd eller kontrollprov'):latest?mfReason(latest.candidate):'Inget sparat urvals- eller förmågekvitto i det lästa underlaget';
  const observationsKnown=Array.isArray(d.vaxel)&&!d.gamla?.vaxel||Array.isArray(d.arbetsunderlag?.vaxel)&&d.arbetsunderlag.logSourceAvailable===true&&!d.gamla?.arbetsunderlag;
  const terminal=logs.filter(l=>['klar','fel'].includes(l.status)),known=observationsKnown&&terminal.every(l=>l.kostnad_sek!==null&&l.kostnad_sek!==undefined&&l.kostnad_sek!==''&&Number.isFinite(Number(l.kostnad_sek))&&Number(l.kostnad_sek)>=0);
  return {...r,registered,registrationKnown,roleRouted,status,reason,verified,latest,signal,active,queued,
   successful:observationsKnown?logs.filter(l=>l.status==='klar').length:null,failed:observationsKnown?logs.filter(l=>l.status==='fel').length:null,
   cost:known?terminal.reduce((s,l)=>s+Number(l.kostnad_sek),0):null};
 }).sort((a,b)=>a.provider.localeCompare(b.provider)||a.model.localeCompare(b.model));
}
function mfHTML(d={},routing=mfState.routing,events=mfState.events){
 let h='<h2>Modellfördelning</h2><p class="dampad">Registrering är skild från verifierad anropbarhet. Anropbarhet gäller senaste sparade urvalsbeslutet; nya anrop måste fortfarande klara budget och behörighet. Aktiv kräver ett pågående uppdrag och ett modellanrop yngre än tio minuter.</p>';
 if(mfState.error||!Array.isArray(routing)||!Array.isArray(events))return h+'<p role="alert">Modellernas register eller urvalsbevis kunde inte läsas. Status är okänd.</p>';
 const connectionRows=typeof maState!=='undefined'&&Array.isArray(maState.rows)&&!maState.error?maState.rows:[];
 const rows=mfProjection(d,routing,events,connectionRows,Date.now(),mfState.catalogue);
 if(!Array.isArray(mfState.catalogue)||mfState.catalogueError)h+='<p role="alert">Modellkatalogen kunde inte läsas. Registrering utanför övriga verifierade källor är okänd.</p>';
 else if(mfState.catalogue.length>=MF_MAX)h+='<p role="alert">Modellkatalogen är ofullständigt läst. Registrering utanför utsnittet är okänd.</p>';
 const partial=!Array.isArray(mfState.catalogue)||mfState.catalogue.length>=MF_MAX||routing.length>=MF_MAX||events.length>=MF_MAX||d.arbetsunderlag?.partiell||d.arbetsunderlag?.eventCoverageComplete===false||d.arbetsunderlag?.logCoverageComplete!==true;
 h+='<p class="dampad">'+(partial?'Ofullständigt utsnitt. ':'')+'Antal och kostnader gäller lästa anrop, inte hela historiken. Saknad uppdragstilldelning räknas inte som modellens tomma kö.</p>';
 if(!rows.length)return h+'<p>Inga modeller i det lästa registret eller urvalsunderlaget.</p>';
 const connection=r=>r.connections.length?r.connections.map(c=>esc(c.workspace+' / '+c.access_path+': '+maStatus(c))).join(' · '):'Okänd i utsnittet';
 const selection=r=>r.latest?({selected:'Vald',excluded:'Hoppades över',lower_rank:'Valbar, annan modell valdes'}[r.latest.candidate.outcome]):'Saknas i utsnittet';
 const task=t=>esc(t.title||t.taskId||'Uppdrag')+(t.projectId?' · '+esc((d.projekt||[]).find(p=>p.id===t.projectId||p.project_id===t.projectId)?.namn||t.projectId):' · Projekt ej verifierat');
 return h+rows.map(r=>'<article class="mf-card"><header><div><h3>'+esc(r.provider+' / '+r.model)+'</h3><p>Registrerad: '+(r.registered?'Ja':r.registrationKnown?'Nej':'Okänd')+' · Arbetsroller: '+esc([...r.classes].join(', ')||'Ingen aktuell route')+'</p></div><span class="mf-state">'+esc(r.status)+'</span></header>'
  +'<p>Anslutningskort: '+connection(r)+'</p>'
  +'<p>Senaste sparade urval: '+esc(selection(r))+(r.latest?' · '+esc(r.latest.event.data.klass)+' · '+esc(maTime(r.latest.event.created_at)):'')+'</p>'
  +'<p>Anropbar vid senaste urval: '+(r.latest?(r.latest.candidate.eligible?'Ja':'Nej'):'Okänt')+'</p>'
  +(r.latest?'<p>Urvalsorsak: '+esc(mfReason(r.latest.candidate))+'</p>':'')
  +'<p>Aktuellt läge: '+esc(r.reason)+'</p>'
  +'<p>Senaste verifierade modellanrop: '+esc(r.signal?maTime(r.signal):'Okänt')+'</p>'
  +'<p>Aktiva uppdrag: '+(r.active.length?r.active.map(task).join('; '):'Inga verifierade i utsnittet')+'</p>'
  +'<p>Köade med sparad modelltilldelning: '+(r.queued.length?r.queued.map(task).join('; '):'Inga verifierade i utsnittet')+'</p>'
  +'<p>Anrop i utsnittet: '+(r.successful===null?'Okänt antal':r.successful)+' lyckade, '+(r.failed===null?'okänt antal':r.failed)+' misslyckade · Bokförd kostnad: '+(r.cost===null?'Okänd':esc(maAmount(r.cost))+' kr')+'</p>'
  +(r.latest?'<details data-mf-model="'+esc(mfKey(r))+'"><summary>Varför modellen valdes eller valdes bort</summary><p>'+esc(maTime(r.latest.event.created_at))+' · '+esc(r.latest.event.data.klass)+' · '+esc({byggorder:'Byggorder',utredning:'Utredning',reserv:'Reservbyte',forbedomning:'Förbedömning'}[r.latest.event.data.source]||'API-urval')+' · '+esc({selected:'Vald',excluded:'Utesluten',lower_rank:'Annan modell hade bättre jämförelsevärde'}[r.latest.candidate.outcome])+'</p><p>'+esc(mfReason(r.latest.candidate))+'</p><p>Förmågekvitto: '+esc(r.latest.candidate.receipt_at?maTime(r.latest.candidate.receipt_at):'Tidpunkt saknas')+'</p><p>Förväntad kostnad per godkänt resultat: '+(mfNumber(r.latest.candidate.expected_cost_sek)===null?'Okänd':esc(maAmount(r.latest.candidate.expected_cost_sek))+' kr')+' · Belastning vid urval: '+(mfNumber(r.latest.candidate.active)===null?'Okänd':r.latest.candidate.active)+'</p><p>Godkända kvalitetsomdömen: '+(mfNumber(r.latest.candidate.approved)===null?'Okänt':r.latest.candidate.approved)+' · Underkända: '+(mfNumber(r.latest.candidate.rejected)===null?'Okänt':r.latest.candidate.rejected)+'</p></details>':'<p>Urvalsorsak saknas i utsnittet.</p>')+'</article>').join('');
}
function mfMount(){if(typeof aktuellRutt==='undefined'||aktuellRutt?.id!=='cockpit')return;const vy=$('vy');if(!vy||typeof document.createElement!=='function')return;let box=$('modellfordelning');if(!box){box=document.createElement('section');box.id='modellfordelning';box.className='kort ma-section';box.setAttribute('aria-label','Modellfördelning');vy.appendChild(box);}const h=mfHTML(typeof ckData==='undefined'?{}:ckData||{});if(box.innerHTML!==h){const open=new Set([...(box.querySelectorAll?.('details[data-mf-model][open]')||[])].map(e=>e.getAttribute('data-mf-model')));box.innerHTML=h;for(const e of box.querySelectorAll?.('details[data-mf-model]')||[])if(open.has(e.getAttribute('data-mf-model')))e.open=true;}}
async function mfRead(){
 if(mfState.inflight)return mfState.inflight;const epoch=mfState.epoch,client=typeof sb==='undefined'?null:sb;
 const work=(async()=>{try{
  const session=await client?.auth?.getSession(),owner=session?.data?.session?.user?.id;
  if(!owner||session.error){mfClear();mfState.error=true;mfMount();return;}
  if(epoch!==mfState.epoch||client!==sb)return;
  if(mfState.owner&&mfState.owner!==owner){mfClear();return;}mfState.owner=owner;
  const [routing,events,catalogue]=await Promise.all([
   client.from('zeus_routing').select('provider,model,klass').order('provider').order('model').limit(MF_MAX),
   client.from('agent_events').select('id,task_id,event_type,data,created_at').eq('event_type','modellval').order('created_at',{ascending:false}).limit(MF_MAX),
   (async()=>{try{const result=await client.from('zeus_model_prices_idag').select('provider,model,aktiv,tier').order('provider').order('model').limit(MF_MAX);return !result.error&&Array.isArray(result.data)&&result.data.every(mfCatalogue)?{data:result.data,error:null}:{data:null,error:true};}catch{return {data:null,error:true};}})()
  ]);
  if(epoch!==mfState.epoch||client!==sb)return;
  if(routing.error||events.error||!Array.isArray(routing.data)||!routing.data.every(mfRoute)||!Array.isArray(events.data)||!events.data.every(mfEvent))throw new Error('unknown');
  mfState.routing=routing.data;mfState.events=events.data;mfState.catalogue=catalogue.data;mfState.catalogueError=catalogue.error;mfState.error=null;mfState.readAt=new Date().toISOString();
 }catch{if(epoch===mfState.epoch)mfState.error=true;}finally{if(epoch===mfState.epoch){mfState.inflight=null;mfMount();}}})();
 mfState.inflight=work;return work;
}
if(typeof ckApplicera==='function'){const original=ckApplicera;ckApplicera=function(...args){const result=original(...args);mfMount();return result;};}
if(typeof BYGGDA!=='undefined'&&BYGGDA.cockpit){const original=BYGGDA.cockpit;BYGGDA.cockpit=async(...args)=>{await Promise.all([original(...args),mfRead()]);mfMount();};}
if(typeof sb!=='undefined'&&sb?.auth?.onAuthStateChange)sb.auth.onAuthStateChange((event,session)=>{if(event==='SIGNED_OUT'||!session?.user?.id||mfState.owner&&session.user.id!==mfState.owner)mfClear();});
