// ---------- v3: Zeus ----------
// Skissen Zeus, godkänd av Tobias 2026-12-24: cirkeldiagrammet med tre lägen (AI-modeller, Projekt och Roller), rutan med
// det valda, det som kommer härnäst och fältet Beställ eller fråga Zeus. Puls och rörliga linjer visas bara när något
// arbetar just nu (samma gräns som livssignalen, 36-sanning.js). Varje källa läses för sig: en källa som inte kunde läsas
// är okänd, aldrig noll. Den tidigare sidan (#cockpit, 60-cockpit.js) nås under Under huven, Bygge och granskning.
const ZN_VYER=[['m','AI-modeller','Modellerna Zeus använder'],['p','Projekt','Var projekten är'],['r','Roller','Vad rollerna gör']];
const ZN_DYGN=7,ZN_FONSTER_MS=ZN_DYGN*86400000,ZN_SIDA=1000,ZN_SIDOR=5,ZN_OVERLAPP_MS=30*60000;
// Noderna i skissens ordning. Geminis två vägar (AI Studio och Vertex EU) är en nod. En ny leverantör läggs sist.
const ZN_MODELLER=[['openai','OpenAI','O'],['moonshot','Moonshot','K'],['deepseek','DeepSeek','D'],['mistral','Mistral','M'],['jev','Jev','J'],['gemini','Gemini','G'],['xiaomi_mimo','Xiaomi MiMo','X'],['anthropic','Anthropic','A']];
const ZN_ROLLER={pm:'Produktledare',em:'Byggledare',utvecklare:'Utvecklare',qa:'Provare',granskare:'Granskare',drift:'Drift',ekonomi:'Ekonomi',supportagent:'Supportagent',supportchef:'Supportchef'};
const znFamilj=p=>/^gemini/.test(p)?'gemini':p;
const znFarg=id=>ckFarg(id==='gemini'?'gemini_aistudio':id);
let znVy='m',znData=null;
const znVal={m:null,p:null,r:null};

// ---- källorna ----
// Sju dygns rader ur en logg, sidvis. {rader, kapad}: kapad när taket nåddes, så att antalen sägs som "minst".
async function znLasSidor(fraga,giltig){
 const m=new Map();
 for(let i=0;i<ZN_SIDOR;i++){
  const {data,error}=await fraga().range(i*ZN_SIDA,(i+1)*ZN_SIDA-1);
  if(error||!Array.isArray(data)||!data.every(giltig))throw new Error('kunde inte läsas');
  for(const r of data)m.set(r.id,r);
  if(data.length<ZN_SIDA)return {rader:m,kapad:false};
 }
 return {rader:m,kapad:true};
}
const ZN_LOGG_STATUS=new Set(['reserverad','klar','fel','osaker']);
const znLoggOk=r=>!!r&&typeof r.id==='string'&&typeof r.provider==='string'&&typeof r.model==='string'&&ZN_LOGG_STATUS.has(r.status)&&Number.isFinite(Date.parse(r.created_at));
// Hela veckan läses högst var 5:e minut (09-lasrytm.js); däremellan läses bara den senaste halvtimmen och läggs ovanpå.
// En rad som hoppades över är inget arbete och läses inte.
let znLogg=null;
async function znLasLogg(nu=Date.now()){
 const las=fran=>znLasSidor(()=>sb.from('zeus_vaxel_log').select('id,provider,model,status,kostnad_sek,created_at').neq('status','hoppad')
  .gte('created_at',new Date(fran).toISOString()).lte('created_at',new Date(nu).toISOString()).order('created_at',{ascending:false}).order('id'),znLoggOk);
 if(!znLogg||nu-znLogg.tid>=LASRYTM.BAKGRUND_MS)znLogg={...await las(nu-ZN_FONSTER_MS),tid:nu};
 else for(const [id,r] of (await las(nu-ZN_OVERLAPP_MS)).rader)znLogg.rader.set(id,r);
 return {kapad:znLogg.kapad,rader:[...znLogg.rader.values()].filter(r=>nu-Date.parse(r.created_at)<ZN_FONSTER_MS)};
}
async function znLasRoller(nu=Date.now()){
 const {rader,kapad}=await znLasSidor(()=>sb.from(RK_TABELL).select(RK_KOLUMNER).gte('tid',new Date(nu-ZN_FONSTER_MS).toISOString())
  .order('tid',{ascending:false}).order('id',{ascending:false}),r=>Number.isInteger(r?.id));
 return {kapad,rader:[...rader.values()].filter(rkRadOk),oklara:[...rader.values()].filter(r=>!rkRadOk(r)).length};
}

