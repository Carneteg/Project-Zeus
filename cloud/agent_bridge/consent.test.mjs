import test from 'node:test';
import assert from 'node:assert/strict';
import { registeredRedirect,checkConsent,checkReturn,exactScopes } from './consent-model.mjs';
const redirect='https://chatgpt.com/connector_platform_oauth_redirect',claude='https://claude.ai/api/mcp/auth_callback';
const config={owner:'owner',clients:[{role:'chatgpt',id:'a',redirect,scopes:['openid']},{role:'claude',id:'b',redirect:claude,scopes:['openid']}]};
const details={authorization_id:'id',client:{id:'a'},user:{id:'owner'},redirect_uri:redirect,scope:'openid'};
test('only exact provider callback, owner and requested pilot scopes',()=>{
 assert.equal(registeredRedirect(redirect,'chatgpt'),redirect);
 assert.equal(registeredRedirect(claude,'claude'),claude);
 for(const wrong of ['https://chatgpt.com.evil.example/connector_platform_oauth_redirect','https://chatgpt.com@evil.example/connector_platform_oauth_redirect','https://chatgpt.com/other','https://chatgpt.com/connector_platform_oauth_redirect?x=1'])assert.throws(()=>registeredRedirect(wrong,'chatgpt'));
 assert.equal(checkConsent(details,'id','owner',config).role,'chatgpt');
 for(const wrong of [{...details,scope:'openid email'},{...details,scope:'openid openid'},{...details,client:{id:'other'}},{...details,redirect_uri:claude},{...details,user:{id:'other'}},{...details,user:undefined},{redirect_url:redirect+'?code=x'}])assert.throws(()=>checkConsent(wrong,'id','owner',config));
 assert.throws(()=>checkConsent(details,'id','other',config));
});
test('explicit scope sets must be canonical, narrow and exactly matched',()=>{
 assert.deepEqual(exactScopes('profile openid email'),['email','openid','profile']);
 for(const wrong of ['','phone','openid openid','openid admin',undefined])assert.throws(()=>exactScopes(wrong));
 const scoped={...config,clients:[{...config.clients[0],scopes:exactScopes('openid email')},config.clients[1]]};
 assert.equal(checkConsent({...details,scope:'openid email'},'id','owner',scoped).role,'chatgpt');
 assert.throws(()=>checkConsent(details,'id','owner',scoped));
});
test('returns only to registered callback with OAuth result parameters',()=>{
 assert.equal(checkReturn(redirect+'?code=x&state=y',redirect),redirect+'?code=x&state=y');
 for(const wrong of [redirect+'?next=https://evil.example',redirect+'#token=x',claude+'?code=x','https://evil.example/connector_platform_oauth_redirect?code=x'])assert.throws(()=>checkReturn(wrong,redirect));
});
