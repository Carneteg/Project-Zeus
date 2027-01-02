// ---- Projektsidans översikt (Tobias 2026-12-19, "likt PandaOS", steg 4; mockup v7:s projektvy) ----
// Överst: var projektet står (tidslinje med stegen, läget, nästa steg och fyra tal), sedan arbete och beslut i
// projektet och det som händer. Allt ur källor som sidan redan får läsa: projektens läge (313), Växelns byggorder och
// agent_tasks (samma kolumner som Zeus live), ägarbesluten och händelseloggen. Det äldre underlaget (team, projektläge,
// kedja) ligger kvar oförändrat under "Mer om projektet". Okänt visas som okänt, aldrig som 0.
// Tobias 2026-12-22: "här borde jag kunna klicka på saker för att kunna gå vidare" och "jag vill inte behöva klicka mig in
// i någon beslutskö … utan direkt fatta beslut där". Därför: beslutskorten står här med samma knappar och spärrar som i
// Beslut (svaraBeslut), ett produktförslag som väntar på svar räknas som ett beslut, och steg och tal går att klicka på.
const PR_OV_ORDER_STATUS=['planerad','byggs','granskas'];
const PR_OV_ORDER_TEXT={planerad:'Planerad',byggs:'Byggs nu',granskas:'Granskas'};
const PR_OV_TASK_STATUS=['pending','queued','claimed','running','waiting_approval'];
const PR_OV_TASK_TEXT={pending:'I kö',queued:'I kö',claimed:'Startar',running:'Pågår',waiting_approval:'Väntar på godkännande'};
const PR_OV_IGANG=new Set(['byggs','granskas','claimed','running']);
const PR_OV_MAX=6;
const PR_OV_AKTOR={zeus:'Zeus',claude:'Claude',codex:'Codex',agaren:'Du',tobias:'Du',stoppvakt:'Zeus vakt',vercel:'Vercel',github:'GitHub'};

// Arbetet i projektet: byggorderns delar och uppdrag som inte är avslutade. Det som är igång läses för sig, så att köade
// rader aldrig tränger undan det som pågår (granskning av #1677). En läsning som når taket gör talet till "minst".
// Läsfel → null (okänt), aldrig tom lista.
async function prOvLasArbete(pid){
 const las=async q=>{try{const {data,error}=await q;return error||!Array.isArray(data)?null:data;}catch{return null;}};
 const order=st=>las(sb.from('zeus_byggorder').select('id,project_id,status,del_nr,titel,uppdaterad_at')
  .eq('project_id',pid).in('status',st).order('uppdaterad_at',{ascending:false}).limit(PR_OV_MAX));
 const uppdrag=st=>las(sb.from('agent_tasks').select('id,goal,status,created_at,board_project_id')
  .eq('board_project_id',pid).in('status',st).order('created_at',{ascending:false}).limit(PR_OV_MAX));
 const [oIgang,oKo,tIgang,tKo]=await Promise.all([
  order(PR_OV_ORDER_STATUS.filter(x=>PR_OV_IGANG.has(x))),order(PR_OV_ORDER_STATUS.filter(x=>!PR_OV_IGANG.has(x))),
  uppdrag(PR_OV_TASK_STATUS.filter(x=>PR_OV_IGANG.has(x))),uppdrag(PR_OV_TASK_STATUS.filter(x=>!PR_OV_IGANG.has(x)))
 ]);
 const delar=[oIgang,oKo,tIgang,tKo];
 if(delar.every(d=>d===null))return null;
 const rader=[];
 for(const o of [...(oIgang||[]),...(oKo||[])]){
  if(!o||o.project_id!==pid||!PR_OV_ORDER_STATUS.includes(o.status))continue;
  rader.push({sak:(Number.isInteger(o.del_nr)?'Del '+o.del_nr+': ':'')+(String(o.titel||'').trim()||'Byggdel utan namn'),
   vem:'Byggorder',status:PR_OV_ORDER_TEXT[o.status],igang:PR_OV_IGANG.has(o.status),tid:o.uppdaterad_at});
 }
 for(const t of [...(tIgang||[]),...(tKo||[])]){
  if(!t||t.board_project_id!==pid||!PR_OV_TASK_STATUS.includes(t.status))continue;
  rader.push({sak:typeof ckArbTitel==='function'?ckArbTitel(t):(String(t.goal||'').trim()||'Uppdrag utan beskrivning'),
   vem:'Uppdrag',status:PR_OV_TASK_TEXT[t.status],igang:PR_OV_IGANG.has(t.status),tid:t.created_at});
 }
 rader.sort((a,b)=>(b.igang-a.igang)||((Date.parse(b.tid)||0)-(Date.parse(a.tid)||0)));
 // ofullstandig: någon källa kunde inte läsas. vidTak: det igång-arbete som lästes kan vara fler än taket.
 return {rader,ofullstandig:delar.some(d=>d===null),igangOkant:oIgang===null||tIgang===null,
  vidTak:[oIgang,tIgang].some(d=>Array.isArray(d)&&d.length>=PR_OV_MAX)};
}

