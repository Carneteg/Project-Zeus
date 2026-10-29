// ---------- Portföljtabell ----------
// Tobias 2026-10-27 (mockup B): fliken Projekt visar portföljen som en tabell, ett projekt per rad:
// fas, status, arbete per område (byggt, pågår, backlogg), verifierad intäkt och nästa steg. Det som
// väntar på ägaren står överst och i raden. Ett klick på raden öppnar projektsidan. Områdena räknas
// med samma regler som projektsidan (24c). Uppdrag, systemkartor och verifierad intäkt läses i egna
// samlade läsningar för portföljens projekt; ett ofullständigt eller oläsbart underlag visas som
// "minst N" eller "okänt", aldrig som ett exakt tal.
const PORTFOLJ_FASER=['Idé','Validering','Bygge','Lansering','Intäkt','Skala'];
const PORTFOLJ_FILTER={aktiv:'Aktiva',pausad:'Pausade',dödad:'Avvecklade'};
const PORTFOLJ_STATUS={aktiv:'aktiv',pausad:'pausad',dödad:'avvecklad'};

// Fasstegen: index för nuvarande fas, eller -1 när projektet står utanför stegen (Pausat, Avvecklat).
function portfoljFasIndex(fas){return PORTFOLJ_FASER.indexOf(String(fas||''));}
// Antal per kolumn i ett område, med okändhet per kolumn från projektOmradePoster (24c). null betyder
// att området inte är igång: inget registrerat och inget okänt underlag.
function portfoljOmradeAntal(poster,omrade){
  if(omrade==='support')return null;
  const p=poster&&poster[omrade];if(!p)return null;
  const okand=c=>!!poster.okanda?.has(omrade+'.'+c);
  const n={byggt:p.byggt.length,pagar:p.pagar.length,backlogg:p.backlogg.length,okand:{byggt:okand('byggt'),pagar:okand('pagar'),backlogg:okand('backlogg')}};
  return n.byggt+n.pagar+n.backlogg||n.okand.byggt||n.okand.pagar||n.okand.backlogg?n:null;
}
// Det som väntar på ägaren, med samma regel som projektsidan: förloppets kraver_atgard, annars waiting_on_owner.
function portfoljVantar(p,r){return typeof projektVantarPaDig==='function'?projektVantarPaDig(p,r):[];}
// Nästa steg i raden: det som väntar på ägaren går först, sedan det Zeus gör, sedan projektets eget nästa steg.
function portfoljNastaSteg(p,r,uppdrag){
  const dig=portfoljVantar(p,r);
  if(dig.length)return {du:true,text:'Väntar på dig: '+dig[0]};
  if(p.status==='dödad')return {du:false,text:'Avvecklat'};
  const nu=typeof projektArbetarNu==='function'?projektArbetarNu(p.id,uppdrag):{lage:'okand'};
  if(nu.lage==='kor')return {du:false,text:'Zeus: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
  if(p.next_action)return {du:false,text:String(p.next_action)};
  if(nu.lage==='ko')return {du:false,text:'I kön: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
  if(nu.lage==='okand')return {du:false,text:'Okänt vad Zeus gör (uppdragen kunde inte läsas)'};
  return {du:false,text:'Inget nästa steg registrerat'};
}
// Slice 5: hälsan i ett ord med statuschip (Klart, Pågår, Behöver dig, Fastnat, Avslagen) och en kort orsak.
function portfoljHalsa(p,r,ljus,dig){
  if(p.status==='dödad')return {lage:'avslagen',text:'Avvecklat',orsak:''};
  if(p.status==='pausad')return {lage:'avslagen',text:'Pausat',orsak:'Inget arbete körs'};
  const bygg=typeof projektByggLage==='function'?projektByggLage(r):null;
  if(bygg)return {lage:'fastnat',text:'Fastnat',orsak:'Bygget misslyckades'};
  if(ljus&&ljus.cls==='red')return {lage:'fastnat',text:'Fastnat',orsak:ljus.text};
  if(dig&&dig.length)return {lage:'behover-dig',text:'Behöver dig',orsak:dig[0]};
  if(ljus&&ljus.cls==='amber')return {lage:'behover-dig',text:'Behöver dig',orsak:ljus.text};
  return {lage:'pagar',text:'Pågår',orsak:''};
}
// Budget bygge ur förloppet (133): förbrukat av budget. Utan förlopp är budgeten okänd, inte 0.
function portfoljBudgetText(r,krFn){
  if(!r||!Number.isFinite(Number(r.budget_bygge_sek)))return 'okänt';
  return krFn(Number(r.forbrukat_bygge_sek||0))+' av '+krFn(Number(r.budget_bygge_sek));
}
// Verifierad intäkt: exakt bara när hela underlaget är läst; annars "minst" eller "okänt".
function portfoljIntaktText(intakt,pid,krFn){
  if(!intakt||intakt.fel)return 'okänt';
  const v=intakt.summa[pid]||0;
  return intakt.partiell?'minst '+krFn(v):krFn(v);
}
function portfoljAntalPerFilter(projects){
  const n={aktiv:0,pausad:0,dödad:0};
  for(const p of projects||[])if(p.status in n)n[p.status]++;
  return n;
}
// Ordning i tabellen: det som väntar på ägaren först, sedan namn.
function portfoljSortera(projekt,radFor){
  const vantar=p=>portfoljVantar(p,radFor(p.id)).length>0;
  return [...projekt].sort((a,b)=>(vantar(b)-vantar(a))||String(a.name||'').localeCompare(String(b.name||''),'sv'));
}

// ---------- Portföljtabell DOM ----------
let portfoljFilter='aktiv';
let portfoljKartorLaddar=false,portfoljUppdragLaddar=false,portfoljIntaktLaddar=false;
const PORTFOLJ_UPPDRAG_MAX=1000,PORTFOLJ_INTAKT_MAX=1000;
let portfoljIntakt=null;
const portfoljUuid=id=>/^[0-9a-f-]{36}$/i.test(String(id));
const portfoljFarsk=(c,nu)=>c&&nu-c.at<60000;
// Systemkartorna för alla projekt i portföljen (även avvecklade) läses i en omgång och delas med projektsidans cache (24c).
function portfoljLasKartor(ids){
  if(portfoljKartorLaddar||!ids.length||typeof sb==='undefined'||!sb||typeof projektKartor!=='object')return;
  const nu=Date.now();
  if(ids.every(id=>portfoljFarsk(projektKartor[id],nu)))return;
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
// Uppdragen för portföljens projekt via båda kopplingarna (board_project_id och projekt_id), i en omgång.
// Svaret delas med projektsidans cache (24c). Når svaret taket är alla områdestal minimivärden.
function portfoljLasUppdrag(ids){
  ids=ids.filter(portfoljUuid);
  if(portfoljUppdragLaddar||!ids.length||typeof sb==='undefined'||!sb||typeof projektUppdragCache!=='object')return;
  const nu=Date.now();
  if(ids.every(id=>portfoljFarsk(projektUppdragCache[id],nu)))return;
  portfoljUppdragLaddar=true;
  (async()=>{
    let rader=null;
    try{
      const lista=ids.join(',');
      const r=await sb.from('agent_tasks').select('id,goal,status,cost_sek,created_at,board_project_id,projekt_id,source,projekt_typ')
        .or('board_project_id.in.('+lista+'),projekt_id.in.('+lista+')').order('created_at',{ascending:false}).limit(PORTFOLJ_UPPDRAG_MAX);
      if(!r.error&&Array.isArray(r.data))rader=r.data;
    }catch{}
    const at=Date.now(),partiell=!!rader&&rader.length>=PORTFOLJ_UPPDRAG_MAX;
    for(const id of ids)projektUppdragCache[id]=rader?{at,rader:rader.filter(t=>projektUppdragProjekt(t)===id),partiell}:{at,fel:true};
    portfoljUppdragLaddar=false;
    renderPortfoljTabell();
  })();
}
// Verifierad intäkt per projekt ur board_revenue, med exakt antal rader; fler rader än svaret gör summan till "minst".
function portfoljLasIntakt(ids){
  ids=ids.filter(portfoljUuid);
  if(portfoljIntaktLaddar||!ids.length||typeof sb==='undefined'||!sb)return;
  if(portfoljFarsk(portfoljIntakt,Date.now())&&ids.every(id=>portfoljIntakt.ids.has(id)))return;
  portfoljIntaktLaddar=true;
  (async()=>{
    let ut={at:Date.now(),fel:true,ids:new Set(ids)};
    try{
      const r=await sb.from('board_revenue').select('project_id,amount_sek,kind',{count:'exact'}).in('project_id',ids).eq('kind','verifierad').limit(PORTFOLJ_INTAKT_MAX);
      if(!r.error&&Array.isArray(r.data)){
        const summa={};
        for(const x of r.data)summa[x.project_id]=(summa[x.project_id]||0)+Number(x.amount_sek||0);
        ut={at:Date.now(),summa,ids:new Set(ids),partiell:typeof r.count!=='number'||r.count>r.data.length};
      }
    }catch{}
    portfoljIntakt=ut;portfoljIntaktLaddar=false;
    renderPortfoljTabell();
  })();
}
const portfoljStil=document.createElement('style');
portfoljStil.textContent=`
.pft{display:grid;gap:10px}
.pft-filter{display:flex;flex-wrap:wrap;gap:6px}
.pft .pft-filter button{border-radius:999px;padding:4px 12px;font-size:13px}
/* 12-design-v2 sätter #app button:not(...) med !important (specificitet 1,5,1); två id krävs för att vinna. */
#app #pfTabell .pft-filter button[aria-pressed="true"]{background:color-mix(in srgb,var(--primary) 22%,transparent)!important;color:var(--text)!important;border-color:var(--primary)!important;font-weight:600}
.pft-dig{border:1px solid color-mix(in srgb,var(--warn) 45%,transparent);background:color-mix(in srgb,var(--warn) 12%,transparent);border-radius:10px;padding:9px 13px}
.pft-dig h3{margin:0 0 4px;font-size:15px;color:var(--warn)}.pft-dig ul{margin:0;padding-left:18px}
.pft-legend{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:12px;color:var(--muted);margin:0}
.pft-box{overflow-x:auto;border:1px solid var(--border);border-radius:10px}
.pft table{border-collapse:collapse;width:100%;min-width:900px;font-size:14px}
.pft th,.pft td{text-align:left;padding:9px 11px;border-bottom:1px solid var(--border);vertical-align:middle}
.pft th{font-size:12px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);font-weight:600;background:var(--background)}
.pft tbody tr{cursor:pointer}.pft tbody tr:hover{background:var(--background)}.pft tbody tr:last-child td{border-bottom:0}
.pft-namn a{font-weight:600;color:var(--text);text-decoration:none}.pft-namn a:hover{text-decoration:underline}
.pft-namn a:focus-visible{outline:2px solid var(--primary);outline-offset:2px;border-radius:4px}
.pft-namn small{display:block;color:var(--muted);font-size:12px;max-width:26ch;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.pft-fas{display:flex;gap:3px;align-items:center}.pft-fas i{width:12px;height:6px;border-radius:2px;background:var(--border)}
.pft-fas i.klar{background:var(--ok)}.pft-fas i.nu{background:var(--primary)}
.pft-fas-text{display:block;font-size:12px;color:var(--muted);margin-top:3px}.pft-fas-text b{color:var(--text);font-weight:600}
.pft-status{display:inline-block;font-size:12px;font-weight:600;padding:1px 8px;border-radius:999px;background:var(--background);border:1px solid var(--border)}
.pft-status.aktiv{color:var(--primary)}.pft-status.pausad{color:var(--muted)}.pft-status.dödad{color:var(--muted);text-decoration:line-through}
.pft-omr{display:inline-flex;gap:8px;font-variant-numeric:tabular-nums;font-size:13px;white-space:nowrap}
.pft-omr span::before{content:"";display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:4px;vertical-align:1px}
.pft-omr .b::before{background:var(--ok)}.pft-omr .p::before{background:var(--primary)}.pft-omr .k::before{box-shadow:inset 0 0 0 1.5px var(--muted)}
.pft-ingen{color:var(--muted);font-size:12px}.pft-okant{color:var(--warn);font-size:12px}
.pft-kr{font-variant-numeric:tabular-nums;white-space:nowrap}
.pft-nasta{font-size:13px;max-width:30ch}.pft-nasta.du{color:var(--warn);font-weight:600}
.pft-varning{display:block;color:var(--warn);font-size:12px;margin-top:2px}
`;
document.head.append(portfoljStil);

function portfoljOmradeHtml(poster,omrade,namn){
  if(omrade==='support')return '<span class="pft-ingen">ej igång</span>';
  if(!poster)return '<span class="pft-okant" title="Underlaget hämtas eller kunde inte läsas">okänt</span>';
  const n=portfoljOmradeAntal(poster,omrade);
  if(!n)return '<span class="pft-ingen" aria-label="'+esc(namn)+': ej igång">—</span>';
  const t=c=>projektTal(n[c],n.okand[c]);
  return '<span class="pft-omr" aria-label="'+esc(namn+': '+t('byggt')+' byggt, '+t('pagar')+' pågår, '+t('backlogg')+' backlogg')+'"><span class="b">'+esc(t('byggt'))+'</span><span class="p">'+esc(t('pagar'))+'</span><span class="k">'+esc(t('backlogg'))+'</span></span>';
}
function portfoljRadHtml(p){
  const r=typeof forloppRad==='function'?forloppRad(p.id):undefined;
  const karta=typeof projektKartor==='object'?projektKartor[p.id]:undefined;
  const uppdragLage=typeof projektUppdragCache==='object'?projektUppdragCache[p.id]:undefined;
  const uppdrag=uppdragLage&&!uppdragLage.fel?uppdragLage:undefined;
  const tillagg=typeof projektTillaggRader==='function'?projektTillaggRader(p.id):undefined;
  const komponenter=karta&&!karta.fel?karta.komponenter:undefined;
  const poster=typeof projektOmradePoster==='function'?projektOmradePoster(p.id,uppdrag,komponenter,tillagg):null;
  const fi=portfoljFasIndex(p.phase);
  const steg=PORTFOLJ_FASER.map((f,i)=>'<i class="'+(fi<0?'':i<fi?'klar':i===fi?'nu':'')+'" title="'+esc(f)+'"></i>').join('');
  const dagar=p.phase_since?daysBetween(new Date(p.phase_since),new Date()):null;
  const nasta=portfoljNastaSteg(p,r,uppdrag);
  const ljus=trafficLight(p);
  const halsa=portfoljHalsa(p,r,ljus,typeof projektVantarPaDig==='function'?projektVantarPaDig(p,r):[]);
  return '<tr data-pft-projekt="'+esc(p.id)+'">'
    +'<td class="pft-namn"><a href="#projekt/'+esc(p.id)+'">'+esc(p.name||'Projekt')+'</a><small>'+esc(p.thesis||'Projektbeskrivning saknas.')+'</small></td>'
    +'<td><div class="pft-fas" aria-hidden="true">'+steg+'</div><span class="pft-fas-text"><b>'+esc(p.phase||'Fas okänd')+'</b>'+(dagar!==null&&Number.isFinite(dagar)?' i '+dagar+' '+(dagar===1?'dag':'dagar'):'')+'</span></td>'
    +'<td><span class="statuschip '+esc(halsa.lage)+'">'+esc(halsa.text)+'</span>'+(halsa.orsak?'<span class="pft-varning">'+esc(halsa.orsak)+'</span>':'')+'</td>'
    +'<td class="pft-kr">'+esc(portfoljBudgetText(r,kr))+'</td>'
    +'<td class="pft-kr" title="Verifierad intäkt totalt">'+esc(portfoljIntaktText(portfoljIntakt,p.id,kr))+'</td>'
    +'<td class="pft-nasta'+(nasta.du?' du':'')+'">'+esc(nasta.text)+(p.keep_alive_reason?'<span class="pft-varning">Lever vidare trots missat mål: '+esc(p.keep_alive_reason)+'</span>':'')+'</td>'
    +'</tr>';
}
function renderPortfoljTabell(){
  const el=$('pfTabell');if(!el)return;
  if(!PF.loaded){
    if(pfFel){delete el.dataset.ritad;el.innerHTML='<p class="muted" role="status">Portföljen kunde inte hämtas: '+esc(pfFel)+'. Projektläget är okänt, inte tomt. Ett nytt försök görs vid nästa uppdatering.</p>';}
    return;
  }
  if(!PF.projects.length){
    delete el.dataset.ritad;
    el.innerHTML='<div class="ux-tomt"><h4>Inga projekt ännu</h4><p>Ett projekt skapas först när du godkänner en idé med budget och mandat. Då ritar Zeus också projektets systemkarta: vad som redan finns, vad som saknas och vad som behöver göras.</p><ol class="ux-tomt-steg"><li>Lämna eller ladda upp en idé</li><li>Expertgranskningar, Domaren och Styrelsen bedömer</li><li>Du godkänner en version med budget och mandat</li><li>Projektet och systemkartan visas här</li></ol><a class="button-link primary-link" href="#ideas">Gå till Idéer</a></div>';
    return;
  }
  const antal=portfoljAntalPerFilter(PF.projects);
  const radFor=id=>typeof forloppRad==='function'?forloppRad(id):undefined;
  const urval=portfoljSortera(PF.projects.filter(p=>p.status===portfoljFilter),radFor);
  const allaId=PF.projects.map(p=>p.id);
  portfoljLasKartor(allaId);portfoljLasUppdrag(allaId);portfoljLasIntakt(allaId);
  const dig=PF.projects.filter(p=>p.status!=='dödad').flatMap(p=>{
    const r=typeof forloppRad==='function'?forloppRad(p.id):undefined;
    return (typeof projektVantarPaDig==='function'?projektVantarPaDig(p,r):[]).map(x=>({p,x}));
  });
  const filter='<div class="pft-filter" role="group" aria-label="Visa projekt">'+Object.keys(PORTFOLJ_FILTER).map(k=>'<button type="button" data-pft-filter="'+k+'" aria-pressed="'+(k===portfoljFilter)+'">'+PORTFOLJ_FILTER[k]+' · '+antal[k]+'</button>').join('')+'</div>';
  const digHtml=dig.length?'<div class="pft-dig" role="status"><h3>Väntar på dig · '+dig.length+'</h3><ul>'+dig.map(d=>'<li><b>'+esc(d.p.name||'Projekt')+':</b> '+esc(d.x)+'</li>').join('')+'</ul></div>':'';
  const noter=[];
  if(pfFel)noter.push('Portföljen kunde inte uppdateras; senast lyckade data visas.');
  if(typeof thinData==='object'&&thinData?.zeus_projekt_forlopp?.error)noter.push('Förloppet kunde inte läsas, så det som väntar på dig kan vara ofullständigt.');
  if(urval.some(p=>projektUppdragCache?.[p.id]?.partiell))noter.push('Portföljen har fler än '+PORTFOLJ_UPPDRAG_MAX+' uppdrag; områdestalen är minimivärden.');
  if(urval.some(p=>projektUppdragCache?.[p.id]?.fel))noter.push('Projektens uppdrag kunde inte läsas; pågående arbete är okänt, inte tomt.');
  if(portfoljIntakt?.fel)noter.push('Intäkterna kunde inte läsas och är okända.');
  else if(portfoljIntakt?.partiell)noter.push('Intäktsunderlaget är större än det som lästes; summorna är minimivärden.');
  const tabell=urval.length
    ?'<div class="pft-box"><table><thead><tr><th scope="col">Projekt</th><th scope="col">Fas</th><th scope="col">Hälsa</th><th scope="col">Budget bygge</th><th scope="col">Intäkt</th><th scope="col">Nästa steg</th></tr></thead><tbody>'+urval.map(portfoljRadHtml).join('')+'</tbody></table></div>'
    :'<p class="muted">Inga '+PORTFOLJ_FILTER[portfoljFilter].toLowerCase()+' projekt.</p>';
  const html='<section class="pft" aria-label="Projektportfölj">'+filter+digHtml
    +(noter.length?'<p class="pft-legend" role="status">'+esc(noter.join(' '))+'</p>':'')
    +'<p class="pft-legend"><span>Klicka på en rad för att öppna projektet. Byggt, pågår och backlogg per område finns i projektets flikar.</span></p>'
    +tabell+'</section>';
  // Rita bara om vid ändring, och lämna tillbaka fokus till samma kontroll så att tangentbordet inte tappar platsen.
  if(el.dataset.ritad===html)return;
  const fokus=el.contains(document.activeElement)?document.activeElement:null;
  const fokusFilter=fokus?.dataset?.pftFilter,fokusLank=fokus?.closest?.('tr[data-pft-projekt]')?.dataset?.pftProjekt;
  el.innerHTML=html;el.dataset.ritad=html;
  if(fokusFilter)el.querySelector('[data-pft-filter="'+fokusFilter+'"]')?.focus();
  else if(fokusLank)el.querySelector('tr[data-pft-projekt="'+fokusLank+'"] a')?.focus();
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
