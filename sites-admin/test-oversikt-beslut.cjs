// Slice 4: Översiktens beslutsyta, Vad händer nu och tre siffror (src/js/25-oversikt-v2.js).
const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const J=v=>JSON.parse(JSON.stringify(v)); // värden ur vm-kontexten jämförs som data
const source=fs.readFileSync(__dirname+'/src/js/25-oversikt-v2.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Översikt DOM ----------'));
function ctx(over){
 const noder={overviewRun:{textContent:'Köragent online'},overviewNext:{textContent:'Ingen schemaläggning',innerHTML:'',querySelector:()=>null}};
 const c={esc:s=>String(s).replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch])),
  $:id=>noder[id]||null,thinMoney:v=>Number(v).toFixed(2)+' kr',kr:v=>Math.round(v)+' kr',
  ideaReady:true,ideaRows:[],ideaRecommendation:r=>r.board_kod?{kalla:'Styrelsen',text:'Kör'}:null,ideaProcess:()=>({lage:'blockerad',orsak:'Styrelsen misslyckades.'}),
  statusBlockers:()=>({current:[],history:[],unknown:[]}),commandApprovalCount:0,commandActiveTasks:0,PF:{loaded:true,requests:[],budget:null,projects:[]},portfoljIntakt:null,...over};
 vm.createContext(c);vm.runInContext(helper,c);c.noder=noder;return c;
}
// En rad per beslut, med chip, underlag och åtgärd; texten escapas.
let c=ctx({ideaRows:[{titel:'<img>Bot',status:'vantar_godkannande',board_kod:'KÖR'},{titel:'Fast',status:'analys'}],statusBlockers:()=>({current:[{text:'1 uppdrag i felkön',href:'#card-drift'}],history:[],unknown:[]})});
let b=c.oversiktBeslut();
assert.deepEqual(J(b.rader.map(r=>[r.chip,r.text,r.atgard,r.href])),[['Behöver dig','<img>Bot','Besluta','#ideas'],['Fastnat','Fast','Välj väg','#ideas'],['Fastnat','1 uppdrag i felkön','Åtgärda','#card-drift']]);
let html=c.oversiktBeslutHtml(b);
assert(!html.includes('<img>')&&html.includes('&lt;img&gt;Bot'),'titlar escapas');
assert(html.includes('Styrelsen rekommenderar: Kör'));
assert.equal((html.match(/class="beslut-rad"/g)||[]).length,3,'en rad per beslut');
// Okända källor räknas aldrig som att inget väntar.
c=ctx({ideaReady:false,commandApprovalCount:null,PF:{loaded:false},statusBlockers:()=>({current:[],history:[],unknown:['felkön']})});
b=c.oversiktBeslut();assert.deepEqual(J(b.rader),[]);
assert.deepEqual(J(b.okanda),['idébeslut','felkön','uppdragsgodkännanden','projektbeslut']);
assert(c.oversiktBeslutHtml(b).includes('Okänt räknas inte som att inget väntar'));
// Vad händer nu: exakt tre rader; okänt arbete och nödstopp visas som okänt.
c=ctx({commandActiveTasks:null});c.noder.overviewRun.textContent='Status kunde inte hämtas';
let nu=c.oversiktHanderNu();assert.deepEqual(J(nu.map(r=>r.rubrik)),['Pågående arbete','Nästa schemalagda körning','Nödstopp']);
assert.equal(nu[0].text,'Okänt om arbete pågår');assert.equal(nu[2].text,'Nödstoppets läge är okänt');
c=ctx({commandActiveTasks:2});c.noder.overviewRun.textContent='Nödstopp aktiverat';nu=c.oversiktHanderNu();
assert.equal(nu[0].text,'2 uppdrag körs eller väntar');assert.match(nu[2].text,/^Nödstopp är på/);
// Tre siffror: okänt är "Okänt", aldrig 0; budgeten får en andel för stapeln; partiell intäkt är "minst".
c=ctx();let s=c.oversiktSiffror();
assert.equal(s.kor.varde,'Ja');assert.equal(s.budget.varde,'Okänt');assert.equal(s.budget.andel,null);assert.equal(s.verifierad.varde,'Okänt');
c=ctx({PF:{loaded:true,requests:[],budget:{total_sek:25,cap_sek:100}},portfoljIntakt:{summa:{a:100,b:50},partiell:true}});s=c.oversiktSiffror();
assert.equal(s.budget.varde,'25.00 kr');assert.equal(s.budget.andel,0.25);assert.equal(s.verifierad.varde,'minst 150 kr');
c=ctx({portfoljIntakt:{fel:true}});assert.equal(c.oversiktSiffror().verifierad.varde,'Okänt','en läsning med fel är okänd, inte 0');
// Inga uppdateringsknappar i Översikten och ingen egen siffra utanför de tre.
assert(!/Uppdatera/.test(helper.replace(/\/\/.*$/gm,'')),'Översikten ritar inga Uppdatera-knappar');
// Leveranssteg som väntar (Tobias 2026-10-31): en rad per projekt med Godkänn steg; läsfel är okänt.
c=ctx({});vm.runInContext("oversiktSteg=[{project_id:'p1',projekt:'Polymorphic <b>',n:4}]",c);
let lb=c.oversiktBeslut();assert.equal(lb.rader.length,1);assert.equal(lb.rader[0].atgard,'Godkänn steg');assert.equal(lb.rader[0].steg,'p1');
let lh=c.oversiktBeslutHtml(lb);assert(lh.includes('data-oversikt-steg="p1"')&&lh.includes('4 leveranssteg väntar')&&!lh.includes('<b>Polymorphic <b>'));
vm.runInContext('oversiktSteg=null',c);assert(c.oversiktBeslut().okanda.includes('leveranssteg'));
vm.runInContext('oversiktSteg=undefined',c);assert(!c.oversiktBeslut().okanda.includes('leveranssteg'),'inte läst än är inte ett läsfel');
console.log('PASS Översikten: en rad per beslut, okänt som okänt, tre rader nu och tre siffror');
