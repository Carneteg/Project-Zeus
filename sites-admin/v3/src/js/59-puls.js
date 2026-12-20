// ---------- v3: projektpulsen (206) + Just nu (#1110) ----------
// En rad per projekt om vad Zeus gör just nu: arbetar, står på tur, väntar på dig, står still, klar eller
// pausad. Raden visas på projektkorten (Hem), överst i Portföljen och överst i varje cellvy. Svaret prövas
// mot kontraktet; kan det inte läsas visas "Okänt", aldrig ett tomt eller påhittat läge.
// #1110 (Tobias 2026-11-26): rutan Just nu på Arbetsrum/Styrning/Portfölj svarar i ordning:
//  1) väntar något på ägaren? → beslut + svarsknappar (beslutKort, samma anrop som beslutskön)
//  2) annars vem äger nästa steg ur zeus_projektens_lage (aldrig pulsorsaken när läget säger annat)
//  3) ingen data → "okänt"
const PULS_V3={svar:@contract("rpc/zeus_projekt_puls.response.schema.json")};
const PULS_EJ_DRIFT='Okänt – migration 206 är inte i drift';
const PULS_LAGEN={arbetar:['Zeus arbetar','ok'],koar:['Står på tur','lank'],vantar:['Väntar på dig','du'],
 star_still:['Står still','fel'],klar:['Klar','ok'],pausad:['Pausad','dampad']};
