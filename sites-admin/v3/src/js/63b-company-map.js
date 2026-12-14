// ---------- v3: Company map (K6, Zeus roller per projekt) ----------
// Tobias 2026-11-29: "jag vill ha en company map med vad all mina agenter gör". Organisationsschema: Tobias överst,
// en ruta per projekt med projektledaren (C7), under den de delade rollerna (utvecklare, QA, granskare, drift, PM, EM).
// Bara Zeus egna roller, inte Claude, Cursor eller Codex.
// Källan är roll-loggen zeus_rollhandelse (migration 375, byggplanen C11). Kommandobryggan läser den som authenticated
// med ägarens läspolicy (zeus_rollhandelse_agare). vad och varfor visas ordagrant: klienten skriver aldrig om, kortar
// eller gissar text. Ingen rad = "Inget just nu". Finns tabellen inte (375 är inte i drift) visas
// "Roll-loggen är inte i drift än" i stället för ett fel. Projektlistan är densamma som Alla projekt läser
// (board_projects utan arkiverade och avvecklade). Ingen ny databaskod.
const RK_TABELL='zeus_rollhandelse';
const RK_KOLUMNER='id,projekt_id,roll,vad,varfor,status,belagg,nasta_steg,tid,kalla';
const RK_GRANS=1000;
const RK_INTE_I_DRIFT='Roll-loggen är inte i drift än';
const RK_LASFEL='Roll-loggen kunde inte läsas.';
const RK_TOM='Inget just nu';
const RK_INTE_BYGGD='Inte byggd';
// roll är värdet i zeus_rollhandelse.roll (375). Projektledaren har ingen roll i loggen än (C7).
// byggd följer byggplanen 29/11: utvecklaren är molnbygget (cloud/projektpr.py) och granskaren är 373 i drift.
// Projektledaren (C7), QA (C13), drift (C10), PM och EM är inte byggda. Ändras när rollerna byggs.
const RK_LEDARE={id:'projektledare',roll:null,namn:'Projektledare',byggd:false,uppgift:'Byggplanen C7'};
const RK_ROLLER=[
 {id:'utvecklare',roll:'utvecklare',namn:'Utvecklare',byggd:true},
 {id:'qa',roll:'qa',namn:'QA',byggd:false,uppgift:'Byggplanen C13'},
 {id:'granskare',roll:'granskare',namn:'Granskare',byggd:true},
 {id:'drift',roll:'drift',namn:'Drift',byggd:false,uppgift:'Byggplanen C10'},
 {id:'pm',roll:'pm',namn:'PM',byggd:false,uppgift:'Efter C13 i planen'},
 {id:'em',roll:'em',namn:'EM',byggd:false,uppgift:'Efter C13 i planen'}
];
// Tabellens tillåtna värden (375, 417 lägger till supportagent och supportchef), så att en rad i fel form aldrig visas som om den vore rätt.
const RK_ROLLVARDEN=new Set(['pm','em','utvecklare','qa','granskare','drift','ekonomi','supportagent','supportchef']);
const RK_STATUS={planerad:['Planerad',''],pagar:['Pågår','moln'],klar:['Klar','projekt'],hinder:['Hinder','fel']};
const RK_KALLA={roll:'rollen',byggorder:'byggordern',granskning:'granskningen',rokprov:'rökprovet'};
// Var belägget går att se när det inte är en adress: vyn som visar källan (kalla är ett fast värde, inte text).
const RK_BELAGG_VY={byggorder:'#bygge-moln',rokprov:'#bygge-moln',granskning:'#granskning-pr'};

