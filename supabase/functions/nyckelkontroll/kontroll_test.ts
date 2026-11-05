// Deno-tester för nyckelkontrollen: deno test --allow-read supabase/functions/nyckelkontroll/
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import { callerRole, CONTRACT_VERSION, ingenKontroll, kontrollFor, utfall, validateRequest, vertexUtfall } from "./kontroll.ts";

const contracts = new URL("../../../contracts/nyckelkontroll/", import.meta.url);
const read = async (rel: string) => JSON.parse(await Deno.readTextFile(new URL(rel, contracts)));
const ajv = new Ajv2020({ allErrors: true, strict: false });

Deno.test("varje leverantör med automatisk kontroll prövas mot modellistan, nyckeln bara i en header", () => {
  for (const kind of ["anthropic", "openai", "deepinfra", "nebius", "mistral", "moonshot", "gemini_aistudio", "composio", "instantly", "vercel", "supabase", "github", "stripe", "glasser", "deepseek", "xiaomi_mimo"]) {
    const k = kontrollFor(kind, "NYCKEL-123");
    assert(k, kind);
    assert(k!.url.startsWith("https://"), kind);
    assert(!k!.url.includes("NYCKEL-123"), `${kind}: nyckeln får inte stå i adressen`);
    assert(Object.values(k!.headers).some((v) => v.includes("NYCKEL-123")), kind);
  }
  assertEquals(kontrollFor("gemini_vertex_eu", "x"), null);
  assertEquals(kontrollFor("jev", "x")!.url, "https://api.typesafe.ai/v1/models");
  const composio = kontrollFor("composio", "COMPOSIO-TOKEN")!;
  assertEquals(composio.url, "https://backend.composio.dev/api/v3.1/tools?limit=1");
  assertEquals(composio.headers["x-api-key"], "COMPOSIO-TOKEN");
  assertEquals(composio.headers.Accept, "application/json");
  assertEquals(composio.headers["User-Agent"], "Project-Zeus-nyckelkontroll");
  assert(!composio.url.includes("COMPOSIO-TOKEN"));
  const supabase = kontrollFor("supabase", "SUPABASE-TOKEN")!;
  assertEquals(supabase.url, "https://api.supabase.com/v1/projects");
  assertEquals(supabase.headers.Accept, "application/json");
  assertEquals(supabase.headers["User-Agent"], "Project-Zeus-nyckelkontroll");
  assertEquals(supabase.headers.Authorization, "Bearer SUPABASE-TOKEN");
  const github = kontrollFor("github", "GITHUB-TOKEN")!;
  assertEquals(github.url, "https://api.github.com/user");
  assertEquals(github.headers.Accept, "application/vnd.github+json");
  assertEquals(github.headers["X-GitHub-Api-Version"], "2022-11-28");
  assertEquals(github.headers["User-Agent"], "Project-Zeus-nyckelkontroll");
  assertEquals(github.headers.Authorization, "Bearer GITHUB-TOKEN");
});

Deno.test("225: DeepSeek och MiMo prövas mot sina modellistor, Qodo har ingen kontroll och blir okänd", () => {
  assertEquals(kontrollFor("deepseek", "K")!.url, "https://api.deepseek.com/models");
  assertEquals(kontrollFor("xiaomi_mimo", "K")!.url, "https://api.xiaomimimo.com/v1/models");
  // Adresserna är fasta: en inställning styr inte om nyckeln.
  assertEquals(kontrollFor("deepseek", "K", "https://evil.example")!.url, "https://api.deepseek.com/models");
  assertEquals(kontrollFor("xiaomi_mimo", "K", "https://evil.example")!.url, "https://api.xiaomimimo.com/v1/models");
  assertEquals(utfall("deepseek", 200).status, "fungerar");
  assertEquals(utfall("xiaomi_mimo", 401).status, "fel_nyckel");
  assertEquals(kontrollFor("qodo", "K"), null);
  const q = ingenKontroll("qodo");
  assertEquals(q.status, "okant");
  assert(q.detalj.includes("Qodo-pilotens körning"));
});

