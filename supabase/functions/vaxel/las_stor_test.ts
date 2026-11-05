// 223 (lucka 3): klassen las-stor i växeln. Körs med de andra växelproven:
//   deno test --allow-read supabase/functions/vaxel/
// index.ts har inga sömmar för prov (Deno.serve och env vid import), så här prövas de rena delarna som
// index.ts använder för regeln och det hårda stoppet: uppskattningen, klassbytet, Vertex-filtret och felkoden.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  errorBody, errorStatus, estimateInputTokens, LAS_STOR_LEVERANTOR, lasStorRoutes, planRoutes, type Route,
  STOR_KONTEXT_STANDARD, stortKontextKlass, toOpenAIChat, validateRequest,
} from "./core.ts";
import { KLASSER } from "./contract.ts";

const here = new URL(".", import.meta.url);
const readJson = async (rel: string) => JSON.parse(await Deno.readTextFile(new URL(rel, here)));
const ajv = new Ajv2020({ allErrors: true, strict: false });
const requestSchema = ajv.compile(await readJson("schemas/request.schema.json"));
const errorSchema = ajv.compile(await readJson("schemas/error.schema.json"));

Deno.test("223: uppskattningen räknar all text i system och messages, fyra tecken per token uppåt", () => {
  assertEquals(estimateInputTokens({ messages: [], max_tokens: 1 }), 0);
  assertEquals(estimateInputTokens({ messages: [{ role: "user", content: "abcde" }] }), 2);
  assertEquals(estimateInputTokens({
    system: [{ type: "text", text: "1234" }],
    messages: [
      { role: "user", content: [{ type: "text", text: "12345678" }] },
      { role: "user", content: [{ type: "tool_result", tool_use_id: "x", content: [{ type: "text", text: "1234" }] }] },
      { role: "user", content: [{ type: "image", source: { type: "base64", media_type: "image/png", data: "A".repeat(4000) } }] },
    ],
  }), 4);
  assertEquals(estimateInputTokens({ system: "x".repeat(400000), messages: [] }), 100000);
});

Deno.test("223: tröskeln gäller från och med 100 000 tokens", () => {
  assertEquals(STOR_KONTEXT_STANDARD, 100000);
  assertEquals(stortKontextKlass("sammanfatta", 99999, 100000), "sammanfatta");
  assertEquals(stortKontextKlass("sammanfatta", 100000, 100000), "las-stor");
  const tecken = (n: number) => ({ messages: [{ role: "user", content: "x".repeat(n) }] });
  assertEquals(stortKontextKlass("sammanfatta", estimateInputTokens(tecken(399996)), 100000), "sammanfatta");
  assertEquals(stortKontextKlass("sammanfatta", estimateInputTokens(tecken(399997)), 100000), "las-stor");
});

Deno.test("223: bara sammanfatta byter klass; bygge och andra klasser byter aldrig på grund av storlek", () => {
  for (const k of KLASSER) {
    const vantat = k === "sammanfatta" || k === "las-stor" ? "las-stor" : k;
    assertEquals(stortKontextKlass(k, 5_000_000, 100000), vantat, k);
  }
  assertEquals(stortKontextKlass("koda-stor", 100000, 100000), "koda-stor");
  assertEquals(stortKontextKlass("skriva", 100000, 100000), "skriva");
  assertEquals(stortKontextKlass("las-stor", 0, 100000), "las-stor");
});

Deno.test("223: las-stor tar bara Vertex EU, även när routningen eller ett lås säger annat", () => {
  const routes: Route[] = [
    { ordning: 1, provider: "gemini_aistudio", model: "gemini-3.8-flash" },
    { ordning: 2, provider: "anthropic", model: "a" },
    { ordning: 3, provider: "gemini_vertex_eu", model: "gemini-3.8-flash" },
    { ordning: 4, provider: "mistral", model: "m" },
  ];
  assertEquals(LAS_STOR_LEVERANTOR, "gemini_vertex_eu");
  assertEquals(lasStorRoutes(routes), [{ ordning: 3, provider: "gemini_vertex_eu", model: "gemini-3.8-flash" }]);
  // Så som index.ts planerar: ett lås till en annan leverantör ger ingen modell, alltså hårt stopp.
  assertEquals(lasStorRoutes(planRoutes(routes, { provider: "anthropic", model: "a" }, 0, false)), []);
  assertEquals(lasStorRoutes(planRoutes(routes, { provider: "gemini_aistudio", model: "gemini-3.8-flash" }, 0, false)), []);
  assertEquals(lasStorRoutes(planRoutes(routes, { provider: "gemini_vertex_eu", model: "gemini-3.5-flash-lite" }, 0, false)),
    [{ ordning: 1, provider: "gemini_vertex_eu", model: "gemini-3.5-flash-lite" }]);
  assertEquals(lasStorRoutes([]), []);
});

Deno.test("223: las-stor finns i kontraktet och hårda stoppet är las_stor_eu_nere med HTTP 503", () => {
  const body = {
    contract_version: 2, workspace: "zeus", klass: "las-stor", trace_id: "task-223.steg-1", prompt_version: "p1",
    exekverare: "moln", request: { messages: [{ role: "user", content: "läs" }], max_tokens: 100 },
  };
  assertEquals(validateRequest(body), []);
  assertEquals(requestSchema(body), true);
  assertEquals(errorStatus("las_stor_eu_nere"), 503);
  const fel = errorBody("las_stor_eu_nere", "las-stor: gemini_vertex_eu kunde inte anropas; ingen annan leverantör prövas",
    "task-223.steg-1", null, [{ provider: "gemini_vertex_eu", model: "gemini-3.8-flash", orsak: "arbetsytan saknar nyckel" }]);
  assertEquals(errorSchema(fel), true, JSON.stringify(errorSchema.errors));
});

Deno.test("las-stor: textdokument, verktygsanrop och verktygsdefinitioner räknas i uppskattningen", () => {
  const dok = { type: "document", source: { type: "text", media_type: "text/plain", data: "x".repeat(400000) } };
  assertEquals(estimateInputTokens({ messages: [{ role: "user", content: [dok] }] }), 100000);
  const anrop = { type: "tool_use", id: "t1", name: "las", input: { fil: "y".repeat(4000) } };
  assert(estimateInputTokens({ messages: [{ role: "assistant", content: [anrop] }] }) > 1000);
  assert(estimateInputTokens({ messages: [], tools: [{ name: "x", description: "z".repeat(4000), input_schema: {} }] }) > 1000);
  // En bild räknas fortfarande inte.
  const bild = { type: "image", source: { type: "base64", media_type: "image/png", data: "A".repeat(400000) } };
  assertEquals(estimateInputTokens({ messages: [{ role: "user", content: [bild] }] }), 0);
});

Deno.test("las-stor: ett anrop som Vertex inte tar emot känns igen före routningen", () => {
  const t = toOpenAIChat({ messages: [{ role: "user", content: "hej" }], max_tokens: 10, output_config: { format: { type: "json_schema", schema: {} } } }, LAS_STOR_LEVERANTOR);
  assert("orsak" in t);
});
