// ---------- v3: beslutsunderlag i den ordinarie projektvyn ----------
const AGAR_OKANT='Okänt i sparat underlag';
const AGAR_TEAM={
 engineering:{namn:'Engineering',roll:'em'},
 development:{namn:'Development',roll:'utvecklare'},
 'customer-intelligence':{namn:'Customer Intelligence',roll:null},
 sales:{namn:'Sales',roll:null},
 marketing:{namn:'Marketing',roll:null},
 'customer-care':{namn:'Customer Care',roll:null},
 finance:{namn:'Finance',roll:'ekonomi'},
 'risk-compliance':{namn:'Risk & Compliance',roll:null},
};
// Historiska prov hämtas efter ägarkontroll. Publika klientfiler innehåller bara presentationslogiken.
async function agarLasKundprov(pid){
 const {data,error}=await sb.auth.getSession();
 const token=data?.session?.access_token;
 if(error||!token)throw new Error('Ägarsession saknas');
 const svar=await fetch('/api/kundprov?projekt='+encodeURIComponent(pid),{
  headers:{Authorization:'Bearer '+token},credentials:'omit',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(5500)
 });
 if(!svar.ok)throw new Error('Kundprovet kunde inte läsas');
 const rad=await svar.json();
 if(rad?.projekt_id!==pid)throw new Error('Fel projektsvar');
 if(rad.prov===null)return null;
 const p=rad.prov;
 const repoLank=url=>typeof url==='string'&&url.startsWith('https://github.com/Carneteg/Project-Zeus/');
 if(!p||!agarTid(p.provtid)||![p.krav,p.sammanfattning,p.omfattning].every(agarText)
    ||![p.rapport,p.provfall].every(repoLank))throw new Error('Ofullständigt kundprov');
 if(p.fynd&&(!agarTid(p.fynd.tid)||![p.fynd.rubrik,p.fynd.observation,p.fynd.atgard].every(agarText)
    ||!repoLank(p.fynd.kalla)))throw new Error('Ofullständigt fynd');
 return p;
}
function agarKundprovHtml(pid,prov){
 const fynd=prov.fynd;
 const senare=fynd?'<section data-kundfynd><h3>'+esc(fynd.rubrik)+'</h3><p>'+esc(fynd.observation)+'</p>'
  +'<p>'+esc(fynd.atgard)+'</p><p>Prov avslutat '+agarTidHtml(fynd.tid)+' · <a href="'+esc(fynd.kalla)+'">Läs före- och efterprovet</a></p></section>':'';
 return senare+'<section data-kundprov><h3>Arkiverat syntetiskt kundprov</h3><p>'+esc(prov.sammanfattning)+'</p>'
  +'<p>'+esc(prov.omfattning)+'</p><dl class="agar-uppgifter"><div><dt>Omprov avslutat</dt><dd>'
  +agarTidHtml(prov.provtid)+'</dd></div><div><dt>Berörda krav i provet</dt><dd><a href="'+esc(prov.provfall)+'">'
  +esc(prov.krav)+'</a></dd></div>'+agarFalt('Kopplad rollhändelse','Koppling saknas i provunderlaget.')
  +agarFalt('Effekt för verkliga kunder',null)+'</dl><p><a href="'+esc(prov.rapport)+'">Öppna rapporten med observationer och bilder</a></p>'
  +'<p><a href="#projekt/'+esc(pid)+'/styrning">Öppna projektets styrning och mandat</a></p></section>';
}
const AGAR_INTERNA_ROLLER={projektledare:'Projektledare',pm:'Produktledning',em:'Teknisk ledning',
 utvecklare:'Utveckling',qa:'QA',granskare:'Granskning',drift:'Drift',ekonomi:'Ekonomi',supportagent:'Supportagent',supportchef:'Supportchef'};
const AGAR_ROLLNAMN={...AGAR_INTERNA_ROLLER,...Object.fromEntries(Object.entries(AGAR_TEAM).map(([id,t])=>[id,t.namn]))};
const AGAR_TEAM_ROLLER=new Set(Object.values(AGAR_TEAM).map(t=>t.roll).filter(Boolean));
const AGAR_BESLUT_KONTRAKT=@contract("views/zeus_agarbeslut.row.schema.json");
const AGAR_BESLUT_STATUS={vantar:'Väntar',ja:'Ja har registrerats',nej:'Nej har registrerats',
 verkstalld:'Verkställt',misslyckad:'Verkställandet misslyckades',inaktuell:'Inaktuellt',omklassificerad:'Omklassificerat'};
