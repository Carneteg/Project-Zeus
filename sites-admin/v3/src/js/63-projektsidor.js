// ---------- v3: vänsterkolumn och projektsidor (#1091) ----------
// Tobias 2026-11-26: "Smal ikonrad (Rekommenderas)". Zeus: ~56 px ihopfälld i flödet, fälls ut till
// full kolumn (overlay, Escape/klick utanför). Projektnivå: alltid utfälld (pr-rail-skjut).
// Ingen migration. beslutKort återanvänds. Data ur vantarLas via vantarEfterLas (41c).
const PR_ZEUS_FARG='#a58cf0';
const PR_FARG_NAMN=[
 [/mingle/i,'#f0a24a'],
 [/polymorphic/i,'#4fc1b0'],
 [/elpris/i,'#6fa8f5'],
 [/aurefold/i,'#e07a9a'],
 [/frisör|frisor/i,'#7bc96f']
];
const PR_FARG_FALLBACK=['#f0a24a','#4fc1b0','#6fa8f5','#e07a9a','#7bc96f','#c9a227'];
const PR_KEDJA=[
 {id:'ide',etikett:'Idé',station:'ide'},
 {id:'baslinje',etikett:'Baslinje',station:'baslinje'},
 {id:'plan',etikett:'Plan',station:'byggplan'},
 {id:'bygge',etikett:'Bygge',station:'bygg'},
 {id:'publicerad',etikett:'Publicerad',station:null},
 {id:'besok',etikett:'Besök',station:null}
];
const PR_STATION_IDX=Object.fromEntries(PR_KEDJA.map((s,i)=>[s.station,i]).filter(([k])=>k));
let prRailModell=null,prRailAktiv=null,prRailOpp=false;

