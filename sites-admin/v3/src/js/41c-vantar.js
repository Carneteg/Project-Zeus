// ---------- v3: Väntar på dig ----------
// Tobias 2026-11-25: "jag önskar att i zeus så stod en flik där saker och ting väntar på beslut från mig, då glömmer
// jag itne det", och på frågan om fliken: "Ja väntar fliken". En flik som samlar allt som väntar på ägaren: antal
// överst, sedan en rad per sak med vad, sedan när, vad han ska göra och en länk.
// Bara läsning ur befintliga vyer, tabeller och läs-RPC:n zeus_projektens_lage med ägarens inloggning (RLS). Inga nya
// skrivvägar: knapparna leder till platserna där frågan redan besvaras (Beslutskön, Idéer, Styrning, Arbetsrum,
// Cockpitens åtgärdslista, PR:en). Ingen GitHub-token i sidan.
// Källor:
//  1. zeus_beslutsko (192): ägarfrågor, idéer som väntar på godkännande, bygggodkännanden, eskaleringar, budget,
//     leveranssteg, styrelsen och agenternas godkännanden. Ägarfrågornas Ja/Nej-texter ur zeus_agarbeslut.
//  2. Projektens läge (zeus_projektens_lage, 308/313) med samma regel som Cockpit, Arbetsrum och Zeus just nu (lageDig
//     i 59g-projekt-lage.js): nästa steg när ett projekt väntar på dig utan poster, en spärr som bara du kan häva
//     (blockerad hos tobias), och beslut som läget har men inte kön (som kartaLageExtra i 56-karta.js).
//  3. zeus_pagar_nu typ drift: en mergad migration som väntar på ditt drift-ja.
//  4. zeus_arbetslage (147): PR:er och steg där arbetsläget säger att du är ansvarig (synkat från GitHub på servern).
//  5. zeus_arende: ärenden med dig som ansvarig eller från underlagsvakten (313:s urval: ansvarig agaren eller kalla
//     underlag_vakt, öppna eller pågående; ett ärende som speglas av en fråga i kön räknas en gång).
//  Kommer (räknas inte i antalet): byggplaner i förslag som ingen fråga i kön pekar på ännu (zeus_byggplaner, 185);
//  planen godkänns först när frågan finns.
// PR:er på C-listan som arbetsläget inte har stämt av mot dig har ingen serverkälla än; de visas som okända,
// aldrig som noll. Mandattillägg (334) har inget väntande läge: ägaren lägger dem själv i Styrning.
// Okänt är aldrig noll: en källa som inte kan läsas, en avkortad lista, ett projekt som saknas i läget eller en
// inaktuell synk räknas inte som fullständig, och antalet blir "minst N".
const VANTAR_MAX=500,VANTAR_SYNK_MAX_MS=3*3600000,VANTAR_TIDSGRANS_MS=20000;
const VANTAR_KALLOR=[['ko','Beslutskön'],['lage','Projektens läge'],['drift','Drift-ja för migrationer'],['arbete','PR:er och steg (arbetsläget)'],['arende','Dina öppna ärenden'],['byggplan','Byggplaner som kommer']];
const VANTAR_PR_RE=/^https:\/\/github\.com\/Carneteg\/Project-Zeus\/pull\/([0-9]+)$/;
const VANTAR_ARBETE_SCHEMA=@contract("views/zeus_arbetslage.row.schema.json");
let vantarSenast=null; // senaste beräknade antal: {n, kant}
let vantarAntalGen=0; // ökar vid varje nytt antal, så att ett sent bakgrundssvar inte skriver över ett nyare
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
// Ägarfrågorna läses som alla väntande frågor, så att de inte behöver vänta på kön.
async function vantarLas(){
 const [ko,agar,lage,planer,projekt,drift,arbete,arende,vakt]=await Promise.all([
  vantarLasTabell('Beslutskön',()=>sb.from('zeus_beslutsko').select('*').order('skapad_at',{ascending:false}).limit(VANTAR_MAX+1),r=>schemaCheck(V3_SCHEMAS.beslutsko,r)),
  vantarLasTabell('Ägarfrågorna',()=>sb.from('zeus_agarbeslut').select('*').eq('status','vantar').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)),
  (async()=>{const m=await lasProjektLage();return m?{data:m}:{fel:LAGE_OKAND};})(),
  vantarLasTabell('Byggplanerna',()=>sb.from('zeus_byggplaner').select('id,project_id,version,status,total_sek,created_at').order('created_at',{ascending:false}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&vantarUUID(r.project_id)&&Number.isInteger(r.version)&&typeof r.status==='string'),
  vantarLasTabell('Projekten',()=>sb.from('board_projects').select('id,name,status').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)),
  vantarLasTabell('Driftläget',()=>sb.from('zeus_pagar_nu').select('*').eq('typ','drift').limit(VANTAR_MAX+1),r=>schemaCheck(HEM_PAGAR_SCHEMA,r)),
  vantarLasTabell('Arbetsläget',()=>sb.from('zeus_arbetslage').select('*').eq('ansvarig','tobias').order('ordning').limit(VANTAR_MAX+1),r=>schemaCheck(VANTAR_ARBETE_SCHEMA,r)),
  vantarLasTabell('Ärendena',()=>sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('ansvarig','agaren').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&typeof r.rubrik==='string'),
  vantarLasTabell('Underlagsvaktens ärenden',()=>sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('kalla','underlag_vakt').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&typeof r.rubrik==='string')
 ]);
 return {ko,agar,lage,planer,projekt,drift,arbete,arende,vakt,lastAt:Date.now()};
}
// Samma läsning med en tidsgräns: ett anrop som hänger ger okänt, aldrig ett fruset antal.
function vantarLasMedGrans(ms=VANTAR_TIDSGRANS_MS){
 let timer;
 const har=typeof setTimeout==='function';
 return Promise.race([vantarLas(),new Promise((_,nej)=>{if(har)timer=setTimeout(()=>nej(new Error('Läsningen tog för lång tid; antalet är okänt.')),ms);})])
  .finally(()=>{if(har&&typeof clearTimeout==='function')clearTimeout(timer);});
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
// Jämför två tider; saknad tid sist, aldrig NaN.
function vantarTidCmp(a,b){
 const x=Date.parse(a||''),y=Date.parse(b||''),ox=Number.isFinite(x),oy=Number.isFinite(y);
 return ox&&oy?x-y:ox?-1:oy?1:0;
}
// Ren funktion: källorna in, raderna och antalet ut. Testas i test-v3-vantar.cjs.
function vantarBild(k,nu=Date.now()){
 const rader=[],kommer=[],kallor={},extraFel=[],text=v=>typeof v==='string'?v.trim():'';
 const satt=(id,ok,antal,not)=>{kallor[id]={ok,antal:ok?antal:null,not:not||''};};
 const namn=new Map((k.projekt?.data||[]).map(p=>[p.id,typeof p.name==='string'?p.name.split(':')[0]:null]));
 // 1. Beslutskön, med ägarfrågornas texter. Saknas en ägarfråga i svaret, eller kunde de inte läsas, visas kön ändå,
 // men dubbletter mot de andra källorna kan inte uteslutas.
 const agar=new Map();
 for(const a of k.agar?.data||[])if(a&&vantarUUID(a.id))agar.set(a.id,a);
 const koOk=!k.ko?.fel&&Array.isArray(k.ko?.data);
 const agarOk=!k.agar?.fel&&Array.isArray(k.agar?.data)&&(!koOk||k.ko.data.every(r=>r.kalla!=='agarbeslut'||agar.has(r.id)));
 const koIds=new Set(),koPr=new Set(),koMig=new Set(),koPlan=new Set(),koBunt=new Set();
 if(!koOk)satt('ko',false,null,k.ko?.fel||'Beslutskön kunde inte läsas');
 else{
  for(const r of k.ko.data){
   koIds.add(r.id);
   const a=r.kalla==='agarbeslut'?agar.get(r.id):null;
   if(a){
    if(Number.isInteger(a.pr_nummer))koPr.add(a.pr_nummer);
    if(a.migration!=null&&String(a.migration).trim())koMig.add(String(Number(a.migration)||a.migration).trim());
    if(vantarUUID(a.byggplan_id))koPlan.add(a.byggplan_id);
   }
   const atgard=vantarKoAtgard(r,a);
   rader.push({id:'ko-'+r.id,kalla:KALLA[r.kalla]||r.kalla,niva:r.niva,projekt:r.projekt?String(r.projekt).split(':')[0]:null,
    rubrik:r.rubrik,beskrivning:text(r.beskrivning),prioritet:r.prioritet,tid:r.skapad_at,forfaller:r.forfaller_at,belopp:r.belopp_sek,
    gor:atgard.text,ja:text(a?.vid_ja),nej:text(a?.vid_nej),lankar:atgard.lankar});
  }
  for(const a of agar.values())if(typeof a.bunt==='string')koBunt.add(a.bunt);
  satt('ko',true,k.ko.data.length,agarOk?'':'Ägarfrågornas Ja/Nej-texter kunde inte läsas för alla frågor; Beslutskön visar hela frågan.');
  if(!agarOk)extraFel.push('Ägarfrågornas detaljer: kunde inte läsas fullständigt, så dubbletter mellan kön och de andra källorna kan inte uteslutas');
 }
 const koKand=koOk&&agarOk;
 // Kön är läst men ägarfrågornas detaljer inte: en PR, en migration eller ett ärende kan då också stå i kön. Sådana rader
 // visas men räknas inte, så att "minst N" aldrig blir för högt.
 const osaker=koOk&&!agarOk;
 // 2. Projektens läge: nästa steg, ägarspärrar och beslut som inte står i kön. Ärenden tas ur ärendekällan nedan.
 // Läget måste ha en rad för varje projekt som inte är avvecklat; annars är det som väntar okänt.
 const lage=k.lage?.data instanceof Map?k.lage.data:null;
 const projektOk=!k.projekt?.fel&&Array.isArray(k.projekt?.data);
 const aktiva=projektOk?k.projekt.data.filter(p=>p.status!=='dödad').map(p=>p.id):[];
 if(!lage)satt('lage',false,null,k.lage?.fel||LAGE_OKAND);
 else if(!projektOk)satt('lage',false,null,'Projekten kunde inte läsas, så det går inte att se om läget har alla projekt');
 else{
  const saknas=aktiva.filter(id=>!lage.has(id));
  let antal=0;
  for(const [pid,r] of lage){
   const d=lageDig(r);
   if(d===null){extraFel.push('Projektens läge: en rad för '+(r?.projekt||'ett projekt')+' kunde inte tolkas');continue;}
   for(const v of d){
    const typ=lageVantarTyp(v);
    if(typ==='arende')continue; // ärendena kommer ur ärendekällan (samma urval som 313)
    if(typ==='beslut'&&(!koOk||v.id&&koIds.has(v.id)))continue; // står redan i kön, eller kön är okänd (räknas där)
    const blockerad=r.lage==='blockerad';
    rader.push({id:'lage-'+pid+'-'+(v.id||typ),kalla:typ==='nasta'?(blockerad?'Spärr':'Nästa steg'):'Beslut',niva:'projekt',projekt:(r.projekt||namn.get(pid)||'').split(':')[0]||null,
     rubrik:lageVantarText(v),beskrivning:typ==='nasta'?text(r.varfor):'',prioritet:blockerad?'hog':'normal',tid:v.skapad_at||r.sedan,
     gor:typ==='nasta'?(blockerad?'Spärren kan bara du häva. Öppna projektets Arbetsrum och ta ställning.':'Projektets nästa steg väntar på dig. Öppna Arbetsrum.'):'Beslutet väntar på ditt svar i Beslutskön.',
     lankar:[{text:typ==='nasta'?'Öppna Arbetsrum':'Svara i Beslutskön',url:lageVantarHref(v,pid),knapp:true}]});
    antal++;
   }
  }
  satt('lage',true,antal,saknas.length?'':'Samma regel som Cockpit och Arbetsrum.');
  if(saknas.length)extraFel.push('Projektens läge: '+saknas.length+' projekt saknas i läget, så det som väntar där är okänt');
 }
 // 3. Drift-ja: bara "väntar på ditt ja" (inte "godkänd och väntar på installation"). En fråga i kön om samma
 // migration räknas inte två gånger.
 if(k.drift?.fel||!Array.isArray(k.drift?.data))satt('drift',false,null,k.drift?.fel||'Driftläget kunde inte läsas');
 else{
  const vantar=k.drift.data.filter(r=>/väntar på ditt ja/i.test(r.rubrik||'')&&!(koKand&&koMig.has(String(r.nummer))));
  for(const r of vantar)rader.push({osaker,id:'drift-'+r.nummer,kalla:'Drift-ja',niva:'zeus',projekt:null,rubrik:r.rubrik,beskrivning:'',prioritet:'normal',tid:r.uppdaterad_at,
   gor:'Läs migrationens SQL och svara i chatten: "ja '+r.nummer+' <de första 8 tecknen i SQL-filens sha256>". Ja:et förs in i DRIFT_JA.json.',
   lankar:[{text:'DRIFT_JA.json',url:'https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/DRIFT_JA.json'}]});
  const senast=k.drift.data.reduce((m,r)=>String(r.kalla_at||'')>m?String(r.kalla_at):m,'');
  satt('drift',true,vantar.length,senast?'Rapporterat '+tid(senast)+'.':'');
 }
 // 4. Arbetsläget: PR:er och steg där du är ansvarig och som inte är klara. En PR med en fråga i kön står redan där.
 // En gammal synk gör antalet till "minst".
 if(k.arbete?.fel||!Array.isArray(k.arbete?.data))satt('arbete',false,null,k.arbete?.fel||'Arbetsläget kunde inte läsas');
 else{
  const ar=k.arbete.data.filter(r=>r.ansvarig==='tobias'&&r.lage!=='klar'&&(r.typ!=='pr'||!['mergad','stangd'].includes(r.pr_lage))&&!(r.typ==='pr'&&koKand&&koPr.has(r.pr)));
  for(const r of ar){
   const m=VANTAR_PR_RE.exec(String(r.lank||'')),pr=r.typ==='pr'&&m&&Number(m[1])===r.pr?r.lank:null;
   const steg=r.typ!=='pr'&&/^https:\/\/github\.com\/Carneteg\/Project-Zeus\//.test(String(r.lank||''))?r.lank:null;
   rader.push({osaker:osaker&&r.typ==='pr',id:'arbete-'+r.nyckel,kalla:r.typ==='pr'?'PR':'Steg',niva:'zeus',projekt:null,rubrik:(r.typ==='pr'?'#'+r.pr+' · ':'')+r.sak,beskrivning:text(r.vantar_pa)?'Väntar på: '+text(r.vantar_pa):'',
    prioritet:'normal',tid:r.andrad_at||r.synkad_at,gor:text(r.nasta)||'Läs underlaget och ta nästa steg.',
    lankar:pr?[{text:'Öppna PR #'+r.pr,url:pr,knapp:true}]:steg?[{text:'Öppna',url:steg,knapp:true}]:[]});
  }
  const senast=k.arbete.data.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
  const gammal=k.arbete.data.length>0&&!(nu-Date.parse(senast)<=VANTAR_SYNK_MAX_MS);
  satt('arbete',true,ar.length,senast?'Synkat från GitHub '+tid(senast)+'.':'Ingen synktid.');
  if(gammal)extraFel.push('Arbetsläget: inaktuellt, synken är äldre än tre timmar ('+(tid(senast)||'okänd tid')+')');
 }
 // 5. Ärenden (313:s urval). Ett ärende som speglas av en fråga i kön (bunt utredning269:<id>) räknas en gång.
 const arFel=[k.arende,k.vakt].find(x=>x?.fel||!Array.isArray(x?.data));
 if(arFel)satt('arende',false,null,arFel?.fel||'Ärendena kunde inte läsas');
 else{
  const sett=new Set(),ar=[];
  for(const a of [...k.arende.data,...k.vakt.data]){
   if(sett.has(a.id))continue;sett.add(a.id);
   if(!(a.ansvarig==='agaren'||a.kalla==='underlag_vakt')||!['oppen','pagar'].includes(a.status))continue;
   if(koKand&&koBunt.has('utredning269:'+a.id))continue;
   ar.push(a);
  }
  for(const a of ar)rader.push({osaker,id:'arende-'+a.id,kalla:a.kalla==='underlag_vakt'?'Driftlarm':'Ärende',niva:vantarUUID(a.project_id)?'projekt':'zeus',projekt:vantarUUID(a.project_id)?namn.get(a.project_id)||null:null,
   rubrik:a.rubrik,beskrivning:'',prioritet:'normal',tid:a.skapad_at||a.senast_sedd_at,gor:text(a.nasta_atgard)||'Läs ärendet och ta nästa steg.',
   lankar:[{text:'Öppna åtgärdslistan',url:lageVantarHref({kalla:'arende'},a.project_id),knapp:true}]});
  satt('arende',true,ar.length,'');
 }
 // Kommer: byggplaner i förslag (senaste versionen per projekt) utan fråga i kön, i projekt som inte är pausade eller
 // avvecklade. De räknas inte: planen kan godkännas först när frågan finns.
 const status=new Map((k.projekt?.data||[]).map(p=>[p.id,p.status]));
 if(k.planer?.fel||!Array.isArray(k.planer?.data))satt('byggplan',false,null,k.planer?.fel||'Byggplanerna kunde inte läsas');
 else if(!koKand)satt('byggplan',false,null,'Kön eller ägarfrågorna kunde inte läsas, så det går inte att se vilka planer som redan har en fråga');
 else{
  const hogst=new Map();
  for(const p of k.planer.data)if(!hogst.has(p.project_id)||p.version>hogst.get(p.project_id))hogst.set(p.project_id,p.version);
  const vilar=pid=>status.get(pid)==='dödad'||(lage&&lage.get(pid)?.lage==='pausad');
  const forslag=k.planer.data.filter(p=>p.status==='forslag'&&p.version===hogst.get(p.project_id)&&!koPlan.has(p.id)&&!vilar(p.project_id));
  for(const p of forslag)kommer.push({id:'plan-'+p.id,kalla:'Byggplan',niva:'projekt',projekt:namn.get(p.project_id)||'Projekt med okänt namn',
   rubrik:'Byggplan version '+p.version+' är föreslagen',beskrivning:p.total_sek!=null?'Planen är på '+kr(p.total_sek)+'.':'',prioritet:'normal',tid:p.created_at,
   gor:'Ingen fråga i beslutskön pekar på planen ännu, så den kan inte godkännas än. Du kan läsa den i projektets Styrning.',
   lankar:[{text:'Läs i Styrning',url:'#projekt/'+p.project_id+'/styrning'}]});
  satt('byggplan',true,forslag.length,'Räknas inte i antalet.');
 }
 const ordning=(a,b)=>((PRIO[a.prioritet]??1)-(PRIO[b.prioritet]??1))||vantarTidCmp(a.forfaller,b.forfaller)||vantarTidCmp(a.tid,b.tid);
 rader.sort(ordning);kommer.sort(ordning);
 const fel=VANTAR_KALLOR.filter(([id])=>id!=='byggplan'&&!kallor[id]?.ok).map(([id,n])=>n+': '+(kallor[id]?.not||'okänt')).concat(extraFel);
 return {rader,kommer,kallor,fel,antal:rader.filter(r=>!r.osaker).length,komplett:!fel.length};
}
function vantarAntalText(b){return b.komplett?String(b.antal):'minst '+b.antal;}
function vantarRad(r){
 const lank=l=>{
  const extern=/^https:/.test(l.url);
  return '<a class="'+(l.knapp?'bk-knapp ja':'vantar-lank')+'" href="'+esc(l.url)+'"'+(extern?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(l.text)+(extern?' ↗':' →')+'</a>';
 };
 return '<article class="vantar-rad" data-vantar="'+esc(r.id)+'"><div class="vantar-huvud"><span class="chip du">'+esc(r.kalla)+'</span>'
  +(r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(r.projekt):'')+'</span>':'<span class="chip zeus">Zeus</span>')
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')+(r.osaker?'<span class="chip">Kan också stå i kön · räknas inte</span>':'')+'</div>'
  +'<h3>'+esc(r.rubrik||'Utan rubrik')+'</h3>'
  +'<p class="vantar-nar">Väntar sedan '+esc(tid(r.tid)||'okänd tid')+(r.forfaller?' · förfaller '+esc(tid(r.forfaller)):'')+(r.belopp!=null&&r.belopp!==''?' · <span class="num">'+esc(kr(r.belopp))+'</span>':'')+'</p>'
  +(r.beskrivning?'<p class="vantar-text">'+esc(beslutSammanfattning(r.beskrivning)?.kort||r.beskrivning)+'</p>':'')
  +'<p class="vantar-gor"><b>Gör så här:</b> '+esc(r.gor)+'</p>'
  +(r.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(r.ja)+'</p>':'')+(r.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(r.nej)+'</p>':'')
  +(r.lankar.length?'<div class="vantar-lankar">'+r.lankar.map(lank).join('')+'</div>':'')+'</article>';
}
function vantarHtml(b){
 const n=vantarAntalText(b);
 let h='<section class="kort vantar-topp" aria-live="polite"><p class="vantar-antal"><span class="num">'+esc(n)+'</span> '+(b.antal===1&&b.komplett?'sak väntar':'saker väntar')+' på dig</p>'
  +'<p class="dampad">'+(b.komplett?'I alla lästa källor.':'Okänt är aldrig noll: det som inte kunde läsas räknas inte.')+' · Senaste läsningen: '+farskSpan('vantar')+'</p>'
  +(b.fel.length?'<ul class="vantar-fel" role="alert">'+b.fel.map(f=>'<li>Läsfel eller okänt · '+esc(f)+'</li>').join('')+'</ul>':'')
  +'<p class="vantar-okand"><b>PR:er på C-listan utanför arbetsläget: källa saknas.</b> Okänt, inte noll. Sidan har ingen GitHub-token; en PR som väntar på ditt merge-ja syns här bara när arbetsläget har stämt av den mot dig.</p></section>';
 h+=b.rader.length?'<div class="vantar-lista">'+b.rader.map(vantarRad).join('')+'</div>'
  :'<div class="tom">'+(b.komplett?'Inget väntar på dig i de lästa källorna.':'Inget hittades i de källor som gick att läsa.')+'</div>';
 if(b.kommer?.length)h+='<section class="vantar-kommer"><h2>Kommer · räknas inte</h2><p class="dampad">Väntar inte på dig än: frågan har inte kommit till beslutskön.</p><div class="vantar-lista">'+b.kommer.map(vantarRad).join('')+'</div></section>';
 h+='<details class="kort vantar-kallor"><summary>Källor</summary><ul>'+VANTAR_KALLOR.map(([id,namn])=>{
  const s=b.kallor[id];
  return '<li><b>'+esc(namn)+'</b> · '+(s?.ok?esc(String(s.antal))+(id==='byggplan'?' kommer':' väntar'):'<span class="chip fel">Läsfel</span>')+(s?.not?' · <span class="dampad">'+esc(s.not)+'</span>':'')+'</li>';
 }).join('')+'<li><b>PR:er på C-listan direkt från GitHub</b> · <span class="chip hog">Källa saknas</span> · <span class="dampad">Behöver en serverkälla, till exempel händelseloggen.</span></li>'
  +'<li><b>Mandattillägg</b> · <span class="dampad">Har inget väntande läge; du lägger dem själv i projektets Styrning.</span></li></ul></details>';
 return h;
}
// Menyns antal: senaste kända värde, '?' när det är okänt. Ritas med menyn (10-rutter.js) och uppdateras efter läsning.
// vantarSenast null: inte läst än (dolt). n null: okänt ('?'). kant false: minst n ('n+').
function vantarAntalVisning(s=vantarSenast){
 if(!s)return {dold:true,text:'',etikett:'Antal väntande läses in'};
 if(s.n===null)return {dold:false,text:'?',etikett:'Antal väntande okänt'};
 if(!s.kant)return {dold:false,text:s.n+'+',etikett:'Minst '+s.n+' saker väntar på dig; något kunde inte läsas'};
 return {dold:s.n===0,text:String(s.n),etikett:s.n===1?'1 sak väntar på dig':s.n+' saker väntar på dig'};
}
function vantarAntalHtml(){
 // Första gången menyn ritas efter inloggningen läses antalet direkt, genom läsrytmens slinga (aldrig parallellt).
 if(!vantarSenast)Promise.resolve().then(()=>VANTAR_SLINGA?lasSlingaKor(VANTAR_SLINGA):vantarBakgrund()).catch(()=>{});
 const v=vantarAntalVisning();
 return '<span class="antal num" id="vantarAntal"'+(v.dold?' hidden':'')+' aria-label="'+esc(v.etikett)+'" title="'+esc(v.etikett)+'">'+esc(v.text)+'</span>';
}
function vantarSatAntal(b){
 vantarAntalGen++;
 vantarSenast=b?{n:b.antal,kant:b.komplett}:{n:null,kant:false};
 const a=$('vantarAntal');if(!a)return;
 const v=vantarAntalVisning();
 a.hidden=v.dold;a.textContent=v.text;a.setAttribute?.('aria-label',v.etikett);a.setAttribute?.('title',v.etikett);
}
async function vyVantar(){
 const nr=sekvNy('vantar'),aktuell=()=>sekvAktuell('vantar',nr)&&!(aktuellRutt&&aktuellRutt.id!=='vantar');
 try{
  const b=vantarBild(await vantarLasMedGrans());
  if(!sekvAktuell('vantar',nr))return;
  vantarSatAntal(b);
  if(VANTAR_SLINGA)lasStampla(VANTAR_SLINGA); // den öppna flikens läsning räknas som bakgrundens senaste
  if(!aktuell())return;
  farskStampla('vantar');
  $('vy').innerHTML=vantarHtml(b);
 }catch(e){if(!aktuell())return;vantarSatAntal(null);$('vy').innerHTML=felRuta(e);}
}
BYGGDA.vantar=()=>vyVantar();
// Menyns antal hålls aktuellt i bakgrunden när fliken inte är öppen, genom läsrytmen (09-lasrytm.js, Tobias
// 2026-11-25 "ja glesare läsning"): direkt när menyn första gången ritas och sedan högst var 5:e minut
// (LASRYTM.BAKGRUND_MS), inget medan fliken är dold, aldrig parallellt och med läsrytmens väntan efter fel.
// Den öppna fliken läses om av rutterna. Ett bakgrundssvar som kommer efter ett nyare antal skriver inte över det.
let vantarBakgrundPagar=false;
function vantarBakgrundAvstar(){return vantarBakgrundPagar||document.hidden||!$('app')||$('app').hidden||aktuellRutt?.id==='vantar';}
async function vantarBakgrund(){
 if(vantarBakgrundAvstar())return;
 vantarBakgrundPagar=true;
 const gen=vantarAntalGen;
 let b=null;
 try{b=vantarBild(await vantarLasMedGrans());}catch{b=null;}
 finally{vantarBakgrundPagar=false;}
 if(gen===vantarAntalGen)vantarSatAntal(b);
}
// Slingan avstår (undefined) när fliken är öppen, sidan är dold eller ägaren inte är inloggad; då räknas inget som läst.
const VANTAR_SLINGA=typeof lasSlinga==='function'?lasSlinga('vantar',LASRYTM.BAKGRUND_MS,()=>vantarBakgrundAvstar()?undefined:vantarBakgrund()):null;
