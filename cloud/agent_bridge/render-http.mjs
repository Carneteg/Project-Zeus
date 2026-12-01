/* Optional isolated Render host; shared MCP/auth/DB logic is unchanged. */
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { pathToFileURL } from 'node:url';
import { publicConfig } from './config.mjs';
import metadata from './api/metadata.mjs';
import consent from './api/consent.mjs';

const MAX_BODY_BYTES = 16_384;
const API='/api/mcp', DISCOVERY='/.well-known/oauth-protected-resource/api/mcp';
const HEADERS=['authorization','accept','content-type','origin','mcp-protocol-version','mcp-session-id'];
const response=(status,error)=>Response.json({error},{status,headers:{'Cache-Control':'no-store'}});

export function pilotOrigin(raw) {
  const u=new URL(raw);
  if(u.protocol!=='https:'||u.port||u.username||u.password||u.search||u.hash||u.pathname!=='/'||
    !/^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.onrender\.com$/.test(u.hostname))
    throw new Error('render_origin_denied');
  return u.origin;
}

export function createBridgeListener({origin,enabled=false,bundle,mcp,discovery=metadata,consentPage=consent}) {
  if(pilotOrigin(origin)!==origin||!Buffer.isBuffer(bundle)||typeof mcp!=='function')throw new Error('render_config_denied');
  const expectedHost=new URL(origin).host;
  const server=createServer({maxHeaderSize:16_384,headersTimeout:10_000,requestTimeout:20_000,keepAliveTimeout:5_000},async(req,res)=>{
    const send=async(r)=>{
      res.statusCode=r.status;
      for(const [key,value] of r.headers)res.setHeader(key,value);
      res.setHeader('X-Content-Type-Options','nosniff');
      if(req.method==='HEAD'||!r.body){res.end();return;}
      await pipeline(Readable.fromWeb(r.body),res);
    };
    try{
      // This probe reports HTTP transport only, never DB or model readiness.
      if(req.method==='GET'&&req.url==='/healthz'){
        await send(new Response('bridge-http-ready',{headers:{'Content-Type':'text/plain','Cache-Control':'no-store'}}));return;
      }
      const raw=req.url??'';
      if(req.headers.host!==expectedHost||!raw.startsWith('/')||raw.startsWith('//')||raw.includes('\\')||raw.includes('#')||raw.length>2048){
        await send(response(404,'not_found'));return;
      }
      const url=new URL(raw,origin);
      if(url.origin!==origin||![API,DISCOVERY,'/oauth/consent','/oauth-client.js'].includes(url.pathname)||
          raw.split('?')[0]!==url.pathname || (url.search&&url.pathname!=='/oauth/consent')){
        await send(response(404,'not_found'));return;
      }
      if(!enabled){await send(response(503,'pilot_not_ready'));return;}
      if(url.pathname!==API&&req.method!=='GET'){await send(response(405,'method_not_allowed'));return;}
      if(url.pathname===API&&!['GET','POST','DELETE'].includes(req.method)){await send(response(405,'method_not_allowed'));return;}
      const size=req.headers['content-length'];
      if(size!==undefined&&(!/^\d+$/.test(size)||Number(size)>MAX_BODY_BYTES)){
        res.setHeader('Connection','close');await send(response(413,'body_limit'));return;
      }
      // Bound the body even without Content-Length. Do not follow a partial message.
      let body;
      if(req.method==='POST'){
        const chunks=[];let total=0;
        for await(const chunk of req.iterator({destroyOnReturn:false})){
          total+=chunk.length;
          if(total>MAX_BODY_BYTES){
            res.setHeader('Connection','close');await send(response(413,'body_limit'));return;
          }
          chunks.push(chunk);
        }
        body=Buffer.concat(chunks,total);
      }
      const headers=new Headers();
      for(const key of HEADERS){const value=req.headers[key];if(typeof value==='string')headers.set(key,value);}
      if(url.pathname==='/oauth-client.js'){
        await send(new Response(bundle,{headers:{'Content-Type':'text/javascript; charset=utf-8','Cache-Control':'no-store'}}));return;
      }
      const request=new Request(url,{method:req.method,headers,
        ...(req.method==='POST'?{body}:{})});
      const result=url.pathname===API?await mcp(request):url.pathname===DISCOVERY?await discovery.fetch(request):await consentPage.fetch(request);
      await send(result);
    } catch { if(!res.headersSent&&!res.destroyed){await send(response(503,'pilot_not_ready')).catch(()=>res.destroy());}else if(!res.writableEnded)res.destroy(); }
  });
  return server;
}

export async function startRender(env=process.env) {
  const origin=pilotOrigin(env.RENDER_EXTERNAL_URL);
  const port=Number(env.PORT);
  if(!Number.isInteger(port)||port<1||port>65535)throw new Error('render_port_denied');
  // No pilot configuration until the approved endpoint and isolated Auth exist.
  const enabled=env.ZEUS_BRIDGE_MODE==='isolated-preview';
  if(enabled&&publicConfig(env).resource.origin!==origin)throw new Error('render_resource_denied');
  const bundle=await readFile(new URL('./public/oauth-client.js',import.meta.url));
  const mcp=enabled?(await import('./api/mcp.mjs')).default.fetch:()=>response(503,'pilot_not_ready');
  const server=createBridgeListener({origin,enabled,bundle,mcp});
  server.listen(port,'0.0.0.0');
  process.once('SIGTERM',()=>{server.close();server.closeIdleConnections();});
  return server;
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url)await startRender();
