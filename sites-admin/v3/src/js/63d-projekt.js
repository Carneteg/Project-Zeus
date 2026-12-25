// ---------- v3: Projekt och projektsidan ----------
// Skisserna Tobias godkände 2026-12-24. Projekt (#projekt): en rad per aktivt projekt med steg, nästa steg och vem det
// väntar på, och de pausade med Återuppta. Projektsidan (#projektsida/<id>): var projektet står, det som händer nu, vad som
// kommer härnäst, vad som är byggt, målet, gränserna och AI-kostnaden. Det tekniska underlaget ligger under Projektets
// teknik. Varje källa läses för sig, och det som inte kunde läsas sägs vara okänt, aldrig tomt eller 0.
const PJ_STEG=['Idé','Analys','Bygge','Marknad'],PJ_STATION={ide:0,baslinje:1,byggplan:1,bygg:2,mal:3};
const PJ_TAL=['Inget','Ett','Två','Tre','Fyra','Fem','Sex','Sju','Åtta','Nio','Tio','Elva','Tolv'];
const PJ_MAX=6;
const pjNamn=p=>String(p?.name||'Projekt utan namn').split(':')[0];
// Zeus egen kod och nattprovets sandlåda är inga produkter: de står för sig under listan.
const pjZeusEgen=p=>p.slug===CK_SJALV_SLUG||p.id===IDE_ROKPROV_PROJEKT;
// Steget: samma regel som cirkeldiagrammets kolumner (60-cockpit.js). En pausad eller okänd fas ger stationen ur läget.
// Utan läst publicering kan ett projekt i Idé eller Analys lika gärna vara publicerat: då är steget okänt (-1).
function pjSteg(p,lr,drift){
 const i=ckFasKand(p.phase);
 if(!drift&&p.status==='aktiv'&&(i===0||i===1))return -1;
 if(ckPublicerad({status:p.status,project_id:p.id,fas:p.phase},drift||[]))return 3;
 return i>=0?i:lageKant(lr)?PJ_STATION[lr.station]??-1:-1;
}
const pjPublicerad=(pid,drift)=>drift?drift.find(r=>r.project_id===pid&&r.url&&r.publicerad_at)||null:null;
const pjKort=t=>beslutSammanfattning(ktStada(t)).kort;
const pjSlut=t=>/[.!?…]$/.test(t)?t:t+'.';
function pjVantarPa(lr){
 if(!lageKant(lr))return 'Okänt';
 return lageBehoverDig(lr)?'Dig':lr.vem==='zeus'?'Zeus':'Ingen';
}
const pjLasDrift=()=>las(()=>lasVy('zeus_projekt_drift',STYR_V3.drift,q=>q.limit(200)));

