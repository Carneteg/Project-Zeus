// ---------- v3: sann status (Cockpit A, Tobias 2026-11-06) ----------
// Tre regler för hela sidan: (1) rörelse och "arbetar" bara när ett jobb verkligen körs och har en färsk
// livssignal, (2) okänt är okänt och aldrig noll eller tomt, (3) en källa som inte kan läsas visar "Källa
// otillgänglig" med senast kända data och deras ålder. Här ligger de delar som Cockpit, Hem och Ekonomi delar:
// livssignalerna för pågående jobb, färskheten per vy, sekvensnumren som stoppar sena svar och rutan för
// en otillgänglig källa.

// Ett jobb (agent_tasks i claimed/running eller en körning i zeus_trad_korningar) räknas som pågående bara om
// det har en livssignal yngre än LIVSSIGNAL_MAX_S: ett steg i agent_events, ett anrop i växeln för uppdraget
// eller köragentens puls (agent_workers.last_seen_at för den agent som tagit uppdraget). Molnets köragent
// nollställer sin puls efter varje körning (172), så i molnet är det stegen och anropen som är signalen.
const LIVSSIGNAL_MAX_S=600;
// Vyn räknas som inaktuell när senaste lyckade läsning är äldre än två missade läsningar (30 s-cykeln i 09-lasrytm).
const FARSK_MAX_S=60;
const JOBB_AKTIVA=['claimed','running'];
// pg_cron:s körningar (cron.job_run_details) kan inte läsas med ägarens inloggning, och ingen vy eller RPC
// visar dem. Schemaläggaren visas därför som okänd tills en sådan källa finns (uppföljning, kräver databasen).
const SCHEMA_OKAND_TEXT='pg_cron:s körningar går inte att läsa med ägarens inloggning; ingen vy visar dem ännu.';

// ---- sekvensnummer: ett sent svar ritar aldrig över ett nyare ----
const SEKV=new Map();
function sekvNy(k){const n=(SEKV.get(k)||0)+1;SEKV.set(k,n);return n;}
function sekvAktuell(k,n){return SEKV.get(k)===n;}

// ---- färskhet per vy ----
// SENAST_OK: senaste lyckade läsning per vy, med det som ritades. Används för åldern i statusraden och för
// "senast kända data" när källan blir otillgänglig.
const SENAST_OK=new Map();
function farskStampla(nyckel,html){SENAST_OK.set(nyckel,{tid:Date.now(),html:html??SENAST_OK.get(nyckel)?.html??''});}
function farskAlder(nyckel,nu=Date.now()){const s=SENAST_OK.get(nyckel);return s?Math.max(0,Math.floor((nu-s.tid)/1000)):null;}
function farskInaktuell(nyckel,nu=Date.now()){const a=farskAlder(nyckel,nu);return a===null||a>FARSK_MAX_S;}
function alderText(s){
 if(s===null||!Number.isFinite(s))return 'okänd ålder';
 if(s<60)return s+' s';if(s<3600)return Math.floor(s/60)+' min';if(s<86400)return Math.floor(s/3600)+' h';return Math.floor(s/86400)+' d';
}
function farskText(nyckel,nu=Date.now()){
 const a=farskAlder(nyckel,nu);
 if(a===null)return 'Inaktuellt · aldrig uppdaterad';
 return (a>FARSK_MAX_S?'Inaktuellt · ':'')+'uppdaterad för '+alderText(a)+' sedan';
}
// Ett element som visar färskheten: texten skrivs om varje sekund av klockan nedan.
function farskSpan(nyckel){return '<span class="farsk" data-farsk="'+esc(nyckel)+'" role="status">'+esc(farskText(nyckel))+'</span>';}
function farskTick(nu=Date.now()){
 if(typeof document.querySelectorAll!=='function')return;
 for(const el of document.querySelectorAll('[data-farsk]')){
  const k=el.getAttribute('data-farsk'),t=farskText(k,nu);
  if(el.textContent!==t)el.textContent=t;
  el.classList?.toggle?.('inaktuell',farskInaktuell(k,nu));
 }
 if(typeof ckArbetsTick==='function')ckArbetsTick();
 if(typeof znTick==='function')znTick(nu);
 // Cockpiten: när datan är inaktuell stannar alla arbetspulser (klassen stänger av animationerna i 04).
 const skal=typeof document.getElementById==='function'?document.getElementById('ckSkal'):null;
 skal?.classList?.toggle?.('ck-inaktuell',farskInaktuell('cockpit',nu)||!!(typeof ckFel!=='undefined'&&ckFel));
}
// Klockan visar bara åldern på det som lästes; den läser inget och hittar inte på något.
if(typeof setInterval==='function')setInterval(()=>{try{farskTick();}catch{}},1000);

