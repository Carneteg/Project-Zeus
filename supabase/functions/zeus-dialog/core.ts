import { type Intervju, validateIntervju } from "./intervju.ts";

export const CONTRACT_VERSION = 1;
export const CONTEXTS = ["zeus", "projects", "costs", "drift"] as const;
export type Context = typeof CONTEXTS[number];

const IDEMPOTENCY = /^[A-Za-z0-9._-]{8,128}$/;
const SLUG = /^[a-z0-9][a-z0-9-]{1,39}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// Så många av trådens senaste meddelanden följer med frågan (196).
export const HISTORY_LIMIT = 12;

export type DialogRequest = {
  contract_version: number;
  question: string;
  contexts: Context[];
  project_slug?: string | null;
  idempotency_key: string;
  project_id?: string | null;
  trad_id?: string | null;
  intervju?: Intervju;
};

export function validateDialogRequest(value: unknown): string[] {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return ["anropet ska vara ett objekt"];
  const b = value as Record<string, unknown>;
  const allowed = new Set(["contract_version", "question", "contexts", "project_slug", "idempotency_key", "project_id", "trad_id", "intervju"]);
  const errors: string[] = [];
  for (const key of Object.keys(b)) if (!allowed.has(key)) errors.push("okänt fält: " + key);
  if (b.contract_version !== CONTRACT_VERSION) errors.push("fel contract_version");
  if (typeof b.question !== "string" || b.question.trim().length < 10 || b.question.length > 4000) errors.push("question ska vara 10–4000 tecken");
  // En intervju läser ingen Zeus-data: den ska gälla idén och inte blanda in andra projekt.
  const intervju = b.intervju !== undefined;
  if (intervju) {
    errors.push(...validateIntervju(b.intervju));
    if (b.project_id != null || b.trad_id != null || b.project_slug != null) errors.push("intervju gäller ingen projektcell");
  }
  if (!Array.isArray(b.contexts) || (intervju ? b.contexts.length !== 0 : b.contexts.length < 1) || b.contexts.length > 4 ||
      new Set(b.contexts).size !== b.contexts.length ||
      b.contexts.some((x) => !CONTEXTS.includes(x as Context))) errors.push("ogiltiga contexts");
  if (b.project_slug != null && (typeof b.project_slug !== "string" || !SLUG.test(b.project_slug))) errors.push("ogiltig project_slug");
  if (typeof b.idempotency_key !== "string" || !IDEMPOTENCY.test(b.idempotency_key)) errors.push("ogiltig idempotency_key");
  if (b.project_id != null && (typeof b.project_id !== "string" || !UUID.test(b.project_id))) errors.push("ogiltigt project_id");
  if (b.trad_id != null && (typeof b.trad_id !== "string" || !UUID.test(b.trad_id))) errors.push("ogiltigt trad_id");
  if (b.trad_id != null && b.project_id == null) errors.push("trad_id kräver project_id");
  return errors;
}

