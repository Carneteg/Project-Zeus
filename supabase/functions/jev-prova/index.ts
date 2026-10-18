// Ägarstyrt Jev-prov: ett fast klassningsfall, ingen produktionsroutning.
// Nyckeln läses bara i Edge Functionen. Svar och logg innehåller aldrig nyckeln.
import { MODEL, RESERVATION_SEK, costSek, sample, validatedDecision } from "./trial.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const ORIGIN = "https://zeus-kommandobrygga.superisle32.chatgpt.site";
const cors = () => ({
  "Access-Control-Allow-Origin": ORIGIN,
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const reply = (origin: string | null, status: number, data: unknown) =>
  new Response(JSON.stringify(data), { status, headers: { ...cors(), "Content-Type": "application/json" } });

async function db(path: string, method = "GET", body?: unknown, auth?: string): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    method,
    headers: { apikey: auth ? ANON_KEY : SERVICE_KEY, Authorization: auth ?? `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json", ...(method === "POST" && path === "zeus_vaxel_log" ? { Prefer: "return=representation" } : {}) },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    signal: AbortSignal.timeout(12000),
  });
  if (!res.ok) throw new Error(`databas: ${res.status}`);
  const text = await res.text();
  return text ? JSON.parse(text) : null;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors() });
  if (req.method !== "POST") return reply(origin, 405, { fel: "bara POST" });
  if (origin && origin !== ORIGIN) return reply(origin, 403, { fel: "otillåten adress" });

  const auth = req.headers.get("Authorization");
  if (!auth) return reply(origin, 401, { fel: "inloggning krävs" });
  try {
    if (await db("rpc/is_admin", "POST", {}, auth) !== true) return reply(origin, 403, { fel: "bara ägaren" });
  } catch { return reply(origin, 403, { fel: "ägaren kunde inte verifieras" }); }

  let body: unknown;
  try { body = await req.json(); } catch { return reply(origin, 400, { fel: "ogiltigt anrop" }); }
  if (!body || typeof body !== "object" || Array.isArray(body) ||
      Object.keys(body).length !== 1 || (body as Record<string, unknown>).contract_version !== 1) {
    return reply(origin, 400, { fel: "bara det fasta provbeslutet är tillåtet" });
  }

  let logId: string | null = null;
  const started = Date.now();
  try {
    const settings = await db("zeus_installningar?nyckel=eq.nodstopp&select=varde") as { varde: boolean }[];
    if (settings[0]?.varde !== false) return reply(origin, 503, { fel: "nödstopp eller okänd driftstatus" });
    const workspace = await db("zeus_workspaces?slug=eq.zeus&select=id,status,vaxel_pa,tillatna_leverantorer") as
      { id: string; status: string; vaxel_pa: boolean; tillatna_leverantorer: string[] }[];
    if (workspace.length !== 1 || workspace[0].status !== "aktiv" || !workspace[0].vaxel_pa ||
        !workspace[0].tillatna_leverantorer.includes("jev")) return reply(origin, 403, { fel: "Jev är inte tillåten i Zeus" });
    const prices = await db(`zeus_model_prices_idag?provider=eq.jev&model=eq.${MODEL}&select=aktiv,sek_per_mtok_in,sek_per_mtok_out`) as
      { aktiv: boolean; sek_per_mtok_in: number; sek_per_mtok_out: number }[];
    if (prices.length !== 1 || !prices[0].aktiv || Number(prices[0].sek_per_mtok_in) !== 0.47 ||
        Number(prices[0].sek_per_mtok_out) !== 0) return reply(origin, 503, { fel: "Jev-priset är inte verifierat" });

    const logs = await db("zeus_vaxel_log", "POST", {
      workspace_id: workspace[0].id, task_id: null, klass: "klassa", provider: "jev", model: MODEL,
      steg: 1, kritisk: false, topp: false, exekverare: "owner-jev-trial", prompt_version: "jev-trial-v1",
      trace_id: crypto.randomUUID(), status: "reserverad", kostnad_sek: RESERVATION_SEK,
      idempotency_key: `jev-trial-${workspace[0].id}-${new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Stockholm" })}`,
    }) as { id: string }[];
    logId = logs[0]?.id ?? null;
    if (!logId) throw new Error("reservation");
    const key = await db("rpc/zeus_edge_read_secret", "POST", { p_workspace: "zeus", p_kind: "jev" }) as string;
    const res = await fetch("https://api.typesafe.ai/v1/systemone", {
      method: "POST", headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify(sample), signal: AbortSignal.timeout(15000),
    });
    if (!res.ok) throw new Error(`TypeSafe: ${res.status}`);
    const result = validatedDecision(await res.json());
    if (!result) throw new Error("TypeSafe: ogiltigt beslut eller usage");
    const cost = costSek(result.input_tokens);
    if (cost > RESERVATION_SEK) throw new Error("TypeSafe: kostnad över reservation");
    await db(`zeus_vaxel_log?id=eq.${logId}`, "PATCH", { status: "klar", tokens_in: result.input_tokens,
      tokens_out: result.output_tokens, kostnad_sek: cost, latency_ms: Date.now() - started });
    return reply(origin, 200, { contract_version: 1, status: "klar", choice: result.choice, cost_sek: cost,
      model: MODEL, test_case: "fakturakopia", logged: true });
  } catch {
    if (logId) {
      try { await db(`zeus_vaxel_log?id=eq.${logId}`, "PATCH", { status: "fel",
        latency_ms: Date.now() - started, fel: "Jev-provet misslyckades; debitering okänd, reservation högst 0,01 kr behålls" }); }
      catch { /* reservationen syns i kostnadsloggen */ }
    }
    return reply(origin, 503, { contract_version: 1, status: "fel", fel: "Jev-provet kunde inte bekräftas; kontrollera drift och kostnader" });
  }
});
