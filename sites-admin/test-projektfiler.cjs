const fs=require('fs');
const src=fs.readFileSync('src/js/24b-projektfiler.js','utf8');
for(const required of ['multiple','zeus-projektfiler','zeus_projektfil_registrera','zeus_projektfil_anvand','zeus_projektfil_status','zeus_projektbygge_referens','upsert:false','Samma underlag till alla AI-modeller']){
  if(!src.includes(required))throw new Error('saknar '+required);
}
if(src.includes('getPublicUrl'))throw new Error('privata projektfiler får inte offentlig URL');
console.log('projektfiler: ok');
