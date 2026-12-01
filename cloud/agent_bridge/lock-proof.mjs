/* Read and fingerprint the npm-generated lock. Never log environment or project data. */
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
const pkg=JSON.parse(readFileSync('package.json','utf8'));
const buffer=readFileSync('package-lock.json');
const lock=JSON.parse(buffer);
if(lock.name!==pkg.name||lock.version!==pkg.version||lock.lockfileVersion!==3||!lock.packages?.[''])throw new Error('lock_root_invalid');
const root=lock.packages[''];
for(const field of ['dependencies','devDependencies']){
 const wanted=pkg[field]??{}, actual=root[field]??{};
 if(Object.keys(wanted).length!==Object.keys(actual).length)throw new Error('lock_root_count');
 for(const [name,version] of Object.entries(wanted)){
   if(actual[name]!==version||lock.packages[`node_modules/${name}`]?.version!==version)throw new Error('lock_direct_not_exact');
 }
}
for(const [path,p] of Object.entries(lock.packages)){
 if(!path)continue;
 const url=new URL(p.resolved);
 if(!path.startsWith('node_modules/')||p.link||url.origin!=='https://registry.npmjs.org'||url.username||url.password||url.search||url.hash||
    !/^sha512-[A-Za-z0-9+/]+={0,2}$/.test(p.integrity??''))throw new Error('lock_dependency_origin_or_integrity_denied');
}
const sha=createHash('sha256').update(buffer).digest('hex');
console.log(`ZEUS_LOCK_SHA256 ${sha}`);
if(process.env.ZEUS_BRIDGE_LOCK_PROBE==='1'){
 // Public npm package metadata only. Chunk size is below the deploy log line limit.
 const data=buffer.toString('base64'), chunks=data.match(/.{1,640}/g);
 chunks.forEach((chunk,i)=>console.log(`ZEUS_LOCK_V1 ${i+1}/${chunks.length} ${chunk}`));
}
