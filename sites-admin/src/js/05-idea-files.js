// ---------- Idea files (110/111): private upload and owner-only status ----------
const IDEA_UPLOAD_BUCKET='zeus-ideunderlag', IDEA_UPLOAD_MAX=10485760;
const IDEA_UPLOAD_TYPES={txt:'text/plain',md:'text/markdown',pdf:'application/pdf',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document'};
const IDEA_UPLOAD_STATES={analyseras:'Analyseras',ide_skapad:'Idékort skapat',ofullstandigt:'Behöver kompletteras',misslyckad:'Analysen misslyckades',utan_ide:'Analys klar – inget idékort skapades'};
// Tobias 2026-10-30: datorns köragent ska aldrig vara aktiv; molnet äger körningen.
// Molnet startar vid behov och har därför inget hjärtslag att mäta: det räcker att det är
// aktiverat och har förmågan ide_underlag. Databasen (121) lämnar aldrig ut ett filuppdrag
// till en exekverare utan förmågan.
const IDEA_FILE_CAPABILITY='ide_underlag';
let ideaFileWorker=null,ideaRetryBusy=false,ideaRetryUncertain=false;
function ideaFileWorkerFrom(rows){return (rows||[]).find(w=>w&&w.name==='zeus-cloud'&&w.enabled&&Array.isArray(w.capabilities)&&w.capabilities.includes(IDEA_FILE_CAPABILITY))||null;}
// Uppladdningen är alltid öppen (Tobias 2026-10-19: "otydligt hur man laddar upp").
// Är molnet stoppat väntar uppdraget i kön (121) i stället för att köras blint.
function ideaUploadOpen(){return true;}
function ideaUploadGate(){
 $('ideaUploadGate').textContent=ideaFileWorker?'Molnet analyserar filen. En körning startar när du laddar upp, oftast inom några minuter.':'Molnet är stoppat eller saknar filstöd just nu. Du kan ladda upp ändå; underlaget väntar i kön och analyseras när molnet är igång igen.';
 $('ideaUploadSend').disabled=ideaUploadBusy||ideaUploadUncertain||!ideaReady;
 $('ideaUploadSend').textContent=ideaUploadBusy?'Laddar upp…':'Ladda upp och analysera';
}
let ideaUploadBusy=false,ideaUploadUncertain=false,ideaUploadGeneration=0,ideaUploadRows=[];
const IDEA_UPLOAD_TASK_PREFIX='[TEXTLÄGE] [IDÉUNDERLAG] ';
function ideaUploadReset(){++ideaUploadGeneration;ideaUploadBusy=false;ideaUploadUncertain=false;ideaFileWorker=null;ideaRetryBusy=false;ideaRetryUncertain=false;ideaUploadRows=[];ideaUploadCheckedAt=0;ideaKomplettera=null;ideaKompletteraFel='';ideaKompletteraText='';ideaKompletteraLage='val';ideaKompletteraNot='';ideaKompletteraVal={};$('ideaUpload').reset();$('ideaFileField').hidden=false;$('ideaTextField').hidden=true;$('ideaText').required=false;$('ideaFile').required=true;$('ideaUploadSend').disabled=true;$('ideaUploadMessage').textContent='';$('ideaUploadList').textContent='';}
function ideaUploadMode(){const textMode=$('ideaUpload').elements.source.value==='text';$('ideaFileField').hidden=textMode;$('ideaTextField').hidden=!textMode;$('ideaFile').required=!textMode;$('ideaText').required=textMode;}
function ideaUploadFilename(name){
 const ext=name.split('.').pop().toLowerCase();if(!Object.hasOwn(IDEA_UPLOAD_TYPES,ext))return null;
 const stem=name.slice(0,-ext.length-1).normalize('NFKD').replace(/[\u0300-\u036f]/g,'').replace(/[^A-Za-z0-9._-]/g,'_').replace(/^[^A-Za-z0-9]+/,'').slice(0,195);
 return (stem||'ide')+'.'+ext;
}
function ideaUploadRowValid(x){return x&&/^[0-9a-f-]{36}$/.test(x.underlag_id)&&typeof x.filnamn==='string'&&Object.hasOwn(IDEA_UPLOAD_TYPES,x.typ)&&Number.isInteger(x.storlek)&&x.storlek>0&&x.storlek<=IDEA_UPLOAD_MAX&&Object.hasOwn(IDEA_UPLOAD_STATES,x.lage)&&typeof x.created_at==='string'&&(x.saknas==null||Array.isArray(x.saknas))&&(x.utkast==null||(typeof x.utkast==='object'&&!Array.isArray(x.utkast)));}
let ideaUploadLoading=false,ideaUploadCheckedAt=0;
function ideaUploadExplanation(x){
 if(x.lage==='analyseras'&&['failed','cancelled','aborted'].includes(x.uppdrag_status))return x.uppdrag_status==='failed'?'Analysuppdraget misslyckades. Öppna Uppdrag för felmeddelandet. Filen är redan mottagen; ladda inte upp den igen innan felet är utrett.':'Analysuppdraget avslogs. Kontrollera Arkiv och skicka ett nytt underlag bara om du vill försöka igen.';
 if(x.lage==='analyseras')return x.uppdrag_status==='pending'?'Mottaget. Zeus har köat uppdraget och väntar på att molnet startar och hämtar filen. Du behöver inte skicka den igen.':(['claimed','running'].includes(x.uppdrag_status)?'Zeus arbetar med analysen. När ett idékort har skapats granskar skills och Domaren det i ronder, sedan ger Styrelsen sin bedömning inför ditt beslut.':'Analysen är ännu inte färdig. Nästa steg är att Zeus läser underlaget och skapar ett idékort.');
 if(x.lage==='ide_skapad')return 'Idékortet är skapat. Öppna idén för att följa expertgranskningar, ronder, Domaren och Styrelsen innan du tar beslut.';
 if(x.lage==='ofullstandigt')return ideaKompletteringAv(x)?'Kompletterat. Zeus läser om underlaget tillsammans med '+ideaKompletteringAv(x).filnamn+'.':'Zeus behöver mer information.'+(x.saknas?.length?' Saknas: '+x.saknas.map(f=>IDEA_FALT_KORT[f]||f).join(', ')+'.':'')+(Object.keys(ideaUtkast(x)).length?' Zeus har skrivit förslag på '+Object.keys(ideaUtkast(x)).length+' av dem. Klicka Komplettera och välj svar, eller Kör ändå om du vill gå vidare med luckorna; Zeus läser då om hela underlaget tillsammans med dem.':' Klicka Komplettera och välj svar, eller Kör ändå om du vill gå vidare med luckorna; Zeus läser då om hela underlaget tillsammans med dem.');
 if(x.lage==='misslyckad'&&x.failureKind==='max_steps')return 'Analysagenten nådde gränsen 32 steg utan att skapa en idé: körningen saknade filstöd och fick aldrig filens text. Filen ligger kvar privat; ladda inte upp den igen. '+(x.taskId&&ideaUploadOpen()?'Klicka Analysera igen för att köra samma fil i molnet.':'Den kan analyseras igen när molnet är igång.');
 if(x.lage==='misslyckad'&&x.failureKind==='budget')return 'Analysen stoppades av uppdragets budget ('+(x.budgetSek||'?')+' kr): originalet och alla kompletteringar blev för mycket att läsa. Innehållet är inte fel. '+(x.taskId&&ideaUploadOpen()&&x.budgetSek<IDEA_BUDGET_HOJD?'Höj budgeten till '+IDEA_BUDGET_HOJD+' kr och analysera igen; det som redan förbrukats räknas in.':'Ett omförsök med samma budget stoppas igen.');
 if(x.lage==='misslyckad'&&x.failureKind==='file_read')return 'Molnet kunde inte läsa filen. Öppna Uppdrag för den exakta orsaken och kontrollera filformatet innan du försöker igen.';
 if(x.lage==='misslyckad')return 'Analysuppdraget misslyckades. Filen är mottagen men ingen idé skapades. Öppna Uppdrag eller fastnade uppdrag för orsaken; ladda inte upp samma fil igen innan felet är utrett.';
 return 'Analysen skapade ingen idé. Granska underlaget och ladda upp en tydligare beskrivning om du vill försöka igen.';
}
// Tobias 2026-10-30: ett ofullständigt underlag kompletteras med text direkt på sidan. Texten
// laddas upp som ett nytt underlag med anteckningen [KOMPLETTERAR:<id>]; molnet läser då också
// det tidigare underlaget och gör om analysen av helheten (worker_v1_2.las_underlag).
// Tobias 2026-10-31: kompletteringen kan också vara en fil (.txt, .md, .pdf, .docx) med samma anteckning.
// Tobias 2026-10-31: "ge mig drop down standardsvar istället alternativt forcera att vi kör ändå". Läget
// Välj svar har en rullgardin per saknat fält; Kör ändå skickar luckorna märkta med [KOR_ANDA], och då
// skapar molnet idékortet med luckorna synliga i stället för att fråga igen (worker_v1_2.KOR_ANDA_RE).
const IDEA_STANDARDSVAR={
 malgrupp:['Småföretagare utan kodkunskap; företaget betalar','Utvecklare och tekniska team; teamet betalar','Privatpersoner; konsumenten betalar'],
 efterfragan:['Inget belägg än: testa med 5 kundintervjuer innan något byggs','Inget belägg än: testa med en enkel landningssida och mät anmälningar'],
 intaktsmodell:['Prenumeration per månad','Betalning per användning','Engångsköp','Avgift per transaktion'],
 kostnad:['Högst 500 kr i månaden under testet','Högst 2 000 kr totalt fram till första betalande kund'],
 stoppvillkor:['Ingen betalande kund inom 8 veckor','Budgeten är slut utan betalande kund','Det som kommer först av 8 veckor utan betalande kund och slut på budget'],
 risker:['Tekniken fungerar inte som tänkt','Ingen vill betala','Konkurrenter är redan bättre och billigare']};
const IDEA_VAL_TEXT={zeus_tar_fram:'Zeus tar fram detta med egen sökning och anger källor.',okant:'OKÄNT. Tobias väljer att gå vidare utan detta.'};
let ideaKompletteraVal={};
// Ren funktion: valen i rullgardinen för ett saknat fält.
function ideaSvarsval(x,f){const u=ideaUtkast(x);
 return [...(u[f]?[{v:'zeus_forslag',t:'Godta Zeus förslag'}]:[]),...(IDEA_STANDARDSVAR[f]||[]).map((t,i)=>({v:'std:'+i,t})),{v:'zeus_tar_fram',t:'Zeus tar fram det (egen sökning med källor)'},{v:'okant',t:'Okänt – gå vidare ändå'},{v:'egen',t:'Eget svar…'}];}
// Ren funktion: texten som laddas upp, om något saknar svar och om Zeus ska gå vidare trots luckor.
function ideaValText(x,val,allaOkanda=false){const u=ideaUtkast(x),falt=x.saknas?.length?x.saknas:['malgrupp','efterfragan','intaktsmodell','kostnad','stoppvillkor'];
 const saknar=[];let korAnda=allaOkanda;
 const delar=falt.map(f=>{const s=allaOkanda?(u[f]?{val:'zeus_forslag'}:{val:'okant'}):(val[f]||{});let svar='';
  if(s.val==='zeus_forslag'&&u[f])svar=(allaOkanda?'Zeus förslag, ANTAGANDE och inte verifierat: ':'')+u[f];
  else if(String(s.val||'').startsWith('std:'))svar=(IDEA_STANDARDSVAR[f]||[])[Number(s.val.slice(4))]||'';
  else if(s.val==='zeus_tar_fram'||s.val==='okant'){svar=IDEA_VAL_TEXT[s.val];korAnda=true;}
  else if(s.val==='egen')svar=String(s.egen||'').trim();
  if(!svar||svar.length<3)saknar.push(f);
  return '## '+(IDEA_FALT_FRAGA[f]||f)+'\n'+svar+'\n';});
 return {text:delar.join('\n'),saknar,korAnda};}
const IDEA_FALT_KORT={titel:'titel',anvandning:'användning',problem:'problem',malgrupp:'målgrupp',efterfragan:'efterfrågan',konkurrenter:'konkurrenter',intaktsmodell:'intäktsmodell',kostnad:'kostnad',risker:'risker',stoppvillkor:'stoppvillkor'};
const IDEA_FALT_FRAGA={titel:'Titel',anvandning:'Användning – hur används lösningen?',problem:'Problem – vilket problem har kunden?',malgrupp:'Målgrupp – vem köper?',efterfragan:'Efterfrågan – belägg för att någon vill ha det (källa eller länk)',konkurrenter:'Konkurrenter – vilka finns och vad tar de betalt?',intaktsmodell:'Intäktsmodell – hur och hur mycket betalar kunden?',kostnad:'Kostnad – vad kostar det att bygga och driva?',risker:'Risker',stoppvillkor:'Stoppvillkor – när lägger vi ner?'};
// Budget för ett omförsök av en idéanalys som stoppats av budgeten; samma nivå som idébevakningen (uppdrag.idebevakning_budget_sek).
const IDEA_BUDGET_HOJD=25;
let ideaKomplettera=null,ideaKompletteraText='',ideaKompletteraLage='val',ideaKompletteraNot='',ideaKompletteraFel='';
// Databasens spärr som klartext. Taket för underlag får en egen förklaring eftersom kompletteringar räknas.
function ideaSparrText(msg){const t=String(msg||'').split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,500);const m=t.match(/^dygnets tak för underlag \((\d+)\) är nått/);return m?'Dygnets tak är nått: högst '+m[1]+' underlag per dygn, och kompletteringar räknas. Dina svar ligger kvar. Försök igen senare eller be Claude höja ide.underlag_per_dygn.':t;}
const IDEA_KOMPLETTERA_NOT_MAX=440; // anteckningen är högst 500 tecken, varav markeringen tar 52
function ideaKompletteringNamn(x,ext='md'){return 'komplettering-'+x.filnamn.replace(/\.[A-Za-z0-9]+$/,'').replace(/[^A-Za-z0-9._-]/g,'_').slice(0,180)+'.'+ext;}
function ideaKompletteringAv(x){const namn=Object.keys(IDEA_UPLOAD_TYPES).map(ext=>ideaKompletteringNamn(x,ext));return ideaUploadRows.find(r=>namn.includes(r.filnamn)&&r.created_at>x.created_at)||null;}
// 182: Zeus utkast per saknat fält står under rubriken; Tobias rättar och skickar.
function ideaUtkast(x){const u=x.utkast&&typeof x.utkast==='object'&&!Array.isArray(x.utkast)?x.utkast:{};return Object.fromEntries(Object.entries(u).filter(([f,t])=>(x.saknas||[]).includes(f)&&typeof t==='string'&&t.trim()));}
function ideaKompletteraMall(x){const u=ideaUtkast(x);return (x.saknas?.length?x.saknas:['malgrupp','efterfragan','intaktsmodell','kostnad','stoppvillkor']).map(f=>'## '+(IDEA_FALT_FRAGA[f]||f)+'\n'+(typeof u[f]==='string'&&u[f].trim()?u[f].trim()+'\n':'\n')).join('\n');}
function ideaValHtml(x){const u=ideaUtkast(x),falt=x.saknas?.length?x.saknas:['malgrupp','efterfragan','intaktsmodell','kostnad','stoppvillkor'];
 return '<div class="idea-val-lista">'+falt.map(f=>{const s=ideaKompletteraVal[f]||{};
  return '<div class="idea-val"><label>'+esc(IDEA_FALT_FRAGA[f]||f)+'<select data-komplettera-val="'+esc(f)+'"><option value="">Välj…</option>'+ideaSvarsval(x,f).map(o=>'<option value="'+esc(o.v)+'"'+(s.val===o.v?' selected':'')+'>'+esc(o.t)+'</option>').join('')+'</select></label>'
   +(s.val==='egen'?'<input type="text" data-komplettera-egen="'+esc(f)+'" maxlength="2000" value="'+esc(s.egen||'')+'" aria-label="Eget svar: '+esc(IDEA_FALT_KORT[f]||f)+'">':'')
   +(u[f]?'<details><summary>Zeus förslag</summary><p class="muted">'+esc(u[f])+'</p></details>':'')+'</div>';}).join('')
  +'</div><p class="muted">Välj ett svar per rad. Okänt och Zeus tar fram betyder att Zeus går vidare och märker luckan i idékortet i stället för att fråga igen.</p>';}
