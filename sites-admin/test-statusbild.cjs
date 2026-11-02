// QA 2026-10-18 (P1): översikten och Drift säger samma sak. Okänt är aldrig friskt,
// och nattens röda självtester visas som historiska, skilda från aktuella blockerare.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('function ensureBlockerCard(');
const source=html.slice(start,html.indexOf('async function loadBlockers(',start));
function setup(ctxExtra){
 const nodes=new Map();
 const node=id=>{if(!nodes.has(id))nodes.set(id,{id,textContent:'',innerHTML:'',closest:()=>null,parentElement:null});return nodes.get(id);};
 node('blockerBody');
 const ctx={$:node,esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  rowScope:(t,r)=>r.arbetsyta==='zeus',thinLoaded:true,ideaUploadCheckedAt:1,ideaUploadRows:[],document:{},...ctxExtra};
 vm.createContext(ctx);vm.runInContext(source,ctx);return {ctx,node,run:s=>vm.runInContext(s,ctx)};
}
const ok={rows:[],error:false};
const tests={rows:[{funktion:'zeus_selftest_a',ok:3,totalt:3,kord_at:'2026-10-18T02:00:00Z'},{funktion:'zeus_selftest_b',ok:1,totalt:3,kord_at:'2026-10-18T02:00:00Z'},{funktion:'zeus_selftest_b',ok:3,totalt:3,kord_at:'2026-10-17T02:00:00Z'}],error:false};
let t=setup({thinData:{zeus_felko:{rows:[{arbetsyta:'zeus'},{arbetsyta:'zeus'},{arbetsyta:'annan'}],error:false},zeus_projekt_drift:{rows:[],error:true},zeus_selftest_logg:tests},ideaUploadRows:[{lage:'misslyckad'},{lage:'analyseras',uppdrag_status:'failed'},{lage:'ide_skapad'}]});
t.node('cloudState').textContent='Inte aktiverad';
t.run('renderBlockers()');let out=t.node('blockerBody').innerHTML;
assert(out.includes('2 fastnade uppdrag väntar'),out);
assert(out.includes('Projektlistan kunde inte hämtas. Projektstatus är okänd, inte noll.'));
assert(out.includes('2 filanalyser misslyckades'));
assert(out.includes('Molnagenten är inte aktiverad'));
assert(out.indexOf('<h3>Aktuellt</h3>')<out.indexOf('<h3>Historiskt</h3>'));
assert(out.includes('1 självtester röda (zeus_selftest_b)'),'bara senaste körningen per självtest räknas');
assert(!out.includes('Inga aktuella blockerare'));
console.log('PASS overview reports the same failure queue, project error, failed uploads and cloud limit as Drift');
t=setup({PF:{loaded:true,projects:[{id:'active',status:'aktiv'},{id:'dead',status:'dödad'}]},thinData:{zeus_felko:ok,zeus_uppdrag_blockerade:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false},zeus_projekt_forlopp:{rows:[{project_id:'active',projekt:'Aktivt projekt',kraver_atgard:'behöver beslut'},{project_id:'dead',projekt:'Lokala AI-nyhetspoddar',kraver_atgard:'gammalt budgethinder'}],error:false}}});
t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('Aktivt projekt'));assert(!out.includes('Lokala AI-nyhetspoddar'),'avvecklade projekt får inte ligga kvar under Kräver åtgärd');
console.log('PASS archived projects do not appear as current blockers');
t=setup({thinLoaded:false,thinData:{},ideaUploadCheckedAt:0});t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('Inte kontrollerat ännu'));assert(out.includes('Okänt räknas inte som friskt'));assert(!out.includes('Inga aktuella blockerare'));
t=setup({thinData:{zeus_felko:{rows:[],error:true},zeus_uppdrag_blockerade:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[],error:true}}});t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('fastnade uppdrag, självtesterna'));assert(!out.includes('Inga aktuella blockerare'));
console.log('PASS unread sources are shown as unknown, never as healthy');
// 131 inte installerad: en saknad vy är ingen okänd kontroll (Tobias 2026-10-31, "fixa översikten").
t=setup({thinData:{zeus_felko:ok,zeus_uppdrag_blockerade:{rows:[],error:true,saknas:true},zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false}}});
assert(!t.run('statusBlockers()').unknown.includes('väntande uppdrag'),'saknad vy räknas inte som okänd');
t=setup({thinData:{zeus_felko:ok,zeus_uppdrag_blockerade:{rows:[],error:true},zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false}}});
assert(t.run('statusBlockers()').unknown.includes('väntande uppdrag'),'ett verkligt läsfel är fortfarande okänt');
console.log('PASS a view that is not installed is not reported as an unknown check');
t=setup({thinData:{zeus_felko:ok,zeus_uppdrag_blockerade:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false}}});t.node('cloudState').textContent='Aktiverad · senaste kontakt nu';t.run('renderBlockers()');
assert.equal(t.node('blockerBody').innerHTML,'<p>Inga aktuella blockerare bland fastnade uppdrag, kön, projekten, filanalyserna eller nattens självtester.</p>');
t=setup({thinData:{zeus_felko:{rows:[{arbetsyta:'zeus',mal:'<script>x</script>'}],error:false},zeus_uppdrag_blockerade:{rows:[{arbetsyta:'zeus',orsak:'<img src=x onerror=1>'}],error:false},zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[{funktion:'<img onerror=1>',ok:0,totalt:1,kord_at:'x'}],error:false}}});t.run('renderBlockers()');
assert(!t.node('blockerBody').innerHTML.includes('<img'));
console.log('PASS all clear only when every source was read and is clean; names are escaped');
// 131: väntande uppdrag som ingen worker kan ta visas med databasens orsak, grupperat;
// en vy som inte kunde läsas är okänd, inte frisk.
const repo='Ingen aktiv worker har zeus-produkter utcheckat (ZEUS_PRODUKTER_REPO i workerns .env, se docs/projekt/INSTALLATION.md). Uppdraget väntar i kön.';
t=setup({thinData:{zeus_felko:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false},
 zeus_uppdrag_blockerade:{rows:[{arbetsyta:'zeus',orsak:repo},{arbetsyta:'zeus',orsak:repo},{arbetsyta:'annan',orsak:repo}],error:false}}});
