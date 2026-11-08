import {assert,assertEquals,assertRejects} from 'jsr:@std/assert@1.0.13';
import {generateKeyPair,exportJWK,createLocalJWKSet,SignJWT} from 'npm:jose@6.2.15';
import {verifyMachine,ISSUER,AUDIENCE} from './auth.ts';
import {makeHandler,PROJECT_URL,readLimitedBody} from './handler.ts';
const now=new Date('2026-11-08T06:30:00Z'),sec=now.getTime()/1000;
const pair=await generateKeyPair('RS256'),other=await generateKeyPair('RS256');
const jwk={...await exportJWK(pair.publicKey),kid:'test',alg:'RS256'};
const resolver=createLocalJWKSet({keys:[jwk]});
const claims={iss:ISSUER,aud:AUDIENCE,sub:'repo:Carneteg@83163288/Project-Zeus@1342799409:environment:zeus-readback',
  jti:'synthetic-only',iat:sec,exp:sec+300,repository:'Carneteg/Project-Zeus',repository_id:'1342799409',
  repository_owner_id:'83163288',ref:'refs/heads/main',ref_type:'branch',
  workflow_ref:'Carneteg/Project-Zeus/.github/workflows/zeus-readback.yml@refs/heads/main',
  event_name:'workflow_dispatch',sha:'a'.repeat(40),run_id:'42454302220'};
const sign=(patch:Record<string,unknown>={},key=pair.privateKey)=>new SignJWT({...claims,...patch})
 .setProtectedHeader({alg:'RS256',kid:'test'}).sign(key);
const check=(token:string)=>verifyMachine(token,resolver,now);
Deno.test('real signed machine identity accepted',async()=>assertEquals((await check(await sign())).sha,claims.sha));
Deno.test('legacy subject retains the same signed repository ID gates',async()=>{
 const sub='repo:Carneteg/Project-Zeus:environment:zeus-readback';
 assertEquals((await check(await sign({sub}))).sha,claims.sha);
 await assertRejects(()=>sign({sub,repository_id:'9'}).then(check));
 await assertRejects(()=>sign({sub,repository_owner_id:'9'}).then(check));
});
for(const sub of [
 'repo:Carneteg@9/Project-Zeus@1342799409:environment:zeus-readback',
 'repo:Carneteg@83163288/Project-Zeus@9:environment:zeus-readback',
 'repo:attacker@83163288/Project-Zeus@1342799409:environment:zeus-readback',
 'repo:Carneteg@83163288/Other@1342799409:environment:zeus-readback',
 'repo:Carneteg@83163288/Project-Zeus@1342799409:environment:other',
 'repo:Carneteg@83163288/Project-Zeus@1342799409:ref:refs/heads/main',
])Deno.test(`immutable subject rejects mismatched identity: ${sub}`,async()=>{
 await assertRejects(()=>sign({sub}).then(check));
});
for(const [field,value] of Object.entries({iss:'https://attacker.invalid',aud:'other',sub:'repo:Carneteg/Project-Zeus:ref:refs/heads/main',
 repository:'attacker/Project-Zeus',repository_id:'9',repository_owner_id:'9',ref:'refs/pull/1/merge',ref_type:'tag',
 workflow_ref:'Carneteg/Project-Zeus/.github/workflows/other.yml@refs/heads/main',event_name:'pull_request_target',sha:'main',run_id:'bad',
 exp:sec-100,iat:sec+100,jti:undefined}))Deno.test(`identity rejects ${field}`,async()=>{
 await assertRejects(()=>sign({[field]:value}).then(check));
});
Deno.test('signature / age / excessive lifetime / unsigned token rejected',async()=>{
 await assertRejects(()=>sign({},other.privateKey).then(check));
 await assertRejects(()=>sign({iat:sec-400,exp:sec+30}).then(check));
 await assertRejects(()=>sign({exp:sec+1000}).then(check));
 await assertRejects(()=>check('eyJhbGciOiJub25lIn0.e30.'));
});
const task='a7000000-0000-4000-8000-000000000001';
const receipt=()=>({contract_version:1,snapshot_at:now.toISOString(),source:'db',workspace:'zeus',task_id:task,arende_id:null,arende_status:null,
 tasks:[{id:task,status:'completed',created_at:now.toISOString(),completed_at:now.toISOString()}],attempts:[],calls:[],runs:[],
 accounting:{booked_sek:null,reserved_sek:0,uncertain_calls:0,call_count:0,settled:false}});
