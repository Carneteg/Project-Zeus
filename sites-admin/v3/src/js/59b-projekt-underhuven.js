// ---------- v3: Projekt → Under huven (cell) ----------
// Repo och versioner, projektfiler och rapporter för ett projekt. Samma källor och skrivningar som
// nuvarande sidas 19 (byggplatsen), 24b (zeus_projektfil_*, lagringen zeus-projektfiler och
// byggreferensen), 21a (kravversionen) och 09 (agent_reports). Varje källa läses för sig och filtreras på
// projektet; en källa som inte kan läsas visas som okänd. Rapporter visas bara när sökvägen hör till
// projektets slug, så att Zeus egna rapporter och portföljens veckorapport aldrig syns i cellen.
// Kortet Baslinje (59f-baslinje.js) visar läsningens läge och beställer en ny baslinje (237).
const UH_V3={
 filer:@contract("storage/zeus-projektfiler.json"),
 registrera:@contract("rpc/zeus_projektfil_registrera.args.schema.json"),
 anvand:@contract("rpc/zeus_projektfil_anvand.args.schema.json"),
 borja:@contract("rpc/zeus_projektfil_borttagning_borja.args.schema.json"),
 slutfor:@contract("rpc/zeus_projektfil_borttagning_slutfor.args.schema.json")
};
const UH_BUCKET=UH_V3.filer.bucket,UH_MAX_AKTIVA=UH_V3.filer.max_aktiva_ai_filer_per_projekt,UH_MAX_BYTES=UH_V3.filer.max_bytes,UH_MIME=UH_V3.filer.typer;
const UH_NAMN=/^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$/;
const UH_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera och kontrollera läget före ett nytt försök.';
let uhData=null,uhGen=0,uhUpptagen=false,uhMeddelande='',uhRapport=null;
const uhUuid=v=>typeof v==='string'&&PF_UUID.test(v);
const uhText=v=>v==null||typeof v==='string';
// ---- lokal formprövning där vykontrakt saknas (162 zeus_projektfil_status, zeus_projektbygge_referens, agent_reports) ----
const uhArFil=(f,pid)=>!!f&&uhUuid(f.id)&&f.project_id===pid&&typeof f.filnamn==='string'&&typeof f.storage_sokvag==='string'&&f.storage_sokvag.startsWith(pid+'/')
 &&typeof f.referens==='string'&&typeof f.anvand_i_ai==='boolean'&&typeof f.radering_begard==='boolean'&&uhText(f.anteckning);
const uhArBygge=(b,pid)=>!!b&&b.project_id===pid&&uhText(b.slug)&&uhText(b.senaste_commit)&&uhText(b.url)&&typeof b.referens==='string';
const uhArRapport=r=>!!r&&(Number.isInteger(r.id)||typeof r.id==='string')&&typeof r.path==='string'&&uhText(r.title)&&typeof r.updated_at==='string'&&uhText(r.content);
// En rapport hör till projektet när en mapp i sökvägen eller filnamnet (utan .md) är projektets slug.
function uhRapportHor(path,slug){
 if(typeof slug!=='string'||!/^[a-z0-9][a-z0-9-]*$/.test(slug))return false;
 return String(path).split('/').some((del,i,a)=>del===slug||i===a.length-1&&del.replace(/\.md$/,'')===slug);
}
// Samma lagringsnamn som 24b projektfilNamn: dolda filer och fel filtyp avvisas, resten saneras.
function uhFilnamn(name){
 const raw=String(name||'');
 if(!raw.trim()||raw.trim().startsWith('.'))throw new Error('Dolda filer (namn som börjar med punkt) laddas inte upp.');
 const punkt=raw.lastIndexOf('.'),ext=punkt>0?raw.slice(punkt+1).toLowerCase():'';
 if(!Object.hasOwn(UH_MIME,ext))throw new Error(raw+': tillåtet är txt, md, pdf eller docx.');
 const bas=raw.slice(0,punkt).normalize('NFKD').replace(/\p{M}+/gu,'').replace(/[^A-Za-z0-9._-]+/g,'-').replace(/[._-]{2,}/g,'-')
  .replace(/^[^A-Za-z0-9]+/,'').slice(0,199-ext.length).replace(/[._-]+$/,'');
 const namn=(bas||'fil')+'.'+ext;
 if(!UH_NAMN.test(namn))throw new Error(raw+': filnamnet kan inte sparas säkert.');
 return namn;
}
async function uhSha256(file){
 const digest=await crypto.subtle.digest('SHA-256',await file.arrayBuffer());
 return [...new Uint8Array(digest)].map(b=>b.toString(16).padStart(2,'0')).join('');
}

