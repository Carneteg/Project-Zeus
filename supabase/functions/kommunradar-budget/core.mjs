// Narrow server bridge: service-role credentials never leave this function.
const methods={budget_status:{rpc:'zeus_extern_budget_status_488',keys:[]},anrop_reservera:{rpc:'zeus_extern_anrop_reservera_488',keys:['p_request','p_sha','p_company','p_reserved']},anrop_avrakna:{rpc:'zeus_extern_anrop_avrakna_488',keys:['p_request','p_in','p_out','p_model','p_evidence']}};
const json=(data,status=200)=>Response.json(data,{status,headers:{'Cache-Control':'no-store'}});
async function boundedText(stream,limit){
 if(!stream)return '';
 const reader=stream.getReader();let size=0;const chunks=[];
 try{while(true){const {done,value}=await reader.read();if(done)break;size+=value.byteLength;if(size>limit){await reader.cancel();throw Error('limit')}chunks.push(value)}}finally{reader.releaseLock()}
 const data=new Uint8Array(size);let offset=0;for(const chunk of chunks){data.set(chunk,offset);offset+=chunk.length}return new TextDecoder().decode(data);
}
export function budgetHandler({url,serviceKey,fetcher=fetch}){
 return async request=>{
  if(request.method!=='POST')return json({error:'POST required'},405);
  const auth=request.headers.get('authorization')||'';
  if(!auth.startsWith('Bearer ')||auth.length<40||auth.length>520)return json({error:'Capability required'},401);
  if(!url||!serviceKey)return json({error:'Budget service unavailable'},503);
  let body;try{body=JSON.parse(await boundedText(request.body,4096))}catch(e){return json({error:e.message==='limit'?'Request too large':'Invalid JSON'},e.message==='limit'?413:400)}
  const allowed=Object.hasOwn(methods,body?.method)?methods[body.method]:null;
  if(!allowed||!body.args||typeof body.args!=='object'||Array.isArray(body.args)||!/^[-a-f0-9]{36}$/i.test(body.grantId||''))return json({error:'Invalid budget command'},400);
  if(Object.keys(body).some(k=>!['method','grantId','args'].includes(k))||Object.keys(body.args).some(k=>!allowed.keys.includes(k)))return json({error:'Unsupported budget command field'},400);
  const args={p_id:body.grantId,p_token:auth.slice(7),...body.args};
  let response;try{response=await fetcher(url+'/rest/v1/rpc/'+allowed.rpc,{method:'POST',headers:{apikey:serviceKey,Authorization:'Bearer '+serviceKey,'Content-Type':'application/json'},body:JSON.stringify(args),redirect:'manual',signal:AbortSignal.timeout(10000)})}catch{return json({error:'Budget ledger unavailable'},503)}
  if(!response.ok){await response.body?.cancel();return json({error:'Budget authority denied request'},403)}
  let text;try{text=await boundedText(response.body,20000);const value=JSON.parse(text);if(!value||typeof value!=='object'||Array.isArray(value))throw Error();return json(value)}catch{return json({error:'Invalid ledger response'},502)}
 };
}
