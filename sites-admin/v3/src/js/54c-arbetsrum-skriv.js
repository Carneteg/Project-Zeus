// ---------- v3: Arbetsrum → skrivningar ----------
// Tre skrivningar, samma som nuvarande sida: styrning till en pågående körning (agent_nudges, 08),
// Avbryt och Stoppa (agent_tasks status cancelled, 08 och 12) och Lägg till i projektet
// (zeus_projekt_lagg_till, 21a). Varje skrivning gäller ett uppdrag eller projekt som visas och hör till
// projektet, prövas före anropet, kräver confirm() och räknas klar först när svaret bekräftar exakt den
// raden. Databasens spärr (zeus_spärr, zeus_konflikt) visas som den är. Ett svar som inte kan bekräftas
// låser alla nya försök i vyn tills ägaren har läst om läget; inget skickas om automatiskt.
const ARB_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera och kontrollera läget före ett nytt försök. Automatisk omsändning är avstängd.';
const arbSparr=e=>/zeus_(spärr|konflikt):/.test(String(e?.message||''));
const arbSparrText=e=>String(e?.message||'').replace(/^[\s\S]*?zeus_(?:spärr|konflikt):\s*/,'').trim().slice(0,300)||'Åtgärden nekades.';
const arbVarde=(form,n)=>String(form.querySelector?.('[name="'+n+'"]')?.value??'');
function arbMeddela(t){arbMeddelande=t;const s=$('arbStatus');if(s)s.textContent=t;}
// Bara det projekt som visas kan ändras, och bara när vyn inte är låst.
const arbVisat=()=>arbKan()&&arbData.projekt.data&&arbData.projekt.data.id===arbData.pid?arbData.pid:null;
// Ett av projektets uppdrag som visas, i ett av de givna lägena.
function arbVisatUppdrag(id,lagen){
 const pid=arbVisat();
 if(!pid||!arbUuid(id)||arbData.uppdrag.fel)return null;
 return arbData.uppdrag.data.rader.find(t=>t.id===id&&arbHor(t,pid)&&lagen.includes(t.status))||null;
}
// Kör en skrivning efter bekräftelse. gor() returnerar {sparr}, {klart} eller kastar när svaret inte kan bekräftas.
async function arbSkriv(fraga,arbetar,gor){
 const pid=arbVisat();
 if(!pid||!confirm(fraga))return false;
 arbUpptagen=true;arbMeddela(arbetar);
 let ok=false;
 try{
  const r=await gor();
  if(r.sparr){arbMeddela(r.sparr);return false;}
  arbMeddela(r.klart);toast(arbMeddelande);ok=true;return true;
 }catch{arbOsaker=true;arbMeddela(ARB_OBEKRAFTAT);return false;}
 finally{arbUpptagen=false;if(ok)await vyArbetsrum(pid);else await arbRita();}
}

