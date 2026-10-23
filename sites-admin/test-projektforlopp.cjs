// 133: projektdetaljens förlopp visar budget, estimat, vad som är kvar, åtgärdsval och förhandsvisning.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
// These transitions are part of the existing required client-check job.
require('./test-projektflikar.cjs');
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
assert(!out.includes('Molnbygget kan inte ta över'),'aktiverad byggkod visar ingen avstängd-varning');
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
assert(out.includes('Byggplatsen är förberedd')&&out.includes('inte ett färdigt bygge')&&!out.includes('Molnbyggaren är ännu inte aktiverad'),'klar resurs får inte påstå färdig produkt');
infra.status='vantar';infra.created_at='2020-01-01T00:00:00Z';
assert.strictEqual(ctx.projektInfraStale(infra,Date.parse('2020-01-01T01:59:00Z')),false,'ingen falsk varning före två timmar');
assert.strictEqual(ctx.projektInfraStale(infra,Date.parse('2020-01-01T02:01:00Z')),true,'klockan ensam kan göra samma oförändrade rad för gammal');
assert(ctx.forloppHtml(misslyckat).includes('Automatiken verkar ha stannat'),'utebliven körning rapporteras');
infra.status='blockerad';infra.hinder='<img onerror=1>';
assert(!ctx.forloppHtml(misslyckat).includes('<img onerror'),'hindertext escapas');
console.log('PASS automatic infrastructure shows quota, stalled execution, current state and historical failure without claiming delivery');

// Båda kodlägena provas i separata scope. Aktivering är aldrig ett leveranskvitto.
for(const aktiv of [false,true]){
 const c={esc:ctx.esc,thinData:{zeus_projekt_infrastruktur:{rows:[{project_id:'p1',slug:'poddar',status:'klar',repo:'Carneteg/zeus-produkter'}]}}};
 vm.createContext(c);
 const flagga=/const MOLNBYGGE_DRIFTSATT=(true|false);/g;
 assert.strictEqual([...source.matchAll(flagga)].length,1,'exakt en kodflagga');
 vm.runInContext(source.replace(flagga,'const MOLNBYGGE_DRIFTSATT='+aktiv+';'),c);
 assert.strictEqual(Boolean(c.projektByggLage(misslyckat).moln),!aktiv,'varningen följer kodläget');
 const infraHtml=c.projektInfraHtml('p1');
 assert.strictEqual(infraHtml.includes('Molnbyggaren är ännu inte aktiverad'),!aktiv,'byggplatsens varning följer kodläget');
 assert(infraHtml.includes('inte ett färdigt bygge'),'aktivering får inte påstå leverans');
 const vy=c.forloppHtml(misslyckat);
 assert(vy.includes('Senaste misslyckade byggförsöket')&&vy.includes('Ingen publicerad adress ännu'),'historik och saknad leverans finns kvar i båda lägena');
 assert(!vy.includes('Bygget är klart.'),'flaggan gör inte ett misslyckat bygge klart');
}
console.log('PASS both build flag modes preserve failure history and require separate delivery evidence');

