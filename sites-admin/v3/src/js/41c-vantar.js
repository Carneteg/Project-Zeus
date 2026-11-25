// ---------- v3: Väntar på dig ----------
// Tobias 2026-11-25: "jag önskar att i zeus så stod en flik där saker och ting väntar på beslut från mig, då glömmer
// jag itne det", och på frågan om fliken: "Ja väntar fliken". En flik som samlar allt som väntar på ägaren: antal
// överst, sedan en rad per sak med vad, sedan när, vad han ska göra och en länk.
// Bara läsning ur befintliga vyer och tabeller med ägarens inloggning (RLS). Inga nya skrivvägar: knapparna leder
// till platserna där frågan redan besvaras (Beslutskön, Idéer, Styrning, PR:en). Ingen GitHub-token i sidan.
// Källor:
//  1. zeus_beslutsko (192): ägarfrågor, idéer som väntar på godkännande, bygggodkännanden, eskaleringar, budget,
//     leveranssteg, styrelsen och agenternas godkännanden. Ägarfrågornas Ja/Nej-texter ur zeus_agarbeslut.
//  2. zeus_byggplaner (185) i förslag, senaste versionen per projekt, som ingen ägarfråga i kön pekar på.
//  3. zeus_pagar_nu typ drift: en mergad migration som väntar på ditt drift-ja.
//  4. zeus_arbetslage (147): PR:er och steg där arbetsläget säger att du är ansvarig (synkat från GitHub på servern).
//  5. zeus_arende: ägarens öppna ärenden (308:s urval).
// PR:er på C-listan som arbetsläget inte har stämt av mot dig har ingen serverkälla än; de visas som okända,
// aldrig som noll. Mandattillägg (334) har inget väntande läge: ägaren lägger dem själv i Styrning.
// Okänt är aldrig noll: en källa som inte kan läsas räknas inte, och antalet blir "minst N".
const VANTAR_MAX=500,VANTAR_SYNK_MAX_MS=3*3600000;
const VANTAR_KALLOR=[['ko','Beslutskön'],['byggplan','Byggplaner i förslag'],['drift','Drift-ja för migrationer'],['arbete','PR:er och steg (arbetsläget)'],['arende','Dina öppna ärenden']];
const VANTAR_PR_RE=/^https:\/\/github\.com\/Carneteg\/Project-Zeus\/pull\/([0-9]+)$/;
let vantarSenast=null; // senaste beräknade antal: {n, kant}
const vantarUUID=v=>typeof v==='string'&&UUID_RE.test(v);
async function vantarLasTabell(namn,fraga,giltig){
 try{
  const {data,error}=await fraga();
  if(error||!Array.isArray(data))throw new Error();
  if(data.length>VANTAR_MAX)return {fel:namn+': fler än '+VANTAR_MAX+' rader, listan är inte fullständig'};
  if(!data.every(r=>r&&typeof r==='object'&&giltig(r)))return {fel:namn+': en rad följer inte det väntade formatet'};
  return {data};
 }catch{return {fel:namn+' kunde inte läsas'};}
}
// Läser alla källor parallellt. Varje källa är {data} eller {fel}; en källa som fallerar stoppar inte de andra.
async function vantarLas(){
 const ko=await las(lasBeslutsko);
 const agarIds=(ko.data||[]).filter(r=>r.kalla==='agarbeslut').map(r=>r.id);
 const [agar,planer,projekt,drift,arbete,arende]=await Promise.all([
  lasAgarbeslutRaderFel(agarIds),
  vantarLasTabell('Byggplanerna',()=>sb.from('zeus_byggplaner').select('id,project_id,version,status,total_sek,created_at').order('created_at',{ascending:false}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&vantarUUID(r.project_id)&&Number.isInteger(r.version)&&typeof r.status==='string'),
  vantarLasTabell('Projektnamnen',()=>sb.from('board_projects').select('id,name').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)),
  vantarLasTabell('Driftläget',()=>sb.from('zeus_pagar_nu').select('*').eq('typ','drift').limit(VANTAR_MAX+1),r=>schemaCheck(HEM_PAGAR_SCHEMA,r)),
  vantarLasTabell('Arbetsläget',()=>sb.from('zeus_arbetslage').select('*').eq('ansvarig','tobias').order('ordning').limit(VANTAR_MAX+1),
   r=>typeof r.nyckel==='string'&&['pr','steg'].includes(r.typ)&&typeof r.lage==='string'&&typeof r.sak==='string'&&typeof r.synkad_at==='string'),
  vantarLasTabell('Ärendena',()=>sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('ansvarig','agaren').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&typeof r.rubrik==='string')
 ]);
 return {ko,agar,planer,projekt,drift,arbete,arende,lastAt:Date.now()};
}
// Var frågan besvaras i dag (samma platser som Beslutskön länkar till).
function vantarKoAtgard(r,a){
 if(r.kalla==='agarbeslut'){
  const pr=Number.isInteger(a?.pr_nummer)&&a.pr_nummer>0?a.pr_nummer:null;
  return {text:'Läs frågan och svara Ja eller Nej i Beslutskön.'+(a?.typ==='drift_migration'?' Ett ja här gäller bara frågan, inte drift-ja i DRIFT_JA.json.':''),
   lankar:[{text:'Svara i Beslutskön',url:'#beslut',knapp:true}].concat(pr?[{text:'PR #'+pr,url:'https://github.com/Carneteg/Project-Zeus/pull/'+pr}]:[])};
 }
 if(r.kalla==='leveranssteg'&&vantarUUID(r.project_id))return {text:'Godkänn eller ändra steget i projektets Styrning.',lankar:[{text:'Öppna Styrning',url:'#projekt/'+r.project_id+'/styrning',knapp:true}]};
 if(r.kalla==='ide')return {text:'Godkänn eller avslå idén under Idéer.',lankar:[{text:'Öppna Idéer',url:'#ideer',knapp:true}]};
 const plats=GAMMAL_PLATS[r.kalla];
 if(plats)return {text:'Svara där frågan besvaras i dag.',lankar:[{text:plats.startsWith('/')?'Svara i nuvarande sida':'Öppna',url:plats,knapp:true}]};
 return {text:'Läs underlaget och svara i Beslutskön.',lankar:[{text:'Svara i Beslutskön',url:'#beslut',knapp:true}]};
}
// Ren funktion: källorna in, raderna och antalet ut. Testas i test-v3-vantar.cjs.
function vantarBild(k,nu=Date.now()){
 const rader=[],kallor={},text=v=>typeof v==='string'?v.trim():'';
 const satt=(id,ok,antal,not)=>{kallor[id]={ok,antal:ok?antal:null,not:not||''};};
 // 1. Beslutskön, med ägarfrågornas texter. Kan frågornas detaljer inte läsas visas raderna ändå, utan Ja/Nej-texter.
 const agar=new Map(),agarFel=!!k.agar?.fel;
 for(const a of k.agar?.rader||[])if(a&&vantarUUID(a.id))agar.set(a.id,a);
 const koPr=new Set(),koMig=new Set(),koPlan=new Set(),koBunt=new Set();
 if(k.ko?.fel||!Array.isArray(k.ko?.data))satt('ko',false,null,k.ko?.fel||'Beslutskön kunde inte läsas');
 else{
  for(const r of k.ko.data){
   const a=agar.get(r.id);
   if(a){
    if(Number.isInteger(a.pr_nummer))koPr.add(a.pr_nummer);
    if(a.migration!=null&&String(a.migration).trim())koMig.add(String(Number(a.migration)||a.migration).trim());
    if(vantarUUID(a.byggplan_id))koPlan.add(a.byggplan_id);
    if(typeof a.bunt==='string')koBunt.add(a.bunt);
   }
   const atgard=vantarKoAtgard(r,a);
   rader.push({id:'ko-'+r.id,kalla:KALLA[r.kalla]||r.kalla,niva:r.niva,projekt:r.projekt?String(r.projekt).split(':')[0]:null,
    rubrik:r.rubrik,beskrivning:text(r.beskrivning),prioritet:r.prioritet,tid:r.skapad_at,forfaller:r.forfaller_at,belopp:r.belopp_sek,
    gor:atgard.text,ja:text(a?.vid_ja),nej:text(a?.vid_nej),lankar:atgard.lankar});
  }
  satt('ko',true,k.ko.data.length,agarFel?'Ägarfrågornas Ja/Nej-texter kunde inte läsas; Beslutskön visar hela frågan.':'');
 }
 const koKand=!k.ko?.fel&&Array.isArray(k.ko?.data)&&!agarFel;
 // 2. Byggplaner i förslag: senaste versionen per projekt, utan fråga i kön. Utan läsbar kö kan dubbletter inte uteslutas.
 const namn=new Map((k.projekt?.data||[]).map(p=>[p.id,typeof p.name==='string'?p.name.split(':')[0]:null]));
 if(k.planer?.fel||!Array.isArray(k.planer?.data))satt('byggplan',false,null,k.planer?.fel||'Byggplanerna kunde inte läsas');
 else if(!koKand)satt('byggplan',false,null,'Kön eller ägarfrågorna kunde inte läsas, så det går inte att se vilka planer som redan har en fråga');
 else{
  const hogst=new Map();
  for(const p of k.planer.data)if(!hogst.has(p.project_id)||p.version>hogst.get(p.project_id))hogst.set(p.project_id,p.version);
  const forslag=k.planer.data.filter(p=>p.status==='forslag'&&p.version===hogst.get(p.project_id)&&!koPlan.has(p.id));
  for(const p of forslag)rader.push({id:'plan-'+p.id,kalla:'Byggplan',niva:'projekt',projekt:namn.get(p.project_id)||'Projekt med okänt namn',
   rubrik:'Byggplan version '+p.version+' väntar på godkännande',beskrivning:p.total_sek!=null?'Planen är på '+kr(p.total_sek)+'.':'',prioritet:'normal',tid:p.created_at,
   gor:'Ingen fråga i beslutskön pekar på planen ännu. Läs planen i projektets Styrning; godkännandet görs i Beslutskön när frågan finns.',
   lankar:[{text:'Öppna Styrning',url:'#projekt/'+p.project_id+'/styrning',knapp:true}]});
  satt('byggplan',true,forslag.length,k.projekt?.fel?'Projektnamnen kunde inte läsas.':'');
 }
 // 3. Drift-ja: bara "väntar på ditt ja" (inte "godkänd och väntar på installation"). En fråga i kön om samma
 // migration räknas inte två gånger.
 if(k.drift?.fel||!Array.isArray(k.drift?.data))satt('drift',false,null,k.drift?.fel||'Driftläget kunde inte läsas');
 else{
  const vantar=k.drift.data.filter(r=>/väntar på ditt ja/i.test(r.rubrik||'')&&!(koKand&&koMig.has(String(r.nummer))));
  for(const r of vantar)rader.push({id:'drift-'+r.nummer,kalla:'Drift-ja',niva:'zeus',projekt:null,rubrik:r.rubrik,beskrivning:'',prioritet:'normal',tid:r.uppdaterad_at,
   gor:'Läs migrationens SQL och svara i chatten: "ja '+r.nummer+' <de första 8 tecknen i SQL-filens sha256>". Ja:et förs in i DRIFT_JA.json.',
   lankar:[{text:'DRIFT_JA.json',url:'https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/DRIFT_JA.json'}]});
  const senast=k.drift.data.reduce((m,r)=>String(r.kalla_at||'')>m?String(r.kalla_at):m,'');
  satt('drift',true,vantar.length,senast?'Rapporterat '+tid(senast)+'.':'');
 }
 // 4. Arbetsläget: PR:er och steg där du är ansvarig och som inte är klara. En PR med en fråga i kön står redan där.
 if(k.arbete?.fel||!Array.isArray(k.arbete?.data))satt('arbete',false,null,k.arbete?.fel||'Arbetsläget kunde inte läsas');
 else{
  const ar=k.arbete.data.filter(r=>r.ansvarig==='tobias'&&r.lage!=='klar'&&(r.typ!=='pr'||['oppen','utkast'].includes(r.pr_lage))&&!(r.typ==='pr'&&koKand&&koPr.has(r.pr)));
  for(const r of ar){
   const m=VANTAR_PR_RE.exec(String(r.lank||'')),pr=r.typ==='pr'&&m&&Number(m[1])===r.pr?r.lank:null;
   const steg=r.typ!=='pr'&&/^https:\/\/github\.com\/Carneteg\/Project-Zeus\//.test(String(r.lank||''))?r.lank:null;
   rader.push({id:'arbete-'+r.nyckel,kalla:r.typ==='pr'?'PR':'Steg',niva:'zeus',projekt:null,rubrik:(r.typ==='pr'?'#'+r.pr+' · ':'')+r.sak,beskrivning:text(r.vantar_pa)?'Väntar på: '+text(r.vantar_pa):'',
    prioritet:'normal',tid:r.andrad_at||r.synkad_at,gor:text(r.nasta)||'Läs underlaget och ta nästa steg.',
    lankar:pr?[{text:'Öppna PR #'+r.pr,url:pr,knapp:true}]:steg?[{text:'Öppna',url:steg,knapp:true}]:[]});
  }
  const senast=k.arbete.data.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
  const gammal=!senast||!(nu-Date.parse(senast)<=VANTAR_SYNK_MAX_MS);
  satt('arbete',true,ar.length,(senast?'Synkat från GitHub '+tid(senast)+'.':'Ingen synktid.')+(gammal&&k.arbete.data.length?' Inaktuellt: synken är äldre än tre timmar.':''));
 }
 // 5. Ägarens öppna ärenden. Ett ärende som speglas av en fråga i kön (bunt utredning269:<id>) räknas inte två gånger.
 if(k.arende?.fel||!Array.isArray(k.arende?.data))satt('arende',false,null,k.arende?.fel||'Ärendena kunde inte läsas');
 else{
  const ar=k.arende.data.filter(a=>a.ansvarig==='agaren'&&['oppen','pagar'].includes(a.status)&&!(koKand&&koBunt.has('utredning269:'+a.id)));
  for(const a of ar)rader.push({id:'arende-'+a.id,kalla:'Ärende',niva:vantarUUID(a.project_id)?'projekt':'zeus',projekt:vantarUUID(a.project_id)?namn.get(a.project_id)||null:null,
   rubrik:a.rubrik,beskrivning:'',prioritet:'normal',tid:a.skapad_at||a.senast_sedd_at,gor:text(a.nasta_atgard)||'Läs ärendet och ta nästa steg.',
   lankar:vantarUUID(a.project_id)?[{text:'Öppna Arbetsrum',url:'#projekt/'+a.project_id+'/arbetsrum',knapp:true}]:[]});
  satt('arende',true,ar.length,'');
 }
 const ms=v=>{const t=Date.parse(v||'');return Number.isFinite(t)?t:Infinity;};
 rader.sort((a,b)=>((PRIO[a.prioritet]??1)-(PRIO[b.prioritet]??1))||(ms(a.forfaller)-ms(b.forfaller))||(ms(a.tid)-ms(b.tid)));
 const fel=VANTAR_KALLOR.filter(([id])=>!kallor[id]?.ok).map(([id,n])=>n+': '+(kallor[id]?.not||'okänt'));
 // Utan ägarfrågornas detaljer går det inte att utesluta att en PR, en migration eller ett ärende står två gånger.
 if(agarFel&&kallor.ko?.ok)fel.push('Ägarfrågornas detaljer: kunde inte läsas, så dubbletter mellan kön och de andra källorna kan inte uteslutas');
 return {rader,kallor,fel,antal:rader.length,komplett:!fel.length};
}
function vantarAntalText(b){return b.komplett?String(b.antal):'minst '+b.antal;}
function vantarRad(r){
 const lank=l=>{
  const extern=/^https:/.test(l.url);
  return '<a class="'+(l.knapp?'bk-knapp ja':'vantar-lank')+'" href="'+esc(l.url)+'"'+(extern?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(l.text)+(extern?' ↗':' →')+'</a>';
 };
 return '<article class="vantar-rad" data-vantar="'+esc(r.id)+'"><div class="vantar-huvud"><span class="chip du">'+esc(r.kalla)+'</span>'
  +(r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(r.projekt):'')+'</span>':'<span class="chip zeus">Zeus</span>')
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')+'</div>'
  +'<h3>'+esc(r.rubrik||'Utan rubrik')+'</h3>'
  +'<p class="vantar-nar">Väntar sedan '+esc(tid(r.tid)||'okänd tid')+(r.forfaller?' · förfaller '+esc(tid(r.forfaller)):'')+(r.belopp!=null&&r.belopp!==''?' · <span class="num">'+esc(kr(r.belopp))+'</span>':'')+'</p>'
  +(r.beskrivning?'<p class="vantar-text">'+esc(beslutSammanfattning(r.beskrivning).kort||r.beskrivning)+'</p>':'')
  +'<p class="vantar-gor"><b>Gör så här:</b> '+esc(r.gor)+'</p>'
  +(r.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(r.ja)+'</p>':'')+(r.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(r.nej)+'</p>':'')
  +(r.lankar.length?'<div class="vantar-lankar">'+r.lankar.map(lank).join('')+'</div>':'')+'</article>';
}
function vantarHtml(b){
 const n=vantarAntalText(b);
 let h='<section class="kort vantar-topp" aria-live="polite"><p class="vantar-antal"><span class="num">'+esc(n)+'</span> '+(b.antal===1&&b.komplett?'sak väntar':'saker väntar')+' på dig</p>'
  +'<p class="dampad">'+(b.komplett?'I alla lästa källor.':'Okänt är aldrig noll: källor som inte kunde läsas räknas inte.')+' · Senaste läsningen: '+farskSpan('vantar')+'</p>'
  +(b.fel.length?'<ul class="vantar-fel" role="alert">'+b.fel.map(f=>'<li>Läsfel · '+esc(f)+'</li>').join('')+'</ul>':'')
  +'<p class="vantar-okand"><b>PR:er på C-listan utanför arbetsläget: källa saknas.</b> Okänt, inte noll. Sidan har ingen GitHub-token; en PR som väntar på ditt merge-ja syns här bara när arbetsläget har stämt av den mot dig.</p></section>';
 h+=b.rader.length?'<div class="vantar-lista">'+b.rader.map(vantarRad).join('')+'</div>'
  :'<div class="tom">'+(b.komplett?'Inget väntar på dig i de lästa källorna.':'Inget hittades i de källor som gick att läsa.')+'</div>';
 h+='<details class="kort vantar-kallor"><summary>Källor</summary><ul>'+VANTAR_KALLOR.map(([id,namn])=>{
  const s=b.kallor[id];
  return '<li><b>'+esc(namn)+'</b> · '+(s?.ok?esc(String(s.antal))+' väntar':'<span class="chip fel">Läsfel</span>')+(s?.not?' · <span class="dampad">'+esc(s.not)+'</span>':'')+'</li>';
 }).join('')+'<li><b>PR:er på C-listan direkt från GitHub</b> · <span class="chip hog">Källa saknas</span> · <span class="dampad">Behöver en serverkälla, till exempel händelseloggen.</span></li>'
  +'<li><b>Mandattillägg</b> · <span class="dampad">Har inget väntande läge; du lägger dem själv i projektets Styrning.</span></li></ul></details>';
 return h;
}
// Menyns antal: senaste kända värde, '?' när det är okänt. Ritas med menyn (10-rutter.js) och uppdateras efter läsning.
// vantarSenast null: inte läst än (dolt). n null: okänt ('?'). kant false: minst n ('n+').
function vantarAntalVisning(s=vantarSenast){
 if(!s)return {dold:true,text:'',etikett:'Antal väntande läses in'};
 if(s.n===null)return {dold:false,text:'?',etikett:'Antal väntande okänt'};
 if(!s.kant)return {dold:false,text:s.n+'+',etikett:'Minst '+s.n+' saker väntar på dig; några källor kunde inte läsas'};
 return {dold:s.n===0,text:String(s.n),etikett:s.n===1?'1 sak väntar på dig':s.n+' saker väntar på dig'};
}
function vantarAntalHtml(){
 const v=vantarAntalVisning();
 return '<span class="antal num" id="vantarAntal"'+(v.dold?' hidden':'')+' aria-label="'+esc(v.etikett)+'" title="'+esc(v.etikett)+'">'+esc(v.text)+'</span>';
}
function vantarSatAntal(b){
 vantarSenast=b?{n:b.antal,kant:b.komplett}:{n:null,kant:false};
 const a=$('vantarAntal');if(!a)return;
 const v=vantarAntalVisning();
 a.hidden=v.dold;a.textContent=v.text;a.setAttribute?.('aria-label',v.etikett);a.setAttribute?.('title',v.etikett);
}
async function vyVantar(){
 const nr=sekvNy('vantar'),aktuell=()=>sekvAktuell('vantar',nr)&&!(aktuellRutt&&aktuellRutt.id!=='vantar');
 try{
  const b=vantarBild(await vantarLas());
  if(!sekvAktuell('vantar',nr))return;
  vantarSatAntal(b);
  if(!aktuell())return;
  farskStampla('vantar');
  $('vy').innerHTML=vantarHtml(b);
 }catch(e){if(!aktuell())return;vantarSatAntal(null);$('vy').innerHTML=felRuta(e);}
}
BYGGDA.vantar=()=>vyVantar();
// Menyns antal hålls aktuellt i bakgrunden när fliken inte är öppen: medan sidan syns och ägaren är inloggad läses
// källorna direkt efter inloggningen och sedan högst en gång per minut. Den öppna fliken läses om av rutterna.
const VANTAR_BAKGRUND_MS=60000;
let vantarBakgrundPagar=false,vantarBakgrundSenast=0;
async function vantarBakgrund(nu=Date.now()){
 if(vantarBakgrundPagar||document.hidden||!$('app')||$('app').hidden||aktuellRutt?.id==='vantar')return;
 if(vantarSenast&&nu-vantarBakgrundSenast<VANTAR_BAKGRUND_MS)return;
 vantarBakgrundPagar=true;vantarBakgrundSenast=nu;
 try{vantarSatAntal(vantarBild(await vantarLas()));}catch{vantarSatAntal(null);}
 finally{vantarBakgrundPagar=false;}
}
// Ett eget tick (15 s), skilt från rutternas 4 s och klockans 1 s.
if(typeof setInterval==='function')setInterval(()=>{vantarBakgrund();},15000);
