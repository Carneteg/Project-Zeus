import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { compactContext, contextPath, extractAnswer, systemPrompt, validateDialogRequest } from "./core.ts";

const valid = {
  contract_version: 1,
  question: "Vad blockerar Zeus just nu?",
  contexts: ["zeus", "projects"],
  idempotency_key: "dialog-test-1",
};

Deno.test("dialogkontraktet nekar okända fält och fel projekt", () => {
  assertEquals(validateDialogRequest(valid), []);
  assert(validateDialogRequest({ ...valid, model: "claude" }).some((x) => x.includes("okänt fält")));
  assert(validateDialogRequest({ ...valid, project_slug: "../annan" }).includes("ogiltig project_slug"));
  assert(validateDialogRequest({ ...valid, contexts: ["zeus", "zeus"] }).includes("ogiltiga contexts"));
});

Deno.test("projektkontext filtreras server-side", () => {
  assertEquals(contextPath("projects", "mitt-projekt"), "zeus_projekt_drift?slug=eq.mitt-projekt&select=*&limit=20");
  assert(!contextPath("zeus", null)?.includes("secrets"));
});

Deno.test("bara textblock blir svar och kontext kapas", () => {
  assertEquals(extractAnswer([{ type: "text", text: "Svar" }, { type: "tool_use", input: {} }]), "Svar");
  assertEquals(extractAnswer([]), null);
  assert(compactContext({ x: "a".repeat(100) }, 20).endsWith("…[avkortat]"));
  assert(systemPrompt(["zeus"], []).includes("inga verktyg"));
});