// ---- modellen bakom diagrammen ----
const znBelopp=(sek,minst)=>(minst?'minst ':'')+(sek>0&&sek<1?'under 1 kr':krHel(sek));
function znModeller(d,nu=Date.now()){
 const per=new Map(),lev=d.lev.data||[];
 const post=id=>{if(!per.has(id))per.set(id,{id,rader:[],lev:[]});return per.get(id);};
 for(const [id] of ZN_MODELLER)post(id);
 for(const l of lev)post(znFamilj(l.id)).lev.push(l);
 for(const r of d.logg.data?.rader||[])post(znFamilj(r.provider)).rader.push(r);
 return [...per.values()].map(p=>{
  const kand=ZN_MODELLER.find(m=>m[0]===p.id),namn=kand?.[1]||p.lev[0]?.namn||p.id;
  const giltiga=p.rader.filter(r=>{const alder=nu-Date.parse(r.created_at);return alder>=0&&alder<ZN_FONSTER_MS;});
  // Växeln reserverar budget före nätanropet. Den här loggen har inget separat, auktoritativt transport-startkvitto.
  // Använd inte projektets livssignal eller en reservation för att gissa vilken modell som jobbar.
  const arbetar=false;
  const reserverad=!d.logg.fel&&!d.gammal&&giltiga.some(r=>r.status==='reserverad'&&nu-Date.parse(r.created_at)<LIVSSIGNAL_MAX_S*1000);
  const senast=giltiga.filter(r=>r.status==='klar').reduce((a,r)=>!a||Date.parse(r.created_at)>Date.parse(a.created_at)?r:a,null);
  const avslutade=giltiga.filter(r=>r.status!=='reserverad'),belopp=r=>IDAG_KOSTNAD_KLAR.has(r.status)&&r.kostnad_sek!==null&&r.kostnad_sek!==''?Number(r.kostnad_sek):NaN;
  const kanda=avslutade.map(belopp).filter(Number.isFinite),okand=!d.logg.data;
  const minst=!!d.logg.data?.kapad;
  const avstangd=p.lev.length>0&&p.lev.every(l=>l.aktiv===false);
  const okomplett='Okänt – ofullständig logg';
  return {id:p.id,namn,bokstav:kand?.[2]||namn.slice(0,1).toUpperCase(),farg:znFarg(p.id),arbetar,anvand:!!senast,
   senast:senast?Date.parse(senast.created_at):0,
   lage:okand?'Okänt':reserverad?'Reserverat – start ej bekräftad':senast?psTid(senast.created_at):minst?okomplett:avstangd?'Avstängd':'Inget bekräftat anrop på '+ZN_DYGN+' dagar',
   rader:[[minst?'Senast bekräftat i läst logg':'Senast bekräftat anrop',okand?'Okänt':senast?psTid(senast.created_at):minst?okomplett:'Inget de senaste '+ZN_DYGN+' dagarna'],
    ['Klara anrop, '+ZN_DYGN+' dagar',okand?'Okänt':(minst?'minst ':'')+giltiga.filter(r=>r.status==='klar').length],
    ['Kostnad, '+ZN_DYGN+' dagar',okand||(avslutade.length&&!kanda.length)?'Okänd':znBelopp(kanda.reduce((a,b)=>a+b,0),minst||kanda.length<avslutade.length)],
    ['Modeller',[...new Set(giltiga.map(r=>r.model))].join(', ')||p.lev.map(l=>/\(([^)]+)\)/.exec(l.namn)?.[1]).filter(Boolean).join(' och ')||namn]]};
 });
}
function znProjekt(d){
 return (d.projekt.data||[]).filter(p=>!arArkiverad(p)&&p.status!=='dödad'&&!pjZeusEgen(p)).map(p=>{
  const lr=lageRad(p.id,d.lage||null),steg=pjSteg(p,lr,d.drift.data),paus=p.status==='pausad',kant=lageKant(lr),dig=kant&&lageBehoverDig(lr);
  const arbetar=!paus&&!d.gammal&&!!d.jobb?.projekt.has(p.id),still=kant&&lr.lage==='blockerad';
  const lage=paus?'Pausad':arbetar?'Zeus arbetar nu':!kant?'Läget är okänt':dig?'Väntar på dig':still?'Står still':pjPublicerad(p.id,d.drift.data)?'Publicerad':lr.lage==='klar'?'Klar':'Väntar på Zeus';
  return {id:p.id,namn:pjNamn(p),steg,paus,arbetar,lage,varning:!paus&&!arbetar&&(dig||still),
   rader:[['Läge',lage],['Steg',steg<0?'Okänt':PJ_STEG[steg]],['Nästa steg',paus?'Inget så länge projektet är pausat':kant?pjKort(lr.nasta_steg)||'Inget':'Okänt'],
    ['Vem har nästa steg',paus?'Du, när du vill återuppta':dig?'Du':pjVantarPa(lr)]]};
 }).sort((a,b)=>a.namn.localeCompare(b.namn,'sv'));
}
// En nod per projekt och roll med minst en händelse de senaste sju dagarna. Zeus egna prov är inget projekt.
function znRoller(d){
 const projekt=new Map((d.projekt.data||[]).filter(p=>!pjZeusEgen(p)).map(p=>[p.id,{id:p.id,namn:pjNamn(p),roller:new Map()}]));
 for(const r of d.roller.data?.rader||[]){
  const p=projekt.get(r.projekt_id);if(!p)continue;
  const x=p.roller.get(r.roll)||{antal:0,senast:null};
  x.antal++;if(!x.senast||Date.parse(r.tid)>Date.parse(x.senast.tid))x.senast=r;
  p.roller.set(r.roll,x);
 }
 return [...projekt.values()].filter(p=>p.roller.size).map(p=>({id:p.id,namn:p.namn,roller:Object.keys(ZN_ROLLER).filter(k=>p.roller.has(k)).map(k=>{
  const x=p.roller.get(k),r=x.senast,hinder=r.status==='hinder';
  return {id:p.id+'.'+k,pid:p.id,namn:ZN_ROLLER[k],hinder,lage:hinder?'Hinder':(d.roller.data.kapad?'minst ':'')+x.antal+(x.antal===1?' händelse':' händelser'),
   rader:[['Projekt',p.namn],['Gjorde senast',pjKort(r.vad)],['Varför',pjKort(r.varfor)],['Nästa steg',r.nasta_steg?pjKort(r.nasta_steg):'Inget angivet'],['När',psTid(r.tid)]]};
 })})).sort((a,b)=>b.roller.length-a.roller.length||a.namn.localeCompare(b.namn,'sv'));
}

