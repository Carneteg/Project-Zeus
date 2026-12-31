// Objective routing. Registration/order is never capability or a score.
import { estimateCostSek, type Price, type Route } from './core.ts';

export const SELECTION_VERSION = 'objective-routing-2';
export const CAPABILITY_MAX_AGE_MS = 24 * 60 * 60 * 1000;
/** Hur länge ett okvitterat fel håller modellen utanför (Tobias 2026-11-13-regeln).
 *  Efter fönstret klingar felet av: modellen blir åter valbar (som obekräftad eller
 *  med äldre kvitto). Störningen syns fortfarande i historiken. Cursor-kö 2026-11-25. */
export const UNACKNOWLEDGED_HOLD_MS = 60 * 60 * 1000;
export type Receipt = {
  id: string; provider: string; model: string; workspace_id: string; klass: string;
  status: string; created_at: string; tokens_out: number | null;
  kostnad_sek: number | string | null; godkand: boolean | null; fel?: string | null; task_id?: string | null;
};
/** Felet för en styrflagga (index.ts: governance_escalation), ett underkänt strukturerat svar (core.ts) eller ett
 *  avböjt svar från planeringsmodellen (index.ts: stop_reason refusal). */
export const INNEHALLSOMDOME = /^governance_escalation: |: ogiltigt strukturerat svar: |: modellen avböjde /;
/** Tak för innehållsomdömen: en modell med minst INNEHALL_TAK omdömen (styrflagga eller underkänt format) inom
 *  INNEHALL_FONSTER_MS i samma arbetsyta och klass spärras i den klassen tills de äldsta klingat av ur fönstret.
 *  Bara textklasser (inte STYRFLAGGA_ESKALERAR) och aldrig en låst väg (Evidence.last).
 *  Räknas på loggläsningen i evidence() (de senaste 100 klar/fel-raderna för arbetsyta, klass och modell): har
 *  modellen fler än 100 sådana anrop inom fönstret räknas bara omdömena bland de 100 senaste. */
export const INNEHALL_TAK = 3;
export const INNEHALL_FONSTER_MS = 24 * 60 * 60 * 1000;
export const INNEHALL_TAK_REASON = 'innehallsomdomen_over_tak';
/** Klasser där en styrflagga eskalerar direkt (409) i stället för att pröva nästa kandidat: en granskares eller
 *  kodares flagga får aldrig ersättas av en annan modells godkännande (tyst godkännande). Övriga klasser är text. */
export const STYRFLAGGA_ESKALERAR = ['granska', 'koda-liten', 'koda-stor'];
export function styrflaggaEskalerar(klass: string): boolean { return STYRFLAGGA_ESKALERAR.includes(klass); }
export type Evidence = { history: Receipt[]; active: number; blocker: string | null; capability_not_before?: string;
  /** 293: the provbank workspace's own short model lock points at this route. A benchmark call there is
   * itself how capability is established, so a missing receipt is not a blocker. Nothing else is relaxed. */
  provbank?: boolean;
  /** Vägen är låst (byggorder, utredning, kontrollprov eller arbetsytans lås): innehållstaket gäller aldrig då. */
  last?: boolean;
  /** Uppdraget som modellen väljs för; ett innehållsomdöme i just det uppdraget spärrar modellen där. */
  task_id?: string | null;
  /** Anropet är låst till en enda familj (las_familjer): anroparen har redan valt granskare. */
  enfamilj?: boolean };
export type Assessment = {
  provider: string; model: string; eligible: boolean; reason: string;
  receipt_id: string | null; receipt_at: string | null; approved: number; rejected: number;
  acceptance_probability: number | null; expected_cost_sek: number | null;
  active: number; topp: boolean;
};
/** Keep PostgreSQL's microseconds: Date.parse alone would merge two key epochs
 * within the same millisecond and accept a receipt from the previous key. */
export function timestampMicros(value: unknown): bigint | null {
  if(typeof value !== 'string') return null;
  const m=/^(\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d)(?:\.(\d{1,6}))?(Z|[+-]\d\d(?::?\d\d)?)$/.exec(value);
  if(!m)return null;
  let zone=m[3];
  if(zone.length===3)zone+=':00';else if(zone.length===5&&zone!=="Z")zone=zone.slice(0,3)+':'+zone.slice(3);
  const ms=Date.parse(m[1].replace(' ','T')+zone);
  return Number.isFinite(ms)?BigInt(ms)*1000n+BigInt((m[2]??'').padEnd(6,'0')):null;
}
export function freshCapability(timestamp:unknown,now:Date):boolean {
  const t=timestampMicros(timestamp),n=Number.isFinite(now.getTime())?BigInt(now.getTime())*1000n:null;
  return t!==null&&n!==null&&t<=n&&n-t<BigInt(CAPABILITY_MAX_AGE_MS)*1000n;
}

