// 247: Jev i växeln, bara klassen typat_beslut. Inget nätverk: schemat, kontexten, kroppen, svaret och klassregeln.
// Det fullständiga HTTP-flödet (reservation, avräkning, inget vidare vid fel) prövas i tests/vaxel-accounting.test.mjs.
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import {
  JEV_KLASS, JEV_MAX_INDATA_BYTE, JEV_MAX_STATE, JEV_MAX_TEXT, JEV_MAX_TOKENS, JEV_OVERHEAD_TOKENS, JEV_URL, jevBody,
  jevHeaders, jevIndataByte, jevKlassHinder, jevReservationSek, jevState, jevStorlekHinder, jevSvar, kanoniskJson,
  matcharSchema, schemaSha256, validateBeslutsschema,
} from "./jev.ts";
import { actualCostSek, type Price, validateRequest } from "./core.ts";
import { IMPLEMENTERADE, KLASSER, OPENAI_FORMAT } from "./contract.ts";

const SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["team"],
  properties: {
    team: {
      type: "string",
      description: "Vilket team ska hjälpa kunden?",
      oneOf: [
        { const: "billing", description: "Fakturor och betalningar" },
        { const: "technical", description: "Tekniska fel och integrationer" },
      ],
    },
  },
};
const MODEL = "jev-1.13.0";
const giltigt = () => {
  const s = validateBeslutsschema(SCHEMA);
  if ("fel" in s) throw new Error(s.fel);
  return s;
};
const svar = (extra: Record<string, unknown> = {}) =>
  JSON.stringify({ model: MODEL, answers: { team: { type: "choice", choice: "billing" } },
                   usage: { input_tokens: 318, output_tokens: 34 }, ...extra });

const anrop = (klass: string, request: Record<string, unknown>) => ({
  contract_version: 2, workspace: "zeus", klass, trace_id: "trace-jev-247", prompt_version: "t", exekverare: "test", request,
});

Deno.test("klassen typat_beslut finns och Jev är implementerad, men inte i OpenAI-formatet", () => {
  assert((KLASSER as readonly string[]).includes(JEV_KLASS));
  assert(IMPLEMENTERADE.includes("jev"));
  assert(!OPENAI_FORMAT.includes("jev"));
  assertEquals(JEV_URL, "https://api.typesafe.ai/v1/systemone");
  assertEquals(jevHeaders("k"), { Authorization: "Bearer k", "content-type": "application/json" });
});

Deno.test("schemat blir exakt Jevs choice-frågor och kroppen har bara verifierade fält", () => {
  const s = giltigt();
  assertEquals(s.fragor, { team: { instructions: "Vilket team ska hjälpa kunden?",
    criteria: { billing: "Fakturor och betalningar", technical: "Tekniska fel och integrationer" } } });
  assertEquals(jevBody(MODEL, "Kunden ber om en kopia av sin senaste faktura.", s), {
    model: MODEL, state: "Kunden ber om en kopia av sin senaste faktura.",
    questions: { team: { type: "choice", instructions: "Vilket team ska hjälpa kunden?",
      criteria: { billing: "Fakturor och betalningar", technical: "Tekniska fel och integrationer" } } },
  });
});

Deno.test("ett schema som Jev inte kan uttrycka nekas före reservation", () => {
  const p = SCHEMA.properties.team;
  const fall: unknown[] = [
    null, [], "schema", {},
    { ...SCHEMA, additionalProperties: true },
    { ...SCHEMA, type: "array" },
    { ...SCHEMA, required: [] },
    { ...SCHEMA, required: ["team", "team"] },
    { ...SCHEMA, title: "okänt fält" },
    { ...SCHEMA, properties: {} },
    { ...SCHEMA, properties: { team: { ...p, type: "number" } } },
    { ...SCHEMA, properties: { team: { type: "string", description: "x", enum: ["a", "b"] } } },
    { ...SCHEMA, properties: { team: { ...p, oneOf: [p.oneOf[0]] } } },
    { ...SCHEMA, properties: { team: { ...p, oneOf: [p.oneOf[0], p.oneOf[0]] } } },
    { ...SCHEMA, properties: { team: { ...p, oneOf: [p.oneOf[0], { const: "x" }] } } },
    { ...SCHEMA, properties: { team: { ...p, description: "" } } },
    { ...SCHEMA, properties: { team: { ...p, pattern: ".*" } } },
    { ...SCHEMA, required: ["Team"], properties: { Team: p } },
    { ...SCHEMA, properties: { team: { type: "object", description: "x", properties: {} } } },
  ];
  for (const f of fall) assert("fel" in validateBeslutsschema(f), JSON.stringify(f));
});

