// ---------- v3: Zeus · systemet → Inställningar ----------
// Hela inställningsregistret (contracts/installningar.json) grupperat efter område, även de
// inställningar som inte hade någon skärm i nuvarande sida, och ändringsloggen (zeus_installning_logg).
// Samma källor, regler och kontrakt som nuvarande sida (02-thin-ui.js: thinRead, rowScope, fieldSchema,
// fieldHtml, fieldValue, pkFilter, settingForm, saveSetting, removeLock, auditInScope, undoSetting).
// Varje tabell läses för sig och prövas mot sitt kontrakt; en tabell som inte kan läsas visas som okänd.
// Bara Zeus arbetsyta (slug zeus) kan ändras härifrån. Varje skrivning kräver confirm() och räknas klar
// först när databasen har returnerat den ändrade raden. Nycklar sparas under Växeln, beslut i Beslutskön.
const INST_REGISTER=@contract("installningar.json#installningar");
const INST_SCHEMAN={
 zeus_workspaces:@contract("views/zeus_workspaces.row.schema.json"),
 zeus_providers:@contract("views/zeus_providers.row.schema.json"),
 zeus_routing:@contract("views/zeus_routing.row.schema.json"),
 zeus_model_locks:@contract("views/zeus_model_locks.row.schema.json"),
 zeus_model_prices:@contract("views/zeus_model_prices.row.schema.json"),
 zeus_model_price_schedule:@contract("views/zeus_model_price_schedule.row.schema.json"),
 zeus_klasser:@contract("views/zeus_klasser.row.schema.json"),
 zeus_installningar:@contract("views/zeus_installningar.row.schema.json"),
 zeus_installning_logg:@contract("views/zeus_installning_logg.row.schema.json")
};
const INST_ANGRA_KONTRAKT={args:@contract("rpc/zeus_installning_angra.args.schema.json"),svar:@contract("rpc/zeus_installning_angra.response.schema.json")};
// Ångra är på som i nuvarande sida (UNDO_MIGRATION_READY): migration 039 står under i_drift i
// supabase/migrations/STATUS.json (driftsatt 2026-11-06). test-v3-installningar kräver att flaggan följer STATUS.json.
const INST_ANGRA_PA=true;
// Samma primärnycklar, fältnamn och schemafält som nuvarande sida; test-v3-installningar kräver att de är lika.
const INST_PK={zeus_workspaces:['id'],zeus_providers:['id'],zeus_routing:['id'],zeus_model_locks:['id'],zeus_model_prices:['provider','model'],zeus_model_price_schedule:['provider','model','giltig_fran'],zeus_klasser:['klass'],zeus_installningar:['nyckel'],agent_schedules:['id']};
const INST_FALT={name:'Namn',purpose:'Syfte',phase:'Fas',repo_url:'GitHub-adress',database_ref:'Databasreferens',site_url:'Webbadress',rules:'Regler',mandate:'Mandat',status:'Status',is_test:'Testarbetsyta',monthly_budget_sek:'Månadsbudget (kr)',tillatna_leverantorer:'Tillåtna leverantörer',vaxel_pa:'Modellvalet aktiverat',aktiv:'Aktiv',personuppgifter_ok:'Personuppgifter tillåtna',namn:'Namn',anteckning:'Anteckning',klass:'Uppgiftsklass',ordning:'Ordning',provider:'Leverantör',model:'Modell-id',verktyg:'Tillåtna verktyg',orsak:'Orsak till lås',giltig_till:'Gäller till (datum och tid)',tier:'Nivå',sek_per_mtok_in:'Inmatning: kr / miljon tokens',sek_per_mtok_out:'Svar: kr / miljon tokens',sek_per_mtok_cache_las:'Cacheläsning: kr / miljon tokens',sek_per_mtok_cache_skriv:'Cacheskrivning: kr / miljon tokens',lang_kontext_troskel:'Tröskel för långt underlag',lang_kontext_faktor:'Prisfaktor för långt underlag',kalla:'Priskälla',kontrollerad_den:'Pris kontrollerat datum',giltig_fran:'Gäller från (datum och tid)',beskrivning:'Beskrivning',max_tokens_tak:'Token-tak',varde:'Värde',goal:'Uppdrag',run_at:'Tid (Europe/Stockholm)',run_dow:'Veckodag (0–6, tomt = varje dag)',run_dom:'Dag i månaden (1–31, tomt = varje dag)',enabled:'Aktivt',budget_gated:'Budgetvillkor',requires_capability:'Krävd köragentförmåga',workspace_id:'Arbetsyta'};
const INST_SCHEMA_FALT={name:{type:'string'},goal:{type:'string'},run_at:{type:'string'},run_dow:{type:['integer','null']},run_dom:{type:['integer','null']},enabled:{type:'boolean'},budget_gated:{type:'boolean'},requires_capability:{type:['string','null']},workspace_id:{type:'string'}};
// kontext_tak_tokens (migration 146) finns i registret men inte i radkontraktet: heltal > 0 eller tomt.
const INST_EXTRA_FALT={kontext_tak_tokens:{type:['integer','null'],minimum:1}};
const INST_EXTRA_ETIKETT={kontext_tak_tokens:'Största underlag per anrop (tokens)'};
// Rubrikerna från nuvarande sida; övriga inställningar visar databasens beskrivning eller sitt id.
const INST_ETIKETT={"arbetsyta.mandat":"Mandat","arbetsyta.status":"Status / paus","arbetsyta.budget":"Arbetsytans budget (kr)","arbetsyta.beskrivning":"Beskrivning och kopplingar","arbetsyta.regler":"Projektregler","arbetsyta.test":"Testarbetsyta","nodstopp":"Globalt nödstopp","exekverare.omforsok":"Antal omförsök","exekverare.omforsok_forsta_s":"Väntetid före första omförsök","exekverare.las_s":"Låstid","exekverare.tillfalliga_fel":"Tillfälliga fel","arbetsyta.leverantorer":"Tillåtna leverantörer","leverantor.personuppgifter":"Personuppgifter per leverantör","leverantor.beskrivning":"Leverantörernas namn och anteckningar","leverantor.gemini_vertex_eu.region":"EU-region för Gemini","nyckel.rotera_efter_dagar":"Nyckelrotation (dagar)","leverantor.mistral.bas_url":"Mistral · API-adress","arbetsyta.vaxel":"Modeller på / av","leverantor.aktiv":"Leverantörer på / av","routning":"Routning per klass","modellas":"Modellås — ditt beslut","priser":"Grundpriser (kr per miljon tokens)","prisandringar":"Planerade prisändringar","klasser":"Uppgiftsklasser och token-tak","kaskad.underkannanden_fore_topp":"Underkännanden före toppmodell","vaxel.max_forsok":"Maximalt antal modellförsök","vaxel.timeout_s":"Svarstid för modeller (sekunder)","modellas.max_dagar":"Giltighet för modellås (dagar)","rekommendation.min_godkanda":"Minsta underlag för rekommendation","rekommendation.dagar":"Mätperiod för rekommendationer (dagar)","utskick.ore_per_mejl":"Kostnad per mejl (öre)","utskick.instantly_konton":"Avsändarkonton i Instantly","utskick.scb_bas_url":"SCB:s API-adress","projekt.uppdrag_budget_sek":"Budget per projektuppdrag (kr)","projekt.uppdrag_per_dygn":"Projektuppdrag per dygn","projekt.marknad_per_vecka":"Marknadsuppdrag per vecka","projekt.repo":"GitHub-repo för projekt","projekt.vercel_team":"Vercel-team","projekt.doman":"Projektdomän","granskning.bygge":"Oberoende granskning av leverans","granskning.projekt":"Oberoende granskning av projekt","granskning.annan_leverantor":"Annan leverantör som granskare","bygge.max_rattningar":"Max automatiska rättningar","projekt.max_underkanda":"Max underkända granskningar i rad","stripe.livelage":"Stripe-liveläge","godkannande.vanta_s":"Väntetid före parkering (sekunder)","godkannande.giltig_timmar":"Godkännande giltigt (timmar)","komponent.per_vecka":"Komponentuppdrag per vecka","komponent.uppdrag_budget_sek":"Budget per komponentuppdrag (kr)","komponent.licenser":"Tillåtna komponentlicenser","komponent.max_kb":"Max komponentstorlek (KB)","rad.tak_per_ide_sek":"Kostnadstak per idé och rond (kr)","scheman":"Scheman","nycklar":"Nycklar och kopplingar","beslutskon":"Beslutskön"};
// Ändras på en annan plats i v3; visas här men har inget formulär.
const INST_ANNANSTANS={nycklar:['#zeus/vaxeln','Nycklar sparas, byts och kontrolleras under Växeln och leverantörer. Värdet kan aldrig läsas tillbaka.'],beslutskon:['#beslut','Beslut fattas i Beslutskön. Ett beslut ångras med ett nytt beslut.'],nodstopp:['#zeus','Nödstoppet slås på och av under Läge och drift.']};
const INST_TABELLER=['zeus_workspaces','zeus_providers','zeus_routing','zeus_model_locks','zeus_model_prices','zeus_model_price_schedule','zeus_klasser','zeus_installningar','agent_schedules'];
const INST_NY_RAD=['zeus_model_locks','zeus_routing','zeus_model_price_schedule','agent_schedules'];
const INST_ARBETSYTA=['zeus_model_locks','agent_schedules'];
let instData=null;
// rowScope: arbetsytan bara om det är Zeus egen, modellås och scheman bara i Zeus arbetsyta.
function instOmfang(tabell,rad,wid){
 if(tabell==='zeus_workspaces')return !!wid&&rad.id===wid;
 if(INST_ARBETSYTA.includes(tabell))return !!wid&&rad.workspace_id===wid;
 return true;
}
// auditInScope: loggrader om andra arbetsytors arbetsyta, modellås och scheman visas inte.
function instLoggOmfang(r,wid){const v=r.efter||r.fore||{};return r.tabell==='zeus_workspaces'?v.id===wid:INST_ARBETSYTA.includes(r.tabell)?v.workspace_id===wid:true;}
async function instLasTabell(tabell,wid){
 if((tabell==='zeus_workspaces'||INST_ARBETSYTA.includes(tabell)||tabell==='zeus_installning_logg')&&!wid)throw new Error('Zeus arbetsyta kunde inte verifieras, så '+tabell+' kan inte avgränsas till Zeus');
 let q=sb.from(tabell).select('*');
 if(tabell==='zeus_workspaces')q=q.eq('slug','zeus');
 if(INST_ARBETSYTA.includes(tabell))q=q.eq('workspace_id',wid);
 if(tabell==='zeus_installning_logg')q=q.order('created_at',{ascending:false}).limit(100);
 const {data,error}=await q;
 if(error&&(error.code==='PGRST205'||error.code==='42P01'))throw new Error(tabell+' finns inte i databasen än');
 if(error||!Array.isArray(data))throw new Error(tabell+' kunde inte läsas');
 const schema=INST_SCHEMAN[tabell];
 if(schema?data.some(r=>!schemaCheck(schema,r)):!data.every(arSchema))throw new Error(tabell+': en rad följer inte kontraktet');
 return tabell==='zeus_installning_logg'?data.filter(r=>instLoggOmfang(r,wid)):data.filter(r=>instOmfang(tabell,r,wid));
}
async function lasInstallningar(){
 const [version,ws]=await Promise.all([
  las(async()=>{const {data,error}=await sb.rpc('zeus_contract_version');return !error&&schemaCheck(V3_NYCKEL.version,data)&&['nycklar','arbetsytor','vaxel','installningar'].every(k=>data[k]===2);}),
  las(async()=>{const {data,error}=await sb.from('zeus_workspaces').select('id').eq('slug','zeus');if(error||!Array.isArray(data)||data.length!==1||!NYCKEL_UUID.test(String(data[0].id)))throw new Error('Zeus arbetsyta kunde inte verifieras');return data[0].id;})
 ]);
 const wid=ws.data||null;
 const delar=await Promise.all([...INST_TABELLER,'zeus_installning_logg'].map(t=>las(()=>instLasTabell(t,wid))));
 const tabeller=Object.fromEntries(INST_TABELLER.map((t,i)=>[t,delar[i]]));
 return {klar:version.data===true&&!!wid,wid,wsFel:ws.fel||null,tabeller,logg:delar[INST_TABELLER.length]};
}
function instRader(item,d){
 const t=d.tabeller[item.kalla.tabell];if(!t||t.fel)return null;
 const rader=item.kalla.nyckel?t.data.filter(r=>r.nyckel===item.kalla.nyckel):t.data;
 return item.kalla.tabell==='zeus_routing'?[...rader].sort((a,b)=>String(a.klass).localeCompare(String(b.klass))||a.ordning-b.ordning):rader;
}
const instNyckel=(tabell,rad)=>rad.id||JSON.stringify((INST_PK[tabell]||[]).map(k=>rad[k]));
// fieldSchema
function instFaltSchema(tabell,kol,rad){
 if(tabell==='zeus_installningar'&&kol==='varde')return {type:rad.typ==='bool'?'boolean':rad.typ==='heltal'?'integer':'string',minimum:rad.min==null?undefined:Number(rad.min),maximum:rad.max==null?undefined:Number(rad.max),pattern:rad.monster||undefined};
 return INST_SCHEMAN[tabell]?.properties[kol]||INST_EXTRA_FALT[kol]||INST_SCHEMA_FALT[kol]||{type:'string'};
}
// fieldHtml
function instFalt(tabell,kol,rad,klar,wid){
 const s=instFaltSchema(tabell,kol,rad),v=rad[kol],typer=Array.isArray(s.type)?s.type:[s.type];
 const tomt=typer.includes('null'),attr='name="'+esc(kol)+'" data-column="'+esc(kol)+'"'+(klar?'':' disabled');
 let f;
 if(kol==='workspace_id')f='<input '+attr+' value="'+esc(wid)+'" readonly>';
 else if(s.enum)f='<select '+attr+'>'+s.enum.filter(x=>!NYCKEL_UTGANGNA.includes(x)||x===v).map(x=>'<option value="'+esc(x??'')+'"'+(x===v?' selected':'')+'>'+esc(x??'Alla klasser')+'</option>').join('')+'</select>';
 else if(typer.includes('boolean'))f='<select '+attr+'><option value="true"'+(v===true?' selected':'')+'>Ja</option><option value="false"'+(v===false?' selected':'')+'>Nej</option></select>';
 else if(typer.includes('array')&&s.items?.enum)f='<select '+attr+' multiple size="'+Math.min(s.items.enum.length,7)+'">'+s.items.enum.filter(x=>!NYCKEL_UTGANGNA.includes(x)||(v||[]).includes(x)).map(x=>'<option value="'+esc(x)+'"'+((v||[]).includes(x)?' selected':'')+'>'+esc(NYCKEL_LEVERANTORER[x]||x)+'</option>').join('')+'</select><small class="dampad">Välj en eller flera.</small>';
 else if(typer.includes('integer')||typer.includes('number'))f='<input '+attr+' type="number" step="'+(typer.includes('integer')?'1':'any')+'" value="'+esc(v??'')+'"'+(s.minimum!==undefined?' min="'+esc(s.minimum)+'"':'')+(s.maximum!==undefined?' max="'+esc(s.maximum)+'"':'')+'>';
 else f='<textarea '+attr+' rows="'+(['rules','purpose','goal','beskrivning'].includes(kol)?3:1)+'">'+esc(v??'')+'</textarea>';
 return '<label>'+esc(INST_FALT[kol]||INST_EXTRA_ETIKETT[kol]||kol)+f+(tomt?'<small class="dampad">Tomt = inget värde.</small>':'')+'</label>';
}
// fieldValue
function instFaltVarde(tabell,kol,rad,nod){
 const s=instFaltSchema(tabell,kol,rad),typer=Array.isArray(s.type)?s.type:[s.type],t=String(nod.value??'').trim();
 let v;
 if(s.enum)v=t===''&&s.enum.includes(null)?null:t;
 else if(typer.includes('array'))v=[...(nod.selectedOptions||[])].map(x=>x.value);
 else if(typer.includes('boolean'))v=t==='true';
 else if(t===''&&typer.includes('null'))v=null;
 else if(typer.includes('integer')||typer.includes('number')){if(t==='')throw new Error('Fyll i '+(INST_FALT[kol]||INST_EXTRA_ETIKETT[kol]||kol)+'.');v=Number(t);}
 else v=nod.value;
 if(!schemaCheck(s,v))throw new Error('Kontrollera '+(INST_FALT[kol]||INST_EXTRA_ETIKETT[kol]||kol)+'.');
 return v;
}
function instPkFilter(q,tabell,rad){for(const k of INST_PK[tabell]||[])q=q.eq(k,rad[k]);return q;}
// settingForm
function instFormular(item,rad,d,ny=false){
 const tabell=item.kalla.tabell,kol=item.kalla.nyckel?['varde']:item.kalla.kolumner;
 const falt=ny?[...new Set([...(INST_PK[tabell]||[]).filter(k=>k!=='id'),...kol])]:kol;
 return '<form class="formular inst-form" data-inst-form="'+esc(item.id)+'" data-inst-rad="'+esc(ny?'ny':instNyckel(tabell,rad))+'">'+falt.map(k=>instFalt(tabell,k,rad,d.klar,d.wid)).join('')
  +'<div class="rad"><button type="submit" class="primar"'+(d.klar?'':' disabled')+'>'+(ny?'Lägg till':item.id==='modellas'?'Besluta och spara lås':'Spara ändring')+'</button>'
  +(!ny&&tabell==='zeus_model_locks'?'<button type="button" class="farlig" data-inst-tabort="'+esc(rad.id)+'"'+(d.klar?'':' disabled')+'>Ta bort modellåset</button>':'')
  +'<span class="dampad" role="status"></span></div></form>';
}
function instRadTitel(tabell,rad){return tabell==='zeus_workspaces'?'zeus':rad.klass&&rad.ordning!==undefined?rad.klass+' · '+rad.ordning+' · '+rad.provider+' / '+rad.model:rad.klass||rad.nyckel||[rad.provider,rad.model,rad.giltig_fran].filter(Boolean).join(' / ')||rad.namn||rad.name||rad.id||'Rad';}
function instVisaVarde(rad){
 const v=rad.varde;
 return (v===true?'Ja':v===false?'Nej':v===null||v===''?'tomt':typeof v==='object'?JSON.stringify(v):String(v))+(rad.enhet&&v!==null&&typeof v!=='boolean'?' '+rad.enhet:'');
}
function instEtikett(item,rader){
 const beskrivning=item.kalla.nyckel&&rader?.[0]?.beskrivning;
 if(item.id==='trappa.steg5_sek'&&beskrivning==='Intäktstrappan steg 5, planens mål: nettovinst en hel kalendermånad.')
  return 'Board OS steg 5 · tröskel för styrelsens kvartalsförslag';
 return INST_ETIKETT[item.id]||beskrivning||item.id;
}
// Ett värde på själva raden: nyckelns varde, eller en tabellrad med en enda kolumn (arbetsyta.budget).
// Flera kolumner eller flera rader har inget enda värde och ska visa Öppna, inte se ut som en rubrik.
function instKortVarde(item,rader){
 if(!rader||rader.length!==1)return null;
 if(item.kalla.nyckel)return rader[0].varde===undefined?'tomt':instVisaVarde(rader[0]);
 const kol=item.kalla.kolumner||[];
 if(kol.length!==1)return null;
 const v=rader[0][kol[0]];
 if(v!==null&&typeof v==='object')return null;
 if(typeof v==='boolean')return v?'Ja':'Nej';
 if(v===null||v===undefined||v==='')return 'tomt';
 if(kol[0]==='monthly_budget_sek'||/_sek$/.test(kol[0]))return fkBelopp(v);
 return String(v);
}
function instSammanfattning(item,rader,kanAndra){
 const kort=instKortVarde(item,rader),namn='<span class="inst-namn">'+esc(instEtikett(item,rader))+'</span>';
 if(kort==null)return namn+'<span class="inst-oppna">Öppna <span aria-hidden="true">→</span></span>';
 return namn+'<span class="num inst-varde">'+esc(kort)+'</span>'+(kanAndra?'<button type="button" class="fk-lankknapp inst-andra" data-inst-andra="'+esc(item.id)+'">Ändra</button>':'');
}
function instPost(item,d){
 if(['sjalvbygge.budget_sek','sjalvbygge.pilot_budget_sek'].includes(item.id))return '<details class="inst" data-inst="'+esc(item.id)+'"><summary><span class="inst-namn">Historisk cellbudget</span><span class="inst-oppna">Öppna <span aria-hidden="true">→</span></span></summary><p>Detta tak används inte sedan migration 252. Zeus egen cell delar det gemensamma månadstaket. Aktuellt belopp finns under Ekonomi.</p></details>';
 const tabell=item.kalla.tabell,annan=INST_ANNANSTANS[item.id],rader=annan&&item.id!=='nodstopp'?null:instRader(item,d);
 const lasbar=!annan&&INST_PK[tabell]&&(item.kalla.nyckel||item.sites==='byggd');
 let h='<details class="inst" data-inst="'+esc(item.id)+'"><summary>'+instSammanfattning(item,rader,!!(lasbar&&rader?.length))
  +(item.sites==='att_bygga'?'<span class="chip zeus">Ny här</span>':'')+'</summary><div class="inst-kropp">';
 const beskr=[item.kalla.nyckel&&rader?.[0]?.beskrivning&&INST_ETIKETT[item.id]?rader[0].beskrivning:'',item.anmarkning||''].filter(Boolean);
 h+=beskr.map(t=>'<p>'+esc(t)+'</p>').join('');
 h+='<p class="dampad inst-kalla"><code>'+esc(item.id)+'</code> · '+esc(tabell||item.kalla.rpc||'')+(item.kalla.kolumner?' ('+esc(item.kalla.kolumner.join(', '))+')':'')+' · '+esc(item.status==='i_drift'?'i drift':item.status)+' · '+(item.angra?'kan ångras när Ångra är på':'ångras inte')+'</p>';
 if(annan)return h+'<p>'+esc(annan[1])+' <a href="'+esc(annan[0])+'">Öppna</a></p></div></details>';
 if(!lasbar)return h+'<p class="dampad">Har ingen skärm i Kommandobryggan än och ändras inte härifrån.</p></div></details>';
 const t=d.tabeller[tabell];
 if(!t||t.fel)return h+'<p class="tom" role="alert">'+esc(t?.fel||'Källan kunde inte läsas')+'. Inställningen visas inte och kan inte ändras just nu.</p></div></details>';
 if(!rader.length)h+='<p class="dampad">'+(item.kalla.nyckel?'Nyckeln finns inte i databasen än ('+esc(item.status)+').':'Inga rader registrerade.')+'</p>';
 else if(item.kalla.nyckel)h+=instFormular(item,rader[0],d);
 else h+=rader.map(r=>'<details class="inst-rad"><summary>'+esc(instRadTitel(tabell,r))+'</summary>'+instFormular(item,r,d)+'</details>').join('');
 if(INST_NY_RAD.includes(tabell)&&d.wid)h+='<details class="inst-rad"><summary>Lägg till</summary>'+instFormular(item,{workspace_id:d.wid},d,true)+'</details>';
 return h+'</div></details>';
}
function ritaInstLogg(d){
 if(d.logg.fel)return kortFel('Ändringslogg',d.logg.fel,'instLogg');
 const r=d.logg.data,angrade=new Set(r.filter(x=>x.angrar).map(x=>x.angrar));
 return '<section class="kort" id="instLogg"><h2>Ändringslogg · '+r.length+'</h2><p class="dampad">De senaste 100 ändringarna av inställningar, med före- och eftervärde. '+(INST_ANGRA_PA?'Ångra återställer hela transaktionen om inget ändrats sedan dess.':'Ångra är avstängd tills migration 039 är i drift.')+' Nyckelvärden loggas aldrig här.</p>'
  +(r.length?tabell('Ändringslogg',['Vem · när','Inställning','Före → efter','Transaktion','Ångra'],r.map(x=>[esc(x.aktor)+'<br><span class="dampad">'+esc(tid(x.created_at))+'</span>',esc(x.tabell)+'<br><span class="dampad">'+esc((x.andrade_falt||[]).join(', ')||x.handling)+'</span>',
    '<details><summary>Visa ändring</summary><pre class="inst-json">'+esc(JSON.stringify(x.fore,null,2))+'</pre><pre class="inst-json">'+esc(JSON.stringify(x.efter,null,2))+'</pre></details>',esc(x.transaktion),
    angrade.has(x.id)?'Ångrad':x.angrar?'<span class="dampad">Ångring</span>':INST_ANGRA_PA&&d.klar?'<button type="button" data-inst-angra="'+esc(x.id)+'">Ångra hela ändringen</button>':'<span class="dampad">Avstängd</span>'])):'<p class="dampad">Inga ändringar loggade.</p>')
  +'<p class="dampad" role="status" id="instLoggStatus"></p></section>';
}
function ritaInstRegister(d){
 const omraden=[];
 for(const item of INST_REGISTER){let o=omraden.find(x=>x.namn===item.omrade);if(!o)omraden.push(o={namn:item.omrade,poster:[]});o.poster.push(item);}
 const nya=INST_REGISTER.filter(i=>i.sites==='att_bygga').length;
 let h='<section class="kort"><h2>Inställningsregistret</h2><p>'+INST_REGISTER.length+' styrande inställningar i '+omraden.length+' områden. '+nya+' av dem hade ingen skärm i nuvarande sida och är märkta <span class="chip zeus">Ny här</span>.</p>'
  +'<div class="rad"><span class="chip '+(d.klar?'projekt':'fel')+'">'+(d.klar?'✓ Ansluten':'✕ Redigering avstängd')+'</span><span class="dampad">'+(d.klar?'Dina ändringar gäller direkt och loggas. '+(INST_ANGRA_PA?'':'Ångra är tills vidare avstängd.'):(d.wsFel?esc(d.wsFel)+'. ':'')+'Databasens kontraktsversion kunde inte verifieras. Tillgängliga värden visas men kan inte ändras.')+'</span></div>'
  +'<p class="dampad">Bara Zeus egen arbetsyta kan ändras här. Projektgrindarna (granskning, bygge, projekt) gäller alla projekt. Nycklar sparas under <a href="#zeus/vaxeln">Växeln och leverantörer</a> och beslut fattas i <a href="#beslut">Beslutskön</a>.</p></section>';
 for(const o of omraden){
  h+='<section class="kort inst-omrade"><h2>'+esc(o.namn.charAt(0).toUpperCase()+o.namn.slice(1))+' · '+o.poster.length+'</h2>'
   +(o.namn==='utskick'?'<p class="dampad">Avsändarkonton ska använda utskicksdomänen. SCB-adressen fylls i när du fått åtkomst.</p>':'')
   +o.poster.map(i=>instPost(i,d)).join('')+'</section>';
 }
 return h+ritaInstLogg(d);
}
function ritaInstallningar(d){return fkInstallningar(d);}
async function vyZeusInstallningar(fokuserad=document.activeElement){
 const tillstand=vyTillstandTa(),rad=fokuserad?.closest?.('[data-inst]'),form=fokuserad?.closest?.('[data-inst-form]');
 const oppna=[...($('vy').querySelectorAll?.('details[open][data-inst]')||[])].map(x=>x.dataset.inst);
 const fokus=rad?{id:rad.dataset.inst,rad:form?.dataset.instRad,kol:fokuserad.dataset?.column,submit:fokuserad.matches?.('button[type="submit"]')}:null;
 const loggFokus=fokuserad?.closest?.('#instLogg')?fokuserad.dataset?.instAngra:null;
 // K9: funktionsbeställningarna läses parallellt så sökningen (#1149) hittar dem.
 const fbLasning=typeof fbLas==='function'?fbLas().catch(()=>{}):null;
 instData=await lasInstallningar();
 instData.pengar=await fkLasPengar();
 await fbLasning;
 $('vy').innerHTML=ritaInstallningar(instData);
 fkInstFiltrera(fkInstSokOrd);
 for(const detalj of $('vy').querySelectorAll?.('[data-inst]')||[])if(oppna.includes(detalj.dataset.inst))detalj.open=true;
 vyTillstandSatt(tillstand);
 if(fokus){
  const nyRad=[...($('vy').querySelectorAll?.('[data-inst]')||[])].find(x=>x.dataset.inst===fokus.id);
  const nyForm=[...(nyRad?.querySelectorAll?.('[data-inst-form]')||[])].find(x=>x.dataset.instRad===fokus.rad);
  const mal=fokus.kol?[...(nyForm?.querySelectorAll?.('[data-column]')||[])].find(x=>x.dataset.column===fokus.kol):fokus.submit?nyForm?.querySelector?.('button[type="submit"]'):null;
  (mal||nyRad?.querySelector?.('summary'))?.focus?.({preventScroll:true});
 }else if(loggFokus){
  const mal=[...($('instLogg')?.querySelectorAll?.('[data-inst-angra]')||[])].find(x=>x.dataset.instAngra===loggFokus)||$('instLogg')?.querySelector?.('h2');
  if(mal?.tagName==='H2')mal.setAttribute('tabindex','-1');
  mal?.focus?.({preventScroll:true});
 }
}
// ---------- skrivningar: saveSetting, removeLock och undoSetting ----------
async function instSpara(form){
 const d=instData,status=form.querySelector('[role="status"]'),knapp=form.querySelector('button[type="submit"]');
 const meddela=t=>{if(status)status.textContent=t;};
 const item=INST_REGISTER.find(i=>i.id===form.dataset.instForm);
 if(!d||!item||form.dataset.upptagen)return false;
 if(!d.klar){meddela('Redigering är avstängd: anslutningen kunde inte verifieras.');return false;}
 const tabell=item.kalla.tabell,ny=form.dataset.instRad==='ny';
 const rader=instRader(item,d),rad=ny?{workspace_id:d.wid}:rader?.find(r=>instNyckel(tabell,r)===form.dataset.instRad);
 if(!rad||INST_ANNANSTANS[item.id]||!INST_PK[tabell]||ny&&!INST_NY_RAD.includes(tabell)){meddela('Raden finns inte längre. Uppdatera sidan.');return false;}
 let patch;
 try{
  if(!instOmfang(tabell,rad,d.wid))throw new Error('Endast zeus är öppet för ändring.');
  patch={};for(const nod of form.querySelectorAll('[data-column]'))patch[nod.dataset.column]=instFaltVarde(tabell,nod.dataset.column,rad,nod);
  if(!item.kalla.nyckel&&Object.keys(patch).some(k=>!(item.kalla.kolumner.includes(k)||ny&&(INST_PK[tabell]||[]).includes(k))))throw new Error('Formuläret har oväntade fält. Uppdatera sidan.');
  if(item.kalla.nyckel&&Object.keys(patch).join()!=='varde')throw new Error('Formuläret har oväntade fält. Uppdatera sidan.');
  if(tabell==='zeus_model_locks'){
   const till=new Date(patch.giltig_till).getTime(),nu=Date.now();
   if(!Number.isFinite(till)||till<=nu||till>nu+30*86400000)throw new Error('Välj en sluttid inom 30 dagar, enligt Tobias beslut.');
   if(!String(patch.orsak||'').trim())throw new Error('Ange orsaken till ditt modellås.');
  }
  if(tabell==='zeus_installningar'&&rad.nyckel==='modellas.max_dagar'&&patch.varde>30)throw new Error('Spec 0.9 tillåter högst 30 dagar.');
  if(INST_ARBETSYTA.includes(tabell))patch.workspace_id=d.wid;
  if(ny&&['zeus_model_locks','zeus_routing','agent_schedules'].includes(tabell))patch.id=crypto.randomUUID();
 }catch(e){meddela(e.message||'Kontrollera fälten.');return false;}
 const namn=instEtikett(item,rader)+(ny?'':' · '+instRadTitel(tabell,rad));
 if(!confirm((ny?'Lägga till en rad i ':item.id==='modellas'?'Besluta modellåset ':'Spara ändringen av ')+namn+'? Den gäller direkt och loggas i ändringsloggen.'+(INST_ANGRA_PA?'':' Ångra är avstängd.')))return false;
 form.dataset.upptagen='1';if(knapp)knapp.disabled=true;meddela('Sparar…');
 try{
  let q=ny?sb.from(tabell).insert(patch):instPkFilter(sb.from(tabell).update(patch),tabell,rad);
  if(!ny){
   if(rad.updated_at)q=q.eq('updated_at',rad.updated_at);
   else for(const k of Object.keys(patch))if(rad[k]===null)q=q.is(k,null);else if(typeof rad[k]!=='object'&&rad[k]!==undefined)q=q.eq(k,rad[k]);
  }
  const {data,error}=await q.select('*');
  if(error){meddela('Databasen avvisade ändringen. Ingen bekräftelse. Uppdatera och kontrollera loggen.');return false;}
  const fel=!Array.isArray(data)||data.length!==1||(ny?patch.id&&data[0].id!==patch.id:(INST_PK[tabell]||[]).some(k=>!Object.hasOwn(patch,k)&&String(data[0][k])!==String(rad[k])));
  if(fel){meddela('Raden har ändrats eller åtkomst saknas. Uppdatera före nytt försök.');return false;}
  toast(INST_ANGRA_PA?'Sparad och loggad. Ångra finns i ändringsloggen.':'Sparad och loggad. Ångra väntar på migration 039.');
  delete form.dataset.upptagen;await vyZeusInstallningar(knapp);return true;
 }catch{meddela('Ändringen kunde inte bekräftas. Uppdatera sidan och kontrollera loggen före nytt försök.');return false;}
 finally{delete form.dataset.upptagen;if(knapp&&knapp.isConnected!==false)knapp.disabled=!instData?.klar;}
}
async function instTaBortLas(id,fokuserad=document.activeElement){
 const d=instData,rad=d?.tabeller.zeus_model_locks?.data?.find(r=>r.id===id);
 if(!d?.klar||!rad||!instOmfang('zeus_model_locks',rad,d.wid))return false;
 if(!confirm('Ta bort modellåset för '+rad.provider+' / '+rad.model+'? Ändringen loggas.'+(INST_ANGRA_PA?'':' Ångra är avstängd.')))return false;
 const {data,error}=await sb.from('zeus_model_locks').delete().eq('id',rad.id).eq('workspace_id',d.wid).eq('giltig_till',rad.giltig_till).select('id');
 if(error||!Array.isArray(data)||data.length!==1||data[0].id!==rad.id){toast('Låset kunde inte tas bort eller har ändrats. Uppdatera och kontrollera loggen.');return false;}
 toast('Modellåset är borttaget och loggat.');await vyZeusInstallningar(fokuserad);return true;
}
async function instAngra(id,fokuserad=document.activeElement){
 const d=instData,rad=d?.logg?.data?.find(r=>r.id===id),args={p_logg_id:id},s=$('instLoggStatus');
 if(!INST_ANGRA_PA||!d?.klar||!rad||!schemaCheck(INST_ANGRA_KONTRAKT.args,args))return false;
 if(!confirm('Ångra alla ändringar i transaktion '+rad.transaktion+'? Databasen kontrollerar om något har ändrats sedan dess.'))return false;
 const {data,error}=await sb.rpc('zeus_installning_angra',args);
 if(error||!schemaCheck(INST_ANGRA_KONTRAKT.svar,data)){if(s)s.textContent='Ångra avvisades eller kunde inte bekräftas. Ändringen kan redan vara ångrad eller ha ändrats igen. Uppdatera loggen.';return false;}
 toast('Ångrat: '+data.andringar+' ändringar i samma transaktion.');await vyZeusInstallningar(fokuserad);return true;
}
document.addEventListener('click',e=>{
 const t=e.target.closest?.('[data-inst-tabort],[data-inst-angra]');if(!t||t.disabled)return;
 if(t.dataset.instTabort)instTaBortLas(t.dataset.instTabort);else instAngra(t.dataset.instAngra);
});
document.addEventListener('submit',e=>{const f=e.target?.closest?.('form[data-inst-form]');if(f){e.preventDefault();instSpara(f);}});
