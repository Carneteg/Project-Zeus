// Mandatet research är tillåtet i databasen sedan 146 (zeus_projektmandat_mandat_check), och ett
// stoppat projekt kan sakna byggkostnad. Om vyernas kontrakt avvisar sådana rader visar
// Kommandobryggan "Projektlistan kunde inte hämtas" och idébesluten blir okända.
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const root=path.join(__dirname,'..');
const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
const start=html.indexOf('function schemaCheck(');
assert.ok(start>=0,'schemaCheck finns i sidan');
let depth=0,end=html.indexOf('{',start);
for(;end<html.length;end++){if(html[end]==='{')depth++;else if(html[end]==='}'){depth--;if(!depth)break;}}
const ctx={};vm.createContext(ctx);vm.runInContext(html.slice(start,end+1),ctx);
const schema=f=>JSON.parse(fs.readFileSync(path.join(root,'contracts/views',f),'utf8'));

const ide={"ide_id":"5c7a4b7f-5900-4235-ae4d-f2a84336c6f5","titel":"prov","kalla":"tobias","status":"godkand","kort":{"risker":"Få köpare","kostnad":"Låg","problem":"Småföretag saknar en enkel bokningssida.","malgrupp":"Svenska småföretag","efterfragan":[{"url":"https://example.com/a","kalla":"forum","belagg":"Frågor i forum"}],"konkurrenter":"Två verktyg","stoppvillkor":"Ingen försäljning efter 300 kr","intaktsmodell":"Abonnemang"},"project_id":"85484815-1dad-4849-8310-3ed615416882","created_at":"2026-10-27T16:48:31.073003+00:00","updated_at":"2026-10-27T16:48:31.073003+00:00","ronder":1,"max_ronder":3,"domare_kod":"KÖR","domare_utlatande":"prov","board_version":1,"board_kod":"KÖR","board_sakerhet":"hög","board_utlatande":"prov","board_sha":"2c3d7fe495debc264832f40a2663bca683a568080c2af52be893a735401bb69e","budget_bygge_sek":50,"budget_verktyg_sek":0,"budget_annonser_sek":0,"mandat":["publicera","research"],"budget_utskick_sek":0,"acceptanskriterier":["Sidan laddar på mobil"],"designreferens":null,"board_uppdrag_id":"a08f071c-e9c5-4b7e-8967-6df74fcea087","board_uppdrag_status":"completed","board_uppdrag_i_felko":false,"rond_uppdrag":[{"id":"723ca9a5-58ea-41f6-8287-47028d218019","roll":"expert","andrad":"2026-10-27T16:48:31.073003+00:00","status":"completed","i_felko":false},{"id":"30f16ce2-087a-426e-b6d1-756a6bca98f8","roll":"expert","andrad":"2026-10-27T16:48:31.073003+00:00","status":"completed","i_felko":false},{"id":"8bee834d-229b-4983-8eb7-942841a8b9cd","roll":"domare","andrad":"2026-10-27T16:48:31.073003+00:00","status":"completed","i_felko":false},{"id":"a08f071c-e9c5-4b7e-8967-6df74fcea087","roll":"board","andrad":"2026-10-27T16:48:31.073003+00:00","status":"completed","i_felko":false}]};
assert.ok(ctx.schemaCheck(schema('zeus_ide_status.row.schema.json'),ide),'idérad med mandatet research godtas');
assert.ok(!ctx.schemaCheck(schema('zeus_ide_status.row.schema.json'),{...ide,mandat:['okant']}),'okänt mandat avvisas');

const projekt={project_id:ide.project_id,projekt:'prov',projekt_status:'dödad',mandat:['publicera','research'],
  budget_bygge_sek:50,forbrukat_bygge_sek:null,intakt_verifierad_sek:0,godkand_at:'2026-10-27T16:48:31+00:00'};
const ps=schema('zeus_projekt_drift.row.schema.json');
assert.ok(ctx.schemaCheck(ps,projekt),'stoppat projekt med research och utan byggkostnad godtas');
assert.ok(!ctx.schemaCheck(ps,{...projekt,mandat:['okant']}),'okänt mandat avvisas i projektvyn');
assert.ok(!ctx.schemaCheck(ps,{...projekt,forbrukat_bygge_sek:'50'}),'byggkostnad som text avvisas');
console.log('test-mandat-research ok');
