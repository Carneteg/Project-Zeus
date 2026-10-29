const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const source=fs.readFileSync(__dirname+'/src/js/24c-projekthuvud.js','utf8');
const helper=source.slice(0,source.indexOf('// ---------- Projekthuvud DOM ----------'));
const ctx={};vm.createContext(ctx);
vm.runInContext(helper+';this.projektOmradeForUppdrag=projektOmradeForUppdrag;this.projektOmradePoster=projektOmradePoster;this.projektVantarPaDig=projektVantarPaDig;this.projektArbetarNu=projektArbetarNu;this.projektTal=projektTal;this.projektUppdragKolumn=projektUppdragKolumn;',ctx);

const o=ctx.projektOmradeForUppdrag;
assert.equal(o({source:'projekt',projekt_typ:'marknad'}),'marknad');
assert.equal(o({source:'stripe:tvist:1'}),'forsaljning');
assert.equal(o({source:'projekt',projekt_typ:'bygg'}),'produkt');
assert.equal(o({source:'bygge'}),'produkt');
for(const s of ['board','rad','ide_underlag','selftest'])assert.equal(o({source:s}),null,'styrning är inget område: '+s);

const P='p1';
const tasks=[
 {board_project_id:P,source:'projekt',projekt_typ:'bygg',status:'running',goal:'Bygg betalflöde'},
 {board_project_id:P,source:'projekt',projekt_typ:'bygg',status:'completed',goal:'Gammalt bygge'},
 {board_project_id:P,source:'projekt',projekt_typ:'marknad',status:'completed',goal:'Inlägg'},
 {board_project_id:P,source:'stripe:aterbetalning:1',status:'pending',goal:'Återbetalning'},
 {board_project_id:P,source:'board',status:'completed',goal:'Styrelsen'},
 {board_project_id:P,source:'projekt',status:'cancelled',goal:'Avslaget'},
 {board_project_id:'annat',source:'projekt',status:'running',goal:'Får inte läcka'}];
const karta=[{namn:'Sida',status:'finns'},{namn:'Sms',status:'saknas'},{namn:'Betalning',status:'delvis'}];
const tillagg=[{text:'Sök',status:'mottagen'},{text:'Mobil',status:'byggs'},{text:'Inloggning',status:'verifierad'},{text:'Gammalt',status:'ersatt'}];
const U={rader:tasks};
let u=ctx.projektOmradePoster(P,U,karta,tillagg);
const t=(o,k)=>u[o][k].map(x=>x.titel).sort().join('|');
assert.equal(t('produkt','byggt'),'Inloggning|Sida','med systemkarta räknas byggt från kartan och tilläggen');
assert.equal(t('produkt','pagar'),'Betalning|Bygg betalflöde|Mobil|Sms');
assert.equal(t('produkt','backlogg'),'Sök');
assert.equal(t('marknad','byggt'),'Inlägg');
assert.equal(t('forsaljning','pagar'),'Återbetalning');
assert.equal(u.support.byggt.length+u.support.pagar.length+u.support.backlogg.length,0);
assert(!JSON.stringify(u).includes('Får inte läcka')&&!JSON.stringify(u).includes('Styrelsen')&&!JSON.stringify(u).includes('Avslaget'));
u=ctx.projektOmradePoster(P,U,null,[]);
assert.equal(t('produkt','byggt'),'Gammalt bygge','utan systemkarta (känt) räknas klara bygguppdrag som byggt');
assert.equal(u.okanda.size,0,'allt underlag känt ger inga okända kolumner');

// Codex P1 (#268): projektkedjans uppdrag (081) har bara projekt_id, inget board_project_id.
const kedja=[{projekt_id:P,projekt_typ:'bygg',source:'projekt',status:'running',goal:'Bygg bokning (081)',created_at:'2026-10-27T10:00:00Z'},
 {projekt_id:P,projekt_typ:'marknad',source:'projekt',status:'completed',goal:'Annons (081)',created_at:'2026-10-26T10:00:00Z'},
 {projekt_id:'annat',projekt_typ:'bygg',source:'projekt',status:'running',goal:'Annat projekt (081)'}];
