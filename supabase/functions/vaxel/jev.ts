// 247: Jev (TypeSafe AI) i växeln, bara för typade beslut. Rent: inget nätverk, ingen databas (testas i jev_test.ts).
//
// Tobias Jev-profil 2026-11-06 (docs/specs/MODELLROLLER.md, avsnitt 4c): Jev tar en kontext och returnerar ett
// beslut som är låst till ett i förväg givet schema. Den är en dataomvandlare, inte en resonerande kodare.
//   ALDRIG: validera uppdrag eller granska andra agenters utdata (valideringen i Zeus är deterministisk mot
//           uppdrag.v1.schema.json och kod/CI), skriva källkod, refaktorera repofiler eller bygga applogik.
//   BARA:   rena typade beslut där ostrukturerad text måste tvingas in i ett strikt kontrakt innan den går till ett
//           externt API, och mycket specifik dataklassning där resultatet bara får vara en giltig datastruktur.
//
// Jevs API (docs/jev/PROVPLAN.md och supabase/functions/jev-prova, det enda verifierade underlaget i repot):
//   POST https://api.typesafe.ai/v1/systemone, Authorization: Bearer <nyckel>, JSON-kropp
//     { model, state: <text>, questions: { <namn>: { type: "choice", instructions, criteria: { <val>: <beskrivning> } } } }
//   svar { model, answers: { <namn>: { type: "choice", choice: <val> } }, usage: { input_tokens, output_tokens } }.
// Bara frågetypen "choice" är verifierad. Därför godtar växeln bara ett JSON Schema som går att uttrycka exakt så:
// ett objekt där varje egenskap är en sträng med beskrivning och en sluten lista av värden (oneOf med const och
// description). Allt annat nekas före reservation; det blir inte bättre av att skickas.
//
// Svaret måste vara ren JSON (hela kroppen) och stämma exakt mot schemat. Text runt omkring ("Här är resultatet:
// {...}"), okända fält i ett svar, ett värde utanför listan eller en saknad fråga är fel; inget av det skickas vidare.

import type { Price, Usage } from "./core.ts";

export const JEV_KLASS = "typat_beslut";
export const JEV_LEVERANTOR = "jev";
export const JEV_URL = "https://api.typesafe.ai/v1/systemone";
/** Jev får aldrig styrkontraktet (Tobias Jev-profil 2026-11-06). Raden i zeus_vaxel_log bär då inte stämpeln utan
 *  detta undantag (contracts/zeus/governance.undantag.v1.json; databasen godtar det bara för jev i typat_beslut). */
export const JEV_STYRKONTRAKT_UNDANTAG = "jev_typat_beslut";
/** Högsta storlek på det som skickas till Jev (kontexten och frågorna som JSON), i UTF-8-byte. Prövas före
 *  reservationen (jevStorlekHinder). Ett token täcker minst en byte, så Jevs indatatokens för innehållet blir
 *  aldrig fler än byten. */
export const JEV_MAX_INDATA_BYTE = 40000;
/** Marginal för Jevs egen inramning av anropet. Provet (jev-prova) gav 318 indatatokens för knappt 200 byte. */
export const JEV_OVERHEAD_TOKENS = 8000;
/** Högsta antal tokens i vardera riktningen som växeln godtar i usage. Växelns egen gräns, härledd ur
 *  validatorn: ett anrop som godtagits före reservationen kan aldrig ge usage över taket för att det var stort.
 *  (jev-prova har sin egen gräns, 21 000, för sitt fasta prov.) */
export const JEV_MAX_TOKENS = JEV_MAX_INDATA_BYTE + JEV_OVERHEAD_TOKENS;
export const JEV_MAX_FRAGOR = 20;
export const JEV_MAX_VAL = 50;
export const JEV_MAX_TEXT = 2000;
/** Högsta längd på kontexten (state) i tecken. */
export const JEV_MAX_STATE = 40000;

