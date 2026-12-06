// ---------- v3: en sanning för ägarens tal (420) ----------
// Tobias 2026-12-06, fas 1 "En sanning": menyn, startsidan, System, Drift, Zeus just nu och områdesflikarna visar samma
// tal ur samma källa, läs-RPC:n zeus_agarlage() (migration 420). Sidan räknar inte själv och visar aldrig en avkortad
// listas längd som ett antal. Källan svarar med:
//  vantar.antal        beslut som väntar på ägaren, en klassning (vantarKlass/vantarBild flyttad till servern);
//  felko.antal         count(*) ur zeus_felko (inte listans längd), per_arbetsyta för Zeus egna uppdrag;
//  drift.delar         zeus_driftstatus() med pulsskydd: en tid före 1970-01-02 är null och "vilar eller okänd";
//  projekt[]           station (313: ide…mal) och fas (board_projects.phase) under skilda namn, och motsägelser;
//  kostnad             totaltaket ("Totaltak för hela Zeus", budget.manadstak_totalt_sek) och Zeus egen drift
//                      (zeus_workspaces.monthly_budget_sek) med förbrukat (faktisk), reserverat och okänt;
//  omraden             Vakter, Bygge och moln, Granskning och PR.
// Kan källan inte läsas (fel eller fel form) är varje tal okänt: "?" eller "okänt", aldrig 0. Finns RPC:n inte alls
// (420 inte i drift: PGRST202 eller 404) gäller reserven alReserv: felkön räknas med count i databasen, väntande beslut
// räknas i sidan och märks "räknat i sidan, 420 inte i drift", och allt annat är okänt.
const AL_V3={svar:@contract("rpc/zeus_agarlage.response.schema.json")};
// AL_TIDSGRANS_MS gäller RPC:n och reservens count var för sig; AL_TOTAL_MS är taket för en hel läsning, så att en
// läsning alltid blir klar och AL.pagar alltid släpps (granskningen av #1389, kommentar 7463983865).
const AL_CACHE_MS=30000,AL_TIDSGRANS_MS=20000,AL_TOTAL_MS=2*AL_TIDSGRANS_MS+5000;
// gen: läsningens nummer. Bara den senast startade läsningen skriver AL; ett sent svar skriver aldrig över en nyare.
const AL={data:null,fel:null,tid:0,pagar:null,gen:0};
const AL_STATIONER={ide:'Idé',baslinje:'Baslinje',byggplan:'Byggplan',bygg:'Bygg',mal:'Mål'};
// Svaret prövas mot kontraktet och mot sig självt: antalet är antalet beslut i posterna som inte är osäkra.
function alGiltig(d){
 if(!d||!schemaCheck(AL_V3.svar,d))return false;
 const n=d.vantar.poster.filter(p=>p.klass==='beslut'&&!p.osaker).length;
 return n===d.vantar.antal;
}
// Ett löfte med en egen tidsgräns: när tiden går ut blir svaret vid, och timern städas alltid bort.
function alMedGrans(lofte,ms,vid){
 let t=null;
 const grans=new Promise(ok=>{if(typeof setTimeout==='function')t=setTimeout(()=>ok(vid),ms);});
 return Promise.race([Promise.resolve(lofte),grans]).finally(()=>{if(t!==null&&typeof clearTimeout==='function')clearTimeout(t);});
}
// En läsning åt gången; inom AL_CACHE_MS återanvänds senaste svaret om inte tvinga anges. En tvingad läsning startar
// alltid en ny läsning, också medan en äldre pågår; den äldres svar skriver då inte över den nyare (gen). Ett fel gör
// källan okänd. Varje läsning blir klar inom AL_TOTAL_MS, och AL.pagar släpps alltid.
function lasAgarlage({tvinga=false}={}){
 if(AL.pagar&&!tvinga)return AL.pagar;
 if(!tvinga&&AL.tid&&Date.now()-AL.tid<AL_CACHE_MS)return Promise.resolve(AL.data);
 const gen=++AL.gen;
 const las=async()=>{
  const {data,error,status}=await alMedGrans(Promise.resolve().then(()=>sb.rpc('zeus_agarlage')),AL_TIDSGRANS_MS,{data:null,error:{message:'tidsgräns'}})||{};
  if(error&&alSaknas(error,status))return {data:await alReserv(),fel:AL_RESERV_TEXT};
  if(error||!alGiltig(data))return {data:null,fel:error?.message||'Källan zeus_agarlage följer inte kontraktet'};
  return {data,fel:null};
 };
 const p=alMedGrans(las().catch(e=>({data:null,fel:e?.message||'Källan zeus_agarlage kunde inte läsas'})),AL_TOTAL_MS,
   {data:null,fel:'Källan zeus_agarlage svarade inte i tid'})
  .then(r=>{
   // Överhunnen av en nyare läsning: skriv inte AL (den nyare äger den), men lämna det egna giltiga svaret till den
   // som väntar. Har den här läsningen inget giltigt svar väntar den som anropade på den nyare läsningen i stället,
   // eller får senast kända data när ingen läsning pågår (granskningen av d215b810).
   if(gen!==AL.gen)return r.data??AL.pagar??AL.data;
   AL.tid=Date.now();AL.data=r.data;AL.fel=r.fel;
   alSprid();
   return AL.data;
  })
  .finally(()=>{if(AL.pagar===p)AL.pagar=null;});
 AL.pagar=p;
 return p;
}
// RPC:n finns inte (420 är inte i drift): PostgRESTs PGRST202, HTTP 404 eller meddelandet om en saknad funktion.
const AL_RESERV_TEXT='räknat i sidan, 420 inte i drift';
function alSaknas(error,status){return error?.code==='PGRST202'||status===404||String(error?.code)==='404'||/Could not find the function/i.test(String(error?.message||''));}
// Reserven när 420 inte är i drift. Felkön: count i databasen (head, inga rader). Väntande beslut: sidans befintliga
// räkning (vantarBild), märkt. Allt annat är okänt (null). Ett tal som inte kunde läsas är null, aldrig 0.
async function alReserv(){
 // Felkön har en egen tidsgräns: ett count som aldrig svarar ger null (okänt, aldrig 0), och ägarantalet nedan
 // behålls eftersom det läses oberoende.
 const felko=alMedGrans(Promise.resolve().then(()=>sb.from('zeus_felko').select('id',{count:'exact',head:true}))
  .then(r=>r&&!r.error&&Number.isInteger(r.count)&&r.count>=0?r.count:null,()=>null),AL_TIDSGRANS_MS,null);
 const vantar=(typeof vantarLasMedGrans==='function'&&typeof vantarBild==='function'?vantarLasMedGrans().then(d=>{
  const b=vantarBild(d);return b.antalKant===false||(b.komplett===false&&b.antal===0)?null:b.antal;}):Promise.resolve(null)).catch(()=>null);
 const [f,v]=await Promise.all([felko,vantar]);
 return {reserv:true,version:null,genererad_at:null,vantar:{antal:v,hanteras:null,kallor:null,poster:[]},felko:{antal:f,per_arbetsyta:null},
  halsa:null,drift:null,projekt:[],kostnad:null,omraden:{},motsagelser:[]};
}
const alReservNot=(d=AL.data)=>d&&d.reserv?' · '+AL_RESERV_TEXT:'';
// Läst: true när ett giltigt svar finns, false när läsningen misslyckades, null när inget lästs än.
const alLast=()=>AL.data?true:AL.fel?false:null;
function alTal(n){return Number.isFinite(n)?n:null;}
const alVantarAntal=(d=AL.data)=>d?alTal(d.vantar.antal):null;
// Felkön: totalt, eller för en arbetsyta (en arbetsyta som saknas i ett läst svar har 0 i felkön).
function alFelkoAntal(d=AL.data,arbetsyta){
 if(!d)return null;
 if(arbetsyta===undefined)return alTal(d.felko.antal);
 if(!d.felko.per_arbetsyta)return null; // reserven: felkön per arbetsyta är okänd
 const n=d.felko.per_arbetsyta[arbetsyta];
 return n===undefined?0:alTal(Number(n));
}
// Talet som text: okänt blir "?" (menyns stil) eller det ord vyn anger.
function alText(n,okand='?'){return n===null||n===undefined||!Number.isFinite(Number(n))?okand:String(n);}
// Taken med sina namn. tak/forbrukat/kvar är null när de är okända.
function alTak(d=AL.data){
 const k=d?.kostnad;
 return {
  totaltak:{etikett:'Totaltak för hela Zeus',kalla:'budget.manadstak_totalt_sek',tak:k?alTal(k.totaltak.tak_sek):null,forbrukat:k?alTal(k.totaltak.forbrukat_sek):null,kvar:k?alTal(k.totaltak.kvar_sek):null,status:k?k.totaltak.forbrukat_status:'okand'},
  zeus:{etikett:'Zeus egen drift',kalla:'zeus_workspaces.monthly_budget_sek',tak:k?alTal(k.zeus_egen.budget_sek):null,forbrukat:k?alTal(k.zeus_egen.forbrukat_sek):null,kvar:k?alTal(k.zeus_egen.kvar_sek):null,status:k?k.zeus_egen.forbrukat_status:'okand'},
  reserverad:k?alTal(k.reserverad_sek):null,okand:k?alTal(k.okand_kostnad_antal):null
 };
}
const alBelopp=v=>v===null||v===undefined?'okänt':krHel(v);
function alProjekt(pid,d=AL.data){return d?d.projekt.find(p=>p.project_id===pid)||null:null;}
// Station och fas, ett ord per begrepp. Station: 313:s resa ide…mal. Fas: board_projects.phase.
function alStationText(p){return p&&p.station_nr?'Station '+p.station_nr+' av 5 · '+(AL_STATIONER[p.station]||p.station):'Station okänd';}
function alFasText(p){return p&&p.fas?'Fas '+p.fas+(Number.isInteger(p.fas_steg)?' ('+p.fas_steg+')':''):'Fas okänd';}
// Menyns två antal (Zeus och Väntar på dig) visar samma tal ur källan.
function alSprid(){
 const n=AL.data?alVantarAntal(AL.data):null;
 if(typeof vantarSatAntal==='function')vantarSatAntal(n!==null?{antal:n,komplett:true,antalKant:true}:{antal:null,antalKant:false,komplett:false});
 if(typeof satBeslutAntal==='function')satBeslutAntal();
}
// En vy som just läst sitt underlag (Hem, Beslutskön) visar menyns antal direkt och läser sedan källan på nytt, så att
// antalet följer källan också när vyn byts. Anropas bara av den aktuella vyns läsning.
function alUppdatera(){if(typeof satBeslutAntal==='function')satBeslutAntal();return lasAgarlage({tvinga:true}).catch(()=>null);}
