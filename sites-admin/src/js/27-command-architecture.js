const PROJECT_STAGES = Object.freeze({
  vantar: "Väntar på bygge",
  bygger: "Byggs",
  klar: "I drift",
  unknown: "Okänd fas",
});

const WORK_LANES = Object.freeze({
  built: "Byggt",
  now: "Pågår",
  next: "Kommer",
  blocked: "Problem",
});

const finite = value => Number.isFinite(Number(value));

function deriveProjectSnapshot(project, now = new Date()) {
  const stageKey = PROJECT_STAGES[project?.bygg_status] ? project.bygg_status : "unknown";
  const spent = finite(project?.forbrukat_bygge_sek) ? Number(project.forbrukat_bygge_sek) : null;
  const budget = finite(project?.budget_bygge_sek) ? Number(project.budget_bygge_sek) : null;
  const latest = project?.senaste_uppdrag ? new Date(project.senaste_uppdrag) : null;
  const ageDays = latest && !Number.isNaN(latest.getTime())
    ? Math.floor((now.getTime() - latest.getTime()) / 86400000)
    : null;

  let health = { key: "unknown", label: "Okänd", reason: "Underlag saknas" };
  if (project?.projekt_status === "pausad") health = { key: "paused", label: "Pausat", reason: "Projektet är pausat" };
  else if (project?.projekt_status === "dödad") health = { key: "stopped", label: "Avslutat", reason: "Projektet är avslutat" };
  else if (budget !== null && spent !== null && spent > budget) health = { key: "critical", label: "Kritiskt", reason: "Byggebudgeten är överskriden" };
  else if (ageDays !== null && ageDays > 14 && project?.bygg_status !== "klar") health = { key: "attention", label: "Behöver uppmärksamhet", reason: `Ingen registrerad aktivitet på ${ageDays} dagar` };
  else if (project?.projekt_status === "aktiv") health = { key: "healthy", label: "Stabilt", reason: "Ingen verifierad avvikelse" };

  return {
    stage: { key: stageKey, label: PROJECT_STAGES[stageKey] },
    health,
    budget: { spent, budget, remaining: spent !== null && budget !== null ? budget - spent : null },
    ageDays,
  };
}

function deriveWorkLane(item) {
  const status = String(item?.status || "").toLowerCase();
  if (["completed", "done_test", "levererad"].includes(status)) return "built";
  if (["claimed", "running", "bygge", "utvardering"].includes(status)) return "now";
  if (["failed", "cancelled", "aborted", "eskalerad", "waiting_approval"].includes(status)) return "blocked";
  return "next";
}

function evidenceKind(value) {
  return ["fact", "assessment", "forecast", "recommendation"].includes(value) ? value : "fact";
}

