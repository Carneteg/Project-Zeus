// ---------- v3: paritet C etapp B, export av cellens data (219) ----------
// Knappen i Under huven hämtar zeus_projekt_export(p_projekt) och sparar svaret som en JSON-fil i
// webbläsaren. Funktionen är security invoker och nekar alla utom ägaren; Stripe-kontots id och rådata om
// besökare finns aldrig med. Argumenten och svaret prövas mot kontrakten, och en fil skapas bara av ett
// svar som gäller exakt det projekt som är öppet. Koden ligger i projektets eget repo och laddas inte ner här.
const EX_V3={
 args:@contract("rpc/zeus_projekt_export.args.schema.json"),
 svar:@contract("rpc/zeus_projekt_export.response.schema.json")
};
let exUpptagen=false,exMeddelande={pid:null,text:''};
function exHtml(pid){
 const m=exMeddelande.pid===pid?exMeddelande.text:'';
 return '<section class="kort" id="exExport"><h2>Exportera projektets data</h2><p class="dampad">Hela cellens data i en JSON-fil: mandat, planer, byggordrar, försök, tillägg, överstyrningar, återställningar, projektfilernas uppgifter, annonser, roadmap, styrelseärenden och besök de senaste 7 dagarna. Koden finns i projektets repo. Stripe-kontots id och enskilda besökare tas inte med.</p>'
  +'<p><button type="button" data-ex-export="'+esc(pid)+'"'+(exUpptagen?' disabled':'')+'>Ladda ner som JSON</button></p><p class="dampad" role="status" id="exStatus">'+esc(m)+'</p></section>';
}
function exSatt(pid,text){exMeddelande={pid,text};const s=$('exStatus');if(s)s.textContent=text;}
// Returnerar filen som sparas ({namn, text}) eller null; själva nedladdningen sker i exLaddaNer.
async function exHamta(pid){
 const args={p_projekt:pid};
 if(!PF_UUID.test(String(pid))||!schemaCheck(EX_V3.args,args)){exSatt(pid,'Projektet kunde inte identifieras.');return null;}
 if(exUpptagen)return null;
 exUpptagen=true;exSatt(pid,'Hämtar projektets data…');
 try{
  const {data,error}=await sb.rpc('zeus_projekt_export',args);
  if(error){exSatt(pid,'Exporten kunde inte göras: '+String(error.message||'okänt fel').replace(/^zeus_spärr:\s*/,''));return null;}
  if(!data||!schemaCheck(EX_V3.svar,data)||data.project_id!==pid||Object.hasOwn(data.projekt||{},'stripe_account_id')){exSatt(pid,'Svaret följer inte kontraktet. Ingen fil sparades.');return null;}
  const slug=/^[a-z0-9][a-z0-9-]{0,60}$/.test(String(data.projekt.slug||''))?data.projekt.slug:pid.slice(0,8);
  const dag=String(data.exporterad_at||'').slice(0,10).replace(/[^0-9-]/g,'')||'export';
  const rader=Object.values(data.tabeller).reduce((s,t)=>s+t.length,0);
  exSatt(pid,'Klar: '+rader+' rader'+(data.trunkerade.length?'. Taket '+data.tak_per_tabell+' rader nåddes för '+data.trunkerade.join(', ')+', så de delarna är ofullständiga.':'.'));
  return {namn:'zeus-'+slug+'-'+dag+'.json',text:JSON.stringify(data,null,2)};
 }catch{exSatt(pid,'Exporten kunde inte göras. Försök igen.');return null;}
 finally{exUpptagen=false;}
}
async function exLaddaNer(pid){
 const fil=await exHamta(pid);
 if(!fil)return false;
 try{
  const url=URL.createObjectURL(new Blob([fil.text],{type:'application/json'}));
  const a=document.createElement('a');a.href=url;a.download=fil.namn;document.body.appendChild(a);a.click();a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),60000);
  return true;
 }catch{exSatt(pid,'Filen kunde inte sparas i webbläsaren.');return false;}
}
document.addEventListener('click',e=>{const b=e.target?.closest?.('[data-ex-export]');if(b)exLaddaNer(b.dataset.exExport);});
