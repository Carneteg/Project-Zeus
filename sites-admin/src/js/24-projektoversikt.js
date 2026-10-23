// ---------- Projektöversikt (design v2) ----------
// Tobias 2026-10-22: projektfliken enligt redesignen "Zeus Kommandobryggan · Projekt". Överst läget
// i klartext: rubrik, varför bygget står still, stegen från idé till leverans, tre nyckeltal och
// körningarna. Allt läses ur data som redan finns (portföljen, förloppet 133, byggplatsen och
// felkön); det enda som skriver är "Kör bygget igen", som går genom felköns befintliga åtgärd
// (felkoAtgard, med samma bekräftelse). Statusraden överst och avataren speglar befintliga fält.
function d2Tid(s){const d=new Date(s);return Number.isFinite(d.getTime())?d.toLocaleString('sv-SE',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit',timeZone:'Europe/Stockholm'}):'';}
function d2Kr(v){return Number.isFinite(Number(v))?Math.round(Number(v)).toLocaleString('sv-SE')+' kr':'–';}
function d2KortFel(fel){const f=String(fel||'');if(/ZEUS_PRODUKTER_REPO/.test(f))return 'saknar produkt-repo';return f.length>70?f.slice(0,67)+'…':f;}
const D2_UPPDRAG={failed:['Misslyckad','fel'],completed:['Klar','klar'],running:['Pågår','pagar'],claimed:['Pågår','pagar'],pending:['Väntar',''],queued:['Väntar',''],aborted:['Avbruten',''],cancelled:['Avbruten','']};
function d2Felko(){const d=typeof thinData==='object'&&thinData?thinData.zeus_felko:null;return d&&!d.error?d.rows:null;}
// Senaste misslyckade uppdraget för projektet som ligger i felkön; bara det kan köras igen härifrån.
function d2OmkorbartBygge(pid){
 const felko=d2Felko();if(!felko)return null;
 const mina=PF.tasks.filter(t=>t.board_project_id===pid&&t.status==='failed').sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)));
 for(const t of mina){const rad=felko.find(f=>f.id===t.id);if(rad)return {task:t,rad};}
 return null;
}
function d2Byggsteg(r){
 if(r===undefined)return ['Okänt',''];
 if(!r)return ['Väntar','vantar'];
 if(r.bygg_status==='klar')return ['Klar','klar'];
 if(Number(r.pagaende)>0)return ['Pågår','pagar'];
 if(Number(r.bygg_misslyckade)>0&&!(Number(r.bygg_klara)>0))return ['Blockerad','blockerad'];
 if(Number(r.bygg_klara)>0)return ['Pågår','pagar'];
 return ['Väntar','vantar'];
}
function d2Lagetext(p,r){
 const status={aktiv:'Aktivt',pausad:'Pausat',stoppad:'Stoppat',avslutad:'Avslutat'}[p.status]||String(p.status||'Okänd status');
 let nu='';
 if(r&&r.vantar_pa)nu='väntar på '+r.vantar_pa;
 else if(r&&r.bygg_status==='klar')nu='bygget är klart';
 else if(r&&Number(r.pagaende)>0)nu='bygget pågår';
 else if(r&&!(Number(r.bygg_klara)>0))nu='väntar på första bygget';
 else if(r)nu=Number(r.bygg_klara)+' byggen klara';
 else if(p.phase)nu=String(p.phase).toLowerCase();
 return status+(nu?' · '+nu:'');
}
function d2ProjektDiagnos(p,r){
 const pid=p.id,felko=d2Felko()||[];
 const task=PF.tasks.filter(t=>t.board_project_id===pid&&t.status==='failed').sort((a,b)=>String(b.completed_at||b.created_at).localeCompare(String(a.completed_at||a.created_at)))[0]||null;
 const ko=task?felko.find(x=>x.id===task.id):null;
 const raw=String(ko?.senaste_fel||ko?.felko_orsak||task?.error||r?.senaste_fel||r?.kraver_atgard||'').trim();
 const stoppad=['stoppad','pausad'].includes(p.status),misslyckad=!!task||Number(r?.bygg_misslyckade)>0;
 if(!stoppad&&!misslyckad&&!r?.kraver_atgard)return null;
 const lower=raw.toLocaleLowerCase('sv-SE');
 let rubrik='Projektet är stoppat',orsak=raw,steg=task?.goal||'Orsaken kunde inte knytas till ett specifikt steg';
 let atgard='Öppna felkön och kontrollera den senaste körningens logg. Registrera orsaken innan projektet startas om.';
 let ansvar='Driftansvarig';
 if(/ZEUS_PRODUKTER_REPO/i.test(raw)){
  rubrik='Byggplatsen saknar produkt-repo';
  orsak='Köragenten vet inte vilket repo projektet ska byggas i eftersom ZEUS_PRODUKTER_REPO saknas.'+(/Inga modellanrop gjordes/i.test(raw)?' Inga modellanrop gjordes.':'');
  atgard='Ange och verifiera ZEUS_PRODUKTER_REPO i körmiljön. Kontrollera sedan byggplatsen och köa samma checkpoint igen.';
  ansvar='Driftansvarig för körmiljön';
 }else if(/budget|kostnadstak|taket|\b402\b/.test(lower)||r?.kraver_atgard){
  rubrik='Budgetgrinden stoppade projektet';
  orsak=raw||'Projektets budget eller Zeus globala kostnadstak tillåter inte nästa steg.';
  atgard='Minska omfattningen eller godkänn en budgetändring. Kontrollera både projektbudgeten och Zeus globala tak före ny körning.';
  ansvar='Projektägaren';
 }else if(/secret|nyckel|credential|behörighet|permission|\b401\b|\b403\b/.test(lower)){
  rubrik='En integration eller behörighet saknas';
  orsak=raw;
  atgard='Kontrollera projektets integrationsbehov, rätt konto och minsta scope. Lägg eventuell nyckel via den säkra write-only-vägen och verifiera åtkomsten före ny körning.';
  ansvar='Integrationsansvarig';
 }else if(/migration|schema|relation|column|function|rpc/.test(lower)){
  rubrik='Databaskontraktet stämmer inte';
  orsak=raw;
  atgard='Jämför appens förväntade schema med migrationshistoriken. Kör inte SQL igen om tidigare resultat är oklart; verifiera först exakt migration och funktion.';
  ansvar='Databasansvarig';
 }else if(/timeout|timed out|nätverk|network|\b5\d\d\b/.test(lower)){
  rubrik='En extern tjänst svarade inte korrekt';
  orsak=raw;
  atgard='Kontrollera tjänstens driftstatus och om föregående försök hann ge effekt. Försök igen först när utfallet är verifierat.';
  ansvar='Driftansvarig';
 }else if(raw){
  rubrik=misslyckad?'Det senaste steget misslyckades':'Projektet stoppades av en kontroll';
  atgard='Öppna felkön och den senaste körningens logg. Rätta den registrerade orsaken och verifiera sedan samma steg innan omstart.';
  ansvar='Ansvarig för det misslyckade steget';
 }else{
  orsak='Ingen maskinläsbar felorsak finns i projektets driftdata. Statusen ensam räcker inte för en säker omstart.';
 }
 return {rubrik,orsak,steg,atgard,ansvar,task,tid:task?.completed_at||task?.created_at||null,raw};
}
function d2Larm(p,r){
 const d=d2ProjektDiagnos(p,r);if(!d)return '';
 const n=Math.max(0,Number(r?.bygg_misslyckade)||0);
 const sammanfattning=n===1?'Det senaste bygget misslyckades':n===2?'De två senaste byggena misslyckades':n>2?'De '+n+' senaste byggena misslyckades':'';
 const tekniskt=d.raw?'<details><summary>Tekniska detaljer</summary><p>'+esc(d.raw)+(d.task?' · uppdrag '+esc(d.task.id):'')+(d.tid?' · '+esc(d2Tid(d.tid)):'')+'</p></details>':'';
 return '<div class="d2p-larm" role="alert"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v6"/><path d="M12 16.5h.01"/></svg><div><strong>'+esc(d.rubrik)+'</strong>'
  +(sammanfattning?'<p class="d2p-larm-sammanfattning">'+esc(sammanfattning)+'</p>':'')
  +'<dl><dt>Orsak</dt><dd>'+esc(d.orsak)+'</dd><dt>Stoppat steg</dt><dd>'+esc(d.steg)+'</dd><dt>Rekommenderad åtgärd</dt><dd>'+esc(d.atgard)+'</dd><dt>Vem behöver agera</dt><dd>'+esc(d.ansvar)+'</dd></dl>'+tekniskt+'</div>'
  +'<a href="#card-drift">Öppna felkön</a></div>';
}
// Vilka projekt som har "Mer om projektet" utfällt; ritas in i html:en så att en omritning inte fäller ihop den.
const d2MerOppen=new Set();
document.addEventListener('toggle',e=>{const d=e.target;if(d?.dataset?.d2Mer){if(d.open)d2MerOppen.add(d.dataset.d2Mer);else d2MerOppen.delete(d.dataset.d2Mer);}},true);
function projektOversiktHtml(p){
 const pid=p.id,r=typeof forloppRad==='function'?forloppRad(pid):undefined;
 const namn=typeof projektNamn==='function'?projektNamn(pid):(p.name||'Projekt');
 const infra=typeof projektInfraRad==='function'?projektInfraRad(pid):null;
 const repo=infra&&infra.repo==='Carneteg/zeus-produkter'&&infra.slug?'https://github.com/Carneteg/zeus-produkter/tree/main/'+encodeURIComponent(infra.slug):null;
 const omkor=d2OmkorbartBygge(pid),kanKora=!!omkor&&typeof thinReady!=='undefined'&&thinReady;
 const korTitel=kanKora?'Köa det senaste misslyckade bygget igen':d2Felko()===null?'Felkön är inte hämtad än':'Inget misslyckat bygge för projektet ligger i felkön';
 const [byggEtikett,byggKlass]=d2Byggsteg(r);
 const steg=[['Förslag','Klar','klar'],['Expertgranskning','Klar','klar'],['Styrelsen','Klar','klar'],['Ditt godkännande','Klar','klar'],['Bygge och leverans',byggEtikett,byggKlass]];
 const e=typeof projectEconomy==='function'?projectEconomy(pid):{verifieradTotal:0,kostnadTotal:0};
 const budget=r?Number(r.budget_bygge_sek):Number(p.budget_sek||0),spent=r?Number(r.forbrukat_bygge_sek||0):Number(e.kostnadTotal||0);
 const pct=budget>0?Math.min(100,Math.round(spent/budget*100)):0;
 const byggen=r?Number(r.bygg_klara)+' / '+Number(r.bygg_uppdrag):'–';
 const uppdrag=PF.tasks.filter(t=>t.board_project_id===pid).sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at))).slice(0,8);
 const felko=d2Felko()||[];
 const korningar=uppdrag.length?'<ul class="d2p-korningar">'+uppdrag.map(t=>{
  const [lage,klass]=D2_UPPDRAG[t.status]||[String(t.status||'Okänd'),''];
  const f=felko.find(x=>x.id===t.id),orsak=t.status==='failed'?d2KortFel(f?.senaste_fel||f?.felko_orsak||t.error||(r&&uppdrag[0]===t?r.senaste_fel:'')):'';
  return '<li><div><b>'+esc(t.goal||'Uppdrag utan beskrivning')+'</b><small>'+esc(d2Tid(t.created_at))+(orsak?' · '+esc(orsak):'')+'</small></div><span class="d2p-chip '+klass+'">'+esc(lage)+'</span></li>';
 }).join('')+'</ul>':'<div class="d2p-korningar"><p class="d2p-tom">Inga körningar ännu.</p></div>';
 return '<section class="d2p" aria-label="Projektets läge">'
  +'<a class="d2p-tillbaka" href="#projects">← Projekt</a>'
  +'<div class="d2p-topp"><span class="d2p-logo" aria-hidden="true">'+esc((namn.trim()[0]||'P').toUpperCase())+'</span><div class="d2p-namn"><h2>'+esc(namn)+'</h2><p>'+esc(d2Lagetext(p,r))+'</p></div>'
  +'<div class="d2p-knappar">'+(repo?'<a href="'+esc(repo)+'" target="_blank" rel="noopener noreferrer">Öppna repo</a>':'')
  +'<button type="button" class="primary" data-d2-kor="'+esc(pid)+'"'+(kanKora?'':' disabled')+' title="'+esc(korTitel)+'">Kör bygget igen</button></div></div>'
  +'<p id="d2KorMeddelande" class="muted" role="status" aria-live="polite" hidden></p>'
  +d2Larm(p,r)
  +'<div><h3>Från idé till leverans</h3><ol class="d2p-steg">'+steg.map(s=>'<li class="'+s[2]+'"><small>'+esc(s[1])+'</small><b>'+esc(s[0])+'</b></li>').join('')+'</ol></div>'
  +'<div class="d2p-tal">'
  +'<article><h4>Byggbudget</h4><strong>'+d2Kr(spent)+'</strong><div class="d2p-matare" role="meter" aria-label="Förbrukad byggbudget" aria-valuemin="0" aria-valuemax="100" aria-valuenow="'+pct+'"><span style="width:'+pct+'%"></span></div><p>av '+(budget>0?d2Kr(budget):'–')+'</p></article>'
  +'<article><h4>Byggen</h4><strong>'+esc(byggen)+'</strong><p>lyckade av totalt</p></article>'
  +'<article><h4>Intäkter</h4><strong>'+(e.verifieradTotal>0?d2Kr(e.verifieradTotal):'–')+'</strong><p>'+(e.verifieradTotal>0?'verifierade · tillhör dig':'ingen försäljning än')+'</p></article>'
  +'</div>'
  +'<div><h3>Körningar</h3>'+korningar+'</div>'
  +'</section>';
}
document.addEventListener('click',async e=>{
 const b=e.target.closest?.('[data-d2-kor]');if(!b||b.disabled)return;
 const pid=b.dataset.d2Kor,omkor=d2OmkorbartBygge(pid);if(!omkor||typeof felkoAtgard!=='function')return;
 await felkoAtgard(omkor.task.id,'kor_igen');
 const m=$('d2KorMeddelande');if(m){m.textContent=$('driftMessage')?.textContent||'';m.hidden=!m.textContent;}
});
// Förloppet och felkön läses separat från portföljen; rita om översikten när de har kommit.
const _d2RenderThin=renderThin;
renderThin=function(){const r=_d2RenderThin.apply(this,arguments);if(typeof aktivtProjekt==='function'&&aktivtProjekt())ritaProjektVy();return r;};
const _d2RefreshFelko=refreshFelko;
refreshFelko=async function(){const r=await _d2RefreshFelko.apply(this,arguments);if(typeof aktivtProjekt==='function'&&aktivtProjekt())ritaProjektVy();return r;};

