// Marknadsdatans rena logik (117): inget nätverk, ingen databas. Testas i
// marknadsdata_test.ts.

export const GLASSER_API = "https://api.glasser.ai";

const SLUG = /^[a-z0-9][a-z0-9-]{1,39}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const PROVIDER = /^[a-z0-9][a-z0-9-]*$/;
const FALT = ["workspace", "task_id", "provider", "endpoint", "endpoint_version", "input", "idempotency_key"];

export type Kop = {
  workspace: string; task_id?: string | null; provider: string; endpoint: string;
  endpoint_version?: number | null; input?: Record<string, unknown>; idempotency_key: string;
};

/** Anropet från exekveraren; en tom lista betyder giltigt. */
export function validateRequest(body: unknown): string[] {
  const e: string[] = [];
  if (typeof body !== "object" || body === null || Array.isArray(body)) return ["anropet ska vara ett JSON-objekt"];
  const b = body as Record<string, unknown>;
  for (const k of Object.keys(b)) if (!FALT.includes(k)) e.push(`okänt fält: ${k}`);
  if (!(typeof b.workspace === "string" && SLUG.test(b.workspace))) e.push("ogiltig workspace");
  if (b.task_id != null && !(typeof b.task_id === "string" && UUID.test(b.task_id))) e.push("ogiltigt task_id");
  if (!(typeof b.provider === "string" && PROVIDER.test(b.provider) && b.provider.length <= 60)) e.push("ogiltig provider");
  if (!(typeof b.endpoint === "string" && /^\/.+$/.test(b.endpoint) && b.endpoint.length <= 200)) e.push("ogiltig endpoint");
  if (b.endpoint_version != null && !(Number.isInteger(b.endpoint_version) && (b.endpoint_version as number) > 0)) {
    e.push("ogiltig endpoint_version");
  }
  if (b.input !== undefined && (typeof b.input !== "object" || b.input === null || Array.isArray(b.input))) e.push("input ska vara ett objekt");
  if (!(typeof b.idempotency_key === "string" && b.idempotency_key.length >= 8 && b.idempotency_key.length <= 200)) {
    e.push("ogiltig idempotency_key");
  }
  return e;
}

/** USD som decimalsträng till miljondelar (Glasser anger högst 6 decimaler). */
export function usdMicro(v: unknown): number | null {
  if (typeof v !== "string" || !/^\d+(\.\d{1,6})?$/.test(v)) return null;
  const [hel, del = ""] = v.split(".");
  return Number(hel) * 1_000_000 + Number((del + "000000").slice(0, 6));
}

/** Det högsta ett köp kan kosta enligt inspektionens pris, i miljondelar USD,
 *  eller null om det inte går att avgöra. Utan tak köps ingenting. */
export function maxChargeMicro(price: unknown): number | null {
  const p = price as { rule?: Record<string, unknown>; charges?: Record<string, unknown> } | null;
  const r = p?.rule;
  if (!r || typeof r.type !== "string") return null;
  let max: number | null;
  if (r.type === "flat") max = usdMicro(r.amount_usd);
  else if (["per_result", "per_token", "base_plus_per_result"].includes(r.type)) max = usdMicro(r.cap_usd);
  else return null;
  if (max === null) return null;
  for (const v of Object.values(p?.charges ?? {})) {
    const c = usdMicro(v);
    if (c === null) return null;
    if (c > max) max = c;
  }
  return max;
}

/** Miljondelar USD till kronor, avrundat uppåt till fyra decimaler. */
export function microToSek(micro: number, krPerUsd: number): number {
  return Math.ceil((micro * krPerUsd) / 100) / 10000;
}

/** Rollen i anroparens JWT; gatewayn har redan kontrollerat signaturen. */
export function callerRole(authHeader: string | null): string | null {
  const parts = (authHeader ?? "").replace(/^Bearer\s+/i, "").split(".");
  if (parts.length !== 3) return null;
  try {
    const json = atob(parts[1].replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(parts[1].length / 4) * 4, "="));
    return JSON.parse(json).role ?? null;
  } catch {
    return null;
  }
}
