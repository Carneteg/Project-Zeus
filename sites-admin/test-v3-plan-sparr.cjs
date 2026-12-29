const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const root=process.argv[2]||path.resolve(__dirname,'..');
const source=(p)=>fs.readFileSync(path.join(root,p),'utf8');
const readJs=f=>source('sites-admin/v3/src/js/'+f).replace(/@contract\("([^"]+)"\)/g,(_,p)=>JSON.stringify(JSON.parse(source('contracts/'+p))));
const pid='88e3febe-1804-4b0b-8b2f-d09e136b9068',id='be274edd-9161-4d61-9309-48c1f2cb6889',next='7295476e-de87-4d11-ad84-a67ec317d288';
const setup=({status='godkand',project='aktiv',version=true,confirm=true,error=null,reply={},plans,view='projekt/styrning'}={})=>{
 let calls=[],confirms=[],refreshes=[],listeners={};
 const c=vm.createContext({document:{addEventListener:(k,fn)=>listeners[k]=fn},IDE_MANDAT:{},PF_UUID:/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/,
  sb:{rpc:async(rpc,args)=>{calls.push([rpc,{...args}]);return {data:{plan_id:id,project_id:pid,status:'sparrad',redan_sparrad:false,ordrar_planerade:1,ordrar_pagar:0,not:'not',...reply},error};}},
  esc:s=>String(s),kr:s=>String(s),tid:s=>String(s),tabell:()=>'',toast:()=>{},confirm:q=>{confirms.push(q);return confirm;},$:()=>null,
  aktuellRutt:{id:view},valtProjekt:pid,refreshes});
 for(const f of ['05-schema.js','52a-styrning.js','52b-styrning-vy.js','52c-styrning-skriv.js','52d-planbild.js'])vm.runInContext(readJs(f),c);
 vm.runInContext(readJs('30-data.js').match(/^const PLAN_NEJ_KOMMENTAR=.*$/m)[0],c);
 const utv=source('sites-admin/v3/src/js/46-zeus-utveckling.js').match(/function utvKontraktExtra[\s\S]*?const utvGiltig=.*?;\n/)[0];vm.runInContext(utv,c);
 const p={id,status,version:1,total_sek:440,sha256:'a'.repeat(64),created_at:'2026-12-05',motivering:'syntetiskt',delar:[]};
 c.testData={pid,projekt:{data:{id:pid,status:project,name:'Lokal pantinsamling'}},version:{data:version},plan:{data:{planer:plans||[p],ordrar:[],kvar_sek:500}},uppdrag:{data:{rader:[]}},felko:{data:[]},forlopp:{data:null},infra:{data:null}};
 vm.runInContext("styrData=testData;vyStyrning=async pid=>refreshes.push(pid);styrRita=async()=>{}",c);
 return {c,calls,confirms,refreshes,listeners,html:()=>vm.runInContext('styrPlanHtml(styrData)',c)};
};
function form({p=pid,i=id,v='1',why='  Smalare första leverans  '}={}){
 return {dataset:{styrForm:'plansparr',styrProjekt:p,styrPlan:i,version:v},querySelector:()=>({value:why}),closest:()=>null};
}
async function submit(x,f=form()){
 x.listeners.submit({target:{closest:()=>f},preventDefault:()=>{}});
 await new Promise(setImmediate);
}
module.exports=(async()=>{
 let x=setup();assert.match(x.html(),/data-styr-plan="be274edd.*Spärra planen/);assert.match(x.html(),/Projektet förblir aktivt/);
 await submit(x);assert.deepEqual(x.calls,[['zeus_byggplan_sparra',{p_plan:id,p_orsak:'Smalare första leverans'}]]);
 assert.equal(x.confirms.length,1);assert.deepEqual(x.refreshes,[pid]);
 assert.match(vm.runInContext('styrMeddelande',x.c),/är spärrad/);
 for(const opts of [{confirm:false},{view:'cockpit'},{status:'sparrad'},{status:'forslag'},{project:'pausad'},{version:false}]){
   x=setup(opts);await submit(x);assert.equal(x.calls.length,0);
   if(opts.status||opts.project||opts.version===false)assert.doesNotMatch(x.html(),/data-styr-form="plansparr"/);
 }
 for(const opts of [{p:next},{i:next},{v:'2'},{why:' a '},{why:'a'.repeat(501)}]){
   x=setup();await submit(x,form(opts));assert.equal(x.calls.length,0);
 }
 for(const reply of [{project_id:next},{plan_id:next},{status:'godkand'},{ordrar_planerade:-1}]){
   x=setup({reply});await submit(x);assert.equal(x.calls.length,1);assert.equal(vm.runInContext('styrOsaker',x.c),true);
   assert.doesNotMatch(vm.runInContext('styrMeddelande',x.c),/är spärrad/);
   await submit(x);assert.equal(x.calls.length,1);
 }
 x=setup({error:{message:'zeus_spärr: bara ägaren'}});await submit(x);assert.match(vm.runInContext('styrMeddelande',x.c),/bara ägaren/);assert.equal(vm.runInContext('styrOsaker',x.c),false);
 const p={id,status:'godkand',version:1,total_sek:440,sha256:'a'.repeat(64),created_at:'2026-12-05',motivering:'syntetiskt',delar:[]};
 x=setup({plans:[{...p,id:next,status:'forslag',version:2},p]});assert.match(x.html(),/data-styr-plan="be274edd/);await submit(x);assert.equal(x.calls[0][1].p_plan,id);
 console.log('18 fall: verklig render/submit + kontrakt, exakt plan/projekt, bekräftelse, spärr och osäkert svar');
})();
if(require.main===module)module.exports.catch(err=>{console.error(err);process.exitCode=1;});
