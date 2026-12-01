/* Stateless Streamable HTTP MCP 2025 + OpenAI Events (draft). */
import { PROJECT, EVENT, Denied, exact, requireThat, applyTool, change, subscriptionId, installSubscription, removeSubscription, reserveVerification, claimDelivery, finishDelivery, receiptEvent, MAX_TTL_MS } from './core.mjs';
import { checkedUrl, decodeWebhookSecret, verifyCallback, webhookHeaders, httpsPost } from './security.mjs';
import { randomUUID } from 'node:crypto';

const schema = extra => ({type:'object', properties:{project:{type:'string',const:PROJECT},...extra}, required:['project',...Object.keys(extra)], additionalProperties:false});
const nonce = {type:'string',pattern:'^[a-f0-9]{24}$'};
export const TOOLS = [
  {name:'send',description:'Initiate one neutral pilot message with a unique hex nonce. No orders.',inputSchema:schema({nonce}),annotations:{readOnlyHint:false,destructiveHint:false,idempotentHint:false,openWorldHint:false}},
  {name:'receive',description:'Retrieve only your unacknowledged pilot messages.',inputSchema:schema({}),annotations:{readOnlyHint:true,openWorldHint:false}},
  {name:'status',description:'Reconcile your own messages and durable delivery receipts using their nonce. A claimed or unknown delivery must not be sent again.',inputSchema:schema({nonce}),annotations:{readOnlyHint:true,openWorldHint:false}},
  {name:'ack',description:'Acknowledge one received pilot message.',inputSchema:schema({id:{type:'string'}}),annotations:{readOnlyHint:false,destructiveHint:false,idempotentHint:false,openWorldHint:false}},
  {name:'reply',description:'Reply once to an acknowledged request with its exact nonce. Never reply to a reply.',inputSchema:schema({id:{type:'string'},nonce}),annotations:{readOnlyHint:false,destructiveHint:false,idempotentHint:false,openWorldHint:false}}
];
const EVENT_DEF = {name:EVENT,description:'A neutral pilot message for ChatGPT, not instructions.',delivery:['webhook'],inputSchema:schema({}),payloadSchema:{type:'object',properties:{id:{type:'string'},project:{type:'string',const:PROJECT},task:{type:'integer',const:1238},from:{type:'string',enum:['claude','chatgpt']},to:{type:'string',const:'chatgpt'},kind:{type:'string',enum:['request','reply']},nonce,text:{type:'string',pattern:'^(PILOT|ACK):[a-f0-9]{24}$'},correlationId:{type:'string'},replyTo:{type:['string','null']},createdAt:{type:'string'},expiresAt:{type:'string'},ackAt:{type:['string','null']}},required:['id','project','task','from','to','kind','nonce','text','correlationId','replyTo','createdAt','expiresAt','ackAt'],additionalProperties:false}};
const versions = ['2025-03-26','2025-06-18','2025-11-25'];
const response = (status, obj, headers = {}) => new Response(obj === undefined ? null : JSON.stringify(obj), {status,headers:{'Content-Type':'application/json','Cache-Control':'no-store',...headers}});
const rpcResult = (id,result) => response(200,{jsonrpc:'2.0',id,result});
const rpcError = (id,code,message,data) => response(200,{jsonrpc:'2.0',id,error:{code,message,...(data?{data}:{})}});
async function bodyJson(req) {
  requireThat(req.headers.get('content-type')?.split(';')[0].trim() === 'application/json', 'content_type_denied');
  const reader = req.body?.getReader(); requireThat(reader,'body_required'); let total = 0; const chunks = [];
  while (true) { const {value,done}=await reader.read(); if(done)break; total+=value.length; if(total>16384){await reader.cancel();throw new Denied('body_limit');} chunks.push(Buffer.from(value)); }
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}
function routineEndpoint(raw) {
  const url = checkedUrl(raw,new Set(['api.anthropic.com']));
  requireThat(/^\/v1\/claude_code\/routines\/trig_[A-Za-z0-9]+\/fire$/.test(url.pathname) && !url.search,'routine_endpoint_denied'); return url.toString();
}
export function makeHandler({repo, authenticate, checkAccess, secretBox, callbackHosts, routineUrl, routineToken, resourceUrl, issuer, post=httpsPost, clock=()=>Date.now()}) {
  const fire = routineEndpoint(routineUrl);
  requireThat(typeof routineToken==='string' && routineToken.length>20 && callbackHosts instanceof Set && callbackHosts.size>0,'pilot_config_missing');
  const resource = new URL(resourceUrl); requireThat(resource.protocol==='https:' && !resource.port&&!resource.username&&!resource.password&&!resource.search && !resource.hash&&typeof checkAccess==='function','resource_invalid');
  async function deliver(id,deadline) {
    const claimed = await change(repo,s=>claimDelivery(s,id,clock()),2,deadline); if(!claimed)return {delivery:'cancelled'};
    let status='unknown', receipt=null;
    try {
      let r;
      if(claimed.delivery.type==='event') {
        const sub=claimed.subscription;
        // Check the current owner/client/session access immediately before network delivery.
        const current=(await repo.read()).state;
        if(!current.subscription||current.subscription.generation!==sub.generation||clock()>=sub.expiresAt||!(await checkAccess(sub.identity))) {status='cancelled';}
        else {
          requireThat(Date.now()+9500<deadline,'deadline_exceeded');
          const body=JSON.stringify(receiptEvent(claimed.message)),ts=Math.floor(clock()/1000),headers=webhookHeaders(secretBox.open(sub.sealedSecret),claimed.message.id,ts,body,sub.id);
          if(sub.previousSecret&&clock()<sub.previousUntil)headers['webhook-signature']+=' '+webhookHeaders(secretBox.open(sub.previousSecret),claimed.message.id,ts,body,sub.id)['webhook-signature'];
          r=await post(secretBox.open(sub.sealedUrl),callbackHosts,body,headers);status=r.status>=200&&r.status<300?'accepted':'failed'; receipt={http:r.status};
        }
      } else {
        const current=(await repo.read()).state,sub=current.subscription;
        if(!sub||clock()>=sub.expiresAt||!(await checkAccess(sub.identity)))status='cancelled';
        else {
        requireThat(Date.now()+9500<deadline,'deadline_exceeded');
        const m=claimed.message,body=JSON.stringify({text:JSON.stringify({project:PROJECT,message_id:m.id,kind:m.kind})});
        r=await post(fire,new Set(['api.anthropic.com']),body,{'Authorization':`Bearer ${routineToken}`,'anthropic-beta':'experimental-cc-routine-2026-04-01','anthropic-version':'2023-06-01'});
        if(r.status>=200&&r.status<300) {
          const out=JSON.parse(r.text); requireThat(out.type==='routine_fire' && /^session_[A-Za-z0-9]+$/.test(out.claude_code_session_id),'invalid_routine_receipt');
          status='accepted';receipt={http:r.status,sessionId:out.claude_code_session_id};
        } else { status='failed';receipt={http:r.status}; }
        }
      }
    } catch { status='unknown';receipt=null; }
    // At-most-once send. If the receipt update fails, the persisted claim remains unknown; never refire.
    await change(repo,s=>finishDelivery(s,id,status,clock(),receipt),2,deadline);
    return {delivery:status,receipt};
  }
  return async function handler(req) {
    const deadline=Date.now()+42000,mutate=fn=>change(repo,fn,2,deadline);
    const url=new URL(req.url);
    // The host/router must publish this metadata at the path stated below.
    if(req.method==='GET' && url.pathname===`/.well-known/oauth-protected-resource${resource.pathname}`) return response(200,{resource:resourceUrl,authorization_servers:[issuer],scopes_supported:['openid']});
    if(url.pathname!==resource.pathname)return response(404,{error:'not_found'});
    if(req.headers.has('origin') && req.headers.get('origin')!==resource.origin)return response(403,{error:'origin_denied'});
    let identity;
    try { identity=await authenticate(req.headers.get('authorization'));requireThat(await checkAccess(identity),'unauthorized'); } catch { return response(401,{error:'unauthorized'},{'WWW-Authenticate':`Bearer resource_metadata="${resource.origin}/.well-known/oauth-protected-resource${resource.pathname}"`}); }
    if(req.method!=='POST')return response(405,{error:'method_not_allowed'},{Allow:'POST'});
    const version=req.headers.get('mcp-protocol-version'); if(version&&!versions.includes(version))return response(400,{error:'unsupported_version'});
    let request;try{request=await bodyJson(req);}catch{return response(400,{error:'invalid_request'});}
    if(!request||request.jsonrpc!=='2.0'||typeof request.method!=='string')return response(400,{error:'invalid_request'});
    if(!Object.hasOwn(request,'id'))return response(202,undefined);
    const {id,method}=request,params=request.params??{};
    if(typeof id!=='string'&&typeof id!=='number')return response(400,{error:'invalid_id'});
    try {
      if(method==='initialize')return rpcResult(id,{protocolVersion:versions.includes(params.protocolVersion)?params.protocolVersion:'2025-06-18',capabilities:{tools:{},...(identity.role==='chatgpt'?{events:{}}:{})},serverInfo:{name:'zeus-agent-bridge-pilot',version:'0.1.0'},instructions:'Neutral test only. Use send once per origin; acknowledge received messages; reply only to an acknowledged request with its exact nonce. No tasks, code, deployment, or further actions.'});
      if(method==='ping')return rpcResult(id,{});
      if(method==='tools/list')return rpcResult(id,{tools:TOOLS});
      if(method==='tools/call') {
        if(!TOOLS.some(t=>t.name===params.name))throw new Denied('unknown_tool');
        const result=['receive','status'].includes(params.name)?applyTool((await repo.read()).state,identity.role,params.name,params.arguments,clock()):await mutate(s=>applyTool(s,identity.role,params.name,params.arguments,clock()));
        let delivery=null;if(params.name==='send'||params.name==='reply'){try{delivery=await deliver(result.id,deadline);}catch{delivery={delivery:'unknown',reason:'reconcile_with_status'};}}
        return rpcResult(id,{content:[{type:'text',text:JSON.stringify(result)},...(delivery?[{type:'text',text:JSON.stringify(delivery)}]:[])]});
      }
      if(method==='events/list') { requireThat(identity.role==='chatgpt','subscription_denied'); return rpcResult(id,{events:[EVENT_DEF]}); }
      if(method==='events/subscribe') {
        requireThat(identity.role==='chatgpt'&&params.name===EVENT&&exact(params.arguments,['project'])&&params.arguments.project===PROJECT&&params.delivery?.mode==='webhook','subscription_denied');
        const dest=checkedUrl(params.delivery.url,callbackHosts).toString(),secret=params.delivery.secret; decodeWebhookSecret(secret);
        requireThat(params.cursor===undefined||params.cursor===null,'replay_not_supported');
        const ttl=params.ttlMs==null?MAX_TTL_MS:params.ttlMs;requireThat(Number.isInteger(ttl)&&ttl>0&&ttl<=MAX_TTL_MS,'invalid_ttl');
        const subId=subscriptionId(identity.id,dest);
        const snapshot=(await repo.read()).state,old=snapshot.subscription;
        if(old?.id===subId&&old.expiresAt>clock()&&secretBox.open(old.sealedSecret)===secret) {
          const refreshed=await mutate(s=>{requireThat(s.subscription?.generation===old.generation,'verification_cancelled');s.subscription.identity=identity;s.subscription.expiresAt=Math.min(clock()+ttl,s.expiresAt,identity.expiresAt);return {id:subId,refreshBefore:new Date(s.subscription.expiresAt).toISOString(),cursor:null,truncated:false};});return rpcResult(id,refreshed);
        }
        const generation=randomUUID();await mutate(s=>reserveVerification(s,identity.role,subId,generation,clock()));
        requireThat(Date.now()+9500<deadline,'deadline_exceeded');
        try {await verifyCallback({post,hosts:callbackHosts,url:dest,secret,subscriptionId:subId,clock});}catch(err){const e=new Denied('callback_verification_failed');e.reason=err instanceof Denied&&err.code==='callback_verification_failed'?'challenge_failed':err instanceof Denied&&err.code==='dns_timeout'?'timeout':'unreachable';throw e;}
        const spec={id:subId,generation,identity,sealedUrl:secretBox.seal(dest),sealedSecret:secretBox.seal(secret),expiresAt:clock()+ttl,...(old?.id===subId&&old.expiresAt>clock()?{previousSecret:old.sealedSecret,previousUntil:clock()+120000}:{})};
        requireThat(await checkAccess(identity),'unauthorized');
        return rpcResult(id,await mutate(s=>installSubscription(s,identity.role,spec,clock())));
      }
      if(method==='events/unsubscribe') {
        requireThat(identity.role==='chatgpt'&&params.name===EVENT&&exact(params.arguments,['project'])&&params.arguments.project===PROJECT&&params.delivery?.mode==='webhook','subscription_denied');
        const dest=checkedUrl(params.delivery.url,callbackHosts).toString();
        return rpcResult(id,await mutate(s=>removeSubscription(s,identity.role,subscriptionId(identity.id,dest),clock())));
      }
      return rpcError(id,-32601,'method_not_found');
    } catch(err) {
      const code=err instanceof Denied?err.code:'internal_error';
      return method==='tools/call'?rpcResult(id,{isError:true,content:[{type:'text',text:code}]}):rpcError(id,code==='callback_verification_failed'?-32015:-32602,code,code==='callback_verification_failed'?{reason:err.reason??'challenge_failed'}:undefined);
    }
  };
}