const NAMN = /^[a-z][a-z0-9_]{0,63}$/;
const VAL = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/;

export type JevFraga = { instructions: string; criteria: Record<string, string> };
export type JevSchema = { fragor: Record<string, JevFraga> };

const obj = (v: unknown): Record<string, unknown> | null =>
  v !== null && typeof v === "object" && !Array.isArray(v) ? v as Record<string, unknown> : null;
const text = (v: unknown) => typeof v === "string" && v.trim().length >= 1 && v.length <= JEV_MAX_TEXT;
const bara = (o: Record<string, unknown>, tillatna: string[]) => Object.keys(o).every((k) => tillatna.includes(k));

/** Anropets JSON Schema (request.beslutsschema) till Jevs frågor, eller ett fel. */
export function validateBeslutsschema(schema: unknown): JevSchema | { fel: string } {
  const s = obj(schema);
  if (!s) return { fel: "beslutsschema ska vara ett JSON Schema-objekt" };
  if (!bara(s, ["$schema", "type", "additionalProperties", "required", "properties"])) {
    return { fel: "beslutsschema får bara ha $schema, type, additionalProperties, required och properties" };
  }
  if ("$schema" in s && s.$schema !== "https://json-schema.org/draft/2020-12/schema") {
    return { fel: "beslutsschema: $schema ska vara draft 2020-12" };
  }
  if (s.type !== "object" || s.additionalProperties !== false) {
    return { fel: "beslutsschema ska vara type object med additionalProperties false" };
  }
  const props = obj(s.properties);
  if (!props) return { fel: "beslutsschema saknar properties" };
  const namn = Object.keys(props);
  if (namn.length < 1 || namn.length > JEV_MAX_FRAGOR) return { fel: `beslutsschema ska ha 1–${JEV_MAX_FRAGOR} egenskaper` };
  const req = s.required;
  if (!Array.isArray(req) || req.length !== namn.length || new Set(req).size !== req.length ||
      !req.every((k) => typeof k === "string" && namn.includes(k))) {
    return { fel: "beslutsschema: required ska vara exakt alla egenskaper" };
  }
  const fragor: Record<string, JevFraga> = {};
  for (const k of namn) {
    if (!NAMN.test(k)) return { fel: `beslutsschema: egenskapen ${k.slice(0, 64)} ska matcha ${NAMN.source}` };
    const p = obj(props[k]);
    if (!p || !bara(p, ["type", "description", "oneOf"]) || p.type !== "string" || !text(p.description)) {
      return { fel: `beslutsschema: ${k} ska vara type string med description och oneOf (bara Jevs choice är verifierad)` };
    }
    if (!Array.isArray(p.oneOf) || p.oneOf.length < 2 || p.oneOf.length > JEV_MAX_VAL) {
      return { fel: `beslutsschema: ${k} ska ha 2–${JEV_MAX_VAL} värden i oneOf` };
    }
    const criteria: Record<string, string> = {};
    for (const alt of p.oneOf) {
      const a = obj(alt);
      if (!a || !bara(a, ["const", "description"]) || typeof a.const !== "string" || !VAL.test(a.const) || !text(a.description)) {
        return { fel: `beslutsschema: varje värde i ${k}.oneOf ska vara {const, description} med const som matchar ${VAL.source}` };
      }
      if (a.const in criteria) return { fel: `beslutsschema: ${k} har värdet ${a.const} två gånger` };
      criteria[a.const] = a.description as string;
    }
    fragor[k] = { instructions: p.description as string, criteria };
  }
  return { fragor };
}

/** Kontexten (state) ur anroparens request: exakt ett user-meddelande med bara text, och inget som Jev inte tar
 *  emot (system, verktyg, output_config). Prövas på anroparens request, före styrkontraktet. */
