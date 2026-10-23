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
const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller utvecklingsdashboarden');
console.log('PASS development dashboard separates Zeus from projects, requires evidence, flags duplicates and fails closed');