// Tabellen saknas (375 är inte i drift): PostgRESTs "finns inte i schemat" eller Postgres "relation finns inte".
function rkSaknas(error){
 const kod=String(error?.code||'');
 if(kod==='PGRST205'||kod==='42P01')return true;
 const txt=String(error?.message||'');
 return txt.includes(RK_TABELL)&&/does not exist|schema cache|could not find/i.test(txt);
}
// Samma regel som 375: char_length räknar tecken (inte UTF-16-enheter, så emoji räknas som ett) och btrim tar bara
// vanliga mellanslag. En rad som 375 godtar godtas alltså alltid här.
const rkTecken=v=>[...v].length;
const rkText=(v,krav)=>typeof v==='string'?rkTecken(v)<=200&&v.replace(/^ +| +$/g,'')!=='':(!krav&&v===null);
// En rad som går att knyta till en ruta (projekt och känd roll), också när resten av raden har fel form.
const rkPlacerbar=r=>!!r&&typeof r==='object'&&typeof r.projekt_id==='string'&&RK_ROLLVARDEN.has(r.roll);
function rkRadOk(r){
 return !!r&&typeof r==='object'&&Number.isInteger(r.id)&&typeof r.projekt_id==='string'&&RK_ROLLVARDEN.has(r.roll)
  &&rkText(r.vad,true)&&rkText(r.varfor,true)&&Object.hasOwn(RK_STATUS,r.status)&&rkText(r.belagg,false)
  &&rkText(r.nasta_steg,false)&&typeof r.tid==='string'&&!Number.isNaN(Date.parse(r.tid))&&Object.hasOwn(RK_KALLA,r.kalla);
}
// {lage:'ok'|'saknas'|'fel', rader, fullt}. fullt: gränsen nåddes, så äldre rader kan saknas i urvalet.
// Läsfel för hela vyn bara när anropet misslyckas eller svaret inte är en lista. En rad i fel form märker bara sin
// egen ruta (rkSenaste); en rad som inte går att knyta till en ruta räknas i en egen rad överst.
async function rkLasLogg(ids){
 if(!ids.length)return {lage:'ok',rader:[],fullt:false};
 try{
  const {data,error}=await sb.from(RK_TABELL).select(RK_KOLUMNER).in('projekt_id',ids)
   .order('tid',{ascending:false}).order('id',{ascending:false}).limit(RK_GRANS);
  if(error)return {lage:rkSaknas(error)?'saknas':'fel',rader:[],fullt:false};
  if(!Array.isArray(data))return {lage:'fel',rader:[],fullt:false};
  return {lage:'ok',rader:data,fullt:data.length>=RK_GRANS};
 }catch{return {lage:'fel',rader:[],fullt:false};}
}
// Per projekt och roll: den senaste giltiga raden (rad), om den senaste raden alls har fel form (senastFel) och hur
// många rader i rutan som har fel form (felAntal). Frågan sorterar redan; sorteringen här gör funktionen robust mot
// osorterad indata. En rad utan giltig tid eller id räknas som senast, så att ett fel aldrig döljs av en äldre rad.
function rkSenaste(rader){
 const m=new Map();
 const t=r=>{const x=typeof r.tid==='string'?Date.parse(r.tid):NaN;return Number.isNaN(x)?Infinity:x;};
 const n=r=>Number.isInteger(r.id)?r.id:Infinity;
 const sorterade=rader.filter(rkPlacerbar).sort((a,b)=>(t(b)-t(a))||(n(b)-n(a))||0);
 for(const r of sorterade){
  const k=r.projekt_id+'|'+r.roll,ok=rkRadOk(r);
  let c=m.get(k);
  if(!c){c={rad:null,senastFel:!ok,felAntal:0};m.set(k,c);}
  if(!ok)c.felAntal++;
  else if(!c.rad)c.rad=r;
 }
 return m;
}
const RK_RADFEL='En rad kunde inte läsas.';
function rkBelaggHref(r){
 const b=r.belagg;
 if(/^https:\/\/[^\s]+$/.test(b)){try{const u=new URL(b);if(u.protocol==='https:')return u.href;}catch{/* ingen adress */}}
 return RK_BELAGG_VY[r.kalla]||'#projekt/'+r.projekt_id+'/arbetsrum';
}
function rkBelaggHtml(r){
 if(r.belagg===null)return '<span class="rk-belagg dampad">Belägg: '+RK_TOM+'</span>';
 const href=rkBelaggHref(r),extern=/^https:/.test(href);
 return '<a class="rk-belagg" href="'+esc(href)+'"'+(extern?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(r.belagg)+'</a>';
}
function rkFalt(etikett,klass,text){
 return '<div><dt>'+esc(etikett)+'</dt><dd class="'+klass+(text===null?' dampad':'')+'">'+esc(text===null?RK_TOM:text)+'</dd></div>';
}
function rkRutaHtml(def,p,cell,logg){
 const rad=cell&&!cell.senastFel?cell.rad:null,radfel=!!cell&&cell.felAntal>0;
 const inte=!def.byggd;
 let h='<article class="rk-ruta'+(inte?' rk-inte-byggd':'')+'" data-roll="'+esc(def.id)+'" aria-label="'+esc(def.namn+' · '+p.name)+'">'
  +'<header><h4>'+esc(def.namn)+'</h4><span class="rk-projektnamn">'+esc(p.name)+'</span>'
  +(inte?'<span class="chip rk-inte-chip">'+RK_INTE_BYGGD+'</span>':'')+'</header>';
 if(inte&&def.uppgift)h+='<p class="rk-uppgift dampad">'+esc(def.uppgift)+'</p>';
 if(!def.roll)return h+'</article>';
 if(logg.lage==='saknas')return h+'<p class="rk-lage dampad">'+RK_INTE_I_DRIFT+'</p></article>';
 if(logg.lage==='fel')return h+'<p class="rk-lage dampad" role="alert">'+RK_LASFEL+'</p></article>';
 // Den senaste raden har fel form: rutan säger det, och visar ingen äldre rad som om den vore aktuell.
 if(cell&&cell.senastFel)return h+'<p class="rk-lage rk-radfel" role="status">'+RK_RADFEL+'</p></article>';
 // En roll som inte är byggd och saknar rader visar bara att den inte är byggd.
 if(inte&&!rad)return h+'</article>';
 h+='<dl class="rk-falt">'+rkFalt('Gör nu','rk-vad',rad?rad.vad:null)+rkFalt('Varför','rk-varfor',rad?rad.varfor:null)+'</dl>';
 if(rad){
  const [st,chip]=RK_STATUS[rad.status];
  h+='<p class="rk-meta"><span class="chip '+chip+'">'+esc(st)+'</span><time datetime="'+esc(rad.tid)+'">'+esc(tid(rad.tid))+'</time>'
   +rkBelaggHtml(rad)+'</p>';
  if(inte)h+='<p class="rk-kalla dampad">Raden skrevs av '+esc(RK_KALLA[rad.kalla])+', inte av en byggd roll.</p>';
 }
 if(radfel)h+='<p class="rk-lage rk-radfel" role="status">'+RK_RADFEL+'</p>';
 return h+'</article>';
}
function rkProjektHtml(p,senaste,logg){
 const cell=d=>d.roll?senaste.get(p.id+'|'+d.roll)||null:null;
 const byggda=RK_ROLLER.filter(d=>d.byggd),inte=RK_ROLLER.filter(d=>!d.byggd);
 return '<section class="rk-gren" data-projekt="'+esc(p.id)+'" aria-label="'+esc(p.name)+'">'
  +'<h3><a href="#projektsida/'+esc(p.id)+'">'+esc(p.name)+'</a></h3>'
  +'<div class="rk-ledare">'+rkRutaHtml(RK_LEDARE,p,null,logg)+'</div>'
  +'<div class="rk-delade" aria-label="Delade roller"><p class="rk-grupp">Delade roller</p>'
  +byggda.map(d=>rkRutaHtml(d,p,cell(d),logg)).join('')+'</div>'
  +'<div class="rk-ej-byggda" aria-label="Inte byggda roller"><p class="rk-grupp">Inte byggda</p>'
  +inte.map(d=>rkRutaHtml(d,p,cell(d),logg)).join('')+'</div>'
  +'</section>';
}
function rkSchemaHtml(projekt,logg){
 const senaste=logg.lage==='ok'?rkSenaste(logg.rader):new Map();
 let h='<div class="rk-schema">'
  +'<div class="rk-topp"><div class="rk-agare"><strong>Tobias</strong><span>Ägare</span></div></div>';
 if(logg.lage==='saknas')h+='<p class="rk-banner" role="status">'+RK_INTE_I_DRIFT+' (migration 375, byggplanen C11).</p>';
 else if(logg.lage==='fel')h+='<p class="rk-banner rk-banner-fel" role="alert">'+RK_LASFEL+'</p>';
 else if(logg.rader.some(r=>!rkPlacerbar(r))){
  const x=logg.rader.filter(r=>!rkPlacerbar(r)).length;
  h+='<p class="rk-banner" role="status">'+x+(x===1?' rad':' rader')+' i roll-loggen kunde inte knytas till ett projekt och en roll.</p>';
 }
 if(logg.lage==='ok'&&logg.fullt)h+='<p class="rk-banner" role="status">Ofullständigt urval: de senaste '+RK_GRANS+' raderna lästes. En roll utan rad kan ha äldre rader.</p>';
 if(!projekt.length)h+='<p class="dampad">Inga aktiva projekt ännu.</p>';
 else h+='<div class="rk-projekt">'+projekt.map(p=>rkProjektHtml(p,senaste,logg)).join('')+'</div>';
 return h+'</div>';
}
async function vyCompanyMap(){
 const nr=sekvNy('company-map'),aktuell=()=>sekvAktuell('company-map',nr)&&!(aktuellRutt&&aktuellRutt.id!=='company-map');
 try{
  const projekt=await lasTabell(sb.from('board_projects').select('*').order('created_at',{ascending:false}),'Projekten');
  const lista=projekt.filter(p=>p&&typeof p.id==='string'&&typeof p.name==='string'&&!arArkiverad(p)&&p.status!=='dödad');
  const logg=await rkLasLogg(lista.map(p=>p.id));
  if(!aktuell())return;
  farskStampla('company-map');
  $('vy').innerHTML=rkSchemaHtml(lista,logg);
 }catch(e){if(!aktuell())return;$('vy').innerHTML=felRuta(e);}
}
BYGGDA['company-map']=()=>vyCompanyMap();