// ---- en källa som inte kan läsas ----
// Visar felet, och den senast lyckade bilden av vyn med dess ålder. Finns ingen bild sägs det.
function kallaOtillganglig(nyckel,e){
 const s=SENAST_OK.get(nyckel),a=farskAlder(nyckel);
 const fel=String(e?.message||e||'Läsningen misslyckades');
 return '<div class="kalla-otillganglig" role="alert"><b>Källa otillgänglig.</b> '+esc(fel)+'. '
  +(s&&s.html?'Visar senast kända data från '+esc(tid(new Date(s.tid).toISOString()))+' ('+esc(alderText(a))+' gamla). Inget nedan är uppdaterat.':'Det finns inga tidigare data att visa; inget visas som tomt eller noll.')
  +' Zeus försöker igen vid nästa läsning.</div>'
  +(s&&s.html?'<div class="inaktuell-data" aria-label="Senast kända data">'+s.html+'</div>':'');
}

// ---- livssignaler för pågående jobb ----
const jobbArUppdrag=t=>!!t&&typeof t.id==='string'&&typeof t.status==='string'&&(t.claimed_by==null||typeof t.claimed_by==='string')
 &&(t.board_project_id==null||typeof t.board_project_id==='string')&&(t.projekt_id==null||typeof t.projekt_id==='string');
async function jobbLasTabell(q,namn){const {data,error}=await q;if(error||!Array.isArray(data))throw new Error(namn+' kunde inte läsas');return data;}
// Läser uppdragen som körs och deras senaste signaler. extraIds: uppdrag som andra källor säger pågår
// (körningarna i zeus_trad_korningar). vaxel: växelns senaste rader, redan lästa (task_id, created_at, updated_at).
// Svar: {fel, uppdrag, signal: Map(task_id -> ms), farska: Set(task_id), projekt: Set(project_id)}.
// Kan uppdragen inte läsas är fel satt och antalet okänt; kan bara signalerna inte läsas räknas inget som färskt.
async function lasJobbLage(extraIds=[],vaxel=[],nu=Date.now()){
 const ut={extra:0,fel:null,signalFel:null,uppdrag:[],signal:new Map(),farska:new Set(),projekt:new Set(),utanSignal:0};
 try{
  const d=await jobbLasTabell(sb.from('agent_tasks').select('id,status,claimed_by,board_project_id,projekt_id').in('status',JOBB_AKTIVA).limit(200),'Uppdragen som körs');
  if(!d.every(jobbArUppdrag))throw new Error('Uppdragen som körs har oväntad form');
  ut.uppdrag=d.filter(t=>JOBB_AKTIVA.includes(t.status));
 }catch(e){ut.fel=String(e?.message||e);}
 const ids=[...new Set([...ut.uppdrag.map(t=>t.id),...extraIds.filter(x=>typeof x==='string')])];
 ut.extra=extraIds.filter(x=>typeof x==='string').length;
 const satt=(id,t)=>{const ms=Date.parse(t);if(id&&Number.isFinite(ms)&&ms>(ut.signal.get(id)||0))ut.signal.set(id,ms);};
 for(const r of vaxel||[])if(r&&r.task_id&&ids.includes(r.task_id)){satt(r.task_id,r.created_at);satt(r.task_id,r.updated_at);}
 if(ids.length){
  try{
   const [ev,w]=await Promise.all([
    jobbLasTabell(sb.from('agent_events').select('task_id,created_at').in('task_id',ids).order('created_at',{ascending:false}).limit(500),'Stegen'),
    jobbLasTabell(sb.from('agent_workers').select('id,name,last_seen_at'),'Köragenterna')]);
   for(const e of ev)if(e&&ids.includes(e.task_id))satt(e.task_id,e.created_at);
   const puls=new Map(w.filter(x=>x&&typeof x.id==='string').map(x=>[x.id,x.last_seen_at]));
   for(const t of ut.uppdrag)if(t.claimed_by&&puls.has(t.claimed_by)){const p=puls.get(t.claimed_by),ms=Date.parse(p);if(Number.isFinite(ms)&&ms>86400000)satt(t.id,p);}
  }catch(e){ut.signalFel=String(e?.message||e);}
 }
 for(const id of ids){const ms=ut.signal.get(id);if(ms&&!ut.signalFel&&(nu-ms)/1000<=LIVSSIGNAL_MAX_S)ut.farska.add(id);}
 for(const t of ut.uppdrag){
  if(ut.farska.has(t.id)){const p=t.board_project_id||t.projekt_id;if(p)ut.projekt.add(p);}
  else ut.utanSignal++;
 }
 return ut;
}
// Antal jobb som körs med färsk signal, eller null när det är okänt.
// Okänt (null) när uppdragen inte kan läsas, eller när uppdrag körs men deras signaler inte kan läsas:
// då går det inte att avgöra vilka som verkligen arbetar, och 0 vore fel.
function jobbAntal(j,extraFarska=0){
 if(!j||j.fel)return null;
 // Också när körningar i zeus_trad_korningar pekar på uppdrag: utan signaler går de inte att avgöra.
 if(j.signalFel&&(j.uppdrag.length||j.extra))return null;
 return j.uppdrag.filter(t=>j.farska.has(t.id)).length+extraFarska;
}
function jobbText(j,extraFarska=0){
 const n=jobbAntal(j,extraFarska);
 if(n===null)return j&&!j.fel?'Jobb: okänt ('+j.uppdrag.length+' körs enligt kön, signalerna kunde inte läsas)':'Jobb: okänt (källa otillgänglig)';
 return n+(n===1?' jobb körs':' jobb körs')+(j.utanSignal?' · '+j.utanSignal+' utan färsk signal':'')+(j.signalFel?' · signalerna kunde inte läsas':'');
}

