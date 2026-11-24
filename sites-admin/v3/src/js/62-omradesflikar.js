// Kommandobryggan: en flik per område (Tobias 2026-11-24).
// Zeus-fliken (cockpit/60-cockpit.js) behålls byte-identisk i beteende; flikraden
// läggs ovanför. Saknad siffra = "okänt", aldrig 0. Ingen ny databaskod.
const OF_RESERV=@reservationer();
const OF_FLIKAR=[
 {id:'cockpit',etikett:'Zeus',hash:'#cockpit'},
 {id:'roadmap-byggare',etikett:'Roadmap och byggare',hash:'#roadmap-byggare'},
 {id:'ideer',etikett:'Idéer',hash:'#ideer'},
 {id:'portfolj',etikett:'Projekt',hash:'#portfolj'},
 {id:'bygge-moln',etikett:'Bygge och moln',hash:'#bygge-moln'},
 {id:'zeus/vaxeln',etikett:'Växeln',hash:'#zeus/vaxeln'},
 {id:'zeus',etikett:'Drift',hash:'#zeus'},
 {id:'granskning-pr',etikett:'Granskning och PR',hash:'#granskning-pr'},
 {id:'vakter',etikett:'Vakter',hash:'#vakter'},
 {id:'ekonomi',etikett:'Ekonomi',hash:'#ekonomi'}
];
const OF_AKTIV=new Set(OF_FLIKAR.map(f=>f.id));
function ofTal(v){return v===null||v===undefined||Number.isNaN(v)?'okänt':String(v);}
function ofFlikarHtml(aktivId){
 return '<nav class="of-flikar" role="tablist" aria-label="Områden">'+OF_FLIKAR.map(f=>{
  const vald=f.id===aktivId;
  return '<a role="tab" class="of-flik'+(vald?' aktiv':'')+'" href="'+f.hash+'"'+(vald?' aria-selected="true"':' aria-selected="false"')+'>'+esc(f.etikett)+'</a>';
 }).join('')+'</nav>';
}
function ofKort(nr,titel,status,rader){
 return '<article class="of-kort"><header><span class="of-nr">'+esc(String(nr).padStart(2,'0'))+'</span><h3>'+esc(titel)+'</h3>'
  +'<span class="of-status">'+esc(status||'okänt')+'</span></header>'
  +(rader||[]).slice(0,3).map(t=>'<p>'+esc(t||'okänt')+'</p>').join('')+'</article>';
}
function ofMatt(namn,varde){return '<div class="of-matt"><span>'+esc(namn)+'</span><strong>'+esc(ofTal(varde))+'</strong></div>';}
function ofLage(rader,matt){
 return '<section class="of-lage"><h2>Läget i dag</h2><ul>'+(rader||[]).slice(0,3).map(t=>'<li>'+esc(t||'okänt')+'</li>').join('')
  +'</ul><div class="of-matt-rad">'+(matt||[]).map(([n,v])=>ofMatt(n,v)).join('')+'</div></section>';
}
function ofBehover(omrade,kortHtml){
 return '<section class="of-behover" aria-label="Behöver dig i '+esc(omrade)+'"><h2>Behöver dig i '+esc(omrade)+'</h2>'
  +(kortHtml||'<p class="dampad">Här landar beslut i beslutskön som gäller '+esc(omrade)+'. Just nu finns inget sådant i det lästa underlaget.</p>')
  +'</section>';
}
function ofSenaste(omrade,rader){
 return '<section class="of-senaste"><h2>Senaste i '+esc(omrade)+'</h2>'
  +(rader&&rader.length?'<ul>'+rader.map(r=>'<li><time>'+esc(r.tid||'okänt')+'</time> '+esc(r.text||'okänt')+'</li>').join('')+'</ul>'
   :'<p class="dampad">Inga händelser i det lästa underlaget.</p>')+'</section>';
}
function ofSkal(aktivId,rubrik,mening,kropp,under){
 return '<div class="of-skal" data-of="'+esc(aktivId)+'">'+ofFlikarHtml(aktivId)
  +'<header class="of-huvud"><h1>'+esc(rubrik)+'</h1><p class="dampad">'+esc(mening)+'</p></header>'
  +kropp+(under?'<section class="of-under"><h2>Befintlig vy</h2>'+under+'</section>':'')+'</div>';
}
function ofFilterBeslut(ko,pred){
 const rader=(Array.isArray(ko)?ko:[]).filter(pred);
 if(!rader.length)return '';
 try{return '<div class="beslut-lista">'+sorteraKo(rader).map(beslutKort).join('')+'</div>';}
 catch{return '<p class="dampad" role="alert">Beslutskorten kunde inte ritas. Öppna <a href="#beslut">beslutskön</a>.</p>';}
}
function ofByggareKort(){
 const uppdrag=Array.isArray(OF_RESERV?.uppdrag)?OF_RESERV.uppdrag:[];
 const grupper={claude:[],codex:[],cursor:[],zeus:[]};
 for(const u of uppdrag){
  const b=String(u.byggare||'').toLowerCase();
  const key=b.includes('cursor')?'cursor':b.includes('codex')?'codex':b.includes('claude')?'claude':'zeus';
  if(!u.pr&&key!=='zeus'&&!/bygger|granskas|väntar|ci/i.test(String(u.lage||'')))continue;
  grupper[key].push(u);
 }
 const ordning=u=>{
  const l=String(u.lage||'').toLowerCase();
  if(/tobias|ägare|drift-ja|merge-ja/.test(l))return 0;
  if(/gransk/.test(l))return 1;
  if(/bygg|ci/.test(l))return 2;
  return 3;
 };
 const namn={claude:'Claude',codex:'Codex',cursor:'Cursor',zeus:'Zeus egna modeller'};
 return Object.entries(namn).map(([k,t])=>{
  const lista=grupper[k].slice().sort((a,b)=>ordning(a)-ordning(b)).slice(0,3);
  return '<article class="of-byggkort"><h3>'+esc(t)+' · '+esc(ofTal(grupper[k].length||null))+'</h3>'
   +(lista.length?'<ul>'+lista.map(u=>'<li>'+esc(u.vad||u.id)+(u.pr?' · <a href="https://github.com/Carneteg/Project-Zeus/pull/'+u.pr+'" target="_blank" rel="noopener noreferrer">#'+u.pr+'</a>':'')
    +'<br><span class="dampad">'+esc(u.lage||'okänt')+'</span></li>').join('')+'</ul>':'<p class="dampad">Inget pågående i underlaget.</p>')
   +'</article>';
 }).join('');
}
async function ofLasBas(){
 const ut={ko:null,handelser:null,celler:null,roadmap:null,fel:[]};
 try{ut.ko=await lasBeslutsko();}catch(e){ut.fel.push('beslutsko');}
 try{ut.handelser=await lasHandelser(12);}catch(e){ut.fel.push('handelser');}
 try{ut.celler=await lasCeller();}catch(e){ut.fel.push('celler');}
 try{ut.roadmap=await lasRoadmap();}catch(e){ut.fel.push('roadmap');}
 return ut;
}
function ofOmradeMeta(id){
 return {
  ideer:{rubrik:'Idéer',mening:'Idétratten från underlag till godkänd version.',kalla:r=>/ide|idé|board|domare|expert/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Idékort','aktiv','Idéer i tratten','Status per kort','Nästa steg'],['Experter','okänt','Expertutlåtanden','Väntar svar','Senaste'],['Domaren','okänt','Samlat utlåtande','Beslut','Nästa'],['The board','okänt','Ägarunderlag','Överfört till Zeus','Status'],['Godkännande','okänt','Väntar Tobias','Godkända','Avslagna']],
   matt:[['i analys',null],['väntar ja',null],['godkända',null],['avslagna',null]]},
  portfolj:{rubrik:'Projekt',mening:'Aktiva projekt, mandat, publicering och besök.',kalla:r=>r.niva==='projekt'||/projekt|mandat|baslinje|publicering/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Baslinje','okänt','Repo och skydd','Status','Nästa'],['Byggplan','okänt','Delar och kostnad','Status','Nästa'],['Mandat','okänt','Vad Zeus får','Tak','Nästa'],['Publicering och besök','okänt','Live','Besök 7 dagar','Intäkt']],
   matt:[['aktiva',null],['publicerade',null],['besök 7 dagar',null],['nivåmätare',null]]},
  'bygge-moln':{rubrik:'Bygge och moln',mening:'Byggordrar, molnkörningar, rökprov och tak.',kalla:r=>/bygg|moln|rök|order|körning/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Byggordrar','okänt','Köade','Klara','Fel'],['Molnkörningar','okänt','I dag','Pågår','Klara'],['Rökprov','okänt','Senaste','Utfall','Nästa'],['Tak','okänt','Budget','Förbrukat','Kvar']],
   matt:[['körningar i dag',null],['pågår',null],['ordrar klara',null],['rökprov',null]]},
  'zeus/vaxeln':{rubrik:'Växeln',mening:'Modellval, kontrollprov, reservation och leverantörer.',kalla:r=>/vaxel|växel|modell|leverantör|provider/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Modellval','okänt','Familj','Orsak','Kostnad'],['Kontrollprov','okänt','Senaste','Utfall','Nästa'],['Reservation','okänt','Öppen','Förbrukad','Tak'],['Leverantörer','okänt','Aktiva','Nycklar','Status']],
   matt:[['anrop',null],['familjer som gjort arbete',null],['hopp per orsak',null],['kostnad (24 h)',null]]},
  zeus:{rubrik:'Drift',mening:'Driftgrind, självtester, kvitton och nattpass.',kalla:r=>/drift|migration|kvitto|nattpass|självtest/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Driftgrind','okänt','Väntar ja','Klass','Nästa'],['Självtester','okänt','Senaste','Utfall','Nästa'],['Kvitton','okänt','Öppna','Verifierade','Nästa'],['Nattpass','okänt','Senaste','Utfall','Nästa']],
   matt:[['i drift senaste dygnet',null],['väntar ja',null],['öppna kvitton',null],['nattpass',null]]},
  'granskning-pr':{rubrik:'Granskning och PR',mening:'Byggare, granskning, CI och merge.',kalla:r=>/pr|gransk|merge|ci/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Byggare','okänt','Pågående','Klara','Fel'],['Granskning','okänt','Väntar','GODKÄNN','ÄNDRA'],['CI','okänt','Grön','Röd','Pågår'],['Merge','okänt','Redo','Mergade 24 h','Blockerade']],
   matt:[['öppna PR',null],['godkända',null],['mergade 24 h',null],['CI röd',null]]},
  vakter:{rubrik:'Vakter',mening:'Hälsa, stoppvakt, merge- och DDL-vakt och nattpass.',kalla:r=>/vakt|hälsa|stopp|ddl|puls/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[['Hälsa','okänt','Öppna','Stängda','Nästa'],['Stoppvakt','okänt','Läge','Senaste','Nästa'],['Merge- och DDL-vakt','okänt','Läge','Senaste','Nästa'],['Nattpass','okänt','Senaste','Utfall','Nästa']],
   matt:[['öppna ärenden',null],['stängda 7 dagar',null],['jobb utan puls',null],['kända fel',null]]},
  ekonomi:{rubrik:'Ekonomi',mening:'Zeus drift, projektbudget, intäkter och per leverantör.',kalla:r=>r.niva==='zeus'&&/budget|kostnad|peng|tak|intäkt/i.test(String(r.kalla||'')+String(r.rubrik||''))||/ekonomi|budget|kostnad|intäkt/i.test(String(r.rubrik||'')),
   kort:[['Zeus drift (tak 500 kr)','okänt','Förbrukat','Tak','Kvar'],['Projektbudget','okänt','Allokerat','Förbrukat','Kvar'],['Intäkter','okänt','Verifierad','Väntar','Netto'],['Per leverantör','okänt','Kostnad','Andel','Tak']],
   matt:[['kostnad',null],['projektbudget',null],['intäkt',null],['netto',null]]},
  'roadmap-byggare':{rubrik:'Roadmap och byggare',mening:'Vad varje AI-byggare bygger nu, och roadmapen Nu / Nästa / Senare.',kalla:r=>/roadmap|byggare|merge|drift-ja|c-lista/i.test(String(r.kalla||'')+String(r.rubrik||'')),
   kort:[],matt:[['pågående uppdrag',null],['väntar Tobias',null],['utan PR',null],['mergade nyligen',null]]}
 }[id];
}
async function vyOmrade(id){
 const meta=ofOmradeMeta(id);if(!meta){$('vy').innerHTML=felRuta(new Error('Okänt område'));return;}
 const bas=await ofLasBas();
 const pred=meta.kalla||(()=>false);
 const beslutHtml=ofFilterBeslut(bas.ko,pred);
 let matt=meta.matt.map(([n,v])=>[n,v]);
 if(id==='ekonomi'&&Array.isArray(bas.celler)){
  const tot=bas.celler.find(c=>c.niva==='totalt');
  matt=[['kostnad',tot?.forbrukat_manad_sek??null],['projektbudget',tot?.budget_sek??null],['intäkt',tot?.intakt_verifierad_sek??null],['netto',tot?.netto_sek??null]];
 }
 if(id==='portfolj'&&Array.isArray(bas.celler)){
  const proj=bas.celler.filter(c=>c.niva==='projekt');
  matt=[['aktiva',proj.length||null],['publicerade',null],['besök 7 dagar',null],['nivåmätare',null]];
 }
 if(id==='roadmap-byggare'){
  const uppdrag=Array.isArray(OF_RESERV?.uppdrag)?OF_RESERV.uppdrag:[];
  const vantar=uppdrag.filter(u=>/tobias|ägare|drift-ja|merge-ja/i.test(String(u.lage||''))).length;
  const utanPr=uppdrag.filter(u=>!u.pr).length;
  matt=[['pågående uppdrag',uppdrag.length||null],['väntar Tobias',vantar||null],['utan PR',utanPr||null],['mergade nyligen',null]];
 }
 const lageRader=bas.fel.length
  ?['Vissa källor kunde inte läsas ('+bas.fel.join(', ')+').','Siffror som saknas visas som okänt.','Inget räknas som noll vid läsfel.']
  :['Underlaget är läst för det här området.','Tal som saknar källa visas som okänt.','Beslut som gäller området står i den gula rutan.'];
 const senaste=(Array.isArray(bas.handelser)?bas.handelser:[]).slice(0,8).map(h=>({tid:tid(h.tid),text:(h.typ||h.rubrik||h.handelse||'händelse')+(h.projekt?' · '+h.projekt:'')}));
 let kropp=ofLage(lageRader,matt)+ofBehover(meta.rubrik,beslutHtml);
 if(id==='roadmap-byggare'){
  const rm=Array.isArray(bas.roadmap)?bas.roadmap:[];
  const kol=(namn,pred)=>'<div class="of-rm-kol"><h3>'+esc(namn)+'</h3>'
   +(rm.filter(pred).slice(0,12).map(r=>'<p><b>'+esc(r.rubrik||r.namn||r.id||'rad')+'</b><br><span class="dampad">'
    +esc([r.agare||r.ansvarig||'okänt',r.kedjesteg||r.steg||''].filter(Boolean).join(' · ')||'okänt')+'</span></p>').join('')
    ||'<p class="dampad">Inget i underlaget.</p>')+'</div>';
  kropp+='<section class="of-byggare"><h2>Byggare</h2><div class="of-bygggrid">'+ofByggareKort()+'</div></section>'
   +'<section class="of-roadmap"><h2>Roadmap</h2><div class="of-rm-rad">'
   +kol('Nu',r=>/nu|pågår|pagar|bygg/i.test(String(r.lage||r.status||r.fas||'')))
   +kol('Nästa',r=>/nästa|nasta|kö|plan/i.test(String(r.lage||r.status||r.fas||'')))
   +kol('Senare',r=>/senare|backlog|idé/i.test(String(r.lage||r.status||r.fas||''))||!(/nu|pågår|pagar|bygg|nästa|nasta|kö|plan/i.test(String(r.lage||r.status||r.fas||''))))
   +'</div></section>';
 }else{
  kropp+='<section class="of-funktioner"><h2>Funktioner</h2><div class="of-kortgrid">'
   +meta.kort.map((k,i)=>ofKort(i+1,k[0],k[1],k.slice(2))).join('')+'</div></section>';
 }
 kropp+=ofSenaste(meta.rubrik,senaste);
 $('vy').innerHTML=ofSkal(id,meta.rubrik,meta.mening,kropp,'');
}
function ofWrapCockpit(original){
 return async function(...args){
  await original(...args);
  const vy=$('vy');if(!vy)return;
  if(vy.querySelector?.('.of-flikar'))return;
  // Tester utan DOM-skapande: flikraden är presentation; cockpitbeteendet är oförändrat.
  if(typeof document==='undefined'||typeof document.createElement!=='function'){
   if(typeof vy.innerHTML==='string'&&!vy.innerHTML.includes('of-flikar'))vy.innerHTML=ofFlikarHtml('cockpit')+vy.innerHTML;
   return;
  }
  const bar=document.createElement('div');
  bar.innerHTML=ofFlikarHtml('cockpit');
  const nav=bar.firstChild;
  const skal=vy.querySelector?.('#ckSkal');
  if(skal?.parentNode)skal.parentNode.insertBefore(nav,skal);
  else if(vy.insertBefore)vy.insertBefore(nav,vy.firstChild);
  else vy.innerHTML=ofFlikarHtml('cockpit')+vy.innerHTML;
 };
}
function ofWrapOmrade(id,original){
 return async function(...args){
  await original(...args);
  const vy=$('vy');if(!vy)return;
  if(vy.querySelector?.('.of-skal'))return;
  const under=vy.innerHTML;
  const meta=ofOmradeMeta(id);if(!meta){vy.insertAdjacentHTML('afterbegin',ofFlikarHtml(id));return;}
  let bas={ko:null,handelser:null,celler:null,fel:[]};
  try{bas=await ofLasBas();}catch{bas.fel=['bas'];}
  const beslutHtml=ofFilterBeslut(bas.ko,meta.kalla||(()=>false));
  let matt=meta.matt.slice();
  if(id==='ekonomi'&&Array.isArray(bas.celler)){
   const tot=bas.celler.find(c=>c.niva==='totalt');
   matt=[['kostnad',tot?.forbrukat_manad_sek??null],['projektbudget',tot?.budget_sek??null],['intäkt',tot?.intakt_verifierad_sek??null],['netto',tot?.netto_sek??null]];
  }
  if(id==='portfolj'&&Array.isArray(bas.celler)){
   const proj=bas.celler.filter(c=>c.niva==='projekt');
   matt=[['aktiva',proj.length||null],['publicerade',null],['besök 7 dagar',null],['nivåmätare',null]];
  }
  const lageRader=bas.fel.length
   ?['Vissa källor kunde inte läsas.','Siffror som saknas visas som okänt.','Inget räknas som noll vid läsfel.']
   :['Underlaget är läst för det här området.','Tal som saknar källa visas som okänt.','Beslut som gäller området står i den gula rutan.'];
  const senaste=(Array.isArray(bas.handelser)?bas.handelser:[]).slice(0,8).map(h=>({tid:tid(h.tid),text:(h.typ||h.rubrik||h.handelse||'händelse')+(h.projekt?' · '+h.projekt:'')}));
  // innerHTML behålls medvetet: överlämningen kräver områdessida + befintlig vy under
  // ("Befintlig vy"); knappar använder document-delegation (samma mönster som övriga v3-vyer).
  const kropp=ofLage(lageRader,matt)+ofBehover(meta.rubrik,beslutHtml)
   +'<section class="of-funktioner"><h2>Funktioner</h2><div class="of-kortgrid">'
   +(meta.kort||[]).map((k,i)=>ofKort(i+1,k[0],k[1],k.slice(2))).join('')+'</div></section>'
   +ofSenaste(meta.rubrik,senaste);
  vy.innerHTML=ofSkal(id,meta.rubrik,meta.mening,kropp,under);
 };
}
// Zeus: flikrad ovanför befintlig cockpit. Övriga återanvända rutter: områdessida + befintlig vy under.
BYGGDA.cockpit=ofWrapCockpit(BYGGDA.cockpit);
BYGGDA.ideer=ofWrapOmrade('ideer',BYGGDA.ideer);
BYGGDA.portfolj=ofWrapOmrade('portfolj',BYGGDA.portfolj);
BYGGDA.ekonomi=ofWrapOmrade('ekonomi',BYGGDA.ekonomi);
BYGGDA['zeus/vaxeln']=ofWrapOmrade('zeus/vaxeln',BYGGDA['zeus/vaxeln']);
BYGGDA.zeus=ofWrapOmrade('zeus',BYGGDA.zeus);
