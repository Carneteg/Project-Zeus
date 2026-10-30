// 128: kostnadstak per idé och rond. Kortet visar kostnad mot tak, varnar när taket är
// nått, låter ägaren ändra taket för idén och tolkar aldrig motiveringen som HTML.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const IDE_KOSTNAD_SCHEMAS=');
const source=html.slice(start,html.indexOf('async function loadIdeKostnad(',start)).replace(/^let ideKostnadBusy.*$/m,'var ideKostnadBusy=false;');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
 thinMoney:v=>Number(v).toFixed(2)+' kr'};
vm.createContext(ctx);const SCHEMAS=vm.runInContext(source+';IDE_KOSTNAD_SCHEMAS',ctx);
const id='7a0c0000-0000-4000-8000-000000000128';
assert.strictEqual(SCHEMAS['satt_tak.args'].properties.p_tak_sek.maximum,500,'kontraktet är inbäddat');
const under=ctx.ideKostnadHtml({ide_id:id,kostnad_sek:6.5,tak_sek:25,eget_tak:false,motivering:null});
assert(under.includes('6.50 kr</strong> av 25.00 kr')&&under.includes('(standardtaket)')&&under.includes('aria-valuenow="26"'),'kostnad mot standardtaket');
assert(!under.includes('Taket är nått')&&!under.includes('ide-kostnad-hoj" open'),'ingen varning under taket');
assert(under.includes('data-ide-tak-form="'+id+'"')&&under.includes('max="500"'),'ägaren kan ändra taket');
const nadd=ctx.ideKostnadHtml({ide_id:id,kostnad_sek:25,tak_sek:25,eget_tak:true,motivering:'Större analys <b>'});
assert(nadd.includes('Taket är nått')&&nadd.includes('data-ide-kostnad-nadd="1"')&&nadd.includes('ide-kostnad-hoj" open'),'taket nått: varning och öppet formulär');
assert(nadd.includes('eget tak för idén')&&!nadd.includes('<b>'),'motiveringen escapas');
assert(nadd.includes('value="35"'),'förslaget är kostnaden plus 10 kr');
assert(ctx.ideKostnadHtml(null).includes('kunde inte hämtas'),'okänt visas som okänt');
// 128 saknas i drift: känt läge, inget formulär och ingen uppmaning att sätta ett tak.
const ej=ctx.ideKostnadHtml(null,'ej_installerad');
assert(ej.includes('inte installerat än')&&ej.includes('data-ide-kostnad-lage="ej_installerad"')&&!ej.includes('data-ide-tak-form'),'ej installerat visas som känt läge utan formulär');
assert(!ctx.ideKostnadHtml(null).includes('Migration 128 kan saknas'),'läsfel gissar inte längre på orsaken');
assert(ctx.ideKostnadSaknas({code:'PGRST205',message:"Could not find the table 'public.zeus_ide_kostnad'"}),'PostgREST: tabell saknas');
assert(ctx.ideKostnadSaknas({code:'42P01',message:'relation does not exist'}),'Postgres: relation saknas');
assert(!ctx.ideKostnadSaknas({code:'42501',message:'permission denied'}),'behörighetsfel är inte ej installerat');
assert(!ctx.ideKostnadSaknas(null),'inget fel är inte ej installerat');
console.log('PASS 128: kostnad mot tak, varning när taket är nått, ägaren ändrar taket, escapad motivering');