// ---- diagrammen ----
const znKnapp=(vy,x,klass,stil)=>'<button type="button" class="zn-nod '+klass+'" data-zn-nod="'+esc(vy+':'+x.id)+'" aria-pressed="'+(znVal[vy]===x.id)+'"'+(stil?' style="'+stil+'"':'')+'>';
const znText=(namn,lage,varning)=>'<span class="zn-text"><b>'+esc(namn)+'</b><span'+(varning?' class="varning"':'')+'>'+esc(lage)+'</span></span>';
const znHub=(klass,text,arbetar)=>'<div class="zn-hub '+klass+(arbetar?' arbetar':'')+'"><b>ZEUS</b>'+(text?'<span>'+esc(text)+'</span>':'')+'</div>';
const znLinjer=(hojd,linjer)=>'<svg aria-hidden="true" viewBox="0 0 1000 '+hojd+'" preserveAspectRatio="none">'+linjer.join('')+'</svg>';
const znLinje=(x1,y1,x2,y2,klass,farg)=>'<line x1="'+x1+'" y1="'+y1+'" x2="'+x2+'" y2="'+y2+'"'+(klass?' class="'+klass+'"':'')+(farg?' style="stroke:'+farg+'"':'')+' vector-effect="non-scaling-stroke"></line>';
function znModellerHtml(d,lista){
 const n=lista.filter(m=>m.arbetar).length;
 const pos=lista.map((m,i)=>{const t=-Math.PI/2+2*Math.PI*i/lista.length;return [50+38*Math.cos(t),292+226*Math.sin(t)].map(v=>Math.round(v*10)/10);});
 return '<div class="zn-yta">'+znLinjer(640,lista.map((m,i)=>znLinje(500,310,pos[i][0]*10,pos[i][1],m.arbetar?'arbetar':m.anvand?'':'vilar',m.farg)))
  +znHub('stor',d.logg.fel||d.gammal?'Okänt vem som arbetar':n?n+(n===1?' modell arbetar':' modeller arbetar'):'Aktiva modeller kan inte verifieras',n>0)
  +lista.map((m,i)=>znKnapp('m',m,m.arbetar?'arbetar':'','left:'+pos[i][0]+'%;top:'+pos[i][1]+'px;--farg:'+m.farg)+'<span class="zn-cirkel" aria-hidden="true">'+esc(m.bokstav)+'</span>'+znText(m.namn,m.lage)+'</button>').join('')+'</div>';
}
function znProjektHtml(d,lista){
 const nod=p=>znKnapp('p',p,'zn-projekt'+(p.arbetar?' arbetar':''),'--farg:'+(p.varning?'var(--zn-varning)':p.paus?'var(--dampad)':'var(--zn-ok)')+';--andel:'+(p.steg<0?0:Math.round(p.steg*100/3))+'%')
  +'<span class="zn-ring" aria-hidden="true"><span>'+esc(p.namn.slice(0,1).toUpperCase())+'</span></span>'+znText(p.namn,p.lage,p.varning)+'</button>';
 const okanda=lista.filter(p=>p.steg<0);
 return '<div class="zn-yta zn-kolumner">'+znHub('mellan','',lista.some(p=>p.arbetar))
  +PJ_STEG.map((s,i)=>{const har=lista.filter(p=>p.steg===i);return '<section><h2>'+s+'</h2>'+(har.length?har.map(nod).join(''):'<span class="zn-tom">Inget projekt här</span>')+'</section>';}).join('')
  +(okanda.length?'<section class="zn-okanda"><h2>Steget är okänt</h2>'+okanda.map(nod).join('')+'</section>':'')+'</div>';
}
// Projekten läggs växelvis till vänster och höger om Zeus, med rollerna utanför. Höjden följer den längre sidan.
function znRollerHtml(d,lista){
 const plats=p=>Math.max(p.roller.length*150,240),sidor=[lista.filter((_,i)=>i%2===0),lista.filter((_,i)=>i%2===1)];
 const summa=s=>s.reduce((a,p)=>a+plats(p),0),hojd=Math.max(640,...sidor.map(summa)),mitt=hojd/2-10,linjer=[],noder=[];
 sidor.forEach((s,sida)=>{
  const luft=(hojd-summa(s))/Math.max(1,s.length),hx=sida?70:30,rx=sida?88:12;let topp=0;
  for(const p of s){
   const h=plats(p)+luft,y=topp+h/2-10,n=p.roller.length,steg=n<2?0:Math.min(n===2?240:200,(h-90)/(n-1));topp+=h;
   linjer.push(znLinje(500,mitt,hx*10,y));
   noder.push('<div class="zn-projektnav" style="left:'+hx+'%;top:'+y+'px"><span aria-hidden="true">'+esc(p.namn.slice(0,1).toUpperCase())+'</span><b>'+esc(p.namn)+'</b></div>');
   p.roller.forEach((r,i)=>{
    const ry=Math.round(y+(i-(n-1)/2)*steg);
    linjer.push(znLinje(hx*10,y,rx*10,ry,'svag'));
    noder.push(znKnapp('r',r,'zn-roll','left:'+rx+'%;top:'+ry+'px;--farg:'+(r.hinder?'var(--zn-varning)':'var(--accent)'))+'<span class="zn-cirkel" aria-hidden="true">'+esc(r.namn.slice(0,1))+'</span>'+znText(r.namn,r.lage,r.hinder)+'</button>');
   });
  }
 });
 return '<div class="zn-yta" style="height:'+hojd+'px">'+znLinjer(hojd,linjer)+znHub('liten','',false).replace('<div ','<div style="top:'+mitt+'px" ')+noder.join('')+'</div>';
}
// Det läget visar: {karta, val, not}. val är noden som är vald (eller den första), not det som inte kunde läsas.
function znBild(d){
 const fel=t=>'<p role="alert">'+t+'</p>',tomt=t=>'<div class="zn-yta zn-tomt"><p>'+t+'</p></div>';
 if(znVy==='m'){
  const l=znModeller(d);
  if(!l.some(m=>m.id===znVal.m))znVal.m=[...l].sort((a,b)=>b.senast-a.senast)[0].id;
  return {karta:znModellerHtml(d,l),val:l.find(m=>m.id===znVal.m),not:(d.logg.fel?fel(d.logg.data?'Anropen kunde inte läsas nu. Siffrorna är från '+esc(psTid(new Date(d.logg.tid).toISOString()))+'.':'Anropen kunde inte läsas. Vad modellerna gör är okänt.'):'')
   +(d.lev.fel?fel('Listan över modeller kunde inte läsas, så en modell kan saknas.'):'')};
 }
 if(d.projekt.fel)return {karta:tomt('Projekten kunde inte läsas.'),val:null,not:fel('Projekten kunde inte läsas. Var de är är okänt.')};
 if(znVy==='p'){
  const l=znProjekt(d);
  if(!l.some(p=>p.id===znVal.p))znVal.p=(l.find(p=>p.varning)||l.find(p=>!p.paus)||l[0])?.id||null;
  return {karta:znProjektHtml(d,l),val:l.find(p=>p.id===znVal.p)||null,pid:znVal.p,
   not:(d.lage?'':fel('Projektens läge kunde inte läsas.'))+(d.drift.fel?fel('Vilka produkter som är publicerade kunde inte läsas.'):'')+(!d.jobb||d.jobb.fel||d.jobb.signalFel?fel('Om Zeus arbetar i ett projekt just nu är okänt.'):'')};
 }
 if(d.roller.fel)return {karta:tomt('Rollernas logg kunde inte läsas.'),val:null,not:fel('Rollernas logg kunde inte läsas. Vad de gör är okänt.')};
 const l=znRoller(d),alla=l.flatMap(p=>p.roller);
 if(!alla.some(r=>r.id===znVal.r))znVal.r=(alla.find(r=>r.hinder)||alla[0])?.id||null;
 const val=alla.find(r=>r.id===znVal.r)||null;
 return {karta:l.length?znRollerHtml(d,l):tomt('Ingen roll har varit aktiv de senaste '+ZN_DYGN+' dagarna.'),val,pid:val?.pid,
  not:d.roller.data.oklara?'<p role="status">'+d.roller.data.oklara+(d.roller.data.oklara===1?' händelse':' händelser')+' i loggen kunde inte tolkas och visas inte.</p>':''};
}
// En tjänsteadress visar var tjänsten finns, inte att senaste version eller flöde har provats.
function znKundProvHtml(b,d){
 if(znVy!=='p'||!b.pid||d?.projekt?.fel||!Array.isArray(d?.projekt?.data))return '';
 const projekt=d.projekt.data.find(p=>p.id===b.pid);
 if(!projekt)return '';
 const drift=projekt.slug==='elpriskollen'&&!d.gammal&&!d.drift?.fel&&Array.isArray(d.drift?.data)
  &&d.drift.data.some(r=>r?.project_id===b.pid&&typeof r.publicerad_at==='string'&&Number.isFinite(Date.parse(r.publicerad_at))&&/^https:\/\/zeus-elpriskollen\.vercel\.app\/?$/.test(r.url??''));
 return '<section aria-label="Det kunden ser"><h3>Det kunden ser</h3>'+(drift?'<p><a href="https://zeus-elpriskollen.vercel.app/" target="_blank" rel="noopener noreferrer">Öppna tjänsten</a></p>':'')+'<p>Aktuell kundversion ej verifierad.</p></section>'
  +'<section aria-label="Det som testas"><h3>Det som testas</h3><p>Inget verifierat testkvitto i den här vyn.</p></section>';
}
function znInfoHtml(b){
 return (znData?.gammal?znData.laser?'<p role="status">Läser in det senaste. Vad som pågår nu är inte känt än.</p>':'<p role="alert">Sidan har inte kunnat uppdateras sedan '+esc(psTid(new Date(znData.tid).toISOString()))+'. Vad som pågår nu är okänt.</p>':'')+b.not+(b.val?'<h2>'+esc(b.val.namn)+'</h2><dl>'+b.val.rader.map(([k,v])=>'<div><dt>'+esc(k)+'</dt><dd>'+esc(v)+'</dd></div>').join('')+'</dl>'
  +(b.pid?'<a href="#projektsida/'+esc(b.pid)+'">Öppna projektet</a>':'')+znKundProvHtml(b,znData):'');
}
// Det som lagas först: hälsans röda regler, med samma ord och i samma ordning som på Idag. Sedan backloggens pågående och ej påbörjade.
function znNastaHtml(d){
 const regler=d.kalla&&!d.kalla.reserv&&Array.isArray(d.kalla.halsa?.regler)?d.kalla.halsa.regler:null;
 const fel=(regler||[]).filter(r=>r.lage==='rott').sort((a,b)=>(Date.parse(b.sedan||'')||0)-(Date.parse(a.sedan||'')||0))
  .map(r=>{const s=idagDatum(r.sedan);return ['Laga: '+(Object.hasOwn(IDAG_REGLER,r.regel)?IDAG_REGLER[r.regel]:r.rubrik||r.regel),'Claude ansvarar.'+(s?' Sedan '+s+'.':'')];});
 const plan=(d.plan.data||[]).filter(r=>['pagar','ej_paborjad'].includes(r.lage)).sort((a,b)=>(a.lage==='pagar'?0:1)-(b.lage==='pagar'?0:1)||a.ordning-b.ordning)
  .map(r=>[r.sak,r.lage==='pagar'?'Pågår.':r.nasta||'Inte påbörjat.']);
 const lista=[...fel,...plan].slice(0,3);
 return '<div class="zn-rubrikrad"><h2>Kommer härnäst för Zeus</h2><a href="#planer">Hela planen</a></div>'
  +(regler?'':'<p role="alert">Zeus hälsa kunde inte läsas, så fel som ska lagas kan saknas här.</p>')+(d.plan.fel?'<p role="alert">Planen kunde inte läsas.</p>':'')
  +(lista.length?'<ol>'+lista.map(([rubrik,text],i)=>'<li><b>'+(i+1)+'. '+esc(rubrik)+'</b><br>'+esc(text)+'</li>').join('')+'</ol>':regler&&!d.plan.fel?'<p>Inget är planerat.</p>':'');
}