Deno.test("svar blir rätt status", () => {
  assertEquals(utfall("anthropic", 200).status, "fungerar");
  assertEquals(utfall("anthropic", 401).status, "fel_nyckel");
  assertEquals(utfall("openai", 403).status, "fel_nyckel");
  assertEquals(utfall("openai", 402).status, "saldo_slut");
  assertEquals(utfall("openai", 500).status, "okant");
  assertEquals(utfall("openai", null).status, "okant");
  assertEquals(ingenKontroll("stripe").status, "okant");
});

Deno.test("anrop och svar följer kontraktet", async () => {
  const req = ajv.compile(await read("request.schema.json"));
  const res = ajv.compile(await read("response.schema.json"));
  for (const body of [{ contract_version: CONTRACT_VERSION }, { contract_version: CONTRACT_VERSION, secret_id: "0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b" }]) {
    assertEquals(validateRequest(body), []);
    assert(req(body), JSON.stringify(req.errors));
  }
  assert(validateRequest({ contract_version: CONTRACT_VERSION, secret_id: "x" }).length > 0);
  assert(!req({ contract_version: CONTRACT_VERSION, secret_id: "x" }));
  assert(res({ contract_version: 2, kontrollerade: 0 }), JSON.stringify(res.errors));
  assert(res({ contract_version: 2, kontrollerade: 1, resultat: [{ secret_id: "0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b", provider: "anthropic", status: "fungerar" }] }));
  assert(!res({ contract_version: 2, kontrollerade: 1, resultat: [{ secret_id: "a", provider: "anthropic", status: "fungerar", nyckel: "sk-x" }] }));
});

Deno.test("rollen läses ur JWT", () => {
  const enc = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, "");
  assertEquals(callerRole(`Bearer ${enc({ alg: "HS256" })}.${enc({ role: "service_role" })}.sig`), "service_role");
  assertEquals(callerRole(null), null);
});

Deno.test("Mistral prövas mot EU-endpointen om inte inställningen säger annat, bara https", () => {
  assertEquals(kontrollFor("mistral", "k")!.url, "https://api.eu.mistral.ai/v1/models");
  assertEquals(kontrollFor("mistral", "k", "https://api.mistral.ai/v1/")!.url, "https://api.mistral.ai/v1/models");
  assertEquals(kontrollFor("mistral", "k", "http://evil.example")!.url, "https://api.eu.mistral.ai/v1/models");
});

Deno.test("Vertex: servicekontot, inloggningen och countTokens blir en status utan något ur nyckeln", () => {
  assertEquals(vertexUtfall({ orsak: "Vertex-nyckeln är inte servicekontots JSON" }).status, "fel_nyckel");
  assertEquals(vertexUtfall({ inloggning: "inloggningen hos Google nekades (HTTP 400 invalid_grant)" }).status, "fel_nyckel");
  assertEquals(vertexUtfall({ region: null }).status, "okant");
  assertEquals(vertexUtfall({ region: "eu", httpStatus: 200 }).status, "fungerar");
  assert(vertexUtfall({ region: "eu", httpStatus: 200 }).detalj.includes("gemini-3.8-flash i eu"));
  assertEquals(vertexUtfall({ region: "eu", httpStatus: 403 }).status, "fel_nyckel");
  assertEquals(vertexUtfall({ region: "europe-west4", httpStatus: 404 }).status, "okant");
  assert(vertexUtfall({ region: "europe-west4", httpStatus: 404 }).detalj.includes("finns inte"));
  assertEquals(vertexUtfall({ region: "eu", httpStatus: 500 }).status, "okant");
  assertEquals(vertexUtfall({ region: "eu", httpStatus: null }).status, "okant");
});

