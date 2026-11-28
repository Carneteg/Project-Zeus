// Strukturerat svar: första ```json-blocket; saknas/trasigt → fel och nästa kandidat.
// Kravet gäller bara när anroparen sätter kraver_json_block=true (ingen automatik sedan 2026-11-27).
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import {
  anropKraverJsonBlock,
  contentText,
  extractJsonBlock,
  struktureratSvarBeslut,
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

/** Samma anrop utan verktyg (tools och tool_choice borttagna). */
async function basAnropUtanVerktyg(): Promise<Record<string, unknown>> {
  const b = await basAnrop();
  const { tools: _t, tool_choice: _c, ...rq } = b.request as Record<string, unknown>;
  return { ...b, request: rq };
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

Deno.test("extractJsonBlock: python-block före json räknas inte", () => {
  const r = extractJsonBlock("```python\nprint(1)\n```\ntext\n```json\n{\"a\":1}\n```");
  assert(r.ok);
  assertEquals(r.value, { a: 1 });
});

Deno.test("extractJsonBlock: omärkt block är inte json", () => {
  const r = extractJsonBlock("```\n{\"a\":1}\n```");
  assert(!r.ok);
  assertEquals(r.fel, "saknar JSON-block");
});

Deno.test("extractJsonBlock: första json-blocket vinner", () => {
  const r = extractJsonBlock("```json\n{\"forst\":1}\n```\n```json\n{\"andra\":2}\n```");
  assert(r.ok);
  assertEquals(r.value, { forst: 1 });
});

Deno.test("contentText: blocklista", () => {
  assertEquals(contentText([{ type: "text", text: "a" }, { type: "text", text: "b" }]), "a\nb");
  assertEquals(contentText("ren"), "ren");
});

Deno.test("anropKraverJsonBlock: ingen automatik – prompten styr inte kravet", async () => {
  const ok = await basAnropUtanVerktyg() as unknown as VaxelRequest;
  const prompter = [
    "Svara med ett JSON-block mellan ```json och ```.",
    "[TEXTLÄGE] [OMPLANERA x] [KRITISK] Svara med motivering och planen mellan ```json och ```.",
    // Verifieringen 2026-11-27: prompten citerar planens formatinstruktion men svaret är ett omdöme.
    "Verifiera agentens sammanfattning. Uppdraget sa: lämna planen mellan ```json och ```. Svara VERIFIERAT eller UNDERKÄNT.",
  ];
  for (const klass of ["skriva", "research", "las-stor", "sammanfatta", "granska", "klassa"]) {
    for (const content of prompter) {
      const utan = { ...ok, klass, request: { ...ok.request, messages: [{ role: "user", content }] } } as unknown as VaxelRequest;
      assert(!anropKraverJsonBlock(utan), `${klass}: utan fält, inget krav`);
      const med = {
        ...utan,
        request: { ...utan.request, tools: [{ name: "finish_task", description: "Avsluta", input_schema: { type: "object", properties: {} } }] },
      } as unknown as VaxelRequest;
      assert(!anropKraverJsonBlock(med), `${klass}: med verktyg, inget krav`);
      assert(anropKraverJsonBlock({ ...utan, kraver_json_block: true }), `${klass}: explicit true`);
      assert(anropKraverJsonBlock({ ...med, kraver_json_block: true }), `${klass}: explicit true med verktyg`);
      assert(!anropKraverJsonBlock({ ...utan, kraver_json_block: false }), `${klass}: explicit false`);
    }
  }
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

Deno.test("struktureratSvarBeslut: saknas → fel och fortsatt, inte klar/return", () => {
  const hemlig = "HEMLIGT-INNEHALL-xyz";
  const b = struktureratSvarBeslut({ kraver: true, text: hemlig, lasStor: false, kontrollprov: false });
  assert(b.krav && !b.ok);
  assertEquals(b.status, "fel");
  assertEquals(b.orsak, "ogiltigt_strukturerat_svar");
  assertEquals(b.nasta, "fortsatt");
  assertEquals(b.fel, "ogiltigt strukturerat svar: saknar JSON-block");
  assert(!b.fel.includes(hemlig));
});

Deno.test("struktureratSvarBeslut: trasigt block och python före giltigt json", () => {
  const trasigt = struktureratSvarBeslut({
    kraver: true, text: "```json\n{nej\n```", lasStor: false, kontrollprov: false,
  });
  assert(trasigt.krav && !trasigt.ok);
  assertEquals(trasigt.status, "fel");
  assertEquals(trasigt.fel, "ogiltigt strukturerat svar: JSON-blocket går inte att tolka");
  assertEquals(trasigt.nasta, "fortsatt");
  const ok = struktureratSvarBeslut({
    kraver: true,
    text: "```python\nprint(1)\n```\n```json\n{\"a\":1}\n```",
    lasStor: false,
    kontrollprov: false,
  });
  assert(ok.krav && ok.ok);
});

Deno.test("struktureratSvarBeslut: las-stor och kontrollprov avbryter", () => {
  for (const extra of [
    { lasStor: true, kontrollprov: false },
    { lasStor: false, kontrollprov: true },
  ]) {
    const b = struktureratSvarBeslut({ kraver: true, text: "nej", ...extra });
    assert(b.krav && !b.ok);
    assertEquals(b.status, "fel");
    assertEquals(b.nasta, "avbryt");
  }
});

Deno.test("struktureratSvarBeslut: utan krav ingen felväg", () => {
  assertEquals(
    struktureratSvarBeslut({ kraver: false, text: "nej", lasStor: false, kontrollprov: false }),
    { krav: false },
  );
});

/** L-a (pengar): ogiltigt strukturerat svar måste bokföra verklig kostnad, inte 0.
 *  Mutation kostnad_sek: cost → 0 i index.ts-felvägen ska göra detta prov rött. */
Deno.test("index.ts: ogiltigt strukturerat svar bokför kostnad_sek: cost", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  const start = src.indexOf("const formBeslut = struktureratSvarBeslut");
  assert(start >= 0, "struktureratSvarBeslut-anrop saknas");
  const felIf = src.indexOf("if (formBeslut.krav && !formBeslut.ok)", start);
  assert(felIf > start, "felgren saknas");
  const finishAt = src.indexOf("await finish(anropId,", felIf);
  assert(finishAt > felIf && finishAt < felIf + 500, "finish i felgren saknas");
  const finishEnd = src.indexOf("});", finishAt);
  const finishBlock = src.slice(finishAt, finishEnd + 3);
  assert(
    /kostnad_sek:\s*cost\b/.test(finishBlock),
    "felvägen måste skicka kostnad_sek: cost (verklig kostnad för det underkända svaret)",
  );
  assert(
    !/kostnad_sek:\s*0\b/.test(finishBlock),
    "felvägen får inte nollställa kostnad_sek (353-spärren och bokföringen kräver verklig kostnad)",
  );
});
