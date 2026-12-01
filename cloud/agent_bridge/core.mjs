/* Zeus #1238: bounded neutral pilot, no project/build/drift authority. */
import { randomUUID, createHash } from 'node:crypto';

export const PROJECT = 'zeus-1238-isolated';
export const EVENT = 'pilot.message';
export const ROLES = ['chatgpt', 'claude'];
export const MAX_TTL_MS = 60 * 60 * 1000;
export class Denied extends Error { constructor(code) { super(code); this.code = code; } }
export function requireThat(ok, code) { if (!ok) throw new Denied(code); }
export const nonceOk = value => typeof value === 'string' && /^[a-f0-9]{24}$/.test(value);
export function exact(value, keys) { return value && typeof value === 'object' && !Array.isArray(value) && Object.keys(value).length === keys.length && keys.every(k => Object.hasOwn(value, k)); }
export function freshState(now, ttl = MAX_TTL_MS) {
  requireThat(Number.isInteger(ttl) && ttl > 0 && ttl <= MAX_TTL_MS, 'invalid_ttl');
  return { project: PROJECT, expiresAt: now + ttl, messages: [], deliveries: [], subscription: null, subscriptionAttempts: 0, pendingVerification: null };
}
function live(state, now) { requireThat(state.project === PROJECT && now < state.expiresAt, 'pilot_expired'); }
function scope(args, keys) { requireThat(exact(args, ['project', ...keys]) && args.project === PROJECT, 'project_or_arguments_denied'); }
function recipient(role) { requireThat(ROLES.includes(role), 'identity_denied'); return role === 'chatgpt' ? 'claude' : 'chatgpt'; }
function activeSubscription(s, now) { return s.subscription?.enabled === true && now < s.subscription.expiresAt; }
function getReceived(state, role, id) { const m = state.messages.find(m => m.id === id && m.to === role); requireThat(m, 'message_denied'); return m; }
function createMessage(state, role, nonce, kind, parent, now, id) {
  requireThat(state.messages.length < 4, 'message_cap');
  const to = recipient(role);
  requireThat(activeSubscription(state, now), 'subscription_required');
  const m = { id, project: PROJECT, task: 1238, from: role, to, kind, nonce, text: `${kind === 'request' ? 'PILOT' : 'ACK'}:${nonce}`, correlationId: parent?.id ?? id, replyTo: parent?.id ?? null, createdAt: new Date(now).toISOString(), expiresAt: new Date(state.expiresAt).toISOString(), ackAt: null };
  const type = to === 'chatgpt' ? 'event' : 'routine';
  state.messages.push(m);
  state.deliveries.push({ id: m.id, type, status: 'pending', attempts: 0, subscriptionId: type === 'event' ? state.subscription.id : null });
  return structuredClone(m);
}
export function applyTool(state, role, name, args, now, id = randomUUID()) {
  live(state, now); recipient(role);
  if (name === 'receive') { scope(args, []); return state.messages.filter(m => m.to === role && m.ackAt === null); }
  if (name === 'status') { scope(args, ['nonce']); requireThat(nonceOk(args.nonce), 'invalid_nonce'); return state.messages.filter(m=>m.nonce===args.nonce&&(m.from===role||m.to===role)).map(m=>({message:m,delivery:state.deliveries.find(d=>d.id===m.id)})); }
  if (name === 'send') {
    scope(args, ['nonce']); requireThat(nonceOk(args.nonce), 'invalid_nonce');
    requireThat(!state.messages.some(m => (m.from === role && m.kind === 'request') || m.nonce === args.nonce), 'duplicate_or_origin_cap');
    return createMessage(state, role, args.nonce, 'request', null, now, id);
  }
  if (name === 'ack') {
    scope(args, ['id']); const m = getReceived(state, role, args.id);
    requireThat(m.ackAt === null, 'duplicate_ack'); m.ackAt = new Date(now).toISOString(); return structuredClone(m);
  }
  if (name === 'reply') {
    scope(args, ['id', 'nonce']); const m = getReceived(state, role, args.id);
    requireThat(m.kind === 'request' && m.ackAt && m.nonce === args.nonce, 'reply_denied');
    requireThat(!state.messages.some(x => x.replyTo === m.id), 'duplicate_reply');
    return createMessage(state, role, m.nonce, 'reply', m, now, id);
  }
  throw new Denied('unknown_tool');
}
export function subscriptionId(identity, callback) {
  return createHash('sha256').update(JSON.stringify([identity, EVENT, PROJECT, callback])).digest('hex');
}
export function installSubscription(state, role, spec, now) {
  live(state, now); requireThat(role === 'chatgpt', 'subscription_denied');
  requireThat(state.pendingVerification?.generation===spec.generation && state.pendingVerification.id===spec.id, 'verification_cancelled');
  requireThat(!activeSubscription(state,now)||state.subscription.id===spec.id,'one_subscription_only');
  state.pendingVerification=null;
  state.subscription = { ...spec, enabled: true, expiresAt: Math.min(spec.expiresAt, state.expiresAt, spec.identity.expiresAt) };
  return { id: spec.id, refreshBefore: new Date(state.subscription.expiresAt).toISOString(), cursor: null, truncated: false };
}
export function reserveVerification(state, role, id, generation, now) {
  live(state, now); requireThat(role === 'chatgpt' && (!activeSubscription(state,now) || state.subscription.id === id), 'subscription_denied');
  requireThat(Number.isInteger(state.subscriptionAttempts) && state.subscriptionAttempts < 3, 'verification_cap');
  state.subscriptionAttempts++; state.pendingVerification={id,generation};
}
export function removeSubscription(state, role, id, now) {
  live(state, now); requireThat(role === 'chatgpt', 'subscription_denied');
  if(state.pendingVerification?.id===id)state.pendingVerification=null;
  if (state.subscription?.id === id) {
    state.subscription = null;
    for (const d of state.deliveries) if (d.status === 'pending') d.status = 'cancelled';
  }
  return {};
}
export function claimDelivery(state, id, now) {
  live(state, now);
  const d = state.deliveries.find(x => x.id === id);
  if (!d || d.status !== 'pending') return null;
  if (!activeSubscription(state, now) || d.type === 'event' && state.subscription.id !== d.subscriptionId) { d.status = 'cancelled'; return null; }
  d.status = 'claimed'; d.attempts = 1; d.claimedAt = new Date(now).toISOString();
  return { delivery: structuredClone(d), message: structuredClone(state.messages.find(m => m.id === id)), subscription: structuredClone(state.subscription) };
}
// Irrevocable transport boundary: stop, refresh and expiry win until this CAS commits.
export function authorizeDispatch(state,id,generation,now) {
  const d=state.deliveries.find(x=>x.id===id);
  if(d?.status!=='claimed')return false;
  if(now>=state.expiresAt||!activeSubscription(state,now)||state.subscription.generation!==generation) {d.status='cancelled';return false;}
  d.status='dispatching';d.authorizedAt=new Date(now).toISOString();return true;
}
export function finishDelivery(state, id, status, now, receipt = null) {
  const d = state.deliveries.find(x => x.id === id);
  requireThat(['claimed','dispatching'].includes(d?.status) && ['accepted', 'failed', 'unknown','cancelled'].includes(status) && (!['accepted','failed'].includes(status)||d.status==='dispatching'), 'delivery_not_claimed');
  d.status = status; d.finishedAt = new Date(now).toISOString(); d.receipt = receipt;
}
export function receiptEvent(message) {
  return { eventId: message.id, name: EVENT, timestamp: message.createdAt, data: message, cursor: null };
}