function prFarg(p,i=0){
 const namn=String(p?.name||p?.slug||'');
 for(const [re,f] of PR_FARG_NAMN)if(re.test(namn)||re.test(String(p?.slug||'')))return f;
 return PR_FARG_FALLBACK[i%PR_FARG_FALLBACK.length];
}
// Station (313: ide…mal) och fas (board_projects.phase) är två begrepp, ett ord per begrepp (420). Stationen ur
// projektens läge; fasen ur källan zeus_agarlage när den är läst.
function prStegText(lr){
 if(!lageKant(lr))return 'Station okänd';
 const i=LAGE_STATIONSORDNING.indexOf(lr.station);
 if(i<0)return 'Station okänd';
 const al=typeof alProjekt==='function'?alProjekt(lr.project_id):null;
 return lageStationText(lr)+(al?.fas?' · '+alFasText(al):'');
}
function prAntalText(n){
 if(n===null||n===undefined)return '?';
 return String(n);
}
function prBadgeHtml(n,etikett){
 if(n===0)return '<span class="pr-rail-badge" hidden></span>';
 const t=n===null||n===undefined?'Antal okänt':(n===1?'1 beslut väntar':n+' beslut väntar');
 return '<span class="pr-rail-badge" aria-label="'+esc(etikett||t)+'" title="'+esc(etikett||t)+'">'+esc(prAntalText(n))+'</span>';
}
// Använd redan läst beslutskö och ägarklass. En 272-fråga utan exakt aktuellt mergeunderlag,
// en oläsbar rad eller en oklassad fråga gör antalet för sin nivå okänt.
function prRailFranVantar(d){
 if(!d)return null;
 const projektFel=!!d.projekt?.fel,lageFel=!!d.lage?.fel;
 const projekt=(d.projekt?.data||[]).filter(p=>p&&typeof p.id==='string'&&typeof p.name==='string'&&!arArkiverad(p)&&p.status!=='dödad');
 const koOk=!d.ko?.fel&&Array.isArray(d.ko?.data);
 const klassad=new Map((d.agar?.data||[]).map(r=>[r.id,r]));
 const antal=new Map(),okanda=new Set();
 if(koOk)for(const r of d.ko.data){
  const pid=r.niva==='zeus'||!r.project_id?null:r.project_id;
  if(r.kalla==='agarbeslut'){
   const a=klassad.get(r.id);
   const krav=a&&(a.project_id??null)===pid?apAgarklass(a):null;
   if(krav===null){okanda.add(pid);continue;}
   if(!krav)continue;
  }
  antal.set(pid,(antal.get(pid)||0)+1);
 }
 const forNiva=pid=>koOk&&!okanda.has(pid)?antal.get(pid)||0:null;
 const lageMap=d.lage?.data instanceof Map?d.lage.data:null;
 const rader=projekt.map((p,i)=>{
  const lr=lageFel?undefined:lageRad(p.id,lageMap);
  return {id:p.id,name:p.name,slug:p.slug||null,farg:prFarg(p,i),steg:prStegText(lr),antal:forNiva(p.id),lr};
 });
 return {zeusAntal:forNiva(null),projekt:rader,fel:projektFel||(projekt.length===0&&lageFel),lastAt:d.lastAt||Date.now()};
}
function prRailArProjekt(){return !!(aktuellRutt&&aktuellRutt.niva==='projekt');}
function prRailSatKlasser(){
 const b=document.body;if(!b?.classList)return;
 b.classList.add('pr-rail-visa');
 b.classList.toggle('pr-rail-skjut',prRailArProjekt());
 // Projektnivå alltid utfälld; Zeus styrs av prRailOpp.
 const opp=prRailArProjekt()||prRailOpp;
 b.classList.toggle('pr-rail-opp',opp&&!prRailArProjekt());
 const el=$('projektRail');
 if(el){
  el.setAttribute('aria-expanded',opp?'true':'false');
  el.dataset.lage=prRailArProjekt()?'projekt':(prRailOpp?'opp':'ihop');
 }
}
function prRailOppna(opp){
 if(prRailArProjekt()){prRailOpp=false;prRailSatKlasser();return;}
 prRailOpp=!!opp;
 prRailSatKlasser();
 prRailRita();
}
function prRailHtml(m,aktivId){
 if(!m)return '<p class="pr-rail-tom" role="status">Läser projekten…</p>';
 if(m.fel&&!(m.projekt&&m.projekt.length))return '<p class="pr-rail-tom" role="alert">Projekten kunde inte läsas.</p>';
 const zeusAktiv=aktivId==='zeus';
 const projektNiva=prRailArProjekt();
 const utfalld=projektNiva||prRailOpp;
 let h='';
 if(!projektNiva){
  h+='<button type="button" class="pr-rail-expand" data-pr-rail-toggle="1" aria-expanded="'+(utfalld?'true':'false')+'" aria-controls="projektRail" aria-label="'+(utfalld?'Fäll ihop projektkolumnen':'Fäll ut projektkolumnen')+'">'+(utfalld?'‹':'›')+'</button>';
 }
 h+='<div class="pr-rail-grupp"><p class="pr-rail-rubrik">Zeus</p>'
  +'<a class="pr-rail-rad" href="#cockpit" aria-label="Zeus själv"'+(zeusAktiv?' aria-current="page"':'')+' style="--pr-farg:'+PR_ZEUS_FARG+'">'
  +'<span class="pr-rail-farg" aria-hidden="true"></span><span class="pr-rail-text"><strong>Zeus själv</strong><span>Systemet</span></span>'
  +prBadgeHtml(m.zeusAntal,'Öppna Zeus-beslut')+'</a></div>';
 h+='<div class="pr-rail-grupp"><p class="pr-rail-rubrik">Projekt</p>';
 if(!m.projekt.length)h+='<p class="pr-rail-tom">Inga aktiva projekt ännu.</p>';
 else for(const p of m.projekt){
  const vald=aktivId===p.id;
  h+='<a class="pr-rail-rad" href="#projektsida/'+esc(p.id)+'" aria-label="'+esc(p.name)+'"'+(vald?' aria-current="page"':'')+' style="--pr-farg:'+esc(p.farg)+'">'
   +'<span class="pr-rail-farg" aria-hidden="true"></span><span class="pr-rail-text"><strong>'+esc(p.name)+'</strong><span>'+esc(p.steg)+'</span></span>'
   +prBadgeHtml(p.antal)+'</a>';
 }
 h+='</div><a class="pr-rail-alla" href="#alla-projekt" aria-label="Alla projekt"'+(aktivId==='alla'?' aria-current="page"':'')+'>Alla projekt</a>';
 return h;
}
function prRailRita(m=prRailModell,aktivId=prRailAktiv){
 const el=$('projektRail');if(!el)return;
 if(m)prRailModell=m;
 if(aktivId!==undefined)prRailAktiv=aktivId;
 prRailSatKlasser();
 el.innerHTML=prRailHtml(prRailModell,prRailAktiv);
 if(typeof menyTradRita==='function')menyTradRita();
}
function prRailAktivFranRutt(rutt,projekt){
 if(rutt?.id==='projektsida'&&projekt)return projekt;
 if(rutt?.id==='alla-projekt')return 'alla';
 if(rutt?.niva==='zeus'||rutt?.id==='cockpit')return 'zeus';
 return null;
}
function prRailSynkaAktiv(){
 if(prRailArProjekt())prRailOpp=false;
 prRailRita(prRailModell,prRailAktivFranRutt(aktuellRutt,valtProjekt));
}
document.addEventListener('click',e=>{
 const t=e.target?.closest?.('[data-pr-rail-toggle]');
 if(t){e.preventDefault();prRailOppna(!prRailOpp);return;}
 if(!prRailOpp||prRailArProjekt())return;
 const rail=$('projektRail');
 if(rail&&!rail.contains(e.target))prRailOppna(false);
});
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'&&prRailOpp&&!prRailArProjekt())prRailOppna(false);
});

