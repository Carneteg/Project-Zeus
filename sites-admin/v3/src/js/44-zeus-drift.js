// ---------- v3: Zeus · systemet → Läge och drift ----------
// Nödstopp (globalt och per köragent), läget i korthet, samlad körstatus (zeus_driftstatus),
// fastnade uppdrag (zeus_felko, båda arbetsytorna), stabil körning, scheman och version.
// Samma källor och skrivningar som nuvarande sidas Kör och Översikt; varje kort läses för sig så
// att ett fel i en källa aldrig visas som OK i en annan.
const DRIFT_DELAR={worker:'Köragent',commit:'Kodversion',migrationer:'Migrationer',verifierad_korning:'Verifierad körning',deployment:'Publicering',sjalvtester:'Nattens självtester'};
const DRIFT_LAGEN={konfigurerad:['Konfigurerad',''],ok:['OK','projekt'],inaktuell:['Inaktuell','hog'],fel:['Fel','fel'],saknas:['Saknas','hog']};
const DRIFT_GRANSER={puls_s:120,rapport_min:15,commit_olika_min:15,migrationer_h:24,korning_d:7,deployment_d:7,sjalvtester_h:36};
const DYGN_KONTROLLER=[['sjalvtester_ok','Självtester'],['exekverare_ok','Köragent'],['vaxel_ok','Modellanrop'],['budget_ok','Budget'],['felko_ok','Felkön']];
const VECKODAGAR=['söndagar','måndagar','tisdagar','onsdagar','torsdagar','fredagar','lördagar'];
const DRIFT_V3={
 felko:@contract("views/zeus_felko.row.schema.json"),
 felkoArgs:@contract("rpc/zeus_felko_atgard.args.schema.json"),
 felkoSvar:@contract("rpc/zeus_felko_atgard.response.schema.json"),
 dygn:@contract("views/zeus_drift_dygn.row.schema.json"),
 sjalvtest:@contract("views/zeus_selftest_logg.row.schema.json"),
 installning:@contract("views/zeus_installningar.row.schema.json")
};
// Köragenter och scheman har inget radkontrakt; formen prövas här innan något visas eller skrivs.
const arWorker=w=>w&&typeof w.id==='string'&&typeof w.name==='string'&&typeof w.enabled==='boolean';
const arSchema=s=>s&&typeof s.id==='string'&&typeof s.name==='string'&&typeof s.enabled==='boolean'&&/^\d{2}:\d{2}/.test(String(s.run_at));
function giltigDriftstatus(d){
 if(!d||d.version!==1||!Number.isFinite(Date.parse(d.genererad_at))||!d.granser||d.granser.version!==1||!d.sammanfattning||!Array.isArray(d.delar))return false;
 if(Object.entries(DRIFT_GRANSER).some(([k,v])=>d.granser[k]!==v))return false;
 if(d.delar.some(r=>!r||!Object.hasOwn(DRIFT_DELAR,r.del)||!Object.hasOwn(DRIFT_LAGEN,r.lage)||typeof r.detalj!=='string'||typeof r.kalla!=='string'||!(r.kontrollerad_at===null||Number.isFinite(Date.parse(r.kontrollerad_at)))))return false;
 return Object.keys(DRIFT_DELAR).every(k=>d.delar.some(r=>r.del===k));
}
// Molnet nollställer last_seen_at efter varje körning; läget läses ur senaste molnkörningen (172).
function molnTid(t){const d=t?new Date(t):null;return d&&d.getTime()>86400000?d:null;}
function korlage(workers,korning,nu=Date.now()){
 const aktiva=workers.filter(w=>w.enabled);
 if(!workers.length)return {text:'Ingen köragent registrerad',klass:'fel'};
 if(!aktiva.length)return {text:'Alla köragenter är nödstoppade',klass:'fel'};
 if(aktiva.some(w=>w.name!=='zeus-cloud'&&molnTid(w.last_seen_at)&&nu-molnTid(w.last_seen_at).getTime()<90000))return {text:'Köragent online',klass:'projekt'};
 const moln=workers.find(w=>w.name==='zeus-cloud');
 if(!moln)return {text:'Molnet är inte aktiverat',klass:'hog'};
 if(!moln.enabled)return {text:'Molnet är stoppat',klass:'fel'};
 const aktiv=korning&&(korning.status==='begard'||korning.status==='startad');
 return {text:aktiv?'Molnet kör ett uppdrag':'Molnet startar vid behov',klass:'projekt'};
}
// En avstängd köragent som inte är molnet är en rest och får ingen startknapp; ett klick skulle
// annars väcka en andra exekverare (PC-agenten ska aldrig vara aktiv).
function pensionerad(w){
 if(!w||w.enabled||w.name==='zeus-cloud')return null;
 const v=String(w.version||'');
 if(/^retired-/.test(v))return 'Pensionerad (migration '+v.replace(/^retired-/,'')+')';
 if(/canary|selftest/i.test(w.name))return 'Engångsprov, används inte';
 if(/-pc-/i.test(w.name))return 'Ersatt av molnet';
 return 'Avstängd, ersatt av molnet';
}
function nastaSchema(rader,nu=new Date()){
 const s=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(nu).replace(',','');
 const dag=s.slice(0,10),klocka=s.slice(-5),bas=new Date(dag+'T12:00:00Z'),kandidater=[];
 for(const r of rader){if(!r.enabled)continue;
  for(let i=0;i<40;i++){const d=new Date(bas);d.setUTCDate(d.getUTCDate()+i);const datum=d.toISOString().slice(0,10),t=String(r.run_at).slice(0,5);
   if(r.run_dom!=null&&d.getUTCDate()!==Number(r.run_dom)||r.run_dow!=null&&d.getUTCDay()!==Number(r.run_dow)||datum===r.last_run_on||i===0&&t<=klocka)continue;
   kandidater.push({nar:datum+' '+t,namn:r.name});break;}
 }
 return kandidater.sort((a,b)=>a.nar.localeCompare(b.nar))[0]||null;
}
async function las(fn){try{return {data:await fn()};}catch(e){return {fel:e.message||'kunde inte läsas'};}}
async function lasTabell(q,namn){const {data,error}=await q;if(error||!Array.isArray(data))throw new Error(namn+' kunde inte läsas');return data;}
let driftData=null;
async function lasDrift(){
 const [workers,korning,nodstopp,status,felko,dygn,tester,scheman,version]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('agent_workers').select('*').order('name'),'Köragenterna');if(!d.every(arWorker))throw new Error('Köragenterna har oväntad form');return d;}),
  las(async()=>(await lasTabell(sb.from('zeus_moln_korningar').select('status,begard_at,startad_at,klar_at').order('begard_at',{ascending:false}).limit(1),'Molnkörningarna'))[0]||null),
  las(async()=>{const d=await lasTabell(sb.from('zeus_installningar').select('*').eq('nyckel','nodstopp'),'Nödstoppet');if(d.length!==1||!schemaCheck(DRIFT_V3.installning,d[0])||typeof d[0].varde!=='boolean')throw new Error('Nödstoppets läge kunde inte verifieras');return d[0];}),
  las(async()=>{const {data,error}=await sb.rpc('zeus_driftstatus');if(error||!giltigDriftstatus(data))throw new Error('Körstatus kunde inte verifieras');return data;}),
  las(()=>lasVy('zeus_felko',DRIFT_V3.felko,q=>q.order('felko_at',{ascending:false}).limit(100))),
  las(()=>lasVy('zeus_drift_dygn',DRIFT_V3.dygn,q=>q.order('dag',{ascending:false}).limit(7))),
  las(()=>lasVy('zeus_selftest_logg',DRIFT_V3.sjalvtest,q=>q.order('kord_at',{ascending:false}).limit(300))),
  las(async()=>{const d=await lasTabell(sb.from('agent_schedules').select('*').order('run_at'),'Scheman');if(!d.every(arSchema))throw new Error('Scheman har oväntad form');return d;}),
  las(async()=>{const r=await fetch('/version.json',{cache:'no-store'});if(!r.ok)throw new Error('Versionen kunde inte läsas');const v=await r.json();if(typeof v?.version!=='string')throw new Error('Versionen kunde inte läsas');return v.version;})
 ]);
 return {workers,korning,nodstopp,status,felko,dygn,tester,scheman,version};
}
const kortFel=(rubrik,fel,id)=>'<section class="kort"'+(id?' id="'+id+'"':'')+'><h2>'+esc(rubrik)+'</h2><p class="tom" role="alert">'+esc(fel)+'. Inget visas som OK. Uppdatera sidan och försök igen.</p></section>';
const jaNej=b=>b?'<span class="chip projekt">✓</span>':'<span class="chip fel">✕</span>';
function senasteTester(rader){const m=new Map();for(const r of rader)if(!m.has(r.funktion))m.set(r.funktion,r);return [...m.values()];}
function ritaNodstopp(d){
 if(d.nodstopp.fel||d.workers.fel)return kortFel('Nödstopp',d.nodstopp.fel||d.workers.fel,'nodstopp');
 const pa=d.nodstopp.data.varde,ws=d.workers.data,kvar=ws.filter(w=>!pensionerad(w)),rest=ws.filter(w=>pensionerad(w));
 let h='<section class="kort nodstopp-kort'+(pa?' pa':'')+'" id="nodstopp"><h2>Nödstopp</h2>'
  +'<div class="rad"><span class="chip '+(pa?'fel':'projekt')+'">'+(pa?'✕ Nödstoppet är PÅ':'✓ Nödstoppet är av')+'</span><span class="dampad">'+(pa?'Växeln vägrar alla anrop och köragenten tar inga uppdrag.':'Zeus kör enligt budget och mandat.')+'</span></div>'
  +'<div class="rad"><button type="button" class="'+(pa?'primar':'farlig')+'" data-nodstopp="'+(pa?'av':'pa')+'">'+(pa?'Släpp nödstoppet':'Aktivera nödstopp för hela Zeus')+'</button><span class="dampad" role="status" id="nodstoppStatus"></span></div>'
  +'<h3>Köragenter</h3>';
 h+=kvar.map(w=>{const t=molnTid(w.last_seen_at),s=t?Math.round((Date.now()-t.getTime())/1000):null,online=s!==null&&s<90;
   return '<div class="rad agent"><b>'+esc(w.name)+'</b><span class="dampad">'+(online?'online':w.name==='zeus-cloud'&&w.enabled?'startar vid behov':'offline')+(w.version?' · kod <code>'+esc(w.version)+'</code>':'')+'</span>'
    +'<span class="chip '+(w.enabled?'projekt':'fel')+'">'+(w.enabled?'Aktiv':'Nödstoppad')+'</span>'
    +'<button type="button" class="'+(w.enabled?'farlig':'')+'" data-worker="'+esc(w.id)+'" data-pa="'+(w.enabled?'nej':'ja')+'">'+(w.enabled?'Stoppa '+esc(w.name):'Starta '+esc(w.name)+' igen')+'</button></div>';}).join('')||'<p class="dampad">Ingen aktiv köragent registrerad.</p>';
 if(rest.length)h+='<details><summary>Pensionerade köragenter ('+rest.length+')</summary><p class="dampad">De kör inte och kan inte startas härifrån.</p>'+rest.map(w=>'<div class="rad"><b>'+esc(w.name)+'</b><span class="dampad">'+esc(pensionerad(w))+'</span></div>').join('')+'</details>';
 return h+'</section>';
}
function ritaKorthet(d){
 const rad=(namn,text,klass)=>'<div class="lage-rad"><b>'+esc(namn)+'</b><span class="chip '+klass+'">'+esc(text)+'</span></div>';
 let h='<section class="kort"><h2>Läget i korthet</h2><div class="lage-rader">';
 if(d.workers.fel)h+=rad('Molnet och köragenten','Okänt: '+d.workers.fel,'hog');
 else{const k=korlage(d.workers.data,d.korning.data);h+=rad('Molnet och köragenten',k.text,k.klass);}
 if(d.tester.fel)h+=rad('Databas och självtester','Okänt: '+d.tester.fel,'hog');
 else{const t=senasteTester(d.tester.data),roda=t.filter(r=>r.ok<r.totalt);h+=rad('Databas och självtester',t.length?(roda.length?roda.length+' av '+t.length+' röda':t.length+' av '+t.length+' gröna'):'Inga självtester loggade',roda.length?'fel':t.length?'projekt':'hog');}
 if(d.felko.fel)h+=rad('Fastnade uppdrag','Okänt: '+d.felko.fel,'hog');
 else h+=rad('Fastnade uppdrag',d.felko.data.length?d.felko.data.length+' väntar på Kör igen eller Avfärda':'Inga',d.felko.data.length?'hog':'projekt');
 if(d.scheman.fel)h+=rad('Nästa schema','Okänt: '+d.scheman.fel,'hog');
 else{const n=nastaSchema(d.scheman.data);h+=rad('Nästa schema',n?n.namn+' · '+n.nar+' svensk tid':'Inga kommande aktiva scheman','');}
 return h+'</div><p class="dampad">Ett schema köar ett uppdrag; körningen beror på kapacitet, budget och godkännanden.</p></section>';
}
function ritaKorstatus(d){
 if(d.status.fel)return kortFel('Samlad körstatus',d.status.fel);
 const s=d.status.data;
 return '<section class="kort"><h2>Samlad körstatus</h2><p class="dampad">Rapport '+esc(tid(s.genererad_at))+'. '+Object.entries(DRIFT_LAGEN).map(([k,[t]])=>t+': '+(s.sammanfattning[k]??0)).join(' · ')+'</p>'
  +'<div class="tabell-rull" tabindex="0" role="region" aria-label="Körstatus"><table class="tabell"><thead><tr><th>Del</th><th>Läge</th><th>Resultat</th><th>Senast · källa</th></tr></thead><tbody>'
  +s.delar.map(r=>{const [t,k]=DRIFT_LAGEN[r.lage];return '<tr><td>'+esc(DRIFT_DELAR[r.del])+'</td><td><span class="chip '+k+'">'+esc(t)+'</span></td><td>'+esc(r.detalj)+'</td><td class="dampad">'+esc([r.kontrollerad_at?tid(r.kontrollerad_at):'Aldrig kontrollerad',r.kalla].join(' · '))+'</td></tr>';}).join('')
  +'</tbody></table></div></section>';
}
function ritaFelko(d){
 if(d.felko.fel)return kortFel('Fastnade uppdrag',d.felko.fel,'felko');
 const r=d.felko.data;
 return '<section class="kort" id="felko"><h2>Fastnade uppdrag · '+r.length+'</h2><p class="dampad">Båda arbetsytorna. Kör igen köar uppdraget med räknaren nollställd; tidigare kostnad ligger kvar.</p>'
  +(r.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Fastnade uppdrag"><table class="tabell"><thead><tr><th>Uppdrag</th><th>Försök · kostnad</th><th>Senaste fel</th><th>Fastnade</th><th>Åtgärd</th></tr></thead><tbody>'
   +r.map(x=>'<tr data-felko-rad="'+esc(x.id)+'"><td><span class="chip '+(x.arbetsyta==='zeus'?'zeus':'projekt')+'">'+esc(x.arbetsyta||'okänd')+'</span> '+esc(x.mal||x.id)+'</td><td class="num">'+esc(x.forsok)+' · '+kr(x.cost_sek)+'</td><td>'+esc(x.felko_orsak)+(x.senaste_fel?'<br><span class="dampad">'+esc(x.senaste_fel)+'</span>':'')+'</td><td class="dampad">'+esc(tid(x.felko_at))+'</td>'
    +'<td><div class="rad"><button type="button" data-felko="'+esc(x.id)+'" data-atgard="kor_igen">Kör igen</button><button type="button" data-felko="'+esc(x.id)+'" data-atgard="avfarda">Avfärda</button></div></td></tr>').join('')
   +'</tbody></table></div>':'<p class="dampad">Inga uppdrag har fastnat.</p>')+'<p class="dampad" role="status" id="felkoStatus"></p></section>';
}
function ritaStabil(d){
 let h='<section class="kort"><h2>Stabil körning och självtester</h2>';
 if(d.dygn.fel)h+='<p class="tom" role="alert">'+esc(d.dygn.fel)+'.</p>';
 else h+=d.dygn.data.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Senaste dygnen"><table class="tabell"><thead><tr><th>Dygn</th>'+DYGN_KONTROLLER.map(([,t])=>'<th>'+t+'</th>').join('')+'<th>Stabilt</th></tr></thead><tbody>'
   +d.dygn.data.map(r=>'<tr><td>'+esc(r.dag)+'</td>'+DYGN_KONTROLLER.map(([k])=>'<td>'+(k==='exekverare_ok'&&r.exekverare_lage==='vilande'?'<span class="chip projekt" title="Inget att köra och inget fel (218)">Vilar</span>':r[k]===null||r[k]===undefined?'–':jaNej(r[k]))+'</td>').join('')+'<td>'+jaNej(r.stabil)+'</td></tr>').join('')+'</tbody></table></div>':'<p class="dampad">Inga dygn loggade.</p>';
 if(d.tester.fel)h+='<p class="tom" role="alert">'+esc(d.tester.fel)+'.</p>';
 else{const roda=senasteTester(d.tester.data).filter(r=>r.ok<r.totalt);
  h+=roda.length?'<h3>Röda självtester</h3><ul>'+roda.map(r=>'<li><b>'+esc(r.funktion)+'</b> <span class="dampad">'+esc(r.ok)+' av '+esc(r.totalt)+' · '+esc(tid(r.kord_at))+'</span></li>').join('')+'</ul>':'<p class="dampad">Inga röda självtester i senaste körningen.</p>';}
 return h+'</section>';
}
function schemaText(s){return String(s.run_at).slice(0,5)+' '+(s.run_dom!=null?'den '+s.run_dom+':e varje månad':s.run_dow==null?'varje dag':VECKODAGAR[s.run_dow]||'?');}
function ritaScheman(d){
 if(d.scheman.fel)return kortFel('Scheman',d.scheman.fel,'scheman');
 const rad=s=>'<div class="rad agent"><b>'+esc(s.name)+'</b><span class="dampad">'+esc(schemaText(s))+(s.last_run_on?' · senast köad '+esc(s.last_run_on):' · aldrig körd')+'</span><button type="button" data-schema="'+esc(s.id)+'" data-pa="'+(s.enabled?'nej':'ja')+'">'+(s.enabled?'Pausa':'Aktivera')+'</button></div>';
 const aktiva=d.scheman.data.filter(s=>s.enabled),pausade=d.scheman.data.filter(s=>!s.enabled);
 return '<section class="kort" id="scheman"><h2>Scheman · '+aktiva.length+' aktiva</h2>'+(aktiva.map(rad).join('')||'<p class="dampad">Inga aktiva scheman.</p>')
  +(pausade.length?'<details><summary>Pausade scheman ('+pausade.length+')</summary>'+pausade.map(rad).join('')+'</details>':'')
  +'<details><summary>Nytt schema</summary><form id="nyttSchema" class="formular"><label for="schNamn">Namn</label><input id="schNamn" maxlength="120" required>'
  +'<label for="schTid">Tid (svensk tid, HH:MM)</label><input id="schTid" value="09:00" inputmode="numeric" pattern="([01]?\\d|2[0-3]):[0-5]\\d" required>'
  +'<label for="schDag">Dag</label><select id="schDag"><option value="">Varje dag</option>'+VECKODAGAR.map((t,i)=>'<option value="'+i+'">'+t+'</option>').join('')+'</select>'
  +'<label for="schMal">Uppdrag</label><textarea id="schMal" maxlength="2000" required></textarea>'
  +'<div class="rad"><button type="submit">Skapa pausat schema</button><span class="dampad" role="status" id="schemaStatus">Schemat skapas pausat. Aktivera det när du har granskat uppdraget.</span></div></form></details></section>';
}
function ritaVersion(d){
 const commit=d.status.data?.delar.find(r=>r.del==='commit');
 return '<section class="kort"><h2>Version och uppdateringar</h2><p>Kommandobryggan: <code>'+esc(d.version.data||'okänd')+'</code>'+(d.version.fel?' <span class="dampad">('+esc(d.version.fel)+')</span>':'')+'</p>'
  +(commit?'<p>Köragentens kod: '+esc(commit.detalj)+'</p>':'')+'<p class="dampad">Molnet kör alltid den senaste koden på main. Det finns ingen lokal köragent att uppdatera.</p></section>';
}
async function vyZeusDrift(){
 [driftData]=await Promise.all([lasDrift(),pcLasHandelser()]);
 const d=driftData;
 $('vy').innerHTML=ritaNodstopp(d)+ritaKorthet(d)+ritaKorstatus(d)+ritaFelko(d)+ritaStabil(d)+ritaScheman(d)+ritaVersion(d)+pcHandelserHtml()+'<section class="kort" id="kontrollkvittoMount"></section>';
 mountKvitto(document.getElementById('kontrollkvittoMount'));
}
// ---------- skrivningar: alltid efter bekräftelse, aldrig utan verifierat läge ----------
async function satNodstopp(pa){
 const rad=driftData?.nodstopp?.data,status=$('nodstoppStatus');
 if(!rad)return;
 if(!confirm(pa?'Aktivera nödstopp för hela Zeus? Växeln vägrar alla anrop och inga uppdrag körs förrän du släpper det.':'Släppa nödstoppet? Zeus börjar köra igen enligt budget och mandat.'))return;
 if(status)status.textContent='Sparar…';
 let q=sb.from('zeus_installningar').update({varde:pa}).eq('nyckel','nodstopp');
 if(rad.updated_at)q=q.eq('updated_at',rad.updated_at);
 const {data,error}=await q.select('*');
 if(error||!Array.isArray(data)||data.length!==1||data[0].varde!==pa){if(status)status.textContent='Ändringen kunde inte bekräftas. Uppdatera sidan och kontrollera läget före nytt försök.';return;}
 toast(pa?'Nödstopp aktiverat.':'Nödstoppet är släppt.');await vyZeusDrift();
}
async function satWorker(id,pa){
 const w=driftData?.workers?.data?.find(x=>x.id===id);
 if(!w||pensionerad(w))return;
 if(!confirm(pa?'Starta '+w.name+' igen?':'Stoppa '+w.name+'? Den tar inga nya uppdrag förrän du startar den igen.'))return;
 const {data,error}=await sb.from('agent_workers').update({enabled:pa}).eq('id',id).select('id,enabled');
 if(error||!Array.isArray(data)||data.length!==1||data[0].enabled!==pa){toast('Ändringen kunde inte bekräftas. Uppdatera sidan.');return;}
 toast(pa?'Köragenten är startad.':'Köragenten är stoppad.');await vyZeusDrift();
}
async function felkoAtgard(id,atgard){
 const args={p_task_id:id,p_atgard:atgard},status=$('felkoStatus');
 if(!driftData?.felko?.data?.some(r=>r.id===id)||!schemaCheck(DRIFT_V3.felkoArgs,args))return;
 if(!confirm(atgard==='kor_igen'?'Köa uppdraget igen? Kontrollera först tidigare resultat och eventuella sidoeffekter.':'Avfärda uppdraget? Det avbryts och körs inte igen.'))return;
 if(status)status.textContent='Skickar…';
 const {data,error}=await sb.rpc('zeus_felko_atgard',args);
 if(error||!schemaCheck(DRIFT_V3.felkoSvar,data)||data!==atgard){if(status)status.textContent='Åtgärden kunde inte bekräftas. Uppdatera sidan och kontrollera uppdraget före nytt försök.';return;}
 toast(atgard==='kor_igen'?'Uppdraget är köat igen.':'Uppdraget är avfärdat.');await vyZeusDrift();
}
async function satSchema(id,pa){
 const s=driftData?.scheman?.data?.find(x=>x.id===id);if(!s)return;
 const {data,error}=await sb.from('agent_schedules').update({enabled:pa}).eq('id',id).select('id,enabled');
 if(error||!Array.isArray(data)||data.length!==1||data[0].enabled!==pa){toast('Ändringen kunde inte bekräftas. Uppdatera sidan.');return;}
 toast(pa?'Schemat är aktiverat.':'Schemat är pausat.');await vyZeusDrift();
}
async function skapaSchema(){
 const namn=$('schNamn').value.trim(),tidv=$('schTid').value.trim(),mal=$('schMal').value.trim(),dag=$('schDag').value,status=$('schemaStatus');
 if(!namn||!mal){status.textContent='Namn och uppdrag krävs.';return;}
 if(!/^([01]?\d|2[0-3]):[0-5]\d$/.test(tidv)){status.textContent='Tiden ska skrivas som HH:MM.';return;}
 const ws=await zeusWorkspaceId();if(!ws){status.textContent='Zeus arbetsyta kunde inte hittas. Inget skapades.';return;}
 status.textContent='Sparar…';
 const {error}=await sb.from('agent_schedules').insert({name:namn,goal:mal,enabled:false,run_at:tidv,run_dow:dag===''?null:Number(dag),workspace_id:ws});
 if(error){status.textContent='Schemat sparades inte: '+String(error.message||'');return;}
 toast('Schemat är skapat och pausat.');await vyZeusDrift();
}
document.addEventListener('click',e=>{
 const t=e.target.closest?.('[data-nodstopp],[data-worker],[data-felko],[data-schema]');if(!t)return;
 if(t.dataset.nodstopp)satNodstopp(t.dataset.nodstopp==='pa');
 else if(t.dataset.worker)satWorker(t.dataset.worker,t.dataset.pa==='ja');
 else if(t.dataset.felko)felkoAtgard(t.dataset.felko,t.dataset.atgard);
 else if(t.dataset.schema)satSchema(t.dataset.schema,t.dataset.pa==='ja');
});
document.addEventListener('submit',e=>{if(e.target?.id==='nyttSchema'){e.preventDefault();skapaSchema();}});
