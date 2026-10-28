// ---------- Zeus bygglogg ----------
// Tobias 2026-10-27: en vy för Zeus där det syns vad som är byggt, vad som pågår, vad som väntar på
// honom och vad som ligger i backloggen. Ersätter "Zeus utveckling", "Utveckling" och "AI-arbete" som
// egna menyval. Läser bara: arbetsläget (147), Zeus byggkedja och felkön. Backloggen är stegen i
// docs/arbetslage.json i den ordning de står där. Läsfel visas som okänt, aldrig som tomt.
const BYGGLOGG_KOLUMNER={byggt:'Byggt',pagar:'Pågår',dig:'Väntar på dig',backlogg:'Backlogg',blockerat:'Blockerat'};
const BYGGLOGG_VISA=6;
const BYGGLOGG_LEVERERAT_DAGAR=7;
const BYGGLOGG_LEVERERAT_VISA=12;

function byggloggKolumnArbetslage(row){
  const lage=String(row?.lage||'');
  if(lage==='klar')return 'byggt';
  if(lage==='stoppad'||row?.ansvarig==='tobias')return 'dig';
  if(lage==='ej_paborjad')return 'backlogg';
  return 'pagar';
}
function byggloggKolumnKarna(lage){
  return {byggt:'byggt',pagar:'pagar',nasta:'backlogg',blockerat:'blockerat'}[lage]||'backlogg';
}
function byggloggPoster(arbetslage,karna,felko){
  const ut=[];
  for(const r of arbetslage||[])ut.push({kalla:'arbetslage',kolumn:byggloggKolumnArbetslage(r),sak:r.sak,omrade:r.omrade||'Övrigt',ansvarig:r.ansvarig,vantar_pa:r.vantar_pa,nasta:r.nasta,pr:r.pr,pr_lage:r.pr_lage,lank:r.lank,ci:r.ci,ordning:Number(r.ordning)||0,datum:r.andrad_at||r.synkad_at||null,levererad:r.andrad_at||null});
  for(const p of karna||[])ut.push({kalla:'karna',kolumn:byggloggKolumnKarna(p.lage),sak:p.titel,omrade:'Byggkedjan',ansvarig:null,utforare:p.ansvarig,vantar_pa:null,nasta:null,ordning:0,datum:p.datum||null,levererad:p.datum||null});
  for(const f of felko||[])ut.push({kalla:'felko',kolumn:'blockerat',sak:f.mal||'Uppdrag i felkön',omrade:'Drift',ansvarig:null,vantar_pa:f.felko_orsak||null,nasta:null,ordning:0,datum:f.felko_at||null});
  return ut;
}
function byggloggRakna(poster){
  const n={byggt:0,pagar:0,dig:0,backlogg:0,blockerat:0};
  for(const p of poster)n[p.kolumn]++;
  return n;
}
function byggloggOmraden(poster){
  return [...new Set(poster.map(p=>p.omrade).filter(Boolean))].sort((a,b)=>a.localeCompare(b,'sv'));
}
// Kolumner vars tal inte är verifierade: arbetsläget, byggkedjan eller felkön
// saknas eller gav läsfel. De visas som okända, aldrig som en verifierad nolla.
function byggloggOkanda(arbetslageOkant,karnaOkand,felkoOkand){
  const ut=new Set();
  if(arbetslageOkant)for(const k of ['byggt','pagar','dig','backlogg'])ut.add(k);
  if(karnaOkand)for(const k of ['byggt','pagar','backlogg','blockerat'])ut.add(k);
  if(felkoOkand)ut.add('blockerat');
  return ut;
}
function byggloggTal(n,okand){
  if(!okand)return String(n);
  return n?'minst '+n:'okänt';
}
function byggloggSortera(kolumn,poster){
  const lista=poster.filter(p=>p.kolumn===kolumn);
  if(kolumn==='byggt'||kolumn==='blockerat')return lista.sort((a,b)=>String(b.datum||'').localeCompare(String(a.datum||'')));
  return lista.sort((a,b)=>a.ordning-b.ordning);
}
// Levererat senaste dagarna (mockupens vy A): byggda poster med en verklig leveranstid inom fönstret,
// senaste först. Synktiden (synkad_at) förnyas varje timme och är ingen leveranstid; en klar rad utan
// andrad_at räknas därför bland posterna utan datum, inte som levererad nyss.
function byggloggLevererat(poster,nu,dagar){
  const grans=nu-dagar*864e5,inom=[];let utanDatum=0;
  for(const p of poster){
    if(p.kolumn!=='byggt')continue;
    const t=p.levererad?new Date(p.levererad).getTime():NaN;
    if(Number.isNaN(t)){utanDatum++;continue;}
    if(t>=grans&&t<=nu+36e5)inom.push(p);
  }
  inom.sort((a,b)=>new Date(b.levererad).getTime()-new Date(a.levererad).getTime());
  return {inom,utanDatum};
}