// ---------- Command architecture: portfolio → Zeus → project ----------
function dashboardTaskCard(task){
 const title=recentTaskTitle(task.goal||task.mal||task.titel||'Uppdrag');
 return `<article class="lane-item"><b>${esc(title)}</b><small>${esc(taskStatusLabel(task.status||'pending'))}${task.cost_sek==null?'':' · '+esc(thinMoney(task.cost_sek))}</small></article>`;
}
function renderLaneBoard(tasks){
 const groups={built:[],now:[],next:[],blocked:[]};for(const task of tasks||[])groups[deriveWorkLane(task)].push(task);
 return `<div class="lane-grid">${Object.entries(WORK_LANES).map(([key,label])=>`<section class="lane ${key}"><h3>${esc(label)} <span>${groups[key].length}</span></h3>${groups[key].slice(0,5).map(dashboardTaskCard).join('')||'<p class="lane-empty">Inget verifierat i denna kolumn.</p>'}</section>`).join('')}</div>`;
}
function ensureExecutiveSections(){
 const view=$('view-overview');if(!view||$('executiveExceptions'))return;
 const exceptions=document.createElement('section');exceptions.id='executiveExceptions';exceptions.className='card';
 const portfolio=document.createElement('section');portfolio.id='executivePortfolio';portfolio.className='card';
 const ai=document.createElement('section');ai.id='executiveAi';ai.className='card';
 const attention=$('attention');attention.before(exceptions);attention.after(portfolio,ai);
}
function renderExecutiveOverview(){
 ensureExecutiveSections();if(!$('executiveExceptions'))return;
 const projects=commandProjectRows||[],tasks=commandTaskRows||[];
 const snapshots=projects.map(p=>({p,s:deriveProjectSnapshot(p)}));
 const faults=thinData.zeus_felko&&!thinData.zeus_felko.error?thinData.zeus_felko.rows.length:null;
 const decisions=(commandApprovalCount??0)+(ideaReady?ideaRows.filter(x=>x.status==='vantar_godkannande').length:0)+(PF.requests?.filter(r=>r.status==='öppen').length||0);
 const blocked=tasks.filter(t=>deriveWorkLane(t)==='blocked').length;
 const critical=snapshots.filter(x=>['critical','attention'].includes(x.s.health.key)).length;
 $('executiveExceptions').innerHTML=`<div class="section-head"><div><h2>Undantag först</h2><p>Det som kräver beslut eller avviker från planen.</p></div><div class="truth-legend"><span class="truth-tag">Verifierade fakta</span></div></div><div class="exception-strip"><div class="exception-item ${decisions?'attention':''}"><b>${decisions}</b><span>Beslut väntar</span></div><div class="exception-item ${blocked?'critical':''}"><b>${blocked}</b><span>Blockerade uppdrag</span></div><div class="exception-item ${critical?'attention':''}"><b>${critical}</b><span>Projekt behöver uppmärksamhet</span></div><div class="exception-item ${faults?'critical':''}"><b>${faults??'—'}</b><span>Poster i felkön</span></div></div>`;
 $('executivePortfolio').innerHTML=`<div class="section-head"><div><h2>Portfölj</h2><p>Fas, hälsa och nästa faktiska steg är separata värden.</p></div><a href="#projects">Öppna projekten ↗</a></div><div class="table-scroll"><table class="portfolio-table"><thead><tr><th>Projekt</th><th>Fas</th><th>Hälsa</th><th>Budget bygge</th><th>Verifierad intäkt</th><th>Senast</th></tr></thead><tbody>${snapshots.length?snapshots.map(({p,s})=>`<tr><td>${esc(p.projekt)}</td><td><span class="status-pill stage">${esc(s.stage.label)}</span></td><td><span class="status-pill ${esc(s.health.key)}">${esc(s.health.label)}</span><br><small class="muted">${esc(s.health.reason)}</small></td><td>${projectDriftMoney(p.forbrukat_bygge_sek)} / ${projectDriftMoney(p.budget_bygge_sek)}</td><td>${projectDriftMoney(p.intakt_verifierad_sek)}</td><td>${esc(projectDate(p.senaste_uppdrag))}</td></tr>`).join(''):'<tr><td colspan="6" class="muted">Inga godkända projekt i drift. Tabellen är avsiktligt tom.</td></tr>'}</tbody></table></div>`;
 const councils=thinData.zeus_rad_status&&!thinData.zeus_rad_status.error?thinData.zeus_rad_status.rows:[];
 const activeCouncils=councils.filter(r=>r.status!=='klar').length;
 const modelKeys=keyState?.keys?.filter(k=>KEY_MODEL_PROVIDERS.includes(k.provider))||[];
 const workingModels=modelKeys.filter(k=>k.status==='working').length;
 $('executiveAi').innerHTML=`<div class="section-head"><div><h2>AI-arbete och kapacitet</h2><p>Pågående råd, modellkopplingar och ofullständiga svar syns utan att döljas.</p></div><a href="#ai-work">Öppna AI-arbete ↗</a></div><div class="overview-metrics"><div><b>Aktiva råd</b><span>${activeCouncils}</span></div><div><b>Verifierade modellkopplingar</b><span>${workingModels}</span></div><div><b>Saknade / fel</b><span>${modelKeys.filter(k=>k.status!=='working').length}</span></div></div>`;
}
function renderZeusDevelopment(){
 const host=$('zeusDevelopment');if(!host)return;
 const work=thinData.zeus_arbetslage&&!thinData.zeus_arbetslage.error?thinData.zeus_arbetslage.rows:null;
 const tasks=work?work.map(r=>({goal:r.sak+(r.nasta?' · nästa: '+r.nasta:''),status:r.lage==='klar'?'completed':r.lage==='pagar'?'running':r.lage==='stoppad'?'failed':'pending'})):(commandTaskRows||[]);
 const active=tasks.filter(t=>['pending','claimed','running'].includes(t.status)).length,done=tasks.filter(t=>['completed','done_test'].includes(t.status)).length;
 const faults=thinData.zeus_felko&&!thinData.zeus_felko.error?thinData.zeus_felko.rows:[];
 const systemTasks=[...tasks,...faults.map(f=>({goal:f.mal||f.id,status:'failed',cost_sek:f.cost_sek}))];
 const budget=PF.budget;
 const tests=thinData.zeus_selftest_logg&&!thinData.zeus_selftest_logg.error?thinData.zeus_selftest_logg.rows:[];
 const latestTests=new Map();for(const row of tests)if(!latestTests.has(row.funktion))latestTests.set(row.funktion,row);
 const testsOk=[...latestTests.values()].every(r=>r.ok===r.totalt);
 const models=keyState?.keys?.filter(k=>KEY_MODEL_PROVIDERS.includes(k.provider))||[];
 host.innerHTML=`<div class="dev-hero"><section class="card"><span class="truth-tag">Cell 0 · Zeus</span><h2 class="dev-title">Zeus utveckling</h2><p class="dev-sub">Själva hjärnan hålls separat från projektens arbete. Här syns vad som byggts, vad som kör, vad som väntar och vad som fastnat.</p></section><section class="card"><div class="dev-metrics"><div><small>Pågår / väntar</small><strong>${active}</strong></div><div><small>Klart</small><strong>${done}</strong></div><div><small>Felkö</small><strong>${faults.length}</strong></div><div><small>Modeller online</small><strong>${models.filter(k=>k.status==='working').length}</strong></div></div></section></div><section class="card"><div class="section-head"><div><h2>Utvecklingsflöde</h2><p>${work?'Synkat arbetsläge för Zeus.':'Arbetslägessynken saknas; de senaste uppdragen visas som reserv.'}</p></div><span class="truth-tag">Fakta</span></div>${renderLaneBoard(systemTasks)}</section><section class="card"><div class="section-head"><div><h2>Systemområden</h2><p>Kontrollpunkter för Zeus som produkt.</p></div></div><div class="domain-grid"><article class="domain-card"><h3>Säkerhet</h3><strong>${keyState?'Kopplingar verifierade individuellt':'Status saknas'}</strong><p>Ägargrindar och skrivskydd ligger kvar.</p></article><article class="domain-card"><h3>Release</h3><strong>${driftStatusData?'Driftstatus hämtad':'Ej verifierad i denna session'}</strong><p>Publicering och commit följs under Drift.</p></article><article class="domain-card"><h3>Tester</h3><strong>${tests.length?(testsOk?'Senaste tester gröna':'Röda tester finns'):'Testdata saknas'}</strong><p>${tests.length} testloggrader i den lästa vyn.</p></article><article class="domain-card"><h3>Modellkapacitet</h3><strong>${models.filter(k=>k.status==='working').length} verifierade</strong><p>${models.filter(k=>k.status!=='working').length} saknade eller med fel.</p></article><article class="domain-card"><h3>Ekonomi</h3><strong>${budget?.cap_sek!=null?thinMoney(budget.total_sek)+' / '+thinMoney(budget.cap_sek):'Budgetdata saknas'}</strong><p>Registrerad Zeus-budget denna månad.</p></article><article class="domain-card"><h3>Incidenter och skuld</h3><strong>${faults.length} i felkön</strong><p>Teknisk skuld saknar ännu separat kontrakt och visas därför inte som ett påhittat tal.</p></article></div></section>`;
}
function renderAiWorkDashboard(){
 const host=$('aiWorkDashboard');if(!host)return;
 const councilRows=thinData.zeus_rad_status&&!thinData.zeus_rad_status.error?thinData.zeus_rad_status.rows:[];
 const catalog=thinData.zeus_rad_katalog&&!thinData.zeus_rad_katalog.error?thinData.zeus_rad_katalog.rows:[];
 const providers=KEY_MODEL_PROVIDERS.map(id=>({id,status:keyState?keyStatusFor(id):{state:'pending',label:'Ej hämtad',detail:'Status saknas'}}));
 host.innerHTML=`<section class="card"><div class="section-head"><div><h2>AI-arbete</h2><p>Varje modell och skill bidrar inom sitt mandat. Delresultat och bortfall ska vara synliga.</p></div><span class="truth-tag">Verifierad kapacitet</span></div><div class="ai-grid">${providers.map(p=>`<article class="ai-card"><h3>${esc(KEY_PROVIDERS[p.id]||p.id)}</h3><span class="status-pill ${p.status.state==='online'?'healthy':p.status.state==='problem'?'critical':'unknown'}">${esc(p.status.label)}</span><p>${esc(p.status.detail)}</p></article>`).join('')}</div></section><section class="card"><div class="section-head"><div><h2>Råd och orkestrering</h2><p>Zeus sammanställer först när deltagare, kostnad och bortfall går att verifiera.</p></div><a href="#tasks">Skapa vanlig analys ↗</a></div><div class="ai-grid"><article class="ai-card"><h3>Expertskills + Domaren</h3><strong>${councilRows.filter(r=>r.status!=='klar').length} aktiva råd</strong><p>${catalog.filter(s=>s.roll==='expert'&&s.aktiv).length} aktiva expertskills. Befintligt och verifierat flöde.</p></article><article class="ai-card"><h3>Model Council</h3><strong>Serverkontrakt återstår</strong><p>Samma uppdrag till alla modeller kräver deltagarlista, quorum, kostnadstak och explicit markering av saknade svar.</p><div class="row"><button disabled>Starta Model Council</button></div></article><article class="ai-card"><h3>Kimi Swarm</h3><strong>Serverkontrakt återstår</strong><p>Kimi-koppling kan verifieras, men swarm-körning aktiveras inte förrän delagenter och kostnad kan följas.</p><div class="row"><button disabled>Starta Kimi Swarm</button></div></article></div></section>`;
}
function renderDialogReadiness(){
 const host=$('dialogReadiness');if(!host)return;
 const rows=[['Zeus-data',thinReady],['Projektdata',commandProjectRows!==null],['Kostnadsdata',!!PF.budget],['Driftdata',!!driftStatusData],['AI-svarskontrakt',true]];
 host.innerHTML=rows.map(([label,ok])=>`<div><span>${esc(label)}</span><span class="status-pill ${ok?'healthy':'unknown'}">${ok?'Tillgängligt':'Saknas'}</span></div>`).join('');
}
function refreshCommandDashboards(){renderExecutiveOverview();renderZeusDevelopment();renderAiWorkDashboard();renderDialogReadiness();}

