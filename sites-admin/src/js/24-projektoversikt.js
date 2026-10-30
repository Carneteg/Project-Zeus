// ---------- Projektöversikt (design v2) ----------
// Tobias 2026-10-22: projektfliken enligt redesignen "Zeus Kommandobryggan · Projekt". Överst läget
// i klartext: rubrik, varför bygget står still, stegen från idé till leverans, tre nyckeltal och
// körningarna. Allt läses ur data som redan finns (portföljen, förloppet 133, byggplatsen och
// felkön); det enda som skriver är "Kör bygget igen", som går genom felköns befintliga åtgärd
// (felkoAtgard, med samma bekräftelse). Statusraden överst och avataren speglar befintliga fält.
function d2Tid(s){const d=new Date(s);return Number.isFinite(d.getTime())?d.toLocaleString('sv-SE',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit',timeZone:'Europe/Stockholm'}):'';}
function d2Kr(v){return Number.isFinite(Number(v))?Math.round(Number(v)).toLocaleString('sv-SE')+' kr':'–';}
function d2KortFel(fel){const f=String(fel||'');if(/ZEUS_PRODUKTER_REPO/.test(f))return 'saknar produkt-repo';return f.length>70?f.slice(0,67)+'…':f;}
const D2_UPPDRAG={failed:['Fastnat','fel'],completed:['Klart','klar'],running:['Pågår','pagar'],claimed:['Pågår','pagar'],pending:['Pågår (i kö)',''],queued:['Pågår (i kö)',''],aborted:['Avslaget',''],cancelled:['Avslaget','']};
function d2Felko(){const d=typeof thinData==='object'&&thinData?thinData.zeus_felko:null;return d&&!d.error?d.rows:null;}
function d2AgentKorbar(){const a=String(($('overviewRun')||{}).textContent||'').trim().toLowerCase();return a==='köragent online'||a==='molnet startar vid behov'||a==='molnet kör ett uppdrag';}
// Senaste misslyckade uppdraget för projektet som ligger i felkön; bara det kan köras igen härifrån.
// Projektets uppdrag läses via båda kopplingarna (board_project_id och projekt_id, 081) av 24c; null medan de hämtas.
function d2ProjektUppdrag(pid){return typeof projektUppdragLas==='function'?projektUppdragLas(pid):null;}
function d2OmkorbartBygge(pid){
 const felko=d2Felko();if(!felko)return null;
 const u=d2ProjektUppdrag(pid);if(!u||u.fel)return null;
 const mina=u.rader.filter(t=>t.status==='failed').sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)));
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
function d2Larm(r){
 const l=typeof projektByggLage==='function'?projektByggLage(r):null;if(!l)return '';
 const n=Number(r.bygg_misslyckade)||1;
 const rubrik=n===1?'Det senaste bygget misslyckades':n===2?'De två senaste byggena misslyckades':'De '+n+' senaste byggena misslyckades';
 const text=l.pc?'Köragenten vet inte vilket repo projektet ska byggas i (inställningen ZEUS_PRODUKTER_REPO saknas på datorn). Ange produkt-repo och kör igen. Inga modellanrop gjordes, så inget kostade pengar.':l.orsak;
 const lank=l.pc?'<a href="#system">Öppna inställningar</a>':'<a href="#card-drift">Öppna fastnade uppdrag</a>';
 return '<div class="d2p-larm" role="alert"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v6"/><path d="M12 16.5h.01"/></svg><div><strong>'+esc(rubrik)+'</strong><p>'+esc(text)+'</p></div>'+lank+'</div>';
}
// Vilka projekt som har "Mer om projektet" utfällt; ritas in i html:en så att en omritning inte fäller ihop den.
const d2MerOppen=new Set();
document.addEventListener('toggle',e=>{const d=e.target;if(d?.dataset?.d2Mer){if(d.open)d2MerOppen.add(d.dataset.d2Mer);else d2MerOppen.delete(d.dataset.d2Mer);}},true);
function projektOversiktHtml(p){
 const pid=p.id,r=typeof forloppRad==='function'?forloppRad(pid):undefined;
 const namn=typeof projektNamn==='function'?projektNamn(pid):(p.name||'Projekt');
 const infra=typeof projektInfraRad==='function'?projektInfraRad(pid):null;
 const repo=infra&&infra.repo==='Carneteg/zeus-produkter'&&infra.slug?'https://github.com/Carneteg/zeus-produkter/tree/main/'+encodeURIComponent(infra.slug):null;
 const omkor=d2OmkorbartBygge(pid),byggLage=typeof projektByggLage==='function'?projektByggLage(r):null;
 const saknarRepo=!!(byggLage&&byggLage.pc&&!repo),agentKorbar=d2AgentKorbar();
 const kanKora=!!omkor&&typeof thinReady!=='undefined'&&thinReady&&!saknarRepo&&agentKorbar;
 const korTitel=kanKora?'Köa det senaste misslyckade bygget igen':saknarRepo?'Ange produkt-repo före ett nytt bygge':!agentKorbar?'Köragenten måste vara online':d2Felko()===null?'Fastnade uppdrag är inte hämtade än':!d2ProjektUppdrag(pid)?'Körningarna hämtas…':d2ProjektUppdrag(pid).fel?'Körningarna kunde inte läsas':'Inget misslyckat bygge för projektet har fastnat';
 const korKontroll=saknarRepo?'<a class="primary" href="#system" title="'+esc(korTitel)+'">Ange produkt-repo</a>':'<button type="button" class="primary" data-d2-kor="'+esc(pid)+'"'+(kanKora?'':' disabled')+' title="'+esc(korTitel)+'">Kör bygget igen</button>';
 const [byggEtikett,byggKlass]=d2Byggsteg(r);
 const steg=[['Förslag','Klar','klar'],['Expertgranskning','Klar','klar'],['Styrelsen','Klar','klar'],['Ditt godkännande','Klar','klar'],['Bygge och leverans',byggEtikett,byggKlass]];
 const e=typeof projectEconomy==='function'?projectEconomy(pid):{verifieradTotal:0,kostnadTotal:0};
 const budget=r?Number(r.budget_bygge_sek):Number(p.budget_sek||0),spent=r?Number(r.forbrukat_bygge_sek||0):Number(e.kostnadTotal||0);
 const pct=budget>0?Math.min(100,Math.round(spent/budget*100)):0;
 const byggen=r?Number(r.bygg_klara)+' / '+Number(r.bygg_uppdrag):'–';
 const uppdragLage=d2ProjektUppdrag(pid);
 const uppdrag=uppdragLage&&!uppdragLage.fel?[...uppdragLage.rader].sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at))).slice(0,8):[];
 const felko=d2Felko()||[];
 const korningar=uppdrag.length?'<ul class="d2p-korningar">'+uppdrag.map(t=>{
  const [lage,klass]=D2_UPPDRAG[t.status]||[String(t.status||'Okänd'),''];
  const f=felko.find(x=>x.id===t.id),orsak=t.status==='failed'?d2KortFel(f?.senaste_fel||f?.felko_orsak||(r&&uppdrag[0]===t?r.senaste_fel:'')):'';
  return '<li><div><b>'+esc(t.goal||'Uppdrag utan beskrivning')+'</b><small>'+esc(d2Tid(t.created_at))+(orsak?' · '+esc(orsak):'')+'</small></div><span class="d2p-chip '+klass+'">'+esc(lage)+'</span></li>';
 }).join('')+'</ul>':'<div class="d2p-korningar"><p class="d2p-tom">'+(!uppdragLage?'Hämtar körningar…':uppdragLage.fel?'Körningarna kunde inte läsas; läget är okänt, inte tomt.':'Inga körningar ännu.')+'</p></div>';
 return '<section class="d2p" aria-label="Projektets läge">'
  +'<a class="d2p-tillbaka" href="#projects">← Projekt</a>'
  +'<div class="d2p-topp"><span class="d2p-logo" aria-hidden="true">'+esc((namn.trim()[0]||'P').toUpperCase())+'</span><div class="d2p-namn"><h2>'+esc(namn)+'</h2><p>'+esc(d2Lagetext(p,r))+'</p></div>'
  +'<div class="d2p-knappar">'+(repo?'<a href="'+esc(repo)+'" target="_blank" rel="noopener noreferrer">Öppna repo</a>':'')
  +korKontroll+'</div></div>'
  // Slice 5: en knapp som inte går att använda säger varför, synligt och inte bara i en tooltip.
  +(!kanKora&&!saknarRepo?'<p class="d2p-varfor muted">Kör bygget igen: '+esc(korTitel)+'.</p>':'')
  +'<p id="d2KorMeddelande" class="muted" role="status" aria-live="polite" hidden></p>'
  +d2Larm(r)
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
 ap.className=/online|^Molnet (startar|kör)/i.test(agent)?'ok':/offline|nödstopp|nekad|kunde inte/i.test(agent)?'fel':'varn';
 const tid=sync.match(/(\d{1,2}:\d{2})(:\d{2})?\s*$/);
 const ok=tid&&/^Kontakt med Zeus/.test(sync);
 s.textContent=ok?'Synkad '+tid[1]:(sync||'Ansluter');
 sp.className=ok?'ok':/avbröts|bröts|offline|kunde inte/i.test(sync)?'fel':'varn';
 const who=($('who')?.textContent||'').trim(),av=$('d2Avatar');
 if(av){const del=who.split('@')[0].split(/[._-]+/).filter(Boolean);av.textContent=del.length?(del[0][0]+(del[1]?.[0]||'')).toUpperCase():'';av.hidden=!who;av.title=who;}
}
for(const id of ['overviewRun','syncStatus','who']){const n=$(id);if(n)new MutationObserver(()=>{d2Status();if(id==='overviewRun'&&typeof aktivtProjekt==='function'&&aktivtProjekt())ritaProjektVy();}).observe(n,{childList:true,characterData:true,subtree:true});}
function d2Vy(){document.body.classList.toggle('d2-projekt',resolveView(location.hash).view==='projekt');}
window.addEventListener('hashchange',d2Vy);
d2Status();d2Vy();
// ---------- End projektöversikt ----------
