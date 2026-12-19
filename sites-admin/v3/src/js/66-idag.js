// ---------- v3: Idag, Teknik och projektets Teknik (fas 2+3) ----------
// Tobias 2026-12-07 ("starta fas 2+3", uppdraget "Förenkla och laga ägarvyn"): "Stäng sajten i nuvarande form och
// ersätt den med en enda sida i tre delar: Beslut … Projekt … Hälsa". Sidomenyn har fyra val (Idag, Projekt, Ekonomi,
// Teknik), ett projekt har flikarna Översikt och Teknik, och Vakter, Bygge och moln och Granskning och PR är ihopslagna
// under Teknik. "Ta inte bort någon funktion eller data, bara synligheten": varje tidigare vy finns kvar på sin adress
// och nås från menyn, Idag, Teknik eller projektets Teknik (IDAG_NAS nedan, prövad i test-v3-fas23.cjs).
// Alla tal på Idag kommer ur källan zeus_agarlage (37-agarlage.js, migration 420). Okänt är "okänt", aldrig 0.

// Var varje rutt nås efter fas 2+3. meny: ett av de fyra valen; undermeny: Idags eller Teknikens undermeny;
// projekt: ett projekts flikar (Översikt eller Teknik); portfolj: Projekts undermeny.
const IDAG_NAS={
 idag:'meny',agenter:'meny',portfolj:'meny',ekonomi:'meny',teknik:'meny',
 vantar:'undermeny:idag',beslut:'undermeny:idag',hem:'undermeny:idag',karta:'undermeny:idag',
 cockpit:'undermeny:teknik',zeus:'undermeny:teknik',vakter:'undermeny:teknik','bygge-moln':'undermeny:teknik',
 'granskning-pr':'undermeny:teknik','roadmap-byggare':'undermeny:teknik','zeus/vaxeln':'undermeny:teknik',
 'zeus/utveckling':'undermeny:teknik','zeus/kodhandelser':'undermeny:teknik','zeus/roadmap':'undermeny:teknik',
 'zeus/installningar':'undermeny:teknik','zeus/sa-funkar':'undermeny:teknik',arkiv:'undermeny:teknik',fraga:'undermeny:teknik',
 'alla-projekt':'portfolj','company-map':'portfolj',ideer:'portfolj',kunder:'portfolj',byggkarta:'portfolj',
 projektsida:'projekt:oversikt','projekt/teknik':'projekt:teknik','projekt/arbetsrum':'projekt:teknik',
 'projekt/styrning':'projekt:teknik','projekt/roadmap':'projekt:teknik','projekt/agent':'projekt:teknik',
 'projekt/underhuven':'projekt:teknik','projekt/drift':'projekt:teknik','projekt/forslag':'projekt:oversikt'
};
// Projektets tekniska vyer, i den ordning de står under projektets Teknik.
const PROJEKT_TEKNIK=['projekt/arbetsrum','projekt/styrning','projekt/roadmap','projekt/agent','projekt/underhuven','projekt/drift'];
const idagOkant=v=>alText(v,'okänt');

// ---- Beslut ----
function idagBeslutHtml(kalla,b){
 const n=kalla?alVantarAntal(kalla):null,reserv=kalla?.reserv;
 let h='<section class="kort idag-del" id="idagBeslut" aria-labelledby="idagBeslutRubrik"><h2 id="idagBeslutRubrik">Beslut</h2>'
  +'<p class="idag-tal"><span class="num">'+esc(idagOkant(n))+'</span> beslut väntar på dig'+(reserv?' · <span class="dampad">'+esc(AL_RESERV_TEXT)+'</span>':'')+'</p>';
 if(!kalla)h+='<p role="alert" class="dampad">Källan zeus_agarlage kunde inte läsas, så antalet är okänt, inte noll.</p>';
 const rader=b&&Array.isArray(b.beslut)?b.beslut.filter(r=>!r.osaker):null;
 if(rader===null)h+='<p class="dampad">Besluten kunde inte listas här. Öppna Väntar på dig.</p>';
 else if(rader.length)h+='<div class="vantar-lista">'+vantarDriftGrupp(rader)+'</div>';
 else if(n===0)h+='<p class="tom">Inget väntar på dig just nu.</p>';
 return h+'<p class="idag-lankar"><a href="#vantar">Alla detaljer i Väntar på dig →</a> <a href="#beslut">Beslutskön →</a></p></section>';
}

