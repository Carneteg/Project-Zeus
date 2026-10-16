// Deno-tester för Gemini via Vertex AI i EU (vertex.ts). Inget nätverk:
// Googles tokenadress ersätts av en fejkad fetch, och servicekontot är en
// nyckel som genereras i testet.
import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1.0.13";
import { toOpenAIChat } from "./core.ts";
import { IMPLEMENTERADE } from "./contract.ts";
import {
  clearTokenCache, GOOGLE_TOKEN_URL, parseServiceAccount, type ServiceAccount, signedAssertion, VERTEX,
  vertexCountTokensUrl, vertexModel, vertexRegion, vertexToken, vertexUrl,
} from "../_shared/vertex.ts";

const pair = await crypto.subtle.generateKey(
  { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
  true, ["sign", "verify"],
);
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
const b64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n");
const PEM = `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----\n`;
const FILE = {
  type: "service_account", project_id: "zeus-test-123", private_key_id: "abcd1234",
  private_key: PEM, client_email: "zeus-vaxel@zeus-test-123.iam.gserviceaccount.com",
  token_uri: GOOGLE_TOKEN_URL,
};
const SA = parseServiceAccount(JSON.stringify(FILE)) as ServiceAccount;

const unb64 = (s: string): Uint8Array<ArrayBuffer> => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(s.length / 4) * 4, "=")),
  (c) => c.charCodeAt(0));

Deno.test("Vertex är implementerad och går i OpenAI-format med förlagets namn", () => {
  assert(IMPLEMENTERADE.includes("gemini_vertex_eu"));
  assertEquals(VERTEX, ["gemini_vertex_eu"]);
  assertEquals(vertexModel("gemini-3.8-flash-lite"), "google/gemini-3.8-flash-lite");
  assertEquals(vertexModel("google/gemini-3.8-flash"), "google/gemini-3.8-flash");
  const t = toOpenAIChat({ system: "s", messages: [{ role: "user", content: "hej" }], max_tokens: 10 },
                         vertexModel("gemini-3.8-flash-lite"));
  assert("body" in t);
  assertEquals((t as { body: Record<string, unknown> }).body.model, "google/gemini-3.8-flash-lite");
});

Deno.test("servicekontot kontrolleras innan något skickas", () => {
  assert(!("orsak" in parseServiceAccount(JSON.stringify(FILE))));
  assertEquals(SA.project_id, "zeus-test-123");
  const bad = (patch: Record<string, unknown>) => parseServiceAccount(JSON.stringify({ ...FILE, ...patch }));
  assert("orsak" in parseServiceAccount("inte json"));
  assert("orsak" in bad({ type: "authorized_user" }));
  assert("orsak" in bad({ client_email: "tobias@gmail.com" }));
  assert("orsak" in bad({ private_key: "sk-ant-x" }));
  assert("orsak" in bad({ project_id: "X" }));
  // Den signerade inloggningen får aldrig skickas någon annanstans än till Google.
  assert("orsak" in bad({ token_uri: "https://evil.example/token" }));
  const { token_uri: _, ...utanTokenUri } = FILE;
  assert(!("orsak" in parseServiceAccount(JSON.stringify(utanTokenUri))));
});

Deno.test("bara en EU-region godtas, och adressen byggs i den", () => {
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "europe-west4" }), "europe-west4");
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "europe-north1" }), "europe-north1");
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "us-central1" }), null);
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "europe-west4.evil.com/x" }), null);
  assertEquals(vertexRegion({}), null);
  assertEquals(vertexUrl("europe-west4", "zeus-test-123"),
    "https://europe-west4-aiplatform.googleapis.com/v1/projects/zeus-test-123/locations/europe-west4/endpoints/openapi/chat/completions");
});

Deno.test("multiregionen eu godtas och går till Googles EU-värd, us och global nekas", () => {
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "eu" }), "eu");
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "us" }), null);
  assertEquals(vertexRegion({ "leverantor.gemini_vertex_eu.region": "global" }), null);
  assertEquals(vertexUrl("eu", "zeus-test-123"),
    "https://aiplatform.eu.rep.googleapis.com/v1/projects/zeus-test-123/locations/eu/endpoints/openapi/chat/completions");
  assertEquals(vertexCountTokensUrl("eu", "zeus-test-123", "google/gemini-3.8-flash"),
    "https://aiplatform.eu.rep.googleapis.com/v1/projects/zeus-test-123/locations/eu/publishers/google/models/gemini-3.8-flash:countTokens");
});

Deno.test("inloggningen är ett RS256-JWT för Googles tokenadress som går att verifiera", async () => {
  const jwt = await signedAssertion(SA, 1_800_000_000);
  const [h, c, s] = jwt.split(".");
  assertEquals(JSON.parse(new TextDecoder().decode(unb64(h))), { alg: "RS256", typ: "JWT" });
  const claims = JSON.parse(new TextDecoder().decode(unb64(c)));
  assertEquals(claims, {
    iss: SA.client_email, scope: "https://www.googleapis.com/auth/cloud-platform",
    aud: GOOGLE_TOKEN_URL, iat: 1_800_000_000, exp: 1_800_003_600,
  });
  assert(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", pair.publicKey, unb64(s), new TextEncoder().encode(`${h}.${c}`)));
  assert(!jwt.includes("PRIVATE"));
});

Deno.test("åtkomsttoken hämtas en gång och återanvänds tills strax före utgång", async () => {
  clearTokenCache();
  const calls: { url: string; body: string }[] = [];
  const fake = ((url: string, init: RequestInit) => {
    calls.push({ url, body: String(init.body) });
    return Promise.resolve(new Response(JSON.stringify({ access_token: `ya29.t${calls.length}`, expires_in: 3600 }),
                                        { status: 200 }));
  }) as unknown as typeof fetch;
  const t0 = 1_800_000_000_000;
  assertEquals(await vertexToken(SA, fake, t0), "ya29.t1");
  assertEquals(await vertexToken(SA, fake, t0 + 60_000), "ya29.t1");
  assertEquals(calls.length, 1);
  assertEquals(calls[0].url, GOOGLE_TOKEN_URL);
  const form = new URLSearchParams(calls[0].body);
  assertEquals(form.get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
  assert(!calls[0].body.includes("PRIVATE"));
  // Fem minuter före utgång hämtas en ny.
  assertEquals(await vertexToken(SA, fake, t0 + 3_300_000), "ya29.t2");
  clearTokenCache();
});

Deno.test("en nekad inloggning ger ett fel utan något ur nyckeln", async () => {
  clearTokenCache();
  const nej = (() => Promise.resolve(new Response(JSON.stringify({ error: "invalid_grant" }), { status: 400 }))) as
    unknown as typeof fetch;
  const err = await assertRejects(() => vertexToken(SA, nej, 1_800_000_000_000));
  const msg = String((err as Error).message);
  assert(msg.includes("400") && msg.includes("invalid_grant"), msg);
  assert(!msg.includes(SA.private_key.slice(40, 80)));
  assert(!msg.includes("PRIVATE"));
});
