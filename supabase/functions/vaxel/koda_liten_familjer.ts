// Kontrollprov för klassen koda-liten (spår 2): minst två valbara leverantörsfamiljer.
// Routningsraderna speglar läget efter 038, 241 (deepseek sist), 244 (gemini före deepseek)
// och 303 (deepinfra och nebius borta). Ingen SQL och ingen ändring i databasen.
// Valbar betyder samma adapterbeslut som index.ts: kroppen går att bygga och adressen finns.
// Nyckel, pris och färskt kvitto avgör hälsan i databasen; det ligger utanför det här provet.

import {
  needsOpenAIResponses,
  openAIResponsesUrl,
  openAIUrl,
  toOpenAIChat,
  toOpenAIResponses,
} from "./core.ts";
import { IMPLEMENTERADE, OPENAI_FORMAT } from "./contract.ts";

export type RoutRad = { ordning: number; provider: string; model: string };

/** Tätad ordning för provet. Databasen kan ha luckor efter 303:s delete; familjen beror inte på talet. */
export const KODA_LITEN_ROUTNING: readonly RoutRad[] = [
  { ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
  { ordning: 2, provider: "moonshot", model: "kimi-k3" },
  { ordning: 3, provider: "openai", model: "gpt-6.1-sol" },
  { ordning: 4, provider: "gemini_aistudio", model: "gemini-3.8-flash" },
  { ordning: 5, provider: "deepseek", model: "deepseek-flash" },
];

/** true när Växeln kan skicka ett koda-liten-anrop med verktyg till raden.
 *  messages som saknas eller inte är en lista ska ge false, inte ett TypeError i adaptern. */
export function kodaLitenAnropbar(route: RoutRad, request: Record<string, unknown>): boolean {
  if (!Array.isArray(request?.messages)) return false;
  if (!IMPLEMENTERADE.includes(route.provider)) return false;
  // Jev har ett eget schema och hör till typat_beslut. Vertex kräver region och servicekonto.
  if (route.provider === "jev" || route.provider === "gemini_vertex_eu") return false;
  if (OPENAI_FORMAT.includes(route.provider)) {
    const responses = needsOpenAIResponses(route.provider, route.model, request);
    const t = responses ? toOpenAIResponses(request, route.model) : toOpenAIChat(request, route.model, route.provider);
    if ("orsak" in t) return false;
    return responses ? openAIResponsesUrl(route.provider) !== null : openAIUrl(route.provider, {}) !== null;
  }
  // Anthropic tar kontraktets egen kropp, inklusive verktyg.
  return route.provider === "anthropic";
}

/** Sorterade leverantörer som har minst en anropbar rad. En leverantör är en familj (341). */
export function valbaraFamiljer(routes: readonly RoutRad[], request: Record<string, unknown>): string[] {
  const familjer = new Set<string>();
  for (const route of routes) {
    if (kodaLitenAnropbar(route, request)) familjer.add(route.provider);
  }
  return [...familjer].sort();
}