// Statusraden: köragentens läge och senaste synk, kopierat från översiktens befintliga fält.
function d2Status(){
 const agent=($('overviewRun')?.textContent||'').trim(),sync=($('syncStatus')?.textContent||'').trim();
 const a=$('d2Agent'),ap=$('d2AgentPrick'),s=$('d2Sync'),sp=$('d2SyncPrick');if(!a||!s)return;
 a.textContent=agent||'Köragent okänd';
 ap.className=/online/i.test(agent)?'ok':/offline|nödstopp|nekad|kunde inte/i.test(agent)?'fel':'varn';
 const tid=sync.match(/(\d{1,2}:\d{2})(:\d{2})?\s*$/);
 const ok=tid&&/^Kontakt med Zeus/.test(sync);
 s.textContent=ok?'Synkad '+tid[1]:(sync||'Ansluter');
 sp.className=ok?'ok':/avbröts|bröts|offline|kunde inte/i.test(sync)?'fel':'varn';
 const who=($('who')?.textContent||'').trim(),av=$('d2Avatar');
 if(av){const del=who.split('@')[0].split(/[._-]+/).filter(Boolean);av.textContent=del.length?(del[0][0]+(del[1]?.[0]||'')).toUpperCase():'';av.hidden=!who;av.title=who;}
}
for(const id of ['overviewRun','syncStatus','who']){const n=$(id);if(n)new MutationObserver(d2Status).observe(n,{childList:true,characterData:true,subtree:true});}
function d2Vy(){document.body.classList.toggle('d2-projekt',resolveView(location.hash).view==='projekt');}
window.addEventListener('hashchange',d2Vy);
d2Status();d2Vy();
// ---------- End projektöversikt ----------
