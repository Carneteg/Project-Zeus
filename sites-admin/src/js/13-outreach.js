// ---------- Outreach campaign review ----------
const OUTREACH_SCHEMAS={"row":@contract("views/zeus_utskick_status.row.schema.json"),"avsandare.args":@contract("rpc/zeus_utskick_avsandare.args.schema.json"),"avsandare.response":@contract("rpc/zeus_utskick_avsandare.response.schema.json"),"granska.args":@contract("rpc/zeus_utskick_granska.args.schema.json"),"granska.response":@contract("rpc/zeus_utskick_granska.response.schema.json"),"pausa.args":@contract("rpc/zeus_utskick_pausa.args.schema.json"),"pausa.response":@contract("rpc/zeus_utskick_pausa.response.schema.json")};
let outreachReady=false,outreachRows=[],outreachSelected=null,outreachLoaded=0,outreachLoading=false,outreachEditing=false,outreachBusy=false,outreachUncertain=false,outreachGeneration=0;
const OUTREACH_STATUS={utkast:'Zeus skriver förslag',vantar_granskning:'Väntar på din granskning',aktiv:'Aktiv',pausad:'Pausad',avslutad:'Avslutad'};
function resetOutreach(){outreachReplies=[];outreachRepliesReady=false;outreachRepliesLoaded=0;outreachRepliesLoading=false;outreachReplyBusy.clear();outreachReplyUncertain.clear();$('outreachReplies').innerHTML='';$('outreachReplyMessage').textContent='';outreachReady=false;++outreachGeneration;outreachRows=[];outreachSelected=null;outreachLoaded=0;outreachEditing=false;outreachBusy=false;outreachUncertain=false;$('outreachList').innerHTML='';$('outreachDetail').innerHTML='';$('outreachMessage').textContent='';$('outreachCount').hidden=true;}
async function loadOutreach(force=false){
 if(!thinReady){$('outreachMessage').textContent='Utskicksstatus väntar på verifierad Zeus-anslutning. Kontrollera Kör och försök sedan igen.';return;}
 if(outreachLoading||(!force&&Date.now()-outreachLoaded<30000))return;
 outreachLoading=true;const generation=outreachGeneration;
 try{
  const rows=[];for(let start=0;;start+=500){const r=await sb.from("zeus_utskick_status").select('*').order('created_at',{ascending:false}).order('kampanj_id').range(start,start+499);if(generation!==outreachGeneration)return;if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(OUTREACH_SCHEMAS.row,x)))throw Error('read');rows.push(...r.data);if(r.data.length<500)break;}
  outreachReady=true;outreachRows=rows;outreachLoaded=Date.now();outreachUncertain=false;renderOutreach();
 }catch{if(generation===outreachGeneration){outreachReady=false;$('outreachDetail').querySelectorAll('button').forEach(b=>b.disabled=true);$('outreachMessage').textContent='Kampanjstatus kunde inte verifieras. Uppdatera innan du beslutar.';}}
 finally{outreachLoading=false;}
}
function renderOutreach(){
 renderOutreachCount();
 if(!outreachRows.some(r=>r.kampanj_id===outreachSelected)&&!outreachEditing&&!outreachBusy)outreachSelected=outreachRows[0]?.kampanj_id||null;
 $('outreachList').innerHTML=outreachRows.map(r=>`<button type="button" class="out-campaign" data-outreach-id="${esc(r.kampanj_id)}" aria-pressed="${r.kampanj_id===outreachSelected}"><strong>${esc(r.projekt)}</strong><div>${esc(OUTREACH_STATUS[r.status])}</div><small>${r.skickade} skickade · ${r.svar} svar · ${r.avregistrerade} avregistrerade</small></button>`).join('')||'<p>Inga kampanjer registrerade.</p>';
 if(outreachEditing||outreachBusy)return;
 if(!outreachRows.some(r=>r.kampanj_id===outreachSelected))outreachSelected=outreachRows[0]?.kampanj_id||null;
 const r=outreachRows.find(x=>x.kampanj_id===outreachSelected);if(!r){$('outreachDetail').innerHTML='';return;}
 const a=r.avsandare;
 let sender=a?`${esc(a.namn)} · ${esc(a.foretag)}<br>${esc(a.adress)}<br>${esc(a.doman)}`:r.status!=='avslutad'?'<form data-outreach-sender><label>Namn<input name="namn" required minlength="2"></label><label>Företag<input name="foretag" required minlength="2"></label><label>Postadress<input name="adress" required minlength="8"></label><label>Utskicksdomän<input name="doman" required></label><small>En separat domän, aldrig huvuddomänen</small><button type="submit">Spara avsändare</button></form>':'Ingen avsändare registrerad.';
 let html=`<section class="out-panel"><div class="out-info"><div><h3>Målgrupp</h3>${esc(r.malgrupp?.beskrivning||'–')}<p>Land: SE</p></div><div><h3>Avsändare</h3>${sender}</div></div><p>Budget ${thinMoney(r.budget_utskick_sek)}, förbrukat ${thinMoney(r.forbrukat_sek)} · Dagstak ${r.dagstak} mejl · ${r.mottagare} mottagare</p></section><div class="out-mails">`;
 html+=['Första mejlet','Uppföljning efter 3 dagar','Uppföljning efter 7 dagar'].map((t,i)=>`<div><h3>${t}</h3><pre><strong>${esc(r.utkast?.[i]?.amne||'–')}</strong>\n${esc(r.utkast?.[i]?.text||'–')}</pre></div>`).join('')+'</div>';
 if(r.status==='vantar_granskning')html+=`<section class="out-panel out-review"><h3>Granska första omgången</h3><p>Efter godkännandet skickar Zeus automatiskt inom budget och dagstak. Du kan pausa när som helst.</p><button data-outreach-action="approve" ${!a?'disabled':''}>Godkänn utskick</button><details><summary>Be om ändringar</summary><form data-outreach-change><label>Vad ska ändras?<textarea name="kommentar" required minlength="10"></textarea></label><button type="submit">Be om ändringar</button></form></details></section>`;
 if(r.status==='aktiv')html+=`<section class="out-panel"><h3>Godkänt</h3><p>${esc(r.granskad_at||'–')}</p><p>${esc(r.granskning_kommentar||'')}</p><button data-outreach-action="pause">Pausa utskick</button></section>`;
 if(r.status==='pausad')html+='<section class="out-panel"><button data-outreach-action="resume">Återuppta</button></section>';
 $('outreachDetail').innerHTML=html;
}
async function outreachWrite(name,args){
 if(!thinReady||!outreachReady||outreachBusy||outreachUncertain)return;
 const campaign=outreachRows.find(r=>r.kampanj_id===args.p_kampanj);if(!campaign)return;
 if(name==='granska'&&(campaign.status!=='vantar_granskning'||args.p_ok&&!campaign.avsandare))return;
 if(name==='pausa'&&campaign.status!==(args.p_pausa?'aktiv':'pausad'))return;
 if(name==='avsandare'&&(campaign.avsandare||campaign.status==='avslutad'))return;
 if(!schemaCheck(OUTREACH_SCHEMAS[name+'.args'],args)){$('outreachMessage').textContent='Kontrollera formulärets värden.';return;}
 outreachBusy=true;const generation=outreachGeneration;
 $('outreachDetail').querySelectorAll('button').forEach(b=>b.disabled=true);
 try{
  const r=await (name==='avsandare'?sb.rpc("zeus_utskick_avsandare",{p_kampanj:args.p_kampanj,p_namn:args.p_namn,p_foretag:args.p_foretag,p_adress:args.p_adress,p_doman:args.p_doman}):name==='granska'?sb.rpc("zeus_utskick_granska",{p_kampanj:args.p_kampanj,p_ok:args.p_ok,p_kommentar:args.p_kommentar}):sb.rpc("zeus_utskick_pausa",{p_kampanj:args.p_kampanj,p_pausa:args.p_pausa}));if(generation!==outreachGeneration)return;
  if(r.error){if(String(r.error.message||'').includes('zeus_spärr:')){$('outreachMessage').textContent=String(r.error.message).split('zeus_spärr:').slice(1).join('zeus_spärr:').trim();return;}throw Error('uncertain');}
  if(!schemaCheck(OUTREACH_SCHEMAS[name+'.response'],r.data)||r.data.kampanj_id!==args.p_kampanj||(name==='granska'&&r.data.status!==(args.p_ok?'aktiv':'utkast'))||(name==='pausa'&&r.data.status!==(args.p_pausa?'pausad':'aktiv')))throw Error('uncertain');
  outreachEditing=false;outreachBusy=false;outreachLoaded=0;await loadOutreach(true);$('outreachMessage').textContent='Ändringen är bekräftad.';
 }catch{if(generation!==outreachGeneration)return;outreachUncertain=true;$('outreachMessage').textContent='Oklart om ändringen sparades. Uppdatera status innan du försöker igen.';}
 finally{if(generation===outreachGeneration){outreachBusy=false;if(!outreachUncertain&&outreachReady){const r=outreachRows.find(x=>x.kampanj_id===outreachSelected);$('outreachDetail').querySelectorAll('button').forEach(b=>b.disabled=b.dataset.outreachAction==='approve'&&!r?.avsandare);}}}
}
$('outreachList').onclick=e=>{const id=e.target.closest('[data-outreach-id]')?.dataset.outreachId;if(!id||outreachBusy)return;if(outreachEditing&&!confirm('Byt kampanj och kasta osparad text?'))return;outreachEditing=false;outreachSelected=id;renderOutreach();};
$('outreachDetail').oninput=()=>{outreachEditing=true;};
$('outreachDetail').onclick=e=>{
 if(e.target.closest('summary,input,textarea'))outreachEditing=true;
 const action=e.target.closest('[data-outreach-action]')?.dataset.outreachAction;if(!action)return;
 const r=outreachRows.find(x=>x.kampanj_id===outreachSelected);if(!r)return;
 if(action==='approve'&&r.status==='vantar_granskning'&&r.avsandare&&confirm(`Godkänn utskick?\nMålgrupp: ${r.malgrupp?.beskrivning||'–'}\nAvsändare: ${r.avsandare.namn}, ${r.avsandare.foretag}, ${r.avsandare.adress}, ${r.avsandare.doman}\nBudget: ${r.budget_utskick_sek} kr\nDagstak: ${r.dagstak} mejl`))outreachWrite('granska',{p_kampanj:r.kampanj_id,p_ok:true,p_kommentar:null});
 if(action==='pause'&&r.status==='aktiv'&&confirm('Pausa utskick för kampanjen?'))outreachWrite('pausa',{p_kampanj:r.kampanj_id,p_pausa:true});
 if(action==='resume'&&r.status==='pausad')outreachWrite('pausa',{p_kampanj:r.kampanj_id,p_pausa:false});
};
$('outreachDetail').onsubmit=e=>{e.preventDefault();const r=outreachRows.find(x=>x.kampanj_id===outreachSelected);if(!r)return;const f=e.target;const val=n=>f.elements.namedItem(n).value.trim();if(f.hasAttribute('data-outreach-sender'))outreachWrite('avsandare',{p_kampanj:r.kampanj_id,p_namn:val('namn'),p_foretag:val('foretag'),p_adress:val('adress'),p_doman:val('doman')});if(f.hasAttribute('data-outreach-change')&&r.status==='vantar_granskning')outreachWrite('granska',{p_kampanj:r.kampanj_id,p_ok:false,p_kommentar:val('kommentar')});};
$('outreachRefresh').onclick=()=>{if(outreachBusy)return;if(outreachEditing&&!confirm('Uppdatera och kasta osparad text?'))return;outreachEditing=false;outreachLoaded=0;loadOutreach(true);};

