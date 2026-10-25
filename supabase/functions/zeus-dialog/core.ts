export const CONTRACT_VERSION = 1;
export const CONTEXTS = ["zeus", "projects", "costs", "drift"] as const;
export type Context = typeof CONTEXTS[number];

const IDEMPOTENCY = /^[A-Za-z0-9._-]{8,128}$/;
const SLUG = /^[a-z0-9][a-z0-9-]{1,39}$/;

export type DialogRequest = {
  contract_version: number;
  question: string;
  contexts: Context[];
  project_slug?: string | null;
  idempotency_key: string;
};

export function validateDialogRequest(value: unknown): string[] {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return ["anropet ska vara ett objekt"];
  const b = value as Record<string, unknown>;
  const allowed = new Set(["contract_version", "question", "contexts", "project_slug", "idempotency_key"]);
  const errors: string[] = [];
  for (const key of Object.keys(b)) if (!allowed.has(key)) errors.push("okänt fält: " + key);
  if (b.contract_version !== CONTRACT_VERSION) errors.push("fel contract_version");
  if (typeof b.question !== "string" || b.question.trim().length < 10 || b.question.length > 4000) errors.push("question ska vara 10–4000 tecken");
  if (!Array.isArray(b.contexts) || b.contexts.length < 1 || b.contexts.length > 4 ||
      new Set(b.contexts).size !== b.contexts.length ||
      b.contexts.some((x) => !CONTEXTS.includes(x as Context))) errors.push("ogiltiga contexts");
  if (b.project_slug != null && (typeof b.project_slug !== "string" || !SLUG.test(b.project_slug))) errors.push("ogiltig project_slug");
  if (typeof b.idempotency_key !== "string" || !IDEMPOTENCY.test(b.idempotency_key)) errors.push("ogiltig idempotency_key");
  return errors;
}

export function contextPath(context: Context, projectSlug?: string | null): string | null {
  switch (context) {
    case "zeus": return "zeus_arbetslage?select=*&limit=40";
    case "projects": return projectSlug
      ? "zeus_projekt_drift?projekt=eq." + encodeURIComponent(projectSlug) + "&select=*&limit=20"
      : "zeus_projekt_drift?select=*&limit=40";
    case "costs": return "zeus_vaxel_statistik?select=*&limit=40";
    case "drift": return null;
  }
}

export function compactContext(value: unknown, maxChars = 24000): string {
  const text = JSON.stringify(value);
  return text.length <= maxChars ? text : text.slice(0, maxChars) + "…[avkortat]";
}

export function extractAnswer(content: unknown): string | null {
  if (!Array.isArray(content)) return null;
  const text = content
    .filter((x): x is { type: string; text: string } => typeof x === "object" && x !== null &&
      (x as Record<string, unknown>).type === "text" && typeof (x as Record<string, unknown>).text === "string")
    .map((x) => x.text.trim()).filter(Boolean).join("\n\n");
  return text || null;
}

export function systemPrompt(contexts: Context[], missing: Context[]): string {
  return [
    "Du är Zeus svarsfunktion för ägaren Tobias.",
    "Besvara endast frågan utifrån den bifogade verifierade Zeus-kontexten och allmän analys som tydligt märks som bedömning.",
    "Skilj fakta, AI-bedömning, prognos och rekommendation. Säg uttryckligen när underlag saknas.",
    "Utför inga verktyg, skrivningar, köp, publiceringar eller andra sidoeffekter. Order ska beskrivas som ett förslag till befintlig godkännandegrind.",
    "Vald kontext: " + contexts.join(", ") + ". Saknad kontext: " + (missing.join(", ") || "ingen") + ".",
  ].join(" ");
}
