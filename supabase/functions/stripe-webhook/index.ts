// Stripes webhook (083). Ingen JWT (Stripe har ingen); signaturen i
// Stripe-Signature prövas i databasen mot hemligheten i Vault. Driftsätts
// med verify_jwt = false.
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const MAX_BYTES = 500_000;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { fel: "bara POST" });
  const sig = req.headers.get("stripe-signature");
  if (!sig || !/t=\d+/.test(sig)) return json(401, { fel: "obehörig" });
  const payload = await req.text();
  if (payload.length > MAX_BYTES) return json(413, { fel: "för stor" });
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/zeus_stripe_handelse`, {
    method: "POST", headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_signatur: sig, p_payload: payload }),
  });
  const text = await res.text();
  if (!res.ok) return text.includes("signatur") ? json(400, { fel: "ogiltig signatur" }) : json(500, { fel: "händelsen sparades inte" });
  return json(200, JSON.parse(text));
});
