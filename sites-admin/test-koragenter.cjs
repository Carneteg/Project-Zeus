// Pensionerade köragenter: en avstängd köragent som inte är molnet visas hopfälld och utan
// startknapp, så att ett klick inte väcker en andra exekverare. Molnet behåller sin knapp.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('function koragentPension(');
assert(start>0,'koragentPension finns i den byggda sidan');
const source=html.slice(start,html.indexOf('async function loadWorkers(',start));
const ctx={};vm.createContext(ctx);vm.runInContext(source,ctx);
const p=ctx.koragentPension;
assert.strictEqual(p({name:'zeus-cloud',enabled:true}),null,'molnet aktivt');
assert.strictEqual(p({name:'zeus-cloud',enabled:false}),null,'molnet stoppat behåller startknappen');
assert.strictEqual(p({name:'tobias-pc-1',enabled:true,version:'1aa3124'}),null,'en aktiv köragent är ingen rest');
assert.strictEqual(p({name:'tobias-pc-1',enabled:false,version:'1aa3124'}),'Ersatt av molnet (#312)','avstängd PC-worker');
assert.strictEqual(p({name:'kain-gateway',enabled:false,version:'retired-169'}),'Pensionerad (migration 169)','pensionerad Kain');
assert.strictEqual(p({name:'canary-v2-20261027',enabled:false}),'Engångsprov, används inte','canary');
assert.strictEqual(p({name:'selftest-146-paid-canary-20261027',enabled:false}),'Engångsprov, används inte','självtest');
assert.strictEqual(p({name:'okand',enabled:false}),'Avstängd, ersatt av molnet','okänd avstängd');
assert.strictEqual(p(null),null,'saknad rad');
// Den hopfällda sektionen har ingen knapp med data-worker.
const fn=html.slice(html.indexOf('async function loadWorkers('),html.indexOf('async function loadApprovals('));
const sektion=fn.slice(fn.indexOf('koragent-pension'),fn.indexOf('</details>'));
assert(sektion.length>0&&!sektion.includes('data-worker'),'pensionerade har ingen startknapp');
assert(fn.includes('kvar.map(w =>'),'bara kvarvarande köragenter får knappar');
console.log('PASS köragenter: rester hopfällda utan startknapp, molnet kvar med nödstopp');
