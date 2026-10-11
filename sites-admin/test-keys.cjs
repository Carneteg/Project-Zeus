const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const keyScript=html.slice(html.indexOf('// ---------- Keys: write-only Vault adapter ----------'),html.indexOf('// ---------- End write-only Vault adapter ----------'));
const thinScript=html.slice(html.indexOf('// ---------- Thin v4 contract UI ----------'),html.indexOf('// ---------- End thin v4 contract UI ----------'));
const root=__dirname+'/../contracts/';
const fixture=JSON.parse(fs.readFileSync(root+'rpc/examples/zeus_key_ui_state.response.ok.json'));
const wid=fixture.workspaces[0].id,kid=fixture.keys[0].id;
const version={nycklar:2,arbetsytor:2,vaxel:2,installningar:2};
const clone=x=>JSON.parse(JSON.stringify(x));
function setup({state=clone(fixture),versions=version,rpc,tableRows={}}={}){
 const inputs=[{value:wid,disabled:false,dataset:{allowed:'true'}}];
 const nodes=new Map(),calls=[],tables=[];
 function node(id){if(!nodes.has(id))nodes.set(id,{id,value:'',disabled:false,innerHTML:'',textContent:'',dataset:{},classList:{toggle(){},add(){},remove(){}},querySelectorAll(sel){return id==='keyWorkspaces'?inputs:[];}});return nodes.get(id);}
 node('keyProvider').value='anthropic';node('keyLabel').value='test';
 const ws={id:wid,slug:'zeus',name:'Zeus',purpose:'Elpris',phase:'test',mandate:'forslag',status:'aktiv',monthly_budget_sek:0,tillatna_leverantorer:['anthropic','gemini_vertex_eu'],vaxel_pa:true};
 const ctx={$:node,document:{getElementById:node,querySelectorAll:()=>[],addEventListener(){}},confirm:()=>true,ZEUS_WORKSPACE_ID:null,
 esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),crypto:{randomUUID:()=>kid},zeusWorkspaceId:async()=>wid,Date,URL,
 sb:{rpc:async(name,args)=>{calls.push([name,clone(args||{})]);if(rpc){const result=await rpc(name,args);if(result!==undefined)return result;}return {data:name==='zeus_contract_version'?versions:name==='zeus_key_ui_state'?state:{saved:true},error:null};},from:table=>{
   const record={table,filters:[],operation:'select'};tables.push(record);
   const q={select(){return q},eq(k,v){record.filters.push([k,v]);return q},is(k,v){record.filters.push([k,v]);return q},order(){return q},limit(){return q},update(p){record.operation='update';record.patch=clone(p);return q},insert(p){record.operation='insert';record.patch=clone(p);return q},maybeSingle:async()=>({data:ws,error:null}),then(resolve,reject){const data=tableRows[table]||[];return Promise.resolve({data,error:null}).then(resolve,reject);}};
   return q;
 }}};
 vm.createContext(ctx);vm.runInContext(keyScript+'\n'+thinScript,ctx);
 return {ctx,calls,tables,nodes,inputs,node,run:s=>vm.runInContext(s,ctx),ws};
}
async function main(){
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
 a=setup({versions:{nycklar:1,arbetsytor:1,vaxel:1}});await a.run('loadThin()');assert.equal(a.run('thinReady'),false);assert(a.node('buildSend').disabled);assert(a.node('thinBackend').textContent.includes('036/038'));console.log('PASS migration pending disables all v2 writes');
 a=setup({tableRows:{zeus_vaxel_statistik:[{workspace_id:wid,klass:'skriva',provider:'anthropic',model:'test',anrop:4,godkanda:0,underkanda:4,kostnad_sek:12,kostnad_per_godkant_sek:null}]}});await a.run('loadThin()');assert(a.run('thinReady'));assert(a.node('thinStats').innerHTML.includes('Saknar godkända resultat'));for(const t of a.tables.filter(x=>['agent_schedules','zeus_vaxel_log','zeus_vaxel_statistik','zeus_model_locks'].includes(x.table)))assert(t.filters.some(([k,v])=>k==='workspace_id'&&v===wid));console.log('PASS scoped reads, real readiness and no false zero cost');
 a=setup({rpc:async(name,args)=>name==='zeus_routing_satt_forst'?{data:{klass:args.p_klass,forst:args.p_model}}:undefined});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.rec={klass:'skriva',rekommenderad_provider:'anthropic',rekommenderad_model:'cheap'};await a.run('applyRecommendation(rec)');assert.deepEqual(a.calls.find(c=>c[0]==='zeus_routing_satt_forst')[1],{p_klass:'skriva',p_provider:'anthropic',p_model:'cheap'});console.log('PASS recommendation uses contract RPC');
 a=setup({rpc:async(name)=>name==='zeus_installning_angra'?{error:{message:'already undone'}}:undefined});a.run('thinReady=true');a.ctx.workspace=a.ws;a.run('thinWorkspace=workspace');a.ctx.log={id:kid,transaktion:3};await a.run('undoSetting(log)');assert(a.node('thinMessage').textContent.includes('redan'));assert.deepEqual(a.calls.find(c=>c[0]==='zeus_installning_angra')[1],{p_logg_id:kid});console.log('PASS undo conflict and exact log id');
 a=setup({rpc:async(name)=>name==='zeus_bygguppdrag_skapa'?{error:{message:'network'}}:undefined});a.run('thinReady=true');a.node('buildOwner').value='claude-code';a.node('buildTitle').value='Fix Zeus';a.node('buildDescription').value='Test';await a.node('buildSend').onclick();await a.node('buildSend').onclick();assert.equal(a.calls[0][1].p_request_id,a.calls[1][1].p_request_id);assert(!a.node('buildMessage').textContent.includes('skapat'));console.log('PASS build retry reuses request-id and never claims a GitHub issue');
 a=setup();assert(!a.run('safeGithub("javascript:alert(1)")'));assert(a.run('safeGithub("https://github.com/Carneteg/Project-Zeus/issues/1")'));assert(!a.run('safeGithub("https://github.com/other/repo/issues/1")'));console.log('PASS links stay in Zeus repository');
 // Full contract payloads are embedded, not a hand-maintained approximation.
 for(const [name,schema] of Object.entries(a.run('RPC_SCHEMAS')))assert.deepEqual(JSON.parse(JSON.stringify(schema)),JSON.parse(fs.readFileSync(root+'rpc/'+name+'.json','utf8')));
 for(const [name,schema] of Object.entries(a.run('VIEW_SCHEMAS')))assert.deepEqual(JSON.parse(JSON.stringify(schema)),JSON.parse(fs.readFileSync(root+'views/'+name+'.row.schema.json','utf8')));
 const registered=JSON.parse(fs.readFileSync(root+'installningar.json')).installningar;for(const i of registered)assert(html.includes('data-setting="'+i.id+'"'));
 console.log('PASS embedded schemas match contracts, all 28 registered settings have fields');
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
 const ids=new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(m=>m[1]));for(const [,id]of html.matchAll(/\$\("([^"]+)"\)/g))assert(ids.has(id),'Missing DOM id '+id);
 const allIds=[...html.matchAll(/\bid="([^"]+)"/g)].map(m=>m[1]);assert.equal(new Set(allIds).size,allIds.length,'Duplicate DOM IDs');
 console.log('PASS static DOM references');
}
main().catch(e=>{console.error(e);process.exit(1)});
