// ---------- v3: Projekt → Portfölj och Byggkarta ----------
// Portföljen visar ett projekt per rad: station, läge, budget bygge, verifierad intäkt och nästa steg,
// med det som väntar på ägaren överst. Station, läge, nästa steg och det som väntar på ägaren kommer ur
// projektens läge (308, 59g-projekt-lage.js); kan det inte läsas är de okända, aldrig noll eller "inget väntar". Byggkartan visar aktiva och pausade projekts uppdrag i fyra
// lägen. Samma källor och regler som nuvarande sidas 24d-portfoljtabell.js, 07-portfolj.js och
// 28-byggkarta.js: board_projects, zeus_projekt_forlopp (133), agent_tasks via board_project_id eller
// projekt_id och board_revenue. Varje källa läses för sig; en källa som inte kan läsas eller har
// oväntad form visas som okänd, aldrig som tom eller 0. Vyerna läser bara och visar aldrig Zeus
// egna inställningar eller hälsa.
const PF_V3={forlopp:@contract("views/zeus_projekt_forlopp.row.schema.json"),prognos:@contract("views/zeus_prognos_utfall.row.schema.json")};
const PF_FILTER={aktiv:'Aktiva',pausad:'Pausade',dödad:'Avvecklade'};
const PF_UPPDRAG_MAX=1000,PF_INTAKT_MAX=1000,BK_UPPDRAG_MAX=200;
const PF_UUID=new RegExp('^'+UUID+'$','i');
// board_projects och agent_tasks har inget radkontrakt; formen prövas här innan något visas.
const pfArProjekt=p=>!!p&&typeof p.id==='string'&&PF_UUID.test(p.id)&&typeof p.name==='string'&&Object.hasOwn(PF_FILTER,p.status)
 &&(p.phase==null||typeof p.phase==='string')&&(p.next_action==null||typeof p.next_action==='string')&&(p.thesis==null||typeof p.thesis==='string');
const pfArUppdrag=t=>!!t&&typeof t.id==='string'&&typeof t.status==='string'&&(t.goal==null||typeof t.goal==='string');
const pfArIntakt=r=>!!r&&typeof r.project_id==='string'&&r.kind==='verifierad'&&Number.isFinite(Number(r.amount_sek));
const pfHref=id=>PF_UUID.test(String(id))?'#projektsida/'+String(id).toLowerCase():'#projekt';

