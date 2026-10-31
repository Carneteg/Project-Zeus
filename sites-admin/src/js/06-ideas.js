// ---------- Ideas v2: owner decisions ----------
let ideaRows=[],ideaReady=false,ideaLoading=false,ideaBusy=false,ideaUncertain=false,ideaEditing=false,ideaGeneration=0;
const IDEA_FIELDS={problem:'Problem',malgrupp:'Målgrupp',konkurrenter:'Konkurrenter',intaktsmodell:'Intäktsmodell',kostnad:'Kostnad',risker:'Risker',stoppvillkor:'Stoppvillkor'};
const IDEA_STATUS={analys:'Analyseras',vantar_godkannande:'Väntar på dig',godkand:'Godkänd',avslagen:'Avslagen'};
const IDEA_MANDAT={publicera:'Publicera',organiskt:'Marknadsföra organiskt',annonser:'Köpa annonser',salja:'Sälja och ta betalt',utskick:'Kalla utskick till företag'};
function resetIdeas(){ideaSelected=null;ideaLastRead=0;$('ideaDetail').innerHTML='';$('ideaCount').hidden=true;++ideaGeneration;ideaRows=[];ideaReady=false;ideaBusy=false;ideaUncertain=false;ideaLoading=false;ideaEditing=false;$('ideaList').innerHTML='';$('ideaTabs').innerHTML='';ideaTab=null;ideaTabValdAvAnvandaren=false;$('ideaMessage').textContent='';$('ideaBackend').textContent='Logga in för att hämta idéer.';$('ideaCreate').reset();$('ideaSubmit').disabled=true;ideaUploadReset();}
function renderIdeaAttention(){
 const host=$('ideaAttention');if(!host)return;
 if(!ideaReady){host.innerHTML='<p class="muted">Idébeslut kunde inte verifieras. <a href="#ideas">Öppna idévyn</a> för att försöka igen.</p>';updateCommandOverview();return;}
 const count=ideaRows.filter(x=>x.status==='vantar_godkannande').length;
 host.innerHTML=count?'<div class="decision-idea"><div><strong>'+count+' idé'+(count===1?'':'er')+' väntar på ditt beslut</strong><p>Se Styrelsens bedömning och välj godkänn, mer research eller avslå.</p></div><a href="#ideas">Granska idéerna →</a></div>':'<p class="muted">Inga idéer väntar på beslut just nu.</p>';
 updateCommandOverview();
}
function ideaCanApprove(row){return ideaReady&&!ideaBusy&&!ideaUncertain&&row.status==='vantar_godkannande'&&/^[0-9a-f]{64}$/.test(row.board_sha||'')&&!!row.board_utlatande&&!!row.domare_utlatande;}
// 118: 3-5 kriterier, ett per rad, 10-300 tecken, inga dubbletter (samma regel som databasen).
function ideaCriteria(text){const k=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);if(k.length<3||k.length>5||k.some(x=>x.length<10||x.length>300)||new Set(k.map(x=>x.toLocaleLowerCase('sv-SE'))).size!==k.length)return null;return k;}
// Förslag på acceptanskriterier ur Styrelsens utlåtande (Tobias 2026-10-31: "kan denna göras enklare?").
// Nästa tester och stoppvillkor blir klickbara rader; texten ändras inte och kan redigeras i rutan.
const IDEA_KRITERIE_STANDARD=['Kostnaden överstiger aldrig den godkända budgeten','Inga siffror eller prestandapåståenden publiceras utan källa eller mätning'];
function ideaKriterieForslag(text){
 const ut=[],kort=t=>{t=t.replace(/\s+/g,' ').trim().replace(/[.;]+$/,'');if(t.length<=300)return t;const k=t.slice(0,300),p=k.lastIndexOf('. ');return p>=60?k.slice(0,p):k.slice(0,297).trimEnd()+'…';};
 for(const rad of String(text||'').split(/\r?\n/).map(x=>x.trim())){
  const m=rad.match(/^(nästa\s+\d*\s*tester|stoppvillkor)[^:]*:\s*(.+)$/i);if(!m)continue;
  const stopp=/^stopp/i.test(m[1]);
  const delar=stopp?m[2].split(/;\s*/):m[2].split(/\s*\(\d+\)\s*/);
  for(const d of delar){const t=kort(d);if(t.length>=10)ut.push(stopp?kort('Stoppa om '+t.charAt(0).toLowerCase()+t.slice(1)):t);}
 }
 for(const t of IDEA_KRITERIE_STANDARD)ut.push(t);
 const sett=new Set();return ut.filter(t=>{const k=t.toLocaleLowerCase('sv-SE');if(sett.has(k))return false;sett.add(k);return true;});
}
// Klartext om rutan: hur många rader och vad som saknas, i stället för ett fel först vid Godkänn.
function ideaKriterieStatus(text){
 const k=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
 if(!k.length)return 'Inga kriterier valda ännu. Välj i minst tre rullgardiner.';
 const kort=k.findIndex(x=>x.length<10),lang=k.findIndex(x=>x.length>300),dubb=k.findIndex((x,i)=>k.findIndex(y=>y.toLocaleLowerCase('sv-SE')===x.toLocaleLowerCase('sv-SE'))!==i);
 if(kort>=0)return 'Ett eget kriterium är kortare än 10 tecken.';
 if(lang>=0)return 'Ett eget kriterium är längre än 300 tecken.';
 if(dubb>=0)return 'Kriterium '+(dubb+1)+' är valt två gånger.';
 if(k.length<3)return k.length+' av minst 3 kriterier. Välj '+(3-k.length)+' till.';
 if(k.length>5)return k.length+' kriterier; högst 5. Ta bort '+(k.length-5)+'.';
 return k.length+' kriterier, klart att godkänna.';
}
const IDEA_KRITERIE_RADER=5;
// Rullgardiner i stället för fritext (Tobias 2026-10-31: "snarare hellre drop downs"). Rad 1–3 krävs, 4–5 valfria.
function ideaKriterieValHtml(forslag){
 let ut='';for(let i=0;i<IDEA_KRITERIE_RADER;i++){
  ut+='<div class="idea-kriterie-rad"><label>Kriterium '+(i+1)+(i>=3?' (valfritt)':'')+'<select data-idea-kriterie-val="'+i+'"><option value="">'+(i>=3?'– Inget –':'– Välj –')+'</option>'+forslag.map((t,n)=>'<option value="f'+n+'">'+esc(t)+'</option>').join('')+'<option value="egen">Skriv eget…</option></select></label><input data-idea-kriterie-egen="'+i+'" maxlength="300" placeholder="Skriv ett mätbart kriterium (10–300 tecken)" hidden><p class="idea-kriterie-vald" data-idea-kriterie-text="'+i+'" hidden></p></div>';
 }
 return ut;
}
// Bygger den dolda rutan av valen, så valideringen (ideaCriteria) och RPC:n är desamma.
function ideaKriterieSync(card,forslag){
 const rader=[];for(let i=0;i<IDEA_KRITERIE_RADER;i++){const sel=card.querySelector('[data-idea-kriterie-val="'+i+'"]'),eg=card.querySelector('[data-idea-kriterie-egen="'+i+'"]');if(!sel)continue;
  if(eg)eg.hidden=sel.value!=='egen';
  const t=sel.value==='egen'?(eg?.value||'').trim():sel.value.startsWith('f')?forslag[Number(sel.value.slice(1))]||'':'';if(t)rader.push(t);
  const vt=card.querySelector('[data-idea-kriterie-text="'+i+'"]');if(vt){vt.textContent=sel.value.startsWith('f')?t:'';vt.hidden=!vt.textContent;}}
 const ta=card.querySelector('[data-idea-kriterier]');if(ta)ta.value=rader.join('\n');
}
function ideaSafeUrl(value){try{const u=new URL(value);return ['http:','https:'].includes(u.protocol)?u.href:null;}catch{return null;}}
let ideaSelected=null,ideaLastRead=0;
function ideaMaxRounds(row=ideaRows.find(x=>x.ide_id===ideaSelected)){const v=row?.max_ronder;return Number.isInteger(v)&&v>0?v:null;}
function ideaCode(code,board=false){const en={'KÖR':'BUILD','ÄNDRA':'CHANGE','VÄNTA':'WAIT','STOPPA':'KILL'};return code?'<span class="idea-code code-'+({'KÖR':'go','ÄNDRA':'change','VÄNTA':'wait','STOPPA':'stop'}[code]||'wait')+'">'+esc(code)+(board&&en[code]?' ('+en[code]+')':'')+'</span>':'';}
function ideaPreview(text,missing,label){if(!text)return '<p>'+missing+'</p>';const lines=text.split('\n');return '<div class="idea-text">'+esc(lines.slice(0,6).join('\n'))+'</div><details><summary>'+label+'</summary><div class="idea-text">'+esc(text)+'</div></details>';}
// Only explicitly labelled findings from the frozen board summary count as an assessment.
function ideaAssessment(text){
 const lines=String(text||'').split(/\r?\n/),fields=[
  {label:'Arbetsinsats',key:'EFFORT',values:['S','M','L'],full:{S:'Liten',M:'Medel',L:'Stor'}},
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
 return '<div class="idea-assessment" aria-label="Arbetsinsats, teknik och affär">'+assessment.map(x=>'<div class="idea-assessment-card"><span>'+esc(x.label)+'</span><strong>'+esc(x.value||'Saknas')+'</strong><p>'+esc(x.reason||'Styrelsen har inte angett en bedömning i detta utlåtande.')+'</p></div>').join('')+'</div>'+(complete?'':'<p class="idea-assessment-note">'+(archived?'Äldre utlåtanden saknar ibland dessa bedömningar. Inga nivåer har räknats fram i efterhand.':'Bedömningar som saknas fylls inte i automatiskt. Läs hela utlåtandet eller be om en ny analysrond.')+'</p>');
}
// UX P0: Styrelsens ekonomi visas ordagrant ur utlåtandet, skild från din budget. Inga belopp
// räknas om eller fylls i; flera olika totalbelopp i texten markeras före godkännandet.
function ideaBoardEkonomi(text){
 const rader=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
 const budget=rader.filter(r=>/^(föreslagen\s+)?budget\b/i.test(r)),stopp=rader.filter(r=>/^stopp(villkor|gräns)\b/i.test(r));
 const totaler=new Set();
 for(const r of [...budget,...stopp]){for(const m of r.matchAll(/(?:totalt?|max(?:imalt)?|högst|totalkostnad)[^0-9]{0,24}([0-9][0-9  ]*)\s*kr|([0-9][0-9  ]*)\s*kr\s*(?:totalt|totalkostnad|i\s+total)/gi)){const v=(m[1]||m[2]).replace(/[  ]/g,'');totaler.add(v);}}
 return {budget,stopp,totaler:[...totaler]};
}
const IDEA_STANDARD_BUDGET_SEK=500;
const IDEA_BUDGET_POSTER=[['bygge','Bygge'],['verktyg','Verktyg'],['annonser','Annonser'],['utskick','Utskick']];
function ideaBudgetVarden(card){return IDEA_BUDGET_POSTER.map(([k])=>{const v=card.querySelector('[data-idea-budget="'+k+'"]')?.value.trim()??'';return v===''?NaN:Number(v);});}
function ideaUpdateSummary(card,row){
 const sum=card.querySelector('[data-idea-summary]');if(!sum)return;
 const b=ideaBudgetVarden(card),ok=b.every(v=>Number.isFinite(v)&&v>=0),total=ok?b.reduce((a,c)=>a+c,0):null;
 const mandat=[...card.querySelectorAll('[data-idea-mandat]:checked')].map(n=>IDEA_MANDAT[n.dataset.ideaMandat]);
 const k=ideaCriteria(card.querySelector('[data-idea-kriterier]')?.value),totEl=card.querySelector('[data-idea-total]');
 if(totEl)totEl.textContent=ok?thinMoney(total):'Fyll i alla fyra posterna (0 går bra)';
 sum.innerHTML='<li><strong>Version:</strong> '+esc(row.board_version??'–')+(String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT')?' (ditt beslut utan Styrelsen)':' av Styrelsens utlåtande')+'</li><li><strong>Total budget:</strong> '+(ok?esc(thinMoney(total)):'ej ifylld')+'</li><li><strong>Zeus får:</strong> '+esc(mandat.join(', ')||'inga externa handlingar')+'</li><li><strong>Acceptanskriterier:</strong> '+(k?k.length+' st, låses i mandatet':'3–5 behövs (steg 2)')+'</li>';
 const ks=card.querySelector('[data-idea-kriterie-status]');if(ks){ks.textContent=ideaKriterieStatus(card.querySelector('[data-idea-kriterier]')?.value);ks.dataset.ok=k?'1':'0';}
 const btn=card.querySelector('[data-idea-action="approve"]');
 if(btn)btn.textContent='Godkänn version '+(row.board_version??'–')+(ok?' · max '+thinMoney(total):'')+(card.dataset.against==='1'?' (mot rekommendationen)':'');
}
function ideaStegHtml(p){
 const ordning=UX_FAS.map(x=>x[0]),idx=ordning.indexOf(p.fas);
 return '<ol class="ux-steg" aria-label="Analysens steg">'+UX_FAS.map(([k,l],i)=>{const tillst=p.fas==='godkand'||p.fas==='avslagen'?'klar':i<idx?'klar':i===idx?(p.lage==='blockerad'?'blockerad':p.lage==='vantar_dig'?'vantar_dig':p.lage==='kors'?'kors':'aktuell'):'kommande';return '<li class="ux-steg-'+tillst+'"'+(i===idx?' aria-current="step"':'')+'><span class="ux-steg-prick" aria-hidden="true"></span><span>'+esc(l)+'</span></li>';}).join('')+'</ol>';
}
// 126: tekniksignal, kundproblem och betalningsvilja hålls isär. Belägg utan typ (före 126) är oklassade.
const IDEA_SIGNAL=[['kundproblem','Kundproblem'],['betalningsvilja','Betalningsvilja'],['teknik','Tekniksignal'],['oklassad','Oklassat']];
function ideaSignalTyp(e){return ['teknik','kundproblem','betalningsvilja'].includes(e&&e.signal)?e.signal:'oklassad';}
function ideaSignaler(row){
 const s=row.signaler&&typeof row.signaler==='object'?row.signaler:null;
 if(s)return {teknik:+s.teknik||0,kundproblem:+s.kundproblem||0,betalningsvilja:+s.betalningsvilja||0,oklassad:+s.oklassad||0};
 const n={teknik:0,kundproblem:0,betalningsvilja:0,oklassad:0};for(const e of (row.kort&&row.kort.efterfragan)||[])n[ideaSignalTyp(e)]++;return n;
}
function ideaSignalHtml(row){
 const n=ideaSignaler(row),delar=IDEA_SIGNAL.filter(([k])=>k!=='oklassad'||n.oklassad).map(([k,l])=>esc(l)+': '+n[k]);
 const saknas=!n.kundproblem&&!n.betalningsvilja?'Belägg för kundproblem och betalningsvilja saknas. En tekniksignal visar inte att någon vill köpa.':!n.betalningsvilja?'Belägg för betalningsvilja saknas.':'';
 return '<p class="idea-signaler" data-idea-signaler="'+n.teknik+','+n.kundproblem+','+n.betalningsvilja+','+n.oklassad+'">Signaler: '+delar.join(' · ')+'</p>'+(saknas?'<p class="idea-signal-saknas" role="note">'+esc(saknas)+'</p>':'');
}
function ideaCard(row){
 const decision=ideaCanApprove(row),max=ideaMaxRounds(row),disabled=ideaBusy||ideaUncertain||!ideaReady?' disabled':'';
 const owner=String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT'),against=!owner&&['STOPPA','ÄNDRA','VÄNTA','OKLAR'].includes(row.board_kod);
 const p=ideaProcess(row),rek=ideaRecommendation(row);
 const demand=row.kort.efterfragan.map(e=>{const url=ideaSafeUrl(e.url),typ=ideaSignalTyp(e);return '<div data-signal="'+typ+'"><strong>'+esc(IDEA_SIGNAL.find(x=>x[0]===typ)[1])+':</strong> '+esc(e.belagg)+' — '+(url?'<a href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">'+esc(e.kalla||url)+'</a>':'–')+'</div>';}).join('');
 const boardMissing=p.lage==='blockerad'&&p.roll==='board'?'Styrelsen lämnade inget utlåtande: uppdraget stoppades.':row.domare_kod?'Inget utlåtande från Styrelsen ännu.':'Styrelsen väntar på Domaren.';
 const senast=uxTid(p.senast||row.updated_at||row.created_at);
 let out='<div data-idea-id="'+esc(row.ide_id)+'" data-idea-status="'+esc(row.status)+'" data-board-sha="'+esc(row.board_sha||'')+'" data-against="'+(against?'1':'0')+'">';
 out+='<div class="ux-idea-huvud"><p class="ux-overrad">'+esc(row.kalla==='tobias'?'Din idé':row.kalla==='github'?'Från GitHub':'Från bevakningen')+' · rond '+esc(row.ronder)+' av högst '+esc(max??'–')+'</p><h2>'+esc(row.titel)+'</h2><div class="ux-chips">'+uxChip(p.lage,p.rubrik)+(rek?'<span class="ux-rek ux-rek-'+esc(String(rek.kod).normalize('NFD').replace(/[^A-Za-z]/g,''))+'">Rekommendation från '+esc(rek.kalla)+': <strong>'+esc(rek.text)+'</strong></span>':'')+'</div>'+ideaStegHtml(p);
 out+='<dl class="ux-nu"><div><dt>Aktuellt steg</dt><dd>'+esc(p.rubrik+(p.detalj||''))+(p.orsak?'<br><span class="ux-orsak">'+esc(p.orsak)+'</span>':'')+'</dd></div><div><dt>Senaste händelse</dt><dd>'+esc(senast||'okänt')+'</dd></div><div><dt>Nästa åtgärd</dt><dd>'+esc(p.nasta||'–')+'</dd></div></dl></div>';
 out+='<p class="idea-lead">'+esc(row.kort.problem)+'</p>';
 if(row.status==='analys'&&p.lage==='blockerad')out+='<section class="idea-owner-panel" aria-label="Hantera hindret"><h3>'+(p.roll==='board'?'Styrelsen kunde inte bedöma idén':'Analysen har stannat')+'</h3><p>'+esc(p.orsak||'')+' Välj hur du vill gå vidare.</p><div class="row idea-action-row">'+(row.board_uppdrag_i_felko&&row.board_uppdrag_status==='failed'&&p.roll==='board'?'<button class="primary" data-idea-action="board-retry"'+disabled+'>Kör Styrelsen igen</button>':'')+(row.domare_utlatande&&p.roll==='board'?'<button data-idea-action="override-open"'+disabled+'>Gå vidare utan Styrelsen</button>':'')+(p.roll!=='board'?'<a class="button-link" href="#operations">Öppna fastnade uppdrag under Kör</a>':'')+'<button data-idea-action="reject"'+disabled+'>Avslå idén</button></div><div data-idea-override hidden><label>Varför går du vidare utan Styrelsen? (20–2 000 tecken)<textarea data-idea-motivering minlength="20" maxlength="2000" rows="3"></textarea></label><p class="muted">Motiveringen sparas som ditt beslut i stället för Styrelsens utlåtande. Sedan godkänner du som vanligt med budget och acceptanskriterier.</p><button class="primary" data-idea-action="override"'+disabled+'>Spara mitt beslut</button></div></section>';
 else if(row.status==='analys')out+='<section class="idea-quiet"><p>'+esc(p.lage==='kors'?'Analysen pågår. Du behöver inte göra något nu.':'Analysen väntar i kö. Inget körs just nu.')+'</p><button data-idea-action="reject"'+disabled+'>Avslå idén</button></section>';
 if(row.board_utlatande)out+='<section class="ux-sektion"><h3>Styrelsens bedömning'+(row.board_sakerhet?' <span class="ux-diskret">· Bedömningens säkerhet: '+esc(row.board_sakerhet)+'</span>':'')+'</h3>'+ideaAssessmentCards(row.board_utlatande)+'</section>';
 if(row.status==='vantar_godkannande'){
  const eko=ideaBoardEkonomi(row.board_utlatande);
  // 127: systembehov före beslut. Kartan laddas för sig och stoppar inte godkännandet.
  out+='<section class="ux-sektion idea-systembehov" aria-label="Systembehov"><h3>Systembehov</h3><div data-ide-systemkarta="'+esc(row.ide_id)+'"><p class="muted">Hämtar systemkartan…</p></div></section>';
  out+='<section class="idea-decision-form" aria-label="Ditt beslut"><h3>Ditt beslut</h3>'+(owner?'<p class="idea-assessment-note">Du gick vidare utan Styrelsens utlåtande. Godkännandet gäller ditt eget beslut.</p>':against?'<p class="ux-varning">'+uxIkon('vantar_dig')+' Styrelsen rekommenderar <strong>'+esc(UX_KOD[row.board_kod]||row.board_kod)+'</strong>. Du kan ändå godkänna; beslutet är ditt.</p>':'');
  out+='<fieldset class="ux-steg-falt"><legend><span class="ux-nr">1</span> Budget</legend><div class="ux-forslag"><h4>Budgetförslag från Styrelsen</h4>'+(eko.budget.length?'<ul>'+eko.budget.map(r=>'<li>'+esc(r)+'</li>').join('')+'</ul>':'<p class="muted">Utlåtandet anger ingen budgetrad.</p>')+'<h4>När projektet ska stoppas</h4>'+(eko.stopp.length?'<ul>'+eko.stopp.map(r=>'<li>'+esc(r)+'</li>').join('')+'</ul>':'<p class="muted">Utlåtandet anger inget stoppvillkor.</p>')+(eko.totaler.length>1?'<p class="ux-varning">'+uxIkon('vantar_dig')+' Utlåtandet nämner olika totalbelopp: '+esc(eko.totaler.map(v=>v+' kr').join(', '))+'. Kontrollera vilket som gäller innan du sätter din budget.</p><label class="ux-bekrafta"><input type="checkbox" data-idea-motsagelse required> Jag väljer budgeten nedan trots olika belopp i förslaget.</label>':'')+'</div><p class="muted">Standard: 500 kr totalt, förvalt för bygge. Fördela eller ändra beloppen vid behov.</p><div class="idea-budgets">'+IDEA_BUDGET_POSTER.map(([k,l])=>'<label>'+l+' (kr)<input data-idea-budget="'+k+'" type="number" min="0" max="99999999.99" step="0.01" inputmode="decimal" placeholder="0" value="'+(k==='bygge'?IDEA_STANDARD_BUDGET_SEK:0)+'" required></label>').join('')+'</div><p class="ux-total">Din totala budget: <strong data-idea-total>Fyll i alla fyra posterna (0 går bra)</strong></p></fieldset>';
  out+='<fieldset class="ux-steg-falt"><legend><span class="ux-nr">2</span> Mandat och acceptanskriterier</legend><fieldset class="ux-mandat"><legend>Zeus får</legend>'+Object.entries(IDEA_MANDAT).map(([k,l])=>'<label><input type="checkbox" data-idea-mandat="'+k+'"> '+l+'</label>').join('')+'</fieldset><div class="idea-kriterier-val" role="group" aria-label="Acceptanskriterier"><p class="idea-kriterier-rubrik">Acceptanskriterier – välj 3 till 5</p>'+ideaKriterieValHtml(ideaKriterieForslag(row.board_utlatande))+'<p class="idea-kriterie-status" data-idea-kriterie-status aria-live="polite"></p><p class="muted">Förslagen kommer ur Styrelsens nästa tester och stoppvillkor. Välj Skriv eget för en egen formulering.</p><textarea data-idea-kriterier hidden aria-hidden="true" tabindex="-1"></textarea></div><label>Designreferens (valfri https-länk)<input data-idea-designref type="url" maxlength="2000" placeholder="https://"></label><label>Kommentar (valfritt)<textarea data-idea-comment maxlength="2000" rows="2"></textarea></label><p class="muted">Kriterierna och referensen låses i mandatet före bygget. Granskaren prövar varje kriterium och underkänner bygget om något inte är uppfyllt.</p></fieldset>';
  out+='<fieldset class="ux-steg-falt"><legend><span class="ux-nr">3</span> Sammanfattning</legend><ul class="ux-summering" data-idea-summary></ul><p class="muted">Efter godkännandet skapar Zeus projektet, ritar systemkartan och startar bygget inom budget och mandat. Mandatet ändras aldrig i efterhand; mer pengar eller nya handlingar kräver ett nytt godkännande.</p><p data-idea-field-error role="alert"></p><div class="row idea-action-row"><button class="primary" data-idea-action="approve"'+(!decision?' disabled':disabled)+'>Godkänn version '+esc(row.board_version??'–')+'</button><button data-idea-action="research-open"'+(!decision||max===null||row.ronder>=max?' disabled':disabled)+'>Mer research</button><button data-idea-action="reject"'+disabled+'>Avslå</button></div><div data-idea-research hidden><label>Vad ska utredas?<textarea data-idea-question minlength="10" maxlength="1000" rows="3"></textarea></label><button data-idea-action="research"'+(!decision||max===null||row.ronder>=max?' disabled':disabled)+'>Starta ny analysrond</button></div></fieldset></section>';
 }
 if(row.status==='godkand')out+='<section class="idea-decision-form"><h3>Godkänd</h3><p>Bygge: '+thinMoney(row.budget_bygge_sek)+' · Verktyg: '+thinMoney(row.budget_verktyg_sek)+' · Annonser: '+thinMoney(row.budget_annonser_sek)+' · Utskick: '+thinMoney(row.budget_utskick_sek)+'</p><p>Zeus får: '+esc((row.mandat||[]).map(x=>IDEA_MANDAT[x]).join(', ')||'–')+'</p>'+(Array.isArray(row.acceptanskriterier)&&row.acceptanskriterier.length?'<h4>Låsta acceptanskriterier</h4><ol class="idea-criteria">'+row.acceptanskriterier.map(k=>'<li>'+esc(k)+'</li>').join('')+'</ol>':'<p class="muted">Inga låsta acceptanskriterier (godkänd före 118).</p>')+(ideaSafeUrl(row.designreferens||'')?'<p>Designreferens: <a href="'+esc(ideaSafeUrl(row.designreferens))+'" target="_blank" rel="noopener noreferrer">'+esc(row.designreferens)+'</a></p>':'')+(row.project_id?'<a href="#projects">Till projektet</a><section class="systemkarta"><h4>Systemkarta</h4><div data-systemkarta="'+esc(row.project_id)+'"><p class="muted">Hämtar systemkartan…</p></div></section><section class="leveranssteg"><h4>Leveranssteg</h4><div data-leveranssteg="'+esc(row.project_id)+'"><p class="muted">Hämtar leveransstegen…</p></div></section>':'')+'</section>';
 if(row.status==='avslagen')out+='<section class="idea-owner-panel"><h3>Avslagen</h3><p>Du kan återuppta idén eller radera den permanent. Radering tar bort idén, Styrelsens utlåtanden och det uppladdade underlaget; kostnaderna för analysen finns kvar.</p><div class="row idea-action-row"><button data-idea-action="reopen"'+disabled+'>Återuppta</button><button class="idea-danger" data-idea-action="delete"'+disabled+'>Radera permanent</button></div></section>';
 out+='<details class="idea-full-verdicts ux-fordjupning"><summary>Läs hela bedömningen</summary><div class="idea-verdicts"><section><h3>Domaren'+(row.domare_kod?' · rekommendation: '+esc(UX_KOD[row.domare_kod]||row.domare_kod):'')+'</h3><div class="idea-text">'+(row.domare_utlatande?esc(row.domare_utlatande):'Inget utlåtande från Domaren ännu.')+'</div></section><section class="idea-board"><h3>Styrelsen</h3><div class="idea-text">'+(row.board_utlatande?esc(row.board_utlatande):esc(boardMissing))+'</div></section></div></details>';
 out+=ideaSignalHtml(row);
 if(row.status==='analys'||row.status==='vantar_godkannande')out+='<section class="ux-sektion idea-kostnad" aria-label="Analysens kostnad"><h3>Analysens kostnad</h3><div data-ide-kostnad="'+esc(row.ide_id)+'"><p class="muted">Hämtar kostnaden…</p></div></section>';
 out+='<details class="idea-context ux-fordjupning"><summary>Idékort och källor</summary>'+(row.kalla==='github'?'<p>Repo: '+(ideaSafeUrl(row.kort.github?.repo)?'<a href="'+esc(ideaSafeUrl(row.kort.github.repo))+'" target="_blank" rel="noopener noreferrer">'+esc(row.kort.github.repo)+'</a>':'–')+' · Licens: '+esc(row.kort.github?.licens||'–')+' · Trend: '+esc(row.kort.github?.trend||'–')+'</p>':'')+'<div class="idea-facts">'+[['problem','Problem'],['malgrupp','Målgrupp'],['intaktsmodell','Intäktsmodell'],['efterfragan','Belagd efterfrågan'],['konkurrenter','Konkurrenter'],['kostnad','Kostnad'],['risker','Risker'],['stoppvillkor','Stoppvillkor']].map(([k,l])=>'<div><h4>'+l+'</h4>'+(k==='efterfragan'?demand:esc(row.kort[k]||'–'))+'</div>').join('')+'</div></details></div>';
 return out;
}
const IDEA_TABS=[['vantar','Väntar på dig'],['analys','Analyseras'],['blockerad','Blockerade'],['godkand','Godkända'],['avslagen','Avslagna']];
let ideaTab=null,ideaTabValdAvAnvandaren=false;
function ideaTabOf(row){if(row.status==='vantar_godkannande')return 'vantar';if(row.status==='analys')return ideaProcess(row).lage==='blockerad'?'blockerad':'analys';return row.status==='godkand'?'godkand':'avslagen';}
function renderIdeas(force=false){
 $('ideaSubmit').disabled=!ideaReady||ideaBusy||ideaUncertain;
 if(typeof renderNastaAtgarder==='function')renderNastaAtgarder();
 if(ideaEditing&&!force)return;
 const per={};IDEA_TABS.forEach(([k])=>per[k]=[]);ideaRows.forEach(r=>per[ideaTabOf(r)].push(r));
 // Ett underlag som analyseras har inget idékort än; det visas och räknas under Analyseras tills kortet finns.
 const underlag=ideaUploadsPending(),antal=k=>per[k].length+(k==='analys'?underlag.length:0);
 const valdRad=ideaRows.find(x=>x.ide_id===ideaSelected);
 if(!ideaTabValdAvAnvandaren||!ideaTab)ideaTab=valdRad&&ideaTabValdAvAnvandaren?ideaTabOf(valdRad):(['vantar','blockerad','analys','godkand','avslagen'].find(k=>antal(k))||'vantar');
 const lista=per[ideaTab];
 if(!lista.some(x=>x.ide_id===ideaSelected))ideaSelected=lista[0]?.ide_id||null;
 const previousCard=$('ideaDetail').querySelector('[data-idea-id]'),sameCard=previousCard?.dataset.ideaId===ideaSelected;
 const verdictOpen=sameCard&&!!previousCard.querySelector('.idea-full-verdicts[open]'),contextOpen=sameCard&&!!previousCard.querySelector('.idea-context[open]');
 $('ideaTabs').innerHTML=IDEA_TABS.map(([k,l])=>'<button type="button" role="tab" id="ideaTab-'+k+'" data-idea-tab="'+k+'" aria-selected="'+(k===ideaTab)+'" aria-controls="ideaList" tabindex="'+(k===ideaTab?'0':'-1')+'">'+esc(l)+' <span class="ux-antal'+(k==='vantar'&&antal(k)?' ux-antal-viktig':k==='blockerad'&&antal(k)?' ux-antal-fel':'')+'">'+antal(k)+'</span></button>').join('');
 $('ideaList').setAttribute('aria-labelledby','ideaTab-'+ideaTab);
 const listCard=row=>{const p=ideaProcess(row),rek=ideaRecommendation(row);return '<button class="idea-list-card '+(row.ide_id===ideaSelected?'selected':'')+'" data-idea-select="'+esc(row.ide_id)+'" data-idea-status="'+esc(row.status)+'" aria-pressed="'+(row.ide_id===ideaSelected)+'"><span class="ux-diskret">'+esc(row.kalla==='tobias'?'Din idé':row.kalla==='github'?'Från GitHub':'Från bevakningen')+'</span><strong>'+esc(row.titel)+'</strong>'+uxChip(p.lage,p.rubrik)+(rek?'<span class="ux-diskret">Rekommendation ('+esc(rek.kalla)+'): '+esc(rek.text)+'</span>':'')+'</button>';};
 const tom={vantar:'Inga idéer väntar på ditt beslut.',analys:'Inga idéer analyseras just nu.',blockerad:'Inga blockerade analyser.',godkand:'Inga godkända idéer ännu.',avslagen:'Inga avslagna idéer.'};
 const underlagKort=x=>'<article class="idea-list-card idea-list-upload" data-idea-upload-pending="'+esc(x.underlag_id)+'"><span class="ux-diskret">Ditt underlag</span><strong>'+esc(x.filnamn)+'</strong>'+uxChip('kors','Underlag analyseras – idékort skapas')+'<span class="ux-diskret">Kortet dyker upp här när analysen är klar. Följ den under Dina underlag.</span></article>';
 const extra=ideaTab==='analys'?underlag.map(underlagKort).join(''):'';
 $('ideaList').innerHTML=lista.length||extra?extra+lista.map(listCard).join(''):'<p class="muted">'+(ideaReady?esc(tom[ideaTab]):'Idéerna kunde inte hämtas.')+'</p>';
 const selected=ideaRows.find(x=>x.ide_id===ideaSelected);$('ideaDetail').innerHTML=selected?ideaCard(selected):'<p class="muted">Välj en idé i listan.</p>';
 const card=$('ideaDetail').querySelector('[data-idea-id]');if(card&&selected?.status==='vantar_godkannande')ideaUpdateSummary(card,selected);
 if(verdictOpen)$('ideaDetail').querySelector('.idea-full-verdicts').open=true;
 if(contextOpen)$('ideaDetail').querySelector('.idea-context').open=true;
 if(selected?.status==='godkand'&&selected.project_id&&typeof loadSystemkarta==='function')loadSystemkarta(selected.project_id);
 if(selected?.status==='vantar_godkannande'&&typeof loadIdeSystemkarta==='function')loadIdeSystemkarta(selected.ide_id);
 if((selected?.status==='analys'||selected?.status==='vantar_godkannande')&&typeof loadIdeKostnad==='function')loadIdeKostnad(selected.ide_id);
 if(selected?.status==='godkand'&&selected.project_id&&typeof loadLeveranssteg==='function')loadLeveranssteg(selected.project_id);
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
  $('ideaUploadSend').disabled=!ideaUploadOpen()||ideaUploadBusy||ideaUploadUncertain;loadIdeaUploads();$('ideaBackend').textContent=rows.filter(x=>x.status==='vantar_godkannande').length+' idé(er) väntar på ditt beslut. Idéer som analyseras kan avslås direkt. Expertgranskningar, Domaren och sist Styrelsen bedömer varje idé.';
  renderIdeas(manual);return true;
 }catch{if(generation===ideaGeneration){ideaReady=false;renderIdeaAttention();$('ideaBackend').textContent='Idéflödet kunde inte hämtas. Migration 073/074 kan saknas i databasen, eller anslutningen är bruten. Inga beslut kan skickas.';renderIdeas(manual);}return false;}
 finally{if(generation===ideaGeneration)ideaLoading=false;}
}
function ideaCreateArgs(){
 const form=$('ideaCreate'),kort={};
 for(const k of Object.keys(IDEA_FIELDS))kort[k]=form.elements[k].value.trim();
 kort.efterfragan=[{belagg:form.elements.belagg.value.trim(),kalla:form.elements.kalla.value.trim(),url:form.elements.url.value.trim(),signal:form.elements.signal.value}];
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
 if(action==='board-retry'){if(!row.board_uppdrag_id||!row.board_uppdrag_i_felko)return;rpc='zeus_felko_atgard';args={p_task_id:row.board_uppdrag_id,p_atgard:'kor_igen'};ask='Kör Styrelsen igen för '+row.titel+'?\nEtt nytt modellanrop debiteras.';success='Styrelsen körs igen. Idén går till Väntar på dig när utlåtandet är klart.';check=d=>d==='kor_igen';}
 else if(action==='override'){const m=card.querySelector('[data-idea-motivering]').value.trim();if(m.length<20||m.length>2000){$('ideaMessage').textContent='Skriv en motivering på 20–2 000 tecken.';return;}rpc='zeus_ide_board_overstyr';args={p_ide:row.ide_id,p_motivering:m};ask='Gå vidare med '+row.titel+' utan Styrelsens utlåtande?\nDin motivering sparas som beslutet. Du godkänner sedan budget och acceptanskriterier som vanligt.';success='Ditt beslut är sparat. Fyll i budget och acceptanskriterier för att godkänna.';check=d=>d.ide_id===row.ide_id&&d.status==='vantar_godkannande';}
 else if(action==='reopen'){if(row.status!=='avslagen')return;rpc='zeus_ide_ateruppta';args={p_ide:row.ide_id};ask='Återuppta '+row.titel+'?';success='Idén är återupptagen.';check=d=>d.ide_id===row.ide_id&&['vantar_godkannande','analys'].includes(d.status);}
 else if(action==='delete'){if(row.status!=='avslagen')return;rpc='zeus_ide_radera';args={p_ide:row.ide_id};ask='Radera '+row.titel+' permanent?\nIdén, Styrelsens utlåtanden och det uppladdade underlaget tas bort och kan inte återställas. Kostnaderna för analysen finns kvar i kostnadsuppföljningen.';success='Idén är raderad.';check=d=>d.ide_id===row.ide_id&&d.raderad===true;}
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
  const motsagelse=card.querySelector('[data-idea-motsagelse]');
  if(motsagelse&&!motsagelse.checked){field('[data-idea-field-error]').textContent='Utlåtandet anger olika totalbelopp. Bekräfta under Budget att dina belopp är ditt entydiga beslut innan du godkänner.';return;}
  if(budgets.some(v=>!Number.isFinite(v)||v<0||v>99999999.99||Math.abs(v*100-Math.round(v*100))>0.00001)||mandat.includes('annonser')&&budgets[2]<=0||mandat.includes('utskick')&&budgets[3]<=0){field('[data-idea-field-error]').textContent='Ange alla fyra budgetbelopp (0 går bra), högst två decimaler. Annonser och kalla utskick kräver en egen budget större än 0.';return;}
  if(!kriterier||designref!==null&&(!/^https:\/\/\S+$/.test(designref)||designref.length>2000)){field('[data-idea-field-error]').textContent='Välj 3–5 olika acceptanskriterier i rullgardinerna (egna 10–300 tecken). Designreferensen är valfri men ska vara en https-länk.';return;}
  args={p_ide:row.ide_id,p_board_sha:card.dataset.boardSha,p_budget_bygge_sek:budgets[0],p_budget_verktyg_sek:budgets[1],p_budget_annonser_sek:budgets[2],p_budget_utskick_sek:budgets[3],p_mandat:mandat,p_acceptanskriterier:kriterier,p_designreferens:designref,p_kommentar:field('[data-idea-comment]').value.trim()||null};rpc='zeus_ide_godkann_kriterier';expected='godkand';success='Godkännandet är sparat för exakt denna version, budget och mandat.';
  if(!confirm((['STOPPA','ÄNDRA','VÄNTA','OKLAR'].includes(row.board_kod)&&!String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT')?'Styrelsen rekommenderar '+row.board_kod+'. Du godkänner ändå.\n\n':'')+'Godkänn '+row.titel+'?\nTotal budget: '+thinMoney(budgets.reduce((a,b)=>a+b,0))+'\nMandatet kan inte ändras i efterhand.\nBygge: '+thinMoney(budgets[0])+'\nVerktyg: '+thinMoney(budgets[1])+'\nAnnonser: '+thinMoney(budgets[2])+'\nUtskick: '+thinMoney(budgets[3])+'\nMandat: '+(mandat.map(x=>IDEA_MANDAT[x]).join(', ')||'inga externa handlingar')+'\nAcceptanskriterier (låses):\n'+kriterier.map((k,n)=>(n+1)+'. '+k).join('\n')+(designref?'\nDesignreferens: '+designref:'')+'\nVersion '+row.board_version+' · '+row.board_sha))return;
 }else if(action==='research'){
  const question=field('[data-idea-question]').value.trim();if(!ideaCanApprove(row)||ideaMaxRounds()===null||row.ronder>=ideaMaxRounds()||question.length<10||question.length>1000){$('ideaMessage').textContent='Invänta Styrelsen och skriv en fråga på 10–1 000 tecken.';return;}
  args.p_beslut='mer_research';args.p_kommentar=question;expected='analys';success='En ny analysrond har startats med din fråga.';
 }else if(action==='reject'){
  if(!['analys','vantar_godkannande'].includes(row.status)||!confirm('Avslå '+row.titel+'? Idén flyttas till Avslagna. Där kan du återuppta eller radera den.'))return;
  args.p_beslut='avslagen';args.p_kommentar=null;expected='avslagen';success='Idén är avslagen och visas under Avslagna.';
 }else return;
 if(await ideaWrite(rpc,args,row.ide_id,expected,success)){if(action==='reject'||action==='approve')ideaSelected=null;await loadIdeas(false,true);}
}
$('ideaDetail').addEventListener('input',()=>{ideaEditing=true;const c=$('ideaDetail').querySelector('[data-idea-id]'),r=ideaRows.find(x=>x.ide_id===c?.dataset.ideaId);if(c&&r){ideaKriterieSync(c,ideaKriterieForslag(r.board_utlatande));ideaUpdateSummary(c,r);}});
$('ideaDetail').addEventListener('change',e=>{const c=$('ideaDetail').querySelector('[data-idea-id]'),r=ideaRows.find(x=>x.ide_id===c?.dataset.ideaId);if(c&&r){if(e.target.matches?.('[data-idea-kriterie-val]'))ideaEditing=true;ideaKriterieSync(c,ideaKriterieForslag(r.board_utlatande));ideaUpdateSummary(c,r);if(e.target.matches?.('[data-idea-kriterie-val]')&&e.target.value==='egen')c.querySelector('[data-idea-kriterie-egen="'+e.target.dataset.ideaKriterieVal+'"]')?.focus();}});
$('ideaDetail').addEventListener('click',e=>{if(e.target.closest('input,textarea'))ideaEditing=true;const b=e.target.closest('[data-idea-action]');if(b)ideaAction(b);});
function selectIdea(e){const b=e.target.closest('[data-idea-select]');if(!b||ideaBusy||b.dataset.ideaSelect===ideaSelected)return;if(ideaEditing&&!confirm('Byt idé och kasta osparade beslutsfält?'))return;ideaSelected=b.dataset.ideaSelect;ideaTabValdAvAnvandaren=true;ideaEditing=false;renderIdeas(true);}
$('ideaList').addEventListener('click',selectIdea);
$('ideaTabs').addEventListener('click',e=>{const b=e.target.closest('[data-idea-tab]');if(!b||ideaBusy)return;if(ideaEditing&&!confirm('Byt flik och kasta osparade beslutsfält?'))return;ideaTab=b.dataset.ideaTab;ideaTabValdAvAnvandaren=true;ideaSelected=null;ideaEditing=false;renderIdeas(true);$('ideaTab-'+ideaTab)?.focus();});
$('ideaTabs').addEventListener('keydown',e=>{if(!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return;e.preventDefault();const ks=IDEA_TABS.map(x=>x[0]),i=ks.indexOf(ideaTab),n=e.key==='Home'?0:e.key==='End'?ks.length-1:(i+(e.key==='ArrowRight'?1:-1)+ks.length)%ks.length;$('ideaTab-'+ks[n])?.click();});
function ideaNyPanel(oppna){const panel=$('ideaOwnForm');panel.hidden=!oppna;$('ideaNew').setAttribute('aria-expanded',String(oppna));$('ideaNew').textContent=oppna?'Stäng ny idé':'Ny idé';if(oppna){panel.querySelector('h2')?.focus();}}
$('ideaNew').onclick=()=>ideaNyPanel($('ideaOwnForm').hidden);

$('ideaRefresh').onclick=()=>loadIdeas(true);
$('ideaCreate').onsubmit=async e=>{e.preventDefault();if(ideaBusy||ideaUncertain||!ideaReady)return;const args=ideaCreateArgs();
 if(!schemaCheck(IDEA_SCHEMAS['zeus_ide_skapa.args'],args)||JSON.stringify(args.p_kort).length>20000||args.p_kort.efterfragan.some(x=>!ideaSafeUrl(x.url))){$('ideaMessage').textContent='Fyll i idékortet och minst en källa: https://adress | källans namn | belägg (minst tre tecken) | vad belägget visar.';return;}

 if(await ideaWrite('zeus_ide_skapa',args,null,'analys','Idén är mottagen och analyseras av alla aktiva expertgranskningar, Domaren och Styrelsen.')){$('ideaCreate').reset();$('ideaManual').open=false;await loadIdeas(false,true);}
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
const DRIFT_PARTS={worker:'Köragent',commit:'Kodversion',migrationer:'Migrationer',verifierad_korning:'Verifierad körning',deployment:'Publicering',sjalvtester:'Nattens självtester'};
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
 if(r.del==='worker')lines.push(['Köragent',v.namn],['Version',v.version],['Puls',v.puls?driftTime(v.puls):null]);
 if(r.del==='commit')lines.push(['Köragent',v.namn],['Önskad',v.onskad],['Faktisk',v.faktisk]);
 if(r.del==='migrationer')lines.push(['Önskade',v.onskade],['Loggade',v.korda],['Saknade',Array.isArray(v.saknas)?v.saknas.join(', '):null]);
 if(r.del==='verifierad_korning')lines.push(['Steg',v.steg],['Utfall',v.utfall],['Commit',v.commit]);
 if(r.del==='deployment'){lines.push(['Projekt',v.slug],['Adress',v.url],['Commit',v.commit]);if(v.aterstallning)lines.push(['Återställning',v.aterstallning.status],['Målcommit',v.aterstallning.mal_commit],['Återställd commit',v.aterstallning.commit]);}
 if(r.del==='sjalvtester')lines.push(['Röda',v.roda],['Testsviter',v.totalt]);
 return lines.filter(([,v])=>v!==null&&v!==undefined&&v!=='').map(([k,v])=>'<div>'+esc(k)+': <code>'+esc(v)+'</code></div>').join('');
}
function renderDriftStatus(){
 if(typeof renderDriftSignaler==='function')renderDriftSignaler();
 $('driftStatusRefresh').disabled=driftStatusLoading;
 $('driftStatusMessage').textContent=driftStatusError||(driftStatusLoading?'Hämtar körstatus…':driftStatusData?'Rapport genererad '+driftTime(driftStatusData.genererad_at)+' (Stockholm).':'Väntar på inloggning.');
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
 }catch{if(epoch===driftStatusEpoch)driftStatusError='Körstatus kunde inte verifieras. Kontrollera anslutning och ägarbehörighet.'+(driftStatusData?' Tabellen visar föregående rapport och kan vara inaktuell.':' Ingen status visas som OK.');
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
    projekt:[loadPortfolio,loadWorkers],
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
   $('syncStatus').textContent=(checked?'Kontakt med Zeus ':'Delvis uppdaterad · kontrollera Kör · ')+new Date().toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm'});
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
        rows.push(`<div>⚠️ <b>Köragenten är offline</b> (${esc(String(ago))})${pendingTasks ? ` — <b>${pendingTasks}</b> uppdrag väntar i kön` : ""}. Kontrollera datorn och köragenten under Kör. Köade uppdrag körs när förutsättningarna är uppfyllda.</div>`);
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
    if (approvals) needs.push(`<a href="#card-approvals" style="color:var(--primary)"><b>${approvals}</b> godkännande${approvals > 1 ? "n" : ""}</a>`);
    if (needs.length) {
      rows.push(`<div style="margin-top:${rows.length ? "8px" : "0"}">👉 Väntar på dig: ${needs.join(" · ")}</div>`);
    }

    if (!rows.length) {
      rows.push(`<div class="muted">Köragenten är igång. Det som väntar på dig står under Dina nästa åtgärder överst.</div>`);
    }
    el.innerHTML = rows.join("");
  } catch (e) {
    commandApprovalCount=null;updateCommandOverview();
    el.innerHTML = `<span class="muted">${esc(e.message || String(e))}</span>`;
  }
}