// ---- Projekt ----
function idagProjektHtml(kalla){
 let h='<section class="kort idag-del" id="idagProjekt" aria-labelledby="idagProjektRubrik"><h2 id="idagProjektRubrik">Projekt</h2>';
 const p=kalla&&!kalla.reserv&&Array.isArray(kalla.projekt)?kalla.projekt:null;
 if(p===null)return h+'<p class="dampad" role="status">Projektens läge är okänt'+(kalla?.reserv?' ('+esc(AL_RESERV_TEXT)+')':'')+'. <a href="#portfolj">Öppna Projekt →</a></p></section>';
 if(!p.length)return h+'<p class="tom">Inga aktiva projekt i källan.</p><p><a href="#portfolj">Öppna Projekt →</a></p></section>';
 h+='<ul class="idag-projekt">'+p.map(x=>{
  const lage=(typeof LAGE_LAGEN==='object'&&LAGE_LAGEN[x.lage]?.[0])||'okänt';
  const namn=String(x.projekt||'Projekt med okänt namn').split(':')[0];
  return '<li data-idag-projekt="'+esc(x.project_id)+'"><a class="idag-projekt-namn" href="#projektsida/'+esc(x.project_id)+'"><b>'+esc(namn)+'</b></a> '
   +'<span class="dampad">'+esc(alStationText(x))+' · '+esc(alFasText(x))+' · '+esc(lage)+' · väntar på dig: '+esc(idagOkant(x.antal_vantar))+'</span>'
   +produktPlatsHtml(x.project_id)
   +agarProjektNotiserYta(x.project_id)
   +(Array.isArray(x.motsagelser)&&x.motsagelser.length?x.motsagelser.map(m=>'<p class="styr-fel" role="alert">Motsägelse i data: '+esc(m)+'</p>').join(''):'')+'</li>';
 }).join('')+'</ul>';
 return h+'<p class="idag-lankar"><a href="#portfolj">Alla projekt →</a></p></section>';
}

// ---- Hälsa ----
function idagHalsaHtml(kalla,b){
 const system=Array.isArray(b?.beslut)?b.beslut.filter(r=>r.niva==='zeus'&&!r.osaker):null;
 let h='<section class="kort idag-del" id="idagHalsa" aria-labelledby="idagHalsaRubrik"><h2 id="idagHalsaRubrik">Zeus</h2><h3>Zeus-notiser</h3>';
 if(system?.length)h+='<ul>'+system.map(r=>'<li><a href="'+esc(r.lankar.find(l=>l.url.startsWith('#'))?.url||'#vantar')+'">'+esc(r.rubrik)+'</a></li>').join('')+'</ul>';
 else h+='<p class="dampad">'+(system?'Inga Zeus-beslut väntar.':'Zeus beslut kunde inte läsas.')+'</p>';
 h+='<h3>Drift och hälsa</h3><ul class="idag-halsa">';
 const felko=kalla?alFelkoAntal(kalla):null;
 h+='<li><b>Felkön</b> <span class="num">'+esc(idagOkant(felko))+'</span> uppdrag'+(kalla?.reserv?' · <span class="dampad">'+esc(AL_RESERV_TEXT)+'</span>':'')+'</li>';
 const halsa=kalla?.halsa;
 h+='<li><b>Röda regler i hälsan</b> '+(halsa&&Array.isArray(halsa.regler)?'<span class="num">'+esc(idagOkant(halsa.roda))+'</span> av '+esc(String(halsa.regler.length))
   +(halsa.roda?': '+esc(halsa.regler.filter(r=>r.lage==='rott').map(r=>r.rubrik||r.regel).join(', ')):''):'okänt')+'</li>';
 const delar=kalla?.drift?.delar;
 if(Array.isArray(delar)&&delar.length){
  for(const d of delar){
   const namn=(typeof DRIFT_DELAR==='object'&&DRIFT_DELAR[d.del])||d.del;
   const lage=(typeof DRIFT_LAGEN==='object'&&DRIFT_LAGEN[d.lage]?.[0])||d.lage||'okänt';
   h+='<li><b>'+esc(namn)+'</b> '+esc(lage)+(d.puls==='vilar_eller_okand'?' · vilar eller okänd puls':'')+'</li>';
  }
 }else h+='<li><b>Körstatus</b> okänt'+(kalla?.drift?.fel?' ('+esc(kalla.drift.fel)+')':'')+'</li>';
 const t=alTak(kalla??null);
 h+='<li class="idag-kostnad"><b>Kostnad denna månad</b> '+esc(alBelopp(t.totaltak.forbrukat))+' förbrukat · '+esc(t.totaltak.etikett)+' '+esc(alBelopp(t.totaltak.tak))
  +' · '+esc(t.zeus.etikett)+' '+esc(alBelopp(t.zeus.tak))+'</li>';
 return h+'</ul><p class="idag-lankar"><a href="#teknik">Teknik →</a> <a href="#zeus">Läge och drift →</a> <a href="#ekonomi">Ekonomi →</a></p></section>';
}

