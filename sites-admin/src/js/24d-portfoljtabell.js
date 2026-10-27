// ---------- Portföljtabell ----------
// Tobias 2026-10-27 (mockup B): fliken Projekt visar portföljen som en tabell, ett projekt per rad:
// fas, status, arbete per område (byggt, pågår, backlogg), verifierad intäkt och nästa steg. Det som
// väntar på ägaren står överst och i raden. Ett klick på raden öppnar projektsidan. Områdena räknas
// med samma regler som projektsidan (24c); läsfel visas som okänt, aldrig som tomt.
const PORTFOLJ_FASER=['Idé','Validering','Bygge','Lansering','Intäkt','Skala'];
const PORTFOLJ_FILTER={aktiv:'Aktiva',pausad:'Pausade',dödad:'Avvecklade'};
const PORTFOLJ_STATUS={aktiv:'aktiv',pausad:'pausad',dödad:'avvecklad'};

// Fasstegen: index för nuvarande fas, eller -1 när projektet står utanför stegen (Pausat, Avvecklat).
function portfoljFasIndex(fas){return PORTFOLJ_FASER.indexOf(String(fas||''));}
// Antal per kolumn i ett område. null betyder att området inte är igång (inget registrerat).
function portfoljOmradeAntal(poster,omrade){
  if(omrade==='support')return null;
  const p=poster&&poster[omrade];if(!p)return null;
  const n={byggt:p.byggt.length,pagar:p.pagar.length,backlogg:p.backlogg.length};
  return n.byggt+n.pagar+n.backlogg?n:null;
}
// Nästa steg i raden: det som väntar på ägaren går först, sedan det Zeus gör, sedan projektets eget nästa steg.
function portfoljNastaSteg(p,r,tasks){
  const dig=typeof projektVantarPaDig==='function'?projektVantarPaDig(p,r):[];
  if(dig.length)return {du:true,text:'Väntar på dig: '+dig[0]};
  if(p.status==='dödad')return {du:false,text:'Avvecklat'};
  const nu=typeof projektArbetarNu==='function'?projektArbetarNu(p.id,tasks):{lage:'inget'};
  if(nu.lage==='kor')return {du:false,text:'Zeus: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
  if(p.next_action)return {du:false,text:String(p.next_action)};
  if(nu.lage==='ko')return {du:false,text:'I kön: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
  return {du:false,text:'Inget nästa steg registrerat'};
}
function portfoljAntalPerFilter(projects){
  const n={aktiv:0,pausad:0,dödad:0};
  for(const p of projects||[])if(p.status in n)n[p.status]++;
  return n;
}

// ---------- Portföljtabell DOM ----------
let portfoljFilter='aktiv';
let portfoljKartorLaddar=false;
// Systemkartorna för alla projekt i portföljen läses i en omgång och delas med projektsidans cache (24c).
function portfoljLasKartor(ids){
  if(portfoljKartorLaddar||!ids.length||typeof sb==='undefined'||!sb||typeof projektKartor!=='object')return;
  const nu=Date.now();
  if(ids.every(id=>projektKartor[id]&&nu-projektKartor[id].at<60000))return;
  portfoljKartorLaddar=true;
  (async()=>{
    let rader=null;
    try{
      const r=await sb.from('zeus_systemkarta_status').select('*').in('project_id',ids);
      if(!r.error&&Array.isArray(r.data)&&r.data.every(x=>schemaCheck(SYSTEMKARTA_SCHEMAS.row,x)))rader=r.data;
    }catch{}
    const at=Date.now();
    for(const id of ids){
      if(!rader){projektKartor[id]={at,fel:true};continue;}
      const rad=rader.find(x=>x.project_id===id);
      projektKartor[id]={at,komponenter:rad?.karta?.komponenter||null};
    }
    portfoljKartorLaddar=false;
    renderPortfoljTabell();
  })();
}
const portfoljStil=document.createElement('style');
portfoljStil.textContent=`
.pft{display:grid;gap:10px}
.pft-filter{display:flex;flex-wrap:wrap;gap:6px}
.pft .pft-filter button{border-radius:999px;padding:4px 12px;font-size:13px}
/* 12-design-v2 sätter #app button:not(...) med !important (specificitet 1,5,1); två id krävs för att vinna. */
#app #pfTabell .pft-filter button[aria-pressed="true"]{background:color-mix(in srgb,var(--accent) 22%,transparent)!important;color:var(--text)!important;border-color:var(--accent)!important;font-weight:600}
.pft-dig{border:1px solid color-mix(in srgb,var(--amber) 45%,transparent);background:color-mix(in srgb,var(--amber) 12%,transparent);border-radius:10px;padding:9px 13px}
.pft-dig h3{margin:0 0 4px;font-size:15px;color:var(--amber)}.pft-dig ul{margin:0;padding-left:18px}
.pft-legend{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:12px;color:var(--muted);margin:0}
.pft-box{overflow-x:auto;border:1px solid var(--border);border-radius:10px}
.pft table{border-collapse:collapse;width:100%;min-width:900px;font-size:14px}
.pft th,.pft td{text-align:left;padding:9px 11px;border-bottom:1px solid var(--border);vertical-align:middle}
.pft th{font-size:12px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);font-weight:600;background:var(--bg)}
.pft tbody tr{cursor:pointer}.pft tbody tr:hover{background:var(--bg)}.pft tbody tr:last-child td{border-bottom:0}
.pft-namn a{font-weight:600;color:var(--text);text-decoration:none}.pft-namn a:hover{text-decoration:underline}
.pft-namn a:focus-visible{outline:2px solid var(--accent);outline-offset:2px;border-radius:4px}
.pft-namn small{display:block;color:var(--muted);font-size:12px;max-width:26ch;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.pft-fas{display:flex;gap:3px;align-items:center}.pft-fas i{width:12px;height:6px;border-radius:2px;background:var(--border)}
.pft-fas i.klar{background:var(--green)}.pft-fas i.nu{background:var(--accent)}
.pft-fas-text{display:block;font-size:12px;color:var(--muted);margin-top:3px}.pft-fas-text b{color:var(--text);font-weight:600}
.pft-status{display:inline-block;font-size:12px;font-weight:600;padding:1px 8px;border-radius:999px;background:var(--bg);border:1px solid var(--border)}
.pft-status.aktiv{color:var(--accent)}.pft-status.pausad{color:var(--muted)}.pft-status.dödad{color:var(--muted);text-decoration:line-through}
.pft-omr{display:inline-flex;gap:8px;font-variant-numeric:tabular-nums;font-size:13px;white-space:nowrap}
.pft-omr span::before{content:"";display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:4px;vertical-align:1px}
.pft-omr .b::before{background:var(--green)}.pft-omr .p::before{background:var(--accent)}.pft-omr .k::before{box-shadow:inset 0 0 0 1.5px var(--muted)}
.pft-ingen{color:var(--muted);font-size:12px}.pft-okant{color:var(--amber);font-size:12px}
.pft-kr{font-variant-numeric:tabular-nums;white-space:nowrap}
.pft-nasta{font-size:13px;max-width:30ch}.pft-nasta.du{color:var(--amber);font-weight:600}
.pft-varning{display:block;color:var(--amber);font-size:12px;margin-top:2px}
`;
document.head.append(portfoljStil);

function portfoljOmradeHtml(poster,omrade,okant,namn){
  if(omrade==='support')return '<span class="pft-ingen">ej igång</span>';
  if(okant)return '<span class="pft-okant" title="Underlaget kunde inte läsas">okänt</span>';
  const n=portfoljOmradeAntal(poster,omrade);
  if(!n)return '<span class="pft-ingen" aria-label="'+esc(namn)+': ej igång">—</span>';
  return '<span class="pft-omr" aria-label="'+esc(namn+': '+n.byggt+' byggt, '+n.pagar+' pågår, '+n.backlogg+' backlogg')+'"><span class="b">'+n.byggt+'</span><span class="p">'+n.pagar+'</span><span class="k">'+n.backlogg+'</span></span>';
}
function portfoljRadHtml(p){
  const r=typeof forloppRad==='function'?forloppRad(p.id):undefined;
  const e=projectEconomy(p.id);
  const karta=typeof projektKarta==='function'&&typeof projektKartor==='object'?projektKartor[p.id]:undefined;
  const tillagg=typeof projektTillaggRader==='function'?projektTillaggRader(p.id):undefined;
  const komponenter=karta&&!karta.fel?karta.komponenter:null;
  const poster=typeof projektOmradePoster==='function'?projektOmradePoster(p.id,PF.tasks,komponenter,tillagg):null;
  // Produkten är okänd tills kartan är läst, eller när kartan eller tilläggen inte kunde läsas.
  const produktOkand=!poster||!karta||!!karta.fel||tillagg===undefined;
  const ovrigaOkanda=!poster||!!pfFel;
  const fi=portfoljFasIndex(p.phase);
  const steg=PORTFOLJ_FASER.map((f,i)=>'<i class="'+(fi<0?'':i<fi?'klar':i===fi?'nu':'')+'" title="'+esc(f)+'"></i>').join('');
  const dagar=p.phase_since?daysBetween(new Date(p.phase_since),new Date()):null;
  const nasta=portfoljNastaSteg(p,r,PF.tasks);
  const ljus=trafficLight(p);
  return '<tr data-pft-projekt="'+esc(p.id)+'">'
    +'<td class="pft-namn"><a href="#projekt/'+esc(p.id)+'">'+esc(p.name||'Projekt')+'</a><small>'+esc(p.thesis||'Projektbeskrivning saknas.')+'</small></td>'
    +'<td><div class="pft-fas" aria-hidden="true">'+steg+'</div><span class="pft-fas-text"><b>'+esc(p.phase||'Fas okänd')+'</b>'+(dagar!==null&&Number.isFinite(dagar)?' i '+dagar+' '+(dagar===1?'dag':'dagar'):'')+'</span></td>'
    +'<td><span class="pft-status '+esc(p.status)+'">'+esc(PORTFOLJ_STATUS[p.status]||p.status||'okänd')+'</span>'+(ljus.cls==='red'||ljus.cls==='amber'?'<span class="pft-varning">'+esc(ljus.text)+'</span>':'')+'</td>'
    +'<td>'+portfoljOmradeHtml(poster,'produkt',produktOkand,'Produkt')+'</td>'
    +'<td>'+portfoljOmradeHtml(poster,'marknad',ovrigaOkanda,'Marknadsföring')+'</td>'
    +'<td>'+portfoljOmradeHtml(poster,'forsaljning',ovrigaOkanda,'Försäljning')+'</td>'
    +'<td>'+portfoljOmradeHtml(poster,'support',false,'Support')+'</td>'
    +'<td class="pft-kr" title="Verifierad intäkt totalt">'+esc(kr(e.verifieradTotal))+'</td>'
    +'<td class="pft-nasta'+(nasta.du?' du':'')+'">'+esc(nasta.text)+(p.keep_alive_reason?'<span class="pft-varning">Lever vidare trots missat mål: '+esc(p.keep_alive_reason)+'</span>':'')+'</td>'
    +'</tr>';
}
function renderPortfoljTabell(){
  const el=$('pfTabell');if(!el)return;
  if(!PF.loaded){
    if(pfFel)el.innerHTML='<p class="muted" role="status">Portföljen kunde inte hämtas: '+esc(pfFel)+'. Projektläget är okänt, inte tomt. Ett nytt försök görs vid nästa uppdatering.</p>';
    return;
  }
  if(!PF.projects.length){
    el.innerHTML='<div class="ux-tomt"><h4>Inga projekt ännu</h4><p>Ett projekt skapas först när du godkänner en idé med budget och mandat. Då ritar Zeus också projektets systemkarta: vad som redan finns, vad som saknas och vad som behöver göras.</p><ol class="ux-tomt-steg"><li>Lämna eller ladda upp en idé</li><li>Expertgranskningar, Domaren och Styrelsen bedömer</li><li>Du godkänner en version med budget och mandat</li><li>Projektet och systemkartan visas här</li></ol><a class="button-link primary-link" href="#ideas">Gå till Idéer</a></div>';
    return;
  }
  const antal=portfoljAntalPerFilter(PF.projects);
  const urval=[...PF.projects].filter(p=>p.status===portfoljFilter).sort((a,b)=>(b.waiting_on_owner===true)-(a.waiting_on_owner===true)||String(a.name||'').localeCompare(String(b.name||''),'sv'));
  portfoljLasKartor(PF.projects.filter(p=>p.status!=='dödad').map(p=>p.id));
  const dig=PF.projects.filter(p=>p.status!=='dödad').flatMap(p=>{
    const r=typeof forloppRad==='function'?forloppRad(p.id):undefined;
    return (typeof projektVantarPaDig==='function'?projektVantarPaDig(p,r):[]).map(x=>({p,x}));
  });
  const filter='<div class="pft-filter" role="group" aria-label="Visa projekt">'+Object.keys(PORTFOLJ_FILTER).map(k=>'<button type="button" data-pft-filter="'+k+'" aria-pressed="'+(k===portfoljFilter)+'">'+PORTFOLJ_FILTER[k]+' · '+antal[k]+'</button>').join('')+'</div>';
  const digHtml=dig.length?'<div class="pft-dig" role="status"><h3>Väntar på dig · '+dig.length+'</h3><ul>'+dig.map(d=>'<li><b>'+esc(d.p.name||'Projekt')+':</b> '+esc(d.x)+'</li>').join('')+'</ul></div>':'';
  const noter=[];
  if(pfFel)noter.push('Portföljen kunde inte uppdateras; senast lyckade data visas.');
  if(typeof thinData==='object'&&thinData?.zeus_projekt_forlopp?.error)noter.push('Förloppet kunde inte läsas, så det som väntar på dig kan vara ofullständigt.');
  const tabell=urval.length
    ?'<div class="pft-box"><table><thead><tr><th scope="col">Projekt</th><th scope="col">Fas</th><th scope="col">Status</th><th scope="col">Produkt</th><th scope="col">Marknad</th><th scope="col">Försäljning</th><th scope="col">Support</th><th scope="col">Intäkt, verifierad</th><th scope="col">Nästa steg</th></tr></thead><tbody>'+urval.map(portfoljRadHtml).join('')+'</tbody></table></div>'
    :'<p class="muted">Inga '+PORTFOLJ_FILTER[portfoljFilter].toLowerCase()+' projekt.</p>';
  el.innerHTML='<section class="pft" aria-label="Projektportfölj">'+filter+digHtml
    +(noter.length?'<p class="pft-legend" role="status">'+esc(noter.join(' '))+'</p>':'')
    +'<p class="pft-legend"><span><span class="pft-omr"><span class="b">byggt</span><span class="p">pågår</span><span class="k">backlogg</span></span></span><span>— ej igång</span><span>Klicka på en rad för att öppna projektet.</span></p>'
    +tabell+'</section>';
}
document.addEventListener('click',e=>{
  const f=e.target?.closest?.('[data-pft-filter]');
  if(f){portfoljFilter=f.dataset.pftFilter;renderPortfoljTabell();return;}
  // Länken i namnet navigerar själv; resten av raden öppnar samma projekt.
  if(e.target?.closest?.('a[href]'))return;
  const rad=e.target?.closest?.('tr[data-pft-projekt]');
  if(rad)openProject(rad.dataset.pftProjekt);
});
// Tabellen står överst i fliken Projekt och ritas om varje gång portföljen har lästs.
const portfoljRenderProjects=renderProjects;
renderProjects=function(){portfoljRenderProjects.apply(this,arguments);renderPortfoljTabell();};
// Förloppet (det som väntar på ägaren) och tilläggen kommer med de tunna vyerna; rita om när de har lästs.
const portfoljLoadPortfolio=loadPortfolio;
loadPortfolio=async function(){const ok=await portfoljLoadPortfolio.apply(this,arguments);if(!ok)renderPortfoljTabell();return ok;};
const portfoljLoadThin=loadThin;
loadThin=async function(){const result=await portfoljLoadThin.apply(this,arguments);if(PF.loaded)renderPortfoljTabell();return result;};
if(PF.loaded)renderPortfoljTabell();
// ---------- End portföljtabell ----------
