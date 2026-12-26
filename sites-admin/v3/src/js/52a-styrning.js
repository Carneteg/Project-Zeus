// ---------- v3: Projekt → Styrning (cell) ----------
// Plan, steg, mål, budget och mandat för ett projekt. Samma källor, RPC:er och kontroller som nuvarande
// sidas 24f (paus), 19 (förlopp, budget, scope, höj budget), 21 (produktkrav), 24e (mål), 17
// (leveranssteg), 24 (Kör bygget igen), 05 (uppdragets budget) och 02 (projektinställningar, här bara
// läsvy). Byggplanen och byggordrarna (185) läses med zeus_byggplan_lage; planen godkänns i Beslutskön.
// Mandattillägg (334, K3): basmandatet läses ur zeus_projekt_drift (vyn över zeus_projektmandat, som Sites inte
// läser direkt enligt sites-access.json) och tilläggen ur zeus_projektmandat_tillagg; ägaren lägger nya handlingar
// med zeus_projektmandat_tillagg_lagg.
// Varje källa läses för sig och prövas mot sitt kontrakt (eller en lokal formprövning där kontrakt
// saknas). En källa som inte kan läsas visas som okänd, aldrig som tom eller 0. Vyn visar aldrig Zeus
// egna inställningar eller hälsa; inställningarna nedan är de som styr projekten (granskning.*,
// bygge.*, projekt.*) och visas bara.
const STYR_V3={
 infra:@contract("views/zeus_projekt_infrastruktur.row.schema.json"),
 drift:@contract("views/zeus_projekt_drift.row.schema.json"),
 mal:@contract("views/zeus_projekt_mal.row.schema.json"),
 malArgs:@contract("rpc/zeus_projektmal_satt.args.schema.json"),
 krav:@contract("views/zeus_projekt_produktkrav.row.schema.json"),
 kravArgs:@contract("rpc/zeus_projekt_satt_produktkrav.args.schema.json"),
 kravSvar:@contract("rpc/zeus_projekt_satt_produktkrav.response.schema.json"),
 hojArgs:@contract("rpc/zeus_projekt_hoj_budget.args.schema.json"),
 hojSvar:@contract("rpc/zeus_projekt_hoj_budget.response.schema.json"),
 scopeArgs:@contract("rpc/zeus_projekt_satt_scope.args.schema.json"),
 scopeSvar:@contract("rpc/zeus_projekt_satt_scope.response.schema.json"),
 pausArgs:@contract("rpc/zeus_projekt_pausa.args.schema.json"),
 pausSvar:@contract("rpc/zeus_projekt_pausa.response.schema.json"),
 planSparrArgs:@contract("rpc/zeus_byggplan_sparra.args.schema.json"),
 planSparrSvar:@contract("rpc/zeus_byggplan_sparra.response.schema.json"),
 steg:@contract("views/zeus_leveranssteg_status.row.schema.json"),
 utf:@contract("views/zeus_projekt_utforande.row.schema.json"),
 mtid:@contract("views/zeus_manuell_tid.row.schema.json"),
 beslutaArgs:@contract("rpc/zeus_leveranssteg_besluta.args.schema.json"),
 beslutaSvar:@contract("rpc/zeus_leveranssteg_besluta.response.schema.json"),
 kvitteraArgs:@contract("rpc/zeus_leveranssteg_kvittera.args.schema.json"),
 kvitteraSvar:@contract("rpc/zeus_leveranssteg_kvittera.response.schema.json"),
 verifieraArgs:@contract("rpc/zeus_leveranssteg_verifiera.args.schema.json"),
 verifieraSvar:@contract("rpc/zeus_leveranssteg_verifiera.response.schema.json"),
 periodArgs:@contract("rpc/zeus_leveranssteg_ny_period.args.schema.json"),
 periodSvar:@contract("rpc/zeus_leveranssteg_ny_period.response.schema.json"),
 kopplaArgs:@contract("rpc/zeus_leveranssteg_koppla_uppdrag.args.schema.json"),
 kopplaSvar:@contract("rpc/zeus_leveranssteg_koppla_uppdrag.response.schema.json"),
 ubudget:@contract("views/zeus_uppdrag_budget.row.schema.json"),
 tillagg:@contract("views/zeus_projektmandat_tillagg.row.schema.json"),
 tillaggArgs:@contract("rpc/zeus_projektmandat_tillagg_lagg.args.schema.json"),
 tillaggSvar:@contract("rpc/zeus_projektmandat_tillagg_lagg.response.schema.json"),
 matmalArgs:@contract("rpc/zeus_matmal_466.args.schema.json")
};
// zeus_projektmal_satt har inget svarskontrakt; funktionen (171) svarar med projektet och det sparade målet.
const STYR_MAL_SVAR={type:'object',required:['project_id','mal','enhet','kalla'],properties:{project_id:{type:'string'},mal:{type:['number','null']},enhet:{enum:['betalda_kop','anvandare','besokare','annat',null]},kalla:{enum:['stripe','besok',null]}}};
// Samma två mätbara källor som 24e: betalda köp via Stripe eller besök via besöksräknaren (30 dagar).
const STYR_MAL_TYPER={stripe:{enhet:'betalda_kop',text:'Betalda köp via Stripe'},besok:{enhet:'besokare',text:'Besök på 30 dagar (besöksräknaren)'}};
const STYR_MAL_ENHET={betalda_kop:'betalda köp',anvandare:'användare',besokare:'besökare',annat:''};
const STYR_LAGE={automatiskt:'Automatiskt',manuellt_godkant:'Manuellt godkänt',blockerat:'Blockerat'};
const STYR_STEG_STATUS={oppen:'Öppet',kvitterad:'Kvitterat, väntar på verifiering',klar:'Klart'};
const STYR_ATER={engang:'en gång',dagligen:'dagligen',veckovis:'varje vecka',manadsvis:'varje månad',kvartalsvis:'varje kvartal'};
const STYR_FALT={ansvarig:'Ansvarig',orsak:'Orsak',instruktion:'Instruktion',verifiering:'Verifieras',senast:'Senast',aterkommande:'Hur ofta',uppskattad_min:'Uppskattad tid (min)',konsekvens_blockerad:'Om det förblir blockerat',automation_kostnad_sek:'Automationskostnad (kr)',troskel_min_manad:'Tröskel (min i månaden)'};
const STYR_MISSLYCKAD=['failed','cancelled','aborted'];
const STYR_AKTIV=['pending','claimed','running','waiting_approval'];
const STYR_MANDAT={...IDE_MANDAT,research:'Research'};
// klar (230): alla delar är godkända; Zeus planerar nästa version själv. sparrad (418): ägaren har spärrat planen,
// den bygger inget förrän spärren hävs. Ingen status här ger någon knapp; ett ja ges bara för ett förslag i Beslutskön.
const STYR_PLAN_STATUS={forslag:['Förslag, väntar på ditt ja','hog'],godkand:['Godkänd','projekt'],klar:['Klar, alla delar godkända','projekt'],ersatt:['Ersatt',''],avslagen:['Avslagen','fel'],sparrad:['Spärrad av ägaren, bygger inget','fel']};
const STYR_ORDER_STATUS={planerad:['Planerad',''],byggs:['Byggs','projekt'],granskas:['Granskas','hog'],godkand:['Godkänd','projekt'],underkand:['Underkänd','fel'],stoppad:['Stoppad','fel']};
const STYR_INST_PREFIX=['granskning.','bygge.','projekt.'];
const STYR_UPPDRAG_MAX=500,STYR_UPPDRAG_BUDGET_MAX=500;
// De fyra handlingar ett mandattillägg får innehålla (334), i den ordning de visas och skickas.
const STYR_TILLAGG_HANDLINGAR=['publicera','organiskt','annonser','salja'],STYR_TILLAGG_MAX=100;
// Mål och mätkontrakt (466, K1): intäktsmodellen, måttet, målet och de sju mätpunkterna som mandatkontrollen kräver
// före Sälja. Förslagen nedan är förifyllda så att ägaren läser och ändrar i stället för att skriva allt; inget sparas
// utan ägarens tryck och bekräftelse. Databasen kräver prov_saljs_ej exakt när projektet inte är intäktsprojekt.
const STYR_MATMAL_MODELL={abonnemang:'Abonnemang (återkommande betalning)',transaktion:'Engångsköp',annons:'Annonser',medlemmar_exit:'Medlemmar eller försäljning av tjänsten',prov_saljs_ej:'Prov, säljs inte'};
const STYR_MATMAL_FORSLAG={matt:'Avstämda köp i Stripe',mal:'Ett köp går igenom i Stripes testläge'};
// Mätpunkterna i den ordning databasen (466) och importmallen räknar upp dem, med en förklaring och ett förslag var.
const STYR_MATMAL_PUNKTER=[
 ['besok','Besök','Hur ett besök räknas.','Besöksräknaren på sajten räknar en sidvisning per sida och besök. Zeus egna prov och robotar räknas inte.'],
 ['start','Start','Vad som räknas som att en kund börjar köpa.','Ett klick på köpknappen som öppnar Stripes kassa.'],
 ['anmalan','Anmälan','Vad kunden lämnar när hen anmäler sig.','E-postadress, som kunden anger i Stripes kassa.'],
 ['konto','Konto','Om kunden får ett konto och var det finns.','Inget eget konto. Kunden finns som kund i Stripe.'],
 ['aktiv','Aktiv kund','När en kund räknas som aktiv.','En kund med betalt abonnemang enligt Stripes händelse till Zeus. Uppsagd eller återbetald kund räknas inte.'],
 ['utm','Kampanjmärkning (utm)','Hur kampanjlänkar märks.','Kampanjlänkar märks med utm_source, utm_medium och utm_campaign. Utan märkning räknas besöket som direkt.'],
 ['kalla','Källa','Var siffrorna läses och vad som inte räknas.','Köp läses ur Stripes händelser till Zeus. Köp i testläge räknas som prov, aldrig som intäkt.']
];
const styrUuid=v=>typeof v==='string'&&PF_UUID.test(v);

