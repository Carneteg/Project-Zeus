// Gemini via Vertex AI i EU (leverantören gemini_vertex_eu, Tobias beslut
// 2026-10-12). Nyckeln i Vault är servicekontots JSON-fil
// (contracts/providers.json, servicekonto_json). Växeln loggar in hos Google
// med ett signerat JWT (RS256) och får en åtkomsttoken som gäller en timme.
// Anropet går till Vertex OpenAI-kompatibla endpoint i den EU-region som
// inställningen leverantor.gemini_vertex_eu.region anger, och översätts med
// samma kod som Mistral (core.ts). "eu" är Googles multiregion i EU
// (aiplatform.eu.rep.googleapis.com): gemini-3.8-flash och
// gemini-3.5-flash-lite finns bara där, inte i en enskild region (072).
// Nyckelkontrollen använder samma inloggning, därför ligger filen i _shared.
//
// Nyckeln lämnar aldrig funktionen: inget fel här innehåller något ur den,
// och den signerade inloggningen skickas bara till Googles tokenadress.

export const VERTEX = ["gemini_vertex_eu"];
export const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const SCOPE = "https://www.googleapis.com/auth/cloud-platform";

export type ServiceAccount = { client_email: string; private_key: string; project_id: string };

/** Servicekontots JSON, eller en orsak att hoppa över modellen. */
export function parseServiceAccount(text: string): ServiceAccount | { orsak: string } {
  let sa: Record<string, unknown>;
  try { sa = JSON.parse(text); } catch { return { orsak: "Vertex-nyckeln är inte servicekontots JSON" }; }
  if (typeof sa !== "object" || sa === null || sa.type !== "service_account") {
    return { orsak: "Vertex-nyckeln saknar type=service_account" };
  }
  const email = sa.client_email, key = sa.private_key, project = sa.project_id;
  if (typeof email !== "string" || !/^[^@\s]+@[a-z0-9-]+\.iam\.gserviceaccount\.com$/.test(email)) {
    return { orsak: "Vertex-nyckelns client_email är inte ett servicekonto" };
  }
  if (typeof key !== "string" || !key.includes("-----BEGIN PRIVATE KEY-----")) {
    return { orsak: "Vertex-nyckelns private_key saknas eller har fel format" };
  }
  if (typeof project !== "string" || !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(project)) {
    return { orsak: "Vertex-nyckelns project_id är ogiltigt" };
  }
  // Inloggningen skickas bara till Google, oavsett vad filen anger.
  if (sa.token_uri !== undefined && sa.token_uri !== GOOGLE_TOKEN_URL) {
    return { orsak: "Vertex-nyckelns token_uri är inte Googles" };
  }
  return { client_email: email, private_key: key, project_id: project };
}

/** EU-regionen ur inställningen ("eu" eller europe-…), annars null. */
export function vertexRegion(settings: Record<string, unknown>): string | null {
  const v = settings["leverantor.gemini_vertex_eu.region"];
  return typeof v === "string" && /^(eu|europe-[a-z]+[0-9]+)$/.test(v) ? v : null;
}

/** Värd och projektväg i regionen; multiregionen eu har en egen värd. */
export function vertexBase(region: string, project: string): string {
  const host = region === "eu" ? "aiplatform.eu.rep.googleapis.com" : `${region}-aiplatform.googleapis.com`;
  return `https://${host}/v1/projects/${project}/locations/${region}`;
}

/** Vertex OpenAI-kompatibla chat completions i regionen. */
export function vertexUrl(region: string, project: string): string {
  return `${vertexBase(region, project)}/endpoints/openapi/chat/completions`;
}

/** countTokens för en modell: kostnadsfritt, men kräver samma inloggning och
 *  rättighet som ett vanligt anrop. Används av nyckelkontrollen. */
export function vertexCountTokensUrl(region: string, project: string, model: string): string {
  return `${vertexBase(region, project)}/publishers/google/models/${model.replace(/^google\//, "")}:countTokens`;
}

/** Vertex vill ha förlagets namn framför modellen. */
export function vertexModel(model: string): string {
  return model.startsWith("google/") ? model : `google/${model}`;
}

const b64url = (bytes: Uint8Array): string =>
  btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlText = (s: string) => b64url(new TextEncoder().encode(s));

function pemToDer(pem: string): Uint8Array<ArrayBuffer> {
  const body = pem.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
}

/** Det signerade inloggnings-JWT:t (RS256) för servicekontot. */
export async function signedAssertion(sa: ServiceAccount, nowSec: number): Promise<string> {
  const header = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64urlText(JSON.stringify({
    iss: sa.client_email, scope: SCOPE, aud: GOOGLE_TOKEN_URL, iat: nowSec, exp: nowSec + 3600,
  }));
  const key = await crypto.subtle.importKey(
    "pkcs8", pemToDer(sa.private_key), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  return `${header}.${claims}.${b64url(new Uint8Array(sig))}`;
}

type Token = { token: string; expiresAt: number };
const cache = new Map<string, Token>();

/** Åtkomsttoken för servicekontot, återanvänd tills fem minuter före utgång.
 *  Kastar ett fel utan något ur nyckeln när Google säger nej. */
export async function vertexToken(sa: ServiceAccount, fetchFn: typeof fetch = fetch,
                                  nowMs: number = Date.now()): Promise<string> {
  const cacheKey = `${sa.client_email}:${sa.private_key.length}:${sa.private_key.slice(-40)}`;
  const hit = cache.get(cacheKey);
  if (hit && hit.expiresAt - 300_000 > nowMs) return hit.token;
  const assertion = await signedAssertion(sa, Math.floor(nowMs / 1000));
  const res = await fetchFn(GOOGLE_TOKEN_URL, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }).toString(),
    signal: AbortSignal.timeout(20_000),
  });
  let data: Record<string, unknown> = {};
  try { data = await res.json(); } catch { /* inget JSON-svar */ }
  if (!res.ok || typeof data.access_token !== "string") {
    throw new Error(`inloggningen hos Google nekades (HTTP ${res.status} ${String(data.error ?? "")})`.trim());
  }
  const ttl = Number(data.expires_in) > 0 ? Number(data.expires_in) * 1000 : 3_600_000;
  cache.set(cacheKey, { token: data.access_token, expiresAt: nowMs + ttl });
  return data.access_token;
}

/** Bara för tester. */
export function clearTokenCache(): void {
  cache.clear();
}