// ---- Händer nu (arbetsytan steg 3): de senaste händelserna ur zeus_handelselogg ----
function idagHanderHtml(rader){
 let h='<section class="kort idag-del" id="idagHander" aria-labelledby="idagHanderRubrik"><h2 id="idagHanderRubrik">Händer nu</h2>';
 if(rader===null)return h+'<p class="dampad" role="status">Händelseloggen kunde inte läsas, så det som händer nu är okänt.</p></section>';
 if(!rader.length)return h+'<p class="tom">Inga händelser i loggen.</p></section>';
 return h+'<ol class="ay-flode">'+rader.map(r=>'<li><span class="ay-flode-prick" data-niva="'+esc(r.niva==='zeus'?'zeus':'projekt')+'" aria-hidden="true"></span>'
  +'<span><b>'+esc(r.rubrik||r.typ||'Händelse')+'</b><small class="dampad">'+esc([r.aktor,r.tid?ckSedanText(r.tid):'tid okänd'].filter(Boolean).join(' · '))+'</small></span></li>').join('')+'</ol>'
  +'<p class="idag-lankar"><a href="#zeus/utveckling">Hela loggen →</a></p></section>';
}

// ---- Modellerna just nu (Tobias 2026-12-13: "viktigt att visa när ai modellerna är aktiva med liv eller puls och när
// de senast var aktiva"). Källa: Växelns anropslogg zeus_vaxel_log. Överhoppade anrop (hoppad) är inget arbete och
// räknas inte. reserverad = anropet pågår; en reservation äldre än 15 minuter räknas inte som pågående.
const IDAG_MODELL_NAMN={anthropic:'Claude',openai:'OpenAI',deepseek:'DeepSeek',gemini_aistudio:'Gemini',gemini_vertex_eu:'Gemini (EU)',
 moonshot:'Kimi',mistral:'Mistral',xiaomi_mimo:'MiMo'};
