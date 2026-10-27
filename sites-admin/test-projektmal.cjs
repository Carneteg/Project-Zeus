const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const huvud=fs.readFileSync(__dirname+'/src/js/24c-projekthuvud.js','utf8');
const source=fs.readFileSync(__dirname+'/src/js/24e-projektmal.js','utf8');
const ctx={};vm.createContext(ctx);
vm.runInContext(huvud.slice(0,huvud.indexOf('// ---------- Projekthuvud DOM ----------'))+';this.projektMalText=projektMalText;',ctx);
const t=r=>{const x=ctx.projektMalText(r);return x&&{...x};};

// 171: målet som tal med aktuellt värde. Stripe är verifierat; utan källa är värdet okänt, aldrig 0.
assert.deepEqual(t({mal:100,enhet:'betalda_kop',kalla:'stripe',varde:2,verifierad:true}),{tal:'2 / 100 betalda köp',kalla:'verifierat via Stripe',okand:false});
assert.deepEqual(t({mal:100,enhet:'betalda_kop',kalla:'stripe',varde:0,verifierad:true}),{tal:'0 / 100 betalda köp',kalla:'verifierat via Stripe',okand:false},'Stripe utan köp är ett verifierat 0');
assert.deepEqual(t({mal:100,enhet:'anvandare',kalla:null,varde:null,verifierad:false}),{tal:'okänt / 100 användare',kalla:'mätvärde saknas',okand:true},'utan källa är värdet okänt');
assert.equal(t({mal:250000,enhet:'besokare',kalla:null,varde:null}).tal,'okänt / '+(250000).toLocaleString('sv-SE')+' besökare');
assert.equal(t({mal:5,enhet:'annat',kalla:null,varde:null}).tal,'okänt / 5','enheten annat har ingen etikett');
assert.equal(ctx.projektMalText(null),null,'ingen rad: sidhuvudet visar fritexten');
assert.equal(ctx.projektMalText({mal:null,enhet:null}),null,'inget mätbart mål: sidhuvudet visar fritexten');
assert.equal(ctx.projektMalText(undefined),null);

// Läsning och skrivning ligger i 24e; sidhuvudet (24c) läser bara.
assert(source.includes("sb.from('zeus_projekt_mal')")&&source.includes('schemaCheck(PROJEKT_MAL_SCHEMA,x)'),'vyn kontrolleras mot kontraktet');
assert(source.includes("schemaCheck(RPC_SCHEMAS['zeus_projektmal_satt.args.schema'],args)"),'argumenten kontrolleras före anropet');
assert.deepEqual(source.match(/sb\.rpc\('([a-z_]+)'/g),["sb.rpc('zeus_projektmal_satt'"],'bara zeus_projektmal_satt anropas');
assert(source.includes("p_enhet:'betalda_kop',p_kalla:'stripe'"),'första versionen sätter mål i betalda köp via Stripe');
assert(!/service_role|SUPABASE_SERVICE|\)\.(insert|update|upsert|delete)\(/.test(source),'ingen servernyckel och ingen direkt skrivning');
assert(source.includes('var projektMalCache')&&source.includes('if(!projektMalCache)return null;'),'sidhuvudet kan ritas innan modulen har laddats');
assert(huvud.includes("typeof projektMalLas==='function'?projektMalLas(pid):null"),'sidhuvudet klarar sig utan 24e');
assert(huvud.includes("esc(mal.tal)")&&huvud.includes("esc(mal.kalla)"),'målet escapas');

const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(fs.readFileSync(__dirname+'/index.html','utf8').includes("sb.from('zeus_projekt_mal')"),'den byggda enkelfilen innehåller målet');
console.log('PASS projektets mätbara mål: tal och aktuellt värde, verifierat via Stripe, okänt utan källa');
