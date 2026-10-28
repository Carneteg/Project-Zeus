// ---------- Overview from verified data ----------
let timeBusy=false,timeUncertain=false;
function renderTimeEntries(){const t=thinData.zeus_tidslogg;$('timeEntries').innerHTML=!t||t.error?'Tidsloggen kunde inte hämtas.':thinTable(['Datum','Minuter','Anteckning'],t.rows.map(r=>[esc(r.datum),esc(r.minuter),esc(r.vad||'')]));}
const DELIVERY_STATUS_LABELS={utvardering:'Utvärdering pågår',vantar_godkannande:'Väntar ditt godkännande',godkand:'Godkänd för bygge',bygge:'Bygge pågår',levererad:'Levererad',eskalerad:'Eskalering väntar på dig',stoppad:'Stoppad'};
const DELIVERY_ESC_LABELS={budget_slut:'Budgeten tog slut',ronder_slut:'Rondtaket nåddes',tester_roda:'Leveranstesterna är röda',godkannande_aterkallat:'Bygggodkännandet återkallades'};
const deliveryBusy=new Set();
function deliveryStatusLabel(s){return DELIVERY_STATUS_LABELS[s]||'Okänd status';}
function deliveryEscLabel(s){return DELIVERY_ESC_LABELS[s]||s||'Okänd fråga';}
function deliveryData(){return {orders:thinData.zeus_bestallning_status,escalations:thinData.zeus_eskaleringar_oppna,builds:thinData.zeus_bygg_status};}
function deliveryCard(row){
 const active=!['levererad','stoppad'].includes(row.status), approval=row.status==='vantar_godkannande'&&row.bedomning_id&&row.sha, start=row.status==='godkand'&&row.godkannande_id&&row.godkannande_status==='giltig', edit=['vantar_godkannande','eskalerad'].includes(row.status);
 const rounds=`${row.ronder||0} / ${row.ronder_max||'—'} ronder`,spent=thinMoney(row.forbrukat_sek);
 let html='<article class="task-card delivery-card"><div class="row" style="justify-content:space-between;gap:10px"><b>'+esc(row.titel||'Beställning')+'</b><span class="chip">'+esc(deliveryStatusLabel(row.status))+'</span></div><p class="muted">'+esc(rounds)+' · förbrukat '+esc(spent)+'</p>';
 if(row.utlatande_kod)html+='<p>Rådets rekommendation: <b>'+esc(row.utlatande_kod)+'</b>'+(row.sakerhet?' · säkerhet '+esc(row.sakerhet):'')+'</p>';
 if(row.godkannande_status)html+='<p>Bygggodkännande: <b>'+esc(row.godkannande_status==='giltig'?'giltigt':'återkallat')+'</b>'+(row.budget_sek!=null?' · budget '+esc(thinMoney(row.budget_sek)):'')+'</p>';
 if(row.branch||row.commit_sha)html+='<p>Leverans: '+esc(row.branch||'gren saknas')+' · '+esc(row.commit_sha||'commit saknas')+(row.tester_ok===true?' · tester gröna':row.tester_ok===false?' · tester röda':'')+'</p>';
 if(edit)html+='<details><summary>Ändra och starta ny granskningsrond</summary><div class="delivery-form"><label>Ny fråga<textarea data-field="edit" rows="3" minlength="10" maxlength="4000" placeholder="Vad ska rådet ompröva?"></textarea></label><button data-delivery-action="edit" data-id="'+esc(row.bestallning_id)+'">Starta ny rond</button></div></details>';
 if(approval)html+='<details open><summary>Godkänn exakt version</summary><div class="delivery-form"><p class="muted">Version '+esc(String(row.utlatande_version||'—'))+' · SHA '+esc(row.sha)+'</p><label>Omfattning<textarea data-field="scope" rows="3" minlength="10" maxlength="4000" placeholder="Vad ska byggas?"></textarea></label><label>Budget (kr)<input data-field="budget" type="number" min="0.01" max="500" step="0.01" value="'+esc(row.budget_sek!=null?row.budget_sek:'10')+'"></label><label>Motivering vid ÄNDRA/VÄNTA/STOPPA/OKLAR<textarea data-field="motivation" rows="2" maxlength="2000"></textarea></label><button data-delivery-action="approve" data-id="'+esc(row.bedomning_id)+'" data-sha="'+esc(row.sha)+'">Godkänn versionen</button></div></details>';
 if(start)html+='<details open><summary>Starta godkänt bygge</summary><div class="delivery-form"><label>Mål<textarea data-field="goal" rows="3" minlength="10" maxlength="4000" placeholder="Vad ska levereras?"></textarea></label><label>Budget för detta bygge (kr)<input data-field="budget" type="number" min="0.01" max="500" step="0.01" value="'+esc(row.budget_sek!=null?row.budget_sek:'10')+'"></label><button class="primary" data-delivery-action="start" data-id="'+esc(row.godkannande_id)+'">Starta bygge</button></div></details>';
 if(row.godkannande_id&&row.godkannande_status==='giltig')html+='<button data-delivery-action="revoke" data-id="'+esc(row.godkannande_id)+'">Återkalla bygggodkännande</button> ';
 if(active)html+='<button class="danger" data-delivery-action="stop" data-id="'+esc(row.bestallning_id)+'">Stoppa beställningen</button>';
 return html+'</article>';
}
function deliveryBuildCard(row){
 return '<article class="task-card"><div class="row" style="justify-content:space-between"><b>Version '+esc(row.version)+' · '+esc(row.utlatande_kod)+'</b><span class="chip">'+esc(row.godkannande_status==='giltig'?'Godkänd':'Ej godkänd')+'</span></div><p class="muted">SHA '+esc(row.sha)+' · '+esc(thinMoney(row.forbrukat_sek))+'</p><details><summary>Visa utlåtandet</summary><p class="full-text">'+esc(row.utlatande)+'</p></details></article>';
}
function deliveryEscalationCard(row){
 return '<article class="task-card"><b>'+esc(row.titel)+'</b><p><span class="chip">'+esc(deliveryEscLabel(row.kod))+'</span></p><p class="full-text">'+esc(row.fraga)+'</p><button data-delivery-action="continue" data-id="'+esc(row.eskalering_id)+'">Fortsätt enligt reglerna</button> <button class="danger" data-delivery-action="escalation-stop" data-id="'+esc(row.eskalering_id)+'">Stoppa</button></article>';
}
function bindDeliveryActions(){
 const host=$('deliveryStatus');if(!host)return;
 host.querySelectorAll('[data-delivery-action]').forEach(b=>b.onclick=()=>deliveryAction(b));
 if(host.addEventListener&&!host.dataset.editBound){
  host.dataset.editBound='1';
  const mark=()=>{host.dataset.editing=String(Date.now());};
  host.addEventListener('click',e=>{if(e.target&&e.target.closest&&e.target.closest('summary,textarea,input'))mark();});
  host.addEventListener('input',mark);
 }
}
// Editing pauses the redraw of the delivery list; an action, the refresh
// button or ten idle minutes resume it.
const DELIVERY_EDIT_MS=600000;
function deliveryEditing(host){const t=Number(host.dataset.editing||0);return t>0&&Date.now()-t<DELIVERY_EDIT_MS;}
function deliveryEditingDone(){const host=$('deliveryStatus');if(host)host.dataset.editing='';}
async function refreshDelivery(generation=thinGeneration){
 const result=await Promise.all(['zeus_bestallning_status','zeus_eskaleringar_oppna','zeus_bygg_status'].map(t=>thinRead(t)));
 if(generation!==thinGeneration)return;
 ['zeus_bestallning_status','zeus_eskaleringar_oppna','zeus_bygg_status'].forEach((t,i)=>thinData[t]=result[i]);
 renderDeliveryProgress();
}
async function deliveryAction(button){
 const action=button.dataset.deliveryAction,key=action+':'+button.dataset.id;
 if(deliveryBusy.has(key))return;
 const card=button.closest('.delivery-card,.task-card'),field=n=>card?.querySelector('[data-field="'+n+'"]')?.value.trim()||'';
 let rpc,args,schema,success;
 if(action==='approve'){
  const budget=Number(field('budget')),scope=field('scope'),motivation=field('motivation')||null,order=deliveryData().orders?.rows.find(r=>r.bedomning_id===button.dataset.id);
  args={p_bedomning_id:button.dataset.id,p_sha:button.dataset.sha,p_omfattning:scope,p_budget_sek:budget,p_motivering:motivation};
  if(order&&order.utlatande_kod!=='KÖR'&&!motivation){$('deliveryMessage').textContent='Motivering krävs när rådet inte rekommenderar KÖR.';return;}
  rpc='zeus_bygg_godkann';schema='zeus_bygg_godkann.response.schema';success='Versionen är godkänd. Starta bygget först efter att Styrelsen har gjort sin slutbedömning.';
 }else if(action==='edit'){
  args={p_id:button.dataset.id,p_fraga:field('edit')};rpc='zeus_bestallning_andra';schema='zeus_bestallning_andra.response.schema';success='En ny granskningsrond är startad.';
 }else if(action==='start'){
  args={p_godkannande_id:button.dataset.id,p_mal:field('goal'),p_budget_sek:Number(field('budget'))};rpc='zeus_bygg_starta';schema='zeus_bygg_starta.response.schema';success='Bygget är startat och följs under Beställningar och leveranser.';
 }else if(action==='revoke'){
  if(!confirm('Återkalla bygggodkännandet?'))return;args={p_godkannande_id:button.dataset.id};rpc='zeus_bygg_aterkalla';schema='zeus_bygg_aterkalla.response.schema';success='Bygggodkännandet är återkallat.';
 }else if(action==='stop'){
  if(!confirm('Stoppa beställningen för gott? En stoppad beställning kan inte återupptas; väntande arbete avbryts och en ny beställning behövs.'))return;args={p_id:button.dataset.id};rpc='zeus_bestallning_stoppa';schema='zeus_bestallning_stoppa.response.schema';success='Beställningen är stoppad.';
 }else if(action==='continue'||action==='escalation-stop'){
  args={p_id:button.dataset.id,p_svar:action==='continue'?'fortsatt':'stoppa',p_kommentar:null};rpc='zeus_eskalering_svara';schema='zeus_eskalering_svara.response.schema';success=action==='continue'?'Eskaleringen är besvarad.':'Beställningen är stoppad.';
 }
 if(!rpc||!schemaCheck(RPC_SCHEMAS[rpc+'.args.schema'],args)){if($('deliveryMessage'))$('deliveryMessage').textContent='Fyll i fälten enligt kontraktet.';return;}
 const generation=thinGeneration;deliveryBusy.add(key);button.disabled=true;if($('deliveryMessage'))$('deliveryMessage').textContent='Skickar ägarens beslut…';
 try{const {data,error}=await sb.rpc(rpc,args);if(generation!==thinGeneration)return;if(error||!schemaCheck(RPC_SCHEMAS[schema],data))throw new Error('unconfirmed');if($('deliveryMessage'))$('deliveryMessage').textContent=success;deliveryEditingDone();await refreshDelivery(generation);}
 catch{if(generation===thinGeneration&&$('deliveryMessage'))$('deliveryMessage').textContent='Beslutet kunde inte bekräftas. Uppdatera statusen innan du försöker igen.';}
 finally{deliveryBusy.delete(key);if(button.isConnected)button.disabled=false;}
}
function renderDeliveryProgress(){
 const d=deliveryData(),orders=d.orders&&!d.orders.error?d.orders.rows:[],escs=d.escalations&&!d.escalations.error?d.escalations.rows:[],builds=d.builds&&!d.builds.error?d.builds.rows:[];
 const council=thinData.zeus_rad_status,councilRows=council&&!council.error?council.rows:[],activeCouncils=councilRows.filter(r=>r.status!=='klar').length,endedCouncils=councilRows.filter(r=>r.status==='klar').length;
 const budget=typeof PF==='undefined'?null:PF.budget,budgetText=budget&&budget.cap_sek!=null?thinMoney(budget.total_sek)+' av '+thinMoney(budget.cap_sek)+' denna månad · hela Zeus':'Budgetdata saknas.';
 const councilSummary=!council||council.error?'Rådets status kunde inte hämtas.':councilRows.length?activeCouncils+' pågående råd · '+endedCouncils+' avslutade':'Inga råd startade ännu.';
 const visibleOrders=orders.filter(r=>r.status!=='stoppad');
 const summary=visibleOrders.length?visibleOrders.length+' beställning'+(visibleOrders.length===1?'':'ar')+' · '+visibleOrders.filter(r=>r.status==='levererad').length+' levererade · '+councilSummary:councilSummary+' · Inga beställningar ännu.';
 const process='<div class="process-steps" aria-label="Leveransflödet"><span>Förslag</span><span>Expertgranskningar och ronder</span><span>Styrelsen</span><span>Ditt versionsgodkännande</span><span>Bygge och leverans</span></div>';
 $('overviewGates').innerHTML=process+'<p>'+esc(summary)+'</p><p class="muted">Styrelsen är separat och manuell. Det äldre fristående rådsflödet är ännu inte anslutet till Styrelsen; status och leverans följs här. Zeus startar inget bygge utan ditt versionsbundna godkännande och budget.</p><p>'+esc(budgetText)+'</p><a href="#card-delivery">Följ beställningar och leveranser</a>';
 const host=$('deliveryStatus');if(!host)return;
 // The 5-second refresh must not wipe a form the owner is filling in (2026-10-15).
 if(deliveryEditing(host))return;
 let html=visibleOrders.map(deliveryCard).join('');if(escs.length)html+='<h3>Öppna eskaleringar</h3>'+escs.map(deliveryEscalationCard).join('');if(builds.length)html+='<h3>Frysta rådsversioner</h3>'+builds.slice(0,10).map(deliveryBuildCard).join('');
 host.innerHTML=html||'<p class="muted">Inga beställningar eller öppna eskaleringar. Lämna ett nytt förslag längst ner.</p>';bindDeliveryActions();
}
$('deliveryRefresh').onclick=()=>{deliveryEditingDone();refreshDelivery();};

