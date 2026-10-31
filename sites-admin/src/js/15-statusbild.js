// QA-granskningen 2026-10-18 (P1): översikten sammanfattar samma driftdata som
// Drift. Aktuella blockerare och historiska varningar (senaste nattkörningens
// självtester) visas var för sig. En källa som inte kunde läsas visas som okänd,
// aldrig som frisk; kontakt med databasen är ingen friskförklaring.
function ensureBlockerCard(){
 const found=$('blockerBody');if(found)return found;
 const anchor=$('attentionBody'),host=anchor&&(anchor.closest('section.card')||anchor.parentElement);
 if(!host||!host.parentElement)return null;
 const card=document.createElement('section');card.className='card';card.id='card-blockers';
 card.innerHTML='<h2>Kräver åtgärd</h2><div id="blockerBody" aria-live="polite"><span class="muted">Kontrollerar körningen…</span></div>';
 host.parentElement.insertBefore(card,host);
 return $('blockerBody');
}
function latestNightRun(rows){
 const latest=new Map();for(const r of rows)if(!latest.has(r.funktion))latest.set(r.funktion,r);
 const all=[...latest.values()];
 return {red:all.filter(r=>Number(r.ok)<Number(r.totalt)),date:all.reduce((m,r)=>String(r.kord_at||'')>m?String(r.kord_at):m,'')};
}
function blockerDate(v){const d=new Date(v);return Number.isNaN(d.getTime())?'okänt datum':d.toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',dateStyle:'short',timeStyle:'short'});}
function blockerAktivtProjekt(projectId){
 const projects=typeof PF==='object'&&PF&&PF.loaded?PF.projects:null;
 if(!projectId||!Array.isArray(projects))return true;
 const project=projects.find(p=>p.id===projectId);
 return !project||['aktiv','pausad'].includes(String(project.status||'').toLowerCase());
}
function statusBlockers(){
 const current=[],history=[],unknown=[];
 const data=typeof thinData==='object'&&thinData?thinData:{};
 if(typeof thinLoaded==='undefined'||!thinLoaded)unknown.push('fastnade uppdrag, självtesterna och projekten');
 else{
  const felko=data.zeus_felko;
  if(!felko||felko.error)unknown.push('fastnade uppdrag');
  else{const n=felko.rows.filter(r=>rowScope('zeus_felko',r)).length;if(n)current.push({text:n+(n===1?' fastnat uppdrag väntar':' fastnade uppdrag väntar')+' på Kör igen eller Avfärda.',href:'#card-drift'});}
  // 133: ett projekt där budgeten inte räcker eller kostnadstaket stoppade ett bygge.
  const forlopp=data.zeus_projekt_forlopp;
  if(forlopp&&!forlopp.error)for(const r of forlopp.rows.filter(r=>r.kraver_atgard&&blockerAktivtProjekt(r.project_id)))current.push({text:'Projekt '+r.projekt+': '+r.kraver_atgard+' Höj budgeten eller minska scope.',href:'#card-project-v2'});
  if(forlopp&&!forlopp.error&&typeof projektByggLage==='function')for(const r of forlopp.rows.filter(r=>blockerAktivtProjekt(r.project_id))){const l=projektByggLage(r);if(l)current.push({text:'Projekt '+r.projekt+': bygget misslyckades och ingen körning pågår. '+l.orsak+(l.moln?' '+l.moln:''),href:'#card-project-v2'});}
  // 131: väntande uppdrag som ingen aktiv worker kan ta, med orsaken från databasen.
  const blocked=data.zeus_uppdrag_blockerade;
  // 131 är inte installerad i alla databaser; en saknad vy är ingen okänd kontroll (Tobias 2026-10-31).
  if(blocked?.saknas){}
  else if(!blocked||blocked.error)unknown.push('väntande uppdrag');
  else{const groups=new Map();for(const r of blocked.rows.filter(r=>rowScope('zeus_uppdrag_blockerade',r))){groups.set(r.orsak,(groups.get(r.orsak)||0)+1);}
   for(const [orsak,n] of groups)current.push({text:n+(n===1?' uppdrag kan inte starta: ':' uppdrag kan inte starta: ')+orsak,href:'#card-drift'});}
  const projects=data.zeus_projekt_drift;
  if(!projects||projects.error)current.push({text:'Projektlistan kunde inte hämtas. Projektstatus är okänd, inte noll.',href:'#card-project-v2'});
  const tests=data.zeus_selftest_logg;
  if(!tests||tests.error)unknown.push('självtesterna');
  else{const night=latestNightRun(tests.rows);if(night.red.length)history.push({text:'Senaste nattkörningen ('+blockerDate(night.date)+'): '+night.red.length+' självtester röda ('+night.red.slice(0,3).map(r=>r.funktion).join(', ')+'). Felet kan vara rättat under dagen; nästa nattkörning visar det.',href:'#card-driftstatus'});}
 }
 if(typeof ideaUploadCheckedAt!=='undefined'&&ideaUploadCheckedAt){
  const n=ideaUploadRows.filter(x=>x.lage==='misslyckad'||x.lage==='analyseras'&&x.uppdrag_status==='failed').length;
  if(n)current.push({text:n+' filanalys'+(n===1?'':'er')+' misslyckades; ingen idé skapades.',href:'#ideaUploadList'});
 }else unknown.push('filanalyserna');
 const cloud=$('cloudState')?.textContent||'';
 if(cloud.startsWith('Inte aktiverad'))current.push({text:'Molnagenten är inte aktiverad: Zeus arbetar bara när datorn är på.',href:'#card-updates'});
 return {current,history,unknown};
}
function renderBlockers(){
 const el=ensureBlockerCard();if(!el)return;
 const {current,history,unknown}=statusBlockers();
 const item=x=>'<li><a href="'+esc(x.href)+'">'+esc(x.text)+'</a></li>';
 let html='';
 if(current.length)html+='<h3>Aktuellt</h3><ul class="blockers">'+current.map(item).join('')+'</ul>';
 if(history.length)html+='<h3>Historiskt</h3><ul class="blockers">'+history.map(item).join('')+'</ul>';
 if(unknown.length)html+='<p class="muted">Inte kontrollerat ännu: '+esc(unknown.join(', '))+'. Okänt räknas inte som friskt.</p>';
 el.innerHTML=html||'<p>Inga aktuella blockerare bland fastnade uppdrag, kön, projekten, filanalyserna eller nattens självtester.</p>';
}
async function loadBlockers(){
 renderBlockers();
 await Promise.allSettled([typeof loadThin==='function'?loadThin():null,typeof loadIdeaUploads==='function'?loadIdeaUploads():null]);
 renderBlockers();
}
