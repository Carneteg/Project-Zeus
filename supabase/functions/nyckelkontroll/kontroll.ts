// Nyckelkontrollens rena logik (spec 9): vilken kostnadsfri adress varje
// leverantör prövas mot och hur svaret blir en status. Inget nätverk här.

export const CONTRACT_VERSION = 2;

export type Kontroll = { url: string; headers: Record<string, string> };

/** Mistrals standardadress: EU-endpointen (ADR-001). Inställningen
 *  leverantor.mistral.bas_url gäller när den finns. */
export const MISTRAL_BAS = "https://api.eu.mistral.ai/v1";

/** Leverantörens modellista: kostar inga tokens och kräver en giltig nyckel.
 *  basUrl kommer ur zeus_installningar (leverantor.<id>.bas_url), bara https. */
export function kontrollFor(kind: string, key: string, basUrl?: string | null): Kontroll | null {
  const bearer = { Authorization: `Bearer ${key}` };
  switch (kind) {
    case "anthropic":
      return { url: "https://api.anthropic.com/v1/models", headers: { "x-api-key": key, "anthropic-version": "2023-06-01" } };
    case "openai":
      return { url: "https://api.openai.com/v1/models", headers: bearer };
    case "deepinfra":
      return { url: "https://api.deepinfra.com/v1/openai/models", headers: bearer };
    case "nebius":
      return { url: "https://api.tokenfactory.nebius.com/v1/models", headers: bearer };
    case "mistral": {
      const bas = basUrl && basUrl.startsWith("https://") ? basUrl : MISTRAL_BAS;
      return { url: `${bas.replace(/\/+$/, "")}/models`, headers: bearer };
    }
    case "moonshot":
      return { url: "https://api.moonshot.ai/v1/models", headers: bearer };
    case "deepseek":
      // 225: GET /models (api-docs.deepseek.com) kostar inga tokens. Fast adress, nyckeln bara i Authorization.
      return { url: "https://api.deepseek.com/models", headers: bearer };
    case "xiaomi_mimo":
      // 225: List Models (mimo.mi.com): Bearer godtas bredvid api-key. Fast adress.
      return { url: "https://api.xiaomimimo.com/v1/models", headers: bearer };
    case "gemini_aistudio":
      return { url: "https://generativelanguage.googleapis.com/v1beta/models", headers: { "x-goog-api-key": key } };
    case "jev":
      return { url: "https://api.typesafe.ai/v1/models", headers: bearer };
    case "composio":
      // Composio: läs verktygskatalogen med projektets API-nyckel.
      // Endast ett objekt begärs; nyckeln finns bara i x-api-key.
      return {
        url: "https://backend.composio.dev/api/v3.1/tools?limit=1",
        headers: {
          "x-api-key": key,
          Accept: "application/json",
          "User-Agent": "Project-Zeus-nyckelkontroll",
        },
      };
    case "instantly":
      // Utskick (079): kontolistan kostar inget och kräver en giltig nyckel.
      return { url: "https://api.instantly.ai/api/v2/accounts?limit=1", headers: bearer };
    case "vercel":
      // Projektbygget (081): den inloggade användaren, kostar inget.
      return { url: "https://api.vercel.com/v2/user", headers: bearer };
    case "supabase":
      // Supabase Management API: projektlistan är läsande och verifierar en PAT.
      // Nyckeln finns bara i Authorization; inga projektdetaljer sparas eller returneras.
      return {
        url: "https://api.supabase.com/v1/projects",
        headers: {
          Authorization: `Bearer ${key}`,
          Accept: "application/json",
          "User-Agent": "Project-Zeus-nyckelkontroll",
        },
      };
    case "github":
      // GitHub: den autentiserade användaren. GET /user är läsande och kostnadsfritt.
      // GitHub kräver sitt versionshuvud; nyckeln finns bara i Authorization.
      return {
        url: "https://api.github.com/user",
        headers: {
          Authorization: `Bearer ${key}`,
          Accept: "application/vnd.github+json",
          "X-GitHub-Api-Version": "2022-11-28",
          "User-Agent": "Project-Zeus-nyckelkontroll",
        },
      };
    case "stripe":
      // Försäljningen (083): produktlistan, som den begränsade nyckeln får läsa.
      return { url: "https://api.stripe.com/v1/products?limit=1", headers: bearer };
    case "glasser":
      // Marknadsdata (117): saldot kostar inget och kräver en giltig nyckel.
      return { url: "https://api.glasser.ai/v1/balance", headers: bearer };
    default:
      return null; // gemini_vertex_eu har en egen väg (vertexUtfall); övriga: ingen automatisk kontroll än
  }
}

