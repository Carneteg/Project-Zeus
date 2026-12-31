// Samma Cockpit, tre skilda väntelägen. Endast läsning och länkar till befintliga
// åtgärder; aldrig mandat, ja-svar, merge eller en ny klientväg till serverrollen.
const CK_ATGARD_MAX=500,CK_ATGARD_FARSK_MS=75*60000;
let ckAtgardData=null,ckAtgardEpoch=0,ckAtgardRead=0,ckAtgardLastSig='';
const ckAtgardSha=v=>typeof v==='string'&&/^[0-9a-f]{40}$/.test(v);
const ckAtgardUUID=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
function ckAtgardLank(v,pr,typ='pr',sha=''){
 const bas='https://github.com/Carneteg/Project-Zeus/';
 if(typ==='ci')return ckAtgardSha(sha)&&v===bas+'commit/'+sha+'/checks'?v:null;
 if(typ==='review')return new RegExp('^https://github\\.com/Carneteg/Project-Zeus/pull/'+pr+'#pullrequestreview-[0-9]+$').test(v||'')?v:null;
 return v===bas+'pull/'+pr?v:null;
}
function ckAtgardMeta(m){
 return !!m&&m.version===1&&Number.isInteger(m.pr)&&m.pr>0&&ckAtgardSha(m.head_sha)
  &&['nu','vantar','kommande','lost'].includes(m.grupp)&&typeof m.kallor_ok==='boolean'
  &&typeof m.redo==='boolean'&&['gron','rod','kor','okand'].includes(m.ci)
  &&['klar','saknas','fynd','okand'].includes(m.granskning)
  &&['oppen','mergad','stangd'].includes(m.pr_lage)
  &&typeof m.resultat_verifierat==='boolean'&&typeof m.giltigt_ja==='boolean'
  &&['ansvarig','blockerare','konsekvens','nasta'].every(k=>typeof m[k]==='string')
  &&!!ckAtgardLank(m.lank,m.pr)&&!!ckAtgardLank(m.ci_url,m.pr,'ci',m.head_sha)
  &&(m.granskning!=='klar'||!!ckAtgardLank(m.granskning_url,m.pr,'review'))
  &&(m.beslut_id==null||ckAtgardUUID(m.beslut_id))&&Number.isFinite(Date.parse(m.kontrollerad_at));
}
// 308:s villkor för ägarens ärenden. Frågan väljer ansvarig agaren och öppen eller pågår; projektet och att
// underlagsvaktens ärenden (som Driftlarmen redan visar) inte räknas två gånger avgörs här.
function ckAgarArenden(rader){
 return (Array.isArray(rader)?rader:[]).filter(a=>a&&ckAtgardUUID(a.id)&&a.ansvarig==='agaren'&&a.kalla!=='underlag_vakt'
  &&['oppen','pagar'].includes(a.status)&&ckAtgardUUID(a.project_id)&&typeof a.rubrik==='string');
}
// Läs historiken med ett oföränderligt rad-ID. En uppdaterad tidpunkt ska inte flytta en rad mellan sidorna.
async function ckLasGranskningsunderlag(sluttid){
 const rader=[];
 let efter='';
 while(Date.now()<sluttid){
  let fraga=sb.from('zeus_arende').select('id,pr_nummer,status,underlag,uppdaterad_at')
   .eq('kalla','cockpit_arbetslage').order('id',{ascending:true}).limit(CK_ATGARD_MAX);
  if(efter)fraga=fraga.gt('id',efter);
  const {data,error}=await fraga;
  if(Date.now()>=sluttid||error||!Array.isArray(data)||data.length>CK_ATGARD_MAX)throw new Error();
  for(const rad of data){
   if(!ckAtgardUUID(rad?.id)||rad.id<=efter)throw new Error();
   // PostgREST kan utelämna nollfraktionen. Spara PostgreSQL:s mikrosekunder utanför JS Date.
   const tid=/^([^.]+)(?:\.(\d{1,6}))?(Z|[+-]\d{2}:\d{2})$/.exec(rad.uppdaterad_at);
   const helTid=tid?Date.parse(tid[1]+tid[3]):NaN;
   if(!Number.isFinite(helTid))throw new Error();
   const mikro=Number((tid[2]||'').padEnd(6,'0'));
   efter=rad.id;
   rader.push({rad,helTid,mikro});
  }
  // Som vid den tidigare läsningen avgör uppdateringstiden om två underlag har samma kontrolltid.
  if(data.length<CK_ATGARD_MAX){
   rader.sort((a,b)=>b.helTid-a.helTid||b.mikro-a.mikro);
   return {data:rader.map(x=>x.rad)};
  }
 }
 throw new Error();
}
async function ckLasAtgardUnderlag(timeoutMs=20000){
 const read=async(name,query,valid,max=CK_ATGARD_MAX)=>{
  let timer;
  try{const {data,error}=await Promise.race([query,new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error()),timeoutMs);})]);if(error||!Array.isArray(data)||data.length>max||!data.every(valid))throw new Error();return {data,fel:null};}
  catch{return {data:null,fel:name+' kunde inte läsas fullständigt'};}
  finally{clearTimeout(timer);}
 };
 const [arbete,arenden,svar,ko,larm,agar]=await Promise.all([
  read('Arbetsläget',sb.from('zeus_arbetslage').select('*').order('ordning').limit(CK_ATGARD_MAX+1),r=>r&&typeof r.nyckel==='string'&&['pr','steg'].includes(r.typ)&&typeof r.synkad_at==='string'&&typeof r.sak==='string'&&(r.typ!=='pr'||Number.isInteger(r.pr)&&r.pr>0&&['oppen','utkast','mergad','stangd'].includes(r.pr_lage)&&(ckAtgardSha(r.head_sha)||r.pr_lage==='mergad'&&r.head_sha==null))),
  read('Granskningsunderlaget',ckLasGranskningsunderlag(Date.now()+timeoutMs),r=>ckAtgardMeta(r.underlag),Infinity),
  read('Tidigare godkännanden',sb.from('zeus_agarbeslut').select('id,typ,pr_nummer,status,bunt,fragat_av,vid_ja,vid_nej,besvarad_at').in('status',['vantar','ja']).limit(CK_ATGARD_MAX+1),r=>r&&ckAtgardUUID(r.id)&&['vantar','ja'].includes(r.status)),
  read('Beslutskön',sb.from('zeus_beslutsko').select('*').order('skapad_at',{ascending:false}).limit(CK_ATGARD_MAX+1),r=>r&&ckAtgardUUID(r.id)&&typeof r.kalla==='string'&&typeof r.rubrik==='string'),
  // 306: öppna larm om att ett projekts repo inte kan läsas. Bara rubrik, hinder och antal försök läses ur underlaget.
  read('Driftlarmen',sb.from('zeus_arende').select('id,rubrik,status,senast_sedd_at,hinder:underlag->>hinder,forsok:underlag->>attempts').eq('kalla','underlag_vakt').in('status',['oppen','pagar']).order('senast_sedd_at',{ascending:false}).limit(CK_ATGARD_MAX+1),r=>r&&ckAtgardUUID(r.id)&&typeof r.rubrik==='string'&&['oppen','pagar'].includes(r.status))
,
  // Codex på #815: ägarens öppna ärenden med samma urval som 308:s vantar_pa_dig (kalla arende): ansvarig agaren, öppen
  // eller pågår, knutna till ett projekt. Underlagsvaktens ärenden läses ovan, så de tas inte med här (inga dubbletter).
  // 269:s speglade frågor (bunt utredning269:<id> som väntar) står i beslutskön och filtreras bort i bilden.
  read('Ägarens ärenden',sb.from('zeus_arende').select('id,kalla,ansvarig,status,rubrik,nasta_atgard,project_id,skapad_at,senast_sedd_at').eq('ansvarig','agaren').in('status',['oppen','pagar']).order('skapad_at',{ascending:true}).limit(CK_ATGARD_MAX+1),r=>r&&ckAtgardUUID(r.id))
 ]);
 return {arbete,arenden,svar,ko,larm,agar,lastAt:Date.now()};
}
// Ko är originalvyns lästa beslutskö. Den jämförs med fulla ägarsvar och
// arbetsläget: ett tomt lyckat svar och ett läsfel är olika fakta.
function ckAtgardsbild(d,snapshot,now=Date.now()){
 const grupper={nu:[],vantar:[],kommande:[],lost:[]},fel=[];
 const ko=snapshot?.ko&&!snapshot.ko.fel&&Array.isArray(snapshot.ko.data)?snapshot.ko.data:null;
 // Bara en källa som verkligen inte kunde läsas är ett läsfel (Tobias skärmbild 2026-12-07: tre kort sa "Underlaget
 // kunde inte läsas" fast underlaget fanns). En äldre men läst avstämning är inaktuell: det sägs för sig och ändrar
 // varken korten eller antalen.
 const felKalla=new Set();
 for(const name of ['arbete','arenden','svar','ko','larm','agar'])if(!snapshot?.[name]||snapshot[name].fel||!Array.isArray(snapshot[name].data)){fel.push(snapshot?.[name]?.fel||name+' saknar underlag');felKalla.add(name);}
 const inaktuell=!!snapshot&&(!Number.isFinite(snapshot.lastAt)||snapshot.lastAt>now||now-snapshot.lastAt>60000);
 const arbete=snapshot?.arbete?.data||[],arenden=snapshot?.arenden?.data||[],svar=snapshot?.svar?.data||[];
 const koIds=new Set((ko||[]).map(b=>b.id)),brukade=new Set(),avslutadePr=new Set(),perPr=new Map();
 for(const a of arenden){const m=a.underlag;if(!ckAtgardMeta(m))continue;const old=perPr.get(m.pr);if(!old||Date.parse(m.kontrollerad_at)>Date.parse(old.kontrollerad_at))perPr.set(m.pr,m);}
 for(const r of arbete.filter(x=>x.typ==='pr')){
  // Mergade och stängda PR:er visas inte i triage (Tobias 2026-11-24 flikar-överlämning).
  // Beslut_id måste ändå markeras brukat, annars dyker köposten upp igen (Gemini #1046).
  if(r.pr_lage==='mergad'||r.pr_lage==='stangd'){
   avslutadePr.add(r.pr);
   const mSkip=perPr.get(r.pr);if(mSkip?.beslut_id)brukade.add(mSkip.beslut_id);continue;
  }
  const m=perPr.get(r.pr),q=svar.find(a=>a.id===m?.beslut_id);
  const fresh=!!m&&m.head_sha===r.head_sha&&Date.parse(m.kontrollerad_at)<=now
   &&now-Date.parse(m.kontrollerad_at)<=CK_ATGARD_FARSK_MS;
  let grupp=m?.grupp||'kommande',blockerare=m?.blockerare||'Gransknings- och beslutsunderlag saknas';
  let ansvarig=m?.ansvarig||'Zeus',nasta=m?.nasta||'Zeus säkerställer versionsbundet underlag och stämmer av beslutskön.';
  let knapp=null,saknas=false;
  if(!fresh||fel.length){
   const kändVäntan=!m&&!fel.length&&r.lage==='vantar'&&/granskning/i.test(r.vantar_pa||'');
   // Öppna PR med inaktuellt underlag hör till Zeus-väntan, inte "kommande beslut".
   // Rader som bara säger att underlaget saknas döljs i HTML (Tobias 2026-11-24).
   grupp='vantar';
   blockerare=kändVäntan?r.vantar_pa+' · detaljerat underlag saknas':!fresh?'Underlaget saknas, är inaktuellt eller gäller en annan kodversion':'Källor kunde inte läsas fullständigt';
   ansvarig='Zeus';nasta='Läs om och verifiera källorna. Inget nytt svar krävs innan underlaget är klart.';
  }else if(grupp==='lost'){
   // lost = verifierad merge — döljs (mergade PR:er visas inte).
   if(m?.beslut_id)brukade.add(m.beslut_id);
   continue;
  }else if(grupp==='nu'){
   const exact=q?.bunt==='cockpit272:'+r.pr+':'+r.head_sha&&q.fragat_av==='cockpit_atgard'&&q.typ==='ovrigt';
   const approved=exact&&q.status==='ja'&&m.giltigt_ja;
   // 316 (Codex på #827): AI-granskning är frivillig, så "saknas" (ingen granskning gjord) är svarbart. "fynd" och
   // okända värden väntar (fail-closed).
   const ready=m.kallor_ok&&m.redo&&m.ci==='gron'&&(m.granskning==='klar'||m.granskning==='saknas')&&m.agare_kravs===true;
   if(!ready){grupp='vantar';blockerare='Nödvändiga kontroller är inte klara';ansvarig='Zeus';}
   else if(approved){knapp={text:'Öppna granskad PR · giltigt ja finns',url:m.lank};}
   else if(exact&&q.status==='vantar'&&koIds.has(q.id)){knapp={text:'Lägg in på GitHub',url:m.lank};nasta='Läs ändringen och lägg in den på GitHub. Inget svar behövs här.';}
   else{grupp='vantar';ansvarig='Zeus';saknas=true;blockerare='Saknat eller osynkat köärende';nasta='Zeus säkerställer ett svarbart kort eller verifierar tidigare godkännande. Inget antaget ja.';}
  }
  if(m?.beslut_id)brukade.add(m.beslut_id);
  grupper[grupp].push({id:'pr-'+r.pr,rubrik:'#'+r.pr+' · '+r.sak,ansvarig,blockerare,
   konsekvens:m?.konsekvens||'Leveransen väntar på verifierat underlag.',nasta,knapp,saknas,
   bevis:[{text:'PR #'+r.pr,url:ckAtgardLank(r.lank,r.pr)},
    {text:'Head '+(r.head_sha||'okänd'),url:m&&ckAtgardLank(m.ci_url,r.pr,'ci',r.head_sha)},
    {text:'CI '+(m?.ci||r.ci||'okänd'),url:m&&ckAtgardLank(m.ci_url,r.pr,'ci',r.head_sha)},
    {text:'Granskning '+(m?.granskning||'okänd'),url:m&&ckAtgardLank(m.granskning_url,r.pr,'review')}],
   tid:m?.kontrollerad_at||r.synkad_at,head:r.head_sha});
 }
 // Ägarsteg utan beslutskoppling syns inte i triage (Tobias 2026-11-19: brus).
 // Zeus kopplar dem i arbetsläget/beslutskön innan de blir svarbara.
 // Verkliga beslut utan PR behålls. En köpost för en PR utan arbetsrad får inte
 // bli tyst noll eller svarbar utan granskning: Zeus får ett avstämningsbehov.
 for(const b of ko||[]){
  if(brukade.has(b.id))continue;
  const q=svar.find(x=>x.id===b.id),pr=q?.pr_nummer;
  // Arbetsläget och själva mergefrågan räcker även när granskningshistoriken inte kunde läsas.
  if(b.kalla==='agarbeslut'&&q?.typ==='ovrigt'&&q.fragat_av==='cockpit_atgard'&&avslutadePr.has(pr)&&typeof q.bunt==='string'){
   const prefix='cockpit272:'+pr+':';
   if(q.bunt.startsWith(prefix)&&ckAtgardSha(q.bunt.slice(prefix.length)))continue;
  }
  if(['merge_vakt','ddl_vakt'].includes(q?.fragat_av))continue;
  const saknar=!!pr&&!arbete.some(r=>r.pr===pr)||b.kalla==='agarbeslut'&&!q;
  const prUtanKontroll=!!pr||b.kalla==='agarbeslut'&&(!q||q.typ==='merge_pr'||q.typ==='drift_migration');
  // Ett beslut i kön beror bara på ägarsvaren och arbetsläget. Ett läsfel i en annan källa (driftlarm, ärenden,
  // granskningshistorik) gör det inte okänt.
  const radFel=['svar','arbete'].filter(n=>felKalla.has(n));
  const grupp=radFel.length||prUtanKontroll?'kommande':'nu';
  grupper[grupp].push({id:'beslut-'+b.id,rubrik:b.rubrik||'Beslut',ansvarig:grupp==='nu'?'Du':'Zeus',
   blockerare:saknar?'Beslutets PR saknas i arbetsläget':prUtanKontroll?'Granskningsunderlaget är inte avstämt':radFel.length?'Underlaget kunde inte läsas ('+radFel.map(n=>({svar:'ägarsvaren',arbete:'arbetsläget'})[n]).join(', ')+')':'',
   konsekvens:b.beskrivning||'Beslutet väntar på handläggning.',nasta:grupp==='nu'?'Läs hela beslutsunderlaget och svara.':'Zeus stämmer av saknade kö- och arbetsrader innan du behöver svara.',
   knapp:grupp==='nu'?{text:'Öppna beslutet',url:'#idag'}:null,projectId:ckAtgardUUID(b.project_id)?b.project_id:null,saknas:saknar,bevis:[{text:'Beslut · '+b.id,url:'#idag'}],tid:b.skapad_at});
 }
 // 306: ett läshinder som Zeus inte löser själv står här, inte bara som ett ärende i databasen.
 for(const a of snapshot?.larm?.data||[]){
  grupper.nu.push({id:'larm-'+a.id,rubrik:a.rubrik,ansvarig:'Du',blockerare:'Hinder: '+(a.hinder||'okänt'),
   konsekvens:'Projektet står still. Läsningen har misslyckats '+(a.forsok??'okänt antal')+' gånger.',
   nasta:'Felsök läsningen av repot (workern), eller pausa projektet',knapp:null,utanKnapp:'Åtgärden görs i workern eller i projektets Styrning',
   saknas:false,bevis:[{text:'Driftlarm · '+a.id,url:null}],tid:a.senast_sedd_at});
 }
 // Ägarens ärenden (308:s urval för kalla arende): samma rader som Arbetsrum, Portfölj och Zeus just nu länkar hit.
 const spegladAv269=new Set(svar.filter(b=>b.status==='vantar'&&typeof b.bunt==='string'&&b.bunt.startsWith('utredning269:')).map(b=>b.bunt.slice(13)));
 const dodade=new Set((Array.isArray(d?.projekt)?d.projekt:[]).filter(p=>p&&p.status==='dödad').map(p=>p.project_id));
 const larmIds=new Set((snapshot?.larm?.data||[]).map(a=>a.id));
 for(const a of ckAgarArenden(snapshot?.agar?.data)){
  if(spegladAv269.has(a.id)||dodade.has(a.project_id)||larmIds.has(a.id))continue;
  // Läget går först (som Cockpitens nod): ett pausat projekt behöver inte dig nu, ärendet står kvar som information
  // (lageVilandeText). Okänt läge eller ett projekt som saknas i läget gates inte: det är okänt, aldrig noll.
  if(lageBehoverDig(lageRad(a.project_id,d?.lage||null))===false)continue;
  grupper.nu.push({id:'arende-'+a.id,rubrik:a.rubrik,ansvarig:'Du',blockerare:'Ärendet väntar på dig',
   konsekvens:'Ett öppet ärende ('+a.kalla+') där du är ansvarig.',nasta:a.nasta_atgard||'Läs ärendet och ta nästa steg.',knapp:null,
   utanKnapp:'Åtgärden görs i projektets Arbetsrum eller Styrning',saknas:false,
   bevis:[{text:'Ärende · '+a.id,url:'#projekt/'+a.project_id+'/arbetsrum'}],tid:a.senast_sedd_at||a.skapad_at});
 }
 // Rader vars enda budskap är saknat underlag är brus för Tobias (2026-11-24).
 const underlagBrus=r=>/^Underlaget saknas, är inaktuellt eller gäller en annan kodversion$/.test(String(r.blockerare||''));
 for(const k of Object.keys(grupper))grupper[k]=grupper[k].filter(r=>!underlagBrus(r));
 const count=k=>fel.length?null:grupper[k].length;
 return {grupper,fel,inaktuell,lastAt:snapshot?.lastAt??null,antal:{nu:count('nu'),vantar:count('vantar'),kommande:count('kommande')},saknade:fel.length?null:Object.values(grupper).flat().filter(x=>x.saknas).length};
}
function ckAtgardKort(r){
 const rad=(k,v)=>'<dt>'+esc(k)+'</dt><dd>'+esc(v||'Inget verifierat hinder')+'</dd>';
 const links=r.bevis.map(b=>b.url?'<a href="'+esc(b.url)+'"'+(b.url.startsWith('https:')?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(b.text)+'</a>':'<span>'+esc(b.text)+'</span>').join(' · ');
 return '<details class="ck-atgard-kort" id="ck-atgard-'+esc(r.id)+'" data-ck-r="'+esc(r.id)+'"'+(r.knapp?' open':'')+'><summary><b>'+esc(r.rubrik)+'</b><span class="dampad">'+esc([r.ansvarig,r.blockerare].filter(Boolean).join(' · '))+'</span></summary><dl>'
  +rad('Ansvarig',r.ansvarig)+rad('Blockerare',r.blockerare)+rad('Konsekvens',r.konsekvens)+rad('Nästa steg',r.nasta)
  +'<dt>Bevis</dt><dd>'+links+'</dd></dl><p class="dampad">Kontrollerat '+esc(tid(r.tid)||'okänt')+'</p>'
  +(r.knapp?'<a class="bk-knapp ja" href="'+esc(r.knapp.url)+'"'+(r.knapp.url.startsWith('https:')?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(r.knapp.text)+'</a>'
   +(r.projectId?'<button type="button" class="bk-knapp auktoritet" data-ck-modal="auktoritet" data-pid="'+esc(r.projectId)+'">Ge auktoritet…</button><button type="button" class="bk-knapp nej" data-ck-modal="riktning" data-pid="'+esc(r.projectId)+'">Planera nästa steg</button>':'')
   :'<span class="dampad">'+esc(r.utanKnapp||'Ingen åtgärd från dig ännu')+'</span>')+'</details>';
}
function ckAtgardHtml(d){
 const b=ckAtgardsbild(d,ckAtgardData);
 // Det Tobias kan göra syns först och öppet; Zeus-väntan är hopfälld (Tobias 2026-11-24).
 const nuNamn='Behöver min åtgärd nu',vantarNamn='Väntar på Zeus eller extern part',kommandeNamn='Kommande beslut · underlag saknas';
 const antal=k=>b.antal[k]===null?'okänt':String(b.antal[k]);
 const tom=k=>'<p class="dampad">'+(b.fel.length?'Antalet är okänt.':'Inget i denna grupp i lästa källor.')+'</p>';
 return '<section class="ck-atgarder ck-beslut-stack" id="ckAtgarder" data-ck-k="atgarder" aria-live="polite"><h2>Åtgärder och väntan</h2>'
  +(b.fel.length?'<p role="alert">Okänt: '+esc(b.fel.join('. '))+'. Läsfel räknas aldrig som noll.</p>':'')
  // Samma ord som färskheten i 36-sanning.js: ett inaktuellt underlag inleds med "Inaktuellt · ".
  +(b.inaktuell&&!b.fel.length?'<p class="dampad" role="status">Inaktuellt · underlaget lästes '+esc(Number.isFinite(b.lastAt)?tid(new Date(b.lastAt).toISOString())||'tidigare':'vid okänd tid')+' och läses om med sidan.</p>':'')
  +(b.saknade?'<p role="status">'+esc(b.saknade)+' saknade eller osynkade kö-/arbetsärenden. Zeus ansvarar för avstämningen.</p>':'')
  +'<section class="ck-atgard-grupp" aria-label="'+esc(nuNamn)+'"><h3>'+esc(nuNamn)+' · '+esc(antal('nu'))+'</h3>'
   +(b.grupper.nu.length?b.grupper.nu.map(ckAtgardKort).join(''):tom('nu'))+'</section>'
  +'<section class="ck-atgard-grupp" aria-label="'+esc(kommandeNamn)+'"><h3>'+esc(kommandeNamn)+' · '+esc(antal('kommande'))+'</h3>'
   +(b.grupper.kommande.length?b.grupper.kommande.map(ckAtgardKort).join(''):tom('kommande'))+'</section>'
  +'<details class="ck-atgard-grupp ck-atgard-vantar" aria-label="'+esc(vantarNamn)+'"><summary><h3>'+esc(vantarNamn)+' · '+esc(antal('vantar'))+'</h3></summary>'
   +(b.grupper.vantar.length?b.grupper.vantar.map(ckAtgardKort).join(''):tom('vantar'))+'</details>'
  +'</section>';
}
// Tilläggsmodulen återanvänder samma karta, läsloop och komponentplats som
// tidigare beslutsstack. Befintliga källfiler har en annan skrivägare (#665).
const ckAtgardOriginalVy=vyCockpit,ckAtgardOriginalHuvud=ckHuvud,ckAtgardOriginalOverview=ckOverview;
vyCockpit=async function(){
 const nr=++ckAtgardRead,epoch=ckAtgardEpoch;
 const data=await ckLasAtgardUnderlag();
 if(nr!==ckAtgardRead||epoch!==ckAtgardEpoch)return;
 ckAtgardData=data;
 // Läsningens tid ändras varje gång; signaturen gäller innehållet (grupper, läsfel och antal).
 const sig=JSON.stringify((({grupper,fel,antal,saknade})=>({grupper,fel,antal,saknade}))(ckAtgardsbild({},data)));
 if(sig!==ckAtgardLastSig)ckLive.sig='';
 ckAtgardLastSig=sig;
 return ckAtgardOriginalVy();
};
ckBeslutStack=function(d){return ckAtgardHtml(d);};
// 420 (Tobias 2026-12-06, "En sanning"): rubrikens och översiktens antal byts inte längre mot åtgärdslistans eget tal.
// De visar källans antal beslut som väntar på dig (zeus_agarlage), samma som menyn och Väntar på dig. Åtgärdslistan
// nedan står kvar med sina grupper; länken "Åtgärder" leder dit.
ckHuvud=function(d,...args){return ckAtgardOriginalHuvud(d,...args);};
ckOverview=function(d){
 return ckAtgardOriginalOverview(d).replace('</div>','<a href="#cockpit" data-ck-atgarder><i></i>Åtgärdslistan →</a></div>');
};
if(typeof document!=='undefined')document.addEventListener('click',event=>{
 if(event.target?.closest?.('[data-ck-atgarder]')){event.preventDefault();document.getElementById('ckAtgarder')?.scrollIntoView?.({block:'start'});}
});
if(sb.auth?.onAuthStateChange)sb.auth.onAuthStateChange(event=>{
 if(['SIGNED_OUT','SIGNED_IN','USER_UPDATED'].includes(event)){ckAtgardEpoch++;ckAtgardRead++;ckAtgardData=null;ckAtgardLastSig='';}
});