// ---------- Bygglogg DOM ----------
let byggloggOmrade='alla';
const byggloggStil=document.createElement('style');
byggloggStil.textContent=`
.bl-logg>p.muted{margin:0}
.bl-dig{border:1px solid color-mix(in srgb,var(--warn) 45%,transparent);background:color-mix(in srgb,var(--warn) 12%,transparent);border-radius:10px;padding:10px 14px;margin:14px 0}
.bl-dig h3{margin:0 0 6px;font-size:15px;color:var(--warn)}.bl-dig ul{margin:0;padding-left:18px;display:grid;gap:4px}
.bl-dig .bl-tomt{margin:0;color:var(--muted)}
.bl-tal{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:10px;margin:0 0 14px}
.bl-tal div{border:1px solid var(--border);border-top:3px solid var(--bl-c,var(--border));border-radius:10px;padding:10px 12px;background:var(--secondary)}
.bl-tal small{display:block;color:var(--muted)}.bl-tal b{font-size:24px;font-variant-numeric:tabular-nums}
.bl-c-byggt{--bl-c:var(--ok)}.bl-c-pagar{--bl-c:var(--primary)}.bl-c-dig{--bl-c:var(--warn)}.bl-c-backlogg{--bl-c:var(--muted)}.bl-c-blockerat{--bl-c:var(--bad)}
.bl-filter{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 12px}
.bl-filter button{border-radius:999px;padding:4px 12px;font-size:13px}
#app #zeusDevelopment .bl-filter button[aria-pressed="true"]{background:color-mix(in srgb,var(--primary) 22%,transparent)!important;color:var(--text)!important;border-color:var(--primary)!important;font-weight:600}
.bl-banor{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:12px}
.bl-bana{background:color-mix(in srgb,var(--border) 35%,transparent);border-radius:10px;padding:10px;display:grid;gap:8px;align-content:start;min-width:0}
.bl-bana h3{margin:0;font-size:13px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted);display:flex;justify-content:space-between}
.bl-kort{background:var(--secondary);border:1px solid var(--border);border-radius:8px;padding:9px 11px;display:grid;gap:4px;min-width:0}
.bl-kort b{font-weight:600;overflow-wrap:anywhere}.bl-meta{display:flex;flex-wrap:wrap;gap:4px 10px;font-size:12px;color:var(--muted)}
.bl-meta .bl-du{color:var(--warn);font-weight:600}.bl-rad{font-size:13px}.bl-rad span{color:var(--muted)}
.bl-prio{font-variant-numeric:tabular-nums;color:var(--muted);margin-right:6px}
.bl-ci-gron{color:var(--ok)}.bl-ci-rod{color:var(--bad)}.bl-ci-kor{color:var(--primary)}
.bl-mer summary{cursor:pointer;color:var(--primary);font-size:13px}.bl-mer[open] summary{margin-bottom:8px}.bl-mer>div{display:grid;gap:8px}
.bl-blockerat{margin-top:12px;border-left:3px solid var(--bad);padding:4px 0 4px 12px}
.bl-blockerat h3{margin:0 0 8px;font-size:15px}
.bl-tom{color:var(--muted);font-size:13px;margin:0}
.bl-levererat{margin-top:14px;display:grid;gap:8px}.bl-levererat h3{margin:0;font-size:15px}
.bl-tidslinje{list-style:none;margin:0 0 0 6px;padding:0;border-left:2px solid var(--border)}
.bl-tidslinje li{position:relative;padding:3px 0 7px 16px;display:flex;flex-wrap:wrap;gap:2px 10px;font-size:14px}
.bl-tidslinje li::before{content:"";position:absolute;left:-6px;top:9px;width:10px;height:10px;border-radius:50%;background:var(--secondary);border:2px solid var(--ok)}
.bl-tidslinje time{color:var(--muted);font-size:13px;font-variant-numeric:tabular-nums;min-width:9ch}
.bl-tidslinje span{overflow-wrap:anywhere}
@media(max-width:900px){.bl-banor{grid-template-columns:minmax(0,1fr)}.bl-tal{grid-template-columns:repeat(3,minmax(0,1fr))}}
@media(max-width:520px){.bl-tal{grid-template-columns:repeat(2,minmax(0,1fr))}}
`;
document.head.append(byggloggStil);

