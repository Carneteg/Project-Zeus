// UX P0: processläge och rekommendation är separata; aktivt kräver en pågående körning;
// en filanalys utan idékort är inte lyckad; en gemensam beslutssammanfattning.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const UX_IKON=');
const source=html.slice(start,html.indexOf('function renderNastaAtgarder(',start));
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))};
vm.createContext(ctx);vm.runInContext(source,ctx);
const P=r=>ctx.ideaProcess(r);
// Rapportens fall: Styrelsens uppdrag i felkön visas som blockerat, inte som arbetande.
let p=P({status:'analys',domare_kod:'STOPPA',rond_uppdrag:[{roll:'expert',status:'completed'},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true}]});
assert.strictEqual(p.lage,'blockerad');assert.strictEqual(p.fas,'styrelsen');assert(p.orsak.includes('har fastnat'));assert(p.nasta.includes('Kör Styrelsen igen'));
// Rekommendationen är ett eget fält: Domarens STOPPA är inte ett tekniskt stopp.
const rek=ctx.ideaRecommendation({status:'analys',domare_kod:'STOPPA'});assert.strictEqual(rek.kalla,'Domaren');assert.strictEqual(rek.text,'Stoppa');
// Köad är inte pågående; pågående kräver claimed/running.
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'pending'},{roll:'expert',status:'completed'}]});assert.strictEqual(p.lage,'koad');assert(p.detalj.includes('1 av 2'));
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'completed'},{roll:'domare',status:'running'}]});assert.strictEqual(p.lage,'kors');assert.strictEqual(p.fas,'domaren');
// Utan rondens uppdrag och utan belägg: okänt, aldrig aktivt.
p=P({status:'analys'});assert.strictEqual(p.lage,'okand');
p=P({status:'analys',board_uppdrag_status:'failed',board_uppdrag_i_felko:true});assert.strictEqual(p.lage,'blockerad');
assert.strictEqual(P({status:'vantar_godkannande'}).lage,'vantar_dig');
// Filanalys: klar körning utan idékort är inte lyckad.
assert.strictEqual(ctx.uploadOutcome({lage:'ofullstandigt',uppdrag_status:'completed'}).text,'Analys klar – behöver kompletteras');
assert.strictEqual(ctx.uploadOutcome({lage:'utan_ide',uppdrag_status:'completed'}).lage,'vantar_dig');
assert.strictEqual(ctx.uploadOutcome({lage:'ide_skapad'}).lage,'klar');
assert.strictEqual(ctx.uploadOutcome({lage:'analyseras',uppdrag_status:'pending'}).lage,'koad');
// Tobias 2026-10-29: cancelled och aborted heter Avslaget (som avslagen i 105), skilt från misslyckat.
assert.strictEqual(ctx.uploadOutcome({lage:'analyseras',uppdrag_status:'cancelled'}).text,'Analysen avslogs');
assert.strictEqual(ctx.uploadOutcome({lage:'analyseras',uppdrag_status:'aborted'}).text,'Analysen avslogs');
assert.strictEqual(ctx.uploadOutcome({lage:'analyseras',uppdrag_status:'failed'}).text,'Analysen misslyckades');
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'cancelled'}]});assert.strictEqual(p.lage,'blockerad');assert(p.orsak.includes('avslogs'),p.orsak);
// Ägarens överstyrning: ett misslyckat Board-uppdrag går före en misslyckad expert; bara en expert ger roll expert.
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'failed',i_felko:true},{roll:'expert',status:'completed'},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true}]});
assert.strictEqual(p.roll,'board');assert.strictEqual(p.fas,'styrelsen');assert(p.nasta.includes('Kör Styrelsen igen'),p.nasta);
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'failed',i_felko:true},{roll:'expert',status:'completed'}]});
assert.strictEqual(p.roll,'expert');assert.strictEqual(p.fas,'experter');
// Codex motfall (#1270): överstyrning bara när den senaste Board har misslyckats och inget uppdrag i ronden är aktivt (122).
p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:'failed',i_felko:true},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true}]});
assert.strictEqual(p.overstyr,true);
for(const aktiv of ['pending','claimed','running']){
 p=P({status:'analys',rond_uppdrag:[{roll:'expert',status:aktiv},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true}]});
 assert.notStrictEqual(p.overstyr,true,aktiv);assert(!p.nasta.startsWith('Kör Styrelsen igen'),p.nasta);
}
for(const ny of ['pending','claimed','running']){
 p=P({status:'analys',board_uppdrag_status:ny,rond_uppdrag:[{roll:'expert',status:'completed'},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true},{roll:'board',status:ny}]});
 assert.notStrictEqual(p.overstyr,true,ny);assert.notStrictEqual(p.lage,'blockerad',ny);
}
p=P({status:'analys',rond_uppdrag:[{roll:'domare',status:'completed'},{roll:'board',status:'failed'},{roll:'board',status:'cancelled'}]});assert.strictEqual(p.overstyr,true);
// Codex P2 (review 6146860551): Domarens utlåtande ska höra till den senaste ronden (122:163).
// (a) Domaren misslyckades i den senaste ronden; domare_utlatande är från en äldre rond: ingen överstyrning.
p=P({status:'analys',domare_utlatande:'VÄNTA från rond 1',domare_kod:'VÄNTA',rond_uppdrag:[{roll:'expert',status:'failed',i_felko:true},{roll:'domare',status:'failed',i_felko:true},{roll:'board',status:'failed',i_felko:true}]});
assert.notStrictEqual(p.overstyr,true);
// (b) Rondläget okänt (rond_uppdrag null): ingen överstyrning.
p=P({status:'analys',domare_utlatande:'x',board_uppdrag_status:'failed',board_uppdrag_i_felko:true,rond_uppdrag:null});
assert.strictEqual(p.lage,'blockerad');assert.strictEqual(p.overstyr,false);
// (c) Domaren klar i ronden, Board misslyckad och inget aktivt: överstyrning.
p=P({status:'analys',domare_utlatande:'VÄNTA',rond_uppdrag:[{roll:'expert',status:'completed'},{roll:'domare',status:'completed'},{roll:'board',status:'failed',i_felko:true}]});
assert.strictEqual(p.overstyr,true);assert.strictEqual(p.roll,'board');
p=P({status:'analys',board_uppdrag_status:'aborted'});assert(p.orsak.includes('Styrelsens uppdrag avslogs'),p.orsak);
// En sammanfattning: idéer, blockerade analyser och uppdragsgodkännanden räknas ihop, okänt redovisas.
vm.runInContext("var ideaReady=true,ideaRows=[{status:'vantar_godkannande',titel:'Nordic JobMatch'},{status:'analys',rond_uppdrag:[{roll:'board',status:'failed',i_felko:true}]}],commandApprovalCount=0,PF={loaded:true,requests:[]},ideaUploadCheckedAt=1,ideaUploadRows=[]",ctx);
let s=ctx.beslutSammanfattning();
assert.strictEqual(s.total,2);assert.strictEqual(s.ideer,1);assert(s.poster[0].text.includes('Nordic JobMatch'));assert.strictEqual(s.okanda.length,0);
vm.runInContext("commandApprovalCount=null",ctx);s=ctx.beslutSammanfattning();assert(s.okanda.includes('uppdragsgodkännanden'));
assert(ctx.uxChip('blockerad','Blockerat').includes('<svg')&&ctx.uxChip('blockerad','Blockerat').includes('Blockerat'),'färg kombineras med ikon och text');
console.log('PASS process state separate from recommendation, blocked is never active, file analysis outcome honest, one decision summary');
// Drift: köragent online, arbete pågår och verifierat resultat är tre separata signaler.
{
 const ds=html.slice(html.indexOf('function driftSignaler('),html.indexOf('function renderDriftSignaler('));
 const d={esc:ctx.esc,uxChip:ctx.uxChip,UX_IKON:ctx.UX_IKON,$:()=>({textContent:'Köragent online'}),commandActiveTasks:0,driftStatusData:null};
 vm.createContext(d);vm.runInContext(html.slice(start,html.indexOf('function renderNastaAtgarder(',start))+ds,d);
 let s=Object.fromEntries(vm.runInContext('driftSignaler()',d).map(([k,[l]])=>[k,l]));
 assert.deepStrictEqual(JSON.stringify(s),JSON.stringify({'Köragent':'klar','Arbete':'koad','Resultat':'okand'}));
 d.commandActiveTasks=null;d.driftStatusData={delar:[{del:'verifierad_korning',lage:'inaktuell'}]};
 s=Object.fromEntries(vm.runInContext('driftSignaler()',d).map(([k,[l]])=>[k,l]));
 assert.strictEqual(s['Arbete'],'okand');assert.strictEqual(s['Resultat'],'blockerad');
 console.log('PASS drift: online, arbete och verifierat resultat hålls isär; okänt är okänt');
}
