// ---------- v3: Projekt → Arbetsrum (cell) ----------
// Tredelat arbetsrum för ett projekt: vänster projektets huvud och områdesflikar, mitten samtalsytan
// (trådarna byggs av en annan del) med live-styrning, agenthändelser, Up next och uppdragen med
// tidslinje, höger resultatpanelen. Samma källor och skrivningar som nuvarande sidas 08 (live-styrning
// och stopp, agent_nudges), 12/26 (uppdragslistan, tidslinjen ur agent_events, Avbryt), 24c/22 (huvud
// och områden), 21a (zeus_projekt_lagg_till) och 24a/12 (resultat). Allt filtreras på det valda
// projektet; uppdragen via båda kopplingarna (board_project_id och projekt_id). Varje källa läses för
// sig och prövas mot sitt kontrakt eller en lokal formprövning; en källa som inte kan läsas visas som
// okänd, aldrig som tom eller 0. Station, nästa steg, vem som agerar och det som väntar på ägaren kommer ur
// projektens läge (308, 59g-projekt-lage.js), inte ur board_projects. Vyn visar aldrig Zeus egna inställningar
// eller hälsa (inte heller köragenternas läge).
const ARB_V3={
 tillagg:@contract("views/zeus_projekt_tillagg_status.row.schema.json"),
 laggArgs:@contract("rpc/zeus_projekt_lagg_till.args.schema.json"),
 laggSvar:@contract("rpc/zeus_projekt_lagg_till.response.schema.json"),
 moln:@contract("moln/korning.schema.json"),
 // Byggstartens hinder (481): finns en rad får bygget inte starta. Ägaren kvitterar kartan i zeus_kartbeslut_481.
 start:@contract("views/zeus_projektstarthinder_481.row.schema.json")
};
const ARB_UPPDRAG_MAX=500,ARB_LISTA_MAX=50,ARB_HANDELSER_MAX=30,ARB_LIVE_HANDELSER=14,ARB_TIDSLINJE_MAX=500,ARB_MOLN_MAX=20,ARB_STYR_MAX=2000;
const ARB_AKTIV=['claimed','running','waiting_approval'];
const ARB_KO=['pending','queued'];
// Samma avbrytbara lägen som nuvarande sida (12 renderTaskCards, 08 liveStop).
const ARB_AVBRYTBAR=['pending','claimed','running','waiting_approval'];
const ARB_AVBRUTEN=['aborted','cancelled'];
// Körningens status (agent_tasks) är INTE leveransens utfall: completed betyder att körningen avslutades, även
// när granskningen underkände leveransen. Etiketten säger därför "Körning klar", aldrig "Klart" (Cockpit A).
const ARB_STATUS={pending:['I kö',''],queued:['I kö',''],claimed:['Startar','projekt'],running:['Körs','projekt'],waiting_approval:['Behöver dig','hog'],completed:['Körning klar',''],done_test:['Körning klar (test)',''],failed:['Fastnat','fel'],aborted:['Avslaget',''],cancelled:['Avbrutet','']};
const ARB_OMRADEN={produkt:'Produkt',marknad:'Marknadsföring',forsaljning:'Försäljning',support:'Support'};
const ARB_FLIKAR={plan:'Plan',produkt:'Bygge',marknad:'Marknad',forsaljning:'Försäljning',support:'Support'};
// Cockpit A: fem skilda fakta i stället för tre blandade kolumner. Planerat (inte påbörjat), Pågår (ett bygge
// eller en körning är igång), Byggt (byggt men inte godkänt), Testat (godkänt i granskningen eller verifierat)
// och Driftsatt (publicerat och klart). En komponent som saknas är planerad, aldrig pågående.
const ARB_KOLUMNER={planerat:'Planerat',pagar:'Pågår',byggt:'Byggt',testat:'Testat',driftsatt:'Driftsatt'};
const ARB_LANER=Object.keys(ARB_KOLUMNER);
// Etiketterna efter talen i områdesflikarna: "2 planerade · 1 pågår · 3 byggda · 1 testad · 0 driftsatta".
const ARB_TAL_ETIKETT={planerat:['planerad','planerade'],pagar:['pågår','pågår'],byggt:['byggd','byggda'],testat:['testad','testade'],driftsatt:['driftsatt','driftsatta']};
const ARB_KOMPONENT={finns:'Finns',delvis:'Delvis byggd',saknas:'Saknas'};
// Byggordrarnas lägen (185). underkand och stoppad hamnar inte i någon fil; underkända räknas för sig.
const ARB_ORDER={planerad:['planerat','Planerad'],byggs:['pagar','Byggs'],granskas:['byggt','Byggd · granskas'],godkand:['testat','Godkänd i granskningen']};
const ARB_TILLAGG_STATUS={mottagen:'Mottaget',inplanerad:'Inplanerat',byggs:'Pågår',verifierad:'Verifierat klart',hinder:'Hinder',ersatt:'Ersatt'};
const ARB_TILLAGG_VANTAR={aktivt_uppdrag:'Pågående delsteg avslutas först',nodstopp:'Zeus är stoppad',mandat:'Nytt mandat krävs',kvot:'Körkvoten är nådd',budget:'Budgeten räcker inte',schema:'Väntar på nästa säkra körning'};
const ARB_MOLN_STATUS={begard:['Begärd',''],startad:['Körs','projekt'],klar:['Klar','projekt'],misslyckad:['Misslyckad','fel'],avbruten:['Avbruten','']};
// Molnkörningarna är körningar av molnflödet i Zeus repo; körningens logg ligger i GitHub Actions.
const ARB_MOLN_LOGG='https://github.com/Carneteg/Project-Zeus/actions/runs/';
const arbUuid=v=>typeof v==='string'&&PF_UUID.test(v);

