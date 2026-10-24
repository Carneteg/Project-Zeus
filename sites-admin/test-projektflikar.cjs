'use strict';
// Exercise the real portfolio loader and project-tab renderer, without network or credentials.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const assert=require('node:assert/strict');
const {test}=require('node:test');
const src=name=>fs.readFileSync(path.join(__dirname,'src/js',name),'utf8');
const portfolio=src('07-portfolj.js'),tabs=src('22-projektflikar.js');
const pid='11111111-1111-4111-8111-111111111111';
function harness({ambiguous=false}={}){
 const nodes=new Map();
 const $=id=>{if(!nodes.has(id))nodes.set(id,{dataset:{},innerHTML:'',textContent:'',append(){},querySelector(){return null;},classList:{add(){},remove(){}}});return nodes.get(id);};
 const db={error:null,projects:[]};
 function query(table){
  const result=()=>({data:table==='board_projects'?db.projects:[],error:db.error});
  const q=new Proxy({},{get(_,key){return key==='then'?(ok,no)=>Promise.resolve(result()).then(ok,no):()=>q;}});return q;
 }
 const ctx=vm.createContext({$,console,Date,setTimeout,Number,String,
  location:{hash:'#projekt/'+pid},document:{addEventListener(){}},window:{addEventListener(){}},
  resolveView:hash=>({view:'projekt',projekt:hash.split('/')[1]}),flikLas:()=>[],flikSpara(){},
  esc:value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  sb:{from:query,rpc:name=>query(name)}});
 vm.runInContext(portfolio,ctx,{filename:'07-portfolj.js'});
 // Unrelated portfolio widgets are outside this test; the actual load/commit path stays intact.
 vm.runInContext('renderSummary=renderQueue=renderProjects=renderFunnel=renderAccuracy=()=>{};',ctx);
 if(ambiguous)vm.runInContext('loadPortfolio=async()=>undefined;',ctx);
 vm.runInContext(tabs,ctx,{filename:'22-projektflikar.js'});
 return {db,$,run:code=>vm.runInContext(code,ctx),load:()=>vm.runInContext('loadPortfolio()',ctx),html:()=>$('projektVy').innerHTML};
}
function readFailed(h){assert.match(h.html(),/Kunde inte hämta projektet/);assert.doesNotMatch(h.html(),/Projektet finns inte/);}
test('first error stays unknown; successful empty recovery proves absence',async()=>{
 const h=harness();h.db.error={message:'synthetic failure'};
 assert.equal(await h.load(),false);readFailed(h);assert.equal(h.run('projektLast'),false);
 h.db.error=null;assert.equal(await h.load(),true);
 assert.match(h.html(),/Projektet finns inte/);assert.equal(h.run('pfFel'),null);
});
test('empty success followed by error must stop claiming the project is absent',async()=>{
 const h=harness();await h.load();assert.match(h.html(),/Projektet finns inte/);
 h.db.error={message:'synthetic later failure'};await h.load();readFailed(h);
 h.db.error=null;await h.load();assert.match(h.html(),/Projektet finns inte/);
});
test('missing active ID after a successful read of another project stays unknown on error',async()=>{
 const h=harness();h.db.projects=[{id:'22222222-2222-4222-8222-222222222222',name:'Other project',status:'aktiv'}];
 await h.load();assert.match(h.html(),/Projektet finns inte/);
 h.db.error={message:'synthetic denied'};await h.load();readFailed(h);
});
test('cached project remains with escaped stale warning and recovery clears it',async()=>{
 const h=harness();h.db.projects=[{id:pid,name:'Cached <project>',status:'pausad'}];
 await h.load();assert.match(h.html(),/status-paused/);assert.doesNotMatch(h.html(),/pj-inaktuell/);
 h.db.error={message:'<unsafe-markup>'};await h.load();
 assert.match(h.html(),/pj-inaktuell/);assert.match(h.html(),/kan vara inaktuella/);
 assert.match(h.html(),/Cached &lt;project&gt;/);assert.match(h.html(),/&lt;unsafe-markup&gt;/);
 assert.doesNotMatch(h.html(),/<unsafe-markup>/);
 h.db.error=null;await h.load();assert.doesNotMatch(h.html(),/pj-inaktuell/);
});
test('both project-detail variants show active, paused and ended status',async()=>{
 for(const [status,label,cls]of[['aktiv','Aktivt','active'],['pausad','Pausat','paused'],['dödad','Stoppat','dead']]){
  const h=harness();h.db.projects=[{id:pid,name:'Status project',status}];await h.load();
  for(const inTab of[false,true]){
   const html=h.run('projectDetailHtml('+JSON.stringify(pid)+','+inTab+')');
   assert.match(html,new RegExp('<span class="project-status status-'+cls+'">'+label+'</span>'));
  }
 }
});
test('an ambiguous loader return is not a successful first read',async()=>{
 const h=harness({ambiguous:true});
 await h.load();assert.equal(h.run('projektLast'),false);assert.doesNotMatch(h.html(),/Projektet finns inte/);
});


test('one project chooser keeps every project readable and replaces an unbounded tab row',async()=>{
 const h=harness();
 h.db.projects=[
  {id:pid,name:'Kommunradar',status:'aktiv'},
  {id:'22222222-2222-4222-8222-222222222222',name:'Sponsorflow',status:'aktiv'},
  {id:'33333333-3333-4333-8333-333333333333',name:'Arkiverat',status:'dödad'}
 ];
 await h.load();
 const chooser=h.$('projektFlikar').innerHTML;
 assert.match(chooser,/class="pj-projektval"/);
 assert.match(chooser,/Kommunradar/);
 assert.match(chooser,/Sponsorflow/);
 assert.match(chooser,/Arkiverat/);
 assert.match(chooser,/Stoppat/);
 assert.match(chooser,/pj-projektstatus stoppad/);
 assert(chooser.indexOf('Kommunradar')<chooser.indexOf('Arkiverat'),'aktiva projekt ska stå före stoppade');
 assert.doesNotMatch(chooser,/pj-flik-stang|pj-flik-meny/);
 assert.equal((chooser.match(/<details/g)||[]).length,1);
});
