// Deno-tester för växeln. Körs i GitHub Actions (kontrakt.yml) och lokalt:
//   deno test --allow-read supabase/functions/vaxel/
// Växelns egen validering prövas mot kontraktets exempel, och dess svar och
// fel valideras med Ajv mot samma JSON-scheman som Sites bygger mot.
import { assert, assertEquals, assertThrows } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  actualCostSek, budgetSkip, cacheFields, callerRole, keySkipReason, providerUnavailable, containsSecret, errorBody, errorStatus, estimateCostSek, fromOpenAIChat, GOVERNANCE_SHA256, GOVERNANCE_SYSTEM, governanceFlag, injectGovernance, mapDbError,
  normalizeProviderUsage, openAIUrl, planEscalation, planRoutes, responseBody, serviceRoleCaller, settingInt, shouldFallBack, skipReason, toOpenAIChat, useTopp,
  validateRequest, verktygsId, type VaxelRequest, webSearchCheck, researchCostSek, researchUtfall, webSearchRequests,
  arFelkuvert, researchAvrakning, orderLock, utredningLock, kaskadSkip, lasStorRoutes, LAS_STOR_LEVERANTOR,
} from "./core.ts";
import { IMPLEMENTERADE, OPENAI_FORMAT } from "./contract.ts";
import { providerFailure, providerFailureReply } from "./provider_failure.ts";

const here = new URL(".", import.meta.url);
const readJson = async (rel: string, base: URL = here) => JSON.parse(await Deno.readTextFile(new URL(rel, base)));
const examples = new URL("../../../contracts/vaxel/examples/", import.meta.url);
const ajv = new Ajv2020({ allErrors: true, strict: false });
const requestSchema = ajv.compile(await readJson("schemas/request.schema.json"));
const responseSchema = ajv.compile(await readJson("schemas/response.schema.json"));
const errorSchema = ajv.compile(await readJson("schemas/error.schema.json"));

Deno.test("provider refusal error metadata follows the shared error contract", () => {
  for (const status of [401, 402, 403, 429]) {
    const failure = providerFailure(status, {}, { ordning: 1, provider: "mistral", model: "test-model" }, true)!;
    const reply = providerFailureReply(failure, "safe summary", "trace", null, []);
    assert(errorSchema(reply.body), JSON.stringify(errorSchema.errors));
    assert(!errorSchema({ ...reply.body, leverantorsfel: { ...failure, raw_body: "never forward" } }));
  }
});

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

Deno.test("styrkontraktet läggs först utan att inkommande prompt muteras", async () => {
  const original = await readJson("request.ok.json", examples) as VaxelRequest;
  original.request.system = [{ type: "text", text: "rollspecifik regel" }];
  const before = structuredClone(original);
  const governed = injectGovernance(original);
  assertEquals(original, before);
  const system = governed.request.system as { type: string; text: string }[];
  assertEquals(system[0], { type: "text", text: GOVERNANCE_SYSTEM });
  assertEquals(system[1], { type: "text", text: "rollspecifik regel" });
  assert(GOVERNANCE_SYSTEM.includes(GOVERNANCE_SHA256));
  assert(GOVERNANCE_SYSTEM.includes('"cloud_only": true'));
  assert(GOVERNANCE_SYSTEM.includes('"cross_project_context_forbidden": true'));
  assert(GOVERNANCE_SYSTEM.includes('"task_total_maximum": 2'));
  assert(GOVERNANCE_SYSTEM.includes('"runtime_margin_enforcement_active": false'));
  assert(GOVERNANCE_SYSTEM.includes("[GOVERNANCE_FLAG]"));
  assert(!GOVERNANCE_SYSTEM.includes("project_id"));
});

Deno.test("styrvarningar hittas i både text- och verktygssvar", () => {
  const longFlag = "[GOVERNANCE_FLAG] " + "x".repeat(4500);
  assertEquals(governanceFlag([{ type: "text", text: longFlag }]), longFlag);
  assertEquals(
    governanceFlag([{ type: "text", text: "  [GOVERNANCE_FLAG] isolering bruten" }]),
    "[GOVERNANCE_FLAG] isolering bruten",
  );
  assertEquals(
    governanceFlag([{ type: "tool_use", input: { warning: "[GOVERNANCE_FLAG] budgetregel" } }]),
    "[GOVERNANCE_FLAG] budgetregel",
  );
  assertEquals(governanceFlag([{ type: "text", text: "normal leverans" }]), null);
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
  assert(!containsSecret({ messages: [{ role: "user", content: "Sammanfatta dagens räntor." }] }));
});

