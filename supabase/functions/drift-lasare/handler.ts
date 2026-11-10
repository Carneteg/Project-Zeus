import { verifyMachine } from './auth.ts';
import { Ajv2020 } from 'npm:ajv@8.17.1/dist/2020.js';
import schema from './schemas/receipt.schema.json' with {type:'json'};
const validReceipt=new Ajv2020({strict:false}).compile(schema);
export const PROJECT_URL = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co';
const UUID = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;
const json = (status:number, body:unknown) => new Response(JSON.stringify(body),{status,headers:{
  'content-type':'application/json','cache-control':'no-store','x-content-type-options':'nosniff'}});
export async function readLimitedBody(req:Request, timeoutMs=5000):Promise<string> {
  const reader=req.body?.getReader();if(!reader)throw new Error('missing_body');
  let timer:ReturnType<typeof setTimeout>|undefined;
  const deadline=new Promise<never>((_,reject)=>{timer=setTimeout(()=>{
    reject(new Error('body_timeout'));void reader.cancel().catch(()=>{});
  },timeoutMs);});
  try{return await Promise.race([(async()=>{
    let size=0;const chunks:Uint8Array[]=[];
    while(true){const r=await reader.read();if(r.done)break;size+=r.value.length;if(size>256)throw new Error('body_limit');chunks.push(r.value);}
    const bytes=new Uint8Array(size);let at=0;for(const c of chunks){bytes.set(c,at);at+=c.length;}
    return new TextDecoder('utf-8',{fatal:true}).decode(bytes);
  })(),deadline]);}finally{clearTimeout(timer);void reader.cancel().catch(()=>{});}
}
export function makeHandler(config:{enabled:boolean;key:string;url:string}, verify:typeof verifyMachine = verifyMachine, fetcher:typeof fetch = fetch) {
  return async (req:Request):Promise<Response> => {
    if (req.method !== 'POST') return json(405,{error:'method_denied'});
    if (!config.enabled || !config.key || config.url !== PROJECT_URL) return json(503,{error:'not_enabled'});
    const h=req.headers.get('authorization');
    if (!h?.startsWith('Bearer ') || h.length>16384) return json(401,{error:'unauthorized'});
    let identity;
    try {identity=await verify(h.slice(7));}catch{return json(401,{error:'unauthorized'});}
    let body;
    try {
      if (Number(req.headers.get('content-length'))>256) throw new Error();
      body=JSON.parse(await readLimitedBody(req));
      if (!body || Array.isArray(body) || Object.keys(body).length!==1 || typeof body.task_id!=='string' || !UUID.test(body.task_id)) throw new Error();
    }catch{return json(400,{error:'invalid_request'});}
    try {
      const res=await fetcher(`${PROJECT_URL}/rest/v1/rpc/zeus_kontrollkvitto`,{method:'POST',redirect:'error',
        signal:AbortSignal.timeout(15000),headers:{apikey:config.key,...(config.key.startsWith('sb_secret_')?{}:{Authorization:`Bearer ${config.key}`}), 'content-type':'application/json'},
        body:JSON.stringify({p_task_id:body.task_id})});
      if (!res.ok) return json(res.status===404?404:502,{error:'readback_failed'});
      const receipt=await res.json();
      if (!validReceipt(receipt) || receipt.task_id!==body.task_id || !Array.isArray(receipt.tasks) || !receipt.tasks.some((t:{id:string})=>t.id===body.task_id)) throw new Error();
      return json(200,{receipt,verified_by:{kind:'github_oidc',run_id:identity.run_id,sha:identity.sha}});
    }catch{return json(502,{error:'readback_failed'});}
  };
}
