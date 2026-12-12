// Prov 2026-12-12: kritisk planering prövar skriva-klassens förstahandsmodell före toppklassen.
import { assertEquals } from "jsr:@std/assert@1.0.13";
import { KRITISK_SKRIVA_PROV_TILL, kritiskSkrivaProv, kritiskSkrivaToppar, type Route } from "./core.ts";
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

Deno.test("förstahandsmodellen läggs först och märks som prov; toppklassen står kvar som reserv", () => {
  const ut = kritiskSkrivaToppar(toppar, skriva, true);
  assertEquals(ut.map((r) => [r.model, r.prov === true]), [
    ["claude-sonnet-5-5", true], ["claude-opus-5-5", false], ["gpt-6-astra", false],
  ]);
});

Deno.test("utan prov är toppklassen oförändrad", () => {
  assertEquals(kritiskSkrivaToppar(toppar, skriva, false), toppar);
  assertEquals(kritiskSkrivaToppar(toppar, [], true), toppar);
});

Deno.test("förstahandsmodellen som redan finns i toppklassen dubbleras inte", () => {
  const ut = kritiskSkrivaToppar(toppar, [{ ordning: 1, provider: "anthropic", model: "claude-opus-5-5" }], true);
  assertEquals(ut.map((r) => [r.model, r.prov === true]), [["claude-opus-5-5", true], ["gpt-6-astra", false]]);
});

function bedomning(route: Route, reason: string, kostnad: number, eligible = true): Assessment {
  return {
    provider: route.provider, model: route.model, eligible, reason, receipt_id: null, receipt_at: null,
    approved: 0, rejected: 0, acceptance_probability: 0.5, expected_cost_sek: kostnad, active: 0, topp: route.topp === true,
  };
}

Deno.test("rangordningen: en overifierad provmodell går före en verifierad toppmodell", () => {
  const sonnet: Route = { ordning: 0, provider: "anthropic", model: "claude-sonnet-5-5", topp: true, prov: true };
  const opus: Route = { ordning: 1, provider: "anthropic", model: "claude-opus-5-5", topp: true };
  const ranked = rank([
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: sonnet, assessment: bedomning(sonnet, UNVERIFIED_REASON, 4) },
  ], "seed");
  assertEquals(ranked.map((x) => x.route.model), ["claude-sonnet-5-5", "claude-opus-5-5"]);
});

Deno.test("rangordningen: utan prov går den verifierade först som förut, och ett hinder gäller även provet", () => {
  const sonnet: Route = { ordning: 0, provider: "anthropic", model: "claude-sonnet-5-5", topp: true };
  const opus: Route = { ordning: 1, provider: "anthropic", model: "claude-opus-5-5", topp: true };
  assertEquals(rank([
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: sonnet, assessment: bedomning(sonnet, UNVERIFIED_REASON, 4) },
  ], "seed").map((x) => x.route.model), ["claude-opus-5-5", "claude-sonnet-5-5"]);
  const provMedHinder: Route = { ...sonnet, prov: true };
  assertEquals(rank([
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: provMedHinder, assessment: bedomning(provMedHinder, "active_key_missing", 4, false) },
  ], "seed").map((x) => x.route.model), ["claude-opus-5-5"]);
});
