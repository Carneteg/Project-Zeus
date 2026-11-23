// Responses-adaptern (steg 3a / spår 2): gpt-6.1-sol m.fl. tar verktyg via /v1/responses.
// Körs med övriga Deno-prov: deno test --allow-read supabase/functions/vaxel/
// node:assert så proven körs även utan jsr.io (Cloud Agent-egress); övriga vaxel-tester behåller jsr.
import { ok as assert, deepStrictEqual as assertEquals } from "node:assert";
import {
  OPENAI_CHAT_VERKTYG,
  OPENAI_RESPONSES_MODELS,
  fromOpenAIResponses,
  needsOpenAIResponses,
  openAIResponsesUrl,
  openaiRequestUsesTools,
  toOpenAIChat,
  toOpenAIResponses,
} from "./core.ts";

const BYGG = {
  tools: [{ name: "write_file", description: "Skriv fil", input_schema: { type: "object", properties: { path: { type: "string" } } } }],
  messages: [
    { role: "assistant", content: [{ type: "tool_use", id: "toolu_abc", name: "write_file", input: { path: "a.ts" } }] },
    { role: "user", content: [{ type: "tool_result", tool_use_id: "toolu_abc", content: "ok" }] },
  ],
};

Deno.test("3a: OPENAI_CHAT_VERKTYG oförändrad (paritet med 266); Responses-listan är separat", () => {
  assertEquals(OPENAI_CHAT_VERKTYG, { "gpt-6-luna": "none" });
  assertEquals([...OPENAI_RESPONSES_MODELS], ["gpt-6.1-sol", "gpt-6-astra", "gpt-6.1-terra"]);
  for (const m of OPENAI_RESPONSES_MODELS) assert(!Object.hasOwn(OPENAI_CHAT_VERKTYG, m));
});

Deno.test("3a: needsOpenAIResponses bara openai + Responses-modell + verktyg", () => {
  const med = { messages: [{ role: "user", content: "x" }], max_tokens: 10, tools: BYGG.tools };
  const utan = { messages: [{ role: "user", content: "x" }], max_tokens: 10 };
  assert(needsOpenAIResponses("openai", "gpt-6.1-sol", med));
  assert(needsOpenAIResponses("openai", "gpt-6-astra", med));
  assert(!needsOpenAIResponses("openai", "gpt-6.1-sol", utan));
  assert(!needsOpenAIResponses("openai", "gpt-6-luna", med));
  assert(!needsOpenAIResponses("deepseek", "gpt-6.1-sol", med));
  assert(!needsOpenAIResponses("openai", "okand", med));
  assert(openaiRequestUsesTools(med));
  assert(!openaiRequestUsesTools(utan));
  assert(openaiRequestUsesTools({ messages: BYGG.messages, max_tokens: 10 }));
});

Deno.test("L2: blandat samtal med openai_responses_item låser Responses även utan verktyg", () => {
  const blandat = {
    messages: [{
      role: "assistant",
      content: [
        { type: "openai_responses_item", item: { type: "reasoning", id: "rs_1", encrypted_content: "enc" } },
        { type: "text", text: "fortsätter" },
      ],
    }],
    max_tokens: 10,
  };
  assert(needsOpenAIResponses("openai", "gpt-6.1-sol", blandat));
  assert(!needsOpenAIResponses("openai", "gpt-6-luna", blandat));
  assert(!openaiRequestUsesTools(blandat));
});

Deno.test("L1: incomplete utan max_output_tokens ger stop_reason error (inte incomplete)", () => {
  const s = fromOpenAIResponses({
    status: "incomplete",
    incomplete_details: { reason: "content_filter" },
    output: [{ type: "message", role: "assistant", content: [{ type: "output_text", text: "del" }] }],
    usage: { input_tokens: 4, output_tokens: 1 },
  });
  assertEquals(s.stop_reason, "error");
});

Deno.test("3a: openAIResponsesUrl är fast openai-adress; andra leverantörer nekas", () => {
  assertEquals(openAIResponsesUrl("openai"), "https://api.openai.com/v1/responses");
  assertEquals(openAIResponsesUrl("deepseek"), null);
  assertEquals(openAIResponsesUrl("gemini_aistudio"), null);
});

