// ---------- v3: Roadmap och audit ----------
// zeus_roadmap och zeus_audit (194). Zeus-nivån visar bara Zeus egna rader och projektcellen bara
// projektets; Zeus hälsa visas aldrig i ett projekt.
const KOLUMNER=[['byggt','Byggt','ok'],['pagar','Pågår','lank'],['vantar','Väntar på dig','varning'],['planerat','Planerat','dampad']];
const LAGE={ok:['✓','Fungerar','projekt'],varning:['●','Varning','hog'],fel:['✕','Fungerar inte','fel'],info:['○','Info','']};
function alder(t){if(!t)return '';const h=(Date.now()-Date.parse(t))/36e5;return !Number.isFinite(h)?'':h<1?'nyss':h<24?Math.round(h)+' tim sedan':Math.round(h/24)+' dygn sedan';}
async function vyRoadmap(niva,projekt){
 const vy=$('vy');
 if(niva==='projekt'&&!projekt){vy.innerHTML='<div class="tom">Välj ett projekt i Portföljen.</div>';return;}
 try{
  // Källorna valideras var för sig: ett auditfel ska inte dölja en läsbar plan.
  const [road,audit,arbete]=await Promise.all([las(lasRoadmap),las(lasAudit),niva==='zeus'?las(()=>lasVy('zeus_arbetslage',UTV_V3.arbetslage,q=>q.order('ordning').limit(200))):Promise.resolve(null)]);
  const egen=r=>niva==='zeus'?r.niva==='zeus':r.niva==='projekt'&&r.project_id===projekt;
  const rader=(road.data||[]).filter(egen),kontroller=(audit.data||[]).filter(egen);
  let h='';
  if(niva==='zeus'){
   h+='<section class="kort"><h2>Aktuellt arbete · Codex samordnar</h2><p>Endast rättningar av Kommandobryggan tills driftluckorna är lösta. Gemini granskar exakt kodversion före merge.</p>';
   if(arbete.fel)h+='<p role="alert">Aktuellt arbete kunde inte läsas. Pågående arbete är okänt.</p>';
   else{
    const rader=arbete.data.filter(r=>r.lage!=='klar');
    const senast=arbete.data.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
    h+='<p class="dampad">Källa: GitHub och gemensam backlogg. Senast synkat '+esc(tid(senast)||'okänt')+'. En öppen PR är byggd, inte driftsatt.</p>';
    h+=rader.length?'<ul>'+rader.map(r=>'<li><b>'+esc(r.sak)+'</b> · '+esc({pagar:'Pågår',vantar:'Väntar',stoppad:'Stoppat',ej_paborjad:'Planerat'}[r.lage]||r.lage)+(r.nasta?' · '+esc(r.nasta):'')+(safeUrl(r.lank)?' · <a href="'+esc(safeUrl(r.lank))+'" target="_blank" rel="noopener">Bevis</a>':'')+'</li>').join('')+'</ul>':'<p>Ingen pågående arbetsrad i den senaste synken.</p>';
   }
   h+='</section>';
  }
  h+='<section class="kort"><h2>Roadmap</h2>'+(niva==='zeus'?'<p class="dampad">Långsiktiga poster och registrerade milstolpar. Faktiskt pågående arbete visas ovan.</p>':'');
  if(road.fel)h+='<p role="alert">Planen kunde inte läsas. Läget är okänt.</p>';
  else{
   h+='<div class="roadmap">';
   for(const [k,t,farg] of KOLUMNER){
   const poster=rader.filter(r=>r.kolumn===k).sort((a,b)=>a.ordning-b.ordning);
   h+='<div class="roadmap-kolumn"><h3 class="roadmap-rubrik '+farg+'">'+esc(t)+' · '+poster.length+'</h3><ul>'
    +(poster.length?poster.map(r=>'<li><b>'+esc(r.rubrik)+'</b>'+(r.detalj||r.ref?'<span class="dampad">'+esc([r.detalj,r.ref].filter(Boolean).join(' · '))+'</span>':'')
      +(safeUrl(r.lank)?'<a href="'+esc(safeUrl(r.lank))+'" target="_blank" rel="noopener">Öppna</a>':'')+'</li>').join(''):'<li class="dampad">Inget här.</li>')+'</ul></div>';
   }
   h+='</div>';
  }
  h+='</section>';
  const ordning={fel:0,varning:1,info:2,ok:3};
  h+='<section class="kort"><h2>'+(niva==='zeus'?'Audit: fungerar det?':'Audit: fungerar projektet?')+'</h2><p class="dampad">'
   +(niva==='zeus'?'Kontrolleras automatiskt. Rapporter utifrån blir gula när de är äldre än 48 timmar.':'Bara projektets egna kontroller.')+'</p>'
   +(audit.fel?'<p role="alert">Kontrollerna kunde inte läsas. Deras läge är okänt.</p>':kontroller.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Audit"><table class="tabell"><thead><tr><th>Kontroll</th><th>Läge</th><th>Bevis</th><th>Senast · källa</th></tr></thead><tbody>'
    +[...kontroller].sort((a,b)=>ordning[a.lage]-ordning[b.lage]).map(a=>{const [ikon,text,klass]=LAGE[a.lage];return '<tr><td>'+esc(a.rubrik)+'</td><td><span class="chip '+klass+'">'+ikon+' '+text+'</span></td><td>'+esc(a.bevis)+'</td><td class="dampad">'+esc([alder(a.kontrollerad_at),a.kalla].filter(Boolean).join(' · '))+'</td></tr>';}).join('')
    +'</tbody></table></div>':'<p class="dampad">Inga kontroller ännu.</p>')+'</section>';
  vy.innerHTML=h;
 }catch(e){vy.innerHTML=felRuta(e);}
}
