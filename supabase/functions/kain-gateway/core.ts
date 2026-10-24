// Kain-gatewayns kärna (149): ren logik, utan I/O, testbar under både Deno
// och Node. Servern i index.ts är bara ett tunt lager över dessa funktioner.
//
// Säkerhetsregler som hålls här:
//   * token aldrig i URL (frågesträng nekas alltid; machine-to-machine)
//   * token aldrig i svar eller loggar; endast SHA-256-jämförelse med
//     konstant tid efter uppslag i kain_tokens
//   * inga CORS-headers: anropet är server-till-server
//   * storlekar dubbelkollas här även om databasen också spärrar
//   * databasfel som inte börjar med 'kain_spärr:' blir generiska
//     ('internt_fel') så inget internt läcker

export const CONTRACT_VERSION = 2;

export const GRANSER = {
  payload_bytes: 65536,
  result_bytes: 262144,
  error_tecken: 2000,
  data_bytes: 16384,
  lease_sekunder: [60, 3600] as const,
  backoff_sekunder: [0, 3600] as const,
} as const;

export type Action = "claim" | "heartbeat" | "run" | "complete" | "release" | "progress";

export const ACTIONS: readonly Action[] = ["claim", "heartbeat", "run", "complete", "release", "progress"];

export interface KainRequest {
  contract_version: number;
  instance: string;
  action: Action;
  job_id?: string;
  fence?: number;
  lease_seconds?: number;
  status?: "completed" | "failed";
  result?: unknown;
  error?: string;
  data?: unknown;
  tokens_in?: number;
  tokens_out?: number;
  cost_sek?: number;
  reason?: string;
  backoff_seconds?: number;
}

export interface KainFel {
  kod: "ogiltigt_anrop" | "obehorig" | "sparr" | "for_stort" | "internt_fel";
  meddelande: string;
}

// Databasens kain_uppdrag-rad innehåller även interna driftfält. De får aldrig
// lämna gatewayns claim-gräns: pollerns envelope är ett separat, explicit
// kontrakt och nekar med rätta alla okända fält.
export const CLAIM_JOB_FIELDS = [
  "id", "workspace_id", "agent_profile", "payload", "status", "attempts",
  "max_attempts", "lease_until", "priority", "run_after", "fence",
] as const;

export function projekteraClaimJobb(resultat: unknown): Record<string, unknown> | null {
  if (!Array.isArray(resultat)) throw new Error("claim-svar har fel format");
  if (resultat.length === 0) return null;
  if (resultat.length !== 1) throw new Error("claim-svar innehåller flera rader");
  const rad = resultat[0];
  if (typeof rad !== "object" || rad === null || Array.isArray(rad)) {
    throw new Error("claim-raden har fel format");
  }
  const kalla = rad as Record<string, unknown>;
  const jobb: Record<string, unknown> = {};
  for (const falt of CLAIM_JOB_FIELDS) {
    if (Object.hasOwn(kalla, falt)) jobb[falt] = kalla[falt];
  }
  return jobb;
}

export const json = (status: number, body: unknown): Response =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export const lyckat = (resultat: unknown): Response =>
  json(200, { contract_version: CONTRACT_VERSION, resultat });

export const felSvar = (status: number, kod: KainFel["kod"], meddelande: string): Response =>
  json(status, { contract_version: CONTRACT_VERSION, fel: { kod, meddelande } });

// Tokenformatet provisioneras av ägaren: 'zkain_' + 64 hex (32 slumpbytes).
export const TOKEN_FORMAT = /^zkain_[0-9a-f]{64}$/;

const UUID_FORMAT = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const INSTANCE_FORMAT = /^[a-zA-Z0-9._-]{1,64}$/;

