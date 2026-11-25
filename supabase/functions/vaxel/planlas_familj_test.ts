// Planlås: las_familjer begränsar kandidaterna; tom lista efter filter → tydligt fel, aldrig tyst fallback.
// Andra klasser utan fältet är opåverkade.
// Lokala assert-hjälpare (jsr.io kan saknas i cloud-agent-egress); CI kör samma fil.
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  filterLasFamiljer,
  planRoutes,
  type Route,
  validateRequest,
} from "./core.ts";

function assert(cond: unknown, msg = "assert"): asserts cond {
  if (!cond) throw new Error(msg);
}
function assertEquals(a: unknown, b: unknown, msg?: string): void {
  const as = JSON.stringify(a);
  const bs = JSON.stringify(b);
  if (as !== bs) throw new Error(msg ?? `${as} !== ${bs}`);
}

const here = new URL(".", import.meta.url);
const readJson = async (rel: string) => JSON.parse(await Deno.readTextFile(new URL(rel, here)));
const ajv = new Ajv2020({ allErrors: true, strict: false });
const requestSchema = ajv.compile(await readJson("schemas/request.schema.json"));

const routes: Route[] = [
  { ordning: 1, provider: "mistral", model: "mistral-small" },
  { ordning: 2, provider: "anthropic", model: "claude-sonnet-5-5" },
  { ordning: 3, provider: "openai", model: "gpt-6.1-sol" },
];

async function basAnrop(): Promise<Record<string, unknown>> {
  return structuredClone(await readJson("../../../contracts/vaxel/examples/request.ok.json"));
}

Deno.test("las_familjer: behåller bara angivna familjer", () => {
  const { kept, hoppade } = filterLasFamiljer(routes, ["anthropic"]);
  assertEquals(kept.map((r) => r.provider), ["anthropic"]);
  assertEquals(hoppade.map((r) => r.provider), ["mistral", "openai"]);
});

Deno.test("las_familjer: tom behållen lista — ingen tyst fallback", () => {
  const { kept, hoppade } = filterLasFamiljer(routes, ["deepseek"]);
  assertEquals(kept, []);
  assertEquals(hoppade.length, 3);
});

Deno.test("las_familjer: saknas → alla kandidater kvar (andra klasser opåverkade)", () => {
  assertEquals(filterLasFamiljer(routes, null).kept, routes);
  assertEquals(filterLasFamiljer(routes, undefined).kept, routes);
  assertEquals(filterLasFamiljer(routes, null).hoppade, []);
});

Deno.test("las_familjer: gäller även efter planRoutes/lås", () => {
  const locked = planRoutes(routes, { provider: "mistral", model: "mistral-small" }, 0, false);
  const { kept, hoppade } = filterLasFamiljer(locked, ["anthropic"]);
  assertEquals(kept, []);
  assertEquals(hoppade.map((r) => r.provider), ["mistral"]);
});

Deno.test("las_familjer: validateRequest och kontraktsschema", async () => {
  const ok = await basAnrop();
  assertEquals(validateRequest(ok), []);
  assert(requestSchema(ok));

  const med = { ...ok, las_familjer: ["anthropic", "openai"] };
  assertEquals(validateRequest(med), []);
  assert(requestSchema(med), JSON.stringify(requestSchema.errors));

  assert(validateRequest({ ...ok, las_familjer: [] }).some((e) => e.includes("las_familjer")));
  assert(validateRequest({ ...ok, las_familjer: null }).some((e) => e.includes("las_familjer")),
    "null avvisas — schema är array-only; utelämna fältet för ingen begränsning");
  assert(!requestSchema({ ...ok, las_familjer: null }), "Ajv avvisar null");
  assert(validateRequest({ ...ok, las_familjer: ["Anthropic"] }).includes("ogiltigt las_familjer-id"));
  assert(validateRequest({ ...ok, las_familjer: ["anthropic", "anthropic"] }).includes("las_familjer får inte ha dubbletter"));
  assert(validateRequest({ ...ok, las_familjer: "anthropic" }).some((e) => e.includes("las_familjer")));
});

Deno.test("las_familjer: utan fält är skriva/klassa oförändrade i valideringen", async () => {
  const ok = await basAnrop();
  for (const klass of ["skriva", "klassa", "koda-liten", "sammanfatta"]) {
    const body = { ...structuredClone(ok), klass };
    assertEquals(validateRequest(body), [], klass);
    assert(requestSchema(body), klass);
  }
});
