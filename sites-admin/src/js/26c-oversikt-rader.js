// ---------- Översiktens lägesrader ----------
// Tobias 2026-10-27 (placeringsförslaget, steg 4): Översikten får två klickbara rader överst,
// "Zeus: N pågår · N väntar på dig" och "Projekt: N aktiva · N väntar på dig". Raderna leder till
// Zeus bygglogg och portföljen. Talen räknas med samma regler som vyerna de leder till (26b, 24c) och
// läses ur data som redan finns. Ett okänt underlag visas som "okänt" eller "minst N", aldrig som 0.

// Zeus-raden: pågår, väntar på dig och blockerat, med okändhet per källa (byggloggOkanda).
function oversiktZeusTal(n,okanda){
  const tal=k=>byggloggTal(n[k],okanda.has(k));
  const delar=[tal('pagar')+' pågår',tal('dig')+' väntar på dig'];
  if(n.blockerat>0||okanda.has('blockerat'))delar.push(tal('blockerat')+' blockerat');
  return delar.join(' · ');
}
// Projektraden: aktiva projekt och det som väntar på ägaren. forloppOkant gör väntar-talet till "minst N".
function oversiktProjektTal(projects,vantar,forloppOkant){
  const aktiva=(projects||[]).filter(p=>p.status==='aktiv').length;
  return aktiva+' '+(aktiva===1?'aktivt':'aktiva')+' · '+byggloggTal(vantar,forloppOkant)+' väntar på dig';
}

// ---------- Översiktens lägesrader DOM ----------
const oversiktRaderStil=document.createElement('style');
oversiktRaderStil.textContent=`
.d2o-lage{display:grid;gap:8px;margin:0 0 14px}
.d2o-lage a{display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline;justify-content:space-between;border:1px solid var(--border);border-radius:10px;padding:10px 14px;background:var(--secondary);color:var(--text);text-decoration:none}
.d2o-lage a:hover{border-color:var(--primary)}
.d2o-lage a:focus-visible{outline:2px solid var(--primary);outline-offset:2px}
.d2o-lage b{font-weight:600}.d2o-lage span{font-variant-numeric:tabular-nums}
.d2o-lage .dig{color:var(--warn);font-weight:600}
.d2o-lage small{color:var(--muted);font-size:12px}
`;
document.head.append(oversiktRaderStil);

function oversiktZeusRadHtml(){
  if(typeof byggloggData!=='function')return '';
  const {al,karnaFel,felkoFel,felko,karna}=byggloggData();
  if(!al)return '<a href="#zeus" data-oversikt-rad="zeus"><b>Zeus</b><small>Hämtar arbetsläget…</small></a>';
  const rader=!al.error?al.rows||[]:[];
  const senast=rader.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
  const arbetslageGammalt=!al.error&&(!rader.length||!senast||(Date.now()-new Date(senast).getTime())/36e5>3);
  const n=byggloggRakna(byggloggPoster(rader,karna,felko));
  const okanda=byggloggOkanda(!!al.error||arbetslageGammalt,karnaFel,felkoFel);
  const dig=n.dig>0||okanda.has('dig');
  const länktext=!arbetslageGammalt?'Zeus bygglogg →':!rader.length?'Arbetsläget har inga rader; synktiden är okänd →':!senast?'Synktiden är okänd →':'Synken är äldre än tre timmar →';
  return '<a href="#zeus" data-oversikt-rad="zeus"><b>Zeus</b><span'+(dig?' class="dig"':'')+'>'+esc(oversiktZeusTal(n,okanda))+'</span><small>'+länktext+'</small></a>';
}
function oversiktProjektRadHtml(){
  if(typeof PF!=='object'||!PF.loaded||pfFel)
    return '<a href="#projects" data-oversikt-rad="projekt"><b>Projekt</b><small>'+(pfFel?'Projekten kunde inte hämtas; läget är okänt.':'Hämtar projekten…')+'</small></a>';
  const forloppOkant=!thinData?.zeus_projekt_forlopp||!!thinData.zeus_projekt_forlopp.error;
  const vantar=PF.projects.filter(p=>p.status!=='dödad').reduce((s,p)=>s+(typeof projektVantarPaDig==='function'?projektVantarPaDig(p,typeof forloppRad==='function'?forloppRad(p.id):undefined).length:0),0);
  const dig=vantar>0||forloppOkant;
  return '<a href="#projects" data-oversikt-rad="projekt"><b>Projekt</b><span'+(dig?' class="dig"':'')+'>'+esc(oversiktProjektTal(PF.projects,vantar,forloppOkant))+'</span><small>Projektportfölj →</small></a>';
}
function oversiktRaderRita(){
  const vy=$('view-overview');if(!vy)return;
  let box=vy.querySelector('.d2o-lage');
  if(!box){
    box=document.createElement('nav');box.className='d2o-lage';box.setAttribute('aria-label','Läget i korthet');
    // Slice 4: raderna ligger under "Mer i översikten"; före ordningen hamnar de överst och flyttas sedan dit.
    const mer=vy.querySelector(':scope > details.d2o-mer');
    if(mer)mer.querySelector(':scope > summary').after(box);else vy.prepend(box);
  }
  const html=oversiktZeusRadHtml()+oversiktProjektRadHtml();
  if(box.dataset.ritad!==html){box.innerHTML=html;box.dataset.ritad=html;}
}
const _oversiktRaderLaddaPortfolj=loadPortfolio;
loadPortfolio=async function(){const r=await _oversiktRaderLaddaPortfolj.apply(this,arguments);oversiktRaderRita();return r;};
const _oversiktRaderRenderThin=renderThin;
renderThin=function(){const r=_oversiktRaderRenderThin.apply(this,arguments);oversiktRaderRita();return r;};
oversiktRaderRita();
// ---------- End översiktens lägesrader ----------
