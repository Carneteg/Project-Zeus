// Deno-kontrollprov: koda-liten har minst två valbara familjer (spår 2).
// Körs med: deno test --allow-read supabase/functions/vaxel/
// node:assert så proven körs även utan jsr.io (Cloud Agent-egress).
import { ok as assert, deepStrictEqual as assertEquals, equal as assertEqual } from "node:assert";
import {
  needsOpenAIResponses,
  toOpenAIChat,
  toOpenAIResponses,
} from "./core.ts";
import {
  KODA_LITEN_KLASS,
  KODA_LITEN_ROUTING,
  kodaLitenFamiljer,
  kodaLitenHarMinstTvaFamiljer,
  type KodaLitenRoute,
} from "./koda_liten_routing.ts";

const VERKTYG = {
  tools: [{
    name: "write_file",
    description: "Skriv fil",
    input_schema: { type: "object", properties: { path: { type: "string" } } },
  }],
  messages: [{ role: "user", content: "Skriv a.ts" }],
  max_tokens: 80,
  tool_choice: { type: "auto" },
};

/** En familj är valbar för verktygsanrop i koda-liten när översättningen inte ger orsak. */
function verktygValbar(route: KodaLitenRoute): boolean {
  if (route.provider === "anthropic") return true;
  if (route.provider === "openai") {
    if (!needsOpenAIResponses("openai", route.model, VERKTYG)) return false;
    return "body" in toOpenAIResponses(VERKTYG, route.model);
  }
  const t = toOpenAIChat(VERKTYG, route.model, route.provider);
  return "body" in t;
}

Deno.test("koda-liten routningsdata: minst två familjer i kontrollprovet", () => {
  assertEqual(KODA_LITEN_KLASS, "koda-liten");
  assert(kodaLitenHarMinstTvaFamiljer());
  const familjer = kodaLitenFamiljer();
  assertEquals(familjer.sort(), ["anthropic", "openai"]);
  assert(familjer.length >= 2);
  assert(KODA_LITEN_ROUTING.some((r) => r.provider === "anthropic"));
  assert(KODA_LITEN_ROUTING.some((r) => r.provider === "openai" && r.model === "gpt-6.1-sol"));
});

Deno.test("koda-liten routningsdata: båda familjerna är valbara med verktyg", () => {
  const valbara = KODA_LITEN_ROUTING.filter(verktygValbar);
  const familjer = kodaLitenFamiljer(valbara);
  assert(familjer.length >= 2, `förväntade ≥2 valbara familjer, fick ${familjer.join(",")}`);
  assert(familjer.includes("anthropic"));
  assert(familjer.includes("openai"));
  // Chat Completions hoppar fortfarande över sol med verktyg; Responses gör den valbar.
  assert("orsak" in toOpenAIChat(VERKTYG, "gpt-6.1-sol", "openai"));
  assert(needsOpenAIResponses("openai", "gpt-6.1-sol", VERKTYG));
  assert("body" in toOpenAIResponses(VERKTYG, "gpt-6.1-sol"));
});
