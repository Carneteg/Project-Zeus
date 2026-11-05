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

// 228 (Tobias 2026-11-05: spärren för personuppgifter tas bort, för alla leverantörer): växeln har ingen
// personuppgiftsspärr. 225:s PERSONUPPGIFTSSPARR, personuppgiftSkip och fältet utan_personuppgifter är borttagna, så
// spärren kan inte komma tillbaka genom en flagga i databasen. Ett anrop med fältet nekas som okänt fält.

// 228 (Tobias 2026-11-05: kunddata ingår inte i beslutet): de här leverantörerna får aldrig kunddata. Växeln hoppar
// över dem (kunddataSkip i core.ts) i varje steg, även reserv och orderlås, när anropet kommer från Zeus-dialogen
// (ägarens och kundernas fritext), från en annan arbetsyta än zeus (projekt och kundarbetsytor) eller hör till ett
// uppdrag med projekt. Kvar: arbetsytan zeus, intern kod och interna jobb utan projekt.
export const KUNDDATASPARR = ["deepseek", "xiaomi_mimo"];
export const KUNDDATA_ARBETSYTA = "zeus";
export const KUNDDATA_ANROPARE = ["zeus-dialog"];
