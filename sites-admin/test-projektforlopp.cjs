// 133: projektdetaljens förlopp visar budget, estimat, vad som är kvar, åtgärdsval och förhandsvisning.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('let forloppBusy=false');
const source=html.slice(start,html.indexOf('function renderProjektForlopp(',start));
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),thinData:{}};
vm.createContext(ctx);vm.runInContext(source,ctx);
const rad={project_id:'p1',projekt:'Poddar',bygg_status:'bygger',url:'https://zeus-poddar.vercel.app',budget_bygge_sek:50,hojningar_sek:20,
 forbrukat_bygge_sek:48,bygg_klara:2,bygg_misslyckade:1,pagaende:0,komponenter_finns:3,komponenter_delvis:1,komponenter_saknas:2,
 kvar:[{namn:'Nyhetsbrev',status:'saknas',atgard:'Koppla in e-post'},{namn:'<img onerror=1>',status:'delvis'}],utanfor_scope:['Nyhetsbrev'],
 scope_instruktion:'Bara sidan',uppdrag_kvar_uppskattning:3,kostnad_per_uppdrag_uppskattning:6,budget_kvar_sek:2,trolig_total_sek:66,
 kraver_atgard:'Den troliga totalen är högre än budgeten.',senaste_fel:null};
let out=ctx.forloppHtml(rad);
assert(out.includes('Kräver åtgärd'),'åtgärden syns');
assert(out.includes('data-forlopp-hoj="p1"')&&out.includes('data-forlopp-scope="p1"'),'båda valen finns');
assert(out.includes('Trolig total'),'estimatet syns');assert(out.includes('ungefär 3 bygguppdrag kvar'));
assert(out.includes('Nyhetsbrev')&&out.includes('Koppla in e-post'),'det som är kvar listas');
assert(!out.includes('<img onerror'),'namn escapas');
assert(out.includes('<iframe')&&out.includes('sandbox="allow-scripts allow-same-origin allow-forms"'),'förhandsvisningen är sandlådad');
console.log('PASS the project shows budget, estimate, what is left, both actions and a sandboxed preview');
out=ctx.forloppHtml({...rad,kraver_atgard:null,url:'javascript:alert(1)',bygg_status:'klar'});
assert(!out.includes('Kräver åtgärd'));assert(!out.includes('<iframe'),'bara https förhandsvisas');assert(out.includes('Bygget är klart.'));
assert(ctx.forloppHtml(undefined).includes('okänt, inte tomt'),'ett läsfel är okänt');
console.log('PASS no action when nothing is needed, only https is previewed, and a read error is unknown');
// Tobias 2026-10-19: ett misslyckat första bygge visas som misslyckat med orsak, inte som väntande.
const misslyckat={...rad,bygg_status:'vantar',url:null,bygg_klara:0,bygg_misslyckade:1,pagaende:0,kraver_atgard:null,
 senaste_fel:'Projekt: ZEUS_PRODUKTER_REPO saknas i workerns .env (docs/projekt/INSTALLATION.md). Inget modellanrop gjordes.'};
