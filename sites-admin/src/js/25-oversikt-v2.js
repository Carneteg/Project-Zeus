// ---------- Översikt (slice 4) ----------
// docs/plan/KOMMANDOBRYGGAN-OVERTAGANDE-2026-10-28.md, avsnitt 2 och slice 4. Översikten börjar med det
// enda som kräver handling:
//   1. Vad väntar på dig: en rad per beslut (statuschip, kort underlag, en primär åtgärd). Projektbeslut och
//      godkännanden för uppdrag fattas på plats; idéer öppnas i Idéer, där budget och mandat sätts.
//   2. Vad händer nu: högst tre rader (pågående arbete, nästa schemalagda körning, nödstopp).
//   3. Tre siffror: Kör, Budget denna månad med stapel, Verifierad intäkt. Okänt visas aldrig som 0.
// Resten ligger hopfällt under "Mer i översikten". Inga uppdateringsknappar: vyn läses om automatiskt och
// visar "Uppdaterad HH:MM". Bara visning; inga nya skrivningar.

// En rad per beslut. Varje rad: {lage, chip, text, underlag, href, atgard}. null-källor räknas som okända.
// undefined = inte läst än, null = läsfel, annars [{project_id, projekt, n}].
let oversiktSteg,oversiktStegLast=0;
function oversiktBeslut(){
 const rader=[],okanda=[];
 const ideerKlara=typeof ideaReady!=='undefined'&&ideaReady;
 if(ideerKlara){
  for(const x of ideaRows.filter(x=>x.status==='vantar_godkannande')){
   const rek=typeof ideaRecommendation==='function'?ideaRecommendation(x):null;
   rader.push({lage:'behover-dig',chip:'Behöver dig',text:x.titel||'Idé utan titel',underlag:rek?rek.kalla+' rekommenderar: '+rek.text:'Idén väntar på ditt beslut om version, budget och mandat.',href:'#ideas',atgard:'Besluta'});
  }
  for(const x of ideaRows.filter(x=>x.status==='analys'&&typeof ideaProcess==='function'&&ideaProcess(x).lage==='blockerad')){
   const p=ideaProcess(x);
   rader.push({lage:'fastnat',chip:'Fastnat',text:x.titel||'Idé utan titel',underlag:p.orsak||p.rubrik||'Analysen är blockerad.',href:'#ideas',atgard:'Välj väg'});
  }
 }else okanda.push('idébeslut');
 if(typeof statusBlockers==='function'){
  const b=statusBlockers();
  for(const x of b.current)rader.push({lage:'fastnat',chip:'Fastnat',text:x.text,underlag:'',href:x.href,atgard:'Åtgärda'});
  if(b.unknown.length)okanda.push(...b.unknown);
 }
 // Leveranssteg som väntar på ägarens godkännande, ett per projekt (Tobias 2026-10-31: "fixa översikten").
 if(oversiktSteg===null)okanda.push('leveranssteg');
 else if(Array.isArray(oversiktSteg))for(const g of oversiktSteg)rader.push({lage:'behover-dig',chip:'Behöver dig',text:g.projekt||'Projekt',underlag:g.n+(g.n===1?' leveranssteg väntar':' leveranssteg väntar')+' på ditt godkännande. Zeus har föreslagit hur varje steg ska utföras.',href:'#ideas',atgard:'Godkänn steg',steg:g.project_id});
 if(typeof commandApprovalCount==='undefined'||commandApprovalCount===null)okanda.push('uppdragsgodkännanden');
 if(!(typeof PF!=='undefined'&&PF.loaded===true&&Array.isArray(PF.requests)))okanda.push('projektbeslut');
 return {rader,okanda};
}
function oversiktBeslutHtml(b){
 const rad=r=>'<li class="beslut-rad"><span class="statuschip '+esc(r.lage)+'">'+esc(r.chip)+'</span><div><b>'+esc(r.text)+'</b>'+(r.underlag?'<small>'+esc(r.underlag)+'</small>':'')+'</div><a class="beslut-atgard" href="'+esc(r.href)+'"'+(r.steg?' data-oversikt-steg="'+esc(r.steg)+'"':'')+'>'+esc(r.atgard)+'</a></li>';
 let html=b.rader.length?'<ul class="beslut-lista">'+b.rader.map(rad).join('')+'</ul>':'';
 if(b.okanda.length)html+='<p class="muted">Kunde inte kontrollera '+esc(b.okanda.join(', '))+'. Okänt räknas inte som att inget väntar.</p>';
 return html;
}

