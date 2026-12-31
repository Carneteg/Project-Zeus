const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const source=fs.readFileSync(path.join(__dirname,'v3/src/js/60b-cockpit-atgarder.js'),'utf8');
const NOW=Date.parse('2026-11-08T18:00:00Z'),HEAD='a'.repeat(40),UUID='00000000-0000-4000-8000-000000000001';
const esc=s=>String(s??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]));
const lageKalla=fs.readFileSync(path.join(__dirname,'v3/src/js/59g-projekt-lage.js'),'utf8').replace(/@contract\([^)]*\)/g,'null');
function env(sb={}){
 const c=vm.createContext({Date,Map,Set,Number,String,Array,Object,RegExp,setTimeout,clearTimeout,sb,esc,tid:x=>x,ckLive:{sig:''},vyCockpit:async()=>{},ckHuvud:()=>'',ckOverview:()=>'',ckBeslutStack:()=>''});
 vm.runInContext(lageKalla,c);vm.runInContext(source+';this.project=ckAtgardsbild;this.read=ckLasAtgardUnderlag;this.card=ckAtgardKort;this.html=d=>ckAtgardHtml(d);this.set=s=>ckAtgardData=s;',c);return c;
}
function base(){
 const m={version:1,pr:666,head_sha:HEAD,rubrik:'Baslinjefråga',byggare:'Codex',kontrollerad_at:new Date(NOW).toISOString(),
  ci:'gron',granskning:'saknas',granskning_url:null,agare_kravs:true,kallor_ok:true,pr_lage:'oppen',merge_sha:null,merge_ci:'okand',redo:false,
  lank:'https://github.com/Carneteg/Project-Zeus/pull/666',ci_url:'https://github.com/Carneteg/Project-Zeus/commit/'+HEAD+'/checks',
  grupp:'vantar',ansvarig:'Gemini',blockerare:'Blockerad av granskning',nasta:'Gemini granskar exakt head',konsekvens:'Baslinjefrågan och projektet väntar',
  beslut_id:null,giltigt_ja:false,resultat_verifierat:false};
 return {arbete:{data:[{nyckel:'pr-666',typ:'pr',pr:666,sak:'Baslinjehinder',head_sha:HEAD,pr_lage:'oppen',synkad_at:m.kontrollerad_at,lank:m.lank}],fel:null},
  arenden:{data:[{id:UUID,underlag:m}],fel:null},svar:{data:[],fel:null},ko:{data:[],fel:null},larm:{data:[],fel:null},agar:{data:[],fel:null},lastAt:NOW};
}
const d={beslut:[]},c=env();let tests=0;
function test(name,fn){fn();tests++;console.log('ok '+name);}
// Tobias skärmbild 2026-12-07: tre kort i beslutskön sa "Zeus · Underlaget kunde inte läsas" och "Kommande beslut ·
// underlag saknas · okänt" fast underlaget fanns. Texten får bara stå när en källa som kortet beror på inte kunde läsas.
test('ett beslut i kön med läst underlag säger aldrig att underlaget inte kunde läsas',()=>{
 const s=base();s.ko.data=[{id:UUID,kalla:'styrelse',rubrik:'Beslut med motivering',beskrivning:'Motivering'}];
 for(const [namn,snapshot,nu] of [['aktuellt',s,NOW],['inaktuellt (äldre än 60 s)',s,NOW+120000],
   ['driftlarmen kunde inte läsas',{...s,larm:{data:null,fel:'Driftlarmen kunde inte läsas fullständigt'}},NOW],
   ['ägarens ärenden kunde inte läsas',{...s,agar:{data:null,fel:'Ägarens ärenden kunde inte läsas fullständigt'}},NOW]]){
  const b=c.project(d,snapshot,nu),kort=Object.values(b.grupper).flat().find(r=>r.id==='beslut-'+UUID);
  assert(kort,namn+': kortet finns');
  assert.equal(kort.ansvarig,'Du',namn);assert.equal(kort.blockerare,'',namn+': '+kort.blockerare);
  assert(b.grupper.nu.includes(kort),namn+': kortet står under Behöver min åtgärd nu');
 }
 const stale=c.project(d,s,NOW+120000);assert.equal(stale.inaktuell,true);assert.notEqual(stale.antal.nu,null,'inaktuellt ger inget okänt antal');
 c.set({...s,lastAt:NOW-120000});const h=c.html(d);
 assert(!h.includes('Underlaget kunde inte läsas')&&h.includes('Inaktuellt · underlaget lästes'),'vyn säger "Inaktuellt · ", som färskheten i 36-sanning.js, inte läsfel');
 // Härdning: en läsning utan giltig tid räknas som inaktuell, och vyn skriver ingen påhittad tid.
 const utanTid=c.project(d,{...s,lastAt:NaN},NOW);assert.equal(utanTid.inaktuell,true,'en läsning utan giltig tid är inaktuell');
 c.set({...s,lastAt:NaN});assert(c.html(d).includes('Inaktuellt · underlaget lästes vid okänd tid'),'okänd lästid står som okänd');
 const fel=c.project(d,{...s,svar:{data:null,fel:'Tidigare godkännanden kunde inte läsas fullständigt'}},NOW),k2=fel.grupper.kommande.find(r=>r.id==='beslut-'+UUID);
 assert(k2&&k2.blockerare==='Underlaget kunde inte läsas (ägarsvaren)','ett verkligt läsfel i ägarsvaren sägs, med källan');
});
test('666: green CI without review is external waiting, no owner button',()=>{
 const b=c.project(d,base(),NOW);assert.equal(b.antal.nu,0);assert.equal(b.grupper.vantar[0].ansvarig,'Gemini');
 assert.match(b.grupper.vantar[0].blockerare,/granskning/);assert.equal(b.grupper.vantar[0].knapp,null);
});
test('staged rollout preserves recorded review waiting without granting owner action',()=>{
 const s=base();s.arenden.data=[];Object.assign(s.arbete.data[0],{lage:'vantar',vantar_pa:'Blockerad av granskning (Gemini)'});
 const b=c.project(d,s,NOW);assert.equal(b.antal.vantar,1);assert.equal(b.antal.nu,0);
 assert.match(b.grupper.vantar[0].blockerare,/Blockerad av granskning/);assert.equal(b.grupper.vantar[0].knapp,null);
 s.arbete.data[0].vantar_pa='Godkänd av text';
 const b2=c.project(d,s,NOW);assert.equal(b2.antal.kommande,0,'PR-text kan aldrig skapa redo');
 // Enbart generiskt underlagsbrus döljs (Tobias 2026-11-24); ingen ägarknapp.
 assert.equal(b2.antal.vantar,0);assert.equal(Object.values(b2.grupper).flat().some(r=>r.knapp),false);
});
function ready(){const s=base(),m=s.arenden.data[0].underlag;Object.assign(m,{grupp:'nu',ansvarig:'Du',blockerare:'',granskning:'klar',granskning_url:m.lank+'#pullrequestreview-1',redo:true,beslut_id:UUID});return s;}
function question(s,status='vantar'){s.svar.data=[{id:UUID,typ:'ovrigt',status,pr_nummer:666,bunt:'cockpit272:666:'+HEAD,fragat_av:'cockpit_atgard'}];s.ko.data=status==='vantar'?[{id:UUID,kalla:'agarbeslut',rubrik:'Skyddad merge'}]:[];return s;}
test('ready controls plus concrete queue card yields owner action',()=>{
 const b=c.project(d,question(ready()),NOW);assert.equal(b.antal.nu,1);
 // Tobias 2026-12-29 (ärende 1720): knappen leder till GitHub, där ändringen läggs in. Inget Ja eller Nej.
 assert.equal(b.grupper.nu[0].knapp.url,'https://github.com/Carneteg/Project-Zeus/pull/666');assert.match(b.grupper.nu[0].nasta,/Inget svar behövs/);
});
test('316: the producer output without any AI review (granskning saknas) is an owner question; a finding or unknown waits',()=>{
 // Exakt vad scripts/cockpit_atgarder.py::review() ger utan Gemini-granskning: granskning 'saknas', ingen länk.
 const utan=()=>{const s=question(ready()),m=s.arenden.data[0].underlag;Object.assign(m,{granskning:'saknas',granskning_url:null});return s;};
 let b=c.project(d,utan(),NOW);assert.equal(b.antal.nu,1);assert.equal(b.grupper.nu[0].knapp.url,'https://github.com/Carneteg/Project-Zeus/pull/666');
 const ja=question(ready(),'ja');Object.assign(ja.arenden.data[0].underlag,{granskning:'saknas',granskning_url:null,giltigt_ja:true});
 b=c.project(d,ja,NOW);assert.equal(b.antal.nu,1);assert.match(b.grupper.nu[0].knapp.text,/giltigt ja/);
 for(const g of ['fynd','okand']){
  const s=utan();s.arenden.data[0].underlag.granskning=g;
  b=c.project(d,s,NOW);assert.equal(b.antal.nu,0,g);assert.equal(Object.values(b.grupper).flat().some(r=>r.knapp),false,g);
 }
});
test('ready but missing queue card is detected, never an invented button',()=>{
 const b=c.project(d,ready(),NOW);assert.equal(b.antal.nu,0);assert.equal(b.saknade,1);assert.equal(b.grupper.vantar[0].knapp,null);
});
test('valid yes is reused without asking again',()=>{
 const s=question(ready(),'ja');s.arenden.data[0].underlag.giltigt_ja=true;
 const b=c.project(d,s,NOW);assert.match(b.grupper.nu[0].knapp.text,/giltigt ja/);assert.match(b.grupper.nu[0].knapp.url,/pull\/666$/);
});
test('316: a yes waiting for valid quality evidence shows no merge button; valid evidence on the same head does',()=>{
 const s=question(ready(),'ja'),m=s.arenden.data[0].underlag;
 Object.assign(m,{giltigt_ja:true,grupp:'vantar',ansvarig:'Zeus',
  blockerare:'Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head',
  nasta:'Ditt ja är sparat för denna head. Zeus tar fram kvalitetsbeviset; merga inte förrän Cockpit visar att det är giltigt.'});
 let b=c.project(d,s,NOW);assert.equal(b.antal.nu,0);
 assert.equal(Object.values(b.grupper).flat().some(r=>r.knapp),false);
 assert.match(b.grupper.vantar[0].blockerare,/väntar på giltigt kvalitetsbevis/);assert.equal(b.grupper.vantar[0].ansvarig,'Zeus');
 Object.assign(m,{grupp:'nu',ansvarig:'Du',blockerare:'',nasta:'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'});
 b=c.project(d,s,NOW);assert.equal(b.antal.nu,1);assert.match(b.grupper.nu[0].knapp.text,/giltigt ja/);
});
test('new head cannot inherit old approval',()=>{
 const s=question(ready(),'ja');s.arenden.data[0].underlag.giltigt_ja=true;s.arbete.data[0].head_sha='b'.repeat(40);
 const b=c.project(d,s,NOW);assert.equal(b.antal.nu,0);
 // Annan head → generiskt underlagsbrus döljs; ingen ägarknapp någonstans.
 assert.equal(Object.values(b.grupper).flat().some(r=>r.knapp),false);
});
test('stale merged PR is noise and not triage',()=>{
 const s=base();
 Object.assign(s.arbete.data[0],{pr:898,nyckel:'pr-898',sak:'Kvitto 332',pr_lage:'mergad',head_sha:HEAD});
 s.arenden.data=[{id:UUID,underlag:Object.assign({},s.arenden.data[0]?.underlag||{},{
  pr:898,head_sha:HEAD,pr_lage:'mergad',kontrollerad_at:new Date(NOW-76*60000).toISOString(),
  grupp:'vantar',ansvarig:'Zeus',ci:'gron',granskning:'saknas',kallor_ok:true,redo:false,
  lank:'https://github.com/Carneteg/Project-Zeus/pull/898'})}];
 const b=c.project(d,s,NOW);
 assert.equal(b.antal.vantar,0);assert.equal(b.antal.kommande,0);assert.equal(b.antal.nu,0);
 assert.equal(Object.values(b.grupper).flat().some(r=>String(r.id).includes('898')),false);
});
test('open PR with only stale-underlag text is hidden noise (Tobias 2026-11-24)',()=>{
 const s=base();
 s.arenden.data[0].underlag.kontrollerad_at=new Date(NOW-76*60000).toISOString();
 const b=c.project(d,s,NOW);
 assert.equal(b.antal.nu,0);assert.equal(b.antal.kommande,0);assert.equal(b.antal.vantar,0);
 assert.equal(Object.values(b.grupper).flat().length,0);
});
test('closed PR is not triage',()=>{
 const s=base();
 Object.assign(s.arbete.data[0],{pr_lage:'stangd'});
 const b=c.project(d,s,NOW);
 assert.equal(Object.values(b.grupper).flat().some(r=>String(r.id).includes('666')),false);
});
test('every read error yields unknown counts, never zero',()=>{
 for(const key of ['arbete','arenden','svar','ko','larm','agar']){
  const s=question(ready());s[key]={data:null,fel:key+' läsfel'};
  const b=c.project(d,s,NOW);assert.equal(b.antal.nu,null);assert.equal(b.antal.vantar,null);assert.equal(b.antal.kommande,null);
  assert.equal(Object.values(b.grupper).flat().some(r=>r.knapp),false);
 }
});
test('306: an open read-failure alarm needs the owner now, with hinder and attempts',()=>{
 const s=base();s.larm.data=[{id:UUID,rubrik:'Repot kan inte läsas: Mingle',status:'oppen',senast_sedd_at:new Date(NOW).toISOString(),hinder:'nätverket svarade inte',forsok:'294'}];
 const b=c.project(d,s,NOW),r=b.grupper.nu[0];assert.equal(b.antal.nu,1);assert.equal(r.rubrik,'Repot kan inte läsas: Mingle');
 assert.match(r.blockerare,/nätverket svarade inte/);assert.match(r.konsekvens,/294/);assert.match(r.nasta,/workern/);assert.equal(r.knapp,null);
});
// Codex på #815: ägarens öppna ärenden med 308:s urval (ansvarig agaren, öppen eller pågår, knutet till ett projekt,
// inte speglat som 269-fråga) står under "Behöver min åtgärd nu", så länken #cockpit från läget leder till ärendet.
const PID='00000000-0000-4000-8000-000000000050',A=n=>'00000000-0000-4000-8000-0000000009'+String(n).padStart(2,'0');
const agarRad=(n,extra={})=>({id:A(n),kalla:'agarfraga',ansvarig:'agaren',status:'oppen',rubrik:'Ärende '+n,nasta_atgard:'Bestäm om repot ska flyttas',project_id:PID,skapad_at:new Date(NOW).toISOString(),senast_sedd_at:new Date(NOW).toISOString(),...extra});
test('owner issues with 308 selection need the owner now, linked to the project',()=>{
 const s=base();s.agar.data=[agarRad(1),agarRad(2,{status:'pagar'})];
 const b=c.project(d,s,NOW),ids=b.grupper.nu.map(r=>r.id);
 assert.equal(ids.join(),['arende-'+A(1),'arende-'+A(2)].join());assert.equal(b.antal.nu,2);
 const r=b.grupper.nu[0];assert.equal(r.ansvarig,'Du');assert.equal(r.nasta,'Bestäm om repot ska flyttas');assert.equal(r.knapp,null);
 assert.equal(r.bevis[0].url,'#projekt/'+PID+'/arbetsrum');
});
test('owner issues outside the 308 selection are not shown, and nothing is shown twice',()=>{
 const s=base();
 s.larm.data=[{id:A(10),rubrik:'Repot kan inte läsas: Mingle',status:'oppen',senast_sedd_at:new Date(NOW).toISOString(),hinder:'nätverket',forsok:'3'}];
 s.agar.data=[agarRad(10,{kalla:'underlag_vakt'}),agarRad(11,{status:'lost'}),agarRad(12,{project_id:null}),agarRad(13,{ansvarig:'zeus'}),agarRad(14),agarRad(15),agarRad(16)];
 s.svar.data=[{id:A(90),typ:'ovrigt',status:'vantar',bunt:'utredning269:'+A(14)},{id:A(91),typ:'ovrigt',status:'ja',bunt:'utredning269:'+A(15)}];
 const dd={beslut:[],projekt:[{project_id:'00000000-0000-4000-8000-000000000051',status:'dödad'}]};
 s.agar.data[6].project_id='00000000-0000-4000-8000-000000000051';
 const ids=c.project(dd,s,NOW).grupper.nu.map(r=>r.id);
 assert.equal(ids.join(),['larm-'+A(10),'arende-'+A(15)].join(),'underlagsvakten en gång (som förut), 269-speglad, stängd, utan projekt, Zeus och dödat bort: '+ids);
});
// Codex på #815: läget går före ärendena. Ett pausat projekt visas inte som "väntar på dig" (läget ger 0).
const lageRadFor=(lage,vem,extra={})=>({project_id:PID,projekt:'Alfa',station:'bygg',lage,vem,nasta_steg:'x',varfor:null,sedan:null,vantar_pa_dig:[],antal_vantar:0,motsagelser:[],...extra});
const medLage=(rad)=>({beslut:[],lage:rad===undefined?undefined:new Map(rad?[[PID,rad]]:[])});
test('owner issues follow 308: paused project shows none, waiting or blocked-by-owner shows them, unknown or missing row is not gated',()=>{
 const s=()=>{const x=base();x.agar.data=[agarRad(1)];return x;};
 assert.equal(c.project(medLage(lageRadFor('pausad','ingen')),s(),NOW).antal.nu,0,'pausat: inget väntar på dig');
 assert.equal(c.project(medLage(lageRadFor('zeus_arbetar','zeus')),s(),NOW).antal.nu,0,'läget säger att du inte behövs');
 assert.equal(c.project(medLage(lageRadFor('vantar_dig','tobias')),s(),NOW).antal.nu,1,'väntar på dig: ärendet visas');
 assert.equal(c.project(medLage(lageRadFor('blockerad','tobias')),s(),NOW).antal.nu,1,'blockerad hos dig: ärendet visas');
 assert.equal(c.project(medLage(undefined),s(),NOW).antal.nu,1,'okänt läge gates inte, aldrig noll');
 assert.equal(c.project(medLage(null),s(),NOW).antal.nu,1,'projektet saknas i läget: gates inte');
});
test('no snapshot is unknown, not an empty queue',()=>{assert.equal(c.project(d,null,NOW).antal.nu,null);});
test('merged PR never appears in Åtgärder even with verified merge (Tobias 2026-11-24)',()=>{
 const s=base(),m=s.arenden.data[0].underlag;
 Object.assign(s.arbete.data[0],{pr_lage:'mergad'});
 Object.assign(m,{grupp:'lost',pr_lage:'mergad',resultat_verifierat:true,merge_sha:'c'.repeat(40),merge_ci:'gron'});
 const b=c.project(d,s,NOW);
 assert.equal(b.grupper.lost.length,0);
 assert.equal(Object.values(b.grupper).flat().some(r=>String(r.id).includes('666')),false);
});
test('lost/mergad still marks beslut_id so queue cards do not reappear (Gemini #1046)',()=>{
 // lost continue måste fylla brukade innan continue.
 const lost=question(ready(),'vantar');
 Object.assign(lost.arenden.data[0].underlag,{grupp:'lost',beslut_id:UUID,resultat_verifierat:true});
 let b=c.project(d,lost,NOW);
 assert.equal(Object.values(b.grupper).flat().some(r=>String(r.id).includes('beslut-')||String(r.id).includes('666')),false);
 // mergad/stängd early-continue måste också fylla brukade.
 const mergad=question(ready(),'vantar');
 Object.assign(mergad.arbete.data[0],{pr_lage:'mergad'});
 Object.assign(mergad.arenden.data[0].underlag,{grupp:'lost',beslut_id:UUID,pr_lage:'mergad'});
 b=c.project(d,mergad,NOW);
 assert.equal(Object.values(b.grupper).flat().some(r=>String(r.id).startsWith('beslut-')),false);
});
test('future or stale evidence cannot enable action',()=>{
 const s=question(ready());s.arenden.data[0].underlag.kontrollerad_at=new Date(NOW+1000).toISOString();
 assert.equal(c.project(d,s,NOW).antal.nu,0);
 s.arenden.data[0].underlag.kontrollerad_at=new Date(NOW-76*60000).toISOString();assert.equal(c.project(d,s,NOW).antal.nu,0);
});
test('a queue PR without work record is visible as missing',()=>{
 const s=question(ready());s.arbete.data=[];const b=c.project(d,s,NOW);assert.equal(b.saknade,1);assert.equal(b.antal.nu,0);
});
test('proof URLs and text cannot inject HTML or scripts',()=>{
 const s=base();s.arbete.data[0].sak='<img src=x onerror=evil()>';s.arbete.data[0].lank='javascript:evil()';
 const r=c.project(d,s,NOW).grupper.vantar[0],html=c.card(r);
 assert.ok(!html.includes('<img'));assert.ok(!html.includes('href="javascript:'));assert.ok(html.includes('&lt;img'));
});
test('fresh empty reads really are zero',()=>{
 const s=base();s.arbete.data=[];s.arenden.data=[];assert.equal(c.project(d,s,NOW).antal.nu,0);
});
test('owner-dependent backlog step without linked question is hidden noise',()=>{
 const s=base();s.arbete.data.push({typ:'steg',nyckel:'baseline',sak:'Läs baslinjen',ansvarig:'tobias',lage:'stoppad',synkad_at:new Date(NOW).toISOString()});
 const b=c.project(d,s,NOW);assert.equal(b.antal.kommande,0);assert.equal(b.saknade,0);
 assert.equal(Object.values(b.grupper).flat().some(r=>r.id==='steg-baseline'),false);
});
test('all required labels appear in the existing decision surface',()=>{
 // html() använder Date.now(); snapshot måste vara färsk så korten inte filtreras som underlagsbrus.
 const nowIso=new Date().toISOString();
 const s=question(ready());
 s.lastAt=Date.now();
 Object.assign(s.arenden.data[0].underlag,{kontrollerad_at:nowIso});
 s.arbete.data[0].synkad_at=nowIso;
 s.arbete.data.push({typ:'pr',nyckel:'pr-777',pr:777,sak:'Väntar granskning',pr_lage:'oppen',
  head_sha:HEAD,synkad_at:nowIso,kontroller:[{status:'success'}]});
 s.arenden.data.push({id:'00000000-0000-4000-8000-000000000077',underlag:{
  pr:777,head_sha:HEAD,pr_lage:'oppen',kontrollerad_at:nowIso,
  grupp:'vantar',ansvarig:'Zeus',ci:'gron',granskning:'saknas',kallor_ok:true,redo:false,agare_kravs:true,
  blockerare:'Granskning saknas',nasta:'Väntar på granskare',konsekvens:'',bevis:[],
  lank:'https://github.com/Carneteg/Project-Zeus/pull/777',
  ci_url:'https://github.com/Carneteg/Project-Zeus/commit/'+HEAD+'/checks'}});
 c.set(s);const h=c.html(d);for(const x of ['Behöver min åtgärd nu','Väntar på Zeus eller extern part','Kommande beslut','Ansvarig','Blockerare','Konsekvens','Nästa steg','Bevis'])assert.ok(h.includes(x),x);
 assert.ok(h.includes('<details class="ck-atgard-grupp ck-atgard-vantar"'),'Zeus-väntan är hopfälld');
});

