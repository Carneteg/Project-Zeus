// Kontrollprov-routning för klassen koda-liten (spår 2 / hälsans familj_min = 2).
// Speglar produktionsintent utan SQL: minst två valbara familjer när anropet har verktyg.
// Anthropic går via Messages; openai/gpt-6.1-sol via Responses (steg 3a). Ingen publicering.

export const KODA_LITEN_KLASS = "koda-liten" as const;

export type KodaLitenRoute = {
  ordning: number;
  provider: string;
  model: string;
  verktyg?: unknown;
};

/** Minst två familjer: anthropic + openai. Ordningen speglar typisk koda-liten-routning. */
export const KODA_LITEN_ROUTING: readonly KodaLitenRoute[] = Object.freeze([
  { ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
  { ordning: 2, provider: "openai", model: "gpt-6.1-sol" },
]);

/** Unika leverantörsfamiljer i kontrollprovsroutningen. */
export function kodaLitenFamiljer(
  routes: readonly KodaLitenRoute[] = KODA_LITEN_ROUTING,
): string[] {
  return [...new Set(routes.map((r) => r.provider))];
}

/** true när koda-liten-routningen uppfyller hälsans mål (≥2 familjer). */
export function kodaLitenHarMinstTvaFamiljer(
  routes: readonly KodaLitenRoute[] = KODA_LITEN_ROUTING,
  min = 2,
): boolean {
  return kodaLitenFamiljer(routes).length >= min;
}
