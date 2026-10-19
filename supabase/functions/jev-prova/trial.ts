// Ett avgränsat provbeslut. Får aldrig användas för att godkänna ett uppdrag.
export const MODEL = "jev-1.13.0";
export const MAX_TOKENS = 21000;
export type Price = { input: number; output: number };
export const RESERVATION_SEK = 0.01;

export const sample = {
  model: MODEL,
  state: "Kunden ber om en kopia av sin senaste faktura.",
  questions: {
    team: {
      type: "choice",
      instructions: "Vilket team ska hjälpa kunden?",
      criteria: { billing: "Fakturor och betalningar", technical: "Tekniska fel och integrationer" },
    },
  },
};

export function validatedUsage(value: unknown): { input_tokens: number; output_tokens: number } | null {
  if (!value || typeof value !== 'object') return null;
  const r = value as Record<string, unknown>;
  const u = r.usage as Record<string, unknown> | undefined;
  if (r.model !== MODEL || !u ||
      ![u.input_tokens, u.output_tokens].every(n => Number.isSafeInteger(n) && Number(n) >= 0 && Number(n) <= MAX_TOKENS)) return null;
  return { input_tokens: Number(u.input_tokens), output_tokens: Number(u.output_tokens) };
}

export function validatedDecision(value: unknown): { choice: string; input_tokens: number; output_tokens: number } | null {
  if (!value || typeof value !== "object") return null;
  const r = value as Record<string, unknown>;
  const a = (r.answers as Record<string, unknown> | undefined)?.team as Record<string, unknown> | undefined;
  const u = r.usage as Record<string, unknown> | undefined;
  if (r.model !== MODEL || a?.type !== "choice" || !["billing", "technical"].includes(String(a.choice)) ||
      !Number.isSafeInteger(u?.input_tokens) || Number(u?.input_tokens) < 0 || Number(u?.input_tokens) > MAX_TOKENS ||
      !Number.isSafeInteger(u?.output_tokens) || Number(u?.output_tokens) < 0 || Number(u?.output_tokens) > MAX_TOKENS) return null;
  return { choice: String(a.choice), input_tokens: Number(u!.input_tokens), output_tokens: Number(u!.output_tokens) };
}

export function costSek(inputTokens: number, outputTokens: number, price: Price): number {
  if (![inputTokens, outputTokens].every(n => Number.isSafeInteger(n) && n >= 0 && n <= MAX_TOKENS) ||
      ![price.input, price.output].every(n => Number.isFinite(n) && n >= 0)) throw new Error('invalid usage or price');
  return Math.ceil((inputTokens * price.input + outputTokens * price.output) / 1e6 * 10000) / 10000;
}

export function validatedPrice(value: unknown): Price | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const r = value as Record<string, unknown>;
  // REST numeric columns may be strings. Reject null, blank and coercible non-numbers.
  const numeric = (v: unknown) => typeof v === 'number' || typeof v === 'string' && v.trim() !== '';
  if (r.aktiv !== true || !numeric(r.sek_per_mtok_in) || !numeric(r.sek_per_mtok_out)) return null;
  const price = { input: Number(r.sek_per_mtok_in), output: Number(r.sek_per_mtok_out) };
  if (![price.input, price.output].every(n => Number.isFinite(n) && n >= 0) ||
      price.input + price.output <= 0 || costSek(MAX_TOKENS, MAX_TOKENS, price) > RESERVATION_SEK) return null;
  return price;
}
