// ---------- v3: produktförslag i Beslut ----------
// Tobias 2026-12-22 ("bra! kör på de 3 ändringarna"): allt som väntar på ägaren samlas i Beslut. Ett produktförslag
// (431) med status forslag visas som ett kort i kön med det han behöver för att svara, och svaret ges på kortet.
// Beslutskön (192) har inte med förslagen förrän databasens vy har fått dem, så förslagen läses här ur
// zeus_produktforslag och läggs till i kön; står förslaget redan i kön visas det en gång. Bara projekt som är igång
// räknas: i ett pausat eller avvecklat projekt väntar inget på ägaren (samma regel som projektsidan).
// Går förslagen inte att läsa sägs det överst, aldrig "inget väntar". Svaret går samma väg som på förslagets egen sida
// (zeus_produktforslag_svara, pfoRpc i 67-produktforslag.js) och databasen prövar det.
const FIB_MAX=100;
let fibData={poster:new Map(),fragor:[],fel:false},fibUpptagen=false;
// Svarets besked per förslag. Vyn ritas om medan svaret pågår (slingan, filter, ett annat svar), så det sparas här.
const fibBesked=new Map();
const fibIgang=p=>p.status==='aktiv'&&!['Pausat','Avvecklat'].includes(p.phase);
async function fibLas(){
 const fel={poster:new Map(),fragor:[],fel:true},tomt={poster:new Map(),fragor:[],fel:false};
 try{
  const [f,q,v]=await Promise.all([
   sb.from('zeus_produktforslag').select('*').eq('status','forslag').order('skapad_at',{ascending:false}).limit(FIB_MAX),
   sb.from('zeus_produktforslag_fraga').select('id,project_id,svar').is('svar',null).limit(FIB_MAX),
   sb.from('zeus_forslagspanel_vantan_540').select('*').neq('lage','klar').limit(FIB_MAX)]);
  if(f.error||q.error)return pfoSaknas(f.error||q.error)?tomt:fel;
  if(![f.data,q.data].every(d=>Array.isArray(d)&&d.length<FIB_MAX))return fel;
  // 540: ett förslag som panelen läser kommer hit när läsningen är klar eller tiden gått ut. Före 540 i drift saknas tabellen.
  if(v.error?!pfoSaknas(v.error):!Array.isArray(v.data)||v.data.length>=FIB_MAX)return fel;
  const lases=new Set((v.data||[]).filter(pfoPanelLaser).map(x=>x.forslag_id));
  const forslag=f.data.filter(x=>!x||!lases.has(x.id)),fragor=q.data.filter(x=>x&&typeof x.svar!=='string');
  if(!forslag.every(x=>x&&x.status==='forslag'&&PFO_UUID_RE.test(x.id||'')&&PFO_UUID_RE.test(x.project_id||'')&&Number.isInteger(x.version))
   ||!fragor.every(x=>PFO_UUID_RE.test(x.project_id||'')))return fel;
  const pid=[...new Set([...forslag,...fragor].map(x=>x.project_id))];
  if(!pid.length)return tomt;
  const p=await sb.from('board_projects').select('id,name,status,phase').in('id',pid);
  if(p.error||!Array.isArray(p.data))return fel;
  const projekt=new Map(p.data.map(x=>[x.id,x]));
  if(pid.some(id=>!projekt.has(id)))return fel;
  const igang=pid.filter(id=>fibIgang(projekt.get(id))),antal=id=>fragor.filter(x=>x.project_id===id).length;
  return {fel:false,
   poster:new Map(forslag.filter(x=>igang.includes(x.project_id)).map(x=>[x.id,{f:x,projekt:String(projekt.get(x.project_id).name||''),obesvarade:antal(x.project_id)}])),
   fragor:igang.filter(antal).map(id=>({pid:id,projekt:String(projekt.get(id).name||''),antal:antal(id)}))};
 }catch{return fel;}
}
// Kön med förslagen: samma form som databasens rader, så att lista, filter och antal fungerar som för övriga beslut.
function fibKo(ko,d){
 const finns=new Set(ko.filter(r=>r.kalla==='produktforslag').map(r=>r.id));
 return ko.concat([...d.poster.values()].filter(x=>!finns.has(x.f.id)).map(({f,projekt})=>({kalla:'produktforslag',id:f.id,niva:'projekt',
  project_id:f.project_id,projekt,rubrik:'Produktförslag version '+f.version,beskrivning:f.vad,prioritet:'normal',forfaller_at:null,
  belopp_sek:f.kostnad_sek??null,skapad_at:f.skapad_at,svar:'zeus_produktforslag_svara'})));
}
const fibFelHtml=()=>fibData.fel?'<p role="alert">Produktförslagen kunde inte läsas, så det kan finnas ett beslut som inte syns här. Uppdatera sidan.</p>':'';
// Zeus frågor om produkten (431) besvaras på förslagets sida. Frågorna plan466_N stoppar planeringen (466).
const fibFragorHtml=()=>fibData.fragor.map(x=>'<p role="status" data-fib-fragor="'+esc(x.pid)+'"><b>'+esc(x.projekt.split(':')[0])+':</b> Zeus har '+(x.antal===1?'en fråga':esc(String(x.antal))+' frågor')
 +' till dig och kan vänta med planeringen tills du har svarat. <a href="#projekt/'+esc(x.pid)+'/forslag">Svara →</a></p>').join('');