const AGAR_LEDARE_LAGE={redo:'Redo',inaktiv:'Inaktiv',vantar_beslut:'Väntar på förslag',vantar_order:'Följer en byggorder',
 vantar_arende:'Följer ett ärende',vantar_tid:'Väntar på uppföljning',vantar_agare:'Väntar på ägarens beslut',
 vantar_krav:'Väntar på kravunderlag',vantar_slutbevis:'Väntar på slutverifiering',klar:'Slutgrinden passerad'};
const AGAR_LEDARE_ATGARD={bestall_byggorder:'Beställ en byggorder',kalla_in_specialist:'Kalla in specialist',
 fraga_agaren:'Fråga ägaren',avvakta:'Avvakta',lagg_om_byggorder:'Ta upp byggordern igen',
 stang_inaktuell_pr:'Stäng en inaktuell PR',lagg_om_plan:'Planera om',starta_om_korning:'Starta om en körning',
 publicera:'Publicera',aterstall:'Återställ'};
const AGAR_TIDSGRANS_MS=18000;
const agarText=v=>typeof v==='string'&&v.trim()?v.trim():null;
const agarTid=v=>typeof v==='string'&&Number.isFinite(Date.parse(v))?v:null;
const agarHref=(pid,del='',id='')=>'#projektsida/'+pid+(del?'/'+del+'/'+id:'');
const agarFalt=(etikett,v)=>'<div><dt>'+esc(etikett)+'</dt><dd'+(agarText(v)?'':' class="dampad"')+'>'+esc(agarText(v)||AGAR_OKANT)+'</dd></div>';
const agarTidHtml=v=>agarTid(v)?'<time datetime="'+esc(v)+'">'+esc(tid(v))+'</time>':esc(AGAR_OKANT);
const agarAktuellRad=(r,pid)=>r?.project_id===pid&&UUID_RE.test(r.id||'')&&schemaCheck(AGAR_BESLUT_KONTRAKT,r);