function pagedReviewSource({laterPage='ok',equalReviewTimes=null,newestEligible=true}={}){
 const snapshot=question(ready());
 const closedId='00000000-0000-4000-8000-000000009898';
 const current=snapshot.arenden.data[0].underlag;
 const closed={...current,pr:898,pr_lage:'mergad',grupp:'lost',beslut_id:closedId,
  lank:'https://github.com/Carneteg/Project-Zeus/pull/898',
  granskning_url:'https://github.com/Carneteg/Project-Zeus/pull/898#pullrequestreview-1'};
 snapshot.arbete.data.push({...snapshot.arbete.data[0],nyckel:'pr-898',pr:898,
  pr_lage:'mergad',lank:closed.lank});
 snapshot.svar.data.push({...snapshot.svar.data[0],id:closedId,pr_nummer:898,bunt:'cockpit272:898:'+HEAD});
 snapshot.ko.data.push({...snapshot.ko.data[0],id:closedId,rubrik:'Tidigare hanterad #898'});
 const driftId='00000000-0000-4000-8000-000000009899';
 snapshot.svar.data.push({id:driftId,pr_nummer:898,typ:'drift_migration',status:'vantar',fragat_av:'claude',bunt:'drift:349'});
 snapshot.ko.data.push({...snapshot.ko.data[0],id:driftId,rubrik:'Separat driftfråga om den mergade PR:n'});
 const waiting={...current,grupp:'vantar',redo:false};
 const old={...(newestEligible?waiting:current)};
 if(!equalReviewTimes)old.kontrollerad_at=new Date(NOW-1000).toISOString();
 const rows=Array.from({length:500},(_,i)=>({...old,pr:2000+i,
  lank:'https://github.com/Carneteg/Project-Zeus/pull/'+(2000+i),
  granskning_url:'https://github.com/Carneteg/Project-Zeus/pull/'+(2000+i)+'#pullrequestreview-1'}));
 rows[0]=old;
 rows.push(closed,newestEligible?current:waiting);
 const records=rows.map((m,i)=>({id:'00000000-0000-4000-8001-'+String(i+1).padStart(12,'0'),
  pr_nummer:m.pr,status:m.pr_lage==='mergad'?'lost':'oppen',uppdaterad_at:m.kontrollerad_at,underlag:m}));
 if(equalReviewTimes){
  records[0].uppdaterad_at=equalReviewTimes[0];
  records.at(-1).uppdaterad_at=equalReviewTimes[1];
 }
 const calls=[];
 const tables={zeus_arbetslage:snapshot.arbete.data,zeus_agarbeslut:snapshot.svar.data,zeus_beslutsko:snapshot.ko.data};
 const sb={from(table){
  let source='',after='',limit,order;
  return {
   select(){return this;},
   eq(column,value){if(column==='kalla')source=value;return this;},
   in(){return this;},
   order(column,options={}){order={column,ascending:options.ascending};return this;},
   limit(value){limit=value;return this;},
   gt(column,value){assert.equal(column,'id');after=value;return this;},
   then(resolve,reject){
    let result={data:tables[table]||[],error:null};
    if(source==='cockpit_arbetslage'){
     calls.push({after,limit,order});
     result.data=records.filter(r=>r.id>after).slice(0,limit);
     if(after&&laterPage==='timeout')return new Promise(()=>{});
     if(after&&laterPage==='error')result={data:null,error:{message:'Syntetiskt läsfel efter första sidan'}};
     if(after&&laterPage==='repeat')result.data.unshift(records[499]);
    }
    return Promise.resolve(result).then(resolve,reject);
   }
  };
 }};
 return {client:env(sb),calls,closedId,driftId};
}