u=ctx.projektOmradePoster(P,{rader:kedja},karta,tillagg);
assert(t('produkt','pagar').includes('Bygg bokning (081)'),'ett 081-uppdrag med bara projekt_id räknas till projektet');
assert.equal(t('marknad','byggt'),'Annons (081)');
assert(!JSON.stringify(u).includes('Annat projekt'),'projekt_id för ett annat projekt läcker inte');
let nu=ctx.projektArbetarNu(P,{rader:kedja});
assert.equal(nu.lage,'kor','Zeus arbetar med 081-uppdraget');assert.equal(nu.uppdrag.goal,'Bygg bokning (081)');

// Codex P1 (#268): okänt underlag ger okända kolumner, aldrig exakta nollor eller verifierat byggt.
u=ctx.projektOmradePoster(P,undefined,karta,tillagg);
for(const k of ['produkt.pagar','marknad.byggt','marknad.pagar','forsaljning.byggt','forsaljning.pagar'])assert(u.okanda.has(k),'okända uppdrag gör '+k+' okänt');
assert(!u.okanda.has('produkt.byggt'),'med känd karta är produktens byggt fortfarande känt');
u=ctx.projektOmradePoster(P,U,undefined,tillagg);
assert(u.okanda.has('produkt.byggt')&&u.okanda.has('produkt.pagar'),'en okänd karta gör produktens byggt och pågår okända');
assert(!t('produkt','byggt').includes('Gammalt bygge'),'ett klart uppdrag ersätter inte en okänd karta som verifierat byggt');
u=ctx.projektOmradePoster(P,U,karta,undefined);
assert(u.okanda.has('produkt.backlogg')&&u.okanda.has('produkt.byggt'),'oläsbara tillägg gör produktens kolumner okända');
u=ctx.projektOmradePoster(P,{rader:tasks,partiell:true},karta,tillagg);
assert(u.okanda.has('produkt.pagar'),'en ofullständig uppdragslista ger minimivärden');
assert.equal(ctx.projektTal(0,true),'okänt');assert.equal(ctx.projektTal(2,true),'minst 2');assert.equal(ctx.projektTal(0,false),'0');

// Codex P2 (#268): misslyckade uppdrag är inte pågående.
assert.equal(ctx.projektUppdragKolumn({status:'failed'}),'misslyckad');
u=ctx.projektOmradePoster(P,{rader:[{board_project_id:P,source:'projekt',status:'failed',goal:'Föll'}]},null,[]);
assert.equal(u.produkt.pagar.length,0,'ett misslyckat uppdrag visas inte under Pågår');
assert.equal(u.produkt.misslyckad.length,1);

assert.deepEqual([...ctx.projektVantarPaDig({waiting_on_owner:true},{kraver_atgard:'Godkänn kraven'})],['Godkänn kraven']);
assert.deepEqual([...ctx.projektVantarPaDig({waiting_on_owner:true},null)],['Projektet väntar på ditt beslut.']);
assert.equal(ctx.projektVantarPaDig({waiting_on_owner:false},{kraver_atgard:null}).length,0);

nu=ctx.projektArbetarNu(P,U);assert.equal(nu.lage,'kor');assert.equal(nu.uppdrag.goal,'Bygg betalflöde');
nu=ctx.projektArbetarNu(P,{rader:tasks.filter(x=>x.status!=='running')});assert.equal(nu.lage,'ko');assert.equal(nu.uppdrag.goal,'Återbetalning');
nu=ctx.projektArbetarNu('tomt',U);assert.equal(nu.lage,'inget');
assert.equal(ctx.projektArbetarNu(P,undefined).lage,'okand','okända uppdrag är aldrig "arbetar inte"');
// Codex efter-merge (#268): en ofullständig lista utan aktiva rader är okänd, inte "arbetar inte".
assert.equal(ctx.projektArbetarNu(P,{rader:[{board_project_id:P,status:'completed'}],partiell:true}).lage,'okand','partiell lista utan aktiv rad är okänd');
assert.equal(ctx.projektArbetarNu(P,{rader:[{board_project_id:P,status:'running',goal:'Kör',created_at:'x'}],partiell:true}).lage,'kor','en aktiv rad i en partiell lista räcker');

