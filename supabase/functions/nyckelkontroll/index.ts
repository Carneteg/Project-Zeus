// Nyckelkontroll (spec 9, 0.1): prövar sparade nycklar mot leverantörens
// kostnadsfria modellista och skriver status. Nyckeln läses internt med
// service_role och lämnar aldrig funktionen; svaret innehåller aldrig nyckeln.
//
// Vem får anropa:
//   ägaren (inloggad, is_admin) eller service_role: en bestämd nyckel
//     (secret_id) eller alla aktiva, och får se utfallet per nyckel
//   övriga (t.ex. Kommandobryggan direkt efter sparande, eller ett schema):
//     bara okontrollerade nycklar som inte prövats de senaste 10 minuterna,
//     och svaret är bara ett antal
import {
  callerRole, CONTRACT_VERSION, ingenKontroll, kontrollFor, utfall, type Utfall, validateRequest, VERTEX_KONTROLLMODELL,
  vertexUtfall,
} from "./kontroll.ts";
import { parseServiceAccount, vertexCountTokensUrl, vertexRegion, vertexToken } from "../_shared/vertex.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const TIMEOUT_MS = 15_000;

// Kommandobryggan anropar från webbläsaren (supabase-js functions.invoke).
// Inloggningen går i Authorization-huvudet, inte i cookies; behörigheten
// avgörs av JWT:n och databasen. Kommandobryggan ligger på Vercel sedan
// 2026-10-15; den gamla adressen är kvar tills den är nedlagd.
const ORIGINS = [
  "https://zeus-kommandobrygga.superisle32.chatgpt.site",
  "https://zeus-kommandobrygga.tobias-carneteg.chatgpt.site",
  "https://project-zeus-sites-admin.vercel.app",
];
const cors = (origin: string | null) => ({
  "Access-Control-Allow-Origin": origin && ORIGINS.includes(origin) ? origin : ORIGINS[0],
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});

const jsonFor = (origin: string | null) => (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type": "application/json" } });

async function setting(nyckel: string): Promise<unknown> {
  try {
    const res = await fetch(`${SUPABASE_URL}/rest/v1/zeus_installningar?nyckel=eq.${nyckel}&select=varde`,
      { headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}` } });
    const rows = res.ok ? await res.json() as { varde: unknown }[] : [];
    return rows[0]?.varde ?? null;
  } catch {
    return null;
  }
}

/** Vertex: servicekontot loggar in hos Google och räknar tokens (kostnadsfritt). */
async function vertexKontroll(key: string, regionSetting: unknown): Promise<Utfall> {
  const sa = parseServiceAccount(key);
  if ("orsak" in sa) return vertexUtfall({ orsak: sa.orsak });
  const region = vertexRegion({ "leverantor.gemini_vertex_eu.region": regionSetting });
  if (!region) return vertexUtfall({ region: null });
  let token: string;
  try {
    token = await vertexToken(sa);
  } catch (e) {
    return vertexUtfall({ inloggning: String((e as Error).message).slice(0, 200) });
  }
  let status: number | null = null;
  try {
    const res = await fetch(vertexCountTokensUrl(region, sa.project_id, VERTEX_KONTROLLMODELL), {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ contents: [{ role: "user", parts: [{ text: "ping" }] }] }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    status = res.status;
    await res.body?.cancel();
  } catch { status = null; }
  return vertexUtfall({ region, httpStatus: status });
}

async function rpc(name: string, args: Record<string, unknown>, auth?: string): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      apikey: auth ? ANON_KEY : SERVICE_KEY,
      Authorization: auth ?? `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 300));
  return text ? JSON.parse(text) : null;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  const json = jsonFor(origin);
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return json(405, { contract_version: CONTRACT_VERSION, fel: "bara POST" });
  let body: unknown = {};
  try { body = await req.json(); } catch { /* tom kropp = standard */ }
  if (body && typeof body === "object" && !("contract_version" in (body as object))) {
    (body as Record<string, unknown>).contract_version = CONTRACT_VERSION;
  }
  const problems = validateRequest(body);
  if (problems.length) return json(400, { contract_version: CONTRACT_VERSION, fel: problems.join("; ") });
  const secretId = (body as { secret_id?: string }).secret_id ?? null;

  const auth = req.headers.get("Authorization");
  let full = callerRole(auth) === "service_role";
  if (!full && auth) {
    try { full = (await rpc("is_admin", {}, auth)) === true; } catch { full = false; }
  }
  if (!full && secretId) return json(403, { contract_version: CONTRACT_VERSION, fel: "bara ägaren väljer nyckel" });

  try {
    // Mistrals adress är en inställning (0.10); utan den gäller EU-endpointen.
    const bas = await setting("leverantor.mistral.bas_url");
    const mistralBas = typeof bas === "string" ? bas : null;
    const att = await rpc("zeus_edge_secrets_to_check", { p_secret_id: secretId, p_bara_nya: !full }) as
      { id: string; workspace_slug: string; kind: string }[];
    const resultat: { secret_id: string; provider: string; status: Utfall["status"] }[] = [];
    for (const s of att) {
      let u: Utfall;
      const key = await rpc("zeus_edge_read_secret_for_check", { p_secret_id: s.id }) as string;
      const k = kontrollFor(s.kind, key, s.kind === "mistral" ? mistralBas : null);
      if (s.kind === "gemini_vertex_eu") {
        u = await vertexKontroll(key, await setting("leverantor.gemini_vertex_eu.region"));
      } else if (!k) {
        u = ingenKontroll(s.kind);
      } else {
        let status: number | null = null;
        try {
          const res = await fetch(k.url, { headers: k.headers, signal: AbortSignal.timeout(TIMEOUT_MS) });
          status = res.status;
          await res.body?.cancel();
        } catch { status = null; }
        u = utfall(s.kind, status);
      }
      await rpc("zeus_edge_report_check", { p_secret_id: s.id, p_status: u.status, p_detalj: u.detalj });
      resultat.push({ secret_id: s.id, provider: s.kind, status: u.status });
    }
    return json(200, full
      ? { contract_version: CONTRACT_VERSION, kontrollerade: resultat.length, resultat }
      : { contract_version: CONTRACT_VERSION, kontrollerade: resultat.length });
  } catch {
    return json(500, { contract_version: CONTRACT_VERSION, fel: "nyckelkontrollen misslyckades" });
  }
});

