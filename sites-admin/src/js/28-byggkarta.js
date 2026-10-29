// ---------- Byggkarta: alla aktiva projekt och vad som byggs ----------
// En global canvas över projektens egna utvecklingsdashboard. Den återanvänder
// utvPost/utvCard och projektUtvecklingPoster, läser samma data som projektens
// dashboard och skriver ingenting. Ingen ny datakälla och ingen sidologik för
// grindar.

function bkProjektNamn(project){
  return project?.name||project?.title||project?.slug||'Namnlöst projekt';
}
function bkPoster(){
  const projekt=(PF.projects||[]).filter(utvAktivtProjekt);
  const poster=[];
  for(const project of projekt){
    for(const post of projektUtvecklingPoster(project)) poster.push({post,project});
  }
  return poster;
}
function bkKort(post,project){
  return '<div class="bk-kort"><span class="bk-projekt">'+esc(bkProjektNamn(project))+'</span>'+utvCard(post)+'</div>';
}
function bkLane(lage,rader){
  return '<section class="bk-lane" data-byggkarta-lage="'+lage+'"><div class="bk-lane-rubrik"><h4>'+esc(UTV_LAGEN[lage])+'</h4><b>'+rader.length+'</b></div>'+(rader.length?rader.map(({post,project})=>bkKort(post,project)).join(''):'<p class="muted">Inget registrerat.</p>')+'</section>';
}
function renderByggkarta(){
  const host=$('byggkartaBody');
  if(!host)return;
  const projekt=(PF.projects||[]).filter(utvAktivtProjekt);
  const poster=bkPoster();
  const counts={byggt:0,pagar:0,nasta:0,blockerat:0};
  poster.forEach(({post})=>counts[post.lage]++);
  const varning=typeof pfFel!=='undefined'&&pfFel
    ? '<p class="pj-inaktuell" role="status">Projektdata kunde inte uppdateras. Senast lyckade data visas och kan vara inaktuella.</p>'
    : '';
  $('byggkartaMessage').textContent=projekt.length
    ? 'Aktiva projekt: '+projekt.length+' · senast sammanställd '+new Date().toLocaleString('sv-SE')+'.'
    : (pfFel?'Projektstatus är okänd på grund av läsfel.':'Inga aktiva projekt är registrerade.');
  $('byggkartaSummary').innerHTML=Object.keys(counts).map(lage=>'<div class="utv-metric"><span>'+esc(UTV_LAGEN[lage])+'</span><b>'+counts[lage]+'</b></div>').join('');
  host.innerHTML=varning+'<div class="bk-lanes">'+Object.keys(counts).map(lage=>bkLane(lage,poster.filter(({post})=>post.lage===lage))).join('')+'</div>';
}

const bkStyle=document.createElement('style');
bkStyle.textContent=`
.bk-lanes{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
.bk-lane{min-width:0;border:1px solid var(--border);border-radius:12px;padding:10px;background:var(--background)}
.bk-lane-rubrik{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:9px}
.bk-lane-rubrik h4{margin:0}.bk-lane-rubrik b{min-width:26px;text-align:center;border-radius:999px;padding:2px 7px;background:var(--secondary)}
.bk-kort{margin-bottom:8px}.bk-kort:last-child{margin-bottom:0}
.bk-projekt{display:inline-block;margin-bottom:4px;font-size:12px;font-weight:700;border-radius:999px;padding:2px 8px;background:color-mix(in srgb,var(--primary) 14%,transparent);color:var(--primary)}
@media(max-width:1100px){.bk-lanes{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:620px){.bk-lanes{grid-template-columns:1fr}}
`;
document.head.append(bkStyle);

const bkLoadPortfolio=loadPortfolio;
loadPortfolio=async function(){const result=await bkLoadPortfolio.apply(this,arguments);renderByggkarta();return result;};
const bkLoadThin=loadThin;
loadThin=async function(){const result=await bkLoadThin.apply(this,arguments);renderByggkarta();return result;};
renderByggkarta();
