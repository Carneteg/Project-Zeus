import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { arRobot, ipFran, tolka } from "./logik.ts";

Deno.test("besök: form, UTM och köpklick", () => {
  const b = tolka(JSON.stringify({ projekt: "frisor", typ: "sidvisning", url: "https://frisor.zeus.se/om",
                                   referrer: "https://google.com", utm: { source: "nyhetsbrev", evil: "x" } }));
  assertEquals(b?.utm, { source: "nyhetsbrev" });
  assertEquals(b?.klick_id, null);
  assertEquals(tolka(JSON.stringify({ projekt: "frisor", typ: "kopklick", url: "https://x.se/" })), null);
  assertEquals(tolka(JSON.stringify({ projekt: "frisor", typ: "kopklick", url: "https://x.se/", klick_id: "abcdef1234" }))?.klick_id,
               "abcdef1234");
  for (const bad of ["", "inte json", "[1]", JSON.stringify({ projekt: "../x", typ: "sidvisning", url: "https://x.se" }),
                     JSON.stringify({ projekt: "frisor", typ: "sidvisning", url: "http://x.se" }),
                     JSON.stringify({ projekt: "frisor", typ: "annat", url: "https://x.se" }), "x".repeat(5000)]) {
    assertEquals(tolka(bad), null, bad.slice(0, 40));
  }
});

Deno.test("besök: robotar och ip", () => {
  assert(arRobot(null) && arRobot("Googlebot/2.1") && arRobot("curl/8.0") && arRobot("HeadlessChrome/120"));
  assert(!arRobot("Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120 Safari/537.36"));
  assertEquals(ipFran(new Headers({ "x-forwarded-for": "203.0.113.7, 10.0.0.1" })), "203.0.113.7");
  assertEquals(ipFran(new Headers()), "");
});
