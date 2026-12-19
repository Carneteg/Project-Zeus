// ---- Projektsidans översikt (Tobias 2026-12-19, "likt PandaOS", steg 4; mockup v7:s projektvy) ----
// Överst: var projektet står (tidslinje med stegen, läget, nästa steg och fyra tal), sedan arbete och beslut i
// projektet och det som händer. Allt ur källor som sidan redan får läsa: projektens läge (313), Växelns byggorder och
// agent_tasks (samma kolumner som Zeus live), ägarbesluten och händelseloggen. Det äldre underlaget (team, projektläge,
// kedja med beslutskort) ligger kvar oförändrat under "Mer om projektet". Okänt visas som okänt, aldrig som 0.
// Översikten skriver inget: ett beslut öppnas i Beslut, där svaret ges med samma spärrar som förut (svaraBeslut).
const PR_OV_ORDER_STATUS=['planerad','byggs','granskas'];
const PR_OV_ORDER_TEXT={planerad:'Planerad',byggs:'Byggs nu',granskas:'Granskas'};
const PR_OV_TASK_STATUS=['pending','queued','claimed','running','waiting_approval'];
const PR_OV_TASK_TEXT={pending:'I kö',queued:'I kö',claimed:'Startar',running:'Pågår',waiting_approval:'Väntar på godkännande'};
const PR_OV_IGANG=new Set(['byggs','granskas','claimed','running']);
const PR_OV_MAX=6;
const PR_OV_AKTOR={zeus:'Zeus',claude:'Claude',codex:'Codex',agaren:'Du',tobias:'Du',vercel:'Vercel',github:'GitHub'};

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
function prOvTalHtml(etikett,varde,okand){
 return '<div class="pr-ov-tal"><span class="dampad">'+esc(etikett)+'</span><b'+(okand?' class="dampad"':'')+'>'+esc(varde)+'</b></div>';
}
function prOvVerifieratKort(v){
 if(!v||v.fel)return ['Kunde inte läsas',true];
 if(!v.rad)return ['Inget ännu',false];
 return ['Levererad '+(tid(v.rad.klar_at)||''),false];
}
function prOvHeroHtml(o){
 const {lr,farg,publicerad,besok,antal,arbete,hand,verifierat}=o;
 const kant=lageKant(lr);
 const status=kant?(LAGE_LAGEN[lr.lage]||['Okänt'])[0]:'Läget okänt';
 const nasta=kant&&typeof lr.nasta_steg==='string'&&lr.nasta_steg.trim()?lr.nasta_steg.trim():null;
 let h='<section class="pr-ov-hero" aria-labelledby="prOvRubrik" style="--pr-farg:'+esc(farg)+'">'
  +'<div class="pr-ov-topp"><h2 id="prOvRubrik">Var projektet står</h2>'
  +'<span class="pr-ov-status" data-lage="'+esc(kant?lr.lage:'okand')+'">'+esc(status)+'</span>'
  +'<span class="pr-ov-nasta dampad">Nästa: <b>'+esc(nasta||(kant?'inget planerat steg':'okänt'))+'</b></span></div>'
  +'<ol class="pr-ov-tidslinje" aria-label="Projektets steg">';
 PR_KEDJA.forEach((s,i)=>{
  const l=prOvStegLage(i,lr,publicerad,besok);
  h+='<li data-lage="'+l+'"'+(['vantar','arbetar','sparrad','pausad'].includes(l)?' aria-current="step"':'')+'>'
   +'<span class="pr-ov-stapel" aria-hidden="true"></span><b>'+esc(s.etikett)+'</b><small>'+esc(PR_OV_STEG_TEXT[l]||'Senare')+'</small></li>';
 });
 h+='</ol><div class="pr-ov-talrad">';
 h+=prOvTalHtml('Beslut som väntar',antal===null||antal===undefined?'okänt':String(antal),antal===null||antal===undefined);
 const ig=arbete?arbete.rader.filter(r=>r.igang).length:null;
 const igOkant=arbete===null||(arbete.igangOkant&&!ig);
 h+=prOvTalHtml('Arbete pågår',igOkant?'okänt':((arbete.igangOkant||arbete.vidTak)?'minst ':'')+ig,igOkant);
 const [vt,vo]=prOvVerifieratKort(verifierat);
 h+=prOvTalHtml('Verifierad leverans',vt,vo);
 const senast=hand?hand[0]:null;
 h+=prOvTalHtml('Senast hänt',hand===null?'okänt':(senast?prOvSedan(senast.tid||senast.skapad_at):'inget i loggen'),!senast);
 return h+'</div></section>';
}
function prOvArbeteHtml(arbete){
 let h='<section class="pr-ov-kort" aria-labelledby="prOvArbete"><h2 id="prOvArbete">Arbete i projektet</h2>';
 if(arbete===null)return h+'<p class="dampad" role="status">Arbetet kunde inte läsas, så det som pågår är okänt.</p></section>';
 if(!arbete.rader.length)h+='<p class="dampad">'+(arbete.ofullstandig?'Inget arbete i den del som gick att läsa.':'Inget arbete pågår just nu.')+'</p>';
 else h+='<ul class="pr-ov-lista">'+arbete.rader.slice(0,PR_OV_MAX).map(r=>
  '<li'+(r.igang?' class="igang"':'')+'><span class="pr-ov-rad"><b>'+esc(r.sak)+'</b><small class="dampad">'+esc(r.status+' · '+r.vem+(r.tid?' · '+prOvSedan(r.tid):''))+'</small></span>'
  +(r.igang?'<span class="pr-ov-aktiv" aria-hidden="true"><i></i></span>':'')+'</li>').join('')+'</ul>';
 if(arbete.ofullstandig)h+='<p class="dampad">En av arbetskällorna kunde inte läsas, så listan kan vara ofullständig.</p>';
 return h+'</section>';
}
function prOvBeslutHtml(mina,antal){
 let h='<section class="pr-ov-kort" aria-labelledby="prOvBeslut"><h2 id="prOvBeslut">Beslut i projektet</h2>';
 if(!mina.length){
  h+='<p class="dampad">'+(antal===null?'Ägarbesluten kunde inte klassas fullständigt.':'Inga beslut väntar.')+'</p>';
  return h+(antal===null?'<p><a href="#beslut">Öppna Beslut →</a></p>':'')+'</section>';
 }
 h+='<ul class="pr-ov-lista">'+mina.slice(0,PR_OV_MAX).map(r=>{
  const k=beslutKlartext(r,(beslutVid.get(r.id)||{}).rad);
  return '<li><a class="pr-ov-beslut" href="#beslut" data-pr-beslut="'+esc(r.id)+'"><b>'+esc(k.rubrik)+'</b>'
   +'<small class="dampad">Väntar på dig'+(r.skapad_at?' sedan '+esc(tid(r.skapad_at)):'')+' · <span class="pr-ov-oppna">Öppna →</span></small></a></li>';
 }).join('')+'</ul>';
 if(mina.length>PR_OV_MAX)h+='<p class="dampad">och '+esc(String(mina.length-PR_OV_MAX))+' till i <a href="#beslut">Beslut</a>.</p>';
 return h+'</section>';
}
function prOvHanderHtml(hand){
 let h='<section class="pr-ov-kort pr-ov-hander" aria-labelledby="prOvHander"><h2 id="prOvHander"><span class="pr-ov-live" aria-hidden="true"></span>Händer i projektet</h2>';
 if(hand===null)return h+'<p class="dampad" role="status">Projektets logg kunde inte läsas, så det som händer är okänt.</p></section>';
 const rader=hand.slice(0,PR_OV_MAX);
 if(!rader.length)return h+'<p class="dampad">Lugnt just nu. Inget i projektets logg.</p></section>';
 return h+'<ul class="pr-ov-lista">'+rader.map(x=>{
  const vem=Object.hasOwn(PR_OV_AKTOR,String(x.aktor||''))?PR_OV_AKTOR[x.aktor]:(String(x.aktor||'').trim()||'Zeus');
  return '<li><span class="pr-ov-initial" aria-hidden="true">'+esc(vem.slice(0,1).toUpperCase())+'</span>'
   +'<span class="pr-ov-rad"><b>'+esc(x.rubrik||x.typ||'Händelse')+'</b><small class="dampad">'+esc(vem+' · '+prOvSedan(x.tid||x.skapad_at))+'</small></span></li>';
 }).join('')+'</ul></section>';
}
function prOversiktHtml(o){
 return '<div class="pr-ov">'+prOvHeroHtml(o)
  +'<div class="pr-ov-tva">'+prOvArbeteHtml(o.arbete)+prOvBeslutHtml(o.mina,o.antal)+'</div>'
  +prOvHanderHtml(o.hand)+'</div>';
}
// Ett beslut i listan öppnar Beslut och pekar ut kortet (gaTillBeslut i 41-beslut.js).
// Bara ett vanligt klick (inte ny flik), och bara en gång: ritaBeslut nollställer, liksom ett läsfel i Beslut.
document.addEventListener('click',e=>{
 const a=e.target?.closest?.('[data-pr-beslut]');
 if(a&&!e.ctrlKey&&!e.metaKey&&!e.shiftKey&&!e.altKey&&!e.button)beslutGaEfter=a.dataset.prBeslut;
});
