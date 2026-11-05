// ---------- v3: Cockpit (O5 + O7) — agent- och projektnivå live, med riktig data ----------
// O5 (#487) ritade vyn ur kontrakterade vyer. O7 (#490) lägger mockupernas live-lager ovanpå:
// docs/ux/cockpit-mockups/D-nodkarta-swarm.html (flik Agenter) och E-projekt-niva.html (flik Projekt)
// är normativ referens. Samma beteenden: ringar som andas, linjer som pulserar, datapaket åt båda
// hållen, rullande miniloggar, count-up, beslutsstack, detaljlåda och ägarkontroller.
//
// Skillnaden mot mockupen: där drivs allt av setInterval och Math.random. Här drivs varje rörelse av
// en verklig dataförändring mellan två läsningar (20 s-cykeln i 10-rutter): en ny eller ändrad rad i
// zeus_vaxel_log eller zeus_handelselogg ger paket på linjen, puls på noden och en glidande loggrad.
// Den första läsningen är baslinje och animerar ingenting. Inget hittas på.
//
// Datakällor: zeus_providers (alla leverantörer, aktiv/avstängd, namn), zeus_vaxel_log (anrop),
// zeus_trad_korningar (körningar som pågår: startade, inte klara), zeus_kostnadsposter (vilket projekt ett anrop hör till),
// zeus_agent_aktivitet (byggagenterna via GitHub, O7e), zeus_modell_budget_status, zeus_projekt_status, zeus_cell_ekonomi, zeus_projekt_puls() (läge och
// delar), zeus_milstolpar_status, zeus_felko, zeus_handelselogg och zeus_beslutsko (+ zeus_agarbeslut
// för fragat_av, så att stoppvaktens frågor hamnar överst).
// Ägaråtgärder med riktig mottagare kopplas live: pausa/återuppta (zeus_projekt_pausa, 081) och
// korrigera riktning / planera nästa steg (zeus_riktning_korrigera, 210) och felkö (zeus_felko_atgard). Auktoritet, kill och svar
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
 moln:@contract("moln/korning.schema.json"),
 riktningArgs:@contract("rpc/zeus_riktning_korrigera.args.schema.json"),
 riktningSvar:@contract("rpc/zeus_riktning_korrigera.response.schema.json"),
};
const CK_FARG={anthropic:'var(--moln)',mistral:'var(--zeus)',gemini_vertex_eu:'var(--projekt)',gemini_aistudio:'var(--projekt)',moonshot:'var(--du)',openai:'var(--lank)',jev:'var(--varning)',deepinfra:'var(--du)',nebius:'var(--zeus)'};
const ckFarg=p=>CK_FARG[p]||'var(--lank)';
// Codex är ett eget GitHub-agentflöde, inte växeln; OpenAI här är växelns GPT-anrop.
const CK_LEV_NAMN={anthropic:'Anthropic (Claude)',mistral:'Mistral',gemini_vertex_eu:'Gemini (Vertex EU)',gemini_aistudio:'Gemini (AI Studio)',moonshot:'Moonshot (Kimi)',openai:'OpenAI (GPT)',jev:'Jev',deepinfra:'DeepInfra (Kimi)',nebius:'Nebius (Kimi, EU)'};
// Namnet ur zeus_providers när det finns (ägaren kan ändra det), annars det inbyggda. På kartan används
// det korta namnet när ägarens är för långt för att få plats mellan noderna; hela namnet står i lådan.
let ckLevRader=new Map();
const ckLevNamn=p=>ckLevRader.get(p)?.namn||CK_LEV_NAMN[p]||p;
const ckLevKortNamn=p=>{const n=ckLevNamn(p);return n.length<=20?n:(CK_LEV_NAMN[p]||n.slice(0,19)+'…');};
const lasVaxelLogg=()=>lasVy('zeus_vaxel_log',CK_SCHEMAS.vaxel,q=>q.order('created_at',{ascending:false}).limit(120));
const lasProjektStatus=()=>lasVy('zeus_projekt_status',CK_SCHEMAS.projekt,q=>q);
const lasModellBudget=()=>lasVy('zeus_modell_budget_status',CK_SCHEMAS.mbudget,q=>q);
const lasMilstolparStatus=()=>lasVy('zeus_milstolpar_status',CK_SCHEMAS.milstolpar,q=>q.limit(400));
const lasFelko=()=>lasVy('zeus_felko',CK_SCHEMAS.felko,q=>q.order('felko_at',{ascending:false}).limit(50)).catch(()=>null);
// Kartan kan falla tillbaka på växelloggen. Uppdragslistan skiljer ett läsfel från en tom kö.
const lasLeverantorer=()=>lasVy('zeus_providers',CK_SCHEMAS.lev,q=>q.order('id')).catch(()=>[]);
const lasKorningar=()=>lasVy('zeus_trad_korningar',CK_SCHEMAS.korning,q=>q.order('startad_at',{ascending:false,nullsFirst:false}).limit(200)).catch(()=>null);
const lasMolnByggen=()=>lasVy('zeus_moln_korningar',CK_SCHEMAS.moln,
 q=>q.not('byggorder_id','is',null).in('status',['begard','startad']).order('begard_at',{ascending:false}).limit(50),
 'id,task_id,forsok,status,begard_at,startad_at,github_run_id').catch(()=>null);