// ---- läsning ----
async function lasUnderhuven(pid){
 const egen=q=>q.eq('project_id',pid);
 const [infra,forlopp,drift,bygge,filer]=await Promise.all([
  las(async()=>(await lasVy('zeus_projekt_infrastruktur',STYR_V3.infra,q=>egen(q).limit(1))).find(r=>r.project_id===pid)||null),
  las(async()=>(await lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>egen(q).limit(1))).find(r=>r.project_id===pid)||null),
  las(async()=>(await lasVy('zeus_projekt_drift',STYR_V3.drift,q=>egen(q).limit(1))).find(r=>r.project_id===pid)||null),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projektbygge_referens').select('project_id,slug,senaste_commit,url,referens').eq('project_id',pid).limit(1),'Byggreferensen');if(!d.every(b=>uhArBygge(b,pid)))throw new Error('Byggreferensen har oväntad form');return d[0]||null;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projektfil_status').select('*').eq('project_id',pid).order('skapad',{ascending:true}).limit(100),'Projektfilerna');if(!d.every(f=>uhArFil(f,pid)))throw new Error('Projektfilerna har oväntad form');return d;})
 ]);
 const slug=infra.data?.slug||drift.data?.slug||bygge.data?.slug||null;
 const rapporter=!slug&&(infra.fel||drift.fel)?{fel:'Projektets slug kunde inte läsas, så rapporterna är okända'}:!slug?{data:null}:await las(async()=>{
  const d=await lasTabell(sb.from('agent_reports').select('id,path,title,updated_at').ilike('path','%'+slug+'%').order('updated_at',{ascending:false}).limit(100),'Rapporterna');
  if(!d.every(uhArRapport))throw new Error('Rapporterna har oväntad form');
  return d.filter(r=>uhRapportHor(r.path,slug)).slice(0,30);
 });
 const [versioner,baslinje]=await Promise.all([pcLasVersioner(pid),blLas(pid)]);
 return {pid,slug,infra,forlopp,bygge,filer,rapporter,versioner,baslinje};
}