// Källor är oberoende. Läsfel i t.ex. rollloggen gör inte ett verifierat kvitto eller ett faktiskt svar okänt.
async function agarLasKalla(kor){
 let timer;
 const grans=new Promise((_,fel)=>{timer=setTimeout(()=>fel(new Error('Tidsgräns för läsning')),AGAR_TIDSGRANS_MS);});
 try{return {data:await Promise.race([Promise.resolve().then(kor),grans]),fel:false};}
 catch{return {data:null,fel:true};}
 finally{clearTimeout(timer);}
}
async function agarLasRader(kor,giltig){
 const {data,error}=await kor;
 if(error||!Array.isArray(data)||!data.every(giltig))throw new Error('Underlaget kunde inte läsas');
 return data;
}
function agarLasLedare(pid){
 const beslut=agarLasKalla(()=>agarLasRader(sb.from('zeus_projektledare_beslut')
  .select('id,project_id,atgard,mal,motivering,belagg,uppfoljning_at,kontroll,orsaker,lage,verkstalld,created_at')
  .eq('project_id',pid).is('fall',null).order('created_at',{ascending:false}).order('id',{ascending:false}).limit(1),
  r=>r?.project_id===pid&&Number.isInteger(r.id)&&agarTid(r.created_at)&&
   r.lage==='skugga'&&r.verkstalld===false&&['godkand','nekad'].includes(r.kontroll)));
 const arbete=agarLasKalla(()=>agarLasRader(sb.from('zeus_projektledare_arbete_390')
  .select('project_id,lage,orsak,agarbeslut_id,uppfoljning_at,updated_at')
  .eq('project_id',pid).limit(1),
  r=>r?.project_id===pid&&Object.hasOwn(AGAR_LEDARE_LAGE,r.lage)&&agarTid(r.updated_at)));
 return Promise.all([beslut,arbete]).then(([forslag,verkstallighet])=>({forslag,verkstallighet}));
}
function agarLasBeslut(pid,id){
 const rad=agarLasKalla(()=>agarLasRader(sb.from('zeus_agarbeslut').select('*').eq('project_id',pid)
  .eq('id',id).limit(1),r=>agarAktuellRad(r,pid)&&r.id===id));
 const logg=agarLasKalla(()=>agarLasRader(sb.from('zeus_handelselogg').select('*').eq('project_id',pid)
  .eq('kalla_id',id).in('typ',['beslut','verkstallt']).order('tid',{ascending:true}).limit(20),
  r=>r?.project_id===pid&&r.kalla_id===id&&['beslut','verkstallt'].includes(r.typ)&&schemaCheck(V3_SCHEMAS.handelse,r)));
 return Promise.all([rad,logg]).then(async([beslut,beslutshand])=>{
  const r=beslut.data?.[0];
  const cockpit=r?.status==='vantar'&&String(r.bunt||'').startsWith('cockpit272:')
   ?await agarLasKalla(()=>apLasCockpit([r])):null;
  return {beslut,beslutshand,agarkrav:r?apAgarklass(r,cockpit?.data||new Map()):null};
 });
}
async function agarLasProjektExtra(pid,detalj){
 if(detalj?.typ==='beslut'){
  const d=await agarLasBeslut(pid,detalj.id);
  return {...d,hamtat:new Date().toISOString()};
 }
 const logg=detalj?.id==='projektledare'?null:agarLasKalla(()=>rkLasLogg([pid]));
 const ledare=detalj?.typ==='team'&&detalj.id!=='projektledare'?null:agarLasLedare(pid);
 const historik=detalj?null:agarLasKalla(()=>agarLasRader(sb.from('zeus_agarbeslut')
  .select('*').eq('project_id',pid).in('beslutsklass',['affar','agaratgard']).neq('status','vantar')
  .order('skapad_at',{ascending:false}).order('id',{ascending:false}).limit(8),r=>agarAktuellRad(r,pid)));
 const klassade=detalj?null:agarLasKalla(()=>apLasBeslut(pid));
 const kundlasning=!detalj||detalj.id==='customer-intelligence'?agarLasKalla(()=>agarLasKundprov(pid)):null;
 const [roller,projektledare,tidigare,agarbeslut,kundprov]=await Promise.all([logg,ledare,historik,klassade,kundlasning]);
 const beslutId=projektledare?.verkstallighet?.data?.[0]?.agarbeslut_id;
 const kopplatBeslut=detalj?.id==='projektledare'&&UUID_RE.test(beslutId||'')?await agarLasKalla(()=>agarLasRader(
  sb.from('zeus_agarbeslut').select('id,project_id,rubrik,risk,alternativ').eq('project_id',pid).eq('id',beslutId).limit(1),
  r=>r?.project_id===pid&&r.id===beslutId&&!!agarText(r.rubrik))):null;
 return {roller,projektledare,tidigare,agarbeslut,kundprov,kopplatBeslut,hamtat:new Date().toISOString()};
}

