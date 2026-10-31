// 124: leveranssteg. Andelar per läge, projektet visas aldrig som självständigt med
// manuella eller blockerade steg, knapparna följer läget och stegets version, Zeus
// förslag efter ägarens beslut visas separat, återkommande steg får nästa period,
// automatiska steg kopplas och verifieras, och texten tolkas aldrig som HTML.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const LEVERANSSTEG_LAGE=');
const source=html.slice(start,html.indexOf('async function loadLeveranssteg(',start)).replace(/^let leveransstegBusy.*$/m,'var leveransstegBusy=false;');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))};
vm.createContext(ctx);vm.runInContext(source,ctx);
const id=n=>'7a0c0000-0000-4000-8000-00000000012'+n;
const bas={lage_version:2,version:5,period:1,status:'oppen',redo:true,vantar_pa:[],instruktion:[],aterkommande:'engang',agarbeslutat:true,forslag_detaljer:null,forslag_vantar_pa:[],uppdrag_id:null,uppdrag_status:null};
const steg=[
 {...bas,steg_id:id(1),titel:'Sidan byggs',lage:'automatiskt'},
 {...bas,steg_id:id(2),titel:'Stripe-kontot <b>',lage:'manuellt_godkant',instruktion:['Skapa kontot <script>'],uppskattad_min:15,aterkommande:'veckovis',verifiering:'Kontot syns',
  forslag_detaljer:{instruktion:['Öppna den nya vyn <i>']},forslag_vantar_pa:[id(3)]},
 {...bas,steg_id:id(3),titel:'Nyhetsbrevet',lage:'blockerat',lage_version:1,version:1,agarbeslutat:false,foreslaget_lage:'manuellt_godkant',forslag_motivering:'Kan skickas för hand',konsekvens_blockerad:'Inga återkommande kunder'},
 {...bas,steg_id:id(4),titel:'Produkten läggs upp',lage:'manuellt_godkant',redo:false,vantar_pa:[id(2)],instruktion:['Lägg upp']}];