// ---- Beställ eller fråga Zeus ----
// En fråga och en beställning är olika saker med olika kostnad, så Skicka frågar vilket det är. Frågan går samma väg som
// Fråga Zeus (57) och beställningen samma väg som formuläret på Hem (58), med samma kontroller.
const znF={text:'',lage:'skriv',valda:[],katalog:null,svar:null,not:''};
function znFormHtml(){
 const f=znF,upptagen=f.lage==='skickar',av=upptagen?' disabled':'';
 let h='<form data-zn-form><div><label for="znText">Beställ eller fråga Zeus</label><input id="znText" type="text" maxlength="4000" autocomplete="off" placeholder="Skriv vad du vill ha gjort" value="'+esc(f.text)+'"'+av+'></div>'
  +'<button type="submit"'+av+'>'+(upptagen?'Skickar…':'Skicka')+'</button></form>';
 if(f.lage==='val')h+='<div class="zn-val" role="group" aria-label="Vad ska Zeus göra?"><button type="button" data-zn-gor="fraga">Svara på frågan</button><span>Kostar under 1 kr. Inget arbete startas.</span>'
  +'<button type="button" data-zn-gor="bestall">Beställ arbetet</button><span>Zeus expertråd bedömer beställningen först. Inget byggs utan ditt ja.</span></div>';
 if(f.lage==='bestall'){
  const skills=f.katalog?.data?utvTillgangligaSkills(f.katalog.data).sort((a,b)=>a.namn.localeCompare(b.namn,'sv')):null;
  h+='<div class="zn-bestall" role="group" aria-label="Beställning">'+(!f.katalog?'<p role="status">Läser experterna…</p>'
   :!skills?'<p role="alert">Experterna kunde inte läsas, så inget kan beställas just nu.</p>'
   :!skills.length?'<p>Ingen expert finns tillgänglig, så inget kan beställas just nu.</p>'
   :hemBestallOsaker?'<p role="alert">Förra beställningen kunde inte bekräftas. Kontrollera under <a href="#bygguppdrag">Bygguppdrag</a> om den finns innan du skickar en till.</p><button type="button" data-hem-kontrollerat="bestall">Jag har kontrollerat</button>'
   :'<fieldset><legend>Vem ska bedöma beställningen? Välj minst en.</legend>'+skills.map(s=>'<label title="'+esc(s.beskrivning)+'"><input type="checkbox" data-zn-expert value="'+esc(s.id)+'"'+(f.valda.includes(s.id)?' checked':'')+'> '+esc(s.namn)+'</label>').join('')+'</fieldset>'
    +'<p>Bedömningen betalas ur Zeus budget.</p><button type="button" data-zn-gor="skicka">Skicka beställningen</button>')
   +'<button type="button" data-zn-gor="avbryt">Avbryt</button></div>';
 }
 return h+'<p class="zn-not" role="status">'+f.not+'</p>'+(f.svar?'<article class="zn-svar"><p><b>Du frågade:</b> '+esc(f.svar.fraga)+'</p><div>'+esc(f.svar.answer)+'</div><p><small>Kostade '+esc(kr(f.svar.cost_sek))+'. <a href="#fraga">Alla svar</a></small></p></article>':'');
}
function znFormRita(fokus){
 const el=$('znForm');if(!el||aktuellRutt?.id!=='zeus-nu')return;
 el.innerHTML=znFormHtml();el.znHtml=null;
 if(fokus)el.querySelector?.(fokus)?.focus?.({preventScroll:true});
}
function znFormSkicka(){
 if(znF.lage==='skickar')return;
 znF.text=String($('znText')?.value??znF.text);
 const n=[...znF.text.trim()].length;
 if(n<10){znF.lage='skriv';znF.not='Skriv minst 10 tecken.';return znFormRita('#znText');}
 znF.lage='val';znF.not='';znFormRita('[data-zn-gor="fraga"]');
}
async function znGor(vad){
 const f=znF,text=f.text.trim();
 if(f.lage==='skickar')return;
 if(vad==='avbryt'){f.lage='skriv';f.not='';return znFormRita('#znText');}
 if(vad==='fraga'){
  f.lage='skickar';f.not='Zeus svarar…';znFormRita();
  try{f.svar=await fragaStall(text,Object.keys(FRAGA_KONTEXTER));f.text='';f.not='';}
  catch(e){f.not='Zeus kunde inte svara: '+esc(String(e?.message||'okänt fel').slice(0,300))+'. Texten finns kvar.';}
  f.lage='skriv';return znFormRita('#znText');
 }
 if(vad==='bestall'){
  f.lage='bestall';f.not='';f.katalog=null;znFormRita();
  f.katalog=await las(()=>lasVy('zeus_rad_katalog',UTV_V3.radKatalog,q=>q));
  if(f.lage==='bestall')znFormRita('[data-zn-expert],[data-zn-gor="avbryt"]');
  return;
 }
 if(vad!=='skicka')return;
 // En annan beställning är på väg eller gick inte att bekräfta: säg varför inget händer.
 if(hemBestallOsaker||hemUpptagen.has('bestall')){f.not=hemBestallOsaker?'Inget skickades. Kontrollera den förra beställningen först.':'Inget skickades. En annan beställning är på väg, vänta tills den är klar.';return znFormRita('[data-hem-kontrollerat],[data-zn-gor="skicka"]');}
 if([...text].length<10){f.not='Skriv minst 10 tecken.';return znFormRita('#znText');}
 const tillatna=new Set(utvTillgangligaSkills(f.katalog?.data||[]).map(s=>s.id)),rad=text.split(/\n|(?<=[.!?]) /)[0].trim();
 const args={p_titel:[...(rad.length>=3?rad:text)].slice(0,200).join(''),p_fraga:text,p_skills:f.valda.filter(id=>tillatna.has(id))};
 if(!utvGiltig(UTV_V3.skapaArgs,args)){f.not='Välj en till åtta experter. Inget skickades.';return znFormRita('[data-zn-expert]');}
 hemUpptagen.add('bestall');f.lage='skickar';f.not='Skickar beställningen…';znFormRita();
 let skapad=false;
 try{skapad=await bestallningSkicka(args);}finally{hemUpptagen.delete('bestall');}
 if(skapad){f.lage='skriv';f.text='';f.valda=[];f.not='Beställningen är skickad. Följ den under <a href="#bygguppdrag">Bygguppdrag</a>.';znFormRita('#znText');}
 else{f.lage='bestall';f.not='Beställningen kunde inte bekräftas.';znFormRita('[data-hem-kontrollerat]');}
}

