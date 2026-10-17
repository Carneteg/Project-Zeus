// Utskick (079): skickar köade mejl via Instantly. Anropas av exekveraren
// (service_role) i slutet av [UTSKICK]-uppdraget. Databasen avgör vad som får
// skickas (zeus_utskick_att_skicka prövar kampanj, granskning, mandat, paus
// och spärrlista igen); nyckeln läses internt och lämnar aldrig funktionen.
// Resend används aldrig här: Resends villkor förbjuder kalla utskick.
import { callerRole } from "../nyckelkontroll/kontroll.ts";
import {
  INSTANTLY_BAS, instantlyHeaders, kampanjBody, konton, leadBody, svarBody, webhookBody,
} from "../_shared/instantly.ts";
import { fyll, html, idUr, type Mejl } from "./logik.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const TIMEOUT_MS = 20_000;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function db(path: string, init: RequestInit = {}): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 300));
  return text ? JSON.parse(text) : null;
}

const rpc = (name: string, args: Record<string, unknown>) =>
  db(`rpc/${name}`, { method: "POST", body: JSON.stringify(args) });

async function setting(nyckel: string): Promise<unknown> {
  const rows = await db(`zeus_installningar?nyckel=eq.${encodeURIComponent(nyckel)}&select=varde`) as { varde: unknown }[];
  return rows[0]?.varde ?? null;
}

class Leverantorsfel extends Error {
  constructor(public status: number, message: string) { super(message); }
}

async function instantly(key: string, path: string, body: unknown): Promise<unknown> {
  const res = await fetch(`${INSTANTLY_BAS}${path}`, {
    method: "POST", headers: instantlyHeaders(key), body: JSON.stringify(body), signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  const text = await res.text();
  if (!res.ok) throw new Leverantorsfel(res.status, `Instantly ${res.status}`);
  return text ? JSON.parse(text) : null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { fel: "bara POST" });
  if (callerRole(req.headers.get("Authorization")) !== "service_role") {
    return json(401, { fel: "bara exekveraren startar utskick" });
  }
  try {
    if ((await setting("nodstopp")) === true) return json(503, { fel: "nödstoppet är på" });
    const avsandare = konton(await setting("utskick.instantly_konton"));
    if (!avsandare.length) return json(409, { fel: "inga avsändarkonton i utskick.instantly_konton" });
    let key: string;
    try {
      key = await rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "instantly" }) as string;
    } catch {
      return json(409, { fel: "ingen aktiv Instantly-nyckel på nyckelsidan" });
    }

    // Webhooken registreras en gång, med det hemliga huvudet ur Vault.
    const lage = await db("zeus_utskick_leverantor?nyckel=eq.instantly_webhook&select=varde") as { varde: string }[];
    if (!lage.length) {
      const huvud = await rpc("zeus_utskick_webhook_huvud", {}) as string;
      const wh = await instantly(key, "/webhooks", webhookBody(`${SUPABASE_URL}/functions/v1/utskick-svar`, huvud));
      const id = idUr(wh);
      if (id) await rpc("zeus_utskick_webhook_registrerad", { p_id: id });
    }

    const mejl = await rpc("zeus_utskick_att_skicka", { p_max: 50 }) as Mejl[];
    const kampanjer = new Map<string, string>();
    const dagstak = new Map<string, number>();
    let skickade = 0;
    const fel: { mejl_id: string; fel: string }[] = [];
    for (const m of mejl) {
      const ifylld = fyll(m, SUPABASE_URL);
      if ("fel" in ifylld) { fel.push({ mejl_id: m.mejl_id, fel: ifylld.fel }); continue; }
      try {
        if (m.steg === 1) {
          let kid = m.provider_kampanj ?? kampanjer.get(m.kampanj_id) ?? null;
          if (!kid) {
            if (!dagstak.has(m.kampanj_id)) {
              const k = await db(`zeus_utskick_kampanjer?id=eq.${m.kampanj_id}&select=dagstak`) as { dagstak: number }[];
              dagstak.set(m.kampanj_id, k[0]?.dagstak ?? 10);
            }
            kid = idUr(await instantly(key, "/campaigns", kampanjBody(m.projekt, avsandare, dagstak.get(m.kampanj_id)!)));
            if (!kid) throw new Leverantorsfel(502, "Instantly gav inget kampanj-id");
            await instantly(key, `/campaigns/${kid}/activate`, {});
            await rpc("zeus_utskick_provider_kampanj", { p_kampanj: m.kampanj_id, p_id: kid });
          }
          kampanjer.set(m.kampanj_id, kid);
          const lead = await instantly(key, "/leads", leadBody(kid, m, ifylld.amne, html(ifylld.text)));
          const id = idUr(lead);
          if (!id) throw new Leverantorsfel(502, "Instantly gav inget lead-id");
          await rpc("zeus_utskick_skickad", { p_mejl: m.mejl_id, p_provider_id: id, p_konto: null });
        } else {
          const svar = await instantly(key, "/emails/reply",
            svarBody(m.foregaende_provider_id!, m.foregaende_konto!, ifylld.amne, html(ifylld.text), ifylld.text));
          const id = idUr(svar);
          if (!id) throw new Leverantorsfel(502, "Instantly gav inget mejl-id");
          await rpc("zeus_utskick_skickad", { p_mejl: m.mejl_id, p_provider_id: id, p_konto: m.foregaende_konto });
        }
        skickade++;
      } catch (e) {
        const status = e instanceof Leverantorsfel ? e.status : 0;
        fel.push({ mejl_id: m.mejl_id, fel: e instanceof Leverantorsfel ? e.message : "internt fel" });
        // För många anrop eller nyckeln avvisad: sluta, försök vid nästa körning.
        if (status === 429 || status === 401 || status === 402) break;
      }
    }
    return json(200, { att_skicka: mejl.length, skickade, fel });
  } catch (e) {
    return json(500, { fel: e instanceof Leverantorsfel ? e.message : "utskicket misslyckades" });
  }
});
