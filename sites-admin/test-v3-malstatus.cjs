// Kör med node sites-admin/test-v3-malstatus.cjs. Bara fiktiva läsdata.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const las = fil => fs.readFileSync(path.join(__dirname, 'v3/src/js', fil), 'utf8');
const {status, grans} = vm.runInNewContext([
  las('09a-malstatus.js'), las('36-sanning.js'),
  '({status:kbMalstatus, grans:LIVSSIGNAL_MAX_S*1000})'
].join('\n'));

const nu = Date.UTC(2026, 11, 24, 12);
const projektId = 'projekt-A';
const uppdrag = {projektId, uppdragId:'u', korningId:'k', agentId:'agent'};
const mal = {projektId, malId:'m', revision:'v2', kalla:'A',
  planSha:'a'.repeat(64), kravhash:'b'.repeat(64)};
const version = {...mal, orderId:'o', mergeSha:'c'.repeat(40)};
const data = {
  projektId,
  arbete:{...uppdrag, lage:'pagaende', kalltid:nu-1000},
  korning:{...uppdrag, status:'kor', kalltid:nu-500, bevisId:'start'},
  mal:{...mal, godkantVid:nu-5000},
  leverans:{...version, status:'klar', kalltid:nu-3000, bevisId:'release'},
  malbevis:{...version, utfall:'uppfyllt', kalltid:nu-2000, bevisId:'matning', oberoende:true}
};
let antal = 0;
function prova(namn, andring, vantat) {
  const fall = structuredClone(data);
  for (const [k,v] of Object.entries(andring)) {
    fall[k] = v && typeof v === 'object' ? {...fall[k], ...v} : v;
  }
  const fore = structuredClone(fall);
  const svar = status(fall, nu);
  for (const [k,v] of Object.entries(vantat)) assert.equal(svar[k], v, namn+' / '+k);
  assert.deepEqual(fall, fore, namn+' ändrade indata');
  antal++;
}
const okant = {arbete:'okant', aktivitet:null};
const historik = {leverans:'release', mal:'okant'};
prova('matchande bevis', {}, {arbete:'pagaende', aktivitet:'start', leverans:'release', mal:'uppfyllt'});
prova('negativt mätresultat', {malbevis:{utfall:'ej_uppfyllt'}}, {mal:'ej_uppfyllt'});
prova('ingen data', {projektId:null}, {...okant, leverans:null, mal:'okant'});
prova('native active utan kvitto', {native:'active', korning:null}, okant);
for (const lage of ['planerat','vantande','pausat','blockerat','reserverad']) {
  prova(lage+' går före puls', {arbete:{lage}}, {arbete:lage, aktivitet:null});
}
for (const status of ['reserverad','klar','fel','active',null]) {
  prova('ingen körning '+status, {korning:{status}}, okant);
}
for (const k of Object.keys(uppdrag)) prova('annan '+k, {korning:{[k]:'annan'}}, okant);
for (const kalltid of [nu-grans,nu-grans-1,nu+1,NaN,null]) {
  prova('ogiltig tid '+kalltid, {korning:{kalltid}}, okant);
}
prova('precis färsk', {korning:{kalltid:nu-grans+1}}, {aktivitet:'start'});
prova('inget start-ID', {korning:{bevisId:' '}}, okant);
prova('enbart källbyte', {mal:{kalla:'B'}}, historik);
prova('ingen målrevision', {mal:{revision:null}}, historik);
prova('äldre leverans', {mal:{godkantVid:nu-2500}}, historik);
prova('saknat mätbevis', {malbevis:null}, historik);
prova('samma kvitto två gånger', {malbevis:{bevisId:'release'}}, historik);
prova('självintyg', {malbevis:{oberoende:false}}, historik);
prova('mätning före leverans', {malbevis:{kalltid:nu-4000}}, historik);
prova('framtida mätning', {malbevis:{kalltid:nu+1}}, historik);
for (const k of Object.keys(version)) prova('fel mätbindning '+k, {malbevis:{[k]:'annan'}}, historik);
for (const k of ['malId','revision','kalla','planSha','kravhash']) {
  prova('historisk leverans utan '+k, {leverans:{[k]:null}}, historik);
  const tom = {[k]:''};
  prova('alla saknar '+k, {mal:tom, leverans:tom, malbevis:tom}, historik);
}
for (const leverans of [null,{projektId:'B'},{status:'ofullstandig'},{mergeSha:'abc'},{kalltid:nu+1}]) {
  prova('ingen giltig leverans', {leverans}, {leverans:null, mal:'okant'});
}
prova('gammal reservation', {arbete:{lage:'reserverad', kalltid:nu-grans}}, okant);
prova('framtida reservation', {arbete:{lage:'reserverad', kalltid:nu+1}}, okant);
prova('okänt arbetsläge', {arbete:{lage:'annat'}}, okant);
prova('saknat uppdrag', {arbete:null}, okant);
prova('obevisad måluppfyllelse trots aktiv körning', {mal:null}, {...historik, aktivitet:'start'});
prova('dubbelorder, samma version', {leverans:{orderId:'annan'}}, historik);
prova('okänt mätutfall', {malbevis:{utfall:'klar'}}, historik);
prova('saknat leveransbevis', {leverans:{bevisId:''}}, {leverans:null, mal:'okant'});
assert.equal(status(null, nu).mal, 'okant');
console.log(antal+1, 'statusfall godkända');
