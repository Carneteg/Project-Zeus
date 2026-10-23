// ---------- Utvecklingsdashboard: Zeus kärna och projekt ----------
const UTV_LAGEN={byggt:'Byggt',pagar:'Pågår',nasta:'Nästa',blockerat:'Blockerat'};

function utvLage(kind,row){
  const status=String(row?.status||'').toLowerCase();
  if(kind==='bestallning'){
    if(status==='levererad')return row.commit_sha&&row.tester_ok===true?'byggt':'blockerat';
    if(status==='bygge')return 'pagar';
    if(['eskalerad','stoppad'].includes(status))return 'blockerat';
    return 'nasta';
  }
  if(kind==='bygguppdrag')return status==='fel'?'blockerat':'nasta';
  if(['success','succeeded','completed','done','klar','levererad'].includes(status))return 'byggt';
  if(['running','claimed','in_progress','pagar','bygge'].includes(status))return 'pagar';
  if(['failed','error','blocked','aborted','cancelled','eskalerad','stoppad'].includes(status))return 'blockerat';
  return 'nasta';
}
function utvDatum(value){
  if(!value)return 'Tid saknas';
  const date=new Date(value);
  return Number.isNaN(date.getTime())?'Tid saknas':date.toLocaleString('sv-SE',{dateStyle:'short',timeStyle:'short'});
}
function utvPengar(value){
  if(value===null||value===undefined||value==='')return 'Kostnad saknas';
  const amount=Number(value);
  return Number.isFinite(amount)?amount.toLocaleString('sv-SE',{maximumFractionDigits:2})+' kr':'Kostnad saknas';
}
function utvKortId(value){
  const id=String(value||'');
  return id.length>12?id.slice(0,8)+'…':id||'id saknas';
}
function utvProjektNyckel(project){
  return String(project?.name||project?.title||project?.slug||'').toLocaleLowerCase('sv-SE').normalize('NFKD').replace(/[^a-z0-9]+/g,' ').trim();
}
function utvAktivtProjekt(project){
  return ['aktiv','pausad'].includes(String(project?.status||'').toLowerCase());
}
function utvDubletter(projects){
  const grupper=new Map();
  for(const project of projects||[]){
    const key=utvProjektNyckel(project);
    if(!key)continue;
    if(!grupper.has(key))grupper.set(key,[]);
    grupper.get(key).push(project);
  }
  return [...grupper.values()].filter(group=>group.length>1);
}
function utvSakertGithub(url){
  try{
    const parsed=new URL(url);
    return parsed.protocol==='https:'&&parsed.hostname==='github.com';
  }catch{return false;}
}
function utvBevis(kind,row){
  if(kind==='bestallning'){
    if(row.commit_sha&&row.tester_ok===true)return 'Commit '+esc(String(row.commit_sha).slice(0,12))+' · tester gröna';
    if(row.commit_sha)return 'Commit '+esc(String(row.commit_sha).slice(0,12))+' · tester inte bekräftade';
    return row.branch?'Gren '+esc(row.branch)+' · leveranskvitto saknas':'Leveranskvitto saknas';
  }
  if(kind==='bygguppdrag'){
    if(utvSakertGithub(row.github_url))return '<a href="'+esc(row.github_url)+'" target="_blank" rel="noopener">GitHub #'+esc(row.github_nummer||'öppna')+'</a>';
    return row.status==='fel'?esc(row.fel||'Felorsak saknas'):'GitHub-ärende saknas';
  }
  return 'Databasuppdrag '+esc(utvKortId(row.id));
}
function utvTitel(kind,row){
  if(kind==='bestallning'||kind==='bygguppdrag')return row.titel||'Namnlöst bygguppdrag';
  return row.goal||row.title||'Namnlöst uppdrag';
}
function utvAnsvarig(kind,row){
  if(kind==='bygguppdrag')return row.byggare||'Ej tilldelad';
  if(kind==='bestallning')return 'Zeus byggkedja';
  return row.source||row.agent||'Ej registrerad';
}
function utvPost(kind,row,scope){
  return {
    kind,row,scope,
    lage:utvLage(kind,row),
    titel:utvTitel(kind,row),
    ansvarig:utvAnsvarig(kind,row),
    kostnad:kind==='bestallning'?row.forbrukat_sek:row.cost_sek,
    datum:row.updated_at||row.created_at
  };
}