const IDAG_PAGAR_MS=15*60000,IDAG_NYSS_MS=10*60000,IDAG_DYGN_MS=86400000,IDAG_MODELL_GRANS=500;
// Loggen läses med ett tak. Når svaret taket och den äldsta raden är yngre än ett dygn är dygnets antal ett golv
// ("minst N"), inte ett exakt tal (granskningen av #1581: upp till 295 anrop per dygn i drift).
function idagModellerKapad(rader,nu=Date.now()){
 if(!Array.isArray(rader)||rader.length<IDAG_MODELL_GRANS)return false;
 const t=Date.parse(rader[rader.length-1]?.created_at);
 return !Number.isFinite(t)||nu-t<IDAG_DYGN_MS;
}
function idagModeller(rader,nu=Date.now()){
 const per=new Map();
 for(const r of rader||[]){
  if(!r||r.status==='hoppad'||typeof r.provider!=='string')continue;
  const t=Date.parse(r.updated_at||r.created_at),start=Date.parse(r.created_at);
  if(!Number.isFinite(t))continue;
  const m=per.get(r.provider)||{provider:r.provider,namn:IDAG_MODELL_NAMN[r.provider]||r.provider,senast:0,senastIso:null,modell:null,arbetar:false,dygn:0};
  if(t>m.senast){m.senast=t;m.senastIso=r.updated_at||r.created_at;m.modell=r.model||null;}
  if(r.status==='reserverad'&&Number.isFinite(start)&&nu-start<IDAG_PAGAR_MS)m.arbetar=true;
  if(nu-t<IDAG_DYGN_MS)m.dygn++;
  per.set(r.provider,m);
 }
 return [...per.values()].map(m=>({...m,lage:m.arbetar?'arbetar':(nu-m.senast<IDAG_NYSS_MS?'nyss':'vilar')})).sort((a,b)=>b.senast-a.senast);
}
// Kartan (Tobias 2026-12-18: "Den skall ju se ut som alternativ 3 med cirkel och puls diagrammet", mockup v7
// "Agenterna just nu"): modellerna som noder i en cirkel runt Zeus. En modell som arbetar har en pulserande ring och
// flöden längs linjen in till Zeus; aktiv nyss har en stilla ring; vilar är dämpad. Varje nod säger läget och när
// modellen senast var aktiv. Positionerna räknas fram ur antalet modeller (x i procent, y i px av kartans höjd).
const IDAG_KARTA_H=440,IDAG_KARTA_GLES=4;
// En gles karta (högst fyra modeller) står bredvid Pågår nu och Kostnad i dag och är smalare; sidonoderna flyttas då
// närmare Zeus (17 % i stället för 28 %) så att deras text får plats utan att kortas (granskningen av #1664).
function idagKartaPos(i,n){
 const v=-Math.PI/2+(2*Math.PI*i)/Math.max(n,1),rx=n<=IDAG_KARTA_GLES?17:28;
 return {x:+(50+rx*Math.cos(v)).toFixed(2),y:Math.round(IDAG_KARTA_H/2+(IDAG_KARTA_H/2-58)*Math.sin(v))};
}
function idagModellerHtml(rader){
 let h='<section class="kort idag-del" id="idagModeller" aria-labelledby="idagModellerRubrik"><div class="ay-karta-huvud"><h2 id="idagModellerRubrik">Modellerna just nu</h2>'
  +(rader===null?'</div>':'<span class="dampad"><span class="ay-live" aria-hidden="true"></span>Live ur Växelns anropslogg</span></div>');
 // Okänt visas som okänt: ingen live-prick när loggen inte kunde läsas (granskningen av #1662).
 if(rader===null)return h+'<p class="dampad" role="status">Växelns anropslogg kunde inte läsas, så modellernas läge är okänt.</p></section>';
 const m=idagModeller(rader),kapad=idagModellerKapad(rader);
 if(!m.length)return h+'<p class="tom">Inga anrop i loggen.</p></section>';
 const lageText={arbetar:'Arbetar nu',nyss:'Aktiv nyss',vilar:'Vilar'};
 const arbetar=m.filter(x=>x.lage==='arbetar').length;
 const pos=m.map((x,i)=>idagKartaPos(i,m.length));
 // Linjerna ritas i en svg med viewBox 1000×höjd, utan bevarat bildförhållande; noderna ligger i procent ovanpå.
 let svg='<svg class="ay-karta-linjer" viewBox="0 0 1000 '+IDAG_KARTA_H+'" preserveAspectRatio="none" aria-hidden="true" focusable="false">';
 let flod='';
 m.forEach((x,i)=>{
  const p=pos[i],farg=ckFarg(x.provider);
  svg+='<line x1="'+p.x*10+'" y1="'+p.y+'" x2="500" y2="'+IDAG_KARTA_H/2+'" data-lage="'+x.lage+'" style="stroke:'+farg+'" vector-effect="non-scaling-stroke"></line>';
  if(x.lage==='arbetar')for(let k=0;k<3;k++)flod+='<span class="ay-flod" aria-hidden="true" style="color:'+farg+';--x1:'+p.x+'%;--y1:'+p.y+'px;--x2:50%;--y2:'+IDAG_KARTA_H/2+'px;animation-delay:'+(k*0.85).toFixed(2)+'s"></span>';
 });
 svg+='</svg>';
 const noder=m.map((x,i)=>{
  // Texten står på utsidan av noden, bort från Zeus, så att linjerna inte går genom den.
  const p=pos[i],vanster=p.x<49.5,farg=ckFarg(x.provider);
  const plats=vanster?'right:'+(100-p.x).toFixed(2)+'%;top:'+p.y+'px;transform:translate(29px,-50%);flex-direction:row-reverse;text-align:right'
   :'left:'+p.x+'%;top:'+p.y+'px;transform:translate(-29px,-50%)';
  // Noden får inte bli bredare än utrymmet till kartans kant på sin sida (granskningen av #1662: annars klipps texten).
  const bredd=';max-width:calc('+(vanster?p.x:100-p.x).toFixed(2)+'% + 21px)';
  const senast=x.lage==='arbetar'?'':' · senast '+ckSedanText(x.senastIso);
  return '<li class="ay-nod" data-lage="'+x.lage+'" style="'+plats+bredd+'">'
   +'<span class="ay-nod-cirkel" style="--nod:'+farg+'">'+(x.lage==='arbetar'?'<span class="ay-nod-puls" aria-hidden="true"></span>':'')
   +'<span class="ay-nod-ikon" aria-hidden="true">'+esc(String(x.namn).slice(0,1).toUpperCase())+'</span></span>'
   +'<span class="ay-nod-text"><b>'+esc(x.namn)+'</b><span class="dampad">'+esc(x.modell||'okänd modell')+'</span>'
   +'<span class="ay-nod-lage">'+esc(lageText[x.lage]+senast)+(x.lage==='arbetar'?'<span class="ay-vag" aria-hidden="true"><i></i><i></i><i></i></span>':'')+'</span>'
   +'<small class="dampad">'+(kapad?'minst ':'')+esc(String(x.dygn))+' anrop senaste dygnet</small></span></li>';
 }).join('');
 const nav='<div class="ay-hub'+(arbetar?' ay-hub-arbetar':'')+'" style="top:'+IDAG_KARTA_H/2+'px"><b>ZEUS</b><small>'
  +(arbetar?esc(String(arbetar))+(arbetar===1?' modell arbetar':' modeller arbetar'):'ingen modell arbetar just nu')+'</small></div>';
 return h+'<div class="ay-karta '+(m.length<=IDAG_KARTA_GLES?'ay-karta-glest':'ay-karta-tat')+'" style="height:'+IDAG_KARTA_H+'px">'+svg+flod+nav+'<ul class="ay-noder">'+noder+'</ul></div>'
  +'<p class="dampad" style="font-size:12px;margin:12px 0 0">Ur Växelns anropslogg (de '+IDAG_MODELL_GRANS+' senaste anropen'+(kapad?'; fler anrop finns, så antalen är golv och en modell som bara arbetat tidigare kan saknas':'')+'). Överhoppade anrop räknas inte som arbete. <a href="#cockpit">Zeus live →</a> <a href="#zeus/vaxeln">Växeln →</a></p></section>';
}
// ---- Pågår nu och Kostnad i dag (Tobias 2026-12-19: "vad kan vi göra mer för att det skall bli likt PandaOS?",
// mockup v7: korten bredvid kartan). Samma rader som kartan, inga nya läsningar. Bara verkliga värden: det som pågår är
// Växelns reserverade anrop (yngre än 15 min) och kostnaden är summan av kostnad_sek för avslutade anrop (klar, fel) sedan
// midnatt i webbläsarens lokala tid. Växeln skriver reservationens maxbelopp i kostnad_sek redan när anropet reserveras
// (vaxel/index.ts): pågående anrop (reserverad) räknas därför inte som kostnad utan visas för sig som reserverat. Osäkert
// utfall (osaker) och avslutade anrop utan läsbart belopp har okänd debitering; summan visas då som okänd eller minst.
// Okänt visas som okänt, aldrig 0. Stapeln under ett pågående anrop visar aktivitet, inte hur långt det har kommit (det vet ingen källa).
const IDAG_KLASS_TEXT={skriva:'skriver text',koda:'kodar','koda-liten':'kodar (liten ändring)','koda-stor':'kodar (stor ändring)',granska:'granskar',
 klassa:'sorterar',planera:'planerar',research:'söker underlag','las-stor':'läser stort underlag',sammanfatta:'sammanfattar'};
