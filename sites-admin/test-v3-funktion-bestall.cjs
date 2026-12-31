// K9 / #1153: Beställ funktion i Beslutskön.
// Prov: kontrakt, formulärfält, lägesetiketter, ordagrann text (esc), RPC-args och
// att saknat värde blir "Inget just nu". Rättning efter granskning: inställnings-
// sökningen (#1149) hittar beställningarna, "saknas i drift" bara för saknad-koder,
// och listan läses om efter nätfel eller svar utanför kontraktet.
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const src=fs.readFileSync(path.join(__dirname,'v3/src/js/64-funktion-bestall.js'),'utf8');
const html=fs.readFileSync(path.join(__dirname,'v3/index.html'),'utf8');
assert(html.includes('Beställ funktion'),'byggd sida har knappen');
assert(html.includes('zeus_funktion_bestall'),'byggd sida har RPC-namnet');
assert(html.includes('zeus_funktion_bestallning'),'byggd sida har tabellnamnet');
for(const n of ['fbSektionHtml','fbSkicka','fbKort','fbArgsFranForm','Inget just nu','p_vad','p_varfor','p_prioritet','data-fb-oppna','data-fb-ga','fbUtkast','fbSenasteHtml','fbSokTraffar','fbInstTraffHtml']){
 assert(src.includes(n),'64 saknar '+n);
}
assert.match(src,/sb\.rpc\(\s*'zeus_funktion_bestall'/);
assert.doesNotMatch(src,/p_project\s*:/);
// Ingen egen sökning i Beslut och inget data-inst (det hör till inställningsregistret).
assert.doesNotMatch(src,/data-inst/);
assert.doesNotMatch(src,/data-fb-sok|fbSok\b/);
// Inget brett fel-regex som gör "permission denied for function" till "saknas i drift".
assert.doesNotMatch(src,/could not find\|does not exist\|PGRST\|function/);
const fkSrc=fs.readFileSync(path.join(__dirname,'v3/src/js/61-forenklad.js'),'utf8');
const instSrc=fs.readFileSync(path.join(__dirname,'v3/src/js/47-zeus-installningar.js'),'utf8');
assert.match(fkSrc,/id="fkBestTraffar"/,'inställningssökningen har plats för beställningar');
assert.match(instSrc,/fbLas\(\)/,'inställningsvyn läser beställningarna');
assert(html.includes('fkBestTraffar')&&html.includes('fbInstTraffHtml'),'byggd sida har sökträffarna');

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
 lasVy:async()=>{ctx._lasAnrop++;if(ctx._lasFel)throw ctx._lasFel;return ctx._lasData||[];},
 _lasAnrop:0,_lasFel:null,_lasData:null,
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
 +'this.fbGetUtkast=()=>({...fbUtkast});this.fbFormOppet=()=>fbFormOppet;'
 +'this.fbLas=fbLas;this.fbFel=()=>fbFel;this.fbMeddelande=()=>fbMeddelande;this.fbSokTraffar=fbSokTraffar;'
 +'this.fbInstTraffHtml=fbInstTraffHtml;this.FB_SAKNAS=FB_SAKNAS;this.FB_LASFEL=FB_LASFEL;this.FB_SKICKFEL=FB_SKICKFEL;'
 +'this.FB_OBEKRAFTAT=FB_OBEKRAFTAT;',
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
assert.doesNotMatch(kort,/data-inst/);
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

// Sektion har knapp och hänvisar till inställningssökningen (#1149); knappen döljs när formuläret är öppet
ctx.fbSetForm(false,false);
const sektion=ctx.fbSektionHtml();
assert.match(sektion,/data-fb-oppna/);
assert.match(sektion,/>Beställ funktion</);
assert.doesNotMatch(sektion,/type="search"/);
assert.match(sektion,/href="#zeus\/installningar"/);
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

 // --- Rättning 1: inställningssökningen (#1149) hittar beställningarna ---
 const RAD2='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
 ctx.fbSetRader([
  {id:U,vad:'Driftbudget i sökningen',varfor:'Svårt att hitta',prioritet:'hog',lage:'byggplan',byggplan_uppgift:'K7',pr_url:null,skapad_at:'2026-11-28T14:00:00Z',uppdaterad_at:null},
  {id:RAD2,vad:'Annat <b>',varfor:'Något',prioritet:'lag',lage:'levererad',byggplan_uppgift:null,pr_url:null,skapad_at:'2026-11-27T14:00:00Z',uppdaterad_at:null}
 ]);
 assert.equal(ctx.fbSokTraffar('driftbudget').length,1);
 assert.equal(ctx.fbSokTraffar('levererad')[0].id,RAD2,'läget är sökbart');
 assert.equal(ctx.fbSokTraffar('beställ funktion').length,2);
 assert.equal(ctx.fbSokTraffar('').length,0,'tom sökning visar inga beställningar');
 const traff=ctx.fbInstTraffHtml('annat');
 assert.match(traff,new RegExp('href="#bygguppdrag" data-fb-ga="'+RAD2+'"'));
 assert.match(traff,/Annat &lt;b&gt;/);
 assert.doesNotMatch(traff,/<b>/);
 assert.match(traff,/Levererad/);
 assert.equal(ctx.fbInstTraffHtml('finnsinte'),'');
 // fkInstFiltrera ur 61 fyller #fkBestTraffar och räknar beställningarna.
 const fkKod=fkSrc.match(/function fkInstFiltrera\(varde\)\{[\s\S]*?\n\}/)[0];
 const el={fkInstAntal:{textContent:''},fkBestTraffar:{innerHTML:''}};
 const instRad={textContent:'Driftbudget Zeus egen drift',hidden:false};
 const fkCtx={
  $:id=>id==='vy'?{querySelectorAll:sel=>sel==='[data-inst]'?[instRad]:[]}:el[id]||null,
  fbSokTraffar:ctx.fbSokTraffar,fbInstTraffHtml:ctx.fbInstTraffHtml
 };
 vm.createContext(fkCtx);
 vm.runInContext('let fkInstSokOrd="";'+fkKod+';this.fkInstFiltrera=fkInstFiltrera;',fkCtx);
 fkCtx.fkInstFiltrera('driftbudget');
 assert.equal(el.fkInstAntal.textContent,'1 inställningar och 1 funktionsbeställning matchar');
 assert.match(el.fkBestTraffar.innerHTML,new RegExp('data-fb-ga="'+U+'"'),'sökningen visar beställningen med länk till Beslut');
 assert.match(el.fkBestTraffar.innerHTML,/Driftbudget i sökningen/);
 fkCtx.fkInstFiltrera('');
 assert.equal(el.fkBestTraffar.innerHTML,'');
 assert.equal(el.fkInstAntal.textContent,'1 inställningar matchar');

 // --- Rättning 2: "saknas i drift" bara för koderna som betyder saknad relation/funktion ---
 const lasFel=(code,msg)=>Object.assign(new Error(msg||'zeus_funktion_bestallning: kunde inte läsas'),{code});
 for(const kod of ['PGRST205','42P01','PGRST202','42883']){
  ctx._lasFel=lasFel(kod);await ctx.fbLas();
  assert.equal(ctx.fbFel(),ctx.FB_SAKNAS,'läsning '+kod+' → saknas');
 }
 for(const kod of ['42501','PGRST301','','57014']){
  ctx._lasFel=lasFel(kod);await ctx.fbLas();
  assert.equal(ctx.fbFel(),ctx.FB_LASFEL,'läsning '+(kod||'utan kod')+' → neutral');
 }
 assert.equal(ctx.FB_LASFEL,'Beställningarna kunde inte läsas.');
 ctx._lasFel=new Error('zeus_funktion_bestallning: en rad följer inte kontraktet');await ctx.fbLas();
 assert.match(ctx.fbFel(),/följer inte kontraktet/);
 ctx._lasFel=null;
 const skickaMed=async svar=>{
  ctx.sb.rpc=async()=>svar;ctx.fbSetRader([]);
  await ctx.fbSkicka({get:k=>({vad:'A',varfor:'B',prioritet:'normal'})[k]});
  return ctx.fbMeddelande();
 };
 assert.equal(await skickaMed({data:null,error:{code:'42501',message:'permission denied for function zeus_funktion_bestall'}}),ctx.FB_SKICKFEL);
 assert.equal(ctx.FB_SKICKFEL,'Beställningen kunde inte skickas.');
 assert.equal(await skickaMed({data:null,error:{code:'PGRST202',message:'Could not find the function public.zeus_funktion_bestall'}}),ctx.FB_SAKNAS);
 assert.equal(await skickaMed({data:null,error:{code:'42883',message:'function zeus_funktion_bestall does not exist'}}),ctx.FB_SAKNAS);
 assert.equal(await skickaMed({data:null,error:{code:'PGRST116',message:'JSON object requested, multiple (or no) rows returned'}}),ctx.FB_SKICKFEL);
 assert.equal(await skickaMed({data:null,error:{code:'P0001',message:'zeus_spärr: bara ägaren'}}),'Beställningen sparades inte: bara ägaren');

 // --- Rättning 3: nätfel och svar utanför kontraktet läser om listan; utkastet töms ---
 const inkommen={id:U,vad:'A',varfor:'B',prioritet:'normal',lage:'inkommen',byggplan_uppgift:null,pr_url:null,skapad_at:'2026-11-28T14:00:00Z',uppdaterad_at:null};
 for(const [namn,rpc] of [['nätfel',async()=>{throw new TypeError('Failed to fetch');}],['svar utanför kontraktet',async()=>({data:{ok:true},error:null})]]){
  ctx.sb.rpc=rpc;ctx.fbSetRader([]);ctx._lasData=[inkommen];ctx._lasAnrop=0;
  ctx.fbSetForm(true,false);ctx.fbSetUtkast({vad:'A',varfor:'B',prioritet:'normal'});
  assert.equal(await ctx.fbSkicka({get:k=>({vad:'A',varfor:'B',prioritet:'normal'})[k]}),false);
  assert.equal(ctx._lasAnrop,1,namn+': listan läses om');
  assert.equal(ctx.fbRader().length,1,namn+': raden som kom fram syns');
  assert.equal(ctx.fbMeddelande(),ctx.FB_OBEKRAFTAT);
  assert.deepEqual(ctx.fbGetUtkast(),{vad:'',varfor:'',prioritet:'normal'},namn+': utkastet töms');
  assert.equal(ctx.fbFormOppet(),false);
 }
 // Fel från databasen (inte sparad): ingen omläsning behövs, utkastet behålls.
 ctx.sb.rpc=async()=>({data:null,error:{code:'42501',message:'permission denied'}});ctx._lasAnrop=0;
 ctx.fbSetForm(true,false);ctx.fbSetUtkast({vad:'A',varfor:'B',prioritet:'normal'});
 await ctx.fbSkicka({get:k=>({vad:'A',varfor:'B',prioritet:'normal'})[k]});
 assert.equal(ctx._lasAnrop,0);
 assert.equal(ctx.fbGetUtkast().vad,'A');
 ctx._lasData=null;

 console.log('test-v3-funktion-bestall: ok');
})().catch(e=>{console.error(e);process.exit(1);});