// ---------- Dashboard DOM ----------
VIEW_LABELS.utveckling='Utveckling';
VIEW_DESCRIPTIONS.utveckling='Vad som är byggt, pågår, står näst och är blockerat — för Zeus och varje projekt.';

const utvView=document.createElement('section');
utvView.id='view-utveckling';
utvView.className='app-view';
utvView.dataset.view='utveckling';
utvView.hidden=true;
utvView.innerHTML='<div class="utv-head"><div><p class="eyebrow">Byggstatus</p><h2>Zeus utveckling</h2><p class="muted">Kärnan och affärsprojekten hålls isär. Status kommer från registrerade uppdrag och leveranskvitton.</p></div><button id="utvRefresh" type="button" class="secondary">Uppdatera</button></div><div id="utvMessage" class="muted" aria-live="polite"></div><div id="utvSummary" class="utv-summary"></div><div id="utvBody"></div>';
$('app').append(utvView);

const utvStyle=document.createElement('style');
utvStyle.textContent=`
.utv-head{display:flex;justify-content:space-between;align-items:flex-start;gap:16px;margin-bottom:14px}
.utv-head h2{margin:.15rem 0}.utv-summary{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px;margin:14px 0 18px}
.utv-metric{border:1px solid var(--border);border-radius:12px;padding:12px;background:var(--surface)}
.utv-metric b{display:block;font-size:24px;margin-top:4px}.utv-section{margin:0 0 18px}
.utv-section>header{display:flex;justify-content:space-between;gap:12px;align-items:flex-end;margin-bottom:8px}
.utv-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:10px}
.utv-card{border:1px solid var(--border);border-radius:12px;padding:12px;background:var(--surface)}
.utv-card h4{margin:7px 0}.utv-card p{margin:5px 0}.utv-pill{display:inline-block;border-radius:999px;padding:3px 8px;font-size:12px;font-weight:700}
.utv-pill-byggt{background:color-mix(in srgb,var(--green) 18%,transparent);color:var(--green)}
.utv-pill-pagar{background:color-mix(in srgb,var(--blue) 18%,transparent);color:var(--blue)}
.utv-pill-nasta{background:color-mix(in srgb,var(--amber) 18%,transparent);color:var(--amber)}
.utv-pill-blockerat{background:color-mix(in srgb,var(--red) 18%,transparent);color:var(--red)}
.utv-proof{font-size:12px;color:var(--muted)}.utv-duplicate{border-left:3px solid var(--amber);padding:8px 10px;margin:8px 0}
@media(max-width:700px){.utv-summary{grid-template-columns:repeat(2,minmax(0,1fr))}.utv-head{display:block}.utv-head button{margin-top:10px}}
`;
document.head.append(utvStyle);

