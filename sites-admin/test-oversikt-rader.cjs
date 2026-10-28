const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/26c-oversikt-rader.js','utf8');
const bygglogg=fs.readFileSync(__dirname+'/src/js/26b-bygglogg.js','utf8');
const huvud=fs.readFileSync(__dirname+'/src/js/24c-projekthuvud.js','utf8');
const ren=(s,m)=>s.slice(0,s.indexOf(m));
const ctx={};vm.createContext(ctx);
vm.runInContext(ren(bygglogg,'// ---------- Bygglogg DOM ----------')+ren(huvud,'// ---------- Projekthuvud DOM ----------')+ren(source,'// ---------- Översiktens lägesrader DOM ----------')
  +';this.oversiktZeusTal=oversiktZeusTal;this.oversiktProjektTal=oversiktProjektTal;this.byggloggOkanda=byggloggOkanda;',ctx);

const tom=new Set();
assert.equal(ctx.oversiktZeusTal({pagar:6,dig:4,blockerat:0},tom),'6 pågår · 4 väntar på dig','blockerat visas bara när något är blockerat');
assert.equal(ctx.oversiktZeusTal({pagar:6,dig:4,blockerat:2},tom),'6 pågår · 4 väntar på dig · 2 blockerat');
assert.equal(ctx.oversiktZeusTal({pagar:0,dig:0,blockerat:0},ctx.byggloggOkanda(true,false,false)),'okänt pågår · okänt väntar på dig','ett arbetsläge med läsfel är okänt, aldrig 0');
assert.equal(ctx.oversiktZeusTal({pagar:1,dig:0,blockerat:1},ctx.byggloggOkanda(false,false,true)),'1 pågår · 0 väntar på dig · minst 1 blockerat','felkön okänd gör blockerat till minst N');
const P=[{status:'aktiv'},{status:'aktiv'},{status:'aktiv'},{status:'pausad'},{status:'dödad'}];
assert.equal(ctx.oversiktProjektTal(P,2,false),'3 aktiva · 2 väntar på dig');
assert.equal(ctx.oversiktProjektTal([{status:'aktiv'}],0,false),'1 aktivt · 0 väntar på dig');
assert.equal(ctx.oversiktProjektTal(P,1,true),'3 aktiva · minst 1 väntar på dig','ett förlopp med läsfel gör väntar-talet till minst N');

