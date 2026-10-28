const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/26b-bygglogg.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Bygglogg DOM ----------'));
const ctx={};vm.createContext(ctx);
vm.runInContext(helper+';this.byggloggPoster=byggloggPoster;this.byggloggRakna=byggloggRakna;this.byggloggOmraden=byggloggOmraden;this.byggloggSortera=byggloggSortera;this.byggloggKolumnArbetslage=byggloggKolumnArbetslage;this.byggloggOkanda=byggloggOkanda;this.byggloggTal=byggloggTal;this.byggloggLevererat=byggloggLevererat;',ctx);

const k=ctx.byggloggKolumnArbetslage;
assert.equal(k({lage:'klar',ansvarig:'codex'}),'byggt');
assert.equal(k({lage:'pagar',ansvarig:'claude'}),'pagar');
assert.equal(k({lage:'vantar',ansvarig:'codex'}),'pagar','väntar på en agent är pågående arbete');
assert.equal(k({lage:'stoppad',ansvarig:'claude'}),'dig','stoppat väntar alltid på ägarens beslut');
assert.equal(k({lage:'vantar',ansvarig:'tobias'}),'dig','det som Tobias ansvarar för syns under Väntar på dig');
assert.equal(k({lage:'ej_paborjad',ansvarig:'claude'}),'backlogg');
assert.equal(k({lage:'ej_paborjad',ansvarig:'tobias'}),'dig');
assert.equal(k({lage:'klar',ansvarig:'tobias'}),'byggt','klart är byggt även när ägaren stod som ansvarig');

const arbetslage=[
 {sak:'B3',lage:'ej_paborjad',ansvarig:'claude',omrade:'UI',ordning:30},
 {sak:'B1',lage:'ej_paborjad',ansvarig:'claude',omrade:'UI',ordning:10},
 {sak:'Merge',lage:'vantar',ansvarig:'tobias',omrade:'Drift',ordning:1},
 {sak:'PR',lage:'pagar',ansvarig:'codex',omrade:'Databas',ordning:2},
 {sak:'Gammal',lage:'klar',ansvarig:'codex',omrade:'Databas',ordning:3,andrad_at:'2026-10-20T10:00:00Z'},
 {sak:'Ny',lage:'klar',ansvarig:'claude',omrade:'UI',ordning:4,andrad_at:'2026-10-26T10:00:00Z'}
];
const karna=[{titel:'Levererad',lage:'byggt',ansvarig:'Zeus byggkedja',datum:'2026-10-25T10:00:00Z'},{titel:'Eskalerad',lage:'blockerat',ansvarig:'Zeus byggkedja'},{titel:'Ärende',lage:'nasta',ansvarig:'claude'}];
const felko=[{mal:'Uppdrag X',felko_at:'2026-10-27T08:00:00Z'}];
const poster=ctx.byggloggPoster(arbetslage,karna,felko);
assert.deepEqual({...ctx.byggloggRakna(poster)},{byggt:3,pagar:1,dig:1,backlogg:3,blockerat:2});
assert.deepEqual([...ctx.byggloggSortera('backlogg',poster.filter(p=>p.kalla==='arbetslage')).map(p=>p.sak)],['B1','B3'],'backloggen följer ordningen i docs/arbetslage.json');
assert.deepEqual([...ctx.byggloggSortera('byggt',poster).map(p=>p.sak)],['Ny','Levererad','Gammal'],'det senast byggda står först');
assert.deepEqual([...ctx.byggloggOmraden(poster)],['Byggkedjan','Databas','Kör','UI']);
assert.deepEqual({...ctx.byggloggRakna(ctx.byggloggPoster([],[],[]))},{byggt:0,pagar:0,dig:0,backlogg:0,blockerat:0});

