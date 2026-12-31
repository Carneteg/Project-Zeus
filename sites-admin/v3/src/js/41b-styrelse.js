// ---------- v3: Beslutskö → styrelseärenden (board_requests) ----------
// Projektbeslut och styrelseärenden besvaras i kön i stället för i gamla sidan. Samma skrivningar som
// nuvarande sidas 07 (renderQueue/answer): board_requests får status, svar och tid; ett godkänt eller
// avslaget ärende med föreslaget köp bokar eller nekar posten i board_ledger (liggarens eget tak avgör);
// projektet slutar vänta på ägaren när inget annat ärende är öppet. Tabellerna har inga RPC-kontrakt, så
// ärendet läses om före svaret, varje uppdatering gäller bara ett öppet ärende och räknas klar först när
// raden som kommer tillbaka har det nya läget. Varje svar kräver confirm(). Kortet ritas av Beslutskön;
// här byts bara dess länk till gamla sidan mot knapparna. Detaljer-knappen följer med, eftersom kortet bara visar
// en sammanfattning av ärendet och hela texten står i Detaljer.
const BST_SVAR={godkänd:'Godkänn','avslagen':'Avslå','frågad':'Be om förtydligande'};
const BST_OBEKRAFTAT='Svaret kunde inte bekräftas. Det kan ha sparats. Uppdatera kön och kontrollera före ett nytt försök.';
const bstUuid=v=>typeof v==='string'&&PF_UUID.test(v);
const bstArArende=r=>!!r&&bstUuid(r.id)&&typeof r.status==='string'&&typeof r.title==='string'&&(r.project_id==null||bstUuid(r.project_id))&&(r.ledger_id==null||bstUuid(r.ledger_id));
let bstUpptagen=false;
function bstKnappar(r){
 return '<label class="dampad" for="bst-'+esc(r.id)+'">Ditt svar (krävs för en fråga, valfritt vid avslag)</label><textarea id="bst-'+esc(r.id)+'" maxlength="2000"></textarea>'
  +'<div class="rad">'+Object.entries(BST_SVAR).map(([v,t])=>'<button type="button"'+(v==='godkänd'?' class="ja"':v==='avslagen'?' class="nej"':'')+' data-bst-svar="'+esc(v)+'">'+esc(t)+'</button>').join('')
  +'<button type="button" class="detalj-knapp" data-beslut-detalj>Detaljer →</button><span class="dampad" role="status"></span></div>';
}
// Om Beslutskön någon gång gör beslutKort till en konstant faller sidan tillbaka på länken; test-v3-paritet-b
// kräver knapparna, så det syns direkt.
const _bstBeslutKort=beslutKort;
try{
 beslutKort=function(r){
  const h=_bstBeslutKort(r);
  if(r.kalla!=='styrelse'||!bstUuid(r.id))return h;
  const i=h.lastIndexOf('<div class="rad">');
  return i<0?h:h.slice(0,i)+bstKnappar(r)+'</div></article>';
 };
}catch{}
async function bstSvara(id,svar,text,status){
 const visa=t=>{if(status)status.textContent=t;};
 const anteckning=String(text||'').trim();
 if(bstUpptagen||!bstUuid(id)||!Object.hasOwn(BST_SVAR,svar))return false;
 if(svar==='frågad'&&Array.from(anteckning).length<3){visa('Skriv din fråga till styrelsen (minst 3 tecken). Inget skickades.');return false;}
 if(Array.from(anteckning).length>2000){visa('Svaret får vara högst 2 000 tecken. Inget skickades.');return false;}
 let r;
 try{
  const d=await lasTabell(sb.from('board_requests').select('id,project_id,status,title,ledger_id,value_sek').eq('id',id).limit(1),'Ärendet');
  r=d.length===1&&bstArArende(d[0])&&d[0].id===id?d[0]:null;
 }catch{visa('Ärendet kunde inte läsas. Inget skickades.');return false;}
 if(!r||r.status!=='öppen'){visa('Ärendet är inte längre öppet. Uppdatera kön.');return false;}
 const fraga=svar==='godkänd'?'Godkänn ärendet?\n'+r.title+(r.ledger_id?'\n\nDet föreslagna köpet bokas om det ryms i månadens tak.':'')
  :svar==='avslagen'?'Avslå ärendet?\n'+r.title+(r.ledger_id?'\n\nDet föreslagna köpet nekas.':''):'Skicka frågan till styrelsen?\n'+r.title+'\n\n'+anteckning+'\n\nSvaret kommer i nästa cykel.';
 if(!confirm(fraga))return false;
 bstUpptagen=true;visa('Sparar…');
 const nu=new Date().toISOString(),patch={status:svar,answered_at:nu};
 if(anteckning)patch.answer=anteckning;
 try{
  const u=await sb.from('board_requests').update(patch).eq('id',id).eq('status','öppen').select('id,status');
  if(u.error&&/zeus_spärr:|violates|permission/i.test(String(u.error.message||''))){visa('Svaret nekades: '+String(u.error.message).slice(0,300));return false;}
  if(u.error||!Array.isArray(u.data)||u.data.length!==1||u.data[0].id!==id||u.data[0].status!==svar)throw new Error('obekräftat');
  let tillagg='';
  if(r.ledger_id&&svar!=='frågad'){
   const l=await sb.from('board_ledger').update({status:svar==='godkänd'?'godkänd':'nekad',decided_at:nu}).eq('id',r.ledger_id).select('id,status');
   if(l.error)tillagg=svar==='godkänd'?' Men liggaren nekade köpet: '+String(l.error.message||'').slice(0,200):' Men köpet kunde inte markeras som nekat.';
   else if(!Array.isArray(l.data)||l.data.length!==1||l.data[0].id!==r.ledger_id)tillagg=' Köpets läge kunde inte bekräftas.';
  }
  if(r.project_id){
   const kvar=await sb.from('board_requests').select('id').eq('project_id',r.project_id).eq('status','öppen').limit(1);
   if(!kvar.error&&Array.isArray(kvar.data)&&!kvar.data.length)await sb.from('board_projects').update({waiting_on_owner:false}).eq('id',r.project_id).select('id');
  }
  visa((svar==='godkänd'?'Godkänt.':svar==='avslagen'?'Avslaget.':'Frågan är skickad till styrelsen.')+tillagg);
  toast(status?.textContent||'Sparat.');
  bstUpptagen=false;await vyBeslut();return true;
 }catch{visa(BST_OBEKRAFTAT);return false;}
 finally{bstUpptagen=false;}
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-bst-svar]');if(!b||b.disabled)return;
 const kort=b.closest('.beslut');if(!kort)return;
 bstSvara(kort.dataset.id,b.dataset.bstSvar,kort.querySelector('textarea')?.value,kort.querySelector('[role="status"]'));
});
