// 124: leveranssteg med utförandeläge (BO-ZEUS-01, Tobias 2026-10-19). Zeus föreslår
// läge per steg; bara ägaren beslutar, kvitterar manuellt arbete och kan verifiera.
// Projektet visas aldrig som självständigt så länge ett steg är manuellt eller blockerat.
const LEVERANSSTEG_SCHEMAS={"row":@contract("views/zeus_leveranssteg_status.row.schema.json"),"utforande":@contract("views/zeus_projekt_utforande.row.schema.json"),"tid":@contract("views/zeus_manuell_tid.row.schema.json"),"besluta.args":@contract("rpc/zeus_leveranssteg_besluta.args.schema.json"),"besluta.response":@contract("rpc/zeus_leveranssteg_besluta.response.schema.json"),"kvittera.args":@contract("rpc/zeus_leveranssteg_kvittera.args.schema.json"),"kvittera.response":@contract("rpc/zeus_leveranssteg_kvittera.response.schema.json"),"verifiera.args":@contract("rpc/zeus_leveranssteg_verifiera.args.schema.json"),"verifiera.response":@contract("rpc/zeus_leveranssteg_verifiera.response.schema.json")};
const LEVERANSSTEG_LAGE={automatiskt:'Automatiskt',manuellt_godkant:'Manuellt godkänt',blockerat:'Blockerat'};
const LEVERANSSTEG_STATUS={oppen:'Öppet',kvitterad:'Kvitterat, väntar på verifiering',klar:'Klart'};
const LEVERANSSTEG_ATER={engang:'en gång',dagligen:'dagligen',veckovis:'varje vecka',manadsvis:'varje månad',kvartalsvis:'varje kvartal'};
let leveransstegBusy=false,leveransstegGeneration=0;
// Ren funktion (testas i test-leveranssteg.cjs): andelar ur stegen när vyn saknas.
function leveransstegAndelar(steg,utf){
 const n={automatiskt:0,manuellt_godkant:0,blockerat:0};
 for(const s of steg)if(Object.hasOwn(n,s.lage))n[s.lage]++;
 const total=steg.length;
 return {...n,total,sjalvstandig:total>0&&n.automatiskt===total&&utf?.sjalvstandig!==false};
}
function leveransstegKnappar(s){
 if(s.status==='klar')return '';
 const b=(attr,text)=>'<button type="button" '+attr+(leveransstegBusy?' disabled':'')+'>'+esc(text)+'</button>';
 const ut=[];
 if(s.status==='kvitterad'){
  ut.push(b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="1"','Verifiera'),b('data-lev-verifiera="'+esc(s.steg_id)+'" data-ok="0"','Underkänn'));
  return '<p class="lev-knappar">'+ut.join('')+'</p>';
 }
 if(s.lage==='manuellt_godkant'&&s.redo)ut.push(b('data-lev-kvittera="'+esc(s.steg_id)+'"','Kvittera utfört'));
 for(const l of ['manuellt_godkant','automatiskt','blockerat'])if(l!==s.lage)
  ut.push(b('data-lev-besluta="'+esc(s.steg_id)+'" data-lage="'+l+'" data-version="'+esc(s.lage_version)+'"',l==='manuellt_godkant'?'Godkänn manuellt arbete':l==='automatiskt'?'Sätt automatiskt':'Blockera'));
 return '<p class="lev-knappar">'+ut.join('')+'</p>';
}
function leveransstegHtml(steg,utf,tid){
 if(!Array.isArray(steg))return '<p class="muted">Leveransstegen kunde inte hämtas. Migration 124 kan saknas i drift.</p>';
 if(!steg.length)return '<p class="muted">Inga leveranssteg ännu. Zeus föreslår steg när projektet planeras.</p>';
 const A=leveransstegAndelar(steg,utf),titel=Object.fromEntries(steg.map(s=>[s.steg_id,s.titel]));
 let out='<p class="sk-summa" aria-label="Utförandelägen"><span class="sk-chip sk-auto">'+A.automatiskt+' av '+A.total+' automatiskt</span><span class="sk-chip sk-manuellt">'+A.manuellt_godkant+' manuellt godkänt</span><span class="sk-chip sk-blockerat">'+A.blockerat+' blockerat</span></p>'
  +'<p class="muted">'+(A.sjalvstandig?'Alla steg är automatiska.':'Projektet är inte självständigt så länge något steg är manuellt eller blockerat.')+' Zeus föreslår; bara du byter läge.</p>';
 if(tid)out+='<p>Manuellt arbete: '+esc(Number(tid.aterkommande_min_manad||0).toLocaleString('sv-SE'))+' min i månaden återkommande · '+esc(tid.faktisk_min_30d||0)+' min kvitterat senaste 30 dagarna.</p>';
 out+='<ol class="lev-lista">'+steg.map(s=>{
  const vantar=(s.vantar_pa||[]).map(id=>titel[id]||'ett annat steg');
  return '<li data-lev-steg="'+esc(s.steg_id)+'" data-lev-lage="'+esc(s.lage)+'"><strong>'+esc(s.titel)+'</strong> <span class="sk-chip lev-'+esc(s.lage)+'">'+esc(LEVERANSSTEG_LAGE[s.lage]||s.lage)+'</span> <span class="muted">'+esc(LEVERANSSTEG_STATUS[s.status]||s.status)+' · version '+esc(s.lage_version)+'</span>'
   +(s.foreslaget_lage&&s.foreslaget_lage!==s.lage?'<br><span class="muted">Zeus föreslår: '+esc(LEVERANSSTEG_LAGE[s.foreslaget_lage])+(s.forslag_motivering?' – '+esc(s.forslag_motivering):'')+'</span>':'')
   +(s.lage==='blockerat'&&s.konsekvens_blockerad?'<br><span class="muted">Om det förblir blockerat: '+esc(s.konsekvens_blockerad)+'</span>':'')
   +(vantar.length&&!s.redo?'<br><span class="muted">Väntar på: '+esc(vantar.join(', '))+'</span>':'')
   +(s.instruktion?.length?'<details><summary>Instruktion'+(s.uppskattad_min?' · cirka '+esc(s.uppskattad_min)+' min '+esc(LEVERANSSTEG_ATER[s.aterkommande]||''):'')+'</summary><ol>'+s.instruktion.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ol>'+(s.verifiering?'<p class="muted">Verifieras: '+esc(s.verifiering)+'</p>':'')+'</details>':'')
   +leveransstegKnappar(s)+'</li>';
 }).join('')+'</ol>';
 return out;
}
async function loadLeveranssteg(projectId){
 const host=document.querySelector('[data-leveranssteg="'+CSS.escape(projectId)+'"]');if(!host)return;
 const generation=++leveransstegGeneration;
 try{
  const [s,u,t]=await Promise.all([
   sb.from('zeus_leveranssteg_status').select('*').eq('project_id',projectId).order('created_at',{ascending:true}),
   sb.from('zeus_projekt_utforande').select('*').eq('project_id',projectId).limit(1),
   sb.from('zeus_manuell_tid').select('*').eq('project_id',projectId).limit(1)]);
  if(generation!==leveransstegGeneration)return;
  if(s.error||!Array.isArray(s.data)||s.data.some(x=>!schemaCheck(LEVERANSSTEG_SCHEMAS.row,x)))throw Error('unavailable');
  const utf=!u.error&&Array.isArray(u.data)&&u.data[0]&&schemaCheck(LEVERANSSTEG_SCHEMAS.utforande,u.data[0])?u.data[0]:null;
  const tid=!t.error&&Array.isArray(t.data)&&t.data[0]&&schemaCheck(LEVERANSSTEG_SCHEMAS.tid,t.data[0])?t.data[0]:null;
  host.innerHTML=leveransstegHtml(s.data,utf,tid);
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
document.addEventListener('click',async e=>{
 const b=e.target.closest('[data-lev-besluta],[data-lev-kvittera],[data-lev-verifiera]');if(!b||leveransstegBusy)return;
 const projectId=b.closest('[data-leveranssteg]')?.dataset.leveranssteg;if(!projectId)return;
 if(b.dataset.levBesluta){
  const lage=b.dataset.lage,namn=LEVERANSSTEG_LAGE[lage];
  const motivering=(prompt('Byt läge till "'+namn+'".\nVarför? (10–1000 tecken)'+(lage==='manuellt_godkant'?'\nManuellt arbete kräver att Zeus förslag har ansvarig, instruktion, tid och verifiering.':''))||'').trim();
  if(!motivering)return;
  const args={p_steg:b.dataset.levBesluta,p_lage:lage,p_motivering:motivering,p_version:Number(b.dataset.version)};
  return leveransstegAnrop('zeus_leveranssteg_besluta',args,'besluta',d=>d.steg_id===args.p_steg&&d.lage===lage&&d.lage_version===args.p_version+1,projectId,d=>'Steget är nu '+namn.toLocaleLowerCase('sv-SE')+' (version '+d.lage_version+').');
 }
 if(b.dataset.levKvittera){
  const min=Number((prompt('Hur många minuter tog det? (1–1440)')||'').trim());
  if(!Number.isInteger(min))return;
  const resultat=(prompt('Vad blev resultatet? (3–1000 tecken)')||'').trim();if(!resultat)return;
  const bevis=(prompt('Bevis, till exempel en länk eller ett id (valfritt)')||'').trim();
  const args={p_steg:b.dataset.levKvittera,p_faktisk_min:min,p_resultat:resultat,p_bevis:bevis||null};
  return leveransstegAnrop('zeus_leveranssteg_kvittera',args,'kvittera',d=>d.steg_id===args.p_steg,projectId,()=>'Kvitterat. Tiden räknas som ägartid; steget blir klart när det verifieras.');
 }
 const ok=b.dataset.ok==='1',hur=(prompt(ok?'Hur verifierade du att steget är utfört? (3–300 tecken)':'Varför underkänns det? (3–300 tecken)')||'').trim();
 if(!hur)return;
 const args={p_steg:b.dataset.levVerifiera,p_ok:ok,p_hur:hur};
 return leveransstegAnrop('zeus_leveranssteg_verifiera',args,'verifiera',d=>d.steg_id===args.p_steg&&d.status===(ok?'klar':'oppen'),projectId,d=>ok?'Steget är klart'+(d.avblockerade.length?'; '+d.avblockerade.length+' steg kan nu utföras.':'.'):'Underkänt. Steget är öppet igen.');
});