let lage=ctx.projektByggLage(misslyckat);
assert(lage&&lage.etikett==='Bygget misslyckades'&&lage.pc,'saknad datorkonfiguration känns igen');
out=ctx.forloppHtml(misslyckat);
assert(out.includes('Bygget misslyckades')&&out.includes('ZEUS_PRODUKTER_REPO')&&out.includes('Ingen körning pågår'),'orsak och att inget pågår syns');
assert(out.includes('Molnbygget kan inte ta över'),'molnbygget som inte är driftsatt skiljs från datorns konfiguration');
assert(out.includes('startas inte om')&&out.includes('nytt bygguppdrag'),'om ett nytt uppdrag skapas sägs');
lage=ctx.projektByggLage({...misslyckat,senaste_fel:'växeln HTTP 500'});
assert(lage&&!lage.pc&&lage.orsak.includes('växeln HTTP 500'),'annat fel visas som det är');
assert(ctx.projektByggLage({...misslyckat,pagaende:1})===null,'ett pågående bygge är inte misslyckat');
assert(ctx.projektByggLage({...misslyckat,bygg_misslyckade:0})===null,'utan misslyckat bygge väntar projektet');
assert(ctx.projektByggLage({...misslyckat,bygg_klara:1,bygg_status:'bygger'})===null,'ett tidigare lyckat bygge ändrar inte statusen');
const runtime=fs.readFileSync(__dirname+'/../cloud_runtime.py','utf8');
assert.strictEqual(vm.runInContext('MOLNBYGGE_DRIFTSATT',ctx),/\nSPLIT_BUILD_READY = True\n/.test(runtime),'texten om molnbygget följer SPLIT_BUILD_READY');
console.log('PASS a failed first build shows the failure, its cause, that nothing runs, and keeps PC config apart from the cloud build');
// Tobias 2026-10-19: det ägaren skriver får inte försvinna när vyn uppdateras.
out=ctx.forloppHtml(misslyckat,{belopp:'250',motivering:'Bygg klart',instruktion:'Bara sidan nu',hoj:true});
assert(out.includes('value="250"')&&out.includes('value="Bygg klart"')&&out.includes('Bara sidan nu'),'utkastet ritas tillbaka');
assert(out.includes('data-forlopp-snabb="250" aria-pressed="true"'),'valt snabbval markeras');
assert(out.includes('Ny byggbudget blir'),'den nya budgeten visas innan beslutet');
assert(ctx.forloppNyBudget(50,'abc')===''&&ctx.forloppNyBudget(50,'6000')==='','ogiltigt belopp ger ingen förhandsvisning');
assert(!ctx.forloppHtml(misslyckat,{belopp:'"><img onerror=1>'}).includes('<img onerror'),'utkastet escapas');
const thin=fs.readFileSync(__dirname+'/src/js/02-thin-ui.js','utf8'),forl=fs.readFileSync(__dirname+'/src/js/19-projektforlopp.js','utf8');
assert(thin.includes('if(detail.dataset.sig!==detailHtml)'),'projektdetaljen ritas bara om när innehållet ändras');
assert(forl.includes('if(box.dataset.sig===sig)return'),'förloppet ritas bara om när det ändras');
console.log('PASS typed values survive refreshes, quick picks and the new budget show, and drafts are escaped');
// 139: current infrastructure status, including provider quota and stalled automation.
ctx.thinData.zeus_projekt_infrastruktur={rows:[{project_id:'p1',slug:'poddar',repo:'Carneteg/zeus-produkter',status:'blockerad',
 service:'github',code:'quota',http_status:507,hinder:'Lagringsutrymme eller kvot är slut.',created_at:new Date().toISOString(),retry_at:new Date().toISOString()}]};
out=ctx.forloppHtml(misslyckat);
assert(out.includes('Byggplatsen är blockerad')&&out.includes('Lagringsutrymme')&&out.includes('HTTP 507'),'kvot och tjänst syns tydligt');
assert(out.includes('Senaste misslyckade byggförsöket'),'historiskt PC-fel är skilt från nuläget');
const infra=ctx.thinData.zeus_projekt_infrastruktur.rows[0];infra.status='klar';infra.vercel_project='prj_demo';
out=ctx.forloppHtml(misslyckat);
assert(out.includes('Byggplatsen är förberedd')&&out.includes('inte ett färdigt bygge')&&out.includes('Molnbyggaren är ännu inte aktiverad'),'klar resurs får inte påstå färdig produkt');
infra.status='vantar';infra.created_at='2020-01-01T00:00:00Z';
assert.strictEqual(ctx.projektInfraStale(infra,Date.parse('2020-01-01T01:59:00Z')),false,'ingen falsk varning före två timmar');
assert.strictEqual(ctx.projektInfraStale(infra,Date.parse('2020-01-01T02:01:00Z')),true,'klockan ensam kan göra samma oförändrade rad för gammal');
assert(ctx.forloppHtml(misslyckat).includes('Automatiken verkar ha stannat'),'utebliven körning rapporteras');
infra.status='blockerad';infra.hinder='<img onerror=1>';
assert(!ctx.forloppHtml(misslyckat).includes('<img onerror'),'hindertext escapas');
console.log('PASS automatic infrastructure shows quota, stalled execution, current state and historical failure without claiming delivery');