// ---- lokal formprövning där kontrakt saknas (agent_tasks, agent_events) ----
const arbText=v=>v==null||typeof v==='string';
const arbArUppdrag=t=>!!t&&arbUuid(t.id)&&typeof t.status==='string'&&arbText(t.goal)&&arbText(t.result)&&arbText(t.error)
 &&(t.cost_sek==null||Number.isFinite(Number(t.cost_sek)))&&typeof t.created_at==='string'&&arbText(t.completed_at)
 &&(t.board_project_id==null||typeof t.board_project_id==='string')&&(t.projekt_id==null||typeof t.projekt_id==='string')&&arbText(t.source)&&arbText(t.projekt_typ);
const arbArOrder=o=>!!o&&arbUuid(o.id)&&(o.plan_id==null||arbUuid(o.plan_id))&&(o.task_id==null||arbUuid(o.task_id))&&typeof o.status==='string'&&Number.isInteger(o.del_nr)&&Number.isInteger(o.forsok)&&arbText(o.titel)&&typeof o.uppdaterad_at==='string';
const arbArHandelse=e=>!!e&&(Number.isInteger(e.id)||typeof e.id==='string')&&arbUuid(e.task_id)&&typeof e.event_type==='string'
 &&!!e.data&&typeof e.data==='object'&&!Array.isArray(e.data)&&typeof e.created_at==='string';