// ---- Projekt ----
let pjData=null,pjUpptagen=null;
function pjRadHtml(p,lr,drift){
 const steg=pjSteg(p,lr,drift),still=lageKant(lr)&&lr.lage==='blockerad',vem=pjVantarPa(lr),dig=vem==='Dig';
 const farg=dig||still?'varning':'ok',namn=pjNamn(p);
 const lage=(steg<0?'Steget är okänt':PJ_STEG[steg])+(pjPublicerad(p.id,drift)?'. Publicerad':'')+(still?'. Står still':'');
 return '<a class="pj-rad" data-farg="'+farg+'" href="#projektsida/'+esc(p.id)+'">'
  +'<span class="pj-ring" aria-hidden="true" style="--andel:'+(steg<0?0:Math.max(8,Math.round(steg*100/3)))+'%"><span>'+esc(namn.slice(0,1).toUpperCase())+'</span></span>'
  +'<span class="pj-namn"><b>'+esc(namn)+'</b><br>'+esc(lage)+'</span>'
  +'<span class="pj-nasta"><small>Nästa steg</small><br><span>'+esc(lageKant(lr)?pjKort(lr.nasta_steg)||'Inget':'Okänt')+'</span></span>'
  +'<span class="pj-vem'+(dig?' dig':'')+'"><small>Väntar på</small><br><b>'+esc(vem)+'</b></span></a>';
}
function pjListaHtml(d){
 const ny='<a class="pj-ny" href="#ideer">Ny idé</a>';
 if(d.projekt.fel)return '<div class="pj"><p role="alert">Projekten kunde inte läsas. Vad som är igång är okänt.</p>'+ny+'</div>';
 const alla=d.projekt.data.filter(p=>!arArkiverad(p)&&p.status!=='dödad'),mina=alla.filter(p=>!pjZeusEgen(p));
 const lageFor=p=>lageRad(p.id,d.lage||null),dig=p=>lageBehoverDig(lageFor(p))===true;
 // Det som väntar på ägaren står först.
 const aktiva=mina.filter(p=>p.status==='aktiv').sort((a,b)=>dig(b)-dig(a)),pausade=mina.filter(p=>p.status==='pausad'),egna=alla.filter(pjZeusEgen);
 let h='<div class="pj">'+ny;
 if(!d.lage)h+='<p role="alert">Projektens läge kunde inte läsas. Nästa steg är okänt.</p>';
 if(d.drift.fel)h+='<p role="alert">Vilka produkter som är publicerade kunde inte läsas.</p>';
 h+=aktiva.length?'<div>'+aktiva.map(p=>pjRadHtml(p,lageFor(p),d.drift.data)).join('')+'</div>':'<p>Lämna en idé så granskar Zeus den. Projektet visas här när du har godkänt det.</p>';
 if(pausade.length)h+='<section><h2>Pausade</h2>'+pausade.map(p=>'<div class="pj-paus"><a href="#projektsida/'+esc(p.id)+'">'+esc(pjNamn(p))+'</a>'
  +'<button type="button" data-pj-paus="nej" data-pj-id="'+esc(p.id)+'" data-namn="'+esc(pjNamn(p))+'" aria-label="Återuppta '+esc(pjNamn(p))+'"'+(pjUpptagen?' disabled':'')+'>Återuppta</button></div>').join('')+'</section>';
 return h+'<p class="pj-fot"><a href="#arkiv">Avslutade projekt finns i arkivet</a>'
  +(egna.length?'<span>Zeus egna arbetsytor: '+egna.map(p=>'<a href="#projektsida/'+esc(p.id)+'">'+esc(pjNamn(p))+'</a>').join(', ')+'</span>':'')+'</p></div>';
}
function pjRubrik(d){
 if(d.projekt.fel)return 'Projekt';
 const n=d.projekt.data.filter(p=>p.status==='aktiv'&&!arArkiverad(p)&&!pjZeusEgen(p)).length;
 return (PJ_TAL[n]||n)+' projekt är igång';
}
// Ritar om med fokus kvar på samma länk eller knapp. Ett formulär som ägaren skriver i flyttas över som det är.
function pjVisa(html){
 const vy=$('vy'),el=document.activeElement,i=vy.contains?.(el)?[el.id&&'#'+el.id,el.dataset?.pjPaus&&'[data-pj-id="'+el.dataset.pjId+'"]',el.tagName==='A'&&'a[href="'+el.getAttribute('href')+'"]'].find(Boolean):null;
 const kvar=[...(vy.querySelectorAll?.('.ps-mal[open],.ps-andra:focus-within')||[])].map(n=>[n,n.matches('form')?'[data-ps-andra="'+n.dataset.psAndra+'"]':'.ps-mal:has([data-ps-mal="'+n.querySelector('form').dataset.psMal+'"])']);
 vy.innerHTML=html;
 for(const [n,s] of kvar)vy.querySelector(s)?.replaceWith(n);
 if(kvar.some(([n])=>n.contains(el)))el.focus({preventScroll:true});
 else if(i)vy.querySelector(i)?.focus?.({preventScroll:true});
}
async function vyProjekt(){
 const nr=sekvNy('projekt'),aktuell=()=>sekvAktuell('projekt',nr)&&aktuellRutt?.id==='projekt';
 const [projekt,lage,drift]=await Promise.all([pfLasProjekt(),lasProjektLage(),pjLasDrift()]);
 if(!aktuell())return;
 pjData={projekt,lage,drift};
 $('vyRubrik').textContent=pjRubrik(pjData);
 pjVisa(pjListaHtml(pjData));
}
// Paus och återstart från Projekt och projektsidan. Samma funktion och fråga som i cirkeldiagrammet (projektPausa, 60).
async function pjPausa(b){
 if(pjUpptagen)return;
 pjUpptagen=b.dataset.pjId;b.disabled=true;
 try{await projektPausa(b.dataset.pjId,b.dataset.pjPaus==='ja',b.dataset.namn||'projektet');}
 finally{
  pjUpptagen=null;b.disabled=false;
  if(aktuellRutt?.id==='projekt')await vyProjekt();else if(aktuellRutt?.id==='projektsida'&&!aktuellDetalj)await vyProjektsida(valtProjekt);
 }
}

