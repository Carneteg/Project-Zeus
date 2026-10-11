// Växelns rena logik: inget nätverk, ingen databas. Testas i vaxel_test.ts.
import { CONTRACT_VERSION, type Fel, FEL_HTTP, KLASSER, TILLATNA_ARBETSYTOR } from "./contract.ts";

const SLUG = /^[a-z0-9][a-z0-9-]{1,39}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const TRACE = /^[A-Za-z0-9._:-]+$/;
const TOP = ["contract_version", "workspace", "task_id", "klass", "kritisk", "trace_id",
  "prompt_version", "idempotency_key", "exekverare", "request"];
const REQ = ["system", "messages", "tools", "tool_choice", "max_tokens", "output_config"];

// Nycklar och hemligheter får aldrig hamna i en prompt (spec v4 avsnitt 0.5).
const HEMLIGHETER = [
  /sk-ant-[A-Za-z0-9_-]{20,}/, /\bsk-[A-Za-z0-9]{32,}/, /sb_secret_[A-Za-z0-9_-]{10,}/,
  /\b[rs]k_(live|test)_[A-Za-z0-9]{10,}/, /\bghp_[A-Za-z0-9]{30,}/, /\bgithub_pat_[A-Za-z0-9_]{30,}/,
  /\bAIza[0-9A-Za-z_-]{30,}/,
  /eyJhbGciOi[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]*cm9sZSI6InNlcnZpY2Vfcm9sZS[A-Za-z0-9_-]*/,
];

export type VaxelRequest = {
  contract_version: number;
  workspace: string;
  task_id?: string | null;
  klass: string;
  kritisk?: boolean;
  trace_id: string;
  prompt_version: string;
  idempotency_key?: string | null;
  exekverare: string;
  request: Record<string, unknown> & { messages: unknown[]; max_tokens: number };
};

/** Kontrollera ett anrop mot contracts/vaxel/request.schema.json. */
export function validateRequest(body: unknown): string[] {
  const e: string[] = [];
  if (typeof body !== "object" || body === null || Array.isArray(body)) return ["anropet ska vara ett JSON-objekt"];
  const b = body as Record<string, unknown>;
  for (const k of Object.keys(b)) if (!TOP.includes(k)) e.push(`okänt fält: ${k}`);
  for (const k of ["contract_version", "workspace", "klass", "trace_id", "prompt_version", "exekverare", "request"]) {
    if (!(k in b)) e.push(`saknas: ${k}`);
  }
  if ("contract_version" in b && b.contract_version !== CONTRACT_VERSION) e.push("fel contract_version");
  if ("workspace" in b && !(typeof b.workspace === "string" && SLUG.test(b.workspace))) e.push("ogiltig workspace");
  if (b.task_id != null && !(typeof b.task_id === "string" && UUID.test(b.task_id))) e.push("ogiltigt task_id");
  if ("klass" in b && !(KLASSER as readonly string[]).includes(b.klass as string)) e.push("okänd klass");
  if ("kritisk" in b && typeof b.kritisk !== "boolean") e.push("kritisk ska vara true/false");
  if ("trace_id" in b && !(typeof b.trace_id === "string" && b.trace_id.length >= 8 && b.trace_id.length <= 100 && TRACE.test(b.trace_id))) {
    e.push("ogiltigt trace_id");
  }
  if ("prompt_version" in b && !(typeof b.prompt_version === "string" && b.prompt_version.length >= 1 && b.prompt_version.length <= 100)) {
    e.push("ogiltig prompt_version");
  }
  if (b.idempotency_key != null && !(typeof b.idempotency_key === "string" && b.idempotency_key.length >= 8 && b.idempotency_key.length <= 200)) {
    e.push("ogiltig idempotency_key");
  }
  if ("exekverare" in b && !(typeof b.exekverare === "string" && SLUG.test(b.exekverare))) e.push("ogiltig exekverare");
  const r = b.request as Record<string, unknown> | undefined;
  if ("request" in b) {
    if (typeof r !== "object" || r === null || Array.isArray(r)) {
      e.push("request ska vara ett objekt");
    } else {
      for (const k of Object.keys(r)) if (!REQ.includes(k)) e.push(`okänt fält i request: ${k}`);
      if (!Array.isArray(r.messages) || r.messages.length === 0) e.push("request.messages saknas");
      else for (const m of r.messages as Record<string, unknown>[]) {
        if (typeof m !== "object" || m === null || !["user", "assistant"].includes(m.role as string) ||
            !(typeof m.content === "string" || Array.isArray(m.content))) {
          e.push("ogiltigt meddelande");
          break;
        }
      }
      if (!(Number.isInteger(r.max_tokens) && (r.max_tokens as number) >= 1 && (r.max_tokens as number) <= 64000)) {
        e.push("request.max_tokens ska vara 1–64000");
      }
      if ("system" in r && !(typeof r.system === "string" || Array.isArray(r.system))) e.push("ogiltig system");
      if ("tools" in r && !Array.isArray(r.tools)) e.push("tools ska vara en lista");
    }
  }
  return e;
}