// ---- regler (samma som 24c, 08 och 12) ----
// Ett uppdrag hör till projektet via board_project_id (portföljen) eller projekt_id (projektkedjan, 081).
const arbProjektFor=t=>t?.board_project_id||t?.projekt_id||null;
const arbHor=(t,pid)=>!!t&&(t.board_project_id===pid||t.projekt_id===pid);
// Läsbar titel ur uppdragets mål: utan markörer som [UTSKICK], första raden, högst 90 tecken (12 recentTaskTitle).
function arbTitel(t){
 const goal=String(t?.goal||'').replace(/^(\[[^\]]+\]\s*)+/,'').trim();
 const m=goal.match(/(?:projektet|projekt)\s+["“]([^"”]+)["”]/i),typ=/\bRESEARCH\b/i.test(goal)?' · Research':'';
 const titel=m?m[1]+typ:goal.split(/\n/)[0]||'Uppdrag utan beskrivning';
 const tecken=Array.from(titel);
 return tecken.length>90?tecken.slice(0,89).join('')+'…':titel;
}
function arbKort(text,max=220){const t=Array.from(String(text||''));return t.length>max?t.slice(0,max-1).join('')+'…':t.join('');}
// Vilket område ett projektuppdrag hör till. Styrning (board, råd, idéunderlag) är inget område (24c).
function arbOmradeFor(t){
 const s=String(t?.source||''),typ=String(t?.projekt_typ||'');
 if(typ==='marknad')return 'marknad';
 if(s.startsWith('stripe:'))return 'forsaljning';
 if(['board','rad','ide_underlag','selftest','kain'].includes(s))return null;
 return 'produkt';
}
function arbKolumnFor(t){
 const st=String(t?.status||'');
 if(['completed','done_test'].includes(st))return 'byggt';
 if(ARB_AVBRUTEN.includes(st))return null;
 if(st==='failed')return 'misslyckad';
 if(ARB_KO.includes(st))return 'planerat';
 return 'pagar';
}
// Senaste försöket per del i projektets aktuella byggplan (planen med den senast ändrade ordern); ett underkänt
// försök följs ofta av ett nytt. Äldre planers delar visas inte i filerna (de är ersatta).
function arbSenasteOrdrar(order){
 const m=new Map(),alla=[...(order||[])].sort((a,b)=>String(b.uppdaterad_at).localeCompare(String(a.uppdaterad_at)));
 const plan=alla[0]?.plan_id;
 for(const o of alla){if(o.plan_id!==plan)continue;const f=m.get(o.del_nr);if(!f||o.forsok>f.forsok||(o.forsok===f.forsok&&String(o.uppdaterad_at)>String(f.uppdaterad_at)))m.set(o.del_nr,o);}
 return [...m.values()].sort((a,b)=>a.del_nr-b.del_nr);
}
// Leveransens utfall för ett uppdrag: byggorderns status när uppdraget hör till en order, annars null.
function arbOrderFor(order,taskId){return (order||[]).find(o=>o.task_id&&o.task_id===taskId)||null;}
// Senaste godkända leverans. I dag är källan byggorderns status godkand (granskningens utlåtande) och ett
// verifierat tillägg; ett avslutat uppdrag (completed) är aldrig en leverans i sig.
// KROK: när migration 253 är i drift läses leveransen ur zeus_leveranskvitto (PR, head-sha, byggare och
// granskare från olika leverantörer, CI på samma sha). Byt källan här, inte i visningen.
function arbSenasteLeverans(order,tillagg){
 const o=(order||[]).filter(x=>x.status==='godkand').sort((a,b)=>String(b.uppdaterad_at).localeCompare(String(a.uppdaterad_at)))[0]||null;
 const v=(tillagg||[]).find(x=>x.status==='verifierad')||null;
 return {order:o,tillagg:v};
}
// uppdrag: {rader, partiell} eller undefined (okänt). karta: komponenterna, null (ingen karta) eller undefined
// (okänd). tillagg: rader eller undefined (okända). okanda håller "område.kolumn" vars underlag saknas eller är
// ofullständigt; där visas "okänt" eller "minst N", aldrig en nolla (24c projektOmradePoster).
// order: projektets byggordrar, eller undefined (okända). forlopp: förloppsraden, null (inget förlopp) eller
// undefined (okänt); driftsatt kommer därifrån (publicerad https-adress och bygget klart).
function arbOmradePoster(pid,uppdrag,karta,tillagg,order,forlopp){
 const ut={},okanda=new Set();
 for(const k of Object.keys(ARB_OMRADEN))ut[k]={planerat:[],pagar:[],byggt:[],testat:[],driftsatt:[],misslyckad:[],underkand:[]};
 const kartaOkand=karta===undefined,harKarta=Array.isArray(karta)&&karta.length>0;
 if(!uppdrag||uppdrag.partiell){
  for(const o of ['produkt','marknad','forsaljning']){okanda.add(o+'.pagar');okanda.add(o+'.planerat');}
  okanda.add('marknad.byggt');okanda.add('forsaljning.byggt');
  if(!harKarta)okanda.add('produkt.byggt');
 }
 if(kartaOkand)for(const c of ['planerat','pagar','byggt'])okanda.add('produkt.'+c);
 if(tillagg===undefined)for(const c of ['planerat','pagar','testat'])okanda.add('produkt.'+c);
 if(order===undefined)for(const c of ['planerat','pagar','byggt','testat'])okanda.add('produkt.'+c);
 if(forlopp===undefined)okanda.add('produkt.driftsatt');
 const orderTask=new Set((order||[]).map(o=>o.task_id).filter(Boolean));
 const rader=(uppdrag?.rader||[]).filter(t=>arbHor(t,pid));
 const ordrar=arbSenasteOrdrar(order);
 // Ett bygge är igång när en order byggs eller granskas eller ett av projektets uppdrag körs.
 const igang=ordrar.some(o=>o.status==='byggs'||o.status==='granskas')||rader.some(t=>ARB_AKTIV.includes(t.status));
 for(const t of rader){
  const omrade=arbOmradeFor(t),kolumn=arbKolumnFor(t);
  if(!omrade||!kolumn)continue;
  // Ett uppdrag som hör till en byggorder visas genom ordern, så att körningen inte blir en leverans.
  if(orderTask.has(t.id)&&kolumn!=='misslyckad')continue;
  // Produktens byggda delar räknas från systemkartan; ett klart uppdrag ersätter aldrig en okänd karta.
  if(omrade==='produkt'&&kolumn==='byggt'&&(harKarta||kartaOkand))continue;
  ut[omrade][kolumn].push({titel:arbTitel(t),etikett:kolumn==='byggt'?'Körning klar · ej granskad':(ARB_STATUS[t.status]||[t.status])[0],kalla:'Uppdrag',datum:t.created_at});
 }
 for(const c of karta||[]){
  const kolumn=c.status==='finns'?'byggt':c.status==='saknas'?'planerat':c.status==='delvis'?(igang?'pagar':'planerat'):null;
  if(kolumn)ut.produkt[kolumn].push({titel:c.namn||'Namnlös komponent',etikett:ARB_KOMPONENT[c.status],kalla:'Systemkartan'});
 }
 for(const r of tillagg||[]){
  const kolumn=r.status==='verifierad'?'testat':(r.status==='byggs'||r.status==='hinder')?'pagar':(r.status==='mottagen'||r.status==='inplanerad')?'planerat':null;
  if(kolumn)ut.produkt[kolumn].push({titel:r.text||'Tillägg',etikett:ARB_TILLAGG_STATUS[r.status]||r.status,kalla:'Tillägg',datum:r.uppdaterad_at||r.mottagen_at});
 }
 for(const o of ordrar){
  const titel='Del '+o.del_nr+(o.titel?': '+o.titel:'');
  if(o.status==='underkand'){ut.produkt.underkand.push({titel,etikett:'Underkänd i granskningen',kalla:'Byggorder',datum:o.uppdaterad_at});continue;}
  const m=ARB_ORDER[o.status];if(!m)continue;
  ut.produkt[m[0]].push({titel,etikett:m[1]+(o.forsok?' · försök '+(o.forsok+1):''),kalla:'Byggorder',datum:o.uppdaterad_at});
 }
 const url=forlopp?safeUrl(forlopp.url):'';
 if(forlopp&&forlopp.bygg_status==='klar'&&url&&/^https:/i.test(url))ut.produkt.driftsatt.push({titel:'Publicerad adress',etikett:url,kalla:'Förloppet'});
 ut.okanda=okanda;
 return ut;
}
const arbTal=(n,okand)=>okand?(n>0?'minst '+n:'okänt'):String(n);
// 327: repot kunde inte läsas. Databasens orsaker (byggplan_utan_repo, zeus_byggplaner.repo_orsak) och workerns
// (repo_lasning_ej_bunden) i klartext; en okänd orsak visas som den står.
const ARB_REPO_ORSAK={zeus_egen_cell:'Zeus egen kod läses inte av planeringen',repo_saknas:'projektet har inget repo',
 repo_ej_klart:'repot är inte färdigt',organisation_utesluten:'repot ligger i en organisation som läsaren inte når',
 repo_ogiltigt:'repot stämmer inte med projektet',repo_lasfel:'läsningen misslyckades',repo_ej_last:'ingen läsning registrerades',
 utan_kallrepo:'projektet har inget läsbart repo'};
