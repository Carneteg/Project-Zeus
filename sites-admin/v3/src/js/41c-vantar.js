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
// Okänt är aldrig noll: en källa som inte kan läsas, en avkortad lista eller ett projekt som saknas i läget står som
// läsfel överst. Kunde beslutskön inte läsas är antalet "?", aldrig 0.
// Bara beslut (Tobias 2026-11-26: "det är ju helt galet för många saker"; regeln R4 i
// docs/plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md och docs/zeus/AUTONOMI.md "Ändring 2026-11-25"): ägarfrågor handlar om
// pengar, konton och nycklar, mandat, avtal och riktning; tekniska fel är ärenden hos Zeus eller assistenterna. Varje
// post klassas av vantarKlass (ren funktion, en regel per källa) som 'beslut' (gruppen "Beslut för dig", räknas) eller
// 'hanteras' (den hopfällda gruppen "Zeus och assistenterna hanterar", räknas inte). Okänd källa blir 'beslut'. En
// "Skyddad merge"-fråga vars PR enligt arbetsläget redan är mergad eller stängd visas inte alls. En inaktuell synk av
// arbetsläget står som en dämpad rad i den hopfällda gruppen, inte i rubriken.
const VANTAR_MAX=500,VANTAR_SYNK_MAX_MS=3*3600000,VANTAR_TIDSGRANS_MS=20000;
const VANTAR_KALLOR=[['ko','Beslutskön'],['lage','Projektens läge'],['drift','Drift-ja för migrationer'],['arbete','PR:er och steg (arbetsläget)'],['arende','Dina öppna ärenden'],['byggplan','Byggplaner som kommer']];
const VANTAR_PR_RE=/^https:\/\/github\.com\/Carneteg\/Project-Zeus\/pull\/([0-9]+)$/;
const VANTAR_ARBETE_SCHEMA=@contract("views/zeus_arbetslage.row.schema.json");
let vantarSenast=null; // senaste beräknade antal: {n, kant}
let vantarAntalGen=0; // ökar vid varje nytt antal, så att ett sent bakgrundssvar inte skriver över ett nyare
const vantarUUID=v=>typeof v==='string'&&UUID_RE.test(v);
// Ärendekällor som är rent tekniska (molnkörning utan kvitto, CI och vakterna): Zeus och assistenterna. Stoppvakten
// står inte här: den kan ställa riktiga ägarfrågor (budget, riktning, konto), så dess ärenden avgörs av nästa åtgärd.
// Bara serverns fasta text får gömma något; modellens fria text gör det aldrig (granskningen av eae91df5).
// Den falska nyckelfrågan (261/269): nästa åtgärd börjar med exakt den här texten.
const VANTAR_FALSK_NYCKEL='Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus.';
// Utredningens fasta slut när den avfärdar ett uppdrag med orsaken riktning.
const VANTAR_AVFARDA_SVANS='ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING';
// Arbetslägets fasta fras för startsignal (docs/arbetslage.json, fältet "väntar på"); hela fältet jämförs.
const VANTAR_STARTSIGNAL=['Ditt ja att starta'];
const VANTAR_TEKNISKA_ARENDEN={moln_okvitterad:'Molnkörning utan kvitto',samma_fel:'Samma fel två gånger',
 system_ci:'Röd CI i byggkedjan',merge_vakt:'Mergevaktens ärende',ddl_vakt:'Installationsvaktens ärende',selftest:'Självtest'};
