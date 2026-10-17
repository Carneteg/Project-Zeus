// Deno-tester för utskicket (079): deno test --allow-read supabase/functions/utskick/
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { fyll, html, idUr, lank, type Mejl } from "./logik.ts";
import { blockBody, kampanjBody, konton, leadBody, svarBody, webhookBody } from "../_shared/instantly.ts";

const BAS = "https://abc.supabase.co";
const m: Mejl = {
  mejl_id: "e1", steg: 1, amne: "Fråga till {{foretag}}",
  text: "Hej {{foretag}}, Exempel AB, Gatan 1.\nAvregistrera: {{avregistrera}}",
  mottagare_id: "00000000-0000-0000-0000-000000000001", epost: "info@bygg.se", foretag: "Bygg AB", namn: null,
  webbplats: "https://bygg.se", kampanj_id: "k1", provider_kampanj: null, projekt: "P", sig: "a".repeat(64),
  foregaende_provider_id: null, foregaende_konto: null,
};

Deno.test("mejlet fylls i: företag, signerad avregistrering och integritetslänk sist", () => {
  const r = fyll(m, BAS);
  assert(!("fel" in r));
  if ("fel" in r) return;
  assertEquals(r.amne, "Fråga till Bygg AB");
  assert(r.text.includes(`${BAS}/functions/v1/avregistrera?m=${m.mottagare_id}&s=${"a".repeat(64)}`));
  assert(r.text.trimEnd().endsWith(lank(BAS, m, true)));
  assert(!/\{\{/.test(r.text));
});

Deno.test("utan avregistrering eller med okänd platshållare skickas inget", () => {
  assert("fel" in fyll({ ...m, text: "Hej {{foretag}}, långt mejl utan länk." }, BAS));
  assert("fel" in fyll({ ...m, text: "Hej {{fornamn}} {{avregistrera}}" }, BAS));
});

Deno.test("HTML: allt escapas, bara https-länkar blir klickbara", () => {
  const h = html('<script>x</script> "a" & https://x.se/a?b=1\nrad två');
  assert(!h.includes("<script>"));
  assert(h.includes("&lt;script&gt;"));
  assert(h.includes('<a href="https://x.se/a?b=1">'));
  assert(h.includes("<br/>rad två"));
  assertEquals(idUr({ id: "x1" }), "x1");
  assertEquals(idUr({}), null);
});

Deno.test("Instantly: kampanj utan spårning, stopp vid svar, dagstak 1–50, bara giltiga konton", () => {
  assertEquals(konton("a@x.se, B@Y.se,fel,"), ["a@x.se", "b@y.se"]);
  assertEquals(konton(null), []);
  const k = kampanjBody("Projekt", ["a@x.se"], 500);
  assertEquals(k.daily_limit, 50);
  assertEquals(k.stop_on_reply, true);
  assertEquals(k.open_tracking, false);
  assertEquals(k.link_tracking, false);
  assertEquals(k.sequences[0].steps[0].variants[0], { subject: "{{amne}}", body: "{{text}}" });
  const l = leadBody("c1", m, "Ämne", "<p>x</p>");
  assertEquals(l.custom_variables, { amne: "Ämne", text: "<p>x</p>" });
  for (const v of Object.values(l.custom_variables)) assertEquals(typeof v, "string");
  assertEquals(svarBody("em1", "a@x.se", "Ä", "<p>h</p>", "t").reply_to_uuid, "em1");
  assertEquals(webhookBody("https://u", "h".repeat(64)).headers, { "x-zeus-huvud": "h".repeat(64) });
  assertEquals(blockBody("info@bygg.se"), { bl_value: "info@bygg.se" });
});

Deno.test("utskicket rör aldrig Resend och läser bara infrastrukturens miljövariabler", async () => {
  for (const dir of ["./", "../utskick-svar/", "../avregistrera/", "../_shared/"]) {
    for await (const f of Deno.readDir(new URL(dir, import.meta.url))) {
      if (!f.name.endsWith(".ts") || f.name.endsWith("_test.ts")) continue;
      const src = await Deno.readTextFile(new URL(dir + f.name, import.meta.url));
      assert(!/resend/i.test(src.replace(/Resend används aldrig här[^\n]*/g, "").replace(/Resends villkor[^\n]*/g, "")), f.name);
    }
  }
});
