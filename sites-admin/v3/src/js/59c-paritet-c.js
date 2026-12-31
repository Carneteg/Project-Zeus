// ---------- v3: paritet C, etapp A ----------
// Fyra funktioner ur specen som bara behöver data som redan finns (Tobias 2026-11-04 "ja kör etapp A"):
//  1. Händelseloggen i Läge och drift: zeus_handelselogg (192, kontrakterad) med filter på nivå och typ.
//  2. Versioner per cell i Under huven: godkända delar med verifierad sha (zeus_byggorder) och
//     återställningarna (zeus_kod_aterstallningar). Återställningen görs i Styrning, inte här.
//  3. Besök, köpklick och annonser per cell i Drift: zeus_projekt_besok_7d och zeus_projekt_annonser.
//  4. Notiser för nya beslut: webbläsarens notis medan sidan är öppen. Ingen push, ingen ny nyckel.
// Allt läses filtrerat på projektet där det gäller och prövas lokalt (vykontrakt saknas för 2–3).
// En källa som inte kan läsas visas som okänd, aldrig som tom. Inget här skriver till databasen.

// ---- 1. händelseloggen ----
const PC_TYPER={beslut:'Beslut',verkstallt:'Verkställt',installning:'Inställning',styrelse:'Styrelse',budget:'Budget',eskalering:'Eskalering',byggorder:'Byggorder',molnkorning:'Molnkörning'};
const PC_STEG=50,PC_MAX=500;
let pcHl={rader:null,fel:null,niva:'',typ:'',visa:PC_STEG};
async function pcLasHandelser(){
 try{pcHl.rader=await lasHandelser(PC_MAX);pcHl.fel=null;}catch(e){pcHl.rader=null;pcHl.fel=e.message||'Händelseloggen kunde inte läsas';}
 return pcHl;
}
function pcHandelserFiltrerade(){
 return (pcHl.rader||[]).filter(r=>(!pcHl.niva||r.niva===pcHl.niva)&&(!pcHl.typ||r.typ===pcHl.typ));
}
function pcHandelserHtml(){
 if(pcHl.fel)return pdOkand('Händelselogg',pcHl.fel);
 const alla=pcHandelserFiltrerade(),rader=alla.slice(0,pcHl.visa);
 const val=(namn,lista,v)=>'<label>'+esc(namn)+' <select data-pc-filter="'+(namn==='Nivå'?'niva':'typ')+'"><option value="">Alla</option>'
  +lista.map(([k,t])=>'<option value="'+esc(k)+'"'+(k===v?' selected':'')+'>'+esc(t)+'</option>').join('')+'</select></label>';
 let h='<section class="kort" id="pcHandelser"><h2>Händelselogg</h2><p class="dampad">Beslut, verkställanden, inställningar, styrelseärenden, budget, eskaleringar, byggordrar och molnkörningar i en ström. Senaste '+PC_MAX+' händelserna.</p>'
  +'<div class="rad">'+val('Nivå',[['projekt','Projekt'],['zeus','Zeus']],pcHl.niva)+' '+val('Typ',Object.entries(PC_TYPER),pcHl.typ)+'</div>';
 if(!rader.length)return h+'<p class="dampad">Inga händelser'+(pcHl.niva||pcHl.typ?' med det filtret':'')+'.</p></section>';
 h+='<ul class="handelser">'+rader.map(r=>'<li><span class="num dampad">'+esc(tid(r.tid))+'</span><span class="vad"><span class="chip '+(r.niva==='zeus'?'zeus':'projekt')+'">'+esc(PC_TYPER[r.typ]||r.typ)+'</span> <b>'+esc(r.rubrik)+'</b>'
  +(r.detalj?'<br><span class="dampad">'+esc(r.detalj)+'</span>':'')+'<br><span class="dampad">'+esc(r.aktor)+(r.kostnad_sek!=null&&r.kostnad_sek!==''?' · '+kr(r.kostnad_sek):'')
  +(r.project_id&&PF_UUID.test(r.project_id)?' · <a href="#projekt/'+esc(r.project_id)+'/arbetsrum">projektet</a>':'')+'</span></span></li>').join('')+'</ul>';
 if(alla.length>rader.length)h+='<p><button type="button" data-pc-fler>Visa fler ('+(alla.length-rader.length)+' till)</button></p>';
 return h+'</section>';
}
function pcRitaHandelser(){const s=$('pcHandelser');if(s)s.outerHTML=pcHandelserHtml();}
document.addEventListener('change',e=>{
 const f=e.target?.closest?.('[data-pc-filter]');if(!f)return;
 const k=f.dataset.pcFilter,v=String(f.value||'');
 if(k==='niva'&&(v===''||v==='projekt'||v==='zeus'))pcHl.niva=v;
 if(k==='typ'&&(v===''||Object.hasOwn(PC_TYPER,v)))pcHl.typ=v;
 pcHl.visa=PC_STEG;pcRitaHandelser();
});

