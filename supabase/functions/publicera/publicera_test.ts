// Deno-tester för publicering och försäljning (081/083): deno test --allow-read supabase/functions/publicera/
import { assert, assertEquals, assertThrows } from "jsr:@std/assert@1.0.13";
import { adress, domanBody, egetProjekt, projektBody, projektnamn, vercelUrl } from "../_shared/vercel.ts";
import { form, HANDELSER_TEXT, handelserForm, lankForm, prisForm, prisOk, produktForm, webhookForm } from "../_shared/stripe.ts";

Deno.test("Vercel: ett projekt per mapp, team i adressen, bygger bara när mappen ändrats", () => {
  const b = projektBody("frisor", "Carneteg/zeus-produkter");
  assertEquals(b.name, "zeus-frisor");
  assertEquals(b.rootDirectory, "frisor");
  assertEquals(b.gitRepository, { type: "github", repo: "Carneteg/zeus-produkter" });
  assertEquals(b.framework, null);
  assert(b.commandForIgnoringBuildStep.includes("git diff"));
  assertEquals(vercelUrl("/v11/projects", "team_abc"), "https://api.vercel.com/v11/projects?teamId=team_abc");
  assertEquals(vercelUrl("/v11/projects", null), "https://api.vercel.com/v11/projects");
  assertEquals(domanBody("frisor", "zeusprodukter.se"), { name: "frisor.zeusprodukter.se" });
  assertEquals(projektnamn("x".repeat(200)).length, 100);
});

Deno.test("adressen är underdomänen när den finns, annars Vercels egen", () => {
  assertEquals(adress("frisor", "zeusprodukter.se", true), "https://frisor.zeusprodukter.se");
  assertEquals(adress("frisor", "zeusprodukter.se", false), "https://zeus-frisor.vercel.app");
  assertEquals(adress("frisor", null, false), "https://zeus-frisor.vercel.app");
});

Deno.test("Stripe: SEK i öre, 5–50 000 kr, betallänk och webhook med rätt händelser", () => {
  assert(prisForm("prod_1", 490).includes("unit_amount=49000"));
  assert(prisForm("prod_1", 490).includes("currency=sek"));
  assertThrows(() => prisForm("prod_1", 1));
  assert(!prisOk(Number.NaN) && !prisOk(60000) && prisOk(5));
  assert(lankForm("price_1", "p1").includes(encodeURIComponent("line_items[0][price]") + "=price_1"));
  const w = decodeURIComponent(webhookForm("https://x/functions/v1/stripe-webhook"));
  assert(w.includes("enabled_events[]=checkout.session.completed") && w.includes("enabled_events[]=charge.refunded"));
  for (const h of ["checkout.session.async_payment_succeeded", "checkout.session.async_payment_failed",
                   "charge.dispute.created", "charge.dispute.closed"]) {
    assert(w.includes(`enabled_events[]=${h}`), h);
    assert(decodeURIComponent(handelserForm()).includes(`enabled_events[]=${h}`), h);
  }
  // Samma format som zeus_stripe_webhook_handelser (089) godtar.
  assert(/^[a-z_.]+(,[a-z_.]+)*$/.test(HANDELSER_TEXT));
  assertEquals(form([["a b", "c&d"]]), "a%20b=c%26d");
  assert(decodeURIComponent(produktForm("Namn", "Text", "p1")).includes("metadata[projekt_id]=p1"));
});

Deno.test("101: ett projekt som redan finns tas bara över om det är samma mapp i samma repo", () => {
  const p = { id: "prj_1", name: "zeus-frisor", rootDirectory: "frisor", link: { type: "github", org: "Carneteg", repo: "zeus-produkter" } };
  assertEquals(egetProjekt(p, "frisor", "Carneteg/zeus-produkter"), "prj_1");
  assertEquals(egetProjekt({ ...p, rootDirectory: "annat" }, "frisor", "Carneteg/zeus-produkter"), null);
  assertEquals(egetProjekt({ ...p, link: { type: "github", org: "Någon", repo: "zeus-produkter" } }, "frisor", "Carneteg/zeus-produkter"), null);
  assertEquals(egetProjekt({ ...p, name: "zeus-annat" }, "frisor", "Carneteg/zeus-produkter"), null);
  assertEquals(egetProjekt(null, "frisor", "Carneteg/zeus-produkter"), null);
});