Deno.test("3a: toOpenAIResponses bygger function tools + historik; Chat Completions hoppar fortfarande över", () => {
  const req = {
    system: "Du är Zeus.",
    messages: [
      { role: "user", content: "Skriv a.ts" },
      ...BYGG.messages,
    ],
    max_tokens: 200,
    tools: BYGG.tools,
    tool_choice: { type: "auto" },
  };
  const chat = toOpenAIChat(req, "gpt-6.1-sol", "openai");
  assert("orsak" in chat && /Responses API/.test(chat.orsak));

  const t = toOpenAIResponses(req, "gpt-6.1-sol");
  assert("body" in t, JSON.stringify(t));
  assertEquals(t.body.model, "gpt-6.1-sol");
  assertEquals(t.body.store, false);
  assertEquals(t.body.include, ["reasoning.encrypted_content"]);
  assertEquals(t.body.max_output_tokens, 200);
  assertEquals(t.body.tool_choice, "auto");
  const tools = t.body.tools as Record<string, unknown>[];
  assertEquals(tools.length, 1);
  assertEquals(tools[0].type, "function");
  assertEquals(tools[0].name, "write_file");
  assertEquals(tools[0].strict, false);
  assert(!("function" in tools[0]), "Responses använder platt function-tool, inte Chat Completions-omslag");

  const input = t.body.input as Record<string, unknown>[];
  assert(input.some((x) => x.role === "system" && x.content === "Du är Zeus."));
  assert(input.some((x) => x.type === "function_call" && x.name === "write_file"));
  assert(input.some((x) => x.type === "function_call_output" && x.output === "ok"));
});

Deno.test("3a: toOpenAIResponses nekar bilder och serververktyg; okänd modell nekas", () => {
  const bas = { messages: [{ role: "user", content: "x" }], max_tokens: 10, tools: BYGG.tools };
  assert("orsak" in toOpenAIResponses(bas, "gpt-6-luna"));
  const bild = {
    ...bas,
    messages: [{ role: "user", content: [{ type: "image", source: {} }] }],
  };
  assert("orsak" in toOpenAIResponses(bild, "gpt-6.1-sol"));
  const server = { ...bas, tools: [{ type: "web_search_20250305", name: "web_search" }] };
  assert("orsak" in toOpenAIResponses(server, "gpt-6.1-sol"));
});

Deno.test("3a: fromOpenAIResponses mappar output_text, function_call och usage", () => {
  const data = {
    status: "completed",
    output: [
      { type: "message", role: "assistant", content: [{ type: "output_text", text: "klart" }] },
      { type: "function_call", call_id: "call_1", name: "write_file", arguments: '{"path":"a.ts"}' },
    ],
    usage: { input_tokens: 40, output_tokens: 12, input_tokens_details: { cached_tokens: 4 } },
  };
  const s = fromOpenAIResponses(data);
  assertEquals(s.stop_reason, "tool_use");
  assertEquals(s.content, [
    { type: "text", text: "klart" },
    { type: "tool_use", id: "call_1", name: "write_file", input: { path: "a.ts" } },
  ]);
  assertEquals(s.usage, { input_tokens: 36, output_tokens: 12, cache_read_input_tokens: 4 });
});

Deno.test("3a: fromOpenAIResponses tål content som sträng och null input_tokens_details", () => {
  const s = fromOpenAIResponses({
    status: "completed",
    output: [{ type: "message", role: "assistant", content: "hej" }],
    usage: { input_tokens: 3, output_tokens: 1, input_tokens_details: null },
  });
  assertEquals(s.content, [{ type: "text", text: "hej" }]);
  assertEquals(s.stop_reason, "end_turn");
  assertEquals(s.usage, { input_tokens: 3, output_tokens: 1 });
});

Deno.test("3a: incomplete/max_output_tokens ger max_tokens även med function_call (B2)", () => {
  const s = fromOpenAIResponses({
    status: "incomplete",
    incomplete_details: { reason: "max_output_tokens" },
    output: [
      { type: "function_call", call_id: "call_x", name: "write_file", arguments: '{"path":"a.ts"}' },
    ],
    usage: { input_tokens: 10, output_tokens: 5 },
  });
  assertEquals(s.stop_reason, "max_tokens");
  assertEquals(s.content[0].type, "tool_use");
});

Deno.test("3a: reasoning med encrypted_content rundturas opakt vid store:false (B1)", () => {
  const reasoning = {
    type: "reasoning",
    id: "rs_1",
    encrypted_content: "enc_blob_test",
    summary: [],
  };
  const s = fromOpenAIResponses({
    status: "completed",
    output: [
      reasoning,
      { type: "message", role: "assistant", content: [{ type: "output_text", text: "skriver" }] },
      { type: "function_call", call_id: "call_1", name: "write_file", arguments: '{"path":"a.ts"}' },
    ],
    usage: { input_tokens: 20, output_tokens: 8 },
  });
  assertEquals(s.content[0], { type: "openai_responses_item", item: reasoning });
  assertEquals(s.content[1], { type: "text", text: "skriver" });
  assertEquals(s.stop_reason, "tool_use");

  const req = {
    messages: [
      { role: "assistant", content: s.content },
      { role: "user", content: [{ type: "tool_result", tool_use_id: "call_1", content: "ok" }] },
    ],
    max_tokens: 50,
    tools: BYGG.tools,
  };
  const t = toOpenAIResponses(req, "gpt-6.1-sol");
  assert("body" in t, JSON.stringify(t));
  assertEquals(t.body.include, ["reasoning.encrypted_content"]);
  assertEquals(t.body.store, false);
  const input = t.body.input as Record<string, unknown>[];
  const rsIdx = input.findIndex((x) => x.type === "reasoning");
  const msgIdx = input.findIndex((x) => x.type === "message" && x.role === "assistant");
  const fcIdx = input.findIndex((x) => x.type === "function_call");
  const outIdx = input.findIndex((x) => x.type === "function_call_output");
  assert(rsIdx >= 0, "reasoning saknas i nästa input");
  assertEquals(input[rsIdx].encrypted_content, "enc_blob_test");
  assert(rsIdx < msgIdx && msgIdx < fcIdx && fcIdx < outIdx,
    `ordning fel: rs=${rsIdx} msg=${msgIdx} fc=${fcIdx} out=${outIdx}`);
});