// ---- 2. versioner per cell ----
const PC_SHA=/^[0-9a-f]{40}$/;
const PC_ATER={begard:['Begärd',''],pagar:['Pågår',''],klar:['PR öppnad','projekt'],misslyckad:['Misslyckades','fel']};
const pcArVersion=(o,pid)=>!!o&&PF_UUID.test(o.id)&&o.project_id===pid&&Number.isInteger(o.del_nr)&&typeof o.titel==='string'&&o.status==='godkand'
 &&(o.verifierad_sha===null||PC_SHA.test(o.verifierad_sha))&&(o.pr_nummer===null||Number.isInteger(o.pr_nummer))&&typeof o.uppdaterad_at==='string';
const pcArAter=(k,pid)=>!!k&&Number.isInteger(k.id)&&k.project_id===pid&&Object.hasOwn(PC_ATER,k.status)&&PC_SHA.test(k.mal_sha)
 &&(k.pr_url===null||typeof k.pr_url==='string')&&(k.pr_nummer===null||Number.isInteger(k.pr_nummer))&&(k.fel===null||typeof k.fel==='string')&&typeof k.skapad_at==='string';
async function pcLasVersioner(pid){
 const [versioner,aterstallningar]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('zeus_byggorder').select('id,project_id,del_nr,titel,status,verifierad_sha,pr_nummer,uppdaterad_at').eq('project_id',pid).eq('status','godkand').order('uppdaterad_at',{ascending:false}).limit(50),'Versionerna');
   if(!d.every(o=>pcArVersion(o,pid)))throw new Error('Versionerna har oväntad form');return d.filter(o=>o.verifierad_sha);}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_kod_aterstallningar').select('id,project_id,status,mal_sha,pr_nummer,pr_url,fel,skapad_at').eq('project_id',pid).order('skapad_at',{ascending:false}).limit(20),'Återställningarna');
   if(!d.every(k=>pcArAter(k,pid)))throw new Error('Återställningarna har oväntad form');return d;})
 ]);
 return {versioner,aterstallningar};
}
function pcVersionerHtml(d,pid){
 const v=d?.versioner,a=d?.aterstallningar;
 if(!v||!a)return '';
 let h='<section class="kort" id="pcVersioner"><h2>Versioner</h2><p class="dampad">Varje godkänd del med verifierad version. Återställ till en tidigare version i <a href="#projekt/'+esc(pid)+'/styrning">Styrning</a>: molnet öppnar då en separat PR, aldrig direkt mot main.</p>';
 if(v.fel)h+='<p role="alert">'+esc(v.fel)+'. Versionerna är okända, inte tomma.</p>';
 else h+=v.data.length?'<ul class="handelser">'+v.data.map((o,i)=>'<li><span class="num dampad">'+esc(tid(o.uppdaterad_at))+'</span><span class="vad"><b>Del '+esc(String(o.del_nr))+'</b> · '+esc(o.titel)
  +(i===0?' <span class="chip projekt">Senaste</span>':'')+'<br><code>'+esc(o.verifierad_sha.slice(0,12))+'</code>'+(o.pr_nummer?' · PR #'+esc(String(o.pr_nummer)):'')+'</span></li>').join('')+'</ul>'
  :'<p class="dampad">Ingen godkänd del med verifierad version ännu.</p>';
 h+='<h3>Återställningar</h3>';
 if(a.fel)h+='<p role="alert">'+esc(a.fel)+'. Återställningarna är okända, inte tomma.</p>';
 else h+=a.data.length?'<ul class="handelser">'+a.data.map(k=>{const [t,c]=PC_ATER[k.status];return '<li><span class="num dampad">'+esc(tid(k.skapad_at))+'</span><span class="vad"><span class="chip '+c+'">'+esc(t)+'</span> till <code>'+esc(k.mal_sha.slice(0,12))+'</code>'
  +(pdHttps(k.pr_url)?' · '+pdLank(k.pr_url,'PR #'+(k.pr_nummer??'')):'')+(k.fel?'<br><span class="dampad">'+esc(k.fel)+'</span>':'')+'</span></li>';}).join('')+'</ul>'
  :'<p class="dampad">Ingen återställning har begärts.</p>';
 return h+'</section>';
}