// ---- kedja och beslut under steg ----
function prKedjaLage(stegIdx,lr,publicerad,besok){
 if(stegIdx>=4){
  if(stegIdx===4)return publicerad?'klar':'senare';
  return besok?'klar':'senare';
 }
 if(!lageKant(lr))return 'senare';
 const nu=PR_STATION_IDX[lr.station];
 if(nu===undefined)return 'senare';
 if(stegIdx<nu)return 'klar';
 if(stegIdx>nu)return 'senare';
 // stegIdx === nu: aktuellt steg
 if(lr.lage==='klar')return 'klar';
 if(lageBehoverDig(lr))return 'vantar';
 if(lr.lage==='blockerad')return 'sparrad';
 if(lr.lage==='zeus_arbetar')return 'vantar';
 return 'vantar';
}
function prKedjaEtikett(lage){
 return {klar:'Klar',vantar:'Väntar på dig',sparrad:'Spärrad',senare:'Senare'}[lage]||'Senare';
}
function prBeslutSteg(r,a){
 if(a?.bunt==='baslinje'||r?.bunt==='baslinje')return 'baslinje';
 if(a?.typ==='merge_pr')return 'bygge';
 if(r?.kalla==='ide')return 'ide';
 if(a?.byggplan_id||/byggplan|plan/i.test(String(r?.rubrik||'')))return 'plan';
 if(/publicer|adress|live/i.test(String(r?.rubrik||'')))return 'publicerad';
 if(/besök|besok/i.test(String(r?.rubrik||'')))return 'besok';
 return 'bygge';
}
function prKedjaHtml(lr,beslutPerSteg,publicerad,besok){
 let h='<ol class="pr-kedja" aria-label="Kedjan">';
 for(let i=0;i<PR_KEDJA.length;i++){
  const s=PR_KEDJA[i],lage=prKedjaLage(i,lr,publicerad,besok);
  h+='<li class="pr-kedja-steg" data-lage="'+lage+'"><strong>'+esc(s.etikett)+'</strong><span>'+esc(prKedjaEtikett(lage))+'</span></li>';
 }
 h+='</ol>';
 // Beslut fästa under sitt steg (samma kort som Beslutskön).
 for(const s of PR_KEDJA){
  const kort=beslutPerSteg[s.id]||[];
  if(!kort.length)continue;
  h+='<div class="pr-kedja-block" data-steg="'+esc(s.id)+'"><p class="dampad">Beslut under '+esc(s.etikett)+'</p>'
   +'<div class="beslut-lista">'+kort.map(beslutKort).join('')+'</div></div>';
 }
 return h;
}
function prPanelHtml(pid,beslut,antal,nuText,senast){
 const behovHtml=(beslut.length?agarBeslutslista(beslut,pid):'')
  +(antal===null?'<p class="dampad">Ägarbeslutets klassning är ofullständig. <a href="#beslut">Öppna beslutskön</a></p>':
   beslut.length?'':'<p class="dampad">Inga klassade öppna ägarbeslut för projektet.</p>');
 const nuHtml=nuText?'<p>'+esc(nuText)+'</p>':'<p class="dampad">Inget pågående i det lästa underlaget.</p>';
 const senHtml=senast&&senast.length
  ?'<ul>'+senast.map(x=>'<li><time>'+esc(x.tid||'')+'</time> '+esc(x.text||'')+'</li>').join('')+'</ul>'
  :'<p class="dampad">Inga händelser i det lästa underlaget.</p>';
 return '<aside class="pr-panel" aria-label="Sidopanel">'
  +'<section><h3>Behöver dig</h3>'+behovHtml+'</section>'
  +'<section><h3>Zeus gör nu</h3>'+nuHtml+'</section>'
  +'<section><h3>Senast hänt</h3>'+senHtml+'</section></aside>';
}
function prHuvudHtml(p,farg,lr,budgetText,mandatText,antal){
 const n=antal===null||antal===undefined?null:antal;
 const marke=n===null?'Beslut okänt':(n===0?'Inga beslut väntar':(n===1?'1 beslut väntar på dig':n+' beslut väntar på dig'));
 return '<header class="pr-huvud" style="--pr-farg:'+esc(farg)+'"><div class="pr-huvud-stapel" aria-hidden="true"></div><div class="pr-huvud-kropp">'
  +'<h2>'+esc(p.name)+'</h2>'
  +'<div class="pr-meta">'
  +(mandatText?'<span>Mandat: <b>'+esc(mandatText)+'</b></span>':'')
  +(budgetText?'<span>Budget: <b>'+esc(budgetText)+'</b></span>':'')
  +'<span class="chip '+(n>0?'hog':'')+'">'+esc(marke)+'</span>'
  +'</div></div>'+produktPlatsHtml(p.id)+'</header>';
}

