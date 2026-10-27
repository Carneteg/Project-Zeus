// Växeln (spec v4 avsnitt 0.1–0.2, 0.8–0.10): Supabase Edge Function bredvid Vault.
// Deploykrav: verify_jwt=false (--no-verify-jwt), eftersom sb_secret inte är en JWT.
// Funktionen gör i stället en exakt servernyckeljämförelse innan kroppen behandlas.
//
// Flöde per anrop:
//   1. anroparen måste vara exekveraren med exakt registrerad servernyckel
//   2. anropet valideras mot contracts/vaxel/request.schema.json och får
//      inte innehålla en nyckel
//   3. inställningarna läses ur databasen (0.10): nödstopp, arbetsytans
//      växel och tillåtna leverantörer, klassens token-tak, trösklar
//   4. modellerna tas ur zeus_routing (eller arbetsytans lås som inte gått
//      ut), billigast först; topp vid kritisk uppgift eller efter
//      underkännanden (0.8, 0.9)
//   5. en modell som inte är tillåten, saknar kod, pris eller nyckel, eller
//      vars nyckel nyss saknade krediter eller avvisades (vilotid
//      vaxel.otillganglig_minuter), hoppas över och loggas (status hoppad,
//      0 kr). Ordningen i 4 ändras inte: nästa tillgängliga tar över.
//   6. kostnaden RESERVERAS i zeus_vaxel_log; databasens triggers stoppar
//      budget 0, över budget, isolering, lås, otillåten leverantör, dubblett
//   7. leverantören anropas (Anthropics format, eller OpenAI-format för
//      Mistral och Gemini via Vertex AI i EU, översatt fram och tillbaka);
//      svarar den inte, saknar krediter eller avvisar nyckeln prövas nästa
//      modell; de två sista sätter nyckelns status (zeus_edge_report_check)
//   8. loggraden avslutas med verkliga tokens och kostnad
import {
  actualCostSek, budgetSkip, cacheFields, callerRole, containsSecret, errorBody, errorStatus, estimateCostSek, fromOpenAIChat, type Lock,
  keySkipReason, mapDbError, type Nyckelstatus, normalizeProviderUsage, openAIUrl, planEscalation, type Price, providerUnavailable, responseBody, type Route,
  serviceRoleCaller, settingInt, shouldFallBack, skipReason,
  GOVERNANCE_SHA256, GOVERNANCE_VERSION, governanceFlag, injectGovernance, type Skipped, toOpenAIChat, type Usage, useTopp, validateRequest, type VaxelRequest,
} from "./core.ts";
import { OPENAI_FORMAT } from "./contract.ts";
import { AVAILABILITY_SETTING, AVAILABILITY_SNAPSHOT_RPC, availabilityMode, freshPriceSnapshot, policyFingerprint, providerAvailability, routeAttestation, verifiedReceipt } from "./availability.ts";
import { parseServiceAccount, VERTEX, vertexModel, vertexRegion, vertexToken, vertexUrl } from "../_shared/vertex.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SECRET_KEYS = Deno.env.get("SUPABASE_SECRET_KEYS") ?? null;
const ANTHROPIC_URL = "https://api.anthropic.com/v1/messages";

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