let pulsData=null,pulsFel='';
function pulsSaknas(e){const k=String(e?.code||''),m=String(e?.message||'');return k==='42883'||k==='PGRST202'||/does not exist|schema cache/i.test(m);}
async function lasPulsResultat(){
 try{
  const {data,error}=await sb.rpc('zeus_projekt_puls');
  if(error)return {data:null,fel:pulsSaknas(error)?PULS_EJ_DRIFT:'Okänt – pulsen kunde inte läsas'};
  if(!schemaCheck(PULS_V3.svar,data))return {data:null,fel:'Okänt – pulsen följer inte kontraktet'};
  return {data:new Map(data.map(r=>[r.project_id,r])),fel:''};
 }catch{return {data:null,fel:'Okänt – pulsen kunde inte läsas'};}
}
async function lasPuls(){
 const {data,fel}=await lasPulsResultat();
 pulsData=data;
 pulsFel=fel;
 return data;
}
function pulsKlocka(v){if(!v)return '';const d=new Date(v);if(Number.isNaN(d.getTime()))return '';
 const idag=new Date().toLocaleDateString('sv-SE',{timeZone:'Europe/Stockholm'})===d.toLocaleDateString('sv-SE',{timeZone:'Europe/Stockholm'});
 return idag?d.toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm',hour:'2-digit',minute:'2-digit'}):tid(v);}
// Kort form för projektkort: läge, rubrik och en stapel för delarna.
function pulsKort(projektId,{data=pulsData,fel=pulsFel}={}){
 if(!data)return '<span class="puls puls-okand dampad" role="status">'+esc(fel||'Okänt – pulsen är inte läst')+'</span>';
 const r=data.get(projektId);
 if(!r)return '<span class="puls puls-okand dampad" role="status">Okänt – projektet saknas i pulsen</span>';
 const [namn,farg]=PULS_LAGEN[r.lage];
 const delar=r.delar>0?Math.max(0,Math.min(100,Math.round(100*r.klara/r.delar))):0;
 const sedan=pulsKlocka(r.sedan);
 return '<span class="puls puls-'+r.lage+'" role="status"><span class="puls-prick" style="background:var(--'+farg+')"></span><b>'+esc(namn)+'</b> · '+esc(r.rubrik)
  +(r.lage==='arbetar'&&sedan?' · sedan '+esc(sedan):'')+(r.lage==='arbetar'&&r.kostnad_sek!==null?' · '+esc(kr(r.kostnad_sek))+' hittills':'')+'</span>'
  +(r.lage==='star_still'&&r.orsak?'<span class="dampad">Orsak: '+esc(r.orsak)+'</span>':'')
  +(r.lage!=='vantar'&&r.vantande_beslut>0?'<span class="dampad">'+r.vantande_beslut+' beslut väntar på dig</span>':'')
  +(r.delar>0?'<span class="stapel projekt" role="img" aria-label="'+r.klara+' av '+r.delar+' delar klara"><span style="width:'+delar+'%"></span></span><span class="dampad">'+r.klara+' av '+r.delar+' delar klara</span>':'');
}
// #1110: vem/vad Just nu ska säga, utifrån läget (308) — aldrig pulsorsaken när läget finns.
function pulsLageRadHtml(lr){
 if(!lageKant(lr))return '<p class="dampad" role="status" data-jn="okand">'+esc(lageOkandText(lr))+'</p>';
 const sedan=lr.sedan?pulsKlocka(lr.sedan):'';
 if(lr.lage==='zeus_arbetar'){
  return '<p role="status" data-jn="zeus"><b>Zeus arbetar:</b> '+esc(lr.nasta_steg||'Zeus arbetar')
   +(sedan?' <span class="dampad">· sedan '+esc(sedan)+'</span>':'')+'</p>';
 }
 if(lr.lage==='pausad'){
  return '<p role="status" data-jn="pausad"><b>Pausad.</b>'+(lr.nasta_steg?' '+esc(lr.nasta_steg):'')+'</p>';
 }
 if(lr.lage==='klar'){
  return '<p role="status" data-jn="klar"><b>Klar.</b>'+(lr.nasta_steg?' '+esc(lr.nasta_steg):'')+'</p>';
 }
 // Fastnat / blockerad / väntar utan beslutsposter: säg vem och varför ur läget.
 const vem=LAGE_VEM[lr.vem]||lr.vem||'okänt';
 const orsak=lr.varfor||lr.nasta_steg||'orsak okänd';
 return '<p role="status" data-jn="fastnat"><b>Fastnat:</b> '+esc(orsak)
  +' · ligger hos '+esc(vem)+(sedan?' sedan '+esc(sedan):'')+'</p>';
}
// Beslutskällor som får Ja/Nej via beslutKort (samma som beslutskön).
const PULS_BESLUT_KALLOR=new Set(['agarbeslut','ide','bestallning','eskalering','budget','leveranssteg','styrelse','godkannande']);
function pulsBeslutFranKo(ko,projektId){
 return (ko||[]).filter(r=>r&&(!projektId||r.project_id===projektId)&&PULS_BESLUT_KALLOR.has(r.kalla));
}
// Beslut i Just nu: äldsta först, knappar via beslutKort (samma svarsväg som beslutskön).
function pulsBeslutHtml(koRader,pid){
 if(!koRader.length)return '';
 const sorterade=[...koRader].sort((a,b)=>String(a.skapad_at||'').localeCompare(String(b.skapad_at||'')));
 const forsta=sorterade[0],rest=sorterade.length-1;
 let h='<div class="jn-beslut" data-jn="beslut">'+beslutKort(forsta);
 if(rest>0)h+='<p class="dampad"><a href="#beslut">+'+rest+' till i beslutskön</a></p>';
 else h+='<p class="dampad"><a href="#beslut">Öppna beslutskön →</a></p>';
 return h+'</div>';
}
// Lång form för cellen (#1110): beslut → läge → okänt. Pulsens detaljer får ligga under, aldrig styra orsaken.
// opts med nyckeln lageRad (även null/undefined) aktiverar #1110-ordningen; utan opts behålls äldre pulsrad.
function pulsSammaSida(href){
 if(typeof location==='undefined'||typeof tolkaHash!=='function')return false;
 const a=tolkaHash(location.hash),b=tolkaHash(href);
 return !!a?.rutt&&a.rutt===b?.rutt&&(a.projekt||null)===(b.projekt||null);
}
function pulsLang(projektId,opts){
 const harLage=!!opts&&Object.prototype.hasOwnProperty.call(opts,'lageRad');
 const lr=harLage?opts.lageRad:undefined,ko=harLage?(opts.ko||[]):[];
 let h='<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2>';
 if(harLage){
  const dig=lageDig(lr);
  if(dig===null){
   h+='<p class="dampad" role="status" data-jn="okand">'+esc(lageOkandText(lr))+'</p>';
  }else if(dig.length){
   // Beslutsposter från kön (agarbeslut/ide/…) med knappar; övriga (ärende/nasta_steg) som länkad rad.
   const beslutFranKo=pulsBeslutFranKo(ko,projektId);
   if(beslutFranKo.length&&typeof beslutKort==='function'){
    h+=pulsBeslutHtml(beslutFranKo,projektId);
   }else{
    const forsta=dig[0],rest=dig.length-1,href=lageVantarHref(forsta,projektId);
    // En länk till sidan du redan står på gör ingenting (Tobias 2026-12-20): den visas då inte.
    // Rutt och projekt jämförs, inte texten: #projekt/<id> och #projekt/<id>/arbetsrum är samma sida.
    const harDar=pulsSammaSida(href);
    h+='<p role="status" data-jn="vantar"><b>Väntar på dig:</b> '+esc(lageVantarText(forsta))+'</p>'
     +((!harDar||rest>0)?'<p>'+(harDar?'':'<a href="'+href+'">Öppna →</a>')
     +(rest>0?(harDar?'':' · ')+'<a href="#beslut">+'+rest+' till</a>':'')+'</p>':'');
   }
  }else{
   h+=pulsLageRadHtml(lr);
  }
 }else{
  // Bakåtkompat: utan läge (äldre anrop/tester) behåll pulsraden.
  h+='<div class="puls-rad">'+pulsKort(projektId)+'</div>';
  const r=pulsData?.get(projektId);
  if(r&&r.lage==='vantar')h+='<p><a href="#beslut">Öppna beslutskön →</a></p>';
 }
 const r=pulsData?.get(projektId);
 if(r&&r.senaste&&r.senaste.length)h+='<ul class="puls-senaste">'+r.senaste.map(s=>'<li><span class="dampad num">'+esc(pulsKlocka(s.tid))+'</span> '+esc(s.rubrik||'')
  +(s.detalj?' <span class="dampad">· '+esc(s.detalj)+'</span>':'')+(s.kostnad_sek!==null&&Number(s.kostnad_sek)>0?' <span class="dampad">· '+esc(kr(s.kostnad_sek))+'</span>':'')+'</li>').join('')+'</ul>';
 return h+'</section>';
}
// Överst i Portföljen: en rad per projekt, styrt av läget (#1110) när det finns. ko = beslutsko för knappar.
function pulsLista(lageKarta,ko){
 const karta=lageKarta!==undefined?lageKarta:lageData;
 const koRader=Array.isArray(ko)?ko:[];
 if(karta){
  const rader=[...karta.values()].filter(r=>lageKant(r));
  if(!rader.length)return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><p class="dampad" role="status" data-jn="okand">okänt</p></section>';
  return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><ul class="puls-lista">'
   +rader.map(r=>{
    const dig=lageDig(r)||[];
    let rad;
    if(dig.length){
     const beslutFranKo=pulsBeslutFranKo(koRader,r.project_id);
     if(beslutFranKo.length&&typeof beslutKort==='function')rad=pulsBeslutHtml(beslutFranKo,r.project_id);
     else rad='<b>Väntar på dig:</b> '+esc(lageVantarText(dig[0]))+(dig.length>1?' · +'+(dig.length-1)+' till':'')
      +' <a href="'+lageVantarHref(dig[0],r.project_id)+'">Öppna →</a>';
    }else if(r.lage==='zeus_arbetar')rad='<b>Zeus arbetar:</b> '+esc(r.nasta_steg||'Zeus arbetar');
    else if(r.lage==='pausad')rad='<span data-jn="pausad"><b>Pausad.</b>'+(r.nasta_steg?' '+esc(r.nasta_steg):'')+'</span>';
    else if(r.lage==='klar')rad='<span data-jn="klar"><b>Klar.</b>'+(r.nasta_steg?' '+esc(r.nasta_steg):'')+'</span>';
    else rad='<span data-jn="fastnat"><b>Fastnat:</b> '+esc(r.varfor||r.nasta_steg||'orsak okänd')+' · '+esc(LAGE_VEM[r.vem]||r.vem||'okänt')+'</span>';
    return '<li><a class="chip projekt" href="#projekt/'+esc(r.project_id)+'/arbetsrum">'+esc(String(r.projekt||'Projekt').split(':')[0])+'</a><div class="puls-rad" data-jn="portfolj">'+rad+'</div></li>';
   }).join('')+'</ul></section>';
 }
 if(!pulsData)return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><p class="dampad" role="status" data-jn="okand">'+esc(pulsFel||'Okänt – pulsen är inte läst')+'</p></section>';
 const rader=[...pulsData.values()];
 // Aldrig tomt: saknas rader → okänt (samma som när läget saknas).
 if(!rader.length)return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><p class="dampad" role="status" data-jn="okand">okänt</p></section>';
 return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><ul class="puls-lista">'
  +rader.map(r=>'<li><a class="chip projekt" href="#projekt/'+esc(r.project_id)+'">'+esc(String(r.projekt).split(':')[0])+'</a><div class="puls-rad">'+pulsKort(r.project_id)+'</div></li>').join('')+'</ul></section>';
}
// Ytan ovanför cellens vyer; tom utanför cellerna. #1110: läs läge + beslutsko före ritning.
async function pulsYtaRita(projektId){
 const y=$('pulsYta');if(!y)return;
 if(!projektId){y.hidden=true;y.innerHTML='';return;}
 await Promise.all([lasPuls(),lasProjektLage()]);
 const lr=lageRad(projektId);
 let ko=[];
 try{ko=(await lasBeslutsko()).filter(r=>r&&r.project_id===projektId);}catch{ko=[];}
 if(ko.length&&typeof lasStannaIds==='function'){
  try{await lasStannaIds(ko);}catch{/* Ja-texter saknas → beslutKort visar vad den kan */}
 }
 y.innerHTML=pulsLang(projektId,{lageRad:lr,ko});y.hidden=false;
}
