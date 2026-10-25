// Provider-boundary checks. No credentials, network or database access.
import type { Price } from "./core.ts";
import { estimateCostSek } from "./core.ts";

const K3_MODELS = new Set(["kimi-k3", "kimi-k3.1-pro", "kimi-k3.1-pro-highspeed"]);

const object = (v: unknown): v is Record<string, unknown> =>
  typeof v === "object" && v !== null && !Array.isArray(v);
const count = (v: unknown): v is number => typeof v === "number" && Number.isSafeInteger(v) && v >= 0;

/** Validate raw evidence BEFORE converters can replace missing usage with 0. */
export function validUsage(data: unknown, openai: boolean): boolean {
  if (!object(data) || !object(data.usage)) return false;
  const u = data.usage;
  if (!openai) {
    return count(u.input_tokens) && count(u.output_tokens)
      && ["cache_read_input_tokens", "cache_creation_input_tokens"].every(k =>
        !(k in u) || count(u[k]));
  }
  if (!count(u.prompt_tokens) || !count(u.completion_tokens)) return false;
  if ("total_tokens" in u && (!count(u.total_tokens)
      || u.total_tokens !== u.prompt_tokens + u.completion_tokens)) return false;
  if ("prompt_tokens_details" in u && !object(u.prompt_tokens_details)) return false;
  const detail = (u.prompt_tokens_details ?? {}) as Record<string, unknown>;
  for (const k of ["cached_tokens", "cache_write_tokens"]) {
    if (k in detail && !count(detail[k])) return false;
  }
  const read = detail.cached_tokens ?? 0, write = detail.cache_write_tokens ?? 0;
  if ((read as number) + (write as number) > u.prompt_tokens) return false;
  if ("cached_tokens" in u && (!count(u.cached_tokens) || u.cached_tokens !== read)) return false;
  if ("completion_tokens_details" in u) {
    if (!object(u.completion_tokens_details)) return false;
    const reasoning = u.completion_tokens_details.reasoning_tokens;
    if (reasoning !== undefined && (!count(reasoning) || reasoning > u.completion_tokens)) return false;
  }
  return true;
}

/** K3 automatically bills cache writes; a missing price must not mean free. */
export function moonshotPriceReady(price: Price): boolean {
  const factor = price.lang_kontext_faktor;
  if (factor != null && !((typeof factor === "number" || (typeof factor === "string" && factor.trim() !== ""))
      && Number.isFinite(Number(factor)) && Number(factor) >= 1)) return false;
  return [price.sek_per_mtok_in, price.sek_per_mtok_out,
    price.sek_per_mtok_cache_las, price.sek_per_mtok_cache_skriv].every(v =>
      (typeof v === "number" || (typeof v === "string" && v.trim() !== ""))
      && Number.isFinite(Number(v)) && Number(v) >= 0);
}

/** Provider-specific wire format; other providers retain max_tokens. */
export function providerPayload(provider: string, body: Record<string, unknown>): Record<string, unknown> {
  if (provider !== "moonshot") return body;
  if (!K3_MODELS.has(String(body.model))) throw new Error("unverified_moonshot_model");
  const { max_tokens, ...rest } = body;
  if (!count(max_tokens) || max_tokens < 1) throw new Error("invalid_token_limit");
  return { ...rest, max_completion_tokens: max_tokens, stream: false,
    prompt_cache_options: { mode: "implicit", ttl: "5m" } };
}

/** Explicit authentication/payment rejection is known not to have run. A request rejected before
 *  execution (400, 404, 413, 422, 429) counts only with the provider's own error envelope; an empty
 *  or foreign body (a proxy, a gateway) stays unknown. */
const REJECTED_WITH_ENVELOPE = [400, 404, 413, 422, 429];
export function knownRejection(status: number, data?: unknown): boolean {
  if (status === 401 || status === 402 || status === 403) return true;
  if (!REJECTED_WITH_ENVELOPE.includes(status) || !object(data)) return false;
  // Anthropic {type:"error", error:{…}}, OpenAI-format {error:{…}}, Mistral {object:"error", message}.
  if (object(data.error) && typeof data.error.message === "string") return true;
  return data.object === "error" && typeof data.message === "string";
}

export function boundedAttempts(setting: number): number {
  return Number.isInteger(setting) && setting > 0 ? Math.min(setting, 2) : 1;
}

/** Until a trusted tokenizer is integrated, reserve K3's entire context.
 * This intentionally over-reserves; never claim chars/3 is an upper bound.
 * Provider price correctness and external financial caps remain separate gates.
 */
export function reservationCost(provider: string, model: string,
    request: Record<string, unknown> & { max_tokens: number }, price: Price): number {
  if (provider !== "moonshot") return estimateCostSek(request, request.max_tokens, price);
  if (!K3_MODELS.has(model) || !moonshotPriceReady(price)) throw new Error("unverified_moonshot_price");
  const inputRate = Math.max(Number(price.sek_per_mtok_in), Number(price.sek_per_mtok_cache_las),
    Number(price.sek_per_mtok_cache_skriv));
  const factor = price.lang_kontext_faktor == null ? 1 : Number(price.lang_kontext_faktor);
  const amount = (1048576 * inputRate + request.max_tokens * Number(price.sek_per_mtok_out)) / 1e6 * factor;
  return Math.ceil(amount * 10000) / 10000;
}
