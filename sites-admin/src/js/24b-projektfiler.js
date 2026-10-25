// ---------- Projektfiler och gemensam AI-kontext ----------
const PROJEKTFIL_BUCKET='zeus-projektfiler';
const PROJEKTFIL_MAX=5;
const PROJEKTFIL_MIME={
  txt:'text/plain',md:'text/markdown',pdf:'application/pdf',
  docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
};
const projektfilCache=new Map();

function projektfilerHtml(projectId){
  return `<section class="project-panel projektfiler" data-projektfiler="${esc(projectId)}"><div class="pf-head"><div><p class="eyebrow">Projektminne</p><h3>Filer och byggreferens</h3></div><span class="muted">Samma underlag till alla AI-modeller</span></div>
    <form data-projektfil-form="${esc(projectId)}"><label>Välj filer <input name="filer" type="file" multiple accept=".txt,.md,.pdf,.docx" required></label><label>Anteckning <input name="anteckning" maxlength="500" placeholder="Vad filerna används till"></label><button type="submit">Ladda upp</button><p class="muted">Högst ${PROJEKTFIL_MAX} aktiva filer · 10 MB per fil · txt, md, pdf eller docx.</p></form>
    <div data-projektfil-list="${esc(projectId)}" aria-live="polite"><span class="muted">Läser projektfiler…</span></div></section>`;
}

async function loadProjektfiler(projectId){
  const target=document.querySelector(`[data-projektfil-list="${CSS.escape(projectId)}"]`);
  if(!target)return;
  const [files,build]=await Promise.all([
    sb.from('zeus_projektfil_status').select('*').eq('project_id',projectId).order('skapad',{ascending:true}),
    sb.from('zeus_projektbygge_referens').select('slug,senaste_commit,url,referens').eq('project_id',projectId).maybeSingle()
  ]);
  if(files.error||build.error){target.innerHTML='<p class="pj-inaktuell">Projektfilerna kunde inte läsas. Inget underlag har ändrats.</p>';return;}
  const rows=files.data||[]; projektfilCache.set(projectId,rows);
  const b=build.data;
  const buildHtml=b?`<div class="pf-build"><b>Aktuellt bygge</b><code>${esc(b.referens)}</code>${safeUrl(b.url)?`<a href="${esc(safeUrl(b.url))}" target="_blank" rel="noopener">Öppna bygget</a>`:''}</div>`:'<p class="muted">Inget bygge är registrerat ännu.</p>';
  const filesHtml=rows.length?rows.map(row=>`<article class="pf-file"><div><b>${esc(row.filnamn)}</b><code>${esc(row.referens)}</code>${row.anteckning?`<p>${esc(row.anteckning)}</p>`:''}</div><div class="pf-actions"><label class="pf-switch"><input type="checkbox" data-projektfil-toggle="${esc(row.id)}" data-project="${esc(projectId)}" ${row.anvand_i_ai?'checked':''} ${row.radering_begard?'disabled':''}> Använd i AI-uppdrag</label><button type="button" class="danger" data-projektfil-delete="${esc(row.id)}" data-project="${esc(projectId)}">${row.radering_begard?'Slutför borttagning':'Ta bort'}</button></div></article>`).join(''):'<p class="muted">Inga projektfiler uppladdade.</p>';
  target.innerHTML=buildHtml+filesHtml;
}

// Samma mönster som databasen (162): första tecknet en bokstav eller siffra, högst 200 tecken.
const PROJEKTFIL_NAMN=/^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$/;
// Lagringsnamnet före uppladdning. Dolda filer (namn som börjar med punkt) avvisas, liksom fel
// filtyp; resten saneras: diakritiska tecken tas bort, otillåtna tecken blir bindestreck och
// filändelsen behålls.
function projektfilNamn(name){
  const raw=String(name||'');
  if(!raw.trim()||raw.trim().startsWith('.'))throw new Error('Dolda filer (namn som börjar med punkt) laddas inte upp.');
  const punkt=raw.lastIndexOf('.');
  const ext=punkt>0?raw.slice(punkt+1).toLowerCase():'';
  if(!PROJEKTFIL_MIME[ext])throw new Error(`${raw}: tillåtet är txt, md, pdf eller docx.`);
  let bas=raw.slice(0,punkt).normalize('NFKD').replace(/\p{M}+/gu,'')
    .replace(/[^A-Za-z0-9._-]+/g,'-').replace(/[._-]{2,}/g,'-')
    .replace(/^[^A-Za-z0-9]+/,'').slice(0,199-ext.length).replace(/[._-]+$/,'');
  const namn=`${bas||'fil'}.${ext}`;
  if(!PROJEKTFIL_NAMN.test(namn))throw new Error(`${raw}: filnamnet kan inte sparas säkert.`);
  return namn;
}
async function projektfilSha256(file){
  const digest=await crypto.subtle.digest('SHA-256',await file.arrayBuffer());
  return [...new Uint8Array(digest)].map(byte=>byte.toString(16).padStart(2,'0')).join('');
}

