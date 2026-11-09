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
async function lasVy(namn,schema,bygg){
 const {data,error}=await bygg(sb.from(namn).select('*'));
 if(error||!Array.isArray(data))throw new Error(namn+': kunde inte läsas');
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
  const tot=celler.find(x=>x.niva==='totalt');
  return 'Delar totaltaket'+(tot?.budget_sek!=null?' '+krHel(tot.budget_sek):' (okänt belopp)');
 }
 return c?.budget_sek==null?'okänt':krHel(c.budget_sek);
}
const lasHandelser=(n=15)=>lasVy('zeus_handelselogg',V3_SCHEMAS.handelse,q=>q.order('tid',{ascending:false}).limit(n));
const lasRoadmap=()=>lasVy('zeus_roadmap',V3_SCHEMAS.roadmap,q=>q.order('ordning').limit(500));
const lasAudit=()=>lasVy('zeus_audit',V3_SCHEMAS.audit,q=>q.limit(200));
// Ägarbesluten i kön med typ, status, projekt och texterna vid_ja/vid_nej (zeus_agarbeslut, bara dessa kolumner).
// Kan de inte läsas ges en tom lista: kortet visar då inga förklaringar och ingen stanna-knapp.
// lasAgarbeslutRaderFel säger också om läsningen misslyckades (fel), för Beslutskön som då spärrar Ja.
async function lasAgarbeslutRaderFel(ids){
 if(!ids.length)return {rader:[],fel:false};
 try{
  const {data,error}=await sb.from('zeus_agarbeslut').select('*').in('id',ids);
  return error||!Array.isArray(data)?{rader:[],fel:true}:{rader:data.filter(a=>a&&typeof a==='object'),fel:false};
 }catch{return {rader:[],fel:true};}
}
async function lasAgarbeslutRader(ids){return (await lasAgarbeslutRaderFel(ids)).rader;}
async function lasTrappan(){const {data,error}=await sb.rpc('board_ladder_status');return error||!Array.isArray(data)?null:data[0]||null;}
function felRuta(e){return '<div class="tom" role="alert">'+esc(e.message||'Läget kunde inte läsas.')+' Uppdatera sidan och försök igen.</div>';}
// Ordning i kön: hög prioritet först, sedan närmast förfallodatum, sedan äldst.
const PRIO={hog:0,normal:1,lag:2};
function sorteraKo(rader){return [...rader].sort((a,b)=>(PRIO[a.prioritet]-PRIO[b.prioritet])||((a.forfaller_at?Date.parse(a.forfaller_at):Infinity)-(b.forfaller_at?Date.parse(b.forfaller_at):Infinity))||(Date.parse(a.skapad_at)-Date.parse(b.skapad_at)));}