function agarRollstatus(extra,pid){
 const logg=extra?.roller?.data;
 if(extra?.roller?.fel||logg?.lage!=='ok')return {ok:false,fullt:false,perRoll:new Map()};
 return {ok:true,fullt:logg.fullt,perRoll:rkSenaste(logg.rader.filter(r=>r?.projekt_id===pid))};
}
function agarRollRad(l,pid,roll){
 const kallroll=Object.hasOwn(AGAR_TEAM,roll)?AGAR_TEAM[roll].roll:roll;
 if(!kallroll)return null;
 const cell=l.perRoll.get(pid+'|'+kallroll);
 return cell?.senastFel?null:cell?.rad||null;
}
// Visa avgränsade sammanfattningar från byggorder, granskning och rökprov. Rollen kan också
// skriva fria loggtexter; den vägen används här endast för sparad status och händelsetid.
function agarRollText(rad,falt){
 return rad&&['byggorder','granskning','rokprov'].includes(rad.kalla)?agarText(rad[falt]):null;
}
function agarLedarModell(d){
 const forslag=d?.forslag?.data?.[0],arbete=d?.verkstallighet?.data?.[0];
 return {
  forslag,arbete,
  slutsats:forslag?(AGAR_LEDARE_ATGARD[forslag.atgard]||agarText(forslag.atgard)):null,
  forslagLage:forslag?(forslag.kontroll==='godkand'?'Mandatkontrollen godkände förslaget i skuggläge':'Mandatkontrollen nekade förslaget i skuggläge'):null,
  arbeteLage:arbete?AGAR_LEDARE_LAGE[arbete.lage]:null,
 };
}
function agarSenasteTider(kalla,extra,hand=[]){
 const ledare=agarLedarModell(extra?.projektledare);
 const tider=[kalla,ledare.forslag?.created_at,ledare.arbete?.updated_at,
  ...hand.map(r=>r.tid)].filter(agarTid);
 return tider.sort((a,b)=>Date.parse(b)-Date.parse(a))[0]||null;
}
function agarFarskhetHtml(extra,senast){
 return '<p class="agar-farskhet"><span>Senast hämtat '+agarTidHtml(extra?.hamtat)
  +'</span><span>Senaste källhändelse '+agarTidHtml(senast)+'</span></p>';
}
function agarBeslutslista(rader,pid){
 return '<ul class="agar-lista">'+rader.map(r=>{
  const href=!r.kalla||r.kalla==='agarbeslut'?agarHref(pid,'beslut',r.id):vantarKoAtgard(r,null).lankar[0]?.url||'#vantar';
  return '<li><a href="'+esc(href)+'">'+esc(r.rubrik)+'</a>'
   +(agarTid(r.skapad_at)?' · '+agarTidHtml(r.skapad_at):'')+'</li>';
 }).join('')+'</ul>';
}
function agarRollista(roller,pid,prov=null){
 let iArbete=0,saknade=0;
 const team=Object.entries(AGAR_TEAM).map(([roll,t])=>{
  const rad=agarRollRad(roller,pid,roll);
  if(rad?.status==='pagar')iArbete++;
  if(!rad)saknade++;
  const lage=rad?'Senast rapporterat: '+RK_STATUS[rad.status][0]:'Rollstatus saknas';
  return '<li><a href="'+esc(agarHref(pid,'team',roll))+'">'+esc(t.namn)+'</a> · '+esc(lage)
    +(agarTid(rad?.tid)?' · '+agarTidHtml(rad.tid):'')
    +(roll==='customer-intelligence'&&prov?(prov.fynd?' · Fynd i kundprov':' · Arkiverat kundprov'):'')+'</li>';
 });
 const antal=roller.ok?(saknade?'Minst ':'')+iArbete+' av '+team.length+' team med senast rapporterat pågående arbete.':
  'Antalet team i arbete är okänt.';
 const andra=Object.keys(AGAR_INTERNA_ROLLER).filter(r=>r!=='projektledare'&&!AGAR_TEAM_ROLLER.has(r)&&roller.perRoll.has(pid+'|'+r));
 const interna=andra.map(r=>{
  const rad=agarRollRad(roller,pid,r);
  return '<li><a href="'+esc(agarHref(pid,'team',r))+'">'+esc(AGAR_ROLLNAMN[r])+'</a> · '
   +esc(rad?RK_STATUS[rad.status][0]:AGAR_OKANT)+'</li>';
 });
 return '<p>'+esc(antal)+(roller.ok&&saknade?' Rollstatus saknas för '+saknade+' team.':'')+'</p>'
  +'<ul class="agar-lista" data-agarteams>'+team.join('')+'</ul>'
  +(interna.length?'<h4>Övriga interna roller</h4><ul class="agar-lista">'+interna.join('')+'</ul>':'')
  +(roller.fullt?'<p class="dampad">Äldre rollhändelser kan saknas.</p>':'');
}
function agarProjektHtml(pid,{extra,lr,hand,verifierat,fas,projektAt}){
 const roller=agarRollstatus(extra,pid),ledare=agarLedarModell(extra.projektledare);
 const klassade=extra.agarbeslut?.data;
 const beslut=klassade?.rader.filter(r=>r.project_id===pid)||[];
 const antal=apBeslutsantal(klassade,pid);
 const tidigare=extra.tidigare?.data||[];
 const rolltider=[...roller.perRoll.values()].filter(x=>!x.senastFel&&x.rad).map(x=>x.rad);
 const senast=agarSenasteTider(agarTid(lr?.sedan),extra,[...hand,...rolltider,
  {tid:projektAt},{tid:verifierat?.rad?.klar_at},...beslut.map(r=>({tid:r.skapad_at}))]);
 return '<section class="agar-oversikt" data-agarprojekt><h2>Projektets läge för dig</h2>'+agarFarskhetHtml(extra,senast)
  +'<section class="kort"><h3>Olästa notiser</h3>'+agarProjektNotiserYta(pid)+'</section>'
  +'<section class="kort agar-detalj" data-agarprojektledare><h3>Projektledarens slutsats</h3><dl class="agar-uppgifter">'
  +agarFalt('Senaste sparade förslag',ledare.slutsats)+agarFalt('Utfallet av mandatkontrollen',ledare.forslagLage)
  +agarFalt('Rapporterat arbetsläge',ledare.arbeteLage)
  +agarFalt('Nästa förväntade resultat',ledare.forslag?.kontroll==='godkand'?ledare.forslag.mal:null)
  +'</dl><p><a href="'+esc(agarHref(pid,'team','projektledare'))+'">Öppna projektledarens underlag</a></p></section>'
  +'<div class="agar-rutnat"><section class="kort"><h3>Fas och leverans</h3><dl class="agar-uppgifter">'
  +agarFalt('Fas',fas)+agarFalt('Kedjestation',lageKant(lr)?lageStationText(lr):null)
  +agarFalt('Läge',lageKant(lr)?lageLageText(lr):null)
  +agarFalt('Nästa åtgärd',lageKant(lr)?lr.nasta_steg:null)
  +agarFalt('Verifierat orderkvitto',prVerifieratText(verifierat))+'</dl></section>'
  +'<section class="kort"><h3>Teamen</h3>'+agarRollista(roller,pid,extra.kundprov?.data)+'</section>'
  +'<section class="kort"><h3>Beslut för dig</h3>'
  +(beslut.length?agarBeslutslista(beslut,pid):antal===null?'':'<p>Inga ägarbeslut i den lästa kön.</p>')
  +(antal===null?'<p class="dampad">Hela beslutsläget är okänt. Kön eller dess klassning kunde inte läsas fullständigt.</p>':'')
  +'<p><a href="#vantar">Öppna Väntar på dig</a></p>'
  +(tidigare.length?'<h4>Tidigare ägarbeslut</h4>'+agarBeslutslista(tidigare,pid):extra.tidigare?.fel?'<p class="dampad">Beslutshistoriken kunde inte läsas.</p>':'')
  +'</section></div></section>';
}

