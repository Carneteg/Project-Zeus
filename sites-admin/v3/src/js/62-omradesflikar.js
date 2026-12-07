// ---------- v3: Områdesflikar ----------
// Kommandobryggan: en flik per område (Tobias 2026-11-24).
// Zeus-fliken (cockpit/60-cockpit.js) behålls byte-identisk i beteende; flikraden
// läggs ovanför. Saknad siffra = "okänt", aldrig 0. Ingen ny databaskod.
// Egen sektionsrubrik krävs: 62-kodhandelser.js kommer före i byggordningen och
// test-v3-kodhandelser.cjs tar avsnittet till nästa // ----------.
const OF_RESERV=@reservationer();
// Fas 2+3 (Tobias 2026-12-07): flikraden hör till Teknik. Vakter, Bygge och moln och Granskning och PR är ihopslagna
// under Teknik (66-idag.js vyTeknik); deras egna adresser finns kvar och markerar Teknik. Idéer, Projekt och Ekonomi
// står i huvudmenyn och har ingen flikrad.
const OF_FLIKAR=[
 {id:'teknik',etikett:'Teknik',hash:'#teknik'},
 {id:'cockpit',etikett:'Zeus',hash:'#cockpit'},
 {id:'zeus',etikett:'Drift',hash:'#zeus'},
 {id:'zeus/vaxeln',etikett:'Växeln',hash:'#zeus/vaxeln'},
 {id:'roadmap-byggare',etikett:'Roadmap och byggare',hash:'#roadmap-byggare'}
];
const OF_TEKNIK_DELAR=['vakter','bygge-moln','granskning-pr'];
const OF_UTAN_FLIKAR=new Set(['ideer','portfolj','ekonomi']);
const OF_AKTIV=new Set(OF_FLIKAR.map(f=>f.id));
function ofTal(v){return v===null||v===undefined||Number.isNaN(v)?'okänt':String(v);}
function ofFlikarHtml(aktivId){
 if(OF_UTAN_FLIKAR.has(aktivId))return '';
 return '<nav class="of-flikar" aria-label="Teknik">'+OF_FLIKAR.map(f=>{
  const vald=f.id===aktivId||f.id==='teknik'&&OF_TEKNIK_DELAR.includes(aktivId);
  return '<a class="of-flik" href="'+f.hash+'"'+(vald?' aria-current="page"':'')+'>'+esc(f.etikett)+'</a>';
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
// "Behöver dig i X" är borttagen (fas 2+3): besluten står på Idag och i Beslutskön, med samma antal ur källan.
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
 if(typeof pred!=='function')return '';
 const rader=(Array.isArray(ko)?ko:[]).filter(pred);
 if(!rader.length)return '';
 try{return '<div class="beslut-lista">'+sorteraKo(rader).map(beslutKort).join('')+'</div>';}
 catch{return '<p class="dampad" role="alert">Beslutskorten kunde inte ritas. Öppna <a href="#beslut">beslutskön</a>.</p>';}
}
// M1: klar/mergad uppdrag räknas inte som pågående.
function ofArAvklarat(lage){
 const l=String(lage||'');
 return /^\s*Klar:/i.test(l)||/^\s*Mergad\b/i.test(l)||/\bavslutad\b/i.test(l)||/\bstängd\b/i.test(l);
}
function ofArPagaende(u){return !!u&&!ofArAvklarat(u.lage);}
// M1: "väntar Tobias" = faktiska väntesignaler, inte varje rad som nämner Tobias.
function ofVantarTobiasLage(lage){
 const l=String(lage||'');
 if(ofArAvklarat(l))return false;
 return /väntar(?:\s+på)?\s+(?:tobias|ägare|ditt?\s+ja|ja\s+från\s+tobias)/i.test(l)
  ||/\b(?:tobias|ägare)\s+mergar\b/i.test(l)
  ||/\bväntar\b[^.]{0,80}\b(?:drift-ja|merge-ja|c-lista)\b/i.test(l)
  ||/\b(?:drift-ja|merge-ja)\b[^.]{0,40}\bväntar\b/i.test(l)
  ||/\bc-lista\b[^.]{0,60}\btobias\b[^.]{0,40}\bmerga/i.test(l);
}
function ofByggareNyckel(byggare){
 const b=String(byggare||'').toLowerCase();
 if(b.includes('cursor'))return 'cursor';
 if(b.includes('codex'))return 'codex';
 if(b.includes('claude'))return 'claude';
 return null; // M1: Zeus egna modeller läses inte ur RESERVATIONER
}
function ofByggareKort(){
 const uppdrag=(Array.isArray(OF_RESERV?.uppdrag)?OF_RESERV.uppdrag:[]).filter(ofArPagaende);
 const namn={claude:'Claude',codex:'Codex',cursor:'Cursor'};
 const aktiva=OF_RESERV?.aktiva_byggare??['claude','codex'];
 const grupper=Object.fromEntries(aktiva.filter(k=>Object.hasOwn(namn,k)).map(k=>[k,[]]));
 for(const u of uppdrag){
  const key=ofByggareNyckel(u.byggare);
  if(!key||!Object.hasOwn(grupper,key))continue;
  if(!u.pr&&!/bygger|granskas|väntar|ci/i.test(String(u.lage||'')))continue;
  grupper[key].push(u);
 }
 const ordning=u=>{
  const l=String(u.lage||'').toLowerCase();
  if(ofVantarTobiasLage(l))return 0;
  if(/gransk/.test(l))return 1;
  if(/bygg|ci/.test(l))return 2;
  return 3;
 };
 const kort=Object.keys(grupper).map(k=>{
  const t=namn[k];
  const lista=grupper[k].slice().sort((a,b)=>ordning(a)-ordning(b)).slice(0,3);
  return '<article class="of-byggkort"><h3>'+esc(t)+' · '+esc(ofTal(grupper[k].length||null))+'</h3>'
   +(lista.length?'<ul>'+lista.map(u=>{
     const prNr=Number(u.pr);const prOk=Number.isInteger(prNr)&&prNr>0;
     return '<li>'+esc(u.vad||u.id)+(prOk?' · <a href="https://github.com/Carneteg/Project-Zeus/pull/'+prNr+'" target="_blank" rel="noopener noreferrer">#'+prNr+'</a>':'')
      +'<br><span class="dampad">'+esc(u.lage||'okänt')+'</span></li>';
    }).join('')+'</ul>':'<p class="dampad">Inget pågående i underlaget.</p>')
   +'</article>';
 }).join('');
 // RESERVATIONER är inte källa för Zeus egna modeller — visa det uttryckligen.
 return kort+'<article class="of-byggkort"><h3>Zeus egna modeller · okänt</h3>'
  +'<p class="dampad">Läses inte från RESERVATIONER. Öppna Växeln / modellfördelning för modellstatus.</p></article>';
}
const OF_KALLA420=new Set(['ekonomi','vakter','bygge-moln','granskning-pr']);
async function ofLasBas(id){
 const ut={ko:null,handelser:null,celler:null,agarlage:null,fel:[]};
 try{ut.ko=await lasBeslutsko();}catch(e){ut.fel.push('beslutsko');}
 try{ut.handelser=await lasHandelser(12);}catch(e){ut.fel.push('handelser');}
 try{ut.celler=await lasCeller();}catch(e){ut.fel.push('celler');}
 // 420: källan för taken, Vakter, Bygge och moln och Granskning och PR (zeus_agarlage).
 if(OF_KALLA420.has(id)){try{ut.agarlage=await lasAgarlage();if(!ut.agarlage)ut.fel.push('zeus_agarlage');}catch(e){ut.fel.push('zeus_agarlage');}}
 return ut;
}
// M-B: bara exakta fält från zeus_beslutsko (kalla/niva). Ingen löst regex på rubrik
// (t.ex. /pr|ci/ matchade "projekt"/"specifik"; /ide/ matchade "provider").
function ofOmradeMeta(id){
 return {
  ideer:{rubrik:'Idéer',mening:'Idétratten från underlag till godkänd version.',kalla:r=>r.kalla==='ide'||r.kalla==='styrelse'||r.kalla==='godkannande',
   kort:[['Idékort','saknar källa','Idéer i tratten','Status per kort','Nästa steg'],['Experter','saknar källa','Expertutlåtanden','Väntar svar','Senaste'],['Domaren','saknar källa','Samlat utlåtande','Beslut','Nästa'],['The board','saknar källa','Ägarunderlag','Överfört till Zeus','Status'],['Godkännande','saknar källa','Väntar Tobias','Godkända','Avslagna']],
   matt:[['i analys',null],['väntar ja',null],['godkända',null],['avslagna',null]]},
  portfolj:{rubrik:'Projekt',mening:'Aktiva projekt, mandat, publicering och besök.',kalla:r=>r.niva==='projekt',
   kort:[['Baslinje','saknar källa','Repo och skydd','Status','Nästa'],['Byggplan','saknar källa','Delar och kostnad','Status','Nästa'],['Mandat','saknar källa','Vad Zeus får','Tak','Nästa'],['Publicering och besök','saknar källa','Live','Besök 7 dagar','Intäkt']],
   matt:[['aktiva',null],['publicerade',null],['besök 7 dagar',null],['nivåmätare',null]]},
  'bygge-moln':{rubrik:'Bygge och moln',mening:'Byggordrar, molnkörningar, rökprov och tak.',kalla:null,kalla420:'bygge',
   kort:[['Byggordrar','saknar källa','Köade','Klara','Fel'],['Molnkörningar','saknar källa','I dag','Pågår','Klara'],['Rökprov','saknar källa','Senaste','Utfall','Nästa'],['Tak','saknar källa','Budget','Förbrukat','Kvar']],
   matt:[['körningar i dag',null],['pågår',null],['ordrar klara',null],['rökprov',null]]},
  'zeus/vaxeln':{rubrik:'Växeln',mening:'Modellval, kontrollprov, reservation och leverantörer.',kalla:null,
   kort:[['Modellval','saknar källa','Familj','Orsak','Kostnad'],['Kontrollprov','saknar källa','Senaste','Utfall','Nästa'],['Reservation','saknar källa','Öppen','Förbrukad','Tak'],['Leverantörer','saknar källa','Aktiva','Nycklar','Status']],
   matt:[['anrop',null],['familjer som gjort arbete',null],['hopp per orsak',null],['kostnad (24 h)',null]]},
  zeus:{rubrik:'Drift',mening:'Driftgrind, självtester, kvitton och nattpass.',kalla:r=>r.kalla==='agarbeslut'&&r.niva==='zeus',
   kort:[['Driftgrind','saknar källa','Väntar ja','Klass','Nästa'],['Självtester','saknar källa','Senaste','Utfall','Nästa'],['Kvitton','saknar källa','Öppna','Verifierade','Nästa'],['Nattpass','saknar källa','Senaste','Utfall','Nästa']],
   matt:[['i drift senaste dygnet',null],['väntar ja',null],['öppna kvitton',null],['nattpass',null]]},
  'granskning-pr':{rubrik:'Granskning och PR',mening:'Byggare, granskning, CI och merge.',kalla:null,kalla420:'granskning',
   kort:[['Byggare','saknar källa','Pågående','Klara','Fel'],['Granskning','saknar källa','Väntar','GODKÄNN','ÄNDRA'],['CI','saknar källa','Grön','Röd','Pågår'],['Merge','saknar källa','Redo','Mergade 24 h','Blockerade']],
   matt:[['öppna PR',null],['godkända',null],['mergade 24 h',null],['CI röd',null]]},
  vakter:{rubrik:'Vakter',mening:'Hälsa, stoppvakt, merge- och DDL-vakt och nattpass.',kalla:null,kalla420:'vakter',
   kort:[['Hälsa','saknar källa','Öppna','Stängda','Nästa'],['Stoppvakt','saknar källa','Läge','Senaste','Nästa'],['Merge- och DDL-vakt','saknar källa','Läge','Senaste','Nästa'],['Nattpass','saknar källa','Senaste','Utfall','Nästa']],
   matt:[['öppna ärenden',null],['stängda 7 dagar',null],['jobb utan puls',null],['kända fel',null]]},
  ekonomi:{rubrik:'Ekonomi',mening:'Totaltaket för hela Zeus, Zeus egen drift, projektbudget, intäkter och per leverantör.',kalla:r=>r.kalla==='budget',
   kort:[['Totaltak för hela Zeus','okänt','Förbrukat','Tak','Kvar'],['Zeus egen drift','okänt','Förbrukat','Budget','Kvar'],['Projektbudget','okänt','Allokerat','Förbrukat','Kvar'],['Intäkter','okänt','Verifierad','Väntar','Netto'],['Per leverantör','saknar källa','Kostnad','Andel','Tak']],
   matt:[['kostnad',null],['projektbudget',null],['intäkt',null],['netto',null]]},
  'roadmap-byggare':{rubrik:'Roadmap och byggare',mening:'Följ öppna ändringar, de senaste kodhändelserna och arbetet i projekten.'}
 }[id];
}
// M3: fyll mått/kort från redan laddade källor; saknad källa → null/"saknar källa".
// M-B: räkna kön bara med exakt kalla-predikat; annars lämna okänt (inte "tom kön"/0).
// 420: Vakter, Bygge och moln och Granskning och PR ur källan (zeus_agarlage). Ett tal som källan inte har är null
// (okänt), aldrig 0.
function ofOmrade420(id,bas){return bas?.agarlage?.omraden?.[ofOmradeMeta(id)?.kalla420]||null;}
function ofMattFor(id,meta,bas){
 let matt=meta.matt.map(([n,v])=>[n,v]);
 const o=meta.kalla420?ofOmrade420(id,bas):null;
 if(o&&id==='vakter')matt=[['öppna ärenden',o.oppna_arenden??null],['stängda 7 dagar',o.stangda_7d??null],['jobb utan puls',o.jobb_utan_puls??null],['kända fel',o.kanda_fel??null]];
 if(o&&id==='bygge-moln')matt=[['körningar i dag',o.korningar_idag??null],['pågår',o.pagar??null],['ordrar klara',o.ordrar?.godkand??null],['rökprov',o.rokprov?(o.rokprov.nadde_malet?'nådde målet':'nådde inte målet'):null]];
 if(o&&id==='granskning-pr')matt=[['öppna PR',o.oppna_pr??null],['godkända',null],['mergade 24 h',o.mergade_24h??null],['CI röd',o.ci_rod??null]];
 const pred=typeof meta.kalla==='function'?meta.kalla:null;
 const iKon=pred&&Array.isArray(bas.ko)?bas.ko.filter(pred).length:null;
 if(id==='ekonomi'&&Array.isArray(bas.celler)){
  const tot=bas.celler.find(c=>c.niva==='totalt'),t=alTak(bas.agarlage??null);
  matt=[['kostnad',t.totaltak.forbrukat],['totaltak',t.totaltak.tak],['Zeus egen drift',t.zeus.tak],['intäkt',tot?.intakt_verifierad_sek??null],['netto',tot?.netto_sek??null]];
 }
 if(id==='portfolj'&&Array.isArray(bas.celler)){
  const proj=bas.celler.filter(c=>c.niva==='projekt');
  matt=[['aktiva',proj.length?proj.length:null],['publicerade',null],['besök 7 dagar',null],['nivåmätare',null]];
 }
 if(pred&&iKon!==null&&(id==='ideer'||id==='zeus')){
  if(matt[1]&&matt[1][0]==='väntar ja')matt[1]=['väntar ja',iKon];
 }
 return matt;
}
function ofKortFor(id,meta,bas){
 const o=meta.kalla420?ofOmrade420(id,bas):null;
 if(o)return ofKort420(id,o,meta);
 if(id==='ekonomi'&&Array.isArray(bas.celler)){
  const tot=bas.celler.find(c=>c.niva==='totalt')||{};
  // 420: varje tak heter det det är och kommer ur källan (zeus_agarlage), aldrig ur cellraden. Totaltaket är
  // budget.manadstak_totalt_sek (hela Zeus, alla arbetsytor); Zeus egen drift är zeus_workspaces.monthly_budget_sek.
  // Inget belopp är hårdkodat. Saknas källan är tak, förbrukat och kvar okända.
  const t=alTak(bas.agarlage??null),T=t.totaltak,z=t.zeus;
  const proj=bas.celler.filter(c=>c.niva==='projekt');
  const projSum=proj.length?proj.reduce((s,c)=>s+(Number(c.budget_sek)||0),0):null;
  const projForb=proj.length?proj.reduce((s,c)=>s+(Number(c.forbrukat_manad_sek)||0),0):null;
  return [
   ['Totaltak för hela Zeus',T.tak!=null?'läst':'okänt',
    T.forbrukat!=null?'Förbrukat '+ofTal(T.forbrukat)+' kr (faktisk)':'Förbrukat okänt',
    T.tak!=null?'Tak '+ofTal(T.tak)+' kr (budget.manadstak_totalt_sek)':'Tak okänt',
    T.kvar!=null?'Kvar '+ofTal(T.kvar)+' kr':'Kvar okänt'],
   ['Zeus egen drift',z.tak!=null?'läst':'okänt',
    z.forbrukat!=null?'Förbrukat '+ofTal(z.forbrukat)+' kr (faktisk)':'Förbrukat okänt',
    z.tak!=null?'Budget '+ofTal(z.tak)+' kr (zeus_workspaces.monthly_budget_sek)':'Budget okänt',
    z.kvar!=null?'Kvar '+ofTal(z.kvar)+' kr':'Kvar okänt'],
   ['Projektbudget',proj.length?'läst':'okänt',
    projSum!=null?'Allokerat '+ofTal(projSum)+' kr':'Allokerat',
    projForb!=null?'Förbrukat '+ofTal(projForb)+' kr':'Förbrukat',
    ofTal(proj.length)+' projektceller'],
   ['Intäkter',tot.intakt_verifierad_sek!=null?'läst':'okänt',
    tot.intakt_verifierad_sek!=null?'Verifierad '+ofTal(tot.intakt_verifierad_sek)+' kr':'Verifierad',
    'Väntar (saknar källa)',
    tot.netto_sek!=null?'Netto '+ofTal(tot.netto_sek)+' kr':'Netto'],
   ['Per leverantör','saknar källa','Kostnad','Andel','Tak']
  ];
 }
 const pred=typeof meta.kalla==='function'?meta.kalla:null;
 const iKon=pred&&Array.isArray(bas.ko)?bas.ko.filter(pred).length:null;
 return (meta.kort||[]).map((k,i)=>{
  // Exakt kön-filter: visa tal. Utan predikat: lämna saknar källa (inte "tom kön").
  if(i===0&&pred&&iKon!==null){
   return [k[0],iKon?'i kön':'tom kön',iKon?iKon+' beslut väntar':'Inget i kön för området',k[3]||'Status',k[4]||'Nästa'];
  }
  return k;
 });
}
function ofKort420(id,o,meta){
 const t=v=>ofTal(v??null);
 if(id==='vakter')return [
  ['Hälsa','läst','Öppna ärenden '+t(o.oppna_arenden),'Stängda 7 dagar '+t(o.stangda_7d),'Röda regler '+t(o.roda_regler)],
  ['Stoppvakt','läst','Frågor som väntar '+t(o.stoppvaktens_fragor),'Senaste okänt','Nästa okänt'],
  ['Merge- och DDL-vakt','läst','Öppna ärenden '+t(o.vakternas_arenden),'Senaste okänt','Nästa okänt'],
  ['Nattpass',o.natt?'läst':'okänt','Läge '+(o.natt?.lage||'okänt'),'Senaste '+(o.natt?.sedan?tid(o.natt.sedan):'okänt'),'Fynd '+t(o.natt?.fynd)]];
 if(id==='bygge-moln')return [
  ['Byggordrar','läst','Köade '+t(o.ordrar?.planerad),'Klara '+t(o.ordrar?.godkand),'Fel '+t(o.ordrar?.fel)],
  ['Molnkörningar','läst','I dag '+t(o.korningar_idag),'Pågår '+t(o.pagar),'Klara i dag '+t(o.klara_idag)],
  ['Rökprov',o.rokprov?'läst':'okänt','Senaste '+(o.rokprov?.natt||'okänt'),'Utfall '+(o.rokprov?(o.rokprov.nadde_malet?'nådde målet':'nådde inte målet'):'okänt'),'Avslut '+(o.rokprov?.avslut||'okänt')],
  (meta.kort||[])[3]||['Tak','saknar källa','Budget','Förbrukat','Kvar']];
 if(id==='granskning-pr')return [
  ['Byggare','saknar källa','Pågående','Klara','Fel'],
  ['Granskning',o.tekniska_vecka?'läst':'okänt','Tekniska ärenden öppna '+t(o.tekniska_oppna),'Över 24 h '+t(o.tekniska_over_24h),'Vecka '+(o.tekniska_vecka||'okänt')],
  ['CI','läst','Röd '+t(o.ci_rod),'Öppna PR '+t(o.oppna_pr),'Grön okänt'],
  ['Merge','läst','Mergade 24 h '+t(o.mergade_24h),'Redo okänt','Blockerade okänt']];
 return meta.kort||[];
}
function ofKropp(id,meta,bas,beslutHtml,{senaste=true}={}){
 const matt=ofMattFor(id,meta,bas);
 const lageRader=bas.fel.length
  ?['Vissa källor kunde inte läsas ('+bas.fel.join(', ')+').','Siffror som saknas visas som okänt.','Inget räknas som noll vid läsfel.']
  :['Underlaget är läst för det här området.','Tal som saknar källa visas som okänt eller "saknar källa".','Beslut står på Idag och i Beslutskön.'];
 const senasteRader=(Array.isArray(bas.handelser)?bas.handelser:[]).slice(0,8).map(h=>({tid:tid(h.tid),text:(h.typ||h.rubrik||h.handelse||'händelse')+(h.projekt?' · '+h.projekt:'')}));
 const kort=ofKortFor(id,meta,bas);
 return ofLage(lageRader,matt)
  +'<section class="of-funktioner"><h2>Funktioner</h2><div class="of-kortgrid">'
  +kort.map((k,i)=>ofKort(i+1,k[0],k[1],k.slice(2))).join('')+'</div></section>'+(senaste?ofSenaste(meta.rubrik,senasteRader):'');
}
function ofArbetsplan(data){
 const rader=data.roadmap;
 const projekt=new Map((data.projekt||[]).map(r=>[r.project_id,r.projekt]));
 const kolumn=(nyckel,namn)=>{
  const poster=rader.filter(r=>r.kolumn===nyckel);
  return '<div class="roadmap-kolumn"><h3>'+esc(namn)+' · '+poster.length+'</h3><ul>'
   +(poster.map(r=>'<li><b>'+esc(r.rubrik)+'</b><span class="dampad">'
    +esc(r.niva==='zeus'?'Zeus':projekt.get(r.project_id)||'Projekt med okänt namn')+'</span></li>').join('')
    ||'<li class="dampad">Inga poster.</li>')+'</ul></div>';
 };
 const plan=rader===null?'<p role="alert">Planen kunde inte läsas.</p>'
  :(rader.length===500?'<p>Visar de första 500 planposterna.</p>':'')
   +'<div class="roadmap">'+KOLUMNER.map(([k,n])=>kolumn(k,n)).join('')+'</div>';
 return '<details class="kort" id="byggarbete-plan"><summary>Roadmap</summary>'+plan+'</details>'
  +'<details class="kort" id="byggarbete-reservationer"><summary>Uppdrag vid senaste publicering</summary>'
  +(Array.isArray(OF_RESERV?.uppdrag)?'<div class="of-bygggrid">'+ofByggareKort()+'</div>':'<p>Reservationsbild saknas.</p>')+'</details>';
}
async function vyOmrade(id){
 const meta=ofOmradeMeta(id);if(!meta){$('vy').innerHTML=felRuta(new Error('Okänt område'));return;}
 const generation=vyNummer;
 let innehall;
 if(id==='roadmap-byggare'){
  const data=await byggarbeteLas();
  innehall=byggarbeteHtml(data)+ofArbetsplan(data);
 }else{
  const bas=await ofLasBas(id);
  innehall=ofKropp(id,meta,bas,ofFilterBeslut(bas.ko,meta.kalla));
 }
 if(generation!==vyNummer||aktuellRutt?.id!==id)return;
 $('vy').innerHTML=ofSkal(id,meta.rubrik,meta.mening,innehall,'');
}
function ofWrapCockpit(original){
 return async function(...args){
  await original(...args);
  ofAterlaggCockpit();
 };
}
function ofAterlaggCockpit(){
 const vy=$('vy');if(!vy)return;
 if(vy.querySelector?.('.of-flikar'))return;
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
}
// M2: återlägg områdesflikar + skal efter omritningar som sätter $('vy').innerHTML rakt av.
// Generationsräknare: ideRita/flik byter vy under await ofLasBas — en äldre omgång får inte
// skriva tillbaka föregående fliks HTML (regression: avslagen saknade radera/#arkiv i test-v3-ideer).
const ofAterlaggGen=Object.create(null);
async function ofAterlaggOmrade(id){
 const vy=$('vy');if(!vy)return;
 if(vy.querySelector?.('.of-skal'))return;
 const meta=ofOmradeMeta(id);if(!meta){vy.insertAdjacentHTML?.('afterbegin',ofFlikarHtml(id));return;}
 const gen=(ofAterlaggGen[id]=(ofAterlaggGen[id]|0)+1);
 let bas={ko:null,handelser:null,celler:null,fel:[]};
 try{bas=await ofLasBas(id);}catch{bas.fel=['bas'];}
 // L-A: gen är per id — skydda också mot byte till en annan rutt under await.
 if(gen!==ofAterlaggGen[id])return;
 if(typeof aktuellRutt!=='undefined'&&aktuellRutt?.id!==id)return;
 const vyNu=$('vy');if(!vyNu||vyNu.querySelector?.('.of-skal'))return;
 const beslutHtml=ofFilterBeslut(bas.ko,meta.kalla);
 const kropp=ofKropp(id,meta,bas,beslutHtml);
 if(gen!==ofAterlaggGen[id])return;
 if(typeof aktuellRutt!=='undefined'&&aktuellRutt?.id!==id)return;
 if($('vy')!==vyNu||vyNu.querySelector?.('.of-skal'))return;
 // Underlaget kan komma medan ägaren fyller i formuläret. Lägg navigation och
 // översikt runt de levande kontrollerna så att fokus, filval och fritext bevaras.
 if(id==='ideer'){
  // Fas 2+3: Idéer har ingen flikrad; översikten läggs efter formuläret, i skalet som hindrar en andra omgång.
  vyNu.insertAdjacentHTML('beforeend','<div class="of-skal" data-of="ideer">'+ofFlikarHtml(id)+kropp+'</div>');
  return;
 }
 // innerHTML behålls medvetet: överlämningen kräver områdessida + befintlig vy under
 // ("Befintlig vy"); knappar använder document-delegation (samma mönster som övriga v3-vyer).
 vyNu.innerHTML=ofSkal(id,meta.rubrik,meta.mening,kropp,vyNu.innerHTML);
}
function ofWrapOmrade(id,original){
 return async function(...args){
  await original(...args);
  await ofAterlaggOmrade(id);
 };
}
// Zeus: flikrad ovanför befintlig cockpit. Övriga återanvända rutter: områdessida + befintlig vy under.
BYGGDA.cockpit=ofWrapCockpit(BYGGDA.cockpit);
BYGGDA.ideer=ofWrapOmrade('ideer',BYGGDA.ideer);
BYGGDA.portfolj=ofWrapOmrade('portfolj',BYGGDA.portfolj);
BYGGDA.ekonomi=ofWrapOmrade('ekonomi',BYGGDA.ekonomi);
BYGGDA['zeus/vaxeln']=ofWrapOmrade('zeus/vaxeln',BYGGDA['zeus/vaxeln']);
BYGGDA.zeus=ofWrapOmrade('zeus',BYGGDA.zeus);