// Repository contract: read supplies immutable state/version; CAS atomically commits once.
export async function change(repo, fn, maxAttempts = 2, deadline = Infinity, dispatchGate = null) {
  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    requireThat(Date.now()<deadline,'deadline_exceeded');
    const snapshot = await repo.read(); const state = structuredClone(snapshot.state);
    const result = fn(state); requireThat(Date.now()<deadline,'deadline_exceeded'); if (await repo.cas(snapshot.version, state, result===true?dispatchGate:null)) return result;
  }
  throw new Denied('concurrent_update');
}
export class MemoryRepository {
  constructor(state) { this.state = structuredClone(state); this.version = 0; }
  async read() { return { state: structuredClone(this.state), version: this.version }; }
  async cas(version, state) { if (version !== this.version) return false; this.state = structuredClone(state); this.version++; return true; }
}
export class PostgresRepository {
  constructor(pool) { this.pool = pool; }
  async read() {
    const r = await this.pool.query('select version, state from zeus_bridge_pilot.state where id = $1', [PROJECT]);
    requireThat(r.rowCount === 1, 'pilot_missing'); return r.rows[0];
  }
  async cas(version, state, gate=null) {
    const base='update zeus_bridge_pilot.state set state = $1::jsonb, version = version + 1 where id = $2 and version = $3';
    const args=[JSON.stringify(state), PROJECT, version];
    // The final CAS checks current access again in the same SQL statement as dispatch authorization.
    const guarded=' and zeus_bridge_pilot.allowed($4::uuid,$5::uuid,$6::uuid,$7) and zeus_bridge_pilot.role_enabled($8) and (state->>\'expiresAt\')::bigint > extract(epoch from clock_timestamp())*1000 and (state#>>\'{subscription,expiresAt}\')::bigint > extract(epoch from clock_timestamp())*1000';
    if(gate)args.push(gate.identity.userId,gate.identity.clientId,gate.identity.sessionId,gate.identity.role,gate.targetRole);
    const r = await this.pool.query(base+(gate?guarded:''),args);
    return r.rowCount === 1;
  }
  async access(identity) {
    const r=await this.pool.query('select zeus_bridge_pilot.allowed($1::uuid,$2::uuid,$3::uuid,$4) as ok',[identity.userId,identity.clientId,identity.sessionId,identity.role]);
    return r.rows[0]?.ok===true;
  }
  async roleEnabled(role) {const r=await this.pool.query('select zeus_bridge_pilot.role_enabled($1) as ok',[role]);return r.rows[0]?.ok===true;}
}
