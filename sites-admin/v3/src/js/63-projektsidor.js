// ---------- v3: vänsterkolumn och projektsidor (#1091) ----------
// Tobias 2026-11-25: "cursor bygger" och "obs ändra inte zeus bilden utan lägg till detta som en vänster kolumn".
// Zeus-vyn i #vy ritas oförändrad; kolumnen står bredvid på alla vyer (B1 / PARITET).
// Layoutkontrakt test_cockpit_live (≥1600 px) krockar med räl-padding — rapporteras, ändras inte utan Tobias.
// Ingen migration. Beslutskorten återanvänder beslutKort (41-beslut.js); ingen ny svarslogik.
// Läsning: rälens data kommer ur samma underlag som fliken Väntar på dig (41c-vantar.js) via prRailFranVantar,
// så att glesare läsning (#1083) inte får nya timers eller fler bakgrundskällor. Projektsidan läser bara när den är öppen.
// M2 (krok i 41c i stället för vantarBakgrund-kopia) väntar tills #1106 är mergad.
const PR_ZEUS_FARG='#a58cf0';
const PR_FARG_NAMN=[
 [/mingle/i,'#f0a24a'],
 [/polymorphic/i,'#4fc1b0'],
 [/elpris/i,'#6fa8f5'],
 [/aurefold/i,'#e07a9a'],
 [/frisör|frisor/i,'#7bc96f']
];
const PR_FARG_FALLBACK=['#f0a24a','#4fc1b0','#6fa8f5','#e07a9a','#7bc96f','#c9a227'];
const PR_KEDJA=[
 {id:'ide',etikett:'Idé',station:'ide'},
 {id:'baslinje',etikett:'Baslinje',station:'baslinje'},
 {id:'plan',etikett:'Plan',station:'byggplan'},
 {id:'bygge',etikett:'Bygge',station:'bygg'},
 {id:'publicerad',etikett:'Publicerad',station:null},
 {id:'besok',etikett:'Besök',station:null}
];
const PR_STATION_IDX=Object.fromEntries(PR_KEDJA.map((s,i)=>[s.station,i]).filter(([k])=>k));
let prRailModell=null,prRailAktiv=null;

