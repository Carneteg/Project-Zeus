// Marknadsdata via Glasser (117, pilot). INTE DRIFTSATT: driftsätts först
// efter Tobias beslut, och köper ingenting förrän marknadsdata.tak_sek_per_dygn
// är över 0 och en Glasser-nyckel är sparad.
//
// Flöde per köp:
//   1. bara exekveraren (service_role); anropet valideras
//   2. nödstoppet stoppar; nyckeln läses internt och lämnar aldrig funktionen
//   3. inspektionen (gratis) ger pris och körsätt; bara synkrona endpoints och
//      bara med ett känt tak
//   4. maxpriset i kronor RESERVERAS i zeus_marknadsdata_kop; databasen
//      avgör (dygnstak, tak per anrop, nödstopp, arbetsyta)
//   5. köpet görs med idempotensnyckel (samma nyckel ger samma köp)
//   6. den verkliga kostnaden avräknas; källa och tid sparas, svaret sparas
//      inte utan går bara tillbaka till anroparen
import { callerRole, GLASSER_API, type Kop, maxChargeMicro, microToSek, usdMicro, validateRequest } from "./core.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function db(path: string, init: RequestInit = {}): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    signal: AbortSignal.timeout(12_000),
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  const text = await res.text();
  if (!res.ok) {
    let m = text;
    try { m = JSON.parse(text).message ?? text; } catch { /* rå text */ }
    throw new Error(m);
  }
  return text ? JSON.parse(text) : null;
}

