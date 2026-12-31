// ---------- v3: Idag och projektets Teknik ----------
// Idag är startsidan. Menyn har tre val (Idag, Projekt, Zeus) och Under huven (Tobias 2026-12-24, som ersätter fas 2+3:s
// menyer från 2026-12-07). Varje vy som inte är borttagen nås där IDAG_NAS säger, prövat i test-v3-fas23.cjs.
// Alla tal på Idag kommer ur källan zeus_agarlage (37-agarlage.js, migration 420). Okänt är "okänt", aldrig 0.

// Var varje rutt nås. meny: toppmenyn; idag: länk på Idag; projekt: länk på Projekt; sidfot: sidfoten;
// huven:<område>: ett område under Under huven (66c-under-huven.js); projekt: ett projekts flikar.
const IDAG_NAS={
 idag:'meny',projekt:'meny','zeus-nu':'meny','under-huven':'meny',
 ideer:'projekt',fraga:'sidfot',
 zeus:'huven:drift',vakter:'huven:prov',arenden:'huven:prov',bygguppdrag:'huven:bygge','bygge-moln':'huven:bygge','granskning-pr':'huven:bygge','zeus/utveckling':'huven:bygge',cockpit:'huven:bygge',
 planer:'huven:planer','zeus/roadmap':'huven:planer','zeus/vaxeln':'huven:modeller',ekonomi:'huven:kostnader',
 kunder:'huven:projekt','company-map':'huven:projekt','zeus/installningar':'huven:installningar',
 arkiv:'huven:arkiv','zeus/kodhandelser':'huven:arkiv',
 hem:'gomd',karta:'gomd','alla-projekt':'gomd',byggkarta:'gomd','roadmap-byggare':'gomd','zeus/sa-funkar':'gomd',
 beslut:'gomd',vantar:'gomd',agenter:'gomd',portfolj:'gomd',
 projektsida:'projekt:oversikt','projekt/teknik':'projekt:teknik','projekt/underlag':'projekt:teknik','projekt/arbetsrum':'projekt:teknik',
 'projekt/styrning':'projekt:teknik','projekt/roadmap':'projekt:teknik',
 'projekt/underhuven':'projekt:teknik','projekt/drift':'projekt:teknik','projekt/forslag':'projekt:oversikt'
};
// Projektets tekniska vyer, i den ordning de står under projektets Teknik.
const PROJEKT_TEKNIK=['projekt/underlag','projekt/arbetsrum','projekt/styrning','projekt/roadmap','projekt/underhuven','projekt/drift'];

// ---- Läget, högerspalten (skissen Idag, Tobias 2026-12-24) ----
// Hälsans röda regler i vardagsord. Bara det regeln själv kan visa sägs; en okänd regel visas med sin egen rubrik.
const IDAG_REGLER={arende:'Ärenden ligger utan att någon har läst dem',bygg:'Ett bygge i Zeus står still',familj:'För få AI-modeller är provade för vissa uppgifter',
 fel:'Samma fel kommer flera gånger',hjarta:'Alla schemalagda jobb kunde inte kontrolleras',ja:'Tidigare ja har inte fått effekt',natt:'Nattprov är röda',rokprov:'Nattens provbygge är rött'};