const idagKlassText=k=>typeof k==='string'&&k?(Object.hasOwn(IDAG_KLASS_TEXT,k)?IDAG_KLASS_TEXT[k]:k):'okänd uppgift';
const idagModellNamn=p=>Object.hasOwn(IDAG_MODELL_NAMN,p)?IDAG_MODELL_NAMN[p]:String(p||'okänd modell');
function idagPagar(rader,nu=Date.now()){
 const ok=(rader||[]).filter(r=>r&&r.status!=='hoppad'&&typeof r.provider==='string'&&Number.isFinite(Date.parse(r.created_at)));
 const pagar=ok.filter(r=>r.status==='reserverad'&&nu-Date.parse(r.created_at)<IDAG_PAGAR_MS)
  .sort((a,b)=>Date.parse(a.created_at)-Date.parse(b.created_at));
 const senast=ok.filter(r=>r.status!=='reserverad').slice(0,3);
 return {pagar,senast};
}
function idagPagarHtml(rader,nu=Date.now()){
 const h='<section class="kort idag-del ay-sidokort" id="idagPagar" aria-labelledby="idagPagarRubrik"><h2 id="idagPagarRubrik">Pågår nu</h2>';
 if(rader===null)return h+'<p class="dampad" role="status">Växelns anropslogg kunde inte läsas, så det som pågår är okänt.</p></section>';
 const {pagar,senast}=idagPagar(rader,nu);
 const rad=(r,igang)=>{
  const farg=ckFarg(r.provider);
  return '<li class="ay-pagar'+(igang?' ay-pagar-igang':'')+'" style="--nod:'+farg+'"><span class="ay-pagar-prick" aria-hidden="true"></span>'
   +'<span class="ay-pagar-text"><b>'+esc(idagModellNamn(r.provider))+' '+esc(idagKlassText(r.klass))+'</b>'
   +'<small class="dampad">'+esc((igang?'började ':(r.status==='fel'?'misslyckades ':r.status==='klar'?'klar ':'osäkert utfall, '))+ckSedanText(igang?r.created_at:(r.updated_at||r.created_at)))+'</small>'
   +(igang?'<span class="ay-pagar-stapel" aria-hidden="true"><i></i></span>':'')+'</span></li>';
 };
 let ut=h;
 if(pagar.length)ut+='<ul class="ay-pagar-lista">'+pagar.slice(0,5).map(r=>rad(r,true)).join('')+'</ul>'
  +(pagar.length>5?'<p class="dampad">och '+esc(String(pagar.length-5))+' anrop till.</p>':'');
 else ut+='<p class="dampad">Inget anrop pågår just nu.</p>';
 if(senast.length)ut+='<h3 class="ay-sidorubrik">Senast gjort</h3><ul class="ay-pagar-lista">'+senast.map(r=>rad(r,false)).join('')+'</ul>';
 return ut+'<p class="idag-lankar"><a href="#cockpit">Zeus live →</a></p></section>';
}
function idagMidnatt(nu=Date.now()){const d=new Date(nu);d.setHours(0,0,0,0);return d.getTime();}
const IDAG_KOSTNAD_KLAR=new Set(['klar','fel']);
function idagKostnad(rader,nu=Date.now()){
 const start=idagMidnatt(nu),per=new Map();
 // utan = anrop med okänd debitering: osäkert utfall (osaker, behåller reservationen) eller avslutat utan läsbart belopp.
 // Då är summan ofullständig: den visas som "minst", eller som okänd om ingen kostnad alls är känd (Codex efterkontroll
 // av #1664, kommentar 7863413407: okänt får aldrig bli 0 kr).
 let summa=0,utan=0,antal=0,oklara=0,reserverat=0,kanda=0;
 const utanPer=new Map(),kandaPer=new Map();
 for(const r of rader||[]){
  if(!r||r.status==='hoppad'||typeof r.provider!=='string')continue;
  const t=Date.parse(r.created_at);
  if(!Number.isFinite(t)||t<start)continue;
  antal++;
  const k=r.kostnad_sek===null||r.kostnad_sek===undefined||r.kostnad_sek===''?NaN:Number(r.kostnad_sek);
  if(r.status==='reserverad'){oklara++;if(Number.isFinite(k))reserverat+=k;continue;}
  if(!IDAG_KOSTNAD_KLAR.has(r.status)||!Number.isFinite(k)){utan++;utanPer.set(r.provider,(utanPer.get(r.provider)||0)+1);if(!per.has(r.provider))per.set(r.provider,0);continue;}
  kanda++;kandaPer.set(r.provider,(kandaPer.get(r.provider)||0)+1);summa+=k;per.set(r.provider,(per.get(r.provider)||0)+k);
 }
 // Når läsningen taket och den äldsta raden är från i dag kan fler anrop i dag finnas: summan är då ett golv.
 const sista=Array.isArray(rader)&&rader.length?Date.parse(rader[rader.length-1]?.created_at):NaN;
 const minst=Array.isArray(rader)&&rader.length>=IDAG_MODELL_GRANS&&(!Number.isFinite(sista)||sista>=start);
 return {summa,utan,antal,oklara,reserverat,kanda,minst,per:[...per.entries()].map(([provider,sek])=>({provider,sek,utan:utanPer.get(provider)||0,kanda:kandaPer.get(provider)||0})).sort((a,b)=>b.sek-a.sek)};
}
// Ett belopp som text: okänt när inget belopp är känt men anrop saknar kostnad, annars "minst" när något saknas.
function idagBeloppText(sek,kanda,utan,minst){
 if(utan&&!kanda)return 'okänd';
 return (minst||utan?'minst ':'')+kr(sek);
}
function idagKostnadHtml(rader,nu=Date.now()){
 const h='<section class="kort idag-del ay-sidokort" id="idagKostnad" aria-labelledby="idagKostnadRubrik"><h2 id="idagKostnadRubrik">Kostnad i dag</h2>';
 if(rader===null)return h+'<p class="dampad" role="status">Växelns anropslogg kunde inte läsas, så dagens kostnad är okänd.</p></section>';
 const k=idagKostnad(rader,nu);
 let ut=h+'<p class="ay-kostnad-summa"><b>'+esc(idagBeloppText(k.summa,k.kanda,k.utan,k.minst))+'</b><small class="dampad">för avslutade AI-anrop sedan midnatt ('+esc(String(k.antal-k.oklara))+' anrop)</small></p>';
 if(k.per.length){
  const max=Math.max(...k.per.map(x=>x.sek),0);
  ut+='<ul class="ay-kostnad-lista">'+k.per.map(x=>'<li style="--nod:'+ckFarg(x.provider)+'"><span>'+esc(idagModellNamn(x.provider))+'</span><b>'+esc(idagBeloppText(x.sek,x.kanda,x.utan,false))+'</b>'
   +'<span class="ay-kostnad-stapel" aria-hidden="true"><i style="width:'+(max>0?Math.max(2,Math.round(100*x.sek/max)):2)+'%"></i></span></li>').join('')+'</ul>';
 }else if(!k.antal)ut+='<p class="dampad">Inga anrop sedan midnatt.</p>';
 if(k.oklara)ut+='<p class="dampad">'+esc(String(k.oklara))+(k.oklara===1?' anrop är inte avslutat':' anrop är inte avslutade')+' och räknas inte ('+esc(kr(k.reserverat))+' reserverat).</p>';
 if(k.utan)ut+='<p class="dampad">'+esc(String(k.utan))+' anrop har okänd kostnad (osäkert utfall eller saknat belopp), så summan är ofullständig.</p>';
 if(k.minst)ut+='<p class="dampad">Fler anrop i dag än de '+esc(String(IDAG_MODELL_GRANS))+' som lästes, så summan är ett golv.</p>';
 return ut+'<p class="idag-lankar"><a href="#ekonomi">Öppna ekonomi →</a></p></section>';
}
const idagLasHander=()=>lasHandelser(8).catch(()=>null);
const idagLasModeller=()=>lasVy('zeus_vaxel_log',CK_SCHEMAS.vaxel,q=>q.neq('status','hoppad').order('created_at',{ascending:false}).limit(IDAG_MODELL_GRANS)).catch(()=>null);

