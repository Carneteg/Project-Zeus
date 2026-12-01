import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { arRobot, ipFran, tolka } from "./logik.ts";
import { besokHandler, PROVKALLA } from "./handler.ts";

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


Deno.test("393: vanlig sidvisning behåller tjänst och robotfilter", async () => {
  const calls: unknown[] = [];
  const handler = besokHandler(async (name, args) => { calls.push([name, args]); });
  const url = "https://zeus-elpriskollen.vercel.app";
  const ua = "Mozilla/5.0 Chrome/120.0.0.0";
  const body = JSON.stringify({ projekt: "elpriskollen", typ: "sidvisning", url, utm: { source: "nyhetsbrev" } });
  assertEquals((await handler(new Request("https://besok.test", {
    method: "POST", headers: { "user-agent": ua, "x-forwarded-for": "203.0.113.8" }, body,
  }))).status, 204);
  assertEquals(calls, [["zeus_besok_registrera", {
    p_slug: "elpriskollen", p_typ: "sidvisning", p_url: url, p_hanvisare: null, p_utm: { source: "nyhetsbrev" },
    p_klick_id: null, p_ip: "203.0.113.8", p_webblasare: ua,
  }]]);
  await handler(new Request("https://besok.test", { method: "POST", headers: { "user-agent": "Googlebot/2.1" }, body }));
  assertEquals(calls.length, 1);
});

Deno.test("393: ett separat mottagaranrop utan besökaridentitet", async () => {
  const calls: unknown[] = [];
  const handler = besokHandler(async (name, args) => { calls.push([name, args]); });
  const origin = "https://elpriskollen-testad-123.vercel.app";
  const markor = "a".repeat(32) + "." + "b".repeat(64);
  const url = origin + "/?utm_source=" + PROVKALLA + "&utm_content=" + markor;
  const data = { projekt: "elpriskollen", typ: "sidvisning", url, referrer: "", klick_id: null,
                 utm: { source: PROVKALLA, content: markor } };
  const make = (headers: Record<string, string>, body: unknown) =>
    new Request("https://besok.test", { method: "POST", headers, body: JSON.stringify(body) });
  const headers = { origin, "user-agent": "HeadlessChrome/120", "x-forwarded-for": "203.0.113.9" };
  assertEquals((await handler(make(headers, data))).status, 204);
  assertEquals(calls, [["zeus_besok_prov_motta_393", {
    p_slug: "elpriskollen", p_origin: origin, p_url: url, p_markor: markor,
  }]]);
  assertEquals((await handler(make({ ...headers, origin: "https://annan-release.vercel.app" }, data))).status, 204);
  assertEquals((await handler(make(headers, { ...data, referrer: "https://extern.test/" }))).status, 204);
  assertEquals((await handler(make({ ...headers, cookie: "ignore=1" }, data))).status, 204);
  assertEquals((await handler(make(headers, { ...data, utm: {} }))).status, 204);
  assertEquals((await handler(make(headers, { ...data, utm: { source: "nyhetsbrev", content: markor } }))).status, 204);
  const markeradUrl = origin + "/?utm_content=" + markor;
  assertEquals((await handler(make(headers, { ...data, url: markeradUrl, utm: {} }))).status, 204);
  assertEquals((await handler(make(headers, { ...data, url: origin, utm: { campaign: "x" + markor + "z" } }))).status, 204);
  assertEquals((await handler(make(headers, { ...data, url: origin + "/" + markor, utm: {} }))).status, 204);
  assertEquals((await handler(make(headers, { ...data, utm: { source: PROVKALLA, content: "gammal-format" } }))).status, 204);
  assertEquals((await handler(make(headers, { ...data, typ: "kopklick", klick_id: "abcdef1234" }))).status, 204);
  assertEquals(calls.length, 1);
});
