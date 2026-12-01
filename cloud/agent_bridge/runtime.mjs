/* Node cloud runtime assembly; no provider credentials in repository. */
import { PostgresRepository, requireThat } from './core.mjs';
import { makeAuthenticator, makeSecretBox } from './security.mjs';
import { makeHandler } from './server.mjs';
import { privateConfig } from './config.mjs';

export function buildRuntime({pool,env=process.env,fetcher=fetch}) {
  requireThat(env.ZEUS_BRIDGE_MODE==='isolated-preview','preview_only');
  const required=['ZEUS_BRIDGE_RESOURCE_URL','ZEUS_BRIDGE_AUTH_ISSUER','ZEUS_BRIDGE_OWNER_SUB','ZEUS_BRIDGE_CHATGPT_CLIENT_ID','ZEUS_BRIDGE_CLAUDE_CLIENT_ID','ZEUS_BRIDGE_CALLBACK_HOSTS','ZEUS_BRIDGE_ROUTINE_URL','ZEUS_BRIDGE_ROUTINE_TOKEN','ZEUS_BRIDGE_ENCRYPTION_KEY'];
  requireThat(required.every(k=>typeof env[k]==='string'&&env[k].length>0),'pilot_config_missing');
  const {issuer,resource}=privateConfig(env);
  const getKeys=async()=>{
    const r=await fetcher(`${issuer.href}/.well-known/jwks.json`,{redirect:'error',signal:AbortSignal.timeout(6000)});
    requireThat(r.ok,'jwks_unavailable');return await r.json();
  };
  const authenticate=makeAuthenticator({issuer:issuer.href,audience:resource.href,ownerSub:env.ZEUS_BRIDGE_OWNER_SUB,clients:{chatgpt:env.ZEUS_BRIDGE_CHATGPT_CLIENT_ID,claude:env.ZEUS_BRIDGE_CLAUDE_CLIENT_ID},scopes:{chatgpt:env.ZEUS_BRIDGE_CHATGPT_SCOPES??'openid',claude:env.ZEUS_BRIDGE_CLAUDE_SCOPES??'openid'},getKeys});
  const callbackHosts=new Set(env.ZEUS_BRIDGE_CALLBACK_HOSTS.split(',').map(s=>s.trim()).filter(Boolean));
  requireThat([...callbackHosts].every(h=>/^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$/.test(h)&&h.includes('.')),'callback_config_invalid');
  const repo=new PostgresRepository(pool);
  return makeHandler({repo,authenticate,checkAccess:id=>repo.access(id),checkRole:role=>repo.roleEnabled(role),secretBox:makeSecretBox(Buffer.from(env.ZEUS_BRIDGE_ENCRYPTION_KEY,'base64')),callbackHosts,routineUrl:env.ZEUS_BRIDGE_ROUTINE_URL,routineToken:env.ZEUS_BRIDGE_ROUTINE_TOKEN,resourceUrl:env.ZEUS_BRIDGE_RESOURCE_URL,issuer:issuer.href});
}