// ---- Idag ----
async function vyIdag(){
 const nr=sekvNy('idag'),aktuell=()=>sekvAktuell('idag',nr)&&!(aktuellRutt&&aktuellRutt.id!=='idag');
 const [kalla,d,hander,modeller]=await Promise.all([lasAgarlage({tvinga:true}),vantarLasMedGrans().catch(()=>null),idagLasHander(),idagLasModeller()]);
 if(!aktuell())return;
 // Samma bild som Väntar på dig: källans antal och klassning, i reserven sidans räkning (märkt).
 const b=d?(kalla?.reserv?{...vantarBild(d,Date.now()),reserv:true}:vantarBild(d,Date.now(),kalla)):null;
 farskStampla('idag');
 $('vy').innerHTML='<div class="idag" data-idag><p class="dampad">'+farskSpan('idag')+'</p>'
  // Arbetsytan steg 3 (Tobias 2026-12-14, mockupen): inkorgen och det som händer överst, modellerna med puls, projekten
  // som kort och Zeus hälsa sist.
  +'<div class="ay-rad">'+idagBeslutHtml(kalla,b)+idagHanderHtml(hander)+'</div>'
  // Kartan med Pågår nu och Kostnad i dag bredvid (mockup v7); under kartan när fler än fyra modeller behöver hela bredden.
  +'<div class="ay-rad ay-rad-karta'+(Array.isArray(modeller)&&idagModeller(modeller).length>IDAG_KARTA_GLES?' ay-rad-under':'')+'">'+idagModellerHtml(modeller)+'<div class="ay-sida">'+idagPagarHtml(modeller)+idagKostnadHtml(modeller)+'</div></div>'
  +idagProjektHtml(kalla)+idagHalsaHtml(kalla,b)+'</div>';
 produktFyll();
}

