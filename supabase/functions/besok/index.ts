// Besöksräknaren (091). Projektens sajter skickar sidvisningar och köpklick
// med navigator.sendBeacon (text/plain, ingen preflight). Ingen JWT: sajterna
// är publika. Databasen (zeus_besok_registrera) kontrollerar projekt, adress
// och tak, hashar besökaren med ett salt i Vault och sparar aldrig ip-adressen.
// Driftsätts med verify_jwt = false. Svarar alltid 204 utan detaljer.
import { arRobot, ipFran, MAX_BYTES, tolka } from "./logik.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "POST, OPTIONS",
               "Access-Control-Allow-Headers": "content-type" };
const klart = () => new Response(null, { status: 204, headers: CORS });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return new Response(null, { status: 405, headers: CORS });
  const ua = req.headers.get("user-agent");
  if (arRobot(ua)) return klart();
  const text = await req.text();
  if (text.length > MAX_BYTES) return klart();
  const b = tolka(text);
  if (!b) return klart();
  try {
    const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/zeus_besok_registrera`, {
      method: "POST",
      headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_slug: b.projekt, p_typ: b.typ, p_url: b.url, p_hanvisare: b.referrer, p_utm: b.utm,
                             p_klick_id: b.klick_id, p_ip: ipFran(req.headers), p_webblasare: ua }),
    });
    await res.body?.cancel();
  } catch { /* ett besök som inte sparas får aldrig störa sajten */ }
  return klart();
});