async function asyncTests(){
 const make=(table,result)=>{const q={};for(const k of ['select','eq','in','order','limit'])q[k]=()=>q;q.then=(a,b)=>Promise.resolve(result).then(a,b);return q;};
 const sb={from:t=>make(t,{data:null,error:{message:'denied'}})};
 const e=env(sb),s=await e.read();assert.equal(s.arbete.data,null);assert.equal(e.project(d,s,NOW).antal.nu,null);tests++;
 const mixed=env({from:t=>make(t,{data:t==='zeus_arbetslage'?[{nyckel:'pr-1',typ:'pr',pr:1,sak:'Historisk merge',pr_lage:'mergad',head_sha:null,synkad_at:new Date().toISOString()}]:[],error:null})});
 const mixedRead=await mixed.read();assert.equal(mixedRead.arbete.fel,null,'normal äldre mergerad får inte blockera hela arbetskällan');tests++;
 const boundary=n=>env({from:t=>make(t,{data:t==='zeus_arbetslage'?Array.from({length:n},(_,i)=>({nyckel:'steg-'+i,typ:'steg',sak:'Steg',synkad_at:new Date().toISOString()})):[],error:null})});
 assert.equal((await boundary(500).read()).arbete.fel,null,'500 är ett komplett accepterat urval');
 assert.notEqual((await boundary(501).read()).arbete.fel,null,'sentinelraden bevisar överstort urval');tests++;
 const stable=env({from:t=>make(t,{data:[],error:null})});await stable.vyCockpit();stable.ckLive.sig='existing-map';
 await stable.vyCockpit();assert.equal(stable.ckLive.sig,'existing-map','oförändrat beslutsunderlag får inte tvinga om kartan eller ta bort arbetssignalen');tests++;
 const hang=env({from:()=>({select(){return this},order(){return this},eq(){return this},in(){return this},limit(){return this},then(){}})});
 const timeout=await hang.read(5);assert.equal(timeout.ko.data,null);assert.match(timeout.ko.fel,/kunde inte läsas/);tests++;

 const {client,calls,closedId}=pagedReviewSource();
 const pages=await client.read();
 assert.equal(pages.arenden.fel,null,'mer än en sida är en komplett granskningskälla');
 assert.equal(pages.arenden.data.length,502);
 assert.deepEqual(calls.map(x=>x.after),['','00000000-0000-4000-8001-000000000500']);
 assert.ok(calls.every(x=>x.order.column==='id'&&x.order.ascending&&x.limit===500),'oföränderligt ID styr båda sidorna');
 pages.lastAt=NOW;
 const complete=client.project(d,pages,NOW);
 assert.equal(complete.antal.nu,1,'aktuellt underlag läses på andra sidan');
 assert.equal(complete.grupper.nu[0].knapp.url,'https://github.com/Carneteg/Project-Zeus/pull/666');
 assert.equal(Object.values(complete.grupper).flat().some(r=>r.id==='pr-898'||r.id==='beslut-'+closedId),false,
  'mergad PR med äldre kökort återkommer inte');
 // Tobias skärmbild 2026-12-07: en läst men äldre avstämning är inaktuell, inte ett läsfel. Den ändrar varken korten
 // eller antalen (förut blev den okänd och varje kort sa "Underlaget kunde inte läsas"); den sägs för sig.
 const gammal=client.project(d,pages,NOW+60001);
 assert.equal(gammal.antal.nu,1,'gammal komplett läsning behåller sitt antal');
 assert.equal(gammal.inaktuell,true,'gammal komplett läsning märks inaktuell');
 assert.equal(gammal.fel.length,0,'inaktuellt är inget läsfel');
 tests++;

 const updateTimes=[
  ['2026-11-08T18:00:00+00:00','2026-11-08T18:00:00.1+00:00'],
  ['2026-11-08T18:00:00.000001+00:00','2026-11-08T18:00:00.000002+00:00'],
  ['2026-11-08T19:00:00+01:00','2026-11-08T18:00:00.1+00:00']
 ];
 for(const times of updateTimes){
  const {client}=pagedReviewSource({equalReviewTimes:times});
  const result=await client.read();
  result.lastAt=NOW;
  assert.equal(client.project(d,result,NOW).antal.nu,1,'senaste uppdatering vinner vid samma kontrolltid: '+times.join(' / '));
  tests++;
 }
 const {client:blockedClient}=pagedReviewSource({equalReviewTimes:updateTimes[0],newestEligible:false});
 const blocked=await blockedClient.read();
 blocked.lastAt=NOW;
 const blockedPicture=blockedClient.project(d,blocked,NOW);
 assert.equal(blockedPicture.antal.nu,0,'det äldre redo-kortet får inte dölja att PR:n väntar nu');
 assert.equal(Object.values(blockedPicture.grupper).flat().some(r=>r.knapp),false);
 tests++;

 for(const laterPage of ['error','repeat','timeout']){
  const {client,calls,closedId,driftId}=pagedReviewSource({laterPage});
  const partial=await client.read(laterPage==='timeout'?60:20000);
  assert.equal(calls.length,2);
  assert.equal(partial.arenden.data,null,'en ofullständig serie lämnar inga delresultat');
  assert.match(partial.arenden.fel,/Granskningsunderlaget kunde inte läsas/);
  partial.lastAt=NOW;
  const picture=client.project(d,partial,NOW);
  assert.equal(picture.antal.nu,null);
  assert.equal(Object.values(picture.grupper).flat().some(r=>r.knapp),false);
  assert.equal(picture.grupper.kommande.some(r=>r.id==='beslut-'+closedId),false,
   'en stängd mergefråga återkommer inte när granskningskällan är ofullständig: '+laterPage);
  assert.equal(picture.grupper.kommande.some(r=>r.id==='beslut-'+driftId),true,
   'en separat driftfråga om samma PR ligger kvar');
  tests++;
 }
 console.log(tests+' Cockpit action cases passed');
}
asyncTests().catch(e=>{console.error(e);process.exitCode=1;});