// ---- Teknik: Vakter, Bygge och moln och Granskning och PR på en sida, och vägen till alla tekniska vyer ----
async function vyTeknik(){
 const generation=vyNummer;
 const bas=await ofLasBas('vakter');
 if(generation!==vyNummer||aktuellRutt?.id!=='teknik')return;
 const del=id=>{const meta=ofOmradeMeta(id);return '<section class="teknik-del" data-teknik="'+esc(id)+'"><h2>'+esc(meta.rubrik)+'</h2>'
  +'<p class="dampad">'+esc(meta.mening)+' <a href="#'+esc(id)+'">Öppna '+esc(meta.rubrik)+' →</a></p>'+ofKropp(id,meta,bas,{senaste:false})+'</section>';};
 const vyer=MENY_TEKNIK.filter(id=>id!=='teknik').map(id=>'<li><a href="#'+esc(id)+'">'+esc(RUTT[id].etikett)+'</a> <span class="dampad">'+esc(RUTT[id].beskrivning)+'</span></li>').join('');
 $('vy').innerHTML=ofSkal('teknik','Teknik','Vakter, bygge och moln, granskning och PR. Allt tekniskt finns kvar och nås härifrån.',
  OF_TEKNIK_DELAR.map(del).join('')+'<section class="kort teknik-vyer" id="teknikVyer"><h2>Alla tekniska vyer</h2><ul>'+vyer+'</ul></section>','');
}

