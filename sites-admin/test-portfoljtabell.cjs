const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/24d-portfoljtabell.js','utf8');
const huvud=fs.readFileSync(__dirname+'/src/js/24c-projekthuvud.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Portföljtabell DOM ----------'));
const ctx={};vm.createContext(ctx);
vm.runInContext(huvud.slice(0,huvud.indexOf('// ---------- Projekthuvud DOM ----------'))+helper
  +';this.portfoljFasIndex=portfoljFasIndex;this.portfoljOmradeAntal=portfoljOmradeAntal;this.portfoljNastaSteg=portfoljNastaSteg;this.portfoljAntalPerFilter=portfoljAntalPerFilter;this.projektOmradePoster=projektOmradePoster;',ctx);

assert.equal(ctx.portfoljFasIndex('Idé'),0);
assert.equal(ctx.portfoljFasIndex('Lansering'),3);
assert.equal(ctx.portfoljFasIndex('Pausat'),-1,'pausat står utanför fasstegen');
const poster=ctx.projektOmradePoster('p',[{board_project_id:'p',source:'projekt',projekt_typ:'marknad',status:'completed',goal:'Inlägg'}],[{namn:'Sida',status:'finns'},{namn:'Sms',status:'saknas'}],[{text:'Sök',status:'mottagen'}]);
assert.deepEqual({...ctx.portfoljOmradeAntal(poster,'produkt')},{byggt:1,pagar:1,backlogg:1});
assert.deepEqual({...ctx.portfoljOmradeAntal(poster,'marknad')},{byggt:1,pagar:0,backlogg:0});
assert.equal(ctx.portfoljOmradeAntal(poster,'forsaljning'),null,'inget registrerat är ej igång, inte 0 · 0 · 0');
assert.equal(ctx.portfoljOmradeAntal(poster,'support'),null,'support har ingen källa ännu');

const n=ctx.portfoljNastaSteg;
assert.deepEqual({...n({id:'p',status:'aktiv',next_action:'Tre samtal'},{kraver_atgard:'Godkänn krav'},[])},{du:true,text:'Väntar på dig: Godkänn krav'},'det som väntar på ägaren går först');
assert.deepEqual({...n({id:'p',status:'aktiv',next_action:'Tre samtal'},null,[{board_project_id:'p',status:'running',goal:'Bygg sök',created_at:'2026-10-27T10:00:00Z'}])},{du:false,text:'Zeus: Bygg sök'});
assert.deepEqual({...n({id:'p',status:'aktiv',next_action:'Tre samtal'},null,[])},{du:false,text:'Tre samtal'});
assert.deepEqual({...n({id:'p',status:'aktiv'},null,[])},{du:false,text:'Inget nästa steg registrerat'});
assert.deepEqual({...n({id:'p',status:'dödad'},null,[])},{du:false,text:'Avvecklat'});
assert.deepEqual({...ctx.portfoljAntalPerFilter([{status:'aktiv'},{status:'aktiv'},{status:'pausad'},{status:'dödad'}])},{aktiv:2,pausad:1,dödad:1});

