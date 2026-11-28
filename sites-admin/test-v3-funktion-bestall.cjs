// K9 / #1153: Beställ funktion i Beslutskön.
// Prov: kontrakt, formulärfält, lägesetiketter, ordagrann text (esc), RPC-args och
// att saknat värde blir "Inget just nu".
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const src=fs.readFileSync(path.join(__dirname,'v3/src/js/64-funktion-bestall.js'),'utf8');
const html=fs.readFileSync(path.join(__dirname,'v3/index.html'),'utf8');
assert(html.includes('Beställ funktion'),'byggd sida har knappen');
assert(html.includes('zeus_funktion_bestall'),'byggd sida har RPC-namnet');
assert(html.includes('zeus_funktion_bestallning'),'byggd sida har tabellnamnet');
for(const n of ['fbSektionHtml','fbSkicka','fbKort','fbArgsFranForm','Inget just nu','p_vad','p_varfor','p_prioritet','data-fb-oppna','data-inst','fbUtkast','fbSenasteHtml']){
 assert(src.includes(n),'64 saknar '+n);
}
assert.match(src,/sb\.rpc\(\s*'zeus_funktion_bestall'/);
assert.doesNotMatch(src,/p_project\s*:/);

const startJs=fs.readFileSync(path.join(__dirname,'src/js/00-start.js'),'utf8');
const escLine=startJs.split('\n').find(l=>l.startsWith('function esc(s)'));
assert(escLine,'esc saknas');
const escBag={};vm.runInNewContext(escLine+'; this.esc=esc;',escBag);
const esc=escBag.esc;

const argsSchema=JSON.parse(fs.readFileSync(path.join(__dirname,'../contracts/rpc/zeus_funktion_bestall.args.schema.json'),'utf8'));
const svarSchema=JSON.parse(fs.readFileSync(path.join(__dirname,'../contracts/views/zeus_funktion_bestallning.row.schema.json'),'utf8'));
const rpcSvar=JSON.parse(fs.readFileSync(path.join(__dirname,'../contracts/rpc/zeus_funktion_bestall.response.schema.json'),'utf8'));

function schemaCheck(s,v){
 if(s.const!==undefined&&v!==s.const)return false;
 if(s.enum&&!s.enum.includes(v))return false;
 if(s.type){
  const t=Array.isArray(s.type)?s.type:[s.type];
  if(!t.some(x=>x==='null'?v===null:x==='array'?Array.isArray(v):x==='object'?v!==null&&typeof v==='object'&&!Array.isArray(v):x==='integer'?Number.isInteger(v):x==='number'?typeof v==='number'&&Number.isFinite(v):typeof v===x))return false;
 }
 if(typeof v==='string'&&((s.minLength!==undefined&&[...v].length<s.minLength)||(s.maxLength!==undefined&&[...v].length>s.maxLength)||(s.pattern&&!new RegExp(s.pattern).test(v))))return false;
 if(v!==null&&typeof v==='object'&&!Array.isArray(v)){
  if((s.required||[]).some(k=>!Object.hasOwn(v,k)))return false;
  if(Object.entries(v).some(([k,x])=>s.properties?.[k]?!schemaCheck(s.properties[k],x):s.additionalProperties===false))return false;
 }
 return true;
}

const U='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const rpcCalls=[];
const ctx={
 esc,
 schemaCheck,
 tid:()=>'28 nov 15:00',
 toast:()=>{},
 confirm:()=>true,
 $:id=>{
  if(id==='vy')return ctx._vy;
  if(id==='fbStatus')return ctx._status;
  if(id==='fbVad')return {focus(){}};
  if(id==='fbSok')return null;
  return null;
 },
 FormData:class{constructor(form){this._f=form;}get(k){return this._f.get(k);}},
 sb:{rpc:async(name,args)=>{rpcCalls.push({name,args});return{data:{id:U,lage:'inkommen'},error:null};}},
 lasVy:async()=>[],
 ritaBeslut:function(){ctx._vy.innerHTML='<div id="beslutRoot">beslut</div>';},
 vyBeslut:async function(){ctx.ritaBeslut();},
 document:{createElement:tag=>({innerHTML:'',firstChild:null,childNodes:[],appendChild(){},set outerHTML(v){}}),addEventListener(){}},
 _vy:{innerHTML:'',querySelector(sel){if(sel==='#fbSektion')return ctx._sektion;return null;},insertAdjacentHTML(pos,html){ctx._vyHtml+=html;ctx._sektion={outerHTML:'',id:'fbSektion'};}},
 _vyHtml:'',
 _status:{textContent:''},
 _sektion:null,
};
vm.createContext(ctx);

// Ersätt @contract med inlästa scheman och stubba document före körning.
const kod=src
 .replace(/const FB_ARGS=@contract\("[^"]+"\);/,'const FB_ARGS='+JSON.stringify(argsSchema)+';')
 .replace(/const FB_SVAR=@contract\("[^"]+"\);/,'const FB_SVAR='+JSON.stringify(rpcSvar)+';')
 .replace(/const FB_RAD=@contract\("[^"]+"\);/,'const FB_RAD='+JSON.stringify(svarSchema)+';')
 .replace(/document\.addEventListener/g,'void 0&&document.addEventListener');

vm.runInContext(
 'const esc=(...a)=>this.esc(...a);\n'
 +'const schemaCheck=(...a)=>this.schemaCheck(...a);\n'
 +'const tid=(...a)=>this.tid(...a);\n'
 +'const toast=(...a)=>this.toast(...a);\n'
 +'const confirm=(...a)=>this.confirm(...a);\n'
 +'const $=(...a)=>this.$(...a);\n'
 +'const FormData=this.FormData;\n'
 +'const sb=this.sb;\n'
 +'const lasVy=(...a)=>this.lasVy(...a);\n'
 +'let ritaBeslut=(...a)=>this.ritaBeslut(...a);\n'
 +'let vyBeslut=(...a)=>this.vyBeslut(...a);\n'
 +'const document=this.document;\n'
 +kod
 +'\nthis.fbSektionHtml=fbSektionHtml;this.fbKort=fbKort;this.fbArgsFranForm=fbArgsFranForm;'
 +'this.fbSkicka=fbSkicka;this.fbText=fbText;this.fbLageHtml=fbLageHtml;this.FB_TOM=FB_TOM;'
 +'this.fbRader=()=>fbRader;this.fbSetRader=r=>{fbRader=r;fbFel=null;};this.ritaBeslut=ritaBeslut;'
 +'this.fbSetForm=(o,u)=>{fbFormOppet=!!o;fbUpptagen=!!u;};this.fbSetUtkast=u=>{fbUtkast=u;};'
 +'this.fbGetUtkast=()=>({...fbUtkast});this.fbFormOppet=()=>fbFormOppet;',
 ctx
);

// Tomt värde → Inget just nu
assert.equal(ctx.fbText(''),'Inget just nu');
assert.equal(ctx.fbText(null),'Inget just nu');
assert.equal(ctx.fbText('  Hej  '),'  Hej  ');

// XSS escapas, texten skrivs inte om
const xss='<img src=x onerror=alert(1)>';
const kort=ctx.fbKort({
 id:U,vad:xss,varfor:'Därför '+xss,prioritet:'hog',lage:'inkommen',
 byggplan_uppgift:null,pr_url:null,skapad_at:'2026-11-28T14:00:00Z',uppdaterad_at:null
});
assert.match(kort,/data-inst=/);
assert.match(kort,/Beställ funktion/);
assert.doesNotMatch(kort,/<img /);
assert.match(kort,/&lt;img src=x onerror=alert\(1\)&gt;/);
assert.match(kort,/Läge:<\/b> Inkommen/);

// Byggplan och PR-läge
assert.match(ctx.fbLageHtml({lage:'byggplan',byggplan_uppgift:'K9'}),/I byggplanen/);
assert.match(ctx.fbLageHtml({lage:'byggplan',byggplan_uppgift:'K9'}),/K9/);
assert.match(ctx.fbLageHtml({lage:'byggplan',byggplan_uppgift:null}),/Inget just nu/);
assert.match(ctx.fbLageHtml({lage:'pagar',pr_url:'https://github.com/Carneteg/Project-Zeus/pull/1153'}),/Öppna PR/);
assert.match(ctx.fbLageHtml({lage:'pagar',pr_url:null}),/Inget just nu/);

// Formulär → RPC-args inom kontrakt
const form={get:k=>({vad:'Ny sökpanel',varfor:'Svårt att hitta tak',prioritet:'hog'})[k]};
const args=ctx.fbArgsFranForm(form);
assert.deepEqual(args,{p_vad:'Ny sökpanel',p_varfor:'Svårt att hitta tak',p_prioritet:'hog'});
assert(schemaCheck(argsSchema,args),'args mot kontrakt');
assert(schemaCheck(rpcSvar,{id:U,lage:'inkommen'}),'svar mot kontrakt');
assert(schemaCheck(svarSchema,{
 id:U,vad:'Ny sökpanel',varfor:'Svårt att hitta tak',prioritet:'hog',lage:'inkommen',
 byggplan_uppgift:null,pr_url:null,skapad_at:'2026-11-28T14:00:00Z',uppdaterad_at:null
}),'rad mot kontrakt');

// Sektion har knapp och sök (för #1149); knappen döljs när formuläret är öppet
ctx.fbSetForm(false,false);
const sektion=ctx.fbSektionHtml();
assert.match(sektion,/data-fb-oppna/);
assert.match(sektion,/>Beställ funktion</);
assert.match(sektion,/data-fb-sok/);
assert.match(sektion,/Sök beställningar/);
ctx.fbSetForm(true,false);
ctx.fbSetUtkast({vad:'Utkast vad',varfor:'Utkast varför',prioritet:'hog'});
const oppen=ctx.fbSektionHtml();
assert.doesNotMatch(oppen,/data-fb-oppna/);
assert.match(oppen,/value="Utkast vad"/);
assert.match(oppen,/>Utkast varför</);
assert.match(oppen,/value="hog"[^>]* selected|selected[^>]*value="hog"/);
ctx.fbSetForm(true,true);
const sparar=ctx.fbSektionHtml();
assert.match(sparar,/id="fbVad"[^>]* disabled/);
assert.match(sparar,/id="fbVarfor"[^>]* disabled|required disabled/);
assert.match(sparar,/id="fbPrio"[^>]* disabled/);
ctx.fbSetForm(false,false);ctx.fbSetUtkast({vad:'',varfor:'',prioritet:'normal'});

(async()=>{
 // Skicka anropar rätt RPC en gång
 rpcCalls.length=0;
 ctx.fbSetRader([]);
 const ok=await ctx.fbSkicka({get:k=>({vad:'A',varfor:'B',prioritet:'normal'})[k]});
 assert.equal(ok,true);
 assert.equal(rpcCalls.length,1);
 assert.equal(rpcCalls[0].name,'zeus_funktion_bestall');
 assert.deepEqual(rpcCalls[0].args,{p_vad:'A',p_varfor:'B',p_prioritet:'normal'});

 // Negativ längd: för långt vad → inget RPC
 rpcCalls.length=0;
 const lang='x'.repeat(201);
 const failForm={get:k=>({vad:lang,varfor:'B',prioritet:'normal'})[k]};
 assert.equal(await ctx.fbSkicka(failForm),false);
 assert.equal(rpcCalls.length,0);

 console.log('test-v3-funktion-bestall: ok');
})().catch(e=>{console.error(e);process.exit(1);});
