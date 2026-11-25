// ---------- v3: Zeus · systemet → Händelser i koden ----------
// Tobias 2026-11-25: "ja händelseloggen". En rad per händelse i GitHub (migration 361): en PR öppnad, stängd, öppnad
// igen, mergad eller uppdaterad, och en push till en gren, med tid i svensk tid, vems grenen är och vem som gjorde
// det. Larmen räknas i databasen (AGARBESLUT 2026-11-25, regeln i #1062) och visas röda överst. Bara ägarens session läser; inga nycklar.
// Varje rad prövas mot sitt kontrakt innan den visas.
const KH_MAX=500,KH_DYGN=7;
const KH_V3={rad:@contract("views/zeus_kodhandelser.row.schema.json"),dygn:@contract("views/zeus_kodhandelse_dygn.row.schema.json")};
const KH_HANDELSE={oppnad:'Öppnad',stangd:'Stängd',oppnad_igen:'Öppnad igen',mergad:'Mergad',pushad:'Pushad',uppdaterad:'Nya commits i PR:en'};
// Aktiva parter (kanon 2026-11-23, ROLLER.md). Kimi är inte part sedan 2026-11-22; prefixet kimi/ finns kvar i databasen som
// historik (RESERVATIONER.json), så Kimi visas med namn och i en egen dygnskolumn men har inget filter.
const KH_PART={claude:'Claude',codex:'Codex',cursor:'Cursor'};
const KH_NAMN={...KH_PART,kimi:'Kimi (utgått 2026-11-22)'};
const KH_LARM={annan_parts_pr:'Stängde eller öppnade igen en annan parts PR',annan_parts_gren:'Pushade till en annan parts gren',massstangning:'Fler än en PR stängd inom 10 sekunder av samma aktör'};
const KH_KALLA={uppdrag:'uppdragsraden',prefix:'grenprefixet'};
let khData=null,khFilter={part:'alla',typ:'alla'},khNummer=0;
// Svensk tid (CET/CEST), med sekunder: massstängningen avgörs på sekunder.
const KH_TIDFORMAT=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit'});
function khTid(t){const d=new Date(t);return Number.isNaN(d.getTime())?'–':KH_TIDFORMAT.format(d);}
async function khLas(){
 const [rader,dygn]=await Promise.allSettled([
  lasVy('zeus_kodhandelser',KH_V3.rad,q=>q.order('tid',{ascending:false}).order('id',{ascending:false}).limit(KH_MAX)),
  lasVy('zeus_kodhandelse_dygn',KH_V3.dygn,q=>q.order('dag',{ascending:false}).limit(KH_DYGN))]);
 return {rader:rader.status==='fulfilled'?rader.value:null,dygn:dygn.status==='fulfilled'?dygn.value:null};
}
// Filter per part (gjorde det eller äger grenen; okänd = parten som gjorde det gick inte att avgöra) och per typ.
function khFiltrera(rader,f){
 return rader.filter(r=>(f.part==='alla'||(f.part==='okand'?r.aktor_part===null:r.aktor_part===f.part||r.gren_part===f.part))
  &&(f.typ==='alla'||r.handelse===f.typ));
}
function khVem(r){
 const part=r.aktor_part?KH_NAMN[r.aktor_part]:'okänd part';
 return esc(r.aktor)+(r.via_app?' <span class="dampad">via '+esc(r.via_app)+'</span>':'')+' <span class="chip'+(r.aktor_part?'':' hog')+'">'+esc(part)+'</span>';
}
function khVems(r){
 if(!r.gren_part)return '<span class="dampad">ingen part</span>';
 return '<span class="chip">'+esc(KH_NAMN[r.gren_part])+'</span> <span class="dampad">enligt '+esc(KH_KALLA[r.gren_kalla]||r.gren_kalla)+(r.gren_reserv?', reserv '+esc(KH_NAMN[r.gren_reserv]):'')+'</span>';
}
function khPr(r){
 if(r.pr===null)return '<span class="dampad">–</span>';
 return '<a href="https://github.com/'+esc(r.repo)+'/pull/'+esc(String(r.pr))+'" rel="noopener" target="_blank">#'+esc(String(r.pr))+'</a>';
}
function khRad(r){
 return '<tr data-kh-rad="'+esc(String(r.id))+'"'+(r.larm.length?' class="kh-larm"':'')+'><td class="num">'+esc(khTid(r.tid))+'</td><td>'+esc(KH_HANDELSE[r.handelse])+'</td><td>'+khPr(r)
  +'</td><td><code>'+esc(r.gren||'–')+'</code></td><td>'+khVems(r)+'</td><td>'+khVem(r)+'</td><td>'
  +(r.larm.length?r.larm.map(l=>'<span class="chip fel">'+esc(KH_LARM[l])+'</span>').join(' '):'<span class="dampad">–</span>')+'</td></tr>';
}
function khTabell(rader,etikett){
 return '<div class="tabell-rull" tabindex="0" role="region" aria-label="'+esc(etikett)+'"><table class="tabell"><thead><tr><th class="num">Tid (svensk tid)</th><th>Händelse</th><th>PR</th><th>Gren</th><th>Vems gren</th><th>Vem gjorde det</th><th>Larm</th></tr></thead><tbody>'
  +rader.map(khRad).join('')+'</tbody></table></div>';
}
function khFilterHtml(rader){
 const knapp=(nyckel,varde,text)=>'<button type="button" data-kh-'+nyckel+'="'+esc(varde)+'" aria-pressed="'+(khFilter[nyckel]===varde)+'">'+esc(text)+'</button>';
 const n=(f)=>khFiltrera(rader,{...khFilter,...f}).length;
 return '<div class="filter" role="group" aria-label="Part">'+[['alla','Alla parter'],...Object.entries(KH_PART),['okand','Okänd part']].map(([v,t])=>knapp('part',v,t+' · '+n({part:v}))).join('')+'</div>'
  +'<div class="filter" role="group" aria-label="Typ">'+[['alla','Alla typer'],...Object.entries(KH_HANDELSE)].map(([v,t])=>knapp('typ',v,t+' · '+n({typ:v}))).join('')+'</div>';
}
function khDygnHtml(dygn){
 if(dygn===null)return '<section class="kort" id="khDygn"><h2>Dygnssummering</h2><p class="dampad" role="alert">Dygnssummeringen kunde inte läsas.</p></section>';
 if(!dygn.length)return '<section class="kort" id="khDygn"><h2>Dygnssummering</h2><p class="dampad">Inga händelser än.</p></section>';
 const td=v=>'<td class="num">'+esc(String(v))+'</td>';
 return '<section class="kort" id="khDygn"><h2>Dygnssummering</h2><p class="dampad">De senaste '+KH_DYGN+' dygnen med händelser, i svensk tid.</p>'
  +'<div class="tabell-rull" tabindex="0" role="region" aria-label="Dygnssummering"><table class="tabell"><thead><tr><th>Dygn</th><th class="num">Händelser</th><th class="num">Öppnade</th><th class="num">Stängda</th><th class="num">Öppnade igen</th><th class="num">Mergade</th><th class="num">Pushar</th><th class="num">Nya commits i PR</th><th class="num">Larm</th><th class="num">Claude</th><th class="num">Codex</th><th class="num">Cursor</th><th class="num">Kimi (utgått)</th><th class="num">Okänd part</th></tr></thead><tbody>'
  +dygn.map(d=>'<tr'+(d.larm?' class="kh-larm"':'')+'><td>'+esc(d.dag)+'</td>'+td(d.handelser)+td(d.oppnade)+td(d.stangda)+td(d.oppnade_igen)+td(d.mergade)+td(d.pushar)+td(d.uppdaterade)
   +'<td class="num">'+(d.larm?'<span class="chip fel">'+esc(String(d.larm))+'</span>':'0')+'</td>'+td(d.av_claude)+td(d.av_codex)+td(d.av_cursor)+td(d.av_kimi)+td(d.av_okand)+'</tr>').join('')
  +'</tbody></table></div></section>';
}
function khHtml(d){
 if(!d||d.rader==null)return '<section class="kort" id="khHandelser"><h2>Händelser i koden</h2><p class="dampad" role="alert">Händelserna kunde inte läsas. Inget visas som om det vore rätt.</p></section>'+khDygnHtml(d?.dygn??null);
 const valda=khFiltrera(d.rader,khFilter),larm=valda.filter(r=>r.larm.length),ovriga=valda.filter(r=>!r.larm.length);
 let h='<section class="kort" id="khLarm"><h2>Larm</h2>';
 h+=larm.length?'<div class="fas-kill" role="alert"><p><b>'+larm.length+(larm.length===1?' händelse':' händelser')+' med larm.</b> En part har rört en annan parts PR eller gren, eller fler än en PR stängdes inom några sekunder (AGARBESLUT 2026-11-25, regeln i #1062).</p>'+khTabell(larm,'Händelser med larm')+'</div>'
  :'<p class="dampad">Inga larm bland de visade händelserna.</p>';
 h+='</section>';
 h+='<section class="kort" id="khHandelser"><h2>Alla händelser</h2><p class="dampad">Vems grenen är avgörs av uppdragsraden i RESERVATIONER.json och annars av grenprefixet, aldrig av GitHub-kontot. Okänd part: händelsen gjordes från ett konto utan app eller commit som visar vilken part det var.'
  +(d.rader.length>=KH_MAX?' Visar de senaste '+KH_MAX+' händelserna.':'')+'</p>'+khFilterHtml(d.rader)
  +(ovriga.length?khTabell(ovriga,'Händelser utan larm'):'<p class="dampad">Inga händelser utan larm med de valda filtren.</p>')+'</section>';
 return h+khDygnHtml(d.dygn);
}
// Ett sent svar eller ett filterklick ritar bara när fliken fortfarande är öppen (granskningen av #1065, M1).
const khOppen=()=>typeof aktuellRutt==='undefined'||!aktuellRutt||aktuellRutt.id==='zeus/kodhandelser';
function khRita(){if(!khOppen())return;if($('vy')&&khData)$('vy').innerHTML=khHtml(khData);}
async function vyKodhandelser(){
 const mitt=++khNummer;
 const d=await khLas();
 if(mitt!==khNummer||!khOppen())return;
 khData=d;khRita();
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-kh-part],[data-kh-typ]');if(!b)return;
 if(b.dataset.khPart!==undefined)khFilter={...khFilter,part:b.dataset.khPart};
 else khFilter={...khFilter,typ:b.dataset.khTyp};
 khRita();
});
