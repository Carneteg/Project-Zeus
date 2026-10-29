// ---------- Utvecklingsdashboard per projekt ----------
// Varje projektflik visar samma fyra bevisbaserade lägen som Zeus övergripande
// utvecklingsvy. Bara uppdrag bundna till projektets board_project_id får visas.
function projektUtvecklingPoster(project){
  const poster=(PF.tasks||[])
    .filter(task=>task.board_project_id===project.id)
    .map(task=>utvPost('task',task,'projekt'))
    .sort((a,b)=>new Date(b.datum||0)-new Date(a.datum||0));
  const harFramdrift=poster.some(post=>post.lage==='pagar'||post.lage==='nasta');
  if(!harFramdrift&&project.next_action){
    poster.push({
      kind:'next',
      row:{id:'next-'+project.id},
      scope:'projekt',
      lage:'nasta',
      titel:project.next_action,
      ansvarig:'Zeus plan',
      kostnad:null,
      datum:project.updated_at||project.created_at
    });
  }
  return poster;
}
function projektUtvecklingLane(lage,poster){
  const rader=poster.filter(post=>post.lage===lage);
  return '<section class="pju-lane" data-projekt-utveckling-lage="'+lage+'"><div class="pju-lane-rubrik"><h4>'+esc(UTV_LAGEN[lage])+'</h4><b>'+rader.length+'</b></div>'+(rader.length?rader.map(utvCard).join(''):'<p class="muted">Inget registrerat.</p>')+'</section>';
}
function projektUtvecklingHtml(project){
  const poster=projektUtvecklingPoster(project);
  const counts={byggt:0,pagar:0,nasta:0,blockerat:0};
  poster.forEach(post=>counts[post.lage]++);
  const varning=typeof pfFel!=='undefined'&&pfFel
    ? '<p class="pj-inaktuell" role="status">Projektets utvecklingsdata kunde inte uppdateras. Senast lyckade data visas och kan vara inaktuella.</p>'
    : '';
  return '<section class="d2p pju" aria-label="Projektets utvecklingsdashboard"><div class="utv-sektionshuvud"><div><p class="eyebrow">Projektutveckling</p><h3>Byggt, pågår och nästa</h3></div><span class="muted">Endast verifierade projektuppdrag</span></div>'
    +varning
    +'<div class="utv-summary pju-summary">'+Object.keys(counts).map(lage=>'<div class="utv-metric"><span>'+esc(UTV_LAGEN[lage])+'</span><b>'+counts[lage]+'</b></div>').join('')+'</div>'
    +'<div class="pju-lanes">'+Object.keys(counts).map(lage=>projektUtvecklingLane(lage,poster)).join('')+'</div></section>';
}
const projektUtvecklingStyle=document.createElement('style');
projektUtvecklingStyle.textContent=`
.pju{margin-top:18px}.pju-lanes{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
.pju-lane{min-width:0;border:1px solid var(--border);border-radius:12px;padding:10px;background:var(--background)}
.pju-lane-rubrik{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:9px}
.pju-lane-rubrik h4{margin:0}.pju-lane-rubrik b{min-width:26px;text-align:center;border-radius:999px;padding:2px 7px;background:var(--secondary)}
.pju-lane .utv-card{margin-bottom:8px}.pju-lane .utv-card:last-child{margin-bottom:0}
@media(max-width:1100px){.pju-lanes{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:620px){.pju-lanes{grid-template-columns:1fr}}
`;
document.head.append(projektUtvecklingStyle);

const projektOversiktUtanUtveckling=projektOversiktHtml;
projektOversiktHtml=function(project){
  const html=projektOversiktUtanUtveckling(project);
  const marker='<div><h3>Körningar</h3>';
  const dashboard=projektUtvecklingHtml(project);
  return html.includes(marker)?html.replace(marker,dashboard+marker):html+dashboard;
};
// ---------- End utvecklingsdashboard per projekt ----------
