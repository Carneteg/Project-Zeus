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
 idag:'meny',portfolj:'meny',teknik:'meny',ekonomi:'undermeny:teknik',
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

// ---- Lugn startsida (Tobias 2026-12-13, "A med figurerna från B") ----
// "Idag är zeus för rörigt och för många alternativ … enkelhet, tydlighet, minskat brus och en vänlig design som ger en
// känsla av liv". Tobias valde förslaget Lugn inkorg med agentfigurerna från Levande team, och la till: "viktigt att visa
// när ai modellerna är aktiva med liv eller puls och när de senast var aktiva". Startsidan har fyra delar: Att göra (en
// fråga i taget i vardagsord), Just nu (modellerna med puls eller senast aktiv), Projekt (en rad per projekt) och Zeus
// (en mening om hälsan). Talen är fortfarande källans (zeus_agarlage); detaljerna står kvar bakom Detaljer, så att
// ingenting försvinner, bara bruset.
const LUGN={index:0,kort:[],antal:null};
// Leverantör -> namn och färgnummer för figuren (färgerna står i 12-lugn.css). Okänd leverantör får sitt eget id.
const LUGN_MODELL={anthropic:['Claude',1],openai:['OpenAI',2],deepseek:['DeepSeek',3],gemini_aistudio:['Gemini',4],gemini:['Gemini',4],
 moonshot:['Kimi',5],xiaomi_mimo:['MiMo',6],mistral:['Mistral',7],gemini_vertex_eu:['Gemini EU',4],vertex:['Vertex',3],openrouter:['OpenRouter',8]};