Deno.test("en modell hoppas över i rätt ordning: tillåten, påslagen, abonnemang, kod, pris (0.8)", () => {
  const route = { ordning: 1, provider: "anthropic", model: "claude-haiku-5-5" };
  const price = { provider: "anthropic", model: "claude-haiku-5-5", tier: "billig", aktiv: true, sek_per_mtok_in: 1.1, sek_per_mtok_out: 5.5 };
  const all = ["anthropic", "openai", "moonshot", "framtida_lev", "gemini_aistudio"];
  assertEquals(skipReason(route, all, all, price), null);
  assertEquals(skipReason(route, ["openai"], all, price), "leverantören är inte tillåten i arbetsytan");
  assertEquals(skipReason(route, all, ["openai"], price), "leverantören är avstängd");
  assertEquals(skipReason({ ...route, model: "claude-code" }, all, all, { ...price, tier: "abonnemang" }),
    "abonnemangsagent; körs av exekveraren, inte av växeln");
  assertEquals(skipReason({ ordning: 2, provider: "framtida_lev", model: "moonshotai/Kimi-K3" }, all, all,
    { provider: "framtida_lev", model: "moonshotai/Kimi-K3", tier: "mellan", aktiv: true, sek_per_mtok_in: 31.35, sek_per_mtok_out: 156.75 }),
    "växeln saknar kod för leverantören än");
  assertEquals(skipReason({ ordning: 3, provider: "moonshot", model: "kimi-k3" }, all, all,
    { provider: "moonshot", model: "kimi-k3", tier: "mellan", aktiv: true, sek_per_mtok_in: 33, sek_per_mtok_out: 165 }), null);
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
  assertEquals(settingInt({ "vaxel.max_forsok": 2 }, "vaxel.max_forsok", 2), 2);
  assertEquals(settingInt({}, "vaxel.max_forsok", 2), 2);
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
  const noCache = { provider: "framtida_lev", model: "x", sek_per_mtok_in: 31.35, sek_per_mtok_out: 156.75 };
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

Deno.test("101: upptrappning efter underkännanden, med klassens modeller som reserv", () => {
  const egna = [
    { ordning: 1, provider: "mistral", model: "liten" },
    { ordning: 2, provider: "anthropic", model: "mellan" },
    { ordning: 3, provider: "anthropic", model: "stor" },
  ];
  const toppar = [{ ordning: 1, provider: "anthropic", model: "stor" }, { ordning: 2, provider: "openai", model: "topp" }];
  // Under tröskeln: bara klassens egna modeller, ett steg ned per underkännande.
  assertEquals(planEscalation(toppar, egna, null, 1, false).map((r) => r.model), ["mellan", "stor"]);
  // Över tröskeln: toppmodellerna först, sedan klassens egna utan dubbletter.
  const plan = planEscalation(toppar, egna, null, 2, true);
  assertEquals(plan.map((r) => r.model), ["stor", "topp"]);
  assertEquals(plan.map((r) => r.topp), [true, true]);
  assertEquals(planEscalation(toppar, egna, null, 0, true).map((r) => [r.model, r.topp === true]),
    [["stor", true], ["topp", true], ["liten", false], ["mellan", false]]);
  // Ingen toppmodell i routningen: klassens egna, som förut.
  assertEquals(planEscalation([], egna, null, 2, true).map((r) => r.model), ["stor"]);
  // Ett lås gäller ensamt även vid upptrappning.
  assertEquals(planEscalation(toppar, egna, { provider: "mistral", model: "låst" }, 3, true).map((r) => r.model), ["låst"]);
});

Deno.test("101: en otillgänglig toppmodell hoppas över och klassens modell tar anropet", () => {
  const egna = [{ ordning: 1, provider: "mistral", model: "liten" }];
  const toppar = [{ ordning: 1, provider: "openai", model: "topp" }];
  const plan = planEscalation(toppar, egna, null, 0, true);
  // openai är inte tillåten i arbetsytan: hoppas över; mistral anropas.
  const forst = plan.find((r) => skipReason(r, ["mistral"], ["mistral", "openai"],
    { provider: r.provider, model: r.model, sek_per_mtok_in: 1, sek_per_mtok_out: 1 }) === null);
  assertEquals(forst?.model, "liten");
  assertEquals(skipReason(plan[0], ["mistral"], ["mistral", "openai"], undefined), "leverantören är inte tillåten i arbetsytan");
});

Deno.test("101: budgeten stoppar en toppmodell men inte reserven; klassens egna modeller får spärren", () => {
  assertEquals(budgetSkip("budget_sparr", { ordning: 1, provider: "anthropic", model: "stor", topp: true }),
    "budgeten räcker inte för toppmodellen");
  assertEquals(budgetSkip("budget_sparr", { ordning: 1, provider: "mistral", model: "liten" }), null);
  assertEquals(budgetSkip("isolering", { ordning: 1, provider: "anthropic", model: "stor", topp: true }), null);
  assertEquals(mapDbError("budget_spärr: uppdragets budget räcker inte"), "budget_sparr");
});

Deno.test("nästa modell prövas när leverantören inte svarar eller inte är tillgänglig", () => {
  assert(shouldFallBack(null));
  assert(shouldFallBack(500));
  assert(shouldFallBack(529));
  assert(shouldFallBack(429));
  assert(!shouldFallBack(400));
  // Tobias 2026-10-18: en avvisad nyckel gör leverantören otillgänglig; nästa tar över.
  assert(shouldFallBack(401));
});

Deno.test("bara service_role eller en registrerad secret key får anropa", () => {
  const enc = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, "");
  const jwt = (role: string) => `Bearer ${enc({ alg: "HS256" })}.${enc({ role })}.sig`;
  const secret = "sb_secret_exact_server_key_123456789";
  const registered = JSON.stringify({ default: secret });

  assertEquals(callerRole(jwt("service_role")), "service_role");
  assertEquals(callerRole(jwt("anon")), "anon");
  assertEquals(callerRole(null), null);
  assertEquals(callerRole("Bearer inte-en-jwt"), null);
  const legacyKey = jwt("service_role").slice("Bearer ".length);
  const forged = `Bearer ${enc({ alg: "none" })}.${enc({ role: "service_role" })}.forged`;
  assert(serviceRoleCaller(jwt("service_role"), null, null, legacyKey));
  assert(!serviceRoleCaller(forged, null, null, legacyKey));
  assert(serviceRoleCaller(`Bearer ${secret}`, secret, registered, null));
  assert(!serviceRoleCaller(jwt("anon"), "sb_publishable_public_key", registered, legacyKey));
  assert(!serviceRoleCaller(null, "sb_secret_wrong_server_key_123456789", registered, null));
  assert(!serviceRoleCaller(null, secret, JSON.stringify({ other: "sb_secret_other_key_123456789" }), null));
  assert(!serviceRoleCaller(null, secret, "{inte-json", null));
  assert(!serviceRoleCaller(null, null, registered, null));
});

// ================================================================ Mistral (OpenAI-formatet)

Deno.test("Mistral: text, system och verktyg översätts till OpenAI-formatet", () => {
  const t = toOpenAIChat({
    system: [{ type: "text", text: "Du är en domare.", cache_control: { type: "ephemeral" } }],
    messages: [
      { role: "user", content: "Hej" },
      { role: "assistant", content: [{ type: "text", text: "Jag kollar." },
        { type: "tool_use", id: "toolu_01ABCdef", name: "pris", input: { zon: "SE3" } }] },
      { role: "user", content: [{ type: "tool_result", tool_use_id: "toolu_01ABCdef", content: "88 öre" }] },
    ],
    tools: [{ name: "pris", description: "Ränta", input_schema: { type: "object", properties: { zon: { type: "string" } } } }],
    tool_choice: { type: "any" },
    max_tokens: 500,
  }, "mistral-small-2603");
  assert("body" in t);
  const b = (t as { body: Record<string, any> }).body;
  assertEquals(b.model, "mistral-small-2603");
  assertEquals(b.max_tokens, 500);
  assertEquals(b.messages[0], { role: "system", content: "Du är en domare." });
  assertEquals(b.messages[1], { role: "user", content: "Hej" });
  const id = b.messages[2].tool_calls[0].id;
  assert(/^[A-Za-z0-9]{9}$/.test(id), "Mistral kräver id på 9 tecken");
  assertEquals(b.messages[2].tool_calls[0].function, { name: "pris", arguments: '{"zon":"SE3"}' });
  assertEquals(b.messages[3], { role: "tool", tool_call_id: id, content: "88 öre" });
  assertEquals(b.tools[0].function.name, "pris");
  assertEquals(b.tool_choice, "required");
});

Deno.test("Mistral: det som inte går att översätta hoppar över modellen med en orsak", () => {
  const base = { messages: [{ role: "user", content: "x" }], max_tokens: 10 };
  const bild = toOpenAIChat({ ...base, messages: [{ role: "user", content: [{ type: "image", source: {} }] }] }, "m");
  assert("orsak" in bild && bild.orsak.includes("image"));
  assert("orsak" in toOpenAIChat({ ...base, output_config: { effort: "low", format: { type: "json_schema" } } }, "m"));
  assert("orsak" in toOpenAIChat({ ...base, output_config: { format: { type: "json_schema" } } }, "m"));
  assert("orsak" in toOpenAIChat({ ...base, output_config: "low" }, "m"));
  assert("orsak" in toOpenAIChat({ ...base, tools: [{ type: "web_search_20250305", name: "web_search" }] }, "m"));
});

Deno.test("M2: output_config med bara effort släpps och översättningen går igenom", () => {
  const r = toOpenAIChat({ messages: [{ role: "user", content: "x" }], max_tokens: 10, output_config: { effort: "low" } }, "m");
  assert("body" in r);
  assert("body" in toOpenAIChat({ messages: [{ role: "user", content: "x" }], max_tokens: 10, output_config: null }, "m"));
  assert(!("output_config" in r.body) && !("effort" in r.body) && !("reasoning_effort" in r.body), JSON.stringify(r.body));
});

Deno.test("Mistral: svaret blir kontraktets format och klarar svarsschemat", () => {
  const s = fromOpenAIChat({
    choices: [{ finish_reason: "tool_calls", message: { role: "assistant", content: "Visst.",
      tool_calls: [{ id: "abcDEF123", type: "function", function: { name: "pris", arguments: '{"zon":"SE4"}' } }] } }],
    usage: { prompt_tokens: 1200, completion_tokens: 80, prompt_tokens_details: { cached_tokens: 1000 } },
  });
  assertEquals(s.stop_reason, "tool_use");
  assertEquals(s.content, [{ type: "text", text: "Visst." }, { type: "tool_use", id: "abcDEF123", name: "pris", input: { zon: "SE4" } }]);
  assertEquals(s.usage, { input_tokens: 200, output_tokens: 80, cache_read_input_tokens: 1000 });
  assertEquals(fromOpenAIChat({ choices: [{ finish_reason: "length", message: { content: "a" } }] }).stop_reason, "max_tokens");
  const price = { provider: "mistral", model: "mistral-small-2603", sek_per_mtok_in: 1.82, sek_per_mtok_out: 7.26, sek_per_mtok_cache_las: 0.18 };
  assertEquals(actualCostSek(s.usage, price), Math.round((200 * 1.82 + 1000 * 0.18 + 80 * 7.26) / 1e6 * 10000) / 10000);
  const req = { contract_version: 2, workspace: "zeus", klass: "klassa", trace_id: "trace-mistral-1", prompt_version: "p1",
                exekverare: "tobias-pc-1", request: { messages: [{ role: "user", content: "x" }], max_tokens: 10 } } as VaxelRequest;
  const body = responseBody({ anrop_id: "00000000-0000-4000-8000-000000000001", req, provider: "mistral", model: "mistral-small-2603",
    steg: 4, topp: false, content: s.content, stop_reason: s.stop_reason, usage: s.usage, kostnad_sek: 0.0009, hoppade: [] });
  assert(responseSchema(body), JSON.stringify(responseSchema.errors));
});

Deno.test("Mistral: EU-endpointen som standard, inställningen gäller, bara https", () => {
  assertEquals(openAIUrl("mistral", {}), "https://api.eu.mistral.ai/v1/chat/completions");
  assertEquals(openAIUrl("mistral", { "leverantor.mistral.bas_url": "https://api.mistral.ai/v1/" }), "https://api.mistral.ai/v1/chat/completions");
  assertEquals(openAIUrl("mistral", { "leverantor.mistral.bas_url": "http://evil.example" }), null);
  assertEquals(openAIUrl("okand", {}), null);
});

Deno.test("Moonshot: officiell endpoint är pinnad och kan inte styras om av inställning", () => {
  assertEquals(openAIUrl("moonshot", {}), "https://api.moonshot.ai/v1/chat/completions");
  assertEquals(openAIUrl("moonshot", { "leverantor.moonshot.bas_url": "https://evil.example/v1" }),
    "https://api.moonshot.ai/v1/chat/completions");
  assertEquals(toOpenAIChat({ messages: [{ role: "user", content: "Bygg nästa säkra steg." }], max_tokens: 50 }, "kimi-k3"), {
    body: { model: "kimi-k3", messages: [{ role: "user", content: "Bygg nästa säkra steg." }], max_tokens: 50 },
  });
});

Deno.test("225: DeepSeek och Xiaomi MiMo i OpenAI-format, bara till leverantörens egna adresser", () => {
  assert(IMPLEMENTERADE.includes("deepseek") && IMPLEMENTERADE.includes("xiaomi_mimo"));
  assert(OPENAI_FORMAT.includes("deepseek") && OPENAI_FORMAT.includes("xiaomi_mimo"));
  assertEquals(openAIUrl("deepseek", {}), "https://api.deepseek.com/chat/completions");
  assertEquals(openAIUrl("deepseek", { "leverantor.deepseek.bas_url": "https://api.deepseek.com/v1/" }),
    "https://api.deepseek.com/v1/chat/completions");
  assertEquals(openAIUrl("xiaomi_mimo", {}), "https://api.xiaomimimo.com/v1/chat/completions");
  // En ändrad inställning kan aldrig styra nyckeln till en annan värd, inte ens en som liknar leverantörens.
  for (const bad of ["https://evil.example/v1", "http://api.deepseek.com", "https://api.deepseek.com.evil.example",
                     "https://api.deepseek.com/anthropic"]) {
    assertEquals(openAIUrl("deepseek", { "leverantor.deepseek.bas_url": bad }), null, bad);
  }
  for (const bad of ["https://evil.example/v1", "https://token-plan-cn.xiaomimimo.com/v1", "https://api.xiaomimimo.com/anthropic"]) {
    assertEquals(openAIUrl("xiaomi_mimo", { "leverantor.xiaomi_mimo.bas_url": bad }), null, bad);
  }
});

Deno.test("228: växeln har ingen personuppgiftsspärr; spärren kan inte komma tillbaka genom databasen eller anropet", async () => {
  // Koden: inga rester av 225:s spärr i växeln.
  for (const f of ["contract.ts", "core.ts", "index.ts"]) {
    const src = (await Deno.readTextFile(new URL(f, here))).split("\n").filter((r) => !r.trimStart().startsWith("//") && !r.trimStart().startsWith("*")).join("\n");
    assert(!/PERSONUPPGIFTSSPARR|personuppgiftSkip|personuppgifterOk|utan_personuppgifter|personuppgifter_ok/.test(src), `${f} bär spärren`);
  }
  const contract = await import("./contract.ts") as Record<string, unknown>;
  const core = await import("./core.ts") as Record<string, unknown>;
  assertEquals(contract.PERSONUPPGIFTSSPARR, undefined);
  assertEquals(core.personuppgiftSkip, undefined);
  assertEquals(core.personuppgifterOk, undefined);
  // Kontraktet: fältet finns inte; ett anrop med det nekas som okänt fält.
  const schema = await readJson("schemas/request.schema.json");
  assertEquals(schema.properties.utan_personuppgifter, undefined);
  const bas = { contract_version: 2, workspace: "zeus", klass: "sammanfatta", trace_id: "trace-pu-0001", prompt_version: "p1",
                exekverare: "zeus-dialog", request: { messages: [{ role: "user", content: "x" }], max_tokens: 10 } };
  assertEquals(validateRequest(bas), []);
  assert(validateRequest({ ...bas, utan_personuppgifter: true }).includes("okänt fält: utan_personuppgifter"));
  assertEquals(requestSchema({ ...bas, utan_personuppgifter: true }), false, "schemat nekar fältet");
  // index.ts läser bara aktiva leverantörer, inte personuppgifter_ok. Även
  // den versionsbundna nyckelläsningen ska ligga efter kaskadens grind.
  const src = await Deno.readTextFile(new URL("index.ts", here));
  assert(src.includes('zeus_providers?aktiv=is.true&select=id"'));
  const gate = "const reason = kaskadSkip(route, ws[0].tillatna_leverantorer, aktiva, price);";
  const guardedKeyReads = (source: string) => {
    const steg = source.indexOf(gate);
    const reads = [...source.matchAll(/db\("rpc\/zeus_edge_read_secret(?:_bunden)?"/g)];
    return steg > 0 && reads.length > 0 && reads.every((read) => read.index > steg);
  };
  assert(guardedKeyReads(src), "kaskadSkip prövas i varje steg före samtliga nyckelläsningar");
  assert(src.includes('db("rpc/zeus_edge_read_secret_bunden"'), "aktuell nyckelversion binds serverledes");
  assert(!guardedKeyReads(src.replace(gate, "")), "saknad grind måste få provet att falla");
  for (const rpc of ["zeus_edge_read_secret", "zeus_edge_read_secret_bunden"]) {
    assert(!guardedKeyReads(`db("rpc/${rpc}");\n${src}`), "tidig nyckelläsning måste få provet att falla");
  }
  assert(!/skipReason\(/.test(src), "index.ts använder kaskadSkip, inte en egen kopia");
});

// 241 (Tobias 2026-11-06: "jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar").
const pris241 = (provider: string, model: string) => ({ provider, model, tier: "billig", aktiv: true, sek_per_mtok_in: 1, sek_per_mtok_out: 1 });
const DS = { ordning: 1, provider: "deepseek", model: "deepseek-flash" };
const AN = { ordning: 2, provider: "anthropic", model: "an-modell" };
const MIMO = { ordning: 3, provider: "xiaomi_mimo", model: "mimo-v2.6-pro" };
const VERTEX = { ordning: 4, provider: "gemini_vertex_eu", model: "gemini-3.8-flash" };

/** Det som 241 lovar om kaskaden, prövat med en given kaskadSkip. Tom lista betyder att allt håller. */
function prova241(skip: typeof kaskadSkip): string[] {
  const fel: string[] = [];
  const aktiva = ["anthropic", "moonshot", "mistral", "deepseek", "xiaomi_mimo", "gemini_vertex_eu"].map((id) => ({ id }));
  const alla = aktiva.map((p) => p.id);
  const ok = (r: { provider: string; model: string; ordning: number }, tillatna = alla) => skip(r, tillatna, aktiva, pris241(r.provider, r.model)) === null;
  // Förstahand, i varje arbetsyta som har dem i sin lista (zeus, projekt, refraim, mingle, aurefold).
  for (const r of [DS, MIMO, AN]) if (!ok(r)) fel.push(`${r.provider} nekas som förstahand`);
  // Reserv: Anthropic är inte tillåten, kaskaden går från DeepSeek till MiMo.
  const kaskad = planEscalation([], [AN, DS, MIMO], null, 0, false).filter((r) => ok(r, ["deepseek", "xiaomi_mimo"]));
  if (kaskad.map((r) => r.provider).join() !== "deepseek,xiaomi_mimo") fel.push(`reserven blev ${kaskad.map((r) => r.provider).join()}`);
  // Orderlås till MiMo som granskare och DeepSeek som byggare följs (en byggorder i ett kundprojekt).
  const lasG = planEscalation([], [AN], orderLock([{ status: "granskas", bygg_leverantor: "anthropic", bygg_modell: "x",
                                                    granskare_leverantor: "xiaomi_mimo", granskare_modell: "mimo-v2.6-pro" }], "granska"), 0, false);
  if (lasG[0]?.provider !== "xiaomi_mimo" || !ok(lasG[0])) fel.push("orderlåset till MiMo följs inte");
  const lasB = planEscalation([], [AN], orderLock([{ status: "byggs", bygg_leverantor: "deepseek", bygg_modell: "deepseek-flash",
                                                    granskare_leverantor: "anthropic", granskare_modell: "x" }], "koda-liten"), 0, false);
  if (lasB[0]?.provider !== "deepseek" || !ok(lasB[0])) fel.push("orderlåset till DeepSeek följs inte");
  // Det som gäller alla leverantörer gäller fortfarande dem: arbetsytans lista och avstängd leverantör.
  if (skip(DS, ["anthropic"], aktiva, pris241(DS.provider, DS.model)) !== "leverantören är inte tillåten i arbetsytan") fel.push("arbetsytans lista gäller inte");
  if (skip(MIMO, alla, aktiva.filter((p) => p.id !== "xiaomi_mimo"), pris241(MIMO.provider, MIMO.model)) !== "leverantören är avstängd") fel.push("avstängd gäller inte");
  return fel;
}

Deno.test("241: ingen kunddataspärr: DeepSeek och MiMo som alla andra leverantörer, som förstahand, reserv och vid orderlås", () => {
  assertEquals(prova241(kaskadSkip), []);
  // Mutationsprov: en återinförd spärr för de två (som 228:s KUNDDATASPARR) eller en spärr för bara MiMo fångas.
  const sparr = ["deepseek", "xiaomi_mimo"];
  const muterad: typeof kaskadSkip = (r, a, ak, p) => sparr.includes(r.provider) ? "leverantören får aldrig kunddata" : kaskadSkip(r, a, ak, p);
  assert(prova241(muterad).length > 0, "en återinförd kunddataspärr fångas");
  const bara: typeof kaskadSkip = (r, a, ak, p) => r.provider === "xiaomi_mimo" ? "x" : kaskadSkip(r, a, ak, p);
  assert(prova241(bara).some((f) => f.includes("MiMo") || f.includes("xiaomi_mimo")), "en spärr för bara MiMo fångas");
  // Arbetsytans lista avgör fortfarande: utan listan släpps en otillåten leverantör igenom, och det fångas.
  const utanLista: typeof kaskadSkip = (r, _a, ak, p) => kaskadSkip(r, [r.provider], ak, p);
  assert(prova241(utanLista).includes("arbetsytans lista gäller inte"));
});

Deno.test("241: oförändrat för alla leverantörer: las-stor bara Vertex AI i EU och ingen nyckel i ett anrop", () => {
  assertEquals(LAS_STOR_LEVERANTOR, "gemini_vertex_eu");
  assertEquals(lasStorRoutes([DS, MIMO, AN, VERTEX]), [VERTEX]);
  assertEquals(lasStorRoutes([DS, MIMO]), []);
  assert(containsSecret({ messages: [{ role: "user", content: "nyckeln sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123" }] }));
});

Deno.test("241: växelns kod har inga rester av kunddataspärren; nyckeln läses i anropets arbetsyta", async () => {
  for (const f of ["contract.ts", "core.ts", "index.ts"]) {
    const src = (await Deno.readTextFile(new URL(f, here))).split("\n").filter((r) => !r.trimStart().startsWith("//") && !r.trimStart().startsWith("*")).join("\n");
    assert(!/KUNDDATA|kunddataSkip|Kundkontext|KundUppdrag|kundkontext|egenCell|cellorderAktiv|nyckelArbetsyta|nyckelstatusFor|nyckelCell|zeus_vaxel_egen_cell|datakategori/.test(src),
           `${f} bär kunddataspärren`);
  }
  const contract = await import("./contract.ts") as Record<string, unknown>;
  const core = await import("./core.ts") as Record<string, unknown>;
  for (const namn of ["KUNDDATASPARR", "KUNDDATA_CELLENS_ARBETSYTOR", "KUNDDATA_NYCKEL_ARBETSYTA", "KUNDDATA_TILLATNA_ANROPARE"]) {
    assertEquals(contract[namn], undefined, namn);
  }
  for (const namn of ["KUNDDATA_VILLKOR", "kunddataSkip", "nyckelArbetsyta", "nyckelstatusFor"]) assertEquals(core[namn], undefined, namn);
  assertEquals(kaskadSkip.length, 4, "kaskadSkip tar inget sammanhang om uppdraget");
  const src = await Deno.readTextFile(new URL("index.ts", here));
  assert(src.includes("p_workspace: r.workspace, p_kind: route.provider"), "nyckeln läses i anropets arbetsyta");
  assert(src.includes("keySkipReason(nyckel.get(route.provider), new Date(), viloMinuter)"), "statusen läses i samma arbetsyta");
  assert(!src.includes("agent_tasks?id=eq."), "växeln läser inte uppdragets datakategori");
});

Deno.test("225: DeepSeek tar max_tokens, MiMo max_completion_tokens; bilder hoppar över modellen", () => {
  const req = { system: "Kort.", messages: [{ role: "user", content: "Sammanfatta." }], max_tokens: 64 };
  assertEquals(toOpenAIChat(req, "deepseek-flash", "deepseek"), {
    body: { model: "deepseek-flash", messages: [{ role: "system", content: "Kort." }, { role: "user", content: "Sammanfatta." }], max_tokens: 64 },
  });
  assertEquals(toOpenAIChat(req, "mimo-v2.6-pro", "xiaomi_mimo"), {
    body: { model: "mimo-v2.6-pro", messages: [{ role: "system", content: "Kort." }, { role: "user", content: "Sammanfatta." }],
            max_completion_tokens: 64 },
  });
  const bild = { messages: [{ role: "user", content: [{ type: "image", source: { type: "base64", media_type: "image/png", data: "AA==" } }] }],
                 max_tokens: 10 };
  const ut = toOpenAIChat(bild, "mimo-v2.6-pro", "xiaomi_mimo");
  assert("orsak" in ut && ut.orsak.includes("image"), JSON.stringify(ut));
  // DeepSeeks svar: cachade tokens i prompt_tokens_details räknas som cacheläsning, resonemanget ingår i utdata.
  const s = fromOpenAIChat({ choices: [{ finish_reason: "stop", message: { content: "Klart.", reasoning_content: "..." } }],
    usage: { prompt_tokens: 900, completion_tokens: 40, prompt_tokens_details: { cached_tokens: 800 },
             completion_tokens_details: { reasoning_tokens: 30 } } });
  assertEquals(s.content, [{ type: "text", text: "Klart." }]);
  assertEquals(s.usage, { input_tokens: 100, output_tokens: 40, cache_read_input_tokens: 800 });
});

Deno.test("Mistral: verktygs-id blir 9 tecken och samma varje gång", () => {
  assertEquals(verktygsId("abcDEF123"), "abcDEF123");
  const a = verktygsId("toolu_01XYZ"), b = verktygsId("toolu_01XYZ");
  assertEquals(a, b);
  assert(/^[A-Za-z0-9]{9}$/.test(a));
  assert(verktygsId("toolu_01XYZ") !== verktygsId("toolu_01XYW"));
});

Deno.test("slut på krediter och avvisad nyckel går vidare till nästa modell (Tobias 2026-10-18)", () => {
  assertEquals(providerUnavailable(402, {}), "saldo_slut");
  assertEquals(providerUnavailable(401, {}), "fel_nyckel");
  assertEquals(providerUnavailable(403, {}), "fel_nyckel");
  assertEquals(providerUnavailable(400, { type: "error", error: { type: "invalid_request_error",
    message: "Your credit balance is too low to access the Anthropic API." } }), "saldo_slut");
  assertEquals(providerUnavailable(429, { error: { code: "insufficient_quota", message: "You exceeded your current quota" } }), "saldo_slut");
  // Vanliga fel är inte otillgänglighet: ett felaktigt anrop blir inte bättre av en annan modell.
  assertEquals(providerUnavailable(400, { error: { type: "invalid_request_error", message: "max_tokens: too large" } }), null);
  assertEquals(providerUnavailable(429, { error: { type: "rate_limit_error", message: "slow down" } }), null);
  assertEquals(providerUnavailable(null), null);
  assert(shouldFallBack(402, {}));
  assert(shouldFallBack(401, {}));
  assert(shouldFallBack(400, { error: { message: "credit balance is too low" } }));
  assert(!shouldFallBack(400, { error: { message: "messages: required" } }));
  assert(shouldFallBack(429) && shouldFallBack(529) && shouldFallBack(503) && shouldFallBack(null));
});

Deno.test("en leverantör utan krediter hoppas över under vilotiden och prövas sedan igen", () => {
  const now = new Date("2026-10-18T15:00:00Z");
  const k = (status: string | null, min: number | null) => ({
    id: "00000000-0000-0000-0000-000000000001", kind: "anthropic", status,
    senast_kontrollerad: min === null ? null : new Date(now.getTime() - min * 60_000).toISOString(),
  });
  assert(keySkipReason(k("saldo_slut", 5), now, 60)?.includes("saknar krediter"));
  assert(keySkipReason(k("fel_nyckel", 59), now, 60)?.includes("avvisade nyckeln"));
  assertEquals(keySkipReason(k("saldo_slut", 60), now, 60), null);
  assertEquals(keySkipReason(k("saldo_slut", null), now, 60), "anthropic saknar krediter; prövas igen efter 60 min eller vid Kontrollera igen");
  assertEquals(keySkipReason(k("fungerar", 1), now, 60), null);
  assertEquals(keySkipReason(k("okant", 1), now, 60), null);
  assertEquals(keySkipReason(undefined, now, 60), null);
});

Deno.test("129: cachetokens går till loggraden för sig, bara när leverantören rapporterade dem", () => {
  assertEquals(cacheFields({ input_tokens: 200, output_tokens: 10, cache_read_input_tokens: 800, cache_creation_input_tokens: 100 }),
               { cache_las_tokens: 800, cache_skriv_tokens: 100 });
  assertEquals(cacheFields({ input_tokens: 200, output_tokens: 10 }), {});
  assertEquals(cacheFields({ input_tokens: 0, output_tokens: 0, cache_read_input_tokens: -5 }), {});
  // OpenAI-vägen: cached_tokens blir cache_read_input_tokens och sedan cache_las_tokens.
  const s = fromOpenAIChat({ choices: [{ message: { content: "ok" }, finish_reason: "stop" }],
                             usage: { prompt_tokens: 1200, completion_tokens: 80, prompt_tokens_details: { cached_tokens: 1000 } } });
  assertEquals(cacheFields(s.usage), { cache_las_tokens: 1000 });
});

Deno.test("providerkonformitet: start med per-anrop-räknare kräver ingen session", () => {
  assertEquals(normalizeProviderUsage({ input_tokens: 12, output_tokens: 3 }, "per_call"), {
    ok: true,
    usage: { input_tokens: 12, output_tokens: 3 },
    checkpoint: { session_id: null, counters: { input_tokens: 12, output_tokens: 3 } },
  });
});

Deno.test("providerkonformitet: kumulativ start och återupptagning ger bara turens delta", () => {
  const start = normalizeProviderUsage({
    input_tokens: 100, output_tokens: 20, cache_read_input_tokens: 40,
  }, "cumulative", "session-1");
  assert(start.ok);
  const resumed = normalizeProviderUsage({
    input_tokens: 145, output_tokens: 29, cache_read_input_tokens: 55,
  }, "cumulative", "session-1", start.checkpoint);
  assertEquals(resumed, {
    ok: true,
    usage: { input_tokens: 45, output_tokens: 9, cache_read_input_tokens: 15 },
    checkpoint: {
      session_id: "session-1",
      counters: { input_tokens: 145, output_tokens: 29, cache_read_input_tokens: 55 },
    },
  });
  const perCall = normalizeProviderUsage({ input_tokens: 145, output_tokens: 29 }, "per_call");
  assert(perCall.ok);
  assertEquals(perCall.usage, { input_tokens: 145, output_tokens: 29 });
});

Deno.test("providerkonformitet: saknad eller fel session stoppar återupptagning", () => {
  const checkpoint = { session_id: "session-1", counters: { input_tokens: 100, output_tokens: 20 } };
  assertEquals(normalizeProviderUsage({ input_tokens: 120, output_tokens: 25 }, "cumulative", null, checkpoint),
    { ok: false, error: "session_missing" });
  assertEquals(normalizeProviderUsage({ input_tokens: 120, output_tokens: 25 }, "cumulative", "session-2", checkpoint),
    { ok: false, error: "session_mismatch" });
  assertEquals(normalizeProviderUsage({ input_tokens: 1, output_tokens: 1 }, "cumulative"),
    { ok: false, error: "session_missing" });
});

Deno.test("providerkonformitet: räknarregression och okänd usage fail-closed", () => {
  const checkpoint = { session_id: "session-1", counters: { input_tokens: 100, output_tokens: 20 } };
  assertEquals(normalizeProviderUsage({ input_tokens: 99, output_tokens: 21 }, "cumulative", "session-1", checkpoint),
    { ok: false, error: "usage_regressed" });
  for (const usage of [
    null,
    { input_tokens: 1 },
    { input_tokens: -1, output_tokens: 1 },
    { input_tokens: 1.5, output_tokens: 1 },
    { input_tokens: 1, output_tokens: Number.NaN },
    { input_tokens: 1, output_tokens: 1, cache_read_input_tokens: -1 },
  ]) {
    assertEquals(normalizeProviderUsage(usage, "per_call"), { ok: false, error: "usage_missing" });
  }
});


// ================================================================ 146: webbsökning i klassen research (C1 §7.2d)

const websok = (extra: Record<string, unknown> = {}) => ({ type: "web_search_20250305", name: "web_search", max_uses: 2, ...extra });
const fraga = { messages: [{ role: "user", content: "Vilka bokningsverktyg finns?" }], max_tokens: 2000 };
const bas = { contract_version: 2, workspace: "zeus", task_id: "4fad967d-224a-4412-ab52-3026730f14f1", klass: "research",
              kritisk: false, underkannanden: 0, trace_id: "task-4fad967d.steg-3", prompt_version: "agent-v1.2",
              idempotency_key: "4fad967d-224a-4412-ab52-3026730f14f1:steg:3", exekverare: "tobias-pc-1" };

Deno.test("146: research har exakt webbsökningen med max_uses inom taket; andra klasser får ingen", () => {
  assertEquals(webSearchCheck({ ...fraga, tools: [websok()] }, "research", 3), { max_uses: 2 });
  const nej = (req: Record<string, unknown>, klass: string, tak = 3) => "fel" in webSearchCheck(req, klass, tak);
  assert(nej({ ...fraga, tools: [websok()] }, "skriva"), "webbsökning i en annan klass");
  assert(nej({ ...fraga, tools: [{ type: "web_fetch_20250910", name: "web_fetch" }] }, "granska"), "webbhämtning");
  assert(nej(fraga, "research"), "research utan verktyg");
  assert(nej({ ...fraga, tools: [websok({ max_uses: 4 })] }, "research"), "max_uses över taket");
  assert(nej({ ...fraga, tools: [websok()] }, "research", 0), "taket saknas");
  assert(nej({ ...fraga, tools: [{ type: "web_search_20260209", name: "web_search", max_uses: 1 }] }, "research"), "annan verktygsversion");
  assert(nej({ ...fraga, tools: [websok({ user_location: { country: "SE" } })] }, "research"), "okänt verktygsfält");
  // C2 #157 F1: webbsökningen får inte maskeras som eget verktyg med name och input_schema.
  const schema = { type: "object" };
  assert(nej({ ...fraga, tools: [websok({ input_schema: schema, user_location: { country: "SE" } })] }, "research"),
         "web_search + input_schema + user_location");
  assert(nej({ ...fraga, tools: [websok({ name: "x", input_schema: schema })] }, "research"), "web_search + input_schema + fel name");
  assert(validateRequest({ ...bas, request: { ...fraga, tools: [websok({ input_schema: schema, user_location: {} })] } })
           .some((e) => e.startsWith("okänt fält i webbsökningen")), "valideringen nekar den maskerade formen");
  assert(validateRequest({ ...bas, request: { ...fraga, tools: [{ type: "web_fetch_20250910", name: "f", input_schema: schema }] } })
           .length > 0, "ett eget verktyg får inte bära en servertype");
  assertEquals(validateRequest({ ...bas, request: { ...fraga, tools: [{ type: "custom", name: "f", input_schema: schema }] } }), []);
  assert(nej({ ...fraga, tools: [websok({ allowed_domains: ["a.se"], blocked_domains: ["b.se"] })] }, "research"), "båda domänlistorna");
  assert(nej({ ...fraga, tools: [websok(), { name: "x", input_schema: { type: "object" } }] }, "research"), "fler verktyg");
  assert(nej({ ...fraga, system: [{ type: "text", text: "x", cache_control: { type: "ephemeral" } }], tools: [websok()] }, "research"), "prompt-cache");
  assertEquals(webSearchCheck({ ...fraga, tools: [{ name: "x", input_schema: { type: "object" } }] }, "skriva", 0), { max_uses: null });
  const utanTak = webSearchCheck({ ...fraga, tools: [websok()] }, "research", 0);
  assert("fel" in utanTak && utanTak.fel.startsWith("zeus_spärr"));
});

Deno.test("146: kontraktets verktygsform prövas av växelns validering", async () => {
  const ok = await readJson("request.ok.research-websok.json", examples);
  assertEquals(validateRequest(ok), []);
  const utan = structuredClone(ok);
  delete utan.request.tools[0].max_uses;
  assert(validateRequest(utan).some((e) => e.includes("max_uses")));
  const okand = structuredClone(ok);
  okand.request.tools[0].user_location = { country: "SE" };
  assert(validateRequest(okand).some((e) => e.includes("user_location")));
});

const snapshot = { sek_per_mtok_in: 0.5, sek_per_mtok_out: 2.5, lang_kontext_troskel: 100000, faktor_f: 5, faktor_m: 1,
                   websok_sek_per_sokning: 0.1 };
const worstOf = (s: typeof snapshot, kontext: number, maxTokens: number, maxUses: number) => {
  const f = kontext > s.lang_kontext_troskel ? s.faktor_f : 1;
  return Math.ceil(((kontext * s.sek_per_mtok_in * f + maxTokens * s.sek_per_mtok_out * f) / 1e6 + maxUses * s.websok_sek_per_sokning) * 10000) / 10000;
};

Deno.test("146: avräkningen med sparade priser (R10-exemplet) och aldrig över värsta fallet för samma prisrad", () => {
  // §7.2d: 100 001 in, 64 000 ut, en sökning ger (0,05 + 0,16) × 5 + 0,1 ≈ 1,15 kr.
  assertEquals(researchCostSek({ input_tokens: 100001, output_tokens: 64000, server_tool_use: { web_search_requests: 1 } }, snapshot), 1.15);
  assertEquals(worstOf(snapshot, 100001, 64000, 1), 1.1501);
  // Under tröskeln gäller ingen faktor; sökavgift bara för räknade sökningar.
  assertEquals(researchCostSek({ input_tokens: 1000, output_tokens: 1000 }, snapshot), 0.003);
  assertEquals(researchCostSek({ input_tokens: 1000, output_tokens: 1000, server_tool_use: { web_search_requests: 2 } }, snapshot), 0.203);
  for (const [tin, tout, n] of [[100001, 64000, 1], [99999, 64000, 1], [50000, 10, 0], [100001, 1, 1], [1, 64000, 1]]) {
    assert(researchCostSek({ input_tokens: tin, output_tokens: tout, server_tool_use: { web_search_requests: n } }, snapshot)
             <= worstOf(snapshot, 100001, 64000, 1), `${tin}/${tout}/${n}`);
  }
  assertEquals(webSearchRequests({ input_tokens: 1, output_tokens: 1 }), 0);
  assertThrows(() => webSearchRequests({ input_tokens: 1, output_tokens: 1, server_tool_use: { web_search_requests: -1 } }));
  assertThrows(() => webSearchRequests({ input_tokens: 1, output_tokens: 1, server_tool_use: { web_search_requests: null } }));
  assertEquals(webSearchRequests({ input_tokens: 1, output_tokens: 1, server_tool_use: {} }), 0);
});

Deno.test("146: utfallet för ett researchanrop: klar, fel för 0 kr, annars osaker", () => {
  const usage = { input_tokens: 10, output_tokens: 5 };
  assertEquals(researchUtfall(200, { content: [], usage }), "klar");
  // R9: ett web_search_tool_result_error i ett 200-svar debiterar ändå tokens.
  assertEquals(researchUtfall(200, { content: [{ type: "web_search_tool_result", content: { type: "web_search_tool_result_error" } }], usage }), "klar");
  assertEquals(researchUtfall(200, { content: [] }), "osaker");
  // C2 #157 F2: en närvarande men otolkbar räknare eller tokenfält blir osaker, aldrig klar med 0.
  for (const bad of [{ server_tool_use: { web_search_requests: "not-a-number" } }, { server_tool_use: { web_search_requests: -1 } },
                     { server_tool_use: { web_search_requests: 1.5 } }, { server_tool_use: "x" },
                     { cache_read_input_tokens: -1 }, { cache_creation_input_tokens: "10" }, { cache_read_input_tokens: Infinity },
                     { input_tokens: 1.5 },
                     // Omgranskningen: ett närvarande fält med null är inte ett saknat fält.
                     { cache_read_input_tokens: null }, { cache_creation_input_tokens: null }, { server_tool_use: null },
                     { server_tool_use: { web_search_requests: null } }]) {
    assertEquals(researchUtfall(200, { content: [], usage: { ...usage, ...bad } }), "osaker", JSON.stringify(bad));
  }
  assertEquals(researchUtfall(200, { content: [], usage: { ...usage, server_tool_use: { web_search_requests: 2 }, cache_read_input_tokens: 0 } }), "klar");
  for (const s of [400, 401, 403, 404, 413, 429]) {
    assertEquals(researchUtfall(s, { type: "error", error: { type: "x" } }), "fel", String(s));
  }
  assertEquals(researchUtfall(429, "inte json"), "osaker");
  for (const s of [500, 502, 503, 529]) assertEquals(researchUtfall(s, { type: "error", error: {} }), "osaker", String(s));
  assertEquals(researchUtfall(null, null), "osaker");
});

// C2 #157 F3: bara ett validerat felkuvert släpper reservationen för 0 kr.
const AVVISAT = [400, 401, 403, 404, 413, 429];
const OTOLKBARA_FELKROPPAR: unknown[] = [{ error: null }, { error: [] }, { error: {} }];
const VALIDA_FELKUVERT = [
  { type: "error", error: { type: "invalid_request_error", message: "x" } },
  { type: "error", error: { type: "authentication_error" } },
  { type: "error", error: { type: "permission_error", message: "x" } },
  { type: "error", error: { type: "not_found_error", message: "x" } },
  { type: "error", error: { type: "request_too_large", message: "x" } },
  { type: "error", error: { type: "rate_limit_error", message: "x" } },
];

Deno.test("146 F3: otolkbar felkropp vid 4xx blir osaker, aldrig fel för 0 kr", () => {
  // De 18 fallen från granskningen 5638617214.
  for (const s of AVVISAT) {
    for (const b of OTOLKBARA_FELKROPPAR) {
      assertEquals(researchUtfall(s, b), "osaker", `${s} ${JSON.stringify(b)}`);
    }
  }
  // Fler former som inte är ett validerat kuvert.
  for (const b of [{ type: "error" }, { type: "error", error: null }, { type: "error", error: [] }, { type: "error", error: {} },
                   { type: "error", error: { type: "" } }, { type: "error", error: { type: 1 } }, { type: "x", error: { type: "y" } },
                   { error: { type: "rate_limit_error" } }, [], null, "fel"]) {
    assertEquals(researchUtfall(429, b), "osaker", JSON.stringify(b));
  }
  AVVISAT.forEach((s, i) => assertEquals(researchUtfall(s, VALIDA_FELKUVERT[i]), "fel", String(s)));
  for (const s of [500, 529]) assertEquals(researchUtfall(s, VALIDA_FELKUVERT[0]), "osaker", String(s));
  assertEquals(arFelkuvert(VALIDA_FELKUVERT[0]), true);
  assertEquals(arFelkuvert({ type: "error", error: {} }), false);
});

Deno.test("146 F3: avräkningen skriver ingen kostnad när kroppen är otolkbar", () => {
  for (const s of AVVISAT) {
    for (const b of OTOLKBARA_FELKROPPAR) {
      const a = researchAvrakning(s, b, snapshot);
      assertEquals(a, { status: "osaker" }, `${s} ${JSON.stringify(b)}`);
      assertEquals("kostnad_sek" in a, false);
    }
  }
  AVVISAT.forEach((s, i) => assertEquals(researchAvrakning(s, VALIDA_FELKUVERT[i], snapshot), { status: "fel", kostnad_sek: 0 }));
  assertEquals(researchAvrakning(500, { type: "error", error: { type: "api_error" } }, snapshot), { status: "osaker" });
  assertEquals(researchAvrakning(null, null, snapshot), { status: "osaker" });
  assertEquals(researchAvrakning(200, { content: [] }, snapshot), { status: "osaker" });
  assertEquals(researchAvrakning(200, { content: [], usage: { input_tokens: 1000, output_tokens: 1000, server_tool_use: { web_search_requests: 2 } } }, snapshot),
               { status: "klar", kostnad_sek: 0.203, web_search_requests: 2, tokens_in: 1000, tokens_out: 1000 });
});

Deno.test("146: researchens databasspärrar blir kontraktets felkoder", () => {
  assertEquals(mapDbError("zeus_spärr: research otillgänglig: kontext_tak_tokens saknas"), "ingen_modell");
  assertEquals(mapDbError("zeus_spärr: research är spärrad efter en avvikelse; ägaren häver spärren"), "ingen_modell");
  assertEquals(mapDbError("zeus_spärr: ett osäkert researchanrop i försöket väntar på ägarens avstämning"), "redan_kort");
  assertEquals(mapDbError("vaxel_spärr: research kräver ett pågående researchförsök för uppdraget"), "ogiltigt_anrop");
  assertEquals(mapDbError("budget_spärr: gemensamt månadstak 500 kr"), "budget_sparr");
});

Deno.test("steg 3: byggorderns modellval låser växeln per fas", () => {
  const o = { status: "byggs", bygg_leverantor: "anthropic", bygg_modell: "claude-sonnet-5-5",
              granskare_leverantor: "gemini_vertex_eu", granskare_modell: "gemini-3-pro" };
  assertEquals(orderLock([o], "koda-liten"), { provider: "anthropic", model: "claude-sonnet-5-5" });
  assertEquals(orderLock([o], "koda-stor"), { provider: "anthropic", model: "claude-sonnet-5-5" });
  assertEquals(orderLock([o], "granska"), null);
  const g = { ...o, status: "granskas" };
  assertEquals(orderLock([g], "granska"), { provider: "gemini_vertex_eu", model: "gemini-3-pro" });
  assertEquals(orderLock([g], "koda-liten"), null);
  assertEquals(orderLock([{ ...o, bygg_modell: null }], "koda-liten"), null);
  assertEquals(orderLock(null, "koda-liten"), null);
  assertEquals(orderLock([o], "research"), null);
});

Deno.test("261: en utredning är låst till databasens val, före orderns och arbetsytans lås", () => {
  assertEquals(utredningLock(null), null);
  assertEquals(utredningLock([]), null);
  assertEquals(utredningLock([{ leverantor: null, modell: null }]), null);
  assertEquals(utredningLock([{ leverantor: "openai", modell: "m" }]), { provider: "openai", model: "m" });
  const plan = planRoutes([AN], utredningLock([{ leverantor: "openai", modell: "m" }]), 0, false);
  assertEquals(plan.map((x) => x.provider), ["openai"]);
});