function prFarg(p,i=0){
 const namn=String(p?.name||p?.slug||'');
 for(const [re,f] of PR_FARG_NAMN)if(re.test(namn)||re.test(String(p?.slug||'')))return f;
 return PR_FARG_FALLBACK[i%PR_FARG_FALLBACK.length];
}
function prStegText(lr){
 if(!lageKant(lr))return 'Steg okänt';
 const i=LAGE_STATIONSORDNING.indexOf(lr.station);
 const namn=LAGE_STATIONER[lr.station]||lr.station;
 return i<0?'Steg okänt':'Steg '+(i+1)+' '+namn;
}
function prAntalText(n){
 if(n===null||n===undefined)return '?';
 return String(n);
}
function prBadgeHtml(n,etikett){
 if(n===0)return '<span class="pr-rail-badge" hidden></span>';
 const t=n===null||n===undefined?'Antal okänt':(n===1?'1 beslut väntar':n+' beslut väntar');
 return '<span class="pr-rail-badge" aria-label="'+esc(etikett||t)+'" title="'+esc(etikett||t)+'">'+esc(prAntalText(n))+'</span>';
}
// Bygger rälens modell ur Väntar-på-dig-läsningen (samma källor, inga nya anrop).
function prRailFranVantar(d){
 if(!d)return null;
 const projektFel=!!d.projekt?.fel,koFel=!!d.ko?.fel,lageFel=!!d.lage?.fel;
 const projekt=(d.projekt?.data||[]).filter(p=>p&&typeof p.id==='string'&&typeof p.name==='string'&&!arArkiverad(p)&&p.status!=='dödad');
 const ko=d.ko?.data||[];
 const lageMap=d.lage?.data instanceof Map?d.lage.data:null;
 const zeusN=koFel?null:ko.filter(r=>r.niva==='zeus'||!r.project_id).length;
 const rader=projekt.map((p,i)=>{
  const lr=lageFel?undefined:lageRad(p.id,lageMap);
  let n;
  if(koFel&&lageFel)n=null;
  else if(!koFel){
   const franKo=ko.filter(r=>r.project_id===p.id).length;
   const franLage=lageKant(lr)?(lageAntalVantar(lr)||0):0;
   n=Math.max(franKo,franLage);
  }else n=lageKant(lr)?lageAntalVantar(lr):null;
  return {id:p.id,name:p.name,slug:p.slug||null,farg:prFarg(p,i),steg:prStegText(lr),antal:n,lr};
 });
 return {zeusAntal:zeusN,projekt:rader,fel:projektFel||(projekt.length===0&&lageFel),lastAt:d.lastAt||Date.now()};
}
function prRailHtml(m,aktivId){
 if(!m)return '<p class="pr-rail-tom" role="status">Läser projekten…</p>';
 if(m.fel&&!(m.projekt&&m.projekt.length))return '<p class="pr-rail-tom" role="alert">Projekten kunde inte läsas.</p>';
 const zeusAktiv=aktivId==='zeus';
 let h='<div class="pr-rail-grupp"><p class="pr-rail-rubrik">Zeus</p>'
  +'<a class="pr-rail-rad" href="#cockpit"'+(zeusAktiv?' aria-current="page"':'')+' style="--pr-farg:'+PR_ZEUS_FARG+'">'
  +'<span class="pr-rail-farg" aria-hidden="true"></span><span class="pr-rail-text"><strong>Zeus själv</strong><span>Systemet</span></span>'
  +prBadgeHtml(m.zeusAntal,'Öppna Zeus-beslut')+'</a></div>';
 h+='<div class="pr-rail-grupp"><p class="pr-rail-rubrik">Projekt</p>';
 if(!m.projekt.length)h+='<p class="pr-rail-tom">Inga aktiva projekt ännu.</p>';
 else for(const p of m.projekt){
  const vald=aktivId===p.id;
  h+='<a class="pr-rail-rad" href="#projektsida/'+esc(p.id)+'"'+(vald?' aria-current="page"':'')+' style="--pr-farg:'+esc(p.farg)+'">'
   +'<span class="pr-rail-farg" aria-hidden="true"></span><span class="pr-rail-text"><strong>'+esc(p.name)+'</strong><span>'+esc(p.steg)+'</span></span>'
   +prBadgeHtml(p.antal)+'</a>';
 }
 h+='</div><a class="pr-rail-alla" href="#alla-projekt"'+(aktivId==='alla'?' aria-current="page"':'')+'>Alla projekt</a>';
 return h;
}
function prRailRita(m=prRailModell,aktivId=prRailAktiv){
 const el=$('projektRail');if(!el)return;
 if(m)prRailModell=m;
 if(aktivId!==undefined)prRailAktiv=aktivId;
 el.innerHTML=prRailHtml(prRailModell,prRailAktiv);
}
function prRailAktivFranRutt(rutt,projekt){
 if(rutt?.id==='projektsida'&&projekt)return projekt;
 if(rutt?.id==='alla-projekt')return 'alla';
 if(rutt?.niva==='zeus'||rutt?.id==='cockpit')return 'zeus';
 return null;
}
function prRailSynkaAktiv(){
 prRailRita(prRailModell,prRailAktivFranRutt(aktuellRutt,valtProjekt));
}

