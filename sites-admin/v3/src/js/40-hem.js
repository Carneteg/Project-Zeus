// ---------- v3: Hem ----------
const HEM_PAGAR_SCHEMA=@contract("views/zeus_pagar_nu.row.schema.json");
const HEM_AGENTNAMN={claude_code:'Claude',codex:'Codex',kimi:'Kimi',zeus_byggare:'Zeus',research:'Research',drift:'Drift'};
// Cockpit A: Hem visar tre skilda tal i stället för "Projekt i drift" (som räknade projektceller): antalet
// projekt (utan arkiverade), produkter i produktion (bygget klart och publicerat, zeus_projekt_drift) och jobb
// som körs med färsk livssignal. Ett tal som inte kan läsas visas som okänt, aldrig som 0.
let hemVisaArkiv=false;
const HEM_LASTID_MS=6000;
function hemTal(nyckel,etikett,varde,under,farg){
 return varde===null?'<div class="mat"><div class="etikett">'+esc(etikett)+'</div><div class="varde '+esc(farg)+'">okänt</div><div class="und">'+esc(under)+'</div></div>'
  :mcMat({nyckel,etikett,varde,fmt:'int',under,farg});
}
function hemBlock(rubrik,innehall){
 return '<section class="kort"><h2>'+esc(rubrik)+'</h2>'+innehall+'</section>';
}
function hemBestallningslista(kalla,urval,tomText){
 if(kalla.fel)return '<p>Beställningarna kunde inte läsas.</p>';
 const poster=kalla.data.filter(urval);
 if(!poster.length)return '<p>'+esc(tomText)+'</p>';
 return '<ul class="utv-lista">'+poster.map(r=>'<li><b>'+esc(r.titel||'Beställning')+'</b><span class="dampad">'+esc(UTV_BEST_STATUS[r.status]||'Okänd status')+'</span></li>').join('')+'</ul>';
}
function hemPagarLista(kalla,jobb,celler,korningar){
 const rader=(kalla.data||[]).map(r=>{
  const rubrik=esc(r.rubrik);
  const last=Date.parse(r.kalla_at);
  const metadata=[HEM_AGENTNAMN[r.agent],Number.isFinite(last)?'Avläst '+tid(r.kalla_at):null].filter(Boolean).join(' · ');
  const lank=r.typ==='pr'?'<a href="https://github.com/Carneteg/Project-Zeus/pull/'+r.nummer+'">'+rubrik+'</a>':rubrik;
  return '<li><b>'+lank+'</b>'+(metadata?'<span class="dampad">'+esc(metadata)+'</span>':'')+'</li>';
 });
 const namn=new Map(celler.filter(c=>c.niva==='projekt').map(c=>[c.project_id,String(c.namn).split(':')[0]]));
 const initiativ=new Map();
 function laggTill(projekt,slag){
  if(!initiativ.has(projekt))initiativ.set(projekt,{jobb:0,moln:0});
  initiativ.get(projekt)[slag]++;
 }
 const moln=ckPagaende(korningar,jobb).filter(r=>r.kalla==='moln');
 for(const korning of moln)laggTill(korning.project_id,'moln');
 const molnJobb=new Set(moln.map(r=>r.task_id).filter(Boolean));
 if(jobbAntal(jobb)!==null){
  for(const t of jobb.uppdrag.filter(t=>jobb.farska.has(t.id)&&!molnJobb.has(t.id))){
   laggTill(t.board_project_id||t.projekt_id||null,'jobb');
  }
 }
 for(const [projekt,antal] of initiativ){
  const rubrik=projekt?(namn.get(projekt)||'Projekt med okänt namn'):'Utan projektkoppling';
  const status=[antal.moln&&antal.moln+' i molnet',antal.jobb&&antal.jobb+' jobb med färsk signal'].filter(Boolean).join(' · ');
  rader.push('<li><b>'+esc(rubrik)+'</b><span class="dampad">'+esc(status)+'</span></li>');
 }
 const fel=[kalla.fel&&'Agenternas arbete och driftkön kunde inte läsas.',
  jobbAntal(jobb)===null&&'Pågående jobb kunde inte verifieras.',
  korningar===null&&'Molnkörningarna kunde inte läsas.'].filter(Boolean).join(' ');
 return (fel?'<p>'+esc(fel)+'</p>':'')+(rader.length?'<ul class="utv-lista">'+rader.join('')+'</ul>':fel?'':'<p>Inget pågående arbete rapporterat.</p>');
}
function hemUnderHuven(innehall){
 return '<details class="kort"'+(hemVisaArkiv||hemBestallOsaker||hemTidOsaker?' open':'')+'><summary>Under huven</summary>'+innehall+'</details>';
}
async function vyHem(){
 const vy=$('vy'),nr=sekvNy('hem');
 let timer;
 const tidsfel=new Error('Källan svarade inte i tid');
 const tidsgrans=new Promise((_,reject)=>{timer=setTimeout(()=>reject(tidsfel),HEM_LASTID_MS);});
 const lasInomTid=p=>Promise.race([tidsgrans,p]);
 const valfri=p=>lasInomTid(p).catch(()=>null);
 const lasa=fn=>las(()=>lasInomTid(fn()));
 const lev=lasHemLeverans(lasa);
 const nu=Date.now();
 const senaste=new Date(nu-7*24*60*60*1000).toISOString();
 const levererade=lasa(()=>lasVy('zeus_bestallning_status',UTV_V3.bestallning,q=>q.eq('status','levererad').gte('updated_at',senaste).order('updated_at',{ascending:false})));
 try{
  const beslut=lasInomTid(lasBeslutsko()).then(async ko=>({ko,info:await valfri(lasStannaIds(ko))}));
  const [{ko,info},celler,trappa,audit,puls,status,drift,jobb,pagarData,korningar]=await Promise.all([
   beslut,lasInomTid(lasCeller()),valfri(lasTrappan()),valfri(lasAudit()),valfri(lasPulsResultat()),
   valfri(lasProjektStatus()),valfri(lasVy('zeus_projekt_drift',STYR_V3.drift,q=>q.limit(200))),valfri(lasJobbLage()),
   lasa(()=>lasVy('zeus_pagar_nu',HEM_PAGAR_SCHEMA,q=>q.order('uppdaterad_at',{ascending:false}))),valfri(lasKorningar())
  ]);
  // Beslut utan verifierad klassificering visas som oklassificerade.
  const vid=info?.vid||new Map();
  const [d,klaraData]=await Promise.all([lev,levererade]);
  if(!sekvAktuell('hem',nr)||aktuellRutt&&aktuellRutt.id!=='hem')return;
  hemData=d;
  // Arkiverade och avvecklade celler döljs som standard, med samma regel som i Cockpit.
  const statusPer=new Map((status||[]).map(p=>[p.project_id,p]));
  const allaProj=celler.filter(c=>c.niva==='projekt'),arkiverade=allaProj.filter(c=>arArkiverad(statusPer.get(c.project_id)));
  const proj=hemVisaArkiv?allaProj:allaProj.filter(c=>!arkiverade.includes(c)),zeus=celler.find(c=>c.niva==='zeus'),tot=celler.find(c=>c.niva==='totalt');
  // Projekt räknar samma urval som korten nedan: arkiverade bara när knappen visar dem.
  const antalProjekt=status?status.filter(p=>hemVisaArkiv||!arArkiverad(p)).length:null;
  const iProduktion=drift?drift.filter(r=>r.projekt_status==='aktiv'&&r.bygg_status==='klar'&&r.url&&/^https:/i.test(String(r.url))).length:null;
  const jobbNu=jobbAntal(jobb);
  const larm=new Set(info?.larm||[]);
  const olast=info?.olast??new Set(ko.filter(r=>r.kalla==='agarbeslut').map(r=>r.id));
  const agarKo=ko.filter(r=>!larm.has(r.id)&&!olast.has(r.id));
  const oklassade=olast.size>0;
  const nP=agarKo.filter(r=>r.niva==='projekt').length,nZ=agarKo.length-nP;
  satBeslutAntal(ko.length);
  pcNotisKo(ko);
  const projKost=proj.reduce((s,c)=>s+Number(c.forbrukat_manad_sek),0),projIntakt=proj.reduce((s,c)=>s+Number(c.intakt_verifierad_sek),0),projNetto=proj.reduce((s,c)=>s+Number(c.netto_sek),0),projTotalt=proj.reduce((s,c)=>s+Number(c.forbrukat_totalt_sek),0);
  const boardNetto=trappa?.net_this_month==null?NaN:Number(trappa.net_this_month);
  const boardSteg=Number(trappa?.next_step);
  const boardTroskel=Number(trappa?.next_threshold);
  const boardBeloppssteg=[2,3,4].includes(boardSteg)&&Number.isFinite(boardTroskel)&&boardTroskel>0;
  const boardMilstolpe=boardSteg===1?'första verifierade kronan'
   :boardBeloppssteg?krHel(boardTroskel)+' i månaden':'';
  const boardAndel=boardBeloppssteg&&Number.isFinite(boardNetto)?Math.max(0,Math.min(100,Math.round(100*boardNetto/boardTroskel))):null;
  const boardKvartal=Number(trappa?.step)>=5?'Styrelsen får föreslå kvartalsmål. Ägaren godkänner.'
   :boardSteg===5?'Board OS-steg 5 gäller styrelsens rätt att föreslå kvartalsmål.':'';
  let h='';
  // Mätkort med count-up (F1). Värdena är de som lästes; inget räknas fram som inte finns i vyerna.
  const totTak=Number(tot?.budget_sek??NaN),totKost=Number(tot?.forbrukat_manad_sek??NaN);
  const takText=totTak>=99999999?'inget tak':Number.isFinite(totTak)?krHel(totTak):'okänt tak';
  const harTak=Number.isFinite(totTak)&&totTak>0&&totTak<99999999;
  h+='<section class="matrad" aria-label="Nyckeltal">'
   +mcMat({nyckel:'hem-kostnad',etikett:'Kostnad · månad',varde:totKost,fmt:'kr',under:takText,andel:harTak?100*totKost/totTak:null,farg:'du'})
   +hemTal('hem-vantar','Väntar på dig',oklassade?null:agarKo.length,'ägarbeslut i kön','du')
   +hemTal('hem-projekt','Projekt',antalProjekt,status?(hemVisaArkiv?'registrerade, med arkiverade':'registrerade, utan arkiverade'):'zeus_projekt_status kunde inte läsas','projekt')
   +hemTal('hem-produktion','I produktion',iProduktion,drift?'bygget klart och publicerat':'zeus_projekt_drift kunde inte läsas','projekt')
   +hemTal('hem-jobb','Jobb körs',jobbNu,jobb&&!jobb.fel?(jobbNu===null?'signalerna kunde inte läsas':jobb.utanSignal?jobb.utanSignal+' utan färsk signal':'med färsk signal (10 min)'):'uppdragen kunde inte läsas','du')
   +mcMat({nyckel:'hem-intakt',etikett:'Intäkt · sedan start',varde:projIntakt,fmt:'kr',under:'projektens verifierade intäkt',farg:'projekt'})
   +'</section>';
  let vantar=agarKo.length?'<a class="banner" href="#beslut"><span class="antal-stort">'+agarKo.length+'</span><span class="text"><b>'+'beslut väntar'+' på dig</b><br><span class="dampad">'+nP+' från projekten · '+nZ+' från Zeus</span></span><span class="lank">Öppna beslutskön →</span></a>'
   :oklassade?''
    :'<div class="tom">Inget väntar på dig just nu.</div>';
  // Väntar på dig (F1): de tre första besluten i köns ordning. Svaret ges i Beslutskön, där kontrollerna finns.
  if(agarKo.length){
   const forsta=sorteraKo(agarKo).slice(0,3);
   vantar+='<div class="vantar-lista" aria-label="Väntar på dig">'+forsta.map(r=>{
    const v=vid.get(r.id)||{};
    return '<article class="beslut niva-'+esc(r.niva)+'"><div class="huvud">'+(r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(String(r.projekt).split(':')[0]):'')+'</span>':'<span class="chip zeus">Zeus · systemet</span>')
     +'<span class="chip">'+esc(KALLA[r.kalla]||r.kalla)+'</span>'+(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')+'<span class="nar">'+esc(tid(r.skapad_at))+'</span></div>'
     +'<div class="kropp"><h2>'+esc(r.rubrik)+'</h2>'+(r.beskrivning?'<p>'+esc(r.beskrivning)+'</p>':'')
     +(v.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(v.ja)+'</p>':'')+(v.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(v.nej)+'</p>':'')
     +'<div class="rad"><a href="#beslut">Svara i Beslutskön →</a></div></div></article>';
   }).join('')+(agarKo.length>forsta.length?'<p class="dampad"><a href="#beslut">+'+(agarKo.length-forsta.length)+' till i Beslutskön →</a></p>':'')+'</div>';
  }
  if(oklassade)vantar+='<p>Alla beslut kunde inte klassificeras. <a href="#beslut">Öppna beslutskön</a></p>';
  const roda=(audit||[]).filter(a=>a.niva==='zeus'&&a.lage==='fel');
  const driftVarning=roda.length?'<a class="banner" href="#zeus/roadmap" style="background:var(--fel-bg)"><span class="antal-stort" style="color:var(--fel)">'+roda.length+'</span><span class="text"><b>'+(roda.length===1?'kontroll är röd':'kontroller är röda')+' i Zeus</b><br><span class="dampad">'+esc(roda.map(a=>a.rubrik).join(', '))+'</span></span><span class="lank" style="color:var(--fel)">Öppna audit →</span></a>':'';
  h+='<section class="rutnat" aria-label="Läget i månaden">';
  // Perioderna hålls isär (Cockpit A): intäkten är sedan start, så nettot är också sedan start (netto_sek).
  h+='<div class="siffra"><div class="etikett">Netto sedan start, projekt</div><div class="varde">'+kr(projNetto)+'</div><div class="under">Intäkt '+kr(projIntakt)+' · kostnad sedan start '+kr(projTotalt)+' · i månaden '+kr(projKost)+' · <a href="#ekonomi">per cell</a></div></div>';
  h+='<div class="siffra"><div class="etikett">Netto denna månad · Board OS</div><div class="varde">'+(Number.isFinite(boardNetto)?kr(boardNetto):'okänt')+'</div>'
   +(boardAndel!==null?'<div class="stapel projekt" role="img" aria-label="'+boardAndel+' procent av Board OS-steget"><span style="width:'+boardAndel+'%"></span></div>':'')
   +(boardMilstolpe?'<div class="under">Nästa Board OS-steg: '+boardMilstolpe+'</div>':'')
   +(boardKvartal?'<div class="under">'+boardKvartal+'</div>':'')+'</div>';
  h+='<div class="siffra zeus"><div class="etikett">Zeus eget arbete · i månaden</div><div class="varde">'+kr(zeus?.forbrukat_manad_sek)+'</div><div class="under">Räknas inte på projekten · hela Zeus i månaden '+kr(tot?.forbrukat_manad_sek)+' av taket '+esc(takText)+'</div></div>';
  h+='</section>';
  h+=ritaHanderNu(d)+ritaForlopp(d);
  h+='<h2 class="meny-rubrik projekt" style="margin:28px 0 8px">Projekt</h2>'
   +(arkiverade.length?'<p><button type="button" class="mini" data-hem-arkiv aria-pressed="'+hemVisaArkiv+'">'+esc((hemVisaArkiv?'Dölj arkiverade (':'Visa arkiverade (')+arkiverade.length+')')+'</button></p>':'')
   +'<section class="rutnat" aria-label="Projektceller">';
  for(const c of proj){
   h+='<a class="projektkort" href="#projekt/'+esc(c.project_id)+'"><span class="chip projekt">Projektcell</span><span class="namn">'+esc(String(c.namn).split(':')[0])+'</span><span class="dampad">'+esc(String(c.namn).split(':').slice(1).join(':').trim())+'</span><span class="puls-rad">'+pulsKort(c.project_id,puls??{data:null,fel:'Okänt – pulsen svarade inte i tid'})+'</span>'
    +'<span class="tal"><span>Budget<b>'+esc(cellBudgetText(c,celler))+'</b></span><span>Förbrukat<b>'+kr(c.forbrukat_totalt_sek)+'</b></span><span>Intäkt<b>'+kr(c.intakt_verifierad_sek)+'</b></span></span></a>';
  }
  h+='<a class="projektkort" href="#ideer" style="align-items:center;justify-content:center;border-style:dashed;color:var(--dampad)">+ Beställ ett nytt projekt</a></section>';
  h+=ritaTidslogg(d);
  const stoppVarning=d.nodstopp.data?.varde===true?'<p><a href="#zeus">Nödstoppet är på</a></p>':'';
  const pagar=stoppVarning+driftVarning+hemPagarLista(pagarData,jobb,celler,korningar);
  const klart=hemBestallningslista(klaraData,r=>r.status==='levererad'&&Date.parse(r.updated_at)>=Date.parse(senaste)&&Date.parse(r.updated_at)<=nu,'Inga levererade beställningar de senaste sju dagarna.');
  const pengar=Number.isFinite(totKost)?kr(totKost)+(harTak?' av '+takText:' · '+takText):'Månadens kostnad kunde inte läsas';
  const varning=harTak&&totKost>=totTak?' · budgettaket är nått':'';
  h=hemSjalvKort()+'<div class="matrad">'
   +hemBlock('Väntar på dig',vantar)
   +hemBlock('Pågår nu',pagar+'<p><a href="#cockpit">Öppna arbetsläget</a></p>')
   +hemBlock('Klart senaste 7 dagarna',klart)
   +hemBlock('Pengar','<p>'+esc(pengar+varning)+' · <a href="#ekonomi">Öppna ekonomi</a></p>')
   +'</div>'+ritaHemBestall(d)+hemUnderHuven(h);
  farskStampla('hem');
  vy.innerHTML='<p class="dampad hem-farsk">'+farskSpan('hem')+'</p>'+h;
  farskStampla('hem',vy.innerHTML);
  mcRaknaUpp(vy);
 }catch(e){
  // En läsning som faller efter ett vybyte får varken skriva över den nya vyn eller dess verifierade beslutsantal.
  const d=await lev;if(!sekvAktuell('hem',nr)||aktuellRutt&&aktuellRutt.id!=='hem')return;
  hemData=d;
  satBeslutAntal(null);
  // Källan är otillgänglig: senast kända Hem med sin ålder, sedan det som ändå kunde läsas.
  vy.innerHTML=kallaOtillganglig('hem',e)+(SENAST_OK.get('hem')?.html?'':ritaHemBestall(d)+hemUnderHuven(ritaHanderNu(d)+ritaForlopp(d)+ritaTidslogg(d)));
 }finally{if(typeof clearTimeout==='function')clearTimeout(timer);}
}
document.addEventListener('click',e=>{if(e.target?.closest?.('button[data-hem-arkiv]')){hemVisaArkiv=!hemVisaArkiv;vyHem();}});