const arbRepoOrsak=o=>ARB_REPO_ORSAK[o]||String(o??'okänd orsak');
// Händelsens text (12 evText) utan ikoner. pre är den längre texten som visas under raden. varning: raden markeras.
function arbHandelseText(ev){
 const d=ev.data||{},steg=d.step??'?',json=v=>{try{return JSON.stringify(v,null,2);}catch{return '';}};
 switch(ev.event_type){
  case 'task_started':return {t:'Startade uppdraget',pre:d.goal};
  case 'agent_decision':return {t:'Steg '+steg+' · '+(d.action??'?'),pre:d.args&&typeof d.args==='object'&&Object.keys(d.args).length?json(d.args):null};
  case 'agent_result':{
   const r=d.result&&typeof d.result==='object'?d.result:{};
   const ok=r.success===true?'lyckades':r.blocked?'spärrat':'misslyckades';
   let body=r.message||r.text||r.error||'';
   if(!body&&Object.keys(r).length)body=json(r);
   return {t:'Steg '+steg+' · resultat: '+ok,pre:String(body||'').slice(0,1200)};
  }
  case 'owner_nudge':return {t:'Du styrde',pre:d.text};
  case 'agent_completed':return {t:'Agentens delsteg avslutades',pre:d.summary};
  case 'agent_no_action':return {t:'Steg '+steg+' · inget verktyg valdes',pre:d.text};
  case 'agent_bad_arguments':return {t:'Steg '+steg+' · felaktiga argument',pre:d.error};
  case 'agent_aborted':return {t:'Avslaget (steg '+steg+')',pre:null};
  case 'agent_verification_failed':return {t:'Verifiering underkänd, försöker igen',pre:d.feedback};
  case 'agent_verification_exhausted':return {t:'Verifiering gav upp',pre:json(d)};
  case 'approval_requested':return {t:'Väntar godkännande: '+(d.action??''),pre:d.reason};
  case 'approval_granted':return {t:'Godkänt',pre:null};
  case 'approval_denied':return {t:'Nekat ('+(d.status??'')+')',pre:null};
  case 'approval_expired':return {t:'Godkännandet gick ut',pre:null};
  case 'task_finished':return {t:'Avslutat: '+(d.status??''),pre:null};
  case 'task_failed':return {t:'Misslyckades',pre:d.error};
  case 'worker_stopped':return {t:'Körningen stoppades',pre:null};
  case 'vaxel_reservation_slappt':return {t:'Osäker kostnad registrerad',pre:
   (d.kostnad_sek!=null&&Number.isFinite(Number(d.kostnad_sek))?kr(d.kostnad_sek)+' står kvar som osäker kostnad':'Kostnaden är osäker')+' tills ägaren har stämt av. Händelsen betyder inte att pengarna återbetalats.'};
  case 'felko_avfarda':return {t:'Uppdraget avfärdades',pre:null};
  case 'byggplan_utan_repo':return {t:'Repot kunde inte läsas: '+arbRepoOrsak(d.orsak),varning:true,
   pre:(d.repo?'Repo: '+d.repo+'. ':'')+'Planen bygger på antaganden om koden; delar som kräver befintlig kod ska ha "kraver_kod": true.'};
  case 'repo_lasning_ej_bunden':return {t:'Repot kunde inte läsas: '+arbRepoOrsak(d.orsak),varning:true,
   pre:'Ingen läsare var bunden, så repo_lista och repo_las doldes för modellen.'+(d.felklass?' Felklass: '+d.felklass+'.':'')+(d.steg?' Steg: '+d.steg+'.':'')};
  default:return {t:'Händelse registrerad',pre:Object.keys(d).length?json(d):null,teknisk:ev.event_type};
 }
}
// Det senaste steget i en körning ur händelserna (08 lastStep).
function arbSteg(handelser){const e=[...handelser].reverse().find(x=>x.data&&x.data.step!=null);return e?e.data.step:null;}
// Kravversionen som tillägget utgår från (21a projektTillaggBas): utan förloppsrad är den okänd.
function arbBasVersion(d){
 if(d.forlopp.fel||!d.forlopp.data)return undefined;
 const v=d.forlopp.data.kravversion??0;
 return Number.isInteger(v)&&v>=0?v:undefined;
}

