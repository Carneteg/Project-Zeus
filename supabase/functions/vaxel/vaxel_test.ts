// Deno-tester för växeln. Körs i GitHub Actions (kontrakt.yml) och lokalt:
//   deno test --allow-read supabase/functions/vaxel/
// Växelns egen validering prövas mot kontraktets exempel, och dess svar och
// fel valideras med Ajv mot samma JSON-scheman som Sites bygger mot.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  actualCostSek, callerRole, containsSecret, errorBody, errorStatus, estimateCostSek, mapDbError, planRoutes,
  responseBody, settingInt, shouldFallBack, skipReason, useTopp, validateRequest, type VaxelRequest,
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
  assert(validateRequest({ ...structuredClone(ok), underkannanden: 11 }).includes("underkannanden ska vara 0–10"));
  assertEquals(validateRequest({ ...structuredClone(ok), underkannanden: 2 }), []);
});

Deno.test("svaret följer kontraktet", async () => {
  const req = await readJson("request.ok.json", examples) as VaxelRequest;
  const body = responseBody({
    anrop_id: "0b2c3d4e-5f60-4718-8a9b-0c1d2e3f4a5b", req, provider: "anthropic", model: "claude-sonnet-5-5",
    steg: 3, topp: false, content: [{ type: "text", text: "ok" }], stop_reason: "end_turn",
    usage: { input_tokens: 10, output_tokens: 2, cache_read_input_tokens: 5 }, kostnad_sek: 0.001,
    hoppade: [{ provider: "gemini_aistudio", model: "gemini-3.8-flash", orsak: "växeln saknar kod för leverantören än" }],
  });
  assert(responseSchema(body), JSON.stringify(responseSchema.errors));
});

Deno.test("varje felkod följer kontraktet och har rätt HTTP-status", () => {
  const expected: Record<string, number> = {
    ogiltigt_anrop: 400, obehorig: 401, workspace_ej_tillaten: 403, isolering: 403, ingen_nyckel: 409,
    modell_last: 409, redan_kort: 409, ingen_modell: 409, budget_sparr: 402, nodstopp: 503,
    leverantor_fel: 502, internt_fel: 500,
  };
  for (const [fel, status] of Object.entries(expected)) {
    const body = errorBody(fel as never, "test", "trace-12345678", null);
    assert(errorSchema(body), `${fel}: ${JSON.stringify(errorSchema.errors)}`);
    assertEquals(errorStatus(fel as never), status, fel);
  }
  const withSkips = errorBody("ingen_modell", "test", "trace-12345678", null,
    [{ provider: "moonshot", model: "kimi-k3", orsak: "leverantören är inte tillåten i arbetsytan" }]);
  assert(errorSchema(withSkips), JSON.stringify(errorSchema.errors));
});

Deno.test("databasens spärrar blir rätt felkoder", () => {
  assertEquals(mapDbError("budget_spärr: arbetsytan zeus har ingen budget (0 kr)."), "budget_sparr");
  assertEquals(mapDbError("vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta"), "isolering");
  assertEquals(mapDbError("vaxel_spärr: arbetsytan zeus är låst till anthropic/x"), "modell_last");
  assertEquals(mapDbError('duplicate key value violates unique constraint "zeus_vaxel_log_idempotency"'), "redan_kort");
  assertEquals(mapDbError("vaxel_spärr: arbetsytan zeus är pausad"), "workspace_ej_tillaten");
  assertEquals(mapDbError("vaxel_spärr: leverantören moonshot är inte tillåten i arbetsytan mingle"), "workspace_ej_tillaten");
  assertEquals(mapDbError("något helt annat"), "internt_fel");
});

Deno.test("nycklar i en prompt stoppas", () => {
  assert(containsSecret({ messages: [{ role: "user", content: "min nyckel sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123" }] }));
  assert(containsSecret({ system: "rk_live_abcdefghij1234567890" }));
  assert(!containsSecret({ messages: [{ role: "user", content: "Sammanfatta elpriset i SE3." }] }));
});