// ---- 3. besök, köpklick och annonser per cell ----
const pcTal=v=>v===null||Number.isInteger(v)||typeof v==='string'&&/^\d+$/.test(v);
const pcArBesok=(b,pid)=>!!b&&b.project_id===pid&&['unika_besokare','sidvisningar','kopklick','kop','kop_fran_klick'].every(k=>pcTal(b[k]))&&(b.kallor===null||typeof b.kallor==='object');
const pcArAnnons=(x,pid)=>!!x&&PF_UUID.test(x.id)&&x.project_id===pid&&typeof x.plattform==='string'&&(typeof x.belopp_sek==='number'||typeof x.belopp_sek==='string')&&typeof x.status==='string'&&(x.beskrivning===null||typeof x.beskrivning==='string')&&typeof x.created_at==='string';
async function pcLasForsaljning(pid){
 const [besok,annonser]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('zeus_projekt_besok_7d').select('project_id,unika_besokare,sidvisningar,kopklick,kop,kop_fran_klick,kallor').eq('project_id',pid).limit(1),'Besöken');
   if(!d.every(b=>pcArBesok(b,pid)))throw new Error('Besöken har oväntad form');return d[0]||null;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projekt_annonser').select('id,project_id,plattform,belopp_sek,beskrivning,status,created_at').eq('project_id',pid).order('created_at',{ascending:false}).limit(20),'Annonserna');
   if(!d.every(x=>pcArAnnons(x,pid)))throw new Error('Annonserna har oväntad form');return d;})
 ]);
 return {besok,annonser};
}
function pcKallor(k){
 if(!k||typeof k!=='object')return [];
 const par=Array.isArray(k)?k.map(x=>[x?.kalla??x?.source??x?.hanvisare,x?.antal??x?.count]):Object.entries(k);
 return par.filter(([n,a])=>typeof n==='string'&&n&&Number.isFinite(Number(a))).map(([n,a])=>[n,Number(a)]).sort((x,y)=>y[1]-x[1]).slice(0,5);
}
function pcForsaljningHtml(f){
 if(!f)return '';
 let h='<section class="kort" id="pcForsaljning"><h2>Besök och köp, senaste 7 dagarna</h2>';
 if(f.besok.fel)h+='<p role="alert">'+esc(f.besok.fel)+'. Besöken är okända, inte noll.</p>';
 else{
  const b=f.besok.data,n=k=>b?esc(String(Number(b[k]||0))):'0';
  h+='<div class="rutnat" aria-label="Besök och köp">'+[['Unika besökare','unika_besokare'],['Sidvisningar','sidvisningar'],['Köpklick','kopklick'],['Köp','kop'],['Köp från klick','kop_fran_klick']]
   .map(([t,k])=>'<div class="siffra"><div class="etikett">'+esc(t)+'</div><div class="varde num">'+n(k)+'</div></div>').join('')+'</div>';
  if(!b)h+='<p class="dampad">Inga besök registrerade de senaste 7 dagarna. Verifierad försäljning står under Drift ovan.</p>';
  else{const k=pcKallor(b.kallor);if(k.length)h+='<p class="dampad">Största källor: '+k.map(([t,a])=>esc(t)+' ('+esc(String(a))+')').join(', ')+'</p>';}
 }
 h+='<h3>Annonser</h3>';
 if(f.annonser.fel)h+='<p role="alert">'+esc(f.annonser.fel)+'. Annonserna är okända, inte tomma.</p>';
 else h+=f.annonser.data.length?'<ul class="handelser">'+f.annonser.data.map(x=>'<li><span class="num dampad">'+esc(tid(x.created_at))+'</span><span class="vad"><b>'+esc(x.plattform)+'</b> · '+kr(x.belopp_sek)+' · '+esc(x.status)+(x.beskrivning?'<br><span class="dampad">'+esc(x.beskrivning)+'</span>':'')+'</span></li>').join('')+'</ul>'
  :'<p class="dampad">Inga annonser bokade.</p>';
 return h+'</section>';
}