// ---- lokal formprövning där kontrakt saknas (agent_tasks, zeus_byggplan_lage) ----
const styrArUppdrag=t=>!!t&&styrUuid(t.id)&&typeof t.status==='string'&&(t.goal==null||typeof t.goal==='string')
 &&(t.budget_sek==null||Number.isFinite(Number(t.budget_sek)))&&(t.error==null||typeof t.error==='string')&&(t.i_felko==null||typeof t.i_felko==='boolean')
 &&(t.board_project_id==null||typeof t.board_project_id==='string')&&(t.projekt_id==null||typeof t.projekt_id==='string');
const styrStrLista=(a,min,max)=>Array.isArray(a)&&a.length>=min&&a.length<=max&&a.every(x=>typeof x==='string');
const styrTal=v=>typeof v==='number'&&Number.isFinite(v);
const styrArDel=d=>!!d&&Number.isInteger(d.nr)&&typeof d.titel==='string'&&typeof d.mal==='string'&&styrStrLista(d.klart_nar,1,10)&&styrStrLista(d.sokvagar,1,20)&&styrTal(d.uppskattad_sek);
const styrArPlan=p=>!!p&&styrUuid(p.id)&&Number.isInteger(p.version)&&Object.hasOwn(STYR_PLAN_STATUS,p.status)&&Array.isArray(p.delar)&&p.delar.every(styrArDel)
 &&styrTal(p.total_sek)&&/^[0-9a-f]{64}$/.test(String(p.sha256))&&typeof p.motivering==='string'&&typeof p.created_at==='string'&&(p.beslutad_at==null||typeof p.beslutad_at==='string');