Deno.test("anropet: typat_beslut kräver beslutsschema, och schemat finns bara där", () => {
  const req = { max_tokens: 100, messages: [{ role: "user", content: "text" }] };
  assertEquals(validateRequest(anrop(JEV_KLASS, { ...req, beslutsschema: SCHEMA })), []);
  assert(validateRequest(anrop(JEV_KLASS, req)).includes("klassen typat_beslut kräver request.beslutsschema"));
  for (const k of ["koda-liten", "koda-stor", "granska", "skriva", "klassa"]) {
    assert(validateRequest(anrop(k, { ...req, beslutsschema: SCHEMA })).includes("request.beslutsschema finns bara i klassen typat_beslut"), k);
  }
});

Deno.test("kontexten: exakt ett user-meddelande med text, inget system eller verktyg", () => {
  assertEquals(jevState({ messages: [{ role: "user", content: "a" }], max_tokens: 1 }), { state: "a" });
  assertEquals(jevState({ messages: [{ role: "user", content: [{ type: "text", text: "a" }, { type: "text", text: "b" }] }] }),
               { state: "a\nb" });
  for (const r of [
    { messages: [{ role: "user", content: "a" }], system: "s" },
    { messages: [{ role: "user", content: "a" }], tools: [] },
    { messages: [{ role: "user", content: "a" }], output_config: {} },
    { messages: [{ role: "user", content: "a" }, { role: "user", content: "b" }] },
    { messages: [{ role: "assistant", content: "a" }] },
    { messages: [{ role: "user", content: [{ type: "image", source: {} }] }] },
    { messages: [{ role: "user", content: "   " }] },
    { messages: [{ role: "user", content: "x".repeat(40001) }] },
  ]) assert("fel" in jevState(r), JSON.stringify(r).slice(0, 80));
});

Deno.test("ett giltigt Jev-svar blir exakt beslutet och usage", () => {
  const u = jevSvar(svar(), MODEL, giltigt(), SCHEMA);
  assertEquals(u, { ok: true, beslut: { team: "billing" }, usage: { input_tokens: 318, output_tokens: 34 } });
  assert(matcharSchema({ team: "technical" }, SCHEMA));
});

Deno.test("prat runt JSON nekas: 'Här är resultatet: {...}' blir aldrig ett beslut", () => {
  for (const raw of [`Här är resultatet: ${svar()}`, `${svar()}\nHoppas det hjälper!`, "```json\n" + svar() + "\n```", "", "null", "[]"]) {
    const u = jevSvar(raw, MODEL, giltigt(), SCHEMA);
    assert(!u.ok, raw.slice(0, 40));
    assertEquals(u.usage, null, "utan ren JSON finns ingen tolkbar usage: reservationen ligger kvar");
  }
});

Deno.test("ett svar som bryter mot schemat nekas, med usage för avräkningen", () => {
  const usage = { input_tokens: 318, output_tokens: 34 };
  const fall = [
    { answers: { team: { type: "choice", choice: "approved" } } },
    { answers: { team: { type: "choice", choice: "billing", reasoning: "Kunden nämner faktura." } } },
    { answers: { team: { type: "text", choice: "billing" } } },
    { answers: { team: "billing" } },
    { answers: {} },
    { answers: { team: { type: "choice", choice: "billing" }, extra: { type: "choice", choice: "billing" } } },
    { answers: null },
    { model: "jev-annan" },
  ];
  for (const f of fall) {
    const u = jevSvar(svar(f), MODEL, giltigt(), SCHEMA);
    assert(!u.ok, JSON.stringify(f));
    assertEquals(u.usage, usage, JSON.stringify(f));
  }
});

Deno.test("otolkbar usage blir aldrig ett beslut och aldrig en gissad kostnad", () => {
  for (const usage of [undefined, {}, { input_tokens: 1 }, { input_tokens: -1, output_tokens: 0 },
                       { input_tokens: 1.5, output_tokens: 0 }, { input_tokens: JEV_MAX_TOKENS + 1, output_tokens: 0 }]) {
    const u = jevSvar(svar({ usage }), MODEL, giltigt(), SCHEMA);
    assert(!u.ok);
    assertEquals(u.usage, null, JSON.stringify(usage));
  }
});

