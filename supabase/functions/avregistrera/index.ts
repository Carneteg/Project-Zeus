// Avregistrering och integritetsinformation (079): länken i varje utskick.
// Öppen funktion (verify_jwt = false); signaturen prövas i databasen.
// GET och POST (List-Unsubscribe-Post) avregistrerar direkt; ?visa=integritet
// visar integritetsinformationen. Adressen läggs också på Instantlys block list.
import { INSTANTLY_BAS, blockBody, instantlyHeaders } from "../_shared/instantly.ts";
import { avregistrerad, integritet, type Integritet, lasLank, OGILTIG } from "./logik.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const sida = (status: number, text: string) =>
  new Response(text, { status, headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" } });

async function rpc(name: string, args: Record<string, unknown>): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 200));
  return text ? JSON.parse(text) : null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "GET" && req.method !== "POST") return sida(405, "Bara GET och POST.");
  const url = new URL(req.url);
  const l = lasLank(url);
  if (!l) return sida(400, OGILTIG);
  try {
    if (l.integritet && req.method === "GET") {
      const i = await rpc("zeus_utskick_integritet", { p_mottagare: l.m, p_sig: l.s }) as { ok: boolean } & Integritet;
      if (!i.ok) return sida(400, OGILTIG);
      const avr = new URL(url); avr.searchParams.delete("visa");
      return sida(200, integritet(i, avr.toString()));
    }
    const r = await rpc("zeus_utskick_avregistrera", { p_mottagare: l.m, p_sig: l.s }) as
      { ok: boolean; epost?: string; avsandare?: string };
    if (!r.ok) return sida(400, OGILTIG);
    // Även hos Instantly; misslyckas det gäller Zeus spärrlista ändå.
    try {
      const key = await rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "instantly" }) as string;
      const res = await fetch(`${INSTANTLY_BAS}/block-lists-entries`, {
        method: "POST", headers: instantlyHeaders(key), body: JSON.stringify(blockBody(r.epost!)),
        signal: AbortSignal.timeout(10_000),
      });
      await res.body?.cancel();
    } catch { /* spärrlistan i Zeus räcker */ }
    return sida(200, avregistrerad(r.avsandare ?? null));
  } catch {
    return sida(500, "Något gick fel. Svara på mejlet med ordet STOPP, så tar vi bort adressen.");
  }
});