const fel = (status: number, kod: string, meddelande: string) => json(status, { fel: kod, meddelande: meddelande.slice(0, 300) });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return fel(405, "ogiltigt_anrop", "bara POST");
  if (callerRole(req.headers.get("Authorization")) !== "service_role") return fel(401, "obehorig", "bara exekveraren får köpa data");
  let body: unknown;
  try { body = await req.json(); } catch { return fel(400, "ogiltigt_anrop", "anropet är inte JSON"); }
  const problem = validateRequest(body);
  if (problem.length) return fel(400, "ogiltigt_anrop", problem.join("; "));
  const k = body as Kop;

  try {
    const rows = await db("zeus_installningar?select=nyckel,varde") as { nyckel: string; varde: unknown }[];
    const s = Object.fromEntries(rows.map((r) => [r.nyckel, r.varde]));
    if (s["nodstopp"] === true) return fel(503, "nodstopp", "nödstoppet är på i Kommandobryggan");
    if (!(Number(s["marknadsdata.tak_sek_per_dygn"]) > 0)) return fel(403, "stangt", "marknadsdata.tak_sek_per_dygn är 0; inga köp");
    const krPerUsd = Number(s["marknadsdata.kr_per_usd"]) || 11;
    const ws = await db(`zeus_workspaces?slug=eq.${encodeURIComponent(k.workspace)}&select=id`) as { id: string }[];
    if (!ws.length) return fel(403, "okand_arbetsyta", "okänd arbetsyta");

    let key: string;
    try {
      key = await db("rpc/zeus_edge_read_secret", { method: "POST", body: JSON.stringify({ p_workspace: k.workspace, p_kind: "glasser" }) }) as string;
    } catch {
      return fel(409, "ingen_nyckel", "arbetsytan saknar Glasser-nyckel");
    }
    const auth = { Authorization: `Bearer ${key}`, "content-type": "application/json" };

    // 3. Inspektionen är gratis och ger pris och körsätt.
    const ins = await fetch(`${GLASSER_API}/v1/endpoints/inspect`, {
      method: "POST", headers: auth, signal: AbortSignal.timeout(15_000),
      body: JSON.stringify({ provider: k.provider, endpoint: k.endpoint, endpoint_version: k.endpoint_version ?? null }),
    });
    const info = await ins.json().catch(() => ({})) as Record<string, unknown>;
    if (!ins.ok) return fel(502, "inspektion_misslyckades", `Glasser svarade ${ins.status} på inspektionen`);
    if (info.run_mode !== "sync") return fel(422, "inte_synkron", "piloten köper bara från synkrona endpoints");
    const maxMicro = maxChargeMicro(info.price);
    if (maxMicro === null) return fel(422, "okant_tak", "inspektionen gav inget tak för priset; inget köps");
    const maxSek = Math.max(microToSek(maxMicro, krPerUsd), 0.0001);

    // 4. Reservera. Databasen avgör; samma idempotensnyckel ger samma köp.
    let kopId: string;
    try {
      const r = await db("zeus_marknadsdata_kop", {
        method: "POST", headers: { Prefer: "return=representation" },
        body: JSON.stringify({ workspace_id: ws[0].id, task_id: k.task_id ?? null, endpoint: `${k.provider}${k.endpoint}`.slice(0, 200),
                               status: "reserverad", max_sek: maxSek, idempotency_key: k.idempotency_key }),
      }) as { id: string }[];
      kopId = r[0].id;
    } catch (e) {
      const m = String((e as Error).message);
      if (/duplicate key/.test(m)) return fel(409, "redan_kopt", "köpet med den idempotensnyckeln finns redan");
      return fel(402, "marknadsdata_sparr", m);
    }

    // 5. Köpet.
    const timeout = Math.min(Number(info.timeout_ms) > 0 ? Number(info.timeout_ms) + 5_000 : 60_000, 120_000);
    let res: Response;
    try {
      res = await fetch(`${GLASSER_API}/v1/runs`, {
        method: "POST", headers: { ...auth, "Idempotency-Key": k.idempotency_key }, signal: AbortSignal.timeout(timeout),
        body: JSON.stringify({ provider: k.provider, endpoint: k.endpoint, endpoint_version: k.endpoint_version ?? null,
                               input: k.input ?? {}, task_id: k.task_id ?? null }),
      });
    } catch (e) {
      // Okänt om Glasser tog betalt: reservationen bokförs som kostnad.
      await db(`zeus_marknadsdata_kop?id=eq.${kopId}`, { method: "PATCH",
        body: JSON.stringify({ status: "fel", kostnad_sek: maxSek, fel: `inget svar (${(e as Error).name}); reservationen bokförd` }) });
      return fel(504, "inget_svar", "Glasser svarade inte; reservationen är bokförd som kostnad");
    }
    const run = await res.json().catch(() => ({})) as Record<string, unknown>;
    if (!res.ok) {
      // Avvisat före körning (saldo, behörighet, validering): ingen körning, ingen kostnad.
      const kod = String((run.error as Record<string, unknown> | undefined)?.code ?? res.status);
      await db(`zeus_marknadsdata_kop?id=eq.${kopId}`, { method: "PATCH",
        body: JSON.stringify({ status: "fel", kostnad_sek: 0, fel: `Glasser ${res.status} ${kod}`.slice(0, 200) }) });
      return fel(res.status === 402 ? 402 : 502, kod, `Glasser avvisade köpet (${res.status})`);
    }
    if (res.status === 202) {
      await db(`zeus_marknadsdata_kop?id=eq.${kopId}`, { method: "PATCH",
        body: JSON.stringify({ status: "fel", kostnad_sek: maxSek, run_id: run.id ?? null, kalla_url: run.run_url ?? null,
                               fel: "körningen blev asynkron; reservationen bokförd tills den stäms av" }) });
      return fel(502, "asynkron", "körningen blev asynkron; stäm av i Glasser Workspace");
    }

    // 6. Avräkna verklig kostnad. Svaret sparas inte.
    const charge = usdMicro(run.charge_usd);
    const kostnad = charge === null ? maxSek : microToSek(charge, krPerUsd);
    const klar = run.status === "COMPLETED";
    await db(`zeus_marknadsdata_kop?id=eq.${kopId}`, { method: "PATCH",
      body: JSON.stringify({ status: klar ? "klar" : "fel", kostnad_sek: kostnad, charge_usd: run.charge_usd ?? null,
                             run_id: run.id ?? null, kalla_url: run.run_url ?? null,
                             fel: klar ? null : String(run.status ?? "okänd status").slice(0, 200) }) });
    return json(200, { kop_id: kopId, status: run.status, kostnad_sek: kostnad, max_sek: maxSek,
                       kalla_url: run.run_url ?? null, provider_response: run.provider_response ?? null, output: run.output ?? null });
  } catch (e) {
    return fel(500, "internt_fel", String((e as Error).message));
  }
});
