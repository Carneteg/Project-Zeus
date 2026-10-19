// Publicera (081): Vercel-projektet för ett projekts mapp i zeus-produkter,
// och underdomänen när första deployen har lyckats. Anropas av exekveraren
// (service_role) innan den pushar. Databasen prövar uppdraget och mandatet.
import { callerRole } from "../nyckelkontroll/kontroll.ts";
import { adress, domanBody, egetProjekt, projektBody, projektnamn, vercelUrl } from "../_shared/vercel.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function db(path: string, init: RequestInit = {}): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init, headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 300));
  return text ? JSON.parse(text) : null;
}
const rpc = (name: string, args: Record<string, unknown>) => db(`rpc/${name}`, { method: "POST", body: JSON.stringify(args) });
async function setting(nyckel: string): Promise<unknown> {
  const rows = await db(`zeus_installningar?nyckel=eq.${encodeURIComponent(nyckel)}&select=varde`) as { varde: unknown }[];
  return rows[0]?.varde ?? null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { fel: "bara POST" });
  if (callerRole(req.headers.get("Authorization")) !== "service_role") return json(401, { fel: "bara exekveraren publicerar" });
  let body: { task_id?: string };
  try { body = await req.json(); } catch { return json(400, { fel: "inte JSON" }); }
  try {
    const l = await rpc("zeus_projekt_publicera_lage", { p_task: body.task_id }) as
      { projekt_id: string; slug: string; vercel_projekt: string | null; url: string | null; doman: string | null };
    let key: string;
    try { key = await rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "vercel" }) as string; }
    catch { return json(409, { fel: "ingen aktiv Vercel-nyckel på nyckelsidan" }); }
    const team = (await setting("projekt.vercel_team")) as string || null;
    const repo = String(await setting("projekt.repo") ?? "");
    const h = { Authorization: `Bearer ${key}`, "Content-Type": "application/json" };
    let id = l.vercel_projekt;
    if (!id) {
      const res = await fetch(vercelUrl("/v11/projects", team), { method: "POST", headers: h, body: JSON.stringify(projektBody(l.slug, repo)) });
      const p = await res.json().catch(() => ({})) as { id?: string };
      if (res.status === 409) {
        // 101: skapat i ett tidigare försök som dog innan databasen fick veta.
        const g = await fetch(vercelUrl(`/v9/projects/${projektnamn(l.slug)}`, team), { headers: h });
        const finns = egetProjekt(await g.json().catch(() => null), l.slug, repo);
        if (!g.ok || !finns) return json(502, { fel: "Vercel har redan ett projekt med namnet, men inte för den här mappen" });
        id = finns;
      } else if (!res.ok || !p.id) {
        return json(502, { fel: `Vercel skapade inte projektet (${res.status})` });
      } else {
        id = p.id;
      }
    }
    let tillagd = !!(l.doman && l.url === `https://${l.slug}.${l.doman}`);
    if (l.doman && !tillagd) {
      // Lyckas först när en produktionsdeploy finns; annars nästa gång.
      const res = await fetch(vercelUrl(`/v10/projects/${id}/domains`, team), { method: "POST", headers: h, body: JSON.stringify(domanBody(l.slug, l.doman)) });
      tillagd = res.ok || res.status === 409;
      await res.body?.cancel();
    }
    const url = adress(l.slug, l.doman, tillagd);
    await rpc("zeus_projekt_publicerad", { p_projekt: l.projekt_id, p_vercel: id, p_url: url });
    return json(200, { vercel_projekt: id, url });
  } catch (e) {
    const m = String((e as Error).message);
    return json(m.includes("zeus_spärr") ? 403 : 500, { fel: m.includes("zeus_spärr") ? m.slice(0, 200) : "publiceringen misslyckades" });
  }
});