function utvCard(post){
  const detail=post.kind==='bygguppdrag'&&post.row.fel?'<p>'+esc(post.row.fel)+'</p>':'';
  return '<article class="utv-card" data-utv-lage="'+post.lage+'"><span class="utv-pill utv-pill-'+post.lage+'">'+UTV_LAGEN[post.lage]+'</span><h4>'+esc(post.titel)+'</h4>'+detail+'<p><b>Ansvarig:</b> '+esc(post.ansvarig)+'</p><p><b>Kostnad:</b> '+esc(utvPengar(post.kostnad))+'</p><p class="utv-proof"><b>Bevis:</b> '+utvBevis(post.kind,post.row)+'</p><p class="utv-proof">'+esc(utvDatum(post.datum))+'</p></article>';
}
function utvProjektNamn(project){return project.name||project.title||project.slug||'Namnlöst projekt';}
function utvProjectSection(project){
  const tasks=(PF.tasks||[]).filter(task=>task.board_project_id===project.id).map(task=>utvPost('task',task,'projekt'));
  const harFramdrift=tasks.some(task=>task.lage==='pagar'||task.lage==='nasta');
  if(!harFramdrift&&project.next_action)tasks.push({kind:'next',row:{id:'next-'+project.id},scope:'projekt',lage:'nasta',titel:project.next_action,ansvarig:'Zeus plan',kostnad:null,datum:project.updated_at||project.created_at});
  const cards=tasks.length?tasks.map(utvCard).join(''):'<p class="muted">Inga registrerade bygguppdrag för projektet.</p>';
  const href=project.id?'#projekt/'+encodeURIComponent(project.id):'#projects';
  return '<section class="utv-section"><header><div><p class="eyebrow">Projekt</p><h3>'+esc(utvProjektNamn(project))+'</h3></div><a href="'+href+'">Öppna projektet</a></header><div class="utv-grid">'+cards+'</div></section>';
}
function utvCorePosts(){
  const best=(thinData.zeus_bestallning_status?.rows||[]).map(row=>utvPost('bestallning',row,'zeus'));
  const tickets=(thinData.zeus_bygguppdrag?.rows||[]).map(row=>utvPost('bygguppdrag',row,'zeus'));
  return [...best,...tickets].sort((a,b)=>new Date(b.datum||0)-new Date(a.datum||0));
}
function renderUtveckling(){
  const coreErrors=['zeus_bestallning_status','zeus_bygguppdrag'].filter(key=>thinData[key]?.error);
  const projectError=typeof pfFel!=='undefined'&&pfFel;
  const projects=(PF.projects||[]).filter(utvAktivtProjekt);
  const aktivaProjektId=new Set(projects.map(project=>project.id));
  const posts=[...utvCorePosts(),...(PF.tasks||[]).filter(row=>aktivaProjektId.has(row.board_project_id)).map(row=>utvPost('task',row,'projekt'))];
  const counts={byggt:0,pagar:0,nasta:0,blockerat:0};
  posts.forEach(post=>counts[post.lage]++);
  $('utvSummary').innerHTML=Object.keys(counts).map(key=>'<div class="utv-metric"><span>'+UTV_LAGEN[key]+'</span><b>'+counts[key]+'</b></div>').join('');
  const unknown=[];
  if(coreErrors.length)unknown.push('Zeus byggdata kunde inte läsas och är okänd, inte tom');
  if(projectError)unknown.push('projektdata kunde inte uppdateras; senast lyckade data visas');
  $('utvMessage').textContent=unknown.length?'⚠ '+unknown.join('. ')+'.':'Senast sammanställd '+new Date().toLocaleString('sv-SE')+'.';

  const core=utvCorePosts();
  let html='<section class="utv-section"><header><div><p class="eyebrow">Zeus kärna</p><h3>Byggkedjan för Zeus</h3></div><span class="muted">Separat från affärsprojekten</span></header><div class="utv-grid">'+(core.length?core.map(utvCard).join(''):'<p class="muted">'+(coreErrors.length?'Status okänd på grund av läsfel.':'Inga registrerade kärnuppdrag.')+'</p>')+'</div></section>';

  const duplicates=utvDubletter(projects);
  if(duplicates.length)html+='<section class="utv-section"><div class="utv-duplicate"><b>Möjliga dubbletter:</b> '+duplicates.map(group=>group.map(utvProjektNamn).join(' / ')).map(esc).join(', ')+'. Kontrollera innan ett nytt projekt byggs.</div></section>';
  html+=projects.length?projects.map(utvProjectSection).join(''):'<section class="utv-section"><h3>Projekt</h3><p class="muted">'+(projectError?'Projektstatus är okänd på grund av läsfel.':'Inga projekt är registrerade.')+'</p></section>';
  $('utvBody').innerHTML=html;
}

const utvLoadPortfolio=loadPortfolio;
loadPortfolio=async function(){const result=await utvLoadPortfolio.apply(this,arguments);renderUtveckling();return result;};
const utvLoadThin=loadThin;
loadThin=async function(){const result=await utvLoadThin.apply(this,arguments);renderUtveckling();return result;};
if(typeof resetThin==='function'){
  const utvResetThin=resetThin;
  resetThin=function(){const result=utvResetThin.apply(this,arguments);renderUtveckling();return result;};
}
$('utvRefresh').onclick=async()=>{
  const button=$('utvRefresh');button.disabled=true;$('utvMessage').textContent='Uppdaterar…';
  try{await Promise.all([loadPortfolio(),loadThin(true)]);renderUtveckling();}
  finally{button.disabled=false;}
};
renderUtveckling();
showView(location.hash);
