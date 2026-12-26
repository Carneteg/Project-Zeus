// ---------- v3: Zeus · systemet → Läge och drift ----------
// Nödstopp (globalt och per köragent), automerge (mandat och riskgräns, 286), läget i korthet, samlad körstatus (zeus_driftstatus),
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
 installning:@contract("views/zeus_installningar.row.schema.json"),
 // Bara argumentens form bäddas in: kontraktets beskrivning nämner serverroller, som aldrig får stå i sidan.
 mandatArgs:{type:'object',additionalProperties:false,required:['p'],properties:@contract("rpc/zeus_mandat_satt.args.schema.json#properties")},
 mandatSvar:@contract("rpc/zeus_mandat_satt.response.schema.json")
};
// Automerge (286): Zeus mergar själv bara inom ett aktivt mandat med både merge och automerge, och bara upp till
// riskgränsen automerge.max_risk. Mandatet ges och återkallas av ägaren via zeus_mandat_satt (253).
const AUTOMERGE_RISK={lag:'låg (bara dokument)',medel:'medel',hog:'hög'};
const AUTOMERGE_MANDAT={namn:'Automerge inom kvalitetsgränsen',atgarder:['merge','automerge'],omfang:'alla',kontroller:['ci_gron_pa_exakt_head','kvalitetskvitto_exakt_head','risk_hogst_automerge_max_risk','inom_totaltaket'],policy_version:'286 automerge 2026-11-12',beslut_ref:'Tobias 2026-11-12 i Claude Code: automerge upp till hög risk, tills vidare',motivering:'Tobias 2026-11-12: automerge upp till hög risk, tills vidare.'};
// Köragenter och scheman har inget radkontrakt; formen prövas här innan något visas eller skrivs.
const arWorker=w=>w&&typeof w.id==='string'&&typeof w.name==='string'&&typeof w.enabled==='boolean';
// zeus_mandat har inget radkontrakt; formen prövas här innan något visas.
const arTid=t=>t===null||typeof t==='string'&&Number.isFinite(Date.parse(t));
const arMandat=m=>m&&Number.isInteger(m.id)&&m.id>0&&typeof m.namn==='string'&&Array.isArray(m.atgarder)&&m.atgarder.every(a=>typeof a==='string')&&typeof m.giltig_fran==='string'&&Number.isFinite(Date.parse(m.giltig_fran))&&arTid(m.giltig_till)&&arTid(m.aterkallad_at);
// Databasens klocka: skillnaden mot webbläsaren mäts när zeus_driftstatus läses (genererad_at är serverns now()).
// Mandatets giltighet bedöms med den tiden, aldrig med datorns klocka. Okänd klocka ger null.
let klockSkillnad=null;
const serverNu=()=>klockSkillnad===null?null:Date.now()+klockSkillnad;
// Alla giltiga mandat som ger automerge (både merge och automerge), senaste först. Databasen
// (zeus_automerge_mandat()) använder det senaste, men flera kan vara aktiva samtidigt: automerge är av först
// när ingen av dem finns kvar. Med okänd databastid (nu === null) prövas inte giltighetstiden: varje
// oåterkallat automerge-mandat räknas då, så att läget aldrig visas som av när det kan vara på.
function automergeMandatAlla(rader,nu=serverNu()){
 return rader.filter(m=>m.aterkallad_at===null&&(nu===null||Date.parse(m.giltig_fran)<=nu&&(m.giltig_till===null||Date.parse(m.giltig_till)>nu))&&m.atgarder.includes('merge')&&m.atgarder.includes('automerge')).sort((a,b)=>b.id-a.id);
}
// Det mandat databasen använder (zeus_automerge_mandat()): det senaste giltiga med både merge och automerge.
function automergeMandat(rader,nu=serverNu()){return automergeMandatAlla(rader,nu)[0]||null;}
// Riskgränsen är verifierad bara om raden gick att läsa och värdet är ett av de tre.
const automergeRiskKand=d=>!!d&&!d.maxRisk?.fel&&Object.hasOwn(AUTOMERGE_RISK,d.maxRisk?.data?.varde);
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
const lasNodstopp=async()=>{const d=await lasTabell(sb.from('zeus_installningar').select('*').eq('nyckel','nodstopp'),'Nödstoppet');if(d.length!==1||!schemaCheck(DRIFT_V3.installning,d[0])||typeof d[0].varde!=='boolean')throw new Error('Nödstoppets läge kunde inte verifieras');return d[0];};
async function lasDrift(){
 const [workers,korning,nodstopp,status,felko,dygn,tester,scheman,version,mandat,maxRisk,agarlage]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('agent_workers').select('*').order('name'),'Köragenterna');if(!d.every(arWorker))throw new Error('Köragenterna har oväntad form');return d;}),
  las(async()=>(await lasTabell(sb.from('zeus_moln_korningar').select('status,begard_at,startad_at,klar_at').order('begard_at',{ascending:false}).limit(1),'Molnkörningarna'))[0]||null),
  las(lasNodstopp),
  las(async()=>{klockSkillnad=null;const {data,error}=await sb.rpc('zeus_driftstatus');if(error||!giltigDriftstatus(data))throw new Error('Körstatus kunde inte verifieras');klockSkillnad=Date.parse(data.genererad_at)-Date.now();return data;}),
  las(()=>lasVy('zeus_felko',DRIFT_V3.felko,q=>q.order('felko_at',{ascending:false}).limit(100))),
  las(()=>lasVy('zeus_drift_dygn',DRIFT_V3.dygn,q=>q.order('dag',{ascending:false}).limit(7))),
  las(()=>lasVy('zeus_selftest_logg',DRIFT_V3.sjalvtest,q=>q.order('kord_at',{ascending:false}).limit(300))),
  las(async()=>{const d=await lasTabell(sb.from('agent_schedules').select('*').order('run_at'),'Scheman');if(!d.every(arSchema))throw new Error('Scheman har oväntad form');return d;}),
  las(async()=>{const r=await fetch('/version.json',{cache:'no-store'});if(!r.ok)throw new Error('Versionen kunde inte läsas');const v=await r.json();if(typeof v?.version!=='string')throw new Error('Versionen kunde inte läsas');return v.version;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_mandat').select('id,namn,atgarder,omfang,giltig_fran,giltig_till,aterkallad_at').is('aterkallad_at',null).order('id',{ascending:false}),'Mandaten');if(!d.every(arMandat))throw new Error('Mandaten har oväntad form');return d;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_installningar').select('*').eq('nyckel','automerge.max_risk'),'Riskgränsen');if(d.length!==1||!schemaCheck(DRIFT_V3.installning,d[0])||!Object.hasOwn(AUTOMERGE_RISK,d[0].varde))throw new Error('Riskgränsen för automerge kunde inte verifieras');return d[0];}),
  // 420: felköns antal är källans count(*), inte listans längd (listan nedan är de 100 senaste).
  las(async()=>{const a=await lasAgarlage({tvinga:true});if(!a)throw new Error('Källan zeus_agarlage (420) kunde inte läsas');return a;})
 ]);
 return {workers,korning,nodstopp,status,felko,dygn,tester,scheman,version,mandat,maxRisk,agarlage};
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
function ritaAutomerge(d){
 let h='<section class="kort" id="automerge"><h2>Automerge</h2>';
 const riskKand=automergeRiskKand(d);
 if(d.mandat.fel)h+='<div class="rad"><span class="chip hog">Okänt: '+esc(d.mandat.fel)+'</span><span class="dampad" role="alert">Automergens läge kunde inte verifieras. Inget visas som av eller på. Uppdatera sidan och försök igen.</span></div>';
 else{const klocka=serverNu()!==null,alla=automergeMandatAlla(d.mandat.data),m=alla[0];
  if(!klocka)h+='<p class="tom" role="alert">Databasens klocka kunde inte läsas, så giltighetstiden prövas inte: varje oåterkallat automerge-mandat räknas som på.</p>';
  h+=m?'<div class="rad"><span class="chip projekt">✓ Automerge är på inom mandat #'+esc(m.id)+' ('+(m.giltig_till?'gäller till '+esc(tid(m.giltig_till)):'gäller tills vidare')+')</span><span class="dampad">Zeus mergar själv pull requests inom riskgränsen nedan.</span></div>'
    +(alla.length>1?'<p class="tom" role="alert">'+alla.length+' mandat ger automerge just nu: '+alla.map(x=>'#'+esc(x.id)).join(', ')+'. Automerge är av först när alla är återkallade.</p>':'')
    +'<div class="rad"><button type="button" class="farlig" data-automerge="aterkalla">Återkalla automerge'+(alla.length>1?' (alla '+alla.length+' mandat)':'')+'</button></div>'
   :'<div class="rad"><span class="chip">Automerge är av: inget mandat</span><span class="dampad">Zeus mergar ingenting själv. Rutinmandatet räcker inte för automerge.</span></div>'
    +(riskKand&&klocka?'<div class="rad"><button type="button" class="primar" data-automerge="ge">Ge automerge-mandat</button></div>'
      :'<p class="dampad">Mandatet kan ges först när '+(riskKand?'databasens klocka':'riskgränsen')+' har kunnat läsas.</p>');}
 if(d.maxRisk.fel)h+='<p class="tom" role="alert">Riskgräns: okänd. '+esc(d.maxRisk.fel)+'. Inget visas som OK.</p>';
 else{const v=d.maxRisk.data.varde;
  h+='<div class="rad"><label for="automergeRisk">Riskgräns: <b>'+esc(AUTOMERGE_RISK[v])+'</b></label><select id="automergeRisk">'+Object.entries(AUTOMERGE_RISK).map(([k,t])=>'<option value="'+k+'"'+(k===v?' selected':'')+'>'+esc(t)+'</option>').join('')+'</select>'
   +'<button type="button" data-automerge="risk">Spara riskgräns</button></div>';}
 return h+'<p class="dampad">Kritisk risk mergas aldrig automatiskt. Grön CI och kvalitetskvitto på exakt samma head krävs alltid.</p>'
  +'<p class="dampad" role="status" id="automergeStatus"></p></section>';
}
function ritaKorthet(d){
 const rad=(namn,text,klass)=>'<div class="lage-rad"><b>'+esc(namn)+'</b><span class="chip '+klass+'">'+esc(text)+'</span></div>';
 let h='<section class="kort"><h2>Läget i korthet</h2><div class="lage-rader">';
 if(d.workers.fel)h+=rad('Molnet och köragenten','Okänt: '+d.workers.fel,'hog');
 else{const k=korlage(d.workers.data,d.korning.data);h+=rad('Molnet och köragenten',k.text,k.klass);}
 if(d.tester.fel)h+=rad('Databas och självtester','Okänt: '+d.tester.fel,'hog');
 else{const t=senasteTester(d.tester.data),roda=t.filter(r=>r.ok<r.totalt);h+=rad('Databas och självtester',t.length?(roda.length?roda.length+' av '+t.length+' röda':t.length+' av '+t.length+' gröna'):'Inga självtester loggade',roda.length?'fel':t.length?'projekt':'hog');}
{const n=driftFelkoN(d);
  if(n===null)h+=rad('Fastnade uppdrag','Okänt: '+(d.agarlage?.fel||'antalet kunde inte läsas'),'hog');
  else h+=rad('Fastnade uppdrag',n?n+' väntar på Kör igen eller Avfärda':'Inga',n?'hog':'projekt');}
 if(d.scheman.fel)h+=rad('Nästa schema','Okänt: '+d.scheman.fel,'hog');
 else{const n=nastaSchema(d.scheman.data);h+=rad('Nästa schema',n?n.namn+' · '+n.nar+' svensk tid':'Inga kommande aktiva scheman','');}
 return h+'</div><p class="dampad">Ett schema köar ett uppdrag; körningen beror på kapacitet, budget och godkännanden.</p></section>';
}
// 420: felkön räknas i källan (count(*)), aldrig som listans längd.
function driftFelkoN(d){return d?.agarlage?.data?alFelkoAntal(d.agarlage.data):null;}
// Pulsskyddet (samma som molnTid ovan och källan 420): en tid före 1970-01-02 är "vilar eller okänd", aldrig ett datum.
function driftKontrollText(t){return molnTid(t)?tid(t):t?'Vilar eller okänd puls':'Aldrig kontrollerad';}
function ritaKorstatus(d){
 if(d.status.fel)return kortFel('Samlad körstatus',d.status.fel);
 const s=d.status.data;
 return '<section class="kort"><h2>Samlad körstatus</h2><p class="dampad">Rapport '+esc(tid(s.genererad_at))+'. '+Object.entries(DRIFT_LAGEN).map(([k,[t]])=>t+': '+(s.sammanfattning[k]??0)).join(' · ')+'</p>'
  +'<div class="tabell-rull" tabindex="0" role="region" aria-label="Körstatus"><table class="tabell"><thead><tr><th>Del</th><th>Läge</th><th>Resultat</th><th>Senast · källa</th></tr></thead><tbody>'
  +s.delar.map(r=>{const [t,k]=DRIFT_LAGEN[r.lage];return '<tr><td>'+esc(DRIFT_DELAR[r.del])+'</td><td><span class="chip '+k+'">'+esc(t)+'</span></td><td>'+esc(r.detalj)+'</td><td class="dampad">'+esc([driftKontrollText(r.kontrollerad_at),r.kalla].join(' · '))+'</td></tr>';}).join('')
  +'</tbody></table></div></section>';
}
function ritaFelko(d){
 if(d.felko.fel)return kortFel('Fastnade uppdrag',d.felko.fel,'felko');
 const r=d.felko.data,n=driftFelkoN(d);
 return '<section class="kort" id="felko"><h2>Fastnade uppdrag · '+esc(alText(n,'okänt antal'))+'</h2><p class="dampad">Kör igen startar om uppdraget. Avfärda avbryter det för gott.'
  +(n===null||r.length<n?' Listan visar de '+r.length+' senaste'+(n===null?'; antalet är okänt.':' av '+n+'.'):'')+'</p>'
  +(r.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Fastnade uppdrag"><table class="tabell"><thead><tr><th>Uppdrag</th><th>Försök · kostnad</th><th>Vad som stannade</th><th>Fastnade</th><th>Åtgärd</th></tr></thead><tbody>'
   +r.map(x=>'<tr data-felko-rad="'+esc(x.id)+'"><td><span class="chip '+(x.arbetsyta==='zeus'?'zeus':'projekt')+'">'+esc(x.arbetsyta||'okänd')+'</span> '+esc(uppdragTitel(x.mal))+'</td><td class="num">'+esc(x.forsok)+' · '+kr(x.cost_sek)+'</td><td>'+esc(stoppText(x.senaste_fel))+' '+esc(korIgenText(x.felko_orsak,x.senaste_fel))+'<details><summary>Detaljer</summary><p class="utv-text"><span class="dampad">Orsak:</span> '+esc(x.felko_orsak)+(x.senaste_fel?'\n<span class="dampad">Fel:</span> '+esc(x.senaste_fel):'')+'</p><p class="utv-text"><span class="dampad">Instruktion:</span> '+esc(x.mal||'–')+'</p><p class="dampad">Id <code>'+esc(x.id)+'</code></p></details></td><td class="dampad">'+esc(tid(x.felko_at))+'</td>'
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
 const nr=stoppNr;
 [driftData]=await Promise.all([lasDrift(),pcLasHandelser()]);
 const d=driftData;
 // Har nödstoppet ändrats medan sidan lästes är radens läge gammalt: läs den raden igen, så att kortet och knappen stämmer.
 if(nr!==stoppNr)d.nodstopp=await las(lasNodstopp);
 if(d.nodstopp.data)stoppSatt(d.nodstopp.data);
 $('vy').innerHTML=ritaNodstopp(d)+ritaAutomerge(d)+ritaKorthet(d)+ritaKorstatus(d)+ritaFelko(d)+ritaStabil(d)+ritaScheman(d)+ritaVersion(d)+pcHandelserHtml()+'<section class="kort" id="kontrollkvittoMount"></section>';
 mountKvitto(document.getElementById('kontrollkvittoMount'));
 // M2: återlägg områdesflikar efter omritning (åtgärder anropar vyZeusDrift direkt).
 if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('zeus');
}
// ---------- skrivningar: alltid efter bekräftelse, aldrig utan verifierat läge ----------
async function satNodstopp(pa,rad=driftData?.nodstopp?.data){
 const status=$('nodstoppStatus');
 if(!rad)return;
 if(!confirm(pa?'Aktivera nödstopp för hela Zeus? Växeln vägrar alla anrop och inga uppdrag körs förrän du släpper det.':'Släppa nödstoppet? Zeus börjar köra igen enligt budget och mandat.'))return;
 if(status)status.textContent='Sparar…';
 let q=sb.from('zeus_installningar').update({varde:pa}).eq('nyckel','nodstopp');
 if(rad.updated_at)q=q.eq('updated_at',rad.updated_at);
 const {data,error}=await q.select('*');
 if(error||!Array.isArray(data)||data.length!==1||data[0].varde!==pa){
  const t='Ändringen kunde inte bekräftas. Uppdatera sidan och kontrollera läget före nytt försök.';
  if(status)status.textContent=t;else toast(t);
  return;
 }
 stoppSatt(data[0]);
 toast(pa?'Nödstopp aktiverat.':'Nödstoppet är släppt.');
 if(!aktuellRutt||aktuellRutt.id==='zeus')await vyZeusDrift();
}
// Stoppa Zeus i toppmenyn: samma skrivning och bekräftelse som kortet Nödstopp under Drift. Läget läses på nytt före varje
// tryck, så knappen kan aldrig släppa ett stopp som den inte har visat.
let stoppPa=null,stoppNr=0,stoppUpptagen=false;
function stoppVisa(text,pa){const k=$('stoppaZeus');if(k){k.textContent=text;k.classList?.toggle?.('pa',pa);}}
function stoppSatt(rad){
 stoppPa=rad.varde;stoppNr++;
 stoppVisa(stoppPa?'Zeus är stoppad. Starta igen':'Stoppa Zeus',stoppPa);
}
// Läget läses genom läsrytmen (09-lasrytm.js): högst en gång per minut, en läsning åt gången och glesare efter fel.
// Ett svar som är äldre än ett läge som redan visats kastas. Oläst läge sägs på knappen; den går att trycka på ändå,
// eftersom trycket läser om läget först.
async function stoppLas(){
 const nr=stoppNr;
 try{const rad=await lasNodstopp();if(nr===stoppNr)stoppSatt(rad);}
 catch(e){if(nr===stoppNr){stoppPa=null;stoppVisa('Stoppa Zeus (läget okänt)',false);}throw e;}
}
const STOPP_SLINGA=typeof lasSlinga==='function'?lasSlinga('stopp',60000,()=>$('app')?.hidden?undefined:stoppLas()):null;
async function stoppTryck(){
 if(stoppUpptagen)return;
 stoppUpptagen=true;
 const visat=stoppPa===true;
 try{
  const rad=await lasNodstopp();
  stoppSatt(rad);
  if(rad.varde!==visat){toast(rad.varde?'Zeus är redan stoppad.':'Zeus är redan igång.');return;}
  await satNodstopp(!rad.varde,rad);
 }catch{toast('Läget kunde inte läsas, så inget ändrades. Försök igen.');}
 finally{stoppUpptagen=false;}
}
// Ett anrop i taget: ett dubbelklick ger aldrig två mandat eller två skrivningar.
let automergeUpptagen=false;
async function automergeAnrop(knapp,fn){
 if(automergeUpptagen)return;
 automergeUpptagen=true;if(knapp)knapp.disabled=true;
 try{await fn();}finally{automergeUpptagen=false;if(knapp&&knapp.isConnected!==false)knapp.disabled=false;}
}
function automergeStatus(t){const s=$('automergeStatus');if(s)s.textContent=t;}
async function geAutomerge(knapp){
 const rader=driftData?.mandat?.data;
 if(!rader||automergeMandat(rader)||automergeUpptagen)return;
 // Ingen aktivering utan verifierad riskgräns: mandatet ska aldrig ges mot en gräns som är okänd.
 if(!automergeRiskKand(driftData)){automergeStatus('Riskgränsen kunde inte läsas. Inget mandat ges förrän den är känd.');return;}
 // Utan databasens klocka kan ett nyss givet mandat se ogiltigt ut; inget nytt ges då.
 if(serverNu()===null){automergeStatus('Databasens klocka kunde inte läsas. Inget mandat ges förrän mandatens giltighet kan prövas.');return;}
 const args={p:{...AUTOMERGE_MANDAT,atgarder:[...AUTOMERGE_MANDAT.atgarder],kontroller:[...AUTOMERGE_MANDAT.kontroller]}};
 if(!schemaCheck(DRIFT_V3.mandatArgs,args)){automergeStatus('Mandatet stämmer inte med kontraktet. Inget skickades.');return;}
 const risk=AUTOMERGE_RISK[driftData.maxRisk.data.varde];
 if(!confirm('Ge Zeus mandat att automerga? Zeus mergar då själv pull requests upp till riskgränsen ('+risk+') när CI är grön och kvalitetskvittot gäller exakt samma head. Kritisk risk mergas aldrig automatiskt. Mandatet gäller tills vidare, tills du återkallar det.'))return;
 await automergeAnrop(knapp,async()=>{
  automergeStatus('Skickar…');
  const {data,error}=await sb.rpc('zeus_mandat_satt',args);
  if(error||!schemaCheck(DRIFT_V3.mandatSvar,data)||!Number.isInteger(data.mandat_id)||data.mandat_id<1){automergeStatus('Mandatet kunde inte bekräftas. Uppdatera sidan och kontrollera läget före nytt försök.');return;}
  toast('Automerge-mandat #'+data.mandat_id+' är givet.');await vyZeusDrift();
 });
}
// Återkallar alla giltiga mandat som ger automerge, ett i taget, och läser sedan om läget. Automerge sägs vara
// av först när omläsningen visar att inget sådant mandat finns kvar; annars visas vilka som återstår.
async function aterkallaAutomerge(knapp){
 const alla=driftData?.mandat?.data?automergeMandatAlla(driftData.mandat.data):[];
 if(!alla.length||automergeUpptagen)return;
 const argsFor=id=>({p:{aterkalla:id,motivering:'Återkallat av Tobias i Kommandobryggan.'}});
 if(!alla.every(m=>schemaCheck(DRIFT_V3.mandatArgs,argsFor(m.id)))){automergeStatus('Återkallelsen stämmer inte med kontraktet. Inget skickades.');return;}
 const lista=alla.map(m=>'#'+m.id).join(', ');
 if(!confirm('Återkalla '+(alla.length>1?'alla '+alla.length+' automerge-mandat ('+lista+')':'automerge-mandat '+lista)+'? Rutinmandatet rörs inte. Läget läses om efteråt, och automerge är av först när inget automerge-mandat finns kvar.'))return;
 await automergeAnrop(knapp,async()=>{
  automergeStatus('Skickar…');
  const obekraftade=[];
  for(const m of alla){
   let ok=false;
   try{const {data,error}=await sb.rpc('zeus_mandat_satt',argsFor(m.id));ok=!error&&schemaCheck(DRIFT_V3.mandatSvar,data)&&data.aterkallat===m.id;}catch{ok=false;}
   if(!ok)obekraftade.push(m.id);
  }
  // Omläsning: det är databasens läge efteråt som avgör vad som sägs, inte svaren ovan.
  let kvar=null;
  try{const d=await lasTabell(sb.from('zeus_mandat').select('id,namn,atgarder,omfang,giltig_fran,giltig_till,aterkallad_at').is('aterkallad_at',null).order('id',{ascending:false}),'Mandaten');
   if(d.every(arMandat))kvar=automergeMandatAlla(d);}catch{kvar=null;}
  await vyZeusDrift();
  if(kvar===null){automergeStatus('Återkallelsen kunde inte bekräftas: läget gick inte att läsa om. Automerge kan fortfarande vara på. Uppdatera sidan och kontrollera.');return;}
  if(kvar.length){automergeStatus('Automerge är fortfarande på: '+kvar.map(m=>'#'+m.id).join(', ')+' finns kvar'+(obekraftade.length?' (återkallelsen av '+obekraftade.map(i=>'#'+i).join(', ')+' kunde inte bekräftas)':'')+'.');return;}
  toast('Automerge är av: inget automerge-mandat finns kvar.');
  automergeStatus('Automerge är av: inget automerge-mandat finns kvar.');
 });
}
// Samma skrivväg som nödstoppet: bara nyckeln, bara oförändrad rad, och klar först när databasen bekräftar värdet.
async function satAutomergeRisk(varde,knapp){
 const rad=driftData?.maxRisk?.data;
 if(!rad||!Object.hasOwn(AUTOMERGE_RISK,varde)||automergeUpptagen)return;
 if(varde===rad.varde){automergeStatus('Riskgränsen är redan '+AUTOMERGE_RISK[varde]+'.');return;}
 if(!confirm('Ändra riskgränsen för automerge till '+AUTOMERGE_RISK[varde]+'? Zeus mergar då själv upp till den nivån inom mandatet. Kritisk risk mergas aldrig automatiskt.'))return;
 await automergeAnrop(knapp,async()=>{
  automergeStatus('Sparar…');
  let q=sb.from('zeus_installningar').update({varde}).eq('nyckel','automerge.max_risk');
  if(rad.updated_at)q=q.eq('updated_at',rad.updated_at);
  const {data,error}=await q.select('*');
  if(error||!Array.isArray(data)||data.length!==1||data[0].varde!==varde){automergeStatus('Ändringen kunde inte bekräftas. Uppdatera sidan och kontrollera läget före nytt försök.');return;}
  toast('Riskgränsen för automerge är '+AUTOMERGE_RISK[varde]+'.');await vyZeusDrift();
 });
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
 if(e.target.closest?.('#stoppaZeus')){stoppTryck();return;}
 const t=e.target.closest?.('[data-nodstopp],[data-automerge],[data-worker],[data-felko],[data-schema]');if(!t||t.disabled)return;
 if(t.dataset.automerge==='ge')geAutomerge(t);
 else if(t.dataset.automerge==='aterkalla')aterkallaAutomerge(t);
 else if(t.dataset.automerge==='risk')satAutomergeRisk($('automergeRisk')?.value,t);
 else if(t.dataset.nodstopp)satNodstopp(t.dataset.nodstopp==='pa');
 else if(t.dataset.worker)satWorker(t.dataset.worker,t.dataset.pa==='ja');
 else if(t.dataset.felko)felkoAtgard(t.dataset.felko,t.dataset.atgard);
 else if(t.dataset.schema)satSchema(t.dataset.schema,t.dataset.pa==='ja');
});
document.addEventListener('submit',e=>{if(e.target?.id==='nyttSchema'){e.preventDefault();skapaSchema();}});