// ---- Projektläge (#1141): nästa åtgärd, ansvarig, hinder, när Zeus agerar igen ----
// Källor som Kommandobryggan får läsa: zeus_projektens_lage + zeus_projekt_puls + zeus_byggplaner.repo_orsak
// + förlopp + zeus_projekt_leveranskvitton (K3, 376). zeus_nasta_plan_hinder är inte granted till authenticated (237); hindertexten speglas i
// lage.varfor / puls.orsak / förlopp.vantar_pa. Plats för projektledarens beslut när Claudes migration finns.
// Etiketter får bara säga det datan bär (Claude GODKÄNN EFTER RÄTTNING på #1144).
const PR_LEDARBESLUT_PLATS='Okänt i sparat underlag.';
const PR_PLAN_AKTIV=new Set(['forslag','godkand']);
const PR_REPO_ORSAK={
 zeus_egen_cell:'Zeus egen kod läses inte av planeringens läsare',
 repo_saknas:'projektet har inget registrerat repo',
 repo_ej_klart:'repot är inte färdigt provisionerat',
 organisation_utesluten:'repot ligger i en organisation som planeringens läsare inte når',
 repo_ogiltigt:'repot stämmer inte med projektets organisation och namn',
 repo_lasfel:'läsningen av repot misslyckades',
 repo_ej_last:'ingen läsning av repot registrerades',
};
function prRepoOrsakText(kod){
 if(typeof kod!=='string'||!kod.trim())return null;
 return PR_REPO_ORSAK[kod.trim()]||null;
}
function prPlanPreliminar(plan){
 if(!plan||typeof plan.status!=='string'||!PR_PLAN_AKTIV.has(plan.status))return false;
 return typeof plan.repo_orsak==='string'&&!!plan.repo_orsak.trim();
}
function prPreliminarText(plan){
 if(!prPlanPreliminar(plan))return null;
 const orsak=prRepoOrsakText(plan.repo_orsak);
 return 'Plan v'+plan.version+' är preliminär: repot lästes inte'+(orsak?': '+orsak:'')+'.';
}
// Senaste raden i puls.senaste / händelseloggen — inte ett verifierat resultat.
function prSenasteHandelse(puls,hand){
 if(puls&&Array.isArray(puls.senaste)&&puls.senaste.length){
  const s=puls.senaste[0];
  if(s&&typeof s==='object'){
   const t=pulsKlocka(s.tid)||tid(s.tid)||'';
   return (t?t+' · ':'')+(s.rubrik||s.detalj||'Händelse');
  }
 }
 if(Array.isArray(hand)&&hand.length){
  const h=hand[0];
  if(h&&typeof h==='object'){
   return (tid(h.tid||h.skapad_at)||'')+' · '+(h.rubrik||h.handelse||h.typ||'Händelse');
  }
 }
 return null;
}
// Senaste verifierade resultat (K3): projektets senaste leveranskvitto med status klar (376, C3). Bara klar räknas;
// ett ofullständigt kvitto är inget resultat. Läsfel (376 inte i drift) → "Kunde inte läsas", aldrig "inget".
const PR_VERIFIERAT_FALT='order_id,project_id,pr_nummer,mergad_sha,adress,status,klar_at';
const PR_VERIFIERAT_INGET='Inget verifierat resultat ännu.';
const PR_VERIFIERAT_FEL='Kunde inte läsas.';
async function prLasVerifierat(pid){
 const {data,error}=await sb.from('zeus_projekt_leveranskvitton').select(PR_VERIFIERAT_FALT)
  .eq('project_id',pid).eq('status','klar').order('klar_at',{ascending:false}).limit(1);
 if(error||!Array.isArray(data))return {fel:true,rad:null};
 const r=data[0];
 if(!r)return {fel:false,rad:null};
 if(r.project_id!==pid||r.status!=='klar'||typeof r.mergad_sha!=='string'||!/^[0-9a-f]{40}$/.test(r.mergad_sha)
    ||typeof r.adress!=='string'||typeof r.klar_at!=='string')return {fel:true,rad:null};
 return {fel:false,rad:r};
}
async function prLasVerifieratSakert(pid){try{return await prLasVerifierat(pid);}catch{return {fel:true,rad:null};}}
function prVerifieratText(v){
 if(!v||v.fel)return PR_VERIFIERAT_FEL;
 const r=v.rad;
 if(!r)return PR_VERIFIERAT_INGET;
 const t=tid(r.klar_at)||'';
 return (t?t+' · ':'')+'Levererad'+(Number.isInteger(r.pr_nummer)?' PR #'+r.pr_nummer:'')
  +' · merge '+r.mergad_sha.slice(0,7)+' · '+r.adress;
}
function prAnsvarigText(lr){
 if(!lageKant(lr))return null;
 return LAGE_VEM[lr.vem]||lr.vem||null;
}
function prHinderText(lr,puls,forl,plan){
 const delar=[];
 if(lageKant(lr)&&lr.lage==='blockerad'&&typeof lr.varfor==='string'&&lr.varfor.trim())delar.push(lr.varfor.trim());
 else if(lageKant(lr)&&typeof lr.varfor==='string'&&lr.varfor.trim()&&lr.lage!=='klar')delar.push(lr.varfor.trim());
 if(puls&&typeof puls.orsak==='string'&&puls.orsak.trim())delar.push(puls.orsak.trim());
 if(forl&&typeof forl.vantar_pa==='string'&&forl.vantar_pa.trim())delar.push(forl.vantar_pa.trim());
 if(forl&&typeof forl.senaste_fel==='string'&&forl.senaste_fel.trim())delar.push(forl.senaste_fel.trim());
 if(forl&&typeof forl.kraver_atgard==='string'&&forl.kraver_atgard.trim())delar.push(forl.kraver_atgard.trim());
 // Preliminär plan visas en gång (banner/badge), inte igen som hinder.
 // Unika, behåll ordning.
 const sedda=new Set(),ut=[];
 for(const d of delar){if(!sedda.has(d)){sedda.add(d);ut.push(d);}}
 return ut.length?ut.join(' · '):null;
}
// Bara lage + sedan ur datan. Inga hårdkodade intervall eller gissade scheman (#1144).
function prAgerarIgenText(lr,puls){
 if(!lageKant(lr))return null;
 const delar=[];
 const lageEtikett=LAGE_LAGEN[lr.lage]?LAGE_LAGEN[lr.lage][0]:null;
 if(lageEtikett)delar.push(lageEtikett);
 const sedanRaw=(typeof lr.sedan==='string'&&lr.sedan)||(puls&&typeof puls.sedan==='string'&&puls.sedan)||null;
 const sedan=sedanRaw?(pulsKlocka(sedanRaw)||tid(sedanRaw)):null;
 if(sedan)delar.push('sedan '+sedan);
 return delar.length?delar.join(' · '):'Okänt';
}
function prLageRad(etikett,varde,opts={}){
 const tom=varde==null||varde==='';
 const text=tom?(opts.tom||'Okänt'):String(varde);
 const klass=tom?'dampad':(opts.klass||'');
 return '<div class="pr-lage-rad"><dt>'+esc(etikett)+'</dt><dd'+(klass?' class="'+klass+'"':'')+'>'+esc(text)+'</dd></div>';
}
function prLageKort(lr,puls,plan,forl,hand,ledarbeslut,verifierat){
 const prelimText=prPreliminarText(plan);
 const handelse=prSenasteHandelse(puls,hand);
 const nasta=lageKant(lr)?lr.nasta_steg:null;
 const ansvarig=prAnsvarigText(lr);
 const hinder=prHinderText(lr,puls,forl,plan);
 const agerar=prAgerarIgenText(lr,puls);
 const ledare=ledarbeslut&&String(ledarbeslut).trim()?String(ledarbeslut).trim():null;
 let h='<section class="pr-lage" aria-label="Projektläge">'
  +'<h3>Projektläge</h3>'
  +'<dl class="pr-lage-lista">'
  +prLageRad('Senaste verifierade resultat',prVerifieratText(verifierat),{klass:verifierat&&!verifierat.fel&&verifierat.rad?'':'dampad'})
  +prLageRad('Senaste händelse',handelse,{tom:'Ingen händelse i det lästa underlaget.'})
  +prLageRad('Nästa åtgärd',nasta,{tom:lageKant(lr)?'—':LAGE_OKAND})
  +prLageRad('Ansvarig',ansvarig,{tom:lageKant(lr)?'—':LAGE_OKAND})
  +prLageRad('Hinder',hinder,{tom:'Inget hinder i det lästa underlaget.',klass:hinder?'pr-lage-hinder':''})
  +prLageRad('När Zeus agerar igen',agerar,{tom:lageKant(lr)?'Okänt':LAGE_OKAND})
  +prLageRad('Projektledarens sparade förslag',ledare,{tom:PR_LEDARBESLUT_PLATS,klass:ledare?'':'dampad'})
  +'</dl>';
 if(prelimText){
  h+='<p class="pr-lage-preliminar" role="status">'+esc(prelimText)+'</p>';
 }
 return h+'</section>';
}
function prLageKortKort(lr,puls,plan,forl,verifierat){
 const handelse=prSenasteHandelse(puls,null);
 const nasta=lageKant(lr)?lr.nasta_steg:'Läge okänt';
 const ansvarig=prAnsvarigText(lr)||'—';
 const hinder=prHinderText(lr,puls,forl,plan);
 const agerar=prAgerarIgenText(lr,puls)||'Okänt';
 const prelim=prPlanPreliminar(plan);
 return '<p class="pr-lage-kort">'
  +'<span><b>Verifierat:</b> '+esc(prVerifieratText(verifierat))+'</span>'
  +(handelse?'<span><b>Senaste:</b> '+esc(handelse)+'</span>':'')
  +'<span><b>Nästa:</b> '+esc(nasta)+'</span>'
  +'<span><b>Ansvarig:</b> '+esc(ansvarig)+'</span>'
  +(hinder?'<span class="pr-lage-hinder"><b>Hinder:</b> '+esc(hinder)+'</span>':'')
  +'<span><b>Zeus igen:</b> '+esc(agerar)+'</span>'
  +(prelim?'<span class="pr-lage-preliminar">Preliminär plan</span>':'')
  +'</p>';
}