// ---- kedja och beslut under steg ----
function prKedjaLage(stegIdx,lr,publicerad,besok){
 if(stegIdx>=4){
  if(stegIdx===4)return publicerad?'klar':'senare';
  return besok?'klar':'senare';
 }
 if(!lageKant(lr))return 'senare';
 const nu=PR_STATION_IDX[lr.station];
 if(nu===undefined)return 'senare';
 if(stegIdx<nu)return 'klar';
 if(stegIdx>nu)return 'senare';
 // stegIdx === nu: aktuellt steg
 if(lr.lage==='klar')return 'klar';
 if(lageBehoverDig(lr))return 'vantar';
 if(lr.lage==='blockerad')return 'sparrad';
 if(lr.lage==='zeus_arbetar')return 'vantar';
 return 'vantar';
}
function prKedjaEtikett(lage){
 return {klar:'Klar',vantar:'Väntar på dig',sparrad:'Spärrad',senare:'Senare'}[lage]||'Senare';
}
function prBeslutSteg(r,a){
 if(a?.bunt==='baslinje'||r?.bunt==='baslinje')return 'baslinje';
 if(a?.typ==='merge_pr')return 'bygge';
 if(r?.kalla==='ide')return 'ide';
 if(a?.byggplan_id||/byggplan|plan/i.test(String(r?.rubrik||'')))return 'plan';
 if(/publicer|adress|live/i.test(String(r?.rubrik||'')))return 'publicerad';
 if(/besök|besok/i.test(String(r?.rubrik||'')))return 'besok';
 return 'bygge';
}
function prKedjaHtml(lr,beslutPerSteg,publicerad,besok){
 let h='<ol class="pr-kedja" aria-label="Kedjan">';
 for(let i=0;i<PR_KEDJA.length;i++){
  const s=PR_KEDJA[i],lage=prKedjaLage(i,lr,publicerad,besok);
  h+='<li class="pr-kedja-steg" data-lage="'+lage+'"><strong>'+esc(s.etikett)+'</strong><span>'+esc(prKedjaEtikett(lage))+'</span></li>';
 }
 h+='</ol>';
 // Beslut fästa under sitt steg (samma kort som Beslutskön).
 for(const s of PR_KEDJA){
  const kort=beslutPerSteg[s.id]||[];
  if(!kort.length)continue;
  h+='<div class="pr-kedja-block" data-steg="'+esc(s.id)+'"><p class="dampad">Beslut under '+esc(s.etikett)+'</p>'
   +'<div class="beslut-lista">'+kort.map(beslutKort).join('')+'</div></div>';
 }
 return h;
}
function prPanelHtml(lr,nuText,senast){
 const behov=lageDig(lr)||[];
 const behovHtml=behov.length
  ?'<ul>'+behov.map(v=>'<li><a href="'+esc(lageVantarHref(v,lr?.project_id))+'">'+esc(lageVantarText(v))+'</a></li>').join('')+'</ul>'
  :'<p class="dampad">'+(lageKant(lr)?'Inget väntar på dig just nu.':'Läget kunde inte läsas.')+'</p>';
 const nuHtml=nuText?'<p>'+esc(nuText)+'</p>':'<p class="dampad">Inget pågående i det lästa underlaget.</p>';
 const senHtml=senast&&senast.length
  ?'<ul>'+senast.map(x=>'<li><time>'+esc(x.tid||'')+'</time> '+esc(x.text||'')+'</li>').join('')+'</ul>'
  :'<p class="dampad">Inga händelser i det lästa underlaget.</p>';
 return '<aside class="pr-panel" aria-label="Sidopanel">'
  +'<section><h3>Behöver dig</h3>'+behovHtml+'</section>'
  +'<section><h3>Zeus gör nu</h3>'+nuHtml+'</section>'
  +'<section><h3>Senast hänt</h3>'+senHtml+'</section></aside>';
}
function prHuvudHtml(p,farg,lr,budgetText,mandatText,antal){
 const n=antal===null||antal===undefined?null:antal;
 const marke=n===null?'Beslut okänt':(n===0?'Inga beslut väntar':(n===1?'1 beslut väntar på dig':n+' beslut väntar på dig'));
 return '<header class="pr-huvud" style="--pr-farg:'+esc(farg)+'"><div class="pr-huvud-stapel" aria-hidden="true"></div><div class="pr-huvud-kropp">'
  +'<h2>'+esc(p.name)+'</h2>'
  +'<div class="pr-meta">'
  +(mandatText?'<span>Mandat: <b>'+esc(mandatText)+'</b></span>':'')
  +(budgetText?'<span>Budget: <b>'+esc(budgetText)+'</b></span>':'')
  +'<span class="chip '+(n>0?'hog':'')+'">'+esc(marke)+'</span>'
  +'</div></div></header>';
}