const amount = (x: unknown): number | null => {
  if (!(typeof x === 'number' || typeof x === 'string' && /^\d+(\.\d+)?$/.test(x))) return null;
  const n = Number(x); return Number.isFinite(n) && n >= 0 ? n : null;
};
const identity = (r: Pick<Route, 'provider' | 'model'>) => JSON.stringify([r.provider,r.model]);

/** Evidence belongs to this workspace, model and class. A completed API call
 * proves transport/capability, not an accepted delivery. Quality uses only
 * explicit godkand observations. A uniform Beta(1,1) prior keeps unknown
 * quality visible and treats every provider equally. Cost is an estimate for
 * THIS request, divided by the estimated probability of acceptance. */
export function assess(route: Route, price: Price | undefined, evidence: Evidence,
  request: Record<string, unknown>, workspaceId: string, klass: string, now: Date): Assessment {
  const a: Assessment = { provider:route.provider, model:route.model, eligible:false,
    reason:evidence.blocker ?? '', receipt_id:null, receipt_at:null, approved:0, rejected:0,
    acceptance_probability:null, expected_cost_sek:null, active:evidence.active, topp:route.topp === true };
  if (a.reason) return a;
  if (!price || price.aktiv !== true || price.provider !== route.provider || price.model !== route.model ||
    amount(price.sek_per_mtok_in) === null || amount(price.sek_per_mtok_out) === null) {
    a.reason='active_price_missing'; return a;
  }
  if (!Number.isSafeInteger(evidence.active) || evidence.active < 0) { a.reason='load_unknown'; return a; }
  const keyEpoch=evidence.capability_not_before===undefined?null:timestampMicros(evidence.capability_not_before);
  if(evidence.capability_not_before!==undefined&&keyEpoch===null){a.reason='key_epoch_unknown';return a;}
  const nowMicros=Number.isFinite(now.getTime())?BigInt(now.getTime())*1000n:null;
  const history = evidence.history.filter(r => r.workspace_id === workspaceId && r.klass === klass &&
    r.provider === route.provider && r.model === route.model && timestampMicros(r.created_at)!==null &&
    nowMicros!==null && timestampMicros(r.created_at)!<=nowMicros);
  const receipt = history.filter(r => r.status === 'klar' && amount(r.kostnad_sek) !== null &&
    Number.isSafeInteger(r.tokens_out) && Number(r.tokens_out) > 0 && freshCapability(r.created_at,now) &&
    (keyEpoch===null || timestampMicros(r.created_at)!>=keyEpoch))
    .sort((a,b)=>Date.parse(b.created_at)-Date.parse(a.created_at))[0];
  // Tobias 2026-11-13: en modell som har fått arbete och inte kvitterat det (senaste anropet inom fönstret, under
  // gällande nyckel, föll och inget klart har kommit efter) får inget mer arbete; det är en driftstörning som ska
  // synas och felsökas, inte köas. Gäller också när ett äldre kvitto finns (Codex/Qodo/Gemini på #785). Ett anrop
  // som aldrig nådde leverantören (fel '…_before_transport', 0 kr) är inte modellens fel och räknas inte.
  // Provbänkens eget lås undantas: där är ett fallerat prov ett mätresultat, inte en störning.
  // 2026-11-25 (cursor-vaxel-kvittering): efter UNACKNOWLEDGED_HOLD_MS klingar felet av så familjen
  // inte stängs ute permanent (mistral-small / gpt-6-luna ≈120 hopp/dygn). Klar efter fel = kvittering
  // som tidigare; lyckat kontrollprov som skriver klar kvitterar också.
  // G0-körning 2 (2026-12-02): en styrflagga ([GOVERNANCE_FLAG], fel governance_escalation) eller ett underkänt
  // strukturerat svar är modellens omdöme om innehållet, ingen driftstörning: det spärrar inte modellen för andra
  // uppdrag. Inom samma uppdrag räknas det (så att nästa försök där går till en annan modell).
  // Undantag 2026-12-25: en granskning låst till en enda familj kan inte gå till en annan. Där får granskaren svara igen
  // efter sin styrflagga; annars stod delen still en timme. Projektgranskningen (cloud/projektpr.py granska_typat) kräver då
  // flaggan som fynd. Gäller alla granska-anrop låsta till en familj, även rådslag och förslagsprov. 472 har redan sparat
  // flaggan som ett ärende.
  const egenFlagga=(r: Receipt)=>klass==='granska'&&evidence.enfamilj===true&&/^governance_escalation: /.test(r.fel??'');
  const omdome=(r: Receipt)=>r.status==='fel'&&typeof r.fel==='string'&&INNEHALLSOMDOME.test(r.fel)&&
    (egenFlagga(r)||!(evidence.task_id!=null&&r.task_id===evidence.task_id));
  // Taket: omdömen räknas oavsett uppdrag och nyckel (de gäller innehållet, inte anslutningen). Provbänken undantas
  // som ovan (där är ett underkänt svar ett mätresultat). Taket gäller bara textklasser: i STYRFLAGGA_ESKALERAR
  // eskalerar flaggan redan direkt, och en tyst spärr där kunde lägga en byggorder och dess syskon i upp till ett
  // dygn utan ärende. Av samma skäl gäller det aldrig en låst väg (byggorder, utredning, kontrollprov, lås).
  const fonsterStart=nowMicros===null?null:nowMicros-BigInt(INNEHALL_FONSTER_MS)*1000n;
  const omdomen=history.filter(r=>r.status==='fel'&&typeof r.fel==='string'&&INNEHALLSOMDOME.test(r.fel)&&
    fonsterStart!==null&&timestampMicros(r.created_at)!>fonsterStart).length;
  if (omdomen>=INNEHALL_TAK && evidence.provbank !== true && evidence.last !== true && !styrflaggaEskalerar(klass)) { a.reason=INNEHALL_TAK_REASON; return a; }
  const latest=history.filter(r=>['klar','fel'].includes(r.status)&&freshCapability(r.created_at,now)&&
    (keyEpoch===null||timestampMicros(r.created_at)!>=keyEpoch)&&
    !(r.status==='fel'&&typeof r.fel==='string'&&/_before_transport$/.test(r.fel))&&!omdome(r))
    .sort((x,y)=>Number(timestampMicros(y.created_at)!-timestampMicros(x.created_at)!))[0];
  if (latest && latest.status==='fel' && evidence.provbank !== true) {
    const felAt=timestampMicros(latest.created_at)!;
    const holdEnd=felAt+BigInt(UNACKNOWLEDGED_HOLD_MS)*1000n;
    if (nowMicros!==null && nowMicros<holdEnd) { a.reason=UNACKNOWLEDGED_REASON; return a; }
    // Avklingat: fortsätt; äldre kvitto eller UNVERIFIED kan åter göra den valbar.
  }
  if (receipt) { a.receipt_id=receipt.id; a.receipt_at=receipt.created_at; }
  a.approved=history.filter(r=>r.godkand === true && r.status === 'klar').length;
  a.rejected=history.filter(r=>r.godkand === false && ['klar','fel'].includes(r.status)).length;
  a.acceptance_probability=(a.approved+1)/(a.approved+a.rejected+2);
  const reservation=estimateCostSek(request,Number(request.max_tokens),price);
  const expected=reservation/a.acceptance_probability;
  if (!Number.isFinite(expected) || expected <= 0) { a.reason='cost_unknown'; return a; }
  a.expected_cost_sek=expected;
  a.eligible=true; a.reason=receipt ? 'eligible' : evidence.provbank === true ? PROVBANK_REASON : UNVERIFIED_REASON; return a;
}
export const PROVBANK_REASON = 'provbank_without_receipt';
/** Inget färskt kvitto och inget fel inom fönstret: valbar efter de verifierade. */
export const UNVERIFIED_REASON = 'unverified_first_call';
/** Senaste anropet inom fönstret föll och inget klart har kommit efter: inget mer arbete, visas som störning. */
export const UNACKNOWLEDGED_REASON = 'unacknowledged_recent_failure';

