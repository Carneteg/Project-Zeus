// ---------- v3: beslutsunderlag i den ordinarie projektvyn ----------
const AGAR_OKANT='Okänt i sparat underlag';
const AGAR_ROLLNAMN={projektledare:'Projektledare',pm:'Produktledning',em:'Teknisk ledning',
 utvecklare:'Utveckling',qa:'QA',granskare:'Granskning',drift:'Drift',ekonomi:'Ekonomi'};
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
 const [roller,projektledare,tidigare,agarbeslut]=await Promise.all([logg,ledare,historik,klassade]);
 return {roller,projektledare,tidigare,agarbeslut,hamtat:new Date().toISOString()};
}

function agarRollstatus(extra,pid){
 const logg=extra?.roller?.data;
 if(extra?.roller?.fel||logg?.lage!=='ok')return {ok:false,fullt:false,perRoll:new Map()};
 return {ok:true,fullt:logg.fullt,perRoll:rkSenaste(logg.rader.filter(r=>r?.projekt_id===pid))};
}
function agarRollRad(l,pid,roll){
 const cell=l.perRoll.get(pid+'|'+roll);
 return cell?.senastFel?null:cell?.rad||null;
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
function agarRollista(roller,pid){
 if(!roller.ok)return '<p class="dampad">Rollernas arbete kunde inte läsas.</p>';
 const lista=Object.keys(AGAR_ROLLNAMN).filter(r=>r!=='projektledare'&&roller.perRoll.has(pid+'|'+r));
 const detaljer=r=>{
  const rad=agarRollRad(roller,pid,r);
  const lage=rad?RK_STATUS[rad.status][0]:AGAR_OKANT;
  return '<li><a href="'+esc(agarHref(pid,'team',r))+'">'+esc(AGAR_ROLLNAMN[r])+'</a> · '+esc(lage)
    +(rad?.status==='pagar'?' · '+esc(rad.vad):'')+'</li>';
 };
 return (lista.length?'<ul class="agar-lista">'+lista.map(detaljer).join('')+'</ul>':'<p class="dampad">Ingen rollhändelse i det lästa underlaget.</p>')
  +(roller.fullt?'<p class="dampad">Äldre rollhändelser kan saknas.</p>':'');
}
function agarProjektHtml(pid,{extra,lr,hand,verifierat,projektAt}){
 const roller=agarRollstatus(extra,pid),ledare=agarLedarModell(extra.projektledare);
 const klassade=extra.agarbeslut?.data;
 const beslut=klassade?.rader.filter(r=>r.project_id===pid)||[];
 const antal=apBeslutsantal(klassade,pid);
 const tidigare=extra.tidigare?.data||[];
 const rolltider=[...roller.perRoll.values()].filter(x=>!x.senastFel&&x.rad).map(x=>x.rad);
 const senast=agarSenasteTider(agarTid(lr?.sedan),extra,[...hand,...rolltider,
  {tid:projektAt},{tid:verifierat?.rad?.klar_at},...beslut.map(r=>({tid:r.skapad_at}))]);
 return '<section class="agar-oversikt" data-agarprojekt><h2>Projektets läge för dig</h2>'+agarFarskhetHtml(extra,senast)
  +'<div class="agar-rutnat"><section class="kort"><h3>Fas och nästa resultat</h3><dl class="agar-uppgifter">'
  +agarFalt('Fas',lageKant(lr)?lageStationText(lr):null)+agarFalt('Läge',lageKant(lr)?lageLageText(lr):null)
  +agarFalt('Nästa åtgärd',lageKant(lr)?lr.nasta_steg:null)+agarFalt('Nästa förväntade resultat',ledare.forslag?.kontroll==='godkand'?ledare.forslag.mal:null)
  +agarFalt('Verifierat orderkvitto',prVerifieratText(verifierat))+'</dl></section>'
  +'<section class="kort"><h3>Teamet</h3><dl class="agar-uppgifter">'
  +agarFalt('Projektledarens senaste förslag',ledare.slutsats)
  +agarFalt('Projektledarens arbetsläge',ledare.arbeteLage)+'</dl>'
  +'<p><a href="'+esc(agarHref(pid,'team','projektledare'))+'">Projektledarens bedömning</a></p>'+agarRollista(roller,pid)+'</section>'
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
  const delar=[r.kalla,r.id,r.text,r.rubrik].map(agarText).filter(Boolean);
  return delar.length?[delar.join(' · ')]:[];
 });
 return delar.length?delar.join('\n'):null;
}
function agarTeamHtml(pid,roll,extra){
 const roller=agarRollstatus(extra,pid),rad=agarRollRad(roller,pid,roll);
 const ledare=roll==='projektledare'?agarLedarModell(extra.projektledare):null;
 const senast=agarSenasteTider(rad?.tid,extra);
 const slutsats=ledare?ledare.slutsats:rad?.vad;
 const motivering=ledare?ledare.forslag?.motivering:rad?.varfor;
 const belagg=ledare?agarBelaggText(ledare.forslag?.belagg):rad?.belagg;
 const nasta=ledare?ledare.forslag?.mal:rad?.nasta_steg;
 return '<section class="kort agar-detalj" data-agarteam="'+esc(roll)+'"><a href="'+esc(agarHref(pid))+'">Till projektöversikten</a>'
  +'<h2>'+esc(AGAR_ROLLNAMN[roll])+'</h2>'+agarFarskhetHtml(extra,senast)
  +'<dl class="agar-uppgifter">'+agarFalt('Slutsats',slutsats)+agarFalt('Motivering',motivering)
  +agarFalt('Alternativ',null)+agarFalt('Underlag',belagg)
  +agarFalt('Risk',null)+agarFalt('Nästa resultat eller steg',nasta)
  +agarFalt('Läge',ledare?.arbeteLage||(rad?RK_STATUS[rad.status][0]:null))
  +(ledare?agarFalt('Mandatkontroll av förslaget',ledare.forslagLage):'')+'</dl></section>';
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
 const historik=[{tid:r.skapad_at,rubrik:'Frågan skapades',aktor:r.fragat_av}];
 if(agarTid(r.besvarad_at)&&!logg.some(h=>h.typ==='beslut'))historik.push({tid:r.besvarad_at,rubrik:'Ägarens svar sparades',aktor:r.svar_av});
 if(agarTid(r.verkstalld_at)&&!logg.some(h=>h.typ==='verkstallt'))historik.push({tid:r.verkstalld_at,rubrik:'Verkställande registrerades'});
 if(agarTid(r.omklassificerad_at))historik.push({tid:r.omklassificerad_at,rubrik:'Beslutet omklassificerades',detalj:r.omklassificerad_skal});
 historik.push(...logg);
 historik.sort((a,b)=>(Date.parse(a.tid)||0)-(Date.parse(b.tid)||0));
 const ansvarig=(extra.agarkrav===true?'Ägaren':null)||r.svar_av;
 const svar=r.svar==='ja'?'Ja':r.svar==='nej'?'Nej':null;
 const punkter=historik.map(h=>'<li>'+agarTidHtml(h.tid)+' · '+esc(h.rubrik)
  +(agarText(h.aktor)?' · '+esc(h.aktor):'')+(agarText(h.detalj)?'<p>'+esc(h.detalj)+'</p>':'')+'</li>').join('');
 return ram+'<h2>'+esc(r.rubrik)+'</h2>'+agarFarskhetHtml(extra,agarSenasteTider(null,extra,historik))
  +'<dl class="agar-uppgifter">'+agarFalt('Beslutsläge',AGAR_BESLUT_STATUS[r.status])
  +agarFalt('Motivering',r.forklaring)+agarFalt('Rekommendation',r.rekommendation)
  +agarFalt('Alternativ',agarAlternativText(r.alternativ))+agarFalt('Vid ja',r.vid_ja)+agarFalt('Vid nej',r.vid_nej)
  +agarFalt('Oenighet',null)
  +agarFalt('Risk',r.risk)+agarFalt('Faktiskt beslut',svar)+agarFalt('Ansvarig för beslutet',ansvarig)
  +agarFalt('Ställd av',r.fragat_av)+agarFalt('Utfall',r.resultat)
  +agarFalt('Ändringsorsak',r.omklassificerad_skal)+agarFalt('Beslutskommentar',r.kommentar)+'</dl>'
  +(agarText(r.detaljer)?'<details><summary>Hela sparade beslutsunderlaget</summary><p class="agar-sparad-text">'+esc(r.detaljer)+'</p></details>':'')
  +'<h3>Beslutshistorik</h3><ol class="agar-lista">'+punkter+'</ol>'
  +(extra.beslutshand?.fel?'<p class="dampad">Händelseloggen kunde inte läsas. Historiken visar beslutspostens sparade tider.</p>':'')
  +(extra.agarkrav===true?'<p><a href="#beslut">Svara i den ordinarie beslutskön</a></p>':'')+'</section>';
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
 return !!inloggadId&&!$('app')?.hidden&&['alla-projekt','portfolj','projektsida'].includes(aktuellRutt?.id);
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
