// ---------- Beslutskön (183) ----------
// Tobias 2026-10-30: "här vill jag kunna ta beslut i zeus". Claude och agenterna ställer frågan i
// zeus_agarbeslut; här svarar Tobias Ja eller Nej med en valfri kommentar. Ett ja på en merge
// verkställs av workflowet zeus-agarbeslut när CI är grön; resultatet skrivs tillbaka på frågan.
// GitHub-länken finns kvar som detaljer. Det som inte kan läsas visas som okänt, aldrig som tomt.
const BESLUT_SCHEMAS={"svara.args":@contract("rpc/zeus_agarbeslut_svara.args.schema.json"),"rad":@contract("views/zeus_agarbeslut.row.schema.json")};
const BESLUT_TYP={merge_pr:'Merga PR',drift_migration:'Kör migration',ovrigt:'Beslut'};
const BESLUT_STATUS={vantar:'Väntar på dig',ja:'Ja · verkställs',nej:'Nej',verkstalld:'Klart',misslyckad:'Gick inte',inaktuell:'Inaktuell',omklassificerad:'Omklassificerad · ärende'};
const BESLUT_LAGE={vantar:'vantar_dig',ja:'kors',nej:'okand',verkstalld:'klar',misslyckad:'blockerad',inaktuell:'okand',omklassificerad:'klar'};
let beslutBusy=false,beslutGeneration=0,beslutRader=null,beslutLaddar=false;
function beslutTid(v){const t=Date.parse(v);return Number.isFinite(t)?new Date(t).toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',dateStyle:'short',timeStyle:'short'}):'';}
// Kortet står överst i Vad väntar på dig (Översikten, 25-oversikt-v2). Finns den inte än står det
// före arbetsläget och flyttas upp när den har byggts.
function ensureBeslutCard(){
 let card=$('card-beslut');
 if(!card){
  const parent=$('attention')?.parentElement;if(!parent)return null;
  card=document.createElement('section');card.className='card';card.id='card-beslut';
  card.innerHTML='<div class="row row-mellan"><h3>Frågor från Claude och agenterna</h3><button id="beslutRefresh" type="button">Uppdatera</button></div>'
   +'<p class="muted">Ett ja verkställs automatiskt: en PR mergas när CI är grön, annat görs av Claude. Ett nej stänger frågan. Inget körs utan ditt svar.</p>'
   +'<p id="beslutMessage" role="status" aria-live="polite"></p><div id="beslutBody"><p class="muted">Hämtar besluten…</p></div>';
  parent.insertBefore(card,$('card-arbetslage')||$('attention').nextSibling);
  $('beslutRefresh').onclick=()=>loadBeslut(true);
 }
 const plats=document.querySelector('#vantarPaDig .beslut-plats');
 if(plats&&card.parentElement!==plats)plats.prepend(card);
 return $('beslutBody');
}
// Ren funktion: ett kort. Bara en väntande fråga har knapparna.
function beslutKort(b){
 const id=esc(b.id),kostnad=Number.isFinite(Number(b.kostnad_sek))&&b.kostnad_sek!==null?'<div class="bs-rad"><b>Kostnad</b><span>'+esc(Number(b.kostnad_sek).toLocaleString('sv-SE'))+' kr</span></div>':'';
 const lank=b.lank&&/^https:\/\/github\.com\/Carneteg\/Project-Zeus\//.test(b.lank)?'<a href="'+esc(b.lank)+'" target="_blank" rel="noopener noreferrer">Visa detaljer'+(b.pr_nummer?' (#'+esc(b.pr_nummer)+')':'')+'</a>':'';
 let html='<article class="bs-kort bs-'+esc(b.status)+'" data-beslut="'+id+'" data-beslut-status="'+esc(b.status)+'">'
  +'<div class="row row-mellan"><strong>'+esc(b.rubrik)+'</strong>'+uxChip(BESLUT_LAGE[b.status]||'okand',BESLUT_STATUS[b.status]||b.status)+'</div>'
  +'<p class="muted">'+esc(BESLUT_TYP[b.typ]||b.typ)+(b.migration?' · migration '+esc(b.migration):'')+' · frågat av '+esc(b.fragat_av)+' '+esc(beslutTid(b.skapad_at))+'</p>'
  +'<p class="bs-forklaring">'+esc(b.forklaring)+'</p>'
  +(b.detaljer?'<div class="bs-forklaring" data-avsikt-fulltext>'+esc(b.detaljer)+'</div>':'')
  +'<div class="bs-rad"><b>Om du säger ja</b><span>'+esc(b.vid_ja)+'</span></div>'
  +'<div class="bs-rad"><b>Om du säger nej</b><span>'+esc(b.vid_nej)+'</span></div>'+kostnad;
 if(b.status==='vantar'){
  const dis=beslutBusy?' disabled':'';
  html+='<form class="bs-svar" data-beslut-form="'+id+'"><label>Kommentar (valfri)<textarea name="kommentar" rows="2" maxlength="1000"></textarea></label>'
   +'<div class="bs-knappar"><button type="submit" class="primary" value="ja"'+dis+'>Ja</button><button type="submit" value="nej"'+dis+'>Nej</button>'+lank+'</div></form>';
 }else{
  html+=(b.besvarad_at?'<p class="muted">Ditt svar '+esc(beslutTid(b.besvarad_at))+(b.kommentar?': '+esc(b.kommentar):'')+'</p>':'')
   +(b.resultat?'<p>'+esc(b.resultat)+'</p>':b.status==='ja'?'<p class="muted">Verkställs. Det här uppdateras när det är gjort.</p>':'')
   +(lank?'<p>'+lank+'</p>':'');
 }
 return html+'</article>';
}
// Ren funktion: väntande först, sedan det som verkställs, sedan de senaste sju dygnens avslutade.
function beslutHtml(rows,nu=Date.now()){
 if(!Array.isArray(rows))return '<p class="muted">Beslutskön kunde inte läsas. Läget är okänt; svara inte på något i chatten som om kön vore tom.</p>';
 const vantar=rows.filter(b=>b.status==='vantar'),ja=rows.filter(b=>b.status==='ja');
 const klara=rows.filter(b=>!['vantar','ja'].includes(b.status)&&nu-Date.parse(b.verkstalld_at||b.besvarad_at||b.skapad_at)<7*864e5);
 return (vantar.length?vantar.map(beslutKort).join(''):'<p class="muted">Inga frågor väntar på dig.</p>')
  +(ja.length?'<h3>Verkställs</h3>'+ja.map(beslutKort).join(''):'')
  +(klara.length?'<details class="bs-klara"><summary>Senaste besluten ('+klara.length+')</summary>'+klara.map(beslutKort).join('')+'</details>':'');
}
function beslutArgs(id,svar,kommentar){const k=String(kommentar||'').trim();return {p_id:id,p_svar:svar,p_kommentar:k?k.slice(0,1000):null};}
async function loadBeslut(force=false){
 const el=ensureBeslutCard();if(!el||(beslutLaddar&&!force))return;
 const generation=++beslutGeneration;beslutLaddar=true;
 try{
  const {data,error}=await sb.from('zeus_agarbeslut').select('*').order('skapad_at',{ascending:false}).limit(100);
  if(generation!==beslutGeneration)return;
  beslutRader=error||!Array.isArray(data)||data.some(r=>!schemaCheck(BESLUT_SCHEMAS.rad,r))?null:data;
 }catch{if(generation===beslutGeneration)beslutRader=null;}
 finally{if(generation===beslutGeneration)beslutLaddar=false;}
 if(generation!==beslutGeneration)return;
 arbetslageBeslut=beslutRader===null?false:beslutRader;_beslutRenderArbetslage(); // arbetsläget visar köns frågor live
 if(el.querySelector('[data-beslut-form] textarea:focus'))return; // skriver Tobias en kommentar ritas inget om
 // 2026-10-31: kön läses om med några sekunders mellanrum. Rita bara om när innehållet ändrats; annars kan
 // en omritning mitt i ett klick på Ja eller Nej svälja klicket (inget svar skickades för #355 07:39).
 const html=beslutHtml(beslutRader);if(el.dataset.ritat!==html){el.innerHTML=html;el.dataset.ritat=html;}
}
document.addEventListener('submit',async e=>{
 const f=e.target.closest('[data-beslut-form]');if(!f)return;e.preventDefault();if(beslutBusy)return;
 const svar=e.submitter?.value==='ja'?'ja':'nej',args=beslutArgs(f.dataset.beslutForm,svar,f.elements.kommentar.value);
 const b=(beslutRader||[]).find(r=>r.id===args.p_id),msg=$('beslutMessage');
 if(!b||!schemaCheck(BESLUT_SCHEMAS['svara.args'],args)){msg.textContent='Svaret kunde inte skickas. Uppdatera och försök igen.';return;}
 if(!confirm((svar==='ja'?'Ja: ':'Nej: ')+b.rubrik+'\n\n'+(svar==='ja'?b.vid_ja:b.vid_nej)))return;
 beslutBusy=true;f.querySelectorAll('button').forEach(x=>{x.disabled=true;});
 try{
  const r=await sb.rpc('zeus_agarbeslut_svara',args);
  msg.textContent=r.error?String(r.error.message||'Svaret kunde inte sparas.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300)
   :svar==='ja'?(b.typ==='merge_pr'?'Ja är sparat. PR:en mergas när CI är grön'+(r.data?.startad?'; jobbet har startats.':'.'):'Ja är sparat. Claude verkställer och skriver resultatet här.'):'Nej är sparat. Inget görs.';
 }catch{msg.textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{beslutBusy=false;const body=$('beslutBody');if(body)delete body.dataset.ritat;await loadBeslut(true);} // efter ett svar ritas kortet alltid om
});
const _beslutRenderArbetslage=renderArbetslage;
renderArbetslage=function(){_beslutRenderArbetslage();loadBeslut();};
// ---------- End beslutskön ----------
