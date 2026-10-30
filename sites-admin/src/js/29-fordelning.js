// ---------- Fördelning och mer pengar (180) ----------
// Tobias 2026-10-30: boarden godkänner, avslår eller ändrar fördelarens förslag; Tobias beviljar
// mer pengar (högst det begärda, bara den här månaden) och kan sänka ett beviljat belopp när han vill.
// Rutan visar läget, begäran med knapparna, fördelarens förslag och skuggjämförelsen mot utfallet.
// Det som inte kan läsas visas som okänt, aldrig som noll.
const FORDELNING_SCHEMAS={"besluta.args":@contract("rpc/zeus_budget_besluta.args.schema.json"),"sank.args":@contract("rpc/zeus_budget_sank.args.schema.json")};
let fordelningBusy=false,fordelningGeneration=0,fordelningData=null;
const FORDELNING_STATUS={vantar:'Väntar på dig',beviljad:'Beviljad',avslagen:'Avslagen',sankt:'Sänkt'};
const FORDELNING_RISK={godkand:'Riskkontrollen godkände',revidera:'Riskkontrollen vill revidera',avvisad:'Riskkontrollen sade nej'};
const FORDELNING_BESLUT={godkand:'Boarden godkände',avslagen:'Boarden avslog',andrad:'Boarden ändrade'};
function fordelningManad(){return currentCostMonth()+'-01';}
function fordelningKr(v){const n=Number(v);return Number.isFinite(n)?n.toLocaleString('sv-SE',{minimumFractionDigits:0,maximumFractionDigits:2})+' kr':'okänt';}
function fordelningDatum(v){const t=Date.parse(v);return Number.isFinite(t)?new Date(t).toLocaleDateString('sv-SE',{timeZone:'Europe/Stockholm'}):'';}
// Ren funktion: läge, grundtak och månadens beviljade belopp. lage är null när det inte kunde läsas.
function fordelningStatusHtml(d){
 const lage=d.lage,till=d.skuggaTill,grund=Number(d.grundtak);
 const beviljat=(d.begaran||[]).filter(b=>b.manad===d.manad&&['beviljad','sankt'].includes(b.status)).reduce((s,b)=>s+Number(b.beviljat_sek||0),0);
 const lageText=lage==='skugga'?'Skuggläge'+(till?' till '+esc(till):'')+': förslagen sparas och jämförs med utfallet men flyttar inga pengar.'
  :lage==='skarp'?'Skarpt läge: ett godkänt förslag styr pengarna.':lage==='av'?'Fördelaren är avstängd.':'Fördelarens läge kunde inte läsas.';
 return '<p data-fd-lage="'+esc(lage||'okant')+'">'+lageText+'</p>'
  +'<p>Boardens tak den här månaden: <strong>'+(Number.isFinite(grund)?fordelningKr(grund+beviljat):'okänt')+'</strong>'
  +(Number.isFinite(grund)?' <span class="muted">('+fordelningKr(grund)+' grundtak'+(beviljat?' + '+fordelningKr(beviljat)+' beviljat':'')+')</span>':'')+'</p>';
}
// Ren funktion: begäran om mer pengar. Bara den här månadens begäran kan beslutas eller sänkas.
function fordelningBegaranHtml(rows,manad){
 if(!Array.isArray(rows))return '<p class="muted">Begäran kunde inte hämtas. Läget är okänt.</p>';
 if(!rows.length)return '<p class="muted">Boarden har inte begärt mer pengar.</p>';
 const dis=fordelningBusy?' disabled':'';
 return rows.map(b=>{
  const id=esc(b.id),denna=b.manad===manad,begart=Number(b.begart_sek);
  let html='<article class="fd-begaran" data-fd-begaran="'+id+'" data-fd-status="'+esc(b.status)+'"><div class="row row-mellan"><h4>'+fordelningKr(begart)+' begärt · '+esc(String(b.manad||'').slice(0,7))+'</h4><span class="badge">'+esc(FORDELNING_STATUS[b.status]||b.status)+'</span></div>'
   +'<p>'+esc(b.motivering)+'</p>';
  if(b.status!=='vantar')html+='<p class="muted">Beviljat: '+fordelningKr(b.beviljat_sek)+(b.status==='sankt'&&b.ursprungligt_beviljat_sek!=null?' (först '+fordelningKr(b.ursprungligt_beviljat_sek)+')':'')+(b.kommentar?' · '+esc(b.kommentar):'')+'</p>';
  if(denna&&b.status==='vantar'){
   html+='<form class="delivery-form" data-fd-besluta="'+id+'" data-fd-begart="'+esc(String(begart))+'">'
    +'<label>Belopp att bevilja (kr)<input name="belopp" type="number" min="0" max="'+esc(String(begart))+'" step="1" required value="'+esc(String(begart))+'"></label>'
    +'<label>Kommentar (valfri)<input name="kommentar" maxlength="2000"></label>'
    +'<div class="row"><button type="submit" class="primary" value="hela"'+dis+'>Bevilja '+fordelningKr(begart)+'</button>'
    +'<button type="submit" value="belopp"'+dis+'>Bevilja beloppet</button>'
    +'<button type="submit" class="danger" value="avsla"'+dis+'>Avslå</button></div></form>';
  }else if(denna&&['beviljad','sankt'].includes(b.status)&&Number(b.beviljat_sek)>0){
   html+='<details><summary>Sänk beloppet</summary><form class="delivery-form" data-fd-sank="'+id+'" data-fd-beviljat="'+esc(String(b.beviljat_sek))+'">'
    +'<label>Nytt belopp (kr)<input name="belopp" type="number" min="0" max="'+esc(String(Math.max(0,Number(b.beviljat_sek)-1)))+'" step="1" required value="0"></label>'
    +'<label>Kommentar (valfri)<input name="kommentar" maxlength="2000"></label>'
    +'<button type="submit" class="danger"'+dis+'>Sänk</button></form><p class="muted">Taket kan inte hamna under det som redan är förbrukat.</p></details>';
  }
  return html+'</article>';
 }).join('');
}
// Ren funktion: fördelarens förslag med poster och boardens beslut.
function fordelningForslagHtml(forslag,beslut,namn){
 if(!Array.isArray(forslag))return '<p class="muted">Förslagen kunde inte hämtas. Läget är okänt.</p>';
 if(!forslag.length)return '<p class="muted">Fördelaren har inte lämnat något förslag än.</p>';
 const perForslag=new Map((beslut||[]).map(b=>[b.forslag_id,b]));
 return forslag.map(f=>{
  const b=perForslag.get(f.id),poster=Array.isArray(f.poster)?f.poster:[];
  return '<article class="fd-forslag" data-fd-forslag="'+esc(f.id)+'"><div class="row row-mellan"><h4>'+esc(String(f.manad||'').slice(0,7))+' · version '+esc(String(f.version))+'</h4>'
   +'<span class="badge">'+(f.lage==='skugga'?'Skugga':'Skarpt')+'</span></div>'
   +'<p><strong>'+fordelningKr(f.summa_sek)+'</strong> av '+fordelningKr(f.tak_sek)+' · '+esc(FORDELNING_RISK[f.risk_beslut]||f.risk_beslut)
   +' · '+(b?esc(FORDELNING_BESLUT[b.beslut]||b.beslut)+(b.motivering?': '+esc(b.motivering):''):'Boarden har inte beslutat')+'</p>'
   +(poster.length?'<table><thead><tr><th>Projekt</th><th>Belopp</th><th>Motivering</th></tr></thead><tbody>'+poster.map(p=>
     '<tr><td>'+esc(namn.get(p.project_id)||'Okänt projekt')+'</td><td>'+fordelningKr(p.belopp_sek)+'</td><td>'+esc(p.motivering)+'</td></tr>').join('')+'</tbody></table>'
    :'<p class="muted">Inga projekt fick pengar i förslaget.</p>')
   +'<details><summary>Sammanfattning</summary><p class="fd-text">'+esc(f.sammanfattning)+'</p></details></article>';
 }).join('');
}
// Ren funktion: skuggjämförelse, föreslaget belopp mot uppmätt utfall per projekt.
function fordelningSkuggaHtml(forslag,utfall,namn){
 if(!Array.isArray(forslag)||!Array.isArray(utfall))return '<p class="muted">Utfallet kunde inte hämtas. Jämförelsen är okänd.</p>';
 const rader=[];
 for(const f of forslag){
  const poster=Array.isArray(f.poster)?f.poster:[],matt=utfall.filter(u=>u.forslag_id===f.id);
  const projekt=[...new Set([...poster.map(p=>p.project_id),...matt.map(u=>u.project_id)])];
  for(const pid of projekt){
   const p=poster.find(x=>x.project_id===pid),u=matt.find(x=>x.project_id===pid);
   rader.push('<tr><td>'+esc(String(f.manad||'').slice(0,7))+' v'+esc(String(f.version))+'</td><td>'+esc(namn.get(pid)||'Okänt projekt')+'</td><td>'+fordelningKr(p?p.belopp_sek:0)+'</td>'
    +(u?'<td>'+fordelningKr(u.forbrukat_sek)+'</td><td>'+fordelningKr(u.intakt_sek)+'</td><td>'+esc(String(u.leveranser))+'</td>':'<td colspan="3" class="muted">Inget utfall mätt än</td>')+'</tr>');
  }
 }
 if(!rader.length)return '<p class="muted">Inget att jämföra än: förslagen har inga projekt och inget utfall är mätt.</p>';
 return '<table data-fd-skugga><thead><tr><th>Förslag</th><th>Projekt</th><th>Föreslaget</th><th>Förbrukat</th><th>Intäkt</th><th>Leveranser</th></tr></thead><tbody>'+rader.join('')+'</tbody></table>';
}
// Ren funktion: argumenten till RPC:n från formulärets knapp. null när beloppet är ogiltigt.
function fordelningArgs(typ,id,knapp,belopp,kommentar,grans){
 const k=String(kommentar||'').trim()||null,n=Number(belopp);
 if(typ==='besluta'){
  const v=knapp==='hela'?grans:knapp==='avsla'?0:n;
  if(!Number.isFinite(v)||v<0||v>grans)return null;
  return {p_id:id,p_beviljat:v,p_kommentar:k};
 }
 if(!Number.isFinite(n)||n<0||n>=grans)return null;
 return {p_id:id,p_nytt:n,p_kommentar:k};
}
// ---------- Fördelning och mer pengar DOM ----------
async function loadFordelning(){
 const host=$('fordelningBody');if(!host)return;
 const generation=++fordelningGeneration;
 const las=async q=>{const r=await q;return r.error?null:r.data;};
 const [lage,inst,begaran,forslag,beslut,utfall,projekt]=await Promise.all([
  sb.rpc('zeus_fordelning_lage').then(r=>r.error?null:r.data,()=>null),
  las(sb.from('zeus_installningar').select('nyckel,varde').in('nyckel',['boardos.manadstak_sek','fordelning.skugga_till'])).catch(()=>null),
  las(sb.from('zeus_budgetbegaran').select('*').order('skapad_at',{ascending:false}).limit(12)).catch(()=>null),
  las(sb.from('zeus_fordelning_forslag').select('*').order('skapad_at',{ascending:false}).limit(6)).catch(()=>null),
  las(sb.from('zeus_fordelning_beslut').select('*').order('beslutad_at',{ascending:false}).limit(12)).catch(()=>null),
  las(sb.from('zeus_fordelning_utfall').select('*').order('matt_at',{ascending:false}).limit(120)).catch(()=>null),
  las(sb.from('board_projects').select('id,name')).catch(()=>null)
 ]);
 if(generation!==fordelningGeneration)return;
 const iv=k=>Array.isArray(inst)?(inst.find(r=>r.nyckel===k)||{}).varde:undefined;
 const namn=new Map((projekt||[]).map(p=>[p.id,p.name]));
 fordelningData={manad:fordelningManad(),lage:typeof lage==='string'?lage:null,skuggaTill:typeof iv('fordelning.skugga_till')==='string'?iv('fordelning.skugga_till'):null,
  grundtak:iv('boardos.manadstak_sek')===undefined?NaN:Number(iv('boardos.manadstak_sek')),begaran};
 host.innerHTML=fordelningStatusHtml(fordelningData)
  +'<h3>Begäran om mer pengar</h3>'+fordelningBegaranHtml(begaran,fordelningData.manad)
  +'<h3>Fördelarens förslag</h3>'+fordelningForslagHtml(forslag,beslut,namn)
  +'<h3>Skuggjämförelse</h3>'+fordelningSkuggaHtml(forslag,utfall,namn);
}
document.addEventListener('submit',async e=>{
 const f=e.target.closest('[data-fd-besluta],[data-fd-sank]');if(!f)return;e.preventDefault();if(fordelningBusy)return;
 const besluta='fdBesluta' in f.dataset,knapp=e.submitter?.value||'belopp';
 const grans=Number(besluta?f.dataset.fdBegart:f.dataset.fdBeviljat);
 const args=fordelningArgs(besluta?'besluta':'sank',besluta?f.dataset.fdBesluta:f.dataset.fdSank,knapp,f.elements.belopp.value,f.elements.kommentar.value,grans);
 const msg=$('fordelningMessage');
 if(!args||!schemaCheck(FORDELNING_SCHEMAS[besluta?'besluta.args':'sank.args'],args)){msg.textContent=besluta?'Ange ett belopp mellan 0 och det begärda.':'Ange ett belopp lägre än det beviljade.';return;}
 const text=besluta?(args.p_beviljat===0?'Avslå begäran?':'Bevilja '+fordelningKr(args.p_beviljat)+'? Det höjer boardens tak bara den här månaden.'):'Sänk det beviljade beloppet till '+fordelningKr(args.p_nytt)+'?';
 if(!confirm(text))return;
 fordelningBusy=true;f.querySelectorAll('button').forEach(b=>{b.disabled=true;});
 try{
  const r=await (besluta?sb.rpc('zeus_budget_besluta',args):sb.rpc('zeus_budget_sank',args));
  msg.textContent=r.error?String(r.error.message||'Beslutet kunde inte sparas.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300)
   :besluta?(args.p_beviljat===0?'Begäran är avslagen.':fordelningKr(args.p_beviljat)+' är beviljat för den här månaden.'):'Beloppet är sänkt till '+fordelningKr(args.p_nytt)+'.';
 }catch{msg.textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{fordelningBusy=false;await loadFordelning();}
});
if($('fordelningRefresh'))$('fordelningRefresh').onclick=()=>loadFordelning();
const _fordelningLoadCosts=loadCosts;
loadCosts=function(force){return Promise.all([_fordelningLoadCosts(force),loadFordelning()]).then(r=>r[0]);};
// ---------- End fördelning och mer pengar ----------
