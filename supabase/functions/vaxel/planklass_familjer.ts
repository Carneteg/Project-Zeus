// Kontrollprov för planeringsklassen (skriva / byggplan): minst två leverantörsfamiljer
// med godtagna planer. Speglar koda_liten_familjer.ts. Routningsdatan i databasen äger
// Claude (353/#1050); det här provet fäller en fixtur med bara en familj så planlåset
// (#1059) aldrig lämnas med noll kandidater. Ingen SQL.

export type RoutRad = { ordning: number; provider: string; model: string };

/** Klassen som byggplanen går som (planeringsuppdrag). */
export const PLAN_KLASS = "skriva";

/**
 * Tätad ordning för provet (skriva). Mistral finns i routningen men har 0 godtagna
 * planer i Elpriskollen-underlaget; anthropic (Sonnet) har lämnat godtagna planer.
 * openai/gpt-6.1-sol läggs till så att fixturen har ≥2 familjer med godtagna planer
 * (Claude uppdaterar databasen via 353 om den skiljer sig).
 */
export const PLAN_ROUTNING: readonly RoutRad[] = [
  { ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
  { ordning: 2, provider: "openai", model: "gpt-6.1-sol" },
  { ordning: 3, provider: "mistral", model: "mistral-small" },
  { ordning: 4, provider: "moonshot", model: "kimi-k3" },
  { ordning: 5, provider: "deepseek", model: "deepseek-flash" },
];

/** Familjer som har minst en godtagna plan i underlaget (fixtur för kontrollprovet). */
export const GODTAGNA_PLAN_FAMILJER: readonly string[] = ["anthropic", "openai"];

/** Leverantörer i routningen som också finns i godtagna-listan. En leverantör = en familj. */
export function familjerMedGodtagnaPlaner(
  routes: readonly RoutRad[],
  godtagna: readonly string[],
): string[] {
  const iRouting = new Set(routes.map((r) => r.provider));
  const out = new Set<string>();
  for (const p of godtagna) {
    if (iRouting.has(p)) out.add(p);
  }
  return [...out].sort();
}

/** Fäller när planeringsklassen har färre än två familjer med godtagna planer. */
export function assertMinstTvaFamiljer(familjer: readonly string[]): void {
  if (familjer.length < 2) {
    throw new Error(
      `planeringsklass behöver minst två familjer med godtagna planer, fick ${familjer.length}: [${familjer.join(", ")}]`,
    );
  }
}