$('dialogPrepare').onclick=async()=>{
 const button=$('dialogPrepare'),message=$('dialogMessage'),text=$('zeusDialogInput').value.trim();
 if(text.length<10){message.textContent='Skriv minst 10 tecken.';return;}
 const contexts=[...document.querySelectorAll('[data-dialog-context]:checked')].map(x=>x.dataset.dialogContext);
 if(!contexts.length){message.textContent='Välj minst en kontext.';return;}
 button.disabled=true;button.textContent='Zeus analyserar…';message.classList.remove('dialog-answer');message.textContent='Hämtar vald kontext och ber Växeln om ett verifierat svar…';
 try{
  const {data,error}=await sb.functions.invoke('zeus-dialog',{body:{contract_version:1,question:text,contexts,idempotency_key:'dialog-'+crypto.randomUUID()}});
  if(error)throw error;if(!data?.answer)throw new Error('Zeus lämnade inget verifierat svar.');
  const missing=data.missing_contexts?.length?' · saknad kontext: '+data.missing_contexts.join(', '):'';
  const skipped=data.hoppade?.length?' · reservväg använd: '+data.hoppade.length:'';
  message.classList.add('dialog-answer');message.textContent=data.answer+'\n\n— '+data.provider+' / '+data.model+' · '+thinMoney(data.cost_sek)+missing+skipped;
 }catch(error){message.textContent='Zeus kunde inte svara: '+(error?.message||'okänt fel')+'. Ingen åtgärd utfördes.';}
 finally{button.disabled=false;button.textContent='Fråga Zeus';}
};
$('dialogVoice').onclick=()=>{
 const SpeechRecognition=window.SpeechRecognition||window.webkitSpeechRecognition;
 if(!SpeechRecognition){$('dialogMessage').textContent='Röstinmatning stöds inte i denna webbläsare. Du kan skriva frågan.';return;}
 const recognition=new SpeechRecognition();recognition.lang='sv-SE';recognition.interimResults=false;$('dialogMessage').textContent='Lyssnar…';
 recognition.onresult=e=>{$('zeusDialogInput').value=(e.results[0][0].transcript||'').trim();$('dialogMessage').textContent='Texten är infogad. Granska den innan du förbereder analysen.';};
 recognition.onerror=()=>{$('dialogMessage').textContent='Röstinmatningen kunde inte slutföras.';};recognition.start();
};