t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('2 uppdrag kan inte starta: Ingen aktiv worker har zeus-produkter utcheckat'),out);
assert(!out.includes('Inga aktuella blockerare'));
t=setup({thinData:{zeus_felko:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false},zeus_uppdrag_blockerade:{rows:[],error:true}}});
t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('väntande uppdrag'));assert(!out.includes('Inga aktuella blockerare'));
// Den riktiga rowScope och frågan: projektuppdrag (arbetsytan projekt, 081) räknas, andra arbetsytor inte.
const ui=fs.readFileSync(__dirname+'/src/js/02-thin-ui.js','utf8');
const rs={};vm.createContext(rs);
vm.runInContext(ui.match(/const BLOCKERADE_ARBETSYTOR=[^\n]*\n/)[0]+ui.match(/const FELKO_ARBETSYTOR=[^\n]*\n/)[0]+ui.match(/function rowScope\([^\n]*\n/)[0]+'this.rowScope=rowScope;',rs);
assert(rs.rowScope('zeus_uppdrag_blockerade',{arbetsyta:'projekt'}));
assert(rs.rowScope('zeus_uppdrag_blockerade',{arbetsyta:'zeus'}));
assert(!rs.rowScope('zeus_uppdrag_blockerade',{arbetsyta:'annan'}));
assert(rs.rowScope('zeus_felko',{arbetsyta:'projekt'}));
assert(rs.rowScope('zeus_felko',{arbetsyta:'zeus'}));
assert(!rs.rowScope('zeus_felko',{arbetsyta:'annan'}));
assert(ui.includes("if(table==='zeus_felko')q=q.in('arbetsyta',FELKO_ARBETSYTOR)"));
assert(ui.includes("if(table==='zeus_uppdrag_blockerade')q=q.in('arbetsyta',BLOCKERADE_ARBETSYTOR)"));
t=setup({rowScope:rs.rowScope,thinData:{zeus_felko:ok,zeus_projekt_drift:ok,zeus_selftest_logg:{rows:[tests.rows[0]],error:false},
 zeus_uppdrag_blockerade:{rows:[{arbetsyta:'projekt',orsak:repo},{arbetsyta:'zeus',orsak:repo},{arbetsyta:'annan',orsak:repo}],error:false}}});
t.run('renderBlockers()');out=t.node('blockerBody').innerHTML;
assert(out.includes('2 uppdrag kan inte starta: Ingen aktiv worker har zeus-produkter utcheckat'),out);
console.log('PASS queued tasks no worker can take are shown with the reason; an unread view is unknown');

require('./test-utveckling.cjs');
