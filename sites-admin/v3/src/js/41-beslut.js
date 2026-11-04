// ---------- v3: Beslutskö ----------
// Alla köer i en lista (zeus_beslutsko, 192). Ägarbeslut besvaras här med zeus_agarbeslut_svara;
// beställningar, eskaleringar och agenternas godkännanden besvaras här via 58-leverans.js; övriga köer
// besvaras tills vidare där de besvaras i dag, och raden länkar dit.
// En fråga om merge för en byggd del i ett projekt (zeus_agarbeslut typ merge_pr med project_id, 211) får en
// tredje knapp: Ja, och stanna efter denna del. Den pausar projektet vid nästa säkra checkpoint
// (zeus_projekt_pausa_checkpoint, 210/215) och svarar sedan ja, så att nästa del aldrig startar vid mergen.
const KALLA={agarbeslut:'Ägarbeslut',styrelse:'Styrelsen',godkannande:'Agentens godkännande',ide:'Idé att godkänna',leveranssteg:'Leveranssteg',bestallning:'Bygggodkännande',eskalering:'Eskalering',budget:'Budget'};
const UUID_RE=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Den gamla sidan ligger på /v2/ sedan v3 blev standard (Tobias 2026-11-02).
const GAMMAL_PLATS={styrelse:'/v2/#projects',ide:'#ideer',leveranssteg:'/v2/#ideas',budget:'/v2/#pengar'};
let beslutFilter='alla',beslutRader=[],beslutStanna=new Set();
const STANNA_ORSAK='Ägaren stannar efter denna del (beslutskön).';
// Vilka ägarbeslut i kön som är en fråga om merge av en byggd del i ett projekt. Kön (192) visar inte typen,
// så frågorna läses i zeus_agarbeslut (bara kolumnerna som behövs; tabellen har fler kolumner än radkontraktet).
// Kan de inte läsas visas ingen tredje knapp (Ja och Nej finns kvar).
async function lasStannaIds(ko){
 const ids=ko.filter(r=>r.kalla==='agarbeslut'&&UUID_RE.test(r.project_id||'')).map(r=>r.id);
 if(!ids.length)return new Set();
 try{
  const {data,error}=await sb.from('zeus_agarbeslut').select('id,typ,status,project_id').in('id',ids);
  if(error||!Array.isArray(data))return new Set();
  const ko2=new Map(ko.map(r=>[r.id,r]));
  return new Set(data.filter(a=>a&&a.typ==='merge_pr'&&a.status==='vantar'&&UUID_RE.test(a.project_id||'')&&ko2.get(a.id)?.project_id===a.project_id).map(a=>a.id));
 }catch{return new Set();}
}
function beslutKort(r){
 const niva=r.niva==='projekt'?'<span class="chip projekt">Projekt'+(r.projekt?' · '+esc(String(r.projekt).split(':')[0]):'')+'</span>':'<span class="chip zeus">Zeus · systemet</span>';
 let h='<article class="beslut niva-'+esc(r.niva)+'" data-id="'+esc(r.id)+'"><div class="huvud">'+niva+'<span class="chip">'+esc(KALLA[r.kalla]||r.kalla)+'</span>'
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'')
  +'<span class="nar">'+esc(tid(r.skapad_at))+(r.forfaller_at?' · förfaller '+esc(tid(r.forfaller_at)):'')+'</span></div><div class="kropp"><h2>'+esc(r.rubrik)+'</h2>'
  +(r.beskrivning?'<p>'+esc(r.beskrivning)+'</p>':'')+(r.belopp_sek!=null?'<p class="dampad">Belopp: <span class="num">'+kr(r.belopp_sek)+'</span></p>':'');
 if(r.kalla==='agarbeslut'){
  h+='<label class="dampad" for="k-'+esc(r.id)+'">Kommentar (valfri)</label><textarea id="k-'+esc(r.id)+'" maxlength="1000"></textarea>'
   +'<div class="rad"><button type="button" class="ja" data-svar="ja">Ja</button>'
   +(beslutStanna.has(r.id)?'<button type="button" data-svar="ja" data-stanna="1">Ja, och stanna efter denna del</button>':'')
   +'<button type="button" data-svar="nej">Nej</button><span class="dampad" role="status"></span></div>';
 }else if(levBeslutKropp(r)!==null){
  h+=levBeslutKropp(r);
 }else{
  const cellStyr=r.kalla==='leveranssteg'&&UUID_RE.test(r.project_id||'');
  const plats=cellStyr?'#projekt/'+r.project_id+'/styrning':GAMMAL_PLATS[r.kalla];
  h+='<div class="rad"><a href="'+esc(plats)+'">'+(cellStyr?'Öppna projektets styrning':plats.startsWith('/')?'Svara i nuvarande sida':'Öppna idén')+' →</a></div>';
 }
 return h+'</div></article>';
}
function ritaBeslut(){
 const rader=sorteraKo(beslutRader).filter(r=>beslutFilter==='alla'||r.niva===beslutFilter);
 const n=v=>beslutRader.filter(r=>v==='alla'||r.niva===v).length;
 let h='<div class="filter" role="tablist" aria-label="Filtrera">'+[['alla','Alla'],['projekt','Projekt'],['zeus','Zeus']].map(([v,t])=>'<button type="button" role="tab" data-filter="'+v+'" aria-selected="'+(beslutFilter===v)+'">'+t+' · '+n(v)+'</button>').join('')+'</div>';
 h+='<p class="dampad" role="status" id="beslutStatus"></p>'+pcNotisHtml();
 h+=rader.length?rader.map(beslutKort).join(''):'<div class="tom">Inget '+(beslutFilter==='zeus'?'från Zeus':beslutFilter==='projekt'?'från projekten':'')+' väntar på dig.</div>';
 if(beslutFilter!=='projekt')h+=ritaLevBestallningar();
 $('vy').innerHTML=h;
 const a=$('beslutAntal');if(a){a.hidden=!beslutRader.length;a.textContent=beslutRader.length;}
}
async function vyBeslut(){
 try{const [ko,lev]=await Promise.all([lasBeslutsko(),lasLevData()]);beslutStanna=await lasStannaIds(ko);beslutRader=ko;levData=lev;pcNotisKo(ko);ritaBeslut();}catch(e){$('vy').innerHTML=felRuta(e);}
}
// stanna: pausa projektet först; misslyckas pausen (utom när den redan är begärd) skickas inget ja.
async function svaraBeslut(kort,svar,stanna){
 const id=kort.dataset.id,kommentar=kort.querySelector('textarea')?.value.trim()||null,status=kort.querySelector('[role="status"]');
 const args={p_id:id,p_svar:svar,p_kommentar:kommentar};
 if(!schemaCheck(V3_SCHEMAS.svara,args)){status.textContent='Svaret följer inte kontraktet (kommentaren får vara högst 1 000 tecken).';return;}
 const rad=stanna?beslutRader.find(r=>r.id===id):null,pausArgs=rad?{p_projekt:rad.project_id,p_orsak:STANNA_ORSAK}:null;
 if(stanna&&(svar!=='ja'||!beslutStanna.has(id)||!pausArgs||!schemaCheck(V3_SCHEMAS.pausa,pausArgs))){status.textContent='Projektet kunde inte pausas härifrån. Inget svar skickades.';return;}
 kort.querySelectorAll('button').forEach(b=>b.disabled=true);
 if(stanna){
  status.textContent='Pausar projektet efter denna del…';
  const p=await sb.rpc('zeus_projekt_pausa_checkpoint',pausArgs);
  if(p.error&&!/pausas redan/.test(String(p.error.message||''))){status.textContent='Pausen sparades inte, inget svar skickades: '+String(p.error.message||'').replace(/^zeus_spärr:\s*/,'');kort.querySelectorAll('button').forEach(b=>b.disabled=false);return;}
 }
 status.textContent=stanna?'Projektet stannar efter denna del. Sparar ja…':'Sparar…';
 const {error}=await sb.rpc('zeus_agarbeslut_svara',args);
 if(error){status.textContent=(stanna?'Projektet stannar efter denna del, men svaret sparades inte: ':'Svaret sparades inte: ')+String(error.message||'').replace(/^zeus_spärr:\s*/,'');kort.querySelectorAll('button').forEach(b=>b.disabled=false);return;}
 toast(stanna?'Ja sparat. Zeus verkställer och stannar efter denna del.':svar==='ja'?'Ja sparat. Zeus verkställer.':'Nej sparat.');
 await vyBeslut();
}
document.addEventListener('click',e=>{
 const f=e.target.closest?.('[data-filter]');if(f){beslutFilter=f.dataset.filter;ritaBeslut();return;}
 const s=e.target.closest?.('[data-svar]');if(s){const kort=s.closest('.beslut');if(kort)svaraBeslut(kort,s.dataset.svar,s.dataset.stanna==='1');}
});