Deno.test("Jev kan inte routas utanför typat_beslut, och typat_beslut bara till Jev", () => {
  for (const k of KLASSER.filter((k) => k !== JEV_KLASS)) assert(jevKlassHinder(k, "jev"), k);
  assert(jevKlassHinder("topp", "jev"));
  assertEquals(jevKlassHinder(JEV_KLASS, "jev"), null);
  for (const p of ["anthropic", "openai", "gemini_vertex_eu", "deepseek"]) assert(jevKlassHinder(JEV_KLASS, p), p);
  for (const p of ["anthropic", "openai"]) assertEquals(jevKlassHinder("koda-liten", p), null);
});

Deno.test("avräkningen: Jevs utdatatokens är gratis enligt prisraden", () => {
  const pris: Price = { provider: "jev", model: MODEL, tier: "billig", aktiv: true, sek_per_mtok_in: 0.47, sek_per_mtok_out: 0 };
  assertEquals(actualCostSek({ input_tokens: 1_000_000, output_tokens: 21000 }, pris), 0.47);
  assertEquals(actualCostSek({ input_tokens: 0, output_tokens: 21000 }, pris), 0);
});

Deno.test("schemats avtryck beror inte på nyckelordningen", async () => {
  const omvant = { properties: SCHEMA.properties, required: SCHEMA.required, additionalProperties: false, type: "object" };
  assertEquals(kanoniskJson(SCHEMA), kanoniskJson(omvant));
  const h = await schemaSha256(SCHEMA);
  assert(/^[0-9a-f]{64}$/.test(h));
  assertEquals(h, await schemaSha256(omvant));
});

// Granskningen av 247 (P2-a): validatorn godtog långt större anrop än usage-taket, så ett godtaget anrop kunde ge
// usage över taket och lämna reservationen kvar. Storleken prövas nu före reservationen, och taket följer gränsen.
Deno.test("storleken: ett anrop som kan ge usage över taket nekas före reservation", () => {
  assertEquals(JEV_MAX_TOKENS, JEV_MAX_INDATA_BYTE + JEV_OVERHEAD_TOKENS);
  // Det största schema som validatorn godtar (20 frågor, 50 värden, 2 000 tecken) är långt över gränsen.
  const properties: Record<string, unknown> = {};
  for (let i = 0; i < 20; i++) {
    properties[`f${i}`] = { type: "string", description: "x".repeat(JEV_MAX_TEXT),
      oneOf: Array.from({ length: 50 }, (_, j) => ({ const: `v${j}`, description: "y".repeat(JEV_MAX_TEXT) })) };
  }
  const stort = validateBeslutsschema({ type: "object", additionalProperties: false, required: Object.keys(properties), properties });
  if ("fel" in stort) throw new Error(stort.fel);
  assert(jevStorlekHinder("Kort kontext.", stort));
  // Längsta kontexten som jevState godtar, med det lilla schemat, är också över gränsen.
  const lang = jevState({ messages: [{ role: "user", content: "a".repeat(JEV_MAX_STATE) }] });
  if ("fel" in lang) throw new Error(lang.fel);
  assert(jevStorlekHinder(lang.state, giltigt()));
  // Flerbytetecken räknas i byte, inte i tecken.
  const fler = "å".repeat(Math.floor(JEV_MAX_INDATA_BYTE / 2));
  assert(fler.length < JEV_MAX_STATE && jevStorlekHinder(fler, giltigt()));
});

Deno.test("storleken: ett anrop precis vid gränsen godtas och ryms i usage-taket och reservationen", () => {
  const s = giltigt();
  const tomt = jevIndataByte("", s);
  const vid = "a".repeat(JEV_MAX_INDATA_BYTE - tomt);
  assertEquals(jevIndataByte(vid, s), JEV_MAX_INDATA_BYTE);
  const st = jevState({ messages: [{ role: "user", content: vid }] });
  assert(!("fel" in st));
  assertEquals(jevStorlekHinder(vid, s), null);
  assert(jevStorlekHinder(vid + "a", s), "en byte över gränsen nekas");
  // Byten i kroppen till Jev (utan modellnamnet) är det som mäts.
  const kropp = jevBody("", vid, s);
  assertEquals(new TextEncoder().encode(JSON.stringify({ state: kropp.state, questions: kropp.questions })).length, JEV_MAX_INDATA_BYTE);
  // Usage vid taket godtas och bokförs; reservationen täcker värsta fallet.
  const u = jevSvar(svar({ usage: { input_tokens: JEV_MAX_TOKENS, output_tokens: JEV_MAX_TOKENS } }), MODEL, s, SCHEMA);
  assert(u.ok);
  const pris: Price = { provider: "jev", model: MODEL, tier: "billig", aktiv: true, sek_per_mtok_in: 0.47, sek_per_mtok_out: 0 };
  assert(actualCostSek(u.usage!, pris) <= jevReservationSek(pris));
});