export function containsSecret(value: unknown): boolean {
  const text = JSON.stringify(value);
  return HEMLIGHETER.some((re) => re.test(text));
}

export function workspaceAllowed(slug: string): boolean {
  return TILLATNA_ARBETSYTOR.includes(slug);
}

export type Price = { provider: string; model: string; sek_per_mtok_in: number; sek_per_mtok_out: number };

/** Övre gräns för vad anropet kan kosta: varje tecken räknas som en
 *  tredjedels token (fler än i verkligheten) och hela max_tokens som svar. */
export function estimateCostSek(request: Record<string, unknown>, maxTokens: number, p: Price): number {
  const inTokens = Math.ceil(JSON.stringify(request).length / 3);
  const cost = (inTokens * Number(p.sek_per_mtok_in) + maxTokens * Number(p.sek_per_mtok_out)) / 1e6;
  return Math.max(Math.round(cost * 10000) / 10000, 0.0001);
}

export type Usage = {
  input_tokens: number; output_tokens: number;
  cache_read_input_tokens?: number; cache_creation_input_tokens?: number;
};

/** Verklig kostnad med Anthropics cachepriser: läsning 0,1x, skrivning 1,25x. */
export function actualCostSek(u: Usage, p: Price): number {
  const pin = Number(p.sek_per_mtok_in), pout = Number(p.sek_per_mtok_out);
  const cost = (u.input_tokens * pin + (u.cache_read_input_tokens ?? 0) * pin * 0.1 +
    (u.cache_creation_input_tokens ?? 0) * pin * 1.25 + u.output_tokens * pout) / 1e6;
  return Math.round(cost * 10000) / 10000;
}

export type Route = { ordning: number; provider: string; model: string };

/** Fast routning: ett lås för arbetsytan går först, sedan tabellens ordning. */
export function routeOrder(routes: Route[], lock: { provider: string; model: string } | null): Route[] {
  const sorted = [...routes].sort((a, b) => a.ordning - b.ordning);
  if (!lock) return sorted;
  return [{ ordning: 1, provider: lock.provider, model: lock.model }];
}

/** Databasens spärrar (triggers) blir kontraktets felkoder. */
export function mapDbError(message: string): Fel {
  if (/budget_spärr/.test(message)) return "budget_sparr";
  if (/isolering/.test(message)) return "isolering";
  if (/låst/.test(message)) return "modell_last";
  if (/zeus_vaxel_log_idempotency|duplicate key/.test(message)) return "redan_kort";
  if (/okänd arbetsyta|är pausad|är arkiverad/.test(message)) return "workspace_ej_tillaten";
  if (/ingen aktiv nyckel/.test(message)) return "ingen_nyckel";
  return "internt_fel";
}

/** Ska nästa modell i ordningen prövas? Bara när leverantören inte svarar
 *  eller är överbelastad; ett felaktigt anrop blir inte bättre av en annan modell. */
export function shouldFallBack(status: number | null): boolean {
  return status === null || status === 429 || status === 529 || status >= 500;
}

export function errorBody(fel: Fel, meddelande: string, trace_id: string | null = null, anrop_id: string | null = null) {
  return { contract_version: CONTRACT_VERSION, fel, meddelande: meddelande.slice(0, 500), trace_id, anrop_id };
}

export function errorStatus(fel: Fel): number {
  return FEL_HTTP[fel];
}

export function responseBody(args: {
  anrop_id: string; req: VaxelRequest; provider: string; model: string; steg: number;
  content: unknown[]; stop_reason: string | null; usage: Usage; kostnad_sek: number;
}) {
  const u = args.usage;
  return {
    contract_version: CONTRACT_VERSION,
    anrop_id: args.anrop_id,
    trace_id: args.req.trace_id,
    workspace: args.req.workspace,
    klass: args.req.klass,
    provider: args.provider,
    model: args.model,
    steg: args.steg,
    content: args.content,
    stop_reason: args.stop_reason,
    usage: {
      input_tokens: u.input_tokens ?? 0,
      output_tokens: u.output_tokens ?? 0,
      ...(u.cache_read_input_tokens != null ? { cache_read_input_tokens: u.cache_read_input_tokens } : {}),
      ...(u.cache_creation_input_tokens != null ? { cache_creation_input_tokens: u.cache_creation_input_tokens } : {}),
    },
    kostnad_sek: args.kostnad_sek,
  };
}

/** Rollen i anroparens JWT. Gatewayn har redan kontrollerat signaturen
 *  (verify_jwt); här kontrolleras att det är exekveraren (service_role). */
export function callerRole(authHeader: string | null): string | null {
  const token = (authHeader ?? "").replace(/^Bearer\s+/i, "");
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const json = atob(parts[1].replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(parts[1].length / 4) * 4, "="));
    return JSON.parse(json).role ?? null;
  } catch {
    return null;
  }
}