function renderOverview(){
  renderTimeEntries();$('timeSave').disabled=!thinReady||timeBusy||timeUncertain;
  const globalBudget=typeof PF==='undefined'?null:PF.budget;
  $('overviewBudget').textContent=globalBudget && globalBudget.cap_sek != null ? thinMoney(globalBudget.total_sek)+' / '+thinMoney(globalBudget.cap_sek)+' · hela Zeus' : 'Budgetdata saknas';
  const time=thinData.zeus_agartid_vecka;
  const week=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
  const current=new Date(week+'T12:00:00Z');current.setUTCDate(current.getUTCDate()-((current.getUTCDay()+6)%7));
  const monday=current.toISOString().slice(0,10),weekRow=!time?.error&&time?.rows.find(r=>r.vecka===monday);
  $('overviewTime').textContent=time?.error?'Tidsdata saknas':weekRow?weekRow.minuter+' / 300 min denna vecka':'Ingen tid loggad denna vecka';
  updateCommandOverview();
  renderDeliveryProgress();
  const days=thinData.zeus_drift_dygn,checks={sjalvtester_ok:'Självtester',exekverare_ok:'Köragent',vaxel_ok:'Modellanrop',budget_ok:'Budget',felko_ok:'Fastnade uppdrag'};
  $('overviewStability').innerHTML=!days||days.error?'<p class="muted">Kördata saknas. Stabilitet är inte verifierad.</p>':thinTable(['Datum','Stabilt dygn','Villkor som återstår'],days.rows.map(r=>[esc(r.dag),r.stabil?'Ja':'Nej',Object.entries(checks).filter(([k])=>r[k]!==true).map(([k,label])=>esc(label)+(r[k]==null?' (saknar värde)':'')).join(', ')||'Alla uppfyllda']));
  const tests=thinData.zeus_selftest_logg,latest=new Map();
  if(tests&&!tests.error)for(const r of tests.rows)if(!latest.has(r.funktion))latest.set(r.funktion,r);
  $('overviewSelftests').innerHTML=!tests||tests.error?'Självtestdata saknas.':thinTable(['Kontroll','Godkända','Senast körd','Fel'],[...latest.values()].map(r=>[esc(r.funktion),esc(r.ok)+' / '+esc(r.totalt),esc(r.kord_at),esc(JSON.stringify(r.fel))]));
}