const A=ctx.leveransstegAndelar(steg,{sjalvstandig:false});
assert.strictEqual(JSON.stringify([A.automatiskt,A.manuellt_godkant,A.blockerat,A.total,A.sjalvstandig]),JSON.stringify([1,2,1,4,false]));
const out=ctx.leveransstegHtml(steg,{sjalvstandig:false},{aterkommande_min_manad:52,faktisk_min_30d:12,faktisk_min_totalt:19},[]);
assert(out.includes('1 av 4 automatiskt')&&out.includes('2 manuellt godkänt')&&out.includes('1 blockerat'),'andelarna visas');
assert(out.includes('inte självständigt'),'aldrig självständigt med manuella eller blockerade steg');
assert(!out.includes('<b>')&&!out.includes('<script>')&&!out.includes('<i>'),'text ur stegen tolkas aldrig som HTML');
assert(out.includes('Zeus föreslår: Manuellt godkänt')&&out.includes('Inga återkommande kunder'),'förslag före ägarbeslut och konsekvens visas');
assert(out.includes('Väntar på: Stripe-kontot'),'beroendet visas med stegets namn');
assert(out.includes('52 min i månaden')&&out.includes('12 min kvitterat')&&out.includes('19 min totalt'),'manuell tid visas');
const li=(o,n)=>o.split('data-lev-steg="'+id(n)+'"')[1].split('data-lev-steg=')[0];
assert(li(out,2).includes('data-lev-kvittera=')&&!li(out,2).includes('data-lev-besluta="'+id(2)+'" data-lage="manuellt_godkant"'),'ett manuellt steg som är redo kan kvitteras');
assert(!li(out,4).includes('data-lev-kvittera='),'ett steg som väntar kan inte kvitteras');
assert(li(out,3).includes('data-lage="manuellt_godkant" data-version="1"'),'beslutet bär stegets version');
assert(li(out,1).includes('data-version="5"'),'versionen är stegets version, inte lägesversionen');
// Zeus nya förslag efter ägarens beslut är separat och antas med en egen knapp.
assert(li(out,2).includes('Zeus nya förslag')&&li(out,2).includes('Öppna den nya vyn')&&li(out,2).includes('Ska också vänta på: Nyhetsbrevet'));
assert(li(out,2).includes('data-lev-anta="'+id(2)+'" data-lage="manuellt_godkant" data-version="5"'),'förslaget antas mot aktuell version');
assert(!li(out,3).includes('data-lev-anta'),'inget separat förslag före ägarens första beslut');
// Komplettera: ett synligt formulär med ägarens underlag.
assert(li(out,3).includes('data-lev-komplettera="'+id(3)+'" data-version="1"')&&li(out,3).includes('name="instruktion"'),'ett ofullständigt förslag kan kompletteras');
// Återkommande: nästa period när perioden är klar, aldrig för engångssteg.
const klarAter=ctx.leveransstegHtml([{...steg[1],status:'klar',period:2,forslag_detaljer:null,forslag_vantar_pa:[]}],null,null,[]);
assert(klarAter.includes('data-lev-period="'+id(2)+'" data-period="3"')&&klarAter.includes('Öppna period 3')&&klarAter.includes('period 2'));
const klarEng=ctx.leveransstegHtml([{...steg[0],status:'klar'}],{sjalvstandig:true},null,[]);
assert(klarEng.includes('Alla steg är automatiska')&&!klarEng.includes('<button'),'ett klart engångssteg har inga knappar');
// Automatiskt: koppla ett projektuppdrag, verifiera först när det är slutfört.
const upp=[{id:id(8),status:'pending',projekt_typ:'bygg',created_at:'2026-10-19T08:00:00Z'},{id:id(9),status:'failed',projekt_typ:'bygg',created_at:'2026-10-19T07:00:00Z'}];
const utan=ctx.leveransstegHtml([steg[0]],null,null,upp);
assert(utan.includes('data-lev-koppla="'+id(1)+'"')&&utan.includes('value="'+id(8)+'"')&&!utan.includes('value="'+id(9)+'"')&&!utan.includes('data-lev-verifiera'),'bara uppdrag som inte misslyckats kan kopplas');
const pagar=ctx.leveransstegHtml([{...steg[0],uppdrag_id:id(8),uppdrag_status:'running'}],null,null,upp);
assert(pagar.includes('Periodens uppdrag: running')&&!pagar.includes('data-lev-verifiera')&&!pagar.includes('data-lev-koppla'),'ingen verifiering innan uppdraget är slutfört');
const slut=ctx.leveransstegHtml([{...steg[0],uppdrag_id:id(8),uppdrag_status:'completed'}],null,null,upp);
assert(slut.includes('data-lev-verifiera="'+id(1)+'" data-ok="1"'),'ett slutfört uppdrag kan verifieras');
const fel=ctx.leveransstegHtml([{...steg[0],uppdrag_id:id(9),uppdrag_status:'failed'}],null,null,upp);
assert(fel.includes('data-lev-koppla='),'ett misslyckat uppdrag kan ersättas');
const kv=ctx.leveransstegHtml([{...steg[1],status:'kvitterad',forslag_detaljer:null,forslag_vantar_pa:[]}],null,null,[]);
assert(kv.includes('data-lev-verifiera=')&&kv.includes('data-ok="0"')&&!kv.includes('data-lev-besluta='),'ett kvitterat steg verifieras eller underkänns');
assert(!ctx.leveransstegAndelar([steg[0]],{sjalvstandig:false}).sjalvstandig,'databasens svar vinner om det säger inte självständigt');
assert(ctx.leveransstegHtml(null).includes('kunde inte hämtas'),'okänt visas som okänt');
assert(ctx.leveransstegHtml([]).includes('Inga leveranssteg'));
// Ett klick: Zeus förslag godkänns utan motivering att skriva (Tobias 2026-10-31).
assert(out.includes('1 steg väntar på ditt godkännande')&&out.includes('data-lev-godkann-alla')&&out.includes('Godkänn Zeus förslag för alla 1 steg'),'knapp för alla förslag');
assert(li(out,3).includes('data-lev-godkann="'+id(3)+'"')&&li(out,3).includes('Godkänn Zeus förslag: Manuellt godkänt'),'ett klick per steg');
assert(li(out,3).includes('<details class="lev-andra"><summary>Ändra läge själv</summary>'),'övriga lägen under Ändra läge själv');
assert(!li(out,1).includes('data-lev-godkann=')&&!li(out,2).includes('data-lev-godkann='),'inget förslag efter ägarens beslut eller samma läge');
assert(!ctx.leveransstegHtml([steg[0]],null,null,[]).includes('data-lev-godkann-alla'),'ingen allt-knapp utan förslag');
assert(ctx.leveransstegAutoMotivering('automatiskt').length>=10,'motiveringen klarar 10 tecken');
console.log('PASS leveranssteg: andelar, version, separata förslag, komplettering, perioder, koppling och verifiering, escapad text');