// Ett anrop som är reserverat (pågår) eller klart inom tre minuter räknas som att modellen arbetar nu.
const LUGN_AKTIV_MS=3*60000,LUGN_PAGAR_MAX_MS=30*60000,LUGN_FONSTER_MS=7*864e5,LUGN_MAX_RADER=500;
function lugnDatum(nu){
 const t=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',weekday:'long',day:'numeric',month:'long'}).format(new Date(nu));
 return t?t[0].toUpperCase()+t.slice(1):'';
}
function lugnHalsning(nu){
 const h=Number(new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',hour:'2-digit',hourCycle:'h23'}).format(new Date(nu)));
 return h<5?'God natt.':h<12?'God morgon.':h<18?'God eftermiddag.':'God kväll.';
}
// "nyss", "för 12 min sedan", "för 3 tim sedan" eller datum och klockslag. Ren funktion (provas i test-v3-fas23.cjs).
function lugnSedan(ms,nu){
 if(!Number.isFinite(ms))return 'okänt när';
 const s=Math.max(0,Math.round((nu-ms)/1000));
 if(s<60)return 'nyss';
 if(s<3600)return 'för '+Math.floor(s/60)+' min sedan';
 if(s<86400)return 'för '+Math.floor(s/3600)+' tim sedan';
 return new Date(ms).toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'});
}
// Växelns anrop senaste veckan, utan hoppade (de är inget arbete). null när loggen inte kunde läsas: då är läget okänt.
async function lugnLasModeller(){
 try{
  const fran=new Date(Date.now()-LUGN_FONSTER_MS).toISOString();
  const svar=await alMedGrans(Promise.resolve().then(()=>sb.from('zeus_vaxel_log').select('provider,model,status,created_at')
   .neq('status','hoppad').gte('created_at',fran).order('created_at',{ascending:false}).limit(LUGN_MAX_RADER)),AL_TIDSGRANS_MS,{data:null,error:{message:'tidsgräns'}});
  if(!svar||svar.error||!Array.isArray(svar.data))return null;
  return svar.data.filter(r=>r&&typeof r.provider==='string'&&r.provider&&Number.isFinite(Date.parse(r.created_at)));
 }catch{return null;}
}
// Rader -> en figur per leverantör: senaste anropet, senaste modellen, om den arbetar nu och antal anrop senaste dygnet.
// Ett anrop som slutade med fel eller osäkert inom tre minuter räknas också: modellen anropades, alltså har den arbetat.
function lugnModeller(rader,nu){
 const per=new Map();
 for(const r of rader||[]){
  if(!r)continue;
  const t=Date.parse(r.created_at);
  let m=per.get(r.provider);
  if(!m){const [namn,farg]=LUGN_MODELL[r.provider]||[r.provider,8];m={provider:r.provider,namn,farg,senast:-Infinity,modell:null,aktiv:false,dygn:0};per.set(r.provider,m);}
  if(t>m.senast){m.senast=t;m.modell=typeof r.model==='string'?r.model:null;}
  if(nu-t<86400000)m.dygn++;
  if((r.status==='reserverad'&&nu-t<LUGN_PAGAR_MAX_MS)||nu-t<LUGN_AKTIV_MS)m.aktiv=true;
 }
 return [...per.values()].sort((a,b)=>(b.aktiv-a.aktiv)||(b.senast-a.senast));
}
function lugnFigurHtml(m,nu){
 return '<li class="lugn-figur'+(m.aktiv?' aktiv':'')+'" data-lugn-modell="'+esc(m.provider)+'">'
  +'<span class="lugn-blob" data-farg="'+esc(String(m.farg))+'" aria-hidden="true"><i></i><i></i></span>'
  +'<span class="lugn-figur-text"><b>'+esc(m.namn)+'</b>'
  +(m.aktiv?'<span class="lugn-lage aktiv"><span class="lugn-puls" aria-hidden="true"></span>Arbetar nu</span>'
   :'<span class="lugn-lage">Senast aktiv '+esc(lugnSedan(m.senast,nu))+'</span>')
  +'<span class="dampad lugn-modellnamn">'+esc(m.modell||'')+(m.dygn?' · '+m.dygn+' anrop senaste dygnet':'')+'</span></span></li>';
}
function idagJustNuHtml(rader,nu){
 let h='<section class="kort idag-del lugn-del" id="idagJustNu" aria-labelledby="idagJustNuRubrik"><h2 id="idagJustNuRubrik">Just nu</h2>';
 if(rader===null)return h+'<p class="dampad" role="status">Modellernas läge är okänt: anropsloggen kunde inte läsas.</p></section>';
 const m=lugnModeller(rader,nu),aktiva=m.filter(x=>x.aktiv).length;
 if(!m.length)return h+'<p class="dampad">Ingen modell har arbetat den senaste veckan.</p></section>';
 h+='<p class="lugn-ingress-liten">'+(aktiva?(aktiva===1?'En modell arbetar just nu.':aktiva+' modeller arbetar just nu.'):'Alla modeller vilar just nu.')+'</p>';
 return h+'<ul class="lugn-figurer">'+m.map(x=>lugnFigurHtml(x,nu)).join('')+'</ul></section>';
}

// ---- Att göra: en fråga i taget ----
// Flera "Migration N väntar på ditt ja" blir ett kort, så att samma sorts fråga inte tar fyra platser.
function lugnKortLista(b){
 const rader=b&&Array.isArray(b.beslut)?b.beslut.filter(r=>r&&!r.osaker):[];
 const drift=rader.filter(r=>r.kalla==='Drift-ja'),ovriga=rader.filter(r=>r.kalla!=='Drift-ja');
 const kort=ovriga.map(r=>({...r,grupp:null}));
 if(drift.length===1)kort.push({...drift[0],grupp:null});
 else if(drift.length>1)kort.push({...drift[0],id:'drift-grupp',grupp:drift,ja:null,nej:null,
  // drift[0]:s gör-text nämner bara den första migrationens nummer; gruppen får en allmän text. Länken (DRIFT_JA.json) är densamma för alla.
  gor:'Läs varje migrations SQL och svara i chatten: "ja <nummer> <de första 8 tecknen i SQL-filens sha256>", en rad per migration.',
  rubrik:drift.length+' tekniska ändringar i databasen väntar på ditt ja',
  beskrivning:'Det är ändringar i Zeus egen databas. Var och en står under Detaljer.'});
 return kort;
}
// antal: källans antal (null = okänt). "Inget väntar på dig" visas bara när källan säger 0; okänt är aldrig inget.
function lugnKortHtml(antal=LUGN.antal){
 const k=LUGN.kort,n=k.length;
 if(!n)return antal===0?'<div class="lugn-klart"><p class="lugn-klart-rubrik">Inget väntar på dig.</p><p class="dampad">Zeus sköter resten och säger till när något behöver dig.</p></div>'
  :'<p class="dampad">Frågorna kunde inte visas här. <a href="#vantar">Öppna Väntar på dig →</a></p>';
 const i=((LUGN.index%n)+n)%n,r=k[i],l=r.lankar&&r.lankar[0];
 const rubrik=typeof ktStada==='function'?ktStada(r.rubrik)||r.rubrik:r.rubrik;
 const varfor=r.beskrivning?(typeof beslutSammanfattning==='function'?beslutSammanfattning(r.beskrivning)?.kort:null)||r.beskrivning:'';
 return '<article class="lugn-kort" data-lugn-kort="'+esc(r.id)+'"><div class="lugn-kort-topp">'
  +(r.niva==='projekt'?'<span class="chip projekt">'+esc(r.projekt||'Projekt')+'</span>':'<span class="chip zeus">Zeus</span>')
  +(n>1?'<span class="dampad">Fråga '+(i+1)+' av '+n+'</span>':'')+'</div>'
  +'<h3 class="lugn-fraga" tabindex="-1">'+esc(rubrik||'Utan rubrik')+'</h3>'
  +(varfor?'<p class="lugn-varfor">'+esc(varfor)+'</p>':'')
  +(r.ja||r.nej?'<div class="lugn-janej">'+(r.ja?'<p><b>Ja:</b> '+esc(r.ja)+'</p>':'')+(r.nej?'<p><b>Nej:</b> '+esc(r.nej)+'</p>':'')+'</div>':'')
  +'<div class="lugn-knappar">'
  +(l?'<a class="lugn-svara" href="'+esc(l.url)+'"'+(/^https:/.test(l.url)?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(l.text||'Svara')+(/^https:/.test(l.url)?' ↗':' →')+'</a>':'<a class="lugn-svara" href="#beslut">Svara i Beslutskön →</a>')
  +(n>1?'<button type="button" class="lugn-nasta" data-lugn-nasta>Nästa fråga</button>':'')+'</div>'
  +'<details class="lugn-detaljer"><summary>Detaljer</summary>'
  +'<p class="dampad">'+esc(r.kalla||'')+' · väntar sedan '+esc(tid(r.tid)||'okänd tid')+'</p>'
  +(r.gor?'<p><b>Gör så här:</b> '+esc(r.gor)+'</p>':'')
  +(r.grupp?'<ul>'+r.grupp.map(g=>'<li>'+esc(g.rubrik)+'</li>').join('')+'</ul>':'')
  +'</details></article>';
}
document.addEventListener('click',e=>{
 if(!e.target?.closest?.('[data-lugn-nasta]'))return;
 LUGN.index++;
 const yta=$('lugnKort');if(yta)yta.innerHTML=lugnKortHtml();
 yta?.querySelector?.('.lugn-fraga')?.focus?.();
});
function idagBeslutHtml(kalla,b,nu){
 const n=kalla?alVantarAntal(kalla):null,reserv=kalla?.reserv;
 const kort=lugnKortLista(b);
 if(kort.map(k=>k.id).join('|')!==LUGN.kort.map(k=>k.id).join('|'))LUGN.index=0;
 LUGN.kort=kort;LUGN.antal=Number.isInteger(n)?n:null;
 let h='<section class="kort idag-del lugn-del" id="idagBeslut" aria-labelledby="idagBeslutRubrik"><h2 id="idagBeslutRubrik">Att göra</h2>'
  +'<p class="lugn-datum dampad">'+esc(lugnDatum(nu))+'</p><p class="lugn-halsning">'+esc(lugnHalsning(nu))+'</p>'
  +'<p class="idag-tal lugn-ingress"><span class="num">'+esc(idagOkant(n))+'</span> beslut väntar på dig'+(n===0?'. Zeus sköter resten.':n?'. Allt annat sköter Zeus.':'')
  +(reserv?' · <span class="dampad">'+esc(AL_RESERV_TEXT)+'</span>':'')+'</p>';
 if(!kalla)h+='<p role="alert" class="dampad">Källan zeus_agarlage kunde inte läsas, så antalet är okänt, inte noll.</p>';
 if(!b||!Array.isArray(b.beslut))h+='<p class="dampad">Besluten kunde inte listas här. <a href="#vantar">Öppna Väntar på dig →</a></p>';
 else h+='<div id="lugnKort" class="lugn-kortyta" aria-live="polite">'+lugnKortHtml()+'</div>';
 return h+'<p class="idag-lankar"><a href="#vantar">Alla beslut →</a></p></section>';
}

// ---- Projekt: en rad per projekt ----
function idagProjektHtml(kalla){
 let h='<section class="kort idag-del lugn-del" id="idagProjekt" aria-labelledby="idagProjektRubrik"><h2 id="idagProjektRubrik">Projekt</h2>';
 const p=kalla&&!kalla.reserv&&Array.isArray(kalla.projekt)?kalla.projekt:null;
 if(p===null)return h+'<p class="dampad" role="status">Projektens läge är okänt'+(kalla?.reserv?' ('+esc(AL_RESERV_TEXT)+')':'')+'. <a href="#portfolj">Öppna Projekt →</a></p></section>';
 if(!p.length)return h+'<p class="tom">Inga aktiva projekt i källan.</p><p><a href="#portfolj">Öppna Projekt →</a></p></section>';
 h+='<ul class="idag-projekt lugn-projekt">'+p.filter(Boolean).map(x=>{
  const lage=(typeof LAGE_LAGEN==='object'&&LAGE_LAGEN[x.lage])||['okänt',''];
  const namn=String(x.projekt||'Projekt med okänt namn').split(':')[0];
  return '<li data-idag-projekt="'+esc(x.project_id)+'"><div class="lugn-projekt-rad"><a href="#projektsida/'+esc(x.project_id)+'"><b>'+esc(namn)+'</b></a>'
   +'<span class="chip '+esc(lage[1]||'')+'">'+(x.lage==='zeus_arbetar'?'<span class="lugn-puls" aria-hidden="true"></span>':'')+esc(lage[0])+'</span></div>'
   +(x.nasta_steg&&typeof x.nasta_steg==='string'&&x.nasta_steg.length>2?'<p class="lugn-projekt-nasta">'+esc(ktKortTitelSaker(x.nasta_steg))+'</p>':'')
   +(Array.isArray(x.motsagelser)&&x.motsagelser.length?x.motsagelser.map(m=>'<p class="styr-fel" role="alert">Motsägelse i data: '+esc(m)+'</p>').join(''):'')
   +'<details class="lugn-detaljer"><summary>Detaljer</summary><p class="dampad">'+esc(alStationText(x))+' · '+esc(alFasText(x))+' · väntar på dig: '+esc(idagOkant(x.antal_vantar))+'</p>'
   +agarProjektNotiserYta(x.project_id)+'</details></li>';
 }).join('')+'</ul>';
 return h+'<p class="idag-lankar"><a href="#portfolj">Alla projekt →</a></p></section>';
}
function ktKortTitelSaker(t){return typeof ktKortTitel==='function'?ktKortTitel(t):String(t);}

// ---- Zeus: en mening om hälsan, detaljerna bakom Detaljer ----
// Mår bra: källan är läst, inga röda regler och ingen del av driften i läget fel. Okänd källa är aldrig "mår bra".
function lugnHalsa(kalla){
 if(!kalla||kalla.reserv)return {lage:'okand',text:'Zeus hälsa är okänd just nu',varfor:'Källan kunde inte läsas.'};
 const roda=kalla.halsa&&Array.isArray(kalla.halsa.regler)?kalla.halsa.regler.filter(r=>r.lage==='rott'):null;
 // Driften: fel och saknas är tillsyn, liksom inaktuell utom när källan säger att delen vilar (puls vilar_eller_okand).
 // Ingen del alls eller ett läsfel är okänt, aldrig "mår bra".
 const delar=Array.isArray(kalla.drift?.delar)&&kalla.drift.delar.length&&!kalla.drift.fel?kalla.drift.delar:null;
 const fel=delar?delar.filter(d=>d.lage==='fel'||d.lage==='saknas'||(d.lage==='inaktuell'&&d.puls!=='vilar_eller_okand')):null;
 if(roda===null||fel===null)return {lage:'okand',text:'Zeus hälsa är delvis okänd',varfor:'Hälsan eller driften saknas i källan.'};
 if(!roda.length&&!fel.length)return {lage:'ok',text:'Zeus mår bra',varfor:'Inga röda regler och inga fel i driften.'};
 const vad=roda.map(r=>r.rubrik||r.regel).concat(fel.map(d=>(typeof DRIFT_DELAR==='object'&&DRIFT_DELAR[d.del])||d.del)).filter(Boolean);
 return {lage:'tillsyn',text:'Zeus behöver tillsyn',varfor:vad.slice(0,3).join(', ')+(vad.length>3?' och '+(vad.length-3)+' till':'')+'. Zeus arbetar med det.'};
}
function idagHalsaHtml(kalla,b){
 const system=Array.isArray(b?.beslut)?b.beslut.filter(r=>r.niva==='zeus'&&!r.osaker):null;
 const l=lugnHalsa(kalla);
 let h='<section class="kort idag-del lugn-del" id="idagHalsa" aria-labelledby="idagHalsaRubrik"><h2 id="idagHalsaRubrik">Zeus</h2>'
  +'<p class="lugn-halsa '+l.lage+'"><span class="lugn-lampa'+(l.lage==='ok'?' lugn-puls':'')+'" aria-hidden="true"></span><b>'+esc(l.text)+'.</b> <span class="dampad">'+esc(l.varfor)+'</span></p>'
  +'<details class="lugn-detaljer"><summary>Detaljer</summary><h3>Zeus-notiser</h3>';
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
 return h+'</ul></details><p class="idag-lankar"><a href="#teknik">Teknik →</a> <a href="#ekonomi">Ekonomi →</a></p></section>';
}

// ---- Idag ----
async function vyIdag(){
 const nr=sekvNy('idag'),aktuell=()=>sekvAktuell('idag',nr)&&!(aktuellRutt&&aktuellRutt.id!=='idag');
 const [kalla,d,modeller]=await Promise.all([lasAgarlage({tvinga:true}),vantarLasMedGrans().catch(()=>null),lugnLasModeller()]);
 if(!aktuell())return;
 // Samma bild som Väntar på dig: källans antal och klassning, i reserven sidans räkning (märkt).
 const b=d?(kalla?.reserv?{...vantarBild(d,Date.now()),reserv:true}:vantarBild(d,Date.now(),kalla)):null;
 const nu=Date.now();
 farskStampla('idag');
 $('vy').innerHTML='<div class="idag lugn" data-idag>'
  +idagBeslutHtml(kalla,b,nu)+idagJustNuHtml(modeller,nu)+idagProjektHtml(kalla)+idagHalsaHtml(kalla,b)
  +'<p class="dampad lugn-farsk">'+farskSpan('idag')+'</p></div>';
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
