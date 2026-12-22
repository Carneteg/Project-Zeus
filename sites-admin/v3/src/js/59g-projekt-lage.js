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
async function lasProjektLageKalla(signal){
 try{
  const fraga=sb.rpc('zeus_projektens_lage');
  const {data,error}=await (signal&&typeof fraga.abortSignal==='function'?fraga.abortSignal(signal):fraga);
  if(signal?.aborted||error||!schemaCheck(LAGE_V3.svar,data))return null;
  // Kontraktet prövar typerna, inte sambandet: i 308/313 är antal_vantar alltid längden av vantar_pa_dig.
  // En rad som säger emot sig själv gör hela läsningen okänd (Codex på #815).
  if(data.some(r=>r.antal_vantar!==r.vantar_pa_dig.length))return null;
  // Qodo på #815: ett projekt har ett läge. Två rader med samma project_id gör hela läsningen okänd.
  if(new Set(data.map(r=>r.project_id)).size!==data.length)return null;
  return new Map(data.map(r=>[r.project_id,r]));
 }catch{return null;}
}
async function lasProjektLage(){
 lageData=await lasProjektLageKalla();
 return lageData;
}
// undefined: läget är okänt (inte läst). null: läget är läst men projektet saknas i det. Annars raden.
function lageRad(pid,karta=lageData){if(!karta)return undefined;return karta.get(pid)||null;}
// schemaCheck garanterar redan formen (enum för lage, arrayerna krävs); kontrollen här är ett billigt försvar
// (Gemini på #815): en rad med okänt läge eller utan listorna räknas som okänd, aldrig som "inget väntar".
const lageKant=r=>!!r&&typeof r==='object'&&!!LAGE_LAGEN[r.lage]&&Array.isArray(r.vantar_pa_dig)&&Array.isArray(r.motsagelser);
function lageStationText(r){
 const i=LAGE_STATIONSORDNING.indexOf(r?.station);
 return i<0?'Station okänd':'Station '+(i+1)+' av '+LAGE_STATIONSORDNING.length+' · '+LAGE_STATIONER[r.station];
}
const lageLageText=r=>(LAGE_LAGEN[r?.lage]||['Okänt'])[0];
const lageChip=r=>(LAGE_LAGEN[r?.lage]||['',''])[1];
// Det som väntar på ägaren, att visa: posterna ur läget, eller nästa steg när läget är vantar_dig utan poster
// (308: "Sätt ett mätbart mål", 313: baslinjens "Svara Proceed eller Adjust"), eller en ägarspärr (blockerad hos
// tobias). Ett ägarbehov säger aldrig "inget väntar".
// null när läget är okänt.
// Ägarbehovet, en regel för alla vyer (Qodo på #815): något väntar på ägaren, eller en spärr som bara ägaren kan
// häva (blockerad hos tobias: nödstopp, molnbyggen, byggbudget, Zeus planerar inte själv). Aldrig vilande "väntar".
// true eller false när läget är läst, annars null (okänt).
function lageBehoverDig(r){return lageKant(r)?r.lage==='vantar_dig'||(r.lage==='blockerad'&&r.vem==='tobias'):null;}
// Codex på #815: regeln går först. Ett pausat projekt behåller sina rader i 308 (lage pausad, vem ingen), men
// Cockpitens nod säger PAUSAD och inget behov; då väntar inget på dig (0), och raderna är information (lageVilande).
function lageDig(r){
 if(!lageKant(r))return null;
 if(!lageBehoverDig(r))return [];
 if(r.vantar_pa_dig.length)return r.vantar_pa_dig;
 return [{kalla:'nasta_steg',id:null,rubrik:r.nasta_steg,skapad_at:r.sedan}];
}
// Poster som står kvar i ett projekt som inte behöver dig nu (pausat): information, aldrig "Väntar på dig".
function lageVilande(r){return lageKant(r)&&!lageBehoverDig(r)?r.vantar_pa_dig:[];}
function lageVilandeText(r){const v=lageVilande(r);return v.length?'Står kvar till efter pausen ('+v.length+'): '+v.map(lageVantarText).join('; ')+'.':'';}
// Antalet som väntar på ägaren: ett tal när läget är läst, annars null (okänt, aldrig 0). vantar_dig ger minst 1.
function lageAntalVantar(r){const d=lageDig(r);return d?d.length:null;}
// Vart en post som väntar på ägaren leder: ägarens ärenden visas i Cockpitens åtgärdslista, nästa steg i projektets
// Arbetsrum, resten i beslutskön.
// En stoppad del (308/313: "Ta ställning till den stoppade del N: …") hanteras i Styrning, där byggordrarna står med
// utfall och planen kan spärras. Övriga nästa steg leder till projektets Arbetsrum.
const lageStoppadDel=v=>!!v&&v.kalla==='nasta_steg'&&/^Ta ställning till den stoppade del \d+/.test(String(v.rubrik||''));
// 496: en obesvarad fråga om produktförslaget besvaras på projektets sida Produktförslag, inte i Beslutskön.
function lageVantarHref(v,pid){return v&&v.kalla==='fraga'&&pid?'#projekt/'+pid+'/forslag':v&&v.kalla==='arende'?'#cockpit':v&&v.kalla==='nasta_steg'?(pid?'#projekt/'+pid+(lageStoppadDel(v)?'/styrning':'/arbetsrum'):'#portfolj'):'#beslut';}
function lageVantarText(v){return String(v?.rubrik||'Namnlös fråga');}
// Motsägelserna mellan board_projects och läget: en röd rad per post, som fel att rätta.
// Flaggan waiting_on_owner är inte längre källan: när kön har en sak som väntar är det kön som gäller, och att den gamla
// flaggan säger annat är inget fel för ägaren att se. Övriga motsägelser visas som förut.
const lageMotsagelser=l=>(Array.isArray(l)?l:[]).filter(m=>!/^Projektet är markerat som att inget väntar på dig, men \d+ sak/.test(String(m)));
function lageMotsagelserHtml(r){
 if(!lageKant(r))return '';
 return lageMotsagelser(r.motsagelser).map(m=>'<p class="styr-fel lage-motsagelse" role="alert">Motsägelse i data: '+esc(m)+'</p>').join('');
}
// 308 följer inte avvecklade projekt (status dödad): de saknas i läget med avsikt och visas som avvecklade.
const LAGE_AVVECKLAT='Avvecklat: projektens läge (308) följer inte avvecklade projekt.';
// Posttyp för det som väntar: beslut (beslutskön), ärende (Cockpitens åtgärdslista) eller nästa steg (Arbetsrum).
function lageVantarTyp(v){return v?.kalla==='arende'?'arende':v?.kalla==='nasta_steg'?'nasta':'beslut';}
// Läget är fullständigt för projekten: varje id har en rad. Annars är det som väntar okänt, aldrig "inget väntar".
function lageFullstandigt(karta,ids){return !!karta&&ids.every(id=>karta.has(id));}
// Okänt läge eller ett projekt som saknas i läget, i klartext.
function lageOkandText(r){return r===null?'Projektet saknas i läget (308).':LAGE_OKAND;}
