// ---------- v3: Global → Arkiv ----------
// Avslagna idéer (zeus_ide_status), stoppade projekt (board_projects), stoppade beställningar
// (zeus_bestallning_status) och avbrutna uppdrag (agent_tasks), med historik och kostnader. Samma
// källor och regler som nuvarande sidas arkiv (14-navigation.js): alla sidor läses i omgångar om 200.
// Varje källa läses för sig och prövas mot sitt kontrakt eller sin form; en källa som inte kan läsas
// visas som okänd, aldrig som tom. Sökningen filtrerar bara det som redan är läst. Den enda
// skrivningen är Återuppta idé (zeus_ide_ateruppta, 122), som i 06-ideas.js.
const ARK_V3={
 ide:@contract("views/zeus_ide_status.row.schema.json"),
 bestallning:@contract("views/zeus_bestallning_status.row.schema.json"),
 aterupptaArgs:@contract("rpc/zeus_ide_ateruppta.args.schema.json"),
 aterupptaSvar:@contract("rpc/zeus_ide_ateruppta.response.schema.json")
};
const ARK_SIDA=200;
const ARK_OSAKER='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera arkivet och kontrollera idéns status före ett nytt försök. Automatisk omsändning är avstängd.';
const ARK_KOD={'KÖR':'Kör','ÄNDRA':'Ändra','VÄNTA':'Vänta','STOPPA':'Stoppa','OKLAR':'Oklar'};
const ARK_KALLA={tobias:'Din idé',github:'GitHub',bevakning:'Bevakningen'};
const ARK_DELAR=[['ideer','Avslagna idéer','Inga avslagna idéer.'],['projekt','Stoppade projekt','Inga stoppade projekt.'],['bestallningar','Stoppade beställningar','Inga stoppade beställningar.'],['uppdrag','Avbrutna körningar','Inga avbrutna körningar.']];
let arkData=null,arkSok='',arkUpptagen=false,arkOsaker=false,arkListorRitade='';
// Alla rader med given status, 200 åt gången, nyast först (14 archiveRows).
async function arkRader(tabell,statusar,ok,namn){
 const rader=[];
 for(let start=0;;start+=ARK_SIDA){
  const r=await sb.from(tabell).select('*').in('status',statusar).order('created_at',{ascending:false}).range(start,start+ARK_SIDA-1);
  if(r.error||!Array.isArray(r.data))throw new Error(namn+' kunde inte läsas');
  if(!r.data.every(x=>ok(x)&&statusar.includes(x.status)))throw new Error(namn+': en rad följer inte kontraktet');
  rader.push(...r.data);if(r.data.length<ARK_SIDA)break;
 }
 return rader;
}
async function lasArkiv(){
 const [ideer,projekt,bestallningar,uppdrag]=await Promise.all([
  las(()=>arkRader('zeus_ide_status',['avslagen'],x=>schemaCheck(ARK_V3.ide,x),'Avslagna idéer')),
  las(()=>arkRader('board_projects',['dödad'],pfArProjekt,'Stoppade projekt')),
  las(()=>arkRader('zeus_bestallning_status',['stoppad'],x=>schemaCheck(ARK_V3.bestallning,x),'Stoppade beställningar')),
  las(()=>arkRader('agent_tasks',['aborted','cancelled'],pfArUppdrag,'Avbrutna körningar'))
 ]);
 return {ideer,projekt,bestallningar,uppdrag,lastAt:new Date().toISOString()};
}
// Styrelsens uttryckliga bedömningar i utlåtandet (06 ideaAssessment); inget räknas fram i efterhand.
function arkBedomning(text){
 const rader=String(text||'').split(/\r?\n/),falt=[
  {etikett:'Arbetsinsats',nyckel:'EFFORT',varden:['S','M','L'],ord:{S:'Liten',M:'Medel',L:'Stor'}},
  {etikett:'Teknisk svårighet',nyckel:'TEKNISK SVÅRIGHET',varden:['LÅG','MEDEL','HÖG']},
  {etikett:'Affärspotential',nyckel:'AFFÄRSPOTENTIAL',varden:['LÅG','MEDEL','HÖG','OSÄKER']}
 ];
 return falt.map(f=>{
  const rad=rader.find(l=>l.trim().toLocaleUpperCase('sv-SE').startsWith(f.nyckel+':'));
  const m=rad?.match(/^\s*[^:]+:\s*([^—–-]+?)\s*[—–-]\s*(.+?)\s*$/u);
  const v=m?.[1].trim().toLocaleUpperCase('sv-SE'),ok=f.varden.includes(v);
  return {etikett:f.etikett,varde:ok?(f.ord?.[v]||v.toLocaleLowerCase('sv-SE')):null,skal:ok?m[2].trim().slice(0,220):null};
 });
}
function arkBedomningHtml(text){
 const b=arkBedomning(text);
 return '<ul class="ark-bedomning">'+b.map(x=>'<li><span class="dampad">'+esc(x.etikett)+'</span><b>'+esc(x.varde||'Saknas')+'</b><span>'+esc(x.skal||'Styrelsen har inte angett en bedömning i detta utlåtande.')+'</span></li>').join('')+'</ul>'
  +(b.every(x=>x.varde)?'':'<p class="dampad">Äldre utlåtanden saknar ibland dessa bedömningar. Inga nivåer har räknats fram i efterhand.</p>');
}
// Läsbar uppdragstitel utan markörer (12 recentTaskTitle).
function arkUppdragTitel(goal){
 const text=String(goal||'').replace(/^(\[[^\]]+\]\s*)+/,'').trim();
 const projekt=text.match(/(?:projektet|projekt)\s+["“]([^"”]+)["”]/i),typ=/\bRESEARCH\b/i.test(text)?'Research':null;
 const titel=projekt?projekt[1]+(typ?' · '+typ:''):text.split(/\n/)[0]||'Uppdrag';
 const tecken=Array.from(titel);
 return tecken.length>90?tecken.slice(0,89).join('')+'…':titel;
}
const arkDatum=v=>{if(!v)return '';const d=new Date(v);return Number.isNaN(d.getTime())?'':d.toLocaleDateString('sv-SE',{timeZone:'Europe/Stockholm'});};
const arkKostnad=v=>v===null||v===undefined||!Number.isFinite(Number(v))?'kostnad saknas':kr(v);
// En post: titel, orsak, datum och status i raden; meta och innehåll när den fälls ut. text är det sökningen matchar.
function arkPost(o){
 const html='<details class="ark-post"'+(o.id?' data-ark-post="'+esc(o.id)+'"':'')+'><summary><span class="ark-titel">'+esc(o.titel)+(o.orsak?'<small class="dampad"> · '+esc(o.orsak)+'</small>':'')+'</span>'
  +'<span class="ark-nar">'+(o.datum?'<small class="dampad">'+esc(arkDatum(o.datum))+'</small> ':'')+'<span class="chip">'+esc(o.status)+'</span></span></summary>'
  +'<div class="ark-kropp"><p class="dampad">'+esc(o.meta)+'</p>'+o.kropp+'</div></details>';
 return {html,text:[o.titel,o.orsak,arkDatum(o.datum),o.status,o.meta,...o.sok].join(' ').toLocaleLowerCase('sv-SE')};
}
function arkIdePost(r){
 const knapp=arkOsaker?'<p class="dampad">Återuppta är avstängt tills du har uppdaterat arkivet och kontrollerat idéns status.</p>'
  :'<div class="rad"><button type="button" data-ark-ateruppta="'+esc(r.ide_id)+'"'+(arkUpptagen?' disabled':'')+'>Återuppta idén</button><span class="dampad">Idén går tillbaka till Väntar på dig om Styrelsen har lämnat ett utlåtande, annars till analys.</span></div>';
 return arkPost({id:r.ide_id,titel:r.titel,status:'Avslagen',datum:r.created_at,
  orsak:r.board_kod?'Styrelsen rekommenderade '+(ARK_KOD[r.board_kod]||r.board_kod):'Utan Styrelsens rekommendation',
  meta:tid(r.created_at)+' · '+(ARK_KALLA[r.kalla]||'Annan källa'),
  kropp:'<p>'+esc(r.kort?.problem||'')+'</p>'+(r.board_utlatande?arkBedomningHtml(r.board_utlatande)+'<h3>Styrelsen</h3><p class="utv-text">'+esc(r.board_utlatande)+'</p>':'')+knapp,
  sok:[r.kort?.problem,r.board_utlatande]});
}
function arkProjektPost(r){
 return arkPost({titel:r.name||'Projekt',status:'Stoppat',datum:r.closed_at||r.updated_at||r.created_at,orsak:r.phase||'Projektet är stoppat',
  meta:tid(r.created_at)+(r.slug?' · '+r.slug:''),
  kropp:'<p>'+esc(r.thesis||'Projektbeskrivning saknas.')+'</p>'+(r.next_action?'<h3>Sista noterade nästa steg</h3><p>'+esc(r.next_action)+'</p>':''),
  sok:[r.thesis,r.next_action]});
}
function arkBestallningPost(r){
 return arkPost({titel:r.titel||'Beställning',status:'Stoppad',datum:r.created_at,orsak:'förbrukat '+arkKostnad(r.forbrukat_sek),
  meta:tid(r.created_at)+' · '+r.ronder+' ronder · förbrukat '+arkKostnad(r.forbrukat_sek),
  kropp:'<p>Beställningen har stoppats. Historik och kostnad finns kvar i Zeus.</p>'+(r.branch?'<p>Gren: <code>'+esc(r.branch)+'</code></p>':''),
  sok:[r.branch]});
}
function arkUppdragPost(r){
 return arkPost({titel:arkUppdragTitel(r.goal),status:'Avslaget',datum:r.created_at,orsak:arkKostnad(r.cost_sek),
  meta:tid(r.created_at)+' · '+arkKostnad(r.cost_sek),
  kropp:'<h3>Uppdrag</h3><p class="utv-text">'+esc(r.goal||'')+'</p><h3>Resultat eller fel</h3><p class="utv-text">'+esc(r.result||r.error||'Inget resultat registrerat.')+'</p>',
  sok:[r.goal,r.result,r.error]});
}
const ARK_POST={ideer:arkIdePost,projekt:arkProjektPost,bestallningar:arkBestallningPost,uppdrag:arkUppdragPost};
function arkListor(d){
 const q=arkSok.trim().toLocaleLowerCase('sv-SE');let visas=0,totalt=0;
 const delar=ARK_DELAR.map(([k,rubrik,tom])=>{
  const del=d[k];
  if(del.fel)return kortFel(rubrik,del.fel+'; arkivet är okänt här, inte tomt','ark-'+k);
  const poster=del.data.map(ARK_POST[k]),traff=poster.filter(p=>!q||p.text.includes(q));
  visas+=traff.length;totalt+=poster.length;
  return '<section class="kort" id="ark-'+k+'"><h2>'+esc(rubrik)+' · '+(q?traff.length+' av '+poster.length:poster.length)+'</h2>'
   +(traff.length?traff.map(p=>p.html).join(''):'<p class="dampad">'+esc(q&&poster.length?'Inga träffar för sökningen.':tom)+'</p>')+'</section>';
 });
 return {html:delar.join(''),info:q?'Visar '+visas+' av '+totalt+' poster.':''};
}
function arkHuvud(d){
 const fel=ARK_DELAR.filter(([k])=>d[k].fel).length;
 return '<section class="kort"><div class="rad ark-huvud"><p class="dampad">Stoppade projekt, avslagna idéer och avbrutet arbete finns kvar här med historik och registrerade kostnader. Inget arkiveras eller raderas härifrån.</p><button type="button" data-ark-uppdatera>Uppdatera arkivet</button></div>'
  +'<p role="status" id="arkStatus">'+(arkOsaker?ARK_OSAKER:fel?esc(fel+' av 4 delar kunde inte läsas. De visas som okända, inte som tomma.'):'Historiken är uppdaterad '+esc(tid(d.lastAt))+'. Kostnaderna ligger kvar i redovisningen.')+'</p>'
  +'<label for="arkSok">Sök i arkivet</label><input id="arkSok" type="search" placeholder="Titel, orsak, datum eller text" autocomplete="off" maxlength="200" value="'+esc(arkSok)+'">'
  +'<p class="dampad" id="arkSokInfo" aria-live="polite"></p></section>';
}
// Listorna skrivs bara om när innehållet har ändrats, så att en utfälld post inte fälls ihop
// vid omritningen var 20:e sekund, och sökrutan behåller fokus medan ägaren skriver.
function arkRita(){
 const vy=$('vy'),l=arkListor(arkData);
 if(vy.querySelector?.('#arkListor')){
  const s=$('arkStatus'),ny=arkHuvud(arkData).match(/id="arkStatus">([\s\S]*?)<\/p>/)[1];
  if(s&&s.innerHTML!==ny)s.innerHTML=ny;
  if(arkListorRitade!==l.html){$('arkListor').innerHTML=l.html;arkListorRitade=l.html;}
 }else{
  vy.innerHTML=arkHuvud(arkData)+'<div id="arkListor">'+l.html+'</div>';arkListorRitade=l.html;
 }
 const info=$('arkSokInfo');if(info)info.textContent=l.info;
}
async function vyArkiv(){
 const aktuell=vyLasning('arkiv');if(!aktuell())return;
 const data=await lasArkiv();
 if(!aktuell())return;
 arkData=data;arkRita();
}
function arkSokOm(v){arkSok=String(v||'').slice(0,200);if(arkData)arkRita();}
// Återuppta: bara en avslagen idé som visas, efter bekräftelse, med argument som följer kontraktet.
// Ett svar som inte följer kontraktet räknas inte som klart och skickas aldrig om automatiskt.
async function arkAteruppta(id){
 const rad=arkData?.ideer?.data?.find(r=>r.ide_id===id&&r.status==='avslagen');
 const args={p_ide:id},status=$('arkStatus');
 if(!rad||arkUpptagen||arkOsaker||!schemaCheck(ARK_V3.aterupptaArgs,args))return false;
 if(!confirm('Återuppta '+rad.titel+'?\nIdén går tillbaka till Väntar på dig om Styrelsen har lämnat ett utlåtande, annars till analys.'))return false;
 arkUpptagen=true;if(status)status.textContent='Skickar…';
 let klar=false;
 try{
  const r=await sb.rpc('zeus_ide_ateruppta',args);
  if(r.error?.message?.includes('zeus_spärr:')){if(status)status.textContent=r.error.message.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,1000);return false;}
  if(r.error||!schemaCheck(ARK_V3.aterupptaSvar,r.data)||r.data.ide_id!==id||!['vantar_godkannande','analys'].includes(r.data.status))throw new Error('obekräftat');
  klar=true;
 }catch{
  arkOsaker=true;arkListorRitade='';arkRita();
  if(status)status.textContent=ARK_OSAKER;
  return false;
 }finally{arkUpptagen=false;}
 toast('Idén är återupptagen.');await vyArkiv();
 return klar;
}
document.addEventListener('click',e=>{
 const a=e.target?.closest?.('[data-ark-ateruppta]');if(a){arkAteruppta(a.dataset.arkAteruppta);return;}
 if(e.target?.closest?.('[data-ark-uppdatera]')){arkOsaker=false;arkListorRitade='';vyArkiv();}
});
document.addEventListener('input',e=>{if(e.target?.id==='arkSok')arkSokOm(e.target.value);});