const styrArOrder=o=>!!o&&styrUuid(o.id)&&styrUuid(o.plan_id)&&Number.isInteger(o.del_nr)&&Number.isInteger(o.forsok)&&typeof o.titel==='string'&&Object.hasOwn(STYR_ORDER_STATUS,o.status)
 &&styrTal(o.budget_sek)&&(o.kostnad_sek==null||styrTal(o.kostnad_sek))&&(o.utfall==null||typeof o.utfall==='string')&&(o.task_id==null||styrUuid(o.task_id))&&typeof o.created_at==='string';
function styrArPlanLage(d){
 return !!d&&typeof d==='object'&&Array.isArray(d.planer)&&Array.isArray(d.ordrar)&&styrTal(d.kvar_sek)&&d.planer.every(styrArPlan)&&d.ordrar.every(styrArOrder);
}

// ---- regler (samma som 19, 24, 24c, 17 och 05) ----
// Ett misslyckat bygge utan pågående eller klara byggen (19 projektByggLage). Molnbygget är i drift.
function styrByggLage(r){
 if(!r||r.bygg_status==='klar'||Number(r.pagaende)>0||Number(r.bygg_klara)>0||!(Number(r.bygg_misslyckade)>0))return null;
 const fel=String(r.senaste_fel||''),pc=/ZEUS_PRODUKTER_REPO/.test(fel);
 return {pc,orsak:pc?'Köragenten saknar inställningen ZEUS_PRODUKTER_REPO, alltså vilket repo projektet byggs i. Inget modellanrop gjordes.'
  :fel?'Senaste fel: '+fel:'Felorsaken finns inte i förloppet; se Fastnade uppdrag nedan.'};
}
// Byggplatsens kontroll räknas som stannad när den inte är klar och inte kvitterats på två timmar (19).
function styrInfraStale(r,nu=Date.now()){const alder=nu-Date.parse(r&&(r.checked_at||r.created_at));return !!r&&r.status!=='klar'&&Number.isFinite(alder)&&alder>2*60*60*1000;}
// Kör igen kräver ett produkt-repo när bygget föll på att det saknades (24 saknarRepo).
function styrSaknarRepo(r,infra){
 const l=styrByggLage(r);
 return !!(l&&l.pc&&!(infra&&infra.repo==='Carneteg/zeus-produkter'&&infra.slug));
}
// Ett uppdrag som stoppades av sin egen budget (05 failureKind budget). Då kan budgeten höjas före Kör igen.
// En gräns som delas av flera uppdrag (månadstaket) räknas inte: den löses inte av att uppdragets budget höjs.
function styrBudgetStopp(t,f){const fel=String(t?.error||'')+' '+String(f?.senaste_fel||'');return /budget_sp(ä|a)rr/.test(fel)&&!UT_DELAD_BUDGET.test(fel);}
// Projektets fastnade uppdrag oavsett arbetsyta: projektets misslyckade uppdrag (båda kopplingarna) som
// ligger i felkön. Nuvarande sida letade bara i Zeus arbetsytas felkö (rättat här).
function styrFastnade(d){
 if(d.uppdrag.fel||d.felko.fel)return null;
 const t=new Map(d.uppdrag.data.rader.map(x=>[x.id,x]));
 return d.felko.data.filter(f=>t.get(f.id)?.status==='failed').map(f=>({f,t:t.get(f.id)}))
  .sort((a,b)=>String(b.t.created_at||'').localeCompare(String(a.t.created_at||'')));
}
// Leveransstegen (17): andelar, förslag att godkänna och Zeus automatiska motivering.
function styrAndelar(steg,utf){
 const n={automatiskt:0,manuellt_godkant:0,blockerat:0};
 for(const s of steg)if(Object.hasOwn(n,s.lage))n[s.lage]++;
 return {...n,total:steg.length,sjalvstandig:steg.length>0&&n.automatiskt===steg.length&&utf?.sjalvstandig!==false};
}
function styrHarForslag(s){return !s.agarbeslutat&&!!s.foreslaget_lage&&s.foreslaget_lage!==s.lage&&!['klar','kvitterad'].includes(s.status);}
function styrAutoMotivering(lage){return 'Tobias godkände Zeus förslag ('+STYR_LAGE[lage]+') i Kommandobryggan.';}
// Mätbart mål (24c projektMalText): utan mätvärde är värdet okänt, aldrig 0.
function styrMalText(rad){
 if(!rad||rad.mal==null||!Number.isFinite(Number(rad.mal)))return null;
 const enhet=rad.kalla==='besok'?'besök (30 dagar)':STYR_MAL_ENHET[rad.enhet]??'';
 const kant=rad.varde!=null&&Number.isFinite(Number(rad.varde));
 const kalla=!kant||!rad.verifierad?'mätvärde saknas':rad.kalla==='stripe'?'verifierat via Stripe':rad.kalla==='besok'?'mätt av besöksräknaren':'mätvärde saknas';
 const tal=n=>Number(n).toLocaleString('sv-SE');
 return {tal:(kant?tal(rad.varde):'okänt')+' / '+tal(rad.mal)+(enhet?' '+enhet:''),kalla,okand:!kant||kalla==='mätvärde saknas'};
}
function styrInstVarde(r){
 const v=r.varde;
 if(r.typ==='bool')return v===true?'På':v===false?'Av':'okänt';
 if(v===null||v===undefined||v==='')return '–';
 return String(typeof v==='object'?JSON.stringify(v):v)+(r.enhet?' '+r.enhet:'');
}
const styrRader=text=>String(text??'').split('\n').map(x=>x.trim()).filter(Boolean);
// Gällande handlingar (334): basmandatet och ägarens tillägg, som Map från handling till var den kom ifrån
// (det äldsta beslutet). null när basmandatet eller tilläggen är okända, så att inget visas som givet på gissning.
function styrGivnaHandlingar(drift,tillagg){
 if(!drift||!Array.isArray(drift.mandat)||!Array.isArray(tillagg))return null;
 const ut=new Map(drift.mandat.map(h=>[h,'basmandatet']));
 for(const t of [...tillagg].sort((a,b)=>String(a.godkand_at).localeCompare(String(b.godkand_at))))
  for(const h of t.mandat)if(!ut.has(h))ut.set(h,'tillägg '+tid(t.godkand_at));
 return ut;
}

