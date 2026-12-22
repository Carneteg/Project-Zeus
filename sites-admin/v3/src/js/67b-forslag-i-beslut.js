// ---------- v3: produktförslag i Beslut ----------
// Tobias 2026-12-22 ("bra! kör på de 3 ändringarna"): allt som väntar på ägaren samlas i Beslut. Ett produktförslag
// (431) med status forslag visas som ett kort i kön med det han behöver för att svara, och svaret ges på kortet.
// Beslutskön (192) har inte med förslagen förrän databasens vy har fått dem, så förslagen läses här ur
// zeus_produktforslag och läggs till i kön; står förslaget redan i kön visas det en gång. Bara projekt som är igång
// räknas: i ett pausat eller avvecklat projekt väntar inget på ägaren (samma regel som projektsidan).
// Går förslagen inte att läsa sägs det överst, aldrig "inget väntar". Svaret går samma väg som på förslagets egen sida
// (zeus_produktforslag_svara, pfoRpc i 67-produktforslag.js) och databasen prövar det.
const FIB_MAX=100;
let fibData={poster:new Map(),fel:false},fibUpptagen=false;
const fibIgang=p=>p.status==='aktiv'&&!['Pausat','Avvecklat'].includes(p.phase);
async function fibLas(){
 try{
  const {data,error}=await sb.from('zeus_produktforslag').select('*').eq('status','forslag').order('skapad_at',{ascending:false}).limit(FIB_MAX);
  if(error)return {poster:new Map(),fel:!pfoSaknas(error)};
  if(!Array.isArray(data)||data.length>=FIB_MAX)return {poster:new Map(),fel:true};
  const forslag=data.filter(f=>f&&f.status==='forslag'&&PFO_UUID_RE.test(f.id||'')&&PFO_UUID_RE.test(f.project_id||'')&&Number.isInteger(f.version));
  if(forslag.length!==data.length)return {poster:new Map(),fel:true};
  if(!forslag.length)return {poster:new Map(),fel:false};
  const pid=[...new Set(forslag.map(f=>f.project_id))];
  const [p,q]=await Promise.all([
   sb.from('board_projects').select('id,name,status,phase').in('id',pid),
   sb.from('zeus_produktforslag_fraga').select('id,project_id,svar').in('project_id',pid)]);
  if(p.error||q.error||!Array.isArray(p.data)||!Array.isArray(q.data))return {poster:new Map(),fel:true};
  const projekt=new Map(p.data.map(x=>[x.id,x]));
  if(pid.some(id=>!projekt.has(id)))return {poster:new Map(),fel:true};
  return {fel:false,poster:new Map(forslag.filter(f=>fibIgang(projekt.get(f.project_id))).map(f=>[f.id,
   {f,projekt:String(projekt.get(f.project_id).name||''),obesvarade:q.data.filter(x=>x.project_id===f.project_id&&typeof x.svar!=='string').length}]))};
 }catch{return {poster:new Map(),fel:true};}
}
// Kön med förslagen: samma form som databasens rader, så att lista, filter och antal fungerar som för övriga beslut.
function fibKo(ko,d){
 const finns=new Set(ko.filter(r=>r.kalla==='produktforslag').map(r=>r.id));
 return ko.concat([...d.poster.values()].filter(x=>!finns.has(x.f.id)).map(({f,projekt})=>({kalla:'produktforslag',id:f.id,niva:'projekt',
  project_id:f.project_id,projekt,rubrik:'Produktförslag version '+f.version,beskrivning:f.vad,prioritet:'normal',forfaller_at:null,
  belopp_sek:f.kostnad_sek??null,skapad_at:f.skapad_at,svar:'zeus_produktforslag_svara'})));
}
const fibFelHtml=()=>fibData.fel?'<p role="alert">Produktförslagen kunde inte läsas, så det kan finnas ett beslut som inte syns här. Uppdatera sidan.</p>':'';
function fibKropp(r){
 const lank=UUID_RE.test(r.project_id||'')?'#projekt/'+r.project_id+'/forslag':'#portfolj',x=fibData.poster.get(r.id);
 if(!x)return '<p class="dampad">Hela förslaget kunde inte läsas här. Läs och svara på förslagets egen sida.</p><div class="rad"><a class="knapp-lank" href="'+esc(lank)+'">Läs och svara →</a></div>';
 const {f,obesvarade}=x,krav=pfoLista(f.krav),hinder=pfoGodkannHinder(f,obesvarade),av=fibUpptagen?' disabled':'',rid='pfoKommentar-'+f.id;
 return '<p><b>För vem:</b> '+esc(f.for_vem)+'</p>'
  +(krav.length?'<div><b>Klart när:</b><ul class="pfo-krav">'+krav.map(k=>'<li>'+esc(pfoText(k))+'</li>').join('')+'</ul></div>':'')
  +(f.tid_dagar!==null&&f.tid_dagar!==undefined?'<p class="dampad">Beräknad tid: '+esc(String(f.tid_dagar))+(Number(f.tid_dagar)===1?' dag':' dagar')+'</p>':'')
  +'<p><a href="'+esc(lank)+'">Läs hela förslaget →</a></p>'
  +'<p class="vid-ja"><b>Godkänn betyder:</b> förslaget låses och Zeus gör en byggplan. Planen kommer hit för ditt svar när den kräver det.</p>'
  +'<p class="vid-nej"><b>Nej betyder:</b> Zeus lägger inget nytt förslag för projektet.</p>'
  +(hinder?'<p role="status">'+esc(hinder)+'</p>':'')
  +'<form class="pfo-form" data-fib-form data-fib-forslag="'+esc(f.id)+'"><label class="dampad" for="'+esc(rid)+'">Kommentar (krävs för Ändra)</label>'
  +'<textarea id="'+esc(rid)+'" rows="2" maxlength="1000">'+esc(pfoUtkast.get(rid)||'')+'</textarea>'
  +'<div class="rad">'+(hinder?'':'<button type="button" class="ja" data-fib-svar="godkann"'+av+'>Godkänn</button>')
  +'<button type="button" data-fib-svar="andra"'+av+'>Ändra</button><button type="button" data-fib-svar="nej"'+av+'>Nej</button>'
  +'<span class="dampad" role="status" data-fib-status></span></div></form>';
}
async function fibSvara(form,svar){
 const id=form.dataset.fibForslag,x=fibData.poster.get(id),status=form.querySelector('[data-fib-status]'),visa=t=>{if(status)status.textContent=t;};
 if(fibUpptagen||!x||!['godkann','andra','nej'].includes(svar))return false;
 const {f,projekt,obesvarade}=x,text=String(form.querySelector('textarea')?.value||'').trim(),namn=projekt.split(':')[0];
 if(svar==='godkann'&&pfoGodkannHinder(f,obesvarade)){visa(pfoGodkannHinder(f,obesvarade));return false;}
 if(svar==='andra'&&text.length<3){visa('Skriv vad som ska ändras (minst 3 tecken).');return false;}
 if(!confirm({godkann:'Godkänna produktförslag version '+f.version+' för '+namn+'?',andra:'Be Zeus ändra förslaget för '+namn+'?',nej:'Säga nej till produktförslag version '+f.version+' för '+namn+'?'}[svar]))return false;
 const las=v=>{fibUpptagen=v;form.querySelectorAll('button').forEach(b=>{b.disabled=v;});};
 las(true);visa('Sparar…');
 let res;
 try{res=await pfoRpc('zeus_produktforslag_svara',{p_forslag:id,p_svar:svar,p_kommentar:text||null},PFO_V3.svaraArgs,PFO_V3.svaraSvar);}
 catch{res={fel:'Svaret kom inte fram. Uppdatera sidan och kontrollera förslaget innan du svarar igen.'};}
 las(false);
 if(res.fel){visa(res.fel);return false;}
 pfoUtkast.delete('pfoKommentar-'+id);
 toast({godkand:'Förslaget är godkänt.',andring:'Zeus har fått din ändring.',avslagen:'Du sa nej till förslaget.'}[res.data.status]);
 await beslutLasOm();
 return true;
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-fib-svar]'),f=b&&!b.disabled?b.closest('[data-fib-form]'):null;
 if(f)fibSvara(f,b.dataset.fibSvar);
});
document.addEventListener('submit',e=>{if(e.target?.closest?.('[data-fib-form]'))e.preventDefault();});