function agarBelaggText(belagg){
 if(!Array.isArray(belagg))return null;
 const delar=belagg.flatMap(r=>{
  if(agarText(r))return [agarText(r)];
  if(!r||typeof r!=='object')return [];
  const referens=Number.isFinite(r.ref)?String(r.ref):agarText(r.ref);
  const delar=[r.kalla,referens,r.id,r.text,r.rubrik].map(agarText).filter(Boolean);
  return delar.length?[delar.join(' · ')]:[];
 });
 return delar.length?delar.join('\n'):null;
}
function agarTeamHtml(pid,roll,extra){
 const prov=roll==='customer-intelligence'?extra.kundprov?.data:null;
 const roller=agarRollstatus(extra,pid),rad=agarRollRad(roller,pid,roll);
 const ledare=roll==='projektledare'?agarLedarModell(extra.projektledare):null;
 const senast=agarSenasteTider(rad?.tid,extra,prov?[{tid:prov.provtid},{tid:prov.fynd?.tid}]:[]);
 const slutsats=ledare?ledare.slutsats:agarRollText(rad,'vad');
 const motivering=ledare?ledare.forslag?.motivering:agarRollText(rad,'varfor');
 const belagg=ledare?agarBelaggText(ledare.forslag?.belagg):agarRollText(rad,'belagg');
 const nasta=ledare?ledare.forslag?.mal:agarRollText(rad,'nasta_steg');
 const beslutsrad=extra.kopplatBeslut?.data?.[0];
 const kopplat=beslutsrad?.project_id===pid&&UUID_RE.test(beslutsrad.id||'')?beslutsrad:null;
 return '<section class="kort agar-detalj" data-agarteam="'+esc(roll)+'"><a href="'+esc(agarHref(pid))+'">Till projektöversikten</a>'
  +'<h2>'+esc(AGAR_ROLLNAMN[roll])+'</h2>'+agarFarskhetHtml(extra,senast)
  +(roll==='customer-intelligence'&&extra.kundprov?.fel?'<p class="dampad">Kundprovets underlag kunde inte läsas.</p>':'')
  +(prov?agarKundprovHtml(pid,prov)+'<h3>Teamets aktuella bedömning</h3>':'')
  +(!rad&&!ledare?'<p class="dampad">Aktuell rollstatus saknas. Oklart om teamet arbetar.</p>':'')
  +'<dl class="agar-uppgifter">'+agarFalt('Slutsats',slutsats)+agarFalt('Motivering',motivering)
  +agarFalt('Alternativ',null)+agarFalt('Underlag',belagg)
  +agarFalt('Risk',null)+agarFalt('Nästa resultat eller steg',nasta)
  +(kopplat?agarFalt('Alternativ i kopplat beslutsunderlag',agarAlternativText(kopplat.alternativ))
    +agarFalt('Risk i kopplat beslutsunderlag',kopplat.risk):'')
  +agarFalt('Läge',ledare?.arbeteLage||(rad?RK_STATUS[rad.status][0]:null))
  +(ledare?agarFalt('Mandatkontroll av förslaget',ledare.forslagLage):'')+'</dl>'
  +(kopplat?'<p><a href="'+esc(agarHref(pid,'beslut',kopplat.id))+'">'+esc(kopplat.rubrik)+'</a></p>':
   '<p class="dampad">Kopplat beslut: '+esc(extra.kopplatBeslut?.fel?'kunde inte läsas':AGAR_OKANT)+'</p>')
  +'</section>';
}
function agarAlternativText(rader){
 if(!Array.isArray(rader))return null;
 const texter=rader.flatMap(r=>{
  if(agarText(r))return [agarText(r)];
  if(!r||typeof r!=='object')return [];
  const delar=[r.alternativ,r.namn,r.titel,r.beskrivning,r.motivering,r.konsekvens].map(agarText).filter(Boolean);
  return delar.length?[delar.join(' · ')]:[];
 });
 return texter.length?texter.join('\n'):null;
}
function agarBeslutHtml(pid,id,extra){
 const r=extra.beslut?.data?.[0];
 const ram='<section class="kort agar-detalj" data-agarbeslut="'+esc(id)+'"><a href="'+esc(agarHref(pid))+'">Till projektöversikten</a>';
 if(!r)return ram+'<h2>Beslut</h2><p class="dampad">'+(extra.beslut?.fel?'Beslutet kunde inte läsas.':'Beslutet finns inte i det här projektets lästa underlag.')+'</p>'+agarFarskhetHtml(extra,null)+'</section>';
 const logg=extra.beslutshand?.data||[];
 const svar=r.svar==='ja'?'Ja':r.svar==='nej'?'Nej':null;
 const sparadSvarare=agarText(r.svar_av);
 const svarare=svar&&!['historik före 253','agaren'].includes(sparadSvarare)?sparadSvarare:null;
 const agarkrav=extra.agarkrav===true;
 const historik=[{tid:r.skapad_at,rubrik:'Frågan skapades',aktor:r.fragat_av}];
 // Svar och svarare kommer från beslutsposten. Händelsevyn använder dagens status och en generell ägarroll.
 if(agarTid(r.besvarad_at))historik.push({tid:r.besvarad_at,rubrik:svar?'Svar sparades':'Svarsdatum registrerades',aktor:svarare,detalj:svar});
 if(agarTid(r.verkstalld_at)&&!logg.some(h=>h.typ==='verkstallt'))historik.push({tid:r.verkstalld_at,rubrik:'Verkställande registrerades'});
 if(agarTid(r.omklassificerad_at))historik.push({tid:r.omklassificerad_at,rubrik:'Beslutet omklassificerades',detalj:r.omklassificerad_skal});
 // Händelsevyn använder frågeställaren som aktör på verkställighetsraden. Verkställaren saknar egen källa.
 historik.push(...logg.filter(h=>h.typ==='verkstallt').map(h=>({...h,aktor:null})));
 historik.sort((a,b)=>(Date.parse(a.tid)||0)-(Date.parse(b.tid)||0));
 const punkter=historik.map(h=>'<li>'+agarTidHtml(h.tid)+' · '+esc(h.rubrik)
  +(agarText(h.aktor)?' · '+esc(h.aktor):'')+(agarText(h.detalj)?'<p>'+esc(h.detalj)+'</p>':'')+'</li>').join('');
 return ram+'<h2>'+esc(r.rubrik)+'</h2>'+agarFarskhetHtml(extra,agarSenasteTider(null,extra,historik))
  +'<dl class="agar-uppgifter">'+agarFalt('Beslutsläge',AGAR_BESLUT_STATUS[r.status])
  +agarFalt('Motivering',r.forklaring)+agarFalt('Rekommendation',r.rekommendation)
  +agarFalt('Alternativ',agarAlternativText(r.alternativ))+agarFalt('Vid ja',r.vid_ja)+agarFalt('Vid nej',vidNejText(r.vid_nej))
  +agarFalt('Oenighet',null)
  +agarFalt('Risk',r.risk)+agarFalt('Faktiskt beslut',svar)
  +agarFalt(agarkrav?'Vem behöver svara':'Sparad svarare',agarkrav?'Ägaren':svarare)
  +agarFalt('Ställd av',r.fragat_av)+agarFalt('Verkställare',null)+agarFalt('Utfall',r.resultat)
  +agarFalt('Ändringsorsak',r.omklassificerad_skal)+agarFalt('Beslutskommentar',r.kommentar)+'</dl>'
  +(agarText(r.detaljer)?'<details><summary>Hela sparade beslutsunderlaget</summary><p class="agar-sparad-text">'+esc(r.detaljer)+'</p></details>':'')
  +'<h3>Beslutshistorik</h3><ol class="agar-lista">'+punkter+'</ol>'
  +(extra.beslutshand?.fel?'<p class="dampad">Händelseloggen kunde inte läsas. Historiken visar beslutspostens sparade tider.</p>':'')
  +(agarkrav?'<p><a href="#beslut">Svara i den ordinarie beslutskön</a></p>':'')+'</section>';
}

