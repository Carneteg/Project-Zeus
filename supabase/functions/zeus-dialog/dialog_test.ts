import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { compactContext, contextPath, extractAnswer, systemPrompt, validateDialogRequest } from "./core.ts";
import { intervjuPrompt, intervjuSystem, MAX_FRAGOR, tolkaIntervju } from "./intervju.ts";

const valid = {
  contract_version: 1,
  question: "Vad blockerar Zeus just nu?",
  contexts: ["zeus", "projects"],
  idempotency_key: "dialog-test-1",
};

Deno.test("dialogkontraktet nekar okända fält och fel projekt", () => {
  assertEquals(validateDialogRequest(valid), []);
  assert(validateDialogRequest({ ...valid, model: "claude" }).some((x) => x.includes("okänt fält")));
  assert(validateDialogRequest({ ...valid, project_slug: "../annan" }).includes("ogiltig project_slug"));
  assert(validateDialogRequest({ ...valid, contexts: ["zeus", "zeus"] }).includes("ogiltiga contexts"));
});

Deno.test("projektkontext filtreras server-side", () => {
  assertEquals(contextPath("projects", "mitt-projekt"), "zeus_projekt_drift?slug=eq.mitt-projekt&select=*&limit=20");
  assert(!contextPath("zeus", null)?.includes("secrets"));
});

Deno.test("bara textblock blir svar och kontext kapas", () => {
  assertEquals(extractAnswer([{ type: "text", text: "Svar" }, { type: "tool_use", input: {} }]), "Svar");
  assertEquals(extractAnswer([]), null);
  assert(compactContext({ x: "a".repeat(100) }, 20).endsWith("…[avkortat]"));
  assert(systemPrompt(["zeus"], []).includes("inga verktyg"));
  assert(systemPrompt(["zeus"], []).includes("Rekommendation:") && systemPrompt(["zeus"], []).includes("högst 120 ord"));
});

// ---------------------------------------------------------------- cellen och tråden (196)
import requestSchema from "./schemas/request.schema.json" with { type: "json" };
import responseSchema from "./schemas/response.schema.json" with { type: "json" };
import {
  cellContext, cellPaths, cellSystemPrompt, compactContext as compact, HISTORY_LIMIT, historyLines, promptText, tradPaths,
} from "./core.ts";

const P = "00000000-0000-4000-8000-000000000050";
const T = "00000000-0000-4000-8000-000000000060";

Deno.test("project_id och trad_id är valfria, giltiga id och tråden kräver cellen", () => {
  assertEquals(validateDialogRequest({ ...valid, project_id: P, trad_id: T }), []);
  assertEquals(validateDialogRequest({ ...valid, project_id: P }), []);
  assertEquals(validateDialogRequest({ ...valid, project_id: null, trad_id: null }), []);
  assert(validateDialogRequest({ ...valid, trad_id: T }).includes("trad_id kräver project_id"));
  assert(validateDialogRequest({ ...valid, project_id: "1; drop" }).includes("ogiltigt project_id"));
  assert(validateDialogRequest({ ...valid, project_id: P, trad_id: "ABCDEF00-0000-4000-8000-000000000060" }).includes("ogiltigt trad_id"));
});

Deno.test("kontraktet och valideringen har samma fält, och svaret kan bära trådens svar-id", () => {
  const fields = Object.keys(requestSchema.properties).sort();
  assertEquals(fields, ["contexts", "contract_version", "idempotency_key", "intervju", "project_id", "project_slug", "question", "trad_id"]);
  assertEquals(requestSchema.dependentRequired, { trad_id: ["project_id"] });
  assert(!requestSchema.required.includes("project_id") && !requestSchema.required.includes("trad_id"));
  assert("trad_svar_id" in responseSchema.properties && !responseSchema.required.includes("trad_svar_id"));
});

Deno.test("utan cell och tråd är prompten och systemprompten exakt som förut", () => {
  const found = { zeus: [{ a: 1 }] };
  const old = "VERIFIERAD ZEUS-KONTEXT (JSON):\n" + compact(found) + "\n\nFRÅGA FRÅN TOBIAS:\n" + "  Vad blockerar?  ".trim();
  assertEquals(promptText(found, "  Vad blockerar?  "), old);
  const base = systemPrompt(["zeus"], []);
  assertEquals(cellSystemPrompt(base, undefined), base);
});

