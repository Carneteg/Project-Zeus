'use strict';
// Version-bound diagnostic: passing means the documented current defect was reproduced.
// Not a permanent assertion that the defect should remain. No network/credentials/browser.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const {test} = require('node:test');
const root = process.argv[2] || process.cwd();
const portfolio = fs.readFileSync(path.join(root,'sites-admin/src/js/07-portfolj.js'),'utf8');
const tabs = fs.readFileSync(path.join(root,'sites-admin/src/js/22-projektflikar.js'),'utf8');
function blobSha(source) {
  const bytes = Buffer.from(source,'utf8');
  return crypto.createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
}
assert.equal(blobSha(portfolio),'df26ca2104cac815a956f25cae9e9055d4243c2d','wrong PR111 portfolio source');
assert.equal(blobSha(tabs),'7e158be11e5c49c730300a208c7cacaaaafacf5d','wrong PR111 tabs source');
const id = '11111111-1111-4111-8111-111111111111';
function harness() {
  const nodes = new Map();
  function $(key) {
    if (!nodes.has(key)) nodes.set(key, {dataset:{},innerHTML:'',textContent:'',
      append(){},querySelector(){return null;},classList:{add(){},remove(){}}});
    return nodes.get(key);
  }
  const response = {data:[],error:null};
  const query = new Proxy({}, {get(_,key) {
    if(key==='then')return (ok,no)=>Promise.resolve({...response}).then(ok,no);
    return ()=>query;
  }});
  const ctx = vm.createContext({$,console,Date,setTimeout,Number,String,
    location:{hash:'#projekt/'+id},
    document:{addEventListener(){}},window:{addEventListener(){}},
    esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
    resolveView:hash=>({view:'projekt',projekt:hash.split('/')[1]}),
    flikLas:()=>[],flikSpara(){},sb:{from:()=>query,rpc:()=>query}});
  vm.runInContext(portfolio,ctx,{filename:'07-portfolj.js'});
  // Only unrelated portfolio renderers are stubbed; both loaders and the new renderer run unchanged.
  vm.runInContext('renderSummary=renderQueue=renderProjects=renderFunnel=renderAccuracy=()=>{};',ctx);
  vm.runInContext(tabs,ctx,{filename:'22-projektflikar.js'});
  return {ctx,$,response,run:s=>vm.runInContext(s,ctx)};
}
test('positive control: successful empty read permits genuinely absent-project message',async()=>{
  const h=harness(); await h.run('loadPortfolio()');
  assert.match(h.$('projektVy').innerHTML,/Projektet finns inte/);
  assert.equal(h.$('pfSummary').textContent,'');
});
test('R1: first failed read falsely claims project does not exist',async()=>{
  const h=harness(); h.response.error={message:'synthetic read failure'};
  await h.run('loadPortfolio()');
  assert.match(h.$('pfSummary').textContent,/Kunde inte hämta portföljen/);
  assert.match(h.$('projektVy').innerHTML,/Projektet finns inte/);
  assert.doesNotMatch(h.$('projektVy').innerHTML,/kunde inte hämtas|okänt|anslutning/i);
});
test('R2: new tab labels both paused and ended projects active',()=>{
  for(const status of ['pausad','dödad']) {
    const h=harness();
    h.run('PF.projects='+JSON.stringify([{id,name:'Granskningsprojekt',status,phase:''}])+';ritaProjektVy();');
    assert.match(h.$('projektVy').innerHTML,/<span class="project-status">Aktivt<\/span>/);
    assert.equal(h.run('projectDetailStatus(PF.projects[0])[0]'),status==='pausad'?'Pausat':'Avslutat');
  }
});
test('positive control: named active project renders and no unrelated news panel appears',()=>{
  const h=harness();
  h.run('PF.projects='+JSON.stringify([{id,name:'Bokning <test>',status:'aktiv'}])+';ritaProjektVy();');
  assert.match(h.$('projektVy').innerHTML,/Bokning &lt;test&gt;/);
  assert.doesNotMatch(h.$('projektVy').innerHTML,/Produktpanel · lokala nyheter/);
});
test('R1: failed refresh keeps cached active data without an error in project view',async()=>{
  const h=harness();
  h.run('PF.projects='+JSON.stringify([{id,name:'Cached project',status:'aktiv'}])+';ritaProjektVy();');
  const before=h.$('projektVy').innerHTML;
  h.response.error={message:'synthetic read failure'}; await h.run('loadPortfolio()');
  assert.match(h.$('pfSummary').textContent,/Kunde inte hämta portföljen/);
  assert.equal(h.$('projektVy').innerHTML,before);
});
