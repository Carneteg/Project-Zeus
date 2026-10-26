import { test } from 'node:test';
import assert from 'node:assert/strict';
let handler;
globalThis.Deno = {env:{get:k=>({SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-only'})[k]},serve:h=>handler=h};
await import('../supabase/functions/vaxel/index.ts');
for (const mode of ['governance','governance-accounting','ok','accounting','provider-accounting','transport','json','usage','metadata','cache-negative','cache-fraction','openai-cache-over-prompt']) {
  test(mode, async()=>{
    let calls=0; let row; const patches=[];
    const openai=mode==='openai-cache-over-prompt';
    const provider=openai?'mistral':'anthropic';
    globalThis.fetch=async(url,init={})=>{
      if(!String(url).startsWith('https://db.invalid')) {
        calls++;
        if(mode==='transport'||mode==='metadata') throw new Error('secret-do-not-leak');
        if(mode==='json') return new Response('bad');
        if(mode==='provider-accounting') return Response.json({error:{type:'overloaded'}},{status:503});
        if(openai) return Response.json({choices:[{message:{content:'OK'},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:2,prompt_tokens_details:{cached_tokens:11}}});
        const usage={input_tokens:10,output_tokens:2,cache_read_input_tokens:mode==='cache-negative'?-1:0,cache_creation_input_tokens:mode==='cache-fraction'?1.5:0};
        return Response.json({content:[{type:'text',text:mode.startsWith('governance')?'[GOVERNANCE_FLAG] budgetregel':'OK'}],stop_reason:'end_turn',...(mode==='usage'?{}:{usage})});
      }
      const path=new URL(url).pathname.split('/').pop();
      if(init.method==='PATCH') {
        const patch=JSON.parse(init.body);patches.push(patch);
        if(mode==='accounting'&&patch.status==='klar') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(['provider-accounting','governance-accounting'].includes(mode)&&patch.status==='fel') return Response.json({message:'secret-do-not-leak'},{status:400});
        if(mode==='metadata') return Response.json({message:'secret-do-not-leak'},{status:400});
        Object.assign(row,patch);return new Response(null,{status:204});
      }
      if(path==='zeus_vaxel_log') {row={status:'reserverad',...JSON.parse(init.body),id:'log-id'};return Response.json([row]);}
      const data={
        zeus_installningar:[],
        zeus_workspaces:[{id:'ws',status:'aktiv',vaxel_pa:true,tillatna_leverantorer:[provider]}],
        zeus_klasser:[{max_tokens_tak:1000,aktiv:true}],
        zeus_routing:[{ordning:1,provider,model:'test-model'},{ordning:2,provider,model:'test-model'}],
        zeus_model_locks:[],
        zeus_model_prices_idag:[{provider,model:'test-model',tier:'standard',aktiv:true,sek_per_mtok_in:10,sek_per_mtok_out:30,sek_per_mtok_cache_las:1,sek_per_mtok_cache_skriv:12}],
        zeus_providers:[{id:provider}],zeus_secrets:[],zeus_edge_read_secret:'fake-only'
      };
      assert.ok(path in data,path);return Response.json(data[path]);
    };
    const res=await handler(new Request('https://edge.invalid',{method:'POST',headers:{Authorization:'Bearer test-only'},body:JSON.stringify({contract_version:2,workspace:'zeus',klass:'granska',trace_id:'test-trace',prompt_version:'test',exekverare:'test',request:{max_tokens:100,messages:[{role:'user',content:'OK'}]}})}));
    const body=await res.text();
    assert.equal(calls,1);
    assert.ok(!body.includes('secret-do-not-leak'));
    if(mode==='ok'){assert.equal(res.status,200,body);assert.equal(row.status,'klar');assert.equal(row.cache_las_tokens,0);}
    else if(mode==='governance'){assert.equal(res.status,409,body);assert.equal(row.status,'fel');assert.ok(row.kostnad_sek>0);assert.match(row.fel,/governance_escalation/);}
    else {
      assert.equal(res.status,['accounting','provider-accounting','governance-accounting'].includes(mode)?500:502,body);
      assert.equal(row.status,'reserverad');
      assert.ok(row.kostnad_sek>0);
      if(mode==='provider-accounting') {
        assert.equal(patches[0].kostnad_sek,0);
        assert.equal(row.kostnad_sek>0,true);
      } else assert.ok(!patches.some(p=>p.kostnad_sek===0));
      if(['accounting','provider-accounting','governance-accounting'].includes(mode)) assert.equal(patches.length,2);
      if(mode==='metadata'){assert.equal(patches.length,1);assert.ok(!('status' in patches[0]));}
    }
  });
}
