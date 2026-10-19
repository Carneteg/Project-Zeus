// ---------- Idea files (110/111): private upload and owner-only status ----------
const IDEA_UPLOAD_BUCKET='zeus-ideunderlag', IDEA_UPLOAD_MAX=10485760;
const IDEA_UPLOAD_TYPES={txt:'text/plain',md:'text/markdown',pdf:'application/pdf',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document'};
const IDEA_UPLOAD_STATES={analyseras:'Analyseras',ide_skapad:'Idé skapad',ofullstandigt:'Ofullständigt',misslyckad:'Misslyckad',utan_ide:'Ingen idé skapad'};
// Filanalysen är öppen bara när en worker som är online själv rapporterar att den
// kan läsa filer (förmågan ide_underlag). Databasen (121) lämnar heller aldrig ut
// ett filuppdrag till en worker utan förmågan; gammal kod väntar i stället.
const IDEA_FILE_CAPABILITY='ide_underlag',IDEA_FILE_ONLINE_MS=90000;
let ideaFileWorker=null,ideaRetryBusy=false,ideaRetryUncertain=false;
function ideaFileWorkerFrom(rows,now=Date.now()){return (rows||[]).find(w=>w&&w.enabled&&Array.isArray(w.capabilities)&&w.capabilities.includes(IDEA_FILE_CAPABILITY)&&w.last_seen_at&&now-new Date(w.last_seen_at).getTime()<IDEA_FILE_ONLINE_MS)||null;}
// Uppladdningen är alltid öppen (Tobias 2026-10-19: "otydligt hur man laddar upp").
// Utan en worker med filstöd väntar uppdraget i kön (121) i stället för att köras blint.
function ideaUploadOpen(){return true;}
function ideaUploadGate(){
 $('ideaUploadGate').textContent=ideaFileWorker?'Analysen startar direkt: '+ideaFileWorker.name+' är online och kan läsa filen.':'Ingen worker med filstöd är online just nu. Du kan ladda upp ändå; underlaget väntar i kön och analyseras så snart en worker eller molnet tar det.';
 $('ideaUploadSend').disabled=ideaUploadBusy||ideaUploadUncertain||!ideaReady;
 $('ideaUploadSend').textContent=ideaUploadBusy?'Laddar upp…':'Ladda upp och analysera';
}
let ideaUploadBusy=false,ideaUploadUncertain=false,ideaUploadGeneration=0,ideaUploadRows=[];
const IDEA_UPLOAD_TASK_PREFIX='[TEXTLÄGE] [IDÉUNDERLAG] ';
function ideaUploadReset(){++ideaUploadGeneration;ideaUploadBusy=false;ideaUploadUncertain=false;ideaFileWorker=null;ideaRetryBusy=false;ideaRetryUncertain=false;ideaUploadRows=[];ideaUploadCheckedAt=0;$('ideaUpload').reset();$('ideaFileField').hidden=false;$('ideaTextField').hidden=true;$('ideaText').required=false;$('ideaFile').required=true;$('ideaUploadSend').disabled=true;$('ideaUploadMessage').textContent='';$('ideaUploadList').textContent='';}
function ideaUploadMode(){const textMode=$('ideaUpload').elements.source.value==='text';$('ideaFileField').hidden=textMode;$('ideaTextField').hidden=!textMode;$('ideaFile').required=!textMode;$('ideaText').required=textMode;}
function ideaUploadFilename(name){
 const ext=name.split('.').pop().toLowerCase();if(!Object.hasOwn(IDEA_UPLOAD_TYPES,ext))return null;
 const stem=name.slice(0,-ext.length-1).normalize('NFKD').replace(/[\u0300-\u036f]/g,'').replace(/[^A-Za-z0-9._-]/g,'_').replace(/^[^A-Za-z0-9]+/,'').slice(0,195);
 return (stem||'ide')+'.'+ext;
}
function ideaUploadRowValid(x){return x&&/^[0-9a-f-]{36}$/.test(x.underlag_id)&&typeof x.filnamn==='string'&&Object.hasOwn(IDEA_UPLOAD_TYPES,x.typ)&&Number.isInteger(x.storlek)&&x.storlek>0&&x.storlek<=IDEA_UPLOAD_MAX&&Object.hasOwn(IDEA_UPLOAD_STATES,x.lage)&&typeof x.created_at==='string'&&(x.saknas==null||Array.isArray(x.saknas));}
let ideaUploadLoading=false,ideaUploadCheckedAt=0;
function ideaUploadExplanation(x){
 if(x.lage==='analyseras'&&['failed','cancelled','aborted'].includes(x.uppdrag_status))return x.uppdrag_status==='failed'?'Analysuppdraget misslyckades. Öppna Uppdrag för felmeddelandet. Filen är redan mottagen; ladda inte upp den igen innan felet är utrett.':'Analysuppdraget avbröts. Kontrollera Arkiv och skicka ett nytt underlag bara om du vill försöka igen.';
 if(x.lage==='analyseras')return x.uppdrag_status==='pending'?'Mottaget. Zeus har köat uppdraget och väntar på att workern hämtar filen. Du behöver inte skicka den igen.':(['claimed','running'].includes(x.uppdrag_status)?'Zeus arbetar med analysen. När ett idékort har skapats granskar skills och Domaren det i ronder, sedan ger The board sin bedömning inför ditt beslut.':'Analysen är ännu inte färdig. Nästa steg är att Zeus läser underlaget och skapar ett idékort.');
 if(x.lage==='ide_skapad')return 'Idékortet är skapat. Öppna idén för att följa skills, ronder, Domaren och The board innan du tar beslut.';
 if(x.lage==='ofullstandigt')return 'Zeus behöver mer information. Komplettera underlaget och ladda upp en ny fil.'+(x.saknas?.length?' Saknas: '+x.saknas.join(', '):'');
 if(x.lage==='misslyckad'&&x.failureKind==='max_steps')return 'Analysagenten nådde gränsen 32 steg utan att skapa en idé: workern som körde den saknade filstöd och fick aldrig filens text. Filen ligger kvar privat; ladda inte upp den igen. '+(x.taskId&&ideaUploadOpen()?'Klicka Analysera igen för att köra samma fil med filstöd.':'Den kan analyseras igen när en worker med filstöd är online.');
 if(x.lage==='misslyckad'&&x.failureKind==='file_read')return 'Workern kunde inte läsa filen. Öppna Uppdrag för den exakta orsaken och kontrollera filformatet innan du försöker igen.';
 if(x.lage==='misslyckad')return 'Analysuppdraget misslyckades. Filen är mottagen men ingen idé skapades. Öppna Uppdrag eller felkön för orsaken; ladda inte upp samma fil igen innan felet är utrett.';
 return 'Analysen skapade ingen idé. Granska underlaget och ladda upp en tydligare beskrivning om du vill försöka igen.';
}
function renderIdeaUploads(){
 const attention=ideaUploadRows.filter(x=>x.lage==='analyseras'||['misslyckad','ofullstandigt'].includes(x.lage)),shown=attention.length?attention.slice(0,3):ideaUploadRows.slice(0,3);
 const olderOpen=!!$('ideaUploadList').querySelector('details[open]');
 const row=x=>'<article class="idea-upload-row"><div><strong>'+esc(x.filnamn)+'</strong><span class="idea-upload-meta">'+esc(x.typ.toUpperCase())+' · '+Math.ceil(x.storlek/1024)+' kB · '+esc(new Date(x.created_at).toLocaleString('sv-SE'))+'</span></div><span class="idea-state" data-upload-state="'+esc(['failed','cancelled','aborted'].includes(x.uppdrag_status)?'failed':x.lage)+'">'+esc(x.lage==='analyseras'?(['failed','cancelled','aborted'].includes(x.uppdrag_status)?x.uppdrag_status==='failed'?'Analysen misslyckades':'Analysen avbröts':x.uppdrag_status==='pending'?'Mottaget · väntar i kö':['claimed','running'].includes(x.uppdrag_status)?'Analys pågår':'Väntar på analys'):IDEA_UPLOAD_STATES[x.lage])+'</span><p>'+esc(ideaUploadExplanation(x))+'</p>'+(x.lage==='ide_skapad'&&x.ide_id?'<button type="button" data-upload-idea="'+esc(x.ide_id)+'">Visa idé</button>':'')+(x.lage==='misslyckad'&&x.taskId&&ideaUploadOpen()?'<button type="button" data-upload-retry="'+esc(x.taskId)+'"'+(ideaRetryBusy||ideaRetryUncertain?' disabled':'')+'>Analysera igen</button>':'')+'</article>';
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
  const failed=ideaUploadRows.filter(x=>x.lage==='misslyckad');
  if(failed.length){
   // The owner can read agent_tasks, but the status view intentionally omits task details.
   // Match only the fixed upload marker and UUID; never put file contents into the UI.
   const tasks=await sb.from('agent_tasks').select('id,goal,result,error,i_felko').eq('status','failed').like('goal',IDEA_UPLOAD_TASK_PREFIX+'%').order('created_at',{ascending:false}).limit(100);
   if(generation!==ideaUploadGeneration)return;
   if(!tasks.error&&Array.isArray(tasks.data))for(const x of failed){
    const t=tasks.data.find(t=>t.goal?.startsWith(IDEA_UPLOAD_TASK_PREFIX+x.underlag_id+' '));
    if(t)x.failureKind=t.result?.startsWith('Maximum 32 steps reached')?'max_steps':t.error?.startsWith('Underlaget kunde inte läsas:')?'file_read':null;
    // Samma uppdrag och samma lagrade fil körs igen via felkön (zeus_felko_atgard).
    if(t&&t.i_felko===true&&/^[0-9a-f-]{36}$/.test(t.id))x.taskId=t.id;
   }
  }
  ideaUploadCheckedAt=Date.now();renderIdeaUploads();if(typeof renderBlockers==='function')renderBlockers();
 }catch{if(generation===ideaUploadGeneration)$('ideaUploadList').textContent='Underlagens status kunde inte hämtas. Försök uppdatera. Ladda inte upp samma fil igen innan du kontrollerat om den togs emot.';}
 finally{ideaUploadLoading=false;}
}
setInterval(()=>{if(ideaReady&&!document.hidden&&resolveView(location.hash).view==='ideas')loadIdeaUploads();},15000);
$('ideaUpload').addEventListener('change',e=>{if(e.target.name==='source')ideaUploadMode();if(e.target.id==='ideaFile'){const file=e.target.files?.[0];$('ideaUploadMessage').textContent=file?'Vald fil: '+file.name+' ('+Math.ceil(file.size/1024)+' kB). Klicka på Ladda upp och analysera.':'';}});
async function ideaRetry(taskId){
 const x=ideaUploadRows.find(r=>r.taskId===taskId),args={p_task_id:taskId,p_atgard:'kor_igen'};
 if(!x||!ideaUploadOpen()||ideaRetryBusy||ideaRetryUncertain||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.args.schema'],args))return;
 if(!confirm('Analysera '+x.filnamn+' igen?\n\nSamma lagrade fil analyseras av '+ideaFileWorker.name+'. Det är ett nytt debiterat modellanrop inom uppdragets budget.'))return;
 const generation=ideaUploadGeneration;ideaRetryBusy=true;renderIdeaUploads();$('ideaUploadMessage').textContent='Köar analysen igen…';
 try{const {data,error}=await sb.rpc('zeus_felko_atgard',args);if(generation!==ideaUploadGeneration)return;
  if(error?.message?.includes('zeus_spärr:')){$('ideaUploadMessage').textContent='Nekades: '+error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,300);return;}
  if(error||!schemaCheck(RPC_SCHEMAS['zeus_felko_atgard.response.schema'],data)||data!=='kor_igen')throw new Error('unconfirmed');
  $('ideaUploadMessage').textContent='Analysen är köad igen. Följ statusen nedan.';
 }catch{if(generation===ideaUploadGeneration){ideaRetryUncertain=true;$('ideaUploadMessage').textContent='Svaret kunde inte bekräftas. Analysen kan redan vara köad. Uppdatera status innan ett nytt försök.';}}
 finally{if(generation===ideaUploadGeneration){ideaRetryBusy=false;await loadIdeaUploads();}}
}
$('ideaUploadList').addEventListener('click',async e=>{const retry=e.target.closest('[data-upload-retry]')?.dataset.uploadRetry;if(retry){await ideaRetry(retry);return;}const id=e.target.closest('[data-upload-idea]')?.dataset.uploadIdea;if(!id)return;await loadIdeas(false,true);if(!ideaRows.some(x=>x.ide_id===id)){$('ideaUploadMessage').textContent='Idén finns ännu inte i listan. Uppdatera om en stund.';return;}ideaSelected=id;renderIdeas(true);$('ideaDetail').scrollIntoView({block:'start',behavior:'smooth'});});
$('ideaUploadRefresh').onclick=()=>{ideaRetryUncertain=false;loadIdeaUploads();loadIdeas(false,true);};
$('ideaUpload').onsubmit=async e=>{
 e.preventDefault();if(!ideaUploadOpen()||ideaUploadBusy||ideaUploadUncertain||!ideaReady)return;
 const generation=ideaUploadGeneration,mode=$('ideaUpload').elements.source.value,note=$('ideaNote').value.trim();
 if(note.length>500){$('ideaUploadMessage').textContent='Anteckningen får vara högst 500 tecken.';return;}
 let file,filename;
 if(mode==='text'){
  const value=$('ideaText').value.trim();if(!value){$('ideaUploadMessage').textContent='Klistra in text först.';return;}
  file=new Blob([value],{type:IDEA_UPLOAD_TYPES.txt});filename='egen_ide.txt';
 }else{file=$('ideaFile').files?.[0];filename=file&&ideaUploadFilename(file.name);
  if(!filename){$('ideaUploadMessage').textContent='Välj en .txt-, .md-, .pdf- eller .docx-fil.';return;}
 }
 if(file.size<1||file.size>IDEA_UPLOAD_MAX){$('ideaUploadMessage').textContent='Underlaget måste vara mellan 1 byte och 10 MB.';return;}
 const ext=filename.split('.').pop(),path=crypto.randomUUID()+'/'+filename;
 ideaUploadBusy=true;$('ideaUploadSend').disabled=true;$('ideaUploadSend').textContent='Laddar upp…';$('ideaUploadMessage').textContent='Laddar upp privat…';
 try{
  const up=await sb.storage.from(IDEA_UPLOAD_BUCKET).upload(path,file,{contentType:IDEA_UPLOAD_TYPES[ext],upsert:false});
  if(generation!==ideaUploadGeneration)return;
  if(up.error){$('ideaUploadMessage').textContent='Uppladdningen nekades: '+String(up.error.message||'okänt fel').slice(0,300);return;}
  $('ideaUploadMessage').textContent='Filen är uppladdad. Skapar analysuppdrag…';
  const sent=await sb.rpc('zeus_ide_underlag_skicka',{p_sokvag:path,p_anteckning:note||null});
  if(generation!==ideaUploadGeneration)return;
  if(sent.error?.message?.includes('zeus_spärr:')){$('ideaUploadMessage').textContent='Filen laddades upp men uppdraget nekades: '+sent.error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,500)+'. Ingen automatisk omsändning. Sökväg: '+path;return;}
  if(sent.error||!sent.data||!/^[0-9a-f-]{36}$/.test(sent.data.underlag_id)||!/^[0-9a-f-]{36}$/.test(sent.data.task_id)||sent.data.status!=='vantar')throw new Error('unconfirmed');
  $('ideaUploadMessage').textContent='Underlaget är mottaget. Zeus hämtar det från kön, analyserar och skapar ett idékort. Följ varje steg under Efter uppladdningen.';$('ideaUpload').reset();ideaUploadMode();await loadIdeaUploads();
 }catch{if(generation===ideaUploadGeneration){ideaUploadUncertain=true;$('ideaUploadMessage').textContent='Svaret kunde inte bekräftas. Filen kan vara uppladdad och uppdraget kan ha skapats. Uppdatera status innan ett nytt försök. Ingen automatisk omsändning. Sökväg: '+path;}}
 finally{if(generation===ideaUploadGeneration){ideaUploadBusy=false;ideaUploadGate();}}
};
