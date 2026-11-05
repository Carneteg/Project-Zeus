// ---------- v3: rutter och meny i tre nivåer ----------
// Global gäller båda. Projekt (grön) är cellerna. Zeus · systemet (blålila) är kontrollplanet.
// Ingen projektvy visar Zeus inställningar och ingen Zeus-vy visar projektdata.
const NIVAER={global:'Global',projekt:'Projekt',zeus:'Zeus · systemet'};
const RUTTER=[
 {id:'hem',niva:'global',etikett:'Hem',beskrivning:'Beställ, se vad som väntar och hur det går för projekten.'},
 {id:'karta',niva:'global',etikett:'Zeus just nu',beskrivning:'Hur Zeus är byggt, vad som väntar på dig, vad som pågår och vad som kommer härnäst.'},
 {id:'cockpit',niva:'global',etikett:'Cockpit',beskrivning:'Agenterna och projekten live på en karta: verklig aktivitet, flöden och status — inget simulerat.'},
 {id:'beslut',niva:'global',etikett:'Beslutskö',beskrivning:'Alla beslut som väntar på dig, från projekten och från Zeus.'},
 {id:'ekonomi',niva:'global',etikett:'Ekonomi',beskrivning:'Kostnad, budget och netto, uppdelat på projekt och Zeus.'},
 {id:'arkiv',niva:'global',etikett:'Arkiv',beskrivning:'Avslagna idéer, stoppade projekt och avbrutet arbete.'},
 {id:'fraga',niva:'global',etikett:'Fråga Zeus',beskrivning:'Fråga med text eller röst.'},
 {id:'portfolj',niva:'projekt',etikett:'Portfölj',beskrivning:'Alla projekt, deras steg, budget och netto.'},
 {id:'ideer',niva:'projekt',etikett:'Idéer',beskrivning:'Idétratten från underlag till godkänd version.'},
 {id:'kunder',niva:'projekt',etikett:'Kunder',beskrivning:'Utskick, målgrupper och svar.'},
 {id:'byggkarta',niva:'projekt',etikett:'Byggkarta',beskrivning:'Vad som byggs i varje projekt.'},
 {id:'projekt/arbetsrum',niva:'projekt',etikett:'Arbetsrum',cell:true,beskrivning:'Samtal, agentens arbete och resultat för projektet.'},
 {id:'projekt/styrning',niva:'projekt',etikett:'Styrning',cell:true,beskrivning:'Plan, steg, mål, budget och mandat för projektet.'},
 {id:'projekt/roadmap',niva:'projekt',etikett:'Roadmap och audit',cell:true,beskrivning:'Vad som är byggt och planerat i projektet, och om det fungerar.'},
 {id:'projekt/agent',niva:'projekt',etikett:'Agent',cell:true,beskrivning:'Modell, instruktioner och verktyg för projektets agent.'},
 {id:'projekt/underhuven',niva:'projekt',etikett:'Under huven',cell:true,beskrivning:'Filer, versioner, nycklar och rapporter för projektet.'},
 {id:'projekt/drift',niva:'projekt',etikett:'Drift',cell:true,beskrivning:'Publicering, intäkt, besök och utskick för projektet.'},
 {id:'zeus',niva:'zeus',etikett:'Läge och drift',beskrivning:'Körstatus, nödstopp, felkö, köragenter och scheman. Bara Zeus egen hälsa.'},
 {id:'zeus/vaxeln',niva:'zeus',etikett:'Växeln och leverantörer',beskrivning:'Modellval, routning, priser och modellbudget.'},
 {id:'zeus/api',niva:'zeus',etikett:'API-inställningar',beskrivning:'API-nycklar, anslutningsstatus och senaste kontroll för Zeus.'},
 {id:'zeus/utveckling',niva:'zeus',etikett:'Utveckling av Zeus',beskrivning:'Bygglogg, förslag, rådet och Zeus egna uppdrag.'},
 {id:'zeus/roadmap',niva:'zeus',etikett:'Roadmap och audit',beskrivning:'Vad som är byggt, pågår och planeras i Zeus, och om det fungerar. Varje rad visar sitt bevis.'},
 {id:'zeus/installningar',niva:'zeus',etikett:'Inställningar',beskrivning:'Hela inställningsregistret och ändringsloggen.'},
 {id:'zeus/sa-funkar',niva:'zeus',etikett:'Så funkar Zeus',beskrivning:'Hur Zeus går från idé till försäljning.'}
];
const RUTT=Object.fromEntries(RUTTER.map(r=>[r.id,r]));
const UUID='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const CELL_HASH=new RegExp('^projekt/('+UUID+')(?:/(arbetsrum|styrning|roadmap|agent|underhuven|drift))?$');
// Hash -> {rutt, projekt}. Okända adresser leder till Hem.
function tolkaHash(hash){
 const id=String(hash||'').replace(/^#/,'');
 const cell=CELL_HASH.exec(id);
 if(cell)return {rutt:RUTT['projekt/'+(cell[2]||'arbetsrum')],projekt:cell[1]};
 if(Object.hasOwn(RUTT,id)&&!RUTT[id].cell)return {rutt:RUTT[id],projekt:null};
 return {rutt:RUTT.hem,projekt:null};
}
let valtProjekt=null;
function ruttHref(r,projekt){return '#'+(r.cell?(projekt?'projekt/'+projekt+'/'+r.id.split('/')[1]:'portfolj'):r.id);}
function ritaMeny(aktiv){
 const delar=[];
 for(const niva of Object.keys(NIVAER)){
  if(niva!=='global')delar.push('<p class="meny-rubrik '+niva+'">'+esc(NIVAER[niva])+'</p>');
  for(const r of RUTTER.filter(x=>x.niva===niva)){
   if(r.cell&&!valtProjekt)continue;
   const på=r===aktiv;
   delar.push('<a class="niva-'+niva+(r.cell?' cell':'')+'" href="'+ruttHref(r,valtProjekt)+'"'+(på?' aria-current="page"':'')+'>'+esc(r.etikett)+(r.id==='beslut'?'<span class="antal num" id="beslutAntal" hidden></span>':'')+'</a>');
  }
 }
 $('meny').innerHTML=delar.join('');
}
// Paritetslistan visar på varje vy som inte är byggd än var funktionen finns i dag.
let PARITET=null;
async function laddaParitet(){
 if(PARITET)return PARITET;
 try{const r=await fetch('/v3/PARITET.json');PARITET=r.ok?(await r.json()).rader:[];}catch{PARITET=[];}
 return PARITET;
}
async function ritaVy(r){
 const aktuell=vyLasning(r.id);
 const rader=(await laddaParitet()).filter(p=>p.ny==='#'+r.id&&p.status!=='struken');
 if(!aktuell())return;
 const kvar=rader.filter(p=>p.status==='ej_byggd');
 $('vy').innerHTML='<section class="kort"><h2>Byggs i skiva '+esc(String(Math.min(...rader.map(p=>p.skiva).concat(9))))+'</h2>'
  +'<div class="flytt"><p>'+(kvar.length?'Tills vidare finns det här i nuvarande Kommandobryggan:':'Allt här är byggt.')+'</p><ul>'
  +kvar.map(p=>'<li>'+esc(p.funktion)+(p.idag&&!p.idag.includes('<')?' · <a href="/v2/'+esc(p.idag)+'">öppna i gamla sidan</a>':p.idag?'':' · nytt i v3')+'</li>').join('')
  +'</ul></div></section>';
}
async function visaRutt(hash,fokus=false){
 const {rutt,projekt}=tolkaHash(hash);
 if(projekt)valtProjekt=projekt;
 ritaMeny(rutt);
 const n=$('vyNiva');n.textContent=NIVAER[rutt.niva];n.className='vy-niva '+rutt.niva;
 $('vyRubrik').textContent=rutt.etikett;$('vyBeskrivning').textContent=rutt.beskrivning;
 document.title=rutt.etikett+' · Kommandobryggan';
 // Visa senaste innehåll direkt. Läsningar från tidigare navigationer får inte skriva i vyn.
 const nyckel=rutt.id+'|'+(projekt||''),mitt=++vyNummer;
 // Projektpulsen (206) står överst i varje cellvy och är tom utanför cellerna.
 if(!rutt.cell)pulsYtaRita(null);
 const vy=$('vy');if(vy&&aktuellNyckel!==nyckel)vy.innerHTML=VY_MINNE.get(nyckel)||'<div class="tom" role="status">Läser…</div>';
 aktuellNyckel=nyckel;
 if(fokus)$('innehall').focus?.();
 try{await ritaAktuell(rutt,projekt);}catch(e){if(mitt===vyNummer&&vy)vy.innerHTML=felRuta(e);}
 if(mitt===vyNummer){
  if($('vy'))VY_MINNE.set(nyckel,$('vy').innerHTML);
  if(rutt.cell)await pulsYtaRita(projekt||valtProjekt);
 }
}
const VY_MINNE=new Map();let vyNummer=0,aktuellNyckel=null;
// Byggda vyer ritas av sin egen funktion; övriga visar paritetslistan. Den öppna vyn läses om
// var 20:e sekund när fliken syns, så att kön och siffrorna inte blir gamla.
const BYGGDA={hem:()=>vyHem(),karta:()=>vyKarta(),cockpit:()=>vyCockpit(),zeus:()=>vyZeusDrift(),'zeus/vaxeln':()=>vyZeusVaxeln(),'zeus/api':()=>vyZeusApi(),'zeus/utveckling':()=>vyZeusUtveckling(),'zeus/installningar':()=>vyZeusInstallningar(),'zeus/sa-funkar':()=>vySaFunkar(),beslut:()=>vyBeslut(),ekonomi:()=>vyEkonomi(),ideer:()=>vyIdeer(),'zeus/roadmap':()=>vyRoadmap('zeus',null),'projekt/roadmap':(projekt)=>vyRoadmap('projekt',projekt||valtProjekt),'projekt/styrning':(projekt)=>vyStyrning(projekt||valtProjekt),'projekt/arbetsrum':(projekt)=>vyArbetsrum(projekt||valtProjekt),portfolj:()=>vyPortfolj(),byggkarta:()=>vyByggkarta(),arkiv:()=>vyArkiv(),kunder:()=>vyKunder(),fraga:()=>vyFraga(),'projekt/drift':(projekt)=>vyProjektDrift(projekt||valtProjekt),'projekt/underhuven':(projekt)=>vyProjektUnderhuven(projekt||valtProjekt)};
let aktuellRutt=null;
function vyLasning(id,projekt){
 const nummer=vyNummer;
 return ()=>nummer===vyNummer&&(!aktuellRutt||aktuellRutt.id===id&&(!projekt||projekt===valtProjekt));
}
async function ritaAktuell(rutt,projekt){aktuellRutt=rutt;if(BYGGDA[rutt.id])await BYGGDA[rutt.id](projekt);else await ritaVy(rutt);}
setInterval(()=>{
 if(document.hidden||!aktuellRutt||!BYGGDA[aktuellRutt.id]||aktuellRutt.id==='fraga'||$('app').hidden)return;
 // Rita inte om medan ägaren skriver (kommentar i kön, nytt schema) eller har ett formulär uppfällt.
 if(['TEXTAREA','INPUT','SELECT'].includes(document.activeElement?.tagName))return;
 if($('vy').querySelector?.('details[open] form'))return;
 const n=aktuellNyckel,mitt=vyNummer;
 const cell=aktuellRutt.cell;
 Promise.resolve(BYGGDA[aktuellRutt.id](valtProjekt)).then(()=>{
  if(mitt!==vyNummer)return;
  if(n===aktuellNyckel&&$('vy'))VY_MINNE.set(n,$('vy').innerHTML);
  if(cell)return pulsYtaRita(valtProjekt);
 }).catch(e=>{if(mitt===vyNummer)$('vy').innerHTML=felRuta(e);});
},20000);
window.addEventListener('hashchange',()=>visaRutt(location.hash,true));
document.addEventListener('click',e=>{
 if(!e.target?.closest?.('a.hoppa'))return;
 e.preventDefault();
 $('innehall')?.focus?.();
});