/** Neutral tie break rotates by logical operation, never provider name or list
 * position. This is not randomness used to promote an ineligible model. */
function tie(seed: string, route: Route): number {
  let n=2166136261;
  for (const ch of seed+identity(route)) n=Math.imul(n^ch.charCodeAt(0),16777619)>>>0;
  return n;
}
export function rank(candidates: {route: Route; assessment: Assessment}[], seed: string) {
  // Kritisk skriva (core.ts kritiskSkrivaToppar): toppvägarna har en fast plats och går före övriga kandidater i den
  // ordningen, också utan färskt kvitto; alla hinder i assess (nyckel, pris, last, ostörd senaste körning) gäller.
  const plats=(x: {route: Route})=>typeof x.route.kritiskPlats==="number"?x.route.kritiskPlats:Number.POSITIVE_INFINITY;
  const verified=(x: {route: Route; assessment: Assessment})=>Number(x.assessment.reason!==UNVERIFIED_REASON);
  // Verifierade först, också före en obekräftad toppmodell (Codex/Qodo på #785); toppen går först inom varje nivå.
  return candidates.filter(x=>x.assessment.eligible).sort((a,b)=>
    (plats(a)===plats(b)?0:plats(a)<plats(b)?-1:1) ||
    verified(b)-verified(a) ||
    Number(b.route.topp === true)-Number(a.route.topp === true) ||
    a.assessment.expected_cost_sek!-b.assessment.expected_cost_sek! ||
    a.assessment.active-b.assessment.active || tie(seed,a.route)-tie(seed,b.route) ||
    identity(a.route).localeCompare(identity(b.route)));
}

