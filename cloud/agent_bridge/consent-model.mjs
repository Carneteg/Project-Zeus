/* Browser-safe validation shared with test and consent configuration. */
const uuid=/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
function insist(ok){if(!ok)throw new Error('consent_denied');}
export function registeredRedirect(raw,role){const url=new URL(raw);insist(url.protocol==='https:'&&!url.username&&!url.password&&!url.port&&!url.search&&!url.hash);if(role==='chatgpt')insist(url.hostname==='chatgpt.com'&&(/^\/connector\/oauth\/[A-Za-z0-9_-]+$/.test(url.pathname)||url.pathname==='/connector_platform_oauth_redirect'));else insist(role==='claude'&&url.hostname==='claude.ai'&&url.pathname==='/api/mcp/auth_callback');return url.href;}
export function consentConfig(env,ref,resourceOrigin){
 const owner=env.ZEUS_BRIDGE_OWNER_SUB,clients=[{role:'chatgpt',id:env.ZEUS_BRIDGE_CHATGPT_CLIENT_ID,redirect:registeredRedirect(env.ZEUS_BRIDGE_CHATGPT_REDIRECT_URI,'chatgpt')},{role:'claude',id:env.ZEUS_BRIDGE_CLAUDE_CLIENT_ID,redirect:registeredRedirect(env.ZEUS_BRIDGE_CLAUDE_REDIRECT_URI,'claude')}];
 insist(uuid.test(owner??'')&&clients.every(c=>uuid.test(c.id??''))&&clients[0].id!==clients[1].id&&/^sb_publishable_[A-Za-z0-9_-]+$/.test(env.ZEUS_BRIDGE_PUBLISHABLE_KEY??''));
 return {owner,clients,supabaseUrl:`https://${ref}.supabase.co`,publishableKey:env.ZEUS_BRIDGE_PUBLISHABLE_KEY,resourceOrigin};
}
export function checkConsent(details,authorizationId,userId,config){
 insist(userId===config.owner&&details&&details.authorization_id===authorizationId);
 const client=config.clients.find(c=>c.id===details.client?.id);insist(client&&details.redirect_uri===client.redirect);
 const scopes=typeof details.scope==='string'?details.scope.trim().split(/\s+/).filter(Boolean):[];
 insist(scopes.length>0&&scopes.every(s=>['openid','offline_access'].includes(s)));
 return {role:client.role,redirect:client.redirect,scopes};
}
export function checkReturn(raw,expected){const a=new URL(raw),b=new URL(expected);insist(a.protocol==='https:'&&!a.username&&!a.password&&!a.hash&&a.origin===b.origin&&a.pathname===b.pathname&&[...a.searchParams.keys()].every(k=>['code','state','error','error_description','error_uri','iss'].includes(k)));return a.href;}
export function knownReturn(raw,config){for(const c of config.clients){try{return checkReturn(raw,c.redirect)}catch{}}throw new Error('consent_denied');}