function ideaKompletteraHtml(x){
 const fil=ideaKompletteraLage==='fil',val=(v,t)=>'<label class="idea-komplettera-val"><input type="radio" name="kompletteraLage" value="'+v+'" data-komplettera-lage'+(ideaKompletteraLage===v?' checked':'')+'> '+t+'</label>';
 return '<form class="idea-komplettera delivery-form" data-komplettera-form="'+esc(x.underlag_id)+'"><fieldset class="idea-komplettera-lagen"><legend>Komplettering till '+esc(x.filnamn)+'</legend>'+val('val','Välj svar')+val('text','Skriv själv')+val('fil','Ladda upp en fil')+'</fieldset>'
  +(ideaKompletteraLage==='val'?ideaValHtml(x):fil?'<label>Fil (.txt, .md, .pdf eller .docx, högst 10 MB)<input type="file" data-komplettera-fil accept=".txt,.md,.pdf,.docx"></label><label>Anteckning till filen (valfri, högst '+IDEA_KOMPLETTERA_NOT_MAX+' tecken)<textarea data-komplettera-not rows="2" maxlength="'+IDEA_KOMPLETTERA_NOT_MAX+'">'+esc(ideaKompletteraNot)+'</textarea></label><p class="muted">Filen ska svara på det som saknas'+(x.saknas?.length?': '+x.saknas.map(f=>IDEA_FALT_KORT[f]||f).join(', '):'')+'. Zeus läser originalet och filen som ett underlag och gör om analysen.</p>'
   :'<label>Dina svar<textarea data-komplettera-text rows="12">'+esc(ideaKompletteraText)+'</textarea></label><p class="muted">'+(Object.keys(ideaUtkast(x)).length?'Texten under rubrikerna är Zeus förslag, inte belägg. Rätta, stryk det som inte stämmer och fyll i det som saknas.':'Skriv under varje rubrik.')+' Zeus läser originalet och dina svar som ett underlag och gör om analysen.</p>')
  +(ideaKompletteraFel?'<p class="idea-komplettera-fel" role="alert">'+esc(ideaKompletteraFel)+'</p>':'')+'<div class="idea-komplettera-knappar"><button type="submit" class="primary"'+(ideaUploadBusy||ideaUploadUncertain?' disabled':'')+'>Skicka komplettering</button><button type="button" data-komplettera-avbryt>Avbryt</button></div></form>';
}
function ideaUploadsPending(){return ideaUploadRows.filter(x=>x.lage==='analyseras'&&!['failed','cancelled','aborted'].includes(x.uppdrag_status));}
function renderIdeaUploads(force=false){
 if(ideaKomplettera&&!force)return; // skriver Tobias en komplettering ritas raden inte om under tiden
 const attention=ideaUploadRows.filter(x=>x.lage==='analyseras'||['misslyckad','ofullstandigt'].includes(x.lage)),shown=attention.length?attention.slice(0,3):ideaUploadRows.slice(0,3);
 const olderOpen=!!$('ideaUploadList').querySelector('details[open]');
 const row=x=>'<article class="idea-upload-row"><div><strong>'+esc(x.filnamn)+'</strong><span class="idea-upload-meta">'+esc(x.typ.toUpperCase())+' · '+Math.ceil(x.storlek/1024)+' kB · '+esc(new Date(x.created_at).toLocaleString('sv-SE'))+'</span></div><span class="ux-upload-state" data-upload-state="'+esc(['failed','cancelled','aborted'].includes(x.uppdrag_status)?'failed':x.lage)+'">'+uxChip(uploadOutcome(x).lage,uploadOutcome(x).text)+'</span><p>'+esc(ideaUploadExplanation(x))+'</p>'+(x.lage==='ide_skapad'&&x.ide_id?'<button type="button" data-upload-idea="'+esc(x.ide_id)+'">Visa idé</button>':'')+(x.lage==='misslyckad'&&x.taskId&&ideaUploadOpen()?(x.failureKind==='budget'?(x.budgetSek<IDEA_BUDGET_HOJD?'<button type="button" class="primary" data-upload-budget="'+esc(x.taskId)+'"'+(ideaRetryBusy||ideaRetryUncertain?' disabled':'')+'>Höj budget till '+IDEA_BUDGET_HOJD+' kr och analysera igen</button>':''):'<button type="button" data-upload-retry="'+esc(x.taskId)+'"'+(ideaRetryBusy||ideaRetryUncertain?' disabled':'')+'>Analysera igen</button>'):'')+(x.lage==='ofullstandigt'&&!ideaKompletteringAv(x)?(ideaKomplettera===x.underlag_id?ideaKompletteraHtml(x):'<div class="idea-komplettera-knappar"><button type="button" class="primary" data-upload-komplettera="'+esc(x.underlag_id)+'">Komplettera</button><button type="button" data-upload-kor-anda="'+esc(x.underlag_id)+'"'+(ideaUploadBusy||ideaUploadUncertain?' disabled':'')+'>Kör ändå</button></div>'):'')+'</article>';
 $('ideaUploadList').innerHTML=shown.length?shown.map(row).join('')+(ideaUploadRows.length>shown.length?'<details'+(olderOpen?' open':'')+'><summary>Visa '+(ideaUploadRows.length-shown.length)+' äldre underlag</summary>'+ideaUploadRows.filter(x=>!shown.includes(x)).map(row).join('')+'</details>':''):'<p class="muted">Inga uppladdade underlag ännu. Välj en fil ovan och klicka på Ladda upp och analysera.</p>';
 const check=document.createElement('p');check.className='muted';check.textContent='Kontrollerad '+new Date(ideaUploadCheckedAt).toLocaleTimeString('sv-SE')+' · uppdateras automatiskt var 15:e sekund här.';$('ideaUploadList').append(check);
}
async function loadIdeaUploads(){
 if(ideaUploadLoading)return;
 const generation=ideaUploadGeneration;ideaUploadLoading=true;
 try{const [r,w]=await Promise.all([sb.from('zeus_ide_underlag_status').select('*').order('created_at',{ascending:false}).limit(100),sb.from('agent_workers').select('name,enabled,last_seen_at,capabilities')]);
  if(generation!==ideaUploadGeneration)return;
  ideaFileWorker=w.error?null:ideaFileWorkerFrom(w.data);ideaUploadGate();
  if(r.error||!Array.isArray(r.data)||r.data.some(x=>!ideaUploadRowValid(x)))throw new Error('status unavailable');
  ideaUploadRows=r.data;
  if(ideaReady)renderIdeas();
  const failed=ideaUploadRows.filter(x=>x.lage==='misslyckad');
  if(failed.length){
   // The owner can read agent_tasks, but the status view intentionally omits task details.
   // Match only the fixed upload marker and UUID; never put file contents into the UI.
   const tasks=await sb.from('agent_tasks').select('id,goal,result,error,i_felko,budget_sek').eq('status','failed').like('goal',IDEA_UPLOAD_TASK_PREFIX+'%').order('created_at',{ascending:false}).limit(100);
   if(generation!==ideaUploadGeneration)return;
   if(!tasks.error&&Array.isArray(tasks.data))for(const x of failed){
    const t=tasks.data.find(t=>t.goal?.startsWith(IDEA_UPLOAD_TASK_PREFIX+x.underlag_id+' '));
    if(t)x.failureKind=t.result?.startsWith('Maximum 32 steps reached')?'max_steps':t.error?.startsWith('Underlaget kunde inte läsas:')?'file_read':/budget_sp(ä|a)rr/.test(t.error||'')?'budget':null;
    if(t)x.budgetSek=Number(t.budget_sek)||0;
    // Samma uppdrag och samma lagrade fil körs igen via felkön (zeus_felko_atgard).
    if(t&&t.i_felko===true&&/^[0-9a-f-]{36}$/.test(t.id))x.taskId=t.id;
   }
  }
  ideaUploadCheckedAt=Date.now();renderIdeaUploads();if(typeof renderBlockers==='function')renderBlockers();if(typeof renderNastaAtgarder==='function')renderNastaAtgarder();
 }catch{if(generation===ideaUploadGeneration)$('ideaUploadList').textContent='Underlagens status kunde inte hämtas. Försök uppdatera. Ladda inte upp samma fil igen innan du kontrollerat om den togs emot.';}
 finally{ideaUploadLoading=false;}
}
setInterval(()=>{if(ideaReady&&!document.hidden&&resolveView(location.hash).view==='ideas')loadIdeaUploads();},15000);
$('ideaUpload').addEventListener('change',e=>{if(e.target.name==='source')ideaUploadMode();if(e.target.id==='ideaFile'){const file=e.target.files?.[0];$('ideaUploadMessage').textContent=file?'Vald fil: '+file.name+' ('+Math.ceil(file.size/1024)+' kB). Klicka på Ladda upp och analysera.':'';}});
// hojTill: höj först uppdragets budget (bara ägaren får, zeus_uppdrag_budget_guard) och kör sedan igen.
async function ideaRetry(taskId,hojTill=0){
 const x=ideaUploadRows.find(r=>r.taskId===taskId),args={p_task_id:taskId,p_atgard:'kor_igen'};
 if(!x||!ideaUploadOpen()||ideaRetryBusy||ideaRetryUncertain||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.args.schema'],args))return;
 if(!confirm(hojTill?'Höj budgeten för '+x.filnamn+' från '+x.budgetSek+' till '+hojTill+' kr och analysera igen?\n\nDet som redan förbrukats räknas in; omförsöket kan kosta upp till mellanskillnaden. Bara det här uppdraget påverkas.':'Analysera '+x.filnamn+' igen?\n\nSamma lagrade fil analyseras igen i molnet. Det är ett nytt debiterat modellanrop inom uppdragets budget.'))return;
 const generation=ideaUploadGeneration;ideaRetryBusy=true;renderIdeaUploads();$('ideaUploadMessage').textContent='Köar analysen igen…';
 try{if(hojTill){$('ideaUploadMessage').textContent='Höjer budgeten…';
   const hb=await sb.from('agent_tasks').update({budget_sek:hojTill}).eq('id',taskId).eq('status','failed').select('id,budget_sek');if(generation!==ideaUploadGeneration)return;
   if(hb.error?.message?.includes('zeus_spärr:')){$('ideaUploadMessage').textContent='Budgeten nekades: '+ideaSparrText(hb.error.message);return;}
   if(hb.error||!Array.isArray(hb.data)||hb.data.length!==1||Number(hb.data[0].budget_sek)!==hojTill)throw new Error('unconfirmed');}
  const {data,error}=await sb.rpc('zeus_felko_atgard',args);if(generation!==ideaUploadGeneration)return;
  if(error?.message?.includes('zeus_spärr:')){$('ideaUploadMessage').textContent='Nekades: '+error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,300);return;}
  if(error||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.response.schema'],data)||data!=='kor_igen')throw new Error('unconfirmed');
  $('ideaUploadMessage').textContent='Analysen är köad igen. Följ statusen nedan.';
 }catch{if(generation===ideaUploadGeneration){ideaRetryUncertain=true;$('ideaUploadMessage').textContent='Svaret kunde inte bekräftas. Analysen kan redan vara köad. Uppdatera status innan ett nytt försök.';}}
 finally{if(generation===ideaUploadGeneration){ideaRetryBusy=false;await loadIdeaUploads();}}
}
$('ideaUploadList').addEventListener('input',e=>{if(e.target.matches('[data-komplettera-text]'))ideaKompletteraText=e.target.value;if(e.target.matches('[data-komplettera-not]'))ideaKompletteraNot=e.target.value;const eg=e.target.dataset?.kompletteraEgen;if(eg)ideaKompletteraVal[eg]={...(ideaKompletteraVal[eg]||{}),val:'egen',egen:e.target.value};});
$('ideaUploadList').addEventListener('change',e=>{const vf=e.target.dataset?.kompletteraVal;if(vf){ideaKompletteraVal[vf]={...(ideaKompletteraVal[vf]||{}),val:e.target.value};if(e.target.value==='egen'){renderIdeaUploads(true);$('ideaUploadList').querySelector('[data-komplettera-egen="'+vf+'"]')?.focus();}return;}
 if(!e.target.matches('[data-komplettera-lage]'))return;ideaKompletteraLage=['fil','text'].includes(e.target.value)?e.target.value:'val';$('ideaUploadMessage').textContent='';renderIdeaUploads(true);$('ideaUploadList').querySelector(ideaKompletteraLage==='fil'?'[data-komplettera-fil]':ideaKompletteraLage==='val'?'[data-komplettera-val]':'[data-komplettera-text]')?.focus();});
$('ideaUploadList').addEventListener('submit',async e=>{
 const form=e.target.closest('[data-komplettera-form]');if(!form)return;e.preventDefault();
 const x=ideaUploadRows.find(r=>r.underlag_id===form.dataset.kompletteraForm);if(!x||ideaUploadBusy||ideaUploadUncertain)return;
 const markering='[KOMPLETTERAR:'+x.underlag_id+']';
 if(ideaKompletteraLage==='fil'){
  const vald=form.querySelector('[data-komplettera-fil]')?.files?.[0],namn=vald&&ideaUploadFilename(vald.name),not=ideaKompletteraNot.trim();
  if(!namn){$('ideaUploadMessage').textContent='Välj en .txt-, .md-, .pdf- eller .docx-fil.';form.querySelector('[data-komplettera-fil]')?.focus();return;}
  if(vald.size<1||vald.size>IDEA_UPLOAD_MAX){$('ideaUploadMessage').textContent='Filen måste vara mellan 1 byte och 10 MB.';return;}
  if(not.length>IDEA_KOMPLETTERA_NOT_MAX){$('ideaUploadMessage').textContent='Anteckningen får vara högst '+IDEA_KOMPLETTERA_NOT_MAX+' tecken.';return;}
  ideaKomplettera=null;renderIdeaUploads(true);
  if(await ideaUploadSkicka(vald,ideaKompletteringNamn(x,namn.split('.').pop()),markering+(not?' '+not:''))){ideaKompletteraNot='';ideaKompletteraLage='val';}
  else{ideaKomplettera=x.underlag_id;renderIdeaUploads(true);}
  return;
 }
 if(ideaKompletteraLage==='val'){
  const r=ideaValText(x,ideaKompletteraVal);
  if(r.saknar.length){$('ideaUploadMessage').textContent='Välj ett svar för '+r.saknar.map(f=>IDEA_FALT_KORT[f]||f).join(', ')+'.';form.querySelector('[data-komplettera-val="'+r.saknar[0]+'"]')?.focus();return;}
  ideaKomplettera=null;renderIdeaUploads(true);
  if(await ideaUploadSkicka(new Blob([r.text],{type:IDEA_UPLOAD_TYPES.md}),ideaKompletteringNamn(x),markering+(r.korAnda?' [KOR_ANDA]':''))){ideaKompletteraVal={};ideaKompletteraLage='val';}
  else{ideaKomplettera=x.underlag_id;renderIdeaUploads(true);}
  return;
 }
 const text=ideaKompletteraText.trim(),svar=text.split('\n').filter(l=>!l.startsWith('## ')).join('').replace(/\s/g,'');
 if(svar.length<20){$('ideaUploadMessage').textContent='Skriv svaren under rubrikerna innan du skickar.';form.querySelector('textarea')?.focus();return;}
 const file=new Blob([text],{type:IDEA_UPLOAD_TYPES.md});
 if(file.size>IDEA_UPLOAD_MAX){$('ideaUploadMessage').textContent='Kompletteringen är för lång.';return;}
 ideaKomplettera=null;renderIdeaUploads(true);
 if(await ideaUploadSkicka(file,ideaKompletteringNamn(x),markering))ideaKompletteraText='';
 else{ideaKomplettera=x.underlag_id;renderIdeaUploads(true);}
});
$('ideaUploadList').addEventListener('click',async e=>{const komp=e.target.closest('[data-upload-komplettera]')?.dataset.uploadKomplettera;if(komp){const x=ideaUploadRows.find(r=>r.underlag_id===komp);if(!x)return;ideaKomplettera=komp;ideaKompletteraFel='';ideaKompletteraText=ideaKompletteraMall(x);ideaKompletteraLage='val';ideaKompletteraNot='';ideaKompletteraVal={};renderIdeaUploads(true);$('ideaUploadList').querySelector('[data-komplettera-val]')?.focus();return;}
 const kor=e.target.closest('[data-upload-kor-anda]')?.dataset.uploadKorAnda;if(kor){const x=ideaUploadRows.find(r=>r.underlag_id===kor);if(!x||ideaUploadBusy||ideaUploadUncertain)return;
  if(!confirm('Kör ändå med '+x.filnamn+'?\n\nZeus skapar idékortet med luckorna märkta'+(x.saknas?.length?' ('+x.saknas.map(f=>IDEA_FALT_KORT[f]||f).join(', ')+')':'')+'. Zeus förslag används som antaganden; resten står som okänt. Styrelsen ser luckorna. Det är ett nytt debiterat modellanrop.'))return;
  const r=ideaValText(x,{},true);await ideaUploadSkicka(new Blob([r.text],{type:IDEA_UPLOAD_TYPES.md}),ideaKompletteringNamn(x),'[KOMPLETTERAR:'+x.underlag_id+'] [KOR_ANDA]');return;}if(e.target.closest('[data-komplettera-avbryt]')){if((ideaKompletteraText.trim()||ideaKompletteraNot.trim())&&!confirm('Kasta kompletteringen du skrivit?'))return;ideaKomplettera=null;ideaKompletteraFel='';ideaKompletteraText='';ideaKompletteraNot='';ideaKompletteraLage='val';ideaKompletteraVal={};renderIdeaUploads(true);return;}const retry=e.target.closest('[data-upload-retry]')?.dataset.uploadRetry;if(retry){await ideaRetry(retry);return;}const hoj=e.target.closest('[data-upload-budget]')?.dataset.uploadBudget;if(hoj){await ideaRetry(hoj,IDEA_BUDGET_HOJD);return;}const id=e.target.closest('[data-upload-idea]')?.dataset.uploadIdea;if(!id)return;await loadIdeas(false,true);if(!ideaRows.some(x=>x.ide_id===id)){$('ideaUploadMessage').textContent='Idén finns ännu inte i listan. Uppdatera om en stund.';return;}ideaSelected=id;renderIdeas(true);$('ideaDetail').scrollIntoView({block:'start',behavior:'smooth'});});
$('ideaUploadRefresh').onclick=()=>{ideaRetryUncertain=false;loadIdeaUploads();loadIdeas(false,true);};
$('ideaUpload').onsubmit=async e=>{
 e.preventDefault();if(!ideaUploadOpen()||ideaUploadBusy||ideaUploadUncertain||!ideaReady)return;
 const mode=$('ideaUpload').elements.source.value,note=$('ideaNote').value.trim();
 if(note.length>500){$('ideaUploadMessage').textContent='Anteckningen får vara högst 500 tecken.';return;}
 let file,filename;
 if(mode==='text'){
  const value=$('ideaText').value.trim();if(!value){$('ideaUploadMessage').textContent='Klistra in text först.';return;}
  file=new Blob([value],{type:IDEA_UPLOAD_TYPES.txt});filename='egen_ide.txt';
 }else{file=$('ideaFile').files?.[0];filename=file&&ideaUploadFilename(file.name);
  if(!filename){$('ideaUploadMessage').textContent='Välj en .txt-, .md-, .pdf- eller .docx-fil.';return;}
 }
 if(file.size<1||file.size>IDEA_UPLOAD_MAX){$('ideaUploadMessage').textContent='Underlaget måste vara mellan 1 byte och 10 MB.';return;}
 if(await ideaUploadSkicka(file,filename,note)){$('ideaUpload').reset();ideaUploadMode();}
};
// Laddar upp privat och skapar analysuppdraget. Sant bara när databasen bekräftat underlaget.
async function ideaUploadSkicka(file,filename,note){
 const generation=ideaUploadGeneration,ext=filename.split('.').pop(),path=crypto.randomUUID()+'/'+filename;
 ideaUploadBusy=true;$('ideaUploadSend').disabled=true;$('ideaUploadSend').textContent='Laddar upp…';$('ideaUploadMessage').textContent='Laddar upp privat…';
 try{
  const up=await sb.storage.from(IDEA_UPLOAD_BUCKET).upload(path,file,{contentType:IDEA_UPLOAD_TYPES[ext],upsert:false});
  if(generation!==ideaUploadGeneration)return;
  if(up.error){$('ideaUploadMessage').textContent='Uppladdningen nekades: '+String(up.error.message||'okänt fel').slice(0,300);return;}
  $('ideaUploadMessage').textContent='Filen är uppladdad. Skapar analysuppdrag…';
  const sent=await sb.rpc('zeus_ide_underlag_skicka',{p_sokvag:path,p_anteckning:note||null});
  if(generation!==ideaUploadGeneration)return;
  if(sent.error?.message?.includes('zeus_spärr:')){
   // Nekat uppdrag: filen pekas inte ut av något underlag, så den tas bort igen (ägarens raderingspolicy, 122).
   const orsak=ideaSparrText(sent.error.message);let bort=false;
   try{const rm=await sb.storage.from(IDEA_UPLOAD_BUCKET).remove([path]);bort=!rm.error;}catch{}
   if(generation!==ideaUploadGeneration)return;
   ideaKompletteraFel='Nekades: '+orsak;
   $('ideaUploadMessage').textContent='Uppdraget nekades: '+orsak+(bort?' Den uppladdade filen togs bort igen.':' Den uppladdade filen kunde inte tas bort. Sökväg: '+path)+' Ingen automatisk omsändning.';return;}
  if(sent.error||!sent.data||!/^[0-9a-f-]{36}$/.test(sent.data.underlag_id)||!/^[0-9a-f-]{36}$/.test(sent.data.task_id)||!['vantar','ide_skapad','ofullstandigt'].includes(sent.data.status)||(sent.data.status!=='vantar'&&sent.data.aterbrukad!==true))throw new Error('unconfirmed');
  if(sent.data.aterbrukad===true){
   // 388: samma innehåll eller samma begärande-ID var redan lämnat; databasen gav samma underlag tillbaka. Den nya filen
   // pekas inte ut och tas bort, men bara när den inte är underlagets egen fil (samma sokvag vid en omsändning).
   const egen=sent.data.sokvag===path;let bort=egen;
   if(!egen){try{const rm=await sb.storage.from(IDEA_UPLOAD_BUCKET).remove([path]);bort=!rm.error;}catch{}}
   if(generation!==ideaUploadGeneration)return;
   ideaKompletteraFel='';$('ideaUploadMessage').textContent='Samma underlag var redan lämnat. Inget nytt uppdrag skapades; följ det under Efter uppladdningen.'+(bort?'':' Den nya kopian kunde inte tas bort. Sökväg: '+path);await loadIdeaUploads();return true;}
  ideaKompletteraFel='';$('ideaUploadMessage').textContent='Underlaget är mottaget. Zeus hämtar det från kön, analyserar och skapar ett idékort. Följ varje steg under Efter uppladdningen.';await loadIdeaUploads();return true;
 }catch{if(generation===ideaUploadGeneration){ideaUploadUncertain=true;$('ideaUploadMessage').textContent='Svaret kunde inte bekräftas. Filen kan vara uppladdad och uppdraget kan ha skapats. Uppdatera status innan ett nytt försök. Ingen automatisk omsändning. Sökväg: '+path;}}
 finally{if(generation===ideaUploadGeneration){ideaUploadBusy=false;ideaUploadGate();}}
 return false;
}