// 140: ägarens produktkrav. Beställda krav, acceptans och obeslutade förslag hålls isär, och ett läsfel är okänt.
{
 const s0=html.indexOf('function schemaCheck(s,v)'),s1=html.indexOf('function keyMessage(',s0);
 const p0=html.indexOf('let produktkravBusy=false'),p1=html.indexOf('function renderProjektProduktkrav(',p0);
 assert(s0>0&&p0>0&&p1>p0,'produktkravsmodulen finns i sidan');
 const pctx={esc:ctx.esc,thinData:{},RPC_SCHEMAS:{}};vm.createContext(pctx);
 vm.runInContext(html.slice(s0,s1),pctx);
 const a0=html.indexOf("RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema']=");
 vm.runInContext(html.slice(a0,p0),pctx);vm.runInContext(html.slice(p0,p1),pctx);
 const P='11111111-1111-4111-8111-111111111111';
 assert.strictEqual(pctx.produktkravRad(P),undefined,'utan data är kraven okända');
 assert(pctx.produktkravHtml(P,undefined).includes('okänt, inte tomt'),'ett läsfel visas som okänt');
 pctx.thinData.zeus_projekt_produktkrav={rows:[
  {project_id:P,version:1,bestallda:['Gammal kundportal med inloggning'],acceptans:[],forslag:[],kalla:'agaren',created_at:new Date().toISOString()},
  {project_id:P,version:2,bestallda:['Separat kundportal med inloggning','<img onerror=1> körschema per del'],acceptans:['Kund A kan inte läsa kund B:s material'],
   forslag:['Deadlinevarningar för evenemang'],kalla:'github:Carneteg/Project-Zeus#86',created_at:new Date().toISOString()},
  {project_id:'22222222-2222-4222-8222-222222222222',version:5,bestallda:['Annat projekts krav som inte ska synas'],acceptans:[],forslag:[],kalla:'agaren',created_at:new Date().toISOString()}],error:false};
 const r=pctx.produktkravRad(P);
 assert.strictEqual(r.version,2,'senaste versionen för just detta projekt väljs');
 let o=pctx.produktkravHtml(P,r);
 assert(o.includes('Version 2')&&o.includes('github:Carneteg/Project-Zeus#86'),'version och källa syns');
 assert(o.includes('Förslag, inte beslutade')&&o.includes('Deadlinevarningar'),'förslag är märkta som obeslutade');
 assert(!o.includes('<img onerror')&&!o.includes('Annat projekts krav'),'krav escapas och projekt hålls isär');
 assert(o.includes('låsta acceptanskriterier ändras inte'),'låsta kriterier ändras inte här');
 assert(o.includes('data-produktkrav-spara="'+P+'"'),'spara-knappen gäller projektet');
 assert(pctx.produktkravHtml(P,null).includes('Inga produktkrav sparade'),'utan krav sägs det tydligt');
 o=pctx.produktkravHtml(P,r,{bestallda:'Utkast som inte får försvinna',open:true});
 assert(o.includes('Utkast som inte får försvinna')&&o.includes(' open>'),'utkastet ritas tillbaka');
 assert.deepStrictEqual([...pctx.produktkravRader('  Första kravet här  \n\n Andra kravet här\n')],['Första kravet här','Andra kravet här'],'en rad per krav, tomma rader bort');
 const S=pctx.RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema'];
 const ok={p_projekt:P,p_bestallda:['Separat kundportal med inloggning'],p_acceptans:[],p_forslag:[],p_kalla:'agaren'};
 assert(pctx.schemaCheck(S,ok),'giltiga krav godtas');
 for(const bad of [{p_bestallda:[]},{p_bestallda:['kort']},{p_bestallda:['Samma krav här','Samma krav här']},
                   {p_kalla:'https://example.com'},{p_projekt:'p1'},{p_forslag:[1]}])
  assert(!pctx.schemaCheck(S,{...ok,...bad}),'ogiltiga krav stoppas före anropet: '+JSON.stringify(bad));
 const src=fs.readFileSync(__dirname+'/src/js/21-produktkrav.js','utf8');
 assert(src.includes('client.rpc("zeus_projekt_satt_produktkrav",{p_projekt:args.p_projekt,p_bestallda:args.p_bestallda,p_acceptans:args.p_acceptans,p_forslag:args.p_forslag,p_kalla:args.p_kalla})'),'bara kontrakterade argument skickas');
 assert(src.includes('if(box.dataset.sig===sig)return'),'produktkraven ritas bara om när de ändras');
 assert(!/request\.jwt|claims|service_role/.test(src),'ingen förfalskad identitet eller servernyckel');
 console.log('PASS product requirements: latest version per project, undecided suggestions marked, escaped, validated before the owner call');
}
// 140, #94: sparandet är asynkront. Ett sent svar binds till sessionen och projektet det gällde.
(async()=>{
 const s0=html.indexOf('function schemaCheck(s,v)'),s1=html.indexOf('function keyMessage(',s0);
 const a0=html.indexOf("RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema']=");
 const q0=html.indexOf('let produktkravBusy=false'),slut='if(sparad)await loadThin(true);\n}',q1=html.indexOf(slut,q0)+slut.length;
 assert(s0>0&&a0>0&&q0>a0&&q1>q0,'hela sparandet finns i sidan');
 const P='11111111-1111-4111-8111-111111111111',Q='22222222-2222-4222-8222-222222222222';
 const svar=(pid=P)=>({data:{project_id:pid,version:3,ny:true,sha256:'a'.repeat(64)},error:null});
 function miljo(){
  const els={produktkravBestallda:{value:'Separat kundportal med inloggning'},produktkravAcceptans:{value:''},produktkravForslag:{value:''},
   produktkravKalla:{value:'agaren'},produktkravMessage:{textContent:''}};
  els.projektProduktkrav={dataset:{pid:P},remove(){delete els.projektProduktkrav;}};
  els.projectDriftDetail={append(n){els[n.id]=n;}};
  const m={els,msgs:[],loads:0,calls:[],pending:[]};
  m.klient={rpc:(name,args)=>{m.calls.push([name,args]);return new Promise((res,rej)=>m.pending.push({res,rej}));}};
  const c={esc:ctx.esc,thinData:{},RPC_SCHEMAS:{},KEY_UUID:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
   $:id=>els[id],document:{querySelector:()=>null,activeElement:null,
    createElement:()=>({dataset:{},innerHTML:'',contains:()=>false,addEventListener(){},remove(){delete els[this.id];}})},confirm:()=>true,thinGeneration:1,sb:m.klient,
   thinMessage:t=>m.msgs.push(t),loadThin:async()=>{m.loads++;}};
  vm.createContext(c);vm.runInContext(html.slice(s0,s1),c);vm.runInContext(html.slice(a0,q0),c);vm.runInContext(html.slice(q0,q1),c);
  m.c=c;m.busy=()=>vm.runInContext('produktkravBusy',c);return m;
 }
 const vanta=()=>new Promise(r=>setImmediate(r));
 // 1. Normalt svar: bekräftelse, utkastet rensas och en ny läsning görs.
 let m=miljo();vm.runInContext("produktkravUtkast['"+P+"']={bestallda:' Separat kundportal med inloggning ',acceptans:'',forslag:'',kalla:'agaren'}",m.c);
 let k=m.c.produktkravSpara(P);assert(m.busy(),'knappen är upptagen under anropet');
 m.c.produktkravSpara(P);assert.strictEqual(m.calls.length,1,'ett andra klick under anropet skickar inget');
 m.pending[0].res(svar());await k;
 assert.strictEqual(m.loads,1);assert(m.msgs[0].includes('version 3'));assert(!m.busy());
 assert.strictEqual(vm.runInContext("produktkravUtkast['"+P+"']",m.c),undefined,'utkastet rensas efter bekräftad sparning');
 assert.deepStrictEqual(Object.keys(m.calls[0][1]).sort(),['p_acceptans','p_bestallda','p_forslag','p_kalla','p_projekt'],'bara kontrakterade argument');
 // 2. Utloggning medan anropet pågår (generation++ och sb=null, som resetThin): sent svar skriver ingenting.
 for(const svarslut of [svar(),{data:null,error:{message:'zeus_spärr: bara ägaren sparar'}},'avvisad']){
  m=miljo();k=m.c.produktkravSpara(P);await vanta();
  m.c.thinGeneration++;m.c.sb=null;m.c.resetProduktkrav();
  if(svarslut==='avvisad')m.pending[0].rej(Error('nätverk'));else m.pending[0].res(svarslut);await k;
  assert.deepStrictEqual([m.msgs.length,m.loads],[0,0],'sent svar efter utloggning ger varken meddelande eller laddning: '+JSON.stringify(svarslut));
  assert(!m.busy()&&!m.els.projektProduktkrav,'nästa session börjar utan upptagen knapp och utan den gamla rutan');
 }
 // 3. Sessionsbyte med ny klient i ny generation: samma sak.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.c.thinGeneration++;m.c.sb={rpc:()=>{throw Error('ny session');}};m.c.resetProduktkrav();
 m.pending[0].res(svar());await k;assert.deepStrictEqual([m.msgs.length,m.loads],[0,0],'ett svar till den gamla sessionen når inte den nya');
 // 3b. Ny generation med samma klient (resetThin vid arbetsytebyte): samma sak.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.c.thinGeneration++;m.c.resetProduktkrav();m.pending[0].res(svar());await k;
 assert.deepStrictEqual([m.msgs.length,m.loads,m.busy()],[0,0,false],'ny generation med samma klient: inget skrivs');
 // 4. Annan klient i samma generation räknas också som ett byte.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.c.sb={rpc(){}};m.pending[0].res(svar());await k;
 assert.deepStrictEqual([m.msgs.length,m.loads,m.busy()],[0,0,false],'ny klient: inget skrivs, knappen frigörs');
 // 5. Ägaren har bytt projekt: ett fel skrivs aldrig i det nya projektets ruta.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.els.projektProduktkrav.dataset.pid=Q;m.els.produktkravMessage.textContent='';
 m.pending[0].res({data:null,error:{message:'zeus_spärr: bara ägaren sparar ett projekts produktkrav'}});await k;
 assert.strictEqual(m.els.produktkravMessage.textContent,'','felet hamnar inte i ett annat projekts ruta');
 assert(m.msgs[0].includes('tidigare projektet')&&m.msgs[0].includes('bara ägaren'),'felet syns i den allmänna raden');
 // 6. Svar för ett annat projekt bekräftar inte sparandet.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.pending[0].res(svar(Q));await k;
 assert.strictEqual(m.loads,0);assert(m.els.produktkravMessage.textContent.includes('kunde inte bekräftas'));
 // 7. Avvisat anrop och spärr i samma session: texten visas och knappen frigörs.
 m=miljo();k=m.c.produktkravSpara(P);await vanta();m.pending[0].rej(Error('zeus_spärr: bara ägaren sparar ett projekts produktkrav'));await k;
 assert.strictEqual(m.els.produktkravMessage.textContent,'bara ägaren sparar ett projekts produktkrav');assert(!m.busy());
 // 8. En misslyckad efterföljande läsning gör inte en bekräftad sparning till ett fel.
 m=miljo();m.c.loadThin=async()=>{throw Error('läsfel');};k=m.c.produktkravSpara(P);await vanta();m.pending[0].res(svar());
 await assert.rejects(k);assert(m.msgs[0].includes('version 3')&&!m.els.produktkravMessage.textContent.includes('kunde inte'),'bekräftelsen står kvar');
 // 9. Utan session skickas inget.
 m=miljo();m.c.sb=null;await m.c.produktkravSpara(P);assert.strictEqual(m.calls.length,0,'utan klient inget anrop');
 assert.deepStrictEqual([m.els.produktkravMessage.textContent,m.msgs.length,m.busy()],['',0,false],'utan klient ändras ingenting');
 // resetThin, den enda platsen där generationen räknas upp, nollställer produktkraven.
 const r0=html.indexOf('function resetThin(){'),r1=html.indexOf('\n',r0);
 assert(r0>0&&html.slice(r0,r1).includes("resetProduktkrav()")&&html.slice(r0,r1).includes('++thinGeneration'),'resetThin nollställer produktkraven');
 // #94 R1: läsfel och lyckad tom läsning ritas olika, åt båda hållen, med den riktiga renderingen.
 const rendera=(m,data)=>{m.c.thinData.zeus_projekt_produktkrav=data;m.c.renderProjektProduktkrav(P);return m.els.projektProduktkrav.innerHTML;};
 m=miljo();delete m.els.projektProduktkrav;
 assert(rendera(m,{rows:[],error:true}).includes('okänt, inte tomt'),'läsfelet visas som okänt');
 let h=rendera(m,{rows:[],error:false});
 assert(!h.includes('okänt, inte tomt')&&h.includes('Inga produktkrav sparade')&&h.includes('data-produktkrav-spara="'+P+'"'),'fel → tomt: feltexten försvinner och första formuläret visas');
 h=rendera(m,{rows:[],error:true});
 assert(h.includes('okänt, inte tomt')&&!h.includes('Inga produktkrav sparade'),'tomt → fel: tomt påstås inte längre');
 rendera(m,{rows:[],error:false});m.els.projektProduktkrav.innerHTML='orörd';
 assert.strictEqual(rendera(m,{rows:[],error:false}),'orörd','samma tomma läsning ritas inte om, så att det som skrivs finns kvar');
 // #94 R2: ägaren skriver B medan A sparas. Kvittensen för A raderar inte B, och B ritas tillbaka.
 const A='Första kravet som skickas nu',B='Nyare krav skrivet under anropet';
 for(const fel of [false,true]){
  m=miljo();m.els.produktkravBestallda.value=A;k=m.c.produktkravSpara(P);await vanta();
  assert.deepStrictEqual([...m.calls[0][1].p_bestallda],[A],'A skickas');
  m.els.produktkravBestallda.value=B;m.c.produktkravSparaUtkast(P);
  m.pending[0].res(fel?{data:null,error:{message:'syntetiskt fel'}}:svar());await k;
  assert.strictEqual(vm.runInContext("produktkravUtkast['"+P+"'].bestallda",m.c),B,(fel?'misslyckat':'lyckat')+' anrop: det nyare utkastet B finns kvar');
  assert.strictEqual(m.loads,fel?0:1);
  delete m.els.projektProduktkrav;
  h=rendera(m,{rows:[{project_id:P,version:3,bestallda:[A],acceptans:[],forslag:[],kalla:'agaren',created_at:new Date().toISOString()}],error:false});
  assert(h.includes(B)&&h.includes('Version 3'),'omritningen efter sparningen visar B i formuläret och A som sparad version');
 }
 // Utan nyare ändring rensas utkastet efter kvittens (fall 1), också när bara blanksteg skiljer.
 console.log('PASS product requirements save: late replies bound to session, generation and project; busy and drafts reset on logout');
})().catch(e=>{console.error(e);process.exit(1);});


