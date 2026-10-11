// Växeln (spec v4 avsnitt 0.1–0.2): Supabase Edge Function bredvid Vault.
//
// Flöde per anrop:
//   1. anroparen måste vara exekveraren (service_role-JWT; gatewayn
//      kontrollerar signaturen, här kontrolleras rollen)
//   2. anropet valideras mot contracts/vaxel/request.schema.json och får
//      inte innehålla en nyckel
//   3. arbetsytan måste vara tillåten (tunn version: bara zeus)
//   4. modell väljs ur zeus_routing (eller arbetsytans lås)
//   5. kostnaden RESERVERAS i zeus_vaxel_log; databasens triggers stoppar
//      budget 0, över budget, isolering, lås, saknat pris, dubblett
//   6. nyckeln läses internt ur Vault (zeus_edge_read_secret)
//   7. leverantören anropas; svarar den inte provas nästa modell i ordningen
//   8. loggraden avslutas med verkliga tokens och kostnad
import { LEVERANTORER } from "./contract.ts";
import {
  actualCostSek, callerRole, containsSecret, errorBody, errorStatus, estimateCostSek, mapDbError,
  type Price, responseBody, type Route, routeOrder, shouldFallBack, type Usage, validateRequest,
  type VaxelRequest, workspaceAllowed,
} from "./core.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANTHROPIC_URL = "https://api.anthropic.com/v1/messages";
const PROVIDER_TIMEOUT_MS = 120_000;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

class DbError extends Error {}

async function db(path: string, init: RequestInit = {}): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
  });
  const text = await res.text();
  if (!res.ok) {
    let message = text;
    try { message = JSON.parse(text).message ?? text; } catch { /* rå text */ }
    throw new DbError(message);
  }
  return text ? JSON.parse(text) : null;
}

async function reserve(row: Record<string, unknown>): Promise<string> {
  const rows = await db("zeus_vaxel_log", {
    method: "POST", headers: { Prefer: "return=representation" }, body: JSON.stringify(row),
  }) as { id: string }[];
  return rows[0].id;
}

