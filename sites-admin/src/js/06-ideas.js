// ---------- Ideas v2: owner decisions ----------
let ideaRows=[],ideaReady=false,ideaLoading=false,ideaBusy=false,ideaUncertain=false,ideaEditing=false,ideaGeneration=0;
const IDEA_FIELDS={problem:'Problem',malgrupp:'Målgrupp',konkurrenter:'Konkurrenter',intaktsmodell:'Intäktsmodell',kostnad:'Kostnad',risker:'Risker',stoppvillkor:'Stoppvillkor'};
const IDEA_STATUS={analys:'Analyseras',vantar_godkannande:'Väntar på dig',godkand:'Godkänd',avslagen:'Avslagen'};
const IDEA_MANDAT={publicera:'Publicera',organiskt:'Marknadsföra organiskt',annonser:'Köpa annonser',salja:'Sälja och ta betalt',utskick:'Kalla utskick till företag'};
function resetIdeas(){ideaSelected=null;ideaLastRead=0;$('ideaDetail').innerHTML='';$('ideaCount').hidden=true;++ideaGeneration;ideaRows=[];ideaReady=false;ideaBusy=false;ideaUncertain=false;ideaLoading=false;ideaEditing=false;$('ideaList').innerHTML='';$('ideaHistoryList').innerHTML='';$('ideaHistory').hidden=true;$('ideaRejectedList').innerHTML='';$('ideaRejected').hidden=true;$('ideaMessage').textContent='';$('ideaBackend').textContent='Logga in för att hämta idéer.';$('ideaCreate').reset();$('ideaSubmit').disabled=true;ideaUploadReset();}
function renderIdeaAttention(){
 const host=$('ideaAttention');if(!host)return;
 if(!ideaReady){host.innerHTML='<p class="muted">Idébeslut kunde inte verifieras. <a href="#ideas">Öppna idévyn</a> för att försöka igen.</p>';updateCommandOverview();return;}
 const count=ideaRows.filter(x=>x.status==='vantar_godkannande').length;
 host.innerHTML=count?'<div class="decision-idea"><div><strong>'+count+' idé'+(count===1?'':'er')+' väntar på ditt beslut</strong><p>Se The boards bedömning och välj godkänn, mer research eller avslå.</p></div><a href="#ideas">Granska idéerna →</a></div>':'<p class="muted">Inga idéer väntar på beslut just nu.</p>';
 updateCommandOverview();
}
function ideaCanApprove(row){return ideaReady&&!ideaBusy&&!ideaUncertain&&row.status==='vantar_godkannande'&&/^[0-9a-f]{64}$/.test(row.board_sha||'')&&!!row.board_utlatande&&!!row.domare_utlatande;}
// 118: 3-5 kriterier, ett per rad, 10-300 tecken, inga dubbletter (samma regel som databasen).
function ideaCriteria(text){const k=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);if(k.length<3||k.length>5||k.some(x=>x.length<10||x.length>300)||new Set(k.map(x=>x.toLocaleLowerCase('sv-SE'))).size!==k.length)return null;return k;}
function ideaSafeUrl(value){try{const u=new URL(value);return ['http:','https:'].includes(u.protocol)?u.href:null;}catch{return null;}}
let ideaSelected=null,ideaLastRead=0;
function ideaMaxRounds(row=ideaRows.find(x=>x.ide_id===ideaSelected)){const v=row?.max_ronder;return Number.isInteger(v)&&v>0?v:null;}
function ideaCode(code,board=false){const en={'KÖR':'BUILD','ÄNDRA':'CHANGE','VÄNTA':'WAIT','STOPPA':'KILL'};return code?'<span class="idea-code code-'+({'KÖR':'go','ÄNDRA':'change','VÄNTA':'wait','STOPPA':'stop'}[code]||'wait')+'">'+esc(code)+(board&&en[code]?' ('+en[code]+')':'')+'</span>':'';}
function ideaPreview(text,missing,label){if(!text)return '<p>'+missing+'</p>';const lines=text.split('\n');return '<div class="idea-text">'+esc(lines.slice(0,6).join('\n'))+'</div><details><summary>'+label+'</summary><div class="idea-text">'+esc(text)+'</div></details>';}
// Only explicitly labelled findings from the frozen board summary count as an assessment.
function ideaAssessment(text){
 const lines=String(text||'').split(/\r?\n/),fields=[
  {label:'Effort',key:'EFFORT',values:['S','M','L'],full:{S:'Liten',M:'Medel',L:'Stor'}},
  {label:'Teknisk svårighet',key:'TEKNISK SVÅRIGHET',values:['LÅG','MEDEL','HÖG']},
  {label:'Affärspotential',key:'AFFÄRSPOTENTIAL',values:['LÅG','MEDEL','HÖG','OSÄKER']}
 ];
 return fields.map(f=>{
  const line=lines.find(l=>l.trim().toLocaleUpperCase('sv-SE').startsWith(f.key+':'));
  const m=line?.match(/^\s*[^:]+:\s*([^—–-]+?)\s*[—–-]\s*(.+?)\s*$/u);
  const value=m?.[1].trim().toLocaleUpperCase('sv-SE');
  return {label:f.label,value:f.values.includes(value)?(f.full?.[value]||value.toLocaleLowerCase('sv-SE')):null,reason:f.values.includes(value)?m[2].trim().slice(0,220):null};
 });
}
function ideaAssessmentCards(text,archived=false){
 const assessment=ideaAssessment(text),complete=assessment.every(x=>x.value);
 return '<div class="idea-assessment" aria-label="Insats, teknik och affär">'+assessment.map(x=>'<div class="idea-assessment-card"><span>'+esc(x.label)+'</span><strong>'+esc(x.value||'Saknas')+'</strong><p>'+esc(x.reason||'The board har inte angett en bedömning i detta utlåtande.')+'</p></div>').join('')+'</div>'+(complete?'':'<p class="idea-assessment-note">'+(archived?'Äldre utlåtanden saknar ibland dessa bedömningar. Inga nivåer har räknats fram i efterhand.':'Bedömningar som saknas fylls inte i automatiskt. Läs hela utlåtandet eller be om en ny analysrond.')+'</p>');
}
function ideaCard(row){
 const decision=ideaCanApprove(row),max=ideaMaxRounds(row),disabled=ideaBusy||ideaUncertain||!ideaReady?' disabled':'';
 const owner=String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT'),against=!owner&&['STOPPA','ÄNDRA','VÄNTA','OKLAR'].includes(row.board_kod);
 const demand=row.kort.efterfragan.map(e=>{const url=ideaSafeUrl(e.url);return '<div>'+esc(e.belagg)+' — '+(url?'<a href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">'+esc(e.kalla||url)+'</a>':'–')+'</div>';}).join('');
 const boardMissing=row.domare_kod?'The board arbetar.':'The board väntar på Domaren';
 const boardBrief=row.board_utlatande?row.board_utlatande.slice(0,280)+(row.board_utlatande.length>280?'…':''):boardMissing;
 let out='<div data-idea-id="'+esc(row.ide_id)+'" data-board-sha="'+esc(row.board_sha||'')+'"><section class="idea-panel idea-overview"><div class="idea-heading"><h2>'+esc(row.titel)+'</h2><span class="idea-state state-'+esc(row.status)+'">'+esc(IDEA_STATUS[row.status])+'</span></div><p class="muted">Rond '+row.ronder+' av högst '+(max??'–')+' · '+esc(row.kalla==='tobias'?'Din idé':row.kalla==='github'?'GitHub':'Bevakning')+'</p><p class="idea-lead">'+esc(row.kort.problem)+'</p></section>';
 out+='<section class="idea-panel idea-review'+(row.status==='vantar_godkannande'?' idea-decision':'')+'"><h3>Bedömning och beslut</h3><div class="idea-review-status"><span>The board '+(ideaCode(row.board_kod,true)||'–')+(row.board_sakerhet?' · '+esc(row.board_sakerhet):'')+'</span><span>Domaren '+(ideaCode(row.domare_kod)||'–')+'</span></div><p class="idea-board-brief">'+esc(boardBrief)+'</p>'+(row.board_utlatande?ideaAssessmentCards(row.board_utlatande):'<p class="idea-assessment-note">Effort, teknisk svårighet och affärspotential visas när The board har gjort sin bedömning.</p>')+'<details class="idea-full-verdicts"><summary>Läs hela bedömningen</summary><div class="idea-verdicts"><section class="idea-panel"><h3>Domaren</h3><div class="idea-text">'+(row.domare_utlatande?esc(row.domare_utlatande):'Domaren arbetar.')+'</div></section><section class="idea-panel idea-board"><h3>The board</h3><div class="idea-text">'+(row.board_utlatande?esc(row.board_utlatande):boardMissing)+'</div></section></div></details>';
 if(row.status==='vantar_godkannande')out+=(owner?'<p class="idea-assessment-note">Du gick vidare utan The boards utlåtande. Godkännandet gäller ditt eget beslut.</p>':against?'<p class="idea-assessment-note">The board rekommenderar '+esc(row.board_kod)+'. Du kan ändå godkänna idén; beslutet är ditt.</p>':'')+'<div class="idea-decision-form"><div class="row" style="justify-content:space-between"><h3>Ditt beslut</h3><span>Gäller The boards version '+esc(row.board_version??'–')+'</span></div><div class="idea-budgets">'+[['bygge','Bygge'],['verktyg','Verktyg'],['annonser','Annonser'],['utskick','Utskick']].map(([k,l])=>'<label>'+l+' (kr)<input data-idea-budget="'+k+'" type="number" min="0" max="99999999.99" step="0.01" value="0" required></label>').join('')+'</div><label>Acceptanskriterier (3–5, ett per rad)<textarea data-idea-kriterier rows="4" maxlength="1600" required placeholder="Ett mätbart kriterium per rad, till exempel: Köpknappen leder till Stripe"></textarea></label><label>Designreferens (valfri https-länk)<input data-idea-designref type="url" maxlength="2000" placeholder="https://"></label><p class="muted">Kriterierna och referensen låses i mandatet före bygget. Granskaren prövar varje kriterium och underkänner bygget om något inte är uppfyllt.</p><p data-idea-field-error role="status"></p><fieldset><legend>Zeus får</legend>'+Object.entries(IDEA_MANDAT).map(([k,l])=>'<label><input type="checkbox" data-idea-mandat="'+k+'"> '+l+'</label>').join('')+'</fieldset><label>Kommentar (valfritt)<textarea data-idea-comment maxlength="2000" rows="2"></textarea></label><div class="row idea-action-row"><button data-idea-action="approve"'+(!decision?' disabled':disabled)+'>'+(against?'Godkänn ändå':'Godkänn')+'</button><button data-idea-action="research-open"'+(!decision||max===null||row.ronder>=max?' disabled':disabled)+'>Mer research</button><button data-idea-action="reject"'+disabled+'>Avslå</button></div><div data-idea-research hidden><label>Vad ska utredas?<textarea data-idea-question minlength="10" maxlength="1000" rows="3"></textarea></label><button data-idea-action="research"'+(!decision||max===null||row.ronder>=max?' disabled':disabled)+'>Mer research</button></div></div>';
 if(row.status==='analys'){
  const boardFailed=['failed','cancelled','aborted'].includes(row.board_uppdrag_status);
  if(boardFailed)out+='<div class="idea-owner-panel"><h4>The board kunde inte bedöma idén</h4><p>Skills och Domaren är klara, men The boards uppdrag '+(row.board_uppdrag_status==='failed'?'misslyckades':'avbröts')+'. Välj hur du vill gå vidare.</p><div class="row idea-action-row">'+(row.board_uppdrag_i_felko&&row.board_uppdrag_status==='failed'?'<button data-idea-action="board-retry"'+disabled+'>Kör The board igen</button>':'')+(row.domare_utlatande?'<button data-idea-action="override-open"'+disabled+'>Gå vidare utan The board</button>':'')+'<button data-idea-action="reject"'+disabled+'>Avslå</button></div><div data-idea-override hidden><label>Varför går du vidare utan The board? (20–2 000 tecken)<textarea data-idea-motivering minlength="20" maxlength="2000" rows="3"></textarea></label><p class="muted">Motiveringen sparas som ditt beslut i stället för The boards utlåtande. Sedan godkänner du som vanligt med budget och acceptanskriterier.</p><button data-idea-action="override"'+disabled+'>Spara mitt beslut</button></div></div>';
  else out+='<div class="idea-decision-form"><h3>Analysen pågår</h3><p>Skills, Domaren och The board arbetar. Du kan avslå idén nu; den flyttas då till Avslagna.</p><button data-idea-action="reject"'+disabled+'>Avslå idé</button></div>';
 }
 if(row.status==='godkand')out+='<div class="idea-decision-form"><h3>Godkänd</h3><p>Bygge: '+thinMoney(row.budget_bygge_sek)+' · Verktyg: '+thinMoney(row.budget_verktyg_sek)+' · Annonser: '+thinMoney(row.budget_annonser_sek)+' · Utskick: '+thinMoney(row.budget_utskick_sek)+'</p><p>Zeus får: '+esc((row.mandat||[]).map(x=>IDEA_MANDAT[x]).join(', ')||'–')+'</p>'+(Array.isArray(row.acceptanskriterier)&&row.acceptanskriterier.length?'<h4>Låsta acceptanskriterier</h4><ol class="idea-criteria">'+row.acceptanskriterier.map(k=>'<li>'+esc(k)+'</li>').join('')+'</ol>':'<p class="muted">Inga låsta acceptanskriterier (godkänd före 118).</p>')+(ideaSafeUrl(row.designreferens||'')?'<p>Designreferens: <a href="'+esc(ideaSafeUrl(row.designreferens))+'" target="_blank" rel="noopener noreferrer">'+esc(row.designreferens)+'</a></p>':'')+(row.project_id?'<a href="#projects">Till projektet</a><section class="systemkarta"><h4>Systemkarta</h4><div data-systemkarta="'+esc(row.project_id)+'"><p class="muted">Hämtar systemkartan…</p></div></section>':'')+'</div>';
 if(row.status==='avslagen')out+='<div class="idea-owner-panel"><h4>Avslagen</h4><p>Du kan återuppta idén eller radera den permanent. Radering tar bort idén, The boards utlåtanden och det uppladdade underlaget; kostnaderna för analysen finns kvar.</p><div class="row idea-action-row"><button data-idea-action="reopen"'+disabled+'>Återuppta</button><button class="idea-danger" data-idea-action="delete"'+disabled+'>Radera permanent</button></div></div>';
 out+='</section><details class="idea-panel idea-context"><summary>Visa idékort och källor</summary>'+(row.kalla==='github'?'<p>Repo: '+(ideaSafeUrl(row.kort.github?.repo)?'<a href="'+esc(ideaSafeUrl(row.kort.github.repo))+'" target="_blank" rel="noopener noreferrer">'+esc(row.kort.github.repo)+'</a>':'–')+' · Licens: '+esc(row.kort.github?.licens||'–')+' · Trend: '+esc(row.kort.github?.trend||'–')+'</p>':'')+'<div class="idea-facts">'+[['problem','Problem'],['malgrupp','Målgrupp'],['intaktsmodell','Intäktsmodell'],['efterfragan','Belagd efterfrågan'],['konkurrenter','Konkurrenter'],['kostnad','Kostnad'],['risker','Risker'],['stoppvillkor','Stoppvillkor']].map(([k,l])=>'<div><h3>'+l+'</h3>'+(k==='efterfragan'?demand:esc(row.kort[k]||'–'))+'</div>').join('')+'</div></details></div>';
 return out;
}
function renderIdeas(force=false){
 $('ideaSubmit').disabled=!ideaReady||ideaBusy||ideaUncertain;
 const count=ideaReady?ideaRows.filter(x=>x.status==='vantar_godkannande').length:0;$('ideaCount').textContent=String(count);$('ideaCount').hidden=count===0;
 if(ideaEditing&&!force)return;
 const active=ideaRows.filter(x=>x.status==='analys'||x.status==='vantar_godkannande'),decided=ideaRows.filter(x=>x.status==='godkand'),rejected=ideaRows.filter(x=>x.status==='avslagen');
 if(![...active,...decided,...rejected].some(x=>x.ide_id===ideaSelected))ideaSelected=active[0]?.ide_id||decided[0]?.ide_id||null;
 const previousCard=$('ideaDetail').querySelector('[data-idea-id]'),sameCard=previousCard?.dataset.ideaId===ideaSelected;
 const verdictOpen=sameCard&&!!previousCard.querySelector('.idea-full-verdicts[open]'),contextOpen=sameCard&&!!previousCard.querySelector('.idea-context[open]');
 const listCard=row=>'<button class="idea-list-card '+(row.ide_id===ideaSelected?'selected':'')+'" data-idea-select="'+esc(row.ide_id)+'" aria-pressed="'+(row.ide_id===ideaSelected)+'"><span class="idea-list-top"><span>'+esc(row.kalla==='tobias'?'Din idé':row.kalla==='github'?'GitHub':'Bevakning')+'</span><span class="idea-state state-'+esc(row.status)+'">'+esc(IDEA_STATUS[row.status])+'</span></span><strong>'+esc(row.titel)+'</strong><span class="row">'+(row.domare_kod?'<span>Domaren: '+ideaCode(row.domare_kod)+'</span>':'')+(row.board_kod?'<span>The board: '+ideaCode(row.board_kod)+'</span>':'')+'</span></button>';
 $('ideaList').innerHTML=active.length?active.map(listCard).join(''):'<p>'+(ideaReady?'Inga aktiva idéer.':'–')+'</p>';
 $('ideaHistory').hidden=!decided.length;$('ideaHistoryCount').textContent=String(decided.length);$('ideaHistoryList').innerHTML=decided.map(listCard).join('');
 if(decided.some(x=>x.ide_id===ideaSelected)&&!active.length)$('ideaHistory').open=true;
 $('ideaRejected').hidden=!rejected.length;$('ideaRejectedCount').textContent=String(rejected.length);$('ideaRejectedList').innerHTML=rejected.map(listCard).join('');
 if(rejected.some(x=>x.ide_id===ideaSelected))$('ideaRejected').open=true;
 const selected=ideaRows.find(x=>x.ide_id===ideaSelected);$('ideaDetail').innerHTML=selected?ideaCard(selected):'';
 if(verdictOpen)$('ideaDetail').querySelector('.idea-full-verdicts').open=true;
 if(contextOpen)$('ideaDetail').querySelector('.idea-context').open=true;
 if(selected?.status==='godkand'&&selected.project_id&&typeof loadSystemkarta==='function')loadSystemkarta(selected.project_id);
}
async function loadIdeas(manual=false,force=false){
 if(!manual&&!force&&Date.now()-ideaLastRead<30000)return ideaReady;
 if(ideaLoading||ideaBusy)return false;
 if(manual&&ideaEditing&&!confirm('Uppdatera listan och kasta osparade beslutsfält? Din nya idé behålls.'))return false;
 const generation=ideaGeneration;ideaLoading=true;ideaLastRead=Date.now();
 try{
  const rows=[];let offset=0,total=null;
  do{const r=await sb.from('zeus_ide_status').select('*',{count:'exact'}).order('created_at',{ascending:false}).order('ide_id',{ascending:false}).range(offset,offset+199);
   if(generation!==ideaGeneration)return false;
   if(r.error||!Array.isArray(r.data)||!Number.isInteger(r.count)||r.data.some(x=>!schemaCheck(IDEA_SCHEMAS.row,x)))throw new Error('unavailable');
   if(total!==null&&r.count!==total)throw new Error('changed');total=r.count;
   if(!r.data.length&&offset<total)throw new Error('incomplete');rows.push(...r.data);offset+=r.data.length;
  }while(offset<total);
  if(new Set(rows.map(x=>x.ide_id)).size!==rows.length)throw new Error('changed');
  ideaRows=rows;ideaReady=true;ideaLastRead=Date.now();renderIdeaAttention();
  if(manual){ideaEditing=false;if(ideaUncertain&&confirm('Listan är nu hämtad. Har du kontrollerat om den tidigare åtgärden redan genomförts? Gör inget nytt försök om statusen fortfarande är oklar.'))ideaUncertain=false;}
  $('ideaUploadSend').disabled=!ideaUploadOpen()||ideaUploadBusy||ideaUploadUncertain;loadIdeaUploads();$('ideaBackend').textContent=rows.filter(x=>x.status==='vantar_godkannande').length+' idé(er) väntar på ditt beslut. Idéer som analyseras kan avslås direkt. Skills, Domaren och sist The board bedömer varje idé.';
  renderIdeas(manual);return true;
 }catch{if(generation===ideaGeneration){ideaReady=false;renderIdeaAttention();$('ideaBackend').textContent='Idéflödet kunde inte hämtas. Migration 073/074 kan saknas i drift, eller anslutningen är bruten. Inga beslut kan skickas.';renderIdeas(manual);}return false;}
 finally{if(generation===ideaGeneration)ideaLoading=false;}
}
function ideaCreateArgs(){
 const form=$('ideaCreate'),kort={};
 for(const k of Object.keys(IDEA_FIELDS))kort[k]=form.elements[k].value.trim();
 kort.efterfragan=[{belagg:form.elements.belagg.value.trim(),kalla:form.elements.kalla.value.trim(),url:form.elements.url.value.trim()}];
 return {p_titel:form.elements.titel.value.trim(),p_kort:kort,p_bevakning_task:null};
}
async function ideaWrite(rpc,args,id,expected,success){
 if(ideaBusy||ideaUncertain||!ideaReady||!schemaCheck(IDEA_SCHEMAS[rpc+'.args'],args))return false;
 const generation=ideaGeneration;ideaBusy=true;$('ideaSubmit').disabled=true;
 document.querySelectorAll('[data-idea-action]').forEach(b=>b.disabled=true);
 $('ideaMessage').textContent='Skickar…';
 try{const r=await (rpc==='zeus_ide_skapa'?sb.rpc("zeus_ide_skapa",{p_titel:args.p_titel,p_kort:args.p_kort,p_bevakning_task:args.p_bevakning_task}):rpc==='zeus_ide_godkann_kriterier'?sb.rpc("zeus_ide_godkann_kriterier",{p_ide:args.p_ide,p_board_sha:args.p_board_sha,p_budget_bygge_sek:args.p_budget_bygge_sek,p_budget_verktyg_sek:args.p_budget_verktyg_sek,p_budget_annonser_sek:args.p_budget_annonser_sek,p_budget_utskick_sek:args.p_budget_utskick_sek,p_mandat:args.p_mandat,p_acceptanskriterier:args.p_acceptanskriterier,p_designreferens:args.p_designreferens,p_kommentar:args.p_kommentar}):sb.rpc("zeus_ide_besluta",{p_ide:args.p_ide,p_beslut:args.p_beslut,p_kommentar:args.p_kommentar}));if(generation!==ideaGeneration)return false;
  if(r.error?.message?.includes('zeus_spärr:')){const message=r.error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,1000);$('ideaMessage').textContent=message;if(message.includes('senaste utlåtande')){ideaEditing=false;ideaReady=false;ideaLastRead=0;setTimeout(()=>loadIdeas(false,true),0);}return false;}
  if(r.error||!schemaCheck(IDEA_SCHEMAS[rpc+'.response'],r.data)||(id&&r.data.ide_id!==id)||r.data.status!==expected||(rpc==='zeus_ide_godkann_kriterier'&&(Math.abs(r.data.budget_sek-args.p_budget_bygge_sek-args.p_budget_verktyg_sek-args.p_budget_annonser_sek-args.p_budget_utskick_sek)>0.001||JSON.stringify([...r.data.mandat].sort())!==JSON.stringify([...args.p_mandat].sort()))))throw new Error('unconfirmed');
  $('ideaMessage').textContent=success;ideaEditing=false;ideaReady=false;return true;
 }catch{if(generation===ideaGeneration){ideaUncertain=true;$('ideaMessage').textContent='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera idélistan och kontrollera status före ett nytt försök. Automatisk omsändning är avstängd.';}return false;}
 finally{if(generation===ideaGeneration){ideaBusy=false;renderIdeas();document.querySelectorAll('[data-idea-action]').forEach(b=>{if(ideaEditing){const r=ideaRows.find(x=>x.ide_id===b.closest('[data-idea-id]')?.dataset.ideaId),a=b.dataset.ideaAction,m=ideaMaxRounds();b.disabled=ideaUncertain||!ideaReady||!r||(a==='approve'&&!ideaCanApprove(r))||(['research','research-open'].includes(a)&&(m===null||r.ronder>=m));}});}}
}
// 122: ägarens beslut utanför det vanliga flödet. Varje åtgärd bekräftas, svaret
// prövas mot kontraktet och ett obekräftat svar skickas aldrig om automatiskt.
async function ideaOwnerAction(action,row,card){
 let rpc,args,check,success,ask;
 if(action==='board-retry'){if(!row.board_uppdrag_id||!row.board_uppdrag_i_felko)return;rpc='zeus_felko_atgard';args={p_task_id:row.board_uppdrag_id,p_atgard:'kor_igen'};ask='Kör The board igen för '+row.titel+'?\nEtt nytt modellanrop debiteras.';success='The board körs igen. Idén går till Väntar på dig när utlåtandet är klart.';check=d=>d==='kor_igen';}
 else if(action==='override'){const m=card.querySelector('[data-idea-motivering]').value.trim();if(m.length<20||m.length>2000){$('ideaMessage').textContent='Skriv en motivering på 20–2 000 tecken.';return;}rpc='zeus_ide_board_overstyr';args={p_ide:row.ide_id,p_motivering:m};ask='Gå vidare med '+row.titel+' utan The boards utlåtande?\nDin motivering sparas som beslutet. Du godkänner sedan budget och acceptanskriterier som vanligt.';success='Ditt beslut är sparat. Fyll i budget och acceptanskriterier för att godkänna.';check=d=>d.ide_id===row.ide_id&&d.status==='vantar_godkannande';}
 else if(action==='reopen'){if(row.status!=='avslagen')return;rpc='zeus_ide_ateruppta';args={p_ide:row.ide_id};ask='Återuppta '+row.titel+'?';success='Idén är återupptagen.';check=d=>d.ide_id===row.ide_id&&['vantar_godkannande','analys'].includes(d.status);}
 else if(action==='delete'){if(row.status!=='avslagen')return;rpc='zeus_ide_radera';args={p_ide:row.ide_id};ask='Radera '+row.titel+' permanent?\nIdén, The boards utlåtanden och det uppladdade underlaget tas bort och kan inte återställas. Kostnaderna för analysen finns kvar i kostnadsuppföljningen.';success='Idén är raderad.';check=d=>d.ide_id===row.ide_id&&d.raderad===true;}
 else return;
 const schemas=rpc==='zeus_felko_atgard'?[RPC_SCHEMAS['zeus_felko_atgard.args.schema'],RPC_SCHEMAS['zeus_felko_atgard.response.schema']]:[IDEA_SCHEMAS[rpc+'.args'],IDEA_SCHEMAS[rpc+'.response']];
 if(ideaBusy||ideaUncertain||!ideaReady||!schemaCheck(schemas[0],args)||!confirm(ask))return;
 const generation=ideaGeneration;ideaBusy=true;document.querySelectorAll('[data-idea-action]').forEach(b=>b.disabled=true);$('ideaMessage').textContent='Skickar…';
 let done=false;
 try{
  const r=await sb.rpc(rpc,args);if(generation!==ideaGeneration)return;
  if(r.error?.message?.includes('zeus_spärr:')){$('ideaMessage').textContent=r.error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,1000);return;}
  if(r.error||!schemaCheck(schemas[1],r.data)||!check(r.data))throw new Error('unconfirmed');
  let msg=success;
  if(action==='delete'&&r.data.filer.length){const rm=await sb.storage.from(IDEA_UPLOAD_BUCKET).remove(r.data.filer);if(rm.error)msg+=' Filen kunde inte tas bort ur lagringen; den ligger kvar privat.';}
  $('ideaMessage').textContent=msg;ideaEditing=false;if(action==='delete')ideaSelected=null;done=true;
 }catch{if(generation===ideaGeneration){ideaUncertain=true;$('ideaMessage').textContent='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera idélistan och kontrollera status före ett nytt försök. Automatisk omsändning är avstängd.';}}
 finally{if(generation===ideaGeneration){ideaBusy=false;renderIdeas(true);}}
 if(done)await loadIdeas(false,true);
}
async function ideaAction(button){
 const card=button.closest('[data-idea-id]'),row=ideaRows.find(x=>x.ide_id===card?.dataset.ideaId),action=button.dataset.ideaAction;
 if(!row||!ideaReady||ideaBusy||ideaUncertain)return;
 if(action==='override-open'){card.querySelector('[data-idea-override]').hidden=false;ideaEditing=true;return;}
 if(['board-retry','override','reopen','delete'].includes(action)){await ideaOwnerAction(action,row,card);return;}
 if(action==='research-open'){if(!ideaCanApprove(row)||ideaMaxRounds()===null||row.ronder>=ideaMaxRounds())return;card.querySelector('[data-idea-research]').hidden=false;ideaEditing=true;return;}
 const field=s=>card.querySelector(s);
 let rpc='zeus_ide_besluta',args={p_ide:row.ide_id},expected,success;
 if(action==='approve'){
  if(!ideaCanApprove(row)||card.dataset.boardSha!==row.board_sha){$('ideaMessage').textContent='Utlåtandet har ändrats. Uppdatera och läs den nya versionen.';return;}
  const budgets=['bygge','verktyg','annonser','utskick'].map(k=>{const v=field('[data-idea-budget="'+k+'"]').value.trim();return v===''?NaN:Number(v);});
  const mandat=[...card.querySelectorAll('[data-idea-mandat]:checked')].map(n=>n.dataset.ideaMandat);
  const kriterier=ideaCriteria(field('[data-idea-kriterier]').value),designref=field('[data-idea-designref]').value.trim()||null;
  if(!kriterier||designref!==null&&(!/^https:\/\/\S+$/.test(designref)||designref.length>2000)){field('[data-idea-field-error]').textContent='Skriv 3–5 acceptanskriterier, ett per rad, 10–300 tecken vardera och utan dubbletter. Designreferensen är valfri men ska vara en https-länk.';return;}
  if(budgets.some(v=>!Number.isFinite(v)||v<0||v>99999999.99||Math.abs(v*100-Math.round(v*100))>0.00001)||mandat.includes('annonser')&&budgets[2]<=0||mandat.includes('utskick')&&budgets[3]<=0){field('[data-idea-field-error]').textContent='Ange alla fyra budgetbelopp (0 går bra), högst två decimaler. Annonser och kalla utskick kräver en egen budget större än 0.';return;}
  args={p_ide:row.ide_id,p_board_sha:card.dataset.boardSha,p_budget_bygge_sek:budgets[0],p_budget_verktyg_sek:budgets[1],p_budget_annonser_sek:budgets[2],p_budget_utskick_sek:budgets[3],p_mandat:mandat,p_acceptanskriterier:kriterier,p_designreferens:designref,p_kommentar:field('[data-idea-comment]').value.trim()||null};rpc='zeus_ide_godkann_kriterier';expected='godkand';success='Godkännandet är sparat för exakt denna version, budget och mandat.';
  if(!confirm((['STOPPA','ÄNDRA','VÄNTA','OKLAR'].includes(row.board_kod)&&!String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT')?'The board rekommenderar '+row.board_kod+'. Du godkänner ändå.\n\n':'')+'Godkänn '+row.titel+'?\nTotal budget: '+thinMoney(budgets.reduce((a,b)=>a+b,0))+'\nMandatet kan inte ändras i efterhand.\nBygge: '+thinMoney(budgets[0])+'\nVerktyg: '+thinMoney(budgets[1])+'\nAnnonser: '+thinMoney(budgets[2])+'\nUtskick: '+thinMoney(budgets[3])+'\nMandat: '+(mandat.map(x=>IDEA_MANDAT[x]).join(', ')||'inga externa handlingar')+'\nAcceptanskriterier (låses):\n'+kriterier.map((k,n)=>(n+1)+'. '+k).join('\n')+(designref?'\nDesignreferens: '+designref:'')+'\nVersion '+row.board_version+' · '+row.board_sha))return;
 }else if(action==='research'){
  const question=field('[data-idea-question]').value.trim();if(!ideaCanApprove(row)||ideaMaxRounds()===null||row.ronder>=ideaMaxRounds()||question.length<10||question.length>1000){$('ideaMessage').textContent='Invänta The board och skriv en fråga på 10–1 000 tecken.';return;}
  args.p_beslut='mer_research';args.p_kommentar=question;expected='analys';success='En ny analysrond har startats med din fråga.';
 }else if(action==='reject'){
  if(!['analys','vantar_godkannande'].includes(row.status)||!confirm('Avslå '+row.titel+'? Idén flyttas till Avslagna. Där kan du återuppta eller radera den.'))return;
  args.p_beslut='avslagen';args.p_kommentar=null;expected='avslagen';success='Idén är avslagen och visas under Avslagna.';
 }else return;
 if(await ideaWrite(rpc,args,row.ide_id,expected,success)){if(action==='reject'||action==='approve')ideaSelected=null;await loadIdeas(false,true);}
}
$('ideaDetail').addEventListener('input',()=>{ideaEditing=true;});
$('ideaDetail').addEventListener('click',e=>{if(e.target.closest('input,textarea'))ideaEditing=true;const b=e.target.closest('[data-idea-action]');if(b)ideaAction(b);});
function selectIdea(e){const b=e.target.closest('[data-idea-select]');if(!b||ideaBusy||b.dataset.ideaSelect===ideaSelected)return;if(ideaEditing&&!confirm('Byt idé och kasta osparade beslutsfält?'))return;ideaSelected=b.dataset.ideaSelect;ideaEditing=false;renderIdeas(true);}
$('ideaList').addEventListener('click',selectIdea);
$('ideaHistoryList').addEventListener('click',selectIdea);
$('ideaRejectedList').addEventListener('click',selectIdea);
$('ideaOwn').onclick=()=>{$('ideaUpload').querySelector('input[name=source][value=file]').checked=true;ideaUploadMode();$('ideaOwnForm').scrollIntoView({block:'start',behavior:'smooth'});$('ideaFile').click();};

$('ideaRefresh').onclick=()=>loadIdeas(true);
$('ideaCreate').onsubmit=async e=>{e.preventDefault();if(ideaBusy||ideaUncertain||!ideaReady)return;const args=ideaCreateArgs();
 if(!schemaCheck(IDEA_SCHEMAS['zeus_ide_skapa.args'],args)||JSON.stringify(args.p_kort).length>20000||args.p_kort.efterfragan.some(x=>!ideaSafeUrl(x.url))){$('ideaMessage').textContent='Fyll i idékortet och minst en källa: https://adress | källans namn | belägg (minst tre tecken).';return;}

 if(await ideaWrite('zeus_ide_skapa',args,null,'analys','Idén är mottagen och analyseras av alla aktiva skills, Domaren och The board.')){$('ideaCreate').reset();$('ideaManual').open=false;await loadIdeas(false,true);}
};
// ---------- End ideas v2 ----------

let refreshTimer = null, liveTimer = null, refreshing = false, liveRefreshing = false, bootGeneration = 0;
// Only a real sign-in, sign-out or account change restarts the page. A token
// refresh, or the same user signing in again when the tab regains focus, must
// not hide the app, close forms or show the login (2026-10-15).
let accessRetries = 0, bootedUserId = null;
function authEventNeedsBoot(event, session) {
  if (event === "SIGNED_OUT" || event === "USER_UPDATED") return true;
  return event === "SIGNED_IN" && (session?.user?.id || null) !== bootedUserId;
}
async function boot() {
  const generation = ++bootGeneration;
  clearInterval(refreshTimer); clearInterval(liveTimer);
  const { data: { session } } = await sb.auth.getSession();
  if (generation !== bootGeneration) return;
  $("login").classList.toggle("hidden", !!session);
  $("app").classList.add("hidden");
  $("signout").classList.toggle("hidden", !session);
  $("who").textContent = session?.user.email || "";
  if (!session) { closeDetail();closeDialog("reportModal");closeDialog("boardModal"); resetKeys(); resetThin(); PF.budget=null;commandApprovalCount=null;commandActiveTasks=null;commandProjectRows=null;$('overviewRun').textContent='Väntar på inloggning';$('syncStatus').textContent='Inte ansluten';updateCommandOverview();updateCommandProject();return; }
  const access = await sb.rpc("is_admin");
  if (generation !== bootGeneration) return;
  if (access.error) {
    // A network hiccup is not a logout (2026-10-15): keep the session and retry.
    $("login").classList.add("hidden");
    $("syncStatus").textContent = "Kunde inte kontrollera åtkomst – försöker igen";
    if (accessRetries++ < 6) setTimeout(() => { if (generation === bootGeneration) boot(); }, 5000);
    return;
  }
  accessRetries = 0;
  if (access.data !== true) {
    bootedUserId = null;
    closeDetail(); resetKeys(); resetThin();
    $("login").classList.remove("hidden");
    $("loginmsg").textContent = "Kontot saknar administratörsåtkomst till Zeus.";
    return;
  }
  bootedUserId = session.user.id;
  $("app").classList.remove("hidden");
  $("password").value = "";
  await refreshAll();
  if (generation !== bootGeneration) return;
  refreshTimer = setInterval(() => { if (!document.hidden) refreshAll(); }, 5000);
  liveTimer = setInterval(async () => {
    if (document.hidden || liveRefreshing || resolveView(location.hash).view!=='tasks') return;
    liveRefreshing = true;
    try { await loadLive(); } catch { $("syncStatus").textContent = "Liveanslutningen bröts — försöker igen"; }
    finally { liveRefreshing = false; }
  }, 2000);
}

// Owner-only operational contract (107). Never infer OK from a successful HTTP request.
const DRIFT_PARTS={worker:'Worker',commit:'Kodversion',migrationer:'Migrationer',verifierad_korning:'Verifierad körning',deployment:'Publicering',sjalvtester:'Nattens självtester'};
const DRIFT_STATES={konfigurerad:'Konfigurerad',ok:'OK',inaktuell:'Inaktuell',fel:'Fel',saknas:'Saknas'};
let driftStatusData=null,driftStatusError='',driftStatusLoading=false,driftStatusEpoch=0;
function validDriftStatus(d){
 if(!d||d.version!==1||!Number.isFinite(Date.parse(d.genererad_at))||!d.granser||d.granser.version!==1||!d.sammanfattning||!Array.isArray(d.delar)||d.delar.length<6)return false;
 const limits={puls_s:120,rapport_min:15,commit_olika_min:15,migrationer_h:24,korning_d:7,deployment_d:7,sjalvtester_h:36};
 if(Object.entries(limits).some(([k,v])=>d.granser[k]!==v))return false;
 if(d.delar.some(r=>!r||!Object.hasOwn(DRIFT_PARTS,r.del)||!Object.hasOwn(DRIFT_STATES,r.lage)||!r.varde||typeof r.varde!=='object'||Array.isArray(r.varde)||typeof r.detalj!=='string'||r.detalj.length>500||typeof r.kalla!=='string'||r.kalla.length>200||!(r.kontrollerad_at===null||typeof r.kontrollerad_at==='string'&&Number.isFinite(Date.parse(r.kontrollerad_at)))))return false;
 if(Object.keys(DRIFT_PARTS).some(k=>!d.delar.some(r=>r.del===k)))return false;
 return Object.keys(DRIFT_STATES).every(k=>Number.isInteger(d.sammanfattning[k])&&d.sammanfattning[k]>=0&&d.sammanfattning[k]===d.delar.filter(r=>r.lage===k).length);
}
function driftTime(t){return t?new Date(t).toLocaleString('sv-SE',{timeZone:'Europe/Stockholm'}):'Aldrig kontrollerad';}
function driftValues(r){
 const v=r.varde,lines=[];
 if(r.del==='worker')lines.push(['Worker',v.namn],['Version',v.version],['Puls',v.puls?driftTime(v.puls):null]);
 if(r.del==='commit')lines.push(['Worker',v.namn],['Önskad',v.onskad],['Faktisk',v.faktisk]);
 if(r.del==='migrationer')lines.push(['Önskade',v.onskade],['Loggade',v.korda],['Saknade',Array.isArray(v.saknas)?v.saknas.join(', '):null]);
 if(r.del==='verifierad_korning')lines.push(['Steg',v.steg],['Utfall',v.utfall],['Commit',v.commit]);
 if(r.del==='deployment'){lines.push(['Projekt',v.slug],['Adress',v.url],['Commit',v.commit]);if(v.aterstallning)lines.push(['Återställning',v.aterstallning.status],['Målcommit',v.aterstallning.mal_commit],['Återställd commit',v.aterstallning.commit]);}
 if(r.del==='sjalvtester')lines.push(['Röda',v.roda],['Testsviter',v.totalt]);
 return lines.filter(([,v])=>v!==null&&v!==undefined&&v!=='').map(([k,v])=>'<div>'+esc(k)+': <code>'+esc(v)+'</code></div>').join('');
}
function renderDriftStatus(){
 $('driftStatusRefresh').disabled=driftStatusLoading;
 $('driftStatusMessage').textContent=driftStatusError||(driftStatusLoading?'Hämtar driftstatus…':driftStatusData?'Rapport genererad '+driftTime(driftStatusData.genererad_at)+' (Stockholm).':'Väntar på inloggning.');
 $('driftStatusMessage').classList.toggle('drift-stale',!!driftStatusError);
 $('driftStatusSummary').innerHTML=driftStatusData?Object.entries(DRIFT_STATES).map(([k,label])=>'<span class="drift-badge drift-'+k+'">'+esc(label)+': '+driftStatusData.sammanfattning[k]+'</span>').join(''):'';
 $('driftStatusTable').innerHTML=driftStatusData?thinTable(['Del','Läge','Senast kontrollerad','Resultat'],driftStatusData.delar.map(r=>['<b>'+esc(DRIFT_PARTS[r.del])+'</b>','<span class="drift-badge drift-'+r.lage+'">'+esc(DRIFT_STATES[r.lage])+'</span>',esc(driftTime(r.kontrollerad_at)),'<div class="drift-detail">'+esc(r.detalj)+driftValues(r)+'<small class="muted">Källa: '+esc(r.kalla)+'</small></div>'])):'';
}
function resetDriftStatus(){++driftStatusEpoch;driftStatusData=null;driftStatusError='';driftStatusLoading=false;renderDriftStatus();}
async function loadDriftStatus(){
 if(driftStatusLoading||!bootedUserId)return;
 const epoch=driftStatusEpoch;driftStatusLoading=true;renderDriftStatus();
 try{const {data,error}=await sb.rpc('zeus_driftstatus');if(epoch!==driftStatusEpoch)return;
  if(error||!validDriftStatus(data))throw new Error();driftStatusData=data;driftStatusError='';
 }catch{if(epoch===driftStatusEpoch)driftStatusError='Driftstatus kunde inte verifieras. Kontrollera anslutning och ägarbehörighet.'+(driftStatusData?' Tabellen visar föregående rapport och kan vara inaktuell.':' Ingen status visas som OK.');
 }finally{if(epoch===driftStatusEpoch){driftStatusLoading=false;renderDriftStatus();}}
}
$('driftStatusRefresh').onclick=()=>loadDriftStatus();

async function refreshReadStatus(view){
 if(!thinWorkspace)return false;
 const tables={
 overview:['zeus_rad_status','zeus_bestallning_status','zeus_eskaleringar_oppna','zeus_bygg_status','zeus_agartid_vecka','zeus_tidslogg'],
 tasks:['zeus_rad_status','zeus_bestallning_status','zeus_eskaleringar_oppna','zeus_bygg_status'],
 projects:['zeus_workspace_oversikt'],
 operations:['zeus_felko','zeus_drift_dygn','zeus_selftest_logg'],
 settings:['zeus_vaxel_statistik','zeus_vaxel_log','zeus_vaxel_rekommendation','zeus_modell_godkannande','zeus_model_prices_idag']
 }[view]||[];
 const generation=thinGeneration;
 const result=await Promise.all(tables.map(async table=>[table,await thinRead(table)]));
 if(generation!==thinGeneration)return false;
 for(const [table,resultRow]of result)thinData[table]=resultRow;
 renderThin(true);
 return result.every(([,r])=>!r.error);
}
async function refreshAll(){
 if(refreshing||document.hidden)return;
 refreshing=true;const generation=bootGeneration,view=resolveView(location.hash).view;
 try{
   const health=await sb.from('agent_workers').select('id').limit(1);
   if(generation!==bootGeneration)return;
   if(!thinLoaded)await Promise.all([loadThin(),loadKeys()]);
   if(generation!==bootGeneration)return;
   const loaders={
    overview:[loadWorkers,loadApprovals,loadTasks,loadSchedules,loadAttention,loadPortfolio,loadIdeas,loadBlockers],
    tasks:[loadTasks,loadLive],
    projects:[loadPortfolio,loadReports],
    costs:[loadCosts],
    operations:[loadWorkers,loadSchedules,loadDriftStatus],
    settings:[loadKeys],
    outreach:[loadOutreach,loadOutreachReplies],
    ideas:[loadIdeas],
    archive:[loadArchive]
   }[view]||[];
   const [loadResults,statusOk]=await Promise.all([Promise.allSettled(loaders.map(fn=>fn())),refreshReadStatus(view)]);
   if(generation!==bootGeneration||resolveView(location.hash).view!==view)return;
   const checked=!health.error&&statusOk&&loadResults.every(r=>r.status==='fulfilled');
   $('syncStatus').textContent=(checked?'Kontakt med Zeus ':'Delvis uppdaterad · kontrollera Drift · ')+new Date().toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm'});
   updateCommandOverview();
 }catch{
   if(generation===bootGeneration)$('syncStatus').textContent='Uppdateringen avbröts — data kan vara gamla';
   updateCommandOverview();
 }finally{refreshing=false;}
}

async function loadAttention() {
  const el = $("attentionBody");
  try {
    const count = (q) => q.then(r => { if(r.error) throw r.error; return r.count ?? 0; });
    const [approvals, pendingTasks, workersRes, waitingRes] = await Promise.all([
      count(sb.from("agent_approvals").select("id", { count: "exact", head: true }).eq("status", "pending")),
      count(sb.from("agent_tasks").select("id", { count: "exact", head: true }).in("status", ["pending", "claimed"])),
      sb.from("agent_workers").select("name, enabled, last_seen_at"),
      sb.rpc("schedules_waiting_for_worker"),
    ]);

    if (workersRes.error || waitingRes.error) throw workersRes.error || waitingRes.error;
    commandApprovalCount=approvals;updateCommandOverview();
    const rows = [];

    // System self-diagnosis first: explain WHY things may look empty.
    const workers = workersRes.data || [];
    const w = workers[0];
    if (w) {
      const secs = w.last_seen_at ? Math.round((Date.now() - new Date(w.last_seen_at).getTime()) / 1000) : null;
      const online = secs !== null && secs < 90;
      if (!w.enabled) {
        rows.push(`<div>🛑 <b>Nödstoppen är PÅ</b> — inget körs förrän du aktiverar workern igen.</div>`);
      } else if (!online) {
        const ago = secs === null ? "okänt hur länge" : secs > 7200 ? Math.round(secs / 3600) + " tim" : Math.round(secs / 60) + " min";
        rows.push(`<div>⚠️ <b>Workern är offline</b> (${esc(String(ago))})${pendingTasks ? ` — <b>${pendingTasks}</b> uppdrag väntar i kön` : ""}. Kontrollera datorn och exekveraren under Drift. Köade uppdrag körs när förutsättningarna är uppfyllda.</div>`);
      }
    }

    // Schedules held back because the worker runs older code. They start
    // by themselves after a restart — nothing failed, nothing was lost.
    const waiting = (waitingRes && waitingRes.data) || [];
    if (waiting.length) {
      rows.push(`<div style="margin-top:${rows.length ? "8px" : "0"}">⏸️ <b>${waiting.length} schema väntar på omstart av workern</b> — ${esc(waiting.map(w => w.name).join(", "))}. De avbryts rent i stället för att misslyckas halvvägs, och kör av sig själva när workern är igång med ny kod.</div>`);
    }

    // What needs a decision from the owner.
    const needs = [];
    if (approvals) needs.push(`<a href="#card-approvals" style="color:var(--accent)"><b>${approvals}</b> godkännande${approvals > 1 ? "n" : ""}</a>`);
    if (needs.length) {
      rows.push(`<div style="margin-top:${rows.length ? "8px" : "0"}">👉 Väntar på dig: ${needs.join(" · ")}</div>`);
    }

    if (!rows.length) {
      rows.push(`<div class="muted">Workern är igång och inget godkännande väntar. Driftens blockerare står under Kräver åtgärd.</div>`);
    }
    el.innerHTML = rows.join("");
  } catch (e) {
    commandApprovalCount=null;updateCommandOverview();
    el.innerHTML = `<span class="muted">${esc(e.message || String(e))}</span>`;
  }
}