// ---- Projektsidan ----
const psUtkast=new Map(),psMalFel=new Map();let psData=null,psSkickar=false;
const psRader=async(q,giltig)=>{const {data,error}=await q;if(error||!Array.isArray(data)||!data.every(giltig))throw new Error('kunde inte läsas');return data;};
async function psLas(pid){
 const mitt=r=>r?.project_id===pid;
 const [projekt,lage,extra,arbete,forslag,mal,planer,byggt,drift,hand,kostnad,matt]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('board_projects').select('*').eq('id',pid).limit(1),'Projektet');if(d[0]?.id!==pid||typeof d[0].name!=='string')throw new Error('Projektet hittades inte.');return d[0];}),
  lasProjektLage(),
  las(()=>apLasBeslut(pid)),
  prOvLasArbete(pid),
  las(()=>psRader(sb.from('zeus_produktforslag').select('id,project_id,version,status,krav,skapad_at,besvarad_at').eq('project_id',pid).order('version',{ascending:false}).limit(50),mitt)),
  las(()=>psRader(sb.from('zeus_malprofil').select('project_id,version,status,profil,gap,kalla,skapad_at').eq('project_id',pid).in('status',['gallande','ersatt']).order('version',{ascending:false}).limit(50),r=>mitt(r)&&!!r.profil&&typeof r.profil==='object'&&Array.isArray(r.gap))),
  las(()=>psRader(sb.from('zeus_byggplaner').select('id,project_id,version,status,delar,created_at').eq('project_id',pid).in('status',['forslag','godkand','klar']).order('version',{ascending:false}).limit(40),r=>mitt(r)&&Array.isArray(r.delar))),
  las(()=>psRader(sb.from('zeus_byggorder').select('id,plan_id,project_id,del_nr,titel,status,klart_nar,created_at,uppdaterad_at').eq('project_id',pid).eq('status','godkand').order('uppdaterad_at',{ascending:false}).limit(100),mitt)),
  pjLasDrift(),
  las(()=>lasVy('zeus_handelselogg',V3_SCHEMAS.handelse,q=>q.eq('project_id',pid).in('typ',['beslut','byggorder']).order('tid',{ascending:false}).limit(12))),
  las(()=>lasVy('zeus_cell_ekonomi',V3_SCHEMAS.cell,q=>q.eq('project_id',pid).limit(1))),
  las(()=>psRader(sb.from('zeus_projekt_mal').select('project_id,mal,varde,enhet').eq('project_id',pid).limit(1),mitt))
 ]);
 // Målet är den gällande versionen. gap_sedan: när dess steg skrevs, även om ägaren sedan har ändrat resten av målet.
 if(!mal.fel){
  const g=mal.data.find(r=>r.status==='gallande'),lika=JSON.stringify(g?.gap);
  let sedan=g?.skapad_at;
  if(g)for(const r of mal.data.filter(r=>r.version<g.version)){if(JSON.stringify(r.gap)!==lika)break;sedan=r.skapad_at;}
  mal.data=g?[{...g,gap_sedan:sedan}]:[];
 }
 // Händelseloggen kallar varje besvarad fråga ägarens. Vem som svarade och vad står i frågan själv.
 const ids=[...new Set((hand.data||[]).filter(r=>r.typ==='beslut').map(r=>r.kalla_id).filter(x=>UUID_RE.test(x)))];
 const svar=ids.length?await las(()=>psRader(sb.from('zeus_agarbeslut').select('id,svar,svar_av,kommentar').in('id',ids).limit(20),r=>!!r?.id)):{data:[]};
 return {pid,projekt,lage,extra,arbete,forslag,mal,planer,byggt,drift,hand,svar,kostnad,matt};
}
const psTom=t=>!t||typeof t!=='string'||!t.trim()||/^(okänt|kompletteras av ägaren)/i.test(t.trim());
// "I dag 05.30", "I går 21.44" eller "20 december", svensk tid.
function psTid(iso){
 const t=Date.parse(iso||'');if(!Number.isFinite(t))return 'Okänd tid';
 const dag=x=>new Date(x).toLocaleDateString('sv-SE',{timeZone:'Europe/Stockholm'}),kl=new Date(t).toLocaleTimeString('sv-SE',{timeZone:'Europe/Stockholm',hour:'2-digit',minute:'2-digit'}).replace(':','.');
 const nu=Date.now();
 return dag(t)===dag(nu)?'I dag '+kl:dag(t)===dag(nu-86400000)?'I går '+kl:idagDatum(iso);
}
function psStegHtml(steg,paus){
 return '<ol class="ps-steg" aria-label="Steg i projektet">'+PJ_STEG.map((s,i)=>{
  const l=steg<0?'okant':i<steg?'klar':i===steg?'nu':'sen';
  return '<li data-lage="'+l+'"'+(l==='nu'?' aria-current="step"':'')+'>'+s+'<br><span>'+{okant:'Okänt',klar:'Klar',nu:paus?'Pausat här':'Här är projektet nu',sen:'Inte börjat'}[l]+'</span></li>';
 }).join('')+'</ol>';
}
function psNuHtml(d,lr){
 const p=d.projekt.data,h=t=>'<section class="ps-nu" id="psNu"><h2>Det här händer nu</h2>'+t+'</section>',stycke=t=>'<p>'+esc(t)+'</p>';
 if(p.status!=='aktiv')return h(stycke(p.status==='pausad'?'Projektet är pausat. Inget byggs förrän du återupptar det.':'Projektet är avslutat.'));
 const igang=d.arbete?d.arbete.rader.filter(r=>r.igang):[];
 let t=igang.slice(0,3).map(r=>stycke('Pågår: '+pjSlut(pjKort(r.sak)))).join('');
 if(!lageKant(lr))return h(t+stycke('Projektets läge kunde inte läsas, så nästa steg är okänt.'));
 t+=stycke(pjSlut(pjKort(lr.nasta_steg)||'Inget nästa steg är bestämt'));
 // Varför det står still sägs bara när det gör det; annars är fältet en mätning mot målet.
 if(lr.lage==='blockerad'&&lr.varfor)t+=stycke('Det står still för att: '+pjSlut(pjKort(lr.varfor)));
 if(d.arbete===null||d.arbete.igangOkant&&!igang.length)t+=stycke('Vad som byggs just nu kunde inte läsas.');
 if(lageBehoverDig(lr)&&lr.vantar_pa_dig.some(x=>x.kalla==='fraga'))t+='<a class="ps-lank" href="#projekt/'+esc(d.pid)+'/forslag">Svara på Zeus fråga</a>';
 return h(t);
}
const godkant=d=>d.forslag.data.find(f=>f.status==='godkand')||null;
// Nästa steg när ingen plan finns, med databasens regler (433 och 505). En plan som följer det godkända förslaget kan
// Zeus godkänna själv, så texten lovar ingen fråga om planen. Är alla krav byggda och har ägaren satt ett nytt mål efter
// sitt senaste ja eller nej skriver Zeus ett nytt förslag först.
function psUtanPlan(d,f,m){
 const g=godkant(d),nytt=[['Nytt produktförslag','Du får frågan om förslaget innan Zeus planerar bygget.']];
 if(pjZeusEgen(d.projekt.data))return [['Ny byggplan','Zeus skriver den när det finns något att bygga.']];
 if(!g)return f?.status==='avslagen'?[['Inget nytt förslag','Du sa nej till produktförslaget. Zeus lägger inget nytt för projektet.']]:nytt;
 const svarad=Math.max(...d.forslag.data.filter(x=>['godkand','avslagen'].includes(x.status)).map(x=>Date.parse(x.besvarad_at)||0));
 const krav=(Array.isArray(g.krav)?g.krav:[]).map(k=>String(k?.text||'').trim().toLowerCase());
 const byggda=d.byggt.data.filter(o=>Date.parse(o.created_at)>=Date.parse(g.besvarad_at)).flatMap(o=>Array.isArray(o.klart_nar)?o.klart_nar:[]).map(x=>String(x).toLowerCase());
 const klart=krav.length>0&&krav.every(k=>k&&byggda.some(x=>x.includes(k)));
 if(klart&&m?.kalla==='agare'&&Date.parse(m.skapad_at)>svarad)return nytt;
 return [['Ny byggplan','Följer den förslaget du har godkänt bygger Zeus direkt. Annars får du frågan.']];
}
// Det som kommer: den godkända planens delar som inte är byggda, annars förslaget och planen som ägaren får svara på,
// därefter stegen i ägarens egen målbeskrivning som ingen färdig plan har byggt. Importens automatiska steg visas inte.
function psKommer(d){
 if(d.planer.fel||d.byggt.fel||d.forslag.fel||d.mal.fel)return null;
 const ut=[],f=d.forslag.data[0],m=d.mal.data[0],plan=d.planer.data.find(p=>p.status==='godkand'),vantar=d.planer.data.find(p=>p.status==='forslag');
 if(plan)for(const x of plan.delar){if(!d.byggt.data.some(o=>o.plan_id===plan.id&&o.del_nr===x.nr))ut.push([pjKort(x.titel)||'Byggdel utan namn','Ingår i den godkända planen.']);}
 else if(f?.status==='forslag')ut.push(['Du svarar på produktförslaget','Efter ditt ja skriver Zeus en byggplan. Följer den förslaget bygger Zeus direkt, annars får du frågan.']);
 else if(vantar)ut.push(['Du svarar på byggplanen','Inget byggs förrän du har godkänt den.']);
 else if(f?.status==='andring')ut.push(['Nytt förslag och byggplan','Du godkänner förslaget. Följer planen det bygger Zeus direkt, annars får du frågan.']);
 else ut.push(...psUtanPlan(d,f,m));
 // Efter ägarens nej, utan ett äldre godkänt förslag, planerar Zeus inget mer. Då lovas inga steg heller.
 if(f?.status==='avslagen'&&!plan&&!vantar&&!godkant(d))return ut;
 if(m?.kalla==='agare'){
  const klara=new Set(d.planer.data.filter(p=>p.status==='klar'&&Date.parse(p.created_at)>Date.parse(m.gap_sedan)).flatMap(p=>p.delar.map(x=>x.gap_steg)));
  for(const g of m.gap)if(!klara.has(g.nr))ut.push([(g.typ==='agare'?'Du: ':'')+pjKort(g.steg),g.utfall?'Klart när: '+pjSlut(pjKort(g.utfall)):'']);
 }
 return ut.slice(0,PJ_MAX);
}
function psKommerHtml(d){
 const r=psKommer(d);
 return '<section id="psKommer"><h2>Kommer härnäst</h2>'+(r===null?'<p>Planen kunde inte läsas, så det som kommer är okänt.</p>'
  :'<ol class="ps-kommer">'+r.map(([a,b],i)=>'<li><b>'+(i+1)+'. '+esc(a)+'</b>'+(b?'<br>'+esc(b):'')+'</li>').join('')+'</ol>')+'</section>';
}
function psByggtHtml(d){
 const h=t=>'<section id="psByggt"><h2>Redan byggt</h2>'+t+'</section>';
 if(d.byggt.fel)return h('<p>Det som är byggt kunde inte läsas.</p>');
 const titlar=[...new Set(d.byggt.data.map(o=>pjKort(o.titel)).filter(Boolean))],pub=pjPublicerad(d.pid,d.drift.data);
 return h((pub?'<p>Produkten är publicerad. Senast '+esc(idagDatum(pub.publicerad_at))+'.</p>':'')
  +(titlar.length?'<ul>'+titlar.slice(0,5).map(t=>'<li>'+esc(t)+'</li>').join('')+'</ul>'+(titlar.length>5?'<p><a class="ps-lank" href="#projekt/'+esc(d.pid)+'/roadmap">Visa allt som är byggt</a></p>':'')
   :pub?'':'<p>Inget är byggt än.</p>'));
}
// Ägarens egna svar bär inloggningens adress. Zeus egna ja bär migrationens namn eller en kommentar om mandatet.
function psSvarText(s){
 const vad=['ja','nej'].includes(s?.svar)?' '+s.svar:'',av=String(s?.svar_av||'');
 if(/^Zeus beslutade inom mandat/.test(s?.kommentar||'')||/^[a-z_]+_\d+:/.test(av))return 'Zeus svarade'+vad+' inom ditt mandat';
 return av.includes('@')?'Du svarade'+vad:'Besvarat'+(vad?' med'+vad:'');
}
function psHandelser(d){
 if(d.hand.fel)return null;
 const ut=[];
 for(const r of d.hand.data){
  const rubrik=pjKort(r.rubrik),detalj=String(r.detalj||'');let text='';
  if(r.typ==='beslut'&&!/^Svar: (inaktuell|omklassificerad)\b/.test(detalj))text=psSvarText(d.svar.data?.find(x=>x.id===r.kalla_id))+': '+rubrik;
  else if(r.typ==='byggorder')text=(/^godkand\b/.test(detalj)?'Byggt: ':/^(stoppad|underkand)\b/.test(detalj)?'Blev inte godkänt: ':'Bygge: ')+rubrik;
  if(text&&!ut.some(x=>x.text===text))ut.push({tid:r.tid,text});
 }
 const m=d.mal.data?.[0],pub=pjPublicerad(d.pid,d.drift.data);
 if(m?.kalla==='agare')ut.push({tid:m.skapad_at,text:'Du sparade en ny målbeskrivning'});
 if(pub)ut.push({tid:pub.publicerad_at,text:'Produkten publicerades'});
 return ut.sort((a,b)=>(Date.parse(b.tid)||0)-(Date.parse(a.tid)||0)).slice(0,5);
}
function psHandelserHtml(d){
 const r=psHandelser(d);
 return '<section id="psHant"><h2>Senaste händelser</h2>'+(r===null?'<p>Händelserna kunde inte läsas.</p>':r.length
  ?'<dl class="ps-hant">'+r.map(x=>'<dt>'+esc(psTid(x.tid))+'</dt><dd>'+esc(x.text)+'</dd>').join('')+'</dl>':'<p>Inget har hänt än.</p>')+(d.svar.fel?'<p>Vem som svarade på besluten kunde inte läsas.</p>':'')+'</section>';
}
function psAndraHtml(d){
 if(d.projekt.data.status!=='aktiv')return '';
 return '<form class="ps-andra" data-ps-andra="'+esc(d.pid)+'"><div><label for="psAndra">Ändra eller lägg till något</label>'
  +'<input id="psAndra" name="text" type="text" autocomplete="off" minlength="10" maxlength="2000" required placeholder="Skriv vad du vill ändra" value="'+esc(psUtkast.get(d.pid)||'')+'"></div>'
  +'<button type="submit"'+(psSkickar?' disabled':'')+'>Skicka</button></form>';
}
function psMalHtml(d){
 const h=t=>'<section class="ps-ruta" id="psMal"><h2>Målet</h2>'+t+'</section>',p=d.projekt.data;
 if(d.mal.fel)return h('<p>Målet kunde inte läsas.</p>');
 const m=d.mal.data[0],pr=m?.profil||{},pris=pr.intaktsmodell?.pris_ungefar,rader=[];
 if(!psTom(pr.malkund))rader.push(pjSlut(pr.malkund));
 if(!psTom(pr.karaktar)&&m.kalla==='agare')rader.push(pjSlut(beslutSammanfattning(pr.karaktar).kort));
 if(!psTom(pris))rader.push('Pris: '+pjSlut(pris));
 if(!rader.length&&!psTom(p.thesis))rader.push(beslutSammanfattning(p.thesis).kort);
 const x=d.matt.data?.[0];
 if(d.matt.fel)rader.push('Hur långt projektet har kommit mot målet kunde inte läsas.');
 if(x&&x.mal!=null&&x.varde!=null)rader.push(Number(x.varde).toLocaleString('sv-SE')+' av '+Number(x.mal).toLocaleString('sv-SE')+(x.enhet==='betalda_kop'?' betalda köp.':' besökare.'));
 return h((rader.length?rader.map(t=>'<p>'+esc(t)+'</p>').join(''):'<p>Inget mål är beskrivet.</p>')+psMalFormHtml(d));
}
// Ändra målet: samma funktion som Baslinjens målprofil (237), men ifylld med det som gäller i dag. Stegen i
// "Kommer härnäst" följer med oförändrade. Saknas en målbeskrivning med steg leder länken till Baslinje.
function psMalFormHtml(d){
 const m=d.mal.data[0];
 if(d.projekt.data.status!=='aktiv')return '';
 if(!m||m.gap.length<3)return '<a class="ps-lank" href="#projekt/'+esc(d.pid)+'/underhuven">Ändra målet</a>';
 const pr=m.profil,i=pr.intaktsmodell||{},v=t=>psTom(t)?'':esc(t),fel=psMalFel.get(d.pid);
 const falt=(namn,etikett,varde,max,min=2)=>'<label>'+etikett+'<input name="'+namn+'" required minlength="'+min+'" maxlength="'+max+'" value="'+v(varde)+'"></label>';
 const belopp=(namn,etikett)=>'<label>'+etikett+'<input name="'+namn+'" type="number" min="0" step="1" required value="'+esc(pr[namn]??'')+'"></label>';
 return '<details class="ps-mal" id="psMalForm"><summary>Ändra målet</summary><form data-ps-mal="'+esc(d.pid)+'">'
  +'<label>Vem tjänsten är för<textarea name="malkund" rows="3" required minlength="2" maxlength="500">'+v(pr.malkund)+'</textarea></label>'
  +'<label>Vad tjänsten ska vara<textarea name="karaktar" rows="6" required minlength="5" maxlength="1000">'+v(pr.karaktar)+'</textarea></label>'
  +falt('vem_betalar','Vem som betalar',i.vem_betalar,300)+falt('for_vad','För vad',i.for_vad,300)+falt('pris_ungefar','Ungefärligt pris',i.pris_ungefar,300,1)
  +belopp('intakt_3m_sek','Intäkt efter 3 månader, kr')+belopp('intakt_12m_sek','Intäkt efter 12 månader, kr')
  +'<label>Zeus får aldrig (en gräns per rad, högst tio)<textarea name="aldrig" rows="6" required maxlength="3000">'+esc((Array.isArray(pr.aldrig)?pr.aldrig:[]).join('\n'))+'</textarea></label>'
  +'<p role="alert" class="ps-fel">'+esc(fel||'')+'</p><button type="submit">Spara målet</button></form></details>';
}
function psAldrigHtml(d){
 const a=d.mal.data?.[0]?.profil?.aldrig,r=Array.isArray(a)?a.filter(x=>typeof x==='string'&&x.trim()):[];
 return '<section class="ps-ruta" id="psAldrig"><h2>Zeus får aldrig</h2>'+(d.mal.fel?'<p>Gränserna kunde inte läsas. De gäller ändå.</p>':r.length?'<ul>'+r.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ul>':'<p>Inga egna gränser är skrivna för projektet. Zeus vanliga regler gäller.</p>')+'</section>';
}
function psKostnadHtml(d){
 const r=d.kostnad.data?.find(x=>x.project_id===d.pid),n=r&&r.forbrukat_manad_sek!=null?Number(r.forbrukat_manad_sek):NaN;
 return '<section class="ps-ruta" id="psKostnad"><h2>AI-kostnad i '+esc(new Date().toLocaleDateString('sv-SE',{month:'long',timeZone:'Europe/Stockholm'}))+'</h2><span class="ps-belopp">'+(Number.isFinite(n)?esc(krHel(n)):'Okänd')+'</span></section>';
}
function psBeslutHtml(d,mina,antal,forslag,vilande){
 if(!mina.length&&!forslag?.vantar&&!forslag?.fel&&!vilande&&antal!==null)return '';
 return prOvBeslutHtml(mina,antal,forslag,d.pid,vilande);
}
function psHtml(d,beslut){
 const p=d.projekt.data,lr=lageRad(d.pid,d.lage||null),steg=pjSteg(p,lr,d.drift.data),namn=pjNamn(p);
 const url=produktSakerUrl(d.drift.data?.find(r=>r.project_id===d.pid)?.url),paus=p.status==='pausad';
 return '<div class="ps"><div class="ps-knappar">'+(url?'<a class="ps-oppna" href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">Öppna produkten</a>':d.drift.fel?'<span>Produktens adress kunde inte läsas.</span>':'')
  +(['aktiv','pausad'].includes(p.status)?'<button type="button" id="psPaus" data-pj-paus="'+(paus?'nej':'ja')+'" data-pj-id="'+esc(d.pid)+'" data-namn="'+esc(namn)+'"'+(pjUpptagen?' disabled':'')+'>'+(paus?'Återuppta':'Pausa')+'</button>':'')+'</div>'
  +psStegHtml(steg,paus)+'<div class="ps-tva"><div class="ps-huvud">'+beslut+psNuHtml(d,lr)+(p.status==='aktiv'?psKommerHtml(d):'')+psByggtHtml(d)+psHandelserHtml(d)+psAndraHtml(d)+'</div>'
  +'<aside class="ps-sida" aria-label="Om projektet">'+psMalHtml(d)+psAldrigHtml(d)+psKostnadHtml(d)+'</aside></div>'
  +'<p class="ps-fot"><a href="#projekt/'+esc(d.pid)+'/forslag">Produktförslaget</a><a href="#projekt/'+esc(d.pid)+'/teknik">Projektets teknik</a></p></div>';
}
async function vyProjektet(id){
 const nr=sekvNy('projektsida'),aktuell=()=>sekvAktuell('projektsida',nr)&&!(aktuellRutt&&aktuellRutt.id!=='projektsida')&&!aktuellDetalj;
 try{
  const d=await psLas(id);
  if(!aktuell())return;
  if(d.projekt.fel)throw new Error(d.projekt.fel);
  const p=d.projekt.data,lr=lageRad(id,d.lage||null),mina=(d.extra.data?.rader||[]).filter(r=>r.project_id===id);
  const info=await lasStannaIds(mina);
  if(!aktuell())return;
  beslutStanna=info.stanna;beslutVid=info.vid;beslutLarm=info.larm;beslutBaslinje=info.baslinje;beslutOlast=info.olast;beslutRader=mina;
  const f=d.forslag.data?.[0],oppet=f?.status==='forslag',vilar=oppet&&(p.status!=='aktiv'||lr?.lage==='pausad');
  psData=d;
  $('vyRubrik').textContent=pjNamn(p);
  pjVisa(psHtml(d,psBeslutHtml(d,mina,apBeslutsantal(d.extra.data,id),{vantar:oppet&&!vilar?f:null,fel:!!d.forslag.fel},vilar))+mcLadaSkal());
  farskStampla('projektsida');
 }catch(e){if(aktuell())$('vy').innerHTML=felRuta(e);}
}
// Sidan kan ha ritats om under anropet, så även den knapp som syns nu slås på.
function psKlar(b){
 psSkickar=false;b.disabled=false;
 const ny=$('vy').querySelector?.('.ps-andra button');if(ny)ny.disabled=false;
}
async function psSkickaAndring(form){
 const pid=form.dataset.psAndra;
 if(psSkickar)return;
 if(psData?.pid!==pid){toast('Sidan läses in. Försök igen om ett ögonblick.');return;}
 psSkickar=true;const b=form.querySelector('button');b.disabled=true;
 let ok=false;
 try{ok=await projektRiktning(pid,form.elements.text.value);}
 catch{toast('Svaret kunde inte bekräftas. Läs om sidan innan du skickar igen.');}
 finally{psKlar(b);}
 if(!ok)return;
 psUtkast.delete(pid);form.reset();form.elements.text.value='';
 if(aktuellRutt?.id==='projektsida'&&valtProjekt===pid&&!aktuellDetalj)await vyProjektsida(pid);
}
async function psSparaMal(form){
 const pid=form.dataset.psMal,m=psData?.pid===pid?psData.mal.data?.[0]:null;
 if(psSkickar)return;
 if(!m){toast(psData?.mal.fel?'Målet kunde inte läsas, så det går inte att spara. Läs om sidan.':'Sidan läses in. Försök igen om ett ögonblick.');return;}
 const f=n=>String(form.elements[n].value||'').trim(),aldrig=f('aldrig').split(/\n+/).map(s=>s.trim()).filter(Boolean);
 const visa=t=>{psMalFel.set(pid,t);form.querySelector('.ps-fel').textContent=t;};
 if(!aldrig.length||aldrig.length>10)return visa('Skriv mellan en och tio gränser, en per rad.');
 // format: kort_v1 är importens ofyllda profil. Den som ägaren fyller i själv är en vanlig målbeskrivning.
 const {format,...kvar}=m.profil;
 const framtid={...kvar,malkund:f('malkund'),karaktar:f('karaktar'),aldrig,intaktsmodell:{...(kvar.intaktsmodell||{}),vem_betalar:f('vem_betalar'),for_vad:f('for_vad'),pris_ungefar:f('pris_ungefar')},
  intakt_3m_sek:Number(f('intakt_3m_sek')),intakt_12m_sek:Number(f('intakt_12m_sek'))};
 if(!confirm('Spara den nya målbeskrivningen för '+pjNamn(psData.projekt.data)+'?\nDen ersätter den som gäller i dag. Zeus planerar sedan efter den nya, inom projektets budget.'))return;
 psSkickar=true;const b=form.querySelector('button');b.disabled=true;visa('');
 let fel='Det gick inte att bekräfta om målet sparades. Läs om sidan och kontrollera innan du sparar igen.';
 try{
  const {data,error}=await sb.rpc('zeus_malprofil_satt',{p_projekt:pid,p_framtid:framtid,p_gap:m.gap});
  if(error){if(/zeus_spärr/.test(String(error.message||'')))fel='Målet sparades inte. '+uhSparr(error);}
  else if(blMalprofilRad(data))fel='';
 }catch{}
 finally{psKlar(b);}
 if(fel)return visa(fel);
 psMalFel.delete(pid);toast('Målet är sparat.');
 const ruta=form.closest('details');if(ruta)ruta.open=false;
 if(aktuellRutt?.id==='projektsida'&&valtProjekt===pid&&!aktuellDetalj)await vyProjektsida(pid);
}
document.addEventListener('click',e=>{const b=e.target?.closest?.('[data-pj-paus]');if(b&&!b.disabled)pjPausa(b);});
document.addEventListener('input',e=>{const f=e.target?.closest?.('[data-ps-andra]');if(f)psUtkast.set(f.dataset.psAndra,e.target.value);});
document.addEventListener('submit',e=>{
 const a=e.target?.closest?.('[data-ps-andra]'),m=e.target?.closest?.('[data-ps-mal]');
 if(a){e.preventDefault();return psSkickaAndring(a);}
 if(m){e.preventDefault();return psSparaMal(m);}
});
BYGGDA.projekt=()=>vyProjekt();