// Produktförslaget som väntar på ägarens svar: projektets senaste version, med status forslag. Den frågan finns inte i
// beslutskön (433), så utan den här läsningen sa sidan "Inga beslut väntar" medan projektet stod still.
// {vantar:null|rad, fel}: ett läsfel är okänt, aldrig "inget väntar".
async function prOvLasForslag(pid){
 try{
  const {data,error}=await sb.from('zeus_produktforslag').select('id,project_id,version,status,skapad_at')
   .eq('project_id',pid).order('version',{ascending:false}).limit(1);
  if(error)return {vantar:null,fel:!(typeof pfoSaknas==='function'&&pfoSaknas(error))};
  if(!Array.isArray(data))return {vantar:null,fel:true};
  const f=data[0];
  // 540: medan panelen läser väntar förslaget inte på ägaren. Kan läget inte läsas räknas förslaget, så att inget göms.
  if(f&&f.status==='forslag'&&typeof pfoPanelLaser==='function'){
   const v=await sb.from('zeus_forslagspanel_vantan_540').select('*').eq('project_id',pid).order('startad_at',{ascending:false}).limit(1);
   if(!v.error&&Array.isArray(v.data)&&v.data[0]?.forslag_id===f.id&&pfoPanelLaser(v.data[0]))return {vantar:null,fel:false};
  }
  return {vantar:f&&f.project_id===pid&&f.status==='forslag'&&Number.isInteger(f.version)?f:null,fel:false};
 }catch{return {vantar:null,fel:true};}
}
// Produkten som redan finns: adress och publiceringstid ur zeus_projektbyggen (också produkter som ägaren byggt utanför
// Zeus, som Kommunradar och Mingle) och besöken de senaste sju dagarna. Tobias 2026-12-22: "Bygget är klart, besökare
// kommer redan in". Läsfel: {fel:true}, och då sägs inget om produkten.
// Zeus egna prov räknas aldrig som besök. Samma märken som 487. Vyn ger bara de fem största källorna: finns fler
// sidvisningar än så och ingen av de synliga är ett riktigt besök är antalet okänt (null).
const PR_OV_PROVKALLOR=new Set(['zeus-leveranskvitto','claude-prov','zeus-helhetsprov','zeus-helhetsprov-v1']);
function prOvRiktigaBesok(rad){
 if(!rad||!Number.isInteger(rad.sidvisningar)||!rad.kallor||typeof rad.kallor!=='object'||Array.isArray(rad.kallor))return null;
 let alla=0,riktiga=0;
 for(const [kalla,n] of Object.entries(rad.kallor)){
  if(!Number.isInteger(n))return null;
  alla+=n;
  if(!PR_OV_PROVKALLOR.has(kalla.trim().toLowerCase()))riktiga+=n;
 }
 return riktiga||(alla>=rad.sidvisningar?0:null);
}
async function prOvLasProdukt(pid){
 try{
  const [b,v]=await Promise.all([
   sb.from('zeus_projektbyggen').select('project_id,url,publicerad_at').eq('project_id',pid).limit(1),
   sb.from('zeus_projekt_besok_7d').select('project_id,sidvisningar,kallor').eq('project_id',pid).limit(1)]);
  const rad=(x,k)=>!x.error&&Array.isArray(x.data)?x.data.find(r=>r&&r.project_id===pid)||k:null;
  const bygge=rad(b,{}),besok=rad(v,{});
  if(!bygge)return {fel:true};
  const url=produktSakerUrl(bygge.url);
  // Bara en adress med publiceringstid är publicerad; en reserverad adress räcker inte.
  return {fel:false,url,publicerad:!!(url&&bygge.publicerad_at),publiceradAt:bygge.publicerad_at||null,
   besok:prOvRiktigaBesok(besok)};
 }catch{return {fel:true};}
}
// Antalet beslut på projektsidan: ägarbesluten och förslaget. Okänt om någon av dem är okänd.
const prOvAntal=(antal,forslag)=>antal===null||antal===undefined||forslag?.fel?null:antal+(forslag?.vantar?1:0);
// Vart varje steg leder.
const PR_OV_STEG_SIDA={ide:'arbetsrum',baslinje:'arbetsrum',plan:'forslag',bygge:'styrning',publicerad:'drift',besok:'drift'};