const OUTREACH_REPLY_SCHEMAS={"row":@contract("views/zeus_utskick_svar_oppna.row.schema.json"),"args":@contract("rpc/zeus_utskick_svar_hanterad.args.schema.json"),"response":@contract("rpc/zeus_utskick_svar_hanterad.response.schema.json")};
let outreachReplies=[],outreachRepliesReady=false,outreachRepliesLoading=false,outreachRepliesLoaded=0;
const outreachReplyBusy=new Set(),outreachReplyUncertain=new Set();
function renderOutreachCount(){const n=outreachRows.filter(r=>r.status==='vantar_granskning').length+outreachReplies.length;$('outreachCount').textContent=String(n);$('outreachCount').hidden=!n;}
function renderOutreachReplies(){
 $('outreachReplies').innerHTML=outreachRepliesReady?(outreachReplies.map(r=>`<article class="out-panel"><strong>${esc(r.projekt)} · ${esc(r.foretag)}</strong><div>${esc(r.epost)}</div><p style="white-space:pre-wrap">${esc(r.utdrag)}</p>${typeof r.unibox_url==='string'&&r.unibox_url.startsWith('https://')?`<a href="${esc(r.unibox_url)}" target="_blank" rel="noopener noreferrer">Öppna tråden</a>`:''} <button data-outreach-reply="${esc(r.svar_id)}" ${outreachReplyBusy.has(r.svar_id)||outreachReplyUncertain.has(r.svar_id)?'disabled':''}>Hanterat</button></article>`).join('')||'<p>Inga öppna svar.</p>'):'<p>Svar kunde inte verifieras. Uppdatera innan du markerar något hanterat.</p>';
 renderOutreachCount();
}
async function loadOutreachReplies(force=false){
 if(!thinReady){$('outreachReplyMessage').textContent='Svar kan inte verifieras förrän Zeus-anslutningen är klar.';return;}
 if(outreachRepliesLoading||(!force&&Date.now()-outreachRepliesLoaded<30000))return;
 outreachRepliesLoading=true;const generation=outreachGeneration;
 try{const rows=[];for(let start=0;;start+=500){const r=await sb.from("zeus_utskick_svar_oppna").select('*').order('created_at',{ascending:false}).order('svar_id').range(start,start+499);if(generation!==outreachGeneration)return;if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(OUTREACH_REPLY_SCHEMAS.row,x)))throw Error('read');rows.push(...r.data);if(r.data.length<500)break;}outreachReplies=rows;outreachRepliesReady=true;outreachRepliesLoaded=Date.now();outreachReplyUncertain.clear();}
 catch{if(generation!==outreachGeneration)return;outreachRepliesReady=false;}
 finally{if(generation===outreachGeneration){outreachRepliesLoading=false;renderOutreachReplies();}}
}
async function outreachReplyHandled(id){
 if(!thinReady||!outreachRepliesReady||outreachReplyBusy.has(id)||outreachReplyUncertain.has(id)||!outreachReplies.some(r=>r.svar_id===id))return;
 const args={p_svar:id};if(!schemaCheck(OUTREACH_REPLY_SCHEMAS.args,args))return;
 const generation=outreachGeneration;outreachReplyBusy.add(id);renderOutreachReplies();
 try{const r=await sb.rpc("zeus_utskick_svar_hanterad",{p_svar:args.p_svar});if(generation!==outreachGeneration)return;
 if(r.error?.message?.includes('zeus_spärr:')){$('outreachReplyMessage').textContent=r.error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim();return;}
 if(r.error||!schemaCheck(OUTREACH_REPLY_SCHEMAS.response,r.data)||r.data.svar_id!==id)throw Error('unconfirmed');
 outreachRepliesLoaded=0;await loadOutreachReplies(true);$('outreachReplyMessage').textContent='Svaret är markerat som hanterat.';
 }catch{if(generation===outreachGeneration){outreachReplyUncertain.add(id);$('outreachReplyMessage').textContent='Oklart om ändringen sparades. Uppdatera svaren före ett nytt försök.';}}
 finally{if(generation===outreachGeneration){outreachReplyBusy.delete(id);renderOutreachReplies();}}
}
$('outreachReplies').onclick=e=>{const id=e.target.closest('[data-outreach-reply]')?.dataset.outreachReply;if(id)outreachReplyHandled(id);};
$('outreachRepliesRefresh').onclick=()=>loadOutreachReplies(true);

