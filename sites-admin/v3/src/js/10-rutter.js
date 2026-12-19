// ---------- v3: rutter och meny i tre nivåer ----------
// Global gäller båda. Projekt (grön) är cellerna. Zeus · systemet (blålila) är kontrollplanet.
// Ingen projektvy visar Zeus inställningar och ingen Zeus-vy visar projektdata.
const NIVAER={global:'Global',projekt:'Projekt',zeus:'Zeus · systemet'};
const RUTTER=[
 // Fas 2+3 (Tobias 2026-12-07, "starta fas 2+3"): en startsida i tre delar (Beslut, Projekt, Hälsa) och en meny med
 // fyra val (Idag, Projekt, Ekonomi, Teknik). Inga rutter tas bort; det som inte står i menyn nås under Teknik eller
 // via sin adress (IDAG_NAS i 66-idag.js listar var varje rutt nås, och test-v3-fas23.cjs prövar listan).
 {id:'idag',niva:'global',etikett:'Idag',beskrivning:'Det som väntar på ditt beslut, projekten och Zeus hälsa på en sida.'},
 {id:'teknik',niva:'global',etikett:'Teknik',beskrivning:'Vakter, bygge och moln, granskning och PR, och vägen till alla tekniska vyer.'},
 {id:'hem',niva:'global',etikett:'Hem',beskrivning:'Beställ, se vad som väntar och hur det går för projekten.'},
 {id:'karta',niva:'global',etikett:'Zeus just nu',beskrivning:'Hur Zeus är byggt, vad som väntar på dig, vad som pågår och vad som kommer härnäst.'},
 {id:'agenter',niva:'global',etikett:'Agenter',beskrivning:'AI-modellerna: vem som arbetar nu, när de senast var aktiva och vad de gjort och kostat i dag.'},
 {id:'cockpit',niva:'global',etikett:'Zeus',beskrivning:'Arbetet, besluten och projekten på ett ställe.'},
 {id:'beslut',niva:'global',etikett:'Beslutskö',beskrivning:'Alla beslut som väntar på dig, från projekten och från Zeus.'},
 {id:'vantar',niva:'global',etikett:'Väntar på dig',beskrivning:'Allt som väntar på ditt beslut eller svar: vad, sedan när, vad du gör och var.'},
 {id:'ekonomi',niva:'global',etikett:'Ekonomi',beskrivning:'Kostnad, budget och netto, uppdelat på projekt och Zeus.'},
 {id:'arkiv',niva:'global',etikett:'Arkiv',beskrivning:'Avslagna idéer, stoppade projekt och avbrutet arbete.'},
 {id:'fraga',niva:'global',etikett:'Fråga Zeus',beskrivning:'Fråga med text eller röst.'},
 {id:'roadmap-byggare',niva:'global',etikett:'Roadmap och byggare',beskrivning:'Öppna ändringar, senaste kodhändelser och ansvar i projekten.'},
 {id:'bygge-moln',niva:'global',etikett:'Bygge och moln',beskrivning:'Byggordrar, molnkörningar, rökprov och tak.'},
 {id:'granskning-pr',niva:'global',etikett:'Granskning och PR',beskrivning:'Byggare, granskning, CI och merge.'},
 {id:'vakter',niva:'global',etikett:'Vakter',beskrivning:'Hälsa, stoppvakt, merge- och DDL-vakt och nattpass.'},
 {id:'portfolj',niva:'projekt',etikett:'Portfölj',beskrivning:'Alla projekt, deras steg, budget och netto.'},
 {id:'alla-projekt',niva:'projekt',etikett:'Alla projekt',beskrivning:'Översikt över aktiva projekt med steg och beslut.'},
 {id:'company-map',niva:'projekt',etikett:'Company map',beskrivning:'Vad Zeus roller gör nu och varför, per projekt, ordagrant ur roll-loggen.'},
 {id:'projektsida',niva:'projekt',etikett:'Projektsida',beskrivning:'Kedjan, besluten och läget för ett projekt.'},
 {id:'ideer',niva:'projekt',etikett:'Idéer',beskrivning:'Idétratten från underlag till godkänd version.'},
 {id:'kunder',niva:'projekt',etikett:'Kunder',beskrivning:'Utskick, målgrupper och svar.'},
 {id:'byggkarta',niva:'projekt',etikett:'Byggkarta',beskrivning:'Vad som byggs i varje projekt.'},
 {id:'projekt/arbetsrum',niva:'projekt',etikett:'Arbetsrum',cell:true,beskrivning:'Samtal, agentens arbete och resultat för projektet.'},
 {id:'projekt/styrning',niva:'projekt',etikett:'Styrning',cell:true,beskrivning:'Plan, steg, mål, budget och mandat för projektet.'},
 {id:'projekt/roadmap',niva:'projekt',etikett:'Roadmap och audit',cell:true,beskrivning:'Vad som är byggt och planerat i projektet, och om det fungerar.'},
 {id:'projekt/agent',niva:'projekt',etikett:'Agent',cell:true,beskrivning:'Modell, instruktioner och verktyg för projektets agent.'},
 {id:'projekt/underhuven',niva:'projekt',etikett:'Under huven',cell:true,beskrivning:'Filer, versioner, nycklar och rapporter för projektet.'},
 {id:'projekt/teknik',niva:'projekt',etikett:'Teknik',cell:true,beskrivning:'Projektets tekniska vyer: Arbetsrum, Styrning, Roadmap och audit, Agent, Under huven och Drift.'},
 {id:'projekt/drift',niva:'projekt',etikett:'Drift',cell:true,beskrivning:'Publicering, intäkt, besök och utskick för projektet.'},
 {id:'projekt/forslag',niva:'projekt',etikett:'Produktförslag',cell:true,beskrivning:'Zeus förslag på hur produkten ser ut och fungerar, Zeus frågor och dina beslut före byggplanen (431).'},
 {id:'zeus',niva:'zeus',etikett:'Läge och drift',beskrivning:'Körstatus, nödstopp, felkö, köragenter och scheman. Bara Zeus egen hälsa.'},
 {id:'zeus/vaxeln',niva:'zeus',etikett:'Växeln och leverantörer',beskrivning:'Nycklar, modellval, routning och priser.'},
 {id:'zeus/utveckling',niva:'zeus',etikett:'Utveckling av Zeus',beskrivning:'Bygglogg, förslag, rådet och Zeus egna uppdrag.'},
 {id:'zeus/kodhandelser',niva:'zeus',etikett:'Händelser i koden',beskrivning:'Öppnade, stängda, mergade och pushade PR:er och grenar, vem som gjorde det, larm när en part rör en annan parts arbete och en dygnssummering.'},
 {id:'zeus/roadmap',niva:'zeus',etikett:'Roadmap och audit',beskrivning:'Vad som är byggt, pågår och planeras i Zeus, och om det fungerar. Varje rad visar sitt bevis.'},
 {id:'zeus/installningar',niva:'zeus',etikett:'Inställningar',beskrivning:'Hela inställningsregistret och ändringsloggen.'},
 {id:'zeus/sa-funkar',niva:'zeus',etikett:'Så funkar Zeus',beskrivning:'Hur Zeus går från idé till försäljning.'}
];
const RUTT=Object.fromEntries(RUTTER.map(r=>[r.id,r]));
const UUID='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const CELL_HASH=new RegExp('^projekt/('+UUID+')(?:/(arbetsrum|styrning|roadmap|agent|underhuven|drift|teknik|forslag))?$');
const FORSLAG_HASH=new RegExp('^projekt/('+UUID+')/forslag/('+UUID+')$');
const PROJEKTSIDA_HASH=new RegExp('^projektsida/('+UUID+')(?:/(team|beslut)/([a-z0-9-]+))?$','i');
// #ideer/<ide_id> öppnar Idéer med just den idén vald (länken Öppna idén i beslutskorten, 41-beslut.js). Det som står
// efter snedstrecket lämnas oprövat i ide; ideOppnaLank (50c) prövar det mot UUID-mönstret och säger till om det inte
// är en idé i listan, i stället för att adressen tyst hamnar på Hem.
const IDE_HASH=/^ideer\/(.*)$/;
// Hash -> {rutt, projekt, ide}. Tom adress öppnar Zeus startsida; äldre djupadresser bevaras.
function tolkaHash(hash){
 const id=String(hash||'').replace(/^#/,'');
 if(!id)return {rutt:RUTT.idag,projekt:null};
 if(id==='alla-projekt')return {rutt:RUTT['alla-projekt'],projekt:null};
 const ps=PROJEKTSIDA_HASH.exec(id);
 if(ps){
  const projekt=ps[1].toLowerCase(),typ=ps[2]?.toLowerCase(),val=ps[3]?.toLowerCase();
  if(!typ)return {rutt:RUTT.projektsida,projekt};
  if((typ==='beslut'&&new RegExp('^'+UUID+'$').test(val))||
     (typ==='team'&&typeof AGAR_ROLLNAMN!=='undefined'&&Object.hasOwn(AGAR_ROLLNAMN,val)))
   return {rutt:RUTT.projektsida,projekt,detalj:{typ,id:val}};
  return {rutt:RUTT.projektsida,projekt};
 }
 // #agenter/<leverantör> öppnar en agents sida (66b-agenter.js). Bara ett enkelt leverantörsnamn tas emot.
 const agent=/^agenter\/([a-z0-9_]{1,40})$/.exec(id);
 if(agent)return {rutt:RUTT.agenter,projekt:null,detalj:{typ:'agent',id:agent[1]}};
 const ide=IDE_HASH.exec(id);
 if(ide)return {rutt:RUTT.ideer,projekt:null,ide:ide[1]};
 const forslag=FORSLAG_HASH.exec(id);
 if(forslag)return {rutt:RUTT['projekt/forslag'],projekt:forslag[1],detalj:{typ:'forslag',id:forslag[2]}};
 const cell=CELL_HASH.exec(id);
 if(cell)return {rutt:RUTT['projekt/'+(cell[2]||'arbetsrum')],projekt:cell[1]};
 if(Object.hasOwn(RUTT,id)&&!RUTT[id].cell)return {rutt:RUTT[id],projekt:null};
 return {rutt:RUTT.hem,projekt:null};
}
let valtProjekt=null;
function ruttHref(r,projekt){return '#'+(r.cell?(projekt?'projekt/'+projekt+'/'+r.id.split('/')[1]:'portfolj'):r.id==='projektsida'&&projekt?'projektsida/'+projekt:r.id);}
// Sex val i menyn: Idag, Zeus live, Agenter, Projekt, Ekonomi och Teknik (fas 2+3 hade fyra; Tobias 2026-12-18 hittade
// inte cirkeldiagrammet, så Zeus live (#cockpit) fick ett eget val; Agenter kom 2026-12-19, mockup v7). Alla gamla adresser finns kvar och hör till ett av dem;
// Zeus live behåller Teknikens undermeny men är det markerade valet.
const MENY_IDAG=['idag','vantar','beslut','hem','karta'];
// Teknik: Zeus egna vyer och de tre sammanslagna områdena. Ordningen är undermenyns.
const MENY_TEKNIK=['teknik','cockpit','zeus','vakter','bygge-moln','granskning-pr','roadmap-byggare','zeus/vaxeln','zeus/utveckling',
 'zeus/kodhandelser','zeus/roadmap','zeus/installningar','zeus/sa-funkar','arkiv','fraga'];
function menyOmrade(r){
 if(r.niva==='projekt')return 'portfolj';
 if(r.id==='ekonomi')return 'ekonomi';
 if(r.id==='agenter')return 'agenter';
 if(MENY_IDAG.includes(r.id))return 'idag';
 return 'teknik';
}
// Ett projekts flikar: Översikt (projektsidan) och Teknik (projektets tekniska vyer). Varje cellvy hör till Teknik.
function menyProjektFlikar(aktiv,pid){
 const tek=aktiv.cell&&aktiv.id!=='projekt/forslag';
 return '<a class="niva-projekt" href="#portfolj">← Alla projekt</a>'
  +'<a class="niva-projekt projekt-flik" href="#projektsida/'+esc(pid)+'"'+(aktiv.id==='projektsida'?' aria-current="page"':'')+'>Översikt</a>'
  +'<a class="niva-projekt projekt-flik" href="#projekt/'+esc(pid)+'/teknik"'+(tek?' aria-current="'+(aktiv.id==='projekt/teknik'?'page':'true')+'"':'')+'>Teknik</a>'
  // Under Teknik står den öppna tekniska vyn; alla projektets tekniska vyer listas på projektets Teknik-sida.
  // Produktförslaget (431) är en genväg från Översikt, inte en tredje flik (fas 2+3: flikarna Översikt och Teknik).
  +'<a class="niva-projekt projekt-genvag" href="#projekt/'+esc(pid)+'/forslag"'+(aktiv.id==='projekt/forslag'?' aria-current="page"':'')+'>Produktförslag</a>'
  +(tek&&aktiv.id!=='projekt/teknik'?'<span class="dampad projekt-flik-under" aria-current="page">'+esc(aktiv.etikett)+'</span>':'');
}
function ritaMeny(aktiv){
 const omrade=menyOmrade(aktiv);
 // Idag bär antalet beslut som väntar på dig (källan zeus_agarlage, 37-agarlage.js; 41c-vantar.js ritar det).
 const lank=(id,namn,ikon,farg)=>'<a class="niva-'+RUTT[id].niva+' meny-val '+farg+((aktiv.id==='cockpit'?id==='cockpit':omrade===id)?' aktiv-grupp':'')+'" href="#'+id+'"'+(aktiv.id===id?' aria-current="page"':'')+'><span class="meny-ikon" aria-hidden="true">'+ikon+'</span><span>'+namn+'</span>'+(id==='idag'&&typeof vantarAntalHtml==='function'?vantarAntalHtml():'')+'</a>';
 // Arbetsytan (steg 2, Tobias 2026-12-14): Zeus-nivån överst och projekten som träd under (69-meny-trad.js).
 $('meny').innerHTML='<p class="meny-rubrik arbetsyta">Zeus · hela portföljen</p><div class="meny-primar">'
  +lank('idag','Idag','⚑','orange')+lank('cockpit','Zeus live','◉','violett')+lank('agenter','Agenter','◎','bla')+lank('portfolj','Projekt','▦','gron')+lank('ekonomi','Ekonomi','↗','cyan')+lank('teknik','Teknik','⚙','violett')+'</div>'
  +'<p class="meny-rubrik meny-trad-rubrik">Projekt</p><div id="menyProjekt" class="meny-trad"></div>';
 if(typeof menyTradRita==='function')menyTradRita(aktiv);
 const sekundar=$('sekunderMeny');
 if(sekundar){
  let rader=[],html=null;
  // Ett projekt har två flikar, Översikt och Teknik. Utan valt projekt visas portföljens egna vyer.
  if(omrade==='portfolj'&&valtProjekt&&(aktiv.cell||aktiv.id==='projektsida'))html=menyProjektFlikar(aktiv,valtProjekt);
  else if(omrade==='portfolj')rader=RUTTER.filter(r=>r.niva==='projekt'&&!r.cell&&(r.id!=='projektsida'||valtProjekt));
  else if(omrade==='idag'&&aktiv.id!=='idag')rader=MENY_IDAG.map(id=>RUTT[id]);
  else if(omrade==='teknik'&&aktiv.id!=='teknik')rader=MENY_TEKNIK.map(id=>RUTT[id]);
  sekundar.innerHTML=html??rader.map(r=>'<a class="niva-'+r.niva+'" href="'+ruttHref(r,valtProjekt)+'"'+(r===aktiv?' aria-current="page"':'')+'>'+esc(r.etikett)+'</a>').join('');
  sekundar.hidden=html===null&&!rader.length;
 }
 const brod=$('brodsmulaVy');if(brod)brod.textContent=aktiv.cell?'Projekt / '+aktiv.etikett:aktiv.etikett;
}
// Paritetslistan visar på varje vy som inte är byggd än var funktionen finns i dag.
let PARITET=null;
async function laddaParitet(){
 if(PARITET)return PARITET;
 try{const r=await fetch('/v3/PARITET.json');PARITET=r.ok?(await r.json()).rader:[];}catch{PARITET=[];}
 return PARITET;
}
async function ritaVy(r){
 const rader=(await laddaParitet()).filter(p=>p.ny==='#'+r.id&&p.status!=='struken');
 const kvar=rader.filter(p=>p.status==='ej_byggd');
 $('vy').innerHTML='<section class="kort"><h2>Byggs i skiva '+esc(String(Math.min(...rader.map(p=>p.skiva).concat(9))))+'</h2>'
  +'<div class="flytt"><p>'+(kvar.length?'Tills vidare finns det här i nuvarande Kommandobryggan:':'Allt här är byggt.')+'</p><ul>'
  +kvar.map(p=>'<li>'+esc(p.funktion)+(p.idag&&!p.idag.includes('<')?' · <a href="/v2/'+esc(p.idag)+'">öppna i gamla sidan</a>':p.idag?'':' · nytt i v3')+'</li>').join('')
  +'</ul></div></section>';
}
async function visaRutt(hash,fokus=false){
 omritning?.slutaFolj?.();
 const {rutt,projekt,ide,detalj}=tolkaHash(hash);
 if(projekt)valtProjekt=projekt;
 ritaMeny(rutt);
 document.body?.setAttribute?.('data-vy',rutt.id);
 // #1091: kolumn synlig överallt; klasser sätts i prRailSatKlasser (ikonrad / utfälld / projekt).
 if(typeof prRailSatKlasser==='function')prRailSatKlasser();
 else{
  document.body?.classList?.add?.('pr-rail-visa');
  document.body?.classList?.toggle?.('pr-rail-skjut',rutt.niva==='projekt');
 }
 const n=$('vyNiva');n.textContent=rutt.id==='cockpit'||rutt.id==='idag'?'Kommandobryggan':NIVAER[rutt.niva];n.className='vy-niva '+rutt.niva;
 $('vyRubrik').textContent=rutt.etikett;$('vyBeskrivning').textContent=rutt.beskrivning;
 document.title=rutt.etikett+' · Kommandobryggan';
 // Sidbytet syns direkt: senast ritade innehåll för adressen, annars "Läser…". Klick fungerar i det
 // sparade innehållet eftersom alla knappar hanteras på document. En äldre, långsam vy som blir klar
 // efter ett nytt byte får inte skriva över den nya; då läggs den nya vyns senaste innehåll tillbaka.
 const nyckel=rutt.id+'|'+(projekt||'')+(detalj?'|'+detalj.typ+'|'+detalj.id:''),mitt=++vyNummer;
 // Projektpulsen (206) står överst i varje cellvy och är tom utanför cellerna.
 if(!rutt.cell)pulsYtaRita(null);
 const vy=$('vy');
 // Medan det nya innehållet ritas är vyn märkt som upptagen och en statusrad bredvid vyn (utanför #vy, som
 // måste innehålla exakt det sparade innehållet) säger det, så att hoppet till det nya innehållet inte kommer oväntat.
 vyUpptagen(true,VY_MINNE.has(nyckel));
 if(vy&&aktuellNyckel!==nyckel)vy.innerHTML=VY_MINNE.get(nyckel)||'<div class="tom" role="status">Läser…</div>';
 aktuellNyckel=nyckel;
 // Den första läsningen registreras som pågående omritning, så att en synlig flik eller intervallet inte
 // startar en andra läsning av samma vy medan den här pågår.
 const p=Promise.resolve(ritaAktuell(rutt,projekt,detalj));
 omritning={n:nyckel,mitt,p};
 if(typeof agarRealtimeSynka==='function')agarRealtimeSynka();
 try{await p;}finally{if(omritning&&omritning.p===p)omritning=null;if(mitt===vyNummer)vyUpptagen(false);if(VY_SLINGA)lasStampla(VY_SLINGA);}
 if(mitt===vyNummer){if($('vy'))VY_MINNE.set(nyckel,$('vy').innerHTML);if(rutt.cell)await pulsYtaRita(projekt||valtProjekt);}
 else if(VY_MINNE.has(aktuellNyckel)&&$('vy'))$('vy').innerHTML=VY_MINNE.get(aktuellNyckel);
 if(fokus&&mitt===vyNummer)$('innehall').focus?.();
 // Sist, så att fokus hamnar på idéns beslutspanel och inte på sidans innehåll.
 if(ide!==undefined&&mitt===vyNummer&&typeof ideOppnaLank==='function')await ideOppnaLank(ide);
}
const VY_MINNE=new Map();let vyNummer=0,aktuellNyckel=null;
// Laddningsindikatorn: aria-busy på #vy och en statusrad (#vyStatus) som läggs före #vy. Layouten har ingen
// sådan rad, så den skapas här första gången den behövs.
function vyUpptagen(pa,sparat){
 const vy=$('vy');if(!vy)return;
 if(pa)vy.setAttribute?.('aria-busy','true');else vy.removeAttribute?.('aria-busy');
 let rad=$('vyStatus');
 if(!rad&&pa&&document.createElement&&vy.parentNode){
  rad=document.createElement('p');rad.id='vyStatus';rad.className='dampad';rad.setAttribute('role','status');
  vy.parentNode.insertBefore(rad,vy);
 }
 if(!rad)return;
 rad.textContent=pa?(sparat?'Visar det senast sparade. Läser in det senaste…':'Läser in…'):'';
 rad.hidden=!pa;
}
// Omritningen ersätter hela vyns HTML. Det som bara finns i DOM, uppfällda kort (details[open]) och scrollposition,
// sparas före och sätts tillbaka efter. Valda flikar, filter och öppen modal ligger i vyernas egna variabler och
// ritas om med samma värden. Ett kort känns igen på id, annars på rubrikens text och ordning.
function vyDetaljer(){
 const vy=$('vy'),antal=new Map(),m=new Map();
 if(!vy?.querySelectorAll)return m;
 for(const d of vy.querySelectorAll('details')){
  const t=String(d.querySelector?.('summary')?.textContent||'').trim(),n=(antal.get(t)||0)+1;
  antal.set(t,n);m.set(d.id||t+'#'+n,d);
 }
 return m;
}
function vyTillstandTa(){
 // De gamla noderna behåller sina senaste open-värden även när omritningen tar bort dem.
 // En tidig kopia av booleska värden skulle förlora klick under nätväntan.
 return {oppna:vyDetaljer(),scrollY:typeof window.scrollY==='number'?window.scrollY:null};
}
function vyTillstandSatt(t){
 const nu=vyDetaljer();
 for(const [k,gammal] of t.oppna)if(nu.has(k)&&!!nu.get(k).open!==!!gammal.open)nu.get(k).open=!!gammal.open;
 if(t.scrollY!==null&&typeof window.scrollTo==='function'&&Math.abs((window.scrollY||0)-t.scrollY)>1)window.scrollTo(window.scrollX||0,t.scrollY);
}
function vyTillstandFolj(t,n,mitt){
 const vy=$('vy'),rot=vy?.firstChild;
 const scroll=()=>{
  // Layoutens scroll-klämning efter att den gamla roten bytts ut är inte användarens nya läge.
  if(rot&&rot.parentNode===vy&&mitt===vyNummer&&n===aktuellNyckel)t.scrollY=window.scrollY;
 };
 window.addEventListener?.('scroll',scroll,{passive:true});
 let aktiv=true;
 return ()=>{if(aktiv){aktiv=false;window.removeEventListener?.('scroll',scroll);}};
}
// Byggda vyer ritas av sin egen funktion; övriga visar paritetslistan. Den öppna vyn läses om
// var 30:e sekund när fliken syns, och när fliken blir synlig igen om läsningen då är äldre (09-lasrytm.js),
// så att kön och siffrorna inte blir gamla. Datans ålder visas i vyerna (36-sanning.js); äldre än 60 s är "Inaktuellt".
const BYGGDA={idag:()=>vyIdag(),teknik:()=>vyTeknik(),'projekt/teknik':(projekt)=>vyProjektTeknik(projekt||valtProjekt),hem:()=>vyHem(),karta:()=>vyKarta(),cockpit:()=>vyCockpit(),agenter:(projekt,detalj)=>vyAgenter(projekt,detalj),zeus:()=>vyZeusDrift(),'zeus/vaxeln':()=>vyZeusVaxeln(),'zeus/utveckling':()=>vyZeusUtveckling(),'zeus/kodhandelser':()=>vyKodhandelser(),'zeus/installningar':()=>vyZeusInstallningar(),'zeus/sa-funkar':()=>vySaFunkar(),beslut:()=>vyBeslut(),ekonomi:()=>vyEkonomi(),ideer:()=>vyIdeer(),'zeus/roadmap':()=>vyRoadmap('zeus',null),'projekt/roadmap':(projekt)=>vyRoadmap('projekt',projekt||valtProjekt),'projekt/styrning':(projekt)=>vyStyrning(projekt||valtProjekt),'projekt/arbetsrum':(projekt)=>vyArbetsrum(projekt||valtProjekt),portfolj:()=>vyPortfolj(),byggkarta:()=>vyByggkarta(),arkiv:()=>vyArkiv(),kunder:()=>vyKunder(),fraga:()=>vyFraga(),'projekt/drift':(projekt)=>vyProjektDrift(projekt||valtProjekt),'projekt/forslag':(projekt)=>vyProduktforslag(projekt||valtProjekt),'projekt/underhuven':(projekt)=>vyProjektUnderhuven(projekt||valtProjekt),'roadmap-byggare':()=>vyOmrade('roadmap-byggare'),'bygge-moln':()=>vyOmrade('bygge-moln'),'granskning-pr':()=>vyOmrade('granskning-pr'),vakter:()=>vyOmrade('vakter')};
let aktuellRutt=null,aktuellDetalj=null;
async function ritaAktuell(rutt,projekt,detalj=null){
 aktuellRutt=rutt;aktuellDetalj=detalj;
 if(BYGGDA[rutt.id])await BYGGDA[rutt.id](projekt,detalj);else await ritaVy(rutt);
}
// Omritning av den öppna vyn. Anropas av intervallet, när fliken blir synlig och av testet (tvingad omritning).
// Överlappande hämtningar: medan en omritning pågår startar ingen ny för samma vy; samma löfte lämnas
// tillbaka. Vyerna har dessutom egna sekvensnummer, så att ett sent svar aldrig ritar över ett nyare.
let omritning=null;
function omritaAktuell(){
 const n=aktuellNyckel,mitt=vyNummer,cell=aktuellRutt.cell;
 if(omritning&&omritning.n===n&&omritning.mitt===mitt)return omritning.p;
 const tillstand=vyTillstandTa(),slutaFolj=vyTillstandFolj(tillstand,n,mitt);
 let resultat;
 try{resultat=BYGGDA[aktuellRutt.id](valtProjekt,aktuellDetalj);}catch(e){slutaFolj();throw e;}
 const p=Promise.resolve(resultat).then(()=>{
  slutaFolj();
  if(mitt===vyNummer&&n===aktuellNyckel&&$('vy')){vyTillstandSatt(tillstand);VY_MINNE.set(n,$('vy').innerHTML);}
  if(cell&&mitt===vyNummer)pulsYtaRita(valtProjekt);
 }).finally(()=>{slutaFolj();if(omritning&&omritning.p===p)omritning=null;});
 omritning={n,mitt,p,slutaFolj};
 return p;
}
function omritaOmMojligt(){
 if(document.hidden||!aktuellRutt||!BYGGDA[aktuellRutt.id]||aktuellRutt.id==='fraga'||$('app').hidden)return;
 // Rita inte om medan ägaren skriver (kommentar i kön, nytt schema) eller har ett formulär uppfällt.
 if(['TEXTAREA','INPUT','SELECT'].includes(document.activeElement?.tagName))return;
 if($('vy').querySelector?.('details[open] form'))return;
 return omritaAktuell();
}
// Alla vyer, också Cockpit, läses om var 30:e sekund medan fliken syns; aldrig när den är dold, och glesare efter
// fel (09-lasrytm.js). Cockpit läste förut ~35 källor var fjärde sekund (databasens IO-budget tog slut 2026-11-25).
const VY_SLINGA=typeof lasSlinga==='function'?lasSlinga('vy',LASRYTM.VY_MS,()=>omritaOmMojligt()):null;
window.addEventListener('hashchange',()=>visaRutt(location.hash,true));

// Samma synliga och upplästa status i alla vyer; okänt skiljs från verifierat 0. Talet är källans (420,
// zeus_agarlage: beslut som väntar på dig), samma som Väntar på dig; vyerna räknar inte själva. Inte läst än: dolt,
// och källan läses. Kunde källan inte läsas: "?".
function satBeslutAntal(){
 const a=$('beslutAntal');if(!a)return;
 const last=typeof alLast==='function'?alLast():false;
 if(last===null){a.hidden=true;if(typeof lasAgarlage==='function')lasAgarlage().catch(()=>{});return;}
 if(typeof AL==='object'&&!AL.pagar&&Date.now()-AL.tid>=AL_CACHE_MS)lasAgarlage().catch(()=>{}); // gammalt: läs om i bakgrunden
 const n=last?alVantarAntal():null;
 const kant=Number.isInteger(n)&&n>=0;
 const etikett=kant?n+' beslut väntar'+(typeof alReservNot==='function'?alReservNot():''):'Beslutsantal okänt';
 a.hidden=kant&&n===0;
 a.textContent=kant?String(n):'?';
 a.setAttribute?.('aria-label',etikett);
 a.setAttribute?.('title',etikett);
}