function fibKropp(r){
 const lank=UUID_RE.test(r.project_id||'')?'#projekt/'+r.project_id+'/forslag':'#projekt',x=fibData.poster.get(r.id);
 if(!x)return '<p class="dampad">Hela förslaget kunde inte läsas här. Läs och svara på förslagets egen sida.</p><div class="rad"><a class="knapp-lank" href="'+esc(lank)+'">Läs och svara →</a></div>';
 const {f,obesvarade}=x,krav=pfoLista(f.krav),hinder=pfoGodkannHinder(f,obesvarade),av=fibUpptagen?' disabled':'',rid='pfoKommentar-'+f.id;
 return '<p><b>För vem:</b> '+esc(f.for_vem)+'</p>'
  +(krav.length?'<div><b>Klart när:</b><ul class="pfo-krav">'+krav.map(k=>'<li>'+esc(pfoText(k))+'</li>').join('')+'</ul></div>':'')
  +(f.tid_dagar!==null&&f.tid_dagar!==undefined?'<p class="dampad">Beräknad tid: '+esc(String(f.tid_dagar))+(Number(f.tid_dagar)===1?' dag':' dagar')+'</p>':'')
  +'<p><a href="'+esc(lank)+'">Läs hela förslaget →</a></p>'
  +'<p class="vid-ja"><b>Godkänn betyder:</b> förslaget låses och Zeus gör en byggplan. Planen kommer hit för ditt svar.</p>'
  +'<p class="vid-nej"><b>Nej betyder:</b> Zeus lägger inget nytt förslag för projektet.</p>'
  +(hinder?'<p role="status">'+esc(hinder+(obesvarade>0?' Väljer du Ändra:'+pfoAndraVantar(obesvarade):''))+'</p>':'')
  +'<form class="pfo-form" data-fib-form data-fib-forslag="'+esc(f.id)+'"><label class="dampad" for="'+esc(rid)+'">Kommentar (krävs för Ändra)</label>'
  +'<textarea id="'+esc(rid)+'" rows="2" maxlength="1000">'+esc(pfoUtkast.get(rid)||'')+'</textarea>'
  +'<div class="rad">'+(hinder?'':'<button type="button" class="ja" data-fib-svar="godkann"'+av+'>Godkänn</button>')
  +'<button type="button" data-fib-svar="andra"'+av+'>Ändra</button><button type="button" class="nej" data-fib-svar="nej"'+av+'>Nej</button>'
  +'<span class="dampad" role="status" data-fib-status>'+esc(fibBesked.get(f.id)||'')+'</span></div></form>';
}
// Uppdaterar korten på plats. En hel omritning skulle tömma utkast och pågående svar på de andra korten.
function fibVisa(id,text){
 fibBesked.set(id,text);
 const vy=document.getElementById('vy');
 for(const s of vy.querySelectorAll('[data-fib-forslag="'+id+'"] [data-fib-status]'))s.textContent=text;
 for(const b of vy.querySelectorAll('[data-fib-svar]'))b.disabled=fibUpptagen;
}
async function fibSvara(form,svar){
 const id=form.dataset.fibForslag,x=fibData.poster.get(id);
 const visa=t=>fibVisa(id,t);
 if(fibUpptagen||!x||!['godkann','andra','nej'].includes(svar))return false;
 const {f,projekt,obesvarade}=x,text=String(form.querySelector('textarea')?.value||'').trim(),namn=projekt.split(':')[0];
 if(svar==='godkann'&&pfoGodkannHinder(f,obesvarade)){visa(pfoGodkannHinder(f,obesvarade));return false;}
 if(svar==='andra'&&text.length<3){visa('Skriv vad som ska ändras (minst 3 tecken).');return false;}
 if(!confirm({godkann:'Godkänna produktförslag version '+f.version+' för '+namn+'?',andra:'Be Zeus ändra förslaget för '+namn+'?',nej:'Säga nej till produktförslag version '+f.version+' för '+namn+'?'}[svar]))return false;
 fibUpptagen=true;visa('Sparar…');
 let res;
 try{res=await pfoRpc('zeus_produktforslag_svara',{p_forslag:id,p_svar:svar,p_kommentar:text||null},PFO_V3.svaraArgs,PFO_V3.svaraSvar);}
 catch{res={fel:'Svaret kom inte fram. Uppdatera sidan och kontrollera förslaget innan du svarar igen.'};}
 fibUpptagen=false;
 if(res.fel){visa(res.fel);return false;}
 fibBesked.delete(id);pfoUtkast.delete('pfoKommentar-'+id);
 toast({godkand:'Förslaget är godkänt.',andring:'Zeus har fått din ändring.'+pfoAndraVantar(obesvarade),avslagen:'Du sa nej till förslaget.'}[res.data.status]);
 await beslutLasOm();
 return true;
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-fib-svar]'),f=b&&!b.disabled?b.closest('[data-fib-form]'):null;
 if(f)fibSvara(f,b.dataset.fibSvar);
});
document.addEventListener('submit',e=>{if(e.target?.closest?.('[data-fib-form]'))e.preventDefault();});
