const REPOSITORY = "Carneteg/Project-Zeus";
const EVENT_TYPE = "zeus-work-available";
const GITHUB_API = `https://api.github.com/repos/${REPOSITORY}/dispatches`;
const SUPABASE_ORIGIN = "https://zxxxmxrhvhxpvgqebqhb.supabase.co";
const UTC_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

type Config = { url: string; serviceKey: string; githubToken: string };
type Send = (input: RequestInfo | URL, init?: RequestInit) => Promise<Response>;
type Reservation = {
  schema: 1;
  wake_id: string;
  queue: "agent_tasks";
  not_before: string;
  expires_at: string;
};

const UUID4 = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

async function sameSecret(left: string | null, right: string): Promise<boolean> {
  if (!left || !right) return false;
  const encode = new TextEncoder();
  const [a, b] = await Promise.all([
    crypto.subtle.digest("SHA-256", encode.encode(left)),
    crypto.subtle.digest("SHA-256", encode.encode(right)),
  ]);
  const aa = new Uint8Array(a), bb = new Uint8Array(b);
  let different = aa.length ^ bb.length;
  for (let i = 0; i < aa.length; i++) different |= aa[i] ^ bb[i];
  return different === 0;
}

async function callerAdmitted(req: Request, serviceKey: string): Promise<boolean> {
  return sameSecret(req.headers.get("apikey"), serviceKey);
}

function reservation(value: unknown, now: Date): Reservation | null {
  const row = Array.isArray(value) && value.length === 1 ? value[0] : value;
  if (!row || typeof row !== "object" || Array.isArray(row)) return null;
  const r = row as Record<string, unknown>;
  if (Object.keys(r).sort().join(",") !== "expires_at,not_before,queue,schema,wake_id") return null;
  if (r.schema !== 1 || r.queue !== "agent_tasks" || typeof r.wake_id !== "string" || !UUID4.test(r.wake_id)) return null;
  if (typeof r.not_before !== "string" || typeof r.expires_at !== "string") return null;
  if (!UTC_TIMESTAMP.test(r.not_before) || !UTC_TIMESTAMP.test(r.expires_at)) return null;
  const start = Date.parse(r.not_before), end = Date.parse(r.expires_at), current = now.getTime();
  if (!Number.isFinite(start) || !Number.isFinite(end) ||
      new Date(start).toISOString() !== r.not_before || new Date(end).toISOString() !== r.expires_at ||
      end <= start || start > current + 60_000 || end <= current || end - start > 600_000) return null;
  return r as unknown as Reservation;
}

export function createHandler(config: Config, send: Send = fetch, clock: () => Date = () => new Date()) {
  async function rpc(name: string, body: Record<string, unknown>): Promise<unknown> {
    const response = await send(`${config.url}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        apikey: config.serviceKey,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(12_000),
    });
    if (!response.ok) throw new Error("database request failed");
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  }

  async function park(wakeId: string, outcome: "avvisad" | "oklar", httpStatus: number | null): Promise<void> {
    const name = outcome === "avvisad" ? "zeus_moln_wake_avvisad" : "zeus_moln_wake_oklar";
    try { await rpc(name, { p_wake_id: wakeId, p_http_status: httpStatus }); } catch { /* Reservation stays reconcilable. */ }
  }

  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { status: "fel", fel: "bara_post" });
    if (!(await callerAdmitted(req, config.serviceKey))) {
      return json(401, { status: "fel", fel: "obehorig" });
    }
    if (config.url !== SUPABASE_ORIGIN || !config.serviceKey || !config.githubToken) {
      return json(503, { status: "blockerad", fel: "konfiguration_saknas" });
    }
    let body: unknown;
    try { body = await req.json(); } catch { return json(400, { status: "fel", fel: "ogiltigt_anrop" }); }
    if (!body || typeof body !== "object" || Array.isArray(body) || Object.keys(body).length !== 1 ||
        (body as Record<string, unknown>).schema !== 1) {
      return json(400, { status: "fel", fel: "ogiltigt_anrop" });
    }

    let raw: unknown;
    try { raw = await rpc("zeus_moln_wake_reservera", { p_schema: 1 }); }
    catch { return json(503, { status: "blockerad", fel: "reservation_misslyckades" }); }
    if (raw === null || (Array.isArray(raw) && raw.length === 0)) return new Response(null, { status: 204 });
    const wake = reservation(raw, clock());
    if (!wake) return json(503, { status: "blockerad", fel: "ogiltig_reservation" });

    let response: Response;
    try {
      response = await send(GITHUB_API, {
        method: "POST",
        headers: {
          Accept: "application/vnd.github+json",
          Authorization: `Bearer ${config.githubToken}`,
          "Content-Type": "application/json",
          "User-Agent": "project-zeus-wake/1",
          "X-GitHub-Api-Version": "2022-11-28",
        },
        body: JSON.stringify({ event_type: EVENT_TYPE, client_payload: wake }),
        signal: AbortSignal.timeout(12_000),
      });
    } catch {
      await park(wake.wake_id, "oklar", null);
      return json(503, { status: "oklar", fel: "dispatch_utfall_oklart" });
    }
    if (response.status !== 204) {
      const uncertain = response.status >= 500;
      await park(wake.wake_id, uncertain ? "oklar" : "avvisad", response.status);
      return json(uncertain ? 503 : 502, {
        status: uncertain ? "oklar" : "avvisad",
        fel: uncertain ? "dispatch_utfall_oklart" : "dispatch_avvisad",
        http_status: response.status,
      });
    }
    try {
      const acknowledged = await rpc("zeus_moln_wake_kvittera", { p_wake_id: wake.wake_id });
      if (acknowledged !== true) throw new Error("acknowledgement rejected");
    }
    catch {
      await park(wake.wake_id, "oklar", 204);
      return json(503, { status: "oklar", fel: "kvittens_misslyckades" });
    }
    return json(202, { status: "skickad", wake_id: wake.wake_id });
  };
}

export const wakeContract = { repository: REPOSITORY, eventType: EVENT_TYPE, supabaseOrigin: SUPABASE_ORIGIN } as const;