const IDAG_FEL_MAX=3;
const idagDatum=iso=>{const t=Date.parse(iso||'');return Number.isFinite(t)?new Date(t).toLocaleDateString('sv-SE',{day:'numeric',month:'long',timeZone:'Europe/Stockholm'}):'';};
function idagFelHtml(kalla){
 const regler=kalla&&!kalla.reserv&&Array.isArray(kalla.halsa?.regler)?kalla.halsa.regler:null;
 let h='<section class="idag-lage" id="idagFelLagas"><h2>Fel som lagas utan dig</h2>';
 if(!regler)return h+'<p>Zeus hälsa kunde inte läsas, så felen är okända.</p></section>';
 const rott=regler.filter(r=>r.lage==='rott').sort((a,b)=>(Date.parse(b.sedan||'')||0)-(Date.parse(a.sedan||'')||0));
 if(!rott.length)return h+'<p>Inga kända fel just nu.</p></section>';
 h+=rott.slice(0,IDAG_FEL_MAX).map(r=>{const d=idagDatum(r.sedan);return '<p><b>'+esc(Object.hasOwn(IDAG_REGLER,r.regel)?IDAG_REGLER[r.regel]:r.rubrik||r.regel)+'</b><br>Claude ansvarar.'+(d?' Sedan '+esc(d)+'.':'')+'</p>';}).join('');
 return h+(rott.length>IDAG_FEL_MAX?'<p><a href="#vakter">'+esc(String(rott.length-IDAG_FEL_MAX))+' till →</a></p>':'')+'</section>';
}
// Månadens AI-kostnad för hela Zeus ur källan (zeus_agarlage, totalt förbrukat) mot taket för AI-anrop. Summan har också med
// små bokförda köp, så den kan bli något hög men aldrig för låg. Växelns logg har fler rader än en läsning får hämta.
function idagKostnadManadHtml(kalla,tak,nu=Date.now()){
 const manad=new Date(nu).toLocaleDateString('sv-SE',{month:'long',timeZone:'Europe/Stockholm'}),n=kalla?alTak(kalla).totaltak.forbrukat:null;
 const h='<section class="idag-lage" id="idagAiKostnad"><h2>AI-kostnad i '+esc(manad)+'</h2><div class="idag-belopp"><span>'+esc(alBelopp(n))+'</span>';
 if(!Number.isFinite(tak)||tak<=0)return h+'<small>taket är okänt</small></div></section>';
 const ut=h+'<small>av '+esc(krHel(tak))+'</small></div>';
 if(n===null)return ut+'</section>';
 const procent=Math.round(100*n/tak);
 return ut+'<div class="idag-stapel'+(procent>=100?' full':'')+'" role="img" aria-label="'+esc(String(procent))+' procent av månadens tak är använt"><div style="width:'+Math.min(100,Math.max(0,procent))+'%"></div></div></section>';
}
function idagProjektHtml(kalla){
 const h='<section class="idag-lage idag-projektlista" id="idagProjekt"><h2>Projekt</h2>',p=kalla&&!kalla.reserv&&Array.isArray(kalla.projekt)?kalla.projekt:null;
 if(!p)return h+'<p>Projektens läge är okänt. <a href="#projekt">Öppna Projekt →</a></p></section>';
 const visa=p.filter(x=>x.project_id!==IDE_ROKPROV_PROJEKT);
 if(!visa.length)return h+'<p>Inga aktiva projekt.</p></section>';
 return h+visa.map(x=>{
  const steg=ktStada(x.nasta_steg),lage=x.lage==='vantar_dig'?'Väntar på ditt svar':LAGE_LAGEN[x.lage]?.[0]||'Läget är okänt';
  const rad=x.lage==='vantar_dig'||x.lage==='pausad'||!steg?lage+(steg||x.lage==='vantar_dig'||x.lage==='pausad'?'':', inget nästa steg'):lage+': '+beslutSammanfattning(steg).kort;
  return '<a href="#projektsida/'+esc(x.project_id)+'"><b>'+esc(String(x.projekt||'Projekt utan namn').split(':')[0])+'</b><br>'+esc(rad)+(x.motsagelser?.length?'<br>Uppgifterna om läget går inte ihop.':'')+'</a>';
 }).join('')+'</section>';
}