async function prLasSida(pid){
 const [projekt,ko,lage,forlopp,hand]=await Promise.all([
  las(async()=>{
   const d=await lasTabell(sb.from('board_projects').select('*').eq('id',pid).limit(1),'Projektet');
   if(!d.length)throw new Error('Projektet hittades inte');
   return d[0];
  }),
  las(()=>lasBeslutsko()),
  lasProjektLage(),
  las(async()=>{
   try{return await lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>q.eq('project_id',pid).limit(1));}
   catch{return null;}
  }),
  // Senast hänt: bara detta projekt (M4). Misslyckad logg → tom lista, aldrig hela sidans fel.
  las(async()=>{try{return await lasVy('zeus_handelselogg',V3_SCHEMAS.handelse,q=>q.eq('project_id',pid).order('tid',{ascending:false}).limit(8));}catch{return [];}})
 ]);
 return {projekt,ko,lage,forlopp,hand};
}
async function vyProjektsida(pid){
 const id=String(pid||valtProjekt||'');
 const nr=sekvNy('projektsida'),aktuell=()=>sekvAktuell('projektsida',nr)&&!(aktuellRutt&&aktuellRutt.id!=='projektsida');
 if(!UUID_RE.test(id)){$('vy').innerHTML=felRuta(new Error('Välj ett projekt i kolumnen till vänster.'));return;}
 prRailRita(prRailModell,id);
 try{
  const d=await prLasSida(id);
  if(!aktuell())return;
  if(d.projekt.fel)throw new Error(d.projekt.fel);
  if(d.ko.fel)throw new Error(d.ko.fel);
  const p=d.projekt.data,ko=d.ko.data||[],lr=lageRad(id,d.lage);
  const railIdx=prRailModell?.projekt?.findIndex(x=>x.id===id)??-1;
  const farg=(railIdx>=0&&prRailModell.projekt[railIdx].farg)||prFarg(p,railIdx>=0?railIdx:0);
  const info=await lasStannaIds(ko.filter(r=>r.project_id===id||r.niva==='zeus'));
  if(!aktuell())return;
  beslutStanna=info.stanna;beslutVid=info.vid;beslutLarm=info.larm;beslutBaslinje=info.baslinje;beslutOlast=info.olast;beslutRader=ko;
  const mina=sorteraKo(ko.filter(r=>r.project_id===id));
  const agarIds=new Set(mina.filter(r=>r.kalla==='agarbeslut').map(r=>r.id));
  const agarMap=new Map((await lasAgarbeslutRader([...agarIds])).map(a=>[a.id,a]));
  if(!aktuell())return;
  const per={};for(const s of PR_KEDJA)per[s.id]=[];
  for(const r of mina){
   const steg=prBeslutSteg(r,agarMap.get(r.id));
   (per[steg]||per.bygge).push(r);
  }
  const forl=Array.isArray(d.forlopp.data)?d.forlopp.data[0]:null;
  const budgetText=forl?pfBudgetText(forl,p):null;
  const mandatText=typeof p.mandate==='string'&&p.mandate.trim()?p.mandate.trim().slice(0,140):null;
  const publicerad=!!(forl&&((typeof forl.url==='string'&&forl.url)||forl.bygg_status==='klar'));
  const besok=false; // besöksräkning saknas i förloppsraden; noden visas som senare tills kedjesteg 8 finns
  const antal=lageKant(lr)?lageAntalVantar(lr):mina.length;
  const nuText=lageKant(lr)?(lr.lage==='zeus_arbetar'?lr.nasta_steg:(lr.lage==='pausad'?'Projektet är pausat':null)):null;
  const senast=(d.hand.data||[]).slice(0,5)
   .map(h=>({tid:tid(h.tid||h.skapad_at),text:h.rubrik||h.handelse||h.typ||'Händelse'}));
  farskStampla('projektsida');
  $('vyRubrik').textContent=p.name;
  $('vyBeskrivning').textContent='Projektets kedja och de beslut som väntar på dig.';
  $('vy').innerHTML='<div class="pr-sida">'+prHuvudHtml(p,farg,lr,budgetText,mandatText,antal)
   +'<div class="pr-layout"><div>'+prKedjaHtml(lr,per,publicerad,besok)
   +(mina.length?'':'<p class="dampad">Inga öppna beslut för projektet i kön.</p>')+'</div>'
   +prPanelHtml(lr,nuText,senast)+'</div></div>';
  // Uppdatera rälens badge för just detta projekt utan ny läsning.
  if(prRailModell){
   const rad=prRailModell.projekt.find(x=>x.id===id);
   if(rad){rad.antal=antal;rad.steg=prStegText(lr);prRailRita(prRailModell,id);}
  }
 }catch(e){if(!aktuell())return;$('vy').innerHTML=felRuta(e);}
}
async function vyAllaProjekt(){
 const nr=sekvNy('alla-projekt'),aktuell=()=>sekvAktuell('alla-projekt',nr)&&!(aktuellRutt&&aktuellRutt.id!=='alla-projekt');
 prRailRita(prRailModell,'alla');
 try{
  const [projekt,lage]=await Promise.all([
   las(async()=>{
    const d=await lasTabell(sb.from('board_projects').select('*').order('created_at',{ascending:false}),'Projekten');
    return d.filter(p=>p&&typeof p.id==='string'&&typeof p.name==='string'&&!arArkiverad(p)&&p.status!=='dödad');
   }),
   lasProjektLage()
  ]);
  if(!aktuell())return;
  if(projekt.fel)throw new Error(projekt.fel);
  const lista=projekt.data||[];
  let h='<div class="pr-alla-rutnat">';
  if(!lista.length)h+='<p class="dampad">Inga aktiva projekt ännu. Godkänn en idé så dyker det upp här.</p>';
  else lista.forEach((p,i)=>{
   const lr=lageRad(p.id,lage),farg=prFarg(p,i),antal=lageKant(lr)?lageAntalVantar(lr):null;
   const nu=lageKant(lr)?PR_STATION_IDX[lr.station]:-1;
   h+='<a class="pr-alla-kort" href="#projektsida/'+esc(p.id)+'" style="--pr-farg:'+esc(farg)+'">'
    +'<h3>'+esc(p.name)+'</h3>'
    +'<div class="pr-stegstapel" role="img" aria-label="'+esc(prStegText(lr))+'">'
    +PR_KEDJA.map((_,idx)=>'<i data-klar="'+(nu>=idx?'1':'0')+'"></i>').join('')
    +'</div>'
    +'<p class="dampad">'+esc(prStegText(lr))+' · '+(antal===null?'beslut okänt':(antal===0?'inga beslut':antal+' beslut'))+'</p>'
    +'</a>';
  });
  h+='</div>';
  farskStampla('alla-projekt');
  $('vyRubrik').textContent='Alla projekt';
  $('vyBeskrivning').textContent='En ruta per aktivt projekt med kedjans steg och öppna beslut.';
  $('vy').innerHTML=h;
  // Spegla listan i rälen utan extra källor.
  prRailModell={zeusAntal:prRailModell?.zeusAntal??null,projekt:lista.map((p,i)=>{
   const lr=lageRad(p.id,lage);
   return {id:p.id,name:p.name,slug:p.slug||null,farg:prFarg(p,i),steg:prStegText(lr),antal:lageKant(lr)?lageAntalVantar(lr):null,lr};
  }),fel:false,lastAt:Date.now()};
  prRailRita(prRailModell,'alla');
 }catch(e){if(!aktuell())return;$('vy').innerHTML=felRuta(e);}
}

