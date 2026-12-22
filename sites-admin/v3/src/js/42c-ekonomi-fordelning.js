// ---------- v3: Ekonomi → fördelning och begäran om mer pengar ----------
// Samma källor och skrivningar som nuvarande sidas 29 (180): fördelarens läge, boardens tak, begäran om
// mer pengar (zeus_budget_besluta, zeus_budget_sank), förslagen och skuggjämförelsen. Varje källa läses
// för sig och prövas; det som inte kan läsas visas som okänt, aldrig som noll. Ett beslut prövas mot
// args-kontraktet, kräver confirm() och räknas klart först när begäran läses om och har det beslutade
// läget (RPC:erna svarar utan innehåll). Ett svar som inte kan bekräftas låser nya beslut tills ägaren
// har kontrollerat läget.
const FD_V3={besluta:@contract("rpc/zeus_budget_besluta.args.schema.json"),sank:@contract("rpc/zeus_budget_sank.args.schema.json")};
const FD_STATUS={vantar:'Väntar på dig',beviljad:'Beviljad',avslagen:'Avslagen',sankt:'Sänkt'};
const FD_RISK={godkand:'Riskkontrollen godkände',revidera:'Riskkontrollen vill revidera',avvisad:'Riskkontrollen sade nej'};
const FD_BESLUT={godkand:'Boarden godkände',avslagen:'Boarden avslog',andrad:'Boarden ändrade'};
const FD_OBEKRAFTAT='Svaret kunde inte bekräftas. Beslutet kan ha sparats. Uppdatera och kontrollera läget före ett nytt försök.';
let fdData=null,fdUpptagen=false,fdOsaker=false,fdMeddelande='';
const fdTal=v=>v!==null&&v!==''&&Number.isFinite(Number(v));
const fdManadNu=()=>ekNuManad()+'-01';
// ---- lokal formprövning (tabellerna i 180 har inga vykontrakt) ----
const fdArBegaran=b=>!!b&&PF_UUID.test(String(b.id))&&/^\d{4}-\d{2}-01$/.test(String(b.manad))&&fdTal(b.begart_sek)&&typeof b.motivering==='string'
 &&Object.hasOwn(FD_STATUS,b.status)&&(b.beviljat_sek==null||fdTal(b.beviljat_sek))&&(b.ursprungligt_beviljat_sek==null||fdTal(b.ursprungligt_beviljat_sek))&&(b.kommentar==null||typeof b.kommentar==='string');
const fdArPost=p=>!!p&&typeof p.project_id==='string'&&fdTal(p.belopp_sek)&&(p.motivering==null||typeof p.motivering==='string');
const fdArForslag=f=>!!f&&PF_UUID.test(String(f.id))&&typeof f.manad==='string'&&Number.isInteger(f.version)&&['skugga','skarp'].includes(f.lage)
 &&Array.isArray(f.poster)&&f.poster.every(fdArPost)&&fdTal(f.summa_sek)&&fdTal(f.tak_sek)&&typeof f.risk_beslut==='string'&&(f.sammanfattning==null||typeof f.sammanfattning==='string');