export function jevState(request: Record<string, unknown>): { state: string } | { fel: string } {
  for (const k of ["system", "tools", "tool_choice", "output_config"]) {
    if (k in request) return { fel: `klassen ${JEV_KLASS} tar inte emot request.${k} (Jev är inte en chattmodell)` };
  }
  const m = request.messages as unknown[];
  if (!Array.isArray(m) || m.length !== 1) return { fel: `klassen ${JEV_KLASS} kräver exakt ett meddelande (kontexten)` };
  const msg = obj(m[0]);
  if (!msg || msg.role !== "user") return { fel: `klassen ${JEV_KLASS}: meddelandet ska ha rollen user` };
  let state: string;
  if (typeof msg.content === "string") state = msg.content;
  else if (Array.isArray(msg.content) && msg.content.every((b) => obj(b)?.type === "text" && typeof obj(b)?.text === "string")) {
    state = (msg.content as { text: string }[]).map((b) => b.text).join("\n");
  } else return { fel: `klassen ${JEV_KLASS}: kontexten får bara vara text` };
  if (!state.trim()) return { fel: `klassen ${JEV_KLASS}: kontexten är tom` };
  if (state.length > JEV_MAX_STATE) return { fel: `klassen ${JEV_KLASS}: kontexten är över ${JEV_MAX_STATE} tecken` };
  return { state };
}

/** Kroppen till POST /v1/systemone. Bara verifierade fält. */
export function jevBody(model: string, state: string, schema: JevSchema): Record<string, unknown> {
  const questions: Record<string, unknown> = {};
  for (const [k, f] of Object.entries(schema.fragor)) {
    questions[k] = { type: "choice", instructions: f.instructions, criteria: { ...f.criteria } };
  }
  return { model, state, questions };
}

/** Konservativ storlek på det som skickas till Jev: UTF-8-byte i kontexten och frågorna serialiserade som i
 *  jevBody. Modellnamnet räknas inte (det är kort och växelns eget). */
export function jevIndataByte(state: string, schema: JevSchema): number {
  const { questions } = jevBody("", state, schema);
  return new TextEncoder().encode(JSON.stringify({ state, questions })).length;
}

/** Nekar före reservationen ett anrop som kan ge usage över JEV_MAX_TOKENS. */
export function jevStorlekHinder(state: string, schema: JevSchema): string | null {
  const n = jevIndataByte(state, schema);
  return n > JEV_MAX_INDATA_BYTE
    ? `klassen ${JEV_KLASS}: kontexten och frågorna är ${n} byte, över ${JEV_MAX_INDATA_BYTE} (Jevs tokentak ${JEV_MAX_TOKENS})`
    : null;
}

/** Reservationen för ett Jev-anrop: värsta fallet inom usage-taket, så att avräkningen aldrig överstiger den. */
export function jevReservationSek(p: Price): number {
  const cost = JEV_MAX_TOKENS * (Number(p.sek_per_mtok_in) + Number(p.sek_per_mtok_out)) / 1e6;
  return Math.max(Math.ceil(cost * 10000) / 10000, 0.0001);
}

export function jevHeaders(key: string): Record<string, string> {
  return { Authorization: `Bearer ${key}`, "content-type": "application/json" };
}

/** Prövar ett beslut mot anroparens JSON Schema (den delmängd som validateBeslutsschema godtar). */
export function matcharSchema(beslut: unknown, schema: unknown): boolean {
  const b = obj(beslut), s = obj(schema), props = obj(s?.properties);
  if (!b || !props) return false;
  const namn = Object.keys(props);
  if (Object.keys(b).length !== namn.length) return false;
  return namn.every((k) => {
    const v = b[k];
    const alts = (obj(props[k])?.oneOf ?? []) as { const: unknown }[];
    return typeof v === "string" && alts.some((a) => a.const === v);
  });
}

export type JevUtfall =
  | { ok: true; beslut: Record<string, string>; usage: Usage }
  | { ok: false; fel: string; usage: Usage | null };

