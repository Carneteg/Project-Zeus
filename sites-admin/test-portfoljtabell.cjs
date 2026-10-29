const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/24d-portfoljtabell.js','utf8');
const huvud=fs.readFileSync(__dirname+'/src/js/24c-projekthuvud.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Portföljtabell DOM ----------'));
const ctx={};vm.createContext(ctx);
vm.runInContext(huvud.slice(0,huvud.indexOf('// ---------- Projekthuvud DOM ----------'))+helper
  +';this.portfoljFasIndex=portfoljFasIndex;this.portfoljOmradeAntal=portfoljOmradeAntal;this.portfoljNastaSteg=portfoljNastaSteg;this.portfoljAntalPerFilter=portfoljAntalPerFilter;'
  +'this.projektOmradePoster=projektOmradePoster;this.portfoljIntaktText=portfoljIntaktText;this.portfoljSortera=portfoljSortera;',ctx);

assert.equal(ctx.portfoljFasIndex('Idé'),0);
assert.equal(ctx.portfoljFasIndex('Lansering'),3);
assert.equal(ctx.portfoljFasIndex('Pausat'),-1,'pausat står utanför fasstegen');
const U={rader:[{projekt_id:'p',source:'projekt',projekt_typ:'marknad',status:'completed',goal:'Inlägg'}]};
const poster=ctx.projektOmradePoster('p',U,[{namn:'Sida',status:'finns'},{namn:'Sms',status:'saknas'}],[{text:'Sök',status:'mottagen'}]);
const antal=(o)=>{const n=ctx.portfoljOmradeAntal(poster,o);return n&&{byggt:n.byggt,pagar:n.pagar,backlogg:n.backlogg};};
assert.deepEqual(antal('produkt'),{byggt:1,pagar:1,backlogg:1});
assert.deepEqual(antal('marknad'),{byggt:1,pagar:0,backlogg:0},'ett 081-uppdrag med bara projekt_id räknas');
assert.equal(ctx.portfoljOmradeAntal(poster,'forsaljning'),null,'inget registrerat är ej igång, inte 0 · 0 · 0');
assert.equal(ctx.portfoljOmradeAntal(poster,'support'),null,'support har ingen källa ännu');
const okandaPoster=ctx.projektOmradePoster('p',{rader:[],partiell:true},null,[]);
const fors=ctx.portfoljOmradeAntal(okandaPoster,'forsaljning');
assert(fors&&fors.okand.byggt&&fors.okand.pagar,'en ofullständig uppdragslista gör området okänt, aldrig ej igång');

const n=ctx.portfoljNastaSteg;
const X=(o)=>({...o});
assert.deepEqual(X(n({id:'p',status:'aktiv',next_action:'Tre samtal'},{kraver_atgard:'Godkänn krav'},{rader:[]})),{du:true,text:'Väntar på dig: Godkänn krav'},'det som väntar på ägaren går först');
assert.deepEqual(X(n({id:'p',status:'aktiv',next_action:'Tre samtal'},null,{rader:[{projekt_id:'p',status:'running',goal:'Bygg sök',created_at:'2026-10-27T10:00:00Z'}]})),{du:false,text:'Zeus: Bygg sök'});
assert.deepEqual(X(n({id:'p',status:'aktiv',next_action:'Tre samtal'},null,{rader:[]})),{du:false,text:'Tre samtal'});
assert.deepEqual(X(n({id:'p',status:'aktiv'},null,{rader:[]})),{du:false,text:'Inget nästa steg registrerat'});
assert.deepEqual(X(n({id:'p',status:'aktiv'},null,undefined)),{du:false,text:'Okänt vad Zeus gör (uppdragen kunde inte läsas)'},'okända uppdrag är aldrig "inget nästa steg"');
assert.deepEqual(X(n({id:'p',status:'dödad'},null,{rader:[]})),{du:false,text:'Avvecklat'});
assert.deepEqual({...ctx.portfoljAntalPerFilter([{status:'aktiv'},{status:'aktiv'},{status:'pausad'},{status:'dödad'}])},{aktiv:2,pausad:1,dödad:1});

