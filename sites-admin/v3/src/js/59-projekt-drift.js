// ---------- v3: Projekt → Drift (cell) ----------
// Publicering och drift för ett projekt. Samma källor som nuvarande sidas 02 (renderProjectDrift,
// zeus_projekt_drift) och 19 (byggplatsen i GitHub och Vercel, zeus_projekt_infrastruktur). Båda raderna
// läses filtrerade på projektet och prövas mot sina kontrakt. En källa som inte kan läsas visas som okänd,
// aldrig som tom. Paus och återstart görs i projektets Styrning (zeus_projekt_pausa), inte här, så att
// det bara finns en knapp. Vyn visar aldrig Zeus egna inställningar eller hälsa.
const PD_BYGG={vantar:'Väntar på första bygget',bygger:'Byggs',klar:'Klart, marknadsförs'};
const PD_INFRA={vantar:'Väntar på automatisk förberedelse',forbereder:'Förbereder GitHub och Vercel',klar:'Förberedd',blockerad:'Blockerad'};
const PD_STATUS={aktiv:['Aktivt','projekt'],pausad:['Pausat','fel'],dödad:['Stoppat','']};
const PD_POSTER=[['Bygge','forbrukat_bygge_sek','budget_bygge_sek'],['Utskick','forbrukat_utskick_sek','budget_utskick_sek'],['Annonser bokade','bokat_annonser_sek','budget_annonser_sek'],['Verktyg',null,'budget_verktyg_sek']];
let pdGen=0;
const pdOkand=(rubrik,fel)=>'<section class="kort"><h2>'+esc(rubrik)+'</h2><p class="tom" role="alert">'+esc(fel)+'. Läget är okänt, inte tomt. Uppdatera och försök igen.</p></section>';
// Bara en https-adress blir en länk (kontraktet kräver https://; safeUrl släpper även http).
const pdHttps=u=>{const s=safeUrl(u);return /^https:\/\//i.test(s)?s:'';};
const pdLank=(u,text)=>{const s=pdHttps(u);return s?'<a href="'+esc(s)+'" target="_blank" rel="noopener noreferrer">'+esc(text||s)+'</a>':'';};
async function lasProjektDrift(pid){
 const egen=q=>q.eq('project_id',pid);
 const [drift,infra]=await Promise.all([
  las(async()=>(await lasVy('zeus_projekt_drift',STYR_V3.drift,q=>egen(q).limit(1))).find(r=>r.project_id===pid)||null),
  las(async()=>(await lasVy('zeus_projekt_infrastruktur',STYR_V3.infra,q=>egen(q).limit(1))).find(r=>r.project_id===pid)||null)
 ]);
 const forsaljning=await pcLasForsaljning(pid);
 return {pid,drift,infra,forsaljning};
}
function pdDriftHtml(d){
 if(d.drift.fel)return pdOkand('Drift',d.drift.fel);
 const r=d.drift.data;
 if(!r)return '<section class="kort"><h2>Drift</h2><p class="tom">Projektet har inget körmandat än. Drift visas när projektet är godkänt och har mandat.</p></section>';
 const [st,klass]=PD_STATUS[r.projekt_status]||['Okänd status',''];
 let h='<section class="kort" id="pdDrift"><div class="rad"><h2>'+esc(r.projekt)+'</h2><span class="chip '+klass+'">'+esc(st)+'</span><span class="chip">'+esc(r.bygg_status?PD_BYGG[r.bygg_status]:'Ej publicering i mandatet')+'</span></div>';
 if(r.projekt_status==='dödad')h+='<p class="dampad" role="status">Projektet är stoppat. Det betyder inte att något är färdigbyggt eller levererat.</p>';
 h+='<p>'+(pdLank(r.url)||'Ingen publicerad adress ännu.')+'</p>'
  +'<p class="dampad">Publicerad: '+esc(tid(r.publicerad_at)||'–')+' · Klar: '+esc(tid(r.klar_at)||'–')+' · Senaste uppdrag: '+esc(tid(r.senaste_uppdrag)||'–')+'</p>'
  +'<p><a href="#projekt/'+esc(d.pid)+'/styrning">Pausa eller återstarta i Styrning →</a></p></section>';
 h+='<section class="rutnat" aria-label="Budget per post">';
 for(const [namn,f,b] of PD_POSTER)h+='<div class="siffra"><div class="etikett">'+esc(namn)+'</div><div class="varde">'+(f?kr(r[f]):kr(r[b]))+'</div><div class="under">'+(f?'av '+kr(r[b]):'budget')+'</div></div>';
 h+='<div class="siffra"><div class="etikett">Försäljning, verifierad</div><div class="varde">'+kr(r.intakt_verifierad_sek)+'</div><div class="under">'+esc(String(r.erbjudanden??0))+' erbjudanden i Stripe</div></div></section>';
 h+='<section class="kort"><h2>Vad Zeus har gjort</h2><p>'+esc(r.sammanfattning||'Ingen sammanfattning ännu.')+'</p>'
  +'<h3>Mandat</h3><ul>'+((r.mandat||[]).map(m=>'<li>'+esc(STYR_MANDAT[m]||m)+'</li>').join('')||'<li>Inget mandat registrerat.</li>')+'</ul>'
  +'<h3>Stoppvillkor</h3><p>'+esc(r.stoppvillkor||'Inget stoppvillkor registrerat.')+'</p></section>';
 return h;
}
function pdInfraHtml(d){
 if(d.infra.fel)return pdOkand('Publicering (GitHub och Vercel)',d.infra.fel);
 const r=d.infra.data;
 if(!r)return '<section class="kort"><h2>Publicering (GitHub och Vercel)</h2><p class="tom">Byggplats saknas i förberedelsekön. Ett godkänt projekt med publiceringsmandat ska få en automatiskt.</p></section>';
 let h='<section class="kort" id="pdInfra"><div class="rad"><h2>Publicering (GitHub och Vercel)</h2><span class="chip'+(r.status==='klar'?' projekt':r.status==='blockerad'?' fel':'')+'">'+esc(PD_INFRA[r.status]||'Okänt läge')+'</span></div>'
  +'<p>Vercel: '+esc(r.vercel_project||'förbereds')+' · repo '+esc(r.repo||'saknas')+'</p>';
 if(r.status==='blockerad')h+='<p role="alert"><b>'+esc(r.service||'Systemet')+':</b> '+esc(r.hinder||'Kontrollen behöver göras om.')+(r.http_status?' (HTTP '+esc(String(r.http_status))+')':'')+'</p>';
 h+='<p class="dampad">Senast kontrollerad: '+esc(tid(r.checked_at)||'–')+(r.status!=='klar'&&r.retry_at?' · nästa försök '+esc(tid(r.retry_at)):'')+'</p>';
 return h+'<p class="dampad">Repo och versioner finns under <a href="#projekt/'+esc(d.pid)+'/underhuven">Under huven</a>.</p></section>';
}
async function vyProjektDrift(projekt){
 const aktuell=vyLasning('projekt/drift',projekt);if(!aktuell())return;
 const vy=$('vy');
 if(!(typeof projekt==='string'&&PF_UUID.test(projekt))){vy.innerHTML='<div class="tom">Välj ett projekt i <a href="#portfolj">Portföljen</a>.</div>';return;}
 const gen=++pdGen,d=await lasProjektDrift(projekt);
 if(gen!==pdGen||!aktuell())return;
 vy.innerHTML=pdDriftHtml(d)+pcForsaljningHtml(d.forsaljning)+pdInfraHtml(d);
}
