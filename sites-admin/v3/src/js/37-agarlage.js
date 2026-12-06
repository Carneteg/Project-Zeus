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
// Kan källan inte läsas (420 inte i drift, fel eller fel form) är varje tal okänt: "?" eller "okänt", aldrig 0.
const AL_V3={svar:@contract("rpc/zeus_agarlage.response.schema.json")};
const AL_CACHE_MS=30000,AL_TIDSGRANS_MS=20000;
const AL={data:null,fel:null,tid:0,pagar:null};
const AL_STATIONER={ide:'Idé',baslinje:'Baslinje',byggplan:'Byggplan',bygg:'Bygg',mal:'Mål'};
// Svaret prövas mot kontraktet och mot sig självt: antalet är antalet beslut i posterna som inte är osäkra.
function alGiltig(d){
 if(!d||!schemaCheck(AL_V3.svar,d))return false;
 const n=d.vantar.poster.filter(p=>p.klass==='beslut'&&!p.osaker).length;
 return n===d.vantar.antal;
}
// En läsning åt gången; inom AL_CACHE_MS återanvänds senaste svaret om inte tvinga anges. Ett fel gör källan okänd.
function lasAgarlage({tvinga=false}={}){
 if(AL.pagar)return AL.pagar;
 if(!tvinga&&AL.tid&&Date.now()-AL.tid<AL_CACHE_MS)return Promise.resolve(AL.data);
 let timer;
 const grans=new Promise(ok=>{if(typeof setTimeout==='function')timer=setTimeout(()=>ok({data:null,error:{message:'tidsgräns'}}),AL_TIDSGRANS_MS);});
 const p=Promise.race([Promise.resolve().then(()=>sb.rpc('zeus_agarlage')),grans]).then(
  ({data,error}={})=>{AL.tid=Date.now();if(error||!alGiltig(data)){AL.data=null;AL.fel=error?.message||'Källan zeus_agarlage följer inte kontraktet';}else{AL.data=data;AL.fel=null;}return AL.data;},
  e=>{AL.tid=Date.now();AL.data=null;AL.fel=e?.message||'Källan zeus_agarlage kunde inte läsas';return null;})
  .finally(()=>{if(typeof clearTimeout==='function')clearTimeout(timer);if(AL.pagar===p)AL.pagar=null;alSprid();});
 AL.pagar=p;
 return p;
}
// Läst: true när ett giltigt svar finns, false när läsningen misslyckades, null när inget lästs än.
const alLast=()=>AL.data?true:AL.fel?false:null;
function alTal(n){return Number.isFinite(n)?n:null;}
const alVantarAntal=(d=AL.data)=>d?alTal(d.vantar.antal):null;
// Felkön: totalt, eller för en arbetsyta (en arbetsyta som saknas i ett läst svar har 0 i felkön).
function alFelkoAntal(d=AL.data,arbetsyta){
 if(!d)return null;
 if(arbetsyta===undefined)return alTal(d.felko.antal);
 const n=d.felko.per_arbetsyta?.[arbetsyta];
 return n===undefined?0:alTal(Number(n));
}
// Talet som text: okänt blir "?" (menyns stil) eller det ord vyn anger.
function alText(n,okand='?'){return n===null||n===undefined||!Number.isFinite(Number(n))?okand:String(n);}
// Pulsskyddet, samma gräns som källan och som molnTid i 44-zeus-drift.js: en tid före 1970-01-02 är okänd.
function alTid(t){const d=t?new Date(t):null;return d&&Number.isFinite(d.getTime())&&d.getTime()>86400000?d:null;}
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
 if(typeof vantarSatAntal==='function')vantarSatAntal(AL.data?{antal:AL.data.vantar.antal,komplett:true,antalKant:true}:{antal:null,antalKant:false,komplett:false});
 if(typeof satBeslutAntal==='function')satBeslutAntal();
}
// En vy som just läst sitt underlag (Hem, Beslutskön) visar menyns antal direkt och läser sedan källan på nytt, så att
// antalet följer källan också när vyn byts. Anropas bara av den aktuella vyns läsning.
function alUppdatera(){if(typeof satBeslutAntal==='function')satBeslutAntal();return lasAgarlage({tvinga:true}).catch(()=>null);}
