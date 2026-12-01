import { requireThat } from './core.mjs';
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
export function publicConfig(env) {
  const ref=env.ZEUS_BRIDGE_PREVIEW_REF;
  requireThat(env.ZEUS_BRIDGE_MODE==='isolated-preview'&&/^[a-z]{20}$/.test(ref??'')&&ref!=='zxxxmxrhvhxpvgqebqhb','preview_only');
  const resource=new URL(env.ZEUS_BRIDGE_RESOURCE_URL),issuer=new URL(env.ZEUS_BRIDGE_AUTH_ISSUER);
  const clean=u=>u.protocol==='https:'&&!u.port&&!u.username&&!u.password&&!u.search&&!u.hash;
  requireThat(clean(resource)&&resource.pathname==='/api/mcp'&&clean(issuer)&&issuer.hostname===`${ref}.supabase.co`&&issuer.pathname==='/auth/v1','preview_resource_denied');
  return {ref,resource,issuer};
}
export function privateConfig(env) {
  const {ref,resource,issuer}=publicConfig(env),db=new URL(env.ZEUS_BRIDGE_DATABASE_URL);
  const direct=db.hostname===`db.${ref}.supabase.co`&&db.username==='zeus_bridge_runtime';
  const pooler=db.hostname.endsWith('.pooler.supabase.com')&&db.username===`zeus_bridge_runtime.${ref}`;
  requireThat(['postgres:','postgresql:'].includes(db.protocol)&&(direct||pooler)&&!db.search&&!db.hash&&['/postgres'].includes(db.pathname),'preview_database_denied');
  requireThat([env.ZEUS_BRIDGE_OWNER_SUB,env.ZEUS_BRIDGE_CHATGPT_CLIENT_ID,env.ZEUS_BRIDGE_CLAUDE_CLIENT_ID].every(x=>uuid.test(x??''))&&env.ZEUS_BRIDGE_CHATGPT_CLIENT_ID!==env.ZEUS_BRIDGE_CLAUDE_CLIENT_ID,'pilot_identity_config_denied');
  return {ref,resource,issuer,db};
}
