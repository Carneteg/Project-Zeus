// ---------- Översikt (design v2) ----------
// Tobias 2026-10-22: Översikten i samma stil som projektsidan. Ordningen blir: det som kräver åtgärd,
// dina nästa åtgärder, tre nyckeltal, projekten som rader (som körningarna på projektsidan), dina
// beslut och arbetsläget. Systemrutan, statusvärdena, beställningen, schemat och tidsloggen ligger
// hopfällda under "Mer i översikten". Bara visning: inga nya läsningar och inga skrivningar.
function d2OversiktProjektHtml(){
 if(typeof PF!=='object'||!PF.loaded)return pfFel?'<p class="d2p-tom">Projekten kunde inte hämtas: '+esc(pfFel)+'.</p>':'<p class="d2p-tom">Hämtar projekten…</p>';
 const rader=PF.projects.filter(p=>p.status==='aktiv'||p.status==='pausad').sort((a,b)=>String(b.created_at||'').localeCompare(String(a.created_at||'')));
 if(!rader.length)return '<p class="d2p-tom">Inga aktiva projekt.</p>';
 return '<ul class="d2p-korningar d2o-projektlista">'+rader.map(p=>{
  const r=typeof forloppRad==='function'?forloppRad(p.id):undefined,[lage,klass]=d2Byggsteg(r),namn=typeof projektNamn==='function'?projektNamn(p.id):(p.name||'Projekt');
  const chip={blockerad:'fel',klar:'klar',pagar:'pagar'}[klass]||'';
  return '<li><a class="d2o-rad" href="#projekt/'+esc(p.id)+'"><span class="d2p-logo" aria-hidden="true">'+esc((namn.trim()[0]||'P').toUpperCase())+'</span><div><b>'+esc(namn)+'</b><small>'+esc(d2Lagetext(p,r))+'</small></div><span class="d2p-chip '+chip+'">'+esc(p.status==='pausad'?'Pausat':lage)+'</span></a></li>';
 }).join('')+'</ul>';
}
function d2OversiktRita(){const el=$('d2oProjekt');if(!el)return;const html=d2OversiktProjektHtml();if(el.dataset.ritad!==html){el.innerHTML=html;el.dataset.ritad=html;}}
function d2OversiktOrdna(){
 const vy=$('view-overview');if(!vy||vy.dataset.d2Ordnad)return;
 const nasta=vy.querySelector(':scope > .ux-nasta'),genvagar=vy.querySelector(':scope > .command-shortcuts'),hinder=$('card-blockers');
 if(!nasta||!genvagar||!hinder)return; // byggs av 13-outreach.js och 15-statusbild.js; försök igen vid nästa omritning
 vy.dataset.d2Ordnad='1';
 const projekt=document.createElement('section');projekt.className='d2o-projekt';projekt.setAttribute('aria-labelledby','d2oProjektRubrik');
 projekt.innerHTML='<div class="d2o-rubrik"><h3 id="d2oProjektRubrik">Projekt</h3><a href="#projects">Alla projekt</a></div><div id="d2oProjekt"></div>';
 nasta.before(hinder);genvagar.after(projekt);
 const mer=document.createElement('details');mer.className='d2p-merbox d2o-mer';mer.innerHTML='<summary>Mer i översikten</summary>';
 const flytta=[vy.querySelector(':scope > .command-status'),vy.querySelector(':scope > .command-detail'),$('overviewGates')?.closest('.card'),
  [...vy.querySelectorAll(':scope > details.card')].find(d=>/Nästa schemalagda körning/.test(d.querySelector('summary')?.textContent||'')),$('timeLog')].filter(Boolean);
 vy.append(mer);flytta.forEach(n=>mer.append(n));
 d2OversiktRita();
}
const _d2oLaddaPortfolj=loadPortfolio;
loadPortfolio=async function(){const r=await _d2oLaddaPortfolj.apply(this,arguments);d2OversiktOrdna();d2OversiktRita();return r;};
const _d2oRenderThin=renderThin;
renderThin=function(){const r=_d2oRenderThin.apply(this,arguments);d2OversiktOrdna();d2OversiktRita();return r;};
d2OversiktOrdna();
// ---------- End översikt ----------
