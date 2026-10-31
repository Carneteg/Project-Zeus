// 124: leveranssteg med utförandeläge (BO-ZEUS-01, Tobias 2026-10-19). Zeus föreslår
// läge per steg; bara ägaren beslutar, antar nya förslag, kompletterar underlaget,
// kvitterar manuellt arbete, kopplar projektuppdrag till automatiska steg och öppnar
// nästa period av återkommande arbete. Projektet visas aldrig som självständigt så
// länge ett steg är manuellt eller blockerat.
const LEVERANSSTEG_SCHEMAS={"row":@contract("views/zeus_leveranssteg_status.row.schema.json"),"utforande":@contract("views/zeus_projekt_utforande.row.schema.json"),"tid":@contract("views/zeus_manuell_tid.row.schema.json"),"besluta.args":@contract("rpc/zeus_leveranssteg_besluta.args.schema.json"),"besluta.response":@contract("rpc/zeus_leveranssteg_besluta.response.schema.json"),"kvittera.args":@contract("rpc/zeus_leveranssteg_kvittera.args.schema.json"),"kvittera.response":@contract("rpc/zeus_leveranssteg_kvittera.response.schema.json"),"verifiera.args":@contract("rpc/zeus_leveranssteg_verifiera.args.schema.json"),"verifiera.response":@contract("rpc/zeus_leveranssteg_verifiera.response.schema.json"),"ny_period.args":@contract("rpc/zeus_leveranssteg_ny_period.args.schema.json"),"ny_period.response":@contract("rpc/zeus_leveranssteg_ny_period.response.schema.json"),"koppla.args":@contract("rpc/zeus_leveranssteg_koppla_uppdrag.args.schema.json"),"koppla.response":@contract("rpc/zeus_leveranssteg_koppla_uppdrag.response.schema.json")};
const LEVERANSSTEG_LAGE={automatiskt:'Automatiskt',manuellt_godkant:'Manuellt godkänt',blockerat:'Blockerat'};
const LEVERANSSTEG_STATUS={oppen:'Öppet',kvitterad:'Kvitterat, väntar på verifiering',klar:'Klart'};
const LEVERANSSTEG_ATER={engang:'en gång',dagligen:'dagligen',veckovis:'varje vecka',manadsvis:'varje månad',kvartalsvis:'varje kvartal'};
const LEVERANSSTEG_FALT={ansvarig:'Ansvarig',orsak:'Orsak',instruktion:'Instruktion',verifiering:'Verifieras',senast:'Senast',aterkommande:'Hur ofta',uppskattad_min:'Uppskattad tid (min)',konsekvens_blockerad:'Om det förblir blockerat',automation_kostnad_sek:'Automationskostnad (kr)',troskel_min_manad:'Tröskel (min i månaden)'};
const LEVERANSSTEG_MISSLYCKAD=['failed','cancelled','aborted'];
let leveransstegBusy=false,leveransstegGeneration=0;
// Ren funktion (testas i test-leveranssteg.cjs): andelar ur stegen; databasens svar vinner.
function leveransstegAndelar(steg,utf){
 const n={automatiskt:0,manuellt_godkant:0,blockerat:0};
 for(const s of steg)if(Object.hasOwn(n,s.lage))n[s.lage]++;
 const total=steg.length;
 return {...n,total,sjalvstandig:total>0&&n.automatiskt===total&&utf?.sjalvstandig!==false};
}
function leveransstegForslag(s,titel){
 const f=s.forslag_detaljer||{},dep=s.forslag_vantar_pa||[];
 if(!s.agarbeslutat||(!Object.keys(f).length&&!dep.length))return '';
 const rad=(k,v)=>'<li>'+esc(LEVERANSSTEG_FALT[k]||k)+': '+esc(Array.isArray(v)?v.join(' · '):k==='aterkommande'?LEVERANSSTEG_ATER[v]||v:v)+'</li>';
 return '<div class="lev-forslag"><strong>Zeus nya förslag</strong> <span class="muted">(gäller först när du antar det)</span><ul>'
  +Object.entries(f).map(([k,v])=>rad(k,v)).join('')+(dep.length?'<li>Ska också vänta på: '+esc(dep.map(id=>titel[id]||'ett annat steg').join(', '))+'</li>':'')+'</ul>'
  +'<button type="button" data-lev-anta="'+esc(s.steg_id)+'" data-lage="'+esc(s.lage)+'" data-version="'+esc(s.version)+'"'+(leveransstegBusy?' disabled':'')+'>Anta Zeus förslag</button></div>';
}
function leveransstegKomplettera(s){
 if(s.status==='klar')return '';
 const opt=Object.entries(LEVERANSSTEG_ATER).map(([k,v])=>'<option value="'+k+'"'+(s.aterkommande===k?' selected':'')+'>'+esc(v)+'</option>').join('');
 return '<details class="lev-komplettera"><summary>'+(s.lage==='manuellt_godkant'?'Ändra det manuella arbetet':'Komplettera och godkänn manuellt arbete')+'</summary>'
  +'<form data-lev-komplettera="'+esc(s.steg_id)+'" data-version="'+esc(s.version)+'">'
  +'<label>Ansvarig <input name="ansvarig" maxlength="80" required value="'+esc(s.ansvarig||'Tobias')+'"></label>'
  +'<label>Instruktion, en punkt per rad <textarea name="instruktion" rows="3" required>'+esc((s.instruktion||[]).join('\n'))+'</textarea></label>'
  +'<label>Uppskattad tid (min) <input name="uppskattad_min" type="number" min="1" max="1440" required value="'+esc(s.uppskattad_min??'')+'"></label>'
  +'<label>Hur ofta <select name="aterkommande">'+opt+'</select></label>'
  +'<label>Hur det verifieras <input name="verifiering" maxlength="300" required value="'+esc(s.verifiering||'')+'"></label>'
  +'<label>Varför (10–1000 tecken) <input name="motivering" minlength="10" maxlength="1000" required></label>'
  +'<button type="submit"'+(leveransstegBusy?' disabled':'')+'>Spara och godkänn manuellt arbete</button></form></details>';
}
function leveransstegAutomatiskt(s,uppdrag){
 if(s.lage!=='automatiskt'||s.status==='klar')return '';
 const b=(attr,text)=>'<button type="button" '+attr+(leveransstegBusy?' disabled':'')+'>'+esc(text)+'</button>';
 let out='';
 if(s.uppdrag_id){
  out+='<br><span class="muted">Periodens uppdrag: '+esc(s.uppdrag_status||'okänt')+'</span>';
  if(s.uppdrag_status==='completed')return out+'<p class="lev-knappar">'+b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="1"','Verifiera')+b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="0"','Underkänn')+'</p>';
  if(!LEVERANSSTEG_MISSLYCKAD.includes(s.uppdrag_status))return out;
 }
 const val=(uppdrag||[]).filter(u=>!LEVERANSSTEG_MISSLYCKAD.includes(u.status));
 if(!val.length)return out+'<br><span class="muted">Inget projektuppdrag att koppla ännu. Projektuppdrag skapas av databasen inom mandatet.</span>';
 return out+'<p class="lev-knappar"><label>Projektuppdrag <select data-lev-uppdrag="'+esc(s.steg_id)+'">'
  +val.map(u=>'<option value="'+esc(u.id)+'">'+esc((u.projekt_typ||'uppdrag')+' · '+u.status+' · '+new Date(u.created_at).toLocaleString('sv-SE'))+'</option>').join('')
  +'</select></label>'+b('data-lev-koppla="'+esc(s.steg_id)+'"','Koppla uppdraget')+'</p>';
}
// Tobias 2026-10-31: "gör det enklare att godkänna stegen". Zeus förslag godkänns med ett klick, utan
// motivering att skriva; den sparas automatiskt. Andra lägen ligger under Ändra läge själv.
let leveransstegRader={};
function leveransstegHarForslag(s){return !s.agarbeslutat&&!!s.foreslaget_lage&&s.foreslaget_lage!==s.lage&&!['klar','kvitterad'].includes(s.status);}
function leveransstegAutoMotivering(lage){return 'Tobias godkände Zeus förslag ('+LEVERANSSTEG_LAGE[lage]+') i Kommandobryggan.';}
function leveransstegKnappar(s){
 const b=(attr,text)=>'<button type="button" '+attr+(leveransstegBusy?' disabled':'')+'>'+esc(text)+'</button>';
 if(s.status==='klar'){
  if(s.aterkommande!=='engang'&&s.lage!=='blockerat')return '<p class="lev-knappar">'+b('data-lev-period="'+esc(s.steg_id)+'" data-period="'+esc(s.period+1)+'"','Öppna period '+(s.period+1))+'</p>';
  return '';
 }
 const ut=[];
 if(s.status==='kvitterad'){
  ut.push(b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="1"','Verifiera'),b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="0"','Underkänn'));
  return '<p class="lev-knappar">'+ut.join('')+'</p>';
 }
 if(s.lage==='manuellt_godkant'&&s.redo)ut.push(b('data-lev-kvittera="'+esc(s.steg_id)+'"','Kvittera utfört'));
 for(const l of ['manuellt_godkant','automatiskt','blockerat'])if(l!==s.lage)
  ut.push(b('data-lev-besluta="'+esc(s.steg_id)+'" data-lage="'+l+'" data-version="'+esc(s.version)+'"',l==='manuellt_godkant'?'Godkänn manuellt arbete':l==='automatiskt'?'Sätt automatiskt':'Blockera'));
 if(leveransstegHarForslag(s)){
  const godkann='<button type="button" class="primary" data-lev-godkann="'+esc(s.steg_id)+'"'+(leveransstegBusy?' disabled':'')+'>Godkänn Zeus förslag: '+esc(LEVERANSSTEG_LAGE[s.foreslaget_lage]||s.foreslaget_lage)+'</button>';
  return '<p class="lev-knappar">'+godkann+'</p><details class="lev-andra"><summary>Ändra läge själv</summary><p class="lev-knappar">'+ut.join('')+'</p></details>';
 }
 return '<p class="lev-knappar">'+ut.join('')+'</p>';
}
function leveransstegHtml(steg,utf,tid,uppdrag){
 if(!Array.isArray(steg))return '<p class="muted">Leveransstegen kunde inte hämtas. Migration 124 kan saknas i databasen.</p>';
 if(!steg.length)return '<p class="muted">Inga leveranssteg ännu. Zeus föreslår steg när projektet planeras.</p>';
 const A=leveransstegAndelar(steg,utf),titel=Object.fromEntries(steg.map(s=>[s.steg_id,s.titel]));
 let out='<p class="sk-summa" aria-label="Utförandelägen"><span class="sk-chip sk-auto">'+A.automatiskt+' av '+A.total+' automatiskt</span><span class="sk-chip sk-manuellt">'+A.manuellt_godkant+' manuellt godkänt</span><span class="sk-chip sk-blockerat">'+A.blockerat+' blockerat</span></p>'
  +'<p class="muted">'+(A.sjalvstandig?'Alla steg är automatiska.':'Projektet är inte självständigt så länge något steg är manuellt eller blockerat.')+' Zeus föreslår; bara du byter läge.</p>';
 const forslag=steg.filter(leveransstegHarForslag);
 if(forslag.length)out+='<div class="lev-alla"><p><strong>'+forslag.length+' steg väntar på ditt godkännande.</strong> Zeus förslag står vid varje steg.</p><button type="button" class="primary" data-lev-godkann-alla'+(leveransstegBusy?' disabled':'')+'>Godkänn Zeus förslag för alla '+forslag.length+' steg</button></div>';
 if(tid)out+='<p>Manuellt arbete: '+esc(Number(tid.aterkommande_min_manad||0).toLocaleString('sv-SE'))+' min i månaden återkommande · '+esc(tid.faktisk_min_30d||0)+' min kvitterat senaste 30 dagarna · '+esc(tid.faktisk_min_totalt||0)+' min totalt.</p>';
 out+='<ol class="lev-lista">'+steg.map(s=>{
  const vantar=(s.vantar_pa||[]).map(id=>titel[id]||'ett annat steg');
  return '<li data-lev-steg="'+esc(s.steg_id)+'" data-lev-lage="'+esc(s.lage)+'"><strong>'+esc(s.titel)+'</strong> <span class="sk-chip lev-'+esc(s.lage)+'">'+esc(LEVERANSSTEG_LAGE[s.lage]||s.lage)+'</span> <span class="muted">'+esc(LEVERANSSTEG_STATUS[s.status]||s.status)+(s.aterkommande!=='engang'?' · period '+esc(s.period):'')+' · version '+esc(s.version)+'</span>'
   +(!s.agarbeslutat&&s.foreslaget_lage&&s.foreslaget_lage!==s.lage?'<br><span class="muted">Zeus föreslår: '+esc(LEVERANSSTEG_LAGE[s.foreslaget_lage])+(s.forslag_motivering?' – '+esc(s.forslag_motivering):'')+'</span>':'')
   +(s.lage==='blockerat'&&s.konsekvens_blockerad?'<br><span class="muted">Om det förblir blockerat: '+esc(s.konsekvens_blockerad)+'</span>':'')
   +(vantar.length&&!s.redo?'<br><span class="muted">Väntar på: '+esc(vantar.join(', '))+'</span>':'')
   +(s.instruktion?.length?'<details><summary>Instruktion'+(s.uppskattad_min?' · cirka '+esc(s.uppskattad_min)+' min '+esc(LEVERANSSTEG_ATER[s.aterkommande]||''):'')+'</summary><ol>'+s.instruktion.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ol>'+(s.verifiering?'<p class="muted">Verifieras: '+esc(s.verifiering)+'</p>':'')+'</details>':'')
   +leveransstegForslag(s,titel)+leveransstegAutomatiskt(s,uppdrag)+leveransstegKnappar(s)+leveransstegKomplettera(s)+'</li>';
 }).join('')+'</ol>';
 return out;
}
async function loadLeveranssteg(projectId){
 const host=document.querySelector('[data-leveranssteg="'+CSS.escape(projectId)+'"]');if(!host)return;
 const generation=++leveransstegGeneration;
 try{
  const [s,u,t,q]=await Promise.all([
   sb.from('zeus_leveranssteg_status').select('*').eq('project_id',projectId).order('created_at',{ascending:true}),
   sb.from('zeus_projekt_utforande').select('*').eq('project_id',projectId).limit(1),
   sb.from('zeus_manuell_tid').select('*').eq('project_id',projectId).limit(1),
   sb.from('agent_tasks').select('id,status,projekt_typ,created_at').eq('projekt_id',projectId).order('created_at',{ascending:false}).limit(20)]);
  if(generation!==leveransstegGeneration)return;
  if(s.error||!Array.isArray(s.data)||s.data.some(x=>!schemaCheck(LEVERANSSTEG_SCHEMAS.row,x)))throw Error('unavailable');
  const utf=!u.error&&Array.isArray(u.data)&&u.data[0]&&schemaCheck(LEVERANSSTEG_SCHEMAS.utforande,u.data[0])?u.data[0]:null;
  const tid=!t.error&&Array.isArray(t.data)&&t.data[0]&&schemaCheck(LEVERANSSTEG_SCHEMAS.tid,t.data[0])?t.data[0]:null;
  const uppdrag=!q.error&&Array.isArray(q.data)?q.data.filter(x=>typeof x?.id==='string'&&typeof x.status==='string'):[];
  leveransstegRader[projectId]=s.data;host.innerHTML=leveransstegHtml(s.data,utf,tid,uppdrag);
 }catch{if(generation===leveransstegGeneration)host.innerHTML=leveransstegHtml(null);}
}
async function leveransstegAnrop(fn,args,schemaKey,check,projectId,ok){
 if(!schemaCheck(LEVERANSSTEG_SCHEMAS[schemaKey+'.args'],args)){$('ideaMessage').textContent='Uppgifterna är inte giltiga. Inget sparades.';return;}
 leveransstegBusy=true;
 try{
  const r=await sb.rpc(fn,args);
  if(r.error){$('ideaMessage').textContent=String(r.error.message||'Det gick inte.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300);return;}
  if(!schemaCheck(LEVERANSSTEG_SCHEMAS[schemaKey+'.response'],r.data)||!check(r.data))throw Error('unconfirmed');
  $('ideaMessage').textContent=ok(r.data);
 }catch{$('ideaMessage').textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{leveransstegBusy=false;await loadLeveranssteg(projectId);}
}
function leveransstegBeslut(args,projectId,ok){
 return leveransstegAnrop('zeus_leveranssteg_besluta',args,'besluta',d=>d.steg_id===args.p_steg&&d.lage===args.p_lage&&d.version>args.p_version,projectId,ok);
}
document.addEventListener('submit',e=>{
 const f=e.target.closest('[data-lev-komplettera]');if(!f)return;
 e.preventDefault();if(leveransstegBusy)return;
 const projectId=f.closest('[data-leveranssteg]')?.dataset.leveranssteg;if(!projectId)return;
 const v=n=>String(f.elements[n].value||'').trim();
 const args={p_steg:f.dataset.levKomplettera,p_lage:'manuellt_godkant',p_motivering:v('motivering'),p_version:Number(f.dataset.version),
  p_detaljer:{ansvarig:v('ansvarig'),instruktion:v('instruktion').split('\n').map(x=>x.trim()).filter(Boolean),uppskattad_min:Number(v('uppskattad_min')),aterkommande:v('aterkommande'),verifiering:v('verifiering')}};
 return leveransstegBeslut(args,projectId,d=>'Det manuella arbetet är godkänt med ditt underlag (version '+d.version+').');
});
// Ett eller alla förslag. Varje steg prövas mot sin version; ett steg som ändrats under tiden hoppas över.
async function leveransstegGodkannForslag(projectId,stegLista){
 leveransstegBusy=true;let ok=0;const fel=[];
 try{
  for(const s of stegLista){
   const args={p_steg:s.steg_id,p_lage:s.foreslaget_lage,p_motivering:leveransstegAutoMotivering(s.foreslaget_lage),p_version:Number(s.version)};
   if(!schemaCheck(LEVERANSSTEG_SCHEMAS['besluta.args'],args)){fel.push(s.titel+': ogiltiga uppgifter');continue;}
   try{const r=await sb.rpc('zeus_leveranssteg_besluta',args);
    if(r.error){fel.push(s.titel+': '+String(r.error.message||'gick inte').replace(/^.*zeus_spärr:\s*/,'').slice(0,160));continue;}
    if(!schemaCheck(LEVERANSSTEG_SCHEMAS['besluta.response'],r.data)||r.data.steg_id!==s.steg_id||r.data.lage!==s.foreslaget_lage){fel.push(s.titel+': svaret kunde inte bekräftas');continue;}
    ok++;
   }catch{fel.push(s.titel+': svaret kunde inte bekräftas');}
  }
  $('ideaMessage').textContent=(ok?ok+' steg godkända enligt Zeus förslag.':'Inget steg godkändes.')+(fel.length?' Inte godkända: '+fel.join('; ')+'. Uppdatera och försök igen.':'');
 }finally{leveransstegBusy=false;await loadLeveranssteg(projectId);if(typeof loadOversiktSteg==='function')loadOversiktSteg(true);}
}
document.addEventListener('click',async e=>{
 const g=e.target.closest('[data-lev-godkann],[data-lev-godkann-alla]');
 if(g){if(leveransstegBusy)return;const projectId=g.closest('[data-leveranssteg]')?.dataset.leveranssteg;if(!projectId)return;
  const rader=(leveransstegRader[projectId]||[]).filter(leveransstegHarForslag),val=g.dataset.levGodkann?rader.filter(s=>s.steg_id===g.dataset.levGodkann):rader;
  if(!val.length)return;
  if(!confirm('Godkänn Zeus förslag?\n\n'+val.map(s=>'• '+s.titel+': '+(LEVERANSSTEG_LAGE[s.foreslaget_lage]||s.foreslaget_lage)).join('\n')+'\n\nAutomatiska steg startar; manuella steg blir dina med Zeus instruktion.'))return;
  return leveransstegGodkannForslag(projectId,val);}
 const b=e.target.closest('[data-lev-besluta],[data-lev-anta],[data-lev-kvittera],[data-lev-verifiera],[data-lev-period],[data-lev-koppla]');if(!b||leveransstegBusy)return;
 const projectId=b.closest('[data-leveranssteg]')?.dataset.leveranssteg;if(!projectId)return;
 if(b.dataset.levBesluta||b.dataset.levAnta){
  const anta=!!b.dataset.levAnta,lage=b.dataset.lage,namn=LEVERANSSTEG_LAGE[lage];
  const motivering=(prompt(anta?'Anta Zeus nya förslag för steget.\nVarför? (10–1000 tecken)':'Byt läge till "'+namn+'".\nVarför? (10–1000 tecken)'+(lage==='manuellt_godkant'?'\nManuellt arbete kräver ansvarig, instruktion, tid och verifiering; saknas något, använd Komplettera.':''))||'').trim();
  if(!motivering)return;
  const args={p_steg:b.dataset.levBesluta||b.dataset.levAnta,p_lage:lage,p_motivering:motivering,p_version:Number(b.dataset.version)};
  if(anta)args.p_anta_forslag=true;
  return leveransstegBeslut(args,projectId,d=>anta?'Zeus förslag är antaget (version '+d.version+').':'Steget är nu '+namn.toLocaleLowerCase('sv-SE')+' (version '+d.version+').');
 }
 if(b.dataset.levKvittera){
  const min=Number((prompt('Hur många minuter tog det? (1–1440)')||'').trim());
  if(!Number.isInteger(min))return;
  const resultat=(prompt('Vad blev resultatet? (3–1000 tecken)')||'').trim();if(!resultat)return;
  const bevis=(prompt('Bevis, till exempel en länk eller ett id (valfritt)')||'').trim();
  const args={p_steg:b.dataset.levKvittera,p_faktisk_min:min,p_resultat:resultat,p_bevis:bevis||null};
  return leveransstegAnrop('zeus_leveranssteg_kvittera',args,'kvittera',d=>d.steg_id===args.p_steg,projectId,()=>'Kvitterat. Tiden räknas som ägartid; steget blir klart när det verifieras.');
 }
 if(b.dataset.levPeriod){
  const args={p_steg:b.dataset.levPeriod,p_period:Number(b.dataset.period)};
  if(!confirm('Öppna period '+args.p_period+' av steget? Tidigare kvitton står kvar.'))return;
  return leveransstegAnrop('zeus_leveranssteg_ny_period',args,'ny_period',d=>d.steg_id===args.p_steg&&d.period===args.p_period,projectId,d=>d.ny?'Period '+d.period+' är öppen.':'Period '+d.period+' var redan öppen.');
 }
 if(b.dataset.levKoppla){
  const sel=b.closest('li')?.querySelector('[data-lev-uppdrag="'+CSS.escape(b.dataset.levKoppla)+'"]');if(!sel?.value)return;
  const args={p_steg:b.dataset.levKoppla,p_task:sel.value};
  return leveransstegAnrop('zeus_leveranssteg_koppla_uppdrag',args,'koppla',d=>d.steg_id===args.p_steg&&d.task_id===args.p_task,projectId,()=>'Uppdraget är kopplat. Steget kan verifieras när uppdraget är slutfört.');
 }
 const ok=b.dataset.ok==='1',hur=(prompt(ok?'Hur verifierade du att steget är utfört? (3–300 tecken)':'Varför underkänns det? (3–300 tecken)')||'').trim();
 if(!hur)return;
 const args={p_steg:b.dataset.levVerifiera,p_ok:ok,p_hur:hur};
 return leveransstegAnrop('zeus_leveranssteg_verifiera',args,'verifiera',d=>d.steg_id===args.p_steg&&d.status===(ok?'klar':'oppen'),projectId,d=>ok?'Steget är klart'+(d.avblockerade.length?'; '+d.avblockerade.length+' steg kan nu utföras.':'.'):'Underkänt. Steget är öppet igen.');
});
