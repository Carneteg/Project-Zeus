// ---------- v3: Cockpit (O5 + O7) — agent- och projektnivå live, med riktig data ----------
// O5 (#487) ritade vyn ur kontrakterade vyer. O7 (#490) lägger mockupernas live-lager ovanpå:
// docs/ux/cockpit-mockups/D-nodkarta-swarm.html (flik Agenter) och E-projekt-niva.html (flik Projekt)
// är normativ referens. Samma beteenden: ringar som andas, linjer som pulserar, datapaket åt båda
// hållen, rullande miniloggar, count-up, beslutsstack, detaljlåda och ägarkontroller.
//
// Skillnaden mot mockupen: där drivs allt av setInterval och Math.random. Här är loggraderna verkliga
// dataförändringar mellan två läsningar (30 s-cykeln i 10-rutter): en ny eller ändrad rad i zeus_vaxel_log
// eller zeus_handelselogg ger en glidande loggrad. Den första läsningen är baslinje. Inget hittas på.
// Cockpit A (Tobias 2026-11-06): puls, paket och "arbetar" visas BARA för en nod som har ett jobb som körs
// med en färsk livssignal (36-sanning.js: steg, växelanrop eller köragentens puls inom 10 min). Ingen nod
// andas av sig själv, navet arbetar bara när något körs, och när datan är inaktuell stannar all rörelse.
// SYSTEM LIVE är ersatt av en statusrad med webb, schemaläggare, antal jobb och datans ålder.
//
// Datakällor: zeus_providers (alla leverantörer, aktiv/avstängd, namn), zeus_vaxel_log (anrop),
// zeus_trad_korningar (körningar som pågår: startade, inte klara), zeus_kostnadsposter (vilket projekt ett anrop hör till),
// zeus_agent_aktivitet (byggagenterna via GitHub, O7e), zeus_modell_budget_status, zeus_projekt_status, zeus_cell_ekonomi, zeus_projekt_puls() (läge och
// delar), zeus_milstolpar_status, zeus_felko, zeus_handelselogg och zeus_beslutsko (+ zeus_agarbeslut
// för fragat_av, så att stoppvaktens frågor hamnar överst).
// Ägaråtgärder med riktig mottagare kopplas live: pausa/återuppta (zeus_projekt_pausa, 081) och
// korrigera riktning / planera nästa steg (zeus_riktning_korrigera, 210). Auktoritet, kill och svar
// på beslut har ingen RPC som ägaren anropar härifrån; de länkar till Styrning, Ekonomi och
// Beslutskön. Ingen knapp låtsas agera.
const CK_SCHEMAS={
 vaxel:@contract("views/zeus_vaxel_log.row.schema.json"),
 projekt:@contract("views/zeus_projekt_status.row.schema.json"),
 mbudget:@contract("views/zeus_modell_budget_status.row.schema.json"),
 milstolpar:@contract("views/zeus_milstolpar_status.row.schema.json"),
 felko:@contract("views/zeus_felko.row.schema.json"),
 kostnadspost:@contract("views/zeus_kostnadsposter.row.schema.json"),
 lev:@contract("views/zeus_providers.row.schema.json"),
 korning:@contract("views/zeus_trad_korningar.row.schema.json"),
 agentakt:@contract("views/zeus_agent_aktivitet.row.schema.json"),
 infra:@contract("views/zeus_projekt_infrastruktur.row.schema.json"),
 riktningArgs:@contract("rpc/zeus_riktning_korrigera.args.schema.json"),
 riktningSvar:@contract("rpc/zeus_riktning_korrigera.response.schema.json"),
};
const CK_FARG={anthropic:'light-dark(#9d5038,#e9af96)',mistral:'var(--zeus)',gemini_vertex_eu:'var(--projekt)',gemini_aistudio:'var(--projekt)',moonshot:'light-dark(#286c76,#9adce1)',openai:'var(--lank)',jev:'var(--varning)',deepseek:'var(--moln)',xiaomi_mimo:'light-dark(#985a91,#deb1d7)'};
const ckFarg=p=>Object.hasOwn(CK_FARG,p)?CK_FARG[p]:'var(--lank)';
// Codex är ett eget GitHub-agentflöde, inte växeln; OpenAI här är växelns GPT-anrop.
const CK_LEV_NAMN={anthropic:'Anthropic (Claude)',mistral:'Mistral',gemini_vertex_eu:'Gemini (Vertex EU)',gemini_aistudio:'Gemini (AI Studio)',moonshot:'Moonshot (Kimi)',openai:'OpenAI (GPT)',jev:'Jev',deepseek:'DeepSeek (Flash)',xiaomi_mimo:'Xiaomi MiMo (Pro)'};
// Namnet ur zeus_providers när det finns (ägaren kan ändra det), annars det inbyggda. På kartan används
// det korta namnet när ägarens är för långt för att få plats mellan noderna; hela namnet står i lådan.
let ckLevRader=new Map();
const ckLevNamn=p=>ckLevRader.get(p)?.namn||CK_LEV_NAMN[p]||p;
const ckLevKortNamn=p=>{const n=ckLevNamn(p);return n.length<=20?n:(CK_LEV_NAMN[p]||n.slice(0,19)+'…');};
const lasVaxelLogg=()=>lasVy('zeus_vaxel_log',CK_SCHEMAS.vaxel,q=>q.order('created_at',{ascending:false}).limit(120));
const lasProjektStatus=()=>lasVy('zeus_projekt_status',CK_SCHEMAS.projekt,q=>q);
const lasModellBudget=()=>lasVy('zeus_modell_budget_status',CK_SCHEMAS.mbudget,q=>q);
const lasMilstolparStatus=()=>lasVy('zeus_milstolpar_status',CK_SCHEMAS.milstolpar,q=>q.limit(400));
const lasFelko=()=>lasVy('zeus_felko',CK_SCHEMAS.felko,q=>q.order('felko_at',{ascending:false}).limit(50));
// Leverantörerna, körningarna, byggagenterna och infraraden är tillägg på kartan. Kan en av dem inte läsas
// (eller bryter en rad kontraktet) blir svaret null: kartan ritas med det övriga, och statusraden säger
// "Källa otillgänglig" med källans namn. Ett läsfel blir aldrig en tom lista som ser ut som "inget finns".
const ckEllerNull=p=>p.catch(()=>null);
const lasLeverantorer=()=>ckEllerNull(lasVy('zeus_providers',CK_SCHEMAS.lev,q=>q.order('id')));
// O7e: byggagenternas PR-aktivitet (221). Okänd lista: korten säger "källa otillgänglig".
const lasAgentAktivitet=()=>ckEllerNull(lasVy('zeus_agent_aktivitet',CK_SCHEMAS.agentakt,q=>q.order('agent')));
// Zeus egen cell (211) känns igen på sin infrarad: zeus_projekt_status har varken repo, slug eller sjalv
// (arbetsyta är arbetsytans slug, inte projektets). Okänd infrarad: cellen ritas som ett projekt.
const lasProjektInfra=()=>ckEllerNull(lasVy('zeus_projekt_infrastruktur',CK_SCHEMAS.infra,q=>q));
// Publicerad eller inte (zeus_projekt_drift): avgör kolumnen MARKNAD. Kan källan inte läsas visas fasen som förut.
const lasCkDrift=()=>ckEllerNull(lasVy('zeus_projekt_drift',STYR_V3.drift,q=>q.limit(200)));
// Okända körningar: antalet jobb är okänt, inte noll.
const lasKorningar=()=>ckEllerNull(lasVy('zeus_trad_korningar',CK_SCHEMAS.korning,q=>q.order('startad_at',{ascending:false,nullsFirst:false}).limit(200)));
const CK_KALLNAMN={leverantorer:'zeus_providers',korningar:'zeus_trad_korningar',agentAktivitet:'zeus_agent_aktivitet',infra:'zeus_projekt_infrastruktur',drift:'zeus_projekt_drift',vaxelManad:'zeus_vaxel_log (månaden)'};
// Vilket projekt varje växelanrop hör till: zeus_kostnadsposter (kalla ai, post_id = anropets id)
// tar projektet från uppdraget eller byggordern. Kan vyn inte läsas blir kopplingen tom och kortet
// säger ärligt "ej tilldelad" i stället för att gissa.
async function lasVaxelProjekt(vaxel){
 const ids=vaxel.map(r=>r&&r.id).filter(Boolean);
 if(!ids.length)return new Map();
 try{
  const {data,error}=await sb.from('zeus_kostnadsposter').select('*').eq('kalla','ai').in('post_id',ids);
  if(error||!Array.isArray(data))return new Map();
  return new Map(data.filter(r=>schemaCheck(CK_SCHEMAS.kostnadspost,r)&&r.project_id).map(r=>[r.post_id,r.project_id]));
 }catch{return new Map();}
}
function ckSedan(iso){if(!iso)return null;const s=(Date.now()-Date.parse(iso))/1000;if(!Number.isFinite(s)||s<0)return null;return s;}
function ckSedanText(iso){const s=ckSedan(iso);if(s===null)return 'aldrig';if(s<90)return 'just nu';if(s<3600)return Math.round(s/60)+' min sedan';if(s<86400)return Math.round(s/3600)+' h sedan';return Math.round(s/86400)+' d sedan';}
// Status ur verklig aktivitet: aktiv <15 min, väntar <6 h, annars inaktiv. Ingen status hittas på.
function ckLevStatus(senast){const s=ckSedan(senast);if(s===null)return 'inaktiv';if(s<900)return 'aktiv';if(s<21600)return 'vantar';return 'inaktiv';}
// Ålder på senaste anropet, för nodens blekning: nu <15 min, timmar <6 h, dygn <24 h, annars gammal.
function ckAlder(senast){const s=ckSedan(senast);if(s===null)return 'aldrig';if(s<900)return 'nu';if(s<21600)return 'timmar';if(s<86400)return 'dygn';return 'gammal';}
// Pågående körningar (zeus_trad_korningar): startade, inte klara, i ett arbetande läge. En körning som
// står i "running" längre än 6 h räknas inte (samma gräns som stoppvakten); den visas inte som arbete.
// modell är "leverantör/modell" ur växelns senaste anrop för körningen; saknas den hör körningen till
// kontrollplanet. Varje körning räknas en gång (samma uppdrag kan nås från flera meddelanden).
// Cockpit A: en körning med ett uppdrag räknas bara när uppdraget har en färsk livssignal (jobb.farska);
// en körning utan uppdrag (ett svar i dialogen) bara när den startade inom livssignalens gräns.
const CK_PAGAR=new Set(['claimed','running','startad','reserverad']);
function ckPagaendeKandidater(korningar){
 return (korningar||[]).filter(k=>k&&!k.klar_at&&CK_PAGAR.has(k.status)&&ckSedan(k.startad_at)!==null&&ckSedan(k.startad_at)<=21600);
}
function ckPagaende(korningar,jobb){
 const sett=new Set(),ut=[];
 for(const k of ckPagaendeKandidater(korningar)){
  if(k.task_id?!(jobb&&jobb.farska.has(k.task_id)):ckSedan(k.startad_at)>LIVSSIGNAL_MAX_S)continue;
  const nyckel=k.kalla+':'+k.korning_id;if(sett.has(nyckel))continue;sett.add(nyckel);
  ut.push({...k,lev:k.modell?String(k.modell).split('/')[0]:null});
 }
 return ut;
}
function ckAggregera(vaxel,mbudget){
 const per={};
 for(const r of vaxel){
  if(!r||!r.provider)continue;
  const a=per[r.provider]||(per[r.provider]={provider:r.provider,modeller:new Set(),anrop:0,fel:0,klar:0,senast:null,senaste:null,kostnad60:0});
  a.anrop++;a.modeller.add(r.model);
  a.kostnad60+=Number(r.kostnad_sek)||0;
  if(r.status==='fel')a.fel++;if(r.status==='klar')a.klar++;
  if(!a.senast||(r.created_at||'')>a.senast){a.senast=r.created_at;a.senaste=r;}
 }
 const budget={},tak={};
 for(const b of mbudget){
  if(!b||!b.provider)continue;
  budget[b.provider]=(budget[b.provider]||0)+(Number(b.forbrukat_manad_sek)||0);
  tak[b.provider]=(tak[b.provider]||0)+(Number(b.tak_sek_manad)||0);
 }
 return {per,budget,tak};
}
const ckTal=v=>{const n=Number(v);return Number.isFinite(n)?n:0;};
const ckKl=s=>new Date(s).toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm',hour:'2-digit',minute:'2-digit'});
const ckAttr=s=>String(s).replace(/["\\]/g,'\\$&');
// Systemets minskade rörelse är standard. Ägaren kan välja rörelse för just cockpiten.
// Av-val och inaktuell data stoppar alltid kartans animationer och paket.
// Format och count-up delas med de andra vyerna (35-mc.js).
const ckRorelse=()=>ckMotionEnabled();

// ---- Tillstånd mellan läsningarna ----
let ckFlik='agenter',ckData=null,ckLadaLyssnare=false;
const ckLive={init:false,sedd:new Set(),logg:[],mini:new Map(),tl:new Map(),rik:new Map(),
 html:new Map(),sig:'',gen:0,lada:null,modal:null,pulsKo:[],pagar:new Set()};
const CK_LOGG_MAX=14,CK_MINI_MAX=4,CK_TL_MAX=8,CK_PULS_MS=2600,CK_PAKET_MS=900;

// ---- Händelser ur verklig data ----
// Varje händelse har en nyckel som ändras när raden ändras: ett växelanrop som går från reserverad
// till klar ger två händelser (order ut, resultat in), precis som mockupens växlande riktning.
const CK_UT_TYPER=new Set(['beslut','installning','budget','styrelse']);
function ckHandelserUr(d){
 const ev=[];
 for(const r of d.vaxel){
  if(!r||!r.id||!r.created_at)continue;
  const prj=d.vaxelProjekt.get(r.id)||null;
  ev.push({k:'v:'+r.id+':'+r.status,tid:r.updated_at&&r.status!=='reserverad'?r.updated_at:r.created_at,lev:r.provider,prj,kp:false,
   riktning:r.status==='reserverad'?'ut':'in',vem:(r.klass||'anrop')+':'+(r.provider||''),farg:ckFarg(r.provider),
   text:[r.model,r.status,Number(r.kostnad_sek)?kr(r.kostnad_sek):''].filter(Boolean).join(' · ')});
 }
 for(const h of d.handelser){
  if(!h||!h.tid)continue;
  if(h.kalla_id&&d.larm&&d.larm.has(h.kalla_id))continue; // ägarens svar på ett larm (217): bara i Beslutskön
  ev.push({k:'h:'+h.tid+':'+h.typ+':'+(h.kalla_id||''),tid:h.tid,lev:null,prj:h.project_id||null,kp:true,
   riktning:CK_UT_TYPER.has(h.typ)?'ut':'in',vem:h.aktor||h.typ||'',farg:h.niva==='projekt'?'var(--projekt)':'var(--zeus)',
   text:(h.rubrik||'')+(h.detalj?' · '+String(h.detalj).slice(0,80):'')});
 }
 return ev.sort((a,b)=>String(a.tid).localeCompare(String(b.tid)));
}
function ckLaggTill(lista,rad,max){lista.push(rad);while(lista.length>max)lista.shift();}
function ckNodIds(e){const ids=[];if(e.lev)ids.push('lev:'+e.lev);if(e.prj)ids.push('prj:'+e.prj);if(e.kp)ids.push('kp');return ids;}
// Returnerar händelserna som är nya sedan förra läsningen. Första gången: baslinje (inga nya),
// men loggarna fylls med de senaste raderna så att vyn inte står tom.
function ckDiff(d){
 const ev=ckHandelserUr(d);
 const nya=ev.filter(e=>!ckLive.sedd.has(e.k));
 for(const e of nya)ckLive.sedd.add(e.k);
 if(ckLive.sedd.size>3000)ckLive.sedd=new Set(ev.map(e=>e.k));
 const lagg=list=>{for(const e of list){
  ckLaggTill(ckLive.logg,e,CK_LOGG_MAX);
  for(const id of ckNodIds(e)){
   if(!ckLive.mini.has(id))ckLive.mini.set(id,[]);ckLaggTill(ckLive.mini.get(id),e,CK_MINI_MAX);
   if(!ckLive.tl.has(id))ckLive.tl.set(id,[]);ckLaggTill(ckLive.tl.get(id),e,CK_TL_MAX);
  }}};
 if(!ckLive.init){ckLive.init=true;lagg(ev);return [];}
 lagg(nya);
 return nya;
}

// ---- Lägen per nod ----
function ckLevLage(p,a,budget,tak){
 const st=ckLevStatus(a?.senast);
 const overTak=tak[p]>0&&budget[p]>=tak[p];
 const stoppad=overTak||(a?.senaste?.status==='fel');
 return {st,stoppad,orsak:overTak?'Månadstaket för leverantören är nått':a?.senaste?.status==='fel'?('Senaste anropet föll'+(a.senaste.fel?': '+String(a.senaste.fel).slice(0,80):'')):''};
}
// "arbetar" kräver ett jobb för projektet med färsk livssignal. Säger pulsen arbetar men inget jobb har en
// färsk signal blir läget "tyst": noden står still och texten säger att signalen saknas.
function ckPrjLage(p,jobbProjekt){
 const puls=pulsData&&pulsData.get?pulsData.get(p.project_id):null;
 if(jobbProjekt&&jobbProjekt.has(p.project_id))return {lage:'arbetar',puls};
 if(p.status==='dödad')return {lage:'dodad',puls};
 if(p.status==='pausad')return {lage:'pausad',puls};
 if(puls&&puls.lage==='star_still')return {lage:'stillast',puls};
 if(puls&&puls.lage==='arbetar')return {lage:'tyst',puls};
 return {lage:'vantar',puls};
}
const CK_FASER=[['IDÉ',250],['ANALYS',430],['BYGGE',610],['MARKNAD',790]];
// Kolumnen för en känd fas, annars -1. Bara Lansering, Intäkt och Skala är MARKNAD; Pausat, Stoppad,
// Avvecklat, tom och okänd fas är ingen kolumn (Tobias 2026-11-05: Zeus egen cell gick till MARKNAD
// för att allt okänt hamnade där).
function ckFasKand(fas){const f=String(fas||'').trim().toLowerCase();
 if(/^id[eé]/.test(f))return 0;if(/analys|valid|utred|plan/.test(f))return 1;if(/bygg|utveckl/.test(f))return 2;
 if(/^(lansering|int[äa]kt|skala)/.test(f))return 3;return -1;}
// Okänd eller pausad fas: projektets senaste kända fas (sedd i en tidigare läsning), annars IDÉ.
function ckFasIndex(fas,senaste){const i=ckFasKand(fas);if(i>=0)return i;const j=ckFasKand(senaste);return j>=0?j:0;}
// Ett aktivt, publicerat projekt som inte byggs står under MARKNAD (Tobias 2026-12-24: "Rätta att Elpriskollen
// står under Analys fast den är publicerad"). Fasen i databasen ligger kvar på Validering efter publiceringen.
// Ett projekt i Bygge stannar där: en publicerad prototyp är inte en färdig produkt.
// Zeus eget testprojekt (Rökprovets sandlåda) är publicerat men ingen produkt och flyttas aldrig.
const ckPublicerad=(p,drift)=>p.status==='aktiv'&&p.project_id!==IDE_ROKPROV_PROJEKT&&(drift||[]).some(r=>r&&r.project_id===p.project_id&&r.url&&r.publicerad_at)&&[0,1].includes(ckFasKand(p.fas));
const ckFasText=q=>q.publicerad?'Publicerad':String(q.p.fas||'');
const ckSenasteFas=new Map();
// Zeus egen cell: infraradens sjalv, eller exakt Zeus repo eller slug (211). Fälten prövas också på
// projektraden ifall vyn en dag bär dem.
const CK_SJALV_REPO='Carneteg/Project-Zeus',CK_SJALV_SLUG='project-zeus';
const ckArSjalvRad=r=>!!r&&(r.sjalv===true||r.repo===CK_SJALV_REPO||r.slug===CK_SJALV_SLUG);
const ckArSjalv=(p,infra,celler=[])=>{
 if(!p)return false;
 if(!Array.isArray(celler))throw new Error('Cellernas identitet kunde inte verifieras');
 return ckArSjalvRad(p)||celler.some(c=>c.project_id===p.project_id&&c.egen_cell)||(infra||[]).some(r=>r&&r.project_id===p.project_id&&ckArSjalvRad(r));
};
function ckSenasteVaxelPerProjekt(d){
 const m=new Map();
 for(const r of d.vaxel){if(!ckArbObserveratAnrop(r))continue;const pid=d.vaxelProjekt.get(r.id);if(!pid)continue;
  const f=m.get(pid);if(!f||String(r.updated_at||r.created_at)>String(f.updated_at||f.created_at))m.set(pid,r);}
 // Uppdragets uttryckliga projektkoppling finns före kostnadsradens eftersläpande projektion.
 // Samma observerade modell som kortet får därför också uppdatera projektets markör.
 for(const t of ckBild(d).tasks){
  if(!t.projectId||!t.model||!t.provider)continue;
  const obs=t.modelHistory.find(l=>l.model===t.model&&l.provider===t.provider);if(!obs)continue;
  const r={id:obs.id,provider:t.provider,model:t.model,created_at:obs.time,updated_at:obs.time},f=m.get(t.projectId);
  if(!f||Date.parse(r.updated_at)>Date.parse(f.updated_at||f.created_at))m.set(t.projectId,r);
 }
 return m;
}

// ---- SVG-strängar (all data via esc) ----
function ckNodSvg(n){
 // n: {id,x,y,r,farg,klass,namn,sub,subKlass,mitt,ring,agent,titel}
 const r=n.r;
 let h='<g class="'+['nod',...String(n.klass||'').split(/\s+/)].filter(Boolean).join(' ')+'" style="color:'+n.farg+'" data-ck-k="nod:'+esc(n.id)+'" data-ck-nodg="'+esc(n.id)+'" data-ck-nod="'+esc(n.id)+'" role="button" tabindex="0" aria-label="'+esc((n.etikett||n.namn)+', '+n.sub)+'">'
  +'<circle class="statusring" cx="'+n.x+'" cy="'+n.y+'" r="'+(r+6)+'" style="stroke:'+n.farg+'"></circle>';
 if(n.ring){
  const rr=r-5,C=2*Math.PI*rr,off=C*(1-Math.max(0,Math.min(1,n.ring.andel)));
  h+='<circle cx="'+n.x+'" cy="'+n.y+'" r="'+rr+'" class="bana"></circle>'
   +(Number.isFinite(n.ring.andel)?'<circle class="bage" cx="'+n.x+'" cy="'+n.y+'" r="'+rr+'" style="stroke:'+n.farg+';stroke-dasharray:'+C.toFixed(1)+';stroke-dashoffset:'+off.toFixed(1)+'" transform="rotate(-90 '+n.x+' '+n.y+')"><title>'+esc(n.ring.etikett)+'</title></circle>':'<title>'+esc(n.ring.etikett)+'</title>')
   +'<circle class="kropp" cx="'+n.x+'" cy="'+n.y+'" r="'+(r-9)+'" style="stroke:'+n.farg+'"></circle>';
 }else{
  h+='<circle class="ytterring" cx="'+n.x+'" cy="'+n.y+'" r="'+(r+5)+'" style="stroke:'+n.farg+'"></circle>'
   +'<circle class="kropp" cx="'+n.x+'" cy="'+n.y+'" r="'+r+'" style="stroke:'+n.farg+'"></circle>'
   +'<circle class="ck-inner" cx="'+n.x+'" cy="'+n.y+'" r="'+(r-10)+'"></circle>'
   +(n.symbol?'':'<circle cx="'+n.x+'" cy="'+n.y+'" r="'+(r*0.35).toFixed(1)+'" style="fill:'+n.farg+';opacity:.85"></circle>');
 }
 if(n.symbol)h+='<text class="nod-symbol" x="'+n.x+'" y="'+(n.y+9)+'" text-anchor="middle">'+esc(n.symbol)+'</text>';
 if(n.mitt!=null)h+='<text class="nod-mitt" x="'+n.x+'" y="'+(n.y+4)+'" text-anchor="middle">'+esc(n.mitt)+'</text>';
 h+='<text class="nod-namn" x="'+n.x+'" y="'+(n.y+r+(n.ring?18:22))+'" text-anchor="middle">'+esc(n.namn)+'</text>'
  +'<text class="nod-sub '+(n.subKlass||'')+'" x="'+n.x+'" y="'+(n.y+r+(n.ring?34:38))+'" text-anchor="middle">'+esc(n.sub)+'</text>';
 if(n.agent)h+='<circle class="agentprick" cx="'+(n.x+r-4)+'" cy="'+(n.y-r+4)+'" r="7" style="fill:'+n.agent.farg+'"><title>'+esc(n.agent.titel)+'</title></circle>';
 return h+'</g>';
}
function ckLinjeSvg(id,d,farg,klass){
 return '<g data-ck-k="linje:'+esc(id)+'"><path class="flode '+klass+'" data-ck-linje="'+esc(id)+'" d="'+d+'" style="stroke:'+farg+'"></path>'
  +'<circle class="paket" data-ck-paket="'+esc(id)+'" r="3.5" cx="-20" cy="-20" style="fill:'+farg+'"></circle></g>';
}
function ckHubSvg(x,y,r,namn,sub,halo,arbetar){
 const redo=!arbetar&&!ckInaktuellNu()&&ckData&&ckBild(ckData).activeCount!==null&&!ckBild(ckData).unknownCount;
 return '<g class="nod'+(arbetar?' arbetar':redo?' redo':'')+' hub" data-ck-k="hub" data-ck-nod="all" role="button" tabindex="0" aria-label="Zeus, '+esc(sub)+'" style="color:var(--du)">'
  +'<defs><radialGradient id="ckHubGradient" cx="38%" cy="28%" r="80%"><stop offset="0" stop-color="#a18cce"/><stop offset=".55" stop-color="#63528d"/><stop offset="1" stop-color="#29273e"/></radialGradient></defs>'
  +'<circle cx="'+x+'" cy="'+y+'" r="'+halo+'" class="halo"></circle>'
  +'<circle class="statusring" cx="'+x+'" cy="'+y+'" r="'+(r+8)+'" style="stroke:var(--du)"></circle>'
  +'<circle class="kropp hubkropp" cx="'+x+'" cy="'+y+'" r="'+r+'"></circle>'
  +'<text class="hub-label" x="'+x+'" y="'+(y-5)+'" text-anchor="middle">ZEUS</text>'
  +'<text class="hub-caption" x="'+x+'" y="'+(y+15)+'" text-anchor="middle">KONTROLLPLAN</text>'
  +'<text class="nod-namn hubnamn" x="'+x+'" y="'+(y+r+35)+'" text-anchor="middle">'+esc(sub)+'</text>'
  +'<text class="nod-sub" x="'+x+'" y="'+(y+r+53)+'" text-anchor="middle">Klicka för att följa arbetet</text></g>';
}
// Arbetar: bara ett jobb som körs med färsk signal, och bara när datan inte är inaktuell.
const ckArbetar=id=>ckLive.pagar.has(id)&&!ckInaktuellNu();
function ckInaktuellNu(){return !!ckFel||farskInaktuell('cockpit');}
let ckFel=null;const ckKallTid={};

// ---- Flik Agenter (mockup D) ----
// Sjutton fasta platser runt kontrollplanet (O7d: alla leverantörer i zeus_providers, elva sedan 244).
// Platserna ligger i fyra kolumner (x 90, 270, 630, 810) och mittkolumnen överst (450), på fyra rader
// (y 64, 200, 336, 472). Kolumnerna står 180 isär och etiketterna är högst ~170 breda (namn på 20 tecken);
// raderna står 136 isär och en nod tar 46 över och 88 under mitten (kropp, namn, underrad). Navet (450,290,
// glorian 82, etiketter till y 390) och händelseloggen (450,482) står i mitten, och ingen plats ligger i
// deras kolumn utom den översta. Ordningen ger ringen först (sidorna, övre raden, nedre paret bredvid
// händelseloggen), sedan hörnen och sist den inre ringen. Varje leverantör får en egen plats: fler än 17
// läggs på extra rader under kartan och viewBox växer med dem (ckDPos), aldrig i%längd.
// tests/test_cockpit_live.py prövar att inga etiketter krockar vid 1280 och 390 px med 9, 11 och 14.
const CK_D_POS=[[90,200],[810,200],[90,336],[810,336],[450,64],[270,64],[630,64],[270,472],[630,472],
 [90,64],[810,64],[90,472],[810,472],[270,200],[630,200],[270,336],[630,336]];
const CK_D_HOJD=560,CK_D_RAD=136;
function ckDPos(i){if(i<CK_D_POS.length)return CK_D_POS[i];const j=i-CK_D_POS.length;return [90+180*(j%5),CK_D_HOJD+48+CK_D_RAD*Math.floor(j/5)];}
const ckDHojd=n=>CK_D_HOJD+CK_D_RAD*Math.ceil(Math.max(0,n-CK_D_POS.length)/5);
// Alla leverantörer i zeus_providers får en nod, plus de som bara syns i loggen eller budgeten.
// lage: avstangd (aktiv=false i zeus_providers), aktiv (<15 min), vilar (äldre anrop), aldrig (inga anrop
// i loggen och ingen förbrukning denna månad). Ordningen är stabil: aktiva, vilande, aldrig använda,
// avstängda; inom varje grupp efter id. Positionerna byter då bara plats när en leverantör byter grupp.
const CK_LAGE_ORDNING={aktiv:0,vilar:1,aldrig:2,avstangd:3};
function ckAgentModell(d){
 const {per,budget,tak}=ckAggregera(d.vaxel,d.mbudget);
 const rader=new Map((d.leverantorer||[]).map(r=>[r.id,r]));
 const levIds=[...new Set([...rader.keys(),...Object.keys(per),...Object.keys(tak),...[...ckBild(d).byProvider.keys()].filter(Boolean)])];
 const pagar=ckAktivaKorningar(d);
 const lev=levIds.map(p=>{
  const rad=rader.get(p)||null,a=per[p]||null,l=ckLevLage(p,a,budget,tak);
  // Kostnaden: budgetvyns rad när den finns, annars månadens summa ur anropsloggen (aldrig 0 för en saknad rad).
  const kost=levKostnad(p,budget,d.vaxelManad);
  const avstangd=!!rad&&rad.aktiv===false,egna=pagar.filter(k=>k.lev===p);
  // En körning som pågår gör leverantören aktiv även innan dess första anrop syns i loggen.
  const alder=avstangd?'avstangd':egna.length?'nu':a?ckAlder(a.senast):((kost.belopp||0)>0?'gammal':'aldrig');
  const lage=egna.length?'aktiv':avstangd?'avstangd':alder==='aldrig'?'aldrig':'vilar';
  return {p,a,...l,signalSaknas:(ckBild(d).byProvider.get(p)||[]).some(t=>t.state==='unknown'),st:egna.length?'aktiv':'inaktiv',stoppad:l.stoppad&&!avstangd&&!egna.length,rad,avstangd,alder,lage,pagar:egna,b:kost.belopp,bKalla:kost.kalla,bMinst:kost.minst,t:tak[p]||0};
 }).sort((x,y)=>(CK_LAGE_ORDNING[x.lage]-CK_LAGE_ORDNING[y.lage])||x.p.localeCompare(y.p));
 const kanda=new Set(lev.map(l=>l.p));
 return {lev,budget,tak,per,pagar,pagarHub:pagar.filter(k=>!k.lev||!kanda.has(k.lev))};
}
// Avstängd: anteckningens första mening om ägaren skrivit en, annars bara "avstängd".
function ckAvstangdText(l){const a=String(l.rad?.anteckning||'').trim();if(!a)return 'avstängd';const m=a.match(/^.*?[.!?](\s|$)/);return (m?m[0]:a).trim().slice(0,160);}
// Månadens kostnad med källa: budgetvyn, anropsloggen (ingen budgetrad) eller okänd (loggen kunde inte läsas).
function ckKostSpan(l){
 if(l.b==null)return '<span class="dampad" title="Ingen budgetrad och anropsloggen kunde inte läsas">okänt</span>';
 return (l.bMinst?'minst ':'')+ckTalSpan(l.b,'kr')+(l.bKalla==='logg'?' <span class="dampad" title="Ingen rad i zeus_modell_budget_status; summan är månadens anrop i zeus_vaxel_log">ur loggen</span>':'');
}
function ckLevSub(l){
 if(l.pagar.length)return l.pagar.length+' UPPDRAG ARBETAR';
 if(l.signalSaknas)return 'SIGNAL SAKNAS';
 if(l.avstangd)return '■ AVSTÄNGD';
 if(l.stoppad)return 'SENASTE ANROP: FEL';
 if(l.lage==='aldrig')return 'INGA ANROP VISAS';
 if(!l.a)return 'VILAR · ÄLDRE ÄN LOGGEN';
 return 'VILAR · '+ckSedanText(l.a.senast).toUpperCase();
}
function ckKartaAgenter(d,m){
 const HX=450,HY=290;
 let linjer='',noder='';
 m.lev.forEach((l,i)=>{
  const [x,y]=ckDPos(i);
  const id='lev:'+l.p;
  const dd='M'+HX+','+HY+' C'+(HX+(x-HX)*0.38).toFixed(0)+','+(HY+(y-HY)*0.27).toFixed(0)+' '+(HX+(x-HX)*0.73).toFixed(0)+','+(HY+(y-HY)*0.67).toFixed(0)+' '+x+','+y;
  const arb=ckArbetar(id),dampad=!arb&&(l.stoppad||l.avstangd);
  linjer+=ckLinjeSvg(id,dd,ckFarg(l.p),(!arb&&l.avstangd?'avstangd':!arb&&l.stoppad?'stoppad':'alder-'+l.alder)+(arb?' aktiv':''));
  noder+=ckNodSvg({id,x,y,r:40,farg:ckFarg(l.p),klass:(!arb&&l.avstangd?'avstangd':!arb&&l.stoppad?'stoppad':'alder-'+l.alder+(l.lage!=='aktiv'?' vilar':''))+(arb?' arbetar':''),
   namn:ckLevKortNamn(l.p),symbol:({anthropic:'A',openai:'◎',mistral:'M',moonshot:'K',gemini_vertex_eu:'V',gemini_aistudio:'✧',deepseek:'D',xiaomi_mimo:'m',jev:'J'})[l.p]||ckLevKortNamn(l.p)[0],etikett:ckLevNamn(l.p),sub:ckLevSub(l),subKlass:l.stoppad?'stopp':l.avstangd?'avst':l.pagar.length?'arb':''});
 });
 const kpd='M'+HX+','+HY+' C'+HX+',360 '+HX+',430 '+HX+',482';
 linjer+=ckLinjeSvg('kp',kpd,'var(--dampad)',ckArbetar('kp')?'aktiv':'');
 noder+=ckNodSvg({id:'kp',x:HX,y:482,r:34,farg:'var(--dampad)',klass:ckArbetar('kp')?'arbetar':'',namn:'Händelseloggen',symbol:'≋',sub:'BESLUT & RESULTAT'});
 return '<svg class="ck-svg" viewBox="0 0 900 '+ckDHojd(m.lev.length)+'" preserveAspectRatio="xMidYMid meet" role="img" aria-label="'+esc('Kontrollplanet med '+m.lev.length+' leverantörer')+'">'
  +linjer+noder+ckHubSvg(HX,HY,62,'Kontrollplan · Zeus',ckArbetsAntalText(d),82,m.pagar.length>0&&!ckInaktuellNu())+'</svg>';
}
function ckPagarText(k){return 'Arbetar: '+[k.via,k.modell,k.kalla==='moln'?'molnkörning':''].filter(Boolean).join(' · ')+' · startad '+ckSedanText(k.startad_at);}
// Historiken är begränsad; den verifierar varken livstidsanvändning eller API-tillgång.
function ckHistorikText(l){
 return 'Inga anrop bland de 120 senaste. '+(l.b==null?'Månadens förbrukning är okänd. ':'Ingen registrerad förbrukning denna månad. ')+'API-tillgång är inte verifierad här.';
}
function ckLevUppgift(l){
 const a=l.a;
 if(l.avstangd)return 'AVSTÄNGD — '+ckAvstangdText(l);
 if(l.stoppad)return 'STOPPAD — '+l.orsak+'.';
 if(l.pagar.length)return ckPagarText(l.pagar[0])+(l.pagar.length>1?' (+'+(l.pagar.length-1)+' till)':'');
 if(a?.senaste)return 'Senast: '+[a.senaste.model,a.senaste.klass,a.senaste.status].filter(Boolean).join(' · ')+' · '+ckSedanText(a.senast);
 if(l.lage==='aldrig')return ckHistorikText(l);
 return 'Förbrukning denna månad, men inga anrop bland växelns 120 senaste.';
}
function ckKortAgenter(d,m){
 return m.lev.map(l=>{
  const id='lev:'+l.p,a=l.a;
  const roll=a?.senaste?.klass||'leverantör';
  return '<div class="ck-kort'+(l.avstangd?' avstangd':l.stoppad?' stoppad':'')+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0">'
   +'<div class="huvud"><span class="prick'+(!l.avstangd&&!l.stoppad&&l.pagar.length&&ckArbetar(id)?' pulserar':'')+'" style="background:'+ckFarg(l.p)+'"></span>'
   +'<span class="namn" style="color:'+ckFarg(l.p)+'">'+esc(ckLevNamn(l.p))+'</span>'
   +(l.avstangd?'<span class="badge avst">AVSTÄNGD</span>':l.stoppad?'<span class="badge stopp">STOPPAD</span>':l.lage==='aldrig'?'<span class="badge aldrig">INGA ANROP VISAS</span>':'<span class="roll">'+esc(roll)+'</span>')+'</div>'
   +'<div class="uppgift">'+esc(ckLevUppgift(l))+'</div>'
   +'<div class="ck-minilogg" data-ck-lista="mini:'+esc(id)+'">'+ckMiniRader(id)+'</div>'
   +'<div class="ck-stapel"><i style="width:'+(l.t&&l.b!=null?Math.min(100,Math.round(l.b/l.t*100)):0)+'%;background:'+ckFarg(l.p)+'"></i></div>'
   +'<div class="fot"><span>'+esc((a?a.anrop:0)+' anrop'+(a&&a.fel?' · '+a.fel+' fel':''))+'</span><span>'+ckKostSpan(l)+(l.t?' / '+esc(kr(l.t)):'')+'</span></div>'
   +'</div>';
 }).join('');
}

// ---- Byggagenter via GitHub (O7e) ----
// Codex, Claude Code, koordinatorn och Zeus byggare arbetar genom PR:er, inte genom växeln. De får
// en egen rad kort under leverantörerna i stället för fler noder i kartan: de nio leverantörsnoderna och
// deras etiketter behåller sina platser, och en rad HTML-kort kan inte krocka vid någon bredd eller med
// bredare reservtypsnitt. Fyra fasta kort, även utan rad i vyn. research och annat får ingen egen plats.
// Källan är zeus_agent_aktivitet, som GitHub-jobbet fyller var tionde minut: aktiviteten ligger upp till
// ~10 min efter, och det står på raden och i lådan. Grenprefixet koordinator/ (agenten kimi i 221) visas som
// Codex samordnar enligt ägarbeslut 2026-11-07; gamla agent-ID:n behålls för historiken. Prefixet och agentens id är oförändrade.
const CK_BYGG=[['codex','Codex · samordnar','var(--lank)'],['claude_code','Claude Code','var(--moln)'],['kimi','Koordinator (äldre källa)','var(--du)'],['zeus_byggare','Zeus byggare','var(--zeus)']];
const CK_GITHUB_PR='https://github.com/Carneteg/Project-Zeus/pull/';
const CK_BYGG_KALLA='via GitHub · uppdateras var 10:e min';
function ckByggModell(d){
 const okand=d.agentAktivitet==null;
 const rader=new Map((d.agentAktivitet||[]).map(r=>[r.agent,r]));
 return CK_BYGG.map(([agent,namn,farg])=>{
  const rad=rader.get(agent)||null;
  const alder=rad?ckAlder(rad.senaste_aktivitet):'aldrig';
  const lage=okand?'okand':!rad?'aldrig':alder==='nu'?'aktiv':'vilar';
  return {agent,namn,farg,rad,alder:okand?'aldrig':alder,lage};
 });
}
function ckByggSub(b){
 if(b.lage==='okand')return 'KÄLLA OTILLGÄNGLIG';
 if(!b.rad)return 'INGEN AKTIVITET RAPPORTERAD';
 return (b.lage==='aktiv'?'AKTIV · ':'VILAR · ')+ckSedanText(b.rad.senaste_aktivitet).toUpperCase();
}
function ckByggPrText(r){return '#'+r.senaste_pr+' '+String(r.senaste_titel||'');}
function ckKortBygg(d){
 return ckByggModell(d).map(b=>{
  const id='bygg:'+b.agent,r=b.rad;
  return '<div class="ck-kort ck-bygg alder-'+b.alder+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0" aria-label="'+esc(b.namn+', '+ckByggSub(b))+'">'
   +'<div class="huvud"><span class="prick" style="background:'+b.farg+'"></span>'
   +'<span class="namn" style="color:'+b.farg+'">'+esc(b.namn)+'</span></div>'
   +'<div class="ck-bygg-status">'+esc(ckByggSub(b))+'</div>'
   +'<div class="uppgift">'+esc(r?'Senaste PR: '+ckByggPrText(r):b.lage==='okand'?'zeus_agent_aktivitet kunde inte läsas; aktiviteten är okänd.':'Ingen aktivitet rapporterad från GitHub ännu.')+'</div>'
   +'<div class="fot"><span>'+(r?ckTalSpan(r.oppna_pr,'int'):b.lage==='okand'?'–':'0')+' öppna PR</span><span>'+(r?ckTalSpan(r.mergade_7d,'int'):b.lage==='okand'?'–':'0')+' mergade 7 d</span></div>'
   +'</div>';
 }).join('');
}
function ckByggLadaHtml(d,agent){
 const b=ckByggModell(d).find(x=>x.agent===agent);
 if(!b)return '';
 const r=b.rad;
 return '<div class="lh"><span class="lprick" style="background:'+b.farg+'"></span><div><h3>'+esc(b.namn)+'</h3><div class="roll">'+esc('BYGGAGENT · '+CK_BYGG_KALLA.toUpperCase())+'</div></div>'
  +'<button type="button" class="stang" data-ck-stang>Stäng ✕</button></div>'
  +'<div class="kropp"><div class="cockpit-statrad">'
  +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(b.lage==='aktiv'?'var(--ok)':'var(--dampad)')+'">'+esc({aktiv:'AKTIV',vilar:'VILAR',aldrig:'INGEN AKTIVITET',okand:'OKÄND'}[b.lage])+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Senast</div><div class="v">'+esc(r?ckSedanText(r.senaste_aktivitet):'aldrig')+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Öppna PR</div><div class="v">'+esc(r?String(r.oppna_pr):b.lage==='okand'?'okänt':'0')+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Mergade 7 d</div><div class="v">'+esc(r?String(r.mergade_7d):b.lage==='okand'?'okänt':'0')+'</div></div>'
  +'</div>'
  +'<div class="cockpit-sektion">Senaste PR</div>'
  +(r?'<div class="ck-orderkort"><a class="ck-prlank" data-ck-extern href="'+esc(CK_GITHUB_PR+r.senaste_pr)+'" target="_blank" rel="noopener noreferrer">'+esc(ckByggPrText(r))+'</a><br><span class="dampad">'+esc('senast '+ckSedanText(r.senaste_aktivitet))+'</span></div>'
   :'<p class="dampad">Ingen aktivitet rapporterad. Agenten har ingen PR i zeus_agent_aktivitet.</p>')
  +'<div class="cockpit-sektion">Källa</div><p class="dampad">'+esc('GitHub, rapporterat till zeus_agent_aktivitet var tionde minut. Aktiviteten kan ligga upp till ~10 min efter. Agenten härleds ur grenens prefix.')+'</p>'
  +'</div>';
}

// ---- Flik Projekt (mockup E) ----
// Cockpit A: arkiverade och avvecklade celler (dödade, fas Avvecklat) döljs som standard. Knappen i
// projektfliken visar dem. Rubrikens antal, kartan och korten räknar alltid samma urval.
let ckVisaArkiv=false;
// Projekt med ett jobb som körs med färsk signal: uppdragen (36-sanning) och körningarna i zeus_trad_korningar.
function ckJobbProjekt(d){return new Set(ckBild(d).tasks.filter(t=>t.active&&t.projectId).map(t=>t.projectId));}
function ckProjektModell(d){
 const vaxelPer=ckSenasteVaxelPerProjekt(d),jobbProjekt=ckJobbProjekt(d);
 const alla=d.projekt.filter(p=>p&&p.project_id),dolda=alla.filter(arArkiverad).length;
 const projekt=alla.filter(p=>ckVisaArkiv||!arArkiverad(p)||jobbProjekt.has(p.project_id)).map(p=>{
  const cell=d.celler.find(c=>c.project_id===p.project_id);
  const b=cell?ckTal(cell.forbrukat_manad_sek):ckTal(p.kop_sek),t=cell&&cell.budget_sek!=null&&cell.budget_sek!==''&&Number.isFinite(Number(cell.budget_sek))?Number(cell.budget_sek):null;
  let {lage,puls}=ckPrjLage(p,jobbProjekt);
  const uppdrag=ckBild(d).byProject.get(p.project_id)||[];
  if(lage==='vantar'&&uppdrag.some(t=>t.state==='unknown'))lage='tyst';
  // Behöver dig kommer ur projektens läge (308): true, false eller null (läget är okänt, aldrig "inget").
  // Codex och Qodo på #815: ett arkiverat projekt (samma arArkiverad som synlighetsfiltret: dödad eller fasen
  // Avvecklat/Arkiv) följs inte av läget; 308 saknar dödade med avsikt. Det är inget okänt läge.
  const arkiv=arArkiverad(p);
  const lageRadP=arkiv?undefined:lageRad(p.project_id,d.lage||null);
  const behov=arkiv?false:lageBehoverDig(lageRadP);
  const agent=vaxelPer.get(p.project_id)||null;
  const ring=puls&&puls.delar>0?{andel:puls.klara/puls.delar,mitt:puls.klara+'/'+puls.delar,etikett:puls.klara+' av '+puls.delar+' delar klara (godkänd plan)'}
   :{andel:t===null?null:t?b/t:0,mitt:t===null?'okänt':(t?Math.round(b/t*100):0)+'%',etikett:cell?.egen_cell?cellBudgetText(cell,d.celler):cell?'Budget denna månad: '+(t===null?'okänt · kostnad '+kr(b):kr(b)+' av '+kr(t)):'Ingen budgetcell: köpt hittills '+kr(b)};
  const kand=ckFasKand(p.fas);
  if(kand>=0)ckSenasteFas.set(p.project_id,p.fas);
  // Zeus egen cell går aldrig till marknaden: den ritas som självbygge bredvid hubben, inte i en faskolumn.
  // fasOkand: varken fasen eller en tidigare sedd fas är känd (t.ex. pausad vid första läsningen). Projektet
  // står då i IDÉ, men noden säger att fasen är okänd i stället för att låtsas att det är en idé.
  const senaste=ckSenasteFas.get(p.project_id),publicerad=ckPublicerad(p,d.drift);
  return {p,cell,b,t,lage,puls,agent,ring,uppdrag,behov,arkiv,lageRad:lageRadP,motsagelse:lage==='arbetar'&&(arArkiverad(p)||p.status==='pausad'),sjalv:ckArSjalv(p,d.infra,d.celler),publicerad,fas:publicerad?3:ckFasIndex(p.fas,senaste),fasOkand:kand<0&&ckFasKand(senaste)<0};
 });
 // De vanliga projekten: pipelinen och rubrikens antal räknar samma rader, utan självbygget.
 return {projekt,vanliga:projekt.filter(q=>!q.sjalv),sjalv:projekt.filter(q=>q.sjalv),dolda,jobbProjekt};
}
function ckKartaProjekt(d,m){
 const HX=130,HY=290;
 let h='<svg class="ck-svg" viewBox="0 0 900 560" preserveAspectRatio="xMidYMid meet" role="img" aria-label="'+esc('Pipeline med '+m.vanliga.length+' projekt')+'">';
 for(const [namn,x] of CK_FASER)h+='<rect class="ck-phase" x="'+(x-73)+'" y="42" width="156" height="498" rx="20"></rect><text class="fasetikett" x="'+x+'" y="69" text-anchor="middle">'+esc(namn)+'</text>';
 const perKol=[[],[],[],[]];for(const q of m.vanliga)perKol[q.fas].push(q);
 let linjer='',noder='';
 perKol.forEach((kol,i)=>{
  // Som mockup E: noderna sprids i höjdled så att linjerna från hubben inte ligger på varandra.
  // Självbygget (130,120) har sina etiketter ned till y ≈ 192. IDÉ-kolumnens översta nod börjar då på y 150,
  // så att dess etiketter (y+64 och uppåt) alltid ligger under satellitens, hur långt namnet än är.
  const ovre=i===0&&m.sjalv.length?150:110;
  const x=CK_FASER[i][1],bas=[200,400,160,330][i],steg=kol.length>1?Math.min(150,(490-ovre)/(kol.length-1)):0;
  const start=kol.length>1?Math.max(ovre,Math.min(bas-steg*(kol.length-1)/2,490-steg*(kol.length-1))):bas;
  kol.forEach((q,j)=>{
   const y=Math.round(start+j*steg),id='prj:'+q.p.project_id,mx=(HX+x)/2;
   const farg=q.lage==='dodad'||q.lage==='pausad'?'var(--dampad)':'var(--projekt)';
   const linjeKl=q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':'';
   linjer+=ckLinjeSvg(id,'M'+HX+','+HY+' C'+mx+','+HY+' '+mx+','+y+' '+(x-52)+','+y,farg,linjeKl+(ckArbetar(id)&&!linjeKl?' aktiv':''));
   const sub=q.motsagelse?'ARBETE RAPPORTERAT EFTER STOPP':(q.lage==='dodad'?'■ DÖDAD':q.lage==='stillast'?'■ STÅR STILL':q.lage==='pausad'?'■ PAUSAD':(ckFasText(q).toUpperCase()+' · '+(q.lage==='arbetar'?q.uppdrag.filter(t=>t.active).length+' UPPDRAG ARBETAR':q.lage==='tyst'?'INGEN FÄRSK SIGNAL':q.behov===null?'LÄGE OKÄNT':q.behov?'BEHÖVER DIG':'VÄNTAR')))
    +(q.fasOkand&&q.lage!=='arbetar'&&q.lage!=='vantar'&&q.lage!=='tyst'?' · FAS OKÄND':'');
   noder+=ckNodSvg({id,x,y,r:46,farg,klass:(q.behov?'behov ':'')+(q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':'')+(ckArbetar(id)&&q.lage==='arbetar'?' arbetar':''),
    namn:String(q.p.namn||'').slice(0,22),sub,subKlass:q.lage==='stillast'?'still':q.lage==='dodad'?'dod':'',
    ring:q.ring,mitt:q.lage==='dodad'?'✕':String(q.p.namn||'?')[0].toUpperCase(),
    agent:q.agent?{farg:ckFarg(q.agent.provider),titel:'Senast: '+ckLevNamn(q.agent.provider)+' · '+(q.agent.model||'')}:null});
  });
 });
 // Självbygget: Zeus egen cell som satellit ovanför hubben, med delarna som ring. Klick öppnar cellen som förut.
 for(const q of m.sjalv){
  const id='prj:'+q.p.project_id,x=HX,y=120,farg=q.lage==='dodad'||q.lage==='pausad'?'var(--dampad)':'var(--du)';
  const linjeKl=q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':'';
  linjer+=ckLinjeSvg(id,'M'+(HX-54)+','+HY+' C'+(HX-110)+','+HY+' '+(HX-110)+','+y+' '+(x-34)+','+y,farg,'sjalv '+linjeKl+(ckArbetar(id)&&!linjeKl?' aktiv':''));
  const sub=q.motsagelse?'ARBETE RAPPORTERAT EFTER STOPP':q.lage==='dodad'?'■ DÖDAD':q.lage==='stillast'?'■ STÅR STILL':q.lage==='pausad'?'■ PAUSAD':(q.lage==='arbetar'?'BYGGER SIG SJÄLV':q.lage==='tyst'?'INGEN FÄRSK SIGNAL':'VÄNTAR');
  noder+=ckNodSvg({id,x,y,r:34,farg,klass:'sjalv '+(q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':'')+(ckArbetar(id)&&q.lage==='arbetar'?' arbetar':''),
   namn:'Självbygge',etikett:'Självbygge, Zeus egen cell',sub,subKlass:q.lage==='stillast'?'still':q.lage==='dodad'?'dod':'',
   ring:q.ring,symbol:q.lage==='dodad'?'✕':'ϟ',
   agent:q.agent?{farg:ckFarg(q.agent.provider),titel:'Senast: '+ckLevNamn(q.agent.provider)+' · '+(q.agent.model||'')}:null});
 }
 return h+linjer+noder+ckHubSvg(HX,HY,54,'Zeus Core',ckArbetsAntalText(d),76,ckBild(d).confirmedActiveCount>0&&!ckInaktuellNu())+'</svg>';
}
// Stationen och läget ur projektens läge (308), samma rad som Arbetsrum och Portfölj. Okänt sägs som okänt.
function ckLageRad(q){
 const r=q.lageRad;
 if(q.arkiv)return '<div class="ck-lage dampad" data-ck-lage="avvecklat">'+esc(LAGE_AVVECKLAT)+'</div>';
 if(!lageKant(r))return '<div class="ck-lage styr-okand" data-ck-lage="okand">'+esc(lageOkandText(r))+'</div>';
 return '<div class="ck-lage" data-ck-lage="'+esc(r.lage)+'">'+esc(lageStationText(r))+' · <b>'+esc(lageLageText(r))+'</b>'
  +((n=>n?' · '+esc(n+(n===1?' sak väntar på dig':' saker väntar på dig')):'')(lageAntalVantar(r)))+'</div>';
}
function ckKortProjekt(d,m){
 return m.projekt.map(q=>{
  const id='prj:'+q.p.project_id,p=q.p;
  const badge=q.lage==='dodad'?'<span class="badge dod">DÖDAD</span>':q.lage==='stillast'?'<span class="badge still">STÅR STILL</span>':q.lage==='pausad'?'<span class="badge paus">PAUSAD</span>'
   :'<span class="badge fas">'+esc(ckFasText(q))+'</span>';
  const uppgift=q.lage==='stillast'?('Står still'+(q.puls?.orsak?': '+q.puls.orsak:'')+'. Stoppvakten väntar på ditt beslut.')
   :q.lage==='tyst'?('Pulsen säger arbetar, men inget jobb har en färsk livssignal (senaste 10 min). '+(q.puls?.rubrik||''))
   :q.puls?q.puls.rubrik:('Intäkt verifierad: '+kr(p.intakt_verifierad_sek)+(p.dagar_sedan_start!=null?' · '+p.dagar_sedan_start+' dagar':''));
  const agent=q.agent?'senaste modellanrop från <b style="color:'+ckFarg(q.agent.provider)+'">'+esc(ckLevNamn(q.agent.provider))+'</b> · '+esc(q.agent.model||''):'<span class="dampad">Ingen observerad modell i lästa källor</span>';
  return '<div class="ck-kort'+(q.lage==='stillast'?' stillast':q.lage==='pausad'?' pausad':q.lage==='dodad'?' dodad':'')+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0">'
   +'<div class="huvud"><span class="prick'+(q.lage==='arbetar'&&ckArbetar(id)?' pulserar':'')+'" style="background:var(--projekt)"></span><span class="namn" style="color:var(--projekt)">'+esc(p.namn||'')+'</span>'+badge+'</div>'
   +'<div class="uppgift">'+esc(uppgift)+'</div>'
   +ckLageRad(q)
   +'<div class="agent-rad"><span class="aprick" style="background:'+(q.agent?ckFarg(q.agent.provider):'var(--kant)')+'"></span>'+agent+'</div>'
   +'<div class="ck-minilogg" data-ck-lista="mini:'+esc(id)+'">'+ckMiniRader(id)+'</div>'
   +(q.t===null?'<div class="dampad">Budget: okänt</div>':'<div class="ck-stapel"><i style="width:'+(q.t?Math.min(100,Math.round(q.b/q.t*100)):0)+'%;background:var(--projekt)"></i></div>')
   +'<div class="fot"><span>'+esc(p.status||'')+'</span><span>'+ckTalSpan(q.b,'kr')+(q.t?' / '+esc(kr(q.t)):'')+'</span></div>'
   +(q.lage==='stillast'?'<div class="ck-atgarder"><button type="button" class="mini ja" data-ck-modal="riktning" data-pid="'+esc(p.project_id)+'">Planera steg</button><button type="button" class="mini auk" data-ck-modal="auktoritet" data-pid="'+esc(p.project_id)+'">Auktoritet…</button></div>':'')
   +'</div>';
 }).join('');
}

// ---- Delade delar: loggar, räknare, beslutsstack ----
function ckRad(e,kort){
 return '<div class="'+(kort?'mrad':'tl')+'" data-ck-r="'+esc(e.k)+'">'+(kort?esc(ckKl(e.tid))+' '+esc(e.text)
  :'<span class="tid">'+esc(ckKl(e.tid))+'</span><span class="vem" style="color:'+e.farg+'">'+esc(e.vem)+'</span><span class="txt">'+esc(e.text)+'</span>')+'</div>';
}
function ckMiniRader(id){return (ckLive.mini.get(id)||[]).map(e=>ckRad(e,true)).join('');}
function ckTalSpan(v,fmt){return '<span data-ck-tal="'+esc(String(ckTal(v)))+'" data-ck-fmt="'+fmt+'">'+esc(fmt==='kr'?kr(v):String(Math.round(ckTal(v))))+'</span>';}
const ckFormat=(v,fmt)=>mcFormat(v,fmt);
function ckBeslutStack(d){
 const beslut=ckUtanLarm(d);
 const stopp=new Set((d.agarRader||[]).filter(a=>a&&a.fragat_av==='stoppvakt'&&a.status==='vantar').map(a=>a.id));
 const prio={hog:0,normal:1,lag:2};
 const ko=[...beslut].sort((a,b)=>(stopp.has(b.id)-stopp.has(a.id))||((prio[a.prioritet]??1)-(prio[b.prioritet]??1))||String(b.skapad_at).localeCompare(String(a.skapad_at)));
 const visa=ko.slice(0,1);
 let h='<div class="ck-beslut-stack" data-ck-lista="stack" aria-live="polite">';
 for(const b of visa){
  const ar=stopp.has(b.id);
  h+='<div class="ck-beslut-kort" data-ck-r="'+esc(b.id)+'">'
   +'<div class="bk-titel"><span class="bk-prick"></span>'+esc(ar?'Stoppvakt · projekt står still':'Beslut väntar · '+(b.projekt?String(b.projekt).split(':')[0]:'Zeus'))+'</div>'
   +'<div class="bk-text"><b>'+esc(b.rubrik||'')+'</b>'+(b.beskrivning?' '+esc(String(b.beskrivning).slice(0,160)):'')+'</div>'
   +'<div class="bk-knappar"><a class="bk-knapp ja" href="#beslut">Öppna i Beslutskön</a>'
   +(b.project_id?'<button type="button" class="bk-knapp auktoritet" data-ck-modal="auktoritet" data-pid="'+esc(b.project_id)+'">Ge auktoritet…</button>'
    +'<button type="button" class="bk-knapp nej" data-ck-modal="riktning" data-pid="'+esc(b.project_id)+'">Planera nästa steg</button>':'')
   +'</div></div>';
 }
 if(ko.length>visa.length)h+='<div class="ck-beslut-fler" data-ck-r="fler"><a href="#beslut">+'+esc(String(ko.length-visa.length))+' till i Beslutskön →</a></div>';
 return h+'</div>';
}
// Larmen från 217 (merge_vakt, ddl_vakt) är informationsfrågor om merges och schemaändringar utanför
// verkställaren. De besvaras i Beslutskön och fyller annars cockpitens logg och stack (Tobias 2026-11-04).
const CK_LARM=new Set(['merge_vakt','ddl_vakt']);
function ckLarmIds(agarRader){return new Set((agarRader||[]).filter(a=>a&&CK_LARM.has(a.fragat_av)).map(a=>a.id));}
function ckUtanLarm(d){return d.beslut.filter(b=>!(d.larm&&d.larm.has(b.id)));}
// 420: antalet som väntar på dig och felkön är källans (zeus_agarlage, 37-agarlage.js), samma som menyn, Väntar på
// dig, System, Drift och Zeus just nu. Okänd källa: "?", aldrig 0 och aldrig listans längd.
const ckVantarN=d=>d&&d.agarlage?alVantarAntal(d.agarlage):null;
const ckFelkoN=d=>d&&d.agarlage?alFelkoAntal(d.agarlage):null;
function ckAntalSpan(n){return n===null?'<span title="Källan zeus_agarlage kunde inte läsas: okänt, inte noll">?</span>':ckTalSpan(n,'int');}
function ckHuvud(d,etikett,aktiva,totalt,kostnad,tak,kostEtikett,kostLage='',tillagg=''){
 const n=ckVantarN(d),larm=d.beslut.length-ckUtanLarm(d).length;
 return '<div class="ck-huvud" data-ck-k="huvud">'
  +'<span class="ck-chip">'+esc(etikett)+'</span>'
  +'<div class="ck-piller"><span>'+esc(ckFlik==='agenter'?'AGENTER':'PROJEKT')+' <b>'+ckTalSpan(aktiva,'int')+'/'+esc(String(totalt))+'</b> aktiva'+esc(tillagg)+'</span>'
  +'<a href="#vantar" class="ck-raknare'+(n!==0?' har':'')+'"><b>'+ckAntalSpan(n)+'</b> beslut väntar'+esc(alReservNot(d.agarlage??null))+'</a>'
  +(larm>0?'<a href="#beslut" class="ck-larmlank">'+esc(String(larm))+' larm i beslutskön</a>':'')
  +'<span>FELKÖ <b>'+ckAntalSpan(ckFelkoN(d))+'</b></span>'
  +'<span>'+esc(kostEtikett)+' <span class="ck-budgetmini"'+(kostLage?' title="Stapeln ritas inte: summan är ofullständig"':'')+'><i style="width:'+(tak&&!kostLage?Math.min(100,Math.round(kostnad/tak*100)):0)+'%"></i></span> '+(kostLage==='okand'?'<span class="dampad" title="Kostnaden kunde inte läsas">okänt</span>':(kostLage==='minst'?'<span title="Någon leverantörs kostnad är okänd">minst</span> ':'')+ckTalSpan(kostnad,'kr'))+(tak?' / '+esc(kr(tak)):'')+'</span>'
  +ckStatusRad(d)+'</div></div>';
}
// Statusraden ersätter "SYSTEM LIVE" (Cockpit A): fyra verkliga signaler i stället för en fast text.
// Webben: senaste läsningen lyckades eller inte. Schemaläggaren: okänd, eftersom pg_cron inte kan läsas
// med ägarens inloggning. Jobben: uppdrag och körningar med färsk livssignal. Åldern: tickar varje sekund
// (36-sanning.js) och blir "Inaktuellt" när datan är äldre än tre missade läsningar.
function ckStatusRad(d){
 const okanda=Object.keys(CK_KALLNAMN).filter(k=>d[k]==null||d.gamla?.[k]).map(k=>CK_KALLNAMN[k]+(d.gamla?.[k]?' (visar data från '+ckKl(new Date(d.gamla[k]).toISOString())+')':''));
 const bild=ckBild(d);
 return '<span class="ck-status">'
  +'<span class="ck-sig '+(ckFel?'fel':'ok')+'">'+esc(ckFel?'Webb: källa otillgänglig':'Webb ansluten')+'</span>'
  +'<span class="ck-sig okand" title="'+esc(SCHEMA_OKAND_TEXT)+'">Schemaläggare: okänd</span>'
  +'<span class="ck-sig'+(bild.confirmedActiveCount?' ok':'')+'">'+esc(ckArbetsAntalText(d)+(bild.unknownCount?' · '+bild.unknownCount+' utan färsk signal':''))+'</span>'
  +farskSpan('cockpit')
  +(okanda.length?'<span class="ck-sig fel">'+esc('Källa otillgänglig: '+okanda.join(', '))+'</span>':'')
  +'</span>';
}

// ---- Detaljlåda ----
function ckLadaHtml(d,id){
 if(!id)return '';
 if(id.startsWith('task:'))return ckUppdragLada(d,id.slice(5));
 if(id==='next')return ckKommandeLada(d);
 if(id==='all')return '<div class="lh"><h3>Zeus · '+esc(ckArbetsAntalText(d))+'</h3><button type="button" class="stang" data-ck-stang>Stäng ✕</button></div><div class="kropp">'+ckFoljArbetet(d,()=>true)+'</div>';
 if(id.startsWith('bygg:'))return ckByggLadaHtml(d,id.slice(5));
 const tl=(ckLive.tl.get(id)||[]).slice().reverse();
 const tlHtml=tl.length?tl.map(e=>'<div class="hnd"><span class="htid">'+esc(ckKl(e.tid))+'</span><span>'+esc(e.text)+'</span></div>').join(''):'';
 if(id.startsWith('lev:')){
  const p=id.slice(4),m=ckAgentModell(d),l=m.lev.find(x=>x.p===p);
  if(!l)return '';
  const a=l.a||{modeller:new Set(),anrop:0,fel:0,senast:null};
  const rader=d.vaxel.filter(r=>r.provider===p).slice(0,10);
  return '<div class="lh"><span class="lprick" style="background:'+ckFarg(p)+'"></span><div><h3>'+esc(ckLevNamn(p))+'</h3><div class="roll">LEVERANTÖR I VÄXELN</div></div>'
   +'<button type="button" class="stang" data-ck-stang>Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-statrad">'
   +'<div class="cockpit-stat"><div class="l">Leverantör</div><div class="v">'+esc(p+(l.rad?.region?' · '+String(l.rad.region).toUpperCase():''))+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(l.stoppad?'var(--fel)':l.avstangd?'var(--dampad)':l.st==='aktiv'||l.pagar.length?'var(--ok)':'var(--dampad)')+'">'+esc(l.avstangd?'AVSTÄNGD':l.stoppad?'STOPPAD':l.pagar.length?'ARBETAR':{aktiv:'AKTIV',vilar:'VILAR',aldrig:'INGA ANROP VISAS'}[l.lage])+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Kostnad · månad'+(l.bKalla==='logg'?' (ur anropsloggen)':'')+'</div><div class="v">'+esc(l.b==null?'okänt':(l.bMinst?'minst ':'')+kr(l.b))+(l.t?' / '+esc(kr(l.t)):'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Anrop (120 senaste)</div><div class="v">'+esc(String(a.anrop))+(a.fel?' · '+esc(String(a.fel))+' fel':'')+'</div></div>'
   +'</div>'
   +(l.avstangd?'<div class="cockpit-sektion">Avstängd i zeus_providers</div><div class="ck-orderkort varn"><b>■ Avstängd</b><br>'+esc(ckAvstangdText(l))+'</div>':'')
   +'<div class="cockpit-sektion">Aktuell order</div><div class="ck-orderkort'+(l.stoppad?' varn':'')+'">'
   +(l.stoppad?'<b>■ Stoppad</b><br>Orsak: '+esc(l.orsak):l.pagar.length?l.pagar.map(k=>esc(ckPagarText(k))).join('<br>'):esc(a.senaste?('Senast: '+[a.senaste.model,a.senaste.klass,a.senaste.status].filter(Boolean).join(' · ')+' · '+ckSedanText(a.senast)):l.lage==='aldrig'?ckHistorikText(l):'Ingen order registrerad ännu.'))+'</div>'
   +'<div class="cockpit-sektion">Modeller i bruk</div><p>'+esc([...a.modeller].join(', ')||'—')+'</p>'
   +ckFoljArbetet(d,t=>t.provider===p)
   +'<div class="cockpit-sektion">Senaste anropen</div><div class="cockpit-historik">'
   +(rader.length?rader.map(r=>'<div class="hnd"><span class="htid">'+esc(tid(r.created_at))+'</span><span>'+esc([r.model,r.klass,r.status,r.kostnad_sek?kr(r.kostnad_sek):''].filter(Boolean).join(' · '))+'</span></div>').join(''):'<p class="dampad">Inga händelser ännu — väntar på första ordern.</p>')
   +'</div></div>';
 }
 if(id==='kp'){
  return '<div class="lh"><span class="lprick" style="background:var(--dampad)"></span><div><h3>Händelseloggen</h3><div class="roll">ZEUS_HANDELSELOGG · KONTROLLPLANET</div></div><button type="button" class="stang" data-ck-stang>Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-sektion">Senaste händelser</div><div class="cockpit-historik">'+(tlHtml||'<p class="dampad">Inga händelser ännu.</p>')+'</div></div>';
 }
 if(id.startsWith('prj:')){
  const pid=id.slice(4),q=ckProjektModell(d).projekt.find(x=>x.p.project_id===pid);
  if(!q)return '';
  const p=q.p,milstolpar=d.milstolpar.filter(m=>m.project_id===pid);
  const historik=tlHtml||d.handelser.filter(h=>h.project_id===pid).slice(0,8).map(h=>'<div class="hnd"><span class="htid">'+esc(tid(h.tid))+'</span><span>'+esc(h.rubrik||'')+'</span></div>').join('');
  const dod=q.lage==='dodad';
  return '<div class="lh"><span class="lprick" style="background:var(--projekt)"></span><div><h3>'+esc(p.namn||'')+'</h3><div class="roll">'+esc('FAS '+ckFasText(q)+' · '+(p.status||''))+'</div></div>'
   +'<button type="button" class="stang" data-ck-stang>Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-statrad">'
   +'<div class="cockpit-stat"><div class="l">Fas</div><div class="v">'+esc(ckFasText(q)||'–')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(q.lage==='stillast'?'var(--varning)':dod||q.lage==='pausad'?'var(--dampad)':'var(--ok)')+'">'+esc(q.lage==='stillast'?'STÅR STILL':(p.status||'').toUpperCase())+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Budget denna månad</div><div class="v">'+(q.t===null?'okänt · kostnad '+esc(kr(q.b)):esc(kr(q.b))+' / '+esc(kr(q.t)))+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">'+esc(q.puls&&q.puls.delar>0?'Delar klara':'Intäkt verifierad')+'</div><div class="v">'+esc(q.puls&&q.puls.delar>0?q.puls.klara+' / '+q.puls.delar:kr(p.intakt_verifierad_sek))+'</div></div>'
   +'<div class="cockpit-stat bred"><div class="l">Senaste modell (växeln)</div><div class="v">'+(q.agent?'<span style="color:'+ckFarg(q.agent.provider)+'">'+esc(ckLevNamn(q.agent.provider))+'</span> · '+esc(q.agent.model||''):'Ingen observerad modell i lästa källor')+'</div></div>'
   +'</div>'
   +'<div class="cockpit-sektion">Station och nästa steg</div>'+ckLageLada(q)
   +'<div class="cockpit-sektion">Aktuell byggorder / läge</div><div class="ck-orderkort'+(q.lage==='stillast'?' varn':'')+'">'
   +esc(q.puls?q.puls.rubrik:'Läget är okänt — projektpulsen kunde inte läsas.')+(q.puls&&q.puls.orsak?'<br>Orsak: '+esc(q.puls.orsak):'')+'</div>'
   +ckFoljArbetet(d,t=>t.projectId===pid)
   +'<div class="cockpit-sektion">Milstolpar & kill-kriterier</div>'
   +(milstolpar.length?milstolpar.map(m=>'<div class="cockpit-milstolpe"><span>'+(m.kill_utlost||m.status==='utlost'?'❌':m.status==='nadd'?'✅':m.status==='stoppad'?'⏸':'⏳')+'</span><span>'+esc(m.titel||'')+'</span>'+(m.kill_kriterium?'<span class="kill">'+esc(String(m.kill_kriterium).slice(0,60))+'</span>':'')+'</div>').join(''):'<p class="dampad">Inga milstolpar ännu.</p>')
   +'<div class="cockpit-sektion">Tidslinje</div><div class="cockpit-historik">'+(historik||'<p class="dampad">Inga händelser ännu.</p>')+'</div>'
   +'<div class="cockpit-sektion">Ägarkontroller</div>'
   +(dod?'<p class="dampad">Projektet är stoppat. Historiken finns kvar i Arkiv.</p>':'<div class="cockpit-knappar">'
    +'<button type="button" class="ja" data-ck-modal="riktning" data-pid="'+esc(pid)+'"'+(p.status==='aktiv'?'':' disabled title="Bara ett aktivt projekt kan få ny riktning"')+'>Korrigera riktning…</button>'
    +'<button type="button" class="auk" data-ck-modal="auktoritet" data-pid="'+esc(pid)+'">Ge auktoritet…</button>'
    +(p.status==='aktiv'?'<button type="button" data-ck-pausa="'+esc(pid)+'" data-namn="'+esc(p.namn||'')+'">Pausa</button>':'')
    +(p.status==='pausad'?'<button type="button" data-ck-ateruppta="'+esc(pid)+'" data-namn="'+esc(p.namn||'')+'">Återuppta</button>':'')
    +'<button type="button" class="farlig" data-ck-modal="stoppa" data-pid="'+esc(pid)+'">Stoppa projektet…</button>'
    +'</div>')
   +'</div>';
 }
 return '';
}

function ckLageLada(q){
 const r=q.lageRad;
 if(q.arkiv)return '<p class="dampad" data-ck-lage="avvecklat">'+esc(LAGE_AVVECKLAT)+'</p>';
 if(!lageKant(r))return '<p class="styr-okand" data-ck-lage="okand">'+esc(lageOkandText(r))+'</p>';
 return '<div class="ck-orderkort'+(lageBehoverDig(r)||r.lage==='blockerad'?' varn':'')+'" data-ck-lage="'+esc(r.lage)+'">'+esc(lageStationText(r))+' · <b>'+esc(lageLageText(r))+'</b> · '+esc(LAGE_VEM[r.vem]||'okänt')
  +'<br>Nästa steg: '+esc(r.nasta_steg)+(r.varfor?'<br>Varför: '+esc(r.varfor):'')
  +(lageVilandeText(r)?'<br>'+esc(lageVilandeText(r)):'')
  +((lageDig(r)||[]).length?'<br>Väntar på dig: '+lageDig(r).map(v=>'<a href="'+lageVantarHref(v,r.project_id)+'">'+esc(lageVantarText(v))+'</a>').join(', '):'')+'</div>'+lageMotsagelserHtml(r);
}

// ---- Modaler: riktning (live RPC), auktoritet (länkar), stoppa (länk) ----
function ckModalHtml(d){
 const m=ckLive.modal;if(!m)return '';
 const p=d.projekt.find(x=>x.project_id===m.pid);
 const namn=p?p.namn:'projektet';
 let h='<div class="ck-modal-bak oppna" data-ck-k="modal" data-ck-modalbak><div class="ck-modal" role="dialog" aria-modal="true" aria-label="'+esc(m.typ)+'">';
 if(m.typ==='riktning'){
  h+='<h3>Korrigera riktning · '+esc(namn)+'</h3>'
   +'<p class="dampad">Instruktionen läggs först i ett planeringsuppdrag (zeus_riktning_korrigera). Zeus föreslår en ny planversion som du godkänner; inget byggs på den nya riktningen före ditt ja.</p>'
   +'<textarea id="ckRiktningText" minlength="10" maxlength="2000" placeholder="Vad ska ändras? Minst 10 tecken."></textarea>'
   +'<div class="ck-modal-knappar"><button type="button" data-ck-modalstang>Avbryt</button><button type="button" class="ja" data-ck-riktning="'+esc(m.pid)+'"'+(p&&p.status==='aktiv'?'':' disabled')+'>Skicka instruktion</button></div>';
 }else if(m.typ==='auktoritet'){
  const cell=d.celler.find(c=>c.project_id===m.pid);
  const alt=[
   cell?.egen_cell?['Se gemensamt månadstak','Zeus egen cell har inget separat budgettak.',cellBudgetText(cell,d.celler),'#ekonomi']:['Höj projektets budgettak','Begär mer pengar för projektet. Beslutet tas i Ekonomi och går genom din budgetbegäran.','nu '+(cell?kr(cell.budget_sek):'–'),'#ekonomi'],
   ['Byt modell eller öka tiden för nästa order','Överstyr en byggorder (leverantör, modell, godkänd tid). Görs i projektets Styrning.','order','#projekt/'+m.pid+'/styrning'],
   ['Planera nästa steg','Lägg ett planeringsuppdrag med din instruktion.','riktning',null],
  ];
  h+='<h3>Ge auktoritet · '+esc(namn)+'</h3><p class="dampad">Varje val görs där det har en verklig mottagare. Inget beviljas härifrån utan ditt ja i rätt vy.</p>'
   +alt.map(([t,ds,pris,hr])=>hr?'<a class="auk-rad" href="'+esc(hr)+'"><span><span class="t">'+esc(t)+'</span><span class="d">'+esc(ds)+'</span></span><span class="pris">'+esc(pris)+'</span></a>'
    :'<button type="button" class="auk-rad" data-ck-modal="riktning" data-pid="'+esc(m.pid)+'"><span><span class="t">'+esc(t)+'</span><span class="d">'+esc(ds)+'</span></span><span class="pris">'+esc(pris)+'</span></button>').join('')
   +'<div class="ck-modal-knappar"><button type="button" data-ck-modalstang>Avbryt</button></div><p class="auk-notis">Priser och tak visas ur zeus_cell_ekonomi. Ändringar kräver ditt ja i målvyn.</p>';
 }else if(m.typ==='stoppa'){
  h+='<h3>Stoppa projektet?</h3><p>'+esc(namn)+' stoppas för gott: arbetet avslutas och projektet flyttas till Arkiv. Det görs i projektets Styrning, där följderna visas innan du bekräftar.</p>'
   +'<div class="ck-modal-knappar"><button type="button" data-ck-modalstang>Avbryt</button><a class="farlig-knapp" href="#projekt/'+esc(m.pid)+'/styrning">Öppna Styrning för att stoppa</a></div>';
 }
 return h+'</div></div>';
}

// Presentation is derived from the same work projection as nodes and cards.
let ckZoom=100;
function ckOverview(d){
 const b=ckBild(d),n=ckVantarN(d),larm=d.beslut.length-ckUtanLarm(d).length;
 const spaces=new Set(b.tasks.filter(t=>t.active&&t.projectId).map(t=>t.projectId)).size;
 const unavailable=ckInaktuellNu()||b.unavailable.length||b.partial||b.activeCount===null||Object.keys(CK_KALLNAMN).some(k=>d[k]==null||d.gamla?.[k]);
 return '<div class="ck-overview-items"><span><i></i>'+esc(ckArbetsAntalText(d))+'</span><span><i></i>'+spaces+' arbetsytor med aktivitet</span><a href="#vantar"><i></i>'+esc(alText(n))+' behöver ditt beslut'+esc(alReservNot(d.agarlage??null))+'</a>'+(larm?'<a class="ck-larmlank" href="#beslut"><i></i>'+larm+' larm i beslutskön</a>':'')+'</div>'
  +'<span class="ck-overview-fresh">'+(unavailable?'<span class="ck-source-warning">Ofullständig eller inaktuell signal · se detaljer</span>':farskSpan('cockpit'))+'</span>';
}
// ---- Hela vyn som sträng ----
function ckVyHtml(d){
 let huvud,karta,kort,titel,tagg,bygg='',arkiv='';
 if(ckFlik==='agenter'){
  const m=ckAgentModell(d);
  // En okänd kostnad (ingen budgetrad och loggen oläsbar) summeras aldrig som 0: totalen blir "minst" de kända,
  // eller "okänt" när inget är känt. Perioden står i etiketten.
  const kanda=m.lev.filter(l=>l.b!=null),kost=kanda.reduce((s,l)=>s+l.b,0),tak=m.lev.reduce((s,l)=>s+l.t,0);
  const kostLage=kanda.length<m.lev.length?(kanda.length?'minst':'okand'):m.lev.some(l=>l.bMinst)?'minst':'';
  huvud=ckHuvud(d,'SWARM · V3 COCKPIT',m.lev.filter(l=>(l.st==='aktiv'||l.pagar.length)&&!l.stoppad&&!l.avstangd).length,m.lev.length,kost,tak,'MODELLKOSTNAD DENNA MÅNAD',kostLage);
  karta=ckKartaAgenter(d,m);kort=ckKortAgenter(d,m);bygg=ckKortBygg(d);titel='Systemkarta · kontrollplan och agenter';tagg='Uppdateras automatiskt';
 }else{
  const m=ckProjektModell(d);
  const totalt=d.celler.find(c=>c.niva==='totalt');
  // Rubriken räknar samma vanliga projekt som pipelinen (#553: självbygget räknas inte som ett projekt), med
  // samma arkivfilter som kartan och korten. Självbygget nämns för sig.
  huvud=ckHuvud(d,'PROJEKTKARTA · CELLNIVÅ',m.vanliga.filter(q=>['arbetar','vantar','tyst'].includes(q.lage)).length,m.vanliga.length,
   // Utan totalraden är månadens kostnad okänd (korten blandar månad och köpt sedan start); den summeras inte.
   totalt?ckTal(totalt.forbrukat_manad_sek):0,totalt?ckTal(totalt.budget_sek):0,'PORTFÖLJ DENNA MÅNAD',totalt?'':'okand',m.sjalv.length?' + självbygget':'');
  karta=ckKartaProjekt(d,m);kort=ckKortProjekt(d,m);titel='Pipeline · projektens färd genom faserna';tagg='Samma uppdrag som Följ arbetet';
  arkiv=m.dolda?'<button type="button" class="mini ck-arkivknapp" data-ck-arkiv aria-pressed="'+ckVisaArkiv+'">'+esc(ckVisaArkiv?'Dölj arkiverade ('+m.dolda+')':'Visa arkiverade ('+m.dolda+')')+'</button>':'';
 }
 const logg=ckLive.logg.map(e=>ckRad(e,false)).join('');
 return '<div id="ckSkal" class="ck-skal ck-modern'+(ckMotionChoice==='pa'?' ck-motion-optin':'')+(!ckRorelse()?' ck-rorelse-av':'')+(ckInaktuellNu()?' ck-inaktuell':'')+'" data-ck-vy="'+esc(ckFlik)+'">'
  +'<div class="ck-overview" data-ck-k="overview">'+ckOverview(d)+'</div>'
  +'<div class="ck-layout"><div class="ck-vanster"><section class="ck-map-panel" aria-label="'+esc(titel)+'">'
  +'<div class="ck-tools"><div class="cockpit-flikar" role="tablist" aria-label="Cockpit-vyer">'
  +'<button type="button" role="tab" aria-label="Agenter" data-ck-flik="agenter" aria-selected="'+(ckFlik==='agenter')+'">◎ &nbsp; Agenter</button>'
  +'<button type="button" role="tab" aria-label="Projekt" data-ck-flik="projekt" aria-selected="'+(ckFlik==='projekt')+'">▦ &nbsp; Projekt</button></div>'
  +'<span class="ck-guide" title="Uppdateras automatiskt från samma uppdrag som Följ arbetet">Klicka på en nod för att följa arbetet</span>'
  +'<button type="button" class="ck-motion" data-ck-rorelse data-ck-k="motion" aria-pressed="'+ckRorelse()+'">≋ Rörelse: '+(ckRorelse()?'på':'av')+'</button>'
  +'<div class="ck-zoom" aria-label="Kartans zoom"><button type="button" data-ck-zoom="ut" aria-label="Zooma ut">−</button><button type="button" data-ck-zoom="reset" aria-label="Återställ zoom">'+ckZoom+'%</button><button type="button" data-ck-zoom="in" aria-label="Zooma in">+</button></div>'+arkiv+'</div>'
  +(ckFel?'<div class="kalla-otillganglig" role="alert"><b>Källa otillgänglig.</b> '+esc(ckFel.text)+'. Visar senast kända data; all rörelse är stoppad.</div>':'')
  +'<div class="ck-karta" style="--ck-width:'+ckZoom+'%;--ck-min-width:'+620*ckZoom/100+'px">'+karta+'</div>'
  +'<div class="ck-legend"><span><i class="working"></i>Arbetar</span><span><i></i>Vilar</span><span><i class="waiting"></i>Behöver dig</span><small>Noder = '+(ckFlik==='agenter'?'leverantörer · exakt modell och uppdrag vid klick':'projekt · status och uppdrag vid klick')+'</small></div></section></div>'
  +'<div class="ck-hoger">'+ckBeslutStack(d)+'</div></div>'
  +fkHemSammanfattning(d)
  +'<details class="fk-arbete"><summary>Följ arbetet och händelser</summary><div class="fk-arbete-innehall"><section class="ck-events"><h2>Händelser</h2>'
  +'<div class="ck-terminal" data-ck-lista="terminal">'+logg+'</div>'
  +(logg?'':'<p class="dampad ck-tomlogg">Inga händelser ännu — loggen fylls när systemet arbetar.</p>')
  +'<p class="ck-event-foot">Spår av arbetssteg, beslut och resultat</p></section>'
  +'<button type="button" class="ck-upcoming" data-ck-nod="next"><span aria-hidden="true">↗</span><span><strong>Runt hörnet</strong><small>Nästa uppgifter och beroenden</small></span><span aria-hidden="true">→</span></button>'
  +'</div></details>'+ckFoljArbetet(d)
  +'<details class="ck-extra"><summary>Fler detaljer</summary>'+huvud+'<div class="ck-kortrad">'+kort+'</div>'
  +(ckFlik==='projekt'?'<div class="ck-mottaget" data-ck-k="mottaget">'+mottagetHtml(d.mottaget)+'</div>':'')
  +(ckFlik==='agenter'?'<div class="ck-paneltitel ck-byggtitel">Byggagenter · GitHub <span class="live-tag gh">'+esc(CK_BYGG_KALLA)+'</span></div><div class="ck-byggyta"><div class="ck-byggrad">'+bygg+'</div></div>':'')
  +'</details><details class="fk-arbete" id="fkModeller"><summary>Modeller och anslutningar</summary><section id="modellanslutningar" class="kort ma-section" aria-label="Modellanslutningar"></section><section id="modellfordelning" class="kort ma-section" aria-label="Modellfördelning"></section></details>'+fkMerLankar()
  +'<div class="cockpit-bakgrund'+(ckLive.lada?' oppna':'')+'" id="ckBakgrund" data-ck-k="bakgrund"></div>'
  +'<aside class="cockpit-lada'+(ckLive.lada?' oppna':'')+'" id="ckLada" data-ck-k="lada" aria-label="Detaljer"'+(ckLive.lada?' role="dialog" aria-modal="true"':'')+'>'+ckLadaHtml(d,ckLive.lada)+'</aside>'
  +(ckLive.modal?ckModalHtml(d):'<div data-ck-k="modal" hidden></div>')
  +'</div>';
}
// Signaturen avgör om skalet kan uppdateras på plats: samma flik och samma noder.
function ckSignatur(d){
 const ids=ckFlik==='agenter'?ckAgentModell(d).lev.map(l=>l.p+l.lage):ckProjektModell(d).projekt.map(q=>q.p.project_id+q.fas+q.lage+(q.behov===null?'?':q.behov?'!':''));
 return ckFlik+'|'+ckVisaArkiv+'|'+ids.join(',');
}

// ---- Uppdatering på plats (mockupens beteenden överlever 30 s-cykeln) ----
function ckEnhetsText(el){
 const c=el.cloneNode(true);
 for(const l of c.querySelectorAll?c.querySelectorAll('[data-ck-lista]'):[])l.innerHTML='';
 return c.outerHTML;
}
const ckRaknaUpp=(el,fran,till,fmt)=>mcRakna(el,fran,till,fmt,ckRorelse());
function ckListaSynka(levande,ny){
 const finns=new Map([...levande.children].map(c=>[c.getAttribute('data-ck-r'),c]));
 const ordning=[...ny.children];
 const behall=new Set(ordning.map(c=>c.getAttribute('data-ck-r')));
 for(const [k,c] of finns)if(!behall.has(k))c.remove();
 for(const c of ordning){
  const k=c.getAttribute('data-ck-r');
  let el=finns.get(k);
  if(!el){el=c;el.classList.add('ck-ny');}
  levande.appendChild(el);
 }
}
function ckApplicera(d){
 const vy=$('vy');if(!vy)return 'saknas';
 const formulartillstand=fkFormTa(vy);
 // Åldring och rörelseval kan rita om medan ett riktningsutkast är öppet.
 const falt=vy.querySelector?.('#ckRiktningText'),utkast=falt?{value:falt.value,start:falt.selectionStart,end:falt.selectionEnd,focus:document.activeElement===falt}:null;
 const aterstall=()=>{fkFormSatt(vy,formulartillstand);if(!utkast)return;const f=vy.querySelector?.('#ckRiktningText');if(!f)return;f.value=utkast.value;if(utkast.focus){f.focus();f.setSelectionRange?.(utkast.start,utkast.end);}};
 const html=ckVyHtml(d),sig=ckSignatur(d);
 const skal=vy.querySelector?vy.querySelector('#ckSkal'):null;
 if(!skal||skal.__ckGen!==ckLive.gen||ckLive.sig!==sig||typeof document.createElement!=='function'){
  // När en leverantör går från redo till arbetar kan nodernas ordning ändras.
  // Nya loggrader ska behålla sin markering även vid en sådan helomritning.
  const gamlaLoggIds=skal?new Set([...skal.querySelectorAll('.ck-terminal [data-ck-r]')].map(el=>el.getAttribute('data-ck-r'))):null;
  vy.innerHTML=html;
  ckLive.gen++;ckLive.sig=sig;
  const ny=vy.querySelector?vy.querySelector('#ckSkal'):null;
  if(ny){if(gamlaLoggIds)for(const el of ny.querySelectorAll('.ck-terminal [data-ck-r]'))if(!gamlaLoggIds.has(el.getAttribute('data-ck-r')))el.classList.add('ck-ny');ny.__ckGen=ckLive.gen;ckLive.html=new Map([...ny.querySelectorAll('[data-ck-k]')].map(el=>[el.getAttribute('data-ck-k'),ckEnhetsText(el)]));}
  aterstall();return 'hel';
 }
 const tpl=document.createElement('template');tpl.innerHTML=html;
 const nytt=tpl.content.querySelector('#ckSkal');
 skal.className=nytt.className;
 // Listorna (terminal, miniloggar, beslutsstacken) synkas rad för rad efter att enheterna bytts;
 // spara en kopia först, eftersom en utbytt enhet tar över den levande listan.
 const nyaListor=[...nytt.querySelectorAll('[data-ck-lista]')].map(l=>[l.getAttribute('data-ck-lista'),l.cloneNode(true)]);
 for(const el of [...nytt.querySelectorAll('[data-ck-k]')]){
  const k=el.getAttribute('data-ck-k'),sign=ckEnhetsText(el);
  if(ckLive.html.get(k)===sign)continue;
  const lev=skal.querySelector('[data-ck-k="'+ckAttr(k)+'"]');
  if(!lev){ckLive.html.delete(k);continue;}
  const gamla=new Map([...lev.querySelectorAll('[data-ck-tal]')].map((t,i)=>[i,Number(t.getAttribute('data-ck-tal'))]));
  for(const l of [...el.querySelectorAll('[data-ck-lista]')]){const ll=lev.querySelector('[data-ck-lista="'+ckAttr(l.getAttribute('data-ck-lista'))+'"]');if(ll)l.replaceWith(ll);}
  lev.replaceWith(el);ckLive.html.set(k,sign);
  [...el.querySelectorAll('[data-ck-tal]')].forEach((t,i)=>{const fran=gamla.get(i);const till=Number(t.getAttribute('data-ck-tal'));if(Number.isFinite(fran)&&fran!==till)ckRaknaUpp(t,fran,till,t.getAttribute('data-ck-fmt'));});
 }
 for(const [k,l] of nyaListor){
  const lev=skal.querySelector('[data-ck-lista="'+ckAttr(k)+'"]');
  if(lev)ckListaSynka(lev,l);
 }
 const term=skal.querySelector('[data-ck-lista="terminal"]');
 if(term){[...term.children].forEach((c,i,a)=>c.classList.toggle('nu-rad',i===a.length-1));term.scrollTop=term.scrollHeight;
  const tom=skal.querySelector('.ck-tomlogg');if(tom&&term.children.length)tom.remove();}
 aterstall();return 'plats';
}

// ---- Puls: linje + nod + paket (porterad från mockup D:s pulsera) ----
function ckPuls(nodId,riktning){
 // Cockpit A: bara en nod med ett jobb som körs med färsk signal får puls och paket, och inget när datan är inaktuell.
 if(!ckArbetar(nodId))return false;
 const skal=$('vy')?.querySelector?.('#ckSkal');if(!skal)return false;
 const linje=skal.querySelector('[data-ck-linje="'+ckAttr(nodId)+'"]');
 if(!linje)return false;
 if(linje.classList.contains('dodad')||linje.classList.contains('pausad')||linje.classList.contains('stoppad')||linje.classList.contains('avstangd'))return false;
 const nod=skal.querySelector('[data-ck-nodg="'+ckAttr(nodId)+'"]');
 linje.classList.add('aktiv');nod?.classList.add('arbetar');
 const paket=skal.querySelector('[data-ck-paket="'+ckAttr(nodId)+'"]');
 if(paket&&ckRorelse()&&typeof linje.getTotalLength==='function'&&typeof requestAnimationFrame==='function'){
  const L=linje.getTotalLength();
  const prev=ckLive.rik.get(nodId)||false;
  const framat=riktning==='ut'?true:riktning==='in'?false:!prev;
  ckLive.rik.set(nodId,framat);
  paket.classList.add('aktiv');
  const start=performance.now();
  const steg=t=>{const p=Math.min(1,(t-start)/CK_PAKET_MS);const pt=linje.getPointAtLength((framat?p:1-p)*L);
   paket.setAttribute('cx',pt.x);paket.setAttribute('cy',pt.y);
   if(p<1&&paket.isConnected)requestAnimationFrame(steg);else paket.classList.remove('aktiv');};
  requestAnimationFrame(steg);
 }
 clearTimeout(linje.__ckAv);
 // En körning som pågår håller linjen och noden arbetande tills den är klar (nästa läsning avgör).
 linje.__ckAv=setTimeout(()=>{if(ckLive.pagar.has(nodId))return;linje.classList.remove('aktiv');nod?.classList.remove('arbetar');},CK_PULS_MS);
 return true;
}
// Nya händelser spelas upp i tidsordning, högst 8 per läsning, 250 ms isär (som mockupens ström).
function ckSpelaUpp(nya){
 const vis=nya.slice(-8);
 vis.forEach((e,i)=>{
  const mal=ckFlik==='agenter'?[e.lev?'lev:'+e.lev:null,e.kp?'kp':null]:[e.prj?'prj:'+e.prj:null];
  const kor=()=>{for(const id of mal)if(id)ckPuls(id,e.riktning);};
  if(i===0)kor();else setTimeout(kor,i*250);
 });
 return vis.length;
}

// ---- Ägaråtgärder ----
// Paus och återstart för alla vyer (63d använder samma). true = databasen har bekräftat.
async function projektPausa(pid,pausa,namn){
 const fraga=pausa?('Pausa '+namn+'?\nAllt arbete i projektet stoppas: bygge, marknadsföring och utskick. Inget raderas, och du kan återstarta projektet när du vill.')
  :('Återstarta '+namn+'?\nProjektet får ta emot nya uppdrag igen, inom sitt mandat och sin budget.');
 if(!confirm(fraga))return false;
 let r;try{r=await sb.rpc('zeus_projekt_pausa',{p_projekt:pid,p_pausa:pausa});}catch{r={data:null};}
 if(r.error){toast('Åtgärden nekades: '+String(r.error.message||'').replace(/^zeus_spärr:\s*/,'').slice(0,200));return false;}
 if(r.data?.status===(pausa?'pausad':'aktiv')){toast(pausa?'Projektet är pausat.':'Projektet är återstartat.');return true;}
 toast('Svaret kunde inte bekräftas. Uppdatera sidan och kontrollera läget före ett nytt försök.');return false;
}
async function ckPausa(pid,pausa,namn){if(await projektPausa(pid,pausa,namn)){ckStangLada();await vyCockpit();}}
// En ändring från ägaren till ett projekt (63d använder samma). true = databasen har bekräftat.
async function projektRiktning(pid,text){
 const args={p_projekt:pid,p_instruktion:String(text||'').trim()};
 if(!schemaCheck(CK_SCHEMAS.riktningArgs,args)){toast('Instruktionen ska vara 10–2 000 tecken.');return false;}
 if(!confirm('Skicka instruktionen till Zeus?\nEtt planeringsuppdrag läggs; den nya planen gäller först när du godkänt den.'))return false;
 const r=await sb.rpc('zeus_riktning_korrigera',args);
 if(r.error){toast('Instruktionen nekades: '+String(r.error.message||'').replace(/^zeus_spärr:\s*/,'').slice(0,200));return false;}
 if(!r.data||!schemaCheck(CK_SCHEMAS.riktningSvar,r.data)||r.data.project_id!==pid){toast('Svaret kunde inte bekräftas — kontrollera Styrning innan du skickar igen.');return false;}
 toast('Planeringsuppdraget är lagt. Zeus föreslår en ny plan som du godkänner.');
 return true;
}
async function ckRiktning(pid,text){
 if(!await projektRiktning(pid,text))return false;
 ckLive.modal=null;ckStangLada();await vyCockpit();return true;
}
let ckFocusReturn=null,ckModalReturn=null;
function ckFocusMark(element,selector){
 const owner=element?.closest?.('[data-ck-k],.ck-beslut-kort[data-ck-r]');
 const ownerAttr=owner?.hasAttribute?.('data-ck-k')?'data-ck-k':owner?'data-ck-r':null;
 return {element,selector,ownerAttr,ownerKey:ownerAttr?owner.getAttribute(ownerAttr):null};
}
function ckFocusDialog(){
 const root=$('vy')?.querySelector?.(ckLive.modal?'.ck-modal':'#ckLada.oppna');
 root?.querySelector?.('textarea,button:not([disabled]),a[href],input')?.focus?.();
}
function ckRestoreFocus(mark){
 const vy=$('vy'),visible=el=>el?.isConnected&&!el.disabled&&el.getClientRects?.().length;
 if(visible(mark?.element)){mark.element.focus?.();return;}
 const scope=mark?.ownerAttr?(mark.ownerAttr==='data-ck-r'?'.ck-beslut-kort':'')+'['+mark.ownerAttr+'="'+ckAttr(mark.ownerKey)+'"]':null;
 const root=scope?vy?.querySelector?.(scope):vy;
 const target=mark&&(root?.matches?.(mark.selector)?root:[...(root?.querySelectorAll?.(mark.selector)||[])].find(visible));
 if(visible(target))target.focus?.();
 else if(ckLive.lada)ckFocusDialog();
 else vy?.querySelector?.('[data-ck-flik][aria-selected="true"]')?.focus?.();
}
function ckOppnaLada(id,opener=document.activeElement){ckFocusReturn=ckFocusMark(opener,'[data-ck-nod="'+ckAttr(id)+'"]');ckLive.lada=id;ckLive.modal=null;if(ckData)ckApplicera(ckData);ckFocusDialog();}
function ckStangLada(){ckLive.lada=null;if(ckData)ckApplicera(ckData);ckRestoreFocus(ckFocusReturn);ckFocusReturn=null;}
function ckOppnaModal(typ,pid,opener=document.activeElement){if(!ckLive.modal)ckModalReturn=ckFocusMark(opener,'[data-ck-modal="'+ckAttr(typ)+'"][data-pid="'+ckAttr(pid)+'"]');ckLive.modal={typ,pid};if(ckData)ckApplicera(ckData);ckFocusDialog();}
function ckStangModal(){ckLive.modal=null;if(ckData)ckApplicera(ckData);
 ckRestoreFocus(ckModalReturn);ckModalReturn=null;}

// ---- Huvudvy ----
async function vyCockpit(){
 // Sekvensnumret: en äldre läsning som blir klar efter en nyare ritar aldrig (överlappande hämtningar).
 const nr=sekvNy('cockpit');
 try{
  const [vaxel,mbudget,projekt,celler,milstolpar,felko,handelser,beslut,,leverantorer,korningar,agentAktivitet,infra,vaxelManad,mottaget,hem,lage,agarlage,drift]=await Promise.all([
   lasVaxelLogg(),lasModellBudget(),lasProjektStatus(),lasCeller(),lasMilstolparStatus(),lasFelko(),lasHandelser(30),lasBeslutsko(),lasPuls(),lasLeverantorer(),lasKorningar(),lasAgentAktivitet(),lasProjektInfra(),lasVaxelManad(),lasMottaget().catch(()=>null),lasHemBas().catch(()=>null),lasProjektLage(),lasAgarlage({tvinga:true}).catch(()=>null),lasCkDrift()]);
  // Ägarbesluten i kön och de som händelseloggens beslutsrader pekar på: samma läsning ger stoppvaktens frågor och larmen.
  const agarIds=[...new Set([...beslut.filter(b=>b.kalla==='agarbeslut').map(b=>b.id),...handelser.filter(h=>h&&h.typ==='beslut'&&h.kalla_id).map(h=>h.kalla_id)])];
  // Livssignalerna läses för uppdragen som körs och för körningarna som säger att de pågår.
  const kandidater=ckPagaendeKandidater(korningar).map(k=>k.task_id).filter(Boolean);
  const [vaxelProjekt,agarRader,jobb,arbetsunderlag]=await Promise.all([lasVaxelProjekt(vaxel),lasAgarbeslutRader(agarIds),lasJobbLage(kandidater,vaxel),ckLasArbetsunderlag(kandidater)]);
  if(!sekvAktuell('cockpit',nr))return;
  // En läsning som blir klar efter ett vybyte får inte rita cockpiten över den nya vyn (#506).
  if(aktuellRutt&&aktuellRutt.id!=='cockpit')return;
  ckFel=null;farskStampla('cockpit');
  satBeslutAntal();
  // En valfri källa som inte kunde läsas den här gången behåller sin senast kända data, märkt med tiden
  // den lästes (statusraden säger "Källa otillgänglig: … (visar data från HH:MM)"), i stället för att försvinna.
  const kallor={leverantorer,korningar,agentAktivitet,infra,drift,vaxelManad},gamla={};
  for(const k of Object.keys(CK_KALLNAMN)){
   if(kallor[k]!=null){ckKallTid[k]=Date.now();continue;}
   if(ckData&&ckData[k]!=null){kallor[k]=ckData[k];gamla[k]=ckKallTid[k]||Date.now();}
  }
  if(hem)hemData=hem;
  ckData={gamla,vaxel,mbudget,projekt,celler,milstolpar,felko,handelser,beslut,vaxelProjekt,agarRader,larm:ckLarmIds(agarRader),...kallor,jobb,mottaget,arbetsunderlag,hem,lage,agarlage};
  ckBildUppdatera(ckData);
  ckLevRader=new Map((kallor.leverantorer||[]).map(r=>[r.id,r]));
  ckLive.pagar=ckPagarIds(ckData);
  const nya=ckDiff(ckData);
  ckApplicera(ckData);
  ckSpelaUpp(nya);
  if($('vy')?.innerHTML)farskStampla('cockpit',$('vy').innerHTML);
 }catch(e){
  if(!sekvAktuell('cockpit',nr)||aktuellRutt&&aktuellRutt.id!=='cockpit')return;
  satBeslutAntal();
  // Källan är otillgänglig: senast kända data står kvar med sin ålder, och all rörelse stannar.
  ckLive.pagar=new Set();
  if(ckData){ckFel={text:String(e?.message||e),senast:SENAST_OK.get('cockpit')?.tid||Date.now()};ckLive.sig='';ckBildUppdatera(ckData);ckApplicera(ckData);}
  else{ckFel={text:String(e?.message||e),senast:Date.now()};ckLive.sig='';$('vy').innerHTML=kallaOtillganglig('cockpit',e);}
 }
}
// Noderna som arbetar: leverantörer och projekt med ett jobb som körs med färsk livssignal.
function ckPagarIds(d){
 const s=new Set(ckBild(d).tasks.filter(t=>t.active&&t.provider).map(t=>'lev:'+t.provider));
 for(const p of ckJobbProjekt(d))s.add('prj:'+p);
 return s;
}
// Modal och låda hör till ett besök i cockpiten. När vyn lämnas stängs de, och routerns minnesbild av
// cockpiten tas bort om den visade dem; annars visas bilden, med modalen, direkt vid återkomst (#506).
function ckLamnaOverlager(){
 const oppen=!!(ckLive.modal||ckLive.lada);
 ckLive.modal=null;ckLive.lada=null;
 if(oppen){VY_MINNE.delete('cockpit|');if(ckData&&aktuellRutt?.id==='cockpit')ckApplicera(ckData);}
}
// Klick och tangenter delegeras på document så att de överlever omritningar.
if(!ckLadaLyssnare){
 ckLadaLyssnare=true;
 document.addEventListener('click',e=>{
  const t=e.target;
  if(t?.closest?.('[data-ck-rorelse]')){ckMotionChoice=ckMotionEnabled()?'av':'pa';try{localStorage.setItem('zeus.cockpit.rorelse',ckMotionChoice);}catch{}ckLive.sig='';if(ckData)ckApplicera(ckData);$('vy')?.querySelector?.('[data-ck-rorelse]')?.focus?.();return;}
  const zoom=t?.closest?.('[data-ck-zoom]');
  if(zoom){const action=zoom.getAttribute('data-ck-zoom');ckZoom=action==='reset'?100:Math.max(80,Math.min(140,ckZoom+(action==='in'?10:-10)));ckLive.sig='';if(ckData)ckApplicera(ckData);$('vy')?.querySelector?.('[data-ck-zoom="'+ckAttr(action)+'"]')?.focus?.();return;}
  const flik=t?.closest?.('button[data-ck-flik]');
  if(flik){ckFlik=flik.getAttribute('data-ck-flik');ckLive.lada=null;ckLive.modal=null;ckLive.sig='';if(ckData)ckApplicera(ckData);$('vy')?.querySelector?.('[data-ck-flik="'+ckAttr(ckFlik)+'"]')?.focus?.();vyCockpit();return;}
  if(t?.closest?.('button[data-ck-arkiv]')){ckVisaArkiv=!ckVisaArkiv;ckLive.lada=null;ckLive.sig='';if(ckData)ckApplicera(ckData);return;}
  // En extern länk (PR på GitHub) öppnas i en ny flik; lådan står kvar.
  if(t?.closest?.('a[data-ck-extern]'))return;
  // En länk i modalen eller lådan leder till en annan vy: stäng båda först, så att de inte ritas igen vid återkomst (#506).
  if(t?.closest?.('.ck-modal a[href], #ckLada a[href]')){ckLamnaOverlager();return;}
  const modal=t?.closest?.('[data-ck-modal]');
  if(modal){e.stopPropagation?.();ckOppnaModal(modal.getAttribute('data-ck-modal'),modal.getAttribute('data-pid'),modal);return;}
  if(t?.closest?.('[data-ck-modalstang]')){ckStangModal();return;}
  const rikt=t?.closest?.('[data-ck-riktning]');
  if(rikt){ckRiktning(rikt.getAttribute('data-ck-riktning'),$('vy')?.querySelector?.('#ckRiktningText')?.value);return;}
  if(t?.matches?.('[data-ck-modalbak]')){ckStangModal();return;}
  if(t?.closest?.('[data-ck-stang]')){ckStangLada();return;}
  if(t?.closest?.('#ckBakgrund')){ckStangLada();return;}
  const pausa=t?.closest?.('[data-ck-pausa]');
  if(pausa){ckPausa(pausa.getAttribute('data-ck-pausa'),true,pausa.getAttribute('data-namn')||'projektet');return;}
  const ater=t?.closest?.('[data-ck-ateruppta]');
  if(ater){ckPausa(ater.getAttribute('data-ck-ateruppta'),false,ater.getAttribute('data-namn')||'projektet');return;}
  const nod=t?.closest?.('[data-ck-nod]');
  if(nod){ckOppnaLada(nod.getAttribute('data-ck-nod'),nod);return;}
 });
 window.addEventListener('hashchange',()=>{if(tolkaHash(location.hash).rutt.id!=='cockpit')ckLamnaOverlager();});
 document.addEventListener('keydown',e=>{
  if(e.key==='Tab'&&(ckLive.modal||ckLive.lada)){
   const root=$('vy')?.querySelector?.(ckLive.modal?'.ck-modal':'#ckLada.oppna');
   const items=[...(root?.querySelectorAll?.('button:not([disabled]),a[href],textarea,input,select,[tabindex="0"]')||[])].filter(x=>!x.hidden&&x.getClientRects?.().length);
   if(items.length){const first=items[0],last=items[items.length-1];if(e.shiftKey&&(document.activeElement===first||!root.contains(document.activeElement))){e.preventDefault();last.focus();}else if(!e.shiftKey&&(document.activeElement===last||!root.contains(document.activeElement))){e.preventDefault();first.focus();}}
  }
  if(e.key==='Escape'&&(ckLive.modal||ckLive.lada)){if(ckLive.modal)ckStangModal();else ckStangLada();return;}
  if((e.key==='Enter'||e.key===' ')&&e.target?.closest?.('[data-ck-nod]')&&!e.target.closest('button,a,textarea')){e.preventDefault?.();const nod=e.target.closest('[data-ck-nod]');ckOppnaLada(nod.getAttribute('data-ck-nod'),nod);}
 });
}
