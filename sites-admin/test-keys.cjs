const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const keyScript=html.slice(html.indexOf('// ---------- Keys: write-only Vault adapter ----------'),html.indexOf('// ---------- End write-only Vault adapter ----------'));
const thinScript=html.slice(html.indexOf('// ---------- Thin v4 contract UI ----------'),html.indexOf('// ---------- End thin v4 contract UI ----------'));
const root=__dirname+'/../contracts/';
const fixture=JSON.parse(fs.readFileSync(root+'rpc/examples/zeus_key_ui_state.response.ok.json'));
const wid=fixture.workspaces[0].id,kid=fixture.keys[0].id;
const version={nycklar:2,arbetsytor:2,vaxel:2,installningar:2};
const clone=x=>JSON.parse(JSON.stringify(x));
function setup({state=clone(fixture),versions=version,rpc,invoke,insertResult,tableRows={}}={}){
 const inputs=[{value:wid,disabled:false,dataset:{allowed:'true'}}];
 const nodes=new Map(),calls=[],tables=[],functionCalls=[];
 function node(id){if(!nodes.has(id))nodes.set(id,{id,value:'',disabled:false,innerHTML:'',textContent:'',dataset:{},classList:{toggle(){},add(){},remove(){}},addEventListener(){},setAttribute(){},querySelector(){return null;},append(){},appendChild(){},remove(){},closest(){return null;},style:{},removeAttribute(){},getAttribute(){return null;},querySelectorAll(sel){return id==='keyWorkspaces'?inputs:[];}});return nodes.get(id);}
 node('keyProvider').value='anthropic';node('keyLabel').value='test';
 const ws={id:wid,slug:'zeus',name:'Zeus',purpose:'Board OS',phase:'test',mandate:'forslag',status:'aktiv',monthly_budget_sek:0,tillatna_leverantorer:['anthropic','gemini_vertex_eu'],vaxel_pa:true};
 const ctx={$:node,document:{getElementById:node,querySelector:()=>null,querySelectorAll:()=>[],addEventListener(){},createElement:()=>node('__ny'+Math.random()),hidden:false},confirm:()=>true,resetDriftStatus(){},updateCommandOverview(){},updateCommandProject(){},console,ZEUS_WORKSPACE_ID:null,
 esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),crypto:{randomUUID:()=>kid},zeusWorkspaceId:async()=>wid,Date,URL,
 sb:{functions:{invoke:async(name,args)=>{functionCalls.push([name,clone(args)]);return invoke?invoke(name,args):{data:{contract_version:2,kontrollerade:1,resultat:[{secret_id:kid,provider:'anthropic',status:'fungerar'}]},error:null};}},rpc:async(name,args)=>{calls.push([name,clone(args||{})]);if(rpc){const result=await rpc(name,args);if(result!==undefined)return result;}return {data:name==='zeus_contract_version'?versions:name==='zeus_key_ui_state'?state:{saved:true},error:null};},from:table=>{
   const record={table,filters:[],operation:'select'};tables.push(record);
   const q={select(){return q},eq(k,v){record.filters.push([k,v]);return q},is(k,v){record.filters.push([k,v]);return q},in(k,v){record.filters.push([k,v]);return q},order(){return q},limit(){return q},range(start,end){record.range=[start,end];return q},update(p){record.operation='update';record.patch=clone(p);return q},insert(p){record.operation='insert';record.patch=clone(p);return q},single:async()=>insertResult?insertResult(record):({data:{id:kid,datum:"2026-10-12",created_at:"2026-10-12T12:00:00Z",...record.patch},error:null}),maybeSingle:async()=>({data:ws,error:null}),then(resolve,reject){let data=tableRows[table]||[];if(record.range)data=data.slice(record.range[0],record.range[1]+1);return Promise.resolve({data,error:null}).then(resolve,reject);}};
   return q;
 }}};
 vm.createContext(ctx);vm.runInContext(html.slice(html.indexOf('const UX_IKON='),html.indexOf('function renderNastaAtgarder('))+'\n'+keyScript+'\n'+thinScript+'\n'+html.slice(html.indexOf('// ---------- Compact recent results ----------'),html.indexOf('// ---------- End compact recent results ----------')),ctx);
 return {ctx,calls,tables,functionCalls,nodes,inputs,node,run:s=>vm.runInContext(s,ctx),ws};
}
async function main(){
 {let u=setup();await u.run('loadKeys(true)');u.run("keyState.keys.forEach(k=>{k.status='unknown'})");u.run('renderKeyOverview()');const h=u.node('keyIntegrationStatus').innerHTML;assert(h.includes('>Kontrollera</button>'));assert(!/data-key-add="[^"]+">Ersätt nyckel/.test(h)||u.run('keyState.keys.length')===0);u.run("keyState.keys.forEach(k=>{k.status='invalid'})");u.run('renderKeyOverview()');assert(u.node('keyIntegrationStatus').innerHTML.includes('Ersätt nyckel'));console.log('PASS okänd nyckelstatus erbjuder Kontrollera, fel nyckel erbjuder Ersätt');}
 let b=setup();await b.run('loadKeys(true)');b.node('keyValue').value='TEST-secret-value';await b.node('keySave').onclick();assert.equal(b.functionCalls.length,1);assert.deepEqual(b.functionCalls[0],['nyckelkontroll',{body:{contract_version:2}}]);assert.equal(b.node('keyValue').value,'');assert(b.calls.filter(c=>c[0]==='zeus_key_ui_state').length>=2);assert(b.node('keyList').innerHTML.includes('Kontrollera igen'));console.log('PASS save invokes free check once with no secret, then refreshes metadata');
 b=setup({rpc:async name=>name==='zeus_save_workspace_secret'?{error:{message:'failure'}}:undefined});await b.run('loadKeys(true)');b.node('keyValue').value='TEST-secret-value';await b.node('keySave').onclick();assert.equal(b.functionCalls.length,0);console.log('PASS unconfirmed save never invokes a check');
 b=setup();await b.run('loadKeys(true)');await b.node('keyList').onclick({target:{closest:()=>({dataset:{keyCheck:kid}})}});assert.deepEqual(b.functionCalls[0],['nyckelkontroll',{body:{contract_version:2,secret_id:kid}}]);await b.run('checkKeys("00000000-0000-0000-0000-000000000000")');assert.equal(b.functionCalls.length,1);console.log('PASS retry uses exact metadata id and rejects foreign keys');
 let finish;const wait=new Promise(r=>finish=r);b=setup({invoke:()=>wait});await b.run('loadKeys(true)');const c1=b.run('checkKeys()'),c2=b.run('checkKeys()');assert.equal(b.functionCalls.length,1);assert(b.node('keySave').disabled);b.node('keyValue').value='TEST-secret-value';await b.node('keySave').onclick();assert(!b.calls.some(c=>c[0]==='zeus_save_workspace_secret'));finish({data:{contract_version:2,kontrollerade:1}});await Promise.all([c1,c2]);assert(!b.node('keySave').disabled);console.log('PASS check double-click and concurrent save blocked');
 b=setup({invoke:async()=>({error:{message:'TEST-secret-value'}})});await b.run('loadKeys(true)');b.node('keyValue').value='TEST-secret-value';await b.node('keySave').onclick();assert(!b.node('keyMessage').textContent.includes('TEST-secret-value'));assert(b.node('keyMessage').textContent.includes('Kontrollera igen'));assert.equal(b.calls.filter(c=>c[0]==='zeus_save_workspace_secret').length,1);console.log('PASS failed check preserves save and gives retry without secret echo or repeat save');
 b=setup({invoke:async()=>({data:{contract_version:2,kontrollerade:1,secret_value:'DO-NOT-RENDER'}})});await b.run('loadKeys(true)');await b.run('checkKeys()');assert(!b.node('keyMessage').textContent.includes('DO-NOT-RENDER'));console.log('PASS check refuses response outside schema');
 let late;const later=new Promise(r=>late=r);b=setup({invoke:()=>later});await b.run('loadKeys(true)');const out=b.run('checkKeys()');b.run('resetKeys()');late({data:{contract_version:2,kontrollerade:1}});await out;assert(b.node('keySave').disabled);assert.equal(b.node('keyList').innerHTML,'');console.log('PASS late check after logout cannot restore metadata');
 for(const [name,schema] of Object.entries(b.run('KEY_CHECK_SCHEMAS')))assert.deepEqual(JSON.parse(JSON.stringify(schema)),JSON.parse(fs.readFileSync(root+'nyckelkontroll/'+name+'.schema.json')));console.log('PASS exact embedded key-check schemas');
 {// 303 (#516): sidan publiceras före migrationen, och raderna finns igen efter en rollback. Ett svar med en borttagen
  // leverantör och dess nycklar ska läsas utan att nyckelsidan låser sig; de går inte att välja eller spara.
  const st=clone(fixture);
  st.providers.push({id:'deepinfra',name:'DeepInfra (Kimi K3)',region:'us',key_format:'api_nyckel',personal_data_ok:true,active:true},{id:'nebius',name:'Nebius',region:'eu',key_format:'api_nyckel',personal_data_ok:true,active:true});
  st.workspaces[0].allowed_providers.push('deepinfra','nebius');
  st.keys.push({...clone(fixture.keys[0]),id:'7a3c1f6e-0000-4000-8000-0000000000d1',provider:'deepinfra',label:'Gammal DeepInfra',last4:'di01',status:'working'},{...clone(fixture.keys[0]),id:'7a3c1f6e-0000-4000-8000-0000000000c1',provider:'composio',label:'Gammal Composio',last4:'co01',status:'invalid'},{...clone(fixture.keys[0]),id:'7a3c1f6e-0000-4000-8000-0000000000e1',provider:'glasser',label:'Gammal Glasser',last4:'gl01',status:'unknown'},{...clone(fixture.keys[0]),id:'7a3c1f6e-0000-4000-8000-0000000000f1',provider:'qodo',label:'Gammal Qodo',last4:'qo01',status:'unknown'});
  const r=setup({state:st});await r.run('loadKeys(true)');
  assert(!r.node('keySave').disabled,'nyckelsidan låser sig inte av en borttagen leverantör');
  assert(!r.node('keyMessage').textContent.includes('kunde inte läsas'));
  const lista=r.node('keyList').innerHTML;
  assert(lista.includes('••••1234')&&lista.includes('Gammal DeepInfra')&&lista.includes('Gammal Composio')&&lista.includes('<h4>deepinfra</h4>')&&lista.includes('<h4>Composio</h4>')&&!lista.includes('undefined'),'kvarvarande nycklar visas med namn');
  const val=r.node('keyProvider').innerHTML;
  for(const id of ['deepinfra','nebius','composio','glasser','qodo'])assert(!val.includes('value="'+id+'"'),id+' går inte att välja för en ny nyckel');
  assert(!/data-key-add="(deepinfra|nebius|composio|glasser|qodo)"/.test(r.node('keyIntegrationStatus').innerHTML),'översikten erbjuder inte de borttagna');
  for(const id of ['deepinfra','nebius','composio','glasser','qodo']){r.node('keyProvider').value=id;r.node('keyValue').value='TEST-secret-value';await r.node('keySave').onclick();}
  assert(!r.calls.some(c=>c[0]==='zeus_save_workspace_secret'),'en borttagen typ sparas aldrig');
  for(const id of ['deepinfra','nebius','composio','glasser','qodo'])assert(!r.run("schemaCheck(KEY_SAVE_SCHEMA,{p_request_id:'"+kid+"',p_provider:'"+id+"',p_label:'x',p_secret_value:'TEST-secret-value',p_workspace_ids:['"+wid+"']})"),id+' nekas av sparkontraktet');
  // Inställningsformulären (routing, priser, arbetsytor) bygger sina val ur läskontrakten: de borttagna erbjuds inte,
  // men en rad som fortfarande bär en av dem visar sitt värde.
  const ny=r.run("fieldHtml('zeus_routing','provider',{provider:'anthropic'})"),gammal=r.run("fieldHtml('zeus_routing','provider',{provider:'nebius'})");
  assert(ny.includes('value="anthropic" selected')&&!ny.includes('deepinfra')&&!ny.includes('nebius'),'routningen erbjuder inte de borttagna');
  assert(gammal.includes('value="nebius" selected')&&!gammal.includes('deepinfra'),'en kvarvarande rad visar sitt värde');
  const tillatna=r.run("fieldHtml('zeus_workspaces','tillatna_leverantorer',{tillatna_leverantorer:['anthropic','deepinfra']})");
  assert(tillatna.includes('value="deepinfra" selected')&&!tillatna.includes('nebius'),'arbetsytans lista visar bara en borttagen som redan står där');
  // Ett id som inget kontrakt känner till låser fortfarande sidan (kontrollen är inte avslagen).
  const ok=clone(st);ok.providers.push({...ok.providers[0],id:'okand_leverantor'});
  const f=setup({state:ok});await f.run('loadKeys(true)');assert(f.node('keySave').disabled,'ett okänt id underkänns fortfarande');
  // Den byggda sidan bär inga val och ingen inbäddad katalog med de borttagna (Qodo på #745): den gamla kopian
  // PROVIDER_CONTRACT är borttagen, och rullgardinen i layouten har bara dagens typer.
  const start=html.indexOf('id="keyProvider"'),slut=html.indexOf('</select>',start);
  assert(start>=0&&slut>start,'rullgardinen keyProvider finns i den byggda sidan');
  const valet=html.slice(start,slut);
  assert(valet.includes('value="anthropic"'),'rullgardinen har dagens typer');
  for(const id of ['deepinfra','nebius','composio','glasser','qodo'])assert(!valet.includes('value="'+id+'"'),id+' finns inte i den byggda rullgardinen');
  assert(!html.includes('const PROVIDER_CONTRACT='),'ingen inbäddad leverantörskatalog utanför kontrakten');
  console.log('PASS 303: borttagna leverantörer i svaret låser inte nyckelsidan och går inte att välja eller spara');}
 let a=setup();await a.run('loadKeys(true)');assert(!a.node('keySave').disabled);assert(a.node('keyList').innerHTML.includes('••••1234'));assert(a.node('keyList').innerHTML.includes('Väntar på budget'));assert(a.node('keyProvider').innerHTML.includes('gemini_vertex_eu'));assert(!a.node('keyProvider').innerHTML.includes('value="gemini"'));console.log('PASS v2 metadata, exact providers, last4 and budget status');
 for(const [name,changed,versions] of [
   ['old version',{...fixture,contract_version:1},{...version,nycklar:1}],
   ['readable',{...fixture,write_only:false},version],
   ['secret echo',{...fixture,keys:[{...fixture.keys[0],secret_value:'DO-NOT-RENDER'}]},version],
   ['foreign key',{...fixture,keys:[{...fixture.keys[0],workspace_id:kid}]},version]
 ]){a=setup({state:changed,versions});a.node('keyValue').value='DO-NOT-RENDER';await a.run('loadKeys(true)');assert(a.node('keySave').disabled,name);assert.equal(a.node('keyValue').value,'');assert(!a.node('keyList').innerHTML.includes('DO-NOT-RENDER'));}
 console.log('PASS fail closed for v1, readable contract, leaked fields and unknown workspace');
 const escaped=clone(fixture);escaped.keys[0].label='<script>bad</script>';escaped.workspaces.push({...fixture.workspaces[0],id:kid,name:'mingle'});escaped.keys.push({...fixture.keys[0],id:wid,workspace_id:kid,label:'FOREIGN'});a=setup({state:escaped});await a.run('loadKeys(true)');assert(!a.node('keyList').innerHTML.includes('<script>'));assert(!a.node('keyList').innerHTML.includes('FOREIGN'));assert(!a.node('keyWorkspaces').innerHTML.includes('mingle'));console.log('PASS escaping and zeus-only key display');
 let release;const pending=new Promise(r=>release=r);a=setup({rpc:async(name)=>name==='zeus_save_workspace_secret'?pending:undefined});await a.run('loadKeys(true)');a.node('keyValue').value='TEST-secret-value';const one=a.node('keySave').onclick(),two=a.node('keySave').onclick();assert.equal(a.node('keyValue').value,'');assert.equal(a.calls.filter(c=>c[0]==='zeus_save_workspace_secret').length,1);assert.equal(a.calls.at(-1)[1].p_secret_value,'TEST-secret-value');assert.deepEqual(a.calls.at(-1)[1].p_workspace_ids,[wid]);release({data:{saved:true}});await Promise.all([one,two]);console.log('PASS one write, exact parameters, clear before await, no double-click');
 a=setup({rpc:async(name)=>name==='zeus_save_workspace_secret'?{error:{message:'TEST-secret-value'}}:undefined});await a.run('loadKeys(true)');a.node('keyValue').value='TEST-secret-value';await a.node('keySave').onclick();assert(!a.node('keyMessage').textContent.includes('TEST-secret-value'));assert(a.node('keyMessage').textContent.includes('kontrollera'));console.log('PASS ambiguous failure has no secret echo and no auto-retry');
 a=setup();await a.run('loadKeys(true)');a.node('keyProvider').value='gemini_vertex_eu';a.node('keyJson').value='invalid-json';await a.node('keySave').onclick();assert(!a.calls.some(c=>c[0]==='zeus_save_workspace_secret'));a.node('keyJson').value=JSON.stringify({type:'service_account',project_id:'test',client_email:'test@example.invalid',private_key:'synthetic',private_key_id:'abcd1234'});await a.node('keySave').onclick();assert.equal(a.calls.filter(c=>c[0]==='zeus_save_workspace_secret').length,1);assert.equal(a.node('keyJson').value,'');console.log('PASS Vertex JSON validation, write-only, cleared before response');
 a=setup();await a.run('loadKeys(true)');a.inputs.push({value:kid});a.node('keyValue').value='TEST-secret-value';await a.node('keySave').onclick();assert(!a.calls.some(c=>c[0]==='zeus_save_workspace_secret'));a.inputs.length=0;await a.node('keySave').onclick();assert(!a.calls.some(c=>c[0]==='zeus_save_workspace_secret'));console.log('PASS forged or missing workspace never sent');
 a=setup();await a.run('loadKeys(true)');a.node('keyValue').value='secret';a.node('keyJson').value='secret';a.run('resetKeys(); resetThin()');assert.equal(a.node('keyValue').value,'');assert.equal(a.node('keyJson').value,'');assert(a.node('keySave').disabled);assert(a.node('buildSend').disabled);console.log('PASS logout clears forms, metadata and settings');
 a=setup({versions:{nycklar:1,arbetsytor:1,vaxel:1}});await a.run('loadThin()');assert.equal(a.run('thinReady'),false);assert(a.node('buildSend').disabled);assert(a.node('projectDriftBackend').textContent.includes('036/038'));console.log('PASS migration pending disables all v2 writes');
 a=setup({tableRows:{zeus_vaxel_statistik:[{workspace_id:wid,klass:'skriva',provider:'anthropic',model:'test',anrop:4,godkanda:0,underkanda:4,kostnad_sek:12,kostnad_per_godkant_sek:null}]}});await a.run('loadThin()');assert(a.run('thinReady'));assert(a.node('thinStats').innerHTML.includes('Saknar godkända resultat'));for(const t of a.tables.filter(x=>['agent_schedules','zeus_vaxel_log','zeus_vaxel_statistik','zeus_model_locks'].includes(x.table)))assert(t.filters.some(([k,v])=>k==='workspace_id'&&v===wid));console.log('PASS scoped reads, real readiness and no false zero cost');
 a=setup({rpc:async(name,args)=>name==='zeus_routing_satt_forst'?{data:{klass:args.p_klass,forst:args.p_model}}:undefined});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.rec={klass:'skriva',rekommenderad_provider:'anthropic',rekommenderad_model:'cheap'};await a.run('applyRecommendation(rec)');assert.deepEqual(a.calls.find(c=>c[0]==='zeus_routing_satt_forst')[1],{p_klass:'skriva',p_provider:'anthropic',p_model:'cheap'});console.log('PASS recommendation uses contract RPC');
 a=setup({rpc:async(name)=>name==='zeus_installning_angra'?{error:{message:'already undone'}}:undefined});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.log={id:kid,transaktion:3};await a.run('undoSetting(log)');{const undoReady=JSON.parse(fs.readFileSync(__dirname+'/../supabase/migrations/STATUS.json')).i_drift.includes('039');assert.equal(a.run('UNDO_MIGRATION_READY'),undoReady);assert.equal(a.calls.some(c=>c[0]==='zeus_installning_angra'),undoReady);}console.log('PASS undo is enabled only when migration 039 is in deployment status');
 a=setup({rpc:async(name)=>name==='zeus_bygguppdrag_skapa'?{error:{message:'network'}}:undefined});a.run('thinReady=true');a.node('buildOwner').value='claude-code';a.node('buildTitle').value='Fix Zeus';a.node('buildDescription').value='Test';await a.node('buildSend').onclick();await a.node('buildSend').onclick();assert.equal(a.calls[0][1].p_request_id,a.calls[1][1].p_request_id);assert(!a.node('buildMessage').textContent.includes('skapat'));console.log('PASS owner-exempt Zeus development preserves idempotent request-id and honest GitHub status');
 a=setup();assert(!a.run('safeGithub("javascript:alert(1)")'));assert(a.run('safeGithub("https://github.com/Carneteg/Project-Zeus/issues/1")'));assert(!a.run('safeGithub("https://github.com/other/repo/issues/1")'));console.log('PASS links stay in Zeus repository');
 // Mistral uses live metadata and never widens the workspace allowlist.
 const mstate=clone(fixture);mstate.providers.push({id:'mistral',name:'Mistral (EU)',region:'eu',key_format:'api_nyckel',personal_data_ok:false,active:true});
 a=setup({state:mstate});await a.run('loadKeys(true)');a.node('keyProvider').value='mistral';a.node('keyValue').value='synthetic-mistral-secret';await a.node('keySave').onclick();assert(!a.calls.some(c=>c[0]==='zeus_save_workspace_secret'));
 mstate.workspaces[0].allowed_providers.push('mistral');a=setup({state:mstate});await a.run('loadKeys(true)');a.node('keyProvider').value='mistral';a.node('keyValue').value='synthetic-mistral-secret';await a.node('keySave').onclick();assert.equal(a.calls.find(c=>c[0]==='zeus_save_workspace_secret')[1].p_provider,'mistral');assert.equal(a.node('keyValue').value,'');assert.equal(a.functionCalls.length,1);
 console.log('PASS Mistral save/check requires workspace permission and never echoes the key');
 // 248 (granskningen av PR #582): en delad nyckel byts inte från den här sidan. Inget anrop, och texten säger var den byts.
 {const shared=clone(fixture);shared.keys[0].shared_with=['7a3c1f6e-0000-4000-8000-000000000009'];shared.keys[0].superseded=false;
  let d=setup({state:shared});await d.run('loadKeys(true)');d.node('keyValue').value='TEST-secret-value';await d.node('keySave').onclick();
  assert(!d.calls.some(c=>c[0]==='zeus_save_workspace_secret'),'en delad nyckel sparas inte här');
  assert(d.node('keyMessage').textContent.includes('Ersätt i alla arbetsytor')&&d.node('keyMessage').textContent.includes('Inget sparades'),'texten säger var nyckeln byts');
  assert(!d.node('keyMessage').textContent.includes('TEST-secret-value'));
  // Serverns spärr för en delad nyckel (metadata som inte hunnit visa delningen) ger samma åtgärdbara text.
  d=setup({rpc:async name=>name==='zeus_save_workspace_secret'?{data:null,error:{message:'zeus_spärr: nyckeln för anthropic delas med projekt. Byt den med Ersätt nyckel, så får alla arbetsytor som delar den det nya värdet.'}}:undefined});
  await d.run('loadKeys(true)');d.node('keyValue').value='TEST-secret-value';await d.node('keySave').onclick();
  assert.equal(d.calls.filter(c=>c[0]==='zeus_save_workspace_secret').length,1);assert.equal(d.functionCalls.length,0);
  assert(d.node('keyMessage').textContent.includes('Ersätt i alla arbetsytor')&&!d.node('keyMessage').textContent.includes('Kunde inte bekräfta'),'serverns spärr visas som en åtgärd');
  assert(!d.node('keyMessage').textContent.includes('TEST-secret-value'));
  console.log('PASS shared key is never saved here and points to Ersätt i alla arbetsytor');}
 a=setup();a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.item={id:'leverantor.mistral.bas_url',kalla:{tabell:'zeus_installningar',nyckel:'leverantor.mistral.bas_url'}};a.ctx.row={nyckel:'leverantor.mistral.bas_url',varde:'https://api.eu.mistral.ai/v1',typ:'text',monster:'^https://api(\\.eu)?\\.mistral\\.ai/v1$',updated_at:'old'};
 const endpointButton={disabled:false},endpointMessage={textContent:''};a.ctx.form={dataset:{},querySelector:q=>q.includes('button')?endpointButton:endpointMessage,querySelectorAll:()=>[{dataset:{column:'varde'},value:'https://evil.example/v1'}]};await a.run('saveSetting(form,item,row,false)');assert(!a.tables.some(t=>t.operation==='update'));
 a.ctx.form.querySelectorAll=()=>[{dataset:{column:'varde'},value:'https://api.eu.mistral.ai/v1'}];await a.run('saveSetting(form,item,row,false)');const endpointWrite=a.tables.find(t=>t.operation==='update');assert.equal(endpointWrite.patch.varde,'https://api.eu.mistral.ai/v1');assert(endpointWrite.filters.some(([k,v])=>k==='nyckel'&&v==='leverantor.mistral.bas_url'));assert(endpointWrite.filters.some(([k,v])=>k==='updated_at'&&v==='old'));
 console.log('PASS Mistral endpoint rejects other hosts and writes with a version condition');

 // Felko actions are owner requests through the exact 042 contract.
 const fk={id:kid,arbetsyta:'zeus',mal:'<script>bad</script>',forsok:3,felko_orsak:'fel',senaste_fel:'<img onerror=bad>',created_at:'2026-10-12',felko_at:'2026-10-12',cost_sek:1.25};
 a=setup({tableRows:{zeus_felko:[fk,{...fk,id:wid,arbetsyta:'mingle',mal:'FOREIGN'}]}});await a.run('loadThin()');assert(a.node('driftFelko').innerHTML.includes('Kör igen'));assert(!a.node('driftFelko').innerHTML.includes('FOREIGN'));assert(!a.node('driftFelko').innerHTML.includes('<script>'));assert(!a.node('driftFelko').innerHTML.includes('<img'));assert(a.tables.find(t=>t.table==='zeus_felko').filters.some(([k,v])=>k==='arbetsyta'&&Array.isArray(v)&&v.join()==='zeus,projekt'));
 console.log('PASS felko reads only Zeus and escapes task/error text');
 for(const action of ['kor_igen','avfarda']){let current=[fk];a=setup({tableRows:{zeus_felko:current},rpc:async(name,args)=>{if(name==='zeus_felko_atgard'){current.length=0;return {data:args.p_atgard};}}});await a.run('loadThin()');await a.run('felkoAtgard("'+kid+'","'+action+'")');assert.deepEqual(a.calls.find(c=>c[0]==='zeus_felko_atgard')[1],{p_task_id:kid,p_atgard:action});assert(a.node('driftFelko').innerHTML.includes('Inga uppdrag har fastnat'));assert(a.node('driftMessage').textContent.includes(action==='kor_igen'?'köat':'avfärdat'));}
 console.log('PASS exact retry/dismiss RPC and confirmed refresh');
 let finishAction;const actionPending=new Promise(r=>finishAction=r);a=setup({tableRows:{zeus_felko:[fk]},rpc:async name=>name==='zeus_felko_atgard'?actionPending:undefined});await a.run('loadThin()');const action1=a.run('felkoAtgard("'+kid+'","kor_igen")'),action2=a.run('felkoAtgard("'+kid+'","avfarda")');assert.equal(a.calls.filter(c=>c[0]==='zeus_felko_atgard').length,1);assert(a.node('driftFelko').innerHTML.includes('disabled'));finishAction({data:'kor_igen'});await Promise.all([action1,action2]);
 console.log('PASS felko double clicks and concurrent actions send once');
 a=setup({tableRows:{zeus_felko:[fk]},rpc:async name=>name==='zeus_felko_atgard'?{error:{message:'SECRET-DO-NOT-ECHO'}}:undefined});await a.run('loadThin()');await a.run('felkoAtgard("'+kid+'","kor_igen")');await a.run('felkoAtgard("'+kid+'","kor_igen")');assert.equal(a.calls.filter(c=>c[0]==='zeus_felko_atgard').length,1);assert(!a.node('driftMessage').textContent.includes('SECRET'));assert(a.node('driftMessage').textContent.includes('Uppdatera'));assert(a.node('driftFelko').innerHTML.includes('disabled'));await a.run('loadThin(true)');assert.equal(a.run('driftUncertain.size'),0);
 console.log('PASS unconfirmed action blocks blind retry until verified refresh');
 a=setup({tableRows:{zeus_felko:[fk]},rpc:async name=>name==='zeus_felko_atgard'?{data:'wrong'}:undefined});await a.run('loadThin()');await a.run('felkoAtgard("'+kid+'","kor_igen")');assert.equal(a.run('driftUncertain.size'),1);await a.run('felkoAtgard("'+wid+'","kor_igen")');await a.run('felkoAtgard("'+kid+'","invalid")');assert.equal(a.calls.filter(c=>c[0]==='zeus_felko_atgard').length,1);
 console.log('PASS unknown action, foreign id and invalid acknowledgement rejected');
 let lateAction;const lateActionPromise=new Promise(r=>lateAction=r);a=setup({tableRows:{zeus_felko:[fk]},rpc:async name=>name==='zeus_felko_atgard'?lateActionPromise:undefined});await a.run('loadThin()');const lateRequest=a.run('felkoAtgard("'+kid+'","kor_igen")');a.run('resetThin()');lateAction({data:'kor_igen'});await lateRequest;assert.equal(a.node('driftFelko').innerHTML,'');assert.equal(a.node('driftMessage').textContent,'');
 console.log('PASS logout ignores a late felko action response');
 a=setup({tableRows:{zeus_felko:[{...fk,forsok:0,cost_sek:null}]}});await a.run('loadThin()');assert(a.node('driftFelko').innerHTML.includes('Kör igen'));assert(a.node('driftFelko').innerHTML.includes('0 / —'));
 console.log('PASS zero-attempt felko row remains visible');
 a=setup({tableRows:{zeus_felko:[{...fk,forsok:-1}]}});await a.run('loadThin()');assert(!a.node('driftFelko').innerHTML.includes('Kör igen'));await a.run('felkoAtgard("'+kid+'","kor_igen")');assert(!a.calls.some(c=>c[0]==='zeus_felko_atgard'));
 console.log('PASS invalid felko rows disable the actions');
 for(const [id,typ,value,min,max] of [['exekverare.omforsok','heltal',3,0,5],['exekverare.omforsok_forsta_s','heltal',30,5,3600],['exekverare.las_s','heltal',120,60,900],['exekverare.tillfalliga_fel','text','429|529',null,null]]){a=setup({tableRows:{zeus_installningar:[{nyckel:id,varde:value,standard:value,typ,beskrivning:'test',min,max,updated_at:'new'}]}});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.item={id,kalla:{tabell:'zeus_installningar',nyckel:id}};a.ctx.row={nyckel:id,varde:value,typ,min,max,updated_at:'old'};a.ctx.form={dataset:{},querySelector:q=>q.includes('button')?{disabled:false}:{textContent:''},querySelectorAll:()=>[{dataset:{column:'varde'},value:String(value)}]};await a.run('saveSetting(form,item,row,false)');const write=a.tables.find(t=>t.operation==='update');assert.deepEqual(write.patch,{varde:value});assert(write.filters.some(([k,v])=>k==='nyckel'&&v===id));assert(write.filters.some(([k,v])=>k==='updated_at'&&v==='old'));}
 console.log('PASS all four drift settings write typed values with version conditions');
 a=setup();a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.item={id:'exekverare.las_s',kalla:{tabell:'zeus_installningar',nyckel:'exekverare.las_s'}};a.ctx.row={nyckel:'exekverare.las_s',typ:'heltal',min:60,max:900};a.ctx.form={dataset:{},querySelector:q=>q.includes('button')?{disabled:false}:{textContent:''},querySelectorAll:()=>[{dataset:{column:'varde'},value:'59'}]};await a.run('saveSetting(form,item,row,false)');assert(!a.tables.some(t=>t.operation==='update'));
 assert.equal(a.run('UNDO_MIGRATION_READY'),JSON.parse(fs.readFileSync(__dirname+'/../supabase/migrations/STATUS.json')).i_drift.includes('039'));
 console.log('PASS drift limits validated and undo gate matches deployment status');
 // Full contract payloads are embedded, not a hand-maintained approximation.
 for(const [name,schema] of Object.entries(a.run('RPC_SCHEMAS')))assert.deepEqual(JSON.parse(JSON.stringify(schema)),JSON.parse(fs.readFileSync(root+'rpc/'+name+'.json','utf8')));
 for(const [name,schema] of Object.entries(a.run('VIEW_SCHEMAS')))assert.deepEqual(JSON.parse(JSON.stringify(schema)),JSON.parse(fs.readFileSync(root+'views/'+name+'.row.schema.json','utf8')));
 const registered=JSON.parse(fs.readFileSync(root+'installningar.json')).installningar;for(const i of registered.filter(i=>i.sites==='byggd'))assert(html.includes('data-setting="'+i.id+'"'));
 console.log('PASS embedded schemas match contracts, all built registered settings have fields');
 // Exercise the settings write path, not just the existence of its HTML.
 a=setup({tableRows:{zeus_workspaces:[{id:wid,monthly_budget_sek:25,updated_at:'new'}]}});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');
 a.ctx.row={...a.ws,updated_at:'old'};a.ctx.item={id:'arbetsyta.budget',kalla:{tabell:'zeus_workspaces',kolumner:['monthly_budget_sek']}};
 const button={disabled:false},message={textContent:''};
 a.ctx.form={dataset:{},querySelector:s=>s.includes('button')?button:message,querySelectorAll:()=>[{dataset:{column:'monthly_budget_sek'},value:'25'}]};
 await a.run('saveSetting(form,item,row,false)');const write=a.tables.find(t=>t.operation==='update');assert.deepEqual(write.patch,{monthly_budget_sek:25});assert(write.filters.some(([k,v])=>k==='id'&&v===wid));assert(write.filters.some(([k,v])=>k==='updated_at'&&v==='old'));assert(message.textContent.includes('Sparad'));console.log('PASS budget write uses owner client, workspace and optimistic version; database logs');
 a.ctx.row={...a.ws,id:kid};await a.run('saveSetting(form,item,row,false)');assert.equal(a.tables.filter(t=>t.operation==='update').length,1);console.log('PASS foreign workspace settings cannot be changed');
 a=setup();a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.row={workspace_id:wid};a.ctx.item={id:'modellas',kalla:{tabell:'zeus_model_locks',kolumner:['workspace_id','klass','provider','model','orsak','giltig_till']}};
 const future=new Date(Date.now()+31*86400000).toISOString();a.ctx.form={dataset:{},querySelector:s=>s.includes('button')?{disabled:false}:{textContent:''},querySelectorAll:()=>Object.entries({workspace_id:wid,klass:'skriva',provider:'anthropic',model:'test',orsak:'Test owner decision',giltig_till:future}).map(([column,value])=>({dataset:{column},value}))};await a.run('saveSetting(form,item,row,true)');assert(!a.tables.some(t=>t.operation==='insert'));console.log('PASS binding 30-day limit cannot be exceeded by this UI');
 a=setup({versions:{nycklar:1,arbetsytor:1,vaxel:1}});a.ctx.form={dataset:{}};a.ctx.item={};a.ctx.row={};await a.run('saveSetting(form,item,row,false)');assert(!a.tables.some(t=>t.operation==='update'));console.log('PASS no settings writes before migration readiness');

 // Overview is driven by current verified rows, not missing-data zeroes.
 a=setup({tableRows:{zeus_plan_grindar:[{fas:0,grind:'<img onerror=bad>',matt:0,krav:14,enhet:'dygn',uppfylld:false}],zeus_drift_dygn:[{dag:'2026-10-12',sjalvtester_ok:false,exekverare_ok:true,vaxel_ok:false,felko_ok:true,stabil:false}]}});await a.run('loadThin()');assert(a.node('overviewBudget').textContent.includes('saknas'));assert(a.node('overviewTime').textContent.includes('Ingen tid loggad'));assert(a.node('overviewGates').innerHTML.includes('Förslag'));assert(a.node('overviewGates').innerHTML.includes('ännu inte anslut'));assert(!a.node('overviewGates').innerHTML.includes('Uppfyllt'));assert(!a.node('overviewGates').innerHTML.includes('<img'));assert(a.node('overviewStability').innerHTML.includes('Budget (saknar värde)'));assert(a.node('overviewStability').innerHTML.includes('Självtester'));
 const stockholm=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 const mandag=new Date(stockholm+'T12:00:00Z');mandag.setUTCDate(mandag.getUTCDate()-((mandag.getUTCDay()+6)%7));
 a=setup({tableRows:{zeus_agartid_vecka:[{vecka:mandag.toISOString().slice(0,10),minuter:365}]}});
 await a.run('loadThin()');assert.equal(a.node('overviewTime').textContent,'365 min denna vecka');
 assert(!html.includes('målet högst fem timmar i veckan'),'tidsloggen beskriver registrerad tid');
 a.run('delete thinData.zeus_agartid_vecka;renderOverview()');assert.equal(a.node('overviewTime').textContent,'Tidsdata saknas');
 console.log('PASS overview distinguishes missing data, escapes text and explains failed conditions');
 const council={id:kid,arbetsyta:'zeus',fraga:'Granska mitt förslag',skills:['expert-one'],mapp:'docs/test',created_at:'2026-10-12',experter:[],status:'experterna'};
 a=setup({tableRows:{zeus_rad_status:[council,{...council,id:wid,arbetsyta:'other',status:'klar'}]}});await a.run('loadThin()');assert(a.node('overviewGates').innerHTML.includes('1 pågående råd · 0 avslutade'));assert(a.tables.find(t=>t.table==='zeus_rad_status').filters.some(([k,v])=>k==='arbetsyta'&&v==='zeus'));assert(!a.tables.some(t=>t.table==='zeus_plan_grindar'));
 a.ctx.PF={budget:{total_sek:32.47,cap_sek:500}};a.run('renderDeliveryProgress()');assert(a.node('overviewGates').innerHTML.includes('500'));assert(a.node('overviewGates').innerHTML.includes('hela Zeus'));a.ctx.PF.budget=null;a.run('renderDeliveryProgress()');assert(a.node('overviewGates').innerHTML.includes('Budgetdata saknas'));
 a=setup();await a.run('loadThin()');assert(a.node('overviewGates').innerHTML.includes('Inga råd startade'));
 a=setup({tableRows:{zeus_rad_status:[{...council,status:'invalid'}]}});await a.run('loadThin()');assert(a.node('overviewGates').innerHTML.includes('kunde inte hämtas'));
 console.log('PASS delivery stages use scoped council status and global budget, reject invalid/missing data and never invent approval or delivery');
 // 2026-10-15: the 5-second refresh wiped the approval form while the owner typed.
 a=setup();a.ctx.order={bestallning_id:kid,titel:'Prov',status:'vantar_godkannande',ronder:1,ronder_max:3,forbrukat_sek:1,bedomning_id:kid,sha:'a'.repeat(64),utlatande_kod:'KÖR',utlatande_version:1};
 a.run("thinData.zeus_bestallning_status={rows:[order],error:null};thinData.zeus_eskaleringar_oppna={rows:[],error:null};thinData.zeus_bygg_status={rows:[],error:null};renderDeliveryProgress()");
 const firstDelivery=a.node('deliveryStatus').innerHTML;assert(firstDelivery.includes('<details open><summary>Godkänn exakt version'));
 a.node('deliveryStatus').dataset.editing=String(Date.now());
 a.run("thinData.zeus_bestallning_status={rows:[{...order,titel:'Ändrad'}],error:null};renderDeliveryProgress()");assert.equal(a.node('deliveryStatus').innerHTML,firstDelivery);
 a.run('deliveryEditingDone();renderDeliveryProgress()');assert(a.node('deliveryStatus').innerHTML.includes('Ändrad'));
 a.node('deliveryStatus').dataset.editing=String(Date.now()-700000);a.run("thinData.zeus_bestallning_status={rows:[order],error:null};renderDeliveryProgress()");assert(!a.node('deliveryStatus').innerHTML.includes('Ändrad'));
 assert(html.includes('kan inte återupptas'));
 console.log('PASS the delivery form survives the 5-second refresh while the owner edits, and stopping says it is permanent');
 // 2026-10-15: token refreshes restarted the page and a failed is_admin showed the login.
 const authSrc=html.slice(html.indexOf('let accessRetries = 0, bootedUserId = null;'),html.indexOf('async function boot() {'));
 const authCtx={};vm.createContext(authCtx);vm.runInContext(authSrc+';this.needs=authEventNeedsBoot;this.setUser=u=>{bootedUserId=u;};',authCtx);
 assert.equal(authCtx.needs('TOKEN_REFRESHED',{user:{id:'u1'}}),false);assert.equal(authCtx.needs('INITIAL_SESSION',{user:{id:'u1'}}),false);
 assert.equal(authCtx.needs('SIGNED_IN',{user:{id:'u1'}}),true);authCtx.setUser('u1');assert.equal(authCtx.needs('SIGNED_IN',{user:{id:'u1'}}),false);
 assert.equal(authCtx.needs('SIGNED_OUT',null),true);assert(html.includes('if (authEventNeedsBoot(event, session)) setTimeout(boot, 0);'));
 const bootSrc=html.slice(html.indexOf('async function boot() {'),html.indexOf('refreshTimer = setInterval'));
 const errBranch=bootSrc.slice(bootSrc.indexOf('if (access.error) {'),bootSrc.indexOf('accessRetries = 0;'));
 assert(errBranch.includes('$("login").classList.add("hidden")'));assert(!errBranch.includes('classList.remove("hidden")'));assert(errBranch.includes('setTimeout('));
 assert(bootSrc.includes('if (access.data !== true) {'));
 console.log('PASS token refresh and same-user sign-in do not restart the page, and a failed access check retries instead of showing the login');
 // Skills catalog is read-only, complete, escaped and distinct from Styrelsen.
 const skill={id:'expert-one',namn:'<img onerror=bad>',roll:'expert',beskrivning:'Analysis <script>bad</script>',aktiv:true,tillatna_arbetsytor:['zeus']};
 const judge={...skill,id:'domaren',namn:'Domaren',roll:'domare',beskrivning:'Council summary'};
 a=setup({tableRows:{zeus_rad_katalog:[judge,skill,{...skill,id:'paused-skill',namn:'Pausad skill',aktiv:false},{...skill,id:'other-skill',namn:'Annan arbetsyta',tillatna_arbetsytor:['other']}]}});await a.run('loadThin()');
 const catalogHtml=a.node('reviewSkills').innerHTML;assert(!catalogHtml.includes('<img'));assert(!catalogHtml.includes('<script>'));assert(catalogHtml.includes('Pausad skill'));assert(catalogHtml.includes('Annan arbetsyta'));assert(catalogHtml.indexOf('Expertskill')<catalogHtml.indexOf('Domaren'));assert(a.tables.find(t=>t.table==='zeus_rad_katalog').operation==='select');
 assert(html.indexOf('id="reviewSkills"')<html.indexOf('id="reviewBoard"'));assert(html.includes('Styrelsen bedömer slutversionen'));assert(html.includes('Hur sker överlämningen?'));
 a.run('resetThin()');assert.equal(a.node('reviewSkills').innerHTML,'');
 a=setup({tableRows:{zeus_rad_katalog:[{...skill,roll:'unknown'}]}});await a.run('loadThin()');assert(a.node('reviewSkills').textContent.includes('kunde inte'));
 a=setup();await a.run('loadThin()');assert(a.node('reviewSkills').innerHTML.includes('Inga expertgranskningar'));
 console.log('PASS complete skill catalog, escaping, availability, failed/empty reads, logout and separate final board step');
 // Time logging is a real owner insert with guarded acknowledgement.
 a=setup();await a.run('loadThin()');a.node('timeMinutes').value='15';a.node('timeNote').value='Beslut';await a.run('saveTime()');assert.deepEqual(a.tables.find(t=>t.table==='zeus_tidslogg'&&t.operation==='insert').patch,{minuter:15,vad:'Beslut'});assert.equal(a.node('timeNote').value,'');assert(a.node('timeMessage').textContent.includes('loggad'));
 for(const value of ['','0','1441','1.5']){a=setup();await a.run('loadThin()');a.node('timeMinutes').value=value;await a.run('saveTime()');assert(!a.tables.some(t=>t.operation==='insert'));}
 console.log('PASS time logging uses exact fields and rejects invalid minutes');
 let completeTime;const pendingTime=new Promise(r=>completeTime=r);a=setup({insertResult:()=>pendingTime});await a.run('loadThin()');a.node('timeMinutes').value='10';const firstTime=a.run('saveTime()');await a.run('saveTime()');assert.equal(a.tables.filter(t=>t.operation==='insert').length,1);a.run('resetThin()');completeTime({data:{id:kid,datum:'2026-10-12',created_at:'2026-10-12',minuter:10,vad:null}});await firstTime;assert.equal(a.node('timeMessage').textContent,'');assert(a.node('timeSave').disabled);
 console.log('PASS time double clicks send once and logout ignores a late acknowledgement');
 a=setup({insertResult:()=>({error:{message:'SECRET'}})});await a.run('loadThin()');a.node('timeMinutes').value='10';await a.run('saveTime()');await a.run('saveTime()');assert.equal(a.tables.filter(t=>t.operation==='insert').length,1);assert(a.node('timeSave').disabled);assert(!a.node('timeMessage').textContent.includes('SECRET'));await a.node('timeVerify').onclick();assert.equal(a.tables.filter(t=>t.operation==='insert').length,1);assert(!a.node('timeSave').disabled);
 console.log('PASS uncertain time save never retries; explicit log review unlocks a new entry');
 a=setup();await a.run('loadKeys(true)');assert(a.node('keyProvider').innerHTML.includes('value="jev"'));
 const jevState=clone(fixture);jevState.keys=[{...jevState.keys[0],provider:'jev',status:'working'}];a=setup({state:jevState});await a.run('loadKeys(true)');assert.equal(a.run("keyStatusFor('jev').state"),'verified');assert.equal(a.run("KEY_MODEL_PROVIDERS.some(p=>keyStatusFor(p).state==='online')"),false);

 // Owner proposals create tracked orders through the exact B8 RPC.
 const proposalSkill={id:'expert-one',namn:'Expert',roll:'expert',beskrivning:'Review',aktiv:true,tillatna_arbetsytor:['zeus']};
 const proposalResponse={bestallning_id:kid,rad_id:kid,mapp:'docs/rad/2026-10-13-12345678',experter:1,status:'utvardering'};
 a=setup({tableRows:{zeus_rad_katalog:[proposalSkill]},rpc:async name=>name==='zeus_bestallning_skapa'?{data:proposalResponse,error:null}:undefined});await a.run('loadThin()');a.node('proposalTitle').value='Min leverans';a.node('goal').value='Utvärdera mitt nya förslag';a.run('reviewSelection.add("expert-one")');await a.run('startProposal()');assert.deepEqual(a.calls.find(c=>c[0]==='zeus_bestallning_skapa')[1],{p_titel:'Min leverans',p_fraga:'Utvärdera mitt nya förslag',p_skills:['expert-one']});assert(!a.tables.some(t=>t.table==='agent_tasks'&&t.operation==='insert'));assert.equal(a.node('goal').value,'');assert.equal(a.node('proposalTitle').value,'');assert(a.node('proposalMessage').textContent.includes('Inget bygge'));
 for(const selected of [[],['domaren'],['foreign']]){a=setup({tableRows:{zeus_rad_katalog:[proposalSkill]}});await a.run('loadThin()');a.node('proposalTitle').value='Min leverans';a.node('goal').value='Utvärdera mitt förslag';a.ctx.selected=selected;a.run('selected.forEach(id=>reviewSelection.add(id))');await a.run('startProposal()');assert(!a.calls.some(c=>c[0]==='zeus_bestallning_skapa'));}
 let finishProposal;const proposalPending=new Promise(r=>finishProposal=r);a=setup({tableRows:{zeus_rad_katalog:[proposalSkill]},rpc:async name=>name==='zeus_bestallning_skapa'?proposalPending:undefined});await a.run('loadThin()');a.node('proposalTitle').value='Min leverans';a.node('goal').value='Utvärdera mitt förslag';a.run('reviewSelection.add("expert-one")');const p1=a.run('startProposal()');await a.run('startProposal()');assert.equal(a.calls.filter(c=>c[0]==='zeus_bestallning_skapa').length,1);a.run('resetThin()');finishProposal({data:proposalResponse,error:null});await p1;assert.equal(a.node('proposalMessage').textContent,'');
 a=setup({tableRows:{zeus_rad_katalog:[proposalSkill]},rpc:async name=>name==='zeus_bestallning_skapa'?{error:{message:'PRIVATE'}}:undefined});await a.run('loadThin()');a.node('proposalTitle').value='Min leverans';a.node('goal').value='Utvärdera mitt förslag';a.run('reviewSelection.add("expert-one")');await a.run('startProposal()');await a.run('startProposal()');assert.equal(a.calls.filter(c=>c[0]==='zeus_bestallning_skapa').length,1);assert(a.node('enqueue').disabled);assert(!a.node('proposalMessage').textContent.includes('PRIVATE'));assert.equal(a.node('proposalReset').hidden,false);
 console.log('PASS exact order proposal start, skill validation, no direct execution, no duplicate retry and logout protection');

 const source=html.split('<script type="module">')[1].split('</script>')[0];new vm.Script(source.replace(/^import .*;$/gm,''));assert(source.includes('const SITE_BUILD = "'+JSON.parse(fs.readFileSync(__dirname+'/version.json')).version+'"'));
 console.log('PASS paused provider hidden, whole module parses and build version matches release');
 const navSource=source.split('// ---------- Focused navigation ----------')[1].split('// ---------- End focused navigation ----------')[0]+source.split('// ---------- Navigation: vyer, etiketter och menyn ----------')[1].split('// ---------- End navigation ----------')[0];
 // Slice 3: fem menyposter; varje vy hör till en post och nås därifrån.
 const menu=[...html.matchAll(/<a href="(#[a-z]+)" data-view-link="([a-z]+)"[^>]*>([^<]*)/g)].map(m=>({href:m[1],view:m[2],text:m[3].trim()}));
 assert.deepEqual(menu.map(m=>m.text),['Översikt','Idéer','Projekt','Pengar','System'],'menyn har fem poster');
 assert.deepEqual(menu.map(m=>m.href),['#overview','#ideas','#projects','#pengar','#system']);
 const vyer=[...html.matchAll(/data-view="([a-z]+)"/g)].map(m=>m[1]);
 const panels=[...new Set(vyer)].map(v=>({dataset:{view:v},hidden:false}));
 const navElement=tag=>({tagName:tag.toUpperCase(),dataset:{},classList:{toggle(){}},setAttribute(k,v){this[k]=v},removeAttribute(k){delete this[k]}});
 const links=menu.map(m=>Object.assign(navElement('a'),{dataset:{viewLink:m.view},href:m.href,textContent:m.text}));
 const ersatt=[];
 const navNodes={viewTitle:{textContent:'',focus(){}},viewDescription:{textContent:''},vyRelaterade:{hidden:true,textContent:'',innerHTML:''},'card-workers':{dataset:{},closest:()=>panels.find(p=>p.dataset.view==='operations')},'app':{hidden:true,append(){},appendChild(){},querySelector(){return null;}}};
 const nav={esc:a.ctx.esc,document:{getElementById:id=>navNodes[id]||null,createElement:navElement,querySelector:()=>null,querySelectorAll:s=>s==='[data-view]'?panels:links,addEventListener(){}},window:{addEventListener(){}},history:{replaceState(_,__,h){ersatt.push(h);nav.location.hash=h;}},installCommandOverview(){},location:{hash:'#overview'},$:id=>navNodes[id]||(navNodes[id]=Object.assign(navElement('div'),{id,hidden:false,textContent:'',innerHTML:'',addEventListener(){},append(){},appendChild(){},querySelector(){return null;},querySelectorAll(){return [];}}))};
 vm.createContext(nav);vm.runInContext(navSource,nav);
 const visas=()=>panels.filter(p=>!p.hidden).map(p=>p.dataset.view),aktiv=()=>links.filter(l=>l['aria-current']==='page').map(l=>l.dataset.viewLink);
 const vyNamn=vm.runInContext('Object.keys(VYER)',nav),poster=vm.runInContext('NAV_POSTER.map(p=>p.id)',nav);
 assert.deepEqual(poster,menu.map(m=>m.view),'menyposterna kommer från 15-nav.js');
 for(const v of vyNamn){
  if(v==='projekt')continue;
  assert(vyer.includes(v),'vyn '+v+' finns i sidan');
  vm.runInContext('showView("#'+v+'")',nav);
  assert.deepEqual(visas(),[v],'#'+v+' visar bara sin vy, aldrig Översikt i stället');
  const post=vm.runInContext('navPost("'+v+'")',nav);
  assert.deepEqual(aktiv(),[post],'#'+v+' markerar menyposten '+post);
  if(v!==post)assert(navNodes.vyRelaterade.innerHTML.includes('href="#'+v+'"')===false&&!navNodes.vyRelaterade.hidden,'#'+v+' visar syskonvyerna');
  if(v===post){const syskon=vyNamn.filter(x=>x!==v&&x!=='projekt'&&vm.runInContext('navPost("'+x+'")',nav)===post);for(const x of syskon)assert(navNodes.vyRelaterade.innerHTML.includes('href="#'+x+'"'),x+' nås från menyposten '+post);}
 }
 for(const [gammal,ny] of [['costs','pengar'],['settings','system']]){
  nav.location.hash='#'+gammal;ersatt.length=0;vm.runInContext('showView("#'+gammal+'")',nav);
  assert.deepEqual(visas(),[ny],'#'+gammal+' leder till '+ny);assert.deepEqual(ersatt,['#'+ny],'adressen byts till #'+ny);
 }
 vm.runInContext('showView("#card-workers")',nav);assert.deepEqual(visas(),['operations']);assert.deepEqual(aktiv(),['system']);
 vm.runInContext('showView("#unknown")',nav);assert.deepEqual(visas(),['overview']);assert(navNodes.app.hidden);
 assert(!/VIEW_LABELS\s*(\.|\[)\w*\s*=|Object\.assign\(VIEW_|delete VIEW_/.test(source),'etiketterna ändras inte utanför 15-nav.js');
 assert.equal((source.match(/const VIEW_LABELS=/g)||[]).length,1,'VIEW_LABELS definieras på ett ställe');
 console.log('PASS navigation selects one view, supports old links and never bypasses login');
 a=setup();a.ctx.rows=[{name:'<img>Active',enabled:true,run_at:'23:59',run_dom:null,run_dow:null},{name:'Paused',enabled:false,run_at:'00:01'}];a.run('renderNextSchedule(rows,null)');assert(!a.node('overviewNext').innerHTML.includes('<img>'));assert(a.node('overviewNext').innerHTML.includes('Active'));assert(!a.node('overviewNext').innerHTML.includes('Paused'));a.run('renderNextSchedule([],null)');assert(a.node('overviewNext').textContent==='');assert(a.node('overviewNext').innerHTML.includes('Inga kommande'));a.run('renderNextSchedule([],true)');assert(a.node('overviewNext').textContent.includes('kunde inte'));
 console.log('PASS next schedule excludes paused rows, escapes names and distinguishes fetch failure');

 const ids=new Set([...html.matchAll(/(?:^|\s)id="([^"]+)"/g)].map(m=>m[1]));for(const [,id]of html.matchAll(/\$\("([^"]+)"\)/g))assert(ids.has(id),'Missing DOM id '+id);
 const allIds=[...html.matchAll(/(?:^|\s)id="([^"]+)"/g)].map(m=>m[1]).filter(id=>!id.includes('${'));assert.equal(new Set(allIds).size,allIds.length,'Duplicate DOM IDs');
 // Mallade id:n (setting-${id}) skapas ur två listor som måste vara disjunkta.
 const extraIds=[...html.slice(html.indexOf('EXTRA_PROJECT_SETTINGS=['),html.indexOf('];',html.indexOf('EXTRA_PROJECT_SETTINGS=['))).matchAll(/\['([a-z0-9_.]+)'/g)].map(m=>m[1]);assert(extraIds.length>0&&extraIds.every(id=>!id.startsWith('arbetsyta.')),'setting-id:n krockar mellan arbetsyta och projekt');
 console.log('PASS static DOM references');
 const recentSource=source.split('// ---------- Compact recent results ----------')[1].split('// ---------- End compact recent results ----------')[0];
 const recent={esc:a.ctx.esc};vm.createContext(recent);vm.runInContext(html.slice(html.indexOf('const UX_IKON='),html.indexOf('function renderNastaAtgarder('))+recentSource,recent);
 const longGoal='[TEXTLÄGE] RESEARCH för projektet "Bolånejämförelse". '+('Lång instruktion. '.repeat(100));
 recent.task={id:kid,goal:longGoal,status:'completed',result:'Research klar <script>bad</script> '+('Detaljer '.repeat(100))};
 const resultHtml=vm.runInContext('renderRecentResults([task])',recent);
 assert(resultHtml.includes('Bolånejämförelse · Research'));assert(resultHtml.includes('Klart'));assert(!resultHtml.includes('<script>'));assert(resultHtml.includes('Tekniska detaljer'));assert(!resultHtml.includes(' open'));
 assert(resultHtml.indexOf('Lång instruktion')>resultHtml.indexOf('<details'));
 assert(vm.runInContext('renderRecentResults([task],new Set([task.id]))',recent).includes(' open'));
 recent.task.status='failed';assert(vm.runInContext('renderRecentResults([task])',recent).includes('Fastnat'));
 assert(vm.runInContext('renderRecentResults([])',recent).includes('Inga avslutade'));
 assert(vm.runInContext('recentTaskTitle("x".repeat(200))',recent).length<=90);
 recent.ideaRows=[{titel:'AgentSync',board_uppdrag_id:'b1',rond_uppdrag:[{id:'e1',roll:'expert',status:'completed'}]}];assert.equal(vm.runInContext("taskTitle({id:'b1',goal:'[RÅD-BOARD] x'})",recent),'AgentSync – Styrelsens bedömning');assert.equal(vm.runInContext("taskTitle({id:'e1',rad_roll:'expert',goal:'[RÅD] y'})",recent),'AgentSync – Expertgranskning');assert.equal(vm.runInContext('taskSek(12.5)',recent).replace(/\s/g,' '),'12,50 kr');
 console.log('PASS compact results: short title, Swedish status, escaped full details, preserved expansion and empty state');
 recent.task.status='pending';const taskCard=vm.runInContext('renderTaskCards([task])',recent);assert(taskCard.includes('Pågår (i kö)'));assert(taskCard.includes('Följ arbetet'));const visibleTaskCard=taskCard.replace(/data-goal="[^"]*"/g,'');assert(visibleTaskCard.indexOf('Lång instruktion')>visibleTaskCard.indexOf('<details'));assert(!taskCard.includes('<script>'));assert(vm.runInContext('renderTaskCards([])',recent).includes('Inga uppdrag'));
 assert(html.indexOf('id="goal"')<html.indexOf('id="reviewSkills"'));assert(html.indexOf('id="card-schedules"')>html.indexOf('id="view-operations"'));assert(!source.includes('insert({ goal, workspace_id:'));
 console.log('PASS compact task cards, proposal-first layout and schedules under operations');

 // Status polling must not rebuild editable settings or discard selection/drafts.
 a=setup({tableRows:{zeus_rad_katalog:[proposalSkill]}});await a.run('loadThin()');
 const statusSource=source.slice(source.indexOf('async function refreshReadStatus'),source.indexOf('async function loadAttention'));
 vm.runInContext(statusSource,a.ctx);a.node('goal').value='Osparat förslag';a.run('thinDirty=true;reviewSelection.add("expert-one");renderSettings=()=>{throw new Error("discarded draft")}');
 await a.run('refreshReadStatus("tasks")');assert.equal(a.node('goal').value,'Osparat förslag');assert(a.run('thinDirty'));assert(a.run('reviewSelection.has("expert-one")'));
 console.log('PASS read-only visible-view polling preserves settings drafts and selected skills');
 // Dialog semantics, focus trapping, Escape and restoration use the production helper.
 const dialogSource=source.split('// ---------- Accessible dialogs ----------')[1].split('// ---------- End accessible dialogs ----------')[0];
 const dialogDoc={activeElement:null,addEventListener(type,fn){if(type==='keydown')this.keydown=fn;},querySelectorAll(){return dialog.hidden?[]:[dialog];}};
 const makeFocus=()=>({isConnected:true,getClientRects:()=>[1],focus(){dialogDoc.activeElement=this;}});
 const opener=makeFocus(),firstButton=makeFocus(),lastButton=makeFocus();
 const dialog={id:'reportModal',hidden:true,classList:{remove(){dialog.hidden=false;},add(){dialog.hidden=true;}},querySelector:()=>firstButton,querySelectorAll:()=>[firstButton,lastButton],contains:n=>[firstButton,lastButton].includes(n),focus(){dialogDoc.activeElement=this;}};
 const dc={document:dialogDoc,$:()=>dialog,closeDetail(){throw new Error('wrong dialog')}};
 dialogDoc.activeElement=opener;vm.createContext(dc);vm.runInContext(dialogSource,dc);vm.runInContext('openDialog("reportModal")',dc);assert.equal(dialogDoc.activeElement,firstButton);dialogDoc.activeElement=lastButton;dialogDoc.keydown({key:'Tab',shiftKey:false,preventDefault(){}});assert.equal(dialogDoc.activeElement,firstButton);dialogDoc.keydown({key:'Tab',shiftKey:true,preventDefault(){}});assert.equal(dialogDoc.activeElement,lastButton);dialogDoc.keydown({key:'Escape',preventDefault(){}});assert(dialog.hidden);assert.equal(dialogDoc.activeElement,opener);assert(html.includes('aria-labelledby="reportTitle"'));assert(html.includes('aria-labelledby="detailTitle"'));
 console.log('PASS dialog focus trap, reverse Tab, Escape, semantic labels and focus restoration');

 // Actual accounting code: decimal precision, period boundaries and canonical deduplication.
 const costSource=source.split('// ---------- Exact cost ledger ----------')[1].split('// ---------- End exact cost ledger ----------')[0];
 a=setup();vm.runInContext(costSource,a.ctx);a.node('costKind').value='all';a.node('costMode').value='tasks';
 const bounds=a.run('costMonthBounds("2026-10")');assert.equal(bounds.start,'2026-09-30T22:00:00.000Z');assert.equal(bounds.end,'2026-10-31T23:00:00.000Z');
 assert.equal(a.run('String(costUnits("32.4742"))'),'324742');assert.equal(a.run('costMoney(costUnits("0.0035"))'),'0,0035 kr');assert.equal(a.run('costMoney2(costUnits("32.4750"))').replace(/\s/g,' '),'32,48 kr');assert.equal(a.run('costMoney2(costUnits("0.0049"))'),'0,00 kr');
 assert.throws(()=>a.run('costUnits("0.00001")'));assert.throws(()=>a.run('costUnits("not-money")'));
 const routedTask={id:kid,goal:'[TEXTLÄGE] RESEARCH för projektet "Test". Full text',status:'completed',cost_sek:0.01,board_project_id:wid,workspace_id:wid,created_at:'2026-10-12T16:23:12+00:00'};
 const log={id:'l1',task_id:kid,workspace_id:wid,klass:'research',provider:'anthropic',model:'haiku',steg:1,status:'klar',kostnad_sek:'0.0105',created_at:'2026-10-12T16:23:16+00:00'};
 a.ctx.inputsCost={logs:[log,{...log,id:'l2',kostnad_sek:'0.0035'},{...log,id:'l3',status:'hoppad',kostnad_sek:0},{...log,id:'reserve',status:'reserverad',kostnad_sek:'0.0500'}],tasks:[routedTask,{...routedTask,id:'old',cost_sek:'32.45',goal:'<script>older</script>'}],modules:[{id:'m',task_id:kid,workspace_id:wid,modul:'API',operation:'Lookup',adapter:'Adapter',kostnad_sek:0.02,status:'startad',created_at:log.created_at}],purchases:[{id:'buy',task_id:null,project_id:wid,kind:'köp',amount_sek:'2.00',purpose:'<img> Purchase',vendor:'Vendor',status:'godkänd',created_at:log.created_at}],projects:[{id:wid,name:'Project'}],workspaces:[{id:wid,name:'Zeus'}]};
 a.ctx.bounds=bounds;
 const ledger=a.run('buildCostLedger(inputsCost,bounds)');assert.equal(String(ledger.totals.spent),'324640');assert.equal(String(ledger.totals.reserved),'700');assert.equal(String(ledger.totals.committed),'20000');assert.equal(ledger.rows.filter(r=>r.kind==='legacy').length,1);
 a.ctx.ledger=ledger;a.run('costData={...ledger,month:"2026-10",budget:{total_sek:"34.5340",cap_sek:500}};renderCosts()');
 assert(a.node('costSummary').innerHTML.includes('stämmer'));assert(!a.node('costRows').innerHTML.includes('<script>'));assert(!a.node('costRows').innerHTML.includes('<img>'));
 a.run('costData.budget.total_sek="35.00";renderCosts()');assert(a.node('costSummary').innerHTML.includes('skiljer sig'));
 a.node('costMode').value='entries';a.node('costZero').checked=true;a.run('renderCosts()');assert(a.node('costRows').innerHTML.includes('0,0000 kr'));assert(a.node('costRows').innerHTML.includes('0,0035 kr'));
 // Any lifetime router row excludes task aggregates, including rows in another month.
 a.ctx.inputsCost.logs=[{...log,created_at:'2026-11-01T01:00:00+00:00'}];a.ctx.inputsCost.modules=[];a.ctx.inputsCost.purchases=[];
 assert.equal(a.run('buildCostLedger(inputsCost,bounds).rows.filter(r=>r.taskId===inputsCost.tasks[0].id).length'),0);
 // Ett osäkert anrop (osaker) räknas inte som förbrukat: det bär reservationen som värsta fall tills ägaren stämt av.
 { const osak=a.run("(()=>{const i=JSON.parse(JSON.stringify(inputsCost));i.logs.push({id:'unsure',task_id:null,workspace_id:i.workspaces[0].id,klass:'koda-liten',provider:'gemini_aistudio',model:'flash',steg:1,status:'osaker',kostnad_sek:'0.1014',created_at:'2026-10-12T16:23:16+00:00'});const l=buildCostLedger(i,bounds);const r=l.rows.find(x=>x.id==='unsure');return {s:String(l.totals.spent),res:String(l.totals.reserved),st:r.status,sp:String(r.spent)};})()");
   const bas=a.run('(()=>{const l=buildCostLedger(inputsCost,bounds);return {s:String(l.totals.spent),res:String(l.totals.reserved)};})()');assert.equal(osak.s,bas.s);assert.equal(osak.res,String(BigInt(bas.res)+1014n));assert.equal(osak.st,'uncertain');assert.equal(osak.sp,'0');console.log('PASS osäkert anrop är inte förbrukat'); }
 a.ctx.edge={created_at:'2026-10-31T23:00:00+00:00'};assert.equal(a.run('costInMonth(edge,bounds)'),false);
 a.ctx.edge={created_at:'2026-09-30T22:00:00+00:00'};assert.equal(a.run('costInMonth(edge,bounds)'),true);
 console.log('PASS exact costs, Stockholm DST boundaries, reserved/purchase separation, legacy dedup and escaped details');
 // Range paging follows actual server page size, not assumed 500, and rejects partial reads.
 const many=Array.from({length:650},(_,i)=>({id:i}));a.ctx.makeQuery=()=>({range:async(from,to)=>({data:many.slice(from,Math.min(to+1,from+100)),count:many.length,error:null})});assert.equal((await a.run('readCostPages(makeQuery,costGeneration)')).length,650);
 a.ctx.makeQuery=()=>({range:async()=>({data:[],count:10,error:null})});await assert.rejects(a.run('readCostPages(makeQuery,costGeneration)'));
 a.ctx.makeQuery=()=>({range:async()=>({data:[],count:0,error:{message:'denied'}})});await assert.rejects(a.run('readCostPages(makeQuery,costGeneration)'));
 a.run('resetCosts()');assert.equal(a.node('costSummary').innerHTML,'');assert.equal(a.run('costData'),null);
 console.log('PASS complete paginated cost reads, fail closed on missing/failed pages and cost data cleared on logout');


}
main().catch(e=>{console.error(e);process.exit(1)});


// Zeus v2 owner idea decisions: exact contracts, all three RPCs and draft safety.
require('./test-ideas.cjs');
require('./test-statusbild.cjs');
require('./test-arbetslage.cjs');

require('./test-outreach.cjs');
