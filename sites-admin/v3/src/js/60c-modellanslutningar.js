// Anslutningskort. Molnet äger återprov; den här vyn läser och lämnar ägarens uppgifter.
// Avsiktligt separat från 60/60b: befintlig Cockpit och dess omritningscykel återanvänds.
const MA_REASON={credits:'Krediter slut',quota:'Användningskvot slut',temporary:'Tillfälligt fel',unknown:'Okänt'};
const MA_TASK_STATUS={running:'Pågår',claimed:'Tilldelat',pending:'I kö',completed:'Avslutat',done_test:'Test avslutat',failed:'Misslyckat',cancelled:'Avbrutet'};
const MA_STATUS={unavailable:'Otillgänglig',ready_to_probe:'Redo att provas',probing:'Kontrollprov pågår',paused:'Manuellt pausad',uncertain:'Avstämning krävs',reconcile:'Avstämning krävs',available:'Tillgänglig efter kontrollprov'};
const MA_UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const maState={rows:null,error:null,readAt:null,cloudChecks:null,owner:null,epoch:0,serial:0,inflight:null,drafts:new Map(),pending:new Map(),messages:new Map()};
function maTime(value){if(!value)return 'Okänt';const d=new Date(value);return Number.isFinite(d.getTime())?d.toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit'})+' svensk tid':'Okänt';}
function maAmount(value){return value!==null&&value!==undefined&&value!==''&&Number.isFinite(Number(value))?new Intl.NumberFormat('sv-SE',{maximumFractionDigits:6}).format(Number(value)):'Okänt';}
function maText(value){return typeof value==='string'&&value.trim()?value.trim():null;}
function maReason(value){return MA_REASON[value]||maText(value)||'Okänt';}
function maValidRow(r){return r&&typeof r==='object'&&MA_UUID.test(r.id)&&['provider','model','access_path','workspace','status'].every(k=>typeof r[k]==='string'&&r[k].length>0)&&Number.isSafeInteger(r.version)&&r.version>=0&&Array.isArray(r.affected_tasks);}
function maFallback(r){const f=r.active_fallback;return typeof f==='string'?maText(f):f&&typeof f==='object'?[maText(f.provider),maText(f.model)].filter(Boolean).join(' / ')||null:null;}
function maStatus(r){if(r.status==='available'&&(!Number.isFinite(Date.parse(r.last_success_at))||!Number.isFinite(Date.parse(r.detected_at))||Date.parse(r.last_success_at)<Date.parse(r.detected_at)))return 'Återhämtning saknar kontrollkvitto';return MA_STATUS[r.status]||r.status;}
function maActive(){return typeof aktuellRutt!=='undefined'&&aktuellRutt?.id==='cockpit';}
function maClear(){maState.epoch++;maState.serial++;maState.owner=null;maState.rows=null;maState.error=null;maState.readAt=null;maState.cloudChecks=null;maState.inflight=null;maState.drafts.clear();maState.pending.clear();maState.messages.clear();$('modellanslutningar')?.remove?.();}
// Returnerar ISO först efter rundresa i Europe/Stockholm. Obefintlig och dubbel klocktid
// vid sommar/vintertid nekas i stället för att webbläsarens tidszon väljer åt ägaren.
function maStockholmISO(value){
 const m=/^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)$/.exec(String(value||''));
 if(!m)throw new Error('Ange datum och klockslag i svensk tid.');
 const parts=m.slice(1).map(Number),[y,mo,d,h,mi]=parts;
 if(y<2020||y>2100||mo<1||mo>12||d<1||d>31||h>23||mi>59)throw new Error('Datum eller klockslag är ogiltigt.');
 const base=Date.UTC(y,mo-1,d,h,mi),fmt=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}),matches=[];
 for(const offset of [60,120]){
  const candidate=new Date(base-offset*60000),p=Object.fromEntries(fmt.formatToParts(candidate).filter(x=>x.type!=='literal').map(x=>[x.type,Number(x.value)]));
  if(p.year===y&&p.month===mo&&p.day===d&&p.hour===h&&p.minute===mi)matches.push(candidate.toISOString());
 }
 if(matches.length!==1)throw new Error(matches.length?'Klockslaget inträffar två gånger vid övergång till vintertid. Välj en entydig svensk tid.':'Klockslaget finns inte. Kontrollera datum och övergång till sommartid.');
 return matches[0];
}
function maDraft(id){if(!maState.drafts.has(id))maState.drafts.set(id,{reason:'unknown',reset_at:'',balance:'',open:false});return maState.drafts.get(id);}
function maCard(r,stale=false){
 const d=maDraft(r.id),pending=maState.pending.get(r.id),busy=pending?.busy,disabled=stale||busy?' disabled':'',fieldDisabled=stale||pending?' disabled':'',fallback=maFallback(r),paused=r.status==='paused';
 const fallbackActive=!!fallback&&['running','claimed'].includes(r.fallback_work_status),fallbackCompleted=!!fallback&&r.fallback_work_status==='completed';
 const progress=r.blocked_step?'Blockerat steg: '+r.blocked_step:fallbackActive?'Arbetet fortsätter med reservmodell: '+fallback:fallbackCompleted?'Reservmodellens uppdrag är avslutat: '+fallback:'Fortsatt arbete är inte verifierat.'+(fallback?' Senast verifierade reservmodell: '+fallback:' Ingen aktiv reservmodell rapporterad.');
 // I avstämning får Pröva nu skickas: databasen (zeus_modellanslutning_atgard) stämmer av mot verklig bokföring och
 // köar provet bara när utfallet är slutligt, annars svarar den reconciliation_required. Påfyllning och tider låses.
 const reconcile=r.status==='reconcile'||r.status==='uncertain';
 const locked=paused||reconcile,readyDisabled=locked?' disabled':fieldDisabled;
 const btn=(action,label)=>'<button type="button" data-ma-id="'+esc(r.id)+'" data-ma-action="'+action+'"'+disabled+(locked&&['refilled','reset_at','reset_unknown','probe_now'].includes(action)&&!(reconcile&&action==='probe_now')?' disabled':'')+(pending&&pending.payload.p_action!==action?' disabled':'')+'>'+(pending&&pending.payload.p_action===action?'Kontrollera samma begäran':label)+'</button>';
 const taskText=t=>typeof t==='string'?t+' · Status okänd':t&&typeof t==='object'?(maText(t.title)||maText(t.label)||maText(t.task_id)||maText(t.id)||'Uppdrag utan namn')+' · '+(MA_TASK_STATUS[t.status]||maText(t.status)||'Status okänd'):'Okänt uppdrag';
 return '<article class="ma-card" data-ma-card="'+esc(r.id)+'"><header><div><h3>'+esc(r.model)+'</h3><p>'+esc(r.provider)+' · '+esc(r.access_path)+' · '+esc(r.workspace)+'</p></div><span class="ma-state">'+esc(maStatus(r))+'</span></header>'
  +(r.status==='reconcile'||r.status==='uncertain'?'<p class="ma-error">Osäker debitering eller pågående verkställighet måste stämmas av före ett nytt kontrollprov. "Stäm av och pröva nu" gör det när utfallet redan är bokfört.</p>':'')
  +'<p class="ma-progress">'+esc(progress)+'</p>'
  +(r.blocked_step&&fallbackActive?'<p>Ett berört uppdrag fortsätter med '+esc(fallback)+'.</p>':'')
  +'<dl><div><dt>Upptäckt fel</dt><dd>'+esc(maReason(r.reason))+'</dd></div><div><dt>Upptäckt</dt><dd>'+esc(maTime(r.detected_at))+'</dd></div><div><dt>Senaste lyckade anrop</dt><dd>'+esc(maTime(r.last_success_at))+'</dd></div><div><dt>Nästa kontroll</dt><dd>'+esc(paused?'Väntar på återaktivering':r.next_probe_at?maTime(r.next_probe_at):'Ingen tid fastställd')+'</dd></div><div><dt>'+(fallback&&!fallbackActive?'Senast verifierade reservmodell':'Aktiv reservmodell')+'</dt><dd>'+esc(fallback||'Ingen rapporterad')+'</dd></div></dl>'
  +'<div class="ma-sources"><div><h4>Leverantörens uppgifter</h4><p>Orsak: '+esc(maReason(r.provider_reason))+'<br>Återställning: '+esc(maTime(r.provider_reset_at))+'</p></div><div><h4>Din uppgift</h4><p>Orsak: '+esc(maReason(r.owner_reason))+'<br>Återställning: '+esc(maTime(r.owner_reset_at))+'<br>Saldo: '+esc(maAmount(r.owner_balance))+'</p></div><div><h4>Zeus antagande</h4><p>'+esc(maText(r.assumption)||'Inget antagande registrerat.')+'</p></div></div>'
  +'<details class="ma-tasks"><summary>Berörda uppdrag ('+r.affected_tasks.length+')</summary><ul>'+r.affected_tasks.map(t=>'<li>'+esc(taskText(t))+'</li>').join('')+'</ul></details>'
  +'<details class="ma-edit" data-ma-edit="'+esc(r.id)+'"'+(d.open?' open':'')+'><summary>Uppdatera anslutningen</summary><div class="ma-form">'
  +'<label>Orsak<select data-ma-id="'+esc(r.id)+'" data-ma-field="reason"'+fieldDisabled+'>'+Object.entries(MA_REASON).map(([v,n])=>'<option value="'+v+'"'+(d.reason===v?' selected':'')+'>'+n+'</option>').join('')+'</select></label>'+btn('reason','Spara orsak')
  +'<label>Känt saldo, om du vet<input type="number" min="0" step="any" inputmode="decimal" data-ma-id="'+esc(r.id)+'" data-ma-field="balance" value="'+esc(d.balance)+'"'+readyDisabled+'><small>Din uppgift i leverantörens valuta eller enhet.</small></label>'+btn('refilled','Jag har fyllt på krediter')
  +'<label>Återställning, svensk tid<input type="datetime-local" data-ma-id="'+esc(r.id)+'" data-ma-field="reset_at" value="'+esc(d.reset_at)+'"'+readyDisabled+'></label>'+btn('reset_at','Spara återställningstid')
  +'<div class="ma-actions">'+btn('reset_unknown','Återställningstid okänd')+btn('probe_now',pending?.payload.p_action==='probe_now'?'Kontrollera samma begäran':reconcile?'Stäm av och pröva nu':'Pröva nu')+btn(paused?'resume':'pause',paused?'Återaktivera anslutningen':'Pausa denna anslutning')+'</div></div>'
  +'<p class="dampad">Påfyllning betyder redo att provas. Ett lyckat begränsat kontrollprov krävs innan anslutningen blir tillgänglig. Pågående arbete hos reservmodellen fortsätter.</p></details>'
  +'<p class="ma-message" role="status">'+esc(maState.messages.get(r.id)||'')+'</p>'+(pending?'<button type="button" data-ma-id="'+esc(r.id)+'" data-ma-action="'+pending.payload.p_action+'"'+disabled+'>Kontrollera tidigare begäran</button>':'')+'</article>';
}
function maCloudText(){const c=maState.cloudChecks;if(!c)return 'Återprovens molnkörning är ännu inte verifierad.';if(!c.configured)return 'Molnåterprov är inte aktiverade enligt senaste läsningen.';return 'Molnåterprov är konfigurerade. '+(c.last_verified_run_at?'Senaste verifierade molnkörning: '+maTime(c.last_verified_run_at)+'.':'Ingen avslutad verifierad molnkörning har rapporterats.')+(c.last_dispatch_at?' Senaste start: '+maTime(c.last_dispatch_at)+'.':'');}
function maHTML(){return '<div class="ma-heading"><div><h2>Modellanslutningar</h2><p>'+esc(maCloudText())+'</p></div><button type="button" data-ma-refresh>Uppdatera status</button></div>'
 +(maState.error?'<p class="ma-error" role="alert">Anslutningarnas status kunde inte läsas. '+(maState.readAt?'Visar uppgifter lästa '+esc(maTime(maState.readAt))+'. Åtgärder är spärrade tills status kan läsas.':'Status är okänd, inte noll.')+'</p>':'')
 +(maState.rows===null?'<p role="status">'+(maState.error?'Ingen verifierad anslutningsstatus.':'Läser anslutningar…')+'</p>':maState.rows.length?'<div class="ma-grid">'+maState.rows.map(r=>maCard(r,!!maState.error)).join('')+'</div>':'<p>Inga drabbade anslutningar rapporterade.</p>');}