// Byggda vyer (rutter finns i 10-rutter.js, så nivåordningen global→projekt→zeus består).
BYGGDA.projektsida=(projekt)=>vyProjektsida(projekt);
BYGGDA['alla-projekt']=()=>vyAllaProjekt();

// Hook från Väntar på dig: samma läsning fyller rälen (inga nya bakgrundskällor).
function prRailFranVantarHook(d){
 const m=prRailFranVantar(d);
 if(m)prRailRita(m,prRailAktivFranRutt(aktuellRutt,valtProjekt));
}
// Spegla rälen när bakgrundsslingan för Väntar läser (samma anrop, inga nya källor).
vantarBakgrund=async function(){
 if(vantarBakgrundAvstar())return;
 vantarBakgrundPagar=true;
 const gen=vantarAntalGen;
 let b=null;
 try{
  const d=await vantarLasMedGrans();
  b=vantarBild(d);
  prRailFranVantarHook(d);
 }catch{b=null;prRailRita({zeusAntal:null,projekt:[],fel:true},prRailAktiv);}
 finally{vantarBakgrundPagar=false;}
 if(gen===vantarAntalGen)vantarSatAntal(b);
};
// Öppen flik Väntar: spegla rälen när vyn lästs (ersätter 41c:s BYGGDA.vantar).
BYGGDA.vantar=async function(){
 const nr=sekvNy('vantar'),aktuell=()=>sekvAktuell('vantar',nr)&&!(aktuellRutt&&aktuellRutt.id!=='vantar');
 try{
  const d=await vantarLasMedGrans();
  const b=vantarBild(d);
  if(!sekvAktuell('vantar',nr))return;
  vantarSatAntal(b);
  prRailFranVantarHook(d);
  if(VANTAR_SLINGA)lasStampla(VANTAR_SLINGA);
  if(!aktuell())return;
  farskStampla('vantar');
  $('vy').innerHTML=vantarHtml(b);
 }catch(e){if(!aktuell())return;vantarSatAntal(null);prRailRita({zeusAntal:null,projekt:[],fel:true},prRailAktiv);$('vy').innerHTML=felRuta(e);}
};
// Håll aktiv rad i rälen synkad vid varje ruttbyte.
const _prVisaRutt=visaRutt;
visaRutt=async function(hash,fokus=false){
 await _prVisaRutt(hash,fokus);
 prRailSynkaAktiv();
};
