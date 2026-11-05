// ---------- v3: Projekt → Portfölj och Byggkarta ----------
// Portföljen visar ett projekt per rad: fas, hälsa, budget bygge, verifierad intäkt och nästa steg,
// med det som väntar på ägaren överst. Byggkartan visar aktiva och pausade projekts uppdrag i fyra
// lägen. Samma källor och regler som nuvarande sidas 24d-portfoljtabell.js, 07-portfolj.js och
// 28-byggkarta.js: board_projects, zeus_projekt_forlopp (133), agent_tasks via board_project_id eller
// projekt_id och board_revenue. Varje källa läses för sig; en källa som inte kan läsas eller har
// oväntad form visas som okänd, aldrig som tom eller 0. Vyerna läser bara och visar aldrig Zeus
// egna inställningar eller hälsa.
const PF_V3={forlopp:@contract("views/zeus_projekt_forlopp.row.schema.json"),prognos:@contract("views/zeus_prognos_utfall.row.schema.json")};
const PF_FASER=['Idé','Validering','Bygge','Lansering','Intäkt','Skala'];
const pfStatus=p=>p.status==='aktiv'&&String(p.phase).toLowerCase()==='pausat'?'pausad':p.status;
const PF_FILTER={aktiv:'Aktiva',pausad:'Pausade',dödad:'Avvecklade'};
const PF_UPPDRAG_MAX=1000,PF_INTAKT_MAX=1000,BK_UPPDRAG_MAX=200;
const PF_UUID=new RegExp('^'+UUID+'$','i');
// board_projects och agent_tasks har inget radkontrakt; formen prövas här innan något visas.
const pfArProjekt=p=>!!p&&typeof p.id==='string'&&PF_UUID.test(p.id)&&typeof p.name==='string'&&Object.hasOwn(PF_FILTER,p.status)
 &&(p.phase==null||typeof p.phase==='string')&&(p.next_action==null||typeof p.next_action==='string')&&(p.thesis==null||typeof p.thesis==='string');
const pfArUppdrag=t=>!!t&&typeof t.id==='string'&&typeof t.status==='string'&&(t.goal==null||typeof t.goal==='string');
const pfArIntakt=r=>!!r&&typeof r.project_id==='string'&&r.kind==='verifierad'&&Number.isFinite(Number(r.amount_sek));
const pfHref=id=>PF_UUID.test(String(id))?'#projekt/'+String(id).toLowerCase():'#portfolj';

