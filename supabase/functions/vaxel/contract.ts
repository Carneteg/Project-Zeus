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

// 228 (Tobias 2026-11-05: DeepSeek och MiMo får aldrig kunddata): standardnej. De här leverantörerna får bara ett
// anrop som hör till ett uppdrag som databasen har märkt som Zeus egen kod (agent_tasks.datakategori = intern_kod),
// utan styrelseprojekt, bara från molnet (exekverare zeus-cloud; arbetaren zeus-worker nekas, den kör aldrig intern
// kod), i Zeus egen cell (projektet project-zeus med zeus_projekt_infra.sjalv och exakt Carneteg/Project-Zeus; växeln
// slår upp det själv med rpc/zeus_vaxel_egen_cell, aldrig ur anropet) i arbetsytan zeus eller projekt.
// Anroparnamnet (exekverare) är ett påstående från anroparen: servernyckeln visar att det är en exekverare, inte
// vilken. Skyddet vilar därför på bindningen i databasen: uppdraget märkt intern_kod (bara när det väntar, pending),
// status claimed eller running, och en byggorder i cellen som pekar på uppdraget och bygger eller granskas.
// Allt annat nekas, även ett anrop utan task_id och ett uppdrag som inte går att läsa (kunddataSkip i core.ts).
// Gäller varje steg: förstahand, reserv, toppmodeller och orderlås.
export const KUNDDATASPARR = ["deepseek", "xiaomi_mimo"];
export const KUNDDATA_CELLENS_ARBETSYTOR = ["zeus", "projekt"];
export const KUNDDATA_NYCKEL_ARBETSYTA = "zeus";
export const KUNDDATA_TILLATNA_ANROPARE = ["zeus-cloud"];
