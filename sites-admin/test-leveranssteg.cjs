// 124: leveranssteg. Andelar per läge, projektet visas aldrig som självständigt med
// manuella eller blockerade steg, knapparna följer läget och texten tolkas aldrig som HTML.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const LEVERANSSTEG_LAGE=');
const source=html.slice(start,html.indexOf('async function loadLeveranssteg(',start)).replace(/^let leveransstegBusy.*$/m,'var leveransstegBusy=false;');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))};
vm.createContext(ctx);vm.runInContext(source,ctx);
const id=n=>'7a0c0000-0000-4000-8000-00000000012'+n;
const steg=[
 {steg_id:id(1),titel:'Sidan byggs',lage:'automatiskt',lage_version:2,status:'oppen',redo:true,vantar_pa:[],instruktion:[],aterkommande:'engang'},
 {steg_id:id(2),titel:'Stripe-kontot <b>',lage:'manuellt_godkant',lage_version:2,status:'oppen',redo:true,vantar_pa:[],instruktion:['Skapa kontot <script>'],uppskattad_min:15,aterkommande:'veckovis',verifiering:'Kontot syns'},
 {steg_id:id(3),titel:'Nyhetsbrevet',lage:'blockerat',lage_version:1,status:'oppen',redo:true,vantar_pa:[],instruktion:[],aterkommande:'engang',foreslaget_lage:'manuellt_godkant',forslag_motivering:'Kan skickas för hand',konsekvens_blockerad:'Inga återkommande kunder'},
 {steg_id:id(4),titel:'Produkten läggs upp',lage:'manuellt_godkant',lage_version:2,status:'oppen',redo:false,vantar_pa:[id(2)],instruktion:['Lägg upp'],aterkommande:'engang'}];
const A=ctx.leveransstegAndelar(steg,{sjalvstandig:false});
assert.strictEqual(JSON.stringify([A.automatiskt,A.manuellt_godkant,A.blockerat,A.total,A.sjalvstandig]),JSON.stringify([1,2,1,4,false]));
const out=ctx.leveransstegHtml(steg,{sjalvstandig:false},{aterkommande_min_manad:52,faktisk_min_30d:12});
assert(out.includes('1 av 4 automatiskt')&&out.includes('2 manuellt godkänt')&&out.includes('1 blockerat'),'andelarna visas');
assert(out.includes('inte självständigt'),'aldrig självständigt med manuella eller blockerade steg');
assert(!out.includes('<b>')&&!out.includes('<script>'),'text ur stegen tolkas aldrig som HTML');
assert(out.includes('Zeus föreslår: Manuellt godkänt')&&out.includes('Inga återkommande kunder'),'förslag och konsekvens visas');
assert(out.includes('Väntar på: Stripe-kontot'),'beroendet visas med stegets namn');
assert(out.includes('52 min i månaden')&&out.includes('12 min kvitterat'),'manuell tid visas');
const li=n=>out.split('data-lev-steg="'+id(n)+'"')[1].split('data-lev-steg=')[0];
assert(li(2).includes('data-lev-kvittera=')&&!li(2).includes('data-lage="manuellt_godkant"'),'ett manuellt steg som är redo kan kvitteras');
assert(!li(4).includes('data-lev-kvittera='),'ett steg som väntar kan inte kvitteras');
assert(li(3).includes('data-lage="manuellt_godkant" data-version="1"'),'beslutet bär versionen ägaren såg');
const kv=ctx.leveransstegHtml([{...steg[1],status:'kvitterad'}],null,null);
assert(kv.includes('data-lev-verifiera=')&&kv.includes('data-ok="0"')&&!kv.includes('data-lev-besluta='),'ett kvitterat steg verifieras eller underkänns');
const klar=ctx.leveransstegHtml([{...steg[0],status:'klar'}],{sjalvstandig:true},null);
assert(klar.includes('Alla steg är automatiska')&&!klar.includes('<button'),'ett klart steg har inga knappar');
assert(!ctx.leveransstegAndelar([steg[0]],{sjalvstandig:false}).sjalvstandig,'databasens svar vinner om det säger inte självständigt');
assert(ctx.leveransstegHtml(null).includes('kunde inte hämtas'),'okänt visas som okänt');
assert(ctx.leveransstegHtml([]).includes('Inga leveranssteg'));
console.log('PASS leveranssteg: andelar, aldrig självständigt med manuella eller blockerade steg, knappar efter läge och escapad text');