// Ett stegs läge på tidslinjen. Samma regler som kedjan (prKedjaLage) men "Zeus arbetar" heter det den är:
// steget väntar bara på dig när läget säger det (vantar_dig, eller blockerad med dig som ansvarig).
function prOvStegLage(i,lr,publicerad,besok){
 const l=prKedjaLage(i,lr,publicerad,besok);
 if(l==='vantar'&&lageKant(lr)&&!lageBehoverDig(lr))return lr.lage==='pausad'?'pausad':'arbetar';
 return l;
}
const PR_OV_STEG_TEXT={klar:'Klar',vantar:'Väntar på dig',arbetar:'Zeus arbetar',sparrad:'Spärrad',pausad:'Pausad',senare:'Senare'};

// Saknad eller oläsbar tid är okänd, inte "aldrig".
const prOvSedan=t=>Number.isFinite(Date.parse(t))?ckSedanText(t):'okänd tid';
// mal: id för rutan på samma sida som talet leder till.
function prOvTalHtml(etikett,varde,okand,mal){
 return '<button type="button" class="pr-ov-tal" data-pr-hopp="'+esc(mal)+'"><span class="dampad">'+esc(etikett)+'</span><b'+(okand?' class="dampad"':'')+'>'+esc(varde)+'</b></button>';
}
function prOvVerifieratKort(v){
 if(!v||v.fel)return ['Kunde inte läsas',true];
 if(!v.rad)return ['Inget ännu',false];
 return ['Levererad '+(tid(v.rad.klar_at)||''),false];
}
function prOvHeroHtml(o){
 const {pid,lr,farg,publicerad,besok,antal,arbete,hand,verifierat,forslag,produkt}=o,vantar=forslag?.vantar||null;
 const kant=lageKant(lr);
 const status=vantar?'Väntar på dig':kant?(LAGE_LAGEN[lr.lage]||['Okänt'])[0]:'Läget okänt';
 const nasta=vantar?'Du svarar på produktförslaget':kant&&typeof lr.nasta_steg==='string'&&lr.nasta_steg.trim()?lr.nasta_steg.trim():null;
 const varfor=!vantar&&kant&&lr.lage==='blockerad'&&typeof lr.varfor==='string'?lr.varfor.trim():'';
 let h='<section class="pr-ov-hero" aria-labelledby="prOvRubrik" style="--pr-farg:'+esc(farg)+'">'
  +'<div class="pr-ov-topp"><h2 id="prOvRubrik">Var projektet står</h2>'
  +'<span class="pr-ov-status" data-lage="'+esc(vantar?'vantar_dig':kant?lr.lage:'okand')+'">'+esc(status)+'</span>'
  +'<span class="pr-ov-nasta dampad">Nästa: <b>'+esc(nasta||(kant?'inget planerat steg':'okänt'))+'</b></span></div>'
  +(varfor?'<p class="pr-ov-varfor"><b>Varför det står still:</b> '+esc(varfor)+'</p>':'')
  +'<ol class="pr-ov-tidslinje" aria-label="Projektets steg">';
 PR_KEDJA.forEach((s,i)=>{
  let l=vantar&&s.id==='plan'?'vantar':prOvStegLage(i,lr,publicerad,besok),text=PR_OV_STEG_TEXT[l]||'Senare';
  // Produkten finns redan: bygget är klart, och steget som är aktuellt gäller nästa version.
  // Kunde produkten inte läsas är det okänt om den finns, aldrig "Senare".
  if(publicerad&&i<4){
   if(s.id==='bygge'&&l==='senare'){l='klar';text='Klar';}
   else if(!kant)text='Okänt';
   else if(l!=='klar')text='Nästa version: '+(l==='arbetar'?text:text.toLowerCase());
  }else if(!publicerad&&produkt?.fel&&i>=3&&l==='senare')text='Okänt';
  if(s.id==='besok'&&publicerad)text=produkt?.besok>0?produkt.besok+' på 7 dagar':produkt?.besok===0?'Inga besök mätta':'Okänt';
  const mal=UUID_RE.test(pid||'')?'#projekt/'+pid+'/'+PR_OV_STEG_SIDA[s.id]:'';
  h+='<li data-lage="'+l+'"'+(['vantar','arbetar','sparrad','pausad'].includes(l)?' aria-current="step"':'')+'>'
   +(mal?'<a href="'+esc(mal)+'">':'')+'<span class="pr-ov-stapel" aria-hidden="true"></span><b>'+esc(s.etikett)+'</b><small>'+esc(text)+'</small>'+(mal?'</a>':'')+'</li>';
 });
 h+='</ol><div class="pr-ov-talrad">';
 h+=prOvTalHtml('Beslut som väntar',antal===null||antal===undefined?'okänt':String(antal),antal===null||antal===undefined,'prOvBeslut');
 const ig=arbete?arbete.rader.filter(r=>r.igang).length:null;
 const igOkant=arbete===null||(arbete.igangOkant&&!ig);
 h+=prOvTalHtml('Arbete pågår',igOkant?'okänt':((arbete.igangOkant||arbete.vidTak)?'minst ':'')+ig,igOkant,'prOvArbete');
 const [vt,vo]=!publicerad&&produkt?.fel&&!verifierat?.rad?['okänt',true]:prOvVerifieratKort(verifierat);
 // Utan leveranskvitto men publicerad: säg det som är känt i stället för "Inget ännu".
 const pub=publicerad&&produkt?.publiceradAt&&!vo&&!verifierat?.rad;
 h+=prOvTalHtml(pub?'Publicerad':'Verifierad leverans',pub?tid(produkt.publiceradAt):vt,vo,'prMer');
 const senast=hand?hand[0]:null;
 h+=prOvTalHtml('Senast hänt',hand===null?'okänt':(senast?prOvSedan(senast.tid||senast.skapad_at):'inget i loggen'),!senast,'prOvHander');
 return h+'</div></section>';
}
function prOvArbeteHtml(arbete){
 let h='<section class="pr-ov-kort" aria-labelledby="prOvArbete"><h2 id="prOvArbete" tabindex="-1">Arbete i projektet</h2>';
 if(arbete===null)return h+'<p class="dampad" role="status">Arbetet kunde inte läsas, så det som pågår är okänt.</p></section>';
 if(!arbete.rader.length)h+='<p class="dampad">'+(arbete.ofullstandig?'Inget arbete i den del som gick att läsa.':'Inget arbete pågår just nu.')+'</p>';
 else h+='<ul class="pr-ov-lista">'+arbete.rader.slice(0,PR_OV_MAX).map(r=>
  '<li'+(r.igang?' class="igang"':'')+'><span class="pr-ov-rad"><b>'+esc(r.sak)+'</b><small class="dampad">'+esc(r.status+' · '+r.vem+(r.tid?' · '+prOvSedan(r.tid):''))+'</small></span>'
  +(r.igang?'<span class="pr-ov-aktiv" aria-hidden="true"><i></i></span>':'')+'</li>').join('')+'</ul>';
 if(arbete.ofullstandig)h+='<p class="dampad">En av arbetskällorna kunde inte läsas, så listan kan vara ofullständig.</p>';
 return h+'</section>';
}
function prOvBeslutHtml(mina,antal,forslag,pid,vilande){
 const f=forslag?.vantar||null;
 let h='<section class="pr-ov-kort pr-ov-beslutsruta" aria-labelledby="prOvBeslut"><h2 id="prOvBeslut" tabindex="-1">Beslut i projektet</h2><p class="dampad" role="status" id="beslutStatus"></p>';
 if(f)h+='<div class="pr-ov-forslag"><p><b>Zeus har skrivit ett förslag på hur produkten ska bli.</b> Inget mer planeras i projektet förrän du har svarat.</p>'
  +'<p class="dampad">Version '+esc(String(f.version))+(f.skapad_at?' · väntar sedan '+esc(tid(f.skapad_at)):'')+'</p>'
  +'<p><a class="knapp-lank" href="#projekt/'+esc(pid)+'/forslag">Läs och svara →</a></p></div>';
 if(vilande)h+='<p class="dampad">Ett produktförslag står kvar men väntar inte på dig, eftersom projektet inte är igång. <a href="#projekt/'+esc(pid)+'/forslag">Öppna Produktförslag →</a></p>';
 if(forslag?.fel)h+='<p role="status">Produktförslaget kunde inte läsas, så det kan finnas ett beslut som inte syns här. <a href="#projekt/'+esc(pid)+'/forslag">Öppna Produktförslag →</a></p>';
 if(mina.length)h+='<div class="beslut-lista">'+mina.map(beslutKort).join('')+'</div>';
 if(antal===null)return h+'<p class="dampad">Ägarbesluten kunde inte klassas fullständigt.</p><p><a href="#idag">Öppna Beslut →</a></p></section>';
 return h+(f||mina.length||forslag?.fel?'':'<p class="dampad">Inga beslut väntar.</p>')+'</section>';
}
// Samma händelse flera gånger i rad blir en rad med antal. "Du" och vakten turas om om samma sak, så aktören jämförs inte.
function prOvSlaIhop(hand){
 const ut=[];
 for(const x of hand){
  const rubrik=String(x.rubrik||x.typ||'Händelse'),sist=ut[ut.length-1];
  if(sist&&sist.rubrik===rubrik)sist.antal++;
  else ut.push({x,rubrik,antal:1});
 }
 return ut;
}
function prOvHanderHtml(hand){
 let h='<section class="pr-ov-kort pr-ov-hander" aria-labelledby="prOvHander"><h2 id="prOvHander" tabindex="-1"><span class="pr-ov-live" aria-hidden="true"></span>Händer i projektet</h2>';
 if(hand===null)return h+'<p class="dampad" role="status">Projektets logg kunde inte läsas, så det som händer är okänt.</p></section>';
 const rader=prOvSlaIhop(hand).slice(0,PR_OV_MAX);
 if(!rader.length)return h+'<p class="dampad">Lugnt just nu. Inget i projektets logg.</p></section>';
 return h+'<ul class="pr-ov-lista">'+rader.map(({x,rubrik,antal})=>{
  const vem=Object.hasOwn(PR_OV_AKTOR,String(x.aktor||''))?PR_OV_AKTOR[x.aktor]:(String(x.aktor||'').trim()||'Zeus');
  return '<li><span class="pr-ov-initial" aria-hidden="true">'+esc(vem.slice(0,1).toUpperCase())+'</span>'
   +'<span class="pr-ov-rad"><b>'+esc(rubrik)+'</b><small class="dampad">'+esc((antal>1?antal+' gånger, senast ':vem+' · ')+prOvSedan(x.tid||x.skapad_at))+'</small></span></li>';
 }).join('')+'</ul></section>';
}
function prOversiktHtml(o){
 return '<div class="pr-ov">'+prOvHeroHtml(o)
  +prOvBeslutHtml(o.mina,o.antalAgar===undefined?o.antal:o.antalAgar,o.forslag,o.pid,o.forslagVilar)
  +'<div class="pr-ov-tva">'+prOvArbeteHtml(o.arbete)+prOvHanderHtml(o.hand)+'</div></div>';
}
// Ett tal i översikten går till rutan det gäller. Ligger den i det hopfällda underlaget fälls det ut.
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-pr-hopp]');
 if(!b)return;
 const mal=$(b.dataset.prHopp);
 if(!mal)return;
 if(mal.tagName==='DETAILS')mal.open=true;
 mal.scrollIntoView?.({block:'start',behavior:globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'});
 (mal.tagName==='DETAILS'&&mal.querySelector('summary')||mal).focus?.({preventScroll:true});
});