// Ren funktion: en post in, {klass:'beslut'|'hanteras', orsak} ut. post är {kalla, rad}: kalla är källan i vantarBild
// (agarbeslut, ko, lage, drift, arbete, arende) och rad är källans rad (för agarbeslut: zeus_agarbeslut-raden eller
// null när detaljerna saknas; för lage: {typ:'sparr'|'nasta'|'beslut'}). Testas i test-v3-vantar.cjs.
function vantarKlass(post){
 const t=v=>typeof v==='string'?v:'',r=post?.rad||{};
 const beslut=orsak=>({klass:'beslut',orsak}),hanteras=orsak=>({klass:'hanteras',orsak});
 switch(post?.kalla){
  case 'agarbeslut':
   if(t(r.bunt).startsWith('cockpit272:'))return hanteras('Skyddad merge: ett procedursteg för en PR, inte ett affärsbeslut.');
   if(r.beslutsklass==='teknisk')return hanteras('Frågan är klassad som teknisk: Zeus utreder den.');
   return beslut('Ägarfråga i beslutskön.');
  case 'ko':return beslut('Väntar på ditt svar.');
  case 'lage':return beslut(r.typ==='sparr'?'Spärr som bara du kan häva.':r.typ==='nasta'?'Projektets nästa steg väntar på dig.':'Beslut som projektets läge väntar på.');
  case 'drift':return beslut('Drift-ja för en migration.');
  case 'arbete':
   if(r.typ==='pr')return beslut('PR som väntar på ditt ja.');
   if(VANTAR_STARTSIGNAL.includes(t(r.vantar_pa).trim()))return hanteras('Steg i arbetsläget som väntar på startsignal: procedur, inte ett beslut.');
   return beslut('Steg i arbetsläget med dig som ansvarig.');
  case 'arende':{
   // Med ägaren som ansvarig hanteras ärendet bara när det är tydligt tekniskt. Rubriken "Zeus har stannat:" eller
   // källan stoppvakt räcker inte ensam. Orsaken läses ur serverns prefix "Behöver ägaren (261|335, <orsak>)", aldrig
   // ur modellens fria text: budget, nyckel och konto är alltid beslut, utom när texten börjar med den fasta falska
   // nyckelfrågan; riktning hanteras bara när texten slutar med utredningens fasta "ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING"
   // (ägarens val 2026-11-26); teknisk, vänta och kör_igen i prefixet hanteras; annan eller okänd orsak är ett beslut.
   // Saknas ansvarig är det ett beslut (hellre synligt än gömt).
   const n=t(r.nasta_atgard).trim(),pre=/^Behöver ägaren \((?:261|335), ([^)]+)\)/i.exec(n),orsak=pre?pre[1].trim().toLowerCase():null;
   if(typeof r.ansvarig!=='string'||!r.ansvarig.trim())return beslut('Ärendet saknar ansvarig: visas hellre än göms.');
   if(r.ansvarig!=='agaren')return hanteras('Zeus är ansvarig för ärendet.');
   if(pre){
    if(['budget','nyckel','konto'].includes(orsak))return n.startsWith(VANTAR_FALSK_NYCKEL)
     ?hanteras('Utredningen saknar en modell att anropa: det löser Zeus i Växeln.'):beslut('Fråga om '+orsak+': den är din.');
    if(orsak==='riktning')return n.replace(/\.$/,'').trimEnd().endsWith(VANTAR_AVFARDA_SVANS)
     ?hanteras('Utredningen avfärdar uppdraget: Zeus städar, inget beslut.'):beslut('Fråga om riktning: den är din.');
    if(['teknisk','vänta','kör_igen'].includes(orsak))return hanteras('Utredningen anger en teknisk orsak: Zeus och assistenterna felsöker.');
    return beslut('Ärende med dig som ansvarig.');
   }
   if(Object.hasOwn(VANTAR_TEKNISKA_ARENDEN,r.kalla))return hanteras(VANTAR_TEKNISKA_ARENDEN[r.kalla]+': teknik, inte en fråga till dig.');
   return beslut('Ärende med dig som ansvarig.');
  }
  default:return beslut('Okänd källa: visas hellre än göms.');
 }
}
// PR-numret i en "Skyddad merge"-fråga: pr_nummer, annars bunten cockpit272:<nr>:<head>.
function vantarMergePr(a){
 if(Number.isInteger(a?.pr_nummer)&&a.pr_nummer>0)return a.pr_nummer;
 const m=/^cockpit272:([0-9]+):/.exec(typeof a?.bunt==='string'?a.bunt:'');
 return m?Number(m[1]):null;
}
async function vantarLasTabell(namn,fraga,giltig){
 try{
  const {data,error}=await fraga();
  if(error||!Array.isArray(data))throw new Error();
  if(data.length>VANTAR_MAX)return {fel:namn+': fler än '+VANTAR_MAX+' rader, listan är inte fullständig'};
  if(!data.every(r=>r&&typeof r==='object'&&giltig(r)))return {fel:namn+': en rad följer inte det väntade formatet'};
  return {data};
 }catch{return {fel:namn+' kunde inte läsas'};}
}
// Tobias 2026-12-29 (ärende 1720): en skyddad merge är en rad med länk till GitHub, utan Ja och Nej. Ett svar lägger
// inte in ändringen, det gör han själv på GitHub. Frågan i databasen är kvar: mergevakten (316) läser ett ja som gavs före mergen.
const vantarArMerge=a=>typeof a?.bunt==='string'&&a.bunt.startsWith('cockpit272:');
const VANTAR_MERGE_GOR='Läs ändringen och lägg in den på GitHub. Vill du inte ha den stänger du den där. Inget svar behövs här.';
// Läser alla källor parallellt. Varje källa är {data} eller {fel}; en källa som fallerar stoppar inte de andra.
// Ägarfrågorna läses som alla väntande frågor, så att de inte behöver vänta på kön.
async function vantarLas(){
 const [ko,agar,lage,planer,projekt,drift,arbete,arende,vakt,driftsvar]=await Promise.all([
  vantarLasTabell('Beslutskön',()=>sb.from('zeus_beslutsko').select('*').order('skapad_at',{ascending:false}).limit(VANTAR_MAX+1),r=>schemaCheck(V3_SCHEMAS.beslutsko,r)),
  vantarLasTabell('Ägarfrågorna',()=>sb.from('zeus_agarbeslut').select('*').eq('status','vantar').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)),
  (async()=>{const m=await lasProjektLage();return m?{data:m}:{fel:LAGE_OKAND};})(),
  vantarLasTabell('Byggplanerna',()=>sb.from('zeus_byggplaner').select('id,project_id,version,status,total_sek,created_at').order('created_at',{ascending:false}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&vantarUUID(r.project_id)&&Number.isInteger(r.version)&&typeof r.status==='string'),
  vantarLasTabell('Projekten',()=>sb.from('board_projects').select('id,name,status,phase').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)),
  vantarLasTabell('Driftläget',()=>sb.from('zeus_pagar_nu').select('*').eq('typ','drift').limit(VANTAR_MAX+1),r=>schemaCheck(HEM_PAGAR_SCHEMA,r)),
  vantarLasTabell('Arbetsläget',()=>sb.from('zeus_arbetslage').select('*').eq('ansvarig','tobias').order('ordning').limit(VANTAR_MAX+1),r=>schemaCheck(VANTAR_ARBETE_SCHEMA,r)),
  vantarLasTabell('Ärendena',()=>sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('ansvarig','agaren').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&typeof r.rubrik==='string'),
  vantarLasTabell('Underlagsvaktens ärenden',()=>sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('kalla','underlag_vakt').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(VANTAR_MAX+1),
   r=>vantarUUID(r.id)&&typeof r.rubrik==='string'),
  // De senaste svaren på driftfrågorna. Faller läsningen visas korten som obesvarade, aldrig tvärtom.
  vantarLasTabell('Svaren på driftfrågorna',()=>sb.from('zeus_agarbeslut').select('migration,svar,besvarad_at').eq('fragat_av','driftfraga').in('status',['ja','nej']).order('besvarad_at',{ascending:false}).limit(VANTAR_MAX+1),
   r=>/^\d{3}$/.test(r.migration)&&['ja','nej'].includes(r.svar)&&Number.isFinite(Date.parse(r.besvarad_at)))
 ]);
 return {ko,agar,lage,planer,projekt,drift,arbete,arende,vakt,driftsvar,lastAt:Date.now()};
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
 if(r.kalla==='agarbeslut'&&vantarArMerge(a)){
  const pr=vantarMergePr(a);
  return {text:VANTAR_MERGE_GOR,lankar:pr?[{text:'Öppna på GitHub',url:'https://github.com/Carneteg/Project-Zeus/pull/'+pr}]:[]};
 }
 if(r.kalla==='agarbeslut'){
  const pr=Number.isInteger(a?.pr_nummer)&&a.pr_nummer>0?a.pr_nummer:null;
  return {text:'Läs frågan och svara Ja eller Nej på Idag.'+(a?.fragat_av==='driftfraga'?' Säger du ja installerar Claude exakt den här versionen, men inte direkt.':a?.typ==='drift_migration'?' Ett ja här gäller bara frågan, inte drift-ja i DRIFT_JA.json.':''),
   lankar:[{text:'Svara på Idag',url:'#idag',knapp:true}].concat(pr?[{text:'PR #'+pr,url:'https://github.com/Carneteg/Project-Zeus/pull/'+pr}]:[])};
 }
 if(r.kalla==='leveranssteg'&&vantarUUID(r.project_id))return {text:'Godkänn eller ändra steget i projektets Styrning.',lankar:[{text:'Öppna Styrning',url:'#projekt/'+r.project_id+'/styrning',knapp:true}]};
 if(r.kalla==='ide')return {text:'Godkänn eller avslå idén under Idéer.',lankar:[{text:'Öppna idén',url:vantarUUID(r.id)?'#ideer/'+String(r.id).toLowerCase():'#ideer',knapp:true}]};
 if(r.kalla==='produktforslag')return {text:'Läs förslaget och svara Godkänn, Ändra eller Nej på Idag.',lankar:[{text:'Svara på Idag',url:'#idag',knapp:true}]};
 const plats=GAMMAL_PLATS[r.kalla];
 if(plats)return {text:'Svara där frågan besvaras i dag.',lankar:[{text:plats.startsWith('/')?'Svara i nuvarande sida':'Öppna',url:plats,knapp:true}]};
 return {text:'Läs underlaget och svara på Idag.',lankar:[{text:'Svara på Idag',url:'#idag',knapp:true}]};
}
// Jämför två tider; saknad tid sist, aldrig NaN.
function vantarTidCmp(a,b){
 const x=Date.parse(a||''),y=Date.parse(b||''),ox=Number.isFinite(x),oy=Number.isFinite(y);
 return ox&&oy?x-y:ox?-1:oy?1:0;
}
// Ren funktion: källorna in, raderna och antalet ut. Testas i test-v3-vantar.cjs.
// kalla (420): källans svar (zeus_agarlage, 37-agarlage.js) eller null när den inte kunde läsas. Med kalla är antalet
// och varje rads klassning källans: en rad som källan inte har räknas inte ("Inte i källan"), och antalet är källans
// även när en lista här är ofullständig. kalla null: antalet är okänt ("?"), aldrig sidans egen räkning. Utan kalla
// (undefined) räknar funktionen som förut; det används bara av proven för klassningen.
function vantarBild(k,nu=Date.now(),kalla){
 let inaktuellt='';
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
 // PR:er som arbetsläget säger är mergade eller stängda (den data sidan redan har; ingen ny läsning).
 const avgjordPr=new Set((Array.isArray(k.arbete?.data)?k.arbete.data:[]).filter(r=>r&&r.typ==='pr'&&['mergad','stangd'].includes(r.pr_lage)&&Number.isInteger(r.pr)).map(r=>r.pr));
 let avgjorda=0;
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
   const kl=vantarKlass(r.kalla==='agarbeslut'?{kalla:'agarbeslut',rad:a||null}:{kalla:'ko',rad:r});
   if(a&&String(a.bunt||'').startsWith('cockpit272:')&&avgjordPr.has(vantarMergePr(a))){avgjorda++;continue;} // redan avgjord
   const atgard=vantarKoAtgard(r,a);
   rader.push({...kl,id:'ko-'+r.id,kalla:KALLA[r.kalla]||r.kalla,niva:r.niva,projekt:r.projekt?String(r.projekt).split(':')[0]:null,
    rubrik:r.rubrik,beskrivning:text(r.beskrivning),prioritet:r.prioritet,tid:r.skapad_at,forfaller:r.forfaller_at,belopp:r.belopp_sek,
    gor:atgard.text,ja:vantarArMerge(a)?'':text(a?.vid_ja),nej:vantarArMerge(a)?'':text(vidNejText(a?.vid_nej)),lankar:atgard.lankar,merge:vantarArMerge(a)});
  }
  for(const a of agar.values())if(typeof a.bunt==='string')koBunt.add(a.bunt);
  satt('ko',true,k.ko.data.length-avgjorda,[agarOk?'':'Ägarfrågornas Ja/Nej-texter kunde inte läsas för alla frågor; Idag visar hela frågan.',
   avgjorda?avgjorda+(avgjorda===1?' "Skyddad merge"-fråga gäller en PR':' "Skyddad merge"-frågor gäller PR:er')+' som redan är mergad eller stängd och visas inte.':''].filter(Boolean).join(' '));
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
    rader.push({...vantarKlass({kalla:'lage',rad:{typ:typ==='nasta'?(blockerad?'sparr':'nasta'):'beslut'}}),id:'lage-'+pid+'-'+(v.id||typ),kalla:typ==='nasta'?(blockerad?'Spärr':'Nästa steg'):v.kalla==='fraga'?'Fråga':'Beslut',niva:'projekt',projekt:(r.projekt||namn.get(pid)||'').split(':')[0]||null,
     rubrik:lageVantarText(v),beskrivning:typ==='nasta'?text(r.varfor):'',prioritet:blockerad?'hog':'normal',tid:v.skapad_at||r.sedan,
     gor:typ==='nasta'?(lageStoppadDel(v)?'En del i bygget är stoppad. Öppna projektets Styrning och ta ställning till den stoppade delen.':blockerad?'Spärren kan bara du häva. Öppna projektets Arbetsrum och ta ställning.':'Projektets nästa steg väntar på dig. Öppna Arbetsrum.'):(v.kalla==='fraga'?'Frågan om produktförslaget väntar på ditt svar under projektets Produktförslag.':'Beslutet väntar på ditt svar på Idag.'),
     lankar:[{text:typ==='nasta'?(lageStoppadDel(v)?'Öppna Styrning':'Öppna Arbetsrum'):v.kalla==='fraga'?'Svara under Produktförslag':'Svara på Idag',url:lageVantarHref(v,pid),knapp:true}]});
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
  // Ett svar som är nyare än rapporten: raden står kvar (och räknas) tills nästa rapport, men frågan är besvarad.
  const besvarad=r=>(Array.isArray(k.driftsvar?.data)?k.driftsvar.data:[]).find(s=>String(s.migration)===String(r.nummer).padStart(3,'0')&&Date.parse(s.besvarad_at)>Date.parse(r.uppdaterad_at))?.svar||'';
  for(const r of vantar)rader.push({...vantarKlass({kalla:'drift',rad:r}),osaker,svar:besvarad(r),id:'drift-'+r.nummer,kalla:'Drift-ja',niva:'zeus',projekt:null,rubrik:r.rubrik,beskrivning:'',prioritet:'normal',tid:r.uppdaterad_at,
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
   rader.push({...vantarKlass({kalla:'arbete',rad:r}),osaker:osaker&&r.typ==='pr',id:'arbete-'+r.nyckel,kalla:r.typ==='pr'?'PR':'Steg',niva:'zeus',projekt:null,rubrik:(r.typ==='pr'?'#'+r.pr+' · ':'')+r.sak,beskrivning:text(r.vantar_pa)?'Väntar på: '+text(r.vantar_pa):'',
    prioritet:'normal',tid:r.andrad_at||r.synkad_at,gor:text(r.nasta)||'Läs underlaget och ta nästa steg.',
    lankar:pr?[{text:'Öppna PR #'+r.pr,url:pr,knapp:true}]:steg?[{text:'Öppna',url:steg,knapp:true}]:[]});
  }
  const senast=k.arbete.data.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
  const gammal=k.arbete.data.length>0&&!(nu-Date.parse(senast)<=VANTAR_SYNK_MAX_MS);
  satt('arbete',true,ar.length,senast?'Synkat från GitHub '+tid(senast)+'.':'Ingen synktid.');
  if(gammal)inaktuellt='Arbetsläget är inaktuellt: synken är äldre än tre timmar ('+(tid(senast)||'okänd tid')+'). Det påverkar bara stegen i den här gruppen.';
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
  for(const a of ar)rader.push({...vantarKlass({kalla:'arende',rad:a}),osaker,id:'arende-'+a.id,kalla:a.kalla==='underlag_vakt'?'Driftlarm':'Ärende',niva:vantarUUID(a.project_id)?'projekt':'zeus',projekt:vantarUUID(a.project_id)?namn.get(a.project_id)||null:null,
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
   gor:'Ingen fråga på Idag pekar på planen ännu, så den kan inte godkännas än. Du kan läsa den i projektets Styrning.',
   lankar:[{text:'Läs i Styrning',url:'#projekt/'+p.project_id+'/styrning'}]});
  satt('byggplan',true,forslag.length,'Räknas inte i antalet.');
 }
 const ordning=(a,b)=>((PRIO[a.prioritet]??1)-(PRIO[b.prioritet]??1))||vantarTidCmp(a.forfaller,b.forfaller)||vantarTidCmp(a.tid,b.tid);
 rader.sort(ordning);kommer.sort(ordning);
 const fel=VANTAR_KALLOR.filter(([id])=>id!=='byggplan'&&!kallor[id]?.ok).map(([id,n])=>n+': '+(kallor[id]?.not||'okänt')).concat(extraFel);
 if(kalla!==undefined){
  const poster=new Map((kalla?.vantar?.poster||[]).map(p=>[p.nyckel,p]));
  for(const r of rader){
   const p=poster.get(r.id);
   if(p){r.klass=p.klass;r.orsak=p.orsak;r.osaker=p.osaker;r.ejIKallan=false;}
   else if(kalla){r.osaker=true;r.ejIKallan=true;}
  }
 }
 const beslut=rader.filter(r=>r.klass!=='hanteras'),hanteras=rader.filter(r=>r.klass==='hanteras');
 // Ägarfrågorna själva: kunde kön inte läsas är antalet okänt ("?"); kunde detaljerna inte läsas sägs det överst.
 const agarFel=!koOk?'Beslutskön kunde inte läsas, så antalet beslut är okänt, inte noll.':!agarOk?'Ägarfrågornas detaljer kunde inte läsas, så alla frågor i kön visas som beslut för dig.':'';
 if(kalla!==undefined)return {rader,beslut,hanteras,kommer,kallor,fel,agarFel:kalla?'':'Källan zeus_agarlage (420) kunde inte läsas, så antalet beslut är okänt, inte noll.',inaktuellt,avgjorda,
  antal:kalla?kalla.vantar.antal:null,antalKant:!!kalla,komplett:!!kalla,kalla:true};
 return {rader,beslut,hanteras,kommer,kallor,fel,agarFel,inaktuellt,avgjorda,antal:beslut.filter(r=>!r.osaker).length,antalKant:koOk,komplett:!fel.length};
}
// Rubrikens och menyns siffra: bara "Beslut för dig". Okänd ("?") när beslutskön inte kunde läsas, eller när en annan
// källa fallerade och antalet är 0 (okänt är aldrig noll), som i vantarAntalVisning.
function vantarAntalText(b){if(b.kalla)return Number.isInteger(b.antal)?String(b.antal):'?';return b.antalKant===false||(b.komplett===false&&b.antal===0)?'?':String(b.antal);}
// Klartext för en rad (Tobias 2026-12-18 om Idags beslut: "these are impossible for me to understand"). Samma regler
// som Beslutsköns kort (41a, Tobias 2026-12-08): rubrik i vardagsord, en mening om varför, vad han gör; ID:n, interna
// märkningar och utredningstext under Detaljer. Bara läsning: radens data (rubrik, gor, klass) och antalet ändras inte,
// och originaltexten står alltid oförändrad under Detaljer.
const VANTAR_ZEUS_FEL=/^(?:Rätta orsaken i Zeus|Utredd \d+ gånger utan resultat)/;
function vantarKlartext(r){
 const t=v=>typeof v==='string'?v.trim():'',rub=t(r.rubrik),gor=t(r.gor),stada=v=>(typeof ktStada==='function'?ktStada(v):t(v));
 const kort=v=>(typeof ktKortTitel==='function'?ktKortTitel(v):stada(v));
 const sam=typeof beslutSammanfattning==='function'?beslutSammanfattning(t(r.beskrivning))?.kort:'',beskr=stada(sam||t(r.beskrivning));
 let m;
 if(r.kalla==='Drift-ja'){
  const nr=(/^drift-(\d+)$/.exec(t(r.id))||/(\d+)/.exec(rub)||[])[1]||'';
  return {rubrik:'En färdig ändring i Zeus databas väntar på att slås på'+(nr?' (nr '+nr+')':''),
   varfor:'Ändringen är granskad och inlagd i koden, men den riktiga databasen ändras först när du säger ja.',
   gor:'Be Claude om en rekommendation för ändring '+(nr||'…')+'. Säger du ja förbereder Claude tillståndet, och du godkänner det på GitHub.'};
 }
 if(r.kalla==='PR'&&(m=/^#(\d+)\s*·\s*(.*)$/s.exec(rub))){
  const titel=typeof ktPrTitel==='function'?ktPrTitel(m[2]):stada(m[2]);
  return {rubrik:'Godkänn ändring i Zeus – '+(titel||'PR #'+m[1]),varfor:(beskr?beskr+' ':'')+'Ändringen får bara läggas in med ditt ja.',
   gor:stada(gor)||'Öppna ändringen och lägg in den om du godkänner den.'};
 }
 if(r.kalla==='Ärende'||r.kalla==='Driftlarm'){
  const zeusFel=VANTAR_ZEUS_FEL.test(gor);
  const amne=(m=/^Zeus har stannat:\s*(.*)$/s.exec(rub))?kort(m[1].replace(/\[[^\]]*\]/g,' ').replace(/^\s*IDE\s+/i,'')):'';
  if(/^Styrningsflagga i Växeln$/i.test(rub))return {rubrik:'En AI-modell stoppade en uppgift och vill att du tittar på det',
   varfor:'Modellen markerade uppgiften som något som kräver ägarens ögon. Zeus får inte gå förbi ett sådant stopp utan dig.',
   gor:'Be Claude kontrollera om stoppet var befogat. Claude säger då om du behöver göra något.'};
  const pre=/^Behöver ägaren \((?:261|335), ([^)]+)\):\s*(.*)$/si.exec(gor);
  return {rubrik:amne?'Zeus har fastnat på ”'+amne+'”':(stada(rub)||rub),
   varfor:zeusFel?'Det är ett tekniskt fel i Zeus. Det är Claudes uppgift att rätta det, inte ditt beslut.'
    :pre?'Zeus utredning säger att det behöver ditt beslut om '+pre[1].trim().toLowerCase()+'.':'',
   gor:zeusFel?'Inget för dig. Be Claude rätta eller stänga det om det ligger kvar.'
    :pre?(typeof ktForstaMening==='function'?ktForstaMening(pre[2]):stada(pre[2]))||'Läs underlaget under Detaljer och ta ställning.'
    :(stada(gor)||'Läs underlaget under Detaljer.')};
 }
 return {rubrik:stada(rub)||rub,varfor:beskr,gor:stada(gor)||gor};
}
function vantarRad(r){
 const insyn=r.klass==='hanteras',k=vantarKlartext(r);
 const lank=l=>{
  const extern=/^https:/.test(l.url);
  return '<a class="'+(l.knapp&&!insyn?'bk-knapp ja':'vantar-lank')+'" href="'+esc(l.url)+'"'+(extern?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(l.text)+(extern?' ↗':' →')+'</a>';
 };
 const detaljer='<details class="vantar-detaljer"><summary>Detaljer</summary>'
  +'<p class="vantar-text">Originaltext: '+esc(r.rubrik||'Utan rubrik')+'</p>'
  +(r.beskrivning?'<p class="vantar-text">'+esc(r.beskrivning)+'</p>':'')
  +(r.gor?'<p class="vantar-text">I underlaget står: '+esc(r.gor)+'</p>':'')+'</details>';
 return '<article class="vantar-rad" data-vantar="'+esc(r.id)+'"><div class="vantar-huvud"><span class="chip du">'+esc(r.kalla)+'</span>'
  +(r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(r.projekt):'')+'</span>':'<span class="chip zeus">Zeus</span>')
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')+(r.ejIKallan?'<span class="chip">Inte i källan · räknas inte</span>':r.osaker?'<span class="chip">Kan också stå i kön · räknas inte</span>':'')+'</div>'
  +'<h3>'+esc(k.rubrik||r.rubrik||'Utan rubrik')+'</h3>'
  +'<p class="vantar-nar">Väntar sedan '+esc(tid(r.tid)||'okänd tid')+(r.forfaller?' · förfaller '+esc(tid(r.forfaller)):'')+(r.belopp!=null&&r.belopp!==''?' · <span class="num">'+esc(kr(r.belopp))+'</span>':'')+'</p>'
  +(k.varfor?'<p class="vantar-text vantar-varfor">'+esc(k.varfor)+'</p>':'')
  +(insyn?'<p class="vantar-gor"><b>Varför här:</b> '+esc(r.orsak||'')+'</p>'
   :'<p class="vantar-gor"><b>Gör så här:</b> '+esc(k.gor||r.gor)+'</p>')
  +(!insyn&&r.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(r.ja)+'</p>':'')+(!insyn&&r.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(r.nej)+'</p>':'')
  +(r.lankar.length?'<div class="vantar-lankar">'+r.lankar.map(lank).join('')+'</div>':'')+detaljer+'</article>';
}
// Flera databasändringar som väntar på drift-ja visas som ett kort (antalet ändras inte: varje ändring är ett eget ja).
function vantarDriftGrupp(rader){
 const d=rader.filter(r=>r.kalla==='Drift-ja'&&r.klass!=='hanteras'&&!r.osaker&&!r.ejIKallan);
 if(d.length<2)return rader.map(vantarRad).join('');
 const nr=d.map(r=>(/^drift-(\d+)$/.exec(String(r.id||''))||/(\d+)/.exec(String(r.rubrik||''))||[])[1]).filter(Boolean);
 const forst=d.reduce((m,r)=>vantarTidCmp(r.tid,m)<0?r.tid:m,d[0].tid);
 const grupp='<article class="vantar-rad" data-vantar="drift-grupp"><div class="vantar-huvud"><span class="chip du">Drift-ja</span><span class="chip zeus">Zeus</span>'+(d.some(r=>r.prioritet==='hog')?'<span class="chip hog">Prioritet hög</span>':'')+'</div>'
  +'<h3>'+esc(d.length+' färdiga ändringar i Zeus databas väntar på att slås på')+'</h3>'
  +'<p class="vantar-nar">Väntar sedan '+esc(tid(forst)||'okänd tid')+'</p>'
  +'<p class="vantar-text vantar-varfor">De är granskade och inlagda i koden, men den riktiga databasen ändras först när du säger ja. Varje ändring räknas som ett eget beslut.</p>'
  +'<p class="vantar-gor"><b>Gör så här:</b> Be Claude gå igenom dem och rekommendera vad som ska göras med var och en. Du kan sedan svara i ett och samma meddelande, ja eller nej för var och en.</p>'
  +'<details class="vantar-detaljer"><summary>Detaljer</summary><p class="vantar-text">Nummer: '+esc(nr.join(', '))+'</p>'
  +d.map(r=>'<p class="vantar-text">'+esc(r.rubrik||'')+'. I underlaget står: '+esc(r.gor||'')+'</p>').join('')
  +(d[0].lankar||[]).filter(l=>/^https:/.test(l.url)).slice(0,1).map(l=>'<p><a class="vantar-lank" href="'+esc(l.url)+'" target="_blank" rel="noopener noreferrer">'+esc(l.text)+' ↗</a></p>').join('')+'</details></article>';
 let lagd=false;
 return rader.map(r=>{if(!d.includes(r))return vantarRad(r);if(lagd)return '';lagd=true;return grupp;}).join('');
}
// insyn (sidan Ärenden under Under huven): det som räknas besvaras på Idag, så här står bara det som inte syns där.
function vantarHtml(b,insyn=false){
 const n=vantarAntalText(b),beslut=b.beslut||[],hanteras=b.hanteras||[],ejRaknat=beslut.filter(r=>r.osaker||r.ejIKallan);
 // Överst: bara siffran för "Beslut för dig". Läsfel står tydligt under, aldrig som "minst" i rubriken.
 let h='<section class="kort vantar-topp" aria-live="polite"><p class="vantar-antal"><span class="num">'+esc(n)+'</span> beslut väntar på dig</p>'
  +'<p class="dampad">Bara det som är ditt: pengar, konton och nycklar, mandat, avtal och riktning. · Senaste läsningen: '+farskSpan('vantar')+'</p>'
  +(b.reserv?'<p class="vantar-reserv" role="status"><b>Räknat i sidan, 420 inte i drift.</b> Källan zeus_agarlage finns inte i databasen än, så antalet är sidans egen räkning.</p>':'')
  +(b.agarFel?'<p class="vantar-agarfel" role="alert"><b>Okänt är aldrig noll.</b> '+esc(b.agarFel)+'</p>':'')
  +(b.fel.length?'<ul class="vantar-fel" role="alert">'+b.fel.map(f=>'<li>Läsfel · '+esc(f)+'</li>').join('')+'</ul>':'')+'</section>';
 if(insyn){if(ejRaknat.length)h+='<section class="vantar-beslut"><h2>Räknas inte som beslut</h2><div class="vantar-lista">'+ejRaknat.map(vantarRad).join('')+'</div></section>';}
 else h+='<section class="vantar-beslut"><h2>Beslut för dig</h2>'+(beslut.length?'<div class="vantar-lista">'+vantarDriftGrupp(beslut)+'</div>'
  :'<p class="tom vantar-tom">'+(b.komplett?'Inget väntar på dig just nu.':'Inget beslut hittades i de källor som gick att läsa. Läsfelen står ovan.')+'</p>')+'</section>';
 h+='<details class="kort vantar-hanteras"'+(insyn?' open':'')+'><summary>Zeus och assistenterna hanterar ('+esc(String(hanteras.length))+')</summary>'
  +'<p class="dampad">Det här är procedur och teknik, för insyn. '+(hanteras.some(r=>r.merge)?'Bara raderna med länk till GitHub är dina: de ändringarna lägger du själv in där.':'Du behöver inte göra något.')+'</p>'
  +(b.inaktuellt?'<p class="dampad vantar-inaktuell">'+esc(b.inaktuellt)+'</p>':'')
  +(hanteras.length?'<div class="vantar-lista">'+hanteras.map(vantarRad).join('')+'</div>':'<p class="dampad">Inget just nu.</p>')+'</details>';
 if(b.kommer?.length)h+='<section class="vantar-kommer"><h2>Kommer · räknas inte</h2><p class="dampad">Väntar inte på dig än: frågan har inte kommit till Idag.</p><div class="vantar-lista">'+b.kommer.map(vantarRad).join('')+'</div></section>';
 h+='<details class="kort vantar-kallor"><summary>Källor</summary><ul>'+VANTAR_KALLOR.map(([id,namn])=>{
  const s=b.kallor[id];
  return '<li><b>'+esc(namn)+'</b> · '+(s?.ok?esc(String(s.antal))+(id==='byggplan'?' kommer':' väntar'):'<span class="chip fel">Läsfel</span>')+(s?.not?' · <span class="dampad">'+esc(s.not)+'</span>':'')+'</li>';
 }).join('')+'<li><b>PR:er på C-listan direkt från GitHub</b> · <span class="chip hog">Källa saknas</span> · <span class="dampad">Okänt, inte noll. Sidan har ingen GitHub-token; en PR som väntar på ditt ja syns här bara när arbetsläget har stämt av den mot dig. Behöver en serverkälla, till exempel händelseloggen.</span></li>'
  +'<li><b>Mandattillägg</b> · <span class="dampad">Har inget väntande läge; du lägger dem själv i projektets Styrning.</span></li></ul></details>';
 return h;
}
// Menyns antal: senaste kända värde, '?' när det är okänt. Ritas med menyn (10-rutter.js) och uppdateras efter läsning.
// Räknar bara "Beslut för dig". vantarSenast null: inte läst än (dolt). n null: okänt ('?'). kant false: en källa
// kunde inte läsas; siffran visas utan "minst", och noll blir '?' (okänt är aldrig noll).
function vantarAntalVisning(s=vantarSenast){
 if(!s)return {dold:true,text:'',etikett:'Antal beslut läses in'};
 if(s.n===null||(!s.kant&&s.n===0))return {dold:false,text:'?',etikett:'Antal beslut som väntar på dig är okänt'};
 const e=(s.n===1?'1 beslut väntar på dig':s.n+' beslut väntar på dig')+(s.kant?'':'; en källa kunde inte läsas')+(typeof alReservNot==='function'?alReservNot():'');
 return {dold:s.n===0,text:String(s.n),etikett:e};
}
function vantarAntalHtml(){
 // Första gången menyn ritas efter inloggningen läses antalet direkt, genom läsrytmens slinga (aldrig parallellt).
 if(!vantarSenast)Promise.resolve().then(()=>VANTAR_SLINGA?lasSlingaKor(VANTAR_SLINGA):vantarBakgrund()).catch(()=>{});
 const v=vantarAntalVisning();
 return '<span class="antal num" id="vantarAntal"'+(v.dold?' hidden':'')+' aria-label="'+esc(v.etikett)+'" title="'+esc(v.etikett)+'">'+esc(v.text)+'</span>';
}
function vantarSatAntal(b){
 vantarAntalGen++;
 vantarSenast=b?{n:b.antalKant===false?null:b.antal,kant:b.komplett}:{n:null,kant:false};
 const a=$('vantarAntal');if(!a)return;
 const v=vantarAntalVisning();
 a.hidden=v.dold;a.textContent=v.text;a.setAttribute?.('aria-label',v.etikett);a.setAttribute?.('title',v.etikett);
}
async function vyVantar(insyn=false){
 const nr=sekvNy('vantar'),aktuell=()=>sekvAktuell('vantar',nr)&&!(aktuellRutt&&aktuellRutt.id!==(insyn?'arenden':'vantar'));
 try{
  const [d,kalla]=await Promise.all([vantarLasMedGrans(),lasAgarlage({tvinga:true})]);
  // Reserven (420 inte i drift): sidans räkning, märkt. Annars källans antal och klassning.
  const b=kalla?.reserv?{...vantarBild(d,Date.now()),reserv:true}:vantarBild(d,Date.now(),kalla);
  if(!sekvAktuell('vantar',nr))return;
  vantarSatAntal(b);
  try{vantarEfterLas?.(d);}catch{}
  if(VANTAR_SLINGA)lasStampla(VANTAR_SLINGA); // den öppna flikens läsning räknas som bakgrundens senaste
  if(!aktuell())return;
  farskStampla('vantar');
  $('vy').innerHTML=vantarHtml(b,insyn);
 }catch(e){if(!aktuell())return;vantarSatAntal(null);$('vy').innerHTML=felRuta(e);}
}
BYGGDA.vantar=()=>vyVantar();
BYGGDA.arenden=()=>vyVantar(true);
// Menyns antal hålls aktuellt i bakgrunden när fliken inte är öppen, genom läsrytmen (09-lasrytm.js, Tobias
// 2026-11-25 "ja glesare läsning"): direkt när menyn första gången ritas och sedan högst var 5:e minut
// (LASRYTM.BAKGRUND_MS), inget medan fliken är dold, aldrig parallellt och med läsrytmens väntan efter fel.
// Den öppna fliken läses om av rutterna. Ett bakgrundssvar som kommer efter ett nyare antal skriver inte över det.
// vantarEfterLas: valfri krok (#1091) — 63-projektsidor sätter den så projektmodellen fylls utan att kopiera vyVantar.
let vantarEfterLas=null;
let vantarBakgrundPagar=false;
function vantarBakgrundAvstar(){return vantarBakgrundPagar||document.hidden||!$('app')||$('app').hidden||['vantar','arenden'].includes(aktuellRutt?.id);}
async function vantarBakgrund(){
 if(vantarBakgrundAvstar())return;
 vantarBakgrundPagar=true;
 const gen=vantarAntalGen;
 let b=null;
 try{
  // Antalet är källans (420); sidans källor läses bara för projektsidornas modell (vantarEfterLas).
  const [d,kalla]=await Promise.all([vantarEfterLas?vantarLasMedGrans().catch(()=>null):null,lasAgarlage({tvinga:true})]);
  b=kalla&&Number.isInteger(kalla.vantar.antal)?{antal:kalla.vantar.antal,komplett:true,antalKant:true}:null;
  try{if(d)vantarEfterLas?.(d);}catch{}
 }catch{b=null;}
 finally{vantarBakgrundPagar=false;}
 if(gen===vantarAntalGen)vantarSatAntal(b);
}
// Slingan avstår (undefined) när fliken är öppen, sidan är dold eller ägaren inte är inloggad; då räknas inget som läst.
const VANTAR_SLINGA=typeof lasSlinga==='function'?lasSlinga('vantar',LASRYTM.BAKGRUND_MS,()=>vantarBakgrundAvstar()?undefined:vantarBakgrund()):null;
