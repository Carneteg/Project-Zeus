// Attrapp för hela kedjan molnbyggare → Edge Function stripe (2026-12-23).
// Den riktiga index.ts körs. Bara nätet utåt (Supabase REST och Stripe) byts mot
// påhittade svar enligt SCENARIO. GET /__logg ger de utgående anropen.
const SCENARIO = Deno.env.get("SCENARIO") ?? "ok";
const PROJEKT = "00000000-0000-4000-8000-0000000000aa";
const KONTO = "acct_TEST1234";
const NYCKEL = SCENARIO === "live_nyckel" ? "sk_live_" + "x".repeat(24) : "sk_test_" + "x".repeat(24);
const logg: string[] = [];
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const verklig = globalThis.fetch;
globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
  const url = new URL(typeof input === "string" ? input : input instanceof URL ? input.href : input.url);
  const auth = new Headers(init?.headers).get("Authorization") ?? "";
  logg.push(`${init?.method ?? "GET"} ${url.host}${url.pathname}${auth.includes("sk_live_") ? " LIVE" : ""}`);
  if (url.host === "api.stripe.com") {
    if (url.pathname === "/v1/account") return svar(200, { id: SCENARIO === "fel_konto" ? "acct_ANNAT999" : KONTO });
    const id = url.pathname.split("/").pop();
    if (id === "payment_links") return svar(200, { id: "plink_1", url: "https://buy.stripe.com/test_attrapp" });
    if (id === "webhook_endpoints") return svar(200, { id: "we_1", secret: "whsec_attrapp" });
    return svar(200, { id: `${id}_1` });
  }
  const p = url.pathname;
  if (p === "/rest/v1/rpc/zeus_stripe_lage_for") return svar(200, { projekt_id: PROJEKT, webhook: "we_1", webhook_handelser: null });
  if (p === "/rest/v1/rpc/zeus_edge_read_secret") return svar(200, NYCKEL);
  if (p.startsWith("/rest/v1/rpc/")) return svar(200, null);
  if (p === "/rest/v1/zeus_agarbeslut") {
    const q = url.searchParams;
    if (q.get("kategori") !== "eq.stripe_testlage" || q.get("project_id") !== `eq.${PROJEKT}` ||
        q.get("svar") !== "not.is.null" || q.get("order") !== "besvarad_at.desc.nullslast") return svar(400, {});
    const detaljer = JSON.stringify({ konto_id: KONTO, miljo: "sandbox" });
    const agarensJa = { project_id: PROJEKT, status: "ja", svar: "ja", svar_av: "agare@example.com", detaljer };
    if (SCENARIO === "utan_beslut") return svar(200, []);
    // Zeus kan sätta status ja inom mandat utan ägarens svar (286/317); det får aldrig räknas.
    if (SCENARIO === "ja_utan_agarsvar") return svar(200, [{ ...agarensJa, svar: null, svar_av: null }]);
    if (SCENARIO === "zeus_svar") return svar(200, [{ ...agarensJa, svar_av: "agarkort_408:auto" }]);
    // Ägarens senaste svar är nej: ett äldre ja öppnar inte.
    if (SCENARIO === "senare_nej") return svar(200, [{ ...agarensJa, status: "nej", svar: "nej" }]);
    return svar(200, [agarensJa]);
  }
  if (p === "/rest/v1/board_stripe_accounts") {
    if (url.searchParams.get("account_id") !== `eq.${KONTO}`) return svar(200, []);
    return svar(200, [{ account_id: KONTO, mode: "sandbox", active: true, sales_paused: SCENARIO === "pausad" }]);
  }
  return svar(404, {});
}) as typeof fetch;

const serve = Deno.serve;
// deno-lint-ignore no-explicit-any
(Deno as any).serve = (handler: (r: Request) => Promise<Response>) =>
  serve({ port: 0, hostname: "127.0.0.1", onListen: ({ port }) => console.log(`PORT ${port}`) }, (req) =>
    new URL(req.url).pathname === "/__logg" ? svar(200, logg) : handler(req));
void verklig;
await import("../../supabase/functions/stripe/index.ts");