// ---- läsning: varje källa för sig ----
const arbEn=d=>d[0]||null;
async function arbLasHandelser(ids,max){
 const d=await lasTabell(sb.from('agent_events').select('id,task_id,event_type,data,created_at').in('task_id',ids).order('created_at',{ascending:false}).limit(max),'Agenthändelserna');
 if(!d.every(arbArHandelse))throw new Error('Agenthändelserna har oväntad form');
 return d.filter(e=>ids.includes(e.task_id));
}
// Kolumnerna i kontraktet väljs uttryckligen; tabellen har fler kolumner (188) än kontraktet beskriver.
async function arbLasMoln(ids){
 const d=await lasTabell(sb.from('zeus_moln_korningar').select('id,task_id,forsok,status,github_run_id,begard_at,startad_at,klar_at,sekunder,kostnad_sek,orsak').in('task_id',ids).order('begard_at',{ascending:false}).limit(ARB_MOLN_MAX),'Körloggarna');
 if(d.some(r=>!schemaCheck(ARB_V3.moln,r)))throw new Error('Körloggarna följer inte kontraktet');
 return d.filter(k=>ids.includes(k.task_id));
}
async function lasArbetsrum(pid){
 const egen=q=>q.eq('project_id',pid);
 const [projekt,forlopp,mal,karta,tillagg,order,uppdrag,lage,start,planer]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('board_projects').select('*').eq('id',pid).limit(1),'Projektet');if(!d.every(pfArProjekt))throw new Error('Projektet har oväntad form');return arbEn(d);}),
  las(async()=>arbEn(await lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>egen(q).limit(1)))),
  las(async()=>arbEn(await styrLasVy('zeus_projekt_mal',STYR_V3.mal,q=>egen(q).limit(1)))),
  las(async()=>{const r=arbEn(await lasVy('zeus_systemkarta_status',IDE_V3.projektKarta,q=>egen(q).limit(1)));return r?.karta?.komponenter||null;}),
  las(()=>lasVy('zeus_projekt_tillagg_status',ARB_V3.tillagg,q=>egen(q).order('mottagen_at',{ascending:false}).limit(100))),
  // Byggordrarna (185, bara ägaren): leveransens utfall, skilt från körningens status.
  las(async()=>{const d=await lasTabell(sb.from('zeus_byggorder').select('id,plan_id,task_id,status,del_nr,forsok,titel,uppdaterad_at,project_id').eq('project_id',pid).order('uppdaterad_at',{ascending:false}).limit(200),'Byggordrarna');
   if(!d.every(arbArOrder))throw new Error('Byggordrarna har oväntad form');return d.filter(o=>o.project_id===pid);}),
  las(async()=>{
   const d=await lasTabell(sb.from('agent_tasks').select('id,goal,status,cost_sek,result,error,created_at,completed_at,board_project_id,projekt_id,source,projekt_typ')
    .or('board_project_id.eq.'+pid+',projekt_id.eq.'+pid).order('created_at',{ascending:false}).limit(ARB_UPPDRAG_MAX),'Projektets uppdrag');
   if(!d.every(arbArUppdrag))throw new Error('Projektets uppdrag har oväntad form');
   // Bara rader som verkligen hör till projektet visas, även om filtret skulle släppa igenom fler.
   return {rader:d.filter(t=>arbHor(t,pid)),partiell:d.length>=ARB_UPPDRAG_MAX};
  }),
  // Projektens läge (308, 59g): station, nästa steg, vem och det som väntar på ägaren. Ett fel ger okänt läge.
  las(async()=>{const m=await lasProjektLage();if(!m)throw new Error(LAGE_OKAND);return lageRad(pid,m);}),
  // Byggstartens hinder (481): ingen rad betyder inget hinder; ett läsfel ger okänt, aldrig "inget hinder".
  las(async()=>arbEn(await lasVy('zeus_projektstarthinder_481',ARB_V3.start,q=>egen(q).limit(1)))),
  // Byggs projektet efter en byggplan (185)? Då kommer tillägg (21a) med först i nästa plan.
  las(()=>lasTabell(sb.from('zeus_byggplaner').select('id,project_id,status').eq('project_id',pid).in('status',['godkand','sparrad','klar']).limit(1),'Byggplanerna'))
 ]);
 // Händelser, live-körningar och molnkörningar läses för just projektets uppdrag.
 const rader=uppdrag.data?.rader||[],ids=rader.slice(0,100).map(t=>t.id);
 const aktiva=rader.filter(t=>ARB_AKTIV.includes(t.status)).slice(0,3),aktivaIds=aktiva.map(t=>t.id);
 const okand=vad=>({fel:'Projektets uppdrag kunde inte läsas, så '+vad+' är okända'});
 const [handelser,live,moln]=uppdrag.fel?[okand('agenthändelserna'),okand('pågående körningar'),okand('körloggarna')]:await Promise.all([
  ids.length?las(()=>arbLasHandelser(ids,ARB_HANDELSER_MAX)):{data:[]},
  aktivaIds.length?las(()=>arbLasHandelser(aktivaIds,ARB_LIVE_HANDELSER*aktivaIds.length)):{data:[]},
  ids.length?las(arbLasMoln.bind(null,ids)):{data:[]}
 ]);
 return {pid,projekt,forlopp,mal,karta,tillagg,order,uppdrag,handelser,live,moln,lage,start,planer};
}
// Tidslinjen för ett uppdrag (12 renderDetail): alla händelser i ordning, bara för ett av projektets uppdrag.
async function lasArbTidslinje(pid,id,uppdrag){
 if(!uppdrag||!uppdrag.rader.some(t=>t.id===id&&arbHor(t,pid)))return {fel:'Uppdraget hör inte till projektet'};
 return las(async()=>{
  const d=await lasTabell(sb.from('agent_events').select('id,task_id,event_type,data,created_at').eq('task_id',id).order('created_at',{ascending:true}).limit(ARB_TIDSLINJE_MAX),'Tidslinjen');
  if(!d.every(arbArHandelse)||d.some(e=>e.task_id!==id))throw new Error('Tidslinjen har oväntad form');
  return d;
 });
}