function byggloggKort(p,prio){
  const ansvarig=p.ansvarig?'<span'+(p.ansvarig==='tobias'?' class="bl-du"':'')+'>'+esc(ARBETSLAGE_ANSVARIG[p.ansvarig]||p.ansvarig)+'</span>':p.utforare?'<span>'+esc(p.utforare)+'</span>':'';
  const pr=p.pr&&/^https:\/\/github\.com\//.test(p.lank||'')?'<a href="'+esc(p.lank)+'" target="_blank" rel="noopener noreferrer">#'+esc(p.pr)+(p.pr_lage?' · '+esc(ARBETSLAGE_PR[p.pr_lage]||p.pr_lage):'')+'</a>':'';
  const ci=p.ci?'<span class="bl-ci-'+esc(p.ci)+'">'+esc(ARBETSLAGE_CI[p.ci]||p.ci)+'</span>':'';
  const datum=p.kolumn==='byggt'&&p.datum?'<span>'+esc(utvDatum(p.datum))+'</span>':'';
  const rad=(etikett,v)=>v?'<div class="bl-rad"><span>'+esc(etikett)+':</span> '+esc(v)+'</div>':'';
  return '<article class="bl-kort"><b>'+(prio?'<span class="bl-prio">'+prio+'</span>':'')+esc(p.sak)+'</b><div class="bl-meta">'+[esc(p.omrade),ansvarig,pr,ci,datum].filter(Boolean).join(' · ')+'</div>'+rad('Väntar på',p.vantar_pa)+rad(p.kolumn==='byggt'?'Utfall':'Nästa',p.nasta)+'</article>';
}
function byggloggBana(kolumn,poster,tomText,okand){
  const lista=byggloggSortera(kolumn,poster),prio=kolumn==='backlogg';
  const kort=(p,i)=>byggloggKort(p,prio?i+1:0);
  const forsta=lista.slice(0,BYGGLOGG_VISA).map(kort).join(''),resten=lista.slice(BYGGLOGG_VISA);
  return '<section class="bl-bana" aria-label="'+esc(BYGGLOGG_KOLUMNER[kolumn])+'"><h3><span>'+esc(BYGGLOGG_KOLUMNER[kolumn])+'</span><span>'+esc(byggloggTal(lista.length,okand))+'</span></h3>'+
    (lista.length?forsta+(resten.length?'<details class="bl-mer"><summary>Visa alla '+lista.length+'</summary><div>'+resten.map((p,i)=>kort(p,i+BYGGLOGG_VISA)).join('')+'</div></details>':''):'<p class="bl-tom">'+esc(okand?'Okänt: underlaget kunde inte läsas.':tomText)+'</p>')+'</section>';
}
function byggloggData(){
  const al=typeof thinData==='object'&&thinData?thinData.zeus_arbetslage:null;
  const karnaFel=['zeus_bestallning_status','zeus_bygguppdrag'].some(k=>!thinData?.[k]||thinData[k].error);
  const felkoFel=!thinData?.zeus_felko||!!thinData.zeus_felko.error;
  const felko=felkoFel?[]:(thinData.zeus_felko.rows||[]).filter(r=>r.arbetsyta==='zeus');
  return {al,karnaFel,felkoFel,felko,karna:typeof utvCorePosts==='function'?utvCorePosts():[]};
}
function renderBygglogg(){
  const host=$('zeusDevelopment');if(!host)return;
  const {al,karnaFel,felkoFel,felko,karna}=byggloggData();
  const rader=al&&!al.error?al.rows||[]:[];
  const alla=byggloggPoster(rader,karna,felko);
  const omraden=byggloggOmraden(alla);
  if(byggloggOmrade!=='alla'&&!omraden.includes(byggloggOmrade))byggloggOmrade='alla';
  const poster=byggloggOmrade==='alla'?alla:alla.filter(p=>p.omrade===byggloggOmrade);
  const n=byggloggRakna(poster);
  const notiser=[];
  if(!al)notiser.push('Hämtar arbetsläget…');
  else if(al.error)notiser.push('Arbetsläget kunde inte hämtas, så pågående arbete och backlogg är okända, inte tomma.');
  else if(!rader.length)notiser.push('Synkjobbet har inte skrivit något arbetsläge än. Pågående PR:er och backloggen syns när synken körs.');
  else{
    const senast=rader.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
    const alder=senast?(Date.now()-new Date(senast).getTime())/36e5:Infinity;
    notiser.push('Synkat '+blockerDate(senast)+'.'+(alder>3?' Synken är äldre än tre timmar; läget kan ha ändrats.':''));
  }
  if(karnaFel)notiser.push('Zeus byggkedja kunde inte läsas och är okänd, inte tom.');
  if(felkoFel)notiser.push('Felkön kunde inte läsas och är okänd, inte tom.');
  const okanda=byggloggOkanda(!al||!!al.error,karnaFel,felkoFel);
  const dig=byggloggSortera('dig',poster);
  const blockerat=byggloggSortera('blockerat',poster);
  const lev=byggloggLevererat(poster,Date.now(),BYGGLOGG_LEVERERAT_DAGAR);
  const levOkand=okanda.has('byggt');
  const levPost=p=>'<li><time datetime="'+esc(p.levererad)+'">'+esc(utvDatum(p.levererad))+'</time><span>'+(p.pr&&/^https:\/\/github\.com\//.test(p.lank||'')?'<a href="'+esc(p.lank)+'" target="_blank" rel="noopener noreferrer">#'+esc(p.pr)+'</a> ':'')+esc(p.sak)+'</span></li>';
  const levererat='<section class="bl-levererat" aria-label="Levererat senaste '+BYGGLOGG_LEVERERAT_DAGAR+' dagarna"><h3>Levererat senaste '+BYGGLOGG_LEVERERAT_DAGAR+' dagarna · '+esc(byggloggTal(lev.inom.length,levOkand))+'</h3>'+
    (lev.inom.length?'<ol class="bl-tidslinje">'+lev.inom.slice(0,BYGGLOGG_LEVERERAT_VISA).map(levPost).join('')+'</ol>'+(lev.inom.length>BYGGLOGG_LEVERERAT_VISA?'<details class="bl-mer"><summary>Visa alla '+lev.inom.length+'</summary><ol class="bl-tidslinje">'+lev.inom.slice(BYGGLOGG_LEVERERAT_VISA).map(levPost).join('')+'</ol></details>':'')
      :'<p class="bl-tom">'+(levOkand?'Okänt: underlaget för det byggda kunde inte läsas.':'Inget levererat de senaste '+BYGGLOGG_LEVERERAT_DAGAR+' dagarna.')+'</p>')+
    (lev.utanDatum?'<p class="bl-tom">'+lev.utanDatum+' byggda poster saknar datum och visas inte i tidslinjen.</p>':'')+'</section>';
  host.innerHTML='<section class="card bl-logg"><p class="muted" aria-live="polite">'+esc(notiser.join(' '))+'</p>'+
    '<div class="bl-dig"><h3>Väntar på dig · '+esc(byggloggTal(dig.length,okanda.has('dig')))+'</h3>'+(dig.length?'<ul>'+dig.map(p=>'<li><b>'+esc(p.sak)+'</b>'+(p.vantar_pa||p.nasta?' – '+esc(p.vantar_pa||p.nasta):'')+'</li>').join('')+'</ul>':'<p class="bl-tomt">'+(okanda.has('dig')?'Okänt: arbetsläget kunde inte läsas.':'Inget väntar på dig just nu.')+'</p>')+'</div>'+
    '<div class="bl-tal">'+Object.keys(BYGGLOGG_KOLUMNER).map(k=>'<div class="bl-c-'+k+'"><small>'+esc(BYGGLOGG_KOLUMNER[k])+'</small><b>'+esc(byggloggTal(n[k],okanda.has(k)))+'</b></div>').join('')+'</div>'+
    (omraden.length>1?'<div class="bl-filter" role="group" aria-label="Filtrera på område">'+['alla',...omraden].map(o=>'<button type="button" data-bl-omrade="'+esc(o)+'" aria-pressed="'+(o===byggloggOmrade)+'">'+esc(o==='alla'?'Alla':o)+'</button>').join('')+'</div>':'')+
    '<div class="bl-banor">'+byggloggBana('byggt',poster,'Inget mergat eller levererat den senaste veckan.',okanda.has('byggt'))+byggloggBana('pagar',poster,'Inget pågår just nu.',okanda.has('pagar'))+byggloggBana('backlogg',poster,'Backloggen är tom. Lägg till steg i docs/arbetslage.json.',okanda.has('backlogg'))+'</div>'+
    levererat+
    (blockerat.length?'<div class="bl-blockerat"><h3>Blockerat · '+esc(byggloggTal(blockerat.length,okanda.has('blockerat')))+'</h3><div class="bl-banor">'+blockerat.slice(0,BYGGLOGG_VISA).map(p=>byggloggKort(p,0)).join('')+'</div></div>':'')+
    '</section>';
}
document.addEventListener('click',e=>{
  const b=e.target?.closest?.('[data-bl-omrade]');if(!b)return;
  byggloggOmrade=b.dataset.blOmrade;renderBygglogg();
});
// En färsk direktlänk (bokmärke, extern länk) till #ai-work öppnar AI-kortet.
// Vid en hashändring i samma dokument öppnar showView det redan.
function byggloggOppnaAlias(){
  if(location.hash!=='#ai-work')return;
  const mal=$('ai-work'),kort=mal?.closest?.('details');
  if(kort)kort.open=true;
  mal?.scrollIntoView?.({block:'start'});
}
window.addEventListener('hashchange',byggloggOppnaAlias);
// Arbetsläget och byggkedjan kommer med den tunna läsningen; rita om när den är klar.
const byggloggLoadThin=loadThin;
loadThin=async function(){const result=await byggloggLoadThin.apply(this,arguments);renderBygglogg();return result;};
// "Utveckling" och "AI-arbete" är inte längre egna menyval. Gamla länkar landar i bygglogg.
delete VIEW_LABELS.utveckling;delete VIEW_DESCRIPTIONS.utveckling;
for(const v of ['utveckling','ai-work']){const i=ZEUS_VYER.indexOf(v);if(i>=0)ZEUS_VYER.splice(i,1);}
if(oppnaFlikar.some(v=>!ZEUS_VYER.includes(v))){oppnaFlikar=oppnaFlikar.filter(v=>ZEUS_VYER.includes(v));if(!oppnaFlikar.length)oppnaFlikar=['overview'];flikSpara(FLIK_NYCKEL,oppnaFlikar);}
byggloggOppnaAlias();
// ---------- End Zeus bygglogg ----------