// ---- kostnad ur anropsloggen ----
// Växelns faktiska kostnad per leverantör den här månaden (Stockholmstid). Används där budgetvyn saknar rad
// för leverantören: då visas loggens summa, aldrig 0. null när loggen inte kan läsas; partiell när fler rader
// finns än som lästes (summan är då ett minimum).
const LOGG_MAX=5000;
async function lasVaxelManad(){
 try{
  const g=ekGranser(ekNuManad());
  const {data,error}=await sb.from('zeus_vaxel_log').select('provider,kostnad_sek,status,created_at').gte('created_at',g.start).lt('created_at',g.slut).limit(LOGG_MAX);
  if(error||!Array.isArray(data))return null;
  const per=new Map();
  for(const r of data){
   if(!r||typeof r.provider!=='string'||r.status==='reserverad')continue;
   const n=Number(r.kostnad_sek);if(!Number.isFinite(n))continue;
   const x=per.get(r.provider)||{summa:0,anrop:0};x.summa+=n;x.anrop++;per.set(r.provider,x);
  }
  return {per,partiell:data.length>=LOGG_MAX};
 }catch{return null;}
}
// Kostnaden för en leverantör: budgetvyns förbrukning när raden finns, annars loggens summa.
// {belopp: tal eller null (okänt), kalla: 'budget' | 'logg' | 'okand', minst: bool}
function levKostnad(p,budget,logg){
 if(Object.hasOwn(budget,p))return {belopp:budget[p],kalla:'budget',minst:false};
 if(!logg)return {belopp:null,kalla:'okand',minst:false};
 const x=logg.per.get(p);
 return {belopp:x?x.summa:0,kalla:'logg',minst:!!logg.partiell};
}

// ---- urval: arkiverade och avvecklade celler ----
// Ett projekt som är dödat eller vars fas är Avvecklat/Arkiverat döljs som standard; en knapp visar dem.
const arArkiverad=p=>!!p&&(p.status==='dödad'||p.projekt_status==='dödad'||/^(avveckl|arkiv)/i.test(String(p.fas??p.phase??'').trim()));

