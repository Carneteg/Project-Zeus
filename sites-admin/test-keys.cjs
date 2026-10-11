const fs = require('fs'), vm = require('vm'), assert = require('assert');
const html = fs.readFileSync(__dirname+'/index.html','utf8');
const script = html.slice(html.indexOf('// ---------- Keys: write-only Vault adapter ----------'),html.indexOf('// ---------- End write-only Vault adapter ----------'));
const wid='11111111-1111-4111-8111-111111111111', kid='22222222-2222-4222-8222-222222222222';
const state={contract_version:1,write_only:true,workspaces:[{id:wid,name:'Zeus',mandate:'autonom',monthly_budget_sek:0}],keys:[{id:kid,workspace_id:wid,provider:'openai',label:'<script>unsafe</script>',last4:'1234',status:'pending_budget'}],audit:[]};
function setup(handler=async()=>({data:state,error:null})){
 const inputs=[{value:wid,disabled:false}];
 const nodes=Object.fromEntries(['keyProvider','keyLabel','keyValue','keySave','keyWorkspaces','keyList','keyAudit','keyRefresh','keyBackend','keyMessage'].map(id=>[id,{value:'',disabled:true,innerHTML:'',textContent:'',querySelectorAll:()=>inputs}]));
 nodes.keyProvider.value='openai';nodes.keyLabel.value='test';
 const calls=[];const ctx={$:id=>nodes[id],sb:{rpc:async(...args)=>{calls.push(args);return handler(...args)}},esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),crypto:{randomUUID:()=>kid},Date};
 vm.createContext(ctx);vm.runInContext(script,ctx);
 return {nodes,calls,ctx,inputs,run:s=>vm.runInContext(s,ctx)};
}
(async()=>{
 let a=setup(); await a.run('loadKeys(true)');
 assert.equal(a.nodes.keySave.disabled,false);assert(a.nodes.keyList.innerHTML.includes('••••1234'));assert(a.nodes.keyList.innerHTML.includes('Väntar på budget'));assert(!a.nodes.keyList.innerHTML.includes('<script>'));assert(a.calls.every(c=>c[0]==='zeus_key_ui_state'));
 console.log('PASS: metadata only, last4, escaping, zero-budget status');
 a=setup(async()=>({data:{...state,contract_version:2,providers:[{id:'nebius',name:'Nebius',region:'eu',key_format:'api_nyckel',personal_data_ok:false,active:true}],workspaces:state.workspaces.map(w=>({...w,allowed_providers:['openai','nebius'],vaxel_on:true})),keys:[{...state.keys[0],provider:'nebius'}]}}));await a.run('loadKeys(true)');assert.equal(a.nodes.keySave.disabled,false);assert(a.nodes.keyList.innerHTML.includes('Nebius'));
 console.log('PASS: contract v2 (038) accepted with the new provider ids');
 a=setup(async()=>({data:{...state,contract_version:3}}));await a.run('loadKeys(true)');assert(a.nodes.keySave.disabled);
 console.log('PASS: unknown contract version refused');
 a=setup(async()=>({error:{message:'private provider failure'}}));a.nodes.keyValue.value='TEST-secret-value';await a.run('loadKeys(true)');assert(a.nodes.keySave.disabled);assert.equal(a.nodes.keyValue.value,'');assert(!a.nodes.keyBackend.textContent.includes('private'));
 console.log('PASS: missing backend disables form and clears value');
 a=setup(async()=>({data:{...state,write_only:false}}));await a.run('loadKeys(true)');assert(a.nodes.keySave.disabled);
 console.log('PASS: wrong write-only contract refused');
 a=setup(async()=>({data:{...state,keys:[{...state.keys[0],decrypted_secret:'TEST-secret-value'}]}}));await a.run('loadKeys(true)');assert(a.nodes.keySave.disabled);assert(!a.nodes.keyList.innerHTML.includes('TEST-secret-value'));
 console.log('PASS: accidental decrypted response never rendered');
 a=setup(async()=>({data:{...state,keys:[{...state.keys[0],workspace_id:kid}]}}));await a.run('loadKeys(true)');assert(a.nodes.keySave.disabled);
 console.log('PASS: metadata outside workspace refused');
 let release;const pending=new Promise(r=>release=r);a=setup(async(name)=>name==='zeus_key_ui_state'?{data:state}:{data:await pending});await a.run('loadKeys(true)');a.nodes.keyValue.value='TEST-secret-value';const one=a.nodes.keySave.onclick();const two=a.nodes.keySave.onclick();assert.equal(a.nodes.keyValue.value,'');assert.equal(a.calls.filter(c=>c[0]==='zeus_save_workspace_secret').length,1);assert.equal(a.calls[1][1].p_secret_value,'TEST-secret-value');assert.deepEqual(Array.from(a.calls[1][1].p_workspace_ids),[wid]);assert(a.calls[1][1].p_request_id);release({saved:true});await Promise.all([one,two]);
 console.log('PASS: one write, scoped IDs, idempotency ID, input cleared before await');
 a=setup(async(name)=>name==='zeus_key_ui_state'?{data:state}:{error:{message:'TEST-secret-value'}});await a.run('loadKeys(true)');a.nodes.keyValue.value='TEST-secret-value';await a.nodes.keySave.onclick();assert(!a.nodes.keyMessage.textContent.includes('TEST-secret-value'));assert(a.nodes.keyMessage.textContent.includes('kontrollera'));assert.equal(a.nodes.keyValue.value,'');
 console.log('PASS: ambiguous failure warns without secret echo or auto-retry');
 a=setup();await a.run('loadKeys(true)');a.nodes.keyValue.value='TEST-secret-value';a.run('resetKeys()');assert.equal(a.nodes.keyValue.value,'');assert(a.nodes.keySave.disabled);assert.equal(a.nodes.keyList.innerHTML,'');
 console.log('PASS: logout clears input and metadata');
 a=setup();await a.run('loadKeys(true)');a.nodes.keyValue.value='TEST-secret-value';a.inputs.length=0;await a.nodes.keySave.onclick();assert.equal(a.calls.length,1);
 console.log('PASS: no write without workspace');
})().catch(e=>{console.error(e);process.exit(1)});