// Händer nu, Modellerna just nu, Pågår nu och Kostnad i dag visas inte längre på Idag (skissen 2026-12-24). Funktionerna
// är kvar tills Zeus-sidan och Under huven har tagit över dem; Agenter (66b) använder deras räkning.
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
// Taket för AI-anrop (vaxel.manadstak_sek) ändras sällan och läses högst var 5:e minut. Okänt tak är null, aldrig 0.
let idagTakLast={tak:null,tid:0};
async function idagLasTak(){
 if(idagTakLast.tak!==null&&Date.now()-idagTakLast.tid<LASRYTM.BAKGRUND_MS)return idagTakLast.tak;
 try{const {data,error}=await sb.from('zeus_installningar').select('nyckel,varde').eq('nyckel','vaxel.manadstak_sek').limit(1),r=!error&&Array.isArray(data)?data.find(x=>x?.nyckel==='vaxel.manadstak_sek'):null;
  idagTakLast={tak:r&&r.varde!==null&&r.varde!==''&&Number.isFinite(Number(r.varde))?Number(r.varde):null,tid:Date.now()};}catch{idagTakLast={tak:null,tid:0};}
 return idagTakLast.tak;
}
const idagRubrik=n=>n===null?'Okänt antal beslut väntar på dig':n===0?'Inget väntar på dig':n+' beslut väntar på dig';
// Ritar sidan ur idagData. Fokus, markören, uppfällda delar och kommentarer finns kvar. fokus: nyckeln som ska få fokus.
function idagRita(fokus){
 const {kalla,b,tak}=idagData,vy=$('vy'),n=kalla?alVantarAntal(kalla):null,rader=Array.isArray(b?.beslut)?b.beslut.filter(r=>!r.osaker):null;
 // Lådan ritas inte om, så fokus i den lämnas i fred.
 const el=document.activeElement,hade=el&&vy.contains?.(el)&&!el.closest?.('#mcLada')?el.dataset?.idagFokus||'':null,lank=el?.tagName==='A'?el.getAttribute('href'):null,val=el?.tagName==='TEXTAREA'?[el.selectionStart,el.selectionEnd]:null;
 const tillstand=vyTillstandTa(),inteNu=idagInteNuLas();
 // Ett bygggodkännande besvaras i ett formulär på kortet. Det ifyllda formuläret flyttas med när sidan ritas om.
 for(const f of vy.querySelectorAll?.('form[data-lev-form]')||[])idagFormular.set(idagFormNyckel(f),f);
 $('vyRubrik').textContent=idagRubrik(n);
 let h='<div class="idag" data-idag><section class="idag-beslut" id="idagBeslut" aria-label="Beslut">';
 if(kalla?.reserv)h+='<p class="idag-not">Antalet är '+esc(AL_RESERV_TEXT)+'.</p>';
 if(!kalla)h+='<p class="idag-not" role="alert">Zeus läge kunde inte läsas, så antalet beslut är okänt, inte noll. Uppdatera sidan.</p>';
 if(rader===null)h+='<p class="idag-not" role="alert">Besluten kunde inte listas här. Öppna Ärenden nedan.</p>';
 else{
  h+=rader.filter(r=>!r.merge).map(r=>idagKortHtml(r,inteNu)).join('');
  if(n!==null&&n>rader.length)h+='<p class="idag-not" role="status">'+esc(String(n-rader.length))+' av besluten kunde inte visas här. Öppna Ärenden nedan.</p>';
  const ovriga=idagOvriga(b),oraknade=idagOraknade(b);
  h+=idagInlaggHtml(b);
  if(oraknade.length)h+='<p class="idag-not" role="status">'+(oraknade.length===1?'Frågan nedan':'Frågorna nedan')+' har inte räknats än.</p>'+oraknade.map(r=>idagKortHtml(r,inteNu)).join('');
  if(ovriga.length)h+='<details class="idag-ovriga" id="idagOvriga"><summary data-idag-fokus="ovriga">'+(ovriga.length===1?'En fråga till som inte räknas':ovriga.length+' frågor till som inte räknas')+' som ditt beslut</summary><p class="idag-not">Zeus och assistenterna sköter dem. Du kan svara om du vill.</p>'+ovriga.map(r=>idagKortHtml(r,inteNu)).join('')+'</details>';
  if(b.fel?.length)h+='<p class="idag-not" role="status">En eller flera källor kunde inte läsas, så listan kan sakna något.</p>';
 }
 h+=fibFelHtml()+fibFragorHtml()+'<p class="idag-lankar" role="status" id="beslutStatus"></p><p class="idag-lankar"><a href="#arenden">Ärenden</a>'+farskSpan('idag')+'</p></section>'
  +'<aside class="idag-sida" aria-label="Läget">'+idagFelHtml(kalla)+idagKostnadManadHtml(kalla,tak)+idagProjektHtml(kalla)+'</aside></div>';
 // En öppen detaljlåda ligger bredvid och ritas inte om: rapporten ska gå att läsa klart.
 const yta=vy.querySelector?.('[data-idag]');
 if(yta&&vy.querySelector('#mcLada'))yta.outerHTML=h;else vy.innerHTML=h+mcLadaSkal();
 for(const f of vy.querySelectorAll?.('form[data-lev-form]')||[]){const gammal=idagFormular.get(idagFormNyckel(f));if(gammal)f.replaceWith(gammal);}
 vyTillstandSatt(tillstand);
 if(el?.closest?.('form[data-lev-form]')&&vy.contains(el)){el.focus({preventScroll:true});return;}
 const nyckel=fokus||hade;
 if(nyckel===null||nyckel===undefined)return;
 const mal=[...vy.querySelectorAll('[data-idag-fokus]')].find(x=>x.dataset.idagFokus===nyckel&&!x.disabled)||(lank&&!fokus?[...vy.querySelectorAll('a')].find(a=>a.getAttribute('href')===lank):null);
 if(mal){mal.focus({preventScroll:true});if(val&&mal.tagName==='TEXTAREA')mal.setSelectionRange(...val);}
 else{const r=$('vyRubrik');r.setAttribute('tabindex','-1');r.focus({preventScroll:true});}
}
async function vyIdag(){
 const nr=sekvNy('idag'),aktuell=()=>sekvAktuell('idag',nr)&&!(aktuellRutt&&aktuellRutt.id!=='idag');
 // Sidbytet visar det senast sparade innehållet, som kan ha ett ångrat eller redan skickat svar: visa det verkliga läget direkt.
 if(idagData)idagRita();
 const sparade=[...idagSvar].filter(([,p])=>p.lage==='sparat').map(([id])=>id);
 const [kalla,d,tak]=await Promise.all([lasAgarlage({tvinga:true}),vantarLasMedGrans().catch(()=>null),idagLasTak()]);
 if(!aktuell())return;
 // Det korten behöver för att kunna besvaras: frågornas spärrar, produktförslagen och eskaleringarna. Bara det som finns i kön läses.
 const ko=Array.isArray(d?.ko?.data)?d.ko.data:[],har=k=>ko.some(r=>r.kalla===k);
 const [info,fib,lev]=await Promise.all([lasStannaIds(ko),fibLas(),har('eskalering')||har('bestallning')?lasLevData():null]);
 const planer=await planLasBeslut(info.vid);
 if(!aktuell())return;
 beslutRader=ko;beslutStanna=info.stanna;beslutVid=info.vid;beslutLarm=info.larm;beslutBaslinje=info.baslinje;beslutOlast=info.olast;
 fibData=fib;if(lev)levData=lev;
 if(Array.isArray(d?.ko?.data)){
  pcNotisKo(ko);
  const iKo=new Set(ko.map(r=>'ko-'+r.id));
  for(const f of $('vy').querySelectorAll?.('form[data-lev-form]')||[])idagFormular.set(idagFormNyckel(f),f);
  for(const k of idagFormular.keys())if(!iKo.has(k.split('|')[0]))idagFormular.delete(k);
 }
 // Samma bild som Väntar på dig: källans antal och klassning, i reserven sidans räkning (märkt).
 const b=d?(kalla?.reserv?{...vantarBild(d,Date.now()),reserv:true}:vantarBild(d,Date.now(),kalla)):null;
 idagData={kalla,b,tak,fib,lev,planer};
 if(b)for(const id of sparade)idagSvar.delete(id);
 farskStampla('idag');
 idagRita();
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
