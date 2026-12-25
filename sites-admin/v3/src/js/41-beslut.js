// ---------- v3: Beslutskö ----------
// Alla köer i en lista (zeus_beslutsko, 192). Ägarbeslut besvaras här med zeus_agarbeslut_svara;
// beställningar, eskaleringar och agenternas godkännanden besvaras här via 58-leverans.js; övriga köer
// besvaras tills vidare där de besvaras i dag, och raden länkar dit.
// Varje ägarbeslut visar 'Ja betyder' och 'Nej betyder' ovanför knapparna (vid_ja och vid_nej ur zeus_agarbeslut,
// lasAgarbeslutRader i 30-data.js). Saknas en text visas ingenting för den.
// Larm från vakterna (typ ovrigt och fragat_av merge_vakt eller ddl_vakt, 217) är informationsfrågor: ja = känt och godkänt i
// efterhand. När två eller fler väntar finns knappen Ja till alla larm, som svarar ja på dem ett i taget med samma
// zeus_agarbeslut_svara (ägarens spärr gäller för varje svar). Nej svaras på varje larm för sig.
// En fråga om merge för en byggd del i ett projekt (zeus_agarbeslut typ merge_pr med project_id, 211) får en
// tredje knapp: Ja, och stanna efter denna del. Den pausar projektet vid nästa säkra checkpoint
// (zeus_projekt_pausa_checkpoint, 210/215) och svarar sedan ja, så att nästa del aldrig startar vid mergen.
// 237 (Qodo #560, fynd 3): en baslinje (bunt baslinje) är förkortad i frågan. Knappen Hela rapporten läser rapporten
// med alla filcitat, framtidsbilden och gapet ur vyn zeus_projekt_baslinje med ägarens session (RLS och is_admin,
// ingen servernyckel) och visar den i lådan. Ja (Proceed) är avstängd tills rapporten har lästs; Nej (Adjust) går alltid.
// Spärren "läst rapport" före Ja är bara en klientspärr i v3, ingen garanti: databasen (zeus_agarbeslut_svara och 237:s
// trigger) kräver ägarens riktiga session för Proceed, men vet inte om rapporten har visats. Den som anropar
// zeus_agarbeslut_svara på annat sätt kan svara Ja utan att ha läst den.
// Kan ägarbeslutens rader inte läsas (lasAgarbeslutRaderFel ger fel, eller en rad saknas) går det inte att se om
// frågan är en baslinje. Då är Ja spärrat för den frågan tills sidan har lästs om; Nej går.
const KALLA={agarbeslut:'Ägarbeslut',styrelse:'Styrelsen',godkannande:'Agentens godkännande',ide:'Idé att godkänna',leveranssteg:'Leveranssteg',bestallning:'Bygggodkännande',eskalering:'Eskalering',budget:'Budget',produktforslag:'Produktförslag'};
const UUID_RE=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Den gamla sidan ligger på /v2/ sedan v3 blev standard (Tobias 2026-11-02).
const GAMMAL_PLATS={styrelse:'/v2/#projects',ide:'#ideer',leveranssteg:'/v2/#ideas',budget:'/v2/#pengar'};
let beslutFilter='alla',beslutRader=[],beslutStanna=new Set(),beslutVid=new Map(),beslutLarm=[],larmUpptagen=false;
let beslutBaslinje=new Set(),beslutRapportLast=new Set(),beslutOlast=new Set(),beslutValt=null;
const LARM_AV=new Set(['merge_vakt','ddl_vakt']);
const STANNA_ORSAK='Ägaren stannar efter denna del (beslutskön).';
// Kön (192) visar varken typen eller vid_ja/vid_nej, så ägarbesluten läses i zeus_agarbeslut (lasAgarbeslutRader).
// Dels vilka som är en fråga om merge av en byggd del i ett projekt (stanna-knappen), dels texterna vid_ja och vid_nej.
// Kan de inte läsas visas ingen tredje knapp och inga förklaringar, och Ja är spärrat (olast); Nej finns kvar.
async function lasStannaIds(ko){
 const ids=ko.filter(r=>r.kalla==='agarbeslut').map(r=>r.id);
 const {rader,fel}=await lasAgarbeslutRaderFel(ids);
 if(!fel)await ktLasOverlamning(rader);
 const lasta=new Set(fel?[]:rader.map(a=>a.id));
 const olast=new Set(ids.filter(id=>!lasta.has(id)));
 const ko2=new Map(ko.map(r=>[r.id,r]));
 const stanna=new Set(rader.filter(a=>a.typ==='merge_pr'&&a.status==='vantar'&&UUID_RE.test(a.project_id||'')&&ko2.get(a.id)?.project_id===a.project_id).map(a=>a.id));
 const text=v=>typeof v==='string'?v.trim():'';
 const vid=new Map(rader.filter(a=>ko2.has(a.id)).map(a=>[a.id,{ja:text(a.vid_ja),nej:text(a.vid_nej),detaljer:text(a.detaljer),byggplan:UUID_RE.test(a.byggplan_id||''),rad:a}]));
 const larm=rader.filter(a=>a.typ==='ovrigt'&&LARM_AV.has(a.fragat_av)&&a.status==='vantar'&&ko2.has(a.id)).map(a=>a.id);
 const baslinje=new Set(rader.filter(a=>a.bunt==='baslinje'&&a.status==='vantar'&&ko2.has(a.id)).map(a=>a.id));
 return {stanna,vid,larm,baslinje,olast};
}
// Kortet ska gå att läsa på några sekunder (Tobias 2026-11-07: "för mycket information"). Styrelsens utlåtande om en
// idé börjar med KÖR, ÄNDRA, VÄNTA eller STOPPA (BUILD/CHANGE/WAIT/KILL, worker_v1_2.py), ibland följt av en parentes
// som "(WAIT)" eller "(hög)". Ordet blir en etikett, och kortet visar bara de en eller två första meningarna efter
// det, högst cirka 220 tecken och avbrutet vid ett ord med "…". Hela texten finns bara i Detaljer.
// En kort text utan domsord visas som förut.
const BESLUT_DOM={'KÖR':'KÖR','ÄNDRA':'ÄNDRA','VÄNTA':'VÄNTA','STOPPA':'STOPPA',BUILD:'KÖR',CHANGE:'ÄNDRA',WAIT:'VÄNTA',KILL:'STOPPA'};
const BESLUT_DOM_KLASS={'KÖR':'dom-kor','ÄNDRA':'hog','VÄNTA':'hog','STOPPA':'fel'};
const BESLUT_DOM_RE=/^[\s#*_>]*(KÖR|ÄNDRA|VÄNTA|STOPPA|BUILD|CHANGE|WAIT|KILL)(?![\p{L}\p{N}])[*_]*(?:\s*\([^()\n]{0,40}\))?[*_]*\s*[.:,;!—–-]*[*_]*\s*/u;
const BESLUT_SAMMAN_MAX=220;
// Förkortningar som slutar på punkt men inte avslutar en mening.
const BESLUT_FORKORTNING=/(?:^|[\s(])(?:t\.ex|bl\.a|d\.v\.s|dvs|s\.k|m\.m|m\.fl|osv|ca|resp|inkl|exkl|jfr|kr|st|nr|t\.o\.m|fr\.o\.m|e\.d|o\.d)\.$/i;
function beslutSammanfattning(text){
 const t=typeof text==='string'?text.trim():'';
 const m=BESLUT_DOM_RE.exec(t),dom=m?BESLUT_DOM[m[1]]:'';
 const rest=(m?t.slice(m[0].length):t).trim(),platt=rest.replace(/\s+/g,' ');
 // Är domsordet borttaget (kanske med en parentes som "(endast intern test)") räknas texten som förkortad, så att
 // kort utan egen Detaljer-knapp får en och hela texten går att nå.
 if(platt.length<=BESLUT_SAMMAN_MAX)return {dom,kort:platt,kortad:!!dom};
 // De två första meningarna: en mening slutar med . ! ? följt av blanksteg, eller vid en radbrytning.
 const satser=[],re=/[.!?…](?=\s|$)|\n+/g;let start=0,x;
 while(satser.length<2&&(x=re.exec(rest))){
  const slut=x[0][0]==='\n'?x.index:x.index+1,bit=rest.slice(start,slut);
  if(x[0][0]!=='\n'&&BESLUT_FORKORTNING.test(bit))continue;
  start=x.index+x[0].length;
  const b=bit.trim().replace(/\s+/g,' ');if(b)satser.push(b);
 }
 if(satser.length<2){const b=rest.slice(start).trim().replace(/\s+/g,' ');if(b)satser.push(b);}
 let kort=satser[0]||'';
 if(satser[1]&&kort.length+1+satser[1].length<=BESLUT_SAMMAN_MAX)kort+=' '+satser[1];
 if(kort.length>BESLUT_SAMMAN_MAX){
  let s=kort.slice(0,BESLUT_SAMMAN_MAX);const j=s.lastIndexOf(' ');
  if(j>BESLUT_SAMMAN_MAX/2)s=s.slice(0,j);
  kort=s.replace(/[\s,;:.—–-]+$/,'')+'…';
 }
 return {dom,kort,kortad:true};
}
function beslutSammanHtml(r){
 if(!r.beskrivning)return '';
 const {dom,kort}=beslutSammanfattning(r.beskrivning);
 if(!dom&&!kort)return '';
 return '<p class="beslut-samman">'+(dom?'<span class="chip dom '+BESLUT_DOM_KLASS[dom]+'" title="Rekommendation">'+esc(dom)+'</span> ':'')+esc(kort)+'</p>';
}
function beslutKort(r){
 // Tobias 2026-12-08: kortet visar klartexten (41a-beslut-klartext.js); originaltexten står kvar i Detaljer.
 const klar=beslutKlartext(r,(beslutVid.get(r.id)||{}).rad);
 const niva=r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(String(r.projekt).split(':')[0]):'')+'</span>':'<span class="chip zeus">Zeus · systemet</span>';
 let h='<article class="beslut niva-'+esc(r.niva)+(beslutValt===r.id?' vald':'')+'" data-id="'+esc(r.id)+'"><div class="huvud">'+niva+'<span class="chip">'+esc(KALLA[r.kalla]||r.kalla)+'</span>'
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')
  +'<span class="nar">'+esc(tid(r.skapad_at))+(r.forfaller_at?' · förfaller '+esc(tid(r.forfaller_at)):'')+'</span></div><div class="kropp"><h2>'+esc(klar.rubrik)+'</h2>'
  +beslutSammanHtml({...r,beskrivning:klar.varfor||r.beskrivning})+(r.belopp_sek!=null?'<p class="dampad">Belopp: <span class="num">'+kr(r.belopp_sek)+'</span></p>':'');
 if(r.kalla==='agarbeslut'){
  const vid=beslutVid.get(r.id)||{},baslinje=beslutBaslinje.has(r.id),olast=baslinje&&!beslutRapportLast.has(r.id),okand=beslutOlast.has(r.id);
  h+=(vid.detaljer?'<div data-avsikt-fulltext style="white-space:pre-wrap">'+esc(vid.detaljer)+'</div>':'');
  h+=(klar.rek?'<p class="beslut-rek"><b>Zeus rekommenderar:</b> '+esc(klar.rek)+'</p>':'')
   +(vid.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(klar.ja||vid.ja)+'</p>':'')+(vid.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(klar.nej||vid.nej)+'</p>':'')
   +(baslinje?'<div class="baslinje-rapport"><p class="dampad">Frågan är förkortad. Läs hela rapporten med filcitaten innan du svarar'
     +(olast?'; Proceed (Ja) släpps när den är läst.':'.')+'</p><div class="rad"><button type="button" data-baslinje-rapport>Hela rapporten med filcitat →</button></div></div>':'')
   +(okand?'<p class="dampad" role="alert">Frågans uppgifter kunde inte läsas, så det syns inte om den är en baslinje. Ja är spärrat tills sidan har lästs om; Nej går.</p>':'')
   +'<label class="dampad" for="k-'+esc(r.id)+'">Kommentar (valfri)</label><textarea id="k-'+esc(r.id)+'" maxlength="1000"></textarea>'
   +'<div class="rad"><button type="button" class="ja" data-svar="ja"'+(okand?' disabled title="Frågan kunde inte läsas; uppdatera sidan"':olast?' disabled title="Läs hela rapporten först"':'')+'>Ja</button>'
   +(beslutStanna.has(r.id)?'<button type="button" data-svar="ja" data-stanna="1">Ja, och stanna efter denna del</button>':'')
   +'<button type="button" class="nej" data-svar="nej">Nej</button>'+'<button type="button" class="detalj-knapp" data-beslut-detalj>Detaljer →</button>'+'<span class="dampad" role="status"></span></div>';
 }else if(r.kalla==='produktforslag'){
  // Förslagets innehåll och svar (67b-forslag-i-beslut.js).
  h+=fibKropp(r);
 }else if(levBeslutKropp(r)!==null){
  // Beställningar, eskaleringar och godkännanden har ingen Detaljer-knapp; är texten förkortad får kortet en, så att
  // hela texten alltid går att nå.
  h+=levBeslutKropp(r)+(r.beskrivning&&beslutSammanfattning(r.beskrivning).kortad?'<div class="rad"><button type="button" class="detalj-knapp" data-beslut-detalj>Detaljer →</button></div>':'');
 }else{
  const cellStyr=r.kalla==='leveranssteg'&&UUID_RE.test(r.project_id||'');
  // En idé i kön har idéns id som radens id (zeus_beslutsko, 192: select 'ide', i.ide_id). Länken pekar på just den
  // idén, och data-ide-oppna låter Idéer-sidan öppna den utan sidbyte: där ändras inte adressen av en ren #ideer,
  // så klicket gjorde ingenting (Tobias 2026-11-26).
  const ideId=r.kalla==='ide'&&UUID_RE.test(r.id||'')?String(r.id).toLowerCase():'';
  const plats=cellStyr?'#projekt/'+r.project_id+'/styrning':ideId?'#ideer/'+ideId:GAMMAL_PLATS[r.kalla];
  h+='<div class="rad"><a href="'+esc(plats)+'"'+(ideId?' data-ide-oppna="'+esc(ideId)+'"':'')+'>'+(cellStyr?'Öppna projektets styrning':plats.startsWith('/')?'Svara i nuvarande sida':'Öppna idén')+' →</a>'+'<button type="button" class="detalj-knapp" data-beslut-detalj>Detaljer →</button>'+'</div>';
 }
 return h+'</div></article>';
}
// Inkorgen (Tobias 2026-12-19, "likt PandaOS", steg 3): en kort lista till vänster med alla frågor i köns ordning,
// korten till höger som förut. Listan bara pekar: ett klick tar fram och markerar kortet, och svaret ges på kortet
// med samma spärrar (svaraBeslut). Inget kort döljs. Med en fråga, eller på smal skärm, visas bara korten.
function beslutIndexHtml(rader){
 if(rader.length<2)return '';
 return '<nav class="beslut-index" aria-label="Frågor som väntar"><p class="beslut-index-rubrik">'+esc(String(rader.length))+' frågor väntar</p><ol>'
  +rader.map(r=>{
   const klar=beslutKlartext(r,(beslutVid.get(r.id)||{}).rad),vald=beslutValt===r.id;
   return '<li><button type="button" class="beslut-index-rad niva-'+esc(r.niva)+'" data-beslut-ga="'+esc(r.id)+'"'+(vald?' aria-current="true"':'')+'>'
    +'<span class="beslut-index-titel">'+esc(klar.rubrik)+'</span>'
    +'<span class="beslut-index-meta">'+esc(r.niva==='projekt'?(r.projekt?String(r.projekt).split(':')[0]:'Projekt'):'Zeus')+' · '+esc(KALLA[r.kalla]||r.kalla)
    +(r.skapad_at?' · '+esc(tid(r.skapad_at)):'')+(r.prioritet==='hog'?' · <b>hög</b>':'')+'</span></button></li>';
  }).join('')+'</ol></nav>';
}
function gaTillBeslut(id){
 const vy=$('vy'),kort=[...(vy?.querySelectorAll?.('.beslut-lista .beslut')||[])].find(k=>k.dataset.id===id);
 if(!kort)return false;
 beslutValt=id;
 vy.querySelectorAll('.beslut-lista .beslut.vald').forEach(k=>k.classList.remove('vald'));
 kort.classList.add('vald');
 vy.querySelectorAll('[data-beslut-ga]').forEach(b=>{if(b.dataset.beslutGa===id)b.setAttribute('aria-current','true');else b.removeAttribute('aria-current');});
 kort.scrollIntoView?.({block:'start',behavior:globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'});
 const h=kort.querySelector('h2');if(h){h.setAttribute('tabindex','-1');h.focus?.({preventScroll:true});}
 return true;
}
function ritaBeslut(){
 const rader=sorteraKo(beslutRader).filter(r=>beslutFilter==='alla'||r.niva===beslutFilter);
 const n=v=>beslutRader.filter(r=>v==='alla'||r.niva===v).length;
 let h='<div class="filter" role="tablist" aria-label="Filtrera">'+[['alla','Alla'],['projekt','Projekt'],['zeus','Zeus']].map(([v,t])=>'<button type="button" role="tab" data-filter="'+v+'" aria-selected="'+(beslutFilter===v)+'">'+t+' · '+n(v)+'</button>').join('')+'</div>';
 h+='<p class="dampad" role="status" id="beslutStatus"></p>'+(beslutFilter!=='zeus'?fibFelHtml()+fibFragorHtml():'')+pcNotisHtml();
 if(beslutFilter!=='projekt')h+=larmAllaHtml();
 h+=rader.length?'<div class="beslut-inkorg'+(rader.length>1?' med-index':'')+'">'+beslutIndexHtml(rader)+'<div class="beslut-lista">'+rader.map(beslutKort).join('')+'</div></div>':beslutFilter!=='zeus'&&(fibData.fel||fibData.fragor.length)?'':'<div class="tom">Inget '+(beslutFilter==='zeus'?'från Zeus':beslutFilter==='projekt'?'från projekten':'')+' väntar på dig.</div>';
 if(beslutFilter!=='projekt')h+=ritaLevBestallningar();
 h+=mcLadaSkal();
 $('vy').innerHTML=h;
 alUppdatera();
}
// Ett svar kan ges i Beslut eller direkt på projektsidan: läs om den vy där det gavs.
async function beslutLasOm(){
 if(aktuellRutt?.id==='projektsida'&&typeof vyProjektsida==='function')await vyProjektsida(valtProjekt,aktuellDetalj);
 else if(aktuellRutt?.id==='idag')await vyIdag();
 else if(aktuellRutt?.id==='bygguppdrag')await vyBygguppdrag();
 else if(aktuellRutt?.id==='projekt/underlag')await vyProjektUnderlag(valtProjekt);else await vyBeslut();
}
async function vyBeslut(){
 // Bara den senaste läsningen, och bara medan Beslutskön visas, får rita vyn eller ändra beslutsantalet (Qodo på #775).
 const nr=sekvNy('beslut'),aktuell=()=>sekvAktuell('beslut',nr)&&!(aktuellRutt&&aktuellRutt.id!=='beslut');
 try{const [dbKo,lev,fib]=await Promise.all([lasBeslutsko(),lasLevData(),fibLas()]);const ko=fibKo(dbKo,fib);const info=await lasStannaIds(ko);if(!aktuell())return;beslutStanna=info.stanna;beslutVid=info.vid;beslutLarm=info.larm;beslutBaslinje=info.baslinje;beslutOlast=info.olast;beslutRader=ko;levData=lev;fibData=fib;pcNotisKo(dbKo);ritaBeslut();}catch(e){if(!aktuell())return;alUppdatera();$('vy').innerHTML=felRuta(e);}
}
// Detaljlådan (F2): allt kön och ägarbeslutet vet om raden, inget annat. Frågans hela text står bara här (kortet
// visar en sammanfattning), med radbrytningarna kvar. Svar ges på kortet, inte i lådan.
const PRIO_TEXT={hog:'Hög',normal:'Normal',lag:'Låg'};
function beslutDetaljHtml(r){
 const vid=beslutVid.get(r.id)||{},klar=beslutKlartext(r,vid.rad),f=(l,v)=>'<div class="cockpit-stat"><div class="l">'+esc(l)+'</div><div class="v">'+v+'</div></div>';
 let h='<div class="cockpit-statrad">'+f('Nivå',esc(r.niva==='projekt'?'Projekt':'Zeus · systemet'))+f('Källa',esc(KALLA[r.kalla]||r.kalla))
  +f('Prioritet',esc(PRIO_TEXT[r.prioritet]||r.prioritet||'–'))+f('Ställd',esc(tid(r.skapad_at)||'–'))
  +(r.forfaller_at?f('Förfaller',esc(tid(r.forfaller_at))):'')+(r.belopp_sek!=null?f('Belopp',esc(kr(r.belopp_sek))):'')+'</div>';
 if(r.projekt)h+='<div class="cockpit-sektion">Projekt</div><p>'+esc(r.projekt)+'</p>';
 h+=beslutKlartextDetaljHtml(klar);
 h+='<div class="cockpit-sektion">Frågan i originaltext</div><p><b>'+esc(r.rubrik)+'</b></p>'+(r.beskrivning?'<p class="dampad beslut-fulltext">'+esc(r.beskrivning)+'</p>':'')
  +(vid.rad&&typeof vid.rad.rekommendation==='string'&&vid.rad.rekommendation.trim()?'<p class="dampad"><b>Rekommendation:</b> '+esc(vid.rad.rekommendation.trim())+'</p>':'');
 // 327 L-a: byggplanens fråga (230/327). Databasen skriver rubriken och texten fram till "Motivering:" (med en
 // inledande OBS-rad när repot inte lästes); motiveringen och delarnas titlar är modellens text och kan likna en OBS-rad.
 if(vid.byggplan)h+='<p class="dampad" data-byggplan-kalla>Bara rubriken och början kommer från databasen: en första OBS-rad om repot (när repot inte lästes) och "Zeus föreslår … kr.". Texten efter "Motivering:" och delarnas titlar är modellens förslag; en OBS-rad där är inte databasens markering.</p>';
 if(vid.ja||vid.nej)h+='<div class="cockpit-sektion">Vad svaret betyder</div><div class="lada-vid">'
  +(vid.ja?'<p class="vid-ja"><b>Ja betyder:</b> '+esc(vid.ja)+'</p>':'')+(vid.nej?'<p class="vid-nej"><b>Nej betyder:</b> '+esc(vid.nej)+'</p>':'')+'</div>';
 if(beslutStanna.has(r.id))h+='<p class="dampad">Du kan också svara Ja, och stanna efter denna del: projektet pausas vid nästa säkra punkt innan svaret sparas.</p>';
 h+='<div class="cockpit-sektion">Svar</div><p class="dampad">'+(r.kalla==='agarbeslut'?'Svara med knapparna på kortet. Svaret sparas med '+esc(r.svar||'zeus_agarbeslut_svara')+'.':'Den här typen besvaras där länken på kortet leder.')+'</p>'
  +(UUID_RE.test(r.project_id||'')?'<p><a href="#projekt/'+esc(r.project_id)+'/styrning">Öppna projektets styrning →</a></p>':'')
  +'<p class="dampad num">ID '+esc(String(r.id).slice(0,8))+'…</p>';
 return h;
}
// Baslinjens fält med svenska namn; okända fält visas med sitt namn, så att inget i rapporten döljs.
const BASLINJE_FALT={projektets_namn:'Projektets namn',primart_syfte:'Primärt syfte',teknisk_stack:'Teknisk stack',
 nuvarande_status:'Nuvarande status',procent:'Procent',fas:'Fas',saknas:'Saknas',risker:'Risker och brister',
 buggar_och_arkitektur:'Buggar och arkitektur',integration:'Integration',typ:'Typ',kritiska_steg:'Kritiska steg',
 funktionsonskemal:'Funktionsönskemål',action_plan:'Zeus Action Plan',nulage:'Nuläget (as-is)',finns:'Finns',
 anvandare_marknad:'Användare och marknad',kostnader:'Kostnader',hinder_for_intakt:'Hinder för intäkt',
 mal_och_beslut:'Mål och beslut i filerna',provat_eller_avvisat:'Provat eller avvisat',oppna_fragor:'Öppna frågor',
 intaktsmodell:'Intäktsmodell',vem_betalar:'Vem betalar',for_vad:'För vad',pris_ungefar:'Pris ungefär',kalla:'Källa',
 intakt_3m_sek:'Intäktsmål 3 mån (kr)',intakt_12m_sek:'Intäktsmål 12 mån (kr)',mal_kommentar:'Kommentar till målet',
 malkund:'Målkund',aldrig:'Får aldrig hända',karaktar:'Karaktär',agarens_direktiv:'Ägarens direktiv',agarens_ord:'Ägarens ord',
 nr:'Steg',steg:'Steg',flyttar:'Flyttar',utfall:'Utfall',kraver:'Kräver steg'};
function baslinjeVarde(v){
 if(v===null||v===undefined||v==='')return '<span class="dampad">–</span>';
 if(Array.isArray(v))return v.length?'<ul>'+v.map(x=>'<li>'+baslinjeVarde(x)+'</li>').join('')+'</ul>':'<span class="dampad">inget</span>';
 if(typeof v!=='object')return esc(String(v));
 let h=typeof v.text==='string'||typeof v.text==='number'?'<p>'+esc(String(v.text))+'</p>':'';
 if(Array.isArray(v.kallor)&&v.kallor.length)h+='<ul class="baslinje-citat">'+v.kallor.map(k=>'<li><code>'+esc(k&&k.sokvag)+'</code>: «'+esc(k&&k.citat)+'»</li>').join('')+'</ul>';
 const rest=Object.keys(v).filter(k=>k!=='text'&&k!=='kallor');
 if(rest.length)h+='<dl class="baslinje-falt">'+rest.map(k=>'<dt>'+esc(BASLINJE_FALT[k]||k)+'</dt><dd>'+baslinjeVarde(v[k])+'</dd>').join('')+'</dl>';
 return h||'<span class="dampad">–</span>';
}
// Hela rapporten: framtidsbilden, gapet, rapporten med varje påstående och dess filcitat, och databasens intäkt.
function baslinjeRapportHtml(a){
 const rap=a.rapport&&typeof a.rapport==='object'?a.rapport:{};
 if(rap.format==='kort_v1')return baslinjeKortHtml(a,rap);
 let h='<p class="dampad">Baslinje '+esc(String(a.analys_id||'').slice(0,8))+'… · version '+esc(a.version)+' · omgång '+esc(a.omgang)
  +' · '+esc(a.citat)+' prövade filcitat'+(a.projekt?' · '+esc(a.projekt):'')+'</p>';
 h+='<div class="cockpit-sektion">Framtidsbild (förslag)</div>'+baslinjeVarde(a.framtid);
 h+='<div class="cockpit-sektion">Gapet as-is → future state</div>'+baslinjeVarde(a.gap);
 h+='<div class="cockpit-sektion">⚡ Zeus Project Baseline Report v'+esc(a.version)+'</div>';
 if(rap.format==='markdown'){
  h+='<pre class="baslinje-md">'+esc(rap.text)+'</pre>';
  if(Array.isArray(rap.action_plan))h+='<div class="cockpit-sektion">Zeus Action Plan</div>'+baslinjeVarde(rap.action_plan);
 }else{
  h+=baslinjeVarde(Object.fromEntries(Object.entries(rap).filter(([k])=>k!=='format')));
 }
 return h+'<div class="cockpit-sektion">Intäkt (databasen)</div>'+baslinjeVarde(a.intakt_db);
}
function baslinjeKortHtml(a,r){
 const f=a.framtid||{},im=f.intaktsmodell||{};
 const sek=v=>typeof v==='number'?esc(String(v))+' kr':'Ej fastställt';
 const sektion=(rubrik,innehall)=>'<section class="kort-baslinje"><h3>'+rubrik+'</h3>'+innehall+'</section>';
 let h='<p><b>'+esc(r.projektets_namn||a.projekt||'Startunderlag')+'</b> · version '+esc(a.version)+'</p>';
 h+='<p class="dampad">Planeringen följer projektets mandat. Beslutsfrågan visar om projektet behöver Proceed före byggplanen. Detta är inget godkännande av publicering eller kundkontakt.</p>';
 const byggt=Array.isArray(r.nulage?.finns)?r.nulage.finns:[];
 h+=sektion('Vad är byggt?','<ul>'+byggt.map(x=>'<li>'+esc(x?.text||'')+'</li>').join('')+'</ul>');
 h+=sektion('Vad ska byggas härnäst?',baslinjeVarde(r.action_plan));
 h+=sektion('Vem är kunden?','<p>'+esc(f.malkund||'Okänt – kompletteras')+'</p>');
 h+=sektion('Hur tjänar projektet pengar?','<p>'+esc(im.vem_betalar||'Okänt – kompletteras')+' · '
  +esc(im.for_vad||'Okänt – kompletteras')+' · '+esc(im.pris_ungefar||'Okänt – kompletteras')+'</p>'
  +'<p>Intäktsmål: 3 månader '+sek(f.intakt_3m_sek)+', 12 månader '+sek(f.intakt_12m_sek)+'.</p>');
 h+=sektion('Vad behöver kompletteras?',baslinjeVarde(r.oppna_fragor));
 return h+baslinjeKostnadHtml(a.kostnad)+'<details><summary>Källor och stegens beroenden</summary>'+baslinjeVarde(r.nulage)
  +baslinjeVarde(a.gap)+'</details><p>Verifierad intäkt hämtas från databasen.</p>'+baslinjeVarde(a.intakt_db);
}
function baslinjeKostnadHtml(k){
 const sek=v=>typeof v==='number'&&Number.isFinite(v)?esc(v.toFixed(2))+' kr':'Ej bokfört';
 if(!k||typeof k!=='object')return '<p class="dampad">Rapportkostnad: uppgift saknas.</p>';
 return '<p>Rapportkostnad: modell '+sek(k.modell_sek)+', körning '+sek(k.actions_sek)+'. Summa '+sek(k.summa_sek)
  +'. Uppdragets budget '+sek(k.budget_sek)+'.</p>'
  +'<p class="dampad">Kostnaden läses från Växeln och körningarnas kvitton. Uppdragets egen bokföring: '
  +sek(k.uppdrag_bokford_sek)+'.</p>';
}
// Läser rapporten för frågan med ägarens session. Först när den har visats släpps Ja på kortet.
async function oppnaBaslinjeRapport(id){
 const r=beslutRader.find(x=>x.id===id);if(!r||!beslutBaslinje.has(id))return false;
 mcOppnaLada('Hela rapporten',r.rubrik,'<p class="dampad" role="status">Läser rapporten…</p>');
 const kropp=$('mcLadaKropp');
 let rad=null,fel='';
 try{
  const {data,error}=await sb.from('zeus_projekt_baslinje').select('analys_id,projekt,version,omgang,status,citat,rapport,framtid,gap,intakt_db,agarbeslut_id').eq('agarbeslut_id',id).limit(1);
  if(error)fel=String(error.message||'okänt fel');
  else rad=(Array.isArray(data)?data:[]).find(x=>x&&typeof x==='object'&&x.agarbeslut_id===id)||null;
 }catch{fel='svaret kom inte fram';}
 if(!rad){
  if(kropp)kropp.innerHTML='<p role="alert">Rapporten kunde inte läsas'+(fel?' ('+esc(fel)+')':'')+'. Proceed (Ja) släpps inte förrän den har lästs; Adjust (Nej) kan du svara ändå.</p>';
  return false;
 }
 if(rad.rapport?.format==='kort_v1'){
  try{
   const {data,error}=await sb.rpc('zeus_baslinje_kostnad_332',{p_analys:rad.analys_id});
   if(!error&&data&&typeof data==='object'&&!Array.isArray(data))rad.kostnad=data;
  }catch{/* En saknad kostnadsuppgift ändrar inte rapportens innehåll. */}
 }
 // Ja släpps bara när rapporten verkligen visas: samma låda sitter kvar i sidan och är öppen efter läsningen.
 if(!kropp||$('mcLadaKropp')!==kropp||!$('mcLada')?.classList?.contains?.('oppna'))return false;
 kropp.innerHTML=baslinjeRapportHtml(rad);
 beslutRapportLast.add(id);
 const ja=$('vy')?.querySelector?.('.beslut[data-id="'+id+'"] [data-svar="ja"]');
 if(ja){ja.disabled=false;ja.removeAttribute?.('title');}
 return true;
}
function oppnaBeslutDetalj(id){
 const r=beslutRader.find(x=>x.id===id);if(!r)return;
 mcOppnaLada(beslutKlartext(r,(beslutVid.get(r.id)||{}).rad).rubrik,(KALLA[r.kalla]||r.kalla)+' · '+(r.niva==='projekt'?'Projekt':'Zeus'),beslutDetaljHtml(r));
}
// Larmen som visas i kön just nu, i köns ordning.
function larmIKon(){const ids=new Set(beslutLarm);return sorteraKo(beslutRader).filter(r=>r.kalla==='agarbeslut'&&ids.has(r.id));}
function larmAllaHtml(){
 const larm=larmIKon();
 if(larm.length<2)return '';
 return '<section class="kort" id="larmAlla"><h2>'+larm.length+' larm om merge eller schemaändring utanför flödet</h2>'
  +'<p class="dampad">Ja betyder känt och godkänt i efterhand. Nej svarar du på varje larm för sig.</p>'
  +'<div class="rad"><button type="button" class="ja" data-larm-alla="1"'+(larmUpptagen?' disabled':'')+'>Ja till alla '+larm.length+' larm</button>'
  +'<span class="dampad" role="status" id="larmStatus"></span></div></section>';
}
// Svarar ja på larmen ett i taget; ett fel stoppar, och det som redan sparats står kvar. Ett anrop som kastar
// stoppar också, utan nytt försök: skrivningen kan redan ha skett, så det larmet visas som okänt.
async function svaraAllaLarm(){
 const larm=larmIKon(),s=$('larmStatus'),visa=t=>{if(s)s.textContent=t;};
 if(larmUpptagen||larm.length<2)return 0;
 if(!confirm('Svara ja på '+larm.length+' larm?\n\n'+larm.map(r=>'• '+r.rubrik).join('\n')+'\n\nJa betyder känt och godkänt i efterhand.'))return 0;
 larmUpptagen=true;
 const b=$('vy').querySelector?.('[data-larm-alla]');if(b)b.disabled=true;
 let klara=0;
 try{
  for(const r of larm){
   const args={p_id:r.id,p_svar:'ja',p_kommentar:null};
   if(!schemaCheck(V3_SCHEMAS.svara,args)){visa(klara+' av '+larm.length+' sparade; stannade vid '+r.rubrik+': svaret följer inte kontraktet.');return klara;}
   visa('Sparar '+(klara+1)+' av '+larm.length+'…');
   let error;
   try{({error}=await sb.rpc('zeus_agarbeslut_svara',args));}
   catch{visa(klara+' av '+larm.length+' bekräftade; okänt om '+r.rubrik+' sparades (svaret kom inte fram). Läs om kön innan du svarar igen.');return klara;}
   if(error){visa(klara+' av '+larm.length+' sparade; stannade vid '+r.rubrik+': '+String(error.message||'okänt fel').replace(/^zeus_spärr:\s*/,''));return klara;}
   klara++;
  }
 }finally{larmUpptagen=false;if(b)b.disabled=false;}
 toast('Ja sparat på '+klara+' larm.');
 await vyBeslut();
 return klara;
}
// Spärrarna för ett svar på en ägarfråga. Beslutskön och Idag (66a-idag-beslut.js) använder samma två funktioner, så att
// ett svar från Idag aldrig kan gå förbi en spärr som gäller här. Tom text = svaret får skickas.
const beslutPausArgs=id=>{const r=beslutRader.find(x=>x.id===id);return r?{p_projekt:r.project_id,p_orsak:STANNA_ORSAK}:null;};
const beslutJaSparrat=id=>beslutOlast.has(id)||beslutBaslinje.has(id)&&!beslutRapportLast.has(id);
const BESLUT_PLAN_VARNING='Du svarar Ja. Planen byggs som den är, och din kommentar ändrar den inte. Vill du ha en ändrad plan: välj Avbryt och svara Nej med samma kommentar.';
// Ett ja startar planen som den är, och kommentaren läses först av nästa plan. Ett nej med kommentar ger en ny plan.
const beslutPlanVarning=(id,svar,kommentar)=>svar==='ja'&&!!kommentar&&!!beslutVid.get(id)?.byggplan;
function beslutHinder(id,svar,kommentar,stanna){
 if(svar==='ja'&&beslutOlast.has(id))return 'Frågan kunde inte läsas, så Ja är spärrat. Uppdatera sidan och försök igen. Inget svar skickades.';
 if(svar==='ja'&&beslutBaslinje.has(id)&&!beslutRapportLast.has(id))return 'Läs hela rapporten först (Hela rapporten med filcitat). Inget svar skickades.';
 if(!schemaCheck(V3_SCHEMAS.svara,{p_id:id,p_svar:svar,p_kommentar:kommentar}))return 'Svaret följer inte kontraktet (kommentaren får vara högst 1 000 tecken).';
 const pausArgs=stanna?beslutPausArgs(id):null;
 if(stanna&&(svar!=='ja'||!beslutStanna.has(id)||!pausArgs||!schemaCheck(V3_SCHEMAS.pausa,pausArgs)))return 'Projektet kunde inte pausas härifrån. Inget svar skickades.';
 return '';
}
// Skickar svaret. visa(text) får läget under tiden. Tom text tillbaka = sparat, annars felet.
// stanna: pausa projektet först; misslyckas pausen (utom när den redan är begärd) skickas inget ja.
async function beslutSkicka(id,svar,kommentar,stanna,visa=()=>{}){
 const rent=e=>String(e.message||'').replace(/^zeus_spärr:\s*/,'');
 if(stanna){
  visa('Pausar projektet efter denna del…');
  const p=await sb.rpc('zeus_projekt_pausa_checkpoint',beslutPausArgs(id));
  if(p.error&&!/pausas redan/.test(String(p.error.message||'')))return 'Pausen sparades inte, inget svar skickades: '+rent(p.error);
 }
 visa(stanna?'Projektet stannar efter denna del. Sparar ja…':'Sparar…');
 const {error}=await sb.rpc('zeus_agarbeslut_svara',{p_id:id,p_svar:svar,p_kommentar:kommentar});
 return error?(stanna?'Projektet stannar efter denna del, men svaret sparades inte: ':'Svaret sparades inte: ')+rent(error):'';
}
const beslutKvitto=(svar,stanna)=>stanna?'Ja sparat. Zeus verkställer och stannar efter denna del.':svar==='ja'?'Ja sparat. Zeus verkställer.':'Nej sparat.';
async function svaraBeslut(kort,svar,stanna){
 const id=kort.dataset.id,kommentar=kort.querySelector('textarea')?.value.trim()||null,status=kort.querySelector('[role="status"]');
 const hinder=beslutHinder(id,svar,kommentar,stanna);
 if(hinder){status.textContent=hinder;return;}
 if(beslutPlanVarning(id,svar,kommentar)&&!confirm(BESLUT_PLAN_VARNING)){status.textContent='Inget svar skickades. Svara Nej för att få en ändrad plan.';return;}
 kort.querySelectorAll('button').forEach(b=>b.disabled=true);
 const fel=await beslutSkicka(id,svar,kommentar,stanna,t=>{status.textContent=t;});
 if(fel){status.textContent=fel;kort.querySelectorAll('button').forEach(b=>{b.disabled=b.dataset?.svar==='ja'&&beslutJaSparrat(id);});return;}
 toast(beslutKvitto(svar,stanna));
 await beslutLasOm();
}
document.addEventListener('click',e=>{
 const f=e.target.closest?.('[data-filter]');if(f){beslutFilter=f.dataset.filter;ritaBeslut();return;}
 if(e.target.closest?.('[data-larm-alla]')){svaraAllaLarm();return;}
 const br=e.target.closest?.('[data-baslinje-rapport]');if(br){const kort=br.closest('.beslut');if(kort)oppnaBaslinjeRapport(kort.dataset.id);return;}
 const ga=e.target.closest?.('[data-beslut-ga]');if(ga){gaTillBeslut(ga.dataset.beslutGa);return;}
 const dk=e.target.closest?.('[data-beslut-detalj]');if(dk){const kort=dk.closest('.beslut');if(kort)oppnaBeslutDetalj(kort.dataset.id);return;}
 const s=e.target.closest?.('[data-svar]');if(s){const kort=s.closest('.beslut');if(kort)svaraBeslut(kort,s.dataset.svar,s.dataset.stanna==='1');}
});
