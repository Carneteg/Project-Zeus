// M1: pågående vs klar/mergad, väntar-Tobias-signaler, ingen Zeus-RESERVATIONER-läsning.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const src=fs.readFileSync(path.join(__dirname,'v3/src/js/62-omradesflikar.js'),'utf8')
 .replace(/const OF_RESERV=@reservationer\(\);/,'const OF_RESERV={aktiva_byggare:["claude","codex"],uppdrag:['
  +JSON.stringify({id:'a',byggare:'claude',lage:'Klar: mergad i #883',pr:883,vad:'klar'})+','
  +JSON.stringify({id:'b',byggare:'cursor',lage:'Mergad #961',pr:961,vad:'mergad'})+','
  +JSON.stringify({id:'c',byggare:'codex',lage:'Väntar Tobias på drift-ja',pr:100,vad:'vantar'})+','
  +JSON.stringify({id:'d',byggare:'claude',lage:'Tobias bad Codex hoppa på nästa',pr:101,vad:'namn-only'})+','
  +JSON.stringify({id:'e',byggare:'zeus-agent',lage:'bygger nu',pr:null,vad:'zeus-ish'})+','
  +JSON.stringify({id:'f',byggare:'cursor',lage:'Cursor granskas',pr:102,vad:'pagar'})
  +','+JSON.stringify({id:'g',byggare:'codex',lage:'CI grön, granskas',pr:103,vad:'aktiv'})
  +']};')
 .replace(/BYGGDA\.cockpit[\s\S]*$/,'');
const esc=s=>String(s??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]));
const ctx={esc,OF_TEST:null};
vm.createContext(ctx);
vm.runInContext(src+'\nthis.OF_TEST={ofArAvklarat,ofArPagaende,ofVantarTobiasLage,ofByggareNyckel,ofByggareKort};',ctx);
const t=ctx.OF_TEST;
assert.equal(t.ofArAvklarat('Klar: mergad i #883'),true);
assert.equal(t.ofArAvklarat('Mergad #961'),true);
assert.equal(t.ofArAvklarat('CI grön, granskas'),false);
assert.equal(t.ofVantarTobiasLage('Väntar Tobias på drift-ja'),true);
assert.equal(t.ofVantarTobiasLage('Tobias bad Codex hoppa på nästa'),false);
assert.equal(t.ofVantarTobiasLage('Klar: mergad (Tobias ja)'),false);
assert.equal(t.ofByggareNyckel('zeus-agent'),null);
assert.equal(t.ofByggareNyckel('cursor'),'cursor');
const html=t.ofByggareKort();
assert(!/Klar: mergad i #883/.test(html),'klar/mergad ska inte synas som pågående');
assert(!/Mergad #961/.test(html),'Mergad-kort ska inte synas som pågående');
assert(/Väntar Tobias på drift-ja/.test(html),'faktisk väntesignal ska synas');
assert(/CI grön, granskas/.test(html),'pågående ska synas');
assert(/Zeus egna modeller · okänt/.test(html),'zeus-kortet ska vara uttryckligen okänt');
assert(!/zeus-ish/.test(html),'RESERVATIONER-zeus ska inte listas som Zeus egna modeller');
assert.doesNotMatch(html,/Cursor ·|Cursor granskas|#102/);
assert.match(html,/Claude ·/);
assert.match(html,/Codex ·/);
console.log('ok — M1 omradesflikar');

// Prova även den löpande arbetsvyn i områdesflikarnas ordinarie klientjobb.
require('./test-v3-byggarbete-live.cjs');