function jevUsage(v: unknown): Usage | null {
  const u = obj(v);
  if (!u) return null;
  const ok = (n: unknown) => typeof n === "number" && Number.isSafeInteger(n) && n >= 0 && n <= JEV_MAX_TOKENS;
  if (!ok(u.input_tokens) || !ok(u.output_tokens)) return null;
  return { input_tokens: u.input_tokens as number, output_tokens: u.output_tokens as number };
}

/** Jevs svarskropp (rå text) till ett validerat beslut. usage returneras när den är tolkbar, också när beslutet
 *  är ogiltigt, så att avräkningen bokför verklig kostnad; utan tolkbar usage behåller växeln reservationen. */
export function jevSvar(raw: string, model: string, schema: JevSchema, jsonSchema: unknown): JevUtfall {
  let data: unknown;
  try { data = JSON.parse(raw); } catch { return { ok: false, fel: "svaret är inte ren JSON", usage: null }; }
  const d = obj(data);
  if (!d) return { ok: false, fel: "svaret är inte ett JSON-objekt", usage: null };
  const usage = jevUsage(d.usage);
  const nej = (fel: string): JevUtfall => ({ ok: false, fel, usage });
  if (!usage) return nej("svaret saknar tolkbar usage");
  if (d.model !== model) return nej("svaret gäller en annan modell");
  const answers = obj(d.answers);
  if (!answers) return nej("svaret saknar answers");
  const namn = Object.keys(schema.fragor);
  const fick = Object.keys(answers);
  if (fick.length !== namn.length || !fick.every((k) => namn.includes(k))) return nej("svaret har inte exakt schemats frågor");
  const beslut: Record<string, string> = {};
  for (const k of namn) {
    const a = obj(answers[k]);
    if (!a || !bara(a, ["type", "choice"]) || a.type !== "choice") return nej(`svaret på ${k} är inte ett rent choice-svar`);
    if (typeof a.choice !== "string" || !(a.choice in schema.fragor[k].criteria)) return nej(`svaret på ${k} är inte ett värde i schemat`);
    beslut[k] = a.choice;
  }
  if (!matcharSchema(beslut, jsonSchema)) return nej("beslutet stämmer inte mot schemat");
  return { ok: true, beslut, usage };
}

/** Kanonisk JSON (sorterade nycklar) och dess sha256 i hex. Sparas i zeus_vaxel_log.beslutsschema_sha256. */
export function kanoniskJson(v: unknown): string {
  const c = (x: unknown): unknown => Array.isArray(x) ? x.map(c) : obj(x)
    ? Object.fromEntries(Object.keys(x as Record<string, unknown>).sort().map((k) => [k, c((x as Record<string, unknown>)[k])]))
    : x;
  return JSON.stringify(c(v));
}

export async function schemaSha256(schema: unknown): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(kanoniskJson(schema)));
  return Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Styrkontraktets fält på en loggrad: stämpeln, eller för Jev i typat_beslut undantaget och ingen stämpel. */
export function jevStyrkontrakt(klass: string, provider: string, version: string, sha256: string) {
  return klass === JEV_KLASS && provider === JEV_LEVERANTOR
    ? { styrkontrakt_version: null, styrkontrakt_sha256: null, styrkontrakt_undantag: JEV_STYRKONTRAKT_UNDANTAG }
    : { styrkontrakt_version: version, styrkontrakt_sha256: sha256 };
}

/** Får växeln anropa leverantören i klassen? Jev bara i typat_beslut, och typat_beslut bara hos Jev. */
export function jevKlassHinder(klass: string, provider: string): string | null {
  if (provider === JEV_LEVERANTOR && klass !== JEV_KLASS) return `Jev används bara i klassen ${JEV_KLASS} (247)`;
  if (klass === JEV_KLASS && provider !== JEV_LEVERANTOR) return `${JEV_KLASS} går bara till Jev (247)`;
  return null;
}
