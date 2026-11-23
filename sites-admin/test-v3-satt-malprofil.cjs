// Formulär för zeus_malprofil_satt i 59f-baslinje.js.
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const src=fs.readFileSync(path.join(__dirname,'v3/src/js/59f-baslinje.js'),'utf8');
for(const n of ['blMalprofilFranForm','blMalprofilHtml','blMalprofilSpara','zeus_malprofil_satt','zeus_framtid_kontroll','data-bl-malprofil','Sätt målprofil']){
 if(!src.includes(n))throw new Error('59f saknar '+n);
}
const start=src.indexOf('// Ägarens målprofil');
const end=src.indexOf('function blHtml(');
assert(start>=0&&end>start,'markörer');
const ctx={esc:s=>String(s??''),blUpptagna:new Set()};
vm.createContext(ctx);
vm.runInContext('const blUpptagna=this.blUpptagna;\n'+src.slice(start,end)+';this.blMalprofilFranForm=blMalprofilFranForm;this.blMalprofilHtml=blMalprofilHtml;this.blMalprofilRad=blMalprofilRad;',ctx);

const fd=new Map([
 ['malkund','Småföretagare'],['karaktar','Enkel bokningsyta utan onödig friktion'],
 ['vem_betalar','Arrangören'],['for_vad','Licens per säsong'],['pris_ungefar','990 kr'],
 ['intakt_3m_sek','3000'],['intakt_12m_sek','20000'],
 ['aldrig','Inga externa effekter utan mandat\nIngen persondata utan avtal'],
 ['steg1','Publicera landningssida'],['utfall1','Sida live'],['flyttar1','validering'],['typ1','bygg'],['klass1','A'],
 ['steg2','Öppna väntelista'],['utfall2','E-post samlas'],['flyttar2','validering'],['typ2','bygg'],['klass2','A'],
 ['steg3','Koppla betalning'],['utfall3','Första köpet'],['flyttar3','intakt'],['typ3','agare'],['klass3','B'],
]);
const fakeFd={get:k=>fd.get(k)};
const {framtid,gap}=ctx.blMalprofilFranForm(fakeFd);
assert.equal(framtid.malkund,'Småföretagare');
assert.equal(framtid.intaktsmodell.vem_betalar,'Arrangören');
assert.equal(framtid.intakt_3m_sek,3000);
assert.equal(framtid.aldrig.length,2);
assert.equal(gap.length,3);
assert.equal(gap[2].typ,'agare');
assert.equal(gap[2].klass,'B');
assert.equal(gap[0].nr,1);
const html=ctx.blMalprofilHtml('11111111-1111-4111-8111-111111111111');
assert.match(html,/data-bl-malprofil=/);
assert.match(html,/zeus_malprofil_satt/);
assert.match(html,/zeus_framtid_kontroll/);
assert.match(html,/>Spara målprofil</);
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
assert.match(src,/const rad=blMalprofilRad\(res\.data\)/);
assert.match(src,/Målprofil version '\+rad\.version\+'/);
assert.doesNotMatch(src,/res\.data\.malprofil_id/);
console.log('PASS v3 satt-malprofil: form → framtid/gap, svar som objekt och som lista');
