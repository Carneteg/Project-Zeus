// ---------- Keys: write-only Vault adapter ----------
const RPC_SCHEMAS ={"zeus_routing_satt_forst.args.schema":@contract("rpc/zeus_routing_satt_forst.args.schema.json"),"zeus_bygguppdrag_skapa.response.schema":@contract("rpc/zeus_bygguppdrag_skapa.response.schema.json"),"zeus_bygguppdrag_skapa.args.schema":@contract("rpc/zeus_bygguppdrag_skapa.args.schema.json"),"zeus_routing_satt_forst.response.schema":@contract("rpc/zeus_routing_satt_forst.response.schema.json"),"zeus_save_workspace_secret.response.schema":@contract("rpc/zeus_save_workspace_secret.response.schema.json"),"zeus_save_workspace_secret.args.schema":@contract("rpc/zeus_save_workspace_secret.args.schema.json"),"zeus_installning_angra.args.schema":@contract("rpc/zeus_installning_angra.args.schema.json"),"zeus_key_ui_state.response.schema":@contract("rpc/zeus_key_ui_state.response.schema.json"),"zeus_installning_angra.response.schema":@contract("rpc/zeus_installning_angra.response.schema.json"),"zeus_contract_version.response.schema":@contract("rpc/zeus_contract_version.response.schema.json"),"zeus_felko_atgard.args.schema":@contract("rpc/zeus_felko_atgard.args.schema.json"),"zeus_felko_atgard.response.schema":@contract("rpc/zeus_felko_atgard.response.schema.json"),"zeus_bestallning_skapa.args.schema":@contract("rpc/zeus_bestallning_skapa.args.schema.json"),"zeus_bestallning_skapa.response.schema":@contract("rpc/zeus_bestallning_skapa.response.schema.json"),"zeus_bestallning_andra.args.schema":@contract("rpc/zeus_bestallning_andra.args.schema.json"),"zeus_bestallning_andra.response.schema":@contract("rpc/zeus_bestallning_andra.response.schema.json"),"zeus_bestallning_stoppa.args.schema":@contract("rpc/zeus_bestallning_stoppa.args.schema.json"),"zeus_bestallning_stoppa.response.schema":@contract("rpc/zeus_bestallning_stoppa.response.schema.json"),"zeus_eskalering_svara.args.schema":@contract("rpc/zeus_eskalering_svara.args.schema.json"),"zeus_eskalering_svara.response.schema":@contract("rpc/zeus_eskalering_svara.response.schema.json"),"zeus_bygg_godkann.args.schema":@contract("rpc/zeus_bygg_godkann.args.schema.json"),"zeus_bygg_godkann.response.schema":@contract("rpc/zeus_bygg_godkann.response.schema.json"),"zeus_bygg_aterkalla.args.schema":@contract("rpc/zeus_bygg_aterkalla.args.schema.json"),"zeus_bygg_aterkalla.response.schema":@contract("rpc/zeus_bygg_aterkalla.response.schema.json"),"zeus_bygg_starta.args.schema":@contract("rpc/zeus_bygg_starta.args.schema.json"),"zeus_bygg_starta.response.schema":@contract("rpc/zeus_bygg_starta.response.schema.json"),"zeus_leveransrapport_nu.response.schema":@contract("rpc/zeus_leveransrapport_nu.response.schema.json")};
const KEY_CHECK_SCHEMAS = {"request":@contract("nyckelkontroll/request.schema.json"),"response":@contract("nyckelkontroll/response.schema.json")};
const KEY_PROVIDERS ={"anthropic":"Anthropic (Claude)","openai":"OpenAI (GPT)","gemini_aistudio":"Google Gemini (AI Studio)","gemini_vertex_eu":"Google Gemini (Vertex AI, EU)","moonshot":"Moonshot (Kimi K3)","deepinfra":"DeepInfra (Kimi K3)","nebius":"Nebius Token Factory (Kimi K3, EU)","mistral":"Mistral (EU)","jev":"Jev (TypeSafe AI)","deepseek":"DeepSeek (V4.1 Flash)","xiaomi_mimo":"Xiaomi MiMo (V2.6-Pro)","composio":"Composio","stripe":"Stripe","github":"GitHub-token","supabase":"Supabase","instantly":"Instantly (utskick)","vercel":"Vercel","glasser":"Glasser (marknadsdata)","qodo":"Qodo (testarbetare, pilot)","other":"Annan hemlighet"};
const KEY_STATUSES = {working:"Fungerar",invalid:"Fel nyckel",exhausted:"Saldo slut",checking:"Kontrolleras",pending_budget:"Väntar på budget",unknown:"Okänd status"};
const KEY_MODEL_PROVIDERS=RPC_SCHEMAS['zeus_key_ui_state.response.schema'].properties.providers.items.properties.id.enum;
KEY_PROVIDERS.vercel='Vercel (publicering)';
const KEY_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const KEY_SERVICE_PROVIDERS=['github','supabase','vercel','stripe','instantly','composio','glasser','qodo'];
const KEY_SERVICE_LABELS={github:'GitHub',supabase:'Supabase',vercel:'Vercel',stripe:'Stripe',instantly:'Instantly',composio:'Composio',glasser:'Glasser',qodo:'Qodo'};
const KEY_SERVICE_HINTS={github:'Kod, issues och leveranser till Zeus-repot.',supabase:'Databas, Vault och Edge Functions.',vercel:'Publicering och projektkopplingar.',stripe:'Betalningar och verifierade intäkter.',instantly:'Utskick och svarshantering.',composio:'Externa verktyg när ett uppdrag kräver dem.',glasser:'Marknadsdata med pris före köp (pilot, 117). Inget köps förrän dygnstaket är satt.',deepseek:'Billig arbetare för stora volymer och asynkrona jobb: klassa, sammanfatta, skriva, koda-liten. Utanför EU tillåtet. Kunddata och personuppgifter tillåtna (Tobias 2026-11-06: "inga begränsningar", 241); aldrig nycklar och aldrig las-stor.',xiaomi_mimo:'Komplexa uppgifter och stor kontext: koda-stor och granskning av en annan leverantörs bygge. Utanför EU tillåtet. Kunddata och personuppgifter tillåtna (Tobias 2026-11-06: "inga begränsningar", 241); aldrig nycklar och aldrig las-stor.',qodo:'Testarbetare (pilot, 5 byggordrar): skriver tester som en egen commit som granskaren ser. Mergar aldrig och anropar inga modeller åt Zeus.'};
const KEY_UI_STATE_SCHEMA=(()=>{const s=JSON.parse(JSON.stringify(RPC_SCHEMAS['zeus_key_ui_state.response.schema']));const e=s.properties.keys.items.properties.provider.enum;if(!e.includes('vercel'))e.push('vercel');return s;})();
const KEY_SAVE_SCHEMA=(()=>{const s=JSON.parse(JSON.stringify(RPC_SCHEMAS['zeus_save_workspace_secret.args.schema']));if(!s.properties.p_provider.enum.includes('vercel'))s.properties.p_provider.enum.push('vercel');return s;})();
let keyReady=false,keyBusy=false,keyChecking=false,keyLoading=false,keyLoadedAt=0,keyGeneration=0,keyState=null;
// Schemas are copied from contracts/ and checked byte-semantically by client tests.
function schemaCheck(s,v) {
  if (s.const!==undefined && v!==s.const) return false;
  if (s.enum && !s.enum.includes(v)) return false;
  if(s.type) {
    const t=Array.isArray(s.type)?s.type:[s.type];
    if(!t.some(x=>x==='null'?v===null:x==='array'?Array.isArray(v):x==='object'?v!==null&&typeof v==='object'&&!Array.isArray(v):x==='integer'?Number.isInteger(v):x==='number'?typeof v==='number'&&Number.isFinite(v):typeof v===x))return false;
  }
  if(typeof v==='string' && ((s.minLength!==undefined&&[...v].length<s.minLength)||(s.maxLength!==undefined&&[...v].length>s.maxLength)||(s.pattern&&!new RegExp(s.pattern).test(v))))return false;
  if(typeof v==='number' && ((s.minimum!==undefined&&v<s.minimum)||(s.maximum!==undefined&&v>s.maximum)))return false;
  if(Array.isArray(v) && ((s.minItems!==undefined&&v.length<s.minItems)||(s.maxItems!==undefined&&v.length>s.maxItems)||(s.uniqueItems&&new Set(v.map(x=>JSON.stringify(x))).size!==v.length)||v.some(x=>s.items&&!schemaCheck(s.items,x))))return false;
  if(v!==null&&typeof v==='object'&&!Array.isArray(v)) {
    if((s.required||[]).some(k=>!Object.hasOwn(v,k)))return false;
    if(Object.entries(v).some(([k,x])=>s.properties?.[k]?!schemaCheck(s.properties[k],x):s.additionalProperties===false))return false;
  }
  return true;
}
function keyMessage(text){$("keyMessage").textContent=text;}
function keyStatusFor(provider){
  const rows=(keyState?.keys||[]).filter(k=>k.provider===provider);
  if(!rows.length)return {state:'missing',label:'Saknas',detail:'Ingen nyckel eller hemlighet är sparad.'};
  if(provider==='jev'&&rows.some(k=>k.status==='working'))return {state:'verified',label:'Nyckel verifierad',detail:'Modellistan är verifierad. Jev är en separat beslutstjänst; detta visar inte att den är aktiv i modellvalet.'};
  if(rows.some(k=>k.status==='working'))return {state:'online',label:'Online',detail:'Verifierad av Zeus'+(rows.length>1?' · '+rows.length+' kopplingar':'')+'.'};
  const row=rows.find(k=>k.status&&k.status!=='checking')||rows[0];
  const state=row.status==='checking'?'pending':'problem';
  const labels={invalid:'Fel nyckel',exhausted:'Saldo slut',pending_budget:'Väntar på budget',unknown:'Okänd status',checking:'Kontrolleras'};
  return {state,id:row.id,status:row.status,label:labels[row.status]||'Åtgärd krävs',detail:row.checked_at?'Senast kontrollerad '+new Date(row.checked_at).toLocaleString('sv-SE')+'.':'Kontroll ej bekräftad.'};
}
function keyStatusRow(provider){
  const status=keyStatusFor(provider), label=KEY_PROVIDERS[provider]||KEY_SERVICE_LABELS[provider]||provider;
  // Okänd eller pågående status är inte ett fel på nyckeln: erbjud en kontroll, inte ett byte.
  const kontroll=status.id&&['unknown','checking','pending_budget'].includes(status.status);
  const action=['online','verified'].includes(status.state)?'Byt nyckel':status.state==='missing'?'Lägg till':'Ersätt nyckel';
  return `<div class="key-status-row"><div class="key-status-copy"><strong>${esc(label)}</strong><small>${esc(KEY_SERVICE_HINTS[provider]||'Modellalternativ i växeln.')}</small></div><div class="key-status-actions"><span class="key-status-label ${status.state}">${esc(status.label)}</span>${['online','verified'].includes(status.state)?'<small class="muted">'+esc(status.detail)+'</small>':kontroll?'<button type="button" data-key-check="'+esc(status.id)+'">Kontrollera</button>':'<button type="button" data-key-add="'+esc(provider)+'">'+action+'</button>'}</div></div>`;
}
function renderKeyOverview(){
  const overview=$("keyOverview");
  if(!overview||!keyState){if(overview)overview.hidden=true;return;}
  overview.hidden=false;
  const providers=[...KEY_MODEL_PROVIDERS,...KEY_SERVICE_PROVIDERS];
  const statuses=providers.map(keyStatusFor);
  const online=statuses.filter(s=>s.state==='online').length;
  const missing=statuses.filter(s=>s.state==='missing').length;
  const problem=statuses.filter(s=>s.state==='problem'||s.state==='pending').length;
  const modelOnline=KEY_MODEL_PROVIDERS.some(p=>keyStatusFor(p).state==='online');
  const coreMissing=KEY_SERVICE_PROVIDERS.filter(p=>['github','supabase'].includes(p)&&keyStatusFor(p).state!=='online').length;
  const overall=coreMissing||!modelOnline?(problem?'problem':'missing'):(problem?'problem':'online');
  const overallLabel=overall==='online'?'Online':overall==='missing'?'Uppgifter saknas':'Åtgärd krävs';
  const badge=$("keyOverallBadge");badge.className='key-status-badge '+overall;badge.textContent=overallLabel;
  $("keySummary").innerHTML=`<div class="key-summary-card online"><b>${online}</b><span>Online och verifierade</span></div><div class="key-summary-card missing"><b>${missing}</b><span>Saknar uppgift</span></div><div class="key-summary-card problem"><b>${problem}</b><span>Fel eller okänd status</span></div>`;
  $("keyIntegrationStatus").innerHTML=`<section class="key-status-section"><h4>Kärnkopplingar</h4>${['github','supabase'].map(keyStatusRow).join('')}</section><section class="key-status-section"><h4>Modellalternativ</h4>${KEY_MODEL_PROVIDERS.map(keyStatusRow).join('')}</section><section class="key-status-section"><h4>Övriga tjänster</h4>${KEY_SERVICE_PROVIDERS.filter(p=>!['github','supabase'].includes(p)).map(keyStatusRow).join('')}</section>`;
}
$("keyIntegrationStatus").onclick=event=>{const check=event.target.closest?.('[data-key-check]');if(check){if(!keyBusy&&!keyChecking)checkKeys(check.dataset.keyCheck);return;}const button=event.target.closest?.('[data-key-add]');if(!button||!keyState)return;const provider=button.dataset.keyAdd;$("keyProvider").value=provider;keyProviderChanged();$("keyProvider").scrollIntoView({behavior:'smooth',block:'center'});$("keyLabel").focus();};
function clearKeyForm(){$("keyValue").value="";$('keyJson').value="";}
function keyLocked(locked){
  keyReady=!locked;
  ["keyProvider","keyLabel","keyValue","keyJson","keySave"].forEach(id=>{$(id).disabled=locked||keyBusy||keyChecking;});
  $("keyWorkspaces").querySelectorAll("input").forEach(input=>{input.disabled=locked||keyBusy||keyChecking||input.dataset?.allowed==='false';});
}
function resetKeys(){++keyGeneration;keyChecking=false;keyLoadedAt=0;keyState=null;clearKeyForm();keyLocked(true);$("keyOverview").hidden=true;["keyList","keyAudit","keyWorkspaces"].forEach(id=>{$(id).innerHTML="";});}
function cleanKeyState(data,wid){
  if(!schemaCheck(KEY_UI_STATE_SCHEMA,data))throw new Error('contract');
  // Additional properties are refused by the schema before any rendering.
  if(data.workspaces.some(w=>!KEY_UUID.test(w.id))||data.keys.some(k=>!KEY_UUID.test(k.id)||!data.workspaces.some(w=>w.id===k.workspace_id)))throw new Error('metadata');
  const workspaces=data.workspaces.filter(w=>w.id===wid);
  const names=new Set(workspaces.map(w=>w.name));
  return {providers:data.providers,workspaces,keys:data.keys.filter(k=>k.workspace_id===wid),audit:data.audit.filter(a=>names.has(a.workspace_name))};
}
function keyProviderChanged(){
  clearKeyForm();
  const vertex=$("keyProvider").value==='gemini_vertex_eu';
  $("keyValue").classList.toggle('hidden',vertex);$("keyJson").classList.toggle('hidden',!vertex);$("keyJsonLabel").classList.toggle('hidden',!vertex);
  $("keyFormat").textContent=vertex?'Servicekonto: type=service_account, project_id, client_email, private_key och private_key_id. Endast de sista fyra tecknen i private_key_id visas efter sparande. EU-regionen ändras nedan.':'API-nyckel eller annan hemlighet. Värdet töms när du sparar. Jev kontrolleras mot TypeSafes modellista; betalda beslut kräver separat aktivering.';
  renderKeyWorkspaces();
}
function renderKeyWorkspaces(){
  if(!keyState)return;
  const provider=$("keyProvider").value;
  const p=keyState.providers.find(p=>p.id===provider);
  const selected=new Set([...$("keyWorkspaces").querySelectorAll('input:checked')].map(x=>x.value));
  $("keyWorkspaces").innerHTML=keyState.workspaces.map(w=>{
    const allowed=!KEY_MODEL_PROVIDERS.includes(provider)||!!p&&p.active&&w.allowed_providers.includes(provider);
    return `<label class="key-workspace"><input type="checkbox" value="${esc(w.id)}" data-allowed="${allowed}" ${allowed&&(selected.has(w.id)||keyState.workspaces.length===1)?'checked':''} ${!allowed||keyBusy||!keyReady?'disabled':''}><span><b>${esc(w.name)}</b> · ${esc(w.monthly_budget_sek)} kr/mån${allowed?'':' — leverantören är inte tillåten eller är avstängd'}</span></label>`;
  }).join('');
}
function renderKeyState(state){
  keyState=state;
  const previous=$("keyProvider").value;
  $("keyProvider").innerHTML=Object.entries(KEY_PROVIDERS).map(([id,label])=>{
    const p=state.providers.find(p=>p.id===id);
    const disabled=KEY_MODEL_PROVIDERS.includes(id)&&(!p||!p.active||!state.workspaces.some(w=>w.allowed_providers.includes(id)));
    return `<option value="${id}" ${disabled?'disabled':''}>${esc(p?.name||label)}${disabled?' — inte tillåten':''}</option>`;
  }).join('');
  const allowed=id=>{const p=state.providers.find(p=>p.id===id);return (!KEY_MODEL_PROVIDERS.includes(id)||!!p&&p.active&&state.workspaces.some(w=>w.allowed_providers.includes(id)));};
  $("keyProvider").value=allowed(previous)?previous:Object.keys(KEY_PROVIDERS).find(allowed)||'other';
  if($("keyProvider").value!==previous)keyProviderChanged();
  keyLocked(!state.workspaces.length);renderKeyWorkspaces();
  const names=new Map(state.workspaces.map(w=>[w.id,w.name]));
  const grupper=new Map();for(const k of state.keys){if(!grupper.has(k.provider))grupper.set(k.provider,[]);grupper.get(k.provider).push(k);}
  $("keyList").innerHTML=state.keys.length?'<div class="ux-kopplingar">'+[...grupper].map(([prov,rows])=>{const dubbletter=rows.length-new Set(rows.map(k=>k.label)).size;return `<article class="ux-koppling"><h4>${esc(KEY_PROVIDERS[prov])}</h4>${dubbletter?'<p class="ux-varning">'+uxIkon('vantar_dig')+' '+(dubbletter+1)+' kopplingar har samma namn. Ingen raderas automatiskt; kontrollera vilken som används.</p>':''}<ul>${rows.map(k=>`<li><div><strong>${esc(k.label)}</strong> <code>••••${esc(k.last4)}</code><br><small class="muted">${esc(names.get(k.workspace_id))} · ${k.checked_at?'kontrollerad '+esc(new Date(k.checked_at).toLocaleString('sv-SE')):'Ingen kontroll registrerad'}</small></div><div class="ux-koppling-status">${uxChip(k.status==='working'?'klar':['invalid','exhausted'].includes(k.status)?'blockerad':k.status==='checking'?'kors':'okand',KEY_STATUSES[k.status])}${k.rotate_due?'<small>Byt nyckel — serverns rotationsgräns har passerats</small>':''}<button type="button" data-key-check="${esc(k.id)}" ${keyBusy||keyChecking?'disabled':''}>Kontrollera igen</button></div></li>`).join('')}</ul></article>`;}).join('')+'</div>':'<p class="muted">Inga nycklar sparade i zeus.</p>';
  $("keyAudit").innerHTML=state.audit.length?'<table><thead><tr><th>Vem</th><th>När</th><th>Händelse</th></tr></thead><tbody>'+state.audit.map(a=>`<tr><td>${esc(a.actor_label)}</td><td>${esc(a.created_at)}</td><td>${esc(a.action_label)}</td></tr>`).join('')+'</tbody></table>':'Inga nyckeländringar registrerade.';
  renderKeyOverview();
}
async function loadKeys(force=false){
  if(keyLoading||!force&&Date.now()-keyLoadedAt<30000)return;
  keyLoading=true;const generation=keyGeneration;
  try{
    const [version,result,wid]=await Promise.all([sb.rpc("zeus_contract_version"),sb.rpc("zeus_key_ui_state"),zeusWorkspaceId()]);
    if(generation!==keyGeneration)return;
    if(version.error||result.error||version.data?.nycklar!==2||!wid)throw new Error('backend');
    renderKeyState(cleanKeyState(result.data,wid));
    $("keyBackend").textContent='Kontrakt v2 · skrivning till Vault och endast metadata tillbaka · zeus';
  }catch{
    if(generation!==keyGeneration)return;
    keyState=null;clearKeyForm();keyLocked(true);$("keyOverview").hidden=true;
    $("keyBackend").textContent='Nyckelregistret kunde inte läsas från databasen, så nycklar kan inte sparas här just nu. Inget har ändrats; sidan försöker igen vid nästa uppdatering.';
    $("keyList").innerHTML='Nyckelstatus för v2 kan inte hämtas.';$("keyAudit").innerHTML='';
  }finally{keyLoading=false;keyLoadedAt=Date.now();}
}
async function checkKeys(secretId=null,generation=keyGeneration){
  if(keyChecking||!keyReady||generation!==keyGeneration)return false;
  if(secretId!==null&&(!KEY_UUID.test(secretId)||!keyState?.keys.some(k=>k.id===secretId)))return false;
  const body={contract_version:2};if(secretId!==null)body.secret_id=secretId;
  if(!schemaCheck(KEY_CHECK_SCHEMAS.request,body))return false;
  keyChecking=true;keyLocked(false);if(keyState)renderKeyState(keyState);
  keyMessage('Kontrollerar mot leverantörens kostnadsfria modellista…');
  let ok=false;
  try{
    const {data,error}=await sb.functions.invoke("nyckelkontroll",{body});
    if(generation!==keyGeneration)return false;
    if(error||!schemaCheck(KEY_CHECK_SCHEMAS.response,data))throw new Error('check');
    ok=true;keyMessage(`Kontroll klar: ${data.kontrollerade} nycklar. Status visas nedan. Kontrollen verifierar åtkomst, inte saldo för modellanrop.`);
  }catch{
    if(generation===keyGeneration)keyMessage('Nyckeln är sparad, men kontrollen kunde inte bekräftas. Använd Kontrollera igen. Ingen nyckel sparas på nytt.');
  }finally{
    if(generation===keyGeneration){keyChecking=false;await loadKeys(true);keyLocked(!keyReady);if(keyState)renderKeyState(keyState);}
  }
  return ok;
}
$("keyList").onclick=event=>{
  const button=event.target.closest?.('[data-key-check]');
  if(button&&!keyBusy&&!keyChecking)return checkKeys(button.dataset.keyCheck);
};
$("keyProvider").onchange=keyProviderChanged;
$("keyRefresh").onclick=()=>loadKeys(true);
const KEY_SHARED_MESSAGE=provider=>'Nyckeln för '+(KEY_PROVIDERS[provider]||provider)+' delas med en annan arbetsyta. Byt den i Kommandobryggan v3 (Zeus · systemet, Nycklar och kopplingar) med Ersätt i alla arbetsytor, så får alla som delar den det nya värdet. Inget sparades.';
$("keySave").onclick=async()=>{
  if(!keyReady||keyBusy||keyChecking||!keyState)return;
  const workspaceIds=[...$("keyWorkspaces").querySelectorAll('input:checked')].map(x=>x.value);
  const provider=$("keyProvider").value,label=$("keyLabel").value.trim();
  let secretValue=(provider==='gemini_vertex_eu'?$("keyJson"):$("keyValue")).value.trim();
  const args={p_provider:provider,p_label:label,p_workspace_ids:workspaceIds,p_secret_value:secretValue,p_request_id:crypto.randomUUID()};
  const p=keyState.providers.find(p=>p.id===provider);
  if(!schemaCheck(KEY_SAVE_SCHEMA,args)||workspaceIds.some(id=>!keyState.workspaces.some(w=>w.id===id&&(!KEY_MODEL_PROVIDERS.includes(provider)||!!p&&p.active&&w.allowed_providers.includes(provider))))){keyMessage('Välj en tillåten leverantör, namn och arbetsyta. Nyckeln ska vara 8–8000 tecken.');return;}
  if(provider==='gemini_vertex_eu'){
    try{const j=JSON.parse(secretValue);if(j.type!=='service_account'||['project_id','client_email','private_key','private_key_id'].some(k=>typeof j[k]!=='string'||!j[k]))throw new Error();}
    catch{keyMessage('Servicekontots JSON måste ha type=service_account, project_id, client_email, private_key och private_key_id.');return;}
  }
  // 248 (granskningen av PR #582): en nyckel som delas med en arbetsyta utanför valet byts inte här; servern stoppar
  // det också. Sidan säger var den byts i stället, före anropet och utan att något skickas.
  if(keyState.keys.some(k=>k.provider===provider&&workspaceIds.includes(k.workspace_id)&&(k.shared_with||[]).some(id=>!workspaceIds.includes(id)))){keyMessage(KEY_SHARED_MESSAGE(provider));return;}
  keyBusy=true;keyLocked(false);const generation=keyGeneration;clearKeyForm();keyMessage('Sparar krypterat…');
  try{
    const pending=sb.rpc("zeus_save_workspace_secret",{p_provider:args.p_provider,p_label:args.p_label,p_workspace_ids:args.p_workspace_ids,p_secret_value:args.p_secret_value,p_request_id:args.p_request_id});
    secretValue='';args.p_secret_value='';
    const {data,error}=await pending;
    if(generation!==keyGeneration)return;
    // Serverns spärr för en delad nyckel visas som den åtgärd den är, inte som ett obekräftat sparande.
    if(error&&String(error.message||'').startsWith('zeus_spärr: nyckeln för ')&&String(error.message).includes(' delas med '))throw new Error('delad');
    if(error||!schemaCheck(RPC_SCHEMAS['zeus_save_workspace_secret.response.schema'],data))throw new Error();
    await checkKeys(null,generation);
  }catch(e){if(generation===keyGeneration)keyMessage(e?.message==='delad'?KEY_SHARED_MESSAGE(args.p_provider):'Kunde inte bekräfta sparandet. Uppdatera listan och kontrollera resultatet innan du försöker igen.');}
  finally{secretValue='';args.p_secret_value='';keyBusy=false;if(generation===keyGeneration)keyLocked(!keyReady);}
};
// ---------- End write-only Vault adapter ----------



