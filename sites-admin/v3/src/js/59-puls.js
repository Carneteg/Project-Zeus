// ---------- v3: projektpulsen (206) ----------
// En rad per projekt om vad Zeus gör just nu: arbetar, står på tur, väntar på dig, står still, klar eller
// pausad. Raden visas på projektkorten (Hem), överst i Portföljen och överst i varje cellvy. Svaret prövas
// mot kontraktet; kan det inte läsas visas "Okänt", aldrig ett tomt eller påhittat läge.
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
// Lång form för cellen: kort form plus de tre senaste händelserna.
function pulsLang(projektId){
 const r=pulsData?.get(projektId);
 let h='<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><div class="puls-rad">'+pulsKort(projektId)+'</div>';
 if(r&&r.lage==='vantar')h+='<p><a href="#beslut">Öppna beslutskön →</a></p>';
 if(r&&r.senaste.length)h+='<ul class="puls-senaste">'+r.senaste.map(s=>'<li><span class="dampad num">'+esc(pulsKlocka(s.tid))+'</span> '+esc(s.rubrik||'')
  +(s.detalj?' <span class="dampad">· '+esc(s.detalj)+'</span>':'')+(s.kostnad_sek!==null&&Number(s.kostnad_sek)>0?' <span class="dampad">· '+esc(kr(s.kostnad_sek))+'</span>':'')+'</li>').join('')+'</ul>';
 return h+'</section>';
}
// Överst i Portföljen: en rad per projekt.
function pulsLista(){
 if(!pulsData)return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><p class="dampad" role="status">'+esc(pulsFel||'Okänt – pulsen är inte läst')+'</p></section>';
 const rader=[...pulsData.values()];
 if(!rader.length)return '';
 return '<section class="kort puls-kort" aria-label="Just nu"><h2>Just nu</h2><ul class="puls-lista">'
  +rader.map(r=>'<li><a class="chip projekt" href="#projekt/'+esc(r.project_id)+'">'+esc(String(r.projekt).split(':')[0])+'</a><div class="puls-rad">'+pulsKort(r.project_id)+'</div></li>').join('')+'</ul></section>';
}
// Ytan ovanför cellens vyer; tom utanför cellerna.
async function pulsYtaRita(projektId){
 const y=$('pulsYta');if(!y)return;
 if(!projektId){y.hidden=true;y.innerHTML='';return;}
 await lasPuls();
 y.innerHTML=pulsLang(projektId);y.hidden=false;
}