// ---- styrning till en pågående körning (08 liveSend) ----
async function arbStyr(form){
 const id=form.dataset.arbTask,t=arbVisatUppdrag(id,ARB_AKTIV);
 if(!t)return false;
 const text=arbVarde(form,'text').trim(),n=Array.from(text).length;
 if(n<3||n>ARB_STYR_MAX){arbMeddela('Skriv din styrning med 3–'+ARB_STYR_MAX+' tecken. Inget skickades.');return false;}
 return arbSkriv('Skicka styrningen till körningen?\n'+arbTitel(t)+'\n\n'+text+'\n\nZeus läser den vid nästa steg. Spärrar och godkännanden gäller fortfarande.','Skickar styrningen…',async()=>{
  const r=await sb.from('agent_nudges').insert({task_id:id,text}).select('id,task_id,text');
  if(arbSparr(r.error))return {sparr:'Styrningen nekades: '+arbSparrText(r.error)};
  if(r.error||!Array.isArray(r.data)||r.data.length!==1||r.data[0].task_id!==id||r.data[0].text!==text||!arbUuid(r.data[0].id))throw new Error('obekräftat');
  return {klart:'Styrningen är skickad. Zeus läser den vid nästa steg.'};
 });
}
// ---- Avbryt och Stoppa (08 liveStop, 12 data-cancel) ----
async function arbAvbryt(id){
 const t=arbVisatUppdrag(id,ARB_AVBRYTBAR);
 if(!t)return false;
 const kor=ARB_AKTIV.includes(t.status);
 return arbSkriv((kor?'Stoppa körningen?\n':'Avbryt uppdraget?\n')+arbTitel(t)+'\n\n'+(kor?'Körningen avbryts vid nästa steg. Det som redan gjorts och kostat ligger kvar.':'Uppdraget tas ur kön och flyttas till Arkiv.'),kor?'Stoppar…':'Avbryter…',async()=>{
  const r=await sb.from('agent_tasks').update({status:'cancelled',completed_at:new Date().toISOString()}).eq('id',id).in('status',ARB_AVBRYTBAR).select('id,status');
  if(arbSparr(r.error))return {sparr:'Avbrottet nekades: '+arbSparrText(r.error)};
  if(r.error||!Array.isArray(r.data)||r.data.length!==1||r.data[0].id!==id||r.data[0].status!=='cancelled')throw new Error('obekräftat');
  return {klart:kor?'Körningen stoppas vid nästa steg.':'Uppdraget är avbrutet och flyttat till Arkiv.'};
 });
}
// ---- Lägg till i projektet (21a projektTillaggSkicka) ----
// Samma request_id används så länge texten och basversionen är desamma, så att en omsändning efter ett
// kontrollerat läge inte skapar ett andra tillägg (databasen svarar då ny=false).
function arbLaggArgs(pid,text,bas){
 const u=arbUtkast[pid]||(arbUtkast[pid]={});
 if(!u.sand||u.sand.text!==text||u.sand.bas!==bas)u.sand={text,bas,request_id:crypto.randomUUID()};
 return {p_projekt:pid,p_text:text,p_request_id:u.sand.request_id,p_bas_version:bas};
}
async function arbLaggTill(form){
 const pid=arbVisat();
 if(!pid||arbData.tillagg.fel)return false;
 const bas=arbBasVersion(arbData),text=arbVarde(form,'text').trim();
 if(bas===undefined)return false;
 (arbUtkast[pid]||(arbUtkast[pid]={})).text=text;
 const args=arbLaggArgs(pid,text,bas);
 if(!schemaCheck(ARB_V3.laggArgs,args)){arbMeddela('Skriv ett tillägg på 10–1000 tecken. Inget skickades.');return false;}
 return arbSkriv('Skicka tillägget till Zeus?\n\n'+text+'\n\nDet sparas som en ny kravversion (efter version '+bas+') och tas upp vid nästa säkra steg inom mandat och budget.','Skickar tillägget…',async()=>{
  let r;
  try{r=await sb.rpc('zeus_projekt_lagg_till',args);}catch(e){r={error:e};}
  // Kraven har ändrats sedan läsningen: utkastet finns kvar och skickas med ny basversion efter omläsning.
  if(arbSparr(r.error)){delete arbUtkast[pid].sand;return {sparr:'Tillägget nekades: '+arbSparrText(r.error)+' Ditt utkast finns kvar.'};}
  const s=r.data;
  if(r.error||!schemaCheck(ARB_V3.laggSvar,s)||s.project_id!==pid||s.request_id!==args.p_request_id||s.bas_version!==args.p_bas_version)throw new Error('obekräftat');
  delete arbUtkast[pid];
  return {klart:s.ny?'Tillägget är mottaget som kravversion '+s.kravversion+'.':'Samma tillägg var redan mottaget som kravversion '+s.kravversion+'.'};
 });
}
// ---- Godkänn systemkartan (481 zeus_kartbeslut_481) ----
// Bara den karta som visas som projektets hinder kan kvitteras. Databasen prövar att den är ritad klart
// och att det är ägaren (RLS agare_karta_481). Klart först när svaret bekräftar exakt den kartan.
async function arbGodkannKarta(id){
 const pid=arbVisat();
 const r=arbData?.start&&!arbData.start.fel?arbData.start.data:null;
 if(!pid||!arbUuid(id)||!r||r.project_id!==pid||r.karta||r.karta_id!==id)return false;
 return arbSkriv('Godkänn systemkartan?\nKartan visar vad produkten behöver: vad som finns, delvis finns och saknas. Ditt godkännande gäller just den här versionen av kartan. En ny version kräver ett nytt godkännande.','Godkänner kartan…',async()=>{
  const s=await sb.from('zeus_kartbeslut_481').insert({karta_id:id}).select('karta_id,status');
  if(arbSparr(s.error))return {sparr:'Godkännandet nekades: '+arbSparrText(s.error)};
  if(s.error&&/row-level security|duplicate key/i.test(String(s.error.message||'')))return {sparr:'Godkännandet nekades: kartan är inte klar, redan godkänd eller så saknas behörighet.'};
  if(s.error||!Array.isArray(s.data)||s.data.length!==1||s.data[0].karta_id!==id||s.data[0].status!=='godkand')throw new Error('obekräftat');
  return {klart:'Systemkartan är godkänd. Bygget kan starta när baslinjen och mätpunkten också är klara.'};
 });
}
// Låset släpps först när läget är omläst och ägaren intygar att den tidigare åtgärden är kontrollerad.
async function arbKontrollerat(){
 if(!arbOsaker||!arbData)return;
 await vyArbetsrum(arbData.pid);
 if(confirm('Läget är nu omläst. Har du kontrollerat om den tidigare åtgärden redan genomförts? Gör inget nytt försök om läget fortfarande är oklart.')){arbOsaker=false;arbMeddela('');await arbRita();}
}
// ---- visning utan skrivning: tidslinjen och områdesflikarna ----
async function arbVisaTidslinje(id){
 if(!arbData||arbData.uppdrag.fel)return false;
 const pid=arbData.pid;
 if(arbValt&&arbValt.id===id){arbValt=null;await arbRita();return true;}
 if(!arbData.uppdrag.data.rader.some(t=>t.id===id))return false;
 const valt={pid,id,tidslinje:null};arbValt=valt;await arbRita();
 const s=await lasArbTidslinje(pid,id,arbData.uppdrag.data);
 if(arbValt===valt&&arbData?.pid===pid){arbValt={...valt,tidslinje:s};await arbRita();}
 return true;
}
async function arbValjFlik(k){
 if(!arbData||!Object.hasOwn(ARB_FLIKAR,k))return;
 arbFlik.set(arbData.pid,k);await arbRita();
 document.getElementById('arb-flik-'+k)?.focus?.();
}

