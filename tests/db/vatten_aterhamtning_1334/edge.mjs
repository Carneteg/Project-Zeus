// Start the repository's Edge handler. Only the external provider response is scripted.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { appendFileSync } from 'node:fs';
import { AsyncLocalStorage } from 'node:async_hooks';
import { pathToFileURL } from 'node:url';
import path from 'node:path';

const [restPort, token, trace, root] = process.argv.slice(2);
assert.match(restPort, /^\d+$/);
const rest = `http://127.0.0.1:${restPort}`;
const context = new AsyncLocalStorage();
const transport = globalThis.fetch;
let handle;
globalThis.Deno = { env: { get: key => ({SUPABASE_URL: rest, SUPABASE_SERVICE_ROLE_KEY: token})[key] }, serve: handler => { handle = handler; } };
const note = record => appendFileSync(trace, JSON.stringify(record)+'\n');
const counts = new Map();
globalThis.fetch = async (url, init) => {
  const dest = new URL(url);
  if (dest.origin === rest && dest.pathname.startsWith('/rest/v1/')) {
    return transport(rest + dest.pathname.slice('/rest/v1'.length) + dest.search, {...init,redirect:'error'});
  }
  const input = context.getStore();
  assert(input, 'provider call outside a worker request');
  assert(['api.anthropic.com','api.deepseek.com'].includes(dest.hostname), 'unexpected external destination');
  const body = JSON.parse(init.body);
  const count = (counts.get(input.task_id) ?? 0) + 1;
  counts.set(input.task_id, count);
  note({kind:'provider',worker:input,provider:body,provider_host:dest.hostname});
  if (count > 5 && dest.hostname === 'api.anthropic.com') {
    return Response.json({error:{type:'rate_limit_error',message:'Synthetic quota exhausted'}}, {status:429});
  }
  const use = count === 1 ? ['repo_lista',{}] : count === 2 ? ['repo_las',{sokvag:'README.md'}] : ['note',{text:'Läs rätt källrevision och leverera vattenvärden.'}];
  if (dest.hostname === 'api.deepseek.com') {
    return Response.json({id:'local',model:body.model,choices:[{message:{role:'assistant',tool_calls:[{id:`local-${count}`,type:'function',function:{name:use[0],arguments:JSON.stringify(use[1])}}]},finish_reason:'tool_calls'}],usage:{prompt_tokens:9000,completion_tokens:100}});
  }
  return Response.json({id:'local',type:'message',role:'assistant',model:body.model,content:[{type:'tool_use',id:`local-${count}`,name:use[0],input:use[1]}],stop_reason:'tool_use',usage:{input_tokens:9000,output_tokens:100}});
};
await import(pathToFileURL(path.resolve(root,'supabase/functions/vaxel/index.ts')));
const server = createServer(async (req,res) => {
  try {
    assert.equal(req.url,'/functions/v1/vaxel');
    const chunks=[];
    for await(const chunk of req) chunks.push(chunk);
    const body=Buffer.concat(chunks), input=JSON.parse(body);
    const result=await context.run(input,()=>handle(new Request('http://127.0.0.1'+req.url,{method:req.method,headers:req.headers,body})));
    const value=await result.text();
    note({kind:'response',task:input.task_id,trace:input.trace_id,status:result.status,result:JSON.parse(value)});
    res.writeHead(result.status,{'content-type':'application/json'}); res.end(value);
  } catch(error) { res.writeHead(500); res.end('Local test error'); console.error(error); }
});
server.listen(0,'127.0.0.1',()=>console.log(server.address().port));
