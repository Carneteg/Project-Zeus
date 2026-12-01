/* Only configured OAuth client identities and fixed public HTTPS destinations. */
import { createPublicKey, verify, createHmac, randomBytes, createCipheriv, createDecipheriv, timingSafeEqual } from 'node:crypto';
import { lookup } from 'node:dns/promises';
import https from 'node:https';
import { isIP } from 'node:net';
import { Denied, PROJECT, requireThat } from './core.mjs';
import { exactScopes } from './consent-model.mjs';

const decode = s => Buffer.from(s, 'base64url');
const parse = s => JSON.parse(decode(s).toString('utf8'));
export function makeAuthenticator({ issuer, audience, ownerSub, clients, scopes = {chatgpt:'openid',claude:'openid'}, getKeys, clock = () => Date.now() }) {
  requireThat(typeof issuer === 'string' && issuer.startsWith('https://') && typeof audience === 'string' && audience.startsWith('https://') && ownerSub && clients?.chatgpt && clients?.claude && clients.chatgpt !== clients.claude, 'auth_config_missing');
  const expectedScopes=Object.fromEntries(['chatgpt','claude'].map(r=>[r,exactScopes(scopes[r]).join(' ')]));
  return async authorization => {
    try {
      requireThat(typeof authorization === 'string' && authorization.startsWith('Bearer ') && authorization.length <= 8192, 'unauthorized');
      const parts = authorization.slice(7).split('.'); requireThat(parts.length === 3 && parts.every(p => /^[A-Za-z0-9_-]+$/.test(p)), 'unauthorized');
      const header = parse(parts[0]), payload = parse(parts[1]);
      requireThat(['RS256', 'ES256'].includes(header.alg) && typeof header.kid === 'string' && !header.crit && !header.jku && !header.jwk, 'unauthorized');
      const jwks = await getKeys(); const candidates = jwks.keys.filter(k => k.kid === header.kid && (!k.alg || k.alg === header.alg) && (!k.use || k.use === 'sig') && (header.alg === 'RS256' ? k.kty === 'RSA' : k.kty === 'EC' && k.crv === 'P-256'));
      requireThat(candidates.length === 1, 'unauthorized');
      const key = createPublicKey({ key: candidates[0], format: 'jwk' });
      requireThat(verify('sha256', Buffer.from(parts[0] + '.' + parts[1]), { key, ...(header.alg === 'ES256' ? { dsaEncoding: 'ieee-p1363' } : {}) }, decode(parts[2])), 'unauthorized');
      const now = Math.floor(clock() / 1000);
      const audiences = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
      requireThat(payload.iss === issuer && audiences.length===1 && audiences[0]===audience && payload.sub === ownerSub && payload.role === 'authenticated' && payload.zeus_pilot === PROJECT && typeof payload.session_id==='string' && /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(payload.session_id) && Number.isInteger(payload.exp) && payload.exp > now && (!Object.hasOwn(payload, 'nbf') || Number.isInteger(payload.nbf) && payload.nbf <= now), 'unauthorized');
      const roles = Object.keys(clients).filter(r => clients[r] === payload.client_id);
      requireThat(roles.length === 1 && ['chatgpt', 'claude'].includes(roles[0]), 'unauthorized');
      requireThat(exactScopes(payload.scope).join(' ')===expectedScopes[roles[0]],'unauthorized');
      return { role: roles[0], id: `${payload.sub}:${payload.client_id}`, userId:payload.sub,clientId:payload.client_id,sessionId:payload.session_id,expiresAt:payload.exp*1000 };
    } catch { throw new Denied('unauthorized'); }
  };
}
export function decodeWebhookSecret(secret) {
  requireThat(typeof secret === 'string' && /^whsec_[A-Za-z0-9+/]+={0,2}$/.test(secret), 'invalid_signing_secret');
  const raw = Buffer.from(secret.slice(6), 'base64');
  requireThat(raw.length >= 24 && raw.length <= 64 && raw.toString('base64').replace(/=+$/, '') === secret.slice(6).replace(/=+$/, ''), 'invalid_signing_secret');
  return raw;
}
export function makeSecretBox(key) {
  requireThat(Buffer.isBuffer(key) && key.length === 32, 'encryption_config_missing');
  return {
    seal(secret) { const iv = randomBytes(12), c = createCipheriv('aes-256-gcm', key, iv); const encrypted = Buffer.concat([c.update(secret, 'utf8'), c.final()]); return [iv, encrypted, c.getAuthTag()].map(b => b.toString('base64url')).join('.'); },
    open(value) { const [iv, data, tag] = value.split('.').map(decode); const d = createDecipheriv('aes-256-gcm', key, iv); d.setAuthTag(tag); return Buffer.concat([d.update(data), d.final()]).toString('utf8'); },
  };
}
export function publicIPv4(address) {
  if (isIP(address) !== 4) return false;
  const [a, b, c] = address.split('.').map(Number);
  return a !== 0 && a !== 10 && a !== 127 && a < 224 && !(a === 100 && b >= 64 && b <= 127) && !(a === 169 && b === 254) && !(a === 172 && b >= 16 && b <= 31) && !(a === 192 && (b === 168 || b === 0 || b === 88 && c === 99)) && !(a === 198 && (b === 18 || b === 19 || b === 51)) && !(a === 203 && b === 0 && c === 113);
}
export function checkedUrl(raw, allowedHosts) {
  requireThat(typeof raw === 'string' && raw.length <= 2048, 'callback_denied');
  let url; try { url = new URL(raw); } catch { throw new Denied('callback_denied'); }
  requireThat(url.protocol === 'https:' && (!url.port || url.port === '443') && !url.username && !url.password && !url.hash && !isIP(url.hostname) && allowedHosts.has(url.hostname), 'callback_denied');
  return url;
}
// Match the official callback requirement: resolve once, reject private answers,
// pin the selected address for the HTTPS connection while preserving hostname TLS.
export async function httpsPost(raw, hosts, body, headers, { resolve = lookup, request = https.request } = {}) {
  const url = checkedUrl(raw, hosts); let timer;
  const addresses = await Promise.race([resolve(url.hostname,{family:4,all:true}),new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Denied('dns_timeout')),3000);})]).finally(()=>clearTimeout(timer));
  requireThat(addresses.length > 0 && addresses.every(x => publicIPv4(x.address)), 'callback_address_denied');
  const address = addresses[0].address;
  return new Promise((resolveResponse, reject) => {
    const req = request(url, { method: 'POST', family: 4, servername: url.hostname, rejectUnauthorized: true, headers: { ...headers, 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) }, lookup: (_host, options, done) => options.all ? done(null, [{address, family: 4}]) : done(null, address, 4) }, res => {
      const chunks = []; let size = 0;
      res.on('data', chunk => { size += chunk.length; if (size > 8192) res.destroy(new Error('response_limit')); else chunks.push(chunk); });
      res.on('error', reject); res.on('end', () => resolveResponse({ status: res.statusCode, text: Buffer.concat(chunks).toString('utf8') }));
    });
    const timer = setTimeout(() => req.destroy(new Error('delivery_timeout')), 6000);
    req.on('close', () => clearTimeout(timer)); req.on('error', reject); req.end(body);
  });
}
export function webhookHeaders(secret, id, timestamp, body, subscriptionId) {
  const signature = createHmac('sha256', decodeWebhookSecret(secret)).update(`${id}.${timestamp}.${body}`).digest('base64');
  return { 'webhook-id': id, 'webhook-timestamp': String(timestamp), 'webhook-signature': `v1,${signature}`, 'X-MCP-Subscription-Id': subscriptionId };
}
export async function verifyCallback({ post, hosts, url, secret, subscriptionId, clock = () => Date.now() }) {
  const challenge = randomBytes(24).toString('base64url'), id = `verify_${randomBytes(12).toString('hex')}`;
  const body = JSON.stringify({ type: 'verification', challenge });
  const res = await post(url, hosts, body, webhookHeaders(secret, id, Math.floor(clock() / 1000), body, subscriptionId));
  requireThat(res.status >= 200 && res.status < 300, 'callback_verification_failed');
  let echoed; try { echoed = JSON.parse(res.text).challenge; } catch { throw new Denied('callback_verification_failed'); }
  requireThat(typeof echoed === 'string' && Buffer.byteLength(echoed) === Buffer.byteLength(challenge) && timingSafeEqual(Buffer.from(echoed), Buffer.from(challenge)), 'callback_verification_failed');
}
