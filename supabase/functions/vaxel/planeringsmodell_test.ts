// Tobias 2026-12-27 ("Nej, Zeus skall använda Fable!"): kritisk planering går till Fable först, toppklassen är reserv.
import { assertEquals } from "jsr:@std/assert@1.0.13";
import { kontrollprovTillaten, kritiskSkriva, kritiskSkrivaToppar, PLANERINGSMODELL, type Route } from "./core.ts";
import { rank, UNVERIFIED_REASON, type Assessment } from "./selection.ts";

const toppar: Route[] = [
  { ordning: 2, provider: "openai", model: "gpt-6-astra" },
  { ordning: 1, provider: "anthropic", model: "claude-opus-5-5" },
];
const FABLE = PLANERINGSMODELL.model;
const plats = (ut: Route[]) => ut.map((r) => [r.model, r.kritiskPlats]);

Deno.test("planeringsmodellen är Fable 5.2 och gäller bara kritisk skriva", () => {
  assertEquals(PLANERINGSMODELL, { provider: "anthropic", model: "claude-fable-5-2" });
  assertEquals(kritiskSkriva({ klass: "skriva", kritisk: true }), true);
  assertEquals(kritiskSkriva({ klass: "skriva", kritisk: false }), false);
  assertEquals(kritiskSkriva({ klass: "skriva" }), false);
  assertEquals(kritiskSkriva({ klass: "koda-stor", kritisk: true }), false);
  assertEquals(kritiskSkriva({ klass: "granska", kritisk: true }), false);
});

Deno.test("planering: Fable först, toppklassen som reserv i sin ordning", () => {
  assertEquals(plats(kritiskSkrivaToppar(toppar, { planering: true, fastPlats: false })),
    [[FABLE, 0], ["claude-opus-5-5", 1], ["gpt-6-astra", 2]]);
});

Deno.test("Fable dubbleras inte om den också står i toppklassen", () => {
  const med = [...toppar, { ordning: 3, ...PLANERINGSMODELL }];
  assertEquals(plats(kritiskSkrivaToppar(med, { planering: true, fastPlats: false })),
    [[FABLE, 0], ["claude-opus-5-5", 1], ["gpt-6-astra", 2]]);
});

Deno.test("förslagsrättningen får toppklassen utan Fable, och andra anrop är oförändrade", () => {
  assertEquals(plats(kritiskSkrivaToppar(toppar, { planering: false, fastPlats: true })),
    [["claude-opus-5-5", 0], ["gpt-6-astra", 1]]);
  assertEquals(kritiskSkrivaToppar(toppar, { planering: false, fastPlats: false }), toppar);
});

Deno.test("kontrollprovet får gälla Fable i skriva utan rad i routningen, men inte i andra klasser", () => {
  assertEquals(kontrollprovTillaten("skriva", PLANERINGSMODELL, []), true);
  assertEquals(kontrollprovTillaten("koda-stor", PLANERINGSMODELL, []), false);
  assertEquals(kontrollprovTillaten("skriva", { provider: "anthropic", model: "claude-fable-5" }, []), false);
  assertEquals(kontrollprovTillaten("koda-stor", toppar[1], toppar), true);
});

function bedomning(route: Route, reason: string, kostnad: number, eligible = true): Assessment {
  return {
    provider: route.provider, model: route.model, eligible, reason, receipt_id: null, receipt_at: null,
    approved: 0, rejected: 0, acceptance_probability: 0.5, expected_cost_sek: kostnad, active: 0, topp: route.topp === true,
  };
}
const mistral: Route = { ordning: 2, provider: "mistral", model: "mistral-small-2603" };
const rangordna = (fableHinder: string | null) => {
  const [fable, opus, astra] = kritiskSkrivaToppar(toppar, { planering: true, fastPlats: false })
    .map((x) => ({ ...x, topp: true }));
  return rank([
    { route: mistral, assessment: bedomning(mistral, "eligible", 1) },
    { route: astra, assessment: bedomning(astra, "eligible", 8) },
    { route: opus, assessment: bedomning(opus, "eligible", 9) },
    { route: fable, assessment: bedomning(fable, fableHinder ?? UNVERIFIED_REASON, 18, fableHinder === null) },
  ], "seed").map((x) => x.route.model);
};

Deno.test("rangordningen: Fable utan kvitto går före verifierade modeller", () => {
  assertEquals(rangordna(null), [FABLE, "claude-opus-5-5", "gpt-6-astra", "mistral-small-2603"]);
});

Deno.test("rangordningen: med ett hinder för Fable svarar Opus", () => {
  for (const hinder of ["active_price_missing", "connection_unavailable", "active_key_missing"]) {
    assertEquals(rangordna(hinder), ["claude-opus-5-5", "gpt-6-astra", "mistral-small-2603"]);
  }
});
