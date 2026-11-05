// Växelns kontrakt v2 (contracts/vaxel/). Kontraktstestet i
// tests/test_contracts.py kontrollerar att versionen här är samma som
// contracts/VERSION och att schemas/ är byte för byte lika med contracts/.
//
// Här ligger bara kontraktet och vad koden kan. Allt som styr driften
// (vilka arbetsytor som får använda växeln, tillåtna leverantörer, routning,
// trösklar, nödstopp) ligger i databasen och ändras i Kommandobryggan (0.10).

export const CONTRACT_VERSION = 2;

export const KLASSER = [
  "klassa", "sammanfatta", "skriva", "koda-liten",
  "koda-stor", "granska", "research", "bild/media", "las-stor",
] as const;
export type Klass = typeof KLASSER[number];

export const FEL_HTTP = {
  ogiltigt_anrop: 400,
  obehorig: 401,
  workspace_ej_tillaten: 403,
  isolering: 403,
  ingen_nyckel: 409,
  modell_last: 409,
  redan_kort: 409,
  ingen_modell: 409,
  budget_sparr: 402,
  nodstopp: 503,
  // 223: klassen las-stor kunde inte anropa Vertex AI i EU. Ingen annan leverantör prövas (hårt stopp).
  las_stor_eu_nere: 503,
  leverantor_fel: 502,
  internt_fel: 500,
} as const;
export type Fel = keyof typeof FEL_HTTP;

// Leverantörer som den här koden kan anropa (contracts/providers.json,
// kan_anropas_av_vaxeln). Det är en egenskap hos koden, inte en inställning:
// övriga leverantörer i routningen hoppas över och loggas (0.8).
export const IMPLEMENTERADE = ["anthropic", "gemini_vertex_eu", "moonshot", "mistral", "deepseek", "xiaomi_mimo"];

// Leverantörer som anropas i OpenAI-format (översätts i core.ts). Gemini via
// Vertex AI (_shared/vertex.ts) använder samma format med egen inloggning och adress.
// Övriga implementerade använder Anthropics Messages API.
// 225: DeepSeek och Xiaomi MiMo (docs/specs/MODELLROLLER.md) i OpenAI-format. Bilder översätts inte än, så
// MiMos bild-, ljud- och videoförmåga används inte genom växeln; ett sådant anrop hoppar över modellen.
export const OPENAI_FORMAT = ["mistral", "moonshot", "deepseek", "xiaomi_mimo"];

// 225 (granskningen P2-1): de här leverantörerna får bara ett anrop som uttryckligen sätter
// utan_personuppgifter: true, så länge zeus_providers.personuppgifter_ok är false för dem. Utan flaggan hoppas de
// över, även som reserv. Regeln gäller i dag bara de nya leverantörerna: att låta den gälla Moonshot, Mistral och
// övriga med personuppgifter_ok = false ändrar nuvarande byggvägar och är ett eget ägarbeslut.
// 228 (Tobias 2026-11-05: spärren för personuppgifter tas bort): personuppgifter_ok = true för båda, så spärren
// släpper igenom dem. Listan står kvar för att en leverantör som får flaggan false igen spärras på samma sätt.
export const PERSONUPPGIFTSSPARR = ["deepseek", "xiaomi_mimo"];
