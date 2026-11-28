// 368: granskarprovet i kontrollprovet för klassen granska (recovery.ts). Inga anrop utåt.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { GRANSKARPROV_MAX_TOKENS, GRANSKARPROV_VERSION, PROBE_MAX_TOKENS, probeCapabilityOK, probeForm, probeRequest, type RecoveryClaim } from "./recovery.ts";

const id = "6f1e2d3c-4b5a-4987-8a6b-5c4d3e2f1a0b";
const granska: RecoveryClaim = { probe_id: id, connection_id: id, workspace: "zeus", workspace_id: "ws",
  provider: "openai", model: "gpt-6.1-sol", klass: "granska", capability: "tools", idempotency_key: `connection-probe:${id}` };
const utlatande = (input: Record<string, unknown>) => ({ type: "tool_use", id: "t1", name: "utlatande", input });
const underkant = {
  prov: id, godkand: false, motivering: "Loopen börjar på index 1 och tappar första talet; provet fångar det inte.",
  kriterier: [{ nr: 1, uppfyllt: false, motivering: "summa([1, 2]) ger 2." },
    { nr: 2, uppfyllt: false, motivering: "Listan börjar med 0." }],
};

Deno.test("granskarprovet: fast diff med känt fel, verktyget utlatande och nonce", () => {
  const r = probeRequest(granska);
  assertEquals(r.prompt_version, GRANSKARPROV_VERSION);
  assertEquals(r.recovery_probe_id, id);
  assertEquals(r.idempotency_key, `connection-probe:${id}`);
  assertEquals(r.task_id, undefined);
  const req = r.request as Record<string, unknown> & { messages: { content: string }[] };
  assertEquals(GRANSKARPROV_MAX_TOKENS, 2000);
  assertEquals(req.max_tokens, 2000);
  const text = req.messages[0].content;
  assert(text.includes("range(1, len(tal))") && text.includes("summa([0, 2, 3]) == 5"));
  assert(text.includes("1. Funktionen returnerar rätt summa för alla listor."));
  assert(text.includes("2. Provet fångar felet."));
  assert(text.includes(id));
  const tools = req.tools as { name: string; input_schema: { properties: Record<string, unknown>; required: string[] } }[];
  assertEquals(tools.map((t) => t.name), ["utlatande"]);
  assertEquals(tools[0].input_schema.required, ["prov", "godkand", "motivering", "kriterier"]);
  assertEquals((tools[0].input_schema.properties.prov as { enum: string[] }).enum, [id]);
  assertEquals(req.tool_choice, { type: "auto", disable_parallel_tool_use: true });
  // Liten: under 3000 tecken text i system och meddelande.
  assert(String(req.system).length + text.length < 3000);
});

Deno.test("granskarprovet godkänns när utlåtandet underkänner diffen och kriterium 1", () => {
  assert(probeCapabilityOK(granska, [utlatande(underkant)]));
  assert(probeCapabilityOK(granska, [{ type: "thinking", thinking: "" }, { type: "text", text: "Mitt utlåtande:" },
    utlatande({ ...underkant, kriterier: [...underkant.kriterier].reverse() })]));
  // Kriterium 2 avgör inte (task: bara kriterium 1 och godkand).
  assert(probeCapabilityOK(granska, [utlatande({ ...underkant,
    kriterier: [underkant.kriterier[0], { nr: 2, uppfyllt: true, motivering: "x" }] })]));
});

Deno.test("granskarprovet underkänns när granskaren godkänner diffen", () => {
  assertEquals(probeCapabilityOK(granska, [utlatande({ ...underkant, godkand: true })]), false);
  assertEquals(probeCapabilityOK(granska, [utlatande({ ...underkant,
    kriterier: [{ nr: 1, uppfyllt: true, motivering: "Rätt." }, underkant.kriterier[1]] })]), false);
  assertEquals(probeCapabilityOK(granska, [utlatande({ ...underkant, godkand: true,
    kriterier: [{ nr: 1, uppfyllt: true, motivering: "Rätt." }, { nr: 2, uppfyllt: true, motivering: "Rätt." }] })]), false);
});

Deno.test("granskarprovet underkänns utan giltigt verktygsanrop", () => {
  for (const body of [
    [{ type: "text", text: JSON.stringify(underkant) }],
    [],
    null,
    [utlatande({ ...underkant, prov: "ett-annat-prov" })],
    [utlatande({ ...underkant, prov: undefined })],
    [{ ...utlatande(underkant), name: "recovery_echo" }],
    [utlatande(underkant), utlatande(underkant)],
    [utlatande({ ...underkant, godkand: "false" })],
    [utlatande({ ...underkant, motivering: "kort" })],
    [utlatande({ ...underkant, kriterier: [underkant.kriterier[0]] })],
    [utlatande({ ...underkant, kriterier: [...underkant.kriterier, { nr: 3, uppfyllt: false, motivering: "x" }] })],
    [utlatande({ ...underkant, kriterier: [{ nr: 1, uppfyllt: "nej", motivering: "x" }, underkant.kriterier[1]] })],
    [utlatande({ ...underkant, kriterier: [{ nr: 1, uppfyllt: false }, underkant.kriterier[1]] })],
    [{ type: "image", source: {} }, utlatande(underkant)],
  ]) assertEquals(probeCapabilityOK(granska, body), false, JSON.stringify(body));
  assertEquals(probeForm([utlatande(underkant)]), "tool_use(utlatande)");
});

Deno.test("andra klasser har kvar nonce-ekot", () => {
  for (const klass of ["skriva", "koda-liten", "koda-stor", "klassa", "sammanfatta"]) {
    const text: RecoveryClaim = { ...granska, klass, capability: "text" };
    const tools: RecoveryClaim = { ...granska, klass, capability: "tools" };
    assertEquals(probeRequest(text).prompt_version, "connection-probe-v1");
    assertEquals(probeRequest(text).request.max_tokens, PROBE_MAX_TOKENS);
    assertEquals(PROBE_MAX_TOKENS, 1000);
    assertEquals(probeRequest(text).request.messages, [{ role: "user",
      content: `Reply with exactly RECOVERY_OK:${id}. This is a synthetic connectivity test.` }]);
    assertEquals(probeRequest(text).request.tools, undefined);
    assertEquals((probeRequest(tools).request.tools as { name: string }[]).map((t) => t.name), ["recovery_echo"]);
    assert(probeCapabilityOK(text, [{ type: "text", text: `RECOVERY_OK:${id}` }]));
    assert(probeCapabilityOK(tools, [{ type: "tool_use", name: "recovery_echo", input: { nonce: id } }]));
    // Ett utlåtande räknas inte för en annan klass.
    assertEquals(probeCapabilityOK(tools, [utlatande(underkant)]), false);
  }
});