assert(source.includes('Support är ej igång'),'support visas ärligt som ej igång');
assert(source.includes("produktens komponenter är okända, inte tomma")&&source.includes('Tilläggen kunde inte läsas och är okända.'),'läsfel visas som okänt');
assert(source.includes("schemaCheck(SYSTEMKARTA_SCHEMAS.row,x)"),'systemkartan kontrolleras mot kontraktet');
assert(!/service_role|SUPABASE_SERVICE|sb\.rpc\(|\)\.(insert|update|upsert|delete)\(/.test(source),'projektsidans huvud läser bara');
assert(source.includes('esc(x.titel)')&&source.includes("esc(nu.uppdrag.goal"),'text från databasen escapas');
const portfolj=fs.readFileSync(__dirname+'/src/js/07-portfolj.js','utf8');
assert(portfolj.includes('board_project_id, source, projekt_typ'),'portföljen läser uppdragens projekt_typ för områdesindelningen');
const navigation=fs.readFileSync(__dirname+'/src/js/14-navigation.js','utf8');
const version=JSON.parse(fs.readFileSync(__dirname+'/version.json','utf8'));
assert(navigation.includes('const SITE_BUILD = "'+version.version+'"'),'versionssignalen matchar version.json');
assert(fs.readFileSync(__dirname+'/index.html','utf8').includes(source),'den byggda enkelfilen innehåller projektsidans huvud');
assert(!source.includes('var(--blue)'),'bara färgtoken som finns i Kommandobryggan (--blue är inte definierad)');
assert(source.includes('#app .pjo .pjo-flikar button[aria-selected="true"]{color:var(--text)!important;border-bottom-color:var(--primary)!important'),'den valda fliken syns trots temats knappregler');
assert(source.includes(".or('board_project_id.eq.'+pid+',projekt_id.eq.'+pid)"),'projektets uppdrag läses via båda kopplingarna');
assert(source.includes('role="tabpanel"')&&source.includes('aria-controls=')&&source.includes("tabindex=\"'+(k===val?0:-1)+'\"")&&source.includes("ArrowRight:")&&source.includes("Home:")&&source.includes("End:"),'flikarna följer flikmönstret med tangentbord');
assert(source.includes("const fel=poster[val].misslyckad.length,felTal=projektTal(fel,!!uppdrag?.partiell);"),'antalet misslyckade är minst N när listan är ofullständig');
// Codex efter-merge (#268): ett asynkront lässvar ritar om vyn utan att tappa fokus som sattes innan svaret kom.
{
  let fokus=null,ritningar=0,svara;
  const el=(id,data={})=>({id,dataset:data,tagName:'BUTTON',focus(){fokus=this;}});
  let flik=el('pjo-flik-P-marknad',{pjOmrade:'marknad'});
  const vy={contains:x=>x===flik||x===flikNy,querySelector:s=>s==='#pjo-flik-P-marknad'?flikNy:null};
  let flikNy=el('pjo-flik-P-marknad',{pjOmrade:'marknad'});
  const dom={$:id=>id==='projektVy'?vy:null,esc:x=>String(x),document:{createElement:()=>({}),head:{append(){}},addEventListener(){},get activeElement(){return fokus;},body:{}},
    CSS:{escape:x=>x},aktivtProjekt:()=>'00000000-0000-4000-8000-000000000001',ritaProjektVy:()=>{ritningar++;fokus=null;},
    schemaCheck:()=>true,SYSTEMKARTA_SCHEMAS:{row:{}},projektOversiktHtml:()=>'',projektUtvecklingHtml:()=>'',
    sb:{from:()=>({select:()=>({or:()=>({order:()=>({limit:()=>new Promise(r=>{svara=r;})})})})})}};
  vm.createContext(dom);
  vm.runInContext(source+';this.projektUppdragLas=projektUppdragLas;',dom);
  const pid='00000000-0000-4000-8000-000000000001';
  assert.equal(dom.projektUppdragLas(pid),null,'läsningen pågår');
  const fore=ritningar;
  fokus=flik; // användaren fokuserar en flik innan svaret kommer
  svara({data:[],error:null});

  setTimeout(()=>{
    assert.equal(ritningar,fore+1,'svaret ritar om projektvyn');
    assert.equal(fokus,flikNy,'fokus läggs tillbaka på samma flik efter den asynkrona omritningen');
    console.log('PASS asynkron omritning bevarar fokus');
  },20);
}
console.log('PASS projektsidan: fas, mål, väntar på dig, Zeus nu och arbete per område, projektisolerat och fail-closed');