// Hela raderna i vm: arbetsläget, byggkedjan, felkön och portföljen.
function rita({alFel=false,alStale=false,alTom=false,alUtanTid=false,pfLoaded=true,pfFel=null,forloppFel=false}={}){
  const synkad=alUtanTid?undefined:alStale?'2000-01-01T00:00:00Z':new Date().toISOString();
  const box={dataset:{},innerHTML:'',set className(v){},setAttribute(){}};
  const vy={querySelector:()=>box.lagd?box:null,prepend(b){b.lagd=true;}};
  const dom={$:id=>id==='view-overview'?vy:null,esc:x=>String(x??''),document:{createElement:t=>t==='nav'?box:{},head:{append(){}},addEventListener(){}},
    loadPortfolio:async()=>true,renderThin:()=>{},utvCorePosts:()=>[{titel:'Eskalerad',lage:'blockerat',ansvarig:'Zeus byggkedja'}],
    thinData:{zeus_arbetslage:alFel?{rows:[],error:true}:alTom?{rows:[],error:false}:{rows:[{nyckel:'a',lage:'pagar',ansvarig:'claude',sak:'PR',ordning:1,synkad_at:synkad},{nyckel:'b',lage:'vantar',ansvarig:'tobias',sak:'Ja till drift',ordning:2,synkad_at:synkad},{nyckel:'c',lage:'ej_paborjad',ansvarig:'claude',sak:'Sen',ordning:3,synkad_at:synkad}],error:false},
      zeus_bestallning_status:{rows:[],error:false},zeus_bygguppdrag:{rows:[],error:false},zeus_felko:{rows:[],error:false},
      zeus_projekt_forlopp:forloppFel?{rows:[],error:true}:{rows:[{project_id:'p1',kraver_atgard:'Godkänn krav'}],error:false}},
    pfFel,PF:{loaded:pfLoaded,tasks:[],projects:[{id:'p1',status:'aktiv'},{id:'p2',status:'aktiv',waiting_on_owner:true},{id:'p3',status:'dödad',waiting_on_owner:true}]}};
  dom.forloppRad=pid=>{const d=dom.thinData.zeus_projekt_forlopp;return d&&!d.error?d.rows.find(r=>r.project_id===pid)||null:undefined;};
  vm.createContext(dom);
  vm.runInContext(bygglogg.slice(0,bygglogg.indexOf('// ---------- Bygglogg DOM ----------'))+'\nfunction byggloggData(){'+bygglogg.split('function byggloggData(){')[1].split('\nfunction ')[0]+'\n'+ren(huvud,'// ---------- Projekthuvud DOM ----------')+source,dom);
  return box.innerHTML;
}
{
  const html=rita();
  assert(html.includes('href="#zeus"')&&html.includes('href="#projects"'),'raderna leder till Zeus bygglogg och portföljen');
  assert(html.includes('1 pågår · 1 väntar på dig · 1 blockerat'),'zeusraden räknar med byggloggens regler');
  assert(html.includes('2 aktiva · 2 väntar på dig'),'projektraden räknar aktiva och det som väntar, avvecklade räknas inte');
  assert(html.indexOf('data-oversikt-rad="zeus"')<html.indexOf('data-oversikt-rad="projekt"'));
}
assert(rita({alFel:true}).includes('okänt pågår · okänt väntar på dig'),'arbetsläget med läsfel ger okänt');
const gammalt=rita({alStale:true});
assert(gammalt.includes('minst 1 pågår · minst 1 väntar på dig'),'ett arbetsläge äldre än tre timmar ger minst N');
assert(gammalt.includes('Synken är äldre än tre timmar'),'en gammal synk märks ut');
{
  const tom=rita({alTom:true});
  assert(tom.includes('Arbetsläget har inga rader; synktiden är okänd')&&!tom.includes('äldre än tre timmar')&&!tom.includes('inte synkat'),'ett tomt arbetsläge påstås varken vara gammalt eller aldrig synkat (en lyckad synk kan vara tom)');
  assert(tom.includes('okänt pågår · okänt väntar på dig'),'ett osynkat arbetsläge är okänt, aldrig 0');
  const utanTid=rita({alUtanTid:true});
  assert(utanTid.includes('Synktiden är okänd')&&!utanTid.includes('äldre än tre timmar'),'rader utan synktid sägs ut som okänd synktid');
  const farsk=rita();
  assert(farsk.includes('Zeus bygglogg →')&&!/inte synkat|Synktiden|äldre än tre/.test(farsk),'en färsk synk visar länken till byggloggen');
}
assert(rita({forloppFel:true}).includes('2 aktiva · minst 1 väntar på dig'),'förloppet med läsfel ger minst N');
assert(rita({pfLoaded:false,pfFel:'nätverksfel'}).includes('Projekten kunde inte hämtas; läget är okänt.'),'en misslyckad portföljläsning sägs ut');
assert(rita({pfLoaded:true,pfFel:'nätverksfel'}).includes('Projekten kunde inte hämtas; läget är okänt.'),'gammal portföljdata visas inte som aktuell efter läsfel');
assert(rita({pfLoaded:false}).includes('Hämtar projekten…'));
assert(!/service_role|SUPABASE_SERVICE|\.rpc\(|\.insert\(|\.update\(|\.delete\(|sb\.from/.test(source),'raderna läser inget nytt och skriver inget');

// Tobias 2026-10-27: Översiktens gamla kort räknar bara beslut. De heter därför "Beslut som väntar", så att
// "väntar på dig" bara betyder lägesradernas tal. Driftkorten säger "driftmandat" i stället för "godkända projekt".
{
  const las=f=>fs.readFileSync(__dirname+'/src/js/'+f,'utf8');
  const gamla=['01a-process.js','02-thin-ui.js','07-portfolj.js','13-outreach.js','27-command-architecture.js'].map(las).join('\n');
  assert(!gamla.includes('Inget väntar på dig')&&!gamla.includes('<span class="label">Väntar på dig</span>'),'beslutskorten kallar sig inte "väntar på dig"');
  assert(las('13-outreach.js').includes('<span class="label">Beslut som väntar</span>')&&las('13-outreach.js').includes("'Inga beslut väntar'"));
  assert(las('01a-process.js').includes('Inga beslut väntar just nu.')&&las('07-portfolj.js').includes('Inga projektbeslut väntar just nu.'));
  assert(!gamla.includes('Inga godkända projekt i drift'),'driftkorten säger driftmandat, inte godkända projekt');
  assert(las('02-thin-ui.js').includes('Inga projekt med driftmandat ännu.')&&las('27-command-architecture.js').includes('Inga projekt med driftmandat ännu.'));
}
const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(fs.readFileSync(__dirname+'/index.html','utf8').includes(source),'den byggda enkelfilen innehåller lägesraderna');
console.log('PASS översiktens lägesrader: Zeus och projekt, samma räkning som vyerna, fail-closed');
