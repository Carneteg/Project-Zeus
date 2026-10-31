// 147: arbetsläget visar vad som pågår, väntar och är stoppat. Saknad tabell eller synk visas som
// okänd, aldrig som att inget pågår; texter från databasen escapas.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('let arbetslageBeslut=');
assert(start>0&&start<html.indexOf('const ARBETSLAGE_FILER='),'beslutskön läses före arbetsläget');
const source=html.slice(start,html.indexOf('\n// ----------',start+10)>0?html.indexOf('\n// ----------',start+10):html.indexOf('</script>',start));
function setup(thinData,beslut){
 const nodes=new Map();
 const node=id=>{if(!nodes.has(id))nodes.set(id,{id,textContent:'',innerHTML:''});return nodes.get(id);};
 node('arbetslageBody');node('arbetslageSammanfattning');
 const ctx={$:node,thinData,esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  blockerDate:v=>'2026-10-22 12:00',Date,document:{}};
 vm.createContext(ctx);vm.runInContext(source,ctx);
 if(beslut!==undefined)vm.runInContext('arbetslageBeslut='+JSON.stringify(beslut),ctx);
 vm.runInContext('renderArbetslage()',ctx);
 return {sum:node('arbetslageSammanfattning').textContent,body:node('arbetslageBody').innerHTML};
}
const nu=new Date().toISOString();
const rad=(o)=>({typ:'pr',ordning:1,kalla:'github',synkad_at:nu,...o});
let t=setup({zeus_arbetslage:{error:false,rows:[
 rad({nyckel:'pr-157',lage:'pagar',sak:'Växelns webbsökning',ansvarig:'claude',pr:157,pr_lage:'utkast',ci:'kor',lank:'https://github.com/Carneteg/Project-Zeus/pull/157',ordning:1}),
 rad({nyckel:'pr-154',lage:'vantar',sak:'Workern följer kostnadsvägen',ansvarig:'tobias',vantar_pa:'Merge (Tobias)',pr:154,pr_lage:'utkast',ci:'gron',lank:'https://github.com/Carneteg/Project-Zeus/pull/154',ordning:2}),
 rad({nyckel:'drift-146',typ:'steg',lage:'stoppad',sak:'Köra 146 i drift',ansvarig:'tobias',vantar_pa:'Ditt ja',ordning:3}),
 rad({nyckel:'x',typ:'steg',lage:'ej_paborjad',sak:'<img src=x onerror=1>',ansvarig:'claude',nasta:'<script>x</script>',ordning:4})]}});
assert(t.sum.startsWith('1 pågår, 1 väntar och 1 är stoppade. 2 saker väntar på dig.'),t.sum);
assert(t.body.indexOf('Pågår nu')<t.body.indexOf('Väntar på något')&&t.body.indexOf('Väntar på något')<t.body.indexOf('Stoppat tills du beslutar'));
assert(t.body.includes('#154 · utkast')&&t.body.includes('CI grön')&&t.body.includes('Merge (Tobias)'));
assert(t.body.includes('al-du'),'det som väntar på ägaren markeras');
assert(!t.body.includes('<img')&&!t.body.includes('<script>'),'texter escapas');
assert(t.body.includes('Inget här just nu.'),'tomma filer säger det');
console.log('PASS arbetsläget grupperar per läge, markerar det som väntar på ägaren och escapar texter');
t=setup({zeus_arbetslage:{error:true,rows:[]}});
assert(t.sum.includes('migration 147')&&t.sum.includes('Okänt betyder inte att inget pågår'),t.sum);assert.equal(t.body,'');
t=setup({zeus_arbetslage:{error:false,rows:[]}});assert(t.sum.includes('inte skrivit något'),t.sum);
t=setup({zeus_arbetslage:{error:false,rows:[rad({nyckel:'a',lage:'pagar',sak:'x',ansvarig:'claude',synkad_at:'2026-01-01T00:00:00Z',lank:'https://github.com/a/b/pull/1',pr:1})]}});
assert(t.sum.includes('äldre än tre timmar'),t.sum);
t=setup({zeus_arbetslage:{error:false,rows:[rad({nyckel:'b',lage:'vantar',sak:'x',ansvarig:'codex',pr:2,lank:'javascript:alert(1)'})]}});
assert(!t.body.includes('javascript:'),'bara github-länkar');
console.log('PASS saknad tabell, tom synk och gammal synk visas som sådana; bara github-länkar');

// Steg 2: beslutskön (183) läses live ovanpå synkens rader.
const L='https://github.com/Carneteg/Project-Zeus/pull/';
const prRad=rad({nyckel:'pr-360',lage:'vantar',sak:'Arbetsläget live',ansvarig:'claude',vantar_pa:'CI körs',pr:360,pr_lage:'oppen',ci:'gron',lank:L+'360',ordning:1});
const fraga={id:'f1',typ:'merge_pr',rubrik:'Merga #360',vid_ja:'PR:en mergas när CI är grön.',pr_nummer:360,status:'vantar'};
t=setup({zeus_arbetslage:{error:false,rows:[prRad]}},[fraga]);
assert(t.sum.includes('1 sak väntar på dig')&&t.body.includes('Svara i beslutskön')&&t.body.includes('Om du säger ja: PR:en mergas'),t.sum);
assert(!t.body.includes('CI körs'),'köns fråga ersätter synkens väntar på');
t=setup({zeus_arbetslage:{error:false,rows:[prRad]}},[{...fraga,status:'ja'}]);
assert(t.body.includes('Ja · verkställs')&&t.body.includes('Mergas nu')&&t.sum.includes('Inget väntar på dig'),t.sum);
t=setup({zeus_arbetslage:{error:false,rows:[prRad]}},[{...fraga,id:'f2',typ:'drift_migration',rubrik:'Kör 184 i drift',pr_nummer:null,vid_ja:'Claude kör 184.'},{...fraga,status:'verkstalld'}]);
assert(t.body.indexOf('Stoppat tills du beslutar')<t.body.indexOf('Kör 184 i drift')&&t.sum.includes('1 är stoppade'),'en fråga utan PR står under stoppat');
assert(t.body.includes('CI körs'),'en verkställd fråga ändrar inget');
t=setup({zeus_arbetslage:{error:false,rows:[{...prRad,lage:'klar',pr_lage:'mergad'}]}},[fraga]);
assert(!t.body.includes('Svara i beslutskön'),'en mergad PR påverkas inte av en kvarglömd fråga');
t=setup({zeus_arbetslage:{error:false,rows:[prRad]}},false);
assert(t.sum.includes('Beslutskön kunde inte läsas'),t.sum);
t=setup({zeus_arbetslage:{error:false,rows:[prRad]}},[{...fraga,rubrik:'<img src=x onerror=1>',pr_nummer:null}]);
assert(!t.body.includes('<img'),'köns texter escapas');
console.log('PASS beslutskön live i arbetsläget: väntar på dig, verkställs, fråga utan PR, läsfel och escaping');