let commandTaskRows=null;
const dashboardLoadTasks=loadTasks;
loadTasks=async function(...args){const out=await dashboardLoadTasks(...args);commandTaskRows=typeof taskRader==='undefined'?null:taskRader;refreshCommandDashboards();return out;};
const dashboardRenderProjectDrift=renderProjectDrift;
renderProjectDrift=function(...args){const out=dashboardRenderProjectDrift(...args);const d=thinData.zeus_projekt_drift;commandProjectRows=d&&!d.error?d.rows||[]:null;refreshCommandDashboards();return out;};
const dashboardRenderKeyOverview=renderKeyOverview;
renderKeyOverview=function(...args){const out=dashboardRenderKeyOverview(...args);refreshCommandDashboards();return out;};
const dashboardLoadPortfolio=loadPortfolio;
loadPortfolio=async function(...args){const out=await dashboardLoadPortfolio(...args);refreshCommandDashboards();return out;};
Object.assign(VIEW_LABELS,{zeus:'Zeus utveckling','ai-work':'AI-arbete',dialog:'Chat / röst'});
Object.assign(VIEW_DESCRIPTIONS,{zeus:'Cell 0: vad som byggts, pågår, kommer och har problem.','ai-work':'Modellkapacitet, råd, bortfall och orkestrering.',dialog:'Förbered kontextbunden analys med text eller röst.'});
for(const view of ['zeus','ai-work','dialog'])if(!ZEUS_VYER.includes(view))ZEUS_VYER.push(view);
const dashboardRefreshAll=refreshAll;
refreshAll=async function(...args){const out=await dashboardRefreshAll(...args),view=resolveView(location.hash).view;if(bootedUserId){if(view==='zeus')await Promise.allSettled([loadTasks(),loadWorkers(),loadDriftStatus(),loadPortfolio(),refreshReadStatus('zeus')]);if(view==='ai-work')await Promise.allSettled([loadKeys(),loadTasks(),refreshReadStatus('settings')]);if(view==='dialog')await Promise.allSettled([loadKeys(),loadPortfolio(),loadDriftStatus()]);}refreshCommandDashboards();return out;};
refreshCommandDashboards();showView(location.hash);ritaFlikar();
