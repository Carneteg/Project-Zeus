// Körs med övriga Deno-prov: deno test --allow-read supabase/functions/vaxel/
import { ok as assert, deepStrictEqual as assertEquals } from "node:assert";
import {
  KODA_LITEN_ROUTNING,
  kodaLitenAnropbar,
  valbaraFamiljer,
  type RoutRad,
} from "./koda_liten_familjer.ts";

const VERKTYG = {
  messages: [{ role: "user", content: "Lägg till en rad." }],
  max_tokens: 200,
  tools: [{
    name: "write_file",
    description: "Skriv fil",
    input_schema: { type: "object", properties: { path: { type: "string" } } },
  }],
  tool_choice: { type: "auto" },
};

Deno.test("koda-liten: routningsdata ger minst två valbara familjer med verktyg", () => {
  const familjer = valbaraFamiljer(KODA_LITEN_ROUTNING, VERKTYG);
  assert(familjer.length >= 2, familjer.join(","));
  assert(familjer.includes("anthropic"), "anthropic ska vara valbar");
  assert(familjer.includes("openai"), "openai/gpt-6.1-sol ska vara valbar via Responses");
  assertEquals(familjer, ["anthropic", "deepseek", "gemini_aistudio", "moonshot", "openai"]);
  for (const borta of ["deepinfra", "nebius"]) {
    assert(!KODA_LITEN_ROUTNING.some((r) => r.provider === borta), borta);
  }
});

Deno.test("koda-liten: messages som saknas eller inte är en lista kraschar inte", () => {
  const openai = KODA_LITEN_ROUTNING.find((r) => r.provider === "openai")!;
  const anthropic = KODA_LITEN_ROUTNING.find((r) => r.provider === "anthropic")!;
  const fel = [{}, { messages: null }, { messages: "nej" }, { messages: 1 }, { messages: { role: "user" } }];
  for (const request of fel) {
    assertEquals(kodaLitenAnropbar(openai, request), false);
    assertEquals(kodaLitenAnropbar(anthropic, request), false);
    assertEquals(valbaraFamiljer(KODA_LITEN_ROUTNING, request), []);
  }
});

Deno.test("koda-liten: en ensam familj räcker inte, och en okänd OpenAI-modell hoppas över", () => {
  const baraAnthropic: RoutRad[] = [{ ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" }];
  assertEquals(valbaraFamiljer(baraAnthropic, VERKTYG), ["anthropic"]);
  const okand: RoutRad = { ordning: 9, provider: "openai", model: "gpt-okand" };
  assert(!kodaLitenAnropbar(okand, VERKTYG));
  const borttagen: RoutRad = { ordning: 9, provider: "deepinfra", model: "moonshotai/Kimi-K3" };
  assert(!kodaLitenAnropbar(borttagen, VERKTYG));
});
