// ---------- v3: Idag, beslutskorten ----------
// Tobias 2026-12-24 (förenklad brygga, skissen Idag): beslut besvaras med Ja eller Nej direkt på kortet. Varje beslut ur
// vantarBild (41c) blir ett kort med plats, fråga, vad Ja och Nej betyder och rådet. Svaret går samma väg och genom
// samma spärrar som i Beslutskön: ägarfrågor med beslutHinder/beslutSkicka (41), produktförslag med pfoGodkannHinder och
// zeus_produktforslag_svara (67), agentens godkännande med levGodkSkicka (58), eskaleringar med zeus_eskalering_svara (46).
// Ett bygggodkännande har sitt formulär på kortet (58, levBeslutKropp). Det som görs någon annanstans (idé, leveranssteg, budget, PR, ärende) har
// inga svarsknappar utan en länk dit svaret ges. En databasändring besvaras som en ägarfråga (scripts/agent_aktivitet.py ställer
// den när ändringen har en förklaring i docs/zeus/driftfragor/). Utan förklaring finns bara raden Drift-ja, utan knappar.
// Ångra: ett svar skickas först efter IDAG_ANGRA_MS. Lämnas sidan eller fliken innan dess skickas det direkt, så att ett
// svar aldrig försvinner tyst. Databasen kan inte ta tillbaka ett sparat svar, så efter det finns ingen Ångra.
// Inte nu fäller bara ihop kortet till i morgon i den här webbläsaren. Frågan är obesvarad och räknas fortfarande.
const IDAG_ANGRA_MS=10000,IDAG_INTE_NU='zeus.idag.intenu';
let idagData=null; // {kalla,b,tak,fib,lev,planer}: senaste läsningen, så att kortet kan ritas om utan en ny läsning
const idagSvar=new Map(),idagUtkast=new Map(),idagFel=new Map(); // per kort: svar på väg, kommentar, senaste fel
const IDAG_EJ_SPARAT='Svaret kunde inte bekräftas. Uppdatera sidan och kontrollera frågan innan du svarar igen.';
// Styrelsens domsord (41, BESLUT_DOM) som råd när frågan saknar en egen rekommendation.
const IDAG_DOM={'KÖR':'Kör.','ÄNDRA':'Ändra.','VÄNTA':'Vänta.','STOPPA':'Stoppa.'};
const idagDagSlut=(nu=Date.now())=>{const d=new Date(nu);d.setHours(24,0,0,0);return d.getTime();};
function idagInteNuLas(nu=Date.now()){
 try{const o=JSON.parse(localStorage.getItem(IDAG_INTE_NU)||'{}');return Object.fromEntries(Object.entries(o&&typeof o==='object'?o:{}).filter(([,t])=>Number(t)>nu));}catch{return {};}
}
function idagInteNuSatt(id,pa){
 const o=idagInteNuLas();
 if(pa)o[id]=idagDagSlut();else delete o[id];
 try{localStorage.setItem(IDAG_INTE_NU,JSON.stringify(o));return true;}catch{return false;}
}
// Ren funktion: en rad ur vantarBild in, kortets innehåll ut. skicka(svar,kommentar,stanna,visa) finns bara när frågan går
// att besvara här och ger tom text eller felet. hinder(svar,kommentar,stanna) ger tom text eller varför svaret inte går.
function idagKort(r,d=idagData){
 const projekt=r.projekt||(r.niva==='projekt'?'Projekt':'Zeus'),koId=/^ko-(.+)$/.exec(r.id)?.[1];
 const ko=koId?beslutRader.find(x=>x.id===koId):null;
 if(r.kalla==='Drift-ja'){
  const nr=(/^drift-(\d+)$/.exec(r.id)||[])[1]||'';
  if(r.svar)return {plats:'Zeus',fraga:'Ändring '+nr+': du har svarat '+(r.svar==='ja'?'Ja':'Nej'),varfor:'Svaret är sparat. Kortet försvinner när Zeus har läst in det.',lankar:[]};
  return {plats:'Zeus',fraga:'Ska ändring '+nr+' slås på i Zeus databas?',ja:'Ändringen slås på i Zeus databas.',nej:'Inget ändras.',
   rad:'Be Claude förklara ändringen innan du svarar.',gor:'Kortet har inga svarsknappar. Svara Claude i chatten: ”Ja till ändring '+nr+'” eller ”Nej till ändring '+nr+'”.',lankar:r.lankar.map(l=>({...l,text:'Visa på GitHub'}))};
 }
 if(ko&&ko.kalla==='agarbeslut'){
  const vid=beslutVid.get(koId)||{},k=beslutKlartext(ko,vid.rad),baslinje=beslutBaslinje.has(koId)&&!beslutRapportLast.has(koId);
  const s=beslutSammanfattning(k.varfor),belopp=ko.belopp_sek!=null?'Belopp: '+kr(ko.belopp_sek)+'.':'';
  // En byggplan visas som bild bredvid den plan som gäller i dag (52d), så att det syns vad ett Ja stoppar.
  const plan=vid.byggplan?planBeslut(d?.planer?.get(vid.rad?.project_id),vid.rad?.byggplan_id):null;
  return {plats:projekt,fraga:k.rubrik,varfor:[s.kort,belopp].filter(Boolean).join(' '),bild:plan?.bild||'',ja:plan?.foljd?.ja||k.ja,nej:plan?.foljd?.nej||k.nej,rad:k.rek||IDAG_DOM[s.dom]||'',helText:vid.detaljer||'',kommentar:'Kommentar (valfri)',detaljId:koId,stanna:beslutStanna.has(koId),rapportId:baslinje?koId:'',
   jaStopp:baslinje?'Läs hela rapporten innan du svarar Ja.':beslutOlast.has(koId)?'Hela frågan kunde inte läsas, så Ja är spärrat. Uppdatera sidan.':'',
   varning:(svar,text)=>beslutPlanVarning(koId,svar,text)?BESLUT_PLAN_VARNING:'',
   hinder:(svar,text,stanna)=>beslutHinder(koId,svar,text,stanna),skicka:(svar,text,stanna,visa)=>beslutSkicka(koId,svar,text,stanna,visa),kvitto:vid.rad?.fragat_av==='driftfraga'?svar=>svar==='ja'?'Ja sparat. Claude installerar ändringen, men inte direkt.':'Nej sparat. Inget ändras.':beslutKvitto};
 }
 if(ko&&ko.kalla==='produktforslag'){
  const lank={text:'Läs hela förslaget',url:UUID_RE.test(ko.project_id||'')?'#projekt/'+ko.project_id+'/forslag':'#projekt'},x=d?.fib?.poster?.get(koId);
  const kort={plats:projekt,fraga:'Ska Zeus gå vidare med '+String(ko.rubrik||'produktförslaget').replace(/^P/,'p')+'?',varfor:beslutSammanfattning(ktStada(ko.beskrivning)).kort,
   ja:'Förslaget låses och Zeus gör en byggplan.'+(ko.belopp_sek!=null?' Beräknad kostnad: '+krHel(ko.belopp_sek)+'.':''),nej:'Zeus lägger inget nytt förslag för projektet.',lankar:[lank]};
  if(!x)return {...kort,gor:'Hela förslaget kunde inte läsas här. Läs och svara på förslagets egen sida.'};
  const hinder=()=>pfoGodkannHinder(x.f,x.obesvarade);
  return {...kort,kommentar:'Vad ska ändras?',andra:true,jaStopp:hinder(),
   hinder:(svar,text)=>svar==='ja'?hinder():svar==='andra'&&String(text||'').length<3?'Skriv vad som ska ändras (minst 3 tecken). Inget svar skickades.':'',
   skicka:async(svar,text)=>(await pfoRpc('zeus_produktforslag_svara',{p_forslag:koId,p_svar:{ja:'godkann',nej:'nej',andra:'andra'}[svar],p_kommentar:text},PFO_V3.svaraArgs,PFO_V3.svaraSvar)).fel||'',
   kvitto:svar=>({ja:'Förslaget är godkänt.',nej:'Du sa nej till förslaget.',andra:'Zeus har fått din ändring.'+pfoAndraVantar(x.obesvarade)})[svar]};
 }
 if(ko&&ko.kalla==='godkannande')return {plats:projekt,fraga:ktStada(ko.rubrik)||ko.rubrik,varfor:beslutSammanfattning(ktStada(ko.beskrivning)).kort,ja:'Agenten får göra det här.',nej:'Agenten får inte göra det.',detaljId:koId,
  hinder:()=>UUID_RE.test(koId)?'':'Frågan saknar ett giltigt id. Inget svar skickades.',skicka:async svar=>await levGodkSkicka(koId,svar==='ja'?'approved':'rejected')?'':IDAG_EJ_SPARAT,kvitto:svar=>svar==='ja'?'Godkänt.':'Avslaget.'};
 const best=ko&&ko.kalla==='bestallning'?d?.lev?.bestallning?.data?.find(x=>x.bestallning_id===koId):null;
 if(best)return {plats:projekt,fraga:'Ska Zeus bygga ”'+(best.titel||'beställningen')+'”?',varfor:'Bygget startar först när du har godkänt exakt den här versionen och satt en budget.',version:(best.bedomning_id||'')+'|'+(best.sha||'')+'|'+(best.ronder??''),form:levBeslutKropp(ko)
  // Samma formulär som under Bygguppdrag, med Ja och Nej i vardagsord. Versionens kontrollsumma döljs (13-toppmeny.css).
  .replace('Godkänn exakt version','Ja, godkänn och sätt en budget').replace('Ändra och starta ny granskningsrond','Be om en ändring').replace('Stoppa beställningen','Nej, stoppa beställningen')};
 const e=ko&&ko.kalla==='eskalering'?d?.lev?.eskalering?.data?.find(x=>x.eskalering_id===koId):null;
 if(e)return {plats:projekt,fraga:'Ska Zeus fortsätta med ”'+e.titel+'”?',varfor:UTV_ESK[e.kod]||'',ja:'Zeus fortsätter enligt reglerna.',nej:'Beställningen stoppas för gott.',detaljId:koId,hinder:()=>'',
  skicka:async svar=>{const s=svar==='ja'?'fortsatt':'stoppa',args={p_id:koId,p_svar:s,p_kommentar:null};
   if(!utvGiltig(UTV_V3.eskArgs,args))return 'Svaret följer inte kontraktet. Inget skickades.';
   const {data,error}=await sb.rpc('zeus_eskalering_svara',args);
   return error||!schemaCheck(UTV_V3.eskSvar,data)||data.eskalering_id!==koId||data.svar!==s?IDAG_EJ_SPARAT:'';},kvitto:svar=>svar==='ja'?'Zeus fortsätter.':'Beställningen är stoppad.'};
 if(ko&&['bestallning','eskalering'].includes(ko.kalla))return {plats:projekt,fraga:ko.rubrik,gor:'Hela frågan kunde inte läsas, så den går inte att besvara nu. Uppdatera sidan.'};
 const k=vantarKlartext(r),lankar=r.lankar.filter(l=>l.url!=='#idag');
 // En länk hit från Idag leder ingenstans. Finns ingen annan plats går frågan inte att besvara här, och det sägs.
 return {plats:projekt,fraga:k.rubrik,varfor:k.varfor,ja:r.ja,nej:r.nej,gor:lankar.length||!r.lankar.length?'Så svarar du: '+(k.gor||r.gor):'Frågan går inte att besvara här nu. Uppdatera sidan, eller be Claude om hjälp.',lankar};
}
const IDAG_SVAR_TEXT={ja:'Du svarade Ja.',nej:'Du svarade Nej.',andra:'Du bad om en ändring.'};
function idagKortHtml(r,inteNu=idagInteNuLas()){
 const k=idagKort(r),id=esc(r.id),p=idagSvar.get(r.id),fel=idagFel.get(r.id),utkast=idagUtkast.get(r.id)||'';
 const knapp=(vad,text,klass,extra='')=>'<button type="button" class="'+klass+'" data-idag-gor="'+vad+'" data-idag-fokus="'+vad+'-'+id+'"'+extra+'>'+text+'</button>';
 const topp='<article class="idag-kort" data-idag-kort="'+id+'" aria-labelledby="idagFraga-'+id+'"><div class="idag-plats">'+esc(k.plats)+'</div><h2 id="idagFraga-'+id+'">'+esc(k.fraga||r.rubrik||'Fråga utan rubrik')+'</h2>';
 const slut=h=>topp+'<div class="idag-efter" role="status">'+h+'</div></article>';
 if(p)return slut('<span>'+IDAG_SVAR_TEXT[p.svar]+' '+esc(p.lage==='vantar'?'Skickas om tio sekunder.':p.text||'Sparar…')+'</span>'+(p.lage==='vantar'?knapp('angra','Ångra','idag-angra'):''));
 if(inteNu[r.id])return slut('<span>Ligger kvar till i morgon.</span>'+knapp('angra','Ångra','idag-angra'));
 // Utan svarsknappar står det Om ja och Om nej i dämpad text: ett färgat Ja såg ut som en knapp (Tobias 2026-12-25).
 const rad=(klass,ord,text)=>text?'<b class="'+klass+'">'+ord+'</b><span>'+esc(text)+'</span>':'';
 const lank=l=>'<a class="idag-lank" href="'+esc(l.url)+'"'+(/^https:/.test(l.url)?' target="_blank" rel="noopener noreferrer"':'')+'>'+esc(l.text)+'</a>';
 const extern=(k.lankar||[]).filter(l=>/^(https:|#|\/)/.test(l.url)).map(lank).join('');
 const mer=k.skicka&&(k.kommentar||k.detaljId)?'<details class="idag-mer" id="idagMer-'+id+'"'+(k.helText?' open':'')+'><summary data-idag-fokus="mer-'+id+'">Mer om frågan</summary>'
  // Frågans hela text (zeus_agarbeslut.detaljer) kan ha flera frågor och är därför uppfälld från början.
  +(k.helText?'<div class="idag-heltext" data-avsikt-fulltext>'+esc(k.helText)+'</div>':'')
  +(k.kommentar?'<label for="idagText-'+id+'">'+esc(k.kommentar)+'</label><textarea id="idagText-'+id+'" data-idag-text data-idag-fokus="text-'+id+'" rows="2" maxlength="1000">'+esc(utkast)+'</textarea>':'')
  +'<div class="idag-knappar">'+(k.andra?knapp('andra','Be om ändringen','idag-tyst'):'')+(k.stanna?knapp('stanna','Ja, och stanna efter denna del','idag-tyst',k.jaStopp?' disabled':''):'')
  +(k.detaljId?knapp('detaljer','Alla detaljer','idag-tyst'):'')+'</div></details>':'';
 return topp+(k.varfor?'<p class="idag-varfor">'+esc(k.varfor)+'</p>':'')
  +(k.bild||'')
  // Ett formulär (bygggodkännandet) har egna svarsknappar.
  +'<div class="idag-betyder">'+(k.skicka||k.form?rad('ja','Ja',k.ja)+rad('nej','Nej',k.nej):rad('utan','Om ja',k.ja)+rad('utan','Om nej',k.nej))+rad('rad','Råd',k.rad)+'</div>'
  +(k.form?'<div class="idag-form" data-idag-version="'+esc(k.version||'')+'">'+k.form+'</div>':'')
  +(k.gor?'<p class="idag-varfor">'+esc(k.gor)+'</p>':'')
  +(k.skicka&&k.jaStopp?'<p class="idag-varfor" id="idagStopp-'+id+'">'+esc(k.jaStopp)+'</p>':'')
  +(fel?'<p class="idag-fel" role="alert">'+esc(fel)+'</p>':'')
  +'<div class="idag-knappar">'+(k.skicka?knapp('ja','Ja','idag-ja',k.jaStopp?' disabled aria-describedby="idagStopp-'+id+'"':'')+knapp('nej','Nej','idag-nej'):'')
  +(k.rapportId?knapp('rapport','Läs rapporten','idag-tyst'):'')+(k.skicka?'':extern)+knapp('intenu','Inte nu','idag-tyst')+(k.skicka?extern:'')+'</div>'+mer+'</article>';
}
// Frågor i kön som källan inte räknar som ägarens beslut (skyddade merger, tekniska frågor) eller inte har hunnit räkna.
// De går att besvara på Idag under besluten, med samma kort och spärrar: de som Zeus sköter hopfällda, de oräknade öppet.
const idagOvriga=b=>(b?.hanteras||[]).filter(r=>/^ko-/.test(r.id)&&!r.merge),idagOraknade=b=>(b?.beslut||[]).filter(r=>r.osaker&&/^ko-/.test(r.id)&&!r.merge);
// Ändringar som bara Tobias får lägga in: en rad per ändring med länk till GitHub, utan svarsknappar och utan att räknas
// (Tobias 2026-12-29, ärende 1720). Raden står öppet, så att en väntande inläggning inte missas.
const idagInlagg=b=>[...(b?.beslut||[]),...(b?.hanteras||[])].filter(r=>r.merge);
function idagInlaggHtml(b){
 const rader=idagInlagg(b);if(!rader.length)return '';
 return '<section class="idag-inlagg" id="idagInlagg" aria-labelledby="idagInlaggRubrik"><h2 id="idagInlaggRubrik">Väntar på att du lägger in på GitHub</h2>'
  +'<p class="idag-not">'+esc(VANTAR_MERGE_GOR)+' Raden försvinner när Zeus har läst att ändringen är inlagd eller stängd, oftast inom en timme.</p><ul>'
  +rader.map(r=>{
   const id=/^ko-(.+)$/.exec(r.id)?.[1],a=beslutVid.get(id)?.rad,k=beslutKlartext({kalla:'agarbeslut',rubrik:r.rubrik,beskrivning:r.beskrivning},a),lank=r.lankar.find(l=>/^https:/.test(l.url)),nr=vantarMergePr(a);
   return '<li><span>'+esc((k.titel||k.rubrik)+(nr?' (nr '+nr+')':''))+(k.vantarKvalitet?'<small>Zeus har inget fullständigt provbevis för den. Läs granskningen innan du lägger in den.</small>':'')+'</span>'
    +(lank?'<a class="idag-lank" href="'+esc(lank.url)+'" target="_blank" rel="noopener noreferrer">'+esc(lank.text)+'</a>':'<span>Länken saknas. Fråga Claude.</span>')+'</li>';}).join('')+'</ul></section>';
}
const idagRad=id=>[...(idagData?.b?.beslut||[]),...idagOvriga(idagData?.b)].find(x=>x.id===id);
// Ifyllda formulär per kort och version, så att de finns kvar efter Inte nu och Ångra. De kastas när frågan har lämnat kön
// (vyIdag), och en ny version av beställningen börjar alltid tom.
const idagFormular=new Map(),idagFormNyckel=f=>f.closest('[data-idag-kort]')?.dataset.idagKort+'|'+(f.closest('[data-idag-version]')?.dataset.idagVersion||'')+'|'+f.dataset.levForm;
const idagPaSidan=()=>aktuellRutt?.id==='idag'&&!!idagData;
// Skickar ett svar nu. true = sparat. Ett svar som redan är på väg skickas inte igen; samma löfte väntas in.
function idagSkicka(id){
 const p=idagSvar.get(id);if(!p)return Promise.resolve(true);
 if(p.lage==='vantar'){clearTimeout(p.timer);p.lage='skickar';p.text='Sparar…';p.lofte=idagSkickaNu(id,p);}
 return p.lofte;
}
async function idagSkickaNu(id,p){
 let fel='';
 // Spärrarna prövas en gång till: läget kan ha ändrats sedan knappen trycktes.
 try{
  // Är sidan öppen gäller den senaste läsningens läge, annars läget när knappen trycktes.
  const r=idagPaSidan()?idagRad(id):null,nu=r?idagKort(r):null;
  if(nu?.skicka)p.kort=nu;
  if(idagPaSidan())idagRita();
  fel=p.kort.hinder(p.svar,p.kommentar,p.stanna)||await p.kort.skicka(p.svar,p.kommentar,p.stanna,t=>{p.text=t;if(idagPaSidan())idagRita();})||'';
 }
 catch{fel=IDAG_EJ_SPARAT;}
 if(fel){idagSvar.delete(id);idagFel.set(id,fel);toast('Svaret sparades inte. Öppna Idag och läs varför.');if(idagPaSidan())idagRita();return false;}
 // Kortet står kvar som sparat, utan knappar, tills en läsning som började efter svaret har kommit (vyIdag). Annars
 // kunde en äldre läsning eller det sparade innehållet från förra besöket visa frågan som obesvarad.
 p.lage='sparat';p.text='Svaret är sparat.';
 idagFel.delete(id);idagUtkast.delete(id);
 toast(p.kort.kvitto(p.svar,p.stanna));
 if(idagPaSidan())vyIdag().catch(()=>{});else alUppdatera();
 return true;
}
function idagTryck(id,vad){
 const r=idagRad(id);if(!r)return;
 const p=idagSvar.get(id),koId=id.replace(/^ko-/,'');
 if(vad==='angra'){
  // Knappen kan ligga kvar från ett äldre utseende fast svaret redan är skickat: visa läget som det är.
  if(p?p.lage!=='vantar':!idagInteNuLas()[id]){idagRita();return;}
  if(p){clearTimeout(p.timer);idagSvar.delete(id);}else idagInteNuSatt(id,false);
  idagRita(p?p.svar+'-'+id:'intenu-'+id);return;
 }
 if(p){idagRita();return;}
 if(vad==='detaljer'){oppnaBeslutDetalj(koId);return;}
 if(vad==='rapport'){Promise.resolve(oppnaBaslinjeRapport(koId)).then(ok=>{if(ok&&idagPaSidan())idagRita();});return;}
 if(vad==='intenu'){if(idagInteNuSatt(id,true))idagRita('angra-'+id);else{idagFel.set(id,'Webbläsaren kunde inte spara valet. Frågan ligger kvar.');idagRita();}return;}
 const kort=idagKort(r),stanna=vad==='stanna',svar=stanna?'ja':vad;
 if(!kort.skicka||!['ja','nej','andra'].includes(svar))return;
 const kommentar=(idagUtkast.get(id)||'').trim()||null;
 const hinder=kort.hinder(svar,kommentar,stanna);
 if(hinder){idagFel.set(id,hinder);idagRita(vad+'-'+id);return;}
 const varning=kort.varning?.(svar,kommentar);
 if(varning&&!confirm(varning)){idagFel.set(id,'Inget svar skickades. Svara Nej för att få en ändrad plan.');idagRita(vad+'-'+id);return;}
 idagFel.delete(id);
 idagSvar.set(id,{svar,kommentar,stanna,kort,lage:'vantar',text:'',timer:setTimeout(()=>idagSkicka(id),IDAG_ANGRA_MS)});
 idagRita('angra-'+id);
}
// Svar som väntar på sin ångertid skickas när sidan lämnas, byts eller döljs.
const idagSkickaAlla=async()=>(await Promise.all([...idagSvar.keys()].map(idagSkicka))).every(Boolean);
globalThis.window?.addEventListener?.('hashchange',idagSkickaAlla);
globalThis.window?.addEventListener?.('pagehide',idagSkickaAlla);
document.addEventListener('visibilitychange',()=>{if(document.hidden)idagSkickaAlla();});
// Stängs fliken medan ett svar är på väg frågar webbläsaren först, eftersom ett avbrutet anrop annars kan gå förlorat.
globalThis.window?.addEventListener?.('beforeunload',e=>{if(![...idagSvar.values()].some(p=>p.lage!=='sparat'))return;idagSkickaAlla();e.preventDefault?.();});
document.addEventListener('click',e=>{
 const k=e.target?.closest?.('[data-idag-gor]'),kort=k&&!k.disabled?k.closest('[data-idag-kort]'):null;
 if(kort)idagTryck(kort.dataset.idagKort,k.dataset.idagGor);
});
document.addEventListener('input',e=>{const kort=e.target?.matches?.('[data-idag-text]')?e.target.closest('[data-idag-kort]'):null;if(kort)idagUtkast.set(kort.dataset.idagKort,e.target.value);});