// ---- visning ----
const uhAv=()=>uhUpptagen?' disabled':'';
function uhRepoHtml(d){
 let h='<section class="kort" id="uhRepo"><h2>Repo och versioner</h2>';
 const i=d.infra.data;
 if(d.infra.fel)h+='<p role="alert">Byggplatsen kunde inte läsas. Repo är okänt.</p>';
 else if(!i)h+='<p class="dampad">Ingen byggplats ännu.</p>';
 else{
  const repo=i.repo==='Carneteg/zeus-produkter'&&/^[a-z0-9][a-z0-9-]*$/.test(i.slug)?pdLank('https://github.com/Carneteg/zeus-produkter/tree/main/'+encodeURIComponent(i.slug),'GitHub · '+i.slug+'/'):esc(i.repo||'Repo saknas');
  h+='<p>'+repo+(i.vercel_project?' · Vercel: '+esc(i.vercel_project):' · Vercel förbereds')+'</p>';
 }
 const b=d.bygge.data;
 if(d.bygge.fel)h+='<p role="alert">Byggreferensen kunde inte läsas. Senaste version är okänd.</p>';
 else h+=b?'<p>Senaste commit: <code>'+esc(b.senaste_commit||'ej pushat')+'</code>'+(pdHttps(b.url)?' · '+pdLank(b.url,'Öppna bygget'):'')+'</p><p class="dampad">Referens: <code>'+esc(b.referens)+'</code></p>':'<p class="dampad">Inget bygge är registrerat ännu.</p>';
 const f=d.forlopp.data;
 h+=d.forlopp.fel?'<p role="alert">Förloppet kunde inte läsas. Kravversionen är okänd.</p>':'<p>Kravversion: <b>'+esc(String(f?.kravversion??0))+'</b> <span class="dampad">(ökar för varje tillägg i Arbetsrummet)</span></p>';
 return h+'</section>';
}
function uhFilerHtml(d){
 if(d.filer.fel)return pdOkand('Projektfiler',d.filer.fel);
 const rader=d.filer.data,aktiva=rader.filter(f=>f.anvand_i_ai).length;
 let h='<section class="kort" id="uhFiler"><h2>Projektfiler</h2><p class="dampad">Samma underlag till alla AI-modeller. '+aktiva+' av högst '+UH_MAX_AKTIVA+' används av AI · 10 MB per fil · txt, md, pdf eller docx.</p>'
  +'<form data-uh-form="ladda"><label>Välj filer <input name="filer" type="file" multiple accept=".txt,.md,.pdf,.docx" required></label> <label>Anteckning <input name="anteckning" maxlength="500"></label> <button type="submit"'+uhAv()+'>Ladda upp</button></form>';
 h+=rader.length?'<ul class="handelser">'+rader.map(f=>'<li><span class="vad"><b>'+esc(f.filnamn)+'</b>'+(f.anteckning?' · '+esc(f.anteckning):'')+'<br><code class="dampad">'+esc(f.referens)+'</code></span>'
  +'<label><input type="checkbox" data-uh-ai="'+esc(f.id)+'"'+(f.anvand_i_ai?' checked':'')+(f.radering_begard||uhUpptagen?' disabled':'')+'> Använd i AI</label> '
  +'<button type="button" data-uh-ta-bort="'+esc(f.id)+'"'+uhAv()+'>'+(f.radering_begard?'Slutför borttagning':'Ta bort')+'</button></li>').join('')+'</ul>':'<p class="dampad">Inga projektfiler uppladdade.</p>';
 return h+'<p class="dampad" role="status" id="uhStatus">'+esc(uhMeddelande)+'</p></section>';
}
function uhRapporterHtml(d){
 if(d.rapporter.fel)return pdOkand('Rapporter',d.rapporter.fel);
 let h='<section class="kort" id="uhRapporter"><h2>Rapporter</h2>';
 if(d.rapporter.data===null)return h+'<p class="dampad">Projektet har ingen slug än, så inga rapporter kan kopplas till det.</p></section>';
 const rader=d.rapporter.data;
 h+=rader.length?'<ul class="handelser">'+rader.map(r=>'<li><span class="num dampad">'+esc(tid(r.updated_at))+'</span><span class="vad"><button type="button" class="lank" data-uh-rapport="'+esc(String(r.id))+'">'+esc(r.title||r.path)+'</button><br><span class="dampad">'+esc(r.path)+'</span></span></li>').join('')+'</ul>':'<p class="dampad">Inga rapporter för projektet än.</p>';
 const v=uhRapport&&uhRapport.pid===d.pid?uhRapport:null;
 if(v)h+=v.fel?'<p role="alert">'+esc(v.fel)+'</p>':'<h3>'+esc(v.rad.title||v.rad.path)+'</h3><pre style="white-space:pre-wrap;word-break:break-word">'+esc(v.rad.content||'Rapporten är tom.')+'</pre>';
 return h+'</section>';
}
function uhRita(){if(uhData&&$('vy'))$('vy').innerHTML='<div data-uh-vy>'+uhRepoHtml(uhData)+blHtml(uhData)+pcVersionerHtml(uhData.versioner,uhData.pid)+uhFilerHtml(uhData)+uhRapporterHtml(uhData)+exHtml(uhData.pid)+'</div>';}
async function vyProjektUnderhuven(projekt){
 const vy=$('vy');
 if(!uhUuid(projekt)){uhData=null;vy.innerHTML='<div class="tom">Välj ett projekt i <a href="#portfolj">Portföljen</a>.</div>';return;}
 const gen=++uhGen;
 if(uhData&&uhData.pid!==projekt){uhMeddelande='';uhRapport=null;}
 const d=await lasUnderhuven(projekt);
 if(gen!==uhGen||aktuellRutt&&aktuellRutt.id!=='projekt/underhuven')return;
 uhData=d;uhRita();
 // CTA "Ladda upp underlag" (59f): scrolla till Projektfiler när ägaren kom hit via knappen.
 try{
  if(sessionStorage.getItem('zeus-bl-ladda-upp')===projekt){
   sessionStorage.removeItem('zeus-bl-ladda-upp');
   const s=$('uhFiler'),inp=s&&s.querySelector('input[type="file"]');
   if(s)s.scrollIntoView({behavior:'smooth',block:'start'});
   if(inp&&typeof inp.focus==='function')inp.focus();
  }
 }catch(_){}
}
function uhMeddela(t){uhMeddelande=t;const s=$('uhStatus');if(s)s.textContent=t;}
const uhFil=id=>uhData&&!uhData.filer.fel?uhData.filer.data.find(f=>f.id===id)||null:null;
const uhSparr=e=>String(e?.message||'').replace(/^[\s\S]*?zeus_spärr:\s*/,'').slice(0,300)||'Åtgärden nekades.';
async function uhSkriv(arbetar,gor){
 const pid=uhData?.pid;
 if(!pid||uhUpptagen)return false;
 uhUpptagen=true;uhMeddela(arbetar);
 let ok=false;
 try{ok=await gor(pid);return ok;}
 catch(e){uhMeddela(e&&e.visa?e.message:UH_OBEKRAFTAT);return false;}
 finally{uhUpptagen=false;if(aktuellRutt?.id==='projekt/underhuven')await vyProjektUnderhuven(pid);else uhRita();}
}
const uhVisa=t=>Object.assign(new Error(t),{visa:true});

