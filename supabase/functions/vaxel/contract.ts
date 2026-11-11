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
  "koda-stor", "granska", "research", "bild/media", "las-stor", "typat_beslut",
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
// 244 (Tobias 2026-11-06: "bygg så att open ai och ai studio också kan bygga"): openai och gemini_aistudio, i samma
// ordning som contracts/providers.json (kontraktstestet jämför listorna).
// 247 (Tobias 2026-11-06, Jev-profilen: "yes, it is a working key. Yes to production"): jev, bara i klassen
// typat_beslut (jev.ts). Samma ordning som contracts/providers.json.
export const IMPLEMENTERADE = ["anthropic", "openai", "gemini_aistudio", "gemini_vertex_eu", "moonshot", "mistral", "jev", "deepseek", "xiaomi_mimo"];

// Leverantörer som anropas i OpenAI-format (översätts i core.ts). Gemini via
// Vertex AI (_shared/vertex.ts) använder samma format med egen inloggning och adress.
// Övriga implementerade använder Anthropics Messages API.
// 225: DeepSeek och Xiaomi MiMo (docs/specs/MODELLROLLER.md) i OpenAI-format. Bilder översätts inte än, så
// MiMos bild-, ljud- och videoförmåga används inte genom växeln; ett sådant anrop hoppar över modellen.
// 244: OpenAI (Chat Completions på api.openai.com) och Gemini via AI Studio (Googles OpenAI-kompatibla endpoint på
// generativelanguage.googleapis.com, nyckeln som Bearer) går i samma format; se openAIHeaders i core.ts.
export const OPENAI_FORMAT = ["openai", "gemini_aistudio", "mistral", "moonshot", "deepseek", "xiaomi_mimo"];

// 228 (Tobias 2026-11-05: spärren för personuppgifter tas bort, för alla leverantörer): växeln har ingen
// personuppgiftsspärr. 225:s PERSONUPPGIFTSSPARR, personuppgiftSkip och fältet utan_personuppgifter är borttagna, så
// spärren kan inte komma tillbaka genom en flagga i databasen. Ett anrop med fältet nekas som okänt fält.

// 241 (Tobias 2026-11-06: "jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar"):
// växeln har ingen kunddataspärr. 228:s KUNDDATASPARR, KUNDDATA_VILLKOR, kunddataSkip och cellundantaget (nyckeln
// för DeepSeek och MiMo i arbetsytan zeus) är borttagna; DeepSeek och MiMo prövas som alla andra leverantörer, med
// anropets arbetsyta, dess tillåtna leverantörer och dess nyckel. Klassen las-stor går fortfarande bara till Vertex
// AI i EU, och ingen nyckel skickas till någon leverantör (containsSecret).
