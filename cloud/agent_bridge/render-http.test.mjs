import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { request } from 'node:http';
import { createBridgeListener,pilotOrigin } from './render-http.mjs';

const origin='https://zeus-agentbrygga-1238.onrender.com',host=new URL(origin).host;
const json=data=>Response.json(data,{headers:{'Cache-Control':'no-store'}});
async function withBridge(t,enabled) {
  let invocations=0;
  const server=createBridgeListener({origin,enabled,bundle:Buffer.from('/* bundle */'),
    mcp:async r=>{invocations++;return json({method:r.method,path:new URL(r.url).pathname,auth:r.headers.get('authorization'),body:await r.json()});},
    discovery:{fetch:()=>json({proof:'discovery'})},consentPage:{fetch:()=>json({proof:'consent'})}});
  server.listen(0,'127.0.0.1');await once(server,'listening');
  t.after(()=>new Promise((resolve,reject)=>server.close(err=>err?reject(err):resolve())));
  const send=(path,{method='GET',headers={},body}={})=>new Promise((resolve,reject)=>{
    const req=request({hostname:'127.0.0.1',port:server.address().port,path,method,
      headers:{host,connection:'close',...headers}},res=>{
      const chunks=[];res.on('data',x=>chunks.push(x));res.on('end',()=>resolve({status:res.statusCode,headers:res.headers,text:Buffer.concat(chunks).toString('utf8')}));
      res.on('error',reject);
    });
    req.on('error',reject);req.end(body);
  });
  return {send,count:()=>invocations};
}
test('restricts Render origin to an exact allowlisted HTTPS hostname',()=>{
  assert.equal(pilotOrigin(origin),origin);
  for(const raw of ['http://zeus-agentbrygga-1238.onrender.com','https://server.onrender.com.evil.example','https://server.onrender.com:9999','https://server.onrender.com/extra','https://a@server.onrender.com'])assert.throws(()=>pilotOrigin(raw));
});
test('unconfigured build probe is healthy but all pilot paths stay closed',async t=>{
  const {send,count}=await withBridge(t,false);
  assert.equal((await send('/healthz')).status,200);
  for(const path of ['/api/mcp','/.well-known/oauth-protected-resource/api/mcp','/oauth/consent','/oauth-client.js'])assert.equal((await send(path)).status,503);
  assert.equal((await send('/unexpected')).status,404);assert.equal(count(),0);
});
test('only exact origin, routes and bounded requests reach the MCP handler',async t=>{
  const {send,count}=await withBridge(t,true);
  for(const path of ['/api/mcp?token=redacted','/other/../api/mcp','//zeus-agentbrygga-1238.onrender.com/api/mcp','/api%2fmcp'])assert.equal((await send(path)).status,404);
  assert.equal((await send('/api/mcp',{headers:{host:'other.onrender.com'}})).status,404);
  assert.equal((await send('/api/mcp',{method:'PUT'})).status,405);
  assert.equal((await send('/api/mcp',{method:'POST',headers:{'content-length':'16385'},body:'x'.repeat(16385)})).status,413);
  assert.equal((await send('/api/mcp',{method:'POST',headers:{'transfer-encoding':'chunked'},body:'x'.repeat(16385)})).status,413);
  assert.equal(count(),0);
  const r=await send('/api/mcp',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer synthetic'},body:'{"jsonrpc":"2.0"}'});
  assert.equal(r.status,200);assert.deepEqual(JSON.parse(r.text),{method:'POST',path:'/api/mcp',auth:'Bearer synthetic',body:{jsonrpc:'2.0'}});
  assert.equal(count(),1);
  assert.equal((await send('/.well-known/oauth-protected-resource/api/mcp')).status,200);
  assert.equal((await send('/oauth/consent?authorization_id=synthetic')).status,200);
  assert.equal((await send('/oauth-client.js')).headers['content-type'],'text/javascript; charset=utf-8');
});