async function prLasSida(pid){
 const [projekt,lage,forlopp,hand,puls,plan,verifierat]=await Promise.all([
  las(async()=>{
   const d=await lasTabell(sb.from('board_projects').select('*').eq('id',pid).limit(1),'Projektet');
   if(!d.length)throw new Error('Projektet hittades inte');
   return d[0];
  }),
  lasProjektLage(),
  las(async()=>{
   try{return await lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>q.eq('project_id',pid).limit(1));}
   catch{return null;}
  }),
  // Senast hänt: bara detta projekt (M4). Misslyckad logg → tom lista, aldrig hela sidans fel.
  // Läsfel blir fel (inte tom lista), så att översikten kan säga okänt; panelen visar fortfarande en tom lista.
  las(()=>lasVy('zeus_handelselogg',V3_SCHEMAS.handelse,q=>q.eq('project_id',pid).order('tid',{ascending:false}).limit(8))),
  las(async()=>{
   const {data,fel}=await lasPulsResultat();
   if(fel||!data)return null;
   return data.get(pid)||null;
  }),
  // Senaste aktiva planen (forslag/godkand): repo_orsak satt = oläst repo → preliminär (#1141/#1144).
  las(async()=>{
   try{
    const d=await lasTabell(
     sb.from('zeus_byggplaner').select('id,project_id,version,status,repo_orsak,created_at')
      .eq('project_id',pid).in('status',['forslag','godkand']).order('version',{ascending:false}).limit(1),
     'Byggplanen'
    );
    const r=d[0];
    if(!r||r.project_id!==pid||!Number.isInteger(r.version)||typeof r.status!=='string')return null;
    return r;
   }catch{return null;}
  }),
  prLasVerifieratSakert(pid)
 ]);
 return {projekt,lage,forlopp,hand,puls,plan,verifierat};
}
async function vyProjektsida(pid,detalj=null){
 const id=String(pid||valtProjekt||'');
 const nr=sekvNy('projektsida'),aktuell=()=>sekvAktuell('projektsida',nr)&&!(aktuellRutt&&aktuellRutt.id!=='projektsida');
 if(!UUID_RE.test(id)){$('vy').innerHTML=felRuta(new Error('Välj ett projekt i kolumnen till vänster.'));return;}
 prRailRita(prRailModell,id);
 try{
  if(detalj){
   const [projekt,extra]=await Promise.all([
    agarLasKalla(()=>agarLasRader(sb.from('board_projects').select('id,name').eq('id',id).limit(1),
     r=>r?.id===id&&typeof r.name==='string')),
    agarLasProjektExtra(id,detalj)
   ]);
   if(!aktuell())return;
   const p=projekt.data?.[0];
   if(!p)throw new Error(projekt.fel?'Projektet kunde inte läsas.':'Projektet hittades inte.');
   $('vyRubrik').textContent=p.name;
   $('vyBeskrivning').textContent=detalj.typ==='team'?'Teamets sparade arbetsunderlag.':'Beslutsunderlaget för det här projektet.';
   $('vy').innerHTML=detalj.typ==='team'?agarTeamHtml(id,detalj.id,extra):agarBeslutHtml(id,detalj.id,extra);
   farskStampla('projektsida');
   return;
  }
  const [d,extra,arbete]=await Promise.all([prLasSida(id),agarLasProjektExtra(id),prOvLasArbete(id)]);
  if(!aktuell())return;
  if(d.projekt.fel)throw new Error(d.projekt.fel);
  const p=d.projekt.data,lr=lageRad(id,d.lage);
  const klassade=extra.agarbeslut.data;
  const mina=klassade?.rader.filter(r=>r.project_id===id)||[];
  if(p?.id!==id||typeof p.name!=='string')throw new Error('Projektuppgifterna följer inte den här projektlänken.');
  const railIdx=prRailModell?.projekt?.findIndex(x=>x.id===id)??-1;
  const farg=(railIdx>=0&&prRailModell.projekt[railIdx].farg)||prFarg(p,railIdx>=0?railIdx:0);
  const info=await lasStannaIds(mina);
  if(!aktuell())return;
  beslutStanna=info.stanna;beslutVid=info.vid;beslutLarm=info.larm;beslutBaslinje=info.baslinje;beslutOlast=info.olast;beslutRader=mina;
  const agarIds=new Set(mina.filter(r=>r.kalla==='agarbeslut').map(r=>r.id));
  const agarMap=new Map((await lasAgarbeslutRader([...agarIds])).map(a=>[a.id,a]));
  if(!aktuell())return;
  const per={};for(const s of PR_KEDJA)per[s.id]=[];
  for(const r of mina){
   const steg=prBeslutSteg(r,agarMap.get(r.id));
   (per[steg]||per.bygge).push(r);
  }
  const forl=Array.isArray(d.forlopp.data)?d.forlopp.data[0]:null;
  const budgetText=forl?pfBudgetText(forl,p):null;
  const mandatText=typeof p.mandate==='string'&&p.mandate.trim()?p.mandate.trim().slice(0,140):null;
  const publicerad=!!(forl&&((typeof forl.url==='string'&&forl.url)||forl.bygg_status==='klar'));
  const besok=false; // besöksräkning saknas i förloppsraden; noden visas som senare tills kedjesteg 8 finns
  const antal=apBeslutsantal(klassade,id);
  const nuText=lageKant(lr)?(lr.lage==='zeus_arbetar'?lr.nasta_steg:(lr.lage==='pausad'?'Projektet är pausat':null)):null;
  const senast=(d.hand.data||[]).slice(0,5)
   .map(h=>({tid:tid(h.tid||h.skapad_at),text:h.rubrik||h.handelse||h.typ||'Händelse'}));
  const puls=d.puls?.fel?null:d.puls?.data;
  const plan=d.plan?.fel?null:d.plan?.data;
  const handRader=d.hand?.fel?[]:(d.hand.data||[]);
  farskStampla('projektsida');
  $('vyRubrik').textContent=p.name;
  $('vyBeskrivning').textContent='Projektets läge, kedja och de beslut som väntar på dig.';
  // Steg 4 (likt PandaOS): översikten överst; det äldre underlaget oförändrat under "Mer om projektet".
  $('vy').innerHTML='<div class="pr-sida">'+prHuvudHtml(p,farg,lr,budgetText,mandatText,antal)
   +prOversiktHtml({lr,farg,publicerad,besok,antal,arbete,hand:d.hand?.fel?null:handRader,verifierat:d.verifierat,mina})
   +'<details class="pr-mer"><summary>Mer om projektet: team, projektläge och kedjan</summary>'
   +agarProjektHtml(id,{extra,lr,hand:handRader,verifierat:d.verifierat,fas:p.phase,projektAt:p.updated_at})
   +prLageKort(lr,puls,plan,forl,handRader,agarLedarModell(extra.projektledare).slutsats,d.verifierat)
   +'<div class="pr-layout"><div>'+prKedjaHtml(lr,per,publicerad,besok)
   +(antal===null?'<p class="dampad">Ägarbesluten kunde inte klassas fullständigt. <a href="#beslut">Öppna beslutskön</a></p>':
    mina.length?'':'<p class="dampad">Inga klassade öppna ägarbeslut för projektet.</p>')+'</div>'
   +prPanelHtml(id,mina,antal,nuText,senast)+'</div></details></div>';
  produktFyll();
  // Uppdatera rälens badge för just detta projekt utan ny läsning.
  if(prRailModell){
   const rad=prRailModell.projekt.find(x=>x.id===id);
   if(rad){rad.antal=antal;rad.steg=prStegText(lr);prRailRita(prRailModell,id);}
  }
 }catch(e){if(!aktuell())return;$('vy').innerHTML=felRuta(e);}
}
async function vyAllaProjekt(){
 const nr=sekvNy('alla-projekt'),aktuell=()=>sekvAktuell('alla-projekt',nr)&&!(aktuellRutt&&aktuellRutt.id!=='alla-projekt');
 prRailRita(prRailModell,'alla');
 try{
  const [projekt,lage,pulsMap,beslut]=await Promise.all([
   las(async()=>{
    const d=await lasTabell(sb.from('board_projects').select('*').order('created_at',{ascending:false}),'Projekten');
    return d.filter(p=>p&&typeof p.id==='string'&&typeof p.name==='string'&&!arArkiverad(p)&&p.status!=='dödad');
   }),
   lasProjektLage(),
   las(async()=>{
    const {data}=await lasPulsResultat();
    return data;
   }),
   apLasBeslut()
  ]);
  if(!aktuell())return;
  if(projekt.fel)throw new Error(projekt.fel);
  const lista=projekt.data||[];
  // En fråga per projekt (inte global limit 200) så att preliminär-markering inte faller bort tyst (#1144).
  const planMap=new Map(),verifieratMap=new Map();
  const intaktslasning=pfLasIntakt(lista.map(p=>p.id));
  await Promise.all(lista.map(async(p)=>{
   const verifierat=prLasVerifieratSakert(p.id);
   try{
    const d=await lasTabell(
     sb.from('zeus_byggplaner').select('id,project_id,version,status,repo_orsak,created_at')
      .eq('project_id',p.id).in('status',['forslag','godkand']).order('version',{ascending:false}).limit(1),
     'Byggplanen'
    );
    const r=d[0];
    if(r&&r.project_id===p.id&&Number.isInteger(r.version)&&typeof r.status==='string')planMap.set(p.id,r);
   }catch{/* saknad plan → ingen preliminär-markering, inte "okänt" på hela kortet */}
   verifieratMap.set(p.id,await verifierat);
  }));
  const intakt=await intaktslasning;
  if(!aktuell())return;
  const pulsKarta=pulsMap?.fel?null:(pulsMap?.data instanceof Map?pulsMap.data:null);
  let h=apPortfoljHtml(lista,lage,verifieratMap,beslut,intakt,new Date().toISOString())
   +'<h2>Projekt</h2><div class="pr-alla-rutnat">';
  if(!lista.length)h+='<p class="dampad">Inga aktiva projekt ännu. Godkänn en idé så dyker det upp här.</p>';
  else lista.forEach((p,i)=>{
   const lr=lageRad(p.id,lage),farg=prFarg(p,i),antal=apBeslutsantal(beslut,p.id);
   const nu=lageKant(lr)?PR_STATION_IDX[lr.station]:-1;
   const puls=pulsKarta?pulsKarta.get(p.id):null;
   const plan=planMap.get(p.id)||null;
   h+='<a class="pr-alla-kort" href="#projektsida/'+esc(p.id)+'" style="--pr-farg:'+esc(farg)+'">'
    +'<h3>'+esc(p.name)+'</h3>'
    +'<div class="pr-stegstapel" role="img" aria-label="'+esc(prStegText(lr))+'">'
    +PR_KEDJA.map((_,idx)=>'<i data-klar="'+(nu>=idx?'1':'0')+'"></i>').join('')
    +'</div>'
    +'<p class="dampad">'+esc(prStegText(lr))+' · '+(antal===null?'ägarbeslut okänt':(antal===0?'inga ägarbeslut':antal+' ägarbeslut'))+'</p>'
    +prLageKortKort(lr,puls,plan,null,verifieratMap.get(p.id))
    +'</a>';
  });
  h+='</div>';
  farskStampla('alla-projekt');
  $('vyRubrik').textContent='Alla projekt';
  $('vyBeskrivning').textContent='Ägarens beslut, pågående arbete och verifierade leveranser.';
  $('vy').innerHTML=h;
  // Spegla listan i rälen utan extra källor.
  prRailModell={zeusAntal:prRailModell?.zeusAntal??null,projekt:lista.map((p,i)=>{
   const lr=lageRad(p.id,lage);
   return {id:p.id,name:p.name,slug:p.slug||null,farg:prFarg(p,i),steg:prStegText(lr),antal:apBeslutsantal(beslut,p.id),lr};
  }),fel:false,lastAt:Date.now()};
  prRailRita(prRailModell,'alla');
 }catch(e){if(!aktuell())return;$('vy').innerHTML=felRuta(e);}
}

// Byggda vyer (rutter finns i 10-rutter.js, så nivåordningen global→projekt→zeus består).
BYGGDA.projektsida=(projekt,detalj)=>vyProjektsida(projekt,detalj);
BYGGDA['alla-projekt']=()=>vyAllaProjekt();

// Hook från Väntar på dig (41c vantarEfterLas): samma läsning fyller rälen (inga nya bakgrundskällor).
function prRailFranVantarHook(d){
 const m=prRailFranVantar(d);
 if(m)prRailRita(m,prRailAktivFranRutt(aktuellRutt,valtProjekt));
 else prRailRita({zeusAntal:null,projekt:[],fel:true},prRailAktiv);
}
vantarEfterLas=function(d){prRailFranVantarHook(d);};
// Håll aktiv rad i rälen synkad vid varje ruttbyte.
const _prVisaRutt=visaRutt;
visaRutt=async function(hash,fokus=false){
 await _prVisaRutt(hash,fokus);
 prRailSynkaAktiv();
};