async function arbFormular(form){
 const typ=form.dataset.arbForm;
 if(typ==='styr')return arbStyr(form);
 if(typ==='lagg')return arbLaggTill(form);
 return false;
}
async function arbAtgard(t){
 const d=t.dataset;
 if(d.arbAtgard==='kontrollerat')return arbKontrollerat();
 if(d.arbAtgard==='tidslinje')return arbVisaTidslinje(d.task);
 if(!arbKan())return false;
 if(d.arbAtgard==='avbryt')return arbAvbryt(d.task);
 if(d.arbAtgard==='godkann-karta')return arbGodkannKarta(d.karta);
 return false;
}
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-arb-form]');if(!f)return;e.preventDefault();if(arbKan())arbFormular(f);});
document.addEventListener('click',e=>{
 const f=e.target?.closest?.('[data-arb-flik]');if(f){arbValjFlik(f.dataset.arbFlik);return;}
 const t=e.target?.closest?.('[data-arb-atgard]');if(!t||t.disabled)return;arbAtgard(t);
});
// Flikmönstret: en tabbstopp (den valda fliken); pilar, Home och End flyttar valet (24c).
document.addEventListener('keydown',e=>{
 const b=e.target?.closest?.('[data-arb-flik]');if(!b)return;
 const ordning=Object.keys(ARB_FLIKAR),i=ordning.indexOf(b.dataset.arbFlik);
 const nasta={ArrowRight:ordning[(i+1)%ordning.length],ArrowLeft:ordning[(i-1+ordning.length)%ordning.length],Home:ordning[0],End:ordning[ordning.length-1]}[e.key];
 if(!nasta)return;
 e.preventDefault();arbValjFlik(nasta);
});
// Utkastet till ett tillägg följer med när vyn ritas om.
document.addEventListener('input',e=>{
 const f=e.target?.closest?.('[data-arb-form="lagg"]');if(!f||!arbData)return;
 const u=arbUtkast[arbData.pid]||(arbUtkast[arbData.pid]={});u.text=String(e.target.value??'');
});