// Realtime är en signal att läsa om. Kanalens innehåll används aldrig som besluts- eller projektdata.
let agarKanal=null,agarAgare=null,agarRtTimer=null,agarRtSmutsig=false,agarRtVantar=null;
function agarRealtimeStoppa(){
 const kanal=agarKanal;
 agarKanal=null;agarAgare=null;agarRtSmutsig=false;agarRtVantar=null;
 if(agarRtTimer!==null){clearTimeout(agarRtTimer);agarRtTimer=null;}
 if(kanal){try{Promise.resolve(sb.removeChannel(kanal)).catch(()=>{});}catch{/* Ordinarie läsrytm finns kvar. */}}
}
function agarRealtimeAktiv(){
 return !!inloggadId&&!$('app')?.hidden&&['alla-projekt','portfolj','projekt','projektsida','projekt/underlag'].includes(aktuellRutt?.id);
}
function agarRealtimePlanera(){
 if(!agarKanal||!agarRtSmutsig||!agarRealtimeAktiv()||document.hidden||agarRtTimer!==null)return;
 agarRtTimer=setTimeout(agarRealtimeKor,180);
}
function agarRealtimeEfter(inflight,kanal){
 if(agarRtVantar===inflight)return;
 agarRtVantar=inflight;
 const klart=()=>{
  if(agarKanal!==kanal||agarRtVantar!==inflight)return;
  agarRtVantar=null;agarRealtimePlanera();
 };
 Promise.resolve(inflight).then(klart,klart);
}
function agarRealtimeKor(){
 agarRtTimer=null;
 if(!agarKanal||!agarRtSmutsig||!agarRealtimeAktiv()||document.hidden)return;
 if(omritning?.p){agarRealtimeEfter(omritning.p,agarKanal);return;}
 agarRtSmutsig=false;
 try{
  const p=omritaOmMojligt();
  if(p)agarRealtimeEfter(p,agarKanal);
  else agarRtSmutsig=true; // Redigering pågår. Ordinarie läsrytm hämtar på nytt när den tillåts.
 }catch{/* Ordinarie läsrytm hämtar om efter fel. */}
}
function agarRealtimeSynka(){
 if(!agarRealtimeAktiv()||agarAgare!==null&&agarAgare!==inloggadId)agarRealtimeStoppa();
 if(!agarRealtimeAktiv()||agarKanal||typeof sb.channel!=='function')return;
 try{
  const kanal=sb.channel('zeus-agarvy',{config:{private:true}});
  agarKanal=kanal;agarAgare=inloggadId;
  kanal.on('broadcast',{event:'underlag_andrat'},()=>{
   if(kanal!==agarKanal)return;
   agarRtSmutsig=true;agarRealtimePlanera();
  }).subscribe();
 }catch{agarRealtimeStoppa();}
}
document.addEventListener?.('visibilitychange',agarRealtimePlanera);