// Vad händer nu: tre rader, okänt som okänt.
function oversiktHanderNu(){
 const run=String(($('overviewRun')||{}).textContent||'').trim();
 const n=typeof commandActiveTasks==='number'?commandActiveTasks:null;
 const arbete=n===null?['Okänt om arbete pågår','okand']:n>0?[n+(n===1?' uppdrag körs eller väntar':' uppdrag körs eller väntar'),'pagar']:['Inget arbete pågår','klart'];
 const nastaEl=$('overviewNext'),nastaB=nastaEl?.querySelector?.('b'),nastaText=String(nastaEl?.textContent||'');
 const nasta=nastaB?nastaB.textContent+' · '+String(nastaEl.innerHTML.split('<br>')[1]||'').replace(/<[^>]*>/g,'').trim():/kunde inte/i.test(nastaText)?'Scheman kunde inte läsas; nästa körning är okänd':/Hämtar/.test(nastaText)||!nastaText?'Kontrollerar scheman…':'Ingen schemalagd körning';
 const stopp=run==='Nödstopp aktiverat'?['Nödstopp är på: ingen köragent tar uppdrag','fastnat']:!run||/kunde inte|Kontrollerar/i.test(run)?['Nödstoppets läge är okänt','okand']:['Nödstopp är av','klart'];
 return [
  {rubrik:'Pågående arbete',text:arbete[0],lage:arbete[1],href:'#tasks'},
  {rubrik:'Nästa schemalagda körning',text:nasta,lage:'',href:'#operations'},
  {rubrik:'Nödstopp',text:stopp[0],lage:stopp[1],href:'#card-workers'}
 ];
}

// Tre siffror. Värdet är text; okänt skrivs "Okänt", aldrig 0.
function oversiktSiffror(){
 const run=String(($('overviewRun')||{}).textContent||'').trim();
 const kor=run==='Köragent online'?{varde:'Ja',text:'Köragenten svarar'}:run==='Molnet startar vid behov'||run==='Molnet kör ett uppdrag'?{varde:'Ja',text:run}:run==='Nödstopp aktiverat'?{varde:'Nej',text:'Nödstoppet är på'}:run==='Köragent offline'||run==='Ingen köragent registrerad'?{varde:'Nej',text:run}:{varde:'Okänt',text:run||'Kontrollerar köragenten…'};
 const b=typeof PF==='undefined'?null:PF.budget;
 const harBudget=b&&b.cap_sek!=null&&Number.isFinite(Number(b.total_sek))&&Number.isFinite(Number(b.cap_sek))&&Number(b.cap_sek)>0;
 const budget=harBudget?{varde:thinMoney(b.total_sek),text:'av '+thinMoney(b.cap_sek),andel:Math.min(1,Number(b.total_sek)/Number(b.cap_sek))}:{varde:'Okänt',text:'Budgeten kunde inte verifieras',andel:null};
 const intakt=typeof portfoljIntakt==='undefined'||!portfoljIntakt||portfoljIntakt.fel?null:portfoljIntakt;
 const summa=intakt?Object.values(intakt.summa||{}).reduce((s,v)=>s+Number(v||0),0):null;
 const verifierad=intakt?{varde:(intakt.partiell?'minst ':'')+kr(summa),text:'Registrerade, verifierade intäkter'}:{varde:'Okänt',text:'Intäkterna har inte kunnat läsas'};
 return {kor,budget,verifierad};
}

