// Prov 2026-12-12: kritisk planering prövar skriva-klassens förstahandsmodell före toppklassen.
import { assertEquals } from "jsr:@std/assert@1.0.13";
import { KRITISK_SKRIVA_PROV_TILL, kritiskSkrivaFastPlats, kritiskSkrivaProv, kritiskSkrivaToppar, type Route } from "./core.ts";
import { rank, UNVERIFIED_REASON, type Assessment } from "./selection.ts";

const fore = new Date(Date.parse(KRITISK_SKRIVA_PROV_TILL) - 60_000);
const efter = new Date(Date.parse(KRITISK_SKRIVA_PROV_TILL));

const toppar: Route[] = [
  { ordning: 1, provider: "anthropic", model: "claude-opus-5-5" },
  { ordning: 2, provider: "openai", model: "gpt-6-astra" },
];
const skriva: Route[] = [
  { ordning: 2, provider: "mistral", model: "mistral-small-2603" },
  { ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
];

Deno.test("provet gäller bara kritisk skriva, utan omförsök, före slutdatum", () => {
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: true, omforsok: false, nu: fore }), true);
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: false, omforsok: false, nu: fore }), false);
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: undefined, omforsok: false, nu: fore }), false);
  assertEquals(kritiskSkrivaProv({ klass: "koda-stor", kritisk: true, omforsok: false, nu: fore }), false);
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: true, omforsok: true, nu: fore }), false);
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: true, omforsok: false, nu: efter }), false);
  assertEquals(kritiskSkrivaProv({ klass: "skriva", kritisk: true, omforsok: false, nu: new Date(NaN) }), false);
});

Deno.test("fast plats gäller kritisk skriva under provtiden, också omförsök, och upphör vid slutdatum", () => {
  assertEquals(kritiskSkrivaFastPlats({ klass: "skriva", kritisk: true, nu: fore }), true);
  assertEquals(kritiskSkrivaFastPlats({ klass: "skriva", kritisk: true, nu: efter }), false);
  assertEquals(kritiskSkrivaFastPlats({ klass: "skriva", kritisk: false, nu: fore }), false);
  assertEquals(kritiskSkrivaFastPlats({ klass: "koda-stor", kritisk: true, nu: fore }), false);
  assertEquals(kritiskSkrivaFastPlats({ klass: "skriva", kritisk: true, nu: new Date(NaN) }), false);
});

const plats = (ut: Route[]) => ut.map((r) => [r.model, r.prov === true, r.kritiskPlats]);

Deno.test("förstahandsmodellen läggs först och märks som prov; toppklassen står kvar som reserv i fast ordning", () => {
  const ut = kritiskSkrivaToppar(toppar, skriva, { kritiskSkriva: true, prov: true });
  assertEquals(plats(ut), [
    ["claude-sonnet-5-5", true, 0], ["claude-opus-5-5", false, 1], ["gpt-6-astra", false, 2],
  ]);
});

Deno.test("omförsök under provtiden: toppklassen i fast ordning utan provmodell", () => {
  const ut = kritiskSkrivaToppar(toppar, skriva, { kritiskSkriva: true, prov: false });
  assertEquals(plats(ut), [["claude-opus-5-5", false, 0], ["gpt-6-astra", false, 1]]);
});

Deno.test("andra anrop får toppklassen oförändrad", () => {
  assertEquals(kritiskSkrivaToppar(toppar, skriva, { kritiskSkriva: false, prov: false }), toppar);
});

Deno.test("förstahandsmodellen som redan finns i toppklassen dubbleras inte", () => {
  const ut = kritiskSkrivaToppar(toppar, [{ ordning: 1, provider: "anthropic", model: "claude-opus-5-5" }],
    { kritiskSkriva: true, prov: true });
  assertEquals(plats(ut), [["claude-opus-5-5", true, 0], ["gpt-6-astra", false, 1]]);
});

function bedomning(route: Route, reason: string, kostnad: number, eligible = true): Assessment {
  return {
    provider: route.provider, model: route.model, eligible, reason, receipt_id: null, receipt_at: null,
    approved: 0, rejected: 0, acceptance_probability: 0.5, expected_cost_sek: kostnad, active: 0, topp: route.topp === true,
  };
}

const mistral: Route = { ordning: 2, provider: "mistral", model: "mistral-small-2603" };

Deno.test("rangordningen under provet: provmodell, sedan Opus utan kvitto, före en verifierad billig skriva-modell", () => {
  const [sonnet, opus, astra] = kritiskSkrivaToppar(toppar, skriva, { kritiskSkriva: true, prov: true })
    .map((x) => ({ ...x, topp: true }));
  const ranked = rank([
    { route: mistral, assessment: bedomning(mistral, "eligible", 1) },
    { route: astra, assessment: bedomning(astra, "eligible", 8) },
    { route: opus, assessment: bedomning(opus, UNVERIFIED_REASON, 9) },
    { route: sonnet, assessment: bedomning(sonnet, UNVERIFIED_REASON, 4) },
  ], "seed");
  assertEquals(ranked.map((x) => x.route.model),
    ["claude-sonnet-5-5", "claude-opus-5-5", "gpt-6-astra", "mistral-small-2603"]);
});

Deno.test("rangordningen vid omförsök: Opus utan kvitto går före en verifierad billig skriva-modell", () => {
  const [opus, astra] = kritiskSkrivaToppar(toppar, skriva, { kritiskSkriva: true, prov: false })
    .map((x) => ({ ...x, topp: true }));
  const sonnet = skriva[1];
  const ranked = rank([
    { route: mistral, assessment: bedomning(mistral, "eligible", 1) },
    { route: sonnet, assessment: bedomning(sonnet, "eligible", 4) },
    { route: astra, assessment: bedomning(astra, UNVERIFIED_REASON, 8) },
    { route: opus, assessment: bedomning(opus, UNVERIFIED_REASON, 9) },
  ], "seed");
  assertEquals(ranked.map((x) => x.route.model),
    ["claude-opus-5-5", "gpt-6-astra", "mistral-small-2603", "claude-sonnet-5-5"]);
});

Deno.test("rangordningen: utan fast plats går den verifierade först som förut, och ett hinder gäller även provet", () => {
  const sonnet: Route = { ordning: 0, provider: "anthropic", model: "claude-sonnet-5-5", topp: true };
  const opus: Route = { ordning: 1, provider: "anthropic", model: "claude-opus-5-5", topp: true };
  assertEquals(rank([
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: sonnet, assessment: bedomning(sonnet, UNVERIFIED_REASON, 4) },
  ], "seed").map((x) => x.route.model), ["claude-opus-5-5", "claude-sonnet-5-5"]);
  const provMedHinder: Route = { ...sonnet, prov: true, kritiskPlats: 0 };
  assertEquals(rank([
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: provMedHinder, assessment: bedomning(provMedHinder, "active_key_missing", 4, false) },
  ], "seed").map((x) => x.route.model), ["claude-opus-5-5"]);
});