// ---- skrivningar (24b) ----
// Uppladdning: alla filer prövas före första uppladdningen; registreringen prövas mot kontraktet och svaret
// ska nämna projektet. Ett tappat svar stäms av mot metadata innan objektet tas bort.
async function uhLaddaUpp(form){
 const filer=[...(form.querySelector?.('[name="filer"]')?.files||[])],anteckning=String(form.querySelector?.('[name="anteckning"]')?.value||'').trim()||null;
 if(!filer.length||!uhData||uhData.filer.fel)return false;
 const aktiva=uhData.filer.data.filter(f=>f.anvand_i_ai).length;
 if(aktiva+filer.length>UH_MAX_AKTIVA){uhMeddela('Högst '+UH_MAX_AKTIVA+' filer kan användas av AI. Inget laddades upp.');return false;}
 try{for(const f of filer){uhFilnamn(f.name);if(!(f.size>=1&&f.size<=UH_MAX_BYTES))throw new Error(f.name+': högst 10 MB och inte tom.');}}
 catch(e){uhMeddela(e.message+' Inget laddades upp.');return false;}
 return uhSkriv('Laddar upp…',async pid=>{
  for(const fil of filer){
   const namn=uhFilnamn(fil.name),typ=namn.split('.').pop(),sokvag=pid+'/'+crypto.randomUUID()+'/'+namn,sha=await uhSha256(fil);
   const args={p_project:pid,p_sokvag:sokvag,p_sha256:sha,p_anteckning:anteckning,p_anvand_i_ai:true};
   if(!schemaCheck(UH_V3.registrera,args))throw uhVisa(fil.name+': uppgifterna följer inte kontraktet. Inget laddades upp.');
   const upp=await sb.storage.from(UH_BUCKET).upload(sokvag,fil,{contentType:UH_MIME[typ],upsert:false});
   if(upp.error)throw uhVisa('Uppladdningen stoppades: '+String(upp.error.message||'okänt fel').slice(0,200));
   const reg=await sb.rpc('zeus_projektfil_registrera',args);
   if(!reg.error&&reg.data&&uhUuid(reg.data.id)&&reg.data.project_id===pid)continue;
   const koll=await sb.from('zeus_projektfil_status').select('id').eq('project_id',pid).eq('storage_sokvag',sokvag).eq('sha256',sha).limit(1);
   if(!koll.error&&Array.isArray(koll.data)&&koll.data.length===1)continue;
   if(koll.error||!Array.isArray(koll.data))throw new Error('obekräftat');
   await sb.storage.from(UH_BUCKET).remove([sokvag]);
   throw uhVisa('Registreringen nekades: '+uhSparr(reg.error));
  }
  uhMeddela('Projektfilerna är uppladdade och kopplade till AI-underlaget.');toast(uhMeddelande);return true;
 });
}
async function uhAnvand(id,pa){
 const f=uhFil(id);
 if(!f||f.radering_begard||f.anvand_i_ai===pa)return false;
 const args={p_fil:id,p_anvand_i_ai:pa};
 if(!schemaCheck(UH_V3.anvand,args))return false;
 if(pa&&uhData.filer.data.filter(x=>x.anvand_i_ai).length>=UH_MAX_AKTIVA){uhMeddela('Högst '+UH_MAX_AKTIVA+' filer kan användas av AI.');uhRita();return false;}
 return uhSkriv(pa?'Slår på…':'Slår av…',async()=>{
  const r=await sb.rpc('zeus_projektfil_anvand',args);
  if(r.error)throw uhVisa('Ändringen nekades: '+uhSparr(r.error));
  if(!r.data||r.data.id!==id||r.data.anvand_i_ai!==pa)throw new Error('obekräftat');
  uhMeddela(pa?'Filen används nu av AI.':'Filen är kvar men används inte av AI.');toast(uhMeddelande);return true;
 });
}
// Borttagning i två faser (162): markera, ta bort objektet, slutför först när databasen ser att det är borta.
async function uhTaBort(id){
 const f=uhFil(id);
 if(!f||!schemaCheck(UH_V3.borja,{p_fil:id})||!confirm('Ta bort '+f.filnamn+'?\nFilen raderas ur lagringen och används inte längre av AI. Det går inte att ångra.'))return false;
 return uhSkriv('Tar bort…',async pid=>{
  const b=await sb.rpc('zeus_projektfil_borttagning_borja',{p_fil:id});
  if(b.error)throw uhVisa('Borttagningen pausades säkert: '+uhSparr(b.error));
  if(!b.data||b.data.id!==id)throw new Error('obekräftat');
  if(!b.data.redan_borta){
   const s=b.data.storage_sokvag;
   if(b.data.project_id!==pid||typeof s!=='string'||!s.startsWith(pid+'/'))throw new Error('obekräftat');
   const rm=await sb.storage.from(UH_BUCKET).remove([s]);
   if(rm.error)throw uhVisa('Borttagningen pausades säkert: filen kunde inte tas bort ur lagringen. Försök igen.');
  }
  const s=await sb.rpc('zeus_projektfil_borttagning_slutfor',{p_fil:id});
  if(s.error)throw uhVisa('Borttagningen pausades säkert: '+uhSparr(s.error));
  if(!s.data||s.data.id!==id||!(s.data.borttagen===true||s.data.redan_borta===true))throw new Error('obekräftat');
  uhMeddela('Projektfilen är borttagen.');toast(uhMeddelande);return true;
 });
}
async function uhOppnaRapport(id){
 const d=uhData;
 if(!d||d.rapporter.fel||!d.rapporter.data)return false;
 if(uhRapport&&uhRapport.pid===d.pid&&String(uhRapport.rad?.id)===id){uhRapport=null;uhRita();return true;}
 const rad=d.rapporter.data.find(r=>String(r.id)===id);
 if(!rad)return false;
 const r=await las(async()=>{
  const x=await lasTabell(sb.from('agent_reports').select('id,path,title,content,updated_at').eq('id',rad.id).limit(1),'Rapporten');
  if(x.length!==1||!uhArRapport(x[0])||!uhRapportHor(x[0].path,d.slug))throw new Error('Rapporten hör inte till projektet');
  return x[0];
 });
 if(uhData!==d)return false;
 uhRapport=r.fel?{pid:d.pid,fel:r.fel,rad}:{pid:d.pid,rad:r.data};uhRita();return true;
}
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-uh-form]');if(!f)return;e.preventDefault();uhLaddaUpp(f);});
document.addEventListener('change',e=>{const c=e.target?.closest?.('[data-uh-ai]');if(!c)return;uhAnvand(c.dataset.uhAi,!!c.checked);});
document.addEventListener('click',e=>{
 const t=e.target?.closest?.('[data-uh-ta-bort]');if(t&&!t.disabled){uhTaBort(t.dataset.uhTaBort);return;}
 const r=e.target?.closest?.('[data-uh-rapport]');if(r)uhOppnaRapport(r.dataset.uhRapport);
});