export type ReadDb = (path: string, init?: RequestInit) => Promise<unknown>;
/** Read a bounded, explicitly recorded quality sample per model. Load is read
 * separately so a busy model is not mistaken for idle when history is capped.
 * Any truncated active set or failed read makes that candidate ineligible. */
export async function evidence(db: ReadDb, route: Route, workspace: string, klass: string, taskId: string | null = null): Promise<Evidence> {
  const providerFilter=`provider=eq.${encodeURIComponent(route.provider)}&model=eq.${encodeURIComponent(route.model)}`;
  const filter=`workspace_id=eq.${encodeURIComponent(workspace)}&${providerFilter}`;
  try {
    const [history,active]=await Promise.all([
      db(`zeus_vaxel_log?${filter}&klass=eq.${encodeURIComponent(klass)}&select=id,provider,model,workspace_id,klass,status,created_at,tokens_out,kostnad_sek,godkand,fel,task_id&status=in.(klar,fel)&order=created_at.desc,id.desc&limit=100`),
      db(`zeus_vaxel_log?${providerFilter}&status=eq.reserverad&select=id&limit=1001`),
    ]);
    if (!Array.isArray(history) || !Array.isArray(active) || active.length>=1001) throw new Error('evidence_unknown');
    return {history:history as Receipt[],active:active.length,blocker:null,task_id:taskId};
  } catch { return {history:[],active:0,blocker:'evidence_read_failed'}; }
}

/** Driftens exekverare.tillfalliga_fel (042; värdet i zeus_installningar 2026-12-03, prövas med ~*). Ett 409 vars text
 *  matchar den får omförsök i varje uppdrag (042:s vakt), så skälen i ingenModellText får aldrig matcha. \m/\M i
 *  Postgres är ordgränser (\b här). */
export const DRIFT_TILLFALLIGA_FEL = new RegExp('timeout|timed out|overloaded|rate.?limit|\\b429\\b|\\b50[0234]\\b|' +
  '\\b529\\b|connection|temporar|tillfällig|econnreset|remotedisconnected|server disconnected|slutade svara', 'i');
/** Skälkoder i 409-texten. Bedömningens egna koder (agent_events, hoppade) ändras inte. */
const SKALKOD: Record<string,string> = {
  connection_unavailable: 'anslutning_ej_tillganglig',
  [UNACKNOWLEDGED_REASON]: 'tillfalligt_spärrad',
};
export function ingenModellSkal(reason: string): string {
  const kod = SKALKOD[reason] ?? (reason || 'okänt');
  return DRIFT_TILLFALLIGA_FEL.test(kod) ? 'skäl_utelämnat' : kod;
}
/** Växelns 409 ingen_modell efter modellvalet: varje kandidats faktiska skäl, kort (G0-körning 2, 2026-12-02: samma
 *  text om kvittoregeln visades när skälet var anslutning och format). */
export function ingenModellText(candidates: Pick<Assessment,'provider'|'model'|'reason'>[]): string {
  const skal=candidates.map(x=>`${x.provider}/${x.model}: ${ingenModellSkal(x.reason)}`).join('; ');
  const text=`ingen kandidat har förmåga, tillgänglighet och kostnad (${skal || 'inga kandidater'})`.slice(0,900);
  // Ett modellnamn som råkar matcha driftens mönster får inte heller ge omförsök: då utelämnas listan.
  return DRIFT_TILLFALLIGA_FEL.test(text) ? 'ingen kandidat har förmåga, tillgänglighet och kostnad' : text;
}