/** Modellen som Vertex-kontrollen räknar tokens för (countTokens kostar inget). */
export const VERTEX_KONTROLLMODELL = "gemini-3.8-flash";

/** Vertex-kontrollens steg till status: servicekontot läses, inloggningen hos
 *  Google görs och countTokens anropas i regionen. Detaljen innehåller aldrig
 *  något ur nyckeln. */
export function vertexUtfall(
  steg: { orsak: string } | { inloggning: string } | { region: null } | { region: string; httpStatus: number | null },
): Utfall {
  const k = "gemini_vertex_eu";
  if ("orsak" in steg) return { status: "fel_nyckel", detalj: `${k}: ${steg.orsak}` };
  if ("inloggning" in steg) return { status: "fel_nyckel", detalj: `${k}: ${steg.inloggning}` };
  if (steg.region === null) return { status: "okant", detalj: `${k}: leverantor.gemini_vertex_eu.region är inte en EU-region` };
  const { region, httpStatus } = steg as { region: string; httpStatus: number | null };
  const vad = `countTokens för ${VERTEX_KONTROLLMODELL} i ${region}`;
  if (httpStatus === null) return { status: "okant", detalj: `${k}: inget svar på ${vad}` };
  if (httpStatus >= 200 && httpStatus < 300) return { status: "fungerar", detalj: `${k}: ${vad} svarade ${httpStatus}` };
  if (httpStatus === 401 || httpStatus === 403) {
    return { status: "fel_nyckel", detalj: `${k}: Google nekade ${vad} (${httpStatus}); servicekontot saknar rollen eller API:t är avstängt` };
  }
  if (httpStatus === 404) return { status: "okant", detalj: `${k}: modellen finns inte i ${region} (404)` };
  return { status: "okant", detalj: `${k}: oväntat svar ${httpStatus} på ${vad}, prövas igen senare` };
}

export type Utfall = { status: "fungerar" | "fel_nyckel" | "saldo_slut" | "okant"; detalj: string };

/** HTTP-svar (null = inget svar) till nyckelns status. */
export function utfall(kind: string, httpStatus: number | null): Utfall {
  if (httpStatus === null) return { status: "okant", detalj: `${kind}: inget svar från leverantören` };
  if (httpStatus >= 200 && httpStatus < 300) return { status: "fungerar", detalj: `${kind}: modellistan svarade ${httpStatus}` };
  if (httpStatus === 401 || httpStatus === 403) return { status: "fel_nyckel", detalj: `${kind}: nyckeln avvisades (${httpStatus})` };
  if (httpStatus === 402) return { status: "saldo_slut", detalj: `${kind}: saldot är slut (402)` };
  return { status: "okant", detalj: `${kind}: oväntat svar ${httpStatus}, prövas igen senare` };
}

export function ingenKontroll(kind: string): Utfall {
  if (kind === "qodo") {
    // 225: Qodo har ingen dokumenterad kostnadsfri kontroll av en nyckel. Nyckeln prövas först när
    // Qodo-piloten körs (docs/specs/MODELLROLLER.md); statusen är okänd tills dess.
    return { status: "okant", detalj: "qodo: ingen kostnadsfri kontroll finns; nyckeln prövas först i Qodo-pilotens körning" };
  }
  return { status: "okant", detalj: `${kind}: ingen automatisk kontroll för den här leverantören än` };
}

/** Rollen i anroparens JWT (gatewayn har kontrollerat signaturen). */
export function callerRole(authHeader: string | null): string | null {
  const token = (authHeader ?? "").replace(/^Bearer\s+/i, "");
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const json = atob(parts[1].replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(parts[1].length / 4) * 4, "="));
    return JSON.parse(json).role ?? null;
  } catch {
    return null;
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/** Kontrollera anropet mot contracts/nyckelkontroll/request.schema.json. */
export function validateRequest(body: unknown): string[] {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return ["anropet ska vara ett JSON-objekt"];
  const b = body as Record<string, unknown>;
  const e: string[] = [];
  for (const k of Object.keys(b)) if (!(["contract_version", "secret_id"].includes(k))) e.push(`okänt fält: ${k}`);
  if (b.contract_version !== CONTRACT_VERSION) e.push("fel contract_version");
  if (b.secret_id != null && !(typeof b.secret_id === "string" && UUID.test(b.secret_id))) e.push("ogiltigt secret_id");
  return e;
}

