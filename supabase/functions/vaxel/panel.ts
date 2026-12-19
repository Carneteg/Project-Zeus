import { type VaxelRequest, WEBSOK_TYP, webSearchCheck } from "./core.ts";

type Search = { tool: Record<string, unknown>; uses: number; price: number };

/** Endast ett serververktyg, utan lokala verktyg eller fortsatt tur. Varje
 * beviljat max_uses förbrukas före transport, även vid avbrott eller omtag. */
export async function panelSearch(
  r: VaxelRequest,
  settings: Record<string, unknown>,
  claim: (task: string, count: number) => Promise<unknown>,
): Promise<null | Search | { fel: string }> {
  const tools = r.request.tools;
  if (r.klass !== "skriva" || !Array.isArray(tools) || !tools.some(t => t?.type === WEBSOK_TYP)) return null;
  if (!r.task_id || settings["panel.pa"] !== true || settings["vaxel.research_sparrad"] === true) {
    return { fel: "Panelens webbsökning kräver en aktiv panel och ett expertuppdrag." };
  }
  const check = webSearchCheck(r.request, "research", 4);
  if ("fel" in check || check.max_uses === null) return { fel: "Panelen tillåter högst fyra uppslag och inga andra verktyg." };
  const max = settings["vaxel.websok_max_per_anrop"];
  const perSearch = settings["vaxel.websok_sek_per_sokning"];
  if (typeof max !== "number" || !Number.isInteger(max) || max < 1 ||
      !["string", "number"].includes(typeof perSearch) || !Number.isFinite(Number(perSearch)) || Number(perSearch) <= 0) {
    return { fel: "Panelens söktak eller sökpris saknas." };
  }
  const uses = Math.min(max, check.max_uses);
  // SQL låser räknaren per råd och expert. En timeout förbrukar platsen.
  if (await claim(r.task_id, uses) !== true) return { fel: "Paneluppdraget saknas eller söktaket är nått." };
  return { tool: { ...tools[0], max_uses: uses }, price: Number(perSearch), uses };
}

export function searchCount(usage: Record<string, unknown>, max: number): number {
  const count = (usage.server_tool_use as { web_search_requests?: unknown } | null)?.web_search_requests;
  if (typeof count !== "number" || !Number.isSafeInteger(count) || count < 0 || count > max) {
    throw new Error("osäker sökkostnad");
  }
  return count;
}