const config={enabled:true,key:'server-key-do-not-leak',url:PROJECT_URL};
for(const mode of ['ok','disabled','wrong-project','wrong-repo','invalid-signature','no-bearer','extra-sql','array-id','null-body','too-large',
 'write-method','db-error','db-throws','db-foreign-task','db-extra-private-field'])Deno.test(`HTTP read-only boundary: ${mode}`,async()=>{
 let count=0;
 const token=await sign(mode==='wrong-repo'?{repository_id:'1'}:{},mode==='invalid-signature'?other.privateKey:pair.privateKey);
 const fetcher:typeof fetch=async(url,init)=>{
  count++;assertEquals(String(url),PROJECT_URL+'/rest/v1/rpc/zeus_kontrollkvitto');
  assertEquals(init?.method,'POST');assertEquals(init?.redirect,'error');
  assertEquals(JSON.parse(init?.body as string),{p_task_id:task});
  assertEquals((init?.headers as Record<string,string>).apikey,config.key);
  assert(!(init?.body as string).includes(token));
  if(mode==='db-error')return Response.json({message:config.key},{status:403});
  if(mode==='db-throws')throw new Error(config.key);
  const data=receipt();if(mode==='db-foreign-task')data.task_id='a7000000-0000-4000-8000-000000000002';
  return Response.json(mode==='db-extra-private-field'?{...data,result:config.key}:data);
 };
 const h=makeHandler({...config,enabled:mode!=='disabled',url:mode==='wrong-project'?'https://attacker.invalid':PROJECT_URL},check,fetcher);
 const body=mode==='extra-sql'?{task_id:task,sql:'delete from agent_tasks'}:mode==='array-id'?{task_id:[task]}:mode==='null-body'?null:{task_id:task};
 const res=await h(new Request('https://edge.invalid',{method:mode==='write-method'?'DELETE':'POST',
 headers:mode==='no-bearer'?{}:{Authorization:`Bearer ${token}`},body:mode==='too-large'?'x'.repeat(257):JSON.stringify(body)}));
 const text=await res.text();assert(!text.includes(config.key));assert(!text.includes(token));
 if(mode==='ok'){assertEquals(res.status,200);assertEquals(count,1);}
 else if(mode.startsWith('db-')){assertEquals(res.status,502);assertEquals(count,1);}
 else{assert(res.status>=400);assertEquals(count,0,'rejection must precede all DB access');}
});
Deno.test('server receipt schema is byte-identical to contract',async()=>{
 assertEquals(await Deno.readTextFile(new URL('./schemas/receipt.schema.json',import.meta.url)),
 await Deno.readTextFile(new URL('../../../contracts/rpc/zeus_kontrollkvitto.response.schema.json',import.meta.url)));
});

Deno.test('slow chunked request is cancelled within body deadline',async()=>{
 let cancelled=false;
 const stream=new ReadableStream<Uint8Array>({pull(){return new Promise(()=>{});},cancel(){cancelled=true;}});
 const req=new Request('https://edge.invalid',{method:'POST',body:stream});
 await assertRejects(()=>readLimitedBody(req,10),Error,'body_timeout');
 assert(cancelled);
});
Deno.test('modern server key stays in apikey, never in a fake JWT bearer',async()=>{
 const fetcher:typeof fetch=async(_url,init)=>{
  const h=init?.headers as Record<string,string>;
  assertEquals(h.apikey,'sb_secret_synthetic_only');assertEquals(h.Authorization,undefined);
  return Response.json(receipt());
 };
 const h=makeHandler({...config,key:'sb_secret_synthetic_only'},check,fetcher);
 const r=await h(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:`Bearer ${await sign()}`},body:JSON.stringify({task_id:task})}));
 assertEquals(r.status,200);
});
