// Utskickets händelser (079): Instantlys webhook. Ingen JWT (Instantly har
// ingen); huvudet x-zeus-huvud prövas i databasen mot nyckeln i Vault.
// Driftsätts med verify_jwt = false.
import { HANTERAS, rensa } from "./logik.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const MAX_BYTES = 200_000;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { fel: "bara POST" });
  const huvud = req.headers.get("x-zeus-huvud");
  if (!huvud || !/^[0-9a-f]{64}$/.test(huvud)) return json(401, { fel: "obehörig" });
  const text = await req.text();
  if (text.length > MAX_BYTES) return json(413, { fel: "för stor" });
  let body: unknown;
  try { body = JSON.parse(text); } catch { return json(400, { fel: "inte JSON" }); }
  const event = rensa(body);
  if (!event) return json(400, { fel: "ingen händelse" });
  if (!HANTERAS.has(event.event_type as string)) return json(200, { hanterad: false });
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/zeus_utskick_handelse`, {
    method: "POST",
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_huvud: huvud, p_event: event }),
  });
  const svar = await res.text();
  if (!res.ok) return svar.includes("rätt huvud") ? json(401, { fel: "obehörig" }) : json(500, { fel: "händelsen sparades inte" });
  return json(200, JSON.parse(svar));
});
