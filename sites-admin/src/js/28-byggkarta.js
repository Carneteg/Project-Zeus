// ---------- Byggkarta: alla aktiva projekt och vad som byggs ----------
// En global canvas över projektens egna utvecklingsdashboard. Den återanvänder
// utvCard, utvProjektNamn och projektUtvecklingPoster, läser samma data som projektens
// dashboard och skriver ingenting. Ingen ny datakälla och ingen sidologik för
// grindar.

function bkPoster(){
  const projekt=(PF.projects||[]).filter(utvAktivtProjekt);
  const poster=[];
  for(const project of projekt){
    for(const post of projektUtvecklingPoster(project)) poster.push({post,project});
  }
  return poster;
}
function bkKort(post,project){
  return '<div class="bk-kort"><span class="bk-projekt">'+esc(utvProjektNamn(project))+'</span>'+utvCard(post)+'</div>';
}
// Fälten använder projektflikens stil (pju-lane i 24a), så att karta och flik ser likadana ut.
function bkLane(lage,rader){
  return '<section class="pju-lane" data-byggkarta-lage="'+lage+'"><div class="pju-lane-rubrik"><h4>'+esc(UTV_LAGEN[lage])+'</h4><b>'+rader.length+'</b></div>'+(rader.length?rader.map(({post,project})=>bkKort(post,project)).join(''):'<p class="muted">Inget registrerat.</p>')+'</section>';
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
  host.innerHTML=varning+'<div class="pju-lanes">'+Object.keys(counts).map(lage=>bkLane(lage,poster.filter(({post})=>post.lage===lage))).join('')+'</div>';
}

const bkStyle=document.createElement('style');
bkStyle.textContent=`
.bk-kort{margin-bottom:8px}.bk-kort:last-child{margin-bottom:0}.bk-kort .utv-card{margin-bottom:0}
.bk-projekt{display:inline-block;margin-bottom:4px;font-size:12px;font-weight:700;border-radius:999px;padding:2px 8px;background:color-mix(in srgb,var(--primary) 14%,transparent);color:var(--primary)}
`;
document.head.append(bkStyle);

const bkLoadPortfolio=loadPortfolio;
loadPortfolio=async function(){const result=await bkLoadPortfolio.apply(this,arguments);renderByggkarta();return result;};
const bkLoadThin=loadThin;
loadThin=async function(){const result=await bkLoadThin.apply(this,arguments);renderByggkarta();return result;};
renderByggkarta();
