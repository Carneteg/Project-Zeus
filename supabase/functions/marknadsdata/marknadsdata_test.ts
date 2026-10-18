// Deno-tester för marknadsdatan (117): deno test --allow-read supabase/functions/marknadsdata/
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { callerRole, maxChargeMicro, microToSek, usdMicro, validateRequest } from "./core.ts";

const ok = { workspace: "zeus", provider: "dataforseo", endpoint: "/v3/keywords", input: { kw: "x" }, idempotency_key: "kop-12345678" };

Deno.test("anropet valideras; okända fält och fel format nekas", () => {
  assertEquals(validateRequest(ok), []);
  assert(validateRequest({ ...ok, model: "x" }).some((e) => e.includes("okänt fält")));
  assert(validateRequest({ ...ok, endpoint: "v3" }).length > 0);
  assert(validateRequest({ ...ok, idempotency_key: "kort" }).length > 0);
  assert(validateRequest({ ...ok, task_id: "inte-uuid" }).length > 0);
  assert(validateRequest({ ...ok, input: [1] }).length > 0);
  assert(validateRequest([]).length > 0);
});

Deno.test("USD-decimalsträngar blir miljondelar utan flyttal", () => {
  assertEquals(usdMicro("0.005"), 5000);
  assertEquals(usdMicro("1.234567"), 1234567);
  assertEquals(usdMicro("12"), 12000000);
  assertEquals(usdMicro("0.1234567"), null);
  assertEquals(usdMicro(0.005), null);
  assertEquals(usdMicro("-1"), null);
});

Deno.test("maxpriset: fast pris, annars taket; högsta utfallsavgiften räknas; utan tak inget köp", () => {
  assertEquals(maxChargeMicro({ rule: { type: "flat", amount_usd: "0.02" } }), 20000);
  assertEquals(maxChargeMicro({ rule: { type: "per_result", per_result_usd: "0.001", cap_usd: "0.5" } }), 500000);
  assertEquals(maxChargeMicro({ rule: { type: "base_plus_per_result", base_usd: "0.01", cap_usd: "0.2" },
                                charges: { TIMED_OUT: "0.3", NO_RESULT: "0" } }), 300000);
  assertEquals(maxChargeMicro({ rule: { type: "per_token", per_million_input_tokens_usd: "1" } }), null);
  assertEquals(maxChargeMicro({ rule: { type: "okänd" } }), null);
  assertEquals(maxChargeMicro(null), null);
  assertEquals(maxChargeMicro({ rule: { type: "flat", amount_usd: "0.02" }, charges: { INTERNAL: "fel" } }), null);
});

Deno.test("kronor avrundas uppåt till fyra decimaler", () => {
  assertEquals(microToSek(20000, 11), 0.22);
  assertEquals(microToSek(1, 11), 0.0001);
  assertEquals(microToSek(5000, 11), 0.055);
  assertEquals(microToSek(0, 11), 0);
});

Deno.test("bara service_role får köpa", () => {
  const enc = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, "");
  assertEquals(callerRole(`Bearer x.${enc({ role: "service_role" })}.y`), "service_role");
  assertEquals(callerRole(`Bearer x.${enc({ role: "anon" })}.y`), "anon");
  assertEquals(callerRole(null), null);
});
