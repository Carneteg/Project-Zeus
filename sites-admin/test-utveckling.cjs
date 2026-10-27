const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/14a-utveckling.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Dashboard DOM ----------'));
const ctx={URL};vm.createContext(ctx);vm.runInContext(helper+';this.utvLage=utvLage;this.utvDubletter=utvDubletter;this.utvAktivtProjekt=utvAktivtProjekt;',ctx);

assert.equal(ctx.utvLage('bestallning',{status:'levererad',commit_sha:'a'.repeat(40),tester_ok:true}),'byggt');
assert.equal(ctx.utvLage('bestallning',{status:'levererad',commit_sha:'a'.repeat(40),tester_ok:null}),'blockerat','levererad utan gröna tester är inte byggt');
assert.equal(ctx.utvLage('bestallning',{status:'bygge'}),'pagar');
assert.equal(ctx.utvLage('bestallning',{status:'eskalerad'}),'blockerat');
assert.equal(ctx.utvLage('bygguppdrag',{status:'skapad'}),'nasta','ett GitHub-ärende är inte leverans');
assert.equal(ctx.utvLage('bygguppdrag',{status:'fel'}),'blockerat');
assert.equal(ctx.utvLage('task',{status:'success'}),'byggt');
assert.equal(ctx.utvLage('task',{status:'running'}),'pagar');
assert.equal(ctx.utvLage('task',{status:'failed'}),'blockerat');
assert.equal(ctx.utvLage('task',{status:'queued'}),'nasta');
assert.equal(ctx.utvDubletter([{name:'Samma projekt'},{name:'samma-projekt'},{name:'Annat'}]).length,1,'lika projektnamn påpekas före nybygge');
assert(ctx.utvAktivtProjekt({status:'aktiv'}));assert(ctx.utvAktivtProjekt({status:'pausad'}));
assert(!ctx.utvAktivtProjekt({status:'dödad'}));assert(!ctx.utvAktivtProjekt({status:'avvecklat'}),'avvecklade projekt visas inte som pågående utveckling');

assert(source.includes("thinData.zeus_bestallning_status"),'Zeus leveranskvitton används');
assert(source.includes("thinData.zeus_bygguppdrag"),'Zeus byggkö används');
assert(source.includes("PF.projects")&&source.includes("PF.tasks"),'varje projekt och dess uppdrag visas');
assert(source.includes("Status okänd på grund av läsfel")&&source.includes("okänd, inte tom"),'läsfel får inte bli tom eller frisk status');
assert(!/service_role|SUPABASE_SERVICE/.test(source),'dashboarden innehåller ingen servernyckel');
const layout=fs.readFileSync(__dirname+'/src/layout.html','utf8');
const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(layout.includes('<span id="utveckling" hidden></span>'),'gamla länkar till Utveckling landar i Zeus bygglogg');
// Versionen räknas upp vid varje publicering; provet låser att de två signalerna följs åt.
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(!source.includes('class="utv-head"'),'vyn har inte ett duplicerat sidhuvud');
assert(source.includes('class="utv-sektionshuvud"')&&!source.includes('<section class="utv-section"><header>'),'sektionshuvuden använder inte den globala header-stilen');
const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller utvecklingsdashboarden');
console.log('PASS development dashboard separates Zeus from projects, requires evidence, flags duplicates and fails closed');


const perProject=fs.readFileSync(__dirname+'/src/js/24a-projektutveckling.js','utf8');
const pctx={
  console,Date,
  document:{createElement:()=>({textContent:''}),head:{append(){}}},
  PF:{tasks:[
    {id:'a',board_project_id:'p1',status:'completed',goal:'Klar A',created_at:'2026-10-20T10:00:00Z'},
    {id:'b',board_project_id:'p1',status:'running',goal:'Pågår B',created_at:'2026-10-21T10:00:00Z'},
    {id:'c',board_project_id:'p1',status:'queued',goal:'Nästa C',created_at:'2026-10-22T10:00:00Z'},
    {id:'d',board_project_id:'p1',status:'failed',goal:'Blockerad D',created_at:'2026-10-23T10:00:00Z'},
    {id:'e',board_project_id:'p2',status:'completed',goal:'Får inte läcka',created_at:'2026-10-24T10:00:00Z'}
  ]},
  UTV_LAGEN:{byggt:'Byggt',pagar:'Pågår',nasta:'Nästa',blockerat:'Blockerat'},
  pfFel:null,
  esc:value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  utvPost:(_,row)=>({kind:'task',row,scope:'projekt',lage:{completed:'byggt',running:'pagar',queued:'nasta',failed:'blockerat'}[row.status],titel:row.goal,ansvarig:'Zeus',kostnad:row.cost_sek,datum:row.created_at}),
  utvCard:post=>'<article>'+post.titel+'</article>',
  projektOversiktHtml:()=>'<section><div><h3>Körningar</h3></div></section>'
};
vm.createContext(pctx);
vm.runInContext(perProject+';this.projektUtvecklingHtml=projektUtvecklingHtml;',pctx);
const perProjectHtml=pctx.projektUtvecklingHtml({id:'p1',name:'Projekt ett'});
for(const lage of ['byggt','pagar','nasta','blockerat']){
  assert(perProjectHtml.includes('data-projekt-utveckling-lage="'+lage+'"'),'projektpanelen saknar '+lage);
}
assert(perProjectHtml.includes('Klar A')&&perProjectHtml.includes('Pågår B')&&perProjectHtml.includes('Nästa C')&&perProjectHtml.includes('Blockerad D'));
assert(!perProjectHtml.includes('Får inte läcka'),'uppdrag från ett annat projekt får inte visas');
assert(perProject.includes("task.board_project_id===project.id"),'projektisoleringen är bunden till board_project_id');
assert(built.includes(perProject),'den byggda enkelfilen innehåller projektens utvecklingsdashboard');
console.log('PASS every project has an isolated built/running/next/blocked development dashboard');
