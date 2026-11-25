// Strukturerat svar: giltigt JSON-block → ok; saknas/trasigt → felorsak.
// Auto när prompten nämner ```json; explicit kraver_json_block true/false.
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  anropKraverJsonBlock,
  contentText,
  extractJsonBlock,
  validateRequest,
  type VaxelRequest,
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

async function basAnrop(): Promise<Record<string, unknown>> {
  return structuredClone(await readJson("../../../contracts/vaxel/examples/request.ok.json"));
}

Deno.test("extractJsonBlock: giltigt objekt", () => {
  const r = extractJsonBlock("motivering\n```json\n{\"steg\":[1]}\n```\n");
  assert(r.ok);
  assertEquals(r.value, { steg: [1] });
});

Deno.test("extractJsonBlock: saknas → fel", () => {
  const r = extractJsonBlock("bara text utan block");
  assert(!r.ok);
  assertEquals(r.fel, "saknar JSON-block");
});

Deno.test("extractJsonBlock: trasig JSON → fel", () => {
  const r = extractJsonBlock("```json\n{nej\n```");
  assert(!r.ok);
  assertEquals(r.fel, "JSON-blocket går inte att tolka");
});

Deno.test("contentText: blocklista", () => {
  assertEquals(contentText([{ type: "text", text: "a" }, { type: "text", text: "b" }]), "a\nb");
  assertEquals(contentText("ren"), "ren");
});

Deno.test("anropKraverJsonBlock: auto när prompt nämner ```json", async () => {
  const ok = await basAnrop() as unknown as VaxelRequest;
  assert(!anropKraverJsonBlock(ok), "request.ok har inget ```json");
  const med = {
    ...ok,
    request: {
      ...ok.request,
      messages: [{ role: "user", content: "Svara med ett JSON-block mellan ```json och ```." }],
    },
  };
  assert(anropKraverJsonBlock(med));
});

Deno.test("anropKraverJsonBlock: explicit true/false", async () => {
  const ok = await basAnrop() as unknown as VaxelRequest;
  assert(anropKraverJsonBlock({ ...ok, kraver_json_block: true }));
  assert(!anropKraverJsonBlock({
    ...ok,
    kraver_json_block: false,
    request: {
      ...ok.request,
      messages: [{ role: "user", content: "```json krävs egentligen" }],
    },
  }));
});

Deno.test("anropKraverJsonBlock: typat_beslut aldrig (egen väg)", async () => {
  const ok = await basAnrop() as unknown as VaxelRequest;
  assert(!anropKraverJsonBlock({ ...ok, klass: "typat_beslut", kraver_json_block: true }));
});

Deno.test("kraver_json_block: validateRequest och schema", async () => {
  const ok = await basAnrop();
  assertEquals(validateRequest(ok), []);
  assert(requestSchema(ok));

  assertEquals(validateRequest({ ...ok, kraver_json_block: true }), []);
  assert(requestSchema({ ...ok, kraver_json_block: true }));
  assertEquals(validateRequest({ ...ok, kraver_json_block: false }), []);
  assert(requestSchema({ ...ok, kraver_json_block: false }));

  assert(validateRequest({ ...ok, kraver_json_block: null }).some((e) => e.includes("kraver_json_block")));
  assert(!requestSchema({ ...ok, kraver_json_block: "ja" }));
});