// ---- Mottaget: det som tagits emot men ännu inte är ett projekt ----
// Två befintliga vyer, inget nytt: idéer som analyseras, väntar på godkännande eller är godkända utan projekt
// (zeus_ide_status) och underlag som analyseras eller är ofullständiga (zeus_ide_underlag_status). Underlag som
// redan blivit en idé räknas som idén; misslyckade underlag och avslagna idéer ligger i Arkiv.
// Uppföljning: en enda källa för intaget (migration 254, zeus_intag) ersätter de två läsningarna här.
const MOTTAGET_MAX=200;
const MOTTAGET_IDE={analys:'Analyseras',vantar_godkannande:'Väntar på ditt godkännande',godkand:'Godkänd, projektet skapas'};
const MOTTAGET_UNDERLAG={analyseras:'Underlaget analyseras',ofullstandigt:'Underlaget är ofullständigt'};
async function lasMottaget(){
 const ut={rader:[],fel:[],partiell:false};
 const [ideer,underlag]=await Promise.all([
  // 237:s importer är redan projekt och har ett annat kortformat. De läses i Portfölj,
  // inte som nya idékort. Avgränsa före kontraktsvalidering och radgräns.
  lasVy('zeus_ide_status',IDE_V3.rad,q=>q.neq('kalla','import').order('created_at',{ascending:false}).limit(MOTTAGET_MAX)).catch(()=>null),
  lasVy('zeus_ide_underlag_status',IDE_V3.underlag,q=>q.order('created_at',{ascending:false}).limit(MOTTAGET_MAX)).catch(()=>null)]);
 // Fler rader än gränsen: listan är ofullständig och talet ett minimum.
 ut.partiell=(ideer||[]).length>=MOTTAGET_MAX||(underlag||[]).length>=MOTTAGET_MAX;
 if(ideer===null)ut.fel.push('zeus_ide_status');
 if(underlag===null)ut.fel.push('zeus_ide_underlag_status');
 for(const r of ideer||[])if(Object.hasOwn(MOTTAGET_IDE,r.status)&&!r.project_id)
  ut.rader.push({typ:'Idé',titel:r.titel,lage:MOTTAGET_IDE[r.status],tid:r.updated_at||r.created_at,vantar:r.status==='vantar_godkannande'});
 for(const u of underlag||[])if(Object.hasOwn(MOTTAGET_UNDERLAG,u.lage)&&!u.ide_id)
  ut.rader.push({typ:'Underlag',titel:u.filnamn,lage:MOTTAGET_UNDERLAG[u.lage]+(u.lage==='ofullstandigt'&&Array.isArray(u.saknas)&&u.saknas.length?' · saknar '+u.saknas.slice(0,3).join(', '):''),tid:u.updated_at||u.created_at,vantar:u.lage==='ofullstandigt'});
 ut.rader.sort((a,b)=>String(b.tid).localeCompare(String(a.tid)));
 return ut;
}
// Kort lista för Cockpit och Portfölj. Okänd källa sägs; tom lista sägs som tom först när båda kunde läsas.
function mottagetHtml(m,{rubrik='Mottaget · inte projekt än',max=12}={}){
 if(!m)return '';
 const fel=m.fel.length?'<p class="kalla-otillganglig" role="alert"><b>Källa otillgänglig:</b> '+esc(m.fel.join(', '))+'. Det mottagna kan vara fler än som visas.</p>':'';
 const lista=m.rader.slice(0,max);
 return '<section class="kort mottaget" aria-label="Mottaget"><h2>'+esc(rubrik)+' <span class="num">'+(m.fel.length?(m.rader.length?'minst '+m.rader.length:'okänt'):m.partiell?'minst '+m.rader.length:m.rader.length)+'</span></h2>'
  +'<p class="dampad">Tagits emot men är inte registrerat som projekt. Källor: zeus_ide_status och zeus_ide_underlag_status. Öppnas i <a href="#ideer">Idéer</a>.</p>'+fel
  +(lista.length?'<ul class="mottaget-lista">'+lista.map(x=>'<li><span class="chip'+(x.vantar?' du':'')+'">'+esc(x.typ)+'</span> <b>'+esc(x.titel)+'</b> <span class="dampad">'+esc(x.lage)+' · '+esc(tid(x.tid))+'</span></li>').join('')+'</ul>'
   +(m.rader.length>lista.length?'<p class="dampad"><a href="#ideer">+'+(m.rader.length-lista.length)+' till i Idéer →</a></p>':'')
   :m.fel.length?'':'<p class="dampad">Inget mottaget väntar på att bli ett projekt.</p>')
  +'</section>';
}