export function contextPath(context: Context, projectSlug?: string | null): string | null {
  switch (context) {
    case "zeus": return "zeus_arbetslage?select=*&limit=40";
    case "projects": return projectSlug
      ? "zeus_projekt_drift?slug=eq." + encodeURIComponent(projectSlug) + "&select=*&limit=20"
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

// Svarsformen (Tobias 2026-11-02): rekommendation och varför först, kort och konkret.
export const SVARSFORM = "Svara på svenska, kort och konkret, högst 120 ord. Börja med \"Rekommendation:\" i en mening. " +
  "Sedan \"Varför:\" med högst tre korta punkter. Finns det verkliga alternativ: \"Alternativ:\" med högst två, en rad var. " +
  "Är frågan en ren faktafråga: svara med siffran eller faktan först och hoppa över rekommendationen. Inga inledningar och inga upprepningar av frågan.";

export function systemPrompt(contexts: Context[], missing: Context[]): string {
  return [
    "Du är Zeus svarsfunktion för ägaren Tobias.",
    "Besvara endast frågan utifrån den bifogade verifierade Zeus-kontexten och allmän analys som tydligt märks som bedömning.",
    "Skilj fakta, AI-bedömning, prognos och rekommendation. Säg uttryckligen när underlag saknas.",
    "Utför inga verktyg, skrivningar, köp, publiceringar eller andra sidoeffekter. Order ska beskrivas som ett förslag till befintlig godkännandegrind.",
    SVARSFORM,
    "Vald kontext: " + contexts.join(", ") + ". Saknad kontext: " + (missing.join(", ") || "ingen") + ".",
  ].join(" ");
}

// ---------------------------------------------------------------- cellen och tråden (196)
// Cellens kontext: steget (zeus_cell_styrning, 195) och ekonomin (zeus_cell_ekonomi, 192/193). Allt läses
// med ägarens inloggning, så RLS gäller som för sidan.
export function cellPaths(projectId: string): { styrning: string; ekonomi: string } {
  const id = encodeURIComponent(projectId);
  return {
    styrning: "zeus_cell_styrning?project_id=eq." + id +
      "&select=project_id,projekt,status,fas,steg,nasta_steg,nasta_fas,grind_gron,kill_utlosta&limit=1",
    ekonomi: "zeus_cell_ekonomi?niva=eq.projekt&project_id=eq." + id +
      "&select=project_id,namn,budget_sek,forbrukat_manad_sek,forbrukat_totalt_sek,netto_sek&limit=1",
  };
}

export function tradPaths(tradId: string, limit = HISTORY_LIMIT): { trad: string; historik: string } {
  const id = encodeURIComponent(tradId);
  return {
    trad: "zeus_tradar?id=eq." + id + "&select=id,project_id,titel,status&limit=1",
    historik: "zeus_trad_meddelanden?trad_id=eq." + id +
      "&select=roll,lage,text,status,skapad_at&order=skapad_at.desc&limit=" + (limit + 1),
  };
}

type Row = Record<string, unknown>;
const first = (v: unknown): Row | null =>
  Array.isArray(v) && v.length === 1 && typeof v[0] === "object" && v[0] !== null ? v[0] as Row : null;

// Budget kvar = cellens budget minus det som förbrukats totalt; okänd budget ger null, aldrig 0.
export function cellContext(styrning: unknown, ekonomi: unknown): Row | null {
  const s = first(styrning), e = first(ekonomi);
  if (!s && !e) return null;
  const budget = typeof e?.budget_sek === "number" ? e.budget_sek : null;
  const forbrukat = typeof e?.forbrukat_totalt_sek === "number" ? e.forbrukat_totalt_sek : null;
  return {
    projekt: s?.projekt ?? e?.namn ?? null,
    status: s?.status ?? null,
    fas: s?.fas ?? null,
    steg: s?.steg ?? null,
    nasta_steg: s?.nasta_steg ?? null,
    grind_gron: s?.grind_gron ?? null,
    kill_utlosta: s?.kill_utlosta ?? null,
    budget_sek: budget,
    forbrukat_totalt_sek: forbrukat,
    forbrukat_manad_sek: typeof e?.forbrukat_manad_sek === "number" ? e.forbrukat_manad_sek : null,
    budget_kvar_sek: budget !== null && forbrukat !== null ? Math.round((budget - forbrukat) * 100) / 100 : null,
  };
}

// Trådens historik i tidsordning, utan den nyss sparade frågan (den står sist i prompten ändå).
export function historyLines(rows: unknown, question: string, limit = HISTORY_LIMIT): string[] {
  if (!Array.isArray(rows)) return [];
  const list = rows.filter((x): x is Row => typeof x === "object" && x !== null && typeof (x as Row).text === "string");
  const q = question.trim();
  if (list.length && list[0].roll === "agaren" && String(list[0].text).trim() === q) list.shift();
  return list.slice(0, limit).reverse().map((m) =>
    (m.roll === "zeus" ? "ZEUS" : "TOBIAS") + " [" + String(m.lage ?? "") + "]: " + String(m.text).slice(0, 2000));
}

export type CellInput = { cell: Row | null; cellMissing: boolean; history: string[] | null };

// Utan cell och tråd är prompten exakt som före 196.
export function promptText(found: unknown, question: string, extra?: CellInput): string {
  let text = "VERIFIERAD ZEUS-KONTEXT (JSON):\n" + compactContext(found);
  if (extra) {
    text += "\n\nCELLENS KONTEXT (JSON):\n" + (extra.cell ? compactContext(extra.cell, 4000) : "saknas");
    if (extra.history) {
      text += "\n\nTRÅDENS HISTORIK (äldst först):\n" + (extra.history.length ? extra.history.join("\n") : "inga tidigare meddelanden");
    }
  }
  return text + "\n\nFRÅGA FRÅN TOBIAS:\n" + question.trim();
}

export function cellSystemPrompt(base: string, extra?: CellInput): string {
  if (!extra) return base;
  return base + " Frågan ställs i en projektcells arbetsrum: håll svaret till den cellen, dess steg och budget." +
    (extra.cellMissing ? " Cellens kontext kunde inte hämtas; säg det." : "") +
    " Beställningar och planering görs av ägaren i arbetsrummet (Beställ, Planera), inte av dig.";
}