async function finish(id: string, fields: Record<string, unknown>): Promise<void> {
  await db(`zeus_vaxel_log?id=eq.${id}`, { method: "PATCH", body: JSON.stringify(fields) });
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, errorBody("ogiltigt_anrop", "bara POST"));
  if (callerRole(req.headers.get("Authorization")) !== "service_role") {
    return json(401, errorBody("obehorig", "bara exekveraren får anropa växeln"));
  }

  let body: unknown;
  try { body = await req.json(); } catch { return json(400, errorBody("ogiltigt_anrop", "anropet är inte JSON")); }
  const problems = validateRequest(body);
  const trace = typeof (body as Record<string, unknown>)?.trace_id === "string"
    ? (body as Record<string, string>).trace_id : null;
  if (problems.length) return json(400, errorBody("ogiltigt_anrop", problems.join("; "), trace));
  const r = body as VaxelRequest;
  if (containsSecret(r.request)) {
    return json(400, errorBody("ogiltigt_anrop", "anropet innehåller något som liknar en nyckel; hemligheter får aldrig skickas i en prompt", trace));
  }
  if (!workspaceAllowed(r.workspace)) {
    return json(403, errorBody("workspace_ej_tillaten", `arbetsytan ${r.workspace} är inte påslagen i växeln än`, trace));
  }

  let anropId: string | null = null;
  try {
    const ws = await db(`zeus_workspaces?slug=eq.${r.workspace}&select=id,status`) as { id: string; status: string }[];
    if (!ws.length) return json(403, errorBody("workspace_ej_tillaten", "okänd arbetsyta", trace));
    const wsId = ws[0].id;
    const routes = await db(`zeus_routing?klass=eq.${encodeURIComponent(r.klass)}&select=ordning,provider,model&order=ordning`) as Route[];
    const locks = await db(`zeus_model_locks?workspace_id=eq.${wsId}&select=klass,provider,model`) as
      { klass: string | null; provider: string; model: string }[];
    const lock = locks.find((l) => l.klass === r.klass) ?? locks.find((l) => l.klass === null) ?? null;
    const order = routeOrder(routes, lock).filter((x) => LEVERANTORER.includes(x.provider));
    if (!order.length) return json(500, errorBody("internt_fel", `ingen modell i routningen för klassen ${r.klass}`, trace));
    const prices = await db(`zeus_model_prices?aktiv=is.true&select=provider,model,sek_per_mtok_in,sek_per_mtok_out`) as Price[];

    let lastError = "leverantören svarade inte";
    for (let i = 0; i < order.length; i++) {
      const route = order[i];
      const price = prices.find((p) => p.provider === route.provider && p.model === route.model);
      if (!price) return json(500, errorBody("internt_fel", `${route.model} saknar pris`, trace));

      // 5. Reservera. Triggern avgör; ett nej blir kontraktets felkod.
      try {
        anropId = await reserve({
          workspace_id: wsId, task_id: r.task_id ?? null, klass: r.klass, provider: route.provider,
          model: route.model, steg: i + 1, kritisk: r.kritisk ?? false,
          kostnad_sek: estimateCostSek(r.request, r.request.max_tokens, price),
          exekverare: r.exekverare, prompt_version: r.prompt_version, trace_id: r.trace_id,
          // Samma nyckel i varje försök: ett misslyckat försök (status fel)
          // räknas inte, så nästa modell kan ta över anropet.
          idempotency_key: r.idempotency_key ?? null,
        });
      } catch (e) {
        const fel = mapDbError(String((e as Error).message));
        return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace));
      }

      // 6. Nyckeln läses internt; den lämnar aldrig funktionen.
      let key: string;
      try {
        key = await db("rpc/zeus_edge_read_secret", {
          method: "POST", body: JSON.stringify({ p_workspace: r.workspace, p_kind: route.provider }),
        }) as string;
      } catch (e) {
        await finish(anropId, { status: "fel", kostnad_sek: 0, fel: "ingen nyckel" });
        return json(409, errorBody("ingen_nyckel", `arbetsytan ${r.workspace} har ingen nyckel för ${route.provider}. Lägg in den på nyckelsidan.`, trace, anropId));
      }

      // 7. Leverantören.
      const started = Date.now();
      let status: number | null = null;
      try {
        const res = await fetch(ANTHROPIC_URL, {
          method: "POST",
          signal: AbortSignal.timeout(PROVIDER_TIMEOUT_MS),
          headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
          body: JSON.stringify({ model: route.model, ...r.request }),
        });
        status = res.status;
        const data = await res.json();
        if (!res.ok) {
          lastError = `${route.model}: HTTP ${res.status} ${data?.error?.type ?? ""}`.trim();
          await finish(anropId, { status: "fel", kostnad_sek: 0, latency_ms: Date.now() - started, fel: lastError });
          if (shouldFallBack(status) && i + 1 < order.length) continue;
          return json(502, errorBody("leverantor_fel", lastError, trace, anropId));
        }
        // 8. Avsluta loggraden med verklig kostnad.
        const usage = (data.usage ?? { input_tokens: 0, output_tokens: 0 }) as Usage;
        const cost = actualCostSek(usage, price);
        await finish(anropId, {
          status: "klar", kostnad_sek: cost, latency_ms: Date.now() - started,
          tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
          tokens_out: usage.output_tokens ?? 0,
        });
        return json(200, responseBody({
          anrop_id: anropId, req: r, provider: route.provider, model: route.model, steg: i + 1,
          content: data.content ?? [], stop_reason: data.stop_reason ?? null, usage, kostnad_sek: cost,
        }));
      } catch (e) {
        lastError = `${route.model}: ${(e as Error).name}`;
        await finish(anropId, { status: "fel", kostnad_sek: 0, latency_ms: Date.now() - started, fel: lastError });
        if (shouldFallBack(status) && i + 1 < order.length) continue;
        return json(502, errorBody("leverantor_fel", lastError, trace, anropId));
      }
    }
    return json(502, errorBody("leverantor_fel", lastError, trace, anropId));
  } catch (e) {
    const fel = e instanceof DbError ? mapDbError(e.message) : "internt_fel";
    return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace, anropId));
  }
});
