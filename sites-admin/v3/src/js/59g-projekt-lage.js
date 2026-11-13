// ---------- v3: projektens läge (308, projektresan etapp 1) ----------
// En källa för station, läge, vem som agerar, nästa steg och det som väntar på ägaren: zeus_projektens_lage().
// Arbetsrum, Portfölj, Cockpit och Zeus just nu läser samma rad, så att vyerna inte säger emot varandra
// (board_projects.phase, next_action och waiting_on_owner är inte längre källan för de raderna). Fasgrinden
// (53-fasgrind.js) följer fortfarande board_projects.phase för sina steg.
// Svaret prövas mot kontraktet. Kan det inte läsas (308 är inte i drift, ett fel eller fel form) är läget
// okänt: aldrig noll och aldrig "inget väntar på dig".
const LAGE_V3={svar:@contract("rpc/zeus_projektens_lage.response.schema.json")};
const LAGE_OKAND='Läget är okänt (308 är inte i drift eller kunde inte läsas)';
const LAGE_STATIONER={ide:'Idé',baslinje:'Baslinje',byggplan:'Byggplan',bygg:'Bygg',mal:'Mål'};
const LAGE_STATIONSORDNING=Object.keys(LAGE_STATIONER);
// lage -> [etikett, chipklass]
const LAGE_LAGEN={pausad:['Pausad',''],vantar_dig:['Väntar på dig','hog'],blockerad:['Blockerad','fel'],zeus_arbetar:['Zeus arbetar','projekt'],klar:['Klar','projekt']};
const LAGE_VEM={tobias:'Du',zeus:'Zeus',ingen:'Ingen'};
let lageData=null;
async function lasProjektLage(){
 try{
  const {data,error}=await sb.rpc('zeus_projektens_lage');
  if(error||!schemaCheck(LAGE_V3.svar,data)){lageData=null;return null;}
  lageData=new Map(data.map(r=>[r.project_id,r]));return lageData;
 }catch{lageData=null;return null;}
}
// undefined: läget är okänt (inte läst). null: läget är läst men projektet saknas i det. Annars raden.
function lageRad(pid,karta=lageData){if(!karta)return undefined;return karta.get(pid)||null;}
const lageKant=r=>!!r&&typeof r==='object';
function lageStationText(r){
 const i=LAGE_STATIONSORDNING.indexOf(r.station);
 return 'Station '+(i+1)+' av '+LAGE_STATIONSORDNING.length+' · '+LAGE_STATIONER[r.station];
}
const lageLageText=r=>LAGE_LAGEN[r.lage][0];
// Antalet som väntar på ägaren: ett tal när läget är läst, annars null (okänt, aldrig 0).
function lageAntalVantar(r){return lageKant(r)?r.antal_vantar:null;}
// Vart en post som väntar på ägaren leder: ägarens ärenden visas i Cockpitens åtgärdslista, resten i beslutskön.
function lageVantarHref(v){return v&&v.kalla==='arende'?'#cockpit':'#beslut';}
function lageVantarText(v){return String(v?.rubrik||'Namnlös fråga');}
// Motsägelserna mellan board_projects och läget: en röd rad per post, som fel att rätta.
function lageMotsagelserHtml(r){
 if(!lageKant(r)||!r.motsagelser.length)return '';
 return r.motsagelser.map(m=>'<p class="styr-fel lage-motsagelse" role="alert">Motsägelse i data: '+esc(m)+'</p>').join('');
}
// Okänt läge eller ett projekt som saknas i läget, i klartext.
function lageOkandText(r){return r===null?'Projektet saknas i läget (308).':LAGE_OKAND;}
