// ---------- v3: Ekonomi ----------
// zeus_cell_ekonomi (192/193): varje projektcell och Zeus för sig, totalen mot taket ur inställningen.
const CELL_NAMN={projekt:'Projekt',zeus:'Zeus',gemensamt:'Gemensamt',totalt:'Hela Zeus'};
// Mission Control (O9, F3). Varningsglöd när en cell når EK_NARA_TAK av sin budget (0,9 = 90 %), röd vid
// 100 % eller mer. Projektcellen räknas på byggbudgeten (förbrukat totalt), Zeus och Gemensamt på månaden
// mot månadsbudgeten: samma regel som tabellen nedan.
const EK_NARA_TAK=0.9,EK_VECKOR=12,EK_POSTER_MAX=5000;
const EK_POST=@contract("views/zeus_kostnadsposter.row.schema.json");
const EK_MBUDGET=@contract("views/zeus_modell_budget_status.row.schema.json");
// Kostnadsposterna de senaste tolv veckorna, för veckostaplarna. Kan de inte läsas visas staplarna som okända.
function ekLasVeckor(){
 const fran=new Date(Date.now()-EK_VECKOR*7*86400000).toISOString();
 return lasVy('zeus_kostnadsposter',EK_POST,q=>q.gte('tid',fran).order('tid',{ascending:false}).limit(EK_POSTER_MAX)).then(d=>({data:d}),e=>({fel:String(e?.message||e)}));
}
function ekVeckoSummor(poster,nu=Date.now()){
 const v=new Array(EK_VECKOR).fill(0);
 for(const p of poster){const t=Date.parse(p.tid),i=Math.floor((nu-t)/(7*86400000));if(Number.isFinite(i)&&i>=0&&i<EK_VECKOR)v[EK_VECKOR-1-i]+=Number(p.belopp_sek)||0;}
 return v;
}
function ekCellAndel(c){
 const b=Number(c.budget_sek);if(!(b>0))return null;
 return Number(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)/b;
}
function ekCellRad(namn,andel,belopp,farg){
 const klass=andel==null?'':andel>=1?' over':andel>=EK_NARA_TAK?' nara':'';
 const pct=andel==null?0:Math.max(1,Math.min(100,Math.round(andel*100)));
 return '<div class="cellrad'+klass+'"><div class="namn" title="'+esc(namn)+'">'+esc(namn)+'</div>'
  +'<div class="stapel" role="img" aria-label="'+(andel==null?'Ingen budget':Math.round(andel*100)+' procent av budgeten')+'"><i class="'+esc(farg)+'" style="width:'+(andel==null?0:pct)+'%"></i></div>'
  +'<div class="belopp">'+esc(belopp)+(klass?' ⚠':'')+'</div></div>';
}
// Cockpit A, perioderna (Tobias 2026-11-06): sidan visade −613,54 kr överst och −1 104,75 kr i totalraden. Båda
// kom ur totalraden i zeus_cell_ekonomi men från olika perioder: överst intäkt minus MÅNADENS kostnad
// (forbrukat_manad_sek), i tabellen netto_sek = intäkt minus kostnaden SEDAN START (forbrukat_totalt_sek).
// Intäkten (board_projects.revenue_verified_sek) är dessutom sedan start, inte månadens. Nu står varje tal
// med sin period: kostnaden i månaden, och netto och intäkt sedan start. Ingen blandning av perioder.
function ekPeriodText(tot){const s=tot&&tot.manad_start?tid(tot.manad_start):'';return 'Källa: zeus_cell_ekonomi. Kostnad i månaden räknas från '+(s||'månadens början')+' (Stockholmstid). Intäkt och netto räknas sedan start; netto = verifierad intäkt minus all kostnad sedan start.';}
// Modellernas kostnad per leverantör: budgetvyns rad, och för leverantörer utan rad månadens summa ur
// anropsloggen (aldrig 0 för en saknad rad). logg null: loggen kunde inte läsas, då står de som okända.
function ekModellPer(mb,logg){
 const per={};
 for(const r of mb.data){const k=r.provider||'okänd';per[k]=per[k]||{f:0,t:0,kalla:'budget'};per[k].f+=Number(r.forbrukat_manad_sek)||0;per[k].t+=Number(r.tak_sek_manad)||0;}
 for(const [p,x] of logg?.per||[])if(!per[p])per[p]={f:x.summa,t:0,kalla:'logg',minst:!!logg.partiell};
 return per;
}
function ekMissionControl(celler,mb,veckor,logg){
 const tot=celler.find(c=>c.niva==='totalt')||{};
 const kost=Number(tot.forbrukat_manad_sek),tak=Number(tot.budget_sek),intakt=Number(tot.intakt_verifierad_sek);
 const per=mb.fel?null:ekModellPer(mb,logg);
 const mTak=mb.fel?NaN:mb.data.reduce((s,r)=>s+(Number(r.tak_sek_manad)||0),0),mKost=per?Object.values(per).reduce((s,x)=>s+x.f,0):NaN;
 const netto=Number(tot.netto_sek);
 let h='<section class="matrad" aria-label="Nyckeltal">'
  +mcMat({nyckel:'ek-kost',etikett:'Kostnad · månad',varde:kost,fmt:'kr',under:Number.isFinite(tak)?'av '+krHel(tak)+' totala taket':'taket är okänt',andel:tak>0?100*kost/tak:null,farg:'du'})
  +mcMat({nyckel:'ek-modell',etikett:'Modeller · månad',varde:mKost,fmt:'kr',under:mb.fel?'modellbudgeten kunde inte läsas':mTak>0?Math.round(100*mKost/mTak)+' % av modellbudgeten '+krHel(mTak):'ingen modellbudget satt',andel:mTak>0?100*mKost/mTak:null,farg:'moln'})
  +mcMat({nyckel:'ek-intakt',etikett:'Intäkt · sedan start',varde:intakt,fmt:'kr',under:intakt>0?'verifierad, sedan start':'inget verifierat ännu',andel:null,farg:'projekt'})
  +mcMat({nyckel:'ek-netto',etikett:'Netto · sedan start',varde:netto,fmt:'kr',under:'intäkt minus all kostnad sedan start',andel:null,farg:netto<0?'fel':'ok'})
  +'</section><p class="dampad ek-period">'+esc(ekPeriodText(tot))+'</p>';
 const ordning={zeus:0,gemensamt:1,projekt:2};
 const cellRader=celler.filter(c=>c.niva!=='totalt').sort((a,b)=>(ordning[a.niva]-ordning[b.niva])||((ekCellAndel(b)??-1)-(ekCellAndel(a)??-1)));
 // Varje rad har sin period i texten: projektcellen mäts sedan start mot byggbudgeten, Zeus och Gemensamt
 // i månaden mot månadsbudgeten (granskningen av #592: ingen rad utan period).
 h+='<div class="ek-split"><section class="kort"><h2>Kostnad per cell</h2>'
  +(cellRader.length?cellRader.map(c=>ekCellRad(c.niva==='zeus'?'Zeus · systemet':String(c.namn).split(':')[0],ekCellAndel(c),
    kr(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)+(c.egen_cell||c.niva==='zeus'?' · '+cellBudgetText(c,celler):(Number(c.budget_sek)>0?' / '+krHel(c.budget_sek):''))+(c.niva==='projekt'?' · sedan start':' · i månaden'),c.niva==='zeus'?'zeus':c.niva==='projekt'?'projekt':'moln')).join(''):'<p class="dampad">Inga celler ännu.</p>')
  +'<p class="dampad">Gul glöd från '+Math.round(EK_NARA_TAK*100)+' % av budgeten, röd vid taket. Två perioder, utskrivna på varje rad: projekt räknas sedan start mot byggbudgeten, Zeus och Gemensamt i månaden mot månadsbudgeten.</p></section><div>';
 // Veckostaplar ur kostnadsposterna
 h+='<section class="kort"><h2>Kostnad per vecka</h2><p class="dampad">senaste '+EK_VECKOR+' veckorna ur kostnadsposterna</p>';
 if(veckor.fel)h+='<p class="dampad" role="status">Kostnadsposterna kunde inte läsas; veckorna är okända.</p>';
 else{
  const v=ekVeckoSummor(veckor.data),max=Math.max(...v,0);
  h+='<div class="spark" role="img" aria-label="'+esc('Kostnad per vecka: '+v.map(x=>kr(x)).join(', '))+'">'+v.map((x,i)=>'<i title="'+esc((EK_VECKOR-i===1?'denna vecka':(EK_VECKOR-i-1)+' veckor sedan')+': '+kr(x))+'" style="height:'+(max>0?Math.max(3,Math.round(100*x/max)):3)+'%"></i>').join('')+'</div>'
   +'<div class="spark-axel"><span>'+EK_VECKOR+' v sedan</span><span>denna vecka '+esc(kr(v[EK_VECKOR-1]))+'</span></div>'
   +(veckor.data.length>=EK_POSTER_MAX?'<p class="dampad">Fler än '+EK_POSTER_MAX+' poster; de äldsta veckorna kan vara för låga.</p>':'');
 }
 h+='</section>';
 // Modellfördelning per leverantör (månadens förbrukning ur modellbudgeten)
 h+='<section class="kort"><h2>Modellfördelning</h2>';
 if(mb.fel)h+='<p class="dampad" role="status">Modellbudgeten kunde inte läsas.</p>';
 else{
  const lev=Object.entries(per).sort((a,b)=>b[1].f-a[1].f),sum=lev.reduce((s,[,x])=>s+x.f,0);
  h+=lev.length?lev.map(([p,x])=>ekCellRad(typeof ckLevNamn==='function'?ckLevNamn(p):p,x.t>0?x.f/x.t:null,(x.minst?'minst ':'')+kr(x.f)+(x.t>0?' / '+krHel(x.t):'')+(x.kalla==='logg'?' (ur loggen)':''),'moln')).join('')
   +'<p class="dampad">Stapeln visar förbrukat i månaden mot leverantörens månadstak'+(sum>0?'; totalt '+esc(kr(sum)):'')+'. Källa: zeus_modell_budget_status'
   +(lev.some(([,x])=>x.kalla==='logg')?'; leverantörer utan budgetrad visar månadens summa ur zeus_vaxel_log':'')+(logg?'':'; anropsloggen kunde inte läsas, så leverantörer utan budgetrad saknas')+'.</p>':'<p class="dampad">Ingen modellbudget registrerad.</p>';
 }
 h+='</section></div></div>';
 return h;
}
// Nettot mot målet (board_ladder_status) och projektens budget fanns förut på Hem och i Portföljen (gömda 2026-12-24).
function ekMalHtml(t){
 const netto=t?.net_this_month==null?NaN:Number(t.net_this_month),steg=Number(t?.next_step),mal=Number(t?.next_threshold);
 const belopp=[2,3,4].includes(steg)&&Number.isFinite(mal)&&mal>0,andel=belopp&&Number.isFinite(netto)?Math.max(0,Math.min(100,Math.round(100*netto/mal))):null;
 const nasta=steg===1?'Nästa mål: första verifierade kronan.':belopp?'Nästa mål: '+krHel(mal)+' i månaden.':steg===5||Number(t?.step)>=5?'Styrelsen får föreslå kvartalsmål. Du godkänner.':'Nästa mål är okänt.';
 return '<section class="kort" id="ekMal"><h2>Nettovinst den här månaden</h2><p><b class="num">'+(Number.isFinite(netto)?esc(kr(netto)):'okänt')+'</b></p>'
  +(andel!==null?'<div class="stapel projekt" role="img" aria-label="'+andel+' procent av nästa mål"><span style="width:'+andel+'%"></span></div>':'')+'<p class="dampad">'+esc(nasta)+'</p></section>';
}
async function ekLasProjektbudget(){
 const [projekt,forlopp,prognos]=await Promise.all([pfLasProjekt(),pfLasForlopp(),pfLasPrognos()]);
 return {projekt,forlopp,prognos,intakt:projekt.data?await pfLasIntakt(projekt.data.map(p=>p.id)):{fel:'Projekten kunde inte läsas'}};
}
function ekProjektbudgetHtml(d){
 const h='<section class="kort" id="ekProjektbudget"><h2>Projektens budget</h2>';
 if(d.projekt.fel)return h+'<p role="alert">Projekten kunde inte läsas. Budgeten är okänd, inte noll.</p></section>';
 const rader=pfSortera(d.projekt.data.filter(p=>pfHink(p)!=='dödad'&&p.id!==IDE_ROKPROV_PROJEKT),()=>null),radFor=pfRadFor(d);
 const noter=[d.forlopp.fel&&'Budgeten kunde inte läsas och är okänd.',d.intakt.fel?'Intäkterna kunde inte läsas och är okända.':d.intakt.data.partiell&&'Intäkterna är minimivärden, eftersom alla rader inte kunde läsas.'].filter(Boolean);
 return h+(noter.length?'<p role="status">'+esc(noter.join(' '))+'</p>':'')+(rader.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Projektens budget"><table class="tabell"><thead><tr><th scope="col">Projekt</th><th scope="col" class="num">Bygge, använt av budget</th><th scope="col" class="num">Utfall mot prognos</th><th scope="col" class="num">Verifierad intäkt</th><th scope="col">Varning</th></tr></thead><tbody>'
  +rader.map(p=>{const r=radFor(p.id),g=pfPrognos(d.prognos,p.id);return '<tr data-ek-projekt="'+esc(p.id)+'"><td><a href="'+pfHref(p.id)+'">'+esc(String(p.name||'Projekt').split(':')[0])+'</a></td><td class="num">'+esc(pfBudgetText(r,p))+'</td><td class="num" title="'+esc(g.titel)+'">'+esc(g.text)+'</td><td class="num">'+esc(pfIntaktText(d.intakt,p.id))+'</td><td>'+pfVarningarHtml(p,r)+'</td></tr>';}).join('')
  +'</tbody></table></div>':'<p class="dampad">Inga aktiva eller pausade projekt.</p>')+'</section>';
}
async function vyEkonomi(){
 const vy=$('vy'),nr=sekvNy('ekonomi');
 try{
  const [celler,handelser,kostnader,fordelning,mb,veckor,logg,trappa,projektbudget]=await Promise.all([lasCeller(),lasHandelser(30),ekKostnaderHtml(),ekFordelningHtml(),
   lasVy('zeus_modell_budget_status',EK_MBUDGET,q=>q).then(d=>({data:d}),e=>({fel:String(e?.message||e)})),ekLasVeckor(),lasVaxelManad(),lasTrappan().catch(()=>null),ekLasProjektbudget()]);
  if(!sekvAktuell('ekonomi',nr))return;
  const tot=celler.find(c=>c.niva==='totalt')||{},kvar=Number(tot.budget_sek)-Number(tot.forbrukat_manad_sek);
  const ordning={projekt:0,zeus:1,gemensamt:2,totalt:3};
  const rader=[...celler].sort((a,b)=>ordning[a.niva]-ordning[b.niva]);
  farskStampla('ekonomi');
  let h='<p class="dampad">'+farskSpan('ekonomi')+'</p>'+ekMissionControl(celler,mb,veckor,logg)+'<section class="rutnat" aria-label="Läget">'
   +'<div class="siffra"><div class="etikett">Förbrukat i månaden</div><div class="varde">'+kr(tot.forbrukat_manad_sek)+'</div><div class="under">av taket '+krHel(tot.budget_sek)+(Number.isFinite(kvar)?' · '+kr(kvar)+' kvar':'')+'</div></div>'
   +'<div class="siffra"><div class="etikett">Verifierad intäkt · sedan start</div><div class="varde">'+kr(tot.intakt_verifierad_sek)+'</div><div class="under">Antagen '+kr(tot.intakt_antagen_sek)+'</div></div>'
   +'<div class="siffra"><div class="etikett">GitHub-minuter</div><div class="varde">'+kr(tot.github_manad_sek)+'</div><div class="under">Visas för sig, räknas inte mot taket</div></div></section>';
  h+='<section class="kort"><h2>Per cell</h2><p class="dampad">Två perioder, var för sig: förbrukat i månaden, och förbrukat, intäkt och netto sedan start. Netto sedan start är verifierad intäkt minus all kostnad sedan start. Byggkostnader räknas på projektet via byggordern.</p><div class="tabell-rull" tabindex="0" role="region" aria-label="Ekonomi per cell"><table class="tabell"><thead><tr><th>Cell</th><th class="num">Budget</th><th class="num">Förbrukat i månaden</th><th>Av budget</th><th class="num">GitHub i månaden</th><th class="num">Förbrukat sedan start</th><th class="num">Intäkt sedan start</th><th class="num">Netto sedan start</th></tr></thead><tbody>';
  for(const c of rader){
   const andel=Number(c.budget_sek)>0?Math.min(100,Math.round(100*Number(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)/Number(c.budget_sek))):null;
   const namn=c.niva==='totalt'?'Hela Zeus':(c.niva==='projekt'?'<span class="chip projekt">Projekt</span> ':c.niva==='zeus'?'<span class="chip zeus">Zeus</span> ':'<span class="chip">Gemensamt</span> ')+esc(String(c.namn).split(':')[0]);
   h+='<tr'+(c.niva==='totalt'?' class="summa"':'')+'><td>'+namn+'</td><td class="num">'+esc(cellBudgetText(c,rader))+'</td><td class="num">'+kr(c.forbrukat_manad_sek)+'</td><td>'
    +(andel===null?'':'<div class="stapel '+(c.niva==='projekt'?'projekt':c.niva==='zeus'?'zeus':'')+'" role="img" aria-label="'+andel+' procent av budgeten"><span style="width:'+Math.max(andel,1)+'%"></span></div>')
    +'</td><td class="num">'+kr(c.github_manad_sek)+'</td><td class="num">'+kr(c.forbrukat_totalt_sek)+'</td><td class="num">'+(c.niva==='zeus'||c.niva==='gemensamt'?'–':kr(c.intakt_verifierad_sek))+'</td><td class="num">'+kr(c.netto_sek)+'</td></tr>';
  }
  h+='</tbody></table></div><p class="dampad">Projektets stapel visar kostnad hittills mot byggbudgeten; Zeus och totalen visar månaden mot månadsbudgeten och taket.</p></section>';
  h+=ekMalHtml(trappa)+ekProjektbudgetHtml(projektbudget);
  const medKostnad=handelser.filter(x=>x.kostnad_sek!=null).slice(0,12);
  h+='<section class="kort"><h2>Senaste händelser med kostnad</h2>'+(medKostnad.length?'<ul class="handelser">'+medKostnad.map(x=>'<li><span class="num dampad">'+esc(tid(x.tid))+'</span><span class="chip '+esc(x.niva)+'">'+(x.niva==='projekt'?'Projekt':'Zeus')+'</span><span class="vad">'+esc(x.rubrik)+'</span><span class="num">'+kr(x.kostnad_sek)+'</span></li>').join('')+'</ul>':'<p class="dampad">Inga händelser med kostnad ännu.</p>')+'</section>';
  h+=kostnader+fordelning;
  vy.innerHTML=h;
  farskStampla('ekonomi',vy.innerHTML);
  mcRaknaUpp(vy);
  // M2: återlägg områdesflikar efter ekonomiomritning (månadsbyte, beslut, omläsning).
  if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('ekonomi');
 }catch(e){if(sekvAktuell('ekonomi',nr)){vy.innerHTML=kallaOtillganglig('ekonomi',e);if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('ekonomi');}}
}