// ---------- Översikt DOM ----------
async function loadOversiktSteg(force=false){
 if(!force&&Date.now()-oversiktStegLast<15000)return;oversiktStegLast=Date.now();
 try{
  const r=await sb.from('zeus_leveranssteg_status').select('steg_id,project_id,projekt,lage,foreslaget_lage,agarbeslutat,status').limit(500);
  if(r.error||!Array.isArray(r.data))throw Error('read');
  const per=new Map();
  for(const s of r.data){if(typeof s?.project_id!=='string'||s.agarbeslutat!==false||!s.foreslaget_lage||s.foreslaget_lage===s.lage||['klar','kvitterad'].includes(s.status))continue;
   const g=per.get(s.project_id)||{project_id:s.project_id,projekt:String(s.projekt||''),n:0};g.n++;per.set(s.project_id,g);}
  oversiktSteg=[...per.values()];
 }catch{oversiktSteg=null;}
 oversiktRita();
}
// Godkänn steg: öppna projektets godkända idé i Idéer och scrolla till leveransstegen.
document.addEventListener('click',e=>{
 const a=e.target.closest?.('[data-oversikt-steg]');if(!a||typeof ideaRows==='undefined')return;
 const ide=ideaRows.find(x=>x.project_id===a.dataset.oversiktSteg);if(!ide)return;
 ideaTab='godkand';ideaTabValdAvAnvandaren=true;ideaSelected=ide.ide_id;ideaEditing=false;
 setTimeout(()=>{renderIdeas(true);let n=0;const t=setInterval(()=>{const el=document.querySelector('[data-leveranssteg] .lev-lista');if(el||++n>40){clearInterval(t);el?.closest('[data-leveranssteg]')?.scrollIntoView({block:'start',behavior:'smooth'});}},250);},0);
});

