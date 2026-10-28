// ---------- Focused navigation ----------
// Arkivet läser befintlig historik. Ingen arkivering skriver eller raderar databasposter.
let archiveGeneration=0,archiveLoading=false,archiveRitat={};
// Översikten läses om var femte sekund. Listorna ritas bara om när innehållet ändrats,
// så att en öppen post inte fälls ihop medan ägaren läser den.
function archiveRita(id,html){if(archiveRitat[id]===html)return;archiveRitat[id]=html;$(id).innerHTML=html;}
function resetArchive(){++archiveGeneration;archiveLoading=false;archiveRitat={};for(const id of ['archiveIdeas','archiveProjects','archiveOrders','archiveTasks'])$(id).textContent='';for(const id of ['archiveIdeaCount','archiveProjectCount','archiveOrderCount','archiveTaskCount'])$(id).textContent='';$('archiveMessage').textContent='Logga in för att hämta arkivet.';}
async function archiveRows(table,statuses,order){
 const rows=[];
 for(let start=0;;start+=200){
  const q=sb.from(table).select('*').in('status',statuses).order(order,{ascending:false}).range(start,start+199);
  const r=await q;if(r.error||!Array.isArray(r.data))throw new Error('Arkivet kunde inte läsa '+table);
  rows.push(...r.data);if(r.data.length<200)break;
 }
 return rows;
}
function archiveEntry(title,status,meta,body,datum,orsak){return '<details class="archive-entry"><summary><span>'+esc(title)+(orsak?'<small class="ux-diskret"> · '+esc(orsak)+'</small>':'')+'</span><span>'+(datum?'<small class="ux-diskret">'+esc(new Date(datum).toLocaleDateString('sv-SE'))+'</small> ':'')+esc(status)+'</span></summary><div class="archive-body"><p class="muted">'+esc(meta)+'</p>'+body+'</div></details>';}
async function loadArchive(){
 if(archiveLoading)return;
 const generation=++archiveGeneration;archiveLoading=true;$('archiveMessage').textContent='Uppdaterar arkivet…';
 try{
  const [ideas,projects,orders,tasks]=await Promise.all([
   archiveRows('zeus_ide_status',['avslagen'],'created_at'),
   archiveRows('board_projects',['dödad'],'created_at'),
   archiveRows('zeus_bestallning_status',['stoppad'],'created_at'),
   archiveRows('agent_tasks',['aborted','cancelled'],'created_at')
  ]);
  if(generation!==archiveGeneration)return;
  $('archiveIdeaCount').textContent='('+ideas.length+')';$('archiveProjectCount').textContent='('+projects.length+')';$('archiveOrderCount').textContent='('+orders.length+')';$('archiveTaskCount').textContent='('+tasks.length+')';
  archiveRita('archiveIdeas',ideas.length?ideas.map(r=>archiveEntry(r.titel,'Avslagen',new Date(r.created_at).toLocaleString('sv-SE')+' · '+(r.kalla==='tobias'?'Din idé':r.kalla==='github'?'GitHub':'Annan källa'),'<p>'+esc(r.kort?.problem||'')+'</p>'+(r.board_utlatande?ideaAssessmentCards(r.board_utlatande,true):'')+(r.board_utlatande?'<h3>Styrelsen</h3><p>'+esc(r.board_utlatande)+'</p>':''),r.created_at,r.board_kod?'Styrelsen rekommenderade '+(typeof UX_KOD!=='undefined'&&UX_KOD[r.board_kod]||r.board_kod):'Utan Styrelsens rekommendation')).join(''):'<p class="muted">Inga avslagna idéer.</p>');
  archiveRita('archiveProjects',projects.length?projects.map(r=>archiveEntry(r.name||'Projekt','Stoppat',new Date(r.created_at).toLocaleString('sv-SE')+(r.slug?' · '+r.slug:''),'<p>'+esc(r.thesis||'Projektbeskrivning saknas.')+'</p>'+(r.next_action?'<h3>Sista noterade nästa steg</h3><p>'+esc(r.next_action)+'</p>':''),r.closed_at||r.updated_at||r.created_at,r.phase||'Projektet är stoppat')).join(''):'<p class="muted">Inga stoppade projekt.</p>');
  archiveRita('archiveOrders',orders.length?orders.map(r=>archiveEntry(r.titel||'Beställning','Stoppad',new Date(r.created_at).toLocaleString('sv-SE')+' · '+r.ronder+' ronder · förbrukat '+thinMoney(r.forbrukat_sek),'<p>Beställningen har stoppats. Historik och kostnad finns kvar i Zeus.</p>'+(r.branch?'<p>Gren: '+esc(r.branch)+'</p>':''),r.created_at,'förbrukat '+thinMoney(r.forbrukat_sek))).join(''):'<p class="muted">Inga stoppade beställningar.</p>');
  archiveRita('archiveTasks',tasks.length?tasks.map(r=>archiveEntry(typeof taskTitle==='function'?taskTitle(r):recentTaskTitle(r.goal),taskStatusLabel(r.status),new Date(r.created_at).toLocaleString('sv-SE')+' · '+(r.cost_sek==null?'Kostnad saknas':thinMoney(r.cost_sek)),'<h3>Uppdrag</h3><p>'+esc(r.goal||'')+'</p><h3>Resultat eller fel</h3><p>'+esc(r.result||r.error||'Inget resultat registrerat.')+'</p>',r.created_at,r.cost_sek==null?'kostnad saknas':thinMoney(r.cost_sek))).join(''):'<p class="muted">Inga avbrutna körningar.</p>');
  archiveFilter();
  $('archiveMessage').textContent='Historiken är uppdaterad '+new Date().toLocaleTimeString('sv-SE')+'. Kostnaderna ligger kvar i redovisningen.';
 }catch{if(generation===archiveGeneration)$('archiveMessage').textContent='Arkivet kunde inte hämtas. Uppdatera och försök igen. Tidigare listor kan vara inaktuella.';}
 finally{archiveLoading=false;}
}
// Sökning i arkivet: filtrerar bara det som redan visas, läser eller ändrar inget.
function archiveFilter(){
 const q=String(($('archiveSearch')||{}).value||'').trim().toLowerCase();let visas=0,totalt=0;
 for(const id of ['archiveIdeas','archiveProjects','archiveOrders','archiveTasks'])for(const d of $(id).querySelectorAll('.archive-entry')){totalt++;const ok=!q||d.textContent.toLowerCase().includes(q);d.hidden=!ok;if(ok)visas++;}
 const info=$('archiveSearchInfo');if(info)info.textContent=q?'Visar '+visas+' av '+totalt+' poster.':'';
}
$('archiveSearch').oninput=archiveFilter;
$('archiveRefresh').onclick=loadArchive;
// Keep the flow view discoverable without changing the existing menu markup.
$('app').append($('view-flow'));
const VIEW_LABELS={projekt:'Projekt',archive:'Arkiv',outreach:'Utskick',ideas:'Idéer att godkänna',flow:'Så funkar Zeus',overview:'Översikt',tasks:'Uppdrag',projects:'Projekt',costs:'Kostnader',operations:'Drift',settings:'Inställningar'};
const VIEW_DESCRIPTIONS={projekt:'Projektets egen flik: budget, förlopp och projektets egen panel, skild från Zeus.',archive:'Stoppade projekt, avslagna idéer och avbrutet arbete med historik och kostnader.',outreach:'Granska målgrupp och mejl, följ kampanjer och pausa utskick.',ideas:'Läs bedömningarna och besluta om version, budget och mandat.',flow:'Översikten över hur Zeus går från idé till försäljning.',overview:'Beslut, drift och nästa steg.',tasks:'Följ arbetet, besluta och lämna nya förslag.',projects:'Projekt, budget och resultat.',costs:'Exakta registrerade belopp, uppdrag och modellanrop.',operations:'Körstatus, scheman, nödstopp och fel.',settings:'Kopplingar och avancerade inställningar.'};
// Projektflikar: #projekt/<uuid> är projektets egen vy, aldrig en av Zeus vyer.
const PROJEKT_HASH=/^projekt\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/;
function resolveView(hash){
  const id=String(hash||'').replace(/^#/,'');
  const projekt=PROJEKT_HASH.exec(id);
  if(projekt)return {view:'projekt',target:null,projekt:projekt[1]};
  if(id==='projekt')return {view:'projects',target:null};
  if(Object.hasOwn(VIEW_LABELS,id))return {view:id,target:null};
  const target=document.getElementById(id),panel=target?.closest('[data-view]');
  return {view:panel?.dataset.view||'overview',target};
}
function showView(hash,focus=false){
  const {view,target}=resolveView(hash);
  document.querySelectorAll('[data-view]').forEach(el=>{el.hidden=el.dataset.view!==view;});
  if(view!=='projects' && typeof closeProjectDetail==='function') closeProjectDetail();
  document.querySelectorAll('[data-view-link]').forEach(el=>{const active=el.dataset.viewLink===view;el.classList.toggle('active',active);if(active)el.setAttribute('aria-current','page');else el.removeAttribute('aria-current');});
  $('viewTitle').textContent=VIEW_LABELS[view];$('viewDescription').textContent=VIEW_DESCRIPTIONS[view];$('headerView').textContent=VIEW_LABELS[view];
  if(focus&&!$('app').classList.contains('hidden')){if(refreshing)setTimeout(()=>refreshAll(),250);else refreshAll();}
  if(focus){if(target){for(let n=target.parentElement;n;n=n.parentElement)if(n.tagName==='DETAILS')n.open=true;target.scrollIntoView?.({block:'start'});}else $('viewTitle').focus?.();}
}
window.addEventListener('hashchange',()=>showView(location.hash,true));
document.addEventListener('click',e=>{const a=e.target.closest?.('a[href^="#"]');if(a&&resolveView(a.getAttribute('href')).target){showView(a.getAttribute('href'),true);}});
installCommandOverview();showView(location.hash);
$('syncRetry').onclick=()=>refreshAll();

// ---------- End focused navigation ----------
const SITE_BUILD = "2026-10-28-kommandobryggan-tokens-v1";
$("siteVersion").textContent=SITE_BUILD;
setInterval(async () => {
  if (document.hidden) return;
  try {
    const r = await fetch("./version.json", {cache:"no-store"});
    if (r.ok && (await r.json()).version !== SITE_BUILD) $("reloadSite").classList.remove("hidden");
  } catch { /* Data connection has its own visible status. */ }
}, 60000);
$("reloadSite").onclick = () => {
  const dirty = ideaEditing || ideaBusy || ideaUploadBusy || $('ideaText').value.trim() || $('ideaNote').value.trim() || $('ideaFile').files.length || [...$("ideaCreate").elements].some(t=>t.value?.trim()) || thinDirty || (typeof projektTillaggHarUtkast==='function'&&projektTillaggHarUtkast()) || [...document.querySelectorAll("#proposalTitle,#goal,#buildTitle,#buildDescription,#schName,#schGoal,#liveNudge,#keyValue,#keyJson,#keyLabel,#timeNote,#irrText")].some(t => t.value.trim());
  if (!dirty || confirm("Du har oskickad text. Ladda om och ta bort den?")) location.reload();
};
window.addEventListener("offline", () => {$("syncStatus").textContent = "Offline — data kan vara gamla";updateCommandOverview();});