// ---- regler (samma som 24c, 24d, 19 och 07) ----
function pfFasIndex(fas){return PF_FASER.indexOf(String(fas||''));}
// Ett uppdrag hör till projektet via board_project_id (portföljen) eller projekt_id (projektkedjan, 081).
function pfUppdragProjekt(t){return t?.board_project_id||t?.projekt_id||null;}
// Det ägaren behöver göra: förloppets kraver_atgard, annars waiting_on_owner.
function pfVantar(p,r){
 const ut=[];
 if(r&&r.kraver_atgard)ut.push(String(r.kraver_atgard));
 if(p&&p.waiting_on_owner===true&&!ut.length)ut.push('Projektet väntar på ditt beslut.');
 return ut;
}
// uppdrag: {rader, partiell} eller undefined. Okända uppdrag ger lage "okand", aldrig "inget".
function pfArbetarNu(pid,uppdrag){
 if(!uppdrag)return {lage:'okand'};
 const mina=(uppdrag.rader||[]).filter(t=>pfUppdragProjekt(t)===pid);
 const kor=mina.filter(t=>['running','claimed'].includes(t.status)).sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)));
 if(kor.length)return {lage:'kor',uppdrag:kor[0]};
 const ko=mina.filter(t=>['pending','queued'].includes(t.status)).sort((a,b)=>String(a.created_at).localeCompare(String(b.created_at)));
 if(ko.length)return {lage:'ko',uppdrag:ko[0]};
 if(uppdrag.partiell)return {lage:'okand'};
 return {lage:'inget'};
}
// Ett misslyckat bygge utan pågående eller klara byggen (19 projektByggLage).
function pfByggetMisslyckades(r){return !!r&&r.bygg_status!=='klar'&&!(Number(r.pagaende)>0)&&!(Number(r.bygg_klara)>0)&&Number(r.bygg_misslyckade)>0;}
const pfDagar=(a,b)=>Math.floor((b-a)/86400000);
// Klockan mäts av systemet; om målet nås är styrelsens bedömning (07 trafficLight).
function pfTrafikljus(p,nu=new Date()){
 if(p.status!=='aktiv')return {cls:'muted',text:p.phase};
 if(!p.goal_deadline)return {cls:'muted',text:'Inget mål satt — du kan sätta ett'};
 const kvar=pfDagar(nu,new Date(p.goal_deadline+'T23:59:59'));
 if(!Number.isFinite(kvar))return {cls:'muted',text:'Deadline kunde inte läsas'};
 if(kvar<0)return {cls:'red',text:'Deadline passerad för '+(-kvar)+' dagar sedan — du behöver stoppa eller motivera'};
 if(kvar<=7)return {cls:'amber',text:kvar+' dagar kvar till deadline'};
 return {cls:'green',text:kvar+' dagar kvar till deadline'};
}
// Nästa steg: det som väntar på ägaren först, sedan det Zeus gör, sedan projektets eget nästa steg.
function pfNastaSteg(p,r,uppdrag){
 const dig=pfVantar(p,r);
 if(dig.length)return {du:true,text:'Väntar på dig: '+dig[0]};
 if(p.status==='dödad')return {du:false,text:'Avvecklat'};
 const nu=pfArbetarNu(p.id,uppdrag);
 if(nu.lage==='kor')return {du:false,text:'Zeus: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
 if(p.next_action)return {du:false,text:String(p.next_action)};
 if(nu.lage==='ko')return {du:false,text:'I kön: '+(nu.uppdrag.goal||'uppdrag utan beskrivning')};
 if(nu.lage==='okand')return {du:false,text:'Okänt vad Zeus gör (uppdragen kunde inte läsas)'};
 return {du:false,text:'Inget nästa steg registrerat'};
}
// Hälsan i ett ord (Pågår, Behöver dig, Fastnat, Pausat, Avvecklat) med en kort orsak.
function pfHalsa(p,r,ljus,dig){
 if(p.status==='dödad')return {lage:'avslagen',text:'Avvecklat',orsak:''};
 if(pfStatus(p)==='pausad')return {lage:'avslagen',text:'Pausat',orsak:p.status==='pausad'?'Inget arbete körs':'Fasen är pausad · projektstatus i databasen är aktiv'};
 if(pfByggetMisslyckades(r))return {lage:'fastnat',text:'Fastnat',orsak:'Bygget misslyckades'};
 if(ljus&&ljus.cls==='red')return {lage:'fastnat',text:'Fastnat',orsak:ljus.text};
 if(dig&&dig.length)return {lage:'behover-dig',text:'Behöver dig',orsak:dig[0]};
 if(ljus&&ljus.cls==='amber')return {lage:'behover-dig',text:'Behöver dig',orsak:ljus.text};
 return {lage:'pagar',text:'Pågår',orsak:''};
}
const PF_HALSA_CHIP={avslagen:'',fastnat:'fel','behover-dig':'hog',pagar:'projekt'};
// Budget bygge ur förloppet: förbrukat av budget. Utan förlopp är budgeten okänd, inte 0.
function pfBudgetText(r){
 if(!r||!Number.isFinite(Number(r.budget_bygge_sek)))return 'okänt';
 return kr(Number(r.forbrukat_bygge_sek||0))+' av '+kr(Number(r.budget_bygge_sek));
}
// Prognos mot utfall (219): avvikelsen i procent för försök med både prognos och utfall. Utan läsbar vy
// är den okänd; utan jämförbara försök står ett streck, aldrig 0 %.
function pfPrognos(prognos,pid){
 if(!prognos||prognos.fel)return {text:'okänt',titel:'Prognosen kunde inte läsas'};
 const r=prognos.data.find(x=>x.project_id===pid);
 if(!r||!(Number(r.jamforda)>0)||r.avvikelse_procent===null||r.avvikelse_procent==='')return {text:'–',titel:'Inga försök med både prognos och utfall än'};
 const a=Number(r.avvikelse_procent);
 if(!Number.isFinite(a))return {text:'okänt',titel:'Avvikelsen kunde inte läsas'};
 return {text:(a>0?'+':a<0?'−':'')+Math.abs(a).toLocaleString('sv-SE')+' %',titel:'Prognos '+kr(r.prognos_sek)+', utfall '+kr(r.utfall_sek)+' i '+r.jamforda+' försök'};
}
// Verifierad intäkt: exakt bara när hela underlaget är läst; annars "minst" eller "okänt".
function pfIntaktText(intakt,pid){
 if(!intakt||intakt.fel||!intakt.data)return 'okänt';
 const v=intakt.data.summa[pid]||0;
 return intakt.data.partiell?'minst '+kr(v):kr(v);
}
function pfAntalPerFilter(projekt){
 const n={aktiv:0,pausad:0,dödad:0};
 for(const p of projekt||[]){const status=pfStatus(p);if(Object.hasOwn(n,status))n[status]++;}
 return n;
}
// Det som väntar på ägaren först, sedan namn.
function pfSortera(projekt,radFor){
 const vantar=p=>pfVantar(p,radFor(p.id)).length>0;
 return [...projekt].sort((a,b)=>(vantar(b)-vantar(a))||String(a.name||'').localeCompare(String(b.name||''),'sv'));
}

// ---- läsning ----
const pfLasProjekt=()=>las(async()=>{
 const d=await lasTabell(sb.from('board_projects').select('*').order('created_at',{ascending:false}),'Projekten');
 if(!d.every(pfArProjekt))throw new Error('Projekten har oväntad form');
 return d;
});
const pfLasForlopp=()=>las(()=>lasVy('zeus_projekt_forlopp',PF_V3.forlopp,q=>q));
const pfLasPrognos=()=>las(()=>lasVy('zeus_prognos_utfall',PF_V3.prognos,q=>q.limit(500)));
// Uppdragen för portföljens projekt via båda kopplingarna i en omgång. Når svaret taket är listan ofullständig.
function pfLasUppdrag(ids){
 ids=ids.filter(id=>PF_UUID.test(id));
 if(!ids.length)return Promise.resolve({data:{rader:[],partiell:false}});
 return las(async()=>{
  const lista=ids.join(',');
  const d=await lasTabell(sb.from('agent_tasks').select('id,goal,status,cost_sek,created_at,board_project_id,projekt_id,source,projekt_typ')
   .or('board_project_id.in.('+lista+'),projekt_id.in.('+lista+')').order('created_at',{ascending:false}).limit(PF_UPPDRAG_MAX),'Projektens uppdrag');
  if(!d.every(pfArUppdrag))throw new Error('Projektens uppdrag har oväntad form');
  return {rader:d,partiell:d.length>=PF_UPPDRAG_MAX};
 });
}
// Verifierad intäkt per projekt med exakt antal rader; fler rader än svaret gör summan till "minst".
function pfLasIntakt(ids){
 ids=ids.filter(id=>PF_UUID.test(id));
 if(!ids.length)return Promise.resolve({data:{summa:{},partiell:false}});
 return las(async()=>{
  const r=await sb.from('board_revenue').select('project_id,amount_sek,kind',{count:'exact'}).in('project_id',ids).eq('kind','verifierad').limit(PF_INTAKT_MAX);
  if(r.error||!Array.isArray(r.data))throw new Error('Intäkterna kunde inte läsas');
  if(!r.data.every(pfArIntakt))throw new Error('Intäkterna har oväntad form');
  const summa={};
  for(const x of r.data)summa[x.project_id]=(summa[x.project_id]||0)+Number(x.amount_sek||0);
  return {summa,partiell:typeof r.count!=='number'||r.count>r.data.length};
 });
}

// ---- Portfölj ----
let pfFilter='aktiv',pfData=null,pfRitad='';
async function lasPortfolj(){
 const [projekt,forlopp,prognos]=await Promise.all([pfLasProjekt(),pfLasForlopp(),pfLasPrognos()]);
 const ids=projekt.data?projekt.data.map(p=>p.id):[];
 const [uppdrag,intakt]=projekt.data?await Promise.all([pfLasUppdrag(ids),pfLasIntakt(ids)]):[{fel:'Projekten kunde inte läsas'},{fel:'Projekten kunde inte läsas'}];
 return {projekt,forlopp,uppdrag,intakt,prognos};
}
function pfRadFor(d){return id=>d.forlopp.fel?undefined:d.forlopp.data.find(r=>r.project_id===id)||null;}
function pfRadHtml(p,d){
 const r=pfRadFor(d)(p.id),uppdrag=d.uppdrag.fel?undefined:d.uppdrag.data;
 const fi=pfFasIndex(p.phase);
 const steg=PF_FASER.map((f,i)=>'<i class="'+(fi<0?'':i<fi?'klar':i===fi?'nu':'')+'" title="'+esc(f)+'"></i>').join('');
 const dagar=p.phase_since?pfDagar(new Date(p.phase_since),new Date()):null;
 const nasta=pfNastaSteg(p,r,uppdrag),dig=pfVantar(p,r);
 const halsa=pfHalsa(p,r,pfTrafikljus(p),dig);
 return '<tr data-pf-projekt="'+esc(p.id)+'">'
  +'<td class="pf-namn"><a href="'+pfHref(p.id)+'">'+esc(p.name||'Projekt')+'</a><small>'+esc(p.thesis||'Projektbeskrivning saknas.')+'</small></td>'
  +'<td><span class="pf-fas" aria-hidden="true">'+steg+'</span><span class="pf-fas-text"><b>'+esc(p.phase||'Fas okänd')+'</b>'+(dagar!==null&&Number.isFinite(dagar)?' i '+dagar+' '+(dagar===1?'dag':'dagar'):'')+'</span></td>'
  +'<td><span class="chip '+PF_HALSA_CHIP[halsa.lage]+'" data-halsa="'+esc(halsa.lage)+'">'+esc(halsa.text)+'</span>'+(halsa.orsak?'<span class="pf-varning">'+esc(halsa.orsak)+'</span>':'')+'</td>'
  +'<td class="num">'+esc(pfBudgetText(r))+'</td>'
  +(()=>{const g=pfPrognos(d.prognos,p.id);return '<td class="num" data-pf-prognos title="'+esc(g.titel)+'">'+esc(g.text)+'</td>';})()
  +'<td class="num" title="Verifierad intäkt totalt">'+esc(pfIntaktText(d.intakt,p.id))+'</td>'
  +'<td class="pf-nasta'+(nasta.du?' du':'')+'">'+esc(nasta.text)+(p.keep_alive_reason?'<span class="pf-varning">Lever vidare trots missat mål: '+esc(p.keep_alive_reason)+'</span>':'')+'</td>'
  +'</tr>';
}
// Mission Control (O9, F4): mätkort och en rad per projekt med pulsprick i fasfärg, fas-etikett och
// budgetstapel. Samma källor som tabellen: board_projects, zeus_projekt_forlopp (budget bygge) och
// zeus_projekt_puls (står still). Saknas förloppet är budgeten okänd, och staplen ritas inte.
const PF_FASFARG={'Idé':'zeus','Validering':'zeus','Bygge':'moln','Lansering':'projekt','Intäkt':'projekt','Skala':'projekt'};
const PF_FASKLASS={'Idé':'ide','Validering':'analys','Bygge':'bygge','Lansering':'marknad','Intäkt':'marknad','Skala':'marknad'};
function pfStarStill(id){return !!(pulsData&&pulsData.get(id)?.lage==='star_still');}
function pfProjRad(p,r){
 const dod=p.status==='dödad',paus=pfStatus(p)==='pausad',still=!dod&&!paus&&pfStarStill(p.id);
 const farg=dod||paus?'':PF_FASFARG[p.phase]||'moln';
 const chip=dod?['dodad','Avvecklad']:paus?['pausad','Pausad']:still?['stilla','Står still']:[PF_FASKLASS[p.phase]||'bygge',p.phase||'Fas okänd'];
 const budget=r&&Number.isFinite(Number(r.budget_bygge_sek))&&Number(r.budget_bygge_sek)>0?Number(r.budget_bygge_sek):null,forb=r?Number(r.forbrukat_bygge_sek)||0:null;
 const andel=budget?Math.max(1,Math.min(100,Math.round(100*forb/budget))):null;
 return '<a class="projrad'+(dod?' dodad':still?' stillast':'')+'" href="'+pfHref(p.id)+'">'
  +(dod||paus?'<span class="mc-puls vilar" aria-hidden="true"></span>':'<span class="mc-puls '+(still?'du':farg)+'" aria-hidden="true"></span>')
  +'<span class="namn">'+esc(p.name||'Namnlöst projekt')+'</span><span class="faschip '+chip[0]+'">'+esc(chip[1])+'</span>'
  +'<span class="stapel" role="img" aria-label="'+(andel==null?'Budget okänd':andel+' procent av byggbudgeten')+'"><i class="'+(still?'varning':dod||paus?'dampad':farg)+'" style="width:'+(andel==null?0:andel)+'%"></i></span>'
  +'<span class="belopp">'+(budget?esc(kr(forb))+' / '+esc(krHel(budget)):'budget okänd')+'</span></a>';
}
function pfMissionControl(d,alla,radFor){
 const aktiva=alla.filter(p=>pfStatus(p)==='aktiv'),still=aktiva.filter(p=>pfStarStill(p.id));
 const kost=d.forlopp.fel?NaN:alla.reduce((s,p)=>s+(Number(radFor(p.id)?.forbrukat_bygge_sek)||0),0);
 const budget=d.forlopp.fel?NaN:alla.filter(p=>p.status!=='dödad').reduce((s,p)=>s+(Number(radFor(p.id)?.budget_bygge_sek)||0),0);
 return '<section class="matrad tre" aria-label="Nyckeltal">'
  +mcMat({nyckel:'pf-aktiva',etikett:'Aktiva projekt',varde:aktiva.length,fmt:'int',under:'av '+alla.length+' celler',andel:alla.length?100*aktiva.length/alla.length:null,farg:'projekt'})
  +mcMat({nyckel:'pf-kost',etikett:'Portföljkostnad · bygge',varde:kost,fmt:'kr',under:d.forlopp.fel?'förloppet kunde inte läsas':budget>0?'av '+krHel(budget)+' i byggbudget':'ingen byggbudget',andel:budget>0?100*kost/budget:null,farg:'du'})
  +mcMat({nyckel:'pf-still',etikett:'Står still',varde:pulsData?still.length:NaN,fmt:'int',under:pulsData?(still.length?'väntar på ditt beslut':'inget står still'):'pulsen kunde inte läsas',andel:pulsData&&aktiva.length?100*still.length/aktiva.length:null,farg:'varning'})
  +'</section>';
}
// puls: pulsens "Just nu" (59-puls.js). F4 visar mätraden och projektraderna först, därefter pulsen.
function ritaPortfolj(d,puls=''){
 if(d.projekt.fel)return puls+kortFel('Portföljen',d.projekt.fel+'; projektläget är okänt, inte tomt');
 const alla=d.projekt.data;
 if(!alla.length)return puls+'<section class="kort"><h2>Inga projekt ännu</h2><p>Ett projekt skapas först när du godkänner en idé med budget och mandat. Då ritar Zeus också projektets systemkarta: vad som redan finns, vad som saknas och vad som behöver göras.</p>'
  +'<ol><li>Lämna eller ladda upp en idé</li><li>Expertgranskningar, Domaren och Styrelsen bedömer</li><li>Du godkänner en version med budget och mandat</li><li>Projektet och systemkartan visas här</li></ol><p><a href="#ideer">Gå till Idéer</a></p></section>';
 const antal=pfAntalPerFilter(alla),radFor=pfRadFor(d);
 const urval=pfSortera(alla.filter(p=>pfStatus(p)===pfFilter),radFor);
 const dig=alla.filter(p=>p.status!=='dödad').flatMap(p=>pfVantar(p,radFor(p.id)).map(x=>({p,x})));
 let h=pfMissionControl(d,alla,radFor);
 h+='<div class="filter" role="group" aria-label="Visa projekt">'+Object.keys(PF_FILTER).map(k=>'<button type="button" data-pf-filter="'+k+'" aria-pressed="'+(k===pfFilter)+'">'+PF_FILTER[k]+' · '+antal[k]+'</button>').join('')+'</div>';
 if(dig.length)h+='<section class="kort utv-dig" role="status"><h2>Väntar på dig · '+dig.length+'</h2><ul>'+dig.map(x=>'<li><a href="'+pfHref(x.p.id)+'"><b>'+esc(x.p.name||'Projekt')+':</b></a> '+esc(x.x)+'</li>').join('')+'</ul></section>';
 const noter=[];
 if(d.forlopp.fel)noter.push('Förloppet kunde inte läsas, så det som väntar på dig och budgeten kan vara ofullständiga.');
 if(d.uppdrag.fel)noter.push('Projektens uppdrag kunde inte läsas; pågående arbete är okänt, inte tomt.');
 else if(d.uppdrag.data.partiell)noter.push('Portföljen har fler än '+PF_UPPDRAG_MAX+' uppdrag; det som körs kan ligga utanför urvalet.');
 if(d.intakt.fel)noter.push('Intäkterna kunde inte läsas och är okända.');
 else if(d.intakt.data.partiell)noter.push('Intäktsunderlaget är större än det som lästes; summorna är minimivärden.');
 if(urval.length)h+='<div class="projektlista" aria-label="Projekt i översikt">'+urval.map(p=>pfProjRad(p,radFor(p.id))).join('')+'</div>';
 h+=puls;
 h+='<section class="kort" aria-label="Projektportfölj">'+(noter.length?'<p class="pf-not" role="status">'+esc(noter.join(' '))+'</p>':'')
  +'<p class="dampad">Klicka på en rad för att öppna projektets cell. Byggt, pågår och backlogg per område finns i projektets flikar.</p>'
  +(urval.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Projekt"><table class="tabell pf-tabell"><thead><tr><th scope="col">Projekt</th><th scope="col">Fas</th><th scope="col">Hälsa</th><th scope="col" class="num">Budget bygge</th><th scope="col" class="num" title="Utfall mot prognos för byggförsöken">Mot prognos</th><th scope="col" class="num">Intäkt</th><th scope="col">Nästa steg</th></tr></thead><tbody>'
   +urval.map(p=>pfRadHtml(p,d)).join('')+'</tbody></table></div>'
   :'<p class="dampad">Inga '+PF_FILTER[pfFilter].toLowerCase()+' projekt.</p>')+'</section>';
 return h;
}
// Rita bara om vid ändring och lämna tillbaka fokus till samma kontroll, så att tangentbordet inte tappar platsen.
function pfVisa(html){
 const vy=$('vy');
 if(pfRitad===html&&vy.querySelector?.('[data-pf-vy]'))return;
 const fokus=document.activeElement,f=fokus?.dataset?.pfFilter,l=fokus?.closest?.('tr[data-pf-projekt]')?.dataset?.pfProjekt;
 vy.innerHTML='<div data-pf-vy>'+html+'</div>';pfRitad=html;
 if(f)vy.querySelector?.('[data-pf-filter="'+f+'"]')?.focus?.();
 else if(l)vy.querySelector?.('tr[data-pf-projekt="'+l+'"] a')?.focus?.();
}
async function vyPortfolj(){
 const aktuell=vyLasning('portfolj');if(!aktuell())return;
 const [d]=await Promise.all([lasPortfolj(),lasPuls()]);
 if(!aktuell())return;
 pfData=d;
 pfVisa(ritaPortfolj(pfData,pulsLista()));
 mcRaknaUpp($('vy'));
}

// ---- Byggkarta (28, med 14a utvLage och 24a projektUtvecklingPoster) ----
const BK_LAGEN={byggt:'Byggt',pagar:'Pågår',nasta:'Nästa',blockerat:'Blockerat'};
const BK_FARG={byggt:'ok',pagar:'lank',nasta:'varning',blockerat:'fel'};
const bkAktivt=p=>['aktiv','pausad'].includes(String(p?.status||'').toLowerCase());
function bkLage(t){
 const s=String(t?.status||'').toLowerCase();
 if(['success','succeeded','completed','done','klar','levererad'].includes(s))return 'byggt';
 if(['running','claimed','in_progress','pagar','bygge'].includes(s))return 'pagar';
 if(['failed','error','blocked','aborted','cancelled','eskalerad','stoppad'].includes(s))return 'blockerat';
 return 'nasta';
}
function bkPosterFor(p,uppdrag){
 const poster=uppdrag.filter(t=>t.board_project_id===p.id).map(t=>({lage:bkLage(t),titel:t.goal||t.title||'Namnlöst uppdrag',ansvarig:t.source||t.agent||'Ej registrerad',kostnad:t.cost_sek,bevis:'Databasuppdrag '+(String(t.id).length>12?String(t.id).slice(0,8)+'…':String(t.id)),datum:t.updated_at||t.created_at}))
  .sort((a,b)=>new Date(b.datum||0)-new Date(a.datum||0));
 if(!poster.some(x=>x.lage==='pagar'||x.lage==='nasta')&&p.next_action)poster.push({lage:'nasta',titel:p.next_action,ansvarig:'Zeus plan',kostnad:null,bevis:'Projektets nästa steg',datum:p.updated_at||p.created_at});
 return poster;
}
function bkPoster(projekt,uppdrag){return projekt.filter(bkAktivt).flatMap(p=>bkPosterFor(p,uppdrag).map(post=>({post,p})));}
const bkKostnad=v=>v===null||v===undefined||v===''||!Number.isFinite(Number(v))?'Kostnad saknas':kr(v);
function bkKort({post,p}){
 return '<li data-bk-lage="'+post.lage+'"><a class="chip projekt bk-projekt" href="'+pfHref(p.id)+'">'+esc(p.name||'Namnlöst projekt')+'</a>'+(pfStatus(p)==='pausad'?'<span class="chip">Pausat projekt</span>':'')+'<b>'+esc(post.titel)+'</b>'
  +'<span class="dampad">Ansvarig: '+esc(post.ansvarig)+' · '+esc(bkKostnad(post.kostnad))+'</span><span class="dampad">'+esc(post.bevis)+' · '+esc(tid(post.datum)||'Tid saknas')+'</span></li>';
}
async function lasByggkarta(){
 const [projekt,uppdrag]=await Promise.all([pfLasProjekt(),las(async()=>{
  const d=await lasTabell(sb.from('agent_tasks').select('id,goal,status,cost_sek,created_at,board_project_id,source,projekt_typ').not('board_project_id','is',null).order('created_at',{ascending:false}).limit(BK_UPPDRAG_MAX),'Projektuppdragen');
  if(!d.every(pfArUppdrag))throw new Error('Projektuppdragen har oväntad form');
  return d;
 })]);
 return {projekt,uppdrag};
}
function ritaByggkarta(d){
 if(d.projekt.fel)return kortFel('Byggkartan',d.projekt.fel+'; projektstatus är okänd');
 if(d.uppdrag.fel)return kortFel('Byggkartan',d.uppdrag.fel+'; vad som byggs är okänt, inte tomt');
 const registrerade=d.projekt.data.filter(bkAktivt);
 const pausade=registrerade.filter(p=>pfStatus(p)==='pausad').length;
 if(!registrerade.length)return '<div class="tom">Inga aktiva eller pausade projekt är registrerade. <a href="#portfolj">Öppna Portföljen</a></div>';
 const poster=bkPoster(d.projekt.data,d.uppdrag.data);
 const per=Object.fromEntries(Object.keys(BK_LAGEN).map(k=>[k,poster.filter(x=>x.post.lage===k)]));
 let h='<p class="dampad" role="status">Aktiva projekt: '+(registrerade.length-pausade)+' · pausade: '+pausade+' · senast sammanställd '+esc(tid(new Date().toISOString()))+'.'
  +(d.uppdrag.data.length>=BK_UPPDRAG_MAX?' Kartan visar de '+BK_UPPDRAG_MAX+' senaste projektuppdragen; äldre uppdrag kan saknas, så talen är minimivärden.':'')+'</p>';
 h+='<section class="rutnat bk-tal" aria-label="Läget i byggkartan">'+Object.keys(BK_LAGEN).map(k=>'<div class="siffra"><div class="etikett">'+esc(BK_LAGEN[k])+'</div><div class="varde">'+per[k].length+'</div></div>').join('')+'</section>';
 h+='<section class="kort"><h2>Vad som byggs</h2><div class="roadmap bk-karta">'+Object.keys(BK_LAGEN).map(k=>'<div class="roadmap-kolumn" data-byggkarta-lage="'+k+'"><h3 class="roadmap-rubrik '+BK_FARG[k]+'">'+esc(BK_LAGEN[k])+' · '+per[k].length+'</h3><ul>'
  +(per[k].length?per[k].map(bkKort).join(''):'<li class="dampad">Inget registrerat.</li>')+'</ul></div>').join('')+'</div></section>';
 return h;
}
async function vyByggkarta(){
 const aktuell=vyLasning('byggkarta');if(!aktuell())return;
 const d=await lasByggkarta();
 if(aktuell())$('vy').innerHTML=ritaByggkarta(d);
}

document.addEventListener('click',e=>{
 const f=e.target?.closest?.('[data-pf-filter]');
 if(f){if(Object.hasOwn(PF_FILTER,f.dataset.pfFilter)&&pfData){pfFilter=f.dataset.pfFilter;pfVisa(ritaPortfolj(pfData,pulsLista()));}return;}
 // Länken i namnet navigerar själv; resten av raden öppnar samma projektcell.
 if(e.target?.closest?.('a[href]'))return;
 const rad=e.target?.closest?.('tr[data-pf-projekt]');
 if(rad&&PF_UUID.test(rad.dataset.pfProjekt||''))location.hash=pfHref(rad.dataset.pfProjekt);
});
