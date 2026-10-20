// 143: exercise the built addition form, schemas and asynchronous owner RPC.
// No database, network, credentials or generated product code is executed here.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const schemaStart=html.indexOf('function schemaCheck(s,v)'),schemaEnd=html.indexOf('function keyMessage(',schemaStart);
const moduleStart=html.indexOf("RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema']=");
const moduleEndMarker='if(sparad)await loadThin(true);\n}';
const moduleEnd=html.indexOf(moduleEndMarker,moduleStart)+moduleEndMarker.length;
assert(schemaStart>=0&&schemaEnd>schemaStart&&moduleStart>schemaEnd&&moduleEnd>moduleStart,'built schemas and full requirements/addition module exist');
const P='11111111-1111-4111-8111-111111111111',Q='22222222-2222-4222-8222-222222222222';
const A='Lägg till en sponsorsida med kontaktformulär',B='Ett nyare utkast som skrevs medan anropet pågick';
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const copy=x=>JSON.parse(JSON.stringify(x));
// An unresolved mocked RPC must fail, not let Node exit 0 with a pending Promise.
const watchdog=setTimeout(()=>{console.error('FAIL addition test timed out before all assertions finished');process.exit(1);},10000);
function environment(){
 const els={projektTillaggText:{value:A},projektTillaggMessage:{textContent:''}};
 const makeBox=()=>({dataset:{pid:P},innerHTML:'',contains:()=>false,addEventListener(){},remove(){delete els.projektProduktkrav;}});
 els.projektProduktkrav=makeBox();
 els.projectDriftDetail={append(n){els[n.id]=n;}};
 const m={els,calls:[],pending:[],messages:[],loads:0,nonce:0};
 const client={rpc:(name,args)=>{m.calls.push({name,args:copy(args)});return new Promise((resolve,reject)=>m.pending.push({resolve,reject}));}};
 const c={RPC_SCHEMAS:{},esc,KEY_UUID:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
  thinGeneration:1,sb:client,crypto:{randomUUID:()=>`00000000-0000-4000-8000-${String(++m.nonce).padStart(12,'0')}`},
  thinData:{zeus_projekt_produktkrav:{error:false,rows:[{project_id:P,version:3,bestallda:[A],acceptans:[],forslag:[],kalla:'agaren',created_at:'2026-10-20T12:00:00Z'}]},zeus_projekt_tillagg_status:{error:false,rows:[]}},
  $:id=>els[id],document:{activeElement:null,querySelector:()=>null,createElement:makeBox},
  thinMessage:t=>m.messages.push(t),loadThin:async()=>{m.loads++;},confirm:()=>true};
 vm.createContext(c);vm.runInContext(html.slice(schemaStart,schemaEnd),c);vm.runInContext(html.slice(moduleStart,moduleEnd),c);
 m.c=c;m.busy=()=>vm.runInContext('projektTillaggBusy',c);
 m.draft=()=>vm.runInContext(`projektTillaggUtkast['${P}']`,c);
 m.receipt=(overrides={})=>({data:{request_id:m.calls.at(-1).args.p_request,project_id:P,version:4,ny:true,status:'koat',...overrides},error:null});
 return m;
}
(async()=>{
 // Embedded schemas must be the committed contracts, not permissive test stubs.
 let m=environment();
 for(const suffix of ['args','response']){
  const expected=JSON.parse(fs.readFileSync(__dirname+`/../contracts/rpc/zeus_projekt_lagg_till.${suffix}.schema.json`,'utf8'));
  assert.deepStrictEqual(copy(m.c.RPC_SCHEMAS[`zeus_projekt_lagg_till.${suffix}.schema`]),expected);
 }
 for(const bad of ['', 'kort', 'x'.repeat(1001)]){
  m=environment();m.els.projektTillaggText.value=bad;await m.c.projektTillaggSkicka(P);
  assert.strictEqual(m.calls.length,0,'invalid text stops before the RPC');assert(!m.busy());
 }
 for(const missing of ['zeus_projekt_produktkrav','zeus_projekt_tillagg_status']){
  m=environment();m.c.thinData[missing]={error:true,rows:[]};await m.c.projektTillaggSkicka(P);
  assert.strictEqual(m.calls.length,0,'unknown requirements/status never submit');
 }
 console.log('PASS addition contracts: exact built schemas and invalid/unknown input rejected');

 // Busy guard is synchronous; an acknowledgement must not erase newer typing.
 m=environment();let operation=m.c.projektTillaggSkicka(P);
 assert(m.busy());const duplicate=m.c.projektTillaggSkicka(P);assert.strictEqual(m.calls.length,1,'double click is one RPC');await duplicate;
 const duplicateRetry=m.c.projektTillaggSkicka(P,true);assert.strictEqual(m.calls.length,1,'retry click while an RPC is in flight is also blocked');await duplicateRetry;
 assert.strictEqual(m.calls[0].name,'zeus_projekt_lagg_till');
 assert.deepStrictEqual(Object.keys(m.calls[0].args).sort(),['p_projekt','p_request','p_text','p_version']);
 assert.strictEqual(m.calls[0].args.p_version,3);
 m.els.projektTillaggText.value=B;m.c.produktkravSparaUtkast(P);
 m.pending[0].resolve(m.receipt());await operation;
 assert(!m.busy()&&!m.draft().pending);assert.strictEqual(m.draft().text,B);assert.strictEqual(m.loads,1);
 assert(m.els.projektProduktkrav.innerHTML.includes(B),'real repaint preserves newer draft');
 console.log('PASS addition save: one RPC on double click; newer draft survives receipt and repaint');

 // Transport failure may mean committed: do not manufacture a new request or payload.
 for(const reject of [false,true]){
  m=environment();operation=m.c.projektTillaggSkicka(P);
  const original=copy(m.calls[0].args);
  if(reject)m.pending[0].reject(Error('synthetic lost acknowledgement'));
  else m.pending[0].resolve({data:null,error:{code:'NETWORK',message:'synthetic lost acknowledgement'}});
  await operation;assert(m.draft().pending&&!m.busy());assert.strictEqual(m.loads,0);
  assert(m.els.projektProduktkrav.innerHTML.includes('Kontrollera inskickat tillägg'));
  const replacement=m.c.projektTillaggSkicka(P);assert.strictEqual(m.calls.length,1,'ordinary submit cannot replace an ambiguous request');await replacement;
  m.els.projektTillaggText.value=B;m.c.produktkravSparaUtkast(P);
  m.c.thinData.zeus_projekt_produktkrav.rows[0].version=8;
  operation=m.c.projektTillaggSkicka(P,true);
  assert.deepStrictEqual(m.calls[1].args,original,'retry retains exact request, text and original CAS version');
  m.pending[1].resolve(m.receipt({ny:false,status:'sparat'}));await operation;
  assert(!m.draft().pending);assert.strictEqual(m.draft().text,B);assert.strictEqual(m.loads,1);
 }
 console.log('PASS lost acknowledgement: same payload/request after resolve-error or rejected promise, no duplicate submit');

 // Malformed or mismatched receipts are ambiguous, not a successful save.
 const invalid=[{project_id:Q},{request_id:Q},{version:2},{version:5},{version:'4'},{ny:undefined},{extra:'unexpected'}];
 for(const change of invalid){
  m=environment();operation=m.c.projektTillaggSkicka(P);m.pending[0].resolve(m.receipt(change));await operation;
  assert(m.draft().pending&&!m.busy(),'invalid receipt retains exact pending request: '+JSON.stringify(change));
  assert.strictEqual(m.loads,0);assert(m.els.projektTillaggMessage.textContent.includes('kunde inte bekräftas'));
 }
 console.log('PASS invalid receipts: schema, project, request and version are bound before confirmation');

 // A definite CAS rejection allows a new request only after the latest version is read.
 m=environment();operation=m.c.projektTillaggSkicka(P);
 const oldRequest=m.calls[0].args.p_request;
 m.pending[0].resolve({data:null,error:{code:'P0001',message:'zeus_spärr: kraven har ändrats; läs senaste versionen och skicka igen'}});await operation;
 assert(!m.draft().pending&&!m.busy());assert.strictEqual(m.loads,1);
 assert(m.els.projektTillaggMessage.textContent.includes('kraven har ändrats'));
 assert.strictEqual(m.draft().text,A,'CAS rejection keeps the draft');
 m.c.thinData.zeus_projekt_produktkrav.rows[0].version=4;
 operation=m.c.projektTillaggSkicka(P);assert.strictEqual(m.calls[1].args.p_version,4);assert.notStrictEqual(m.calls[1].args.p_request,oldRequest);
 m.pending[1].resolve(m.receipt({version:5}));await operation;assert(!m.draft().pending);
 console.log('PASS CAS rejection: draft kept, latest version and a fresh request used for a new submission');

 // Session/generation invalidation must be silent even for error/rejected replies.
 for(const end of ['success','error','reject']){
  m=environment();operation=m.c.projektTillaggSkicka(P);const receipt=m.receipt();
  m.c.thinGeneration++;m.c.sb=null;m.c.resetProduktkrav();
  if(end==='reject')m.pending[0].reject(Error('synthetic error'));
  else m.pending[0].resolve(end==='success'?receipt:{data:null,error:{code:'P0001',message:'synthetic denial'}});
  await operation;assert.strictEqual(m.loads,0);assert.strictEqual(m.messages.length,0);assert(!m.busy());assert.strictEqual(m.draft(),undefined);
 }
 m=environment();operation=m.c.projektTillaggSkicka(P);m.c.sb={rpc(){throw Error('new client must not be called');}};
 m.pending[0].resolve(m.receipt());await operation;assert(!m.busy(),'client-only switch releases busy');
 assert.strictEqual(m.loads,0);assert.strictEqual(m.messages.length,0);assert(m.draft().pending,'uncertain old-client request is preserved');
 console.log('PASS session/generation/client change: stale replies silent, no stuck busy flag');

 // A reply for P cannot touch Q's local message or clear Q's draft.
 for(const error of [false,true]){
  m=environment();operation=m.c.projektTillaggSkicka(P);
  m.els.projektProduktkrav.dataset.pid=Q;m.els.projektTillaggMessage.textContent='Q message';m.els.projektTillaggText.value='Q draft';
  m.pending[0].resolve(error?{data:null,error:{code:'P0001',message:'zeus_spärr: projektkonflikt'}}:m.receipt());await operation;
  assert.strictEqual(m.els.projektTillaggMessage.textContent,'Q message');assert.strictEqual(m.els.projektTillaggText.value,'Q draft');
  assert.strictEqual(m.messages.length,1,'previous project result uses global status');
 }
 console.log('PASS project change: receipt and denial do not alter the new project form');
})().then(()=>clearTimeout(watchdog)).catch(error=>{clearTimeout(watchdog);console.error(error);process.exit(1);});