// 161-fix: stoppade projekt visar orsak, steg, åtgärd och ansvarig.
{
 const src=fs.readFileSync(__dirname+'/src/js/24-projektoversikt.js','utf8');
 const a=src.indexOf('function d2Tid('),b=src.indexOf('// Vilka projekt',a);
 assert(a>=0&&b>a,'diagnosfunktionerna finns');
 const task={id:'11111111-1111-4111-8111-111111111111',board_project_id:'p1',status:'failed',
  goal:'Bygg och publicera poddsidan',error:'Projekt: ZEUS_PRODUKTER_REPO saknas i körmiljön.',created_at:'2026-10-22T10:00:00Z'};
 const dctx={PF:{tasks:[task]},thinData:{zeus_felko:{rows:[],error:false}},
  esc:s=>String(s??'').replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]))};
 vm.createContext(dctx);vm.runInContext(src.slice(a,b),dctx);
 let d=dctx.d2ProjektDiagnos({id:'p1',status:'stoppad'},null);
 assert.strictEqual(d.rubrik,'Byggplatsen saknar produkt-repo');
 assert(d.orsak.includes('ZEUS_PRODUKTER_REPO')&&d.steg.includes('Bygg och publicera'),'konkret orsak och stoppat steg');
 assert(d.atgard.includes('Ange och verifiera')&&d.ansvar.includes('Driftansvarig'),'konkret fix och ansvarig');
 task.error+=' Inga modellanrop gjordes.';d=dctx.d2ProjektDiagnos({id:'p1',status:'stoppad'},null);
 assert(d.orsak.includes('Inga modellanrop gjordes'),'verifierad effektfrihet bevaras i den läsbara orsaken');
 let html=dctx.d2Larm({id:'p1',status:'stoppad'},{bygg_misslyckade:2});
 assert(html.includes('De två senaste byggena misslyckades'),'befintlig misslyckandesammanfattning bevaras');
 for(const text of ['Orsak','Stoppat steg','Rekommenderad åtgärd','Vem behöver agera','Tekniska detaljer'])assert(html.includes(text),text+' visas');
 dctx.PF.tasks=[];d=dctx.d2ProjektDiagnos({id:'p1',status:'stoppad'},null);
 assert(d.orsak.includes('Ingen maskinläsbar felorsak')&&d.atgard.includes('Registrera orsaken'),'saknat underlag sägs uttryckligen');
 assert.strictEqual(dctx.d2ProjektDiagnos({id:'p1',status:'aktiv'},null),null,'friskt projekt får inget falskt larm');
 const portfolio=fs.readFileSync(__dirname+'/src/js/07-portfolj.js','utf8');
 assert(portfolio.includes('source, error, result'),'felbevis laddas till projektvyn');
 console.log('PASS stopped projects show cause, failed step, suitable fix, owner and explicit unknown state');
}
