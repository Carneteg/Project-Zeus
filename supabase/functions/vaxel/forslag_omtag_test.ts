// 20/12 (Tobias beslutskort "Ja, bygg rättningen"): rättningen av ett underkänt produktförslag (433) får
// toppvägarna med fast plats. 724fca61 skickade underkannanden men fick tre gånger samma verifierade billiga
// modell, eftersom toppmodellerna saknade färskt kvitto och rangordningen sätter verifierade först.
import { assertEquals } from "jsr:@std/assert@1.0.13";
import { Ajv2020 } from "npm:ajv@8.17.1/dist/2020.js";
import { forslagOmtagFastPlats, kritiskSkrivaToppar, type Route, useTopp, validateRequest } from "./core.ts";
import { rank, UNVERIFIED_REASON, type Assessment } from "./selection.ts";

const here = new URL(".", import.meta.url);
const readJson = async (rel: string) => JSON.parse(await Deno.readTextFile(new URL(rel, here)));

Deno.test("forslag_omtag: validateRequest och båda schemakopiorna", async () => {
  const ok = await readJson("../../../contracts/vaxel/examples/request.ok.json");
  for (const schema of ["schemas/request.schema.json", "../../../contracts/vaxel/request.schema.json"]) {
    const s = new Ajv2020({ allErrors: true, strict: false }).compile(await readJson(schema));
    assertEquals(s({ ...ok, forslag_omtag: true }), true, schema);
    assertEquals(s({ ...ok, forslag_omtag: false }), true, schema);
    assertEquals(s({ ...ok, forslag_omtag: "ja" }), false, schema);
  }
  assertEquals(validateRequest({ ...ok, forslag_omtag: true }), []);
  assertEquals(validateRequest({ ...ok, forslag_omtag: 1 }).some((e) => e.includes("forslag_omtag")), true);
});

Deno.test("fast plats bara för skriva, bara med forslag_omtag och bara när upptrappningen gäller", () => {
  assertEquals(forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: true, topp: true }), true);
  assertEquals(forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: true, topp: false }), false);
  assertEquals(forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: undefined, topp: true }), false);
  assertEquals(forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: false, topp: true }), false);
  assertEquals(forslagOmtagFastPlats({ klass: "koda-stor", forslag_omtag: true, topp: true }), false);
  // Arbetaren skickar underkannanden 2 efter första underkännandet: upptrappningen gäller vid standardtröskeln 2.
  assertEquals(useTopp({ underkannanden: 2 }, 2), true);
});

const toppar: Route[] = [
  { ordning: 1, provider: "anthropic", model: "claude-opus-5-5" },
  { ordning: 2, provider: "openai", model: "gpt-6-astra" },
];
const luna: Route = { ordning: 1, provider: "openai", model: "gpt-6-luna" };
const mistral: Route = { ordning: 2, provider: "mistral", model: "mistral-small-2603" };

function bedomning(route: Route, reason: string, kostnad: number): Assessment {
  return {
    provider: route.provider, model: route.model, eligible: true, reason, receipt_id: null, receipt_at: null,
    approved: 0, rejected: 0, acceptance_probability: 0.5, expected_cost_sek: kostnad, active: 0, topp: route.topp === true,
  };
}

Deno.test("724fca61: med fast plats går Opus och Astra utan kvitto före den verifierade billiga modellen", () => {
  const fast = forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: true, topp: true });
  const [opus, astra] = kritiskSkrivaToppar(toppar, [luna, mistral], { kritiskSkriva: fast, prov: false })
    .map((x) => ({ ...x, topp: true }));
  const ranked = rank([
    { route: luna, assessment: bedomning(luna, "eligible", 0.21) },
    { route: mistral, assessment: bedomning(mistral, "eligible", 0.29) },
    { route: astra, assessment: bedomning(astra, UNVERIFIED_REASON, 21.3) },
    { route: opus, assessment: bedomning(opus, UNVERIFIED_REASON, 8.5) },
  ], "seed");
  assertEquals(ranked.map((x) => x.route.model), ["claude-opus-5-5", "gpt-6-astra", "gpt-6-luna", "mistral-small-2603"]);
});

Deno.test("utan forslag_omtag är rangordningen oförändrad (verifierade först)", () => {
  const fast = forslagOmtagFastPlats({ klass: "skriva", forslag_omtag: undefined, topp: true });
  const [opus, astra] = kritiskSkrivaToppar(toppar, [luna, mistral], { kritiskSkriva: fast, prov: false })
    .map((x) => ({ ...x, topp: true }));
  const ranked = rank([
    { route: luna, assessment: bedomning(luna, "eligible", 0.21) },
    { route: astra, assessment: bedomning(astra, UNVERIFIED_REASON, 21.3) },
    { route: opus, assessment: bedomning(opus, UNVERIFIED_REASON, 8.5) },
  ], "seed");
  assertEquals(ranked[0].route.model, "gpt-6-luna");
});