function maFocus(){const e=document.activeElement,d=e?.dataset;return d&&MA_UUID.test(d.maId||'')&&['reason','balance','reset_at'].includes(d.maField)?{id:d.maId,field:d.maField,start:e.selectionStart,end:e.selectionEnd}:null;}
function maRestoreFocus(mark){if(!mark)return;const e=$('modellanslutningar')?.querySelector?.('[data-ma-id="'+mark.id+'"][data-ma-field="'+mark.field+'"]');if(e&&!e.disabled){e.focus?.();try{if(Number.isInteger(mark.start))e.setSelectionRange?.(mark.start,mark.end);}catch{}}}
function maToggle(e){const id=e.target?.dataset?.maEdit;if(MA_UUID.test(id||''))maDraft(id).open=!!e.target.open;}
function maMount(){if(!maActive())return;const vy=$('vy');if(!vy)return;const focus=maFocus();let box=$('modellanslutningar');if(!box){box=document.createElement('section');box.id='modellanslutningar';box.className='kort ma-section';box.setAttribute('aria-label','Modellanslutningar');vy.appendChild(box);}
 // toggle bubblar inte. Fånga bara på det egna kortområdet, även när routern återställt HTML ur minnet.
 if(!box.__maToggleBound&&typeof box.addEventListener==='function'){box.addEventListener('toggle',maToggle,true);box.__maToggleBound=true;}
 const html=maHTML();if(box.innerHTML!==html){box.innerHTML=html;maRestoreFocus(focus);}}
