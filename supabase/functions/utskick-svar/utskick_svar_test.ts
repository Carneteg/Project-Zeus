// Deno-tester för utskickets händelser (079): deno test --allow-read supabase/functions/utskick-svar/
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { HANTERAS, rensa } from "./logik.ts";

Deno.test("bara de fält databasen behöver följer med, avkortade", () => {
  const e = rensa({ event_type: "reply_received", lead_email: "info@bygg.se", reply_text: "x".repeat(5000),
                    reply_html: "<b>bort</b>", step: 1, okand: "bort" })!;
  assertEquals(e.event_type, "reply_received");
  assertEquals((e.reply_text as string).length, 2000);
  assert(!("reply_html" in e));
  assert(!("okand" in e));
  assertEquals(e.step, 1);
});

Deno.test("ingen händelse utan typ; bara fyra typer hanteras", () => {
  assertEquals(rensa(null), null);
  assertEquals(rensa([1]), null);
  assertEquals(rensa({ lead_email: "a@b.se" }), null);
  assertEquals([...HANTERAS].sort(), ["email_bounced", "email_sent", "lead_unsubscribed", "reply_received"]);
});
