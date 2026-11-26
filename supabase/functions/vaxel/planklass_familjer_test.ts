// Körs med övriga Deno-prov: deno test --allow-read supabase/functions/vaxel/
import { ok as assert, deepStrictEqual as assertEquals, throws } from "node:assert";
import {
  PLAN_KLASS,
  PLAN_ROUTNING,
  GODTAGNA_PLAN_FAMILJER,
  familjerMedGodtagnaPlaner,
  assertMinstTvaFamiljer,
  type RoutRad,
} from "./planklass_familjer.ts";

Deno.test("planklass: fixtur har minst två familjer med godtagna planer", () => {
  assertEquals(PLAN_KLASS, "skriva");
  const familjer = familjerMedGodtagnaPlaner(PLAN_ROUTNING, GODTAGNA_PLAN_FAMILJER);
  assertMinstTvaFamiljer(familjer);
  assertEquals(familjer, ["anthropic", "openai"]);
  assert(familjer.includes("anthropic"));
  assert(familjer.includes("openai"));
  // mistral finns i routningen men inte i godtagna (0 av 7 planer).
  assert(!familjer.includes("mistral"));
  assert(PLAN_ROUTNING.some((r) => r.provider === "mistral"));
});

Deno.test("planklass: en ensam familj fälls", () => {
  const baraSonnet: RoutRad[] = [{ ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" }];
  const familjer = familjerMedGodtagnaPlaner(baraSonnet, GODTAGNA_PLAN_FAMILJER);
  assertEquals(familjer, ["anthropic"]);
  throws(() => assertMinstTvaFamiljer(familjer), /minst två familjer/);
});

Deno.test("planklass: godtagna utanför routningen räknas inte; tom lista fälls", () => {
  assertEquals(familjerMedGodtagnaPlaner(PLAN_ROUTNING, ["gemini_aistudio"]), []);
  throws(() => assertMinstTvaFamiljer([]), /fick 0/);
  // openai i godtagna men saknas i routes → bara anthropic → fälls
  const utanOpenai: RoutRad[] = [
    { ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
    { ordning: 2, provider: "mistral", model: "mistral-small" },
  ];
  const f = familjerMedGodtagnaPlaner(utanOpenai, GODTAGNA_PLAN_FAMILJER);
  assertEquals(f, ["anthropic"]);
  throws(() => assertMinstTvaFamiljer(f), /minst två/);
});
