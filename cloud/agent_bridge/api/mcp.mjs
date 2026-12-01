/* Deploy only as a separate preview app with root cloud/agent_bridge. */
import pg from 'pg';
import { buildRuntime } from '../runtime.mjs';
import { requireThat } from '../core.mjs';
let handlerPromise;
async function initialize() {
  const env=process.env, ref=env.ZEUS_BRIDGE_PREVIEW_REF;
  requireThat(env.ZEUS_BRIDGE_MODE==='isolated-preview'&&/^[a-z]{20}$/.test(ref??'')&&ref!=='zxxxmxrhvhxpvgqebqhb','preview_only');
  const db=new URL(env.ZEUS_BRIDGE_DATABASE_URL), issuer=new URL(env.ZEUS_BRIDGE_AUTH_ISSUER);
  const direct=db.hostname===`db.${ref}.supabase.co`&&db.username==='zeus_bridge_runtime';
  const pooler=db.hostname.endsWith('.pooler.supabase.com')&&db.username===`zeus_bridge_runtime.${ref}`;
  requireThat(['postgres:','postgresql:'].includes(db.protocol)&&(direct||pooler)&&!db.search&&!db.hash&&issuer.hostname===`${ref}.supabase.co`&&new URL(env.ZEUS_BRIDGE_RESOURCE_URL).pathname==='/api/mcp','preview_database_denied');
  const pool=new pg.Pool({connectionString:db.href,ssl:{rejectUnauthorized:true,...(env.ZEUS_BRIDGE_DB_CA?{ca:env.ZEUS_BRIDGE_DB_CA}:{})},max:2,connectionTimeoutMillis:4000,statement_timeout:4000,query_timeout:5000});
  try {
    const r=await pool.query('select current_user as username');requireThat(r.rows[0]?.username==='zeus_bridge_runtime','database_identity_denied');
    return buildRuntime({pool,env});
  } catch(e) { await pool.end(); throw e; }
}
export default { async fetch(request) {
  try { handlerPromise??=initialize(); return await (await handlerPromise)(request); }
  catch { handlerPromise=undefined; return Response.json({error:'pilot_not_ready'},{status:503,headers:{'Cache-Control':'no-store'}}); }
} };
