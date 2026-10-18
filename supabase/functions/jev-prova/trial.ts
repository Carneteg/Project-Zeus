// Ett avgränsat provbeslut. Får aldrig användas för att godkänna ett uppdrag.
export const MODEL = "jev-1.13.0";
export const PRICE_SEK_PER_MTOK = 0.47; // $0.042/Mtok × konservativt 11 kr/USD, avrundat uppåt.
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

export function validatedDecision(value: unknown): { choice: string; input_tokens: number; output_tokens: number } | null {
  if (!value || typeof value !== "object") return null;
  const r = value as Record<string, unknown>;
  const a = (r.answers as Record<string, unknown> | undefined)?.team as Record<string, unknown> | undefined;
  const u = r.usage as Record<string, unknown> | undefined;
  if (r.model !== MODEL || a?.type !== "choice" || !["billing", "technical"].includes(String(a.choice)) ||
      !Number.isSafeInteger(u?.input_tokens) || Number(u?.input_tokens) < 0 || Number(u?.input_tokens) > 100000 ||
      !Number.isSafeInteger(u?.output_tokens) || Number(u?.output_tokens) < 0 || Number(u?.output_tokens) > 100000) return null;
  return { choice: String(a.choice), input_tokens: Number(u!.input_tokens), output_tokens: Number(u!.output_tokens) };
}

export function costSek(inputTokens: number): number {
  return Math.round(inputTokens * PRICE_SEK_PER_MTOK / 1e6 * 10000) / 10000;
}