const fdArBeslut=b=>!!b&&typeof b.forslag_id==='string'&&typeof b.beslut==='string'&&(b.motivering==null||typeof b.motivering==='string');
const fdArUtfall=u=>!!u&&typeof u.forslag_id==='string'&&typeof u.project_id==='string'&&fdTal(u.forbrukat_sek)&&fdTal(u.intakt_sek)&&Number.isInteger(u.leveranser);
async function fdLasLista(tabell,ordning,n,ar,namn){
 const d=await lasTabell(sb.from(tabell).select('*').order(ordning,{ascending:false}).limit(n),namn);
 if(!d.every(ar))throw new Error(namn+' har oväntad form');
 return d;
}
async function lasFordelning(){
 const [lage,inst,begaran,forslag,beslut,utfall,projekt]=await Promise.all([
  las(async()=>{const {data,error}=await sb.rpc('zeus_fordelning_lage');if(error||!['skugga','skarp','av'].includes(data))throw new Error('Fördelarens läge kunde inte läsas');return data;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_installningar').select('nyckel,varde').in('nyckel',['boardos.manadstak_sek','fordelning.skugga_till']),'Taket');if(!d.every(r=>typeof r?.nyckel==='string'))throw new Error('Taket har oväntad form');return d;}),
  las(()=>fdLasLista('zeus_budgetbegaran','skapad_at',12,fdArBegaran,'Begäran om mer pengar')),
  las(()=>fdLasLista('zeus_fordelning_forslag','skapad_at',6,fdArForslag,'Förslagen')),
  las(()=>fdLasLista('zeus_fordelning_beslut','beslutad_at',12,fdArBeslut,'Boardens beslut')),
  las(()=>fdLasLista('zeus_fordelning_utfall','matt_at',120,fdArUtfall,'Utfallet')),
  las(async()=>new Map((await lasTabell(sb.from('board_projects').select('id,name').limit(500),'Projektnamnen')).map(p=>[p.id,p.name])))
 ]);
 return {manad:fdManadNu(),lage,inst,begaran,forslag,beslut,utfall,namn:projekt.data||new Map()};
}
// Ren funktion: argumenten från formulärets knapp (29 fordelningArgs). null när beloppet är ogiltigt.
function fdArgs(typ,id,knapp,belopp,kommentar,grans){
 const k=String(kommentar||'').trim()||null,n=belopp===''||belopp==null?NaN:Number(belopp);
 if(typ==='besluta'){
  const v=knapp==='hela'?grans:knapp==='avsla'?0:n;
  if(!Number.isFinite(v)||v<0||v>grans)return null;
  return {p_id:id,p_beviljat:v,p_kommentar:k};
 }
 if(!Number.isFinite(n)||n<0||n>=grans)return null;
 return {p_id:id,p_nytt:n,p_kommentar:k};
}
const fdKr=v=>fdTal(v)?kr(v):'okänt';
const fdAv=()=>fdUpptagen||fdOsaker?' disabled':'';
function fdLageHtml(d){
 const iv=k=>d.inst.fel?undefined:(d.inst.data.find(r=>r.nyckel===k)||{}).varde;
 const lage=d.lage.data,till=iv('fordelning.skugga_till'),grund=d.inst.fel||iv('boardos.manadstak_sek')==null?NaN:Number(iv('boardos.manadstak_sek'));
 const text=d.lage.fel?'Fördelarens läge kunde inte läsas. Läget är okänt.':lage==='skugga'?'Skuggläge'+(typeof till==='string'?' till '+esc(till):'')+': förslagen sparas och jämförs med utfallet men flyttar inga pengar.'
  :lage==='skarp'?'Skarpt läge: ett godkänt förslag styr pengarna.':'Fördelaren är avstängd.';
 const beviljat=d.begaran.fel?NaN:d.begaran.data.filter(b=>b.manad===d.manad&&['beviljad','sankt'].includes(b.status)).reduce((s,b)=>s+Number(b.beviljat_sek||0),0);
 return '<p>'+text+'</p><p>Boardens tak den här månaden: <b class="num">'+(Number.isFinite(grund)&&Number.isFinite(beviljat)?kr(grund+beviljat):'okänt')+'</b>'
  +(Number.isFinite(grund)?' <span class="dampad">('+kr(grund)+' grundtak'+(beviljat>0?' + '+kr(beviljat)+' beviljat':'')+')</span>':'')+'</p>';
}
function fdBegaranHtml(d){
 if(d.begaran.fel)return '<p role="alert">'+esc(d.begaran.fel)+'. Läget är okänt.</p>';
 if(!d.begaran.data.length)return '<p class="dampad">Boarden har inte begärt mer pengar.</p>';
 return d.begaran.data.map(b=>{
  const denna=b.manad===d.manad,begart=Number(b.begart_sek);
  let h='<article class="beslut" data-fd-begaran="'+esc(b.id)+'"><div class="huvud"><span class="chip">'+esc(FD_STATUS[b.status])+'</span><span class="nar">'+esc(b.manad.slice(0,7))+'</span></div><div class="kropp"><h3>'+fdKr(begart)+' begärt</h3><p>'+esc(b.motivering)+'</p>';
  if(b.status!=='vantar')h+='<p class="dampad">Beviljat: '+fdKr(b.beviljat_sek)+(b.status==='sankt'&&b.ursprungligt_beviljat_sek!=null?' (först '+fdKr(b.ursprungligt_beviljat_sek)+')':'')+(b.kommentar?' · '+esc(b.kommentar):'')+'</p>';
  if(denna&&b.status==='vantar')h+='<form data-fd-form="besluta" data-id="'+esc(b.id)+'"><label>Belopp att bevilja (kr) <input name="belopp" type="number" min="0" max="'+esc(String(begart))+'" step="1" value="'+esc(String(begart))+'"></label> <label>Kommentar (valfri) <input name="kommentar" maxlength="2000"></label>'
   +'<div class="rad"><button type="submit" class="ja" value="hela"'+fdAv()+'>Bevilja '+fdKr(begart)+'</button><button type="submit" value="belopp"'+fdAv()+'>Bevilja beloppet</button><button type="submit" class="nej" value="avsla"'+fdAv()+'>Avslå</button></div></form>';
  else if(denna&&['beviljad','sankt'].includes(b.status)&&Number(b.beviljat_sek)>0)h+='<details><summary>Sänk beloppet</summary><form data-fd-form="sank" data-id="'+esc(b.id)+'"><label>Nytt belopp (kr) <input name="belopp" type="number" min="0" max="'+esc(String(Math.max(0,Number(b.beviljat_sek)-1)))+'" step="1" value="0"></label> <label>Kommentar (valfri) <input name="kommentar" maxlength="2000"></label> <button type="submit"'+fdAv()+'>Sänk</button></form><p class="dampad">Taket kan inte hamna under det som redan är förbrukat.</p></details>';
  return h+'</div></article>';
 }).join('');
}
function fdForslagHtml(d){
 if(d.forslag.fel)return '<p role="alert">'+esc(d.forslag.fel)+'. Läget är okänt.</p>';
 if(!d.forslag.data.length)return '<p class="dampad">Fördelaren har inte lämnat något förslag än.</p>';
 const per=new Map((d.beslut.data||[]).map(b=>[b.forslag_id,b]));
 return d.forslag.data.map(f=>{
  const b=per.get(f.id);
  return '<article class="kort"><div class="rad"><h3>'+esc(f.manad.slice(0,7))+' · version '+esc(String(f.version))+'</h3><span class="chip">'+(f.lage==='skugga'?'Skugga':'Skarpt')+'</span></div>'
   +'<p><b class="num">'+fdKr(f.summa_sek)+'</b> av '+fdKr(f.tak_sek)+' · '+esc(FD_RISK[f.risk_beslut]||f.risk_beslut)+' · '+(d.beslut.fel?'boardens beslut är okänt':b?esc(FD_BESLUT[b.beslut]||b.beslut)+(b.motivering?': '+esc(b.motivering):''):'Boarden har inte beslutat')+'</p>'
   +(f.poster.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Förslagets poster"><table class="tabell"><thead><tr><th>Projekt</th><th class="num">Belopp</th><th>Motivering</th></tr></thead><tbody>'+f.poster.map(p=>'<tr><td>'+esc(d.namn.get(p.project_id)||'Okänt projekt')+'</td><td class="num">'+fdKr(p.belopp_sek)+'</td><td>'+esc(p.motivering||'')+'</td></tr>').join('')+'</tbody></table></div>':'<p class="dampad">Inga projekt fick pengar i förslaget.</p>')
   +(f.sammanfattning?'<details><summary>Sammanfattning</summary><p>'+esc(f.sammanfattning)+'</p></details>':'')+'</article>';
 }).join('');
}
function fdSkuggaHtml(d){
 if(d.forslag.fel||d.utfall.fel)return '<p role="alert">Utfallet kunde inte läsas. Jämförelsen är okänd.</p>';
 const rader=[];
 for(const f of d.forslag.data){
  const matt=d.utfall.data.filter(u=>u.forslag_id===f.id);
  for(const pid of new Set([...f.poster.map(p=>p.project_id),...matt.map(u=>u.project_id)])){
   const p=f.poster.find(x=>x.project_id===pid),u=matt.find(x=>x.project_id===pid);
   rader.push('<tr><td>'+esc(f.manad.slice(0,7))+' v'+esc(String(f.version))+'</td><td>'+esc(d.namn.get(pid)||'Okänt projekt')+'</td><td class="num">'+fdKr(p?p.belopp_sek:0)+'</td>'
    +(u?'<td class="num">'+fdKr(u.forbrukat_sek)+'</td><td class="num">'+fdKr(u.intakt_sek)+'</td><td class="num">'+esc(String(u.leveranser))+'</td>':'<td colspan="3" class="dampad">Inget utfall mätt än</td>')+'</tr>');
  }
 }
 if(!rader.length)return '<p class="dampad">Inget att jämföra än.</p>';
 return '<div class="tabell-rull" tabindex="0" role="region" aria-label="Skuggjämförelse"><table class="tabell"><thead><tr><th>Förslag</th><th>Projekt</th><th class="num">Föreslaget</th><th class="num">Förbrukat</th><th class="num">Intäkt</th><th class="num">Leveranser</th></tr></thead><tbody>'+rader.join('')+'</tbody></table></div>';
}
// Skuggläget i korthet (Tobias 2026-11-12: sidan var överinformativ): en rad om senaste förslaget, ingen rubrik för
// en begäran som inte finns, och förslagens motivering och skuggjämförelsen hopfällda. En begäran, ett läsfel i
// någon av källorna eller ett osäkert svar visas som förut, så att inget fel göms i den hopfällda delen.
function fdSkuggKortHtml(d){
 const f=!d.forslag.fel&&d.forslag.data.length?d.forslag.data[0]:null;
 const poster=f?f.poster.map(p=>esc(d.namn.get(p.project_id)||'Okänt projekt')+' '+fdKr(p.belopp_sek)).join(', '):'';
 return '<p>'+(f?'Senaste förslag ('+esc(f.manad.slice(0,7))+'): <b class="num">'+fdKr(f.summa_sek)+'</b> av '+fdKr(f.tak_sek)+(poster?' · '+poster:'')+'.':d.forslag.fel?'Förslagen kunde inte läsas.':'Fördelaren har inte lämnat något förslag än.')
  +' Ingen begäran om mer pengar.</p>';
}
async function ekFordelningHtml(){
 fdData=await lasFordelning();
 const kort=fdData.lage.data==='skugga'&&!fdOsaker&&!fdData.begaran.fel&&!fdData.begaran.data.length
  &&!fdData.forslag.fel&&!fdData.beslut.fel&&!fdData.utfall.fel;
 if(kort)return '<section class="kort" id="ekFordelning"><h2>Fördelning av pengar</h2>'+fdLageHtml(fdData)+fdSkuggKortHtml(fdData)
  +'<p class="dampad" role="status" id="fdStatus">'+esc(fdMeddelande)+'</p>'
  +'<details><summary>Förslagen med motivering och skuggjämförelsen</summary><h3>Fördelarens förslag</h3>'+fdForslagHtml(fdData)+'<h3>Skuggjämförelse</h3>'+fdSkuggaHtml(fdData)+'</details></section>';
 return '<section class="kort" id="ekFordelning"><h2>Fördelning och mer pengar</h2>'+fdLageHtml(fdData)
  +'<h3>Begäran om mer pengar</h3>'+fdBegaranHtml(fdData)
  +(fdOsaker?'<p><button type="button" data-fd-kontrollerat>Jag har kontrollerat läget</button></p>':'')
  +'<p class="dampad" role="status" id="fdStatus">'+esc(fdMeddelande)+'</p>'
  +'<h3>Fördelarens förslag</h3>'+fdForslagHtml(fdData)+'<h3>Skuggjämförelse</h3>'+fdSkuggaHtml(fdData)+'</section>';
}
function fdMeddela(t){fdMeddelande=t;const s=$('fdStatus');if(s)s.textContent=t;}
// Beslutet gäller en begäran som visas, för den här månaden och i rätt läge. Gränsen tas ur raden, inte ur sidan.
async function fdBeslut(typ,id,knapp,belopp,kommentar){
 if(fdUpptagen||fdOsaker||!fdData||fdData.begaran.fel)return false;
 const b=fdData.begaran.data.find(x=>x.id===id);
 if(!b||b.manad!==fdData.manad||(typ==='besluta'?b.status!=='vantar':!['beviljad','sankt'].includes(b.status)))return false;
 const args=fdArgs(typ,id,knapp,belopp,kommentar,Number(typ==='besluta'?b.begart_sek:b.beviljat_sek));
 if(!args||!schemaCheck(FD_V3[typ],args)){fdMeddela(typ==='besluta'?'Ange ett belopp mellan 0 och det begärda. Inget skickades.':'Ange ett belopp lägre än det beviljade. Inget skickades.');return false;}
 const fraga=typ==='besluta'?(args.p_beviljat===0?'Avslå begäran?':'Bevilja '+kr(args.p_beviljat)+'? Det höjer boardens tak bara den här månaden.'):'Sänk det beviljade beloppet till '+kr(args.p_nytt)+'?';
 if(!confirm(fraga))return false;
 fdUpptagen=true;fdMeddela('Sparar…');
 try{
  const r=await sb.rpc(typ==='besluta'?'zeus_budget_besluta':'zeus_budget_sank',args);
  if(r.error&&String(r.error.message||'').includes('zeus_spärr:')){fdMeddela('Beslutet nekades: '+String(r.error.message).replace(/^[\s\S]*?zeus_spärr:\s*/,'').slice(0,300));return false;}
  if(r.error)throw new Error('obekräftat');
  const x=await lasTabell(sb.from('zeus_budgetbegaran').select('*').eq('id',id).limit(1),'Begäran');
  const v=typeof args.p_beviljat==='number'?args.p_beviljat:args.p_nytt,vantat=typ==='sank'?'sankt':v===0?'avslagen':'beviljad';
  if(x.length!==1||!fdArBegaran(x[0])||x[0].id!==id||x[0].status!==vantat||Number(x[0].beviljat_sek)!==v)throw new Error('obekräftat');
  fdMeddela(typ==='sank'?'Beloppet är sänkt till '+kr(v)+'.':v===0?'Begäran är avslagen.':kr(v)+' är beviljat för den här månaden.');toast(fdMeddelande);return true;
 }catch{fdOsaker=true;fdMeddela(FD_OBEKRAFTAT);return false;}
 finally{fdUpptagen=false;await vyEkonomi();if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('ekonomi');}
}
async function fdKontrollerat(){
 if(!fdOsaker)return;
 await vyEkonomi();if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('ekonomi');
 if(confirm('Läget är omläst. Har du kontrollerat om beslutet redan sparats? Gör inget nytt försök om läget är oklart.')){fdOsaker=false;fdMeddelande='';await vyEkonomi();if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('ekonomi');}
}
document.addEventListener('submit',e=>{
 const f=e.target?.closest?.('[data-fd-form]');if(!f)return;e.preventDefault();
 const v=n=>String(f.querySelector?.('[name="'+n+'"]')?.value??'');
 fdBeslut(f.dataset.fdForm,f.dataset.id,e.submitter?.value||'belopp',v('belopp'),v('kommentar'));
});
document.addEventListener('click',e=>{if(e.target?.closest?.('[data-fd-kontrollerat]'))fdKontrollerat();});