async function insertLog(row: Record<string, unknown>): Promise<string> {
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
  if (!serviceRoleCaller(
    req.headers.get("Authorization"),
    req.headers.get("apikey"),
    SECRET_KEYS,
    SERVICE_KEY,
  )) {
    return json(401, errorBody("obehorig", "bara exekveraren får anropa växeln"));
  }

  let body: unknown;
  try { body = await req.json(); } catch { return json(400, errorBody("ogiltigt_anrop", "anropet är inte JSON")); }
  const problems = validateRequest(body);
  const trace = typeof (body as Record<string, unknown>)?.trace_id === "string"
    ? (body as Record<string, string>).trace_id : null;
  if (problems.length) return json(400, errorBody("ogiltigt_anrop", problems.join("; "), trace));
  const incoming = body as VaxelRequest;
  if (containsSecret(incoming.request)) {
    return json(400, errorBody("ogiltigt_anrop", "anropet innehåller något som liknar en nyckel; hemligheter får aldrig skickas i en prompt", trace));
  }
  const r = injectGovernance(incoming);

  let anropId: string | null = null;
  const hoppade: Skipped[] = [];
  try {
    // 3. Inställningarna gäller ur databasen; koden har bara standardvärden.
    const rows = await db("zeus_installningar?select=nyckel,varde") as { nyckel: string; varde: unknown }[];
    const settings = Object.fromEntries(rows.map((x) => [x.nyckel, x.varde]));
    if (settings["nodstopp"] === true) {
      return json(503, errorBody("nodstopp", "nödstoppet är på i Kommandobryggan", trace));
    }
    const ws = await db(`zeus_workspaces?slug=eq.${encodeURIComponent(r.workspace)}&select=id,status,vaxel_pa,tillatna_leverantorer`) as
      { id: string; status: string; vaxel_pa: boolean; tillatna_leverantorer: string[] }[];
    if (!ws.length) return json(403, errorBody("workspace_ej_tillaten", "okänd arbetsyta", trace));
    if (!ws[0].vaxel_pa) {
      return json(403, errorBody("workspace_ej_tillaten", `växeln är inte påslagen för arbetsytan ${r.workspace} (Kommandobryggan)`, trace));
    }
    if (ws[0].status !== "aktiv") {
      return json(403, errorBody("workspace_ej_tillaten", `arbetsytan ${r.workspace} är ${ws[0].status}`, trace));
    }
    const wsId = ws[0].id;
    const klass = await db(`zeus_klasser?klass=eq.${encodeURIComponent(r.klass)}&select=max_tokens_tak,aktiv`) as
      { max_tokens_tak: number; aktiv: boolean }[];
    if (!klass.length || !klass[0].aktiv) return json(400, errorBody("ogiltigt_anrop", `klassen ${r.klass} är avstängd`, trace));
    if (r.request.max_tokens > klass[0].max_tokens_tak) {
      return json(400, errorBody("ogiltigt_anrop", `max_tokens ${r.request.max_tokens} är över klassens tak ${klass[0].max_tokens_tak}`, trace));
    }

    // 4. Modellerna i ordning.
    const topp = useTopp(r, settingInt(settings, "kaskad.underkannanden_fore_topp", 2));
    const routing = (klass: string) =>
      db(`zeus_routing?klass=eq.${encodeURIComponent(klass)}&select=ordning,provider,model,verktyg&order=ordning`) as Promise<Route[]>;
    const routes = await routing(r.klass);
    const toppRoutes = topp ? await routing("topp") : [];
    const now = encodeURIComponent(new Date().toISOString());
    const locks = await db(`zeus_model_locks?workspace_id=eq.${wsId}&giltig_till=gt.${now}&select=klass,provider,model`) as
      (Lock & { klass: string | null })[];
    const lock = locks.find((l) => l.klass === r.klass) ?? locks.find((l) => l.klass === null) ?? null;
    const order = planEscalation(toppRoutes, routes, lock, r.underkannanden ?? 0, topp);
    if (!order.length) return json(500, errorBody("internt_fel", `ingen modell i routningen för klassen ${r.klass}`, trace));
    const prices = await db("zeus_model_prices_idag?select=*") as Price[];
    const active = (await db("zeus_providers?aktiv=is.true&select=id") as { id: string }[]).map((p) => p.id);
    // Tobias 2026-10-18: bara leverantörer som är tillgängliga. Den nyaste
    // aktiva nyckeln per slag är den växeln läser (zeus_edge_read_secret).
    // Går statusen inte att läsa prövas leverantörerna som förut.
    let nycklar: Nyckelstatus[] = [];
    try {
      nycklar = await db(`zeus_secrets?workspace_id=eq.${wsId}&aktiv=is.true&select=id,kind,status,senast_kontrollerad&order=nyckel_satt_den.desc`) as
        Nyckelstatus[];
    } catch { nycklar = []; }
    const nyckel = new Map<string, Nyckelstatus>();
    for (const k of nycklar) if (!nyckel.has(k.kind)) nyckel.set(k.kind, k);
    const viloMinuter = settingInt(settings, "vaxel.otillganglig_minuter", 60);
    const maxForsok = settingInt(settings, "vaxel.max_forsok", 2);
    const timeoutMs = settingInt(settings, "vaxel.timeout_s", 120) * 1000;

    const base = { workspace_id: wsId, task_id: r.task_id ?? null, klass: r.klass, kritisk: r.kritisk ?? false, topp,
                   exekverare: r.exekverare, prompt_version: r.prompt_version, trace_id: r.trace_id,
                   styrkontrakt_version: GOVERNANCE_VERSION, styrkontrakt_sha256: GOVERNANCE_SHA256 };
    const skip = async (route: Route, steg: number, orsak: string) => {
      hoppade.push({ provider: route.provider, model: route.model, orsak });
      await insertLog({ ...base, provider: route.provider, model: route.model, steg, status: "hoppad", kostnad_sek: 0, fel: orsak });
    };

    let lastError = "leverantören svarade inte";
    let forsok = 0;
    for (let i = 0; i < order.length && forsok < maxForsok; i++) {
      const route = order[i];
      const steg = Math.min(i + 1, 10);
      const price = prices.find((p) => p.provider === route.provider && p.model === route.model);
      const reason = skipReason(route, ws[0].tillatna_leverantorer, active, price);
      if (reason) { await skip(route, steg, reason); continue; }
      // Policy v1 is opt-in until attestations and activation are installed
      // atomically. Neither a catalog flag nor a saved key is a live receipt.
      const availability = settings[AVAILABILITY_SETTING];
      const mode = availabilityMode(availability);
      const decision = policyFingerprint(availability);
      if (mode === "invalid") { await skip(route, steg, "ogiltig tillgänglighetspolicy"); continue; }
      if (mode === "enforce") {
        const attestation = routeAttestation(availability, r.workspace, route);
        if (!attestation) { await skip(route, steg, "modellen saknar versionsbundet livekvitto"); continue; }
        if (!freshPriceSnapshot(attestation.price_snapshot, price!, new Date())) {
          await skip(route, steg, "modellen saknar aktuell verifierad prissnapshot"); continue;
        }
        let receipt: unknown;
        try {
          const receipts = await db(`zeus_vaxel_log?id=eq.${attestation.receipt_id}&workspace_id=eq.${wsId}&select=id,workspace_id,provider,model,status,tokens_in,tokens_out,kostnad_sek,fel,created_at`) as unknown[];
          receipt = receipts.length === 1 ? receipts[0] : null;
        } catch { receipt = null; }
        if (!providerAvailability(route.provider, verifiedReceipt(receipt, attestation, wsId, new Date()), true).callable) {
          await skip(route, steg, "modellens livekvitto kunde inte verifieras"); continue;
        }
      }
      // Policy and current price must come from ONE server-side database
      // snapshot. Separate GETs cannot establish a coherent decision epoch.
      // Enforced mode stops if the future service_role-only RPC is absent.
      const currentDecision = async (): Promise<boolean> => {
        if (mode !== "enforce") return true;
        try {
          const snapshot = await db(`rpc/${AVAILABILITY_SNAPSHOT_RPC}`, {
            method: "POST", body: JSON.stringify({ p_workspace: r.workspace, p_provider: route.provider, p_model: route.model }),
          }) as { contract_version?: unknown; workspace?: unknown; provider?: unknown; model?: unknown; policy?: unknown; prices?: unknown } | null;
          if (!snapshot || snapshot.contract_version !== 1 || snapshot.workspace !== r.workspace ||
              snapshot.provider !== route.provider || snapshot.model !== route.model || decision === null ||
              policyFingerprint(snapshot.policy) !== decision || !Array.isArray(snapshot.prices) || snapshot.prices.length !== 1) return false;
          const current = routeAttestation(snapshot.policy, r.workspace, route);
          const now = new Date();
          return current !== null && freshPriceSnapshot(current.price_snapshot, snapshot.prices[0] as Price, now) &&
            freshPriceSnapshot(current.price_snapshot, price!, now);
        } catch { return false; }
      };
      const nyckelOrsak = keySkipReason(nyckel.get(route.provider), new Date(), viloMinuter);
      if (nyckelOrsak) { await skip(route, steg, nyckelOrsak); continue; }

      // Leverantörer i OpenAI-format: översätt innan nyckeln läses, så att
      // ett anrop som inte går att översätta hoppar över modellen.
      // Gemini via Vertex AI går i samma format, men bara till en EU-region.
      const vertex = VERTEX.includes(route.provider);
      const openai = OPENAI_FORMAT.includes(route.provider) || vertex;
      let url = ANTHROPIC_URL;
      let payload: Record<string, unknown> = { model: route.model, ...r.request };
      const region = vertex ? vertexRegion(settings) : null;
      if (openai) {
        const t = toOpenAIChat(r.request, vertex ? vertexModel(route.model) : route.model);
        if ("orsak" in t) { await skip(route, steg, t.orsak); continue; }
        if (vertex) {
          if (!region) { await skip(route, steg, "leverantor.gemini_vertex_eu.region är inte en EU-region"); continue; }
        } else {
          const u = openAIUrl(route.provider, settings);
          if (!u) { await skip(route, steg, `leverantor.${route.provider}.bas_url är inte en https-adress`); continue; }
          url = u;
        }
        payload = t.body;
      }

      // Nyckeln läses internt; den lämnar aldrig funktionen. Saknas den
      // hoppas modellen över (0.8).
      if (!await currentDecision()) {
        await skip(route, steg, "tillgänglighetsbeslutet återkallades eller löpte ut före nyckelläsning"); continue;
      }
      let key: string;
      try {
        key = await db("rpc/zeus_edge_read_secret", {
          method: "POST", body: JSON.stringify({ p_workspace: r.workspace, p_kind: route.provider }),
        }) as string;
      } catch {
        await skip(route, steg, `arbetsytan saknar nyckel för ${route.provider}`);
        continue;
      }

      // Vertex: servicekontot byts mot en åtkomsttoken innan något reserveras,
      // så att en nekad inloggning hoppar över modellen för 0 kr.
      if (vertex) {
        const sa = parseServiceAccount(key);
        if ("orsak" in sa) { await skip(route, steg, sa.orsak); continue; }
        if (!await currentDecision()) {
          await skip(route, steg, "tillgänglighetsbeslutet återkallades eller löpte ut före OAuth"); continue;
        }
        try {
          key = await vertexToken(sa);
        } catch (e) {
          await skip(route, steg, String((e as Error).message).slice(0, 200));
          continue;
        }
        url = vertexUrl(region!, sa.project_id);
      }

      // 6. Reservera. Triggern avgör; ett nej blir kontraktets felkod.
      if (!await currentDecision()) {
        await skip(route, steg, "tillgänglighetsbeslutet återkallades eller löpte ut före reservation"); continue;
      }
      try {
        anropId = await insertLog({
          ...base, provider: route.provider, model: route.model, steg,
          kostnad_sek: estimateCostSek(r.request, r.request.max_tokens, price!),
          // Samma nyckel i varje försök: ett misslyckat försök (status fel)
          // räknas inte, så nästa modell kan ta över anropet.
          idempotency_key: r.idempotency_key ?? null,
        });
      } catch (e) {
        const fel = mapDbError(String((e as Error).message));
        const orsak = budgetSkip(fel, route);
        if (orsak) { await skip(route, steg, orsak); continue; }
        return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace, null, hoppade));
      }

      // 7. Leverantören.
      if (!await currentDecision()) {
        // The provider has definitely not been called. Only a confirmed finish
        // may release this unsent reservation; failure leaves it fail-closed.
        try {
          await finish(anropId, { status: "fel", kostnad_sek: 0, fel: "availability_stopped_before_transport" });
        } catch {
          return json(500, errorBody("internt_fel", "den osända reservationen kunde inte avslutas", trace, anropId, hoppade));
        }
        return json(409, errorBody("ingen_modell", "tillgänglighetsbeslutet återkallades eller löpte ut före transport", trace, anropId, hoppade));
      }
      forsok++;
      const started = Date.now();
      let status: number | null = null;
      let phase = "transport";
      try {
        const res = await fetch(url, {
          method: "POST",
          signal: AbortSignal.timeout(timeoutMs),
          headers: openai
            ? { Authorization: `Bearer ${key}`, "content-type": "application/json" }
            : { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
          body: JSON.stringify(payload),
        });
        status = res.status;
        phase = "response";
        const data = await res.json();
        if (!res.ok) {
          lastError = `${route.model}: HTTP ${res.status} ${data?.error?.type ?? data?.type ?? ""}`.trim();
          phase = "accounting";
          await finish(anropId, { status: "fel", kostnad_sek: 0, latency_ms: Date.now() - started, fel: lastError });
          // Slut på krediter eller avvisad nyckel: nyckelns status sätts, så att
          // resten av anropet och kommande anrop hoppar över leverantören.
          const otillganglig = providerUnavailable(status, data);
          const k = nyckel.get(route.provider);
          if (otillganglig && k) {
            nyckel.set(route.provider, { ...k, status: otillganglig, senast_kontrollerad: new Date().toISOString() });
            try {
              await db("rpc/zeus_edge_report_check", {
                method: "POST",
                body: JSON.stringify({ p_secret_id: k.id, p_status: otillganglig, p_detalj: `växeln: ${lastError}` }),
              });
            } catch { /* statusen är en hjälp; anropet fortsätter ändå */ }
          }
          if (shouldFallBack(status, data)) continue;
          return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
        }
        // 8. Avsluta loggraden med verklig kostnad.
        const rawUsage = data.usage;
        const token = (v: unknown) =>
          typeof v === "number" && Number.isSafeInteger(v) && v >= 0;
        const raw = rawUsage && typeof rawUsage === "object"
          ? rawUsage as Record<string, unknown> : null;
        const requiredUsage = openai ? ["prompt_tokens", "completion_tokens"] : ["input_tokens", "output_tokens"];
        if (!raw || requiredUsage.some((k) => !token(raw[k]))) {
          throw new Error("usage_missing");
        }
        if (openai) {
          const details = raw.prompt_tokens_details;
          const cached = details === undefined
            ? 0
            : details && typeof details === "object"
            ? ((details as Record<string, unknown>).cached_tokens ?? 0)
            : null;
          if (!token(cached) || (cached as number) > (raw.prompt_tokens as number)) {
            throw new Error("usage_missing");
          }
        } else {
          for (const k of ["cache_read_input_tokens", "cache_creation_input_tokens"]) {
            if (raw[k] !== undefined && !token(raw[k])) throw new Error("usage_missing");
          }
        }
        const svar = openai ? fromOpenAIChat(data)
          : { content: data.content ?? [], stop_reason: data.stop_reason ?? null,
              usage: raw as Usage };
        // Nuvarande HTTP-adaptrar rapporterar per anrop. Stateful adapters får
        // inte läggas till utan att välja kumulativt läge och binda en verifierad
        // sessionscheckpoint; annars kan återupptagning dubbel- eller underbokföras.
        const normalized = normalizeProviderUsage(svar.usage, "per_call");
        if (!normalized.ok) throw new Error(normalized.error);
        const usage = normalized.usage;
        const cost = actualCostSek(usage, price!);
        if (!Number.isFinite(cost) || cost < 0) throw new Error("cost_invalid");
        phase = "accounting";
        const flag = governanceFlag(svar.content);
        if (flag) {
          const escalation = `governance_escalation: ${flag}`;
          await finish(anropId, {
            status: "fel", kostnad_sek: cost, latency_ms: Date.now() - started,
            tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
            tokens_out: usage.output_tokens ?? 0,
            fel: escalation.slice(0, 500),
            ...cacheFields(usage),
          });
          return json(409, errorBody("internt_fel", escalation, trace, anropId, hoppade));
        }
        await finish(anropId, {
          status: "klar", kostnad_sek: cost, latency_ms: Date.now() - started,
          tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
          tokens_out: usage.output_tokens ?? 0,
          ...cacheFields(usage),
        });
        return json(200, responseBody({
          anrop_id: anropId, req: r, provider: route.provider, model: route.model, steg, topp: route.topp === true,
          content: svar.content, stop_reason: svar.stop_reason, usage, kostnad_sek: cost, hoppade,
        }));
      } catch (e) {
        // The provider may already have billed this request. Preserve the
        // reservation and never retry a different model on uncertain usage.
        // Do not expose raw exceptions: they may contain credentials or prompts.
        const accounting = phase === "accounting";
        lastError = `${route.model}: ${accounting ? "bokforing_misslyckades" : "leverantorssvar_osakert"}; reservation behålls; HTTP ${status ?? "okänd"}`;
        try {
          await finish(anropId, { latency_ms: Date.now() - started, fel: lastError });
        } catch { /* Original reservation remains durable even if metadata fails. */ }
        return json(accounting ? 500 : 502, errorBody(accounting ? "internt_fel" : "leverantor_fel", lastError, trace, anropId, hoppade));
      }
    }
    if (forsok === 0) {
      return json(409, errorBody("ingen_modell", `ingen modell i klassen ${r.klass} är tillgänglig för arbetsytan ${r.workspace}`, trace, null, hoppade));
    }
    return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
  } catch (e) {
    const fel = e instanceof DbError ? mapDbError(e.message) : "internt_fel";
    return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace, anropId, hoppade));
  }
});


