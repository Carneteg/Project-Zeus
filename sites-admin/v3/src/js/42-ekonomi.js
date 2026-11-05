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
function ekMissionControl(celler,mb,veckor,mTak=null){
 const tot=celler.find(c=>c.niva==='totalt')||{};
 const kost=Number(tot.forbrukat_manad_sek),tak=Number(tot.budget_sek),intakt=Number(tot.intakt_verifierad_sek);
 const mKost=mb.fel?NaN:mb.data.reduce((s,r)=>s+(Number(r.forbrukat_manad_sek)||0),0);
 const netto=intakt-kost;
 let h='<section class="matrad" aria-label="Nyckeltal">'
  +mcMat({nyckel:'ek-kost',etikett:'Kostnad · månad',varde:kost,fmt:'kr',under:Number.isFinite(tak)?'av '+krHel(tak)+' totala taket':'taket är okänt',andel:tak>0?100*kost/tak:null,farg:'du'})
  +mcMat({nyckel:'ek-modell',etikett:'Modeller · månad',varde:mKost,fmt:'kr',under:mb.fel?'modellbudgeten kunde inte läsas':mTak===null?'globalt modelltak okänt':mTak===0?'globalt modelltak 0 kr':Math.round(100*mKost/mTak)+' % av globala modelltaket '+krHel(mTak),andel:mTak>0?100*mKost/mTak:null,farg:'moln'})
  +mcMat({nyckel:'ek-intakt',etikett:'Intäkt · verifierad',varde:intakt,fmt:'kr',under:intakt>0?'kvitterad denna månad':'inget kvitterat ännu',andel:null,farg:'projekt'})
  +mcMat({nyckel:'ek-netto',etikett:'Netto · månad',varde:netto,fmt:'kr',under:netto<0?'negativt (kostnad över intäkt)':'positivt',andel:null,farg:netto<0?'fel':'ok'})
  +'</section>';
 const ordning={zeus:0,gemensamt:1,projekt:2};
 const cellRader=celler.filter(c=>c.niva!=='totalt').sort((a,b)=>(ordning[a.niva]-ordning[b.niva])||((ekCellAndel(b)??-1)-(ekCellAndel(a)??-1)));
 h+='<div class="ek-split"><section class="kort"><h2>Kostnad per cell</h2>'
  +(cellRader.length?cellRader.map(c=>ekCellRad(c.niva==='zeus'?'Zeus · systemet':String(c.namn).split(':')[0],ekCellAndel(c),
    kr(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)+(Number(c.budget_sek)>0?' / '+krHel(c.budget_sek):''),c.niva==='zeus'?'zeus':c.niva==='projekt'?'projekt':'moln')).join(''):'<p class="dampad">Inga celler ännu.</p>')
  +'<p class="dampad">Gul glöd från '+Math.round(EK_NARA_TAK*100)+' % av budgeten, röd vid taket. Projekt räknas mot byggbudgeten, Zeus mot månadsbudgeten.</p></section><div>';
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
  const per={};for(const r of mb.data){const k=r.provider||'okänd';per[k]=per[k]||{f:0,t:0};per[k].f+=Number(r.forbrukat_manad_sek)||0;per[k].t+=Number(r.tak_sek_manad)||0;}
  const lev=Object.entries(per).sort((a,b)=>b[1].f-a[1].f),sum=lev.reduce((s,[,x])=>s+x.f,0);
  h+=lev.length?lev.map(([p,x])=>ekCellRad(typeof ckLevNamn==='function'?ckLevNamn(p):p,x.t>0?x.f/x.t:null,kr(x.f)+(x.t>0?' / '+krHel(x.t):''),'moln')).join('')
   +'<p class="dampad">Stapeln visar förbrukat mot leverantörens månadstak'+(sum>0?'; totalt '+esc(kr(sum)):'')+'.</p>':'<p class="dampad">Ingen modellbudget registrerad.</p>';
 }
 h+='</section></div></div>';
 return h;
}
async function vyEkonomi(){
 const aktuell=vyLasning('ekonomi');if(!aktuell())return;
 const vy=$('vy');
 try{
  const [celler,handelser,kostnader,fordelning,mb,veckor,mTak]=await Promise.all([lasCeller(),lasHandelser(30),ekKostnaderHtml(),ekFordelningHtml(),
   lasVy('zeus_modell_budget_status',EK_MBUDGET,q=>q).then(d=>({data:d}),e=>({fel:String(e?.message||e)})),ekLasVeckor(),lasGlobaltModelltak()]);
 if(!aktuell())return;
  const tot=celler.find(c=>c.niva==='totalt')||{},kvar=Number(tot.budget_sek)-Number(tot.forbrukat_manad_sek);
  const ordning={projekt:0,zeus:1,gemensamt:2,totalt:3};
  const rader=[...celler].sort((a,b)=>ordning[a.niva]-ordning[b.niva]);
  let h=ekMissionControl(celler,mb,veckor,mTak)+'<section class="rutnat" aria-label="Läget">'
   +'<div class="siffra"><div class="etikett">Förbrukat i månaden</div><div class="varde">'+kr(tot.forbrukat_manad_sek)+'</div><div class="under">av taket '+krHel(tot.budget_sek)+(Number.isFinite(kvar)?' · '+kr(kvar)+' kvar':'')+'</div></div>'
   +'<div class="siffra"><div class="etikett">Verifierad intäkt</div><div class="varde">'+kr(tot.intakt_verifierad_sek)+'</div><div class="under">Antagen '+kr(tot.intakt_antagen_sek)+'</div></div>'
   +'<div class="siffra"><div class="etikett">GitHub-minuter</div><div class="varde">'+kr(tot.github_manad_sek)+'</div><div class="under">Visas för sig, räknas inte mot taket</div></div></section>';
  h+='<section class="kort"><h2>Per cell</h2><p class="dampad">Netto är verifierad intäkt minus kostnad hittills. Byggkostnader räknas på projektet via byggordern.</p><div class="tabell-rull" tabindex="0" role="region" aria-label="Ekonomi per cell"><table class="tabell"><thead><tr><th>Cell</th><th class="num">Budget</th><th class="num">Förbrukat i månaden</th><th>Av budget</th><th class="num">GitHub</th><th class="num">Intäkt</th><th class="num">Netto</th></tr></thead><tbody>';
  for(const c of rader){
   const andel=Number(c.budget_sek)>0?Math.min(100,Math.round(100*Number(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)/Number(c.budget_sek))):null;
   const namn=c.niva==='totalt'?'Hela Zeus':(c.niva==='projekt'?'<span class="chip projekt">Projekt</span> ':c.niva==='zeus'?'<span class="chip zeus">Zeus</span> ':'<span class="chip">Gemensamt</span> ')+esc(String(c.namn).split(':')[0]);
   h+='<tr'+(c.niva==='totalt'?' class="summa"':'')+'><td>'+namn+'</td><td class="num">'+(c.budget_sek==null?'–':krHel(c.budget_sek))+'</td><td class="num">'+kr(c.forbrukat_manad_sek)+'</td><td>'
    +(andel===null?'':'<div class="stapel '+(c.niva==='projekt'?'projekt':c.niva==='zeus'?'zeus':'')+'" role="img" aria-label="'+andel+' procent av budgeten"><span style="width:'+Math.max(andel,1)+'%"></span></div>')
    +'</td><td class="num">'+kr(c.github_manad_sek)+'</td><td class="num">'+(c.niva==='zeus'||c.niva==='gemensamt'?'–':kr(c.intakt_verifierad_sek))+'</td><td class="num">'+kr(c.netto_sek)+'</td></tr>';
  }
  h+='</tbody></table></div><p class="dampad">Projektets stapel visar kostnad hittills mot byggbudgeten; Zeus och totalen visar månaden mot månadsbudgeten och taket.</p></section>';
  const medKostnad=handelser.filter(x=>x.kostnad_sek!=null).slice(0,12);
  h+='<section class="kort"><h2>Senaste händelser med kostnad</h2>'+(medKostnad.length?'<ul class="handelser">'+medKostnad.map(x=>'<li><span class="num dampad">'+esc(tid(x.tid))+'</span><span class="chip '+esc(x.niva)+'">'+(x.niva==='projekt'?'Projekt':'Zeus')+'</span><span class="vad">'+esc(x.rubrik)+'</span><span class="num">'+kr(x.kostnad_sek)+'</span></li>').join('')+'</ul>':'<p class="dampad">Inga händelser med kostnad ännu.</p>')+'</section>';
  h+=kostnader+fordelning;
  vy.innerHTML=h;
  mcRaknaUpp(vy);
 }catch(e){if(aktuell())vy.innerHTML=felRuta(e);}
}