// ---- läsning: varje källa för sig ----
async function styrLasVy(namn,schema,bygg){
 const d=await lasVy(namn,schema,bygg);
 if(d.some(r=>!utvKontraktExtra(schema,r)))throw new Error(namn+': en rad följer inte kontraktet');
 return d;
}
const styrEn=d=>d[0]||null;
async function lasStyrning(pid){
 const egen=q=>q.eq('project_id',pid);
 const [version,projekt,forlopp,infra,drift,mal,krav,steg,utf,mtid,uppdrag,plan,inst,tillagg]=await Promise.all([
  las(async()=>{const {data,error}=await sb.rpc('zeus_contract_version');return !error&&schemaCheck(V3_NYCKEL.version,data)&&['nycklar','arbetsytor','vaxel','installningar'].every(k=>data[k]===2);}),
  las(async()=>{const d=await lasTabell(sb.from('board_projects').select('*').eq('id',pid).limit(1),'Projektet');if(!d.every(pfArProjekt))throw new Error('Projektet har oväntad form');return styrEn(d);}),
  las(async()=>styrEn(await lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>egen(q).limit(1)))),
  las(async()=>styrEn(await lasVy('zeus_projekt_infrastruktur',STYR_V3.infra,q=>egen(q).limit(1)))),
  las(async()=>styrEn(await lasVy('zeus_projekt_drift',STYR_V3.drift,q=>egen(q).limit(1)))),
  las(async()=>styrEn(await styrLasVy('zeus_projekt_mal',STYR_V3.mal,q=>egen(q).limit(1)))),
  las(async()=>styrEn(await lasVy('zeus_projekt_produktkrav',STYR_V3.krav,q=>egen(q).order('version',{ascending:false}).limit(1)))),
  las(()=>lasVy('zeus_leveranssteg_status',STYR_V3.steg,q=>egen(q).order('created_at',{ascending:true}).limit(200))),
  las(async()=>styrEn(await lasVy('zeus_projekt_utforande',STYR_V3.utf,q=>egen(q).limit(1)))),
  las(async()=>styrEn(await lasVy('zeus_manuell_tid',STYR_V3.mtid,q=>egen(q).limit(1)))),
  las(async()=>{
   const d=await lasTabell(sb.from('agent_tasks').select('id,goal,status,cost_sek,budget_sek,error,i_felko,created_at,board_project_id,projekt_id,source,projekt_typ')
    .or('board_project_id.eq.'+pid+',projekt_id.eq.'+pid).order('created_at',{ascending:false}).limit(STYR_UPPDRAG_MAX),'Projektets uppdrag');
   if(!d.every(styrArUppdrag))throw new Error('Projektets uppdrag har oväntad form');
   return {rader:d,partiell:d.length>=STYR_UPPDRAG_MAX};
  }),
  las(async()=>{const {data,error}=await sb.rpc('zeus_byggplan_lage',{p_projekt:pid});if(error||!styrArPlanLage(data))throw new Error('Byggplanen kunde inte läsas');return data;}),
  las(async()=>{
   const d=await lasTabell(sb.from('zeus_installningar').select('*').or(STYR_INST_PREFIX.map(p=>'nyckel.like.'+p+'*').join(',')).order('nyckel'),'Projektinställningarna');
   if(d.some(r=>!schemaCheck(DRIFT_V3.installning,r)))throw new Error('Projektinställningarna följer inte kontraktet');
   return d.filter(r=>STYR_INST_PREFIX.some(p=>r.nyckel.startsWith(p)));
  }),
  // Ägarens mandattillägg (334), nyaste först. RLS släpper bara fram dem för ägaren.
  las(async()=>{
   const d=await lasVy('zeus_projektmandat_tillagg',STYR_V3.tillagg,q=>egen(q).order('godkand_at',{ascending:false}).limit(STYR_TILLAGG_MAX));
   if(d.some(r=>r.project_id!==pid))throw new Error('Mandattilläggen gäller ett annat projekt');
   return d;
  })
 ]);
 // Felkön och uppdragens budget läses för just projektets uppdrag, i alla arbetsytor.
 const rader=uppdrag.data?.rader||[];
 const misslyckade=rader.filter(t=>t.status==='failed').map(t=>t.id).slice(0,100);
 const felko=uppdrag.fel?{fel:'Projektets uppdrag kunde inte läsas, så fastnade uppdrag är okända'}
  :misslyckade.length?await las(()=>lasVy('zeus_felko',DRIFT_V3.felko,q=>q.in('id',misslyckade).limit(100))):{data:[]};
 const budgetIds=rader.filter(t=>STYR_AKTIV.includes(t.status)||t.status==='failed'&&t.i_felko===true).map(t=>t.id).slice(0,100);
 const ubudget=uppdrag.fel?{fel:'Projektets uppdrag kunde inte läsas, så uppdragens budget är okänd'}
  :budgetIds.length?await las(()=>lasVy('zeus_uppdrag_budget',STYR_V3.ubudget,q=>q.in('task_id',budgetIds).limit(100))):{data:[]};
 return {pid,version,projekt,forlopp,infra,drift,mal,krav,steg,utf,mtid,uppdrag,felko,ubudget,plan,inst,tillagg};
}
