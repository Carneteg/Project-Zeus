// 128: kostnadstak per idé och rond (Tobias 2026-10-19: "tak 25" och "jag vill ha möjligheten
// att kunna öka budgeten"). Kortet visar vad den senaste ronden har kostat mot taket, och
// ägaren kan höja eller sänka taket för just den här idén med en motivering. Standardtaket
// ändras under Inställningar (rad.tak_per_ide_sek).
const IDE_KOSTNAD_SCHEMAS={"row":@contract("views/zeus_ide_kostnad.row.schema.json"),"satt_tak.args":@contract("rpc/zeus_ide_satt_tak.args.schema.json"),"satt_tak.response":@contract("rpc/zeus_ide_satt_tak.response.schema.json")};
let ideKostnadBusy=false,ideKostnadGeneration=0;
// 128 är inte installerad i drift (2026-10-30): vyn zeus_ide_kostnad och zeus_ide_satt_tak saknas.
// En saknad vy är då ett känt läge, inte ett läsfel, och kortet säger vilket tak som gäller i stället.
function ideKostnadSaknas(err){const t=String((err&&(err.code+' '+err.message))||'');return /PGRST205|42P01|does not exist|Could not find the table/i.test(t);}
// Ren funktion (testas i test-idekostnad.cjs).
function ideKostnadHtml(row,lage){
 if(!row&&lage==='ej_installerad')return '<p class="muted" data-ide-kostnad-lage="ej_installerad">Tak per idé är inte installerat än (migration 128). Rådets uppdrag begränsas i stället av budgeten per uppdrag.</p>';
 if(!row)return '<p class="muted">Analysens kostnad kunde inte hämtas. Kostnaden är okänd.</p>';
 const kostnad=Number(row.kostnad_sek)||0,tak=Number(row.tak_sek)||0,nadd=kostnad>=tak;
 const andel=tak>0?Math.min(100,Math.round(kostnad/tak*100)):100;
 const id=esc(row.ide_id),dis=ideKostnadBusy?' disabled':'';
 return '<p class="ide-kostnad-rad" data-ide-kostnad-nadd="'+(nadd?'1':'0')+'">Analysens kostnad i den här ronden: <strong>'+thinMoney(kostnad)+'</strong> av '+thinMoney(tak)
  +(row.eget_tak?' <span class="muted">(eget tak för idén'+(row.motivering?': '+esc(row.motivering):'')+')</span>':' <span class="muted">(standardtaket)</span>')+'</p>'
  +'<div class="ide-kostnad-matare" role="meter" aria-valuemin="0" aria-valuemax="100" aria-valuenow="'+andel+'" aria-label="Andel av taket"><span style="width:'+andel+'%"></span></div>'
  +(nadd?'<p class="ide-kostnad-varning" role="note">Taket är nått. Modellvalet gör inga fler anrop i den här ronden förrän du höjer taket eller startar en ny rond.</p>':'')
  +'<details class="ide-kostnad-hoj"'+(nadd?' open':'')+'><summary>Ändra taket för den här idén</summary><form data-ide-tak-form="'+id+'" class="delivery-form">'
  +'<label>Nytt tak (kr)<input name="tak" type="number" min="0" max="500" step="1" required value="'+esc(String(Math.min(500,Math.max(tak,Math.ceil(kostnad)+10))))+'"></label>'
  +'<label>Motivering<input name="motivering" minlength="3" maxlength="500" required placeholder="Till exempel: analysen behöver en skill till"></label>'
  +'<button type="submit"'+dis+'>Spara taket</button></form></details>';
}
async function loadIdeKostnad(ideId){
 const host=document.querySelector('[data-ide-kostnad="'+CSS.escape(ideId)+'"]');if(!host)return;
 const generation=++ideKostnadGeneration;
 try{
  const r=await sb.from('zeus_ide_kostnad').select('*').eq('ide_id',ideId).limit(1);
  if(generation!==ideKostnadGeneration)return;
  if(r.error&&ideKostnadSaknas(r.error)){host.innerHTML=ideKostnadHtml(null,'ej_installerad');return;}
  if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(IDE_KOSTNAD_SCHEMAS.row,x)))throw Error('unavailable');
  host.innerHTML=ideKostnadHtml(r.data[0]||null);
 }catch{if(generation===ideKostnadGeneration)host.innerHTML=ideKostnadHtml(null);}
}
document.addEventListener('submit',async e=>{
 const f=e.target.closest('[data-ide-tak-form]');if(!f)return;e.preventDefault();if(ideKostnadBusy)return;
 const args={p_ide:f.dataset.ideTakForm,p_tak_sek:Number(f.elements.tak.value),p_motivering:f.elements.motivering.value.trim()};
 if(!Number.isFinite(args.p_tak_sek)||!schemaCheck(IDE_KOSTNAD_SCHEMAS['satt_tak.args'],args)){$('ideaMessage').textContent='Ange ett tak på 0–500 kr och en motivering (minst tre tecken).';return;}
 if(!confirm('Sätt taket för den här idén till '+args.p_tak_sek+' kr per rond?\nDet gäller direkt och sparas med din motivering.'))return;
 ideKostnadBusy=true;f.querySelector('button').disabled=true;
 try{
  const r=await sb.rpc('zeus_ide_satt_tak',args);
  if(r.error){$('ideaMessage').textContent=String(r.error.message||'Taket kunde inte sparas.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300);return;}
  if(!schemaCheck(IDE_KOSTNAD_SCHEMAS['satt_tak.response'],r.data)||r.data.ide_id!==args.p_ide||Number(r.data.tak_sek)!==args.p_tak_sek)throw Error('unconfirmed');
  $('ideaMessage').textContent='Taket för idén är nu '+thinMoney(r.data.tak_sek)+' per rond.';
 }catch{$('ideaMessage').textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{ideKostnadBusy=false;await loadIdeKostnad(args.p_ide);}
});