// ---- regler (samma som 24c, 24d, 19 och 07) ----
// Ett uppdrag hör till projektet via board_project_id (portföljen) eller projekt_id (projektkedjan, 081).
function pfUppdragProjekt(t){return t?.board_project_id||t?.projekt_id||null;}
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
// Nästa steg ur läget (308): du när ägaren agerar. Okänt läge ger okänt nästa steg, aldrig ett påhittat.
function pfNastaSteg(p,lr){
 if(arArkiverad(p))return {du:false,text:'Avvecklat'};
 if(!lageKant(lr))return {du:false,okand:true,text:lageOkandText(lr)};
 return {du:lageBehoverDig(lr)===true,text:lr.nasta_steg};
}
// Läget i ett ord ur 308 (Zeus arbetar, Väntar på dig, Blockerad, Pausad, Klar) med en kort orsak.
function pfHalsa(p,lr){
 if(arArkiverad(p))return {lage:'avslagen',text:'Avvecklat',orsak:''};
 if(!lageKant(lr))return {lage:'okand',text:'Okänt',orsak:lageOkandText(lr)};
 if(lageBehoverDig(lr))return {lage:'behover-dig',text:lageLageText(lr),orsak:lageVantarText(lageDig(lr)[0])};
 const orsak=lr.lage==='zeus_arbetar'||lr.lage==='klar'?'':lr.varfor||'';
 return {lage:{pausad:'avslagen',vantar_dig:'behover-dig',blockerad:'fastnat',zeus_arbetar:'pagar',klar:'pagar'}[lr.lage]||'okand',text:lageLageText(lr),orsak};
}
const PF_HALSA_CHIP={avslagen:'',fastnat:'fel','behover-dig':'hog',pagar:'projekt',okand:''};
// Budget bygge ur förloppet: förbrukat av budget. Utan förlopp är budgeten okänd, inte 0.
function pfBudgetText(r,p){
 if(p?.slug==='project-zeus')return 'Delar totaltaket';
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
// Filterhinken: ett arkiverat projekt (arArkiverad, som resten av 1b: status dödad eller fasen Avvecklat/Arkiv) ligger
// bland de avvecklade, även när status fortfarande är aktiv (Codex på #815). Övriga följer status.
const pfHink=p=>arArkiverad(p)?'dödad':p.status;
function pfAntalPerFilter(projekt){
 const n={aktiv:0,pausad:0,dödad:0};
 for(const p of projekt||[]){const h=pfHink(p);if(Object.hasOwn(n,h))n[h]++;}
 return n;
}
// Det som väntar på ägaren (enligt läget) först, sedan namn.
function pfSortera(projekt,lageFor){
 const vantar=p=>(lageAntalVantar(lageFor(p.id))||0)>0;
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
 const [projekt,forlopp,prognos,lage]=await Promise.all([pfLasProjekt(),pfLasForlopp(),pfLasPrognos(),lasProjektLage()]);
 const ids=projekt.data?projekt.data.map(p=>p.id):[];
 const [uppdrag,intakt]=projekt.data?await Promise.all([pfLasUppdrag(ids),pfLasIntakt(ids)]):[{fel:'Projekten kunde inte läsas'},{fel:'Projekten kunde inte läsas'}];
 return {projekt,forlopp,uppdrag,intakt,prognos,lage};
}
// Budgetvarningen ur förloppet (zeus_projekt_forlopp.kraver_atgard), med siffrorna och vägen till Styrning, som
// före 1b (Tobias 2026-11-03: båda siffrorna och åtgärden). Den är en egen varning: den räknas inte som något som
// väntar på dig och ändrar inte projektens läge (308). r undefined: förloppet kunde inte läsas, varningen är okänd.
// null när det inte finns någon varning.
function pfBudgetVarning(r,pid){
 if(r===undefined)return {okand:true,vad:'Budgetvarningen är okänd: förloppet kunde inte läsas.'};
 if(!r||!r.kraver_atgard)return null;
 const styr='#projekt/'+pid+'/styrning',har=v=>v!=null&&v!==''&&Number.isFinite(Number(v));
 const budget=har(r.budget_bygge_sek)?'budget '+kr(r.budget_bygge_sek):'';
 const budgetText='Höj byggbudgeten eller minska scope i Styrning',text=String(r.kraver_atgard);
 switch(text){
  case 'Den troliga totalen är högre än budgeten.':
   return {vad:text,siffror:[har(r.trolig_total_sek)?'Trolig total '+kr(r.trolig_total_sek):'',budget].filter(Boolean).join(' mot '),knapp:budgetText,href:styr};
  case 'Budgeten räcker inte till nästa bygge.':
   return {vad:text,siffror:[har(r.budget_kvar_sek)?'Kvar '+kr(r.budget_kvar_sek):'',budget].filter(Boolean).join(' av '),knapp:budgetText,href:styr};
  case 'Senaste bygget stoppades av kostnadstaket.':
   return {vad:text,siffror:[har(r.forbrukat_bygge_sek)?'Förbrukat '+kr(r.forbrukat_bygge_sek):'',budget].filter(Boolean).join(' av '),knapp:'Höj budgeten och kör igen i Styrning',href:styr};
  default:
   return {vad:text,siffror:'',knapp:'Öppna Styrning',href:styr};
 }
}
// Varningar som inte är 308:s (Qodo på #815, som före 1b): bygget misslyckades (förloppet), deadline passerad eller
// högst 7 dagar kvar (pfTrafikljus röd och gul) och budgeten. De räknas inte i "Väntar på dig" och ändrar inte läget.
function pfByggetMisslyckades(r){return !!r&&r.bygg_status!=='klar'&&!(Number(r.pagaende)>0)&&!(Number(r.bygg_klara)>0)&&Number(r.bygg_misslyckade)>0;}
function pfVarningarHtml(p,r){
 const ljus=pfTrafikljus(p),ut=[];
 if(pfByggetMisslyckades(r))ut.push('<span class="pf-varning" data-varning="bygge">Bygget misslyckades och inget bygge pågår.</span>');
 if(p.status==='aktiv'&&(ljus.cls==='red'||ljus.cls==='amber'))ut.push('<span class="pf-varning" data-varning="deadline-'+ljus.cls+'">'+esc(ljus.text)+'</span>');
 ut.push(pfBudgetVarningHtml(pfBudgetVarning(r,p.id),'pf-varning'));
 return ut.join('');
}
function pfBudgetVarningHtml(v,klass){
 if(!v)return '';
 if(v.okand)return '<span class="'+klass+' styr-okand" data-budgetvarning="okand">'+esc(v.vad)+'</span>';
 return '<span class="'+klass+'" data-budgetvarning><b>Budget:</b> '+esc(v.vad)+(v.siffror?' <span class="num">'+esc(v.siffror)+'</span>':'')
  +' <a class="knapp-lank" href="'+esc(v.href)+'">'+esc(v.knapp)+' →</a></span>';
}
function pfRadFor(d){return id=>d.forlopp.fel?undefined:d.forlopp.data.find(r=>r.project_id===id)||null;}
// Projektets rad i läget: undefined när läget är okänt, null när projektet saknas i det.
function pfLageFor(d){return id=>lageRad(id,d.lage||null);}
function pfRadHtml(p,d){
 const r=pfRadFor(d)(p.id),lr=pfLageFor(d)(p.id);
 const si=lageKant(lr)?LAGE_STATIONSORDNING.indexOf(lr.station):-1;
 const steg=LAGE_STATIONSORDNING.map((k,i)=>'<i class="'+(si<0?'':i<si?'klar':i===si?'nu':'')+'" title="'+esc(LAGE_STATIONER[k])+'"></i>').join('');
 const nasta=pfNastaSteg(p,lr),halsa=pfHalsa(p,lr),ljus=pfTrafikljus(p);
 // Det Zeus kör just nu (uppdragen) står under nästa steg som en upplysning; läget avgör nästa steg.
 const nu=arArkiverad(p)||d.uppdrag.fel?{lage:'okand'}:pfArbetarNu(p.id,d.uppdrag.data);
 const station=arArkiverad(p)?'<b>Avvecklat</b>':lageKant(lr)?'<b>'+esc(LAGE_STATIONER[lr.station])+'</b>'+(lr.sedan?' sedan '+esc(tid(lr.sedan)):''):'<b class="styr-okand">Station okänd</b>';
 return '<tr data-pf-projekt="'+esc(p.id)+'">'
  +'<td class="pf-namn"><a href="'+pfHref(p.id)+'">'+esc(p.name||'Projekt')+'</a><small>'+esc(p.thesis||'Projektbeskrivning saknas.')+'</small></td>'
  +'<td><span class="pf-fas" aria-hidden="true">'+steg+'</span><span class="pf-fas-text" data-pf-station="'+esc(arArkiverad(p)?'avvecklat':lageKant(lr)?lr.station:'okand')+'">'+station+'</span></td>'
  +'<td><span class="chip '+PF_HALSA_CHIP[halsa.lage]+'" data-halsa="'+esc(halsa.lage)+'">'+esc(halsa.text)+'</span>'+(halsa.orsak?'<span class="pf-varning">'+esc(halsa.orsak)+'</span>':'')
   +(arArkiverad(p)?'':pfVarningarHtml(p,r))+'</td>'
  +'<td class="num">'+esc(pfBudgetText(r,p))+'</td>'
  +(()=>{const g=pfPrognos(d.prognos,p.id);return '<td class="num" data-pf-prognos title="'+esc(g.titel)+'">'+esc(g.text)+'</td>';})()
  +'<td class="num" title="Verifierad intäkt totalt">'+esc(pfIntaktText(d.intakt,p.id))+'</td>'
  +'<td class="pf-nasta'+(nasta.du?' du':'')+(nasta.okand?' styr-okand':'')+'">'+esc(nasta.text)+(nu.lage==='kor'?'<small class="dampad">Körs nu: '+esc(uppdragTitel(nu.uppdrag.goal))+'</small>':'')+(p.keep_alive_reason&&!arArkiverad(p)?'<span class="pf-varning">Lever vidare trots missat mål: '+esc(p.keep_alive_reason)+'</span>':'')+'</td>'
  +'</tr>';
}
// Mission Control (O9, F4): mätkort och en rad per projekt med pulsprick i fasfärg, fas-etikett och
// budgetstapel. Samma källor som tabellen: board_projects, zeus_projekt_forlopp (budget bygge) och
// zeus_projekt_puls (står still). Saknas förloppet är budgeten okänd, och staplen ritas inte.
const PF_FASFARG={'Idé':'zeus','Validering':'zeus','Bygge':'moln','Lansering':'projekt','Intäkt':'projekt','Skala':'projekt'};
// Stationen (308) i projektraden, med samma färgklasser som faserna. Är läget okänt står fasetiketten kvar
// (board_projects.phase); den säger inget om vad som väntar på ägaren.
const PF_STATIONSKLASS={ide:'ide',baslinje:'analys',byggplan:'analys',bygg:'bygge',mal:'marknad'};
function pfStarStill(id){return !!(pulsData&&pulsData.get(id)?.lage==='star_still');}
function pfProjRad(p,r,lr){
 const dod=arArkiverad(p),paus=p.status==='pausad',still=!dod&&!paus&&pfStarStill(p.id);
 const farg=dod||paus?'':PF_FASFARG[p.phase]||'moln';
 const chip=dod?['dodad','Avvecklad']:paus?['pausad','Pausad']:still?['stilla','Står still']:lageKant(lr)?[PF_STATIONSKLASS[lr.station],LAGE_STATIONER[lr.station]]:['','Station okänd'];
 const budget=p.slug!=='project-zeus'&&r&&Number.isFinite(Number(r.budget_bygge_sek))&&Number(r.budget_bygge_sek)>0?Number(r.budget_bygge_sek):null,forb=r?Number(r.forbrukat_bygge_sek)||0:null;
 const andel=budget?Math.max(1,Math.min(100,Math.round(100*forb/budget))):null;
 return '<a class="projrad'+(dod?' dodad':still?' stillast':'')+'" href="'+pfHref(p.id)+'">'
  +(dod||paus?'<span class="mc-puls vilar" aria-hidden="true"></span>':'<span class="mc-puls '+(still?'du':farg)+'" aria-hidden="true"></span>')
  +'<span class="namn">'+esc(p.name||'Namnlöst projekt')+'</span><span class="faschip '+chip[0]+'">'+esc(chip[1])+'</span>'
  +'<span class="stapel" role="img" aria-label="'+(andel==null?'Budget okänd':andel+' procent av byggbudgeten')+'"><i class="'+(still?'varning':dod||paus?'dampad':farg)+'" style="width:'+(andel==null?0:andel)+'%"></i></span>'
  +'<span class="belopp">'+(p.slug==='project-zeus'?'Delar totaltaket':budget?esc(kr(forb))+' / '+esc(krHel(budget)):'budget okänd')+'</span></a>';
}
function pfMissionControl(d,alla,radFor){
 // Qodo på #821: samma hink som filtret, så ett arkiverat projekt med status aktiv inte räknas som aktivt här.
 const aktiva=alla.filter(p=>pfHink(p)==='aktiv'),still=aktiva.filter(p=>pfStarStill(p.id));
 // Kostnadsmätaren: kronbeloppet och procenten gäller samma population som budgeten, projekt utanför hinken 'dödad'.
 // Annars räknas ett arkiverat projekts kostnad mot en budget som inte tar med det.
 const levande=alla.filter(p=>pfHink(p)!=='dödad');
 // Gemini på #825: ett svep, radFor en gång per projekt.
 let kost=NaN,budget=NaN;
 if(!d.forlopp.fel){kost=0;budget=0;for(const p of levande){const r=radFor(p.id);kost+=Number(r?.forbrukat_bygge_sek)||0;budget+=Number(r?.budget_bygge_sek)||0;}}
 return '<section class="matrad tre" aria-label="Nyckeltal">'
  +mcMat({nyckel:'pf-aktiva',etikett:'Aktiva projekt',varde:aktiva.length,fmt:'int',under:'av '+alla.length+' celler',andel:alla.length?100*aktiva.length/alla.length:null,farg:'projekt'})
  +mcMat({nyckel:'pf-kost',etikett:'Portföljkostnad · bygge',varde:kost,fmt:'kr',under:d.forlopp.fel?'förloppet kunde inte läsas':budget>0?'av '+krHel(budget)+' i byggbudget':'ingen byggbudget',andel:budget>0?100*kost/budget:null,farg:'du'})
  +mcMat({nyckel:'pf-still',etikett:'Står still',varde:pulsData?still.length:NaN,fmt:'int',under:pulsData?(still.length?'väntar på ditt beslut':'inget står still'):'pulsen kunde inte läsas',andel:pulsData&&aktiva.length?100*still.length/aktiva.length:null,farg:'varning'})
  +'</section>';
}
// puls: pulsens "Just nu" (59-puls.js). F4 visar mätraden och projektraderna först, därefter pulsen.
function ritaPortfolj(d,puls=''){
 // Importera projekt (49c) står överst i alla lägen, även när projekten inte kan läsas.
 const agare=d.agaroversikt||'';
 if(d.projekt.fel)return agare+pimHtml()+puls+kortFel('Portföljen',d.projekt.fel+'; projektläget är okänt, inte tomt');
 const alla=d.projekt.data;
 if(!alla.length)return agare+pimHtml()+puls+'<section class="kort"><h2>Inga projekt ännu</h2><p>Ett projekt skapas först när du godkänner en idé med budget och mandat, eller när du importerar ett repo. Då ritar Zeus också projektets systemkarta: vad som redan finns, vad som saknas och vad som behöver göras.</p>'
  +'<ol><li>Lämna eller ladda upp en idé</li><li>Expertgranskningar, Domaren och Styrelsen bedömer</li><li>Du godkänner en version med budget och mandat</li><li>Projektet och systemkartan visas här</li></ol><p><a href="#ideer">Gå till Idéer</a></p></section>';
 const antal=pfAntalPerFilter(alla),radFor=pfRadFor(d),lageFor=pfLageFor(d);
 const urval=pfSortera(alla.filter(p=>pfHink(p)===pfFilter),lageFor);
 // Det som väntar på ägaren ur läget (308): exakt beslutskön och ägarens ärenden per projekt.
 // Codex på #815: saknar ett projekt som inte är avvecklat rad i läget är det som väntar okänt, aldrig ett för lågt tal.
 // Arkiverade (arArkiverad, som Cockpit) räknas inte; de följs inte av läget.
 const levande=alla.filter(p=>!arArkiverad(p)),fullt=lageFullstandigt(d.lage,levande.map(p=>p.id));
 const dig=fullt?levande.flatMap(p=>{const lr=lageFor(p.id);return lageDig(lr)?.map(x=>({p,x}))||[];}):null;
 const digAntal=fullt?levande.reduce((n,p)=>n+(lageAntalVantar(lageFor(p.id))||0),0):null;
 let h=agare+pfMissionControl(d,alla,radFor)+pimHtml();
 h+='<div class="filter" role="group" aria-label="Visa projekt">'+Object.keys(PF_FILTER).map(k=>'<button type="button" data-pf-filter="'+k+'" aria-pressed="'+(k===pfFilter)+'">'+PF_FILTER[k]+' · '+antal[k]+'</button>').join('')+'</div>';
 if(dig===null)h+='<section class="kort utv-dig" role="status" data-pf-vantar="okand"><h2>Projektsteg som väntar på dig · okänt</h2><p class="styr-okand">'+esc(LAGE_OKAND)+'. Det som väntar på dig visas inte som noll.</p></section>';
 else if(dig.length)h+='<section class="kort utv-dig" role="status"><h2>Projektsteg som väntar på dig · '+digAntal+'</h2><ul>'+dig.map(x=>'<li><a href="'+pfHref(x.p.id)+'"><b>'+esc(x.p.name||'Projekt')+':</b></a> '+esc(lageVantarText(x.x))+' <a href="'+lageVantarHref(x.x,x.p.id)+'">'+(lageStoppadDel(x.x)?'Öppna Styrning':{nasta:'Öppna Arbetsrum',arende:'Öppna åtgärdslistan',beslut:'Svara'}[lageVantarTyp(x.x)])+' →</a></li>').join('')+'</ul></section>';
 const noter=[];
 if(d.forlopp.fel)noter.push('Förloppet kunde inte läsas, så budgeten är okänd.');
 if(d.uppdrag.fel)noter.push('Projektens uppdrag kunde inte läsas; pågående arbete är okänt, inte tomt.');
 else if(d.uppdrag.data.partiell)noter.push('Portföljen har fler än '+PF_UPPDRAG_MAX+' uppdrag; det som körs kan ligga utanför urvalet.');
 if(d.intakt.fel)noter.push('Intäkterna kunde inte läsas och är okända.');
 else if(d.intakt.data.partiell)noter.push('Intäktsunderlaget är större än det som lästes; summorna är minimivärden.');
 if(urval.length)h+='<div class="projektlista" aria-label="Projekt i översikt">'+urval.map(p=>pfProjRad(p,radFor(p.id),lageFor(p.id))).join('')+'</div>';
 h+=puls;
 h+='<section class="kort" aria-label="Projektportfölj">'+(noter.length?'<p class="pf-not" role="status">'+esc(noter.join(' '))+'</p>':'')
  +'<p class="dampad">Klicka på projektnamnet för att läsa projektledarens slutsats. Byggt, pågår och backlogg per område finns i projektets flikar.</p>'
  +(urval.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Projekt"><table class="tabell pf-tabell"><thead><tr><th scope="col">Projekt</th><th scope="col">Station</th><th scope="col">Läge</th><th scope="col" class="num">Budget bygge</th><th scope="col" class="num" title="Utfall mot prognos för byggförsöken">Mot prognos</th><th scope="col" class="num">Intäkt</th><th scope="col">Nästa steg</th></tr></thead><tbody>'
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
 // L-B: filterklick ritar om utan områdesflikar — återlägg skalet.
 if(typeof ofAterlaggOmrade==='function')void ofAterlaggOmrade('portfolj');
}
// #1110: beslutsko till Portföljens Just nu (svarsknappar via beslutKort i pulsLista).
let pfPulsKo=[];
// Just nu följer samma statusfilter som projektlistan (Aktiva/Pausade/Avvecklade).
function pfLageKartaForFilter(){
 if(!lageData)return undefined;
 const alla=pfData?.projekt?.data;
 if(!Array.isArray(alla))return lageData;
 const tillat=new Set(alla.filter(p=>pfHink(p)===pfFilter).map(p=>p.id));
 return new Map([...lageData].filter(([id])=>tillat.has(id)));
}
async function vyPortfolj(){
 const nr=sekvNy('portfolj');
 const [d,,mottaget,beslut]=await Promise.all([
  lasPortfolj(),lasPuls(),lasMottaget().catch(()=>null),
  apLasBeslut(),
 ]);
 if(!sekvAktuell('portfolj',nr))return;
 const lista=d.projekt.fel?null:d.projekt.data.filter(p=>!arArkiverad(p)&&p.status!=='dödad');
 const kvitton=new Map(await Promise.all((lista||[]).map(async p=>[p.id,await prLasVerifieratSakert(p.id)])));
 if(!sekvAktuell('portfolj',nr)||aktuellRutt&&aktuellRutt.id!=='portfolj')return;
 d.agaroversikt=apPortfoljHtml(lista,d.lage,kvitton,beslut,d.intakt,new Date().toISOString());
 pfData=d;
 pfPulsKo=beslut.ko;
 if(pfPulsKo.length&&typeof lasStannaIds==='function'){
  try{await lasStannaIds(pfPulsKo);}catch{/* Ja-texter saknas → beslutKort visar vad den kan */}
 }
 if(!sekvAktuell('portfolj',nr)||aktuellRutt&&aktuellRutt.id!=='portfolj')return;
 // Mottaget (Cockpit A): underlag och idéer som inte är projekt än, bredvid de registrerade projekten.
 pfVisa(ritaPortfolj(pfData,pulsLista(pfLageKartaForFilter(),pfPulsKo))+mottagetHtml(mottaget));
 mcRaknaUpp($('vy'));
}

// ---- Byggkarta (28, med 14a utvLage och 24a projektUtvecklingPoster) ----
const BK_LAGEN={byggt:'Byggt',pagar:'Pågår',nasta:'Nästa',blockerat:'Blockerat'};
const BK_FARG={byggt:'ok',pagar:'lank',nasta:'varning',blockerat:'fel'};
// Qodo på #821: ett arkiverat projekt (arArkiverad, fasen Avvecklat/Arkiv) är inte aktivt, även när status säger aktiv.
const bkAktivt=p=>!!p&&!arArkiverad(p)&&['aktiv','pausad'].includes(String(p?.status||'').toLowerCase());
function bkLage(t){
 const s=String(t?.status||'').toLowerCase();
 if(['success','succeeded','completed','done','klar','levererad'].includes(s))return 'byggt';
 if(['running','claimed','in_progress','pagar','bygge'].includes(s))return 'pagar';
 if(['failed','error','blocked','aborted','cancelled','eskalerad','stoppad'].includes(s))return 'blockerat';
 return 'nasta';
}
function bkPosterFor(p,uppdrag){
 const poster=uppdrag.filter(t=>t.board_project_id===p.id).map(t=>({lage:bkLage(t),titel:t.goal?uppdragTitel(t.goal):t.title||'Namnlöst uppdrag',ansvarig:t.source||t.agent||'Ej registrerad',kostnad:t.cost_sek,bevis:'Databasuppdrag '+(String(t.id).length>12?String(t.id).slice(0,8)+'…':String(t.id)),datum:t.updated_at||t.created_at}))
  .sort((a,b)=>new Date(b.datum||0)-new Date(a.datum||0));
 if(!poster.some(x=>x.lage==='pagar'||x.lage==='nasta')&&p.next_action)poster.push({lage:'nasta',titel:p.next_action,ansvarig:'Zeus plan',kostnad:null,bevis:'Projektets nästa steg',datum:p.updated_at||p.created_at});
 return poster;
}
function bkPoster(projekt,uppdrag){return projekt.filter(bkAktivt).flatMap(p=>bkPosterFor(p,uppdrag).map(post=>({post,p})));}
const bkKostnad=v=>v===null||v===undefined||v===''||!Number.isFinite(Number(v))?'Kostnad saknas':kr(v);
function bkKort({post,p}){
 return '<li data-bk-lage="'+post.lage+'"><a class="chip projekt bk-projekt" href="'+pfHref(p.id)+'">'+esc(p.name||'Namnlöst projekt')+'</a><b>'+esc(post.titel)+'</b>'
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
 const aktiva=d.projekt.data.filter(bkAktivt);
 if(!aktiva.length)return '<div class="tom">Inga aktiva eller pausade projekt är registrerade. <a href="#projekt">Öppna Projekt</a></div>';
 const poster=bkPoster(d.projekt.data,d.uppdrag.data);
 const per=Object.fromEntries(Object.keys(BK_LAGEN).map(k=>[k,poster.filter(x=>x.post.lage===k)]));
 let h='<p class="dampad" role="status">Aktiva projekt: '+aktiva.length+' · senast sammanställd '+esc(tid(new Date().toISOString()))+'.'
  +(d.uppdrag.data.length>=BK_UPPDRAG_MAX?' Kartan visar de '+BK_UPPDRAG_MAX+' senaste projektuppdragen; äldre uppdrag kan saknas, så talen är minimivärden.':'')+'</p>';
 h+='<section class="rutnat bk-tal" aria-label="Läget i byggkartan">'+Object.keys(BK_LAGEN).map(k=>'<div class="siffra"><div class="etikett">'+esc(BK_LAGEN[k])+'</div><div class="varde">'+per[k].length+'</div></div>').join('')+'</section>';
 h+='<section class="kort"><h2>Vad som byggs</h2><div class="roadmap bk-karta">'+Object.keys(BK_LAGEN).map(k=>'<div class="roadmap-kolumn" data-byggkarta-lage="'+k+'"><h3 class="roadmap-rubrik '+BK_FARG[k]+'">'+esc(BK_LAGEN[k])+' · '+per[k].length+'</h3><ul>'
  +(per[k].length?per[k].map(bkKort).join(''):'<li class="dampad">Inget registrerat.</li>')+'</ul></div>').join('')+'</div></section>';
 return h;
}
async function vyByggkarta(){$('vy').innerHTML=ritaByggkarta(await lasByggkarta());}

document.addEventListener('click',e=>{
 const f=e.target?.closest?.('[data-pf-filter]');
 if(f){if(Object.hasOwn(PF_FILTER,f.dataset.pfFilter)&&pfData){pfFilter=f.dataset.pfFilter;pfVisa(ritaPortfolj(pfData,pulsLista(pfLageKartaForFilter(),pfPulsKo)));}return;}
 // Länken i namnet navigerar själv; resten av raden öppnar samma projektcell.
 if(e.target?.closest?.('a[href]'))return;
 const rad=e.target?.closest?.('tr[data-pf-projekt]');
 if(rad&&PF_UUID.test(rad.dataset.pfProjekt||''))location.hash=pfHref(rad.dataset.pfProjekt);
});
