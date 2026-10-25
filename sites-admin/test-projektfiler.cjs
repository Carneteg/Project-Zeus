// Körs från repo-roten (CI) eller från sites-admin/: sökvägen utgår från testfilen.
const fs=require('fs');
const path=require('path');
const vm=require('vm');
const src=fs.readFileSync(path.join(__dirname,'src','js','24b-projektfiler.js'),'utf8');
for(const required of ['multiple','zeus-projektfiler','zeus_projektfil_registrera','p_sha256','crypto.subtle.digest','zeus_projektfil_anvand','zeus_projektfil_borttagning_borja','zeus_projektfil_borttagning_slutfor','zeus_projektfil_status','zeus_projektbygge_referens','upsert:false','Samma underlag till alla AI-modeller','Registreringens svar tappades']){
  if(!src.includes(required))throw new Error('saknar '+required);
}
if(src.includes('getPublicUrl'))throw new Error('privata projektfiler får inte offentlig URL');
const built=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
if(!built.includes('function projektfilNamn('))throw new Error('index.html är inte byggd med projektfilNamn');

// Filnamnen prövas på riktigt: samma kod som sidan kör.
const part=(start,end)=>src.slice(src.indexOf(start),src.indexOf(end));
const ctx={};
vm.runInNewContext(part('const PROJEKTFIL_MIME=','const projektfilCache=')+part('const PROJEKTFIL_NAMN=','async function projektfilSha256(')
  +'this.namn=projektfilNamn;this.monster=PROJEKTFIL_NAMN;',ctx);
const fails=n=>{try{ctx.namn(n);return false;}catch(e){return true;}};
for(const n of ['.env.txt','.hidden.md',' .dold.pdf','','rapport','rapport.exe','rapport.txt.exe','noext.']){
  if(!fails(n))throw new Error('godtogs men ska avvisas: '+JSON.stringify(n));
}
const cases=[['Rapport Q3.pdf','Rapport-Q3.pdf'],['Åtgärdsplan.DOCX','Atgardsplan.docx'],['--a..b.md','a-b.md'],['é.txt','e.txt'],['💡.txt','fil.txt'],['x'.repeat(300)+'.md','x'.repeat(197)+'.md']];
for(const [inn,ut] of cases){
  const got=ctx.namn(inn);
  if(got!==ut)throw new Error(`${inn} gav ${got}, väntat ${ut}`);
  if(!ctx.monster.test(got)||got.length>200)throw new Error('ogiltigt lagringsnamn '+got);
}
// Databasens mönster i 162 är detsamma som sidans.
const mig=fs.readFileSync(path.join(__dirname,'..','supabase','migrations','162_projektfiler_ai_kontext.sql'),'utf8');
if(!mig.includes('[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'))throw new Error('162 och sidan har olika filnamnsmönster');
console.log('projektfiler: ok');
