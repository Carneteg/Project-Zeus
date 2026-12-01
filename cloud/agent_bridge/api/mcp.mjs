/* Deploy only as a separate preview app with root cloud/agent_bridge. */
import pg from 'pg';
import { buildRuntime } from '../runtime.mjs';
import { requireThat } from '../core.mjs';
import { privateConfig } from '../config.mjs';
let handlerPromise;
async function initialize() {
  const env=process.env,{db}=privateConfig(env);
  const pool=new pg.Pool({connectionString:db.href,ssl:{rejectUnauthorized:true,...(env.ZEUS_BRIDGE_DB_CA?{ca:env.ZEUS_BRIDGE_DB_CA}:{})},max:2,connectionTimeoutMillis:2500,statement_timeout:2500,query_timeout:3000});
  try {
    const r=await pool.query('select current_user as username');requireThat(r.rows[0]?.username==='zeus_bridge_runtime','database_identity_denied');
    return buildRuntime({pool,env});
  } catch(e) { await pool.end(); throw e; }
}
export default { async fetch(request) {
  try { handlerPromise??=initialize(); return await (await handlerPromise)(request); }
  catch { handlerPromise=undefined; return Response.json({error:'pilot_not_ready'},{status:503,headers:{'Cache-Control':'no-store'}}); }
} };