// Hela tabellen: ett aktivt projekt med karta, ett där kartan inte kunde läsas, ett pausat och ett avvecklat.
function rita({kartaFel=false,filter=null,forloppFel=false,olast=false}={}){
  const host={innerHTML:''},lyssnare=[];
  const dom={$:id=>id==='pfTabell'?host:null,esc:x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
    document:{createElement:()=>({}),head:{append(){}},addEventListener:(t,f)=>lyssnare.push(f)},
    daysBetween:(a,b)=>Math.floor((b-a)/86400000),kr:v=>Math.round(v).toLocaleString('sv-SE')+' kr',
    trafficLight:p=>p.goal_deadline==='passerad'?{cls:'red',text:'Deadline passerad för 3 dagar sedan'}:{cls:'green',text:''},
    projectEconomy:id=>({verifieradTotal:id==='a'?1200:0}),projektOversiktHtml:()=>'',projektUtvecklingHtml:()=>'',renderProjects:()=>{},openProject:id=>{dom.oppnat=id;},
    pfFel:olast?'nätverksfel':null,sb:null,loadPortfolio:async()=>false,schemaCheck:()=>true,SYSTEMKARTA_SCHEMAS:{row:{}},loadThin:async()=>{},
    thinData:{zeus_projekt_forlopp:forloppFel?{rows:[],error:true}:{rows:[{project_id:'a',kraver_atgard:'Godkänn produktkraven'}],error:false},zeus_projekt_tillagg_status:{rows:[],error:false}},
    PF:{loaded:!olast,tasks:[{board_project_id:'a',source:'projekt',projekt_typ:'marknad',status:'running',goal:'Annonstest',created_at:'2026-10-27T09:00:00Z'}],
      projects:[
        {id:'a',name:'Bokningssida',status:'aktiv',phase:'Bygge',phase_since:new Date(Date.now()-5*86400000).toISOString(),thesis:'Bokning för frisörer',waiting_on_owner:false},
        {id:'b',name:'Elpris',status:'aktiv',phase:'Validering',phase_since:new Date().toISOString(),thesis:null,next_action:'Tre pilotsamtal',goal_deadline:'passerad',keep_alive_reason:'Två piloter'},
        {id:'c',name:'Pausad sak',status:'pausad',phase:'Pausat',phase_since:new Date().toISOString()},
        {id:'d',name:'Gammal',status:'dödad',phase:'Avvecklat',phase_since:new Date().toISOString()}]}};
  // forloppRad som i 19-projektforlopp.js: undefined vid läsfel, null när projektet saknar rad.
  dom.forloppRad=pid=>{const d=dom.thinData.zeus_projekt_forlopp;return d&&!d.error?d.rows.find(r=>r.project_id===pid)||null:undefined;};
  dom.projektTillaggRader=pid=>{const d=dom.thinData.zeus_projekt_tillagg_status;return d.error?undefined:d.rows.filter(r=>r.project_id===pid);};
  vm.createContext(dom);
  vm.runInContext(huvud+'\n'+source.replace('let portfoljFilter=\'aktiv\';','let portfoljFilter='+JSON.stringify(filter||'aktiv')+';')
    +';this.renderPortfoljTabell=renderPortfoljTabell;this.projektKartor=projektKartor;',dom);
  dom.projektKartor.a=kartaFel?{at:Date.now(),fel:true}:{at:Date.now(),komponenter:[{namn:'Sida',status:'finns'},{namn:'Sms',status:'saknas'}]};
  dom.projektKartor.b={at:Date.now(),komponenter:null};
  dom.projektKartor.c={at:Date.now(),komponenter:null};
  dom.renderPortfoljTabell();
  return {html:host.innerHTML,dom,lyssnare};
}
{
  const {html,dom,lyssnare}=rita();
  const rad=id=>html.slice(html.indexOf('data-pft-projekt="'+id+'"'),html.indexOf('</tr>',html.indexOf('data-pft-projekt="'+id+'"')));
  assert(html.includes('aria-pressed="true">Aktiva · 2<')&&html.includes('Pausade · 1')&&html.includes('Avvecklade · 1'),'filtret räknar projekten per status');
  assert(!html.includes('Pausad sak')&&!html.includes('Gammal'),'standardfiltret visar bara aktiva');
  assert(html.includes('<h3>Väntar på dig · 1</h3>')&&html.includes('<b>Bokningssida:</b> Godkänn produktkraven'),'det som väntar på dig står överst');
  assert(html.indexOf('Bokningssida')<html.indexOf('Elpris'));
  const a=rad('a');
  assert(a.includes('<b>Bygge</b> i 5 dagar'),'fas och dagar i fasen');
  assert(a.includes('class="klar"')&&a.includes('class="nu"'),'fasstegen visar klara och nuvarande fas');
  assert(a.includes('aria-label="Produkt: 1 byggt, 1 pågår, 0 backlogg"'),'produkten räknas från systemkartan');
  assert(a.includes('aria-label="Marknadsföring: 0 byggt, 1 pågår, 0 backlogg"'),'marknadsföringen räknas från uppdragen');
  assert(a.includes('aria-label="Försäljning: ej igång"')&&a.includes('ej igång</span>'),'försäljning och support är ej igång');
  assert(/1\s200 kr/.test(a),'verifierad intäkt');
  assert(a.includes('pft-nasta du')&&a.includes('Väntar på dig: Godkänn produktkraven'));
  const b=rad('b');
  assert(b.includes('Tre pilotsamtal')&&b.includes('Lever vidare trots missat mål: Två piloter')&&b.includes('Deadline passerad'),'nästa steg, varning och deadline syns i raden');
  assert(b.includes('Projektbeskrivning saknas.'),'tomt är tomt, inget påhittat');
  // Ett klick på raden öppnar projektsidan.
  const tr={dataset:{pftProjekt:'a'}};
  lyssnare.forEach(f=>f({target:{closest:s=>s==='tr[data-pft-projekt]'?tr:null}}));
  assert(a.includes('<a href="#projekt/a">Bokningssida</a>'),'namnet är en länk till projektsidan');
  assert.equal(dom.oppnat,'a');
}
{
  const {html}=rita({kartaFel:true});
  const a=html.slice(html.indexOf('data-pft-projekt="a"'));
  assert(a.slice(0,a.indexOf('</tr>')).includes('pft-okant'),'en oläsbar systemkarta gör produkten okänd, inte tom');
}
{
  const {html}=rita({forloppFel:true});
  assert(html.includes('Förloppet kunde inte läsas'),'ett läsfel i förloppet sägs ut');
  assert(!html.includes('Väntar på dig · '),'ingen falsk väntar-ruta när förloppet är okänt');
}
{
  const {html}=rita({olast:true});
  assert(html.includes('Portföljen kunde inte hämtas: nätverksfel')&&html.includes('okänt, inte tomt'),'en misslyckad första läsning visas som okänd, inte som Laddar eller tomt');
  assert(!html.includes('<table'));
}
{
  const {html}=rita({filter:'pausad'});
  assert(html.includes('Pausad sak')&&!html.includes('Bokningssida</button>'),'filtret byter urval');
}
assert(!source.includes('var(--blue)'),'bara färgtoken som finns i Kommandobryggan');
assert(!/service_role|SUPABASE_SERVICE|\.rpc\(|\.insert\(|\.update\(|\.delete\(/.test(source),'portföljtabellen läser bara');
assert(source.includes("renderProjects=function(){portfoljRenderProjects.apply(this,arguments);renderPortfoljTabell();};"),'tabellen ritas om när portföljen har lästs');
assert(fs.readFileSync(__dirname+'/src/layout.html','utf8').includes('data-view="projects" hidden><section class="card" id="card-portfolj-tabell"><h2>Projektportfölj</h2><div id="pfTabell">'),'portföljtabellen står överst i fliken Projekt');

const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(fs.readFileSync(__dirname+'/index.html','utf8').includes(source),'den byggda enkelfilen innehåller portföljtabellen');
console.log('PASS portföljtabell: fas, status, områden, intäkt och nästa steg per projekt, fail-closed');