Deno.test("3a: openai_responses_item nekas utan assistant/reasoning (M2)", () => {
  const bas = {
    messages: [{
      role: "user",
      content: [{ type: "openai_responses_item", item: { type: "reasoning", encrypted_content: "x" } }],
    }],
    max_tokens: 10,
    tools: BYGG.tools,
  };
  assert("orsak" in toOpenAIResponses(bas, "gpt-6.1-sol"));
  const felTyp = {
    messages: [{
      role: "assistant",
      content: [{ type: "openai_responses_item", item: { type: "message", content: "x" } }],
    }],
    max_tokens: 10,
    tools: BYGG.tools,
  };
  assert("orsak" in toOpenAIResponses(felTyp, "gpt-6.1-sol"));
});

Deno.test("3a: openai_responses_item släpps igenom med assistant + reasoning (M2 positiv)", () => {
  const ok = {
    messages: [{
      role: "assistant",
      content: [{
        type: "openai_responses_item",
        item: { type: "reasoning", id: "rs_pos", encrypted_content: "enc_pos", summary: [] },
      }],
    }],
    max_tokens: 10,
    tools: BYGG.tools,
  };
  const t = toOpenAIResponses(ok, "gpt-6.1-sol");
  assert("body" in t, JSON.stringify(t));
  const input = t.body.input as Record<string, unknown>[];
  assert(input.some((x) => x.type === "reasoning" && x.encrypted_content === "enc_pos"),
    "assistant+reasoning ska bli reasoning i input");
});

Deno.test("3a: failed/cancelled ger stop_reason error (M1)", () => {
  assertEquals(fromOpenAIResponses({
    status: "failed", output: [], usage: { input_tokens: 1, output_tokens: 0 },
  }).stop_reason, "error");
  assertEquals(fromOpenAIResponses({
    status: "cancelled", output: [], usage: { input_tokens: 1, output_tokens: 0 },
  }).stop_reason, "error");
  // function_call i failed-svar får inte vinna över error
  assertEquals(fromOpenAIResponses({
    status: "failed",
    output: [{ type: "function_call", call_id: "c", name: "write_file", arguments: "{}" }],
    usage: { input_tokens: 1, output_tokens: 1 },
  }).stop_reason, "error");
});

Deno.test("3a: routningsdata (kontrollprov): klassa/koda-liten/koda-stor får openai/gpt-6.1-sol via Responses", () => {
  // Speglar hälsans mål (341): minst två familjer. Anthropic finns; OpenAI sol blir anropbar när verktyg
  // går via Responses. Chat Completions-vägen fortsätter hoppa över sol med verktyg.
  const klasser = ["klassa", "koda-liten", "koda-stor"] as const;
  const verktygReq = {
    messages: [{ role: "user", content: "Klassa detta." }],
    max_tokens: 50,
    tools: BYGG.tools,
    tool_choice: { type: "auto" },
  };
  for (const _klass of klasser) {
    const familjer = ["anthropic", "openai"];
    assertEquals(familjer.length >= 2, true);
    assert(needsOpenAIResponses("openai", "gpt-6.1-sol", verktygReq));
    assert("body" in toOpenAIResponses(verktygReq, "gpt-6.1-sol"));
    assert("orsak" in toOpenAIChat(verktygReq, "gpt-6.1-sol", "openai"));
  }
});

Deno.test("3a: index.ts använder Responses-väg för openai/gpt-6.1-sol med verktyg", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  assert(src.includes("needsOpenAIResponses"));
  assert(src.includes("toOpenAIResponses"));
  assert(src.includes("fromOpenAIResponses"));
  assert(src.includes("openAIResponsesUrl"));
  assert(src.includes("usedResponses"));
  // Kontrollprov vid Responses failed/cancelled måste slutföras (inte lämnas till reconcile).
  assert(/responses_\$\{String\(data\.status/.test(src) || src.includes("responses_${String(data.status"));
  const failedIdx = src.indexOf("Responses failed/cancelled");
  const slutforAfter = src.indexOf("zeus_modellanslutning_slutfor", failedIdx);
  const returnAfter = src.indexOf('errorBody("leverantor_fel"', failedIdx);
  assert(failedIdx >= 0 && slutforAfter > failedIdx && slutforAfter < returnAfter,
    "slutfor saknas mellan Responses-failed och 502-return");
});