Deno.test("cellens och trådens kontext filtreras server-side på id", () => {
  const c = cellPaths(P);
  assert(c.styrning.startsWith("zeus_cell_styrning?project_id=eq." + P + "&"));
  assert(c.ekonomi.startsWith("zeus_cell_ekonomi?niva=eq.projekt&project_id=eq." + P + "&"));
  const t = tradPaths(T);
  assert(t.trad.startsWith("zeus_tradar?id=eq." + T + "&"));
  assert(t.historik.startsWith("zeus_trad_meddelanden?trad_id=eq." + T + "&") && t.historik.includes("order=skapad_at.desc"));
  assert(t.historik.endsWith("&limit=" + (HISTORY_LIMIT + 1)));
  assert(![c.styrning, c.ekonomi, t.trad, t.historik].some((x) => x.includes("secret")));
});

Deno.test("cellens kontext: steg och budget kvar; okänd budget blir null, aldrig 0", () => {
  const styr = [{ project_id: P, projekt: "Bokning", status: "aktiv", fas: "Bygge", steg: 2, nasta_steg: 3, grind_gron: false, kill_utlosta: [] }];
  const eko = [{ project_id: P, namn: "Bokning", budget_sek: 100, forbrukat_manad_sek: 5, forbrukat_totalt_sek: 37.255, netto_sek: -37.255 }];
  const c = cellContext(styr, eko)!;
  assertEquals([c.projekt, c.steg, c.fas, c.budget_kvar_sek], ["Bokning", 2, "Bygge", 62.75]);
  assertEquals(cellContext(styr, [{ ...eko[0], budget_sek: null }])!.budget_kvar_sek, null);
  assertEquals(cellContext(styr, null)!.budget_kvar_sek, null);
  assertEquals(cellContext(null, null), null);
  assertEquals(cellContext([], [eko[0], eko[0]]), null);
});

Deno.test("trådens historik: äldst först, utan den nyss sparade frågan, kapad", () => {
  const rows = [
    { roll: "agaren", lage: "fraga", text: "Vad saknas?", skapad_at: "3" },
    { roll: "zeus", lage: "fraga", text: "En landningssida.", skapad_at: "2" },
    { roll: "agaren", lage: "bestall", text: "Bygg landningssidan", skapad_at: "1" },
  ];
  assertEquals(historyLines(rows, " Vad saknas? "), ["TOBIAS [bestall]: Bygg landningssidan", "ZEUS [fraga]: En landningssida."]);
  assertEquals(historyLines(rows, "En annan fråga").length, 3);
  assertEquals(historyLines(rows, "x", 1), ["TOBIAS [fraga]: Vad saknas?"]);
  assertEquals(historyLines(null, "x"), []);
  const text = promptText({}, "Vad saknas?", { cell: null, cellMissing: true, history: historyLines(rows, "Vad saknas?") });
  assert(text.includes("CELLENS KONTEXT (JSON):\nsaknas") && text.includes("TRÅDENS HISTORIK") && text.endsWith("FRÅGA FRÅN TOBIAS:\nVad saknas?"));
  assert(cellSystemPrompt("Bas.", { cell: null, cellMissing: true, history: [] }).includes("kunde inte hämtas"));
  assert(cellSystemPrompt("Bas.", { cell: {}, cellMissing: false, history: [] }).includes("inte av dig"));
});

// ---- ideintervjun
const INTERVJU = { contract_version: 1, question: "En sida som visar lediga tvättider", contexts: [], idempotency_key: "intervju-1", intervju: { svar: [], avsluta: false } };
const PAR = { fraga: "För vem?", svar: "Min förening" };
const SAMMANFATTNING = { titel: "Tvättider", problem: "Ingen ser lediga tider", malgrupp: "Boende", mal: "Se och boka en tid", intaktsmodell: "", ingar_inte: [], klart_nar: ["En tid går att boka"], stoppvillkor: "", antaganden: ["Gratis"] };

