// Molnagenten nollställer last_seen_at till 1970 efter varje körning (cloud_runtime.py). Kommandobryggan
// ska då visa att molnet startar vid behov, inte "Köragent offline" eller "senaste kontakt 1970".
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('// Molnagenten startar per uppdrag');
assert(start>0,'molnläget saknas i index.html');
const ctx={};vm.createContext(ctx);vm.runInContext(html.slice(start,html.indexOf('async function loadWorkers(',start)),ctx);
const now=Date.parse('2026-10-29T18:00:00Z'),epok='1970-01-01T00:00:00+00:00';
const moln={name:'zeus-cloud',enabled:true,last_seen_at:epok,version:'e6358d5'},pc={name:'tobias-pc-1',enabled:false,last_seen_at:'2026-10-25T18:45:01Z'};
const klar={status:'klar',begard_at:'2026-10-29T08:00:00Z',startad_at:'2026-10-29T08:01:00Z',klar_at:'2026-10-29T08:10:00Z'};

// Molnet aktiverat mellan körningar: redo, inte offline.
assert.strictEqual(ctx.korLageText([moln,pc],klar,now),'Molnet startar vid behov');
const m=ctx.molnLage(moln,klar);
assert(m.redo&&!m.aktiv,JSON.stringify(m));
assert(m.text.startsWith('Aktiverad, startar vid behov'),m.text);
assert(!m.text.includes('1970'),m.text);
assert(m.text.includes('(klar)')&&m.text.includes('e6358d5'),m.text);

// En pågående körning syns som pågående.
assert.strictEqual(ctx.korLageText([moln],{status:'startad',begard_at:'2026-10-29T17:59:00Z',startad_at:'2026-10-29T17:59:30Z'},now),'Molnet kör ett uppdrag');
assert(ctx.molnLage(moln,{status:'begard',begard_at:'2026-10-29T17:59:00Z'}).text.startsWith('Kör ett uppdrag nu'));

// Inga körningar än: fortfarande redo, och det står uttryckligen.
assert(ctx.molnLage(moln,null).text.includes('inga molnkörningar än'));

// En PC-worker med färskt hjärtslag går före molnet.
assert.strictEqual(ctx.korLageText([moln,{...pc,enabled:true,last_seen_at:'2026-10-29T17:59:30Z'}],klar,now),'Köragent online');

// Stoppat moln och inget annat: offline. Allt avstängt: nödstopp. Tomt: ingen registrerad.
assert.strictEqual(ctx.korLageText([{...moln,enabled:false},{...pc,enabled:true}],klar,now),'Köragent offline');
assert.strictEqual(ctx.korLageText([{...moln,enabled:false},pc],klar,now),'Nödstopp aktiverat');
assert.strictEqual(ctx.korLageText([],null,now),'Ingen köragent registrerad');
assert.strictEqual(ctx.molnLage(null,null).text,'Inte aktiverad');
assert(ctx.molnLage({...moln,enabled:false},klar).text.startsWith('Stoppad'));

// 1970 räknas aldrig som en verklig tidpunkt.
assert.strictEqual(ctx.molnSenast(epok),null);
assert.strictEqual(ctx.molnSenast(null),null);

// Konsumenterna läser molnets lägen som körbara.
const src=html;
assert(/a==='molnet startar vid behov'\|\|a==='molnet kör ett uppdrag'/.test(src),'d2AgentKorbar');
assert(src.includes("/^Molnet (startar|kör)/.test(run)?['klar',run]"),'driftSignaler');
assert(src.includes("run==='Molnet startar vid behov'||run==='Molnet kör ett uppdrag'?{varde:'Ja',text:run}"),'oversiktSiffror');
console.log('test-molnstatus OK');
