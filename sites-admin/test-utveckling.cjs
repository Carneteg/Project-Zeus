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
assert(layout.includes('data-view-link="utveckling"'),'Utveckling kan nås från sidomenyn');
// Versionen räknas upp vid varje publicering; provet låser att de två signalerna följs åt.
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(!source.includes('class="utv-head"'),'vyn har inte ett duplicerat sidhuvud');
assert(source.includes('class="utv-sektionshuvud"')&&!source.includes('<section class="utv-section"><header>'),'sektionshuvuden använder inte den globala header-stilen');
const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller utvecklingsdashboarden');
console.log('PASS development dashboard separates Zeus from projects, requires evidence, flags duplicates and fails closed');
