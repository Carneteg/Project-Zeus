// Formulär + sparning för zeus_malprofil_satt i 59f-baslinje.js.
// Provet anropar blMalprofilSpara med stubbad sb.rpc och esc ur 00-start.js, så att
// fel parameternamn, borttagen escaping och borttagen dubbelspärr fäller.
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const src=fs.readFileSync(path.join(__dirname,'v3/src/js/59f-baslinje.js'),'utf8');
for(const n of ['blMalprofilFranForm','blMalprofilHtml','blMalprofilSpara','blMalprofilRad','zeus_malprofil_satt','zeus_framtid_kontroll','data-bl-malprofil','Sätt målprofil','BL_MALPROFIL_OBEKRAFTAT','p_projekt']){
 if(!src.includes(n))throw new Error('59f saknar '+n);
}
assert.match(src,/sb\.rpc\(\s*'zeus_malprofil_satt'\s*,\s*\{\s*p_projekt\s*:/);
assert.doesNotMatch(src,/p_project\s*:/);
assert.match(src,/BL_MALPROFIL_OBEKRAFTAT/);
assert.doesNotMatch(src,/blMalprofilSpara[\s\S]*else blSatt\(pid,BL_OBEKRAFTAT\)/);

// Produktionens esc (delad klienthjälpare i 00-start.js), inte en lokal kopia i provet.
const startJs=fs.readFileSync(path.join(__dirname,'src/js/00-start.js'),'utf8');
const escLine=startJs.split('\n').find(l=>l.startsWith('function esc(s)'));
assert(escLine,'esc saknas i sites-admin/src/js/00-start.js');
const escBag={};
vm.runInNewContext(escLine+'; this.esc=esc;',escBag);
const esc=escBag.esc;
assert.equal(typeof esc,'function');
assert.equal(esc('a<b>"c"'),'a&lt;b&gt;&quot;c&quot;');
assert.doesNotMatch(fs.readFileSync(__filename,'utf8'),/esc\s*=\s*s\s*=>/);
const rpcCalls=[];
let uhRitaCalls=0,vyCalls=0;
const pid='11111111-1111-4111-8111-111111111111';
const ctx={
 esc,
 FormData:class{constructor(form){this._form=form;}get(k){return this._form.get(k);}},
 PF_UUID:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
 confirm:()=>true,
 toast:()=>{},
 aktuellRutt:{id:'projekt/underhuven'},
 valtProjekt:pid,
 uhData:{pid},
 tid:()=>'nu',
 $:()=>null,
 uhSparr:e=>String(e?.message||e||''),
 uhRita(){uhRitaCalls++;},
 vyProjektUnderhuven:async()=>{vyCalls++;},
 sb:{rpc:async(name,args)=>{rpcCalls.push({name,args});return{data:{malprofil_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',version:2},error:null};}},
};
vm.createContext(ctx);
const start=src.indexOf('const BL_AKTIVA=');
const end=src.indexOf('document.addEventListener');
assert(start>=0&&end>start,'markörer');
// Injicera bara yttre beroenden; låt 59f deklarera blUpptagna/blMeddelanden/blSatt/blVisas.
vm.runInContext(
 'const esc=(...a)=>this.esc(...a);\n'
 +'const FormData=this.FormData;\n'
 +'const PF_UUID=this.PF_UUID;\n'
 +'const confirm=(...a)=>this.confirm(...a);\n'
 +'const toast=(...a)=>this.toast(...a);\n'
 +'const tid=(...a)=>this.tid(...a);\n'
 +'const $=(...a)=>this.$(...a);\n'
 +'const uhSparr=(...a)=>this.uhSparr(...a);\n'
 +'const uhRita=(...a)=>this.uhRita(...a);\n'
 +'const vyProjektUnderhuven=(...a)=>this.vyProjektUnderhuven(...a);\n'
 +'const sb=this.sb;\n'
 +'let aktuellRutt=this.aktuellRutt,valtProjekt=this.valtProjekt,uhData=this.uhData;\n'
 +src.slice(start,end)
 +';this.blMalprofilFranForm=blMalprofilFranForm;this.blMalprofilHtml=blMalprofilHtml;this.blMalprofilRad=blMalprofilRad;this.blMalprofilSpara=blMalprofilSpara;this.blHtml=blHtml;this.blUpptagna=blUpptagna;this.blMeddelanden=blMeddelanden;this.BL_MALPROFIL_OBEKRAFTAT=BL_MALPROFIL_OBEKRAFTAT;',
 ctx
);

const fd=new Map([
 ['malkund','Småföretagare'],['karaktar','Enkel bokningsyta utan onödig friktion'],
 ['vem_betalar','Arrangören'],['for_vad','Licens per säsong'],['pris_ungefar','990 kr'],
 ['intakt_3m_sek','3000'],['intakt_12m_sek','20000'],
 ['aldrig','Inga externa effekter utan mandat\nIngen persondata utan avtal'],
 ['steg1','Publicera landningssida'],['utfall1','Sida live'],['flyttar1','validering'],['typ1','bygg'],['klass1','A'],
 ['steg2','Öppna väntelista'],['utfall2','E-post samlas'],['flyttar2','validering'],['typ2','bygg'],['klass2','A'],
 ['steg3','Koppla betalning'],['utfall3','Första köpet'],['flyttar3','intakt'],['typ3','agare'],['klass3','B'],
]);
const form={get:k=>fd.get(k)};
const {framtid,gap}=ctx.blMalprofilFranForm(form);
assert.equal(framtid.malkund,'Småföretagare');
assert.equal(framtid.intaktsmodell.vem_betalar,'Arrangören');
assert.equal(framtid.intakt_3m_sek,3000);
assert.equal(framtid.aldrig.length,2);
assert.equal(gap.length,3);
assert.equal(gap[2].typ,'agare');
assert.equal(gap[2].klass,'B');
assert.equal(gap[0].nr,1);

const xssPid='"><img src=x onerror=alert(1)>';
const html=ctx.blMalprofilHtml(xssPid);
assert.match(html,/data-bl-malprofil=/);
assert.match(html,/zeus_malprofil_satt/);
assert.match(html,/zeus_framtid_kontroll/);
assert.match(html,/>Spara målprofil</);
assert.doesNotMatch(html,/<img /);
assert.match(html,/data-bl-malprofil="&quot;&gt;&lt;img src=x onerror=alert\(1\)&gt;"/);

const bas={ko:{fel:false,data:{project_id:pid,behovs:false,pagaende_omgang:null,omgang:0,djup:'standard',hinder:null}},
 analys:{fel:false,data:null},uppdrag:{fel:false,data:false},
 infra:{fel:false,data:{project_id:pid,repo:'Carneteg/zeus-produkter',slug:'x',status:'klar',importerad:false,sjalv:false}},
 fil:{fel:false,data:false}};
ctx.blMeddelanden.set(pid,'status <b>ok</b> & farligt');
const statusHtml=ctx.blHtml({baslinje:bas,pid});
assert.match(statusHtml,/status &lt;b&gt;ok&lt;\/b&gt; &amp; farligt/);
assert.doesNotMatch(statusHtml,/status <b>ok<\/b>/);

const sparad={malprofil_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',version:2};
assert.deepStrictEqual(ctx.blMalprofilRad(sparad),sparad);
assert.deepStrictEqual(ctx.blMalprofilRad([sparad]),sparad);
assert.equal(ctx.blMalprofilRad({malprofil_id:'x',version:0}).version,0);
assert.equal(ctx.blMalprofilRad([{malprofil_id:'x',version:0}]).version,0);
assert.equal(ctx.blMalprofilRad(null),null);
assert.equal(ctx.blMalprofilRad([]),null);
assert.equal(ctx.blMalprofilRad({version:1}),null);
assert.equal(ctx.blMalprofilRad([{malprofil_id:'x'}]),null);
assert.equal(ctx.blMalprofilRad([{version:1},sparad]),null);

(async()=>{
 const ok=await ctx.blMalprofilSpara(pid,form);
 assert.equal(ok,true);
 assert.equal(rpcCalls.length,1);
 assert.equal(rpcCalls[0].name,'zeus_malprofil_satt');
 assert.deepStrictEqual(Object.keys(rpcCalls[0].args).sort(),['p_framtid','p_gap','p_projekt']);
 assert.equal(rpcCalls[0].args.p_projekt,pid);
 assert.equal(rpcCalls[0].args.p_framtid.malkund,'Småföretagare');
 assert.equal(rpcCalls[0].args.p_gap.length,3);
 assert.equal(ctx.blMeddelanden.get(pid),'Målprofil version 2 är sparad.');
 assert.equal(uhRitaCalls,0,'lyckad sparning ritar om via vyProjektUnderhuven, inte uhRita');
 assert.equal(vyCalls,1);

 // Dubbelklick medan upptagen: inget andra anrop.
 ctx.blUpptagna.add(pid);
 const blocked=await ctx.blMalprofilSpara(pid,form);
 assert.equal(blocked,false);
 assert.equal(rpcCalls.length,1,'dubbelspärr: bara ett rpc-anrop');
 ctx.blUpptagna.delete(pid);

 // Okänt serverfel: målprofil-text, ingen omritning (formuläret behålls).
 ctx.sb.rpc=async(name,args)=>{rpcCalls.push({name,args});return{data:null,error:{message:'timeout',code:'57014'}};};
 uhRitaCalls=0;vyCalls=0;
 const fail=await ctx.blMalprofilSpara(pid,form);
 assert.equal(fail,false);
 assert.equal(rpcCalls.length,2);
 assert.equal(ctx.blMeddelanden.get(pid),ctx.BL_MALPROFIL_OBEKRAFTAT);
 assert.match(ctx.blMeddelanden.get(pid),/Målprofilen kan ha sparats/);
 assert.doesNotMatch(ctx.blMeddelanden.get(pid),/ny baslinje/i);
 assert.equal(uhRitaCalls,0,'fel får inte nollställa formuläret via uhRita');
 assert.equal(vyCalls,0);

 console.log('PASS v3 satt-malprofil: form → framtid/gap, spara med p_projekt, esc, dubbelspärr');
})().catch(e=>{console.error(e);process.exit(1);});