async function saveTime(){
 if(!thinReady||timeBusy||timeUncertain)return;
 const minutes=Number($('timeMinutes').value),note=$('timeNote').value.trim()||null,schema=VIEW_SCHEMAS.zeus_tidslogg;
 if(!schemaCheck(schema.properties.minuter,minutes)||note&&note.length>500){$('timeMessage').textContent='Ange 1–1440 hela minuter och högst 500 tecken.';return;}
 const generation=thinGeneration;timeBusy=true;$('timeSave').disabled=true;$('timeMessage').textContent='Sparar…';
 try{
  const {data,error}=await sb.from("zeus_tidslogg").insert({minuter:minutes,vad:note}).select('*').single();
  if(generation!==thinGeneration)return;
  if(error||!schemaCheck(schema,data)||data.minuter!==minutes||data.vad!==note)throw new Error('unconfirmed');
  $('timeMinutes').value='';$('timeNote').value='';$('timeMessage').textContent='Tiden är loggad.';
  const [log,weeks]=await Promise.all([thinRead('zeus_tidslogg'),thinRead('zeus_agartid_vecka')]);
  if(generation!==thinGeneration)return;thinData.zeus_tidslogg=log;thinData.zeus_agartid_vecka=weeks;renderOverview();
 }catch{if(generation!==thinGeneration)return;timeUncertain=true;$('timeMessage').textContent='Sparandet kunde inte bekräftas. Uppdatera och kontrollera senaste tidsloggen innan du loggar mer.';}
 finally{if(generation===thinGeneration){timeBusy=false;$('timeSave').disabled=!thinReady||timeUncertain;}}
}
$('timeLogForm').onsubmit=e=>{e.preventDefault();saveTime();};
$('timeVerify').onclick=async()=>{
 const generation=thinGeneration;if(!thinReady||timeBusy)return;const log=await thinRead('zeus_tidslogg');
 if(generation!==thinGeneration)return;thinData.zeus_tidslogg=log;renderTimeEntries();
 if(!log.error&&timeUncertain&&confirm('Kontrollera den senaste tidsloggen. Har du kontrollerat om posten redan finns och vill låsa upp formuläret för en ny post?')){timeUncertain=false;$('timeMessage').textContent='Formuläret upplåst. Ingen post skickades igen.';$('timeSave').disabled=!thinReady;}
};


$('overviewRefresh').onclick=()=>refreshAll();

// ---------- End overview ----------
// ---------- End thin v4 contract UI ----------

