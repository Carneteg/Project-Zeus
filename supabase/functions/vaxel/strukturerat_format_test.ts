// G0-körning 2 (2026-12-02): baslinjen (desktop_agent_v1_2.py, BASELINE_FORMAT) skickar output_config.format.
// Alla kandidater utom Anthropic hoppades över ("output_config stöds inte i OpenAI-formatet"), och när Anthropics
// anslutning stod i avstämning gav Växeln 409 ingen_modell tre gånger (uppdragen 9163d50b, e07d9f1b, 04e22120).
// Körs med övriga Deno-prov: deno test --allow-read supabase/functions/vaxel/
import { ok as assert, deepStrictEqual as assertEquals } from "node:assert";
import { JSON_SCHEMA_LEVERANTORER, OPENAI_RESPONSES_MODELS, openAIFormat, toOpenAIChat, toOpenAIResponses } from "./core.ts";

const SCHEMA = { type: "object", properties: { summary: { type: "string" } }, required: ["summary"],
                 additionalProperties: false };
const BASLINJE = { system: [{ type: "text", text: "s" }], messages: [{ role: "user", content: "rapport" }],
                   max_tokens: 100, output_config: { effort: "low", format: { type: "json_schema", schema: SCHEMA } } };

Deno.test("G0: baslinjens schema går till leverantörer med strikt json_schema", () => {
  for (const provider of JSON_SCHEMA_LEVERANTORER) {
    const r = toOpenAIChat(BASLINJE, "m", provider);
    assert("body" in r, `${provider}: ${JSON.stringify(r)}`);
    assertEquals(r.body.response_format, { type: "json_schema", json_schema: { name: "svar", schema: SCHEMA, strict: true } });
    assert(!("output_config" in r.body) && !("reasoning_effort" in r.body));
  }
});

Deno.test("G0: Responses-vägen får schemat i text.format", () => {
  const r = toOpenAIResponses(BASLINJE, OPENAI_RESPONSES_MODELS[0]);
  assert("body" in r, JSON.stringify(r));
  assertEquals(r.body.text, { format: { type: "json_schema", name: "svar", schema: SCHEMA, strict: true } });
});

Deno.test("G0: leverantörer utan strikt schema och okända formkrav hoppas över som förut", () => {
  const nej = "output_config stöds inte i OpenAI-formatet";
  for (const provider of ["deepseek", "moonshot", "xiaomi_mimo", undefined]) {
    assertEquals(toOpenAIChat(BASLINJE, "m", provider), { orsak: nej });
  }
  for (const oc of [{ format: { type: "json_schema" } }, { format: { type: "json_schema", schema: SCHEMA, extra: 1 } },
                    { format: { type: "text" } }, { format: { type: "json_schema", schema: [] } },
                    { format: { type: "json_schema", schema: SCHEMA }, annat: 1 }, "low", [1]]) {
    assertEquals(openAIFormat({ output_config: oc }, "openai"), { orsak: nej }, JSON.stringify(oc));
  }
  // Bara effort, eller inget formkrav alls, ger inget schema och ingen ändring av kroppen.
  assertEquals(openAIFormat({ output_config: { effort: "low" } }, "deepseek"), { schema: null });
  assertEquals(openAIFormat({ output_config: null }, "deepseek"), { schema: null });
  const r = toOpenAIChat({ messages: [{ role: "user", content: "x" }], max_tokens: 10, output_config: { effort: "low" } }, "m", "openai");
  assert("body" in r && !("response_format" in r.body));
});