function maRenderRead(){maMount();if(typeof mfMount==='function')mfMount();}
async function maRead(){
 if(typeof sb==='undefined'||!sb?.auth?.getSession){maState.error=true;maRenderRead();return;}
 if(maState.inflight)return maState.inflight;
 const epoch=maState.epoch,serial=++maState.serial,client=sb;
 const work=(async()=>{try{
  const session=await client.auth.getSession(),owner=session?.data?.session?.user?.id;
  if(!owner||session.error){if(epoch===maState.epoch){maClear();maState.error=true;maRenderRead();}return;}
  if(epoch!==maState.epoch||client!==sb)return;
  if(maState.owner&&maState.owner!==owner){maClear();return;}
  maState.owner=owner;
  const {data,error}=await client.rpc('zeus_modellanslutningar_lista');
  if(epoch!==maState.epoch||serial!==maState.serial||client!==sb)return;
  if(error||!data||!Array.isArray(data.connections)||!data.connections.every(maValidRow)||new Set(data.connections.map(r=>r.id)).size!==data.connections.length)throw new Error('Ogiltigt lässvar');
  const c=data.cloud_checks,validTime=v=>v===null||typeof v==='string'&&Number.isFinite(Date.parse(v));
  maState.cloudChecks=c&&typeof c.configured==='boolean'&&validTime(c.last_dispatch_at)&&validTime(c.last_verified_run_at)?c:null;
  maState.rows=data.connections;maState.error=null;maState.readAt=new Date().toISOString();
 }catch{if(epoch===maState.epoch&&serial===maState.serial)maState.error=true;}
 finally{if(epoch===maState.epoch&&serial===maState.serial){maState.inflight=null;maRenderRead();}}})();
 maState.inflight=work;return work;
}
function maPayload(row,action,draft){
 if(!['reason','refilled','reset_at','reset_unknown','probe_now','pause','resume'].includes(action))throw new Error('Okänd åtgärd.');
 const p={p_id:row.id,p_action:action,p_version:row.version,p_request_id:crypto.randomUUID(),p_reason:null,p_reset_at:null,p_balance:null};
 if(action==='reason'){if(!Object.hasOwn(MA_REASON,draft.reason))throw new Error('Välj orsak.');p.p_reason=draft.reason;}
 if(action==='reset_at'){p.p_reset_at=maStockholmISO(draft.reset_at);if(Date.parse(p.p_reset_at)<=Date.now())throw new Error('Återställningstiden har passerat. Ange en tid framåt.');}
 if(action==='refilled'&&draft.balance!==''){const n=Number(String(draft.balance).replace(',','.'));if(!Number.isFinite(n)||n<0||String(draft.balance).trim()==='')throw new Error('Saldo ska vara ett positivt tal eller noll.');p.p_balance=n;}
 return p;
}
async function maAction(id,action){
 const row=maState.rows?.find(r=>r.id===id);if(!row||maState.error||!maState.owner||!maActive())return;
 let pending=maState.pending.get(id);if(pending?.busy)return;
 if(!pending&&['paused','reconcile','uncertain'].includes(row.status)&&['refilled','reset_at','reset_unknown','probe_now'].includes(action)
    &&!(action==='probe_now'&&['reconcile','uncertain'].includes(row.status)))return;
 if(pending&&pending.payload.p_action!==action){maState.messages.set(id,'Tidigare åtgärds utfall är okänt. Kontrollera samma begäran först.');maMount();return;}
 try{if(!pending){pending={payload:maPayload(row,action,maDraft(id)),busy:false};maState.pending.set(id,pending);}}
 catch(e){maState.messages.set(id,e.message);maMount();return;}
 const epoch=maState.epoch,owner=maState.owner,client=sb;pending.busy=true;maState.messages.set(id,'Skickar uppgiften…');maMount();
 try{
  const session=await client.auth.getSession();
  if(epoch!==maState.epoch||client!==sb)return;
  if(session.error||session?.data?.session?.user?.id!==owner){maClear();return;}
  const {data,error}=await client.rpc('zeus_modellanslutning_atgard',{...pending.payload});
  if(epoch!==maState.epoch||client!==sb)return;
  const rejected={missing_connection:'Anslutningen saknar giltig åtkomst. Kontrollera API-inställningarna före ett nytt prov.',invalid:'Uppgiften är ogiltig. Kontrollera fälten och försök igen.',reset_in_past:'Återställningstiden har passerat. Ange en tid framåt.',stale_version:'Anslutningen ändrades. Läs det nya läget och skicka åtgärden igen.',paused:'Anslutningen är pausad. Återaktivera den innan du begär kontrollprov.',reconciliation_required:'Avstämningen kunde inte göras: ett kontrollprov pågår fortfarande, eller så är kostnaden för ett tidigare anrop osäker. Inget nytt prov köades.'};
  if(!error&&data?.id===id&&data.request_id===pending.payload.p_request_id&&data.accepted===false&&Object.hasOwn(rejected,data.reason)){
   maState.pending.delete(id);maState.messages.set(id,rejected[data.reason]);maState.serial++;maState.inflight=null;await maRead();return;
  }
  if(error||!data||data.id!==id||data.request_id!==pending.payload.p_request_id||data.accepted!==true)throw new Error('Okänt utfall');
  maState.pending.delete(id);maState.messages.set(id,action==='pause'?'Pausen har registrerats.':action==='refilled'||action==='probe_now'||action==='resume'?'Begäran har registrerats. Tillgänglighet inväntar kontrollprov.':'Uppgiften har registrerats.');
  // En läsning som började före åtgärdens kvitto får inte ersätta det nya läget.
  maState.serial++;maState.inflight=null;await maRead();
 }catch{if(epoch===maState.epoch)maState.messages.set(id,'Åtgärdens utfall kunde inte bekräftas. Försök med samma knapp för att kontrollera samma begäran; inget nytt kontrollprov beställs.');}
 finally{pending.busy=false;if(epoch===maState.epoch)maMount();}
}
if(typeof document!=='undefined'){
 document.addEventListener('input',e=>{const t=e.target;if(t?.dataset?.maField&&MA_UUID.test(t.dataset.maId||'')){const d=maDraft(t.dataset.maId);if(['reason','balance','reset_at'].includes(t.dataset.maField))d[t.dataset.maField]=String(t.value);}});
 document.addEventListener('change',e=>{const t=e.target;if(t?.dataset?.maField==='reason'&&MA_UUID.test(t.dataset.maId||''))maDraft(t.dataset.maId).reason=String(t.value);});
 document.addEventListener('click',e=>{const b=e.target?.closest?.('[data-ma-action],[data-ma-refresh]');if(!b||b.disabled)return;if(b.hasAttribute('data-ma-refresh'))void maRead();else void maAction(b.dataset.maId,b.dataset.maAction);});
}
if(typeof sb!=='undefined'&&sb.auth?.onAuthStateChange)sb.auth.onAuthStateChange((event,session)=>{if(event==='SIGNED_OUT'||event==='SIGNED_IN'&&maState.owner&&session?.user?.id!==maState.owner)maClear();});
if(typeof ckApplicera==='function'){const original=ckApplicera;ckApplicera=function(...args){const focus=maFocus(),result=original(...args);maMount();maRestoreFocus(focus);return result;};}
if(typeof BYGGDA!=='undefined'&&BYGGDA.cockpit){const original=BYGGDA.cockpit;BYGGDA.cockpit=async(...args)=>{await Promise.all([original(...args),maRead()]);maMount();};}
