// ---------- v3: data ur kontrakterade vyer ----------
// Varje rad prövas mot sitt kontrakt i contracts/ innan den visas. En rad som inte stämmer
// visas aldrig som om den vore rätt; vyn säger i stället att läget inte kunde läsas.
const V3_SCHEMAS={
 beslutsko:@contract("views/zeus_beslutsko.row.schema.json"),
 cell:@contract("views/zeus_cell_ekonomi.row.schema.json"),
 handelse:@contract("views/zeus_handelselogg.row.schema.json"),
 svara:@contract("rpc/zeus_agarbeslut_svara.args.schema.json"),
 pausa:@contract("rpc/zeus_projekt_pausa_checkpoint.args.schema.json"),
 roadmap:@contract("views/zeus_roadmap.row.schema.json"),
 audit:@contract("views/zeus_audit.row.schema.json")
};
const KR=new Intl.NumberFormat('sv-SE',{minimumFractionDigits:2,maximumFractionDigits:2});
const KR0=new Intl.NumberFormat('sv-SE',{maximumFractionDigits:0});
function kr(v){if(v===null||v===undefined||v==='')return '–';const n=Number(v);return Number.isFinite(n)?(n<0?'−':'')+KR.format(Math.abs(n)).replace(/,00$/,'')+' kr':'–';}
function krHel(v){const n=Number(v);return Number.isFinite(n)?KR0.format(n)+' kr':'–';}
function tid(v){if(!v)return '';const d=new Date(v);return Number.isNaN(d.getTime())?'':d.toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'});}
async function lasVy(namn,schema,bygg,signal){
 const fraga=bygg(sb.from(namn).select('*'));
 const {data,error}=await (signal&&typeof fraga.abortSignal==='function'?fraga.abortSignal(signal):fraga);
 if(error||!Array.isArray(data)){const e=new Error(namn+': kunde inte läsas');e.code=String(error?.code||'');throw e;}
 const fel=data.find(r=>!schemaCheck(schema,r));
 if(fel)throw new Error(namn+': en rad följer inte kontraktet');
 return data;
}
const lasBeslutsko=()=>lasVy('zeus_beslutsko',V3_SCHEMAS.beslutsko,q=>q.order('skapad_at',{ascending:false}).limit(200));
// 252: gamla plan-/pilotbelopp är historik, inte aktiva tak. Identiteten läses ur
// databasens projektslug, aldrig ur namnet eller ett hårdkodat projekt-ID.
async function lasCeller(){
 const [rader,meta]=await Promise.all([
  lasVy('zeus_cell_ekonomi',V3_SCHEMAS.cell,q=>q),
  Promise.resolve(sb.from('board_projects').select('id,slug').eq('slug','project-zeus').limit(2)).catch(()=>({data:null,error:true}))
 ]);
 const ok=!!meta&&!meta.error&&Array.isArray(meta.data)&&meta.data.length===1&&meta.data.every(p=>p&&p.slug==='project-zeus'&&typeof p.id==='string');
 const ids=new Set(ok?meta.data.map(p=>p.id):[]);
 return rader.map(c=>({...c,identitet_ok:ok,egen_cell:ok&&ids.has(c.project_id),budget_sek:ids.has(c.project_id)||c.niva==='zeus'||!ok&&c.niva==='projekt'?null:c.budget_sek}));
}
function cellBudgetText(c,celler){
 if(c?.identitet_ok===false&&['projekt','zeus'].includes(c.niva))return 'okänt (cellidentitet kunde inte verifieras)';
 if(c?.egen_cell||c?.niva==='zeus'){
  if(!Array.isArray(celler))throw new Error('Totaltakets underlag kunde inte verifieras');
  // 420: totaltaket (budget.manadstak_totalt_sek) tas ur källan zeus_agarlage, aldrig ur cellraden; okänt utan källa.
  // Zeus egen budget (zeus_workspaces.monthly_budget_sek) står med sitt namn när källan zeus_agarlage är läst,
  // som "okänt" när den inte kunde läsas, och inte alls innan den har lästs. lasCeller nollar budgeten för Zeus celler
  // (252: gamla belopp är historik), så beloppet tas ur källan, aldrig ur cellraden.
  const egen=typeof alLast!=='function'||alLast()===null?'':' · Zeus egen drift '+(alLast()?alBelopp(alTak().zeus.tak):'okänt');
  const tak=typeof alLast==='function'&&alLast()?alTak().totaltak.tak:null;
  return 'Delar totaltaket'+(tak!=null?' '+krHel(tak):' (okänt belopp)')+egen;
 }
 return c?.budget_sek==null?'okänt':krHel(c.budget_sek);
}
const lasHandelser=(n=15)=>lasVy('zeus_handelselogg',V3_SCHEMAS.handelse,q=>q.order('tid',{ascending:false}).limit(n));
const lasRoadmap=signal=>lasVy('zeus_roadmap',V3_SCHEMAS.roadmap,q=>q.order('ordning').limit(500),signal);
// zeus_audit är dyr att läsa (2026-11-25: över 5 s per läsning, databasen på ~96 % CPU, de flesta 5xx-svaren
// under dygnet). Tobias: "ja glesare läsning". Vyn läses därför högst en gång per AUDIT_CACHE_MS per flik:
// Hem, Roadmap och Karta delar samma läsning, och anrop medan en läsning pågår väntar in den i stället för att
// starta en ny. Vid fel visas senast lästa data, och nästa försök görs först AUDIT_CACHE_MS efter felet.
// Ingen vy har en läs om-knapp; en tvingad läsning (lasAuditKalla) får bara kopplas till ett uttryckligt klick.
// En läsning som inte svarat på AUDIT_TIDSGRANS_MS räknas som fel, så att en hängande läsning släpps.
const AUDIT_CACHE_MS=600000,AUDIT_TIDSGRANS_MS=20000;
const AUDIT_CACHE={data:null,fel:null,tid:0,pagar:null};
function lasAuditKalla(){
 const c=AUDIT_CACHE;
 if(c.pagar)return c.pagar;
 c.tid=Date.now();
 let timer;
 const grans=new Promise((_,nej)=>{timer=setTimeout(()=>nej(new Error('zeus_audit: tidsgräns')),AUDIT_TIDSGRANS_MS);});
 const las=lasVy('zeus_audit',V3_SCHEMAS.audit,q=>q.limit(200));
 las.then(()=>clearTimeout(timer),()=>clearTimeout(timer));
 const p=Promise.race([las,grans]).then(
  d=>{c.data=d;c.fel=null;c.tid=Date.now();return d.slice();},
  e=>{c.fel=e;c.tid=Date.now();if(c.data)return c.data.slice();throw e;});
 c.pagar=p;
 const klar=()=>{if(c.pagar===p)c.pagar=null;};
 p.then(klar,klar);
 return p;
}
function lasAudit(){
 const c=AUDIT_CACHE;
 if(c.pagar)return c.pagar;
 if(c.tid&&Date.now()-c.tid<AUDIT_CACHE_MS){
  if(c.data)return Promise.resolve(c.data.slice());
  return Promise.reject(c.fel||new Error('zeus_audit: kunde inte läsas'));
 }
 return lasAuditKalla();
}
// Byggplanens fråga (230) lovar i databasen att Zeus väntar 7 dagar efter ett nej utan kommentar. Efter ett stoppat bygge
// lägger Zeus då inget nytt förslag alls (367), så satsen ersätts med en som stämmer i båda fallen (Tobias 2026-12-23).
// Bara texten på sidan byts. Alla ytor som visar vid_nej går genom den här funktionen.
const PLAN_NEJ_KOMMENTAR='Skriv i kommentaren vad som ska ändras, så föreslår Zeus en ny inom ett dygn. Utan kommentar är det inte säkert att det kommer någon ny plan.';
function vidNejText(v){
 return typeof v==='string'?v.replace('Med en kommentar föreslår Zeus en ny inom ett dygn, med kommentaren som underlag; utan kommentar väntar Zeus 7 dagar.',
  PLAN_NEJ_KOMMENTAR):v;
}
// Ägarbesluten i kön med typ, status, projekt och texterna vid_ja/vid_nej (zeus_agarbeslut, bara dessa kolumner).
// Kan de inte läsas ges en tom lista: kortet visar då inga förklaringar och ingen stanna-knapp.
// lasAgarbeslutRaderFel säger också om läsningen misslyckades (fel), för Beslutskön som då spärrar Ja.
async function lasAgarbeslutRaderFel(ids){
 if(!ids.length)return {rader:[],fel:false};
 try{
  const {data,error}=await sb.from('zeus_agarbeslut').select('*').in('id',ids);
  return error||!Array.isArray(data)?{rader:[],fel:true}:{rader:data.filter(a=>a&&typeof a==='object').map(a=>({...a,vid_nej:vidNejText(a.vid_nej)})),fel:false};
 }catch{return {rader:[],fel:true};}
}
async function lasAgarbeslutRader(ids){return (await lasAgarbeslutRaderFel(ids)).rader;}
async function lasTrappan(){const {data,error}=await sb.rpc('board_ladder_status');return error||!Array.isArray(data)?null:data[0]||null;}
function felRuta(e){return '<div class="tom" role="alert">'+esc(e.message||'Läget kunde inte läsas.')+' Uppdatera sidan och försök igen.</div>';}
// Ordning i kön: hög prioritet först, sedan närmast förfallodatum, sedan äldst.
const PRIO={hog:0,normal:1,lag:2};
function sorteraKo(rader){return [...rader].sort((a,b)=>(PRIO[a.prioritet]-PRIO[b.prioritet])||((a.forfaller_at?Date.parse(a.forfaller_at):Infinity)-(b.forfaller_at?Date.parse(b.forfaller_at):Infinity))||(Date.parse(a.skapad_at)-Date.parse(b.skapad_at)));}