// Codex P1: ett läsfel får aldrig visas som en verifierad nolla.
assert.deepEqual([...ctx.byggloggOkanda(false,false,true)],['blockerat'],'felkön med läsfel gör Blockerat okänt');
assert.deepEqual([...ctx.byggloggOkanda(false,true,false)].sort(),['backlogg','blockerat','byggt','pagar'],'byggkedjan okänd påverkar sina kolumner');
assert.deepEqual([...ctx.byggloggOkanda(true,false,false)].sort(),['backlogg','byggt','dig','pagar'],'arbetsläget okänt påverkar sina kolumner');
assert.equal(ctx.byggloggOkanda(false,false,false).size,0);
assert.equal(ctx.byggloggTal(0,true),'okänt');assert.equal(ctx.byggloggTal(3,true),'minst 3');assert.equal(ctx.byggloggTal(0,false),'0');
assert(source.includes("felkoFel=!thinData?.zeus_felko||!!thinData.zeus_felko.error"),'felkön som saknas eller har läsfel är okänd');
assert(source.includes("k=>!thinData?.[k]||thinData[k].error"),'byggkedjan som ännu inte hämtats är okänd');
assert(source.includes('Fastnade uppdrag kunde inte läsas och är okända, inte noll.'));
assert(source.includes("location.hash!=='#ai-work'")&&source.includes('kort.open=true')&&source.includes('byggloggOppnaAlias();'),'en färsk direktlänk till #ai-work öppnar AI-kortet');
assert(source.includes('thinData.zeus_arbetslage')&&source.includes('utvCorePosts')&&source.includes('zeus_felko'),'bygglogg läser arbetsläget, byggkedjan och felkön');
assert(source.includes('okända, inte tomma')&&source.includes('okänd, inte tom'),'läsfel visas som okänt, aldrig som tomt');
assert(source.includes('Synkjobbet har inte skrivit något arbetsläge än'),'en tom synk sägs ut');
assert(!/service_role|SUPABASE_SERVICE|\.rpc\(|\.insert\(|\.update\(|\.delete\(/.test(source),'bygglogg läser bara och har ingen servernyckel');
assert(source.includes("esc(p.sak)")&&source.includes("esc(p.lank)"),'all text från databasen escapas');

// Codex P2 (#267): en känd blockerad post och en okänd blockeringskälla ger "minst N" både i räknaren
// och i blockerad-rubriken, aldrig ett exakt N.
{
  const host={innerHTML:''};
  const dom={$:id=>id==='zeusDevelopment'?host:null,esc:x=>String(x),blockerDate:()=>'idag',utvDatum:()=>'idag',
    ARBETSLAGE_ANSVARIG:{},ARBETSLAGE_CI:{},ARBETSLAGE_PR:{},VIEW_LABELS:{},VIEW_DESCRIPTIONS:{},ZEUS_VYER:[],oppnaFlikar:['overview'],
    flikSpara(){},FLIK_NYCKEL:'k',loadThin:async()=>{},location:{hash:''},window:{addEventListener(){}},
    document:{createElement:()=>({}),head:{append(){}},addEventListener(){}},
    thinData:{zeus_arbetslage:{rows:[],error:false},zeus_bestallning_status:{rows:[],error:false},zeus_bygguppdrag:{rows:[],error:false},zeus_felko:{rows:[],error:true}},
    utvCorePosts:()=>[{titel:'Eskalerad beställning',lage:'blockerat',ansvarig:'Zeus byggkedja',datum:'2026-10-27T10:00:00Z'}]};
  vm.createContext(dom);vm.runInContext(source+';this.renderBygglogg=renderBygglogg;',dom);
  dom.renderBygglogg();
  const html=host.innerHTML;
  assert(html.includes('<small>Blockerat</small><b>minst 1</b>'),'räknaren visar minst 1');
  assert(html.includes('<h3>Blockerat · minst 1</h3>'),'blockerad-rubriken visar minst 1');
  assert(!/Blockerat · 1</.test(html)&&!html.includes('<small>Blockerat</small><b>1</b>'),'inget exakt tal när en källa är okänd');
  assert(html.includes('Fastnade uppdrag kunde inte läsas'));
  assert(html.includes('<h3>Levererat senaste 7 dagarna · 0</h3>')&&html.includes('Inget levererat de senaste 7 dagarna.'),'tidslinjen säger ut ett tomt fönster');
}
// Byggkedjan okänd: tidslinjen visar okänt, aldrig en verifierad nolla.
{
  const host={innerHTML:''};
  const dom={$:id=>id==='zeusDevelopment'?host:null,esc:x=>String(x),blockerDate:()=>'idag',utvDatum:()=>'idag',
    ARBETSLAGE_ANSVARIG:{},ARBETSLAGE_CI:{},ARBETSLAGE_PR:{},VIEW_LABELS:{},VIEW_DESCRIPTIONS:{},ZEUS_VYER:[],oppnaFlikar:['overview'],
    flikSpara(){},FLIK_NYCKEL:'k',loadThin:async()=>{},location:{hash:''},window:{addEventListener(){}},
    document:{createElement:()=>({}),head:{append(){}},addEventListener(){}},
    thinData:{zeus_arbetslage:{rows:[],error:false},zeus_bestallning_status:{rows:[],error:true},zeus_bygguppdrag:{rows:[],error:false},zeus_felko:{rows:[],error:false}},
    utvCorePosts:()=>[]};
  vm.createContext(dom);vm.runInContext(source+';this.renderBygglogg=renderBygglogg;',dom);
  dom.renderBygglogg();
  assert(host.innerHTML.includes('<h3>Levererat senaste 7 dagarna · okänt</h3>'),'okänd byggkedja ger okänt i tidslinjen');
  assert(host.innerHTML.includes('Okänt: underlaget för det byggda kunde inte läsas.'));
}
// Levererat senaste 7 dagarna: bara byggt med läsbart datum inom fönstret, senaste först.
{
  const NU=Date.parse('2026-10-27T12:00:00Z');
  const lev=ctx.byggloggLevererat([
    {kolumn:'byggt',sak:'Igår',levererad:'2026-10-26T10:00:00Z'},
    {kolumn:'byggt',sak:'Idag',levererad:'2026-10-27T09:00:00Z'},
    {kolumn:'byggt',sak:'Tio dagar',levererad:'2026-10-17T09:00:00Z'},
    {kolumn:'byggt',sak:'Utan datum',levererad:null},
    {kolumn:'byggt',sak:'Skräpdatum',levererad:'inte ett datum'},
    {kolumn:'pagar',sak:'Pågår',levererad:'2026-10-27T09:00:00Z'}],NU,7);
  assert.deepEqual([...lev.inom.map(p=>p.sak)],['Idag','Igår'],'bara byggt inom sju dagar, senaste först');
  assert.equal(lev.utanDatum,2,'poster utan läsbart datum räknas separat');
  assert.equal(ctx.byggloggLevererat([{kolumn:'byggt',sak:'Gräns',levererad:'2026-10-20T12:00:00Z'}],NU,7).inom.length,1,'exakt sju dagar räknas med');
  // Codex P2 (#276): synktiden är ingen leveranstid. En klar arbetslägesrad utan andrad_at, men med en färsk
  // synkad_at, får inte räknas som levererad nyss; den räknas bland posterna utan datum.
  const poster=ctx.byggloggPoster([
    {sak:'Klar utan tid',lage:'klar',ordning:1,andrad_at:null,synkad_at:'2026-10-27T11:00:00Z'},
    {sak:'Klar med tid',lage:'klar',ordning:2,andrad_at:'2026-10-27T08:00:00Z',synkad_at:'2026-10-27T11:00:00Z'}],[],[]);
  const lev2=ctx.byggloggLevererat(poster,NU,7);
  assert.deepEqual([...lev2.inom.map(p=>p.sak)],['Klar med tid'],'bara verklig leveranstid räknas');
  assert.equal(lev2.utanDatum,1,'synkad_at räknas inte som leverans');
  // Byggkedjans datum är en verklig händelsetid och räknas.
  assert.equal(ctx.byggloggLevererat(ctx.byggloggPoster([],[{titel:'Kedja',lage:'byggt',datum:'2026-10-27T10:00:00Z'}],[]),NU,7).inom.length,1,'byggkedjans datum är en verklig leveranstid');
}
assert(!source.includes('var(--blue)'),'bygglogg använder bara temats färgtoken (--blue finns inte)');
assert(source.includes('#app #zeusDevelopment .bl-filter button[aria-pressed="true"]'),'det valda filtret syns trots temats knappregler');
const arkCss=fs.readFileSync(__dirname+'/src/css/27-command-architecture.css','utf8');
for(const k of ['\\.exception-item','\\.lane','\\.lane-item'])assert(!new RegExp(k+'[^{]*\\{[^}]*background:#').test(arkCss),k+' följer temat, inga fasta ljusa bakgrunder i mörkt tema');
const layout=fs.readFileSync(__dirname+'/src/layout.html','utf8');
const navKalla=fs.readFileSync(__dirname+'/src/js/15-nav.js','utf8');
assert(navKalla.includes("zeus:{etikett:'Zeus bygglogg'")&&/zeus:\{[^}]*post:'system'\}/.test(navKalla),'Zeus bygglogg nås från menyposten System');
assert(!layout.includes('data-view-link="utveckling"')&&!layout.includes('data-view-link="ai-work"'),'Utveckling och AI-arbete är inte egna menyval');
assert(layout.includes('<span id="utveckling" hidden></span>')&&layout.includes('<div id="ai-work">'),'gamla länkar #utveckling och #ai-work landar i bygglogg');
assert(layout.includes('id="zeusSystemHealth"')&&layout.includes('id="aiWorkDashboard"'),'AI-arbete och systemhälsa ligger kvar i vyn');
assert(!layout.includes('data-view="ai-work"'),'den separata AI-vyn är borttagen');

const arch=fs.readFileSync(__dirname+'/src/js/27-command-architecture.js','utf8');
assert(navKalla.includes("zeus:{etikett:'Zeus bygglogg'")&&!navKalla.includes("'ai-work'"),'vyns namn är Zeus bygglogg');
assert(arch.includes('renderBygglogg();'),'Zeus-vyn ritas av bygglogg');
assert(arch.includes("faultsOkand?'Status okänd (läsfel)'")&&arch.includes("testsOkand?'Status okänd (läsfel)'"),'systemhälsan visar läsfel som okänt, inte som 0 i felkön eller saknad data');

const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller bygglogg');
console.log('PASS Zeus bygglogg: byggt, pågår, väntar på dig, backlogg och blockerat, fail-closed och nåbar från gamla länkar');