export function validateRequest(body: unknown): string[] {
  const fel: string[] = [];
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return ["anropet måste vara ett JSON-objekt"];
  }
  const b = body as Record<string, unknown>;
  const tillatna = new Set([
    "contract_version", "instance", "action", "job_id", "fence", "lease_seconds", "status",
    "result", "error", "data", "tokens_in", "tokens_out", "cost_sek", "reason", "backoff_seconds",
  ]);
  for (const nyckel of Object.keys(b)) {
    if (!tillatna.has(nyckel)) fel.push(`okänd nyckel: ${nyckel}`);
  }
  if (b.contract_version !== CONTRACT_VERSION) fel.push("contract_version måste vara 2");
  if (typeof b.instance !== "string" || !INSTANCE_FORMAT.test(b.instance)) fel.push("instance saknas eller har fel format");
  if (typeof b.action !== "string" || !ACTIONS.includes(b.action as Action)) {
    fel.push("okänd action");
    return fel;
  }
  const action = b.action as Action;
  const behover = (falt: string, villkor = true) => {
    if (villkor && b[falt] === undefined) fel.push(`saknas: ${falt}`);
  };
  if (b.job_id !== undefined && (typeof b.job_id !== "string" || !UUID_FORMAT.test(b.job_id))) {
    fel.push("job_id har fel format");
  }
  const heltal = (v: unknown): v is number => typeof v === "number" && Number.isInteger(v);
  if (b.fence !== undefined && (
    !heltal(b.fence) || b.fence < 1 || b.fence > Number.MAX_SAFE_INTEGER
  )) {
    fel.push("fence måste vara ett säkert heltal >= 1");
  }
  const leaseLag = GRANSER.lease_sekunder[0];
  const leaseHog = GRANSER.lease_sekunder[1];
  if (b.lease_seconds !== undefined && (!heltal(b.lease_seconds) || b.lease_seconds < leaseLag || b.lease_seconds > leaseHog)) {
    fel.push(`lease_seconds måste vara ${leaseLag}–${leaseHog}`);
  }
  const backoffLag = GRANSER.backoff_sekunder[0];
  const backoffHog = GRANSER.backoff_sekunder[1];
  if (b.backoff_seconds !== undefined && (!heltal(b.backoff_seconds) || b.backoff_seconds < backoffLag || b.backoff_seconds > backoffHog)) {
    fel.push(`backoff_seconds måste vara ${backoffLag}–${backoffHog}`);
  }
  if (b.status !== undefined && b.status !== "completed" && b.status !== "failed") fel.push("status måste vara completed|failed");
  if (b.error !== undefined && (typeof b.error !== "string" || b.error.length > GRANSER.error_tecken)) {
    fel.push(`error max ${GRANSER.error_tecken} tecken`);
  }
  if (b.reason !== undefined && (typeof b.reason !== "string" || b.reason.length > 500)) fel.push("reason max 500 tecken");
  for (const namn of ["tokens_in", "tokens_out"] as const) {
    const varde = b[namn];
    if (varde !== undefined && (!heltal(varde) || varde < 0)) fel.push(`${namn} måste vara ett heltal >= 0`);
  }
  if (b.cost_sek !== undefined && (typeof b.cost_sek !== "number" || !(b.cost_sek >= 0))) fel.push("cost_sek måste vara >= 0");
  if (b.result !== undefined && (typeof b.result !== "object" || b.result === null)) fel.push("result måste vara ett objekt");
  if (b.data !== undefined && (typeof b.data !== "object" || b.data === null)) fel.push("data måste vara ett objekt");

  if (b.result !== undefined && byteStorlek(b.result) > GRANSER.result_bytes) fel.push("result överstiger 256 KiB");
  if (b.data !== undefined && byteStorlek(b.data) > GRANSER.data_bytes) fel.push("data överstiger 16 KiB");

  behover("job_id", action !== "claim");
  behover("fence", action !== "claim");
  behover("status", action === "complete");
  return fel;
}

export function byteStorlek(varde: unknown): number {
  return new TextEncoder().encode(JSON.stringify(varde)).length;
}

// Extraherar bearer-token från Authorization-headern. Aldrig från URL.
export function bearerToken(header: string | null): string | null {
  if (!header) return null;
  const match = /^Bearer ([A-Za-z0-9._~-]+)$/.exec(header);
  return match ? match[1] : null;
}