// ---- 4. notiser för nya beslut ----
// Webbläsarens notis när ett nytt beslut kommer in, bara medan sidan är öppen i någon flik. Valet sparas i
// webbläsaren. Första läsningen efter att sidan öppnats ger ingen notis; bara beslut som kommer därefter.
const PC_NOTIS='zeus.v3.notiser';
let pcSedda=null;
const pcNotisStod=()=>typeof Notification!=='undefined';
function pcNotisPa(){try{return pcNotisStod()&&Notification.permission==='granted'&&localStorage.getItem(PC_NOTIS)==='1';}catch{return false;}}
function pcNotisHtml(){
 if(!pcNotisStod())return '<p class="dampad" id="pcNotis">Den här webbläsaren kan inte visa notiser.</p>';
 const pa=pcNotisPa(),nekad=Notification.permission==='denied';
 return '<p class="dampad" id="pcNotis">'+(pa?'Notiser för nya beslut är på i den här webbläsaren (medan Kommandobryggan är öppen). <button type="button" data-pc-notis="av">Stäng av</button>'
  :nekad?'Notiser är blockerade i webbläsarens inställningar för sidan.':'<button type="button" data-pc-notis="pa">Visa en notis när ett nytt beslut kommer</button> (bara medan sidan är öppen)')+'</p>';
}
async function pcNotisSatt(pa){
 if(!pcNotisStod())return false;
 if(pa){const p=Notification.permission==='granted'?'granted':await Notification.requestPermission();if(p!=='granted'){pcNotisRita();return false;}}
 try{if(pa)localStorage.setItem(PC_NOTIS,'1');else localStorage.removeItem(PC_NOTIS);}catch{}
 pcNotisRita();return true;
}
function pcNotisRita(){const s=$('pcNotis');if(s)s.outerHTML=pcNotisHtml();}
// Anropas med kön varje gång den läses (Hem, Beslutskö och den egna kontrollen nedan).
function pcNotisKo(ko){
 if(!Array.isArray(ko))return 0;
 const ids=new Set(ko.map(r=>r.id));
 if(pcSedda===null){pcSedda=ids;return 0;}
 const nya=ko.filter(r=>!pcSedda.has(r.id));
 for(const id of ids)pcSedda.add(id);
 if(!nya.length||!pcNotisPa())return 0;
 const beslut=nya.filter(r=>!/^Skyddad merge: #/.test(r.rubrik||''));
 try{const n=new Notification(!beslut.length?'Ändring att lägga in på GitHub':beslut.length===1?'Nytt beslut i Kommandobryggan':beslut.length+' nya beslut i Kommandobryggan',{body:String((beslut[0]||nya[0]).rubrik||'').slice(0,120),tag:'zeus-beslut'});n.onclick=()=>{try{window.focus?.();}catch{}location.hash='#idag';};}catch{return 0;}
 return nya.length;
}
document.addEventListener('click',e=>{const b=e.target?.closest?.('[data-pc-notis]');if(b)pcNotisSatt(b.dataset.pcNotis==='pa');if(e.target?.closest?.('[data-pc-fler]')){pcHl.visa+=PC_STEG;pcRitaHandelser();}});
// Kön läses i bakgrunden när notiser är på, även när en annan vy är öppen: högst var 5:e minut och bara medan
// fliken syns (09-lasrytm.js). Hem och Beslutskön kontrollerar kön vid varje egen läsning.
lasSlinga('notis',LASRYTM.BAKGRUND_MS,()=>pcNotisPa()&&!$('app')?.hidden?lasBeslutsko().then(pcNotisKo):undefined);
// Projektets olästa notiser från samma ägarkälla som Produktförslag.
let agarNotiserData=null;
let agarNotiserAgare=null;
const agarNotiserId=()=>typeof inloggadId==='undefined'?null:inloggadId;
function agarProjektNotiserHtml(pid){
 const rader=agarNotiserAgare===agarNotiserId()?agarNotiserData:null;
 if(!rader)return '<p class="dampad">Olästa notiser kunde ännu inte läsas.</p>';
 const egna=rader.filter(n=>n.project_id===pid);
 if(!egna.length)return '<p class="dampad">Inga olästa notiser.</p>';
 const beslut=egna.filter(n=>n.typ==='forslag_klart'||n.typ==='fraga').length;
 return '<details><summary>'+egna.length+(egna.length===1?' oläst':' olästa')+(beslut?' · '+beslut+(beslut===1?' förslag eller fråga':' förslag eller frågor'):'')+'</summary><ul>'
  +egna.map(n=>{
   const forslag=n.typ==='forslag_klart', fraga=n.typ==='fraga';
   const rubrik=forslag?'Produktförslag':fraga?'Fråga':'Klart';
   const text='<b>'+rubrik+'</b> · '+esc(n.text);
   if(forslag&&!PF_UUID.test(n.ref_id||''))return '<li>'+text+'</li>';
   const vy=forslag?'forslag/'+n.ref_id:fraga?'forslag':'arbetsrum';
   return '<li><a href="#projekt/'+pid+'/'+vy+'">'+text+'</a></li>';
  }).join('')+'</ul></details>';
}
function agarProjektNotiserYta(pid){
 return '<div data-projektnotiser="'+esc(pid)+'">'+agarProjektNotiserHtml(pid)+'</div>';
}
async function lasAgarNotiser(){
 const agare=agarNotiserId();
 const {data,error}=await sb.from('zeus_agarnotis')
  .select('project_id,typ,ref_id,text').is('last_at',null)
  .order('skapad_at',{ascending:false});
 if($('app')?.hidden!==false||agarNotiserId()!==agare)return;
 if(error)throw error;
 agarNotiserAgare=agare;
 agarNotiserData=(data||[]).filter(n=>PF_UUID.test(n.project_id||''));
 for(const yta of document.querySelectorAll?.('[data-projektnotiser]')||[]){
  const html=agarProjektNotiserHtml(yta.dataset.projektnotiser);
  const detalj=yta.querySelector('details');
  const tidigare=yta.cloneNode(true);
  tidigare.querySelector('details')?.removeAttribute('open');
  if(tidigare.innerHTML===html)continue;
  yta.innerHTML=html;
  const nyDetalj=yta.querySelector('details');
  if(detalj?.open&&nyDetalj)nyDetalj.open=true;
 }
}
lasSlinga('agarnotiser',LASRYTM.BAKGRUND_MS,()=>{
 if(!$('app')?.hidden)return lasAgarNotiser();
});