Deno.test("intervju: ett giltigt anrop går igenom, och det läser ingen Zeus-kontext eller cell", () => {
  assertEquals(validateDialogRequest(INTERVJU), []);
  assertEquals(validateDialogRequest({ ...INTERVJU, intervju: { svar: Array(MAX_FRAGOR).fill(PAR), avsluta: true } }), []);
  assert(validateDialogRequest({ ...INTERVJU, contexts: ["zeus"] }).length > 0);
  assert(validateDialogRequest({ ...INTERVJU, project_id: P }).length > 0);
  // Utan intervju krävs fortfarande en kontext, fast schemat tillåter en tom lista.
  const { intervju: _, ...utan } = INTERVJU;
  assert(validateDialogRequest(utan).includes("ogiltiga contexts"));
});

Deno.test("intervju: trasiga svar nekas", () => {
  for (const intervju of [null, [], {}, { svar: [] }, { svar: [], avsluta: "ja" }, { svar: [{ fraga: "a" }], avsluta: false }, { svar: [{ ...PAR, x: 1 }], avsluta: false },
    { svar: [{ fraga: "a", svar: " " }], avsluta: false }, { svar: [{ fraga: "a", svar: "x".repeat(1001) }], avsluta: false }, { svar: Array(MAX_FRAGOR + 1).fill(PAR), avsluta: false }, { svar: [], avsluta: false, modell: "x" }]) {
    assert(validateDialogRequest({ ...INTERVJU, intervju }).length > 0, JSON.stringify(intervju));
  }
  assertEquals(requestSchema.properties.intervju.properties.svar.maxItems, MAX_FRAGOR);
});

Deno.test("intervju: vid taket eller på ägarens begäran ställs ingen mer fråga", () => {
  const full = { svar: Array(MAX_FRAGOR).fill(PAR), avsluta: false }, fraga = '{"klar":false,"fraga":"En till?"}';
  assert(intervjuSystem(full).includes("Inga fler frågor") && !intervjuSystem({ svar: [], avsluta: false }).includes("Inga fler frågor"));
  assertEquals(tolkaIntervju(fraga, full), null);
  assertEquals(tolkaIntervju(fraga, { svar: [], avsluta: true }), null);
  assertEquals(tolkaIntervju(fraga, { svar: [PAR], avsluta: false }), { klar: false, fraga: "En till?", varfor: null, forslag: null, sammanfattning: null });
  assert(intervjuPrompt(" idé ", { svar: [PAR], avsluta: false }).includes("1. Fråga: För vem?\n   Svar: Min förening"));
  // Ett "vet inte" märks som avgjort, så att samma fråga inte kommer tillbaka.
  assert(intervjuPrompt("idé", { svar: [{ fraga: "Pris?", svar: "Vet inte. Zeus får föreslå." }], avsluta: false }).includes("AVGJORD"));
  assert(!intervjuPrompt("idé", { svar: [PAR], avsluta: false }).includes("AVGJORD"));
});

Deno.test("intervju: sammanfattningen kräver mål och klart när, och det som saknas sägs öppet", () => {
  const i = { svar: [PAR], avsluta: true };
  const r = tolkaIntervju("```json\n" + JSON.stringify({ klar: true, sammanfattning: SAMMANFATTNING }) + "\n```", i)!;
  assertEquals([r.klar, r.fraga, r.sammanfattning!.intaktsmodell, r.sammanfattning!.stoppvillkor], [true, null, "Inte bestämt.", "Inte bestämt."]);
  assertEquals(Object.keys(r).sort(), Object.keys(responseSchema.properties.intervju.properties).sort());
  assertEquals(Object.keys(r.sammanfattning!).sort(), [...responseSchema.properties.intervju.properties.sammanfattning.required].sort());
  for (const fel of ["", "hej", "{trasig}", '{"klar":true}', '{"klar":"ja","fraga":"x"}', JSON.stringify({ klar: true, sammanfattning: { ...SAMMANFATTNING, klart_nar: [] } }), JSON.stringify({ klar: true, sammanfattning: { ...SAMMANFATTNING, mal: " " } })]) {
    assertEquals(tolkaIntervju(fel, i), null, fel);
  }
});