// SHA-256 hex (Web Crypto, finns i både Deno och modern Node).
export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Konstant tidsjämförelse av två hexsträngar (samma längd krävs).
export function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let skillnad = 0;
  for (let i = 0; i < a.length; i++) {
    skillnad |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return skillnad === 0;
}

// Verifierar presenterad token mot kontrollplanets register (service_role).
// Returnerar token-radens id vid lyckat utfall, null annars. Loggar eller
// returnerar aldrig hashen.
export async function verifieraToken(
  presenterad: string,
  hamta: (hash: string) => Promise<{ id: string; token_sha256: string } | null>,
): Promise<{ id: string } | null> {
  if (!TOKEN_FORMAT.test(presenterad)) return null;
  const hash = await sha256Hex(presenterad);
  const rad = await hamta(hash);
  if (!rad) return null;
  return timingSafeEqualHex(hash, rad.token_sha256) ? { id: rad.id } : null;
}

// Döljer hemligheter innan något skrivs i logg eller felsvar.
const RENSA_MONSTER: RegExp[] = [
  /sk-[a-zA-Z0-9_-]{8,}/g,
  /gh[pousr]_[a-zA-Z0-9]{10,}/g,
  /ya29\.[a-zA-Z0-9._-]+/g,
  /-----BEGIN [A-Z ]*PRIVATE KEY-----/g,
  /zkain_[0-9a-f]{64}/g,
  /Bearer\s+[A-Za-z0-9._~-]{10,}/g,
];

export function redactSecrets(text: string): string {
  let ut = text;
  for (const monster of RENSA_MONSTER) {
    ut = ut.replace(monster, "[REDAKT]");
  }
  return ut;
}

// Översätter databasfel till säkra felsvar. Bara våra egna 'kain_spärr:'
// meddelanden får passera (de konstrueras utan indata); allt annat blir
// generiskt så att Postgres- eller nätverksdetaljer aldrig läcker.
export function oversattFel(err: unknown): KainFel {
  const meddelande = err instanceof Error ? err.message : String(err);
  if (meddelande.startsWith("kain_spärr:")) {
    return { kod: "sparr", meddelande: redactSecrets(meddelande.slice("kain_spärr:".length).trim()) };
  }
  if (/oversize|too large|exceeds|payload|resultat|432|413/i.test(meddelande)) {
    return { kod: "for_stort", meddelande: "payload eller resultat överstiger gränsen" };
  }
  return { kod: "internt_fel", meddelande: "internt fel" };
}

// Bygger RPC-anropets parametrar per action. Bara tillåtna fält följer med.
export function rpcFor(action: Action, body: KainRequest, tokenId: string): { rpc: string; params: Record<string, unknown> } {
  const params: Record<string, unknown> = { p_token: tokenId, p_instance: body.instance, p_fence: body.fence };
  switch (action) {
    case "claim":
      return { rpc: "kain_claim", params: { p_token: tokenId, p_instance: body.instance, p_lease_seconds: body.lease_seconds ?? 300 } };
    case "heartbeat":
      return { rpc: "kain_heartbeat", params: { ...params, p_uppdrag_id: body.job_id, p_lease_seconds: body.lease_seconds ?? 300 } };
    case "run":
      return { rpc: "kain_kor", params: { ...params, p_uppdrag_id: body.job_id } };
    case "complete":
      return {
        rpc: "kain_slutfor",
        params: {
          ...params, p_uppdrag_id: body.job_id, p_status: body.status,
          p_result: body.status === "completed" ? (body.result ?? null) : null,
          p_error: body.status === "failed" ? (body.error ?? null) : null,
          p_tokens_in: body.tokens_in ?? 0, p_tokens_out: body.tokens_out ?? 0,
          p_cost_sek: body.cost_sek ?? null,
        },
      };
    case "release":
      return {
        rpc: "kain_frigor",
        params: { ...params, p_uppdrag_id: body.job_id, p_anledning: body.reason ?? null, p_backoff_seconds: body.backoff_seconds ?? 120 },
      };
    case "progress":
      return { rpc: "kain_framsteg", params: { ...params, p_uppdrag_id: body.job_id, p_data: body.data ?? {}, p_cost_sek: body.cost_sek ?? null } };
  }
}
