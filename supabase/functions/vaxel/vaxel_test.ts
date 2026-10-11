// Deno-tester för växeln. Körs i GitHub Actions (kontrakt.yml) och lokalt:
//   deno test --allow-read supabase/functions/vaxel/
// Växelns egen validering prövas mot kontraktets exempel, och dess svar och
// fel valideras med Ajv mot samma JSON-scheman som Sites bygger mot.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  actualCostSek, callerRole, containsSecret, errorBody, errorStatus, estimateCostSek, mapDbError,
  responseBody, routeOrder, shouldFallBack, validateRequest, type VaxelRequest, workspaceAllowed,
} from "./core.ts";

const here = new URL(".", import.meta.url);
const readJson = async (rel: string, base: URL = here) => JSON.parse(await Deno.readTextFile(new URL(rel, base)));
const examples = new URL("../../../contracts/vaxel/examples/", import.meta.url);
const ajv = new Ajv2020({ allErrors: true, strict: false });
const requestSchema = ajv.compile(await readJson("schemas/request.schema.json"));
const responseSchema = ajv.compile(await readJson("schemas/response.schema.json"));
const errorSchema = ajv.compile(await readJson("schemas/error.schema.json"));

Deno.test("växelns validering håller med kontraktet om alla anropsexempel", async () => {
  for await (const entry of Deno.readDir(examples)) {
    if (!entry.name.startsWith("request.")) continue;
    const body = await readJson(entry.name, examples);
    const ours = validateRequest(body).length === 0;
    const contract = requestSchema(body) as boolean;
    assertEquals(ours, contract, `${entry.name}: växeln=${ours}, kontraktet=${contract}`);
    assertEquals(ours, entry.name.includes(".ok."), `${entry.name} har fel utfall`);
  }
});

Deno.test("anrop som anger modell eller saknar arbetsyta underkänns", async () => {
  const ok = await readJson("request.ok.json", examples);
  const withModel = structuredClone(ok);
  withModel.request.model = "claude-opus-5-5";
  assert(validateRequest(withModel).some((e) => e.includes("model")));
  const noWs = structuredClone(ok);
  delete noWs.workspace;
  assert(validateRequest(noWs).includes("saknas: workspace"));
  const badClass = { ...structuredClone(ok), klass: "allt" };
  assert(validateRequest(badClass).includes("okänd klass"));
});

Deno.test("svaret följer kontraktet", async () => {
  const req = await readJson("request.ok.json", examples) as VaxelRequest;
  const body = responseBody({
    anrop_id: "0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b", req, provider: "anthropic", model: "claude-sonnet-5-5",
    steg: 1, content: [{ type: "text", text: "ok" }], stop_reason: "end_turn",
    usage: { input_tokens: 10, output_tokens: 2, cache_read_input_tokens: 5 }, kostnad_sek: 0.001,
  });
  assert(responseSchema(body), JSON.stringify(responseSchema.errors));
});

Deno.test("varje felkod följer kontraktet och har rätt HTTP-status", () => {
  const expected: Record<string, number> = {
    ogiltigt_anrop: 400, obehorig: 401, workspace_ej_tillaten: 403, isolering: 403, ingen_nyckel: 409,
    modell_last: 409, redan_kort: 409, budget_sparr: 402, leverantor_fel: 502, internt_fel: 500,
  };
  for (const [fel, status] of Object.entries(expected)) {
    const body = errorBody(fel as never, "test", "trace-12345678", null);
    assert(errorSchema(body), `${fel}: ${JSON.stringify(errorSchema.errors)}`);
    assertEquals(errorStatus(fel as never), status, fel);
  }
});

Deno.test("databasens spärrar blir rätt felkoder", () => {
  assertEquals(mapDbError("budget_spärr: arbetsytan zeus har ingen budget (0 kr)."), "budget_sparr");
  assertEquals(mapDbError("vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta"), "isolering");
  assertEquals(mapDbError("vaxel_spärr: arbetsytan zeus är låst till anthropic/x"), "modell_last");
  assertEquals(mapDbError('duplicate key value violates unique constraint "zeus_vaxel_log_idempotency"'), "redan_kort");
  assertEquals(mapDbError("vaxel_spärr: arbetsytan zeus är pausad"), "workspace_ej_tillaten");
  assertEquals(mapDbError("något helt annat"), "internt_fel");
});

Deno.test("nycklar i en prompt stoppas", () => {
  assert(containsSecret({ messages: [{ role: "user", content: "min nyckel sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123" }] }));
  assert(containsSecret({ system: "rk_live_abcdefghij1234567890" }));
  assert(!containsSecret({ messages: [{ role: "user", content: "Sammanfatta elpriset i SE3." }] }));
});

Deno.test("bara zeus är påslagen i den tunna versionen", () => {
  assert(workspaceAllowed("zeus"));
  assert(!workspaceAllowed("mingle"));
  assert(!workspaceAllowed("aurefold"));
});

Deno.test("kostnader: uppskattningen är en övre gräns, cache räknas rätt", () => {
  const price = { provider: "anthropic", model: "claude-sonnet-5-5", sek_per_mtok_in: 22, sek_per_mtok_out: 110 };
  const request = { messages: [{ role: "user", content: "x".repeat(3000) }], max_tokens: 1000 };
  const est = estimateCostSek(request, 1000, price);
  const actual = actualCostSek({ input_tokens: 800, output_tokens: 1000 }, price);
  assert(est >= actual, `uppskattning ${est} < verklig ${actual}`);
  // 1 000 000 cachelästa tokens kostar 0,1 × inpriset
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 0, cache_read_input_tokens: 1_000_000 }, price), 2.2);
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 0, cache_creation_input_tokens: 1_000_000 }, price), 27.5);
});

Deno.test("routning: tabellens ordning, och ett lås går före allt", () => {
  const routes = [
    { ordning: 2, provider: "anthropic", model: "b" },
    { ordning: 1, provider: "anthropic", model: "a" },
  ];
  assertEquals(routeOrder(routes, null).map((r) => r.model), ["a", "b"]);
  assertEquals(routeOrder(routes, { provider: "anthropic", model: "låst" }).map((r) => r.model), ["låst"]);
});

Deno.test("nästa modell prövas bara när leverantören inte svarar", () => {
  assert(shouldFallBack(null));
  assert(shouldFallBack(500));
  assert(shouldFallBack(529));
  assert(shouldFallBack(429));
  assert(!shouldFallBack(400));
  assert(!shouldFallBack(401));
});

Deno.test("bara service_role får anropa", () => {
  const enc = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, "");
  const jwt = (role: string) => `Bearer ${enc({ alg: "HS256" })}.${enc({ role })}.sig`;
  assertEquals(callerRole(jwt("service_role")), "service_role");
  assertEquals(callerRole(jwt("anon")), "anon");
  assertEquals(callerRole(null), null);
  assertEquals(callerRole("Bearer inte-en-jwt"), null);
});