// Codex P1 (#269): intäkten är exakt bara när hela underlaget är läst.
const krFn=v=>v+' kr';
assert.equal(ctx.portfoljIntaktText({summa:{p:1200},partiell:false},'p',krFn),'1200 kr');
assert.equal(ctx.portfoljIntaktText({summa:{p:1200},partiell:true},'p',krFn),'minst 1200 kr','fler rader än svaret ger minst');
assert.equal(ctx.portfoljIntaktText({fel:true},'p',krFn),'okänt');
assert.equal(ctx.portfoljIntaktText(null,'p',krFn),'okänt','intäkten som inte är läst än är okänd');

// Codex P2 (#269): sorteringen följer samma "väntar på dig" som raden, även när det kommer från förloppet.
const sorterade=ctx.portfoljSortera([{id:'1',name:'Alfa'},{id:'2',name:'Beta'},{id:'3',name:'Gamma',waiting_on_owner:true}],id=>id==='2'?{kraver_atgard:'Godkänn'}:null);
assert.deepEqual([...sorterade.map(p=>p.name)],['Beta','Gamma','Alfa'],'kraver_atgard och waiting_on_owner sorteras före övriga');

// Hela tabellen: ett aktivt projekt med karta, ett där förloppet väntar på ägaren, ett pausat och ett avvecklat.
function rita({kartaFel=false,filter=null,forloppFel=false,olast=false,uppdragFel=false,intakt={summa:{a:1200},partiell:false}}={}){
  const host={innerHTML:'',dataset:{},contains:()=>false,querySelector:()=>null},lyssnare=[];
  const dom={$:id=>id==='pfTabell'?host:null,esc:x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
    document:{createElement:()=>({}),head:{append(){}},addEventListener:(t,f)=>lyssnare.push(f)},
    daysBetween:(a,b)=>Math.floor((b-a)/86400000),kr:v=>Math.round(v).toLocaleString('sv-SE')+' kr',
    trafficLight:p=>p.goal_deadline==='passerad'?{cls:'red',text:'Deadline passerad för 3 dagar sedan'}:{cls:'green',text:''},
    projektOversiktHtml:()=>'',projektUtvecklingHtml:()=>'',renderProjects:()=>{},openProject:id=>{dom.oppnat=id;},
    pfFel:olast?'nätverksfel':null,sb:null,loadPortfolio:async()=>false,schemaCheck:()=>true,SYSTEMKARTA_SCHEMAS:{row:{}},loadThin:async()=>{},
    thinData:{zeus_projekt_forlopp:forloppFel?{rows:[],error:true}:{rows:[{project_id:'b',kraver_atgard:'Godkänn produktkraven'}],error:false},zeus_projekt_tillagg_status:{rows:[],error:false}},
    PF:{loaded:!olast,tasks:[],
      projects:[
        {id:'a',name:'Alfa bokning',status:'aktiv',phase:'Bygge',phase_since:new Date(Date.now()-5*86400000).toISOString(),thesis:'Bokning för frisörer',waiting_on_owner:false},
        {id:'b',name:'Beta elpris',status:'aktiv',phase:'Validering',phase_since:new Date().toISOString(),thesis:null,next_action:'Tre pilotsamtal',goal_deadline:'passerad',keep_alive_reason:'Två piloter'},
        {id:'c',name:'Pausad sak',status:'pausad',phase:'Pausat',phase_since:new Date().toISOString()},
        {id:'d',name:'Gammal',status:'dödad',phase:'Avvecklat',phase_since:new Date().toISOString()}]}};
  // forloppRad som i 19-projektforlopp.js: undefined vid läsfel, null när projektet saknar rad.
  dom.forloppRad=pid=>{const d=dom.thinData.zeus_projekt_forlopp;return d&&!d.error?d.rows.find(r=>r.project_id===pid)||null:undefined;};
  dom.projektTillaggRader=pid=>{const d=dom.thinData.zeus_projekt_tillagg_status;return d.error?undefined:d.rows.filter(r=>r.project_id===pid);};
  vm.createContext(dom);
  vm.runInContext(huvud+'\n'+source.replace('let portfoljFilter=\'aktiv\';','let portfoljFilter='+JSON.stringify(filter||'aktiv')+';')
    +';this.renderPortfoljTabell=renderPortfoljTabell;this.projektKartor=projektKartor;this.projektUppdragCache=projektUppdragCache;this.satt=v=>{portfoljIntakt=v;};',dom);
  const at=Date.now();
  dom.projektKartor.a=kartaFel?{at,fel:true}:{at,komponenter:[{namn:'Sida',status:'finns'},{namn:'Sms',status:'saknas'}]};
  for(const id of ['b','c','d'])dom.projektKartor[id]={at,komponenter:null};
  // Ett 081-uppdrag (bara projekt_id) för a och ett misslyckat för b.
  const rader={a:[{projekt_id:'a',source:'projekt',projekt_typ:'marknad',status:'running',goal:'Annonstest',created_at:'2026-10-27T09:00:00Z'}],b:[{board_project_id:'b',source:'projekt',status:'failed',goal:'Föll'}],c:[],d:[]};
  for(const id of Object.keys(rader))dom.projektUppdragCache[id]=uppdragFel?{at,fel:true}:{at,rader:rader[id],partiell:false};
  if(intakt)dom.satt({at,ids:new Set(['a','b','c','d']),...intakt});
  dom.renderPortfoljTabell();
  return {html:host.innerHTML,dom,lyssnare};
}
const radAv=(html,id)=>html.slice(html.indexOf('data-pft-projekt="'+id+'"'),html.indexOf('</tr>',html.indexOf('data-pft-projekt="'+id+'"')));
{
  const {html,dom,lyssnare}=rita();
  assert(html.includes('aria-pressed="true">Aktiva · 2<')&&html.includes('Pausade · 1')&&html.includes('Avvecklade · 1'),'filtret räknar projekten per status');
  assert(!html.includes('Pausad sak')&&!html.includes('Gammal'),'standardfiltret visar bara aktiva');
  assert(html.includes('<h3>Väntar på dig · 1</h3>')&&html.includes('<b>Beta elpris:</b> Godkänn produktkraven'),'det som väntar på dig står överst');
  assert(html.indexOf('data-pft-projekt="b"')<html.indexOf('data-pft-projekt="a"'),'projektet som väntar på dig via förloppet sorteras först');
  const a=radAv(html,'a');
  assert(a.includes('<b>Bygge</b> i 5 dagar'),'fas och dagar i fasen');
  assert(a.includes('class="klar"')&&a.includes('class="nu"'),'fasstegen visar klara och nuvarande fas');
  // Slice 5: kolumnerna Projekt, Fas, Hälsa, Budget bygge, Intäkt och Nästa steg. Områdena står i projektets flikar.
  assert(html.includes('<th scope="col">Projekt</th><th scope="col">Fas</th><th scope="col">Hälsa</th><th scope="col">Budget bygge</th><th scope="col">Intäkt</th><th scope="col">Nästa steg</th></tr>'),'portföljens sex kolumner');
  assert(!a.includes('aria-label="Produkt:'),'områdenas tal står i projektets flikar, inte i portföljen');
  assert(a.includes('<span class="statuschip pagar">Pågår</span>'),'ett friskt aktivt projekt har hälsan Pågår');
  assert(a.includes('>okänt</td>'),'budget bygge utan förlopp är okänd, inte 0');
  assert(/1\s200 kr/.test(a),'verifierad intäkt ur den egna intäktsläsningen');
  assert(a.includes('Zeus: Annonstest'));
  assert(a.includes('<a href="#projekt/a">Alfa bokning</a>'),'namnet är en länk till projektsidan');
  const b=radAv(html,'b');
  assert(b.includes('pft-nasta du')&&b.includes('Väntar på dig: Godkänn produktkraven'));
  assert(b.includes('Lever vidare trots missat mål: Två piloter')&&b.includes('Deadline passerad'),'varning och deadline syns i raden');
  assert(b.includes('<span class="statuschip fastnat">Fastnat</span>'),'en passerad deadline ger hälsan Fastnat, med orsaken i raden');
  assert(b.includes('Projektbeskrivning saknas.'),'tomt är tomt, inget påhittat');

  // Ett klick på raden öppnar projektsidan.
  const tr={dataset:{pftProjekt:'a'}};
  lyssnare.forEach(f=>f({target:{closest:s=>s==='tr[data-pft-projekt]'?tr:null}}));
  assert.equal(dom.oppnat,'a');
}
{
  const {html}=rita({kartaFel:true});
  assert(!radAv(html,'a').includes('Produkt:'),'en oläsbar systemkarta syns i projektets flik Bygge, inte i portföljen');
}
{
  const {html}=rita({uppdragFel:true});
  assert(radAv(html,'a').includes('Okänt vad Zeus gör'),'oläsbara uppdrag gör nästa steg okänt, inte tomt');
  assert(html.includes('Projektens uppdrag kunde inte läsas'));
}
{
  let r=rita({intakt:{summa:{a:1200},partiell:true}});
  assert(/minst 1\s200 kr/.test(radAv(r.html,'a')),'ett intäktsunderlag över taket ger minst');
  assert(r.html.includes('summorna är minimivärden'));
  r=rita({intakt:{fel:true}});
  assert(radAv(r.html,'a').includes('>okänt<')&&r.html.includes('Intäkterna kunde inte läsas'),'en oläsbar intäkt är okänd');
  r=rita({intakt:null});
  assert(radAv(r.html,'a').includes('>okänt<'),'en intäkt som inte är läst än är okänd, inte 0 kr');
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
  assert(html.includes('Pausad sak')&&!html.includes('Alfa bokning</a>'),'filtret byter urval');
}
{
  // Codex P2 (#269): avvecklade projekt får sin karta läst och visas inte som okänd produkt.
  const {html}=rita({filter:'dödad'});
  assert(radAv(html,'d').includes('<span class="statuschip avslagen">Avvecklat</span>'),'ett avvecklat projekt har hälsan Avvecklat');
}
assert(source.includes("portfoljLasKartor(allaId);portfoljLasUppdrag(allaId);portfoljLasIntakt(allaId);"),'kartor, uppdrag och intäkt läses för alla projekt, även avvecklade');
assert(source.includes(".or('board_project_id.in.('+lista+'),projekt_id.in.('+lista+')')"),'portföljens uppdrag läses via båda kopplingarna');
assert(source.includes("select('project_id,amount_sek,kind',{count:'exact'})"),'intäkten läses med exakt antal rader');
assert(source.includes("if(fokusFilter)el.querySelector('[data-pft-filter=\"'+fokusFilter+'\"]')?.focus();"),'fokus läggs tillbaka på filterknappen efter omritning');
assert(!source.includes('var(--blue)'),'bara färgtoken som finns i Kommandobryggan');
assert(!/service_role|SUPABASE_SERVICE|\.rpc\(|\.insert\(|\.update\(|\.delete\(/.test(source),'portföljtabellen läser bara');
assert(source.includes("renderProjects=function(){portfoljRenderProjects.apply(this,arguments);renderPortfoljTabell();};"),'tabellen ritas om när portföljen har lästs');
// Hälsan och budgeten som rena funktioner.
vm.runInContext('this.portfoljHalsa=portfoljHalsa;this.portfoljBudgetText=portfoljBudgetText;',ctx);
const H=(p,r,ljus,dig)=>({...ctx.portfoljHalsa(p,r,ljus,dig)});
assert.deepEqual(H({status:'pausad'},null,null,[]),{lage:'avslagen',text:'Pausat',orsak:'Inget arbete körs'});
assert.equal(H({status:'aktiv'},null,{cls:'green'},['Godkänn krav']).lage,'behover-dig','det som väntar på ägaren ger Behöver dig');
assert.equal(H({status:'aktiv'},null,{cls:'amber',text:'5 dagar kvar'},[]).text,'Behöver dig');
assert.equal(ctx.portfoljBudgetText(undefined,krFn),'okänt','budget utan förlopp är okänd');
assert.equal(ctx.portfoljBudgetText({budget_bygge_sek:500,forbrukat_bygge_sek:120},krFn),'120 kr av 500 kr');
assert(fs.readFileSync(__dirname+'/src/layout.html','utf8').includes('data-view="projects" hidden><section class="card" id="card-portfolj-tabell"><h2>Projektportfölj</h2><div id="pfTabell">'),'portföljtabellen står överst i fliken Projekt');

const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(fs.readFileSync(__dirname+'/index.html','utf8').includes(source),'den byggda enkelfilen innehåller portföljtabellen');
console.log('PASS portföljtabell: fas, status, områden, intäkt och nästa steg per projekt, fullständigt eller okänt, fail-closed');