// ---- Projektets Teknik: projektets tekniska vyer ----
async function vyProjektTeknik(pid){
 if(!pid||!(typeof UUID_RE==='object'?UUID_RE.test(pid):/^[0-9a-f-]{36}$/i.test(pid))){$('vy').innerHTML='<div class="tom" role="alert">Projekt-id saknas. Välj ett projekt under Projekt.</div>';return;}
 const kalla=await lasAgarlage();
 if(aktuellRutt?.id!=='projekt/teknik')return;
 const p=kalla&&!kalla.reserv?alProjekt(pid,kalla):null;
 $('vy').innerHTML='<section class="kort projekt-teknik" data-projekt-teknik="'+esc(pid)+'"><h2>Teknik · '+esc(p?String(p.projekt||'').split(':')[0]:'projektet')+'</h2>'
  +(p?'<p class="dampad">'+esc(alStationText(p))+' · '+esc(alFasText(p))+'</p>':'<p class="dampad">Station och fas: okänt.</p>')
  +'<ul>'+PROJEKT_TEKNIK.map(id=>'<li><a href="#projekt/'+esc(pid)+'/'+esc(id.split('/')[1])+'">'+esc(RUTT[id].etikett)+'</a> <span class="dampad">'+esc(RUTT[id].beskrivning)+'</span></li>').join('')+'</ul>'
  +'<p><a href="#projektsida/'+esc(pid)+'">← Översikt</a></p></section>';
}