const lasAgentAktivitet=()=>lasVy('zeus_agent_aktivitet',CK_SCHEMAS.agentakt,q=>q.order('agent')).catch(()=>[]);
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
const CK_PAGAR=new Set(['claimed','running','startad','reserverad']);
function ckPagaende(korningar){
 const sett=new Set(),ut=[];
 for(const k of korningar||[]){
  if(!k||k.klar_at||!CK_PAGAR.has(k.status))continue;
  const s=ckSedan(k.startad_at);if(s===null||s>21600)continue;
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
// Rörelse bara när ägaren inte har bett om mindre rörelse (WCAG 2.3.3). CSS stänger av all
// animation i samma läge; JS hoppar då över paket och count-up och sätter slutvärdet direkt.
// Rörelse, format och count-up är delade med de andra vyerna (35-mc.js).
const ckRorelse=()=>mcRorelse();

// ---- Tillstånd mellan läsningarna ----
let ckFlik='agenter',ckData=null,ckLadaLyssnare=false;
const ckLive={init:false,sedd:new Set(),logg:[],mini:new Map(),tl:new Map(),rik:new Map(),arbetarTill:new Map(),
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
function ckPrjLage(p,puls){
 if(p.status==='dödad')return 'dodad';
 if(p.status==='pausad')return 'pausad';
 if(String(p.fas||'').toLowerCase()==='pausat'||puls?.lage==='pausad')return 'pausad';
 if(puls?.lage==='star_still')return 'stillast';
 if(puls?.lage==='arbetar')return 'arbetar';
 return 'vantar';
}
const CK_FASER=[['IDÉ',250],['ANALYS',430],['BYGGE',610],['MARKNAD',790]];
function ckFasIndex(fas){const f=String(fas||'').toLowerCase();
 if(/id[eé]/.test(f))return 0;if(/analys|valid|utred|plan/.test(f))return 1;if(/bygg|utveckl/.test(f))return 2;return 3;}
function ckSenasteVaxelPerProjekt(d){
 const m=new Map();
 for(const r of d.vaxel){const pid=d.vaxelProjekt.get(r.id);if(!pid)continue;
  const f=m.get(pid);if(!f||String(r.created_at)>String(f.created_at))m.set(pid,r);}
 return m;
}

// ---- SVG-strängar (all data via esc) ----
function ckNodSvg(n){
 // n: {id,x,y,r,farg,klass,namn,sub,subKlass,mitt,ring,agent,titel}
 const r=n.r;
 let h='<g class="nod '+n.klass+'" style="color:'+n.farg+'" data-ck-k="nod:'+esc(n.id)+'" data-ck-nodg="'+esc(n.id)+'" data-ck-nod="'+esc(n.id)+'" role="button" tabindex="0" aria-label="'+esc((n.etikett||n.namn)+', '+n.sub)+'">'
  +'<circle class="statusring" cx="'+n.x+'" cy="'+n.y+'" r="'+(r+6)+'" style="stroke:'+n.farg+'"></circle>';
 if(n.ring){
  const rr=r-5,C=2*Math.PI*rr,off=C*(1-Math.max(0,Math.min(1,n.ring.andel)));
  h+='<circle cx="'+n.x+'" cy="'+n.y+'" r="'+rr+'" class="bana"></circle>'
   +'<circle class="bage" cx="'+n.x+'" cy="'+n.y+'" r="'+rr+'" style="stroke:'+n.farg+';stroke-dasharray:'+C.toFixed(1)+';stroke-dashoffset:'+off.toFixed(1)+'" transform="rotate(-90 '+n.x+' '+n.y+')"><title>'+esc(n.ring.etikett)+'</title></circle>'
   +'<circle class="kropp" cx="'+n.x+'" cy="'+n.y+'" r="'+(r-9)+'" style="stroke:'+n.farg+'"></circle>';
 }else{
  h+='<circle class="ytterring" cx="'+n.x+'" cy="'+n.y+'" r="'+(r+5)+'" style="stroke:'+n.farg+'"></circle>'
   +'<circle class="kropp" cx="'+n.x+'" cy="'+n.y+'" r="'+r+'" style="stroke:'+n.farg+'"></circle>'
   +'<circle cx="'+n.x+'" cy="'+n.y+'" r="'+(r*0.35).toFixed(1)+'" style="fill:'+n.farg+';opacity:.85"></circle>';
 }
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
function ckHubSvg(x,y,r,namn,sub,halo){
 return '<g class="nod arbetar hub" style="color:var(--du)">'
  +'<circle cx="'+x+'" cy="'+y+'" r="'+halo+'" class="halo"></circle>'
  +'<circle class="statusring" cx="'+x+'" cy="'+y+'" r="'+(r+8)+'" style="stroke:var(--du)"></circle>'
  +'<circle class="kropp hubkropp" cx="'+x+'" cy="'+y+'" r="'+r+'"></circle>'
  +'<circle cx="'+x+'" cy="'+y+'" r="'+(r*0.4).toFixed(1)+'" style="fill:var(--du)"></circle>'
  +'<text class="nod-namn hubnamn" x="'+x+'" y="'+(y+r+22)+'" text-anchor="middle">'+esc(namn)+'</text>'
  +'<text class="nod-sub" x="'+x+'" y="'+(y+r+38)+'" text-anchor="middle" style="fill:var(--du)">'+esc(sub)+'</text></g>';
}
const ckArbetar=id=>ckLive.pagar.has(id)||(ckLive.arbetarTill.get(id)||0)>Date.now();

// ---- Flik Agenter (mockup D) ----
// Nio platser runt kontrollplanet (O7d: alla leverantörer i zeus_providers). Hörnen först (aktiva),
// sedan övre raden och nedre paret bredvid händelseloggen. Avstånden räcker för etiketter på 20 tecken
// i viewBox 900×560; tests/test_cockpit_live.py prövar att inga etiketter krockar vid 1280 och 390 px.
const CK_D_POS=[[120,190],[780,190],[150,420],[750,420],[450,72],[270,72],[630,72],[300,472],[600,472]];
// Alla leverantörer i zeus_providers får en nod, plus de som bara syns i loggen eller budgeten.
// lage: avstangd (aktiv=false i zeus_providers), aktiv (<15 min), vilar (äldre anrop), aldrig (inga anrop
// i loggen och ingen förbrukning denna månad). Ordningen är stabil: aktiva, vilande, aldrig använda,
// avstängda; inom varje grupp efter id. Positionerna byter då bara plats när en leverantör byter grupp.
const CK_LAGE_ORDNING={aktiv:0,vilar:1,aldrig:2,avstangd:3};
function ckAgentModell(d){
 const {per,budget,tak}=ckAggregera(d.vaxel,d.mbudget);
 const rader=new Map((d.leverantorer||[]).map(r=>[r.id,r]));
 const levIds=[...new Set([...rader.keys(),...Object.keys(per),...Object.keys(tak)])];
 const pagar=ckPagaende(d.korningar);
 const lev=levIds.map(p=>{
  const rad=rader.get(p)||null,a=per[p]||null,l=ckLevLage(p,a,budget,tak);
  const avstangd=!!rad&&rad.aktiv===false,egna=pagar.filter(k=>k.lev===p);
  // En körning som pågår gör leverantören aktiv även innan dess första anrop syns i loggen.
  const alder=avstangd?'avstangd':egna.length?'nu':a?ckAlder(a.senast):(budget[p]>0?'gammal':'aldrig');
  const lage=avstangd?'avstangd':egna.length||l.st==='aktiv'?'aktiv':alder==='aldrig'?'aldrig':'vilar';
  return {p,a,...l,stoppad:l.stoppad&&!avstangd,rad,avstangd,alder,lage,pagar:egna,b:budget[p]||0,t:tak[p]||0};
 }).sort((x,y)=>(CK_LAGE_ORDNING[x.lage]-CK_LAGE_ORDNING[y.lage])||x.p.localeCompare(y.p));
 const kanda=new Set(lev.map(l=>l.p));
 return {lev,budget,tak,per,pagar,pagarHub:pagar.filter(k=>!k.lev||!kanda.has(k.lev))};
}
// Avstängd: anteckningens första mening om ägaren skrivit en, annars bara "avstängd".
function ckAvstangdText(l){const a=String(l.rad?.anteckning||'').trim();if(!a)return 'avstängd';const m=a.match(/^.*?[.!?](\s|$)/);return (m?m[0]:a).trim().slice(0,160);}
function ckLevSub(l){
 if(l.avstangd)return '■ AVSTÄNGD';
 if(l.stoppad)return '■ STOPPAD';
 if(l.pagar.length)return 'ARBETAR · '+String(l.pagar[0].via||'').toUpperCase();
 if(l.lage==='aldrig')return 'ALDRIG ANVÄND';
 if(!l.a)return 'VILAR · ÄLDRE ÄN LOGGEN';
 return (l.lage==='aktiv'?'AKTIV · ':'VILAR · ')+ckSedanText(l.a.senast).toUpperCase();
}
function ckKartaAgenter(d,m){
 const HX=450,HY=290;
 let linjer='',noder='';
 m.lev.forEach((l,i)=>{
  const [x,y]=CK_D_POS[i%CK_D_POS.length];
  const id='lev:'+l.p;
  const dd='M'+HX+','+HY+' C'+(HX+(x-HX)*0.38).toFixed(0)+','+(HY+(y-HY)*0.27).toFixed(0)+' '+(HX+(x-HX)*0.73).toFixed(0)+','+(HY+(y-HY)*0.67).toFixed(0)+' '+x+','+y;
  const dampad=l.stoppad||l.avstangd,arb=!dampad&&ckArbetar(id);
  linjer+=ckLinjeSvg(id,dd,ckFarg(l.p),(l.avstangd?'avstangd':l.stoppad?'stoppad':'alder-'+l.alder)+(arb?' aktiv':''));
  noder+=ckNodSvg({id,x,y,r:46,farg:ckFarg(l.p),klass:(l.avstangd?'avstangd':l.stoppad?'stoppad':'alder-'+l.alder+(l.lage!=='aktiv'?' vilar':''))+(arb?' arbetar':''),
   namn:ckLevKortNamn(l.p),etikett:ckLevNamn(l.p),sub:ckLevSub(l),subKlass:l.stoppad?'stopp':l.avstangd?'avst':l.pagar.length?'arb':''});
 });
 const kpd='M'+HX+','+HY+' C'+HX+',360 '+HX+',430 '+HX+',482';
 linjer+=ckLinjeSvg('kp',kpd,'var(--dampad)',ckArbetar('kp')?'aktiv':'');
 noder+=ckNodSvg({id:'kp',x:HX,y:482,r:34,farg:'var(--dampad)',klass:ckArbetar('kp')?'arbetar':'',namn:'Händelseloggen',sub:'ZEUS_HANDELSELOGG'});
 return '<svg class="ck-svg" viewBox="0 0 900 560" preserveAspectRatio="xMidYMid meet" role="img" aria-label="'+esc('Kontrollplanet med '+m.lev.length+' leverantörer')+'">'
  +linjer+noder+ckHubSvg(HX,HY,58,'Kontrollplan · Zeus',m.pagar.length?(m.pagar.length+(m.pagar.length===1?' KÖRNING PÅGÅR':' KÖRNINGAR PÅGÅR')):'SUPABASE · ORKESTRERAR',82)+'</svg>';
}
function ckPagarText(k){return 'Arbetar: '+[k.via,k.modell,k.kalla==='moln'?'molnkörning':''].filter(Boolean).join(' · ')+' · startad '+ckSedanText(k.startad_at);}
function ckLevUppgift(l){
 const a=l.a;
 if(l.avstangd)return 'AVSTÄNGD — '+ckAvstangdText(l);
 if(l.stoppad)return 'STOPPAD — '+l.orsak+'.';
 if(l.pagar.length)return ckPagarText(l.pagar[0])+(l.pagar.length>1?' (+'+(l.pagar.length-1)+' till)':'');
 if(a?.senaste)return 'Senast: '+[a.senaste.model,a.senaste.klass,a.senaste.status].filter(Boolean).join(' · ')+' · '+ckSedanText(a.senast);
 if(l.lage==='aldrig')return 'Aldrig använd: inga anrop bland växelns 120 senaste och ingen förbrukning denna månad.';
 return 'Förbrukning denna månad, men inga anrop bland växelns 120 senaste.';
}
function ckKortAgenter(d,m){
 return m.lev.map(l=>{
  const id='lev:'+l.p,a=l.a;
  const roll=a?.senaste?.klass||'leverantör';
  return '<div class="ck-kort'+(l.avstangd?' avstangd':l.stoppad?' stoppad':'')+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0">'
   +'<div class="huvud"><span class="prick'+(!l.avstangd&&!l.stoppad&&(l.st==='aktiv'||l.pagar.length)?' pulserar':'')+'" style="background:'+ckFarg(l.p)+'"></span>'
   +'<span class="namn" style="color:'+ckFarg(l.p)+'">'+esc(ckLevNamn(l.p))+'</span>'
   +(l.avstangd?'<span class="badge avst">AVSTÄNGD</span>':l.stoppad?'<span class="badge stopp">STOPPAD</span>':l.lage==='aldrig'?'<span class="badge aldrig">ALDRIG ANVÄND</span>':'<span class="roll">'+esc(roll)+'</span>')+'</div>'
   +'<div class="uppgift">'+esc(ckLevUppgift(l))+'</div>'
   +'<div class="ck-minilogg" data-ck-lista="mini:'+esc(id)+'">'+ckMiniRader(id)+'</div>'
   +'<div class="ck-stapel"><i style="width:'+(l.t?Math.min(100,Math.round(l.b/l.t*100)):0)+'%;background:'+ckFarg(l.p)+'"></i></div>'
   +'<div class="fot"><span>'+esc((a?a.anrop:0)+' anrop'+(a&&a.fel?' · '+a.fel+' fel':''))+'</span><span>'+ckTalSpan(l.b,'kr')+(l.t?' / '+esc(kr(l.t)):'')+'</span></div>'
   +'</div>';
 }).join('');
}

// ---- Byggagenter via GitHub (O7e) ----
// Codex, Claude Code, Kimi (koordinatorn) och Zeus byggare arbetar genom PR:er, inte genom växeln. De får
// en egen rad kort under leverantörerna i stället för fler noder i kartan: de nio leverantörsnoderna och
// deras etiketter behåller sina platser, och en rad HTML-kort kan inte krocka vid någon bredd eller med
// bredare reservtypsnitt. Fyra fasta kort, även utan rad i vyn. research och annat får ingen egen plats.
// Källan är zeus_agent_aktivitet, som GitHub-jobbet fyller var tionde minut: aktiviteten ligger upp till
// ~10 min efter, och det står på raden och i lådan.
const CK_BYGG=[['codex','Codex','var(--lank)'],['claude_code','Claude Code','var(--moln)'],['kimi','Kimi (koordinator)','var(--du)'],['zeus_byggare','Zeus byggare','var(--zeus)']];
const CK_GITHUB_PR='https://github.com/Carneteg/Project-Zeus/pull/';
const CK_BYGG_KALLA='via GitHub · uppdateras var 10:e min';
function ckByggModell(d){
 const rader=new Map((d.agentAktivitet||[]).map(r=>[r.agent,r]));
 return CK_BYGG.map(([agent,namn,farg])=>{
  const rad=rader.get(agent)||null;
  const alder=rad?ckAlder(rad.senaste_aktivitet):'aldrig';
  const lage=!rad?'aldrig':alder==='nu'?'aktiv':'vilar';
  return {agent,namn,farg,rad,alder,lage};
 });
}
function ckByggSub(b){
 if(!b.rad)return 'INGEN AKTIVITET RAPPORTERAD';
 return (b.lage==='aktiv'?'AKTIV · ':'VILAR · ')+ckSedanText(b.rad.senaste_aktivitet).toUpperCase();
}
function ckByggPrText(r){return '#'+r.senaste_pr+' '+String(r.senaste_titel||'');}
function ckKortBygg(d){
 return ckByggModell(d).map(b=>{
  const id='bygg:'+b.agent,r=b.rad;
  return '<div class="ck-kort ck-bygg alder-'+b.alder+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0" aria-label="'+esc(b.namn+', '+ckByggSub(b))+'">'
   +'<div class="huvud"><span class="prick'+(b.lage==='aktiv'?' pulserar':'')+'" style="background:'+b.farg+'"></span>'
   +'<span class="namn" style="color:'+b.farg+'">'+esc(b.namn)+'</span></div>'
   +'<div class="ck-bygg-status">'+esc(ckByggSub(b))+'</div>'
   +'<div class="uppgift">'+esc(r?'Senaste PR: '+ckByggPrText(r):'Ingen aktivitet rapporterad från GitHub ännu.')+'</div>'
   +'<div class="fot"><span>'+(r?ckTalSpan(r.oppna_pr,'int'):'0')+' öppna PR</span><span>'+(r?ckTalSpan(r.mergade_7d,'int'):'0')+' mergade 7 d</span></div>'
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
  +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(b.lage==='aktiv'?'var(--ok)':'var(--dampad)')+'">'+esc({aktiv:'AKTIV',vilar:'VILAR',aldrig:'INGEN AKTIVITET'}[b.lage])+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Senast</div><div class="v">'+esc(r?ckSedanText(r.senaste_aktivitet):'aldrig')+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Öppna PR</div><div class="v">'+esc(String(r?r.oppna_pr:0))+'</div></div>'
  +'<div class="cockpit-stat"><div class="l">Mergade 7 d</div><div class="v">'+esc(String(r?r.mergade_7d:0))+'</div></div>'
  +'</div>'
  +'<div class="cockpit-sektion">Senaste PR</div>'
  +(r?'<div class="ck-orderkort"><a class="ck-prlank" data-ck-extern href="'+esc(CK_GITHUB_PR+r.senaste_pr)+'" target="_blank" rel="noopener noreferrer">'+esc(ckByggPrText(r))+'</a><br><span class="dampad">'+esc('senast '+ckSedanText(r.senaste_aktivitet))+'</span></div>'
   :'<p class="dampad">Ingen aktivitet rapporterad. Agenten har ingen PR i zeus_agent_aktivitet.</p>')
  +'<div class="cockpit-sektion">Källa</div><p class="dampad">'+esc('GitHub, rapporterat till zeus_agent_aktivitet var tionde minut. Aktiviteten kan ligga upp till ~10 min efter. Agenten härleds ur grenens prefix.')+'</p>'
  +'</div>';
}

// ---- Flik Projekt (mockup E) ----
function ckProjektModell(d){
 const vaxelPer=ckSenasteVaxelPerProjekt(d);
 const projekt=d.projekt.filter(p=>p&&p.project_id).map(p=>{
  const cell=d.celler.find(c=>c.project_id===p.project_id);
  const b=cell?ckTal(cell.forbrukat_manad_sek):ckTal(p.kop_sek),t=cell?ckTal(cell.budget_sek):0;
  const puls=d.puls?.get(p.project_id)||null,lage=ckPrjLage(p,puls);
  const agent=vaxelPer.get(p.project_id)||null;
  const ring=puls&&puls.delar>0?{andel:puls.klara/puls.delar,mitt:puls.klara+'/'+puls.delar,etikett:puls.klara+' av '+puls.delar+' delar klara (godkänd plan)'}
   :{andel:t?b/t:0,mitt:(t?Math.round(b/t*100):0)+'%',etikett:cell?'Budget denna månad: '+kr(b)+(t?' av '+kr(t):''):'Ingen budgetcell: köpt hittills '+kr(b)};
  return {p,cell,b,t,lage,puls,agent,ring,fas:ckFasIndex(p.fas)};
 });
 return {projekt};
}
function ckKartaProjekt(d,m){
 const HX=130,HY=290;
 let h='<svg class="ck-svg" viewBox="0 0 900 560" preserveAspectRatio="xMidYMid meet" role="img" aria-label="'+esc('Pipeline med '+m.projekt.length+' projekt')+'">';
 for(const [namn,x] of CK_FASER)h+='<text class="fasetikett" x="'+(x-40)+'" y="36">'+esc(namn)+'</text><line class="faslinje" x1="'+(x+55)+'" y1="48" x2="'+(x+55)+'" y2="540"></line>';
 const perKol=[[],[],[],[]];for(const q of m.projekt)perKol[q.fas].push(q);
 let linjer='',noder='';
 perKol.forEach((kol,i)=>{
  // Som mockup E: noderna sprids i höjdled så att linjerna från hubben inte ligger på varandra.
  const x=CK_FASER[i][1],bas=[200,400,160,330][i],steg=kol.length>1?Math.min(150,380/(kol.length-1)):0;
  const start=kol.length>1?Math.max(110,Math.min(bas-steg*(kol.length-1)/2,490-steg*(kol.length-1))):bas;
  kol.forEach((q,j)=>{
   const y=Math.round(start+j*steg),id='prj:'+q.p.project_id,mx=(HX+x)/2;
   const farg=q.lage==='dodad'||q.lage==='pausad'?'var(--dampad)':'var(--projekt)';
   const linjeKl=q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':'';
   linjer+=ckLinjeSvg(id,'M'+HX+','+HY+' C'+mx+','+HY+' '+mx+','+y+' '+(x-52)+','+y,farg,linjeKl+(ckArbetar(id)&&!linjeKl?' aktiv':''));
   const sub=q.lage==='dodad'?'■ DÖDAD':q.lage==='stillast'?'■ STÅR STILL':q.lage==='pausad'?'■ PAUSAD':(String(q.p.fas||'').toUpperCase()+' · '+(q.lage==='arbetar'?'ARBETAR':'VÄNTAR'));
   noder+=ckNodSvg({id,x,y,r:46,farg,klass:(q.lage==='dodad'?'dodad':q.lage==='pausad'?'pausad':q.lage==='stillast'?'stillast':q.lage==='arbetar'?'arbetar':'')+(ckArbetar(id)&&q.lage!=='dodad'?' arbetar':''),
    namn:String(q.p.namn||'').slice(0,22),sub,subKlass:q.lage==='stillast'?'still':q.lage==='dodad'?'dod':'',
    ring:q.ring,mitt:q.lage==='dodad'?'✕':q.ring.mitt,
    agent:q.agent?{farg:ckFarg(q.agent.provider),titel:'Senast: '+ckLevNamn(q.agent.provider)+' · '+(q.agent.model||'')}:null});
  });
 });
 return h+linjer+noder+ckHubSvg(HX,HY,54,'Zeus Core','KONTROLLPLAN',76)+'</svg>';
}
function ckKortProjekt(d,m){
 return m.projekt.map(q=>{
  const id='prj:'+q.p.project_id,p=q.p;
  const badge=q.lage==='dodad'?'<span class="badge dod">DÖDAD</span>':q.lage==='stillast'?'<span class="badge still">STÅR STILL</span>':q.lage==='pausad'?'<span class="badge paus">PAUSAD</span>'
   :'<span class="badge fas">'+esc(p.fas||'')+'</span>';
  const uppgift=q.lage==='stillast'?('Står still'+(q.puls?.orsak?': '+q.puls.orsak:'')+'. Stoppvakten väntar på ditt beslut.')
   :q.puls?q.puls.rubrik:('Intäkt verifierad: '+kr(p.intakt_verifierad_sek)+(p.dagar_sedan_start!=null?' · '+p.dagar_sedan_start+' dagar':''));
  const agent=q.agent?'senast byggt av <b style="color:'+ckFarg(q.agent.provider)+'">'+esc(ckLevNamn(q.agent.provider))+'</b> · '+esc(q.agent.model||''):'<span class="dampad">ej tilldelad — ingen modell har arbetat i projektet ännu</span>';
  return '<div class="ck-kort'+(q.lage==='stillast'?' stillast':q.lage==='pausad'?' pausad':q.lage==='dodad'?' dodad':'')+'" data-ck-k="kort:'+esc(id)+'" data-ck-nod="'+esc(id)+'" role="button" tabindex="0">'
   +'<div class="huvud"><span class="prick'+(q.lage==='arbetar'?' pulserar':'')+'" style="background:var(--projekt)"></span><span class="namn" style="color:var(--projekt)">'+esc(p.namn||'')+'</span>'+badge+'</div>'
   +'<div class="uppgift">'+esc(uppgift)+'</div>'
   +'<div class="agent-rad"><span class="aprick" style="background:'+(q.agent?ckFarg(q.agent.provider):'var(--kant)')+'"></span>'+agent+'</div>'
   +'<div class="ck-minilogg" data-ck-lista="mini:'+esc(id)+'">'+ckMiniRader(id)+'</div>'
   +'<div class="ck-stapel"><i style="width:'+(q.t?Math.min(100,Math.round(q.b/q.t*100)):0)+'%;background:var(--projekt)"></i></div>'
   +'<div class="fot"><span>'+esc(q.lage==='pausad'?'pausad':p.status||'')+'</span><span>'+ckTalSpan(q.b,'kr')+(q.t?' / '+esc(kr(q.t)):'')+'</span></div>'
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
const CK_KORNING_NAMN={planering:'Planering',tillagg:'Tillägg',byggorder:'Byggorder',svar:'Svar'};
function ckMolnByggen(rader){
 if(rader===null)return '<p>Molnbyggarnas status kunde inte läsas.</p>';
 if(!rader.length)return '<p>Inga begärda eller startade molnbyggen.</p>';
 return '<ul>'+rader.map(r=>'<li><b>'+esc(r.status==='startad'?'Start kvitterad':'Start begärd')+'</b>'
  +' · uppdrag '+esc(r.task_id)+' · försök '+esc(r.forsok)+' · '+esc(tid(r.startad_at||r.begard_at))
  +(r.github_run_id?'<a href="https://github.com/Carneteg/Project-Zeus/actions/runs/'+esc(r.github_run_id)+'"> · Visa körning</a>':'')+'</li>').join('')+'</ul>';
}
function ckProjektBlockerare(puls,projekt){
 if(puls===null)return '<p>Projektens vänteläge kunde inte läsas.</p>';
 const rader=[...puls.values()].filter(r=>['koar','vantar','star_still'].includes(r.lage));
 if(!rader.length)return '<p>Inga projekt i kön eller med rapporterade blockerare.</p>';
 return '<ul>'+rader.map(r=>{
  const mal=r.lage==='vantar'?'#beslut':'#projekt/'+r.project_id+'/styrning';
  const lank=r.lage==='vantar'?'Öppna Beslutskön':'Öppna Styrning';
  return '<li><b>'+esc(projekt.get(r.project_id)||r.projekt)+'</b> · '+esc(PULS_LAGEN[r.lage][0])+' · '+esc(r.rubrik)
   +(r.orsak?'<p>Orsak: '+esc(r.orsak)+'</p>':'')+'<p><a href="'+esc(mal)+'">'+lank+'</a></p></li>';
 }).join('')+'</ul>';
}
function ckArbetsko(d){
 const projekt=new Map(d.projekt.map(p=>[p.project_id,p.namn]));
 const pagaende=ckPagaende(d.korningar);
 const gamla=new Map();
 for(const k of d.korningar||[]){
  if(!k.klar_at&&CK_PAGAR.has(k.status)&&ckSedan(k.startad_at)>21600)gamla.set(k.kalla+':'+k.korning_id,k);
 }
 const korning=k=>esc(CK_KORNING_NAMN[k.via]||k.via)+' · '+esc(projekt.get(k.project_id)||'Projekt okänt')
  +' · '+esc(k.modell||'Modell ej kvitterad')+' · '+esc(k.kalla==='moln'?'Molnkörning':'Uppdrag')
  +' · start '+esc(tid(k.startad_at));
 return '<section class="kort" data-ck-k="arbetsko" aria-label="Uppdrag och blockerare"><h2>Uppdrag och blockerare</h2>'
  +'<p class="dampad">Senast läst '+esc(tid(d.verifieradAt))+' · upp till 200 rapporterade körningsrader.</p>'
  +'<h3>Molnbyggarnas kö</h3>'+ckMolnByggen(d.molnByggen)
  +'<h3>Pågående körningar</h3>'
  +(d.korningar===null?'<p>Körningsstatus kunde inte läsas.</p>':pagaende.length?'<ul>'+pagaende.map(k=>'<li>'+korning(k)+'</li>').join('')+'</ul>':'<p>Inga rapporterade pågående körningar.</p>')
  +(gamla.size?'<h3>Körningar att kontrollera</h3><p>Start för mer än sex timmar sedan. Slutstatus saknas.</p><ul>'+[...gamla.values()].map(k=>'<li>'+korning(k)+' · <a href="#projekt/'+esc(k.project_id)+'/styrning">Öppna Styrning</a></li>').join('')+'</ul>':'')
  +'<h3>Projekt som väntar eller står still</h3>'+ckProjektBlockerare(d.puls,projekt)
  +'<h3>Fastnade uppdrag</h3><p class="dampad">Kör igen köar uppdraget på nytt. Tidigare kostnader ligger kvar.</p>'
  +'<p role="status" id="ckFelkoStatus">'+esc(ckFelkoStatus)+'</p>'
  +(d.felko===null?'<p>Felkön kunde inte läsas.</p>':d.felko.length?'<ul>'+d.felko.map(f=>{
   const knapp=(atgard,namn)=>'<button type="button" data-ck-felko="'+esc(f.id)+'" data-atgard="'+atgard+'"'+(ckFelkoPagar.has(f.id)?' disabled':'')+'>'+namn+'</button>';
   return '<li><b>'+esc(f.mal||f.id)+'</b> · '+esc(f.arbetsyta||'Arbetsyta okänd')+' · '+esc(f.forsok)+' försök · '+(f.cost_sek==null?'Kostnad okänd':esc(kr(f.cost_sek)))
    +'<p>Orsak: '+esc(f.felko_orsak)+(f.senaste_fel?' · '+esc(f.senaste_fel):'')+' · '+esc(tid(f.felko_at))+'</p>'
    +'<p>Åtgärdas av ägaren</p><div class="rad">'+knapp('kor_igen','Kör igen')+knapp('avfarda','Avfärda')+'</div></li>';
  }).join('')+'</ul>':'<p>Inga uppdrag i felkön.</p>')
  +'</section>';
}
const ckFelkoPagar=new Set();
let ckFelkoStatus='';
async function ckFelkoAtgard(id,atgard){
 const args={p_task_id:id,p_atgard:atgard};
 if(ckFelkoPagar.has(id)||!ckData?.felko?.some(f=>f.id===id)||!schemaCheck(DRIFT_V3.felkoArgs,args))return;
 if(!confirm(atgard==='kor_igen'?'Köa uppdraget igen? Kontrollera tidigare resultat och eventuella sidoeffekter.':'Avfärda uppdraget? Det avbryts och körs inte igen.'))return;
 ckFelkoPagar.add(id);ckFelkoStatus='Åtgärden har begärts.';
 ckApplicera(ckData);
 try{
  const {data,error}=await sb.rpc('zeus_felko_atgard',args);
  if(error){
   ckFelkoStatus='Åtgärden nekades: '+String(error.message||'Okänt fel').slice(0,200);
  }else if(!schemaCheck(DRIFT_V3.felkoSvar,data)||data!==atgard){
   ckFelkoStatus='Åtgärden kunde inte bekräftas. Kontrollera kön före ett nytt försök.';
  }else{
   ckFelkoStatus=atgard==='kor_igen'?'Kvitterat: uppdraget är köat igen.':'Kvitterat: uppdraget är avfärdat.';
  }
 }catch{
  ckFelkoStatus='Svaret kunde inte läsas. Kontrollera kön före ett nytt försök.';
 }finally{
  const fore=ckData;
  await vyCockpit();
  ckFelkoPagar.delete(id);
  if(ckData!==fore&&(!aktuellRutt||aktuellRutt.id==='cockpit'))ckApplicera(ckData);
 }
}
function ckBeslutStack(d){
 const beslut=ckUtanLarm(d);
 const stopp=new Set((d.agarRader||[]).filter(a=>a&&a.fragat_av==='stoppvakt'&&a.status==='vantar').map(a=>a.id));
 const prio={hog:0,normal:1,lag:2};
 const ko=[...beslut].sort((a,b)=>(stopp.has(b.id)-stopp.has(a.id))||((prio[a.prioritet]??1)-(prio[b.prioritet]??1))||String(b.skapad_at).localeCompare(String(a.skapad_at)));
 const visa=ko.slice(0,3);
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
function ckHuvud(d,etikett,aktiva,totalt,kostnad,tak,kostEtikett){
 const n=ckUtanLarm(d).length,larm=d.beslut.length-n;
 return '<div class="ck-huvud" data-ck-k="huvud">'
  +'<span class="ck-chip">'+esc(etikett)+'</span>'
  +'<div class="ck-piller"><span>'+esc(ckFlik==='agenter'?'AGENTER':'PROJEKT')+' <b>'+ckTalSpan(aktiva,'int')+'/'+esc(String(totalt))+'</b> aktiva</span>'
  +'<a href="#beslut" class="ck-raknare'+(n?' har':'')+'"><b>'+ckTalSpan(n,'int')+'</b> beslut väntar</a>'
  +(larm>0?'<a href="#beslut" class="ck-larmlank">+'+esc(String(larm))+' larm</a>':'')
  +'<span>FELKÖ <b>'+(d.felko===null?'Okänd':ckTalSpan(d.felko.length,'int'))+'</b></span>'
  +'<span>'+esc(kostEtikett)+' <span class="ck-budgetmini"><i style="width:'+(tak?Math.min(100,Math.round(kostnad/tak*100)):0)+'%"></i></span> '+ckTalSpan(kostnad,'kr')+(tak===null?' · globalt tak okänt':' / '+esc(kr(tak)))+'</span>'
  +'<span class="ck-system"><span class="ck-puls" aria-hidden="true"></span>SYSTEM LIVE</span></div></div>';
}

// ---- Detaljlåda ----
function ckLadaHtml(d,id){
 if(!id)return '';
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
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(l.stoppad?'var(--fel)':l.avstangd?'var(--dampad)':l.st==='aktiv'||l.pagar.length?'var(--ok)':'var(--dampad)')+'">'+esc(l.avstangd?'AVSTÄNGD':l.stoppad?'STOPPAD':l.pagar.length?'ARBETAR':{aktiv:'AKTIV',vilar:'VILAR',aldrig:'ALDRIG ANVÄND'}[l.lage])+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Kostnad · månad</div><div class="v">'+esc(kr(l.b))+(l.t?' / '+esc(kr(l.t)):'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Anrop (120 senaste)</div><div class="v">'+esc(String(a.anrop))+(a.fel?' · '+esc(String(a.fel))+' fel':'')+'</div></div>'
   +'</div>'
   +(l.avstangd?'<div class="cockpit-sektion">Avstängd i zeus_providers</div><div class="ck-orderkort varn"><b>■ Avstängd</b><br>'+esc(ckAvstangdText(l))+'</div>':'')
   +'<div class="cockpit-sektion">Aktuell order</div><div class="ck-orderkort'+(l.stoppad?' varn':'')+'">'
   +(l.stoppad?'<b>■ Stoppad</b><br>Orsak: '+esc(l.orsak):l.pagar.length?l.pagar.map(k=>esc(ckPagarText(k))).join('<br>'):esc(a.senaste?('Senast: '+[a.senaste.model,a.senaste.klass,a.senaste.status].filter(Boolean).join(' · ')+' · '+ckSedanText(a.senast)):l.lage==='aldrig'?'Aldrig använd: inga anrop bland växelns 120 senaste och ingen förbrukning denna månad.':'Ingen order registrerad ännu.'))+'</div>'
   +'<div class="cockpit-sektion">Modeller i bruk</div><p>'+esc([...a.modeller].join(', ')||'—')+'</p>'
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
  const dod=q.lage==='dodad',pauskonflikt=q.lage==='pausad'&&p.status!=='pausad';
  const statusText=q.lage==='stillast'?'STÅR STILL':q.lage==='pausad'?'PAUSAD':(p.status||'').toUpperCase();
  return '<div class="lh"><span class="lprick" style="background:var(--projekt)"></span><div><h3>'+esc(p.namn||'')+'</h3><div class="roll">'+esc('FAS '+(p.fas||'')+' · '+statusText)+'</div></div>'
   +'<button type="button" class="stang" data-ck-stang>Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-statrad">'
   +'<div class="cockpit-stat"><div class="l">Fas</div><div class="v">'+esc(p.fas||'–')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v" style="color:'+(q.lage==='stillast'?'var(--varning)':dod||q.lage==='pausad'?'var(--dampad)':'var(--ok)')+'">'+esc(statusText)+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Budget denna månad</div><div class="v">'+esc(kr(q.b))+(q.t?' / '+esc(kr(q.t)):'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">'+esc(q.puls&&q.puls.delar>0?'Delar klara':'Intäkt verifierad')+'</div><div class="v">'+esc(q.puls&&q.puls.delar>0?q.puls.klara+' / '+q.puls.delar:kr(p.intakt_verifierad_sek))+'</div></div>'
   +'<div class="cockpit-stat bred"><div class="l">Senaste modell (växeln)</div><div class="v">'+(q.agent?'<span style="color:'+ckFarg(q.agent.provider)+'">'+esc(ckLevNamn(q.agent.provider))+'</span> · '+esc(q.agent.model||''):'ej tilldelad')+'</div></div>'
   +'</div>'
   +'<div class="cockpit-sektion">Aktuell byggorder / läge</div><div class="ck-orderkort'+(q.lage==='stillast'?' varn':'')+'">'
   +esc(q.puls?q.puls.rubrik:'Läget är okänt — projektpulsen kunde inte läsas.')+(q.puls&&q.puls.orsak?'<br>Orsak: '+esc(q.puls.orsak):'')+'</div>'
   +'<div class="cockpit-sektion">Milstolpar & kill-kriterier</div>'
   +(milstolpar.length?milstolpar.map(m=>'<div class="cockpit-milstolpe"><span>'+(m.kill_utlost||m.status==='utlost'?'❌':m.status==='nadd'?'✅':m.status==='stoppad'?'⏸':'⏳')+'</span><span>'+esc(m.titel||'')+'</span>'+(m.kill_kriterium?'<span class="kill">'+esc(String(m.kill_kriterium).slice(0,60))+'</span>':'')+'</div>').join(''):'<p class="dampad">Inga milstolpar ännu.</p>')
   +'<div class="cockpit-sektion">Tidslinje</div><div class="cockpit-historik">'+(historik||'<p class="dampad">Inga händelser ännu.</p>')+'</div>'
   +'<div class="cockpit-sektion">Ägarkontroller</div>'
   +(dod?'<p class="dampad">Projektet är stoppat. Historiken finns kvar i Arkiv.</p>':pauskonflikt
    ?'<p role="status">Projektet behandlas som pausat. Projektstatus och fas behöver stämmas av före en ändring.</p><p><a href="#projekt/'+esc(pid)+'/styrning">Öppna projektets Styrning</a></p>'
    :'<div class="cockpit-knappar">'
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

// ---- Modaler: riktning (live RPC), auktoritet (länkar), stoppa (länk) ----
function ckModalHtml(d){
 const m=ckLive.modal;if(!m)return '';
 const p=d.projekt.find(x=>x.project_id===m.pid);
 const namn=p?p.namn:'projektet';
 const kanPlanera=p?.status==='aktiv'&&ckPrjLage(p,d.puls?.get(p.project_id))!=='pausad';
 let h='<div class="ck-modal-bak oppna" data-ck-k="modal" data-ck-modalbak><div class="ck-modal" role="dialog" aria-modal="true" aria-label="'+esc(m.typ)+'">';
 if(m.typ==='riktning'){
  h+='<h3>Korrigera riktning · '+esc(namn)+'</h3>'
   +'<p class="dampad">Instruktionen läggs först i ett planeringsuppdrag (zeus_riktning_korrigera). Zeus föreslår en ny planversion som du godkänner; inget byggs på den nya riktningen före ditt ja.</p>'
   +'<textarea id="ckRiktningText" minlength="10" maxlength="2000" placeholder="Vad ska ändras? Minst 10 tecken."></textarea>'
   +'<div class="ck-modal-knappar"><button type="button" data-ck-modalstang>Avbryt</button><button type="button" class="ja" data-ck-riktning="'+esc(m.pid)+'"'+(kanPlanera?'':' disabled')+'>Skicka instruktion</button></div>';
 }else if(m.typ==='auktoritet'){
  const cell=d.celler.find(c=>c.project_id===m.pid);
  const alt=[
   ['Höj projektets budgettak','Begär mer pengar för projektet. Beslutet tas i Ekonomi och går genom din budgetbegäran.','nu '+(cell?kr(cell.budget_sek):'–'),'#ekonomi'],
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

// ---- Hela vyn som sträng ----
function ckVyHtml(d){
 let huvud,karta,kort,titel,tagg,bygg='';
 if(ckFlik==='agenter'){
  const m=ckAgentModell(d);
  const kost=d.mbudget.reduce((s,r)=>s+(Number(r.forbrukat_manad_sek)||0),0),tak=d.modellTak??null;
  huvud=ckHuvud(d,'SWARM · V3 COCKPIT',m.lev.filter(l=>(l.st==='aktiv'||l.pagar.length)&&!l.stoppad&&!l.avstangd).length,m.lev.length,kost,tak,'MODELLKOSTNAD');
  karta=ckKartaAgenter(d,m);kort=ckKortAgenter(d,m);bygg=ckKortBygg(d);titel='Systemkarta · kontrollplan och agenter';tagg='LIVE · zeus_providers · zeus_vaxel_log';
 }else{
  const m=ckProjektModell(d);
  const totalt=d.celler.find(c=>c.niva==='totalt');
  huvud=ckHuvud(d,'PROJEKTKARTA · CELLNIVÅ',m.projekt.filter(q=>q.lage==='arbetar'||q.lage==='vantar').length,m.projekt.length,
   totalt?ckTal(totalt.forbrukat_manad_sek):m.projekt.reduce((s,q)=>s+q.b,0),totalt?ckTal(totalt.budget_sek):0,'PORTFÖLJ DENNA MÅNAD');
  karta=ckKartaProjekt(d,m);kort=ckKortProjekt(d,m);titel='Pipeline · projektens färd genom faserna';tagg='LIVE · zeus_projekt_puls';
 }
 const logg=ckLive.logg.map(e=>ckRad(e,false)).join('');
 return '<div id="ckSkal" class="ck-skal" data-ck-vy="'+esc(ckFlik)+'">'
  +'<div class="cockpit-flikar" role="tablist" aria-label="Cockpit-vyer">'
  +'<button type="button" role="tab" data-ck-flik="agenter" aria-selected="'+(ckFlik==='agenter')+'">Agenter · växeln</button>'
  +'<button type="button" role="tab" data-ck-flik="projekt" aria-selected="'+(ckFlik==='projekt')+'">Projekt · cellerna</button></div>'
  +huvud
  +'<div class="ck-layout"><div class="ck-vanster">'
  +'<div class="ck-paneltitel">'+esc(titel)+' <span class="live-tag">'+esc(tagg)+'</span></div>'
  +'<div class="ck-karta">'+karta+'</div>'
  +'<div class="ck-kortrad">'+kort+'</div>'
  +(ckFlik==='agenter'?'<div class="ck-paneltitel ck-byggtitel">Byggagenter · GitHub <span class="live-tag gh">'+esc(CK_BYGG_KALLA)+'</span></div><div class="ck-byggyta"><div class="ck-byggrad">'+bygg+'</div></div>':'')
  +'</div>'
  +'<div class="ck-hoger"><div class="ck-paneltitel">Live Activity Log <span class="live-tag">'+esc(ckFlik==='agenter'?'agent_events':'projekthändelser')+'</span></div>'
  +'<div class="ck-terminal" data-ck-lista="terminal">'+(logg||'')+'</div>'
  +(logg?'':'<p class="dampad ck-tomlogg">Inga händelser ännu — loggen fylls när systemet arbetar.</p>')+ckBeslutStack(d)+'</div></div>'
  +ckArbetsko(d)
  +'<div class="cockpit-bakgrund'+(ckLive.lada?' oppna':'')+'" id="ckBakgrund" data-ck-k="bakgrund"></div>'
  +'<aside class="cockpit-lada'+(ckLive.lada?' oppna':'')+'" id="ckLada" data-ck-k="lada" aria-label="Detaljer"'+(ckLive.lada?' role="dialog" aria-modal="true"':'')+'>'+ckLadaHtml(d,ckLive.lada)+'</aside>'
  +(ckLive.modal?ckModalHtml(d):'<div data-ck-k="modal" hidden></div>')
  +'</div>';
}
// Signaturen avgör om skalet kan uppdateras på plats: samma flik och samma noder.
function ckSignatur(d){
 const ids=ckFlik==='agenter'?ckAgentModell(d).lev.map(l=>l.p+l.lage):ckProjektModell(d).projekt.map(q=>q.p.project_id+q.fas+q.lage);
 return ckFlik+'|'+ids.join(',');
}

// ---- Uppdatering på plats (mockupens beteenden överlever 20 s-cykeln) ----
function ckEnhetsText(el){
 const c=el.cloneNode(true);
 for(const l of c.querySelectorAll?c.querySelectorAll('[data-ck-lista]'):[])l.innerHTML='';
 return c.outerHTML;
}
const ckRaknaUpp=(el,fran,till,fmt)=>mcRakna(el,fran,till,fmt);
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
 const html=ckVyHtml(d),sig=ckSignatur(d);
 const fokus=document.activeElement,overlay=ckOverlager();
 const fokusIndex=overlay?.contains?.(fokus)?ckFokusmal(overlay).indexOf(fokus):-1;
 const aterstallFokus=()=>{
  if(fokusIndex<0||fokus?.isConnected)return;
  const mal=ckFokusmal(ckOverlager());
  (mal[fokusIndex]||mal[0])?.focus?.();
 };
 const skal=vy.querySelector?vy.querySelector('#ckSkal'):null;
 if(!skal||skal.__ckGen!==ckLive.gen||ckLive.sig!==sig||typeof document.createElement!=='function'){
  vy.innerHTML=html;
  ckLive.gen++;ckLive.sig=sig;
  const ny=vy.querySelector?vy.querySelector('#ckSkal'):null;
  if(ny){ny.__ckGen=ckLive.gen;ckLive.html=new Map([...ny.querySelectorAll('[data-ck-k]')].map(el=>[el.getAttribute('data-ck-k'),ckEnhetsText(el)]));}
  aterstallFokus();
  return 'hel';
 }
 const tpl=document.createElement('template');tpl.innerHTML=html;
 const nytt=tpl.content.querySelector('#ckSkal');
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
 aterstallFokus();
 return 'plats';
}

// ---- Puls: linje + nod + paket (porterad från mockup D:s pulsera) ----
function ckPuls(nodId,riktning){
 const skal=$('vy')?.querySelector?.('#ckSkal');if(!skal)return false;
 const linje=skal.querySelector('[data-ck-linje="'+ckAttr(nodId)+'"]');
 if(!linje)return false;
 if(linje.classList.contains('dodad')||linje.classList.contains('pausad')||linje.classList.contains('stoppad')||linje.classList.contains('avstangd'))return false;
 const nod=skal.querySelector('[data-ck-nodg="'+ckAttr(nodId)+'"]');
 ckLive.arbetarTill.set(nodId,Date.now()+CK_PULS_MS);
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
async function ckPausa(pid,pausa,namn){
 const fraga=pausa?('Pausa '+namn+'?\nProjektet spärras för nya uppdrag och väntande uppdrag avbryts. En påbörjad körning kan behöva avslutas separat.')
  :('Återstarta '+namn+'?\nProjektet får ta emot nya uppdrag igen, inom sitt mandat och sin budget.');
 if(!confirm(fraga))return;
 const r=await sb.rpc('zeus_projekt_pausa',{p_projekt:pid,p_pausa:pausa});
 if(r.error){toast('Åtgärden nekades: '+String(r.error.message||'').slice(0,200));return;}
 const d=r.data;
 if(d&&d.status===(pausa?'pausad':'aktiv')){toast(pausa?'Projektet är pausat.':'Projektet är återstartat.');ckStangLada();await vyCockpit();}
 else toast('Svaret kunde inte bekräftas — uppdatera sidan och kontrollera läget före ett nytt försök.');
}
async function ckRiktning(pid,text){
 const p=ckData?.projekt.find(p=>p.project_id===pid);
 if(p?.status!=='aktiv'||ckPrjLage(p,ckData.puls?.get(pid))==='pausad'){
  toast('Projektets verifierade läge tillåter inget planeringsuppdrag.');return false;
 }
 const args={p_projekt:pid,p_instruktion:String(text||'').trim()};
 if(!schemaCheck(CK_SCHEMAS.riktningArgs,args)){toast('Instruktionen ska vara 10–2 000 tecken.');return false;}
 if(!confirm('Skicka instruktionen till Zeus?\nEtt planeringsuppdrag läggs; den nya planen gäller först när du godkänt den.'))return false;
 const r=await sb.rpc('zeus_riktning_korrigera',args);
 if(r.error){toast('Instruktionen nekades: '+String(r.error.message||'').replace(/^zeus_spärr:\s*/,'').slice(0,200));return false;}
 if(!r.data||!schemaCheck(CK_SCHEMAS.riktningSvar,r.data)||r.data.project_id!==pid){toast('Svaret kunde inte bekräftas — kontrollera Styrning innan du skickar igen.');return false;}
 toast('Planeringsuppdraget är lagt. Zeus föreslår en ny plan som du godkänner.');
 ckLive.modal=null;ckStangLada();await vyCockpit();return true;
}
let ckLadaFokus=null,ckModalFokus=null;
function ckOverlager(){return $('vy')?.querySelector?.(ckLive.modal?'.ck-modal':'#ckLada.oppna');}
function ckFokusmal(panel){
 return [...(panel?.querySelectorAll?.('a[href],button:not([disabled]),textarea:not([disabled])')||[])];
}
function ckOppnaLada(id,oppnare=document.activeElement){
 ckLadaFokus=oppnare;ckLive.lada=id;ckLive.modal=null;
 if(ckData)ckApplicera(ckData);
 ckFokusmal(ckOverlager())[0]?.focus?.();
}
function ckStangLada(){
 ckLive.lada=null;
 if(ckData&&(!aktuellRutt||aktuellRutt.id==='cockpit'))ckApplicera(ckData);
 if(ckLadaFokus?.isConnected)ckLadaFokus.focus?.();
 ckLadaFokus=null;
}
function ckOppnaModal(typ,pid,oppnare=document.activeElement){
 if(!ckLive.modal)ckModalFokus=oppnare;
 ckLive.modal={typ,pid};
 if(ckData)ckApplicera(ckData);
 const panel=ckOverlager();
 (panel?.querySelector?.('#ckRiktningText')||ckFokusmal(panel)[0])?.focus?.();
}
function ckStangModal(){
 ckLive.modal=null;
 if(ckData)ckApplicera(ckData);
 if(ckModalFokus?.isConnected)ckModalFokus.focus?.();
 else if(ckLive.lada)ckFokusmal(ckOverlager())[0]?.focus?.();
 ckModalFokus=null;
}

// ---- Huvudvy ----
async function vyCockpit(){
 const aktuell=vyLasning('cockpit');if(!aktuell())return;
 try{
  const [vaxel,mbudget,projekt,celler,milstolpar,felko,handelser,beslut,modellTak,puls,leverantorer,korningar,agentAktivitet,molnByggen]=await Promise.all([
   lasVaxelLogg(),lasModellBudget(),lasProjektStatus(),lasCeller(),lasMilstolparStatus(),lasFelko(),lasHandelser(30),lasBeslutsko(),lasGlobaltModelltak(),lasPuls(),lasLeverantorer(),lasKorningar(),lasAgentAktivitet(),lasMolnByggen()]);
  // Ägarbesluten i kön och de som händelseloggens beslutsrader pekar på: samma läsning ger stoppvaktens frågor och larmen.
  const agarIds=[...new Set([...beslut.filter(b=>b.kalla==='agarbeslut').map(b=>b.id),...handelser.filter(h=>h&&h.typ==='beslut'&&h.kalla_id).map(h=>h.kalla_id)])];
  const [vaxelProjekt,agarRader]=await Promise.all([lasVaxelProjekt(vaxel),lasAgarbeslutRader(agarIds)]);
  // En läsning som blir klar efter ett vybyte får inte rita cockpiten över den nya vyn (#506).
  if(!aktuell())return;
  ckData={vaxel,mbudget,modellTak,projekt,celler,milstolpar,felko,handelser,beslut,vaxelProjekt,agarRader,larm:ckLarmIds(agarRader),puls,leverantorer,korningar,agentAktivitet,molnByggen,verifieradAt:new Date().toISOString()};
  ckLevRader=new Map(leverantorer.map(r=>[r.id,r]));
  ckLive.pagar=new Set(ckAgentModell(ckData).lev.filter(l=>l.pagar.length&&!l.avstangd&&!l.stoppad).map(l=>'lev:'+l.p));
  const nya=ckDiff(ckData);
  ckApplicera(ckData);
  ckSpelaUpp(nya);
 }catch(e){if(aktuell()){ckLive.sig='';$('vy').innerHTML=felRuta(e);}}
}
// Modal och låda hör till ett besök i cockpiten. När vyn lämnas stängs de, och routerns minnesbild av
// cockpiten tas bort om den visade dem; annars visas bilden, med modalen, direkt vid återkomst (#506).
function ckLamnaOverlager(){
 const oppen=!!(ckLive.modal||ckLive.lada);
 ckLive.modal=null;ckLive.lada=null;ckModalFokus=null;ckLadaFokus=null;
 if(oppen){VY_MINNE.delete('cockpit|');if(ckData&&aktuellRutt?.id==='cockpit')ckApplicera(ckData);}
}
// Klick och tangenter delegeras på document så att de överlever omritningar.
if(!ckLadaLyssnare){
 ckLadaLyssnare=true;
 document.addEventListener('click',e=>{
  const t=e.target;
  const flik=t?.closest?.('button[data-ck-flik]');
  if(flik){ckFlik=flik.getAttribute('data-ck-flik');ckLive.lada=null;ckLive.modal=null;ckLive.sig='';if(ckData)ckApplicera(ckData);vyCockpit();return;}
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
  const fel=t?.closest?.('[data-ck-felko]');
  if(fel){ckFelkoAtgard(fel.getAttribute('data-ck-felko'),fel.getAttribute('data-atgard'));return;}
  const pausa=t?.closest?.('[data-ck-pausa]');
  if(pausa){ckPausa(pausa.getAttribute('data-ck-pausa'),true,pausa.getAttribute('data-namn')||'projektet');return;}
  const ater=t?.closest?.('[data-ck-ateruppta]');
  if(ater){ckPausa(ater.getAttribute('data-ck-ateruppta'),false,ater.getAttribute('data-namn')||'projektet');return;}
  const nod=t?.closest?.('[data-ck-nod]');
  if(nod){ckOppnaLada(nod.getAttribute('data-ck-nod'),nod);return;}
 });
 window.addEventListener('hashchange',()=>{if(tolkaHash(location.hash).rutt.id!=='cockpit')ckLamnaOverlager();});
 document.addEventListener('keydown',e=>{
  if(e.key==='Escape'&&(ckLive.modal||ckLive.lada)){if(ckLive.modal)ckStangModal();else ckStangLada();return;}
  if(e.key==='Tab'&&(ckLive.modal||ckLive.lada)){
   const panel=ckOverlager(),mal=ckFokusmal(panel),forsta=mal[0],sista=mal.at(-1),fokus=document.activeElement;
   if(forsta&&(!panel.contains(fokus)||e.shiftKey&&fokus===forsta||!e.shiftKey&&fokus===sista)){
    e.preventDefault?.();(e.shiftKey?sista:forsta).focus?.();
   }
   return;
  }
  if((e.key==='Enter'||e.key===' ')&&e.target?.closest?.('[data-ck-nod]')&&!e.target.closest('button,a,textarea')){
   e.preventDefault?.();const nod=e.target.closest('[data-ck-nod]');ckOppnaLada(nod.getAttribute('data-ck-nod'),nod);
  }
 });
}