// ---- sidan ----
// Varje del skrivs bara när den har ändrats, så att pulsen, fokus och rullningen inte störs av omläsningen.
function znSkriv(id,html){
 const el=$(id);if(!el||el.znHtml===html)return;
 const a=document.activeElement,nyckel=el.contains?.(a)?a.dataset?.znNod:null,lank=el.contains?.(a)&&a.tagName==='A'?a.getAttribute('href'):null;
 el.innerHTML=html;el.znHtml=html;
 (nyckel?[...el.querySelectorAll('[data-zn-nod]')].find(x=>x.dataset.znNod===nyckel):lank?[...el.querySelectorAll('a')].find(x=>x.getAttribute('href')===lank):null)?.focus?.({preventScroll:true});
}
function znRita(helt=false){
 const vy=$('vy'),b=znBild(znData);
 $('vyRubrik').textContent=ZN_VYER.find(v=>v[0]===znVy)[2];
 const ny=helt||!$('znKarta');
 if(ny)vy.innerHTML='<div class="zn"><div class="zn-byt" role="group" aria-label="Visa i diagrammet">'+ZN_VYER.map(([id,namn])=>'<button type="button" data-zn-vy="'+id+'">'+namn+'</button>').join('')+'</div>'
  +'<div class="zn-tva"><div class="zn-karta" id="znKarta"></div><aside class="zn-info" id="znInfo" aria-live="polite"></aside></div>'
  +'<section class="zn-nasta" id="znNasta" aria-label="Kommer härnäst för Zeus"></section><div class="zn-form" id="znForm" data-las-om>'+znFormHtml()+'</div></div>';
 for(const k of vy.querySelectorAll?.('[data-zn-vy]')||[])k.setAttribute('aria-pressed',String(k.dataset.znVy===znVy));
 znSkriv('znKarta',b.karta);znSkriv('znInfo',znInfoHtml(b));znSkriv('znNasta',znNastaHtml(znData));
 if(ny)znRulla();
}
// På en smal skärm rullas diagrammet i sidled. Det börjar med den valda noden i mitten.
function znRulla(){
 const k=$('znKarta'),nod=k?.querySelector?.('[aria-pressed="true"]');
 if(nod&&k.scrollWidth>k.clientWidth)k.scrollLeft+=nod.getBoundingClientRect().left+nod.offsetWidth/2-k.getBoundingClientRect().left-k.clientWidth/2;
}
async function vyZeusNu(){
 const nr=sekvNy('zeus-nu'),aktuell=()=>sekvAktuell('zeus-nu',nr)&&aktuellRutt?.id==='zeus-nu';
 // Vid återkomst visas det senast lästa direkt, med rätt formulär.
 if(znData&&!$('znForm')?.contains?.(document.activeElement)&&!$('znKarta')?.znHtml){
  if(farskInaktuell('zeus-nu')){znData.gammal=true;znData.laser=true;farskStampla('zeus-nu-start');}
  znRita(true);
 }
 const [logg,lev,projekt,lage,drift,roller,jobb,kalla,plan]=await Promise.all([las(()=>znLasLogg()),las(()=>lasVy('zeus_providers',CK_SCHEMAS.lev,q=>q.order('id'))),pfLasProjekt(),lasProjektLage(),pjLasDrift(),
  las(()=>znLasRoller()),lasJobbLage(),lasAgarlage(),las(()=>lasVy('zeus_arbetslage',UTV_V3.arbetslage,q=>q.in('lage',['pagar','ej_paborjad']).order('ordning').limit(20)))]);
 if(!aktuell())return;
 // Anropen är grunden för pulsen: vid läsfel visas de senast lästa siffrorna med sin tid, utan rörelse.
 const l=logg.fel&&znData?.logg.data?{fel:logg.fel,data:znData.logg.data,tid:znData.logg.tid}:{...logg,tid:Date.now()};
 znData={logg:l,lev,projekt,lage,drift,roller,jobb,kalla,plan,tid:Date.now(),gammal:false};
 farskStampla('zeus-nu');
 znRita();
}
// Klockan (36): när läsningen har stannat vet vi inte vad som pågår, och då stannar pulsen.
function znTick(nu){
 // Medan sidan läser efter en återkomst står det att den läser; först när läsningen dröjer sägs att den inte lyckats.
 if(znData?.laser&&!farskInaktuell('zeus-nu-start',nu)){return;}
 if(znData?.laser){znData.laser=false;return znRita();}
 if(!znData||znData.gammal||aktuellRutt?.id!=='zeus-nu'||!$('znKarta')||!farskInaktuell('zeus-nu',nu))return;
 znData.gammal=true;znRita();
}
document.addEventListener('click',e=>{
 const t=e.target?.closest?.('[data-zn-vy],[data-zn-nod],[data-zn-gor]');if(!t)return;
 if(t.dataset.znGor)return void znGor(t.dataset.znGor);
 if(!znData)return;
 if(t.dataset.znVy){znVy=t.dataset.znVy;znRita();return znRulla();}
 const i=t.dataset.znNod.indexOf(':');znVal[t.dataset.znNod.slice(0,i)]=t.dataset.znNod.slice(i+1);znRita();
});
document.addEventListener('input',e=>{if(e.target?.id==='znText')znF.text=e.target.value;});
document.addEventListener('change',e=>{const t=e.target;if(t?.matches?.('[data-zn-expert]'))znF.valda=t.checked?[...new Set([...znF.valda,t.value])]:znF.valda.filter(x=>x!==t.value);});
document.addEventListener('submit',e=>{if(!e.target?.matches?.('[data-zn-form]'))return;e.preventDefault();znFormSkicka();});