function oversiktOrdna(){
 const vy=$('view-overview');if(!vy||vy.dataset.slice4)return;
 const nasta=vy.querySelector(':scope > .ux-nasta'),genvagar=vy.querySelector(':scope > .command-shortcuts'),hinder=$('card-blockers'),attention=$('attention');
 if(!nasta||!genvagar||!hinder||!attention)return; // byggs av 13-outreach.js och 15-statusbild.js; försök igen vid nästa omritning
 vy.dataset.slice4='1';
 const beslut=document.createElement('section');beslut.className='card oversikt-beslut';beslut.id='vantarPaDig';beslut.setAttribute('aria-labelledby','vantarPaDigRubrik');
 beslut.innerHTML='<h2 id="vantarPaDigRubrik">Vad väntar på dig</h2><div id="beslutRader" aria-live="polite"><p class="laddar">Kontrollerar vad som väntar på dig…</p></div><div class="beslut-plats"></div>';
 // Projektbeslut och godkännanden för uppdrag ritas med sina egna knappar och fattas här, i vyn.
 const plats=beslut.querySelector('.beslut-plats');
 const pf=$('pfQueue'),godk=$('card-approvals');
 if(pf){pf.classList.add('beslut-grupp');plats.append(pf);}
 if(godk){godk.classList.remove('card');godk.classList.add('beslut-grupp');plats.append(godk);}
 const nu=document.createElement('section');nu.className='card oversikt-nu';nu.setAttribute('aria-labelledby','handerNuRubrik');
 nu.innerHTML='<h2 id="handerNuRubrik">Vad händer nu</h2><ul id="handerNu" class="nu-lista"></ul>';
 const siffror=document.createElement('section');siffror.className='oversikt-siffror';siffror.id='treSiffror';siffror.setAttribute('aria-label','Tre siffror');
 const uppdaterad=document.createElement('p');uppdaterad.className='oversikt-uppdaterad muted';uppdaterad.id='oversiktUppdaterad';uppdaterad.setAttribute('role','status');uppdaterad.textContent='Hämtar…';
 const projekt=document.createElement('section');projekt.className='d2o-projekt';projekt.setAttribute('aria-labelledby','d2oProjektRubrik');
 projekt.innerHTML='<div class="d2o-rubrik"><h3 id="d2oProjektRubrik">Projekt</h3><a href="#projects">Alla projekt</a></div><div id="d2oProjekt"></div>';
 const mer=document.createElement('details');mer.className='d2p-merbox d2o-mer';mer.innerHTML='<summary>Mer i översikten</summary>';
 // Allt som inte är beslut, nuläge eller de tre siffrorna fälls ihop, också genvägskorten med egna tal.
 const flytta=[vy.querySelector('.d2o-lage'),projekt,genvagar,hinder,nasta,attention,$('executiveExceptions'),$('executivePortfolio'),$('executiveAi'),
  vy.querySelector(':scope > .command-status'),vy.querySelector(':scope > .command-heading'),vy.querySelector(':scope > .command-work-grid'),vy.querySelector(':scope > .command-detail'),
  $('overviewGates')?.closest('.card'),[...vy.querySelectorAll(':scope > details.card')].find(d=>/Nästa schemalagda körning/.test(d.querySelector('summary')?.textContent||'')),$('timeLog')].filter(Boolean);
 flytta.forEach(n=>mer.append(n));
 vy.prepend(beslut,nu,siffror,uppdaterad);
 vy.append(mer);
 oversiktRita();
}
function oversiktSiffraHtml(rubrik,s,stapel){
 const andel=stapel&&s.andel!=null?'<div class="siffra-stapel" role="img" aria-label="'+Math.round(s.andel*100)+' procent av budgeten"><span style="width:'+Math.max(2,Math.round(s.andel*100))+'%"></span></div>':'';
 return '<article><h3>'+esc(rubrik)+'</h3><strong>'+esc(s.varde)+'</strong>'+andel+'<p>'+esc(s.text)+'</p></article>';
}
function oversiktRita(){
 const host=$('beslutRader');if(!host)return;
 const b=oversiktBeslut();
 const plats=document.querySelector('#vantarPaDig .beslut-plats');
 const harPlats=!!plats&&[...plats.querySelectorAll('[data-reqok],[data-approve]')].length>0;
 const html=oversiktBeslutHtml(b)||(harPlats?'':'<p class="tomt">Inga beslut väntar just nu. Zeus säger till här när något behöver dig.</p>');
 if(host.dataset.ritad!==html){host.innerHTML=html;host.dataset.ritad=html;}
 // Tomma grupper (inga projektbeslut, inga godkännanden) tar ingen plats.
 for(const g of document.querySelectorAll('#vantarPaDig .beslut-grupp'))g.hidden=!g.querySelector('[data-reqok],[data-approve]');
 const nu=$('handerNu');
 if(nu){const h=oversiktHanderNu().map(r=>'<li><span class="nu-rubrik">'+esc(r.rubrik)+'</span><a href="'+esc(r.href)+'">'+(r.lage?'<span class="statuschip '+esc(r.lage)+'">'+esc(r.text)+'</span>':esc(r.text))+'</a></li>').join('');if(nu.dataset.ritad!==h){nu.innerHTML=h;nu.dataset.ritad=h;}}
 const sf=$('treSiffror');
 if(sf){const s=oversiktSiffror();const h=oversiktSiffraHtml('Kör',s.kor)+oversiktSiffraHtml('Budget denna månad',s.budget,true)+oversiktSiffraHtml('Verifierad intäkt',s.verifierad);if(sf.dataset.ritad!==h){sf.innerHTML=h;sf.dataset.ritad=h;}}
 d2OversiktRita();
}
function oversiktUppdaterad(){const el=$('oversiktUppdaterad');if(el)el.textContent='Uppdaterad '+new Date().toLocaleTimeString('sv-SE',{hour:'2-digit',minute:'2-digit'});}
// Projektlistan under "Mer i översikten" (design v2).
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
// Verifierad intäkt läses för de aktiva projekten (samma läsning som portföljtabellen, 24d).
function oversiktLasIntakt(){if(typeof portfoljLasIntakt==='function'&&typeof PF==='object'&&PF.loaded)portfoljLasIntakt(PF.projects.filter(p=>p.status!=='dödad').map(p=>p.id));}
const _oversiktLaddaPortfolj=loadPortfolio;
loadPortfolio=async function(){const r=await _oversiktLaddaPortfolj.apply(this,arguments);oversiktOrdna();oversiktLasIntakt();oversiktRita();return r;};
const _oversiktRenderThin=renderThin;
renderThin=function(){const r=_oversiktRenderThin.apply(this,arguments);oversiktOrdna();oversiktRita();return r;};
const _oversiktUpdate=updateCommandOverview;
updateCommandOverview=function(){const r=_oversiktUpdate.apply(this,arguments);oversiktRita();return r;};
const _oversiktRenderQueue=renderQueue;
renderQueue=function(){const r=_oversiktRenderQueue.apply(this,arguments);oversiktRita();return r;};
const _oversiktLoadApprovals=loadApprovals;
loadApprovals=async function(){const r=await _oversiktLoadApprovals.apply(this,arguments);oversiktRita();return r;};
const _oversiktRefreshAll=refreshAll;
refreshAll=async function(){const r=await _oversiktRefreshAll.apply(this,arguments);oversiktUppdaterad();oversiktRita();loadOversiktSteg();return r;};
oversiktOrdna();
// ---------- End översikt ----------