// ---------- End outreach campaign review ----------
// The command overview is a presentation layer over existing verified reads.
// It never makes a decision or triggers a new write.
let commandApprovalCount=null,commandActiveTasks=null,commandProjectRows=null;
function installCommandOverview(){
 const view=$('view-overview');if(!view||view.dataset.commandReady)return;
 view.dataset.commandReady='true';
 const first=view.querySelector(':scope > .card');
 const status=document.createElement('section');status.className='command-status';status.dataset.state='unknown';status.setAttribute('aria-label','Verifierad systemöversikt');
 status.innerHTML='<div><span class="command-kicker">Systemöversikt</span><h3 id="commandSystemTitle">Kontrollerar Zeus…</h3><p id="commandSystemDesc">Körläget visas först efter en lyckad kontroll.</p></div><div class="command-signals"><div><small>Köragent</small><strong id="commandRun">Kontrollerar…</strong></div><div><small>Datakontakt</small><strong id="commandSync">Kontrollerar…</strong></div><div><small>Zeus budget</small><strong id="commandBudget">Kontrollerar…</strong></div><div><small>Registrerad tid</small><strong id="commandTime">Kontrollerar…</strong></div></div>';
 const shortcuts=document.createElement('nav');shortcuts.className='command-shortcuts';shortcuts.setAttribute('aria-label','Snabböversikt');
 shortcuts.innerHTML='<a class="command-shortcut" href="#nextActionsTitle"><span class="label">Beslut som väntar</span><span class="arrow" aria-hidden="true">↗</span><strong id="commandDecisionNumber">Kontrollerar…</strong><span class="hint" id="commandDecisionHint">Beslutsköer och körvarningar</span></a><a class="command-shortcut" href="#card-tasks"><span class="label">Pågående arbete</span><span class="arrow" aria-hidden="true">↗</span><strong id="commandWorkNumber">Kontrollerar…</strong><span class="hint">Aktiva bland de 50 senaste uppdragen</span></a><a class="command-shortcut" href="#pengar"><span class="label">Budget denna månad</span><span class="arrow" aria-hidden="true">↗</span><strong id="commandBudgetNumber">Kontrollerar…</strong><span class="hint" id="commandBudgetHint">Zeus budget · se exakta poster</span></a>';
 const heading=document.createElement('div');heading.className='command-heading';heading.innerHTML='<h3>Arbetet just nu</h3><a href="#projects">Alla projekt ↗</a>';
 const project=document.createElement('section');project.className='command-project';project.setAttribute('aria-label','Projektöversikt');project.innerHTML='<div id="commandProjectContent" class="command-muted">Hämtar verifierad projektstatus…</div><a href="#projects">Öppna projekt ↗</a>';
 const work=document.createElement('div');work.className='command-work-grid';work.append(project,$('overviewResults').closest('.card'));
 const details=document.createElement('details');details.className='command-detail card';details.innerHTML='<summary>Fler statusvärden och uppdatera översikten</summary>';details.append(first);
 const next=document.createElement('section');next.className='ux-nasta card';next.setAttribute('aria-labelledby','nextActionsTitle');next.innerHTML='<h2 id="nextActionsTitle">Dina nästa åtgärder</h2><div id="nextActions" aria-live="polite"><p class="muted">Kontrollerar vad som väntar på dig…</p></div>';
 status.classList.add('ux-statusrad');
 view.prepend(next,status,shortcuts);
 $('attention').after(heading,work,details);
 updateCommandOverview();updateCommandProject();
}
function updateCommandOverview(){
 if(!$('commandSystemTitle'))return;
 const run=$('overviewRun').textContent.trim(),sync=$('syncStatus').textContent.trim(),budget=$('overviewBudget').textContent.trim(),time=$('overviewTime').textContent.trim();
 $('commandRun').textContent=run||'Status saknas';$('commandSync').textContent=sync||'Kontroll väntar';$('commandBudget').textContent=budget||'Budgetdata saknas';$('commandTime').textContent=time||'Tidsdata saknas';
 const online=(run==='Köragent online'||run==='Molnet startar vid behov'||run==='Molnet kör ett uppdrag')&&sync.startsWith('Kontakt med Zeus '),offline=run==='Köragent offline'||run==='Nödstopp aktiverat',error=sync.startsWith('Delvis uppdaterad')||sync.startsWith('Uppdateringen avbröts')||sync.startsWith('Anslutningsfel')||sync.startsWith('Viss status kunde inte')||sync.startsWith('Kunde inte')||sync.startsWith('Offline')||run==='Status kunde inte hämtas';
 const box=document.querySelector('.command-status');box.dataset.state=error?'error':offline?'offline':online?'online':'unknown';
 $('commandSystemTitle').textContent=error?'Kontrollen är ofullständig.':offline?'Zeus behöver uppmärksamhet.':online?'Zeus har kontakt.':'Körläget kontrolleras.';
 $('commandSystemDesc').textContent=error?'Några uppgifter kunde inte verifieras. Se Kör innan du drar slutsatser.':offline?'Molnet kör inte som förväntat. Öppna Kör för orsak och åtgärd.':online?'Molnet är aktiverat och datakontakten är verifierad. Beslut och externa åtgärder kräver fortsatt ditt godkännande.':'En sparad status är inte bevis på att arbetet kör just nu.';
 const pendingIdeas=ideaReady?ideaRows.filter(x=>x.status==='vantar_godkannande').length:null;
 const sammanf=beslutSammanfattning();$('commandDecisionNumber').textContent=sammanf.okanda.length&&!sammanf.total?'Okänt':sammanf.total+(sammanf.total===1?' beslut':' beslut');
 $('commandDecisionHint').textContent=sammanf.okanda.length?'Kunde inte kontrollera '+sammanf.okanda.join(', '):sammanf.total?'Se Dina nästa åtgärder överst':'Inga beslut väntar';renderNastaAtgarder();
 $('commandWorkNumber').textContent=commandActiveTasks==null?'Okänt':String(commandActiveTasks);
 const globalBudget=typeof PF==='undefined'?null:PF.budget;
 if(globalBudget&&globalBudget.cap_sek!=null&&Number.isFinite(Number(globalBudget.total_sek))&&Number.isFinite(Number(globalBudget.cap_sek))){$('commandBudgetNumber').textContent=thinMoney(globalBudget.total_sek);$('commandBudgetHint').textContent='Av '+thinMoney(globalBudget.cap_sek)+' · Zeus budget denna månad';}
 else{$('commandBudgetNumber').textContent='Okänt';$('commandBudgetHint').textContent='Budgetdata kan inte verifieras · se Kostnader';}
}
function updateCommandProject(){
 const host=$('commandProjectContent');if(!host)return;
 if(commandProjectRows===null){host.textContent='Projektstatus kan inte verifieras ännu.';return;}
 const row=commandProjectRows.find(r=>r.projekt_status==='aktiv')||commandProjectRows[0];
 if(!row){host.textContent='Inga projekt med körmandat ännu.';return;}
 host.innerHTML='<h3>'+esc(row.projekt)+'</h3><p>'+esc(projectDriftStatus(row))+' · '+esc(projectDriftBuild(row))+' · bygge '+projectDriftMoney(row.forbrukat_bygge_sek)+' av '+projectDriftMoney(row.budget_bygge_sek)+'</p>';
}