async function uploadProjektfiler(form){
  const projectId=form.dataset.projektfilForm;
  const files=[...(form.elements.filer.files||[])];
  const active=(projektfilCache.get(projectId)||[]).filter(x=>x.anvand_i_ai).length;
  if(!files.length)return;
  if(active+files.length>PROJEKTFIL_MAX){toast(`Högst ${PROJEKTFIL_MAX} filer kan användas av AI.`);return;}
  form.querySelector('button').disabled=true;
  try{
    // Alla filer prövas innan någon laddas upp, så en dold eller otillåten fil inte lämnar halva urvalet uppladdat.
    for(const file of files)projektfilNamn(file.name);
    for(const file of files){
      const namn=projektfilNamn(file.name),typ=namn.split('.').pop(),mime=PROJEKTFIL_MIME[typ];
      if(file.size<1||file.size>10485760)throw new Error(`${file.name}: högst 10 MB och inte tom.`);
      const path=`${projectId}/${crypto.randomUUID()}/${namn}`;
      const sha256=await projektfilSha256(file);
      const uploaded=await sb.storage.from(PROJEKTFIL_BUCKET).upload(path,file,{contentType:mime,upsert:false});
      if(uploaded.error)throw uploaded.error;
      const registered=await sb.rpc('zeus_projektfil_registrera',{p_project:projectId,p_sokvag:path,p_sha256:sha256,p_anteckning:form.elements.anteckning.value||null,p_anvand_i_ai:true});
      if(registered.error){
        const check=await sb.from('zeus_projektfil_status').select('id').eq('project_id',projectId).eq('storage_sokvag',path).eq('sha256',sha256).maybeSingle();
        if(check.data)continue;
        if(!check.error)await sb.storage.from(PROJEKTFIL_BUCKET).remove([path]);
        if(check.error)throw new Error('Registreringens svar tappades och kunde inte stämmas av. Filen har inte raderats; försök inte igen innan sidan uppdaterats.');
        throw registered.error;
      }
    }
    form.reset(); toast('Projektfilerna är uppladdade och kopplade till AI-underlaget.');
    await loadProjektfiler(projectId);
  }catch(error){toast('Uppladdningen stoppades: '+(error.message||error));await loadProjektfiler(projectId);}
  finally{form.querySelector('button').disabled=false;}
}

document.addEventListener('submit',event=>{
  const form=event.target.closest('[data-projektfil-form]');
  if(!form)return; event.preventDefault(); uploadProjektfiler(form);
});
document.addEventListener('change',async event=>{
  const input=event.target.closest('[data-projektfil-toggle]');
  if(!input)return;
  input.disabled=true;
  const result=await sb.rpc('zeus_projektfil_anvand',{p_fil:input.dataset.projektfilToggle,p_anvand_i_ai:input.checked});
  if(result.error){input.checked=!input.checked;toast('Ändringen stoppades: '+result.error.message);}
  else toast(input.checked?'Filen används nu av AI.':'Filen är kvar men används inte av AI.');
  input.disabled=false; await loadProjektfiler(input.dataset.project);
});
document.addEventListener('click',async event=>{
  const button=event.target.closest('[data-projektfil-delete]');
  if(!button)return;
  button.disabled=true;
  const id=button.dataset.projektfilDelete,projectId=button.dataset.project;
  try{
    const started=await sb.rpc('zeus_projektfil_borttagning_borja',{p_fil:id});
    if(started.error)throw started.error;
    if(!started.data.redan_borta){
      const removed=await sb.storage.from(PROJEKTFIL_BUCKET).remove([started.data.storage_sokvag]);
      if(removed.error)throw removed.error;
    }
    const finished=await sb.rpc('zeus_projektfil_borttagning_slutfor',{p_fil:id});
    if(finished.error)throw finished.error;
    toast('Projektfilen är borttagen.');
  }catch(error){toast('Borttagningen pausades säkert: '+(error.message||error));}
  await loadProjektfiler(projectId);
});

const projektfilerStyle=document.createElement('style');
projektfilerStyle.textContent=`
.projektfiler{margin-top:18px}.pf-head,.pf-file,.pf-build{display:flex;justify-content:space-between;gap:16px;align-items:flex-start}.pf-head h3{margin-top:0}
.projektfiler form{display:grid;grid-template-columns:1fr 1fr auto;gap:10px;align-items:end;padding:12px;border:1px solid var(--border);border-radius:12px}.projektfiler label{display:grid;gap:5px}.projektfiler form p{grid-column:1/-1;margin:0}
.pf-build,.pf-file{margin-top:10px;padding:11px;border:1px solid var(--border);border-radius:10px}.pf-file code,.pf-build code{display:block;margin-top:4px;overflow-wrap:anywhere}.pf-file p{margin:5px 0 0}.pf-actions{display:grid;gap:8px;justify-items:end}.pf-switch{display:flex!important;grid-auto-flow:column;white-space:nowrap}
@media(max-width:720px){.projektfiler form{grid-template-columns:1fr}.pf-head,.pf-file,.pf-build{display:block}.pf-switch{margin-top:10px;white-space:normal}}
`;
document.head.append(projektfilerStyle);

const projectDetailWithoutFiles=projectDetailHtml;
projectDetailHtml=function(id,iFlik){
  const html=projectDetailWithoutFiles(id,iFlik);
  if(!html)return html;
  queueMicrotask(()=>loadProjektfiler(id));
  return html.replace('</main></div>',projektfilerHtml(id)+'</main></div>');
};
// ---------- End projektfiler ----------