Deno.test("en modell hoppas över i rätt ordning: tillåten, påslagen, abonnemang, kod, pris (0.8)", () => {
  const route = { ordning: 1, provider: "anthropic", model: "claude-haiku-5-5" };
  const price = { provider: "anthropic", model: "claude-haiku-5-5", tier: "billig", aktiv: true, sek_per_mtok_in: 1.1, sek_per_mtok_out: 5.5 };
  const all = ["anthropic", "openai", "moonshot", "deepinfra", "gemini_aistudio"];
  assertEquals(skipReason(route, all, all, price), null);
  assertEquals(skipReason(route, ["openai"], all, price), "leverantören är inte tillåten i arbetsytan");
  assertEquals(skipReason(route, all, ["openai"], price), "leverantören är avstängd");
  assertEquals(skipReason({ ...route, model: "claude-code" }, all, all, { ...price, tier: "abonnemang" }),
    "abonnemangsagent; körs av exekveraren, inte av växeln");
  assertEquals(skipReason({ ordning: 2, provider: "deepinfra", model: "moonshotai/Kimi-K3" }, all, all,
    { provider: "deepinfra", model: "moonshotai/Kimi-K3", tier: "mellan", aktiv: true, sek_per_mtok_in: 31.35, sek_per_mtok_out: 156.75 }),
    "växeln saknar kod för leverantören än");
  assertEquals(skipReason(route, all, all, undefined), "modellen saknar aktivt pris");
  assertEquals(skipReason(route, all, all, { ...price, aktiv: false }), "modellen saknar aktivt pris");
  assertEquals(skipReason(route, all, all, { ...price, sek_per_mtok_in: null }), "modellen saknar aktivt pris");
  // Valregeln går aldrig före listan över tillåtna leverantörer (0.9).
  assertEquals(skipReason(route, [], all, undefined), "leverantören är inte tillåten i arbetsytan");
});

Deno.test("topp vid kritisk uppgift eller efter tröskeln för underkännanden", () => {
  assert(useTopp({ kritisk: true }, 2));
  assert(useTopp({ underkannanden: 2 }, 2));
  assert(!useTopp({ underkannanden: 1 }, 2));
  assert(!useTopp({}, 2));
});

Deno.test("inställningar ur databasen, kodens värde bara som standard", () => {
  assertEquals(settingInt({ "vaxel.max_forsok": 5 }, "vaxel.max_forsok", 3), 5);
  assertEquals(settingInt({}, "vaxel.max_forsok", 3), 3);
});

Deno.test("kostnader: uppskattningen är en övre gräns, cache och långt underlag ur priskatalogen", () => {
  const price = { provider: "anthropic", model: "claude-sonnet-5-5", sek_per_mtok_in: 22, sek_per_mtok_out: 110,
                  sek_per_mtok_cache_las: 2.2, sek_per_mtok_cache_skriv: 27.5 };
  const request = { messages: [{ role: "user", content: "x".repeat(3000) }], max_tokens: 1000 };
  const est = estimateCostSek(request, 1000, price);
  const actual = actualCostSek({ input_tokens: 800, output_tokens: 1000 }, price);
  assert(est >= actual, `uppskattning ${est} < verklig ${actual}`);
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 0, cache_read_input_tokens: 1_000_000 }, price), 2.2);
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 0, cache_creation_input_tokens: 1_000_000 }, price), 27.5);
  // Saknas cachepriset räknas cachade tokens till fullt inpris (övre gräns).
  const noCache = { provider: "deepinfra", model: "x", sek_per_mtok_in: 31.35, sek_per_mtok_out: 156.75 };
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 0, cache_read_input_tokens: 1_000_000 }, noCache), 31.35);
  // Haiku 5.5: 5x över 100 000 tokens (0.8), "pris" som strängar som PostgREST kan ge numeric.
  const haiku = { provider: "anthropic", model: "claude-haiku-5-5", sek_per_mtok_in: "1.10", sek_per_mtok_out: "5.50",
                  lang_kontext_troskel: 100000, lang_kontext_faktor: "5.00" };
  assertEquals(actualCostSek({ input_tokens: 100_000, output_tokens: 0 }, haiku), 0.11);
  assertEquals(actualCostSek({ input_tokens: 200_000, output_tokens: 0 }, haiku), 1.1);
  const big = { messages: [{ role: "user", content: "x".repeat(400_000) }], max_tokens: 100 };
  assert(estimateCostSek(big, 100, haiku) >= actualCostSek({ input_tokens: 130_000, output_tokens: 100 }, haiku));
});

Deno.test("routning: billigast först, ett steg ned per underkännande, ett lås gäller ensamt (0.9)", () => {
  const routes = [
    { ordning: 2, provider: "anthropic", model: "b" },
    { ordning: 1, provider: "anthropic", model: "a" },
    { ordning: 3, provider: "anthropic", model: "c" },
  ];
  assertEquals(planRoutes(routes, null, 0, false).map((r) => r.model), ["a", "b", "c"]);
  assertEquals(planRoutes(routes, null, 1, false).map((r) => r.model), ["b", "c"]);
  assertEquals(planRoutes(routes, null, 9, false).map((r) => r.model), ["c"]);
  assertEquals(planRoutes(routes, null, 2, true).map((r) => r.model), ["a", "b", "c"]);
  assertEquals(planRoutes(routes, { provider: "anthropic", model: "låst" }, 1, false).map((r) => r.model), ["låst"]);
  assertEquals(planRoutes([], null, 0, false), []);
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
