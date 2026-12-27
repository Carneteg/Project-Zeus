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
//   4. behöriga kandidater tas ur zeus_routing och jämförs på färsk verifierad
//      rollförmåga, godkänd kvalitet, förväntad kostnad och belastning; ordning
//      ger ingen förtur. Explicit lås och klassens kompatibilitetskrav består.
//   5. en modell som inte är tillåten, saknar kod, pris eller nyckel, eller
//      vars nyckel nyss saknade krediter eller avvisades (vilotid
//      vaxel.otillganglig_minuter), hoppas över och loggas (status hoppad,
//      0 kr). Urvalsskäl sparas före reservation; ett senare försök får ett eget valkvitto.
//   6. kostnaden RESERVERAS i zeus_vaxel_log; databasens triggers stoppar
//      budget 0, över budget, isolering, lås, otillåten leverantör, dubblett
//   7. leverantören anropas (Anthropics format, eller OpenAI-format för
//      OpenAI, Gemini via AI Studio, Mistral, Moonshot, DeepSeek, MiMo och
//      Gemini via Vertex AI i EU, översatt fram och tillbaka; OpenAI-modeller
//      som kräver verktyg via Responses API går till /v1/responses);
//      svarar den inte, saknar krediter eller avvisar nyckeln prövas nästa
//      modell; de två sista sätter nyckelns status (zeus_edge_report_check)
//   8. loggraden avslutas med verkliga tokens och kostnad
//
// Klassen research (C1 §7.2d, 146) är webbsökning i lärandeloopen: exakt
// verktyget web_search_20250305, bara Anthropic, ett enda HTTP-anrop utan
// reserv eller fortsättning. Databasen räknar reservationen (värsta fallet) och
// sparar prisvärdena; avräkningen använder dem. Ett svar utan tolkbar usage,
// ett transportfel eller 5xx blir osaker: reservationen ligger kvar tills
// ägaren stämt av (zeus_vaxel_avstam).
//
// Klassen las-stor (223, lucka 3) läser stor kontext: bara Vertex AI i EU, ingen
// reserv, ingen topp och inget lås utanför EU. Ett sammanfatta-anrop vars
// uppskattade inmatning är minst vaxel.stor_kontext_tokens flyttas hit före
// routningen; svaret och loggraderna har då klassen las-stor. Kan Vertex EU inte
// anropas blir svaret las_stor_eu_nere (503) utan något annat försök (hårt stopp).
//
// Klassen typat_beslut (247) är typade beslut: bara Jev (TypeSafe AI), ett försök, ingen reserv, ingen topp och
// inget lås till en annan leverantör. Anropet bär ett JSON Schema (request.beslutsschema); svaret måste vara ren
// JSON som stämmer exakt mot schemat, annars blir det fel och inget av svaret skickas vidare (jev.ts). Jev nås
// aldrig från någon annan klass: en sådan rad i routningen, ett lås eller en order hoppas över.
import { panelSearch, searchCount } from "./panel.ts";
import {
  actualCostSek, budgetSkip, cacheFields, callerRole, containsSecret, errorBody, errorStatus, estimateCostSek, fromOpenAIChat, fromOpenAIResponses, openAIHeaders, type Lock, type Byggorder, orderLock, type Utredning, utredningLock,
  keySkipReason, mapDbError, type Nyckelstatus, normalizeProviderUsage, openAIUrl, openAIResponsesUrl, type Price, providerUnavailable, responseBody, type Route,
  avvisatOversattAnrop, kaskadSkip, serviceRoleCaller, settingInt, shouldFallBack,
  GOVERNANCE_SHA256, GOVERNANCE_VERSION, avklipptStyrflagga, governanceFlag, injectGovernance, type PrisSnapshot, filterLasFamiljer, planRoutes, researchAvrakning,
  anropKraverJsonBlock, contentText, struktureratSvarBeslut,
  type ResearchUsage, hoppOrsakKod, type Skipped, toOpenAIChat, toOpenAIResponses, needsOpenAIResponses, type Usage, useTopp, validateRequest, type VaxelRequest, webSearchCheck, kritiskSkriva, kritiskSkrivaToppar, kontrollprovTillaten, planeringsvag, forslagOmtagFastPlats,
  estimateInputTokens, lasStorRoutes, LAS_STOR_LEVERANTOR, STOR_KONTEXT_STANDARD, stortKontextKlass,
} from "./core.ts";
import { assess, evidence, rank, SELECTION_VERSION, freshCapability, timestampMicros, PROVBANK_REASON, UNVERIFIED_REASON, ingenModellText, styrflaggaEskalerar, type Assessment } from "./selection.ts";
import { RECOVERY_SETTING, recoveryReason, providerResetAt, probeRequest, probeCapabilityOK, probeForm, probeStopp, sameRouteRetryMs, type RecoveryClaim } from "./recovery.ts";
import { confirmedAttempt, confirmedRow, confirmedSettlement, type PaymentAttempt } from "./payment.ts";
import { OPENAI_FORMAT } from "./contract.ts";
import { definiteProviderRefusal, providerErrorSummary, providerFailure, providerFailureReply, type ProviderFailure } from "./provider_failure.ts";
import { JEV_KLASS, JEV_LEVERANTOR, JEV_URL, jevBody, jevHeaders, jevKlassHinder, jevReservationSek, type JevSchema,
  jevState, jevStorlekHinder, jevStyrkontrakt, jevSvar, schemaSha256, validateBeslutsschema } from "./jev.ts";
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

async function insertLogRow(row: Record<string, unknown>, attempt?: PaymentAttempt): Promise<Record<string, unknown> & { id: string }> {
  try {
    if (attempt) {
      const receipt = await db("rpc/zeus_vaxel_reservera_324", {method: "POST", body: JSON.stringify({
        p_rad: row, p_request_key: attempt.requestKey, p_request_sha256: attempt.requestHash, p_forsok: attempt.ordinal,
        p_http_id: attempt.httpId, p_v5_verified: attempt.v5Verified,
      })});
      if (receipt && typeof receipt === "object" && "panel_stop" in receipt && receipt.panel_stop === true) {
        throw new DbError("budget_spärr: panelen är pausad");
      }
      return confirmedAttempt(receipt, attempt, row);
    }
    return confirmedRow(await db("zeus_vaxel_log", {
      method: "POST", headers: { Prefer: "return=representation" }, body: JSON.stringify(row),
    }));
  } catch (e) {
    if (e instanceof DbError) throw e;
    throw new DbError(e instanceof Error && /^(internt_fel:|zeus_redan_kort:)/.test(e.message)
      ? e.message : "internt_fel: okänd betalstegskvittens; avstämning krävs");
  }
}

async function insertLog(row: Record<string, unknown>): Promise<string> {
  return (await insertLogRow(row)).id;
}

async function finish(id: string, fields: Record<string, unknown>): Promise<void> {
  const rows = await db(`zeus_vaxel_log?id=eq.${id}`, { method: "PATCH",
    headers: { Prefer: "return=representation" }, body: JSON.stringify(fields) });
  confirmedSettlement(rows, id, fields);
}

/** Avräkningen av ett researchanrop (C1 §7.2d, R9): klar med sparade priser
 *  och räknade sökningar, fel för 0 kr när Anthropic avvisade anropet före
 *  körning, annars osaker med hela reservationen kvar. Aldrig ett nytt försök. */
async function settleResearch(anropId: string, route: Route, steg: number, status: number, data: Record<string, unknown>,
                              snapshot: PrisSnapshot, started: number, r: VaxelRequest, hoppade: Skipped[],
                              trace: string | null): Promise<Response> {
  const avrakning = researchAvrakning(status, data, snapshot);
  const latency_ms = Date.now() - started;
  if (avrakning.status === "fel") {
    const fel = providerErrorSummary(route.model, status, data);
    await finish(anropId, { ...avrakning, latency_ms, fel });
    return json(502, errorBody("leverantor_fel", fel, trace, anropId, hoppade));
  }
  if (avrakning.status === "osaker") {
    const fel = `${route.model}: HTTP ${status} utan tolkbar usage eller felkuvert`;
    await finish(anropId, { ...avrakning, latency_ms, fel });
    return json(502, errorBody("leverantor_fel", `osäkert: ${fel}; reservationen ligger kvar tills ägaren stämt av`,
                               trace, anropId, hoppade));
  }
  // pause_turn fortsätts inte: det som kom bokförs som ett avslutat anrop.
  await finish(anropId, { ...avrakning, latency_ms });
  return json(200, responseBody({
    anrop_id: anropId, req: r, provider: route.provider, model: route.model, steg, topp: false,
    content: (data.content ?? []) as unknown[], stop_reason: (data.stop_reason ?? null) as string | null,
    usage: data.usage as ResearchUsage, kostnad_sek: avrakning.kostnad_sek, hoppade,
  }));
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
  let incoming = body as VaxelRequest;
  let recoveryProbe: RecoveryClaim | null = null;
  const abortUnsentProbe = async (reason: string): Promise<void> => {
    if (!recoveryProbe) return;
    try { await db("rpc/zeus_modellanslutning_avbryt", {method: "POST", body: JSON.stringify({
      p_probe: recoveryProbe.probe_id, p_reason: reason,
    })}); } catch { /* SQL keeps uncertain attempts locked; never infer release from an HTTP error. */ }
  };
  if (incoming.recovery_probe_id) {
    try {
      recoveryProbe = await db("rpc/zeus_modellanslutning_prov_las", {method: "POST",
        body: JSON.stringify({p_probe: incoming.recovery_probe_id})}) as RecoveryClaim;
      if (!recoveryProbe || recoveryProbe.probe_id !== incoming.recovery_probe_id) throw new Error("invalid_claim");
      // The caller cannot use the probe exception to send work or customer data.
      incoming = probeRequest(recoveryProbe);
    } catch {
      return json(409, errorBody("ingen_modell", "återprovet saknar en giltig, oanvänd databasreservation", trace));
    }
  }
  if (containsSecret(incoming.request)) {
    return json(400, errorBody("ogiltigt_anrop", "anropet innehåller något som liknar en nyckel; hemligheter får aldrig skickas i en prompt", trace));
  }
  let r = injectGovernance(incoming);
  // 247: typat_beslut prövas på anroparens egen request (före styrkontraktet, som Jev aldrig får): schemat måste gå
  // att uttrycka som Jevs frågor och kontexten vara ett enda textmeddelande. Ett fel nekas före allt annat.
  const typat = incoming.klass === JEV_KLASS;
  let jevSchema: JevSchema | null = null;
  let jevKontext = "";
  let jevSha: string | null = null;
  if (typat) {
    const s = validateBeslutsschema(incoming.request.beslutsschema);
    if ("fel" in s) return json(400, errorBody("ogiltigt_anrop", s.fel, trace));
    const st = jevState(incoming.request);
    if ("fel" in st) return json(400, errorBody("ogiltigt_anrop", st.fel, trace));
    // Storleken prövas före reservationen: ett godtaget anrop kan aldrig ge usage över växelns tak (jev.ts).
    const stor = jevStorlekHinder(st.state, s);
    if (stor) return json(400, errorBody("ogiltigt_anrop", stor, trace));
    jevSchema = s;
    jevKontext = st.state;
    jevSha = await schemaSha256(incoming.request.beslutsschema);
  }

  let anropId: string | null = null;
  const hoppade: Skipped[] = [];
  try {
    // 3. Inställningarna gäller ur databasen; koden har bara standardvärden.
    const rows = await db("zeus_installningar?select=nyckel,varde") as { nyckel: string; varde: unknown }[];
    const settings = Object.fromEntries(rows.map((x) => [x.nyckel, x.varde]));
    const recoveryEnabled = settings[RECOVERY_SETTING] === true;
    if (recoveryProbe && !recoveryEnabled) {
      await abortUnsentProbe("recovery_disabled_before_transport");
      return json(409, errorBody("ingen_modell", "återprov är inte aktiverade", trace));
    }
    if (settings["nodstopp"] === true) {
      return json(503, errorBody("nodstopp", "nödstoppet är på i Kommandobryggan", trace));
    }
    // 223 (lucka 3): ett läsuppdrag med stor kontext går till las-stor. Uppskattningen gäller anroparens
    // egen text (fyra tecken per token), inte styrkontraktet som växeln lägger till.
    const tokensIn = estimateInputTokens(incoming.request);
    const effektivKlass = stortKontextKlass(r.klass, tokensIn,
      settingInt(settings, "vaxel.stor_kontext_tokens", STOR_KONTEXT_STANDARD));
    if (effektivKlass !== r.klass) {
      console.log(JSON.stringify({ vaxel: "stor_kontext", fran: r.klass, till: effektivKlass, tokens: tokensIn, trace_id: trace }));
      r = { ...r, klass: effektivKlass };
    }
    const lasStor = r.klass === "las-stor";
    const lasStorNere = (meddelande: string, id: string | null = null) =>
      json(errorStatus("las_stor_eu_nere"), errorBody("las_stor_eu_nere",
        `las-stor: ${meddelande}; ingen annan leverantör prövas (hårt stopp)`, trace, id, hoppade));
    // Ett anrop som Vertex inte kan ta emot (strukturerat svar, bilder, dokumentblock, servertjänster) är fel i
    // anropet, inte ett avbrott i EU: 400 direkt, så att uppdraget inte väntar på ett avbrott som inte finns.
    if (lasStor) {
      // Modellnamnet påverkar bara kroppen, som kastas; här prövas bara om anropet går att översätta.
      const prov = toOpenAIChat(r.request, LAS_STOR_LEVERANTOR);
      if ("orsak" in prov) {
        return json(400, errorBody("ogiltigt_anrop", `las-stor går bara via ${LAS_STOR_LEVERANTOR}, som inte tar emot anropet: ${prov.orsak}`, trace));
      }
    }
    // 146 (C1 §7.2d): webbsökningens regler prövas före allt annat, och research
    // kräver lärandeförsökets nyckel, ett känt sökpris och att spärren är av.
    const research = r.klass === "research";
    const claim = await panelSearch(r, settings, (p_task, p_antal) =>
      db("rpc/zeus_panel_sok_470", { method:"POST", body:JSON.stringify({p_task, p_antal}) }));
    if (claim && "fel" in claim) return json(409, errorBody("ingen_modell", claim.fel, trace));
    const panel = claim;
    if (panel) r = { ...r, request: { ...r.request, tools: [panel.tool] } };
    const websok = webSearchCheck(r.request, panel ? "research" : r.klass, settingInt(settings, "vaxel.websok_max_per_anrop", 0));
    if ("fel" in websok) {
      const otillganglig = websok.fel.startsWith("zeus_spärr");
      return json(otillganglig ? 409 : 400, errorBody(otillganglig ? "ingen_modell" : "ogiltigt_anrop", websok.fel, trace));
    }
    if (research) {
      if (!r.task_id || !r.idempotency_key) {
        return json(400, errorBody("ogiltigt_anrop", "research kräver task_id och lärandeförsökets idempotency_key", trace));
      }
      if (settings["vaxel.research_sparrad"] === true) {
        return json(409, errorBody("ingen_modell", "zeus_spärr: research är spärrad efter en avvikelse; ägaren häver spärren", trace));
      }
      const sok = settings["vaxel.websok_sek_per_sokning"];
      if (sok === null || sok === undefined || sok === "" || !Number.isFinite(Number(sok))) {
        return json(409, errorBody("ingen_modell", "zeus_spärr: research otillgänglig: sökpriset (vaxel.websok_sek_per_sokning) är okänt", trace));
      }
    }
    const ws = await db(`zeus_workspaces?slug=eq.${encodeURIComponent(r.workspace)}&select=id,status,vaxel_pa,tillatna_leverantorer,is_test`) as
      { id: string; status: string; vaxel_pa: boolean; tillatna_leverantorer: string[]; is_test?: boolean }[];
    if (!ws.length) return json(403, errorBody("workspace_ej_tillaten", "okänd arbetsyta", trace));
    if (!ws[0].vaxel_pa) {
      return json(403, errorBody("workspace_ej_tillaten", `växeln är inte påslagen för arbetsytan ${r.workspace} (Kommandobryggan)`, trace));
    }
    if (ws[0].status !== "aktiv") {
      return json(403, errorBody("workspace_ej_tillaten", `arbetsytan ${r.workspace} är ${ws[0].status}`, trace));
    }
    const wsId = ws[0].id;
    if (recoveryEnabled) {
      const operation = await db("rpc/zeus_modellanslutning_opgate", {method: "POST", body: JSON.stringify({
        p_workspace: wsId, p_task: r.task_id ?? null, p_idempotency_key: r.idempotency_key ?? null,
      })}) as {allowed?: boolean};
      if (operation?.allowed !== true) {
        // No reservation/transport occurred in this request. SQL still decides
        // unsent versus reconcile from durable receipts; never infer release here.
        await abortUnsentProbe("operation_gate_before_transport");
        return json(409, errorBody("ingen_modell", "uppdragets tidigare verkställighet eller debitering måste stämmas av före nytt anrop", trace));
      }
    }
    const klass = await db(`zeus_klasser?klass=eq.${encodeURIComponent(r.klass)}&select=max_tokens_tak,aktiv`) as
      { max_tokens_tak: number; aktiv: boolean }[];
    if (!klass.length || !klass[0].aktiv) {
      await abortUnsentProbe("class_inactive_before_transport");
      return json(400, errorBody("ogiltigt_anrop", `klassen ${r.klass} är avstängd`, trace));
    }
    // Kontrollprovet följer klassens tak (1..64000 i 038) i stället för att nekas när taket är under
    // PROBE_MAX_TOKENS (Codex/Qodo/Gemini på #782). Nekas det ändå avbryts det som oskickat.
    if (recoveryProbe && Number.isInteger(klass[0].max_tokens_tak) && klass[0].max_tokens_tak > 0) {
      r.request.max_tokens = Math.min(r.request.max_tokens, klass[0].max_tokens_tak);
    }
    if (r.request.max_tokens > klass[0].max_tokens_tak) {
      await abortUnsentProbe("class_cap_before_transport");
      return json(400, errorBody("ogiltigt_anrop", `max_tokens ${r.request.max_tokens} är över klassens tak ${klass[0].max_tokens_tak}`, trace));
    }

    // 4. Modellerna i ordning.
    // Research trappar aldrig upp: toppmodellerna kan vara andra leverantörer.
    // las-stor trappar inte heller upp: toppmodellerna ligger utanför EU.
    const topp = !research && !panel && !lasStor && !typat && useTopp(r, settingInt(settings, "kaskad.underkannanden_fore_topp", 2));
    const routing = (klass: string) =>
      db(`zeus_routing?klass=eq.${encodeURIComponent(klass)}&select=ordning,provider,model,verktyg&order=ordning`) as Promise<Route[]>;
    const routes = await routing(r.klass);
    if (recoveryProbe && !kontrollprovTillaten(r.klass, recoveryProbe, routes)) {
      await abortUnsentProbe("route_removed_before_transport");
      return json(409, errorBody("ingen_modell", "kontrollprovets modell ingår inte längre i arbetsrollens tillåtna väg", trace));
    }
    // Kritisk planering går till planeringsmodellen (Fable) först och har toppklassen som reserv (core.ts).
    const toppRoutes = topp
      ? kritiskSkrivaToppar(await routing("topp"), {
          planering: kritiskSkriva({klass:r.klass, kritisk:r.kritisk}),
          fastPlats: forslagOmtagFastPlats({klass:r.klass, forslag_omtag:r.forslag_omtag, topp}),
        })
      : [];
    const now = encodeURIComponent(new Date().toISOString());
    const locks = await db(`zeus_model_locks?workspace_id=eq.${wsId}&giltig_till=gt.${now}&select=klass,provider,model`) as
      (Lock & { klass: string | null })[];
    // Steg 3: orderns eget val går före arbetsytans lås (orderLock).
    const byggordrar = r.task_id && ["koda-liten", "koda-stor", "granska"].includes(r.klass)
      ? await db(`zeus_byggorder?task_id=eq.${encodeURIComponent(r.task_id)}&status=in.(byggs,granskas)&select=status,bygg_leverantor,bygg_modell,granskare_leverantor,granskare_modell`) as Byggorder[]
      : null;
    // 261: en utredning går före allt annat lås. Finns inte tabellen (före 261) eller går den inte att läsa gäller
    // låsen som förut; databasens grind nekar ändå en annan modell för en utredning.
    let utredningar: Utredning[] | null = null;
    if (r.task_id && !research && !lasStor && !typat) {
      try {
        utredningar = await db(`zeus_utredning?task_id=eq.${encodeURIComponent(r.task_id)}&status=eq.pagar&select=leverantor,modell`) as Utredning[];
      } catch { utredningar = null; }
    }
    const lock = recoveryProbe ? {provider: recoveryProbe.provider, model: recoveryProbe.model} : utredningLock(utredningar) ?? orderLock(byggordrar, r.klass)
      ?? locks.find((l) => l.klass === r.klass) ?? locks.find((l) => l.klass === null) ?? null;
    // 293: the workspace's own lock for this class, set by zeus_provbank_las. Never an order's or an inquiry's.
    const provbankLock = !recoveryProbe && !utredningLock(utredningar) && !orderLock(byggordrar, r.klass)
      ? locks.find((l) => l.klass === r.klass) ?? null : null;
    // Research: bara Anthropic, ingen reservleverantör (en annan skulle tyst tappa sökningen).
    // las-stor: bara Vertex EU. Ett lås till en annan leverantör följs inte ut ur EU: det loggas som hoppat
    // nedan och anropet stoppas (databasens låsregel skulle ändå neka en reservation hos Vertex).
    const lasStorPlan = lasStor ? planRoutes(routes, lock, 0, false) : [];
    // 247: typat_beslut bara hos Jev; ett lås till en annan leverantör loggas som hoppat nedan.
    const typatPlan = typat ? planRoutes(routes, lock, 0, false) : [];
    let order = research || panel
      ? planRoutes(routes, lock, 0, false).filter((x) => x.provider === "anthropic")
      : lasStor
      ? lasStorRoutes(lasStorPlan)
      : typat
      ? typatPlan.filter((x) => x.provider === JEV_LEVERANTOR)
      : lock ? planRoutes(routes, lock, 0, false)
      : [...toppRoutes.map(x => ({...x, topp:true})), ...routes.filter(x =>
          !toppRoutes.some(t => t.provider === x.provider && t.model === x.model))];
    // Planlås: anroparen kan begränsa till familjer med godtagna planer. Ingen tyst fallback.
    // Uteslutna rutter syns fortfarande i unique/assessment (modellval); ge dem orsaken
    // "utanför las_familjer" där och undvik tidig hoppade-push (annars dubblett via skip).
    const lasFam = filterLasFamiljer(order, incoming.las_familjer ?? null);
    const lasFamExcluded = new Set(
      lasFam.hoppade.map((r) => `${r.provider}\0${r.model}`),
    );
    order = lasFam.kept;
    if (incoming.las_familjer != null && !order.length) {
      for (const x of lasFam.hoppade) {
        hoppade.push({ provider: x.provider, model: x.model, orsak: "utanför las_familjer" });
      }
      return json(409, errorBody("ingen_modell",
        "las_familjer lämnade ingen kandidat; ingen tyst fallback till andra modellfamiljer",
        trace, null, hoppade));
    }
    if ((research || panel) && !order.length) {
      return json(409, errorBody("ingen_modell", "zeus_spärr: research otillgänglig: ingen Anthropic-modell i routningen", trace));
    }
    if (!order.length && !lasStor && !typat) return json(500, errorBody("internt_fel", `ingen modell i routningen för klassen ${r.klass}`, trace));
    const prices = await db("zeus_model_prices_idag?select=*") as Price[];
    const aktiva = await db("zeus_providers?aktiv=is.true&select=id") as { id: string }[];
    // 241 (Tobias 2026-11-06, "inga begränsningar"): ingen kunddataspärr. DeepSeek och MiMo prövas som alla andra
    // leverantörer mot anropets arbetsyta; växeln läser varken uppdragets datakategori eller Zeus egen cell.
    // Tobias 2026-10-18: bara leverantörer som är tillgängliga. Den nyaste
    // aktiva nyckeln per slag är den växeln läser (zeus_edge_read_secret).
    // Går statusen inte att läsa prövas leverantörerna som förut.
    let nycklar: Nyckelstatus[] = [];
    try {
      nycklar = await db(`zeus_secrets?workspace_id=eq.${wsId}&aktiv=is.true&select=id,kind,status,senast_kontrollerad,nyckel_satt_den&order=nyckel_satt_den.desc,id`) as
        Nyckelstatus[];
    } catch { nycklar = []; }
    const nyckel = new Map<string, Nyckelstatus>();
    for (const k of nycklar) if (!nyckel.has(k.kind)) nyckel.set(k.kind, k);
    const viloMinuter = settingInt(settings, "vaxel.otillganglig_minuter", 60);
    // Research gör exakt ett HTTP-anrop (C1 §7.2d); annars högst två försök (#222).
    // typat_beslut (247): ett försök, ingen reserv (Jev är enda leverantören).
    const maxForsok = research || panel || typat || recoveryProbe ? 1 : settingInt(settings, "vaxel.max_forsok", 2);
    const timeoutMs = settingInt(settings, "vaxel.timeout_s", 120) * 1000;

    // Stable across fallback and same-route retry; caller retries without an
    // idempotency key cannot be identified across separate HTTP requests.
    const requestKey = r.idempotency_key ?? `vaxel:${crypto.randomUUID()}`;
    const httpId = crypto.randomUUID();
    const requestHash = await schemaSha256({workspace:r.workspace, task_id:r.task_id ?? null,
      klass:r.klass, kritisk:r.kritisk ?? false, prompt_version:r.prompt_version, request:r.request});
    const base = { workspace_id: wsId, task_id: r.task_id ?? null, klass: r.klass, kritisk: r.kritisk ?? false, topp,
                   exekverare: r.exekverare, prompt_version: r.prompt_version, trace_id: r.trace_id };
    // Styrkontraktets stämpel per rad. 247: Jev i typat_beslut får aldrig kontraktet, så raden bär undantaget
    // (contracts/zeus/governance.undantag.v1.json) och ingen stämpel; alla andra rader stämplas som förut.
    const styr = (route: Route) => jevStyrkontrakt(r.klass, route.provider, GOVERNANCE_VERSION, GOVERNANCE_SHA256);
    let selectionCandidates: {route:Route;assessment:Assessment}[] = [];
    const rejectCandidate = (route:Route, reason:string) => {
      const x=selectionCandidates.find(x=>x.route.provider===route.provider&&x.route.model===route.model);
      if(x){x.assessment.eligible=false;x.assessment.reason=reason;}
    };
    const skip = async (route: Route, steg: number, orsak: string) => {
      const kod = hoppOrsakKod(orsak);
      // Assessment, recovery och API-hoppade behåller fri text; DB-fel får fast kod (M1).
      rejectCandidate(route, orsak);
      hoppade.push({ provider: route.provider, model: route.model, orsak });
      await insertLog({ ...base, ...styr(route), provider: route.provider, model: route.model, steg, status: "hoppad", kostnad_sek: 0, fel: kod });
    };
    if (lasStor) {
      for (const x of lasStorPlan) {
        if (x.provider !== LAS_STOR_LEVERANTOR) await skip(x, 1, `las-stor går bara till ${LAS_STOR_LEVERANTOR}; låset följs inte`);
      }
      if (!order.length) return lasStorNere(`ingen ${LAS_STOR_LEVERANTOR}-modell att anropa`);
    }
    if (typat) {
      for (const x of typatPlan) {
        if (x.provider !== JEV_LEVERANTOR) await skip(x, 1, `${JEV_KLASS} går bara till Jev; låset följs inte (247)`);
      }
      if (!order.length) {
        return json(409, errorBody("ingen_modell", `ingen Jev-modell i routningen för ${JEV_KLASS}`, trace, null, hoppade));
      }
    }

    const proofFresh = (route:Route): boolean => {
      if (recoveryProbe) return true;
      const a=selectionCandidates.find(x=>x.route.provider===route.provider&&x.route.model===route.model)?.assessment;
      return a?.eligible === true && (freshCapability(a.receipt_at,new Date()) || a.reason === PROVBANK_REASON || a.reason === UNVERIFIED_REASON);
    };
    const saveAttemptChoice = async (route:Route|null, phase="attempt"): Promise<void> => {
      if (recoveryProbe) return;
      await db("agent_events",{method:"POST",body:JSON.stringify({task_id:r.task_id??null,event_type:"modellval",
        data:{version:SELECTION_VERSION,phase,hoppade,workspace_id:wsId,klass:r.klass,trace_id:r.trace_id,
          locked:lock!==null,quality_sample_limit:100,candidates:selectionCandidates.map(x=>({...x.assessment,
            eligible:route!==null&&x.assessment.eligible,
            reason:route===null&&x.assessment.eligible?"bounded_attempts_or_operation_blocked":x.assessment.reason,
            outcome:!x.assessment.eligible||route===null?"excluded":x.route.provider===route.provider&&x.route.model===route.model?"selected":"lower_rank"})),
          selected:route?selectionCandidates.find(x=>x.route.provider===route.provider&&x.route.model===route.model)?.assessment??null:null}})});
    };
    // Every normal selection is assessed before any paid transport. The probe
    // is the existing bounded way to establish missing capability evidence.
    if (!recoveryProbe) {
      const permitted = order;
      const unique = [...order,...routes,...toppRoutes].filter((x,i,a) =>
        a.findIndex(y => y.provider === x.provider && y.model === x.model) === i);
      const assessed = await Promise.all(unique.map(async route => {
        const price = prices.find(p => p.provider === route.provider && p.model === route.model);
        let blocker = lasFamExcluded.has(`${route.provider}\0${route.model}`)
          ? "utanför las_familjer"
          : !permitted.some(x => x.provider === route.provider && x.model === route.model)
          ? lock ? "policy_lock_excludes_candidate" : "class_constraint_excludes_candidate" : null;
        blocker ??= jevKlassHinder(r.klass, route.provider) ??
          kaskadSkip(route, ws[0].tillatna_leverantorer, aktiva, price);
        const keyEpoch=nyckel.get(route.provider)?.nyckel_satt_den;
        if (!blocker && !nyckel.has(route.provider)) blocker = "active_key_missing";
        if (!blocker && (!keyEpoch || timestampMicros(keyEpoch)===null)) blocker="key_epoch_unknown";
        if (!blocker && (OPENAI_FORMAT.includes(route.provider) || VERTEX.includes(route.provider))) {
          const modelNamn = VERTEX.includes(route.provider) ? vertexModel(route.model) : route.model;
          const translated = needsOpenAIResponses(route.provider, modelNamn, r.request)
            ? toOpenAIResponses(r.request, modelNamn)
            : toOpenAIChat(r.request, modelNamn, route.provider);
          if ("orsak" in translated) blocker = translated.orsak;
        }
        let recoveredAvailable = false;
        if (!blocker && recoveryEnabled) {
          try {
            const gate = await db("rpc/zeus_modellanslutning_gate", {method:"POST", body:JSON.stringify({
              p_workspace:wsId,p_provider:route.provider,p_model:route.model,p_probe:null,
            })}) as {allowed?:boolean;status?:string};
            if (gate?.allowed !== true) blocker = "connection_unavailable";
            recoveredAvailable = gate?.allowed === true && gate.status === "available";
          } catch { blocker = "evidence_read_failed"; }
        }
        if (!blocker && !recoveredAvailable) blocker = keySkipReason(nyckel.get(route.provider),new Date(),viloMinuter);
        const observed = blocker ? {history:[],active:0,blocker} : await evidence(db,route,wsId,r.klass,r.task_id ?? null);
        // 293: only the provbank test workspace, only its own lock (not an order's, an inquiry's or a probe's),
        // only the locked route. Keys, prices, budget, connection and load gates above still apply.
        const provbank = r.workspace === "provbank" && ws[0].is_test === true && !recoveryProbe && provbankLock !== null &&
          provbankLock.provider === route.provider && provbankLock.model === route.model;
        return {route,assessment:assess(route,price,{...observed,capability_not_before:keyEpoch??undefined,provbank,last:lock!==null,enfamilj:incoming.las_familjer?.length===1},r.request,wsId,r.klass,new Date())};
      }));
      selectionCandidates = assessed;
      const ranked = rank(assessed,r.task_id ?? r.idempotency_key ?? r.trace_id);
      // Existing event ledger, no second routing/dispatch queue. Failure to
      // persist the rationale stops BEFORE reservation and provider effects.
      await db("agent_events", {method:"POST",body:JSON.stringify({task_id:r.task_id ?? null,
        event_type:"modellval", data:{version:SELECTION_VERSION,phase:"ranking",
          hoppade:assessed.filter(x=>!x.assessment.eligible).map(({route,assessment})=>({
            provider:route.provider, model:route.model, orsak:assessment.reason})),workspace_id:wsId,klass:r.klass,
          trace_id:r.trace_id,locked:lock !== null,quality_sample_limit:100,
          candidates:assessed.map(x => ({...x.assessment,
            outcome:!x.assessment.eligible ? "excluded" : ranked[0] === x ? "selected" : "lower_rank"})),
          selected:ranked[0]?.assessment ?? null}})});
      // Preserve a locked unavailable candidate for the existing database-owned
      // checkpoint transfer, never unlock a task in the Edge function.
      for (const x of assessed) {
        if (!x.assessment.eligible) await skip(x.route,1,x.assessment.reason);
      }
      order = ranked.map(x => x.route);
      if (lock && !order.length && assessed.some(x=>x.assessment.reason === "connection_unavailable")) {
        order = permitted;
      }
      // G0-körning 2: texten var densamma oavsett skäl; den anger nu varje kandidats faktiska skäl.
      if (!order.length) return json(409,errorBody("ingen_modell",ingenModellText(assessed.map(x=>x.assessment)),trace,null,hoppade));
    }

    let lastError = "leverantören svarade inte";
    let lastProviderFailure: ProviderFailure | null = null;
    let lastGovernance: string | null = null;
    let forsok = 0;
    let sameRouteRetried = false;
    for (let i = 0; i < order.length && forsok < maxForsok; i++) {
      const route = order[i];
      const steg = Math.min(i + 1, 10);
      const price = prices.find((p) => p.provider === route.provider && p.model === route.model);
      // 247: Jev bara i typat_beslut, före allt annat (även lås, ordrar och toppmodeller).
      const klassHinder = jevKlassHinder(r.klass, route.provider);
      if (klassHinder) { await skip(route, steg, klassHinder); continue; }
      const reason = kaskadSkip(route, ws[0].tillatna_leverantorer, aktiva, price);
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
        const oldAssessment=selectionCandidates.findIndex(x=>x.route.provider===route.provider&&x.route.model===route.model);
        if (!recoveryProbe && (oldAssessment<0 || selectionCandidates[oldAssessment].assessment.reason === "policy_lock_excludes_candidate")) {
          // A database-owned fallback may append a route after initial ranking.
          // It needs the same current exact-role proof before a paid attempt.
          const observed=await evidence(db,route,wsId,r.klass,r.task_id ?? null);
          const current={route,assessment:assess(route,price,{...observed,capability_not_before:nyckel.get(route.provider)?.nyckel_satt_den??undefined,last:lock!==null,enfamilj:incoming.las_familjer?.length===1},r.request,wsId,r.klass,new Date())};
          if(oldAssessment<0)selectionCandidates.push(current);else selectionCandidates[oldAssessment]=current;
        }
        if (!proofFresh(route)) return false;
        const expectedKey=nyckel.get(route.provider);
        if (!expectedKey?.nyckel_satt_den || timestampMicros(expectedKey.nyckel_satt_den)===null) return false;
        try {
          const currentKeys=await db(`zeus_secrets?workspace_id=eq.${wsId}&kind=eq.${encodeURIComponent(route.provider)}&aktiv=is.true&select=id,nyckel_satt_den&order=nyckel_satt_den.desc,id&limit=1`) as Nyckelstatus[];
          if(currentKeys.length!==1 || currentKeys[0].id!==expectedKey.id ||
            timestampMicros(currentKeys[0].nyckel_satt_den)!==timestampMicros(expectedKey.nyckel_satt_den)) return false;
        } catch { return false; }
        if (mode !== "enforce") return proofFresh(route);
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
            freshPriceSnapshot(current.price_snapshot, price!, now) && proofFresh(route);
        } catch { return false; }
      };
      let connectionStatus: string | null = null;
      let failedConnectionCall: string | null = null;
      const connectionAllowed = async (): Promise<boolean> => {
        if (!recoveryEnabled) return true;
        const gate = await db("rpc/zeus_modellanslutning_gate", {method: "POST", body: JSON.stringify({
          p_workspace: wsId, p_provider: route.provider, p_model: route.model, p_probe: recoveryProbe?.probe_id ?? null,
        })}) as {allowed?: boolean; status?: string; last_anrop_id?: string};
        connectionStatus = gate?.status ?? null;
        failedConnectionCall = gate?.last_anrop_id ?? null;
        return gate?.allowed === true;
      };
      if (!await connectionAllowed()) {
        if (connectionStatus === "reconcile") {
          const operation = await db("rpc/zeus_modellanslutning_opgate", {method: "POST", body: JSON.stringify({
            p_workspace: wsId, p_task: r.task_id ?? null, p_idempotency_key: r.idempotency_key ?? null,
          })}) as {allowed?: boolean};
          if (operation?.allowed !== true) return json(409, errorBody("ingen_modell", "uppdragets tidigare verkställighet eller debitering måste stämmas av före nytt anrop", trace, null, hoppade));
        }
        await skip(route, steg, "anslutningen väntar på kontrollprov eller avstämning");
        if (!recoveryProbe && r.task_id && lock && failedConnectionCall) {
          const replacement = await db("rpc/zeus_modellanslutning_reserv", {method: "POST", body: JSON.stringify({
            p_task: r.task_id, p_klass: r.klass, p_failed_anrop: failedConnectionCall,
          })}) as Route | null;
          if (replacement && !order.some(x => x.provider === replacement.provider && x.model === replacement.model)) order.push(replacement);
        }
        continue;
      }
      if (recoveryEnabled && !recoveryProbe && (i > 0 || r.klass === "granska")) {
        const eligible = await db("rpc/zeus_modellanslutning_kandidat", {method: "POST", body: JSON.stringify({
          p_workspace: wsId, p_provider: route.provider, p_model: route.model, p_klass: r.klass, p_topp: route.topp === true, p_task: r.task_id ?? null,
        })}) as {allowed?: boolean};
        if (eligible?.allowed !== true) { await skip(route, steg, "reservmodellen saknar verifierad behörighet för arbetsrollen"); continue; }
      }
      // A claimed probe must reach the provider despite an old key health flag.
      const nyckelOrsak = recoveryProbe || connectionStatus === "available" ? null : keySkipReason(nyckel.get(route.provider), new Date(), viloMinuter);
      if (nyckelOrsak) { await skip(route, steg, nyckelOrsak); continue; }

      // Leverantörer i OpenAI-format: översätt innan nyckeln läses, så att
      // ett anrop som inte går att översätta hoppar över modellen.
      // Gemini via Vertex AI går i samma format, men bara till en EU-region.
      const jev = route.provider === JEV_LEVERANTOR;
      const vertex = VERTEX.includes(route.provider);
      const openai = OPENAI_FORMAT.includes(route.provider) || vertex;
      let url = ANTHROPIC_URL;
      let payload: Record<string, unknown> = { model: route.model, ...r.request };
      let usedResponses = false;
      const region = vertex ? vertexRegion(settings) : null;
      if (jev) {
        // 247: bara modell, kontext och frågorna; styrkontraktet och chattfälten skickas aldrig till Jev.
        url = JEV_URL;
        payload = jevBody(route.model, jevKontext, jevSchema!);
      } else if (openai) {
        const modelNamn = vertex ? vertexModel(route.model) : route.model;
        usedResponses = needsOpenAIResponses(route.provider, modelNamn, r.request);
        const t = usedResponses ? toOpenAIResponses(r.request, modelNamn)
          : toOpenAIChat(r.request, modelNamn, route.provider);
        if ("orsak" in t) { await skip(route, steg, t.orsak); continue; }
        if (vertex) {
          if (!region) { await skip(route, steg, "leverantor.gemini_vertex_eu.region är inte en EU-region"); continue; }
        } else if (usedResponses) {
          const u = openAIResponsesUrl(route.provider);
          if (!u) { await skip(route, steg, "Responses-adaptern gäller bara openai"); continue; }
          url = u;
        } else {
          const u = openAIUrl(route.provider, settings);
          if (!u) { await skip(route, steg, `leverantor.${route.provider}.bas_url är inte leverantörens egen adress`); continue; }
          url = u;
        }
        payload = t.body;
      }

      // Nyckeln läses internt; den lämnar aldrig funktionen. Saknas den
      // hoppas modellen över (0.8).
      if (!await currentDecision() || !await connectionAllowed() || !proofFresh(route)) {
        await skip(route, steg, "tillgänglighetsbeslutet återkallades eller löpte ut före nyckelläsning"); continue;
      }
      let key: string;
      try {
        key = await db("rpc/zeus_edge_read_secret_bunden", {
          method: "POST", body: JSON.stringify({ p_workspace: r.workspace, p_kind: route.provider,
            p_secret:nyckel.get(route.provider)?.id,p_set_at:nyckel.get(route.provider)?.nyckel_satt_den }),
        }) as string;
      } catch {
        await skip(route, steg, "key_read_unverified");
        continue;
      }

      // Vertex: servicekontot byts mot en åtkomsttoken innan något reserveras,
      // så att en nekad inloggning hoppar över modellen för 0 kr.
      if (vertex) {
        const sa = parseServiceAccount(key);
        if ("orsak" in sa) { await skip(route, steg, sa.orsak); continue; }
        if (!await currentDecision() || !await connectionAllowed() || !proofFresh(route)) {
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

      // A later candidate may become the actual attempt after an earlier
      // secret/adapter/attestation check. Persist that choice, then recheck
      // proof expiry before reserving; ranking is never execution evidence.
      await saveAttemptChoice(route);

      // 6. Reservera. Triggern avgör; ett nej blir kontraktets felkod. För
      // research räknar databasen värsta fallet och sparar prisvärdena.
      if (!await currentDecision() || !await connectionAllowed() || !proofFresh(route)) {
        await skip(route, steg, "tillgänglighetsbeslutet återkallades eller löpte ut före reservation"); continue;
      }
      let snapshot: PrisSnapshot | null = null;
      let pilotBound = false;
      try {
        // Sökresultat kan fylla hela kontexten. Utan känt tak får inget anrop skickas.
        const panelMax = panel ? Number(await db("rpc/zeus_panel_maxpris_470", {
          method: "POST", body: JSON.stringify({p_model: route.model, p_tokens: r.request.max_tokens, p_antal: panel.uses}),
        })) : null;
        if (panelMax !== null && (!Number.isFinite(panelMax) || panelMax <= 0)) {
          return json(409, errorBody("ingen_modell", "Panelens maxpris saknas", trace));
        }
        const rad = await insertLogRow({
          ...base, ...styr(route), provider: route.provider, model: route.model, steg,
          // 247: Jev reserverar värsta fallet inom usage-taket (jevReservationSek).
          kostnad_sek: research ? 0 : typat ? jevReservationSek(price!) : panelMax ?? estimateCostSek(r.request, r.request.max_tokens, price!),
          // RPC:n binder requestnyckel + separat försöksordinal atomiskt.
          // Befintliga vanliga loggnycklar bevaras för återhämtningskontraktet.
          idempotency_key: r.idempotency_key ?? null,
          // 247: databasen kräver schemats avtryck för typat_beslut (zeus_jev_typat_beslut_guard).
          ...(typat ? { beslutsschema_sha256: jevSha } : {}),
          ...(research ? { max_tokens: r.request.max_tokens, max_uses: websok.max_uses } : {}),
        }, { requestKey, requestHash, ordinal: forsok + 1, httpId, v5Verified: mode === "enforce" });
        anropId = rad.id;
        pilotBound = rad.betaladapter_v5 === true;
        if (research) {
          snapshot = rad.pris_snapshot as PrisSnapshot | null;
          if (!snapshot) throw new DbError("zeus_spärr: research otillgänglig: reservationen saknar prisvärden");
        }
      } catch (e) {
        const fel = mapDbError(String((e as Error).message));
        const orsak = research || panel || (e instanceof DbError && e.message === "budget_spärr: panelen är pausad")
          ? null : budgetSkip(fel, route);
        if (orsak) { await skip(route, steg, orsak); continue; }
        // Kontrollprovet: reservationen nekades (budget eller annan spärr) innan någon leverantör anropades. Provet
        // avbryts som oskickat, annars löper leasen ut till reconcile och kräver ägarens avstämning. SQL avgör ur
        // loggen; ett osäkert läge (raden finns ändå) förblir låst.
        if (recoveryProbe && anropId === null) await abortUnsentProbe("reservation_refused_before_transport");
        return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace, anropId, hoppade));
      }

      // V5 requires the existing verified live/price path, never shadow/legacy.
      // 7. Leverantören.
      if ((pilotBound && mode !== "enforce") || !await currentDecision() || !await connectionAllowed() || !proofFresh(route)) {
        // The provider has definitely not been called. Only a confirmed finish
        // may release this unsent reservation; failure leaves it fail-closed.
        try {
          await finish(anropId, { status: "fel", kostnad_sek: 0, fel: "availability_stopped_before_transport" });
        } catch {
          return json(500, errorBody("internt_fel", "den osända reservationen kunde inte avslutas", trace, anropId, hoppade));
        }
        await abortUnsentProbe("availability_stopped_before_transport");
        if (lasStor) return lasStorNere("tillgänglighetsbeslutet återkallades eller löpte ut före transport", anropId);
        return json(409, errorBody("ingen_modell", "tillgänglighetsbeslutet återkallades eller löpte ut före transport", trace, anropId, hoppade));
      }
      if (recoveryProbe) {
        // Atomic consume before the HTTP boundary: an ambiguous response is never retried.
        const consumed = await db("rpc/zeus_modellanslutning_prov_starta", {method: "POST",
          body: JSON.stringify({p_probe: recoveryProbe.probe_id, p_anrop_id: anropId})});
        if (!(consumed && typeof consumed === "object" && (consumed as {accepted?: boolean}).accepted === true)) return json(409, errorBody("redan_kort", "återprovet är redan förbrukat eller pausat", trace, anropId));
      }
      forsok++;
      lastProviderFailure = null;
      const started = Date.now();
      let status: number | null = null;
      let phase = "transport";
      // G0-körning 2 (anropet 3eabdbd8, 2/12): HTTP 200 med känd usage men avräkningen föll. Den uträknade kostnaden
      // och felets typ följer med i felraden, så att avstämningen har beloppet; reservationen behålls som förut.
      let kandAvrakning: string | null = null;
      try {
        const res = await fetch(url, {
          method: "POST",
          signal: AbortSignal.timeout(timeoutMs),
          headers: jev
            ? jevHeaders(key)
            : openai
            ? openAIHeaders(route.provider, key)
            : { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
          body: JSON.stringify(payload),
        });
        status = res.status;
        phase = "response";
        // 247: Jevs kropp läses som text; ett svar som inte är ren JSON blir aldrig ett beslut.
        const jevRaw = jev ? await res.text() : null;
        let data: Awaited<ReturnType<Response["json"]>>;
        if (jev) {
          try { data = JSON.parse(jevRaw!); } catch { data = null; }
        } else if (!res.ok && !research) {
          // Ett felsvar läses som text och tolkas som JSON bara om det går. Ett avvisat översatt anrop (400/404/422)
          // har inte körts hos leverantören och avslutas för 0 kr även med tom kropp eller HTML; annat felsvar som
          // inte är JSON går som förut till den osäkra vägen (reservationen ligger kvar).
          const text = await res.text();
          try { data = JSON.parse(text); } catch {
            if (!(!lasStor && (definiteProviderRefusal(status) || avvisatOversattAnrop(status, openai)))) throw new Error("provider_body_not_json");
            data = null;
          }
        } else data = await res.json();
        if (research) {
          return await settleResearch(anropId, route, steg, status, data, snapshot!, started, r, hoppade, trace);
        }
        if (!res.ok) {
          lastError = providerErrorSummary(route.model, res.status, data);
          lastProviderFailure = !lasStor && !typat
            ? providerFailure(status, data, route, utredningLock(utredningar) !== null) : null;
          // A 5xx can follow execution and billing. Preserve its reservation;
          // connection recovery must not turn it into a free fallback.
          if (status >= 500 || data && typeof data === "object" && data.usage != null) {
            throw new Error("provider_execution_uncertain");
          }
          phase = "accounting";
          await finish(anropId, { status: "fel", kostnad_sek: 0, latency_ms: Date.now() - started, fel: lastError });
          // A short, provider-stated rate limit: wait and spend the second call on the same route.
          const retryMs = sameRouteRetryMs(status, data, res.headers, { alreadyRetried: sameRouteRetried,
            attemptsLeft: maxForsok - forsok, eligible: !lasStor && !typat && !research && !panel && !recoveryProbe });
          if (retryMs !== null) {
            sameRouteRetried = true;
            await new Promise((resolve) => setTimeout(resolve, retryMs));
            i--;
            continue;
          }
          rejectCandidate(route,`provider_refusal_HTTP_${status}`);
          if (recoveryEnabled && (lastProviderFailure || status === 429 || status === 402 || status === 401 || status === 403)) {
            await db("rpc/zeus_modellanslutning_rapport", {method: "POST", body: JSON.stringify({
              p_anrop_id: anropId, p_reason: recoveryReason(status, data),
              p_reset_at: providerResetAt(res.headers, Date.now(), data), p_capability: Array.isArray(r.request.tools) && r.request.tools.length ? "tools" : "text",
            })});
            if (!recoveryProbe && r.task_id && lock && forsok < maxForsok) {
              // The database transfers ONLY the current role on the same task/head.
              // Its old findings, counters and reservations remain attached.
              const replacement = await db("rpc/zeus_modellanslutning_reserv", {method: "POST", body: JSON.stringify({
                p_task: r.task_id, p_klass: r.klass, p_failed_anrop: anropId,
              })}) as (Route & {head_sha?: string}) | null;
              if (replacement && !order.some(x => x.provider === replacement.provider && x.model === replacement.model)) {
                order.push(replacement);
              }
            }
          }
          // Ett kontrollprov som leverantören avvisade är ett avslutat, underkänt prov med bokfört utfall (0 kr).
          // Det avslutas här för varje fel, även ett 400 som inte klassas som leverantörsfel; annars löper
          // leasen ut och anslutningen fastnar i avstämning (2026-11-12: Opus 5.5 och Kimi K3).
          if (recoveryProbe) {
            await db("rpc/zeus_modellanslutning_slutfor", {method: "POST",
              body: JSON.stringify({p_probe: recoveryProbe.probe_id, p_anrop_id: anropId, p_capability_ok: false})});
          }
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
          // las-stor: inget nästa försök. Är Vertex EU nere eller utan krediter blir det las_stor_eu_nere;
          // ett felaktigt anrop blir leverantor_fel som i andra klasser.
          if (lasStor && shouldFallBack(status, data)) return lasStorNere(lastError, anropId);
          if (recoveryProbe) return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
          if (!lasStor && shouldFallBack(status, data)) continue;
          // Ett översatt anrop som leverantören avvisade (400/404/422) prövas hos nästa modell, inom vaxel.max_forsok;
          // försöket är bokfört ovan som fel för 0 kr med HTTP-koden. Anthropics eget format och las-stor ger
          // leverantor_fel som förut.
          if (!lasStor && avvisatOversattAnrop(status, openai)) continue;
          // Planeringsmodellen (kritisk skriva): toppklassen tar över även när den nekar anropet i Anthropics eget format.
          if (planeringsvag(r.klass, route) && (status === 400 || status === 404 || status === 422)) continue;
          if (lastProviderFailure) {
            const refusal = providerFailureReply(lastProviderFailure, lastError, trace, anropId, hoppade);
            return json(refusal.status, refusal.body);
          }
          return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
        }
        // 247: typat_beslut. Tolkbar usage krävs (annars behålls reservationen); ett ogiltigt beslut bokförs med
        // verklig kostnad som fel och skickas aldrig vidare. Jevs utdatatokens är gratis enligt prisraden.
        if (jev) {
          const utfall = jevSvar(jevRaw!, route.model, jevSchema!, incoming.request.beslutsschema);
          if (!utfall.usage) throw new Error("usage_missing");
          const cost = actualCostSek(utfall.usage, price!);
          if (!Number.isFinite(cost) || cost < 0) throw new Error("cost_invalid");
          phase = "accounting";
          const tokens = { tokens_in: utfall.usage.input_tokens, tokens_out: utfall.usage.output_tokens };
          if (!utfall.ok) {
            lastError = `${route.model}: ogiltigt typat beslut: ${utfall.fel}`;
            await finish(anropId, { status: "fel", kostnad_sek: cost, latency_ms: Date.now() - started, ...tokens, fel: lastError });
            return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
          }
          await finish(anropId, { status: "klar", kostnad_sek: cost, latency_ms: Date.now() - started, ...tokens });
          return json(200, responseBody({
            anrop_id: anropId, req: r, provider: route.provider, model: route.model, steg, topp: false,
            content: [{ type: "text", text: JSON.stringify(utfall.beslut) }], stop_reason: "end_turn",
            usage: utfall.usage, kostnad_sek: cost, hoppade, beslut: utfall.beslut,
          }));
        }
        // 8. Avsluta loggraden med verklig kostnad.
        const rawUsage = data.usage;
        const token = (v: unknown) =>
          typeof v === "number" && Number.isSafeInteger(v) && v >= 0;
        const raw = rawUsage && typeof rawUsage === "object"
          ? rawUsage as Record<string, unknown> : null;
        // Chat Completions: prompt_tokens/completion_tokens. Responses API: input_tokens/output_tokens.
        const requiredUsage = usedResponses || !openai
          ? ["input_tokens", "output_tokens"]
          : ["prompt_tokens", "completion_tokens"];
        if (!raw || requiredUsage.some((k) => !token(raw[k]))) {
          throw new Error("usage_missing");
        }
        if (usedResponses) {
          // null/undefined details = ingen cacheinfo (0), inte usage_missing (Gemini på #991).
          const details = raw.input_tokens_details;
          const cached = details == null
            ? 0
            : details && typeof details === "object"
            ? ((details as Record<string, unknown>).cached_tokens ?? 0)
            : null;
          if (!token(cached) || (cached as number) > (raw.input_tokens as number)) {
            throw new Error("usage_missing");
          }
          if (raw.total_tokens !== undefined && !token(raw.total_tokens)) throw new Error("usage_missing");
        } else if (openai) {
          const details = raw.prompt_tokens_details;
          const cached = details === undefined
            ? 0
            : details && typeof details === "object"
            ? ((details as Record<string, unknown>).cached_tokens ?? 0)
            : null;
          // 244: OpenAI:s cacheskrivning ingår i prompt_tokens; ett otolkbart värde eller en summa över
          // prompt_tokens behåller reservationen (aldrig en gissning nedåt).
          const write = details === undefined
            ? 0
            : details && typeof details === "object"
            ? ((details as Record<string, unknown>).cache_write_tokens ?? 0)
            : null;
          // OpenAI:s 12-timmarscache kostar 2,5 × inpriset att skriva; växeln räknar bara 30-minuterscachen
          // (1,25 ×). Kommer 12-timmarsskrivning ändå behålls reservationen.
          const ttl12 = details && typeof details === "object"
            ? (((details as Record<string, unknown>).cache_write_tokens_details ?? {}) as Record<string, unknown>).ttl_12h_tokens
            : undefined;
          if (ttl12 !== undefined && ttl12 !== 0) throw new Error("usage_missing");
          if (!token(cached) || !token(write) ||
              (cached as number) + (write as number) > (raw.prompt_tokens as number)) {
            throw new Error("usage_missing");
          }
          if (raw.total_tokens !== undefined && !token(raw.total_tokens)) throw new Error("usage_missing");
          // AI Studio (Gemini) kan lämna tankens tokens utanför completion_tokens; de syns bara i total_tokens.
          // Saknas total_tokens behålls reservationen i stället för att tanken räknas bort.
          if (route.provider === "gemini_aistudio" && raw.total_tokens === undefined) throw new Error("usage_missing");
        } else {
          for (const k of ["cache_read_input_tokens", "cache_creation_input_tokens"]) {
            if (raw[k] !== undefined && !token(raw[k])) throw new Error("usage_missing");
          }
        }
        const svar = usedResponses ? fromOpenAIResponses(data)
          : openai ? fromOpenAIChat(data)
          : { content: data.content ?? [], stop_reason: data.stop_reason ?? null,
              usage: raw as Usage };
        // Responses failed/cancelled/övrig incomplete (stop_reason error, inkl. L1):
        // betala vad usage säger men aldrig HTTP 200/klar. max_output_tokens → max_tokens
        // går vidare som vanlig 200. Ogiltig usage/kostnad: kasta (behåll reservation).
        // L3: samma rejectCandidate + modellanslutning_rapport som HTTP-felvägen / catch.
        if (usedResponses && (svar.stop_reason === "error" ||
            data.status === "failed" || data.status === "cancelled")) {
          const usageEarly = normalizeProviderUsage(svar.usage, "per_call");
          if (!usageEarly.ok) throw new Error(usageEarly.error || "usage_missing");
          const u = usageEarly.usage;
          const costEarly = actualCostSek(u, price!);
          if (!Number.isFinite(costEarly) || costEarly < 0) throw new Error("cost_invalid");
          const fel = `responses_${String(data.status ?? "error")}`.slice(0, 500);
          await finish(anropId, {
            status: "fel", kostnad_sek: costEarly,
            latency_ms: Date.now() - started,
            tokens_in: (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0),
            tokens_out: u.output_tokens ?? 0, fel,
            ...cacheFields(u),
          });
          rejectCandidate(route, `responses_${String(data.status ?? "error")}`);
          if (recoveryEnabled) {
            try {
              await db("rpc/zeus_modellanslutning_rapport", {method: "POST", body: JSON.stringify({
                p_anrop_id: anropId, p_reason: "temporary", p_reset_at: null,
                p_capability: Array.isArray(r.request.tools) && r.request.tools.length ? "tools" : "text",
              })});
            } catch { /* Missing metadata never releases the original reservation. */ }
          }
          // Samma som HTTP-felvägen: avsluta kontrollprovet så leasen inte går till reconcile.
          if (recoveryProbe) {
            await db("rpc/zeus_modellanslutning_slutfor", {method: "POST",
              body: JSON.stringify({p_probe: recoveryProbe.probe_id, p_anrop_id: anropId, p_capability_ok: false})});
          }
          return json(502, errorBody("leverantor_fel", fel, trace, anropId, hoppade));
        }
        // Nuvarande HTTP-adaptrar rapporterar per anrop. Stateful adapters får
        // inte läggas till utan att välja kumulativt läge och binda en verifierad
        // sessionscheckpoint; annars kan återupptagning dubbel- eller underbokföras.
        const normalized = normalizeProviderUsage(svar.usage, "per_call");
        if (!normalized.ok) throw new Error(normalized.error);
        const usage = normalized.usage;
        const searches = panel ? searchCount(raw, panel.uses) : 0;
        const accountingFields = { ...cacheFields(usage), ...(panel ? { web_search_requests: searches } : {}) };
        const tokenCost = actualCostSek(usage, price!);
        const cost = panel ? Math.round((tokenCost + searches * panel.price) * 10000) / 10000 : tokenCost;
        if (!Number.isFinite(cost) || cost < 0) throw new Error("cost_invalid");
        phase = "accounting";
        kandAvrakning = `beräknad kostnad ${cost.toFixed(4)} kr, tokens in ${(usage.input_tokens ?? 0) +
          (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0)}, ut ${usage.output_tokens ?? 0}`;
        // Planeringsmodellen avböjde (HTTP 200, stop_reason refusal): inget svar att lämna vidare. Bokförs som fel med
        // verklig kostnad och egen orsak, aldrig som klar, och toppklassen prövas. Kontrollprov bedöms nedan som förut.
        if (svar.stop_reason === "refusal" && planeringsvag(r.klass, route) && !recoveryProbe) {
          lastError = `${route.model}: modellen avböjde (stop_reason refusal)`;
          await finish(anropId, {
            status: "fel", kostnad_sek: cost, latency_ms: Date.now() - started,
            tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
            tokens_out: usage.output_tokens ?? 0,
            fel: lastError,
            ...accountingFields,
          });
          rejectCandidate(route, "modellen_avbojde");
          continue;
        }
        const flag = governanceFlag(svar.content);
        // 18/12 och 19/12: ett svar som klipptes vid max_tokens innan modellen hann skriva ett belägg är ingen
        // prövbar flagga. I en textklass utan eskaleringskrav bokförs det som ett formfel med egen orsak (utan
        // markören, så att 472 inte öppnar ett ägarärende) och nästa kandidat prövas. Granskning, kodning,
        // kontrollprov, las-stor och typat beslut eskalerar som förut: där får en flagga aldrig försvinna.
        if (flag && avklipptStyrflagga(flag, svar.stop_reason) &&
            !(recoveryProbe || lasStor || typat || styrflaggaEskalerar(r.klass))) {
          lastError = `${route.model}: avklippt_styrflagga (svaret klipptes vid max_tokens före belägget): ` +
            flag.replace(/\[GOVERNANCE_FLAG\]/gi, "").replace(/governance_escalation/gi, "").trim().slice(0, 300);
          await finish(anropId, {
            status: "fel", kostnad_sek: cost, latency_ms: Date.now() - started,
            tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
            tokens_out: usage.output_tokens ?? 0,
            fel: lastError.slice(0, 500),
            ...accountingFields,
          });
          rejectCandidate(route, "avklippt_styrflagga");
          continue;
        }
        if (flag) {
          const escalation = `governance_escalation: ${flag}`;
          await finish(anropId, {
            status: "fel", kostnad_sek: cost, latency_ms: Date.now() - started,
            tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
            tokens_out: usage.output_tokens ?? 0,
            fel: escalation, // 472: hela flaggan till ärendet via zeus_vaxel_log.fel
            ...accountingFields,
          });
          // G0-körning 2 (2026-12-02): en styrflagga är modellens omdöme om innehållet. Kontrollprov, las-stor och
          // typat_beslut eskalerar direkt som förut. Granskning och kodning (STYRFLAGGA_ESKALERAR) eskalerar också
          // direkt: en granskare som flaggar får aldrig ersättas av nästa kandidats godkännande (då vore svaret
          // ett vanligt 200 och flaggan borta, alltså ett tyst godkännande). Svaret bär den flaggande modellen först,
          // så att granskningen i cloud/projektpr.py (STYRFLAGGA) kan pröva familjen; "governance_escalation:
          // [GOVERNANCE_FLAG]" står kvar (384:s position(...)). Bara textklasser prövar nästa kandidat inom
          // försökstaket (vaxel.max_forsok); flaggar alla blir svaret eskaleringen. Ett underkänt format (nedan)
          // är ingen flagga och prövar nästa kandidat i alla klasser.
          lastGovernance = `${route.provider}/${route.model}: ${escalation}`;
          lastError = `${route.model}: ${escalation}`;
          rejectCandidate(route, "governance_flag");
          if (recoveryProbe || lasStor || typat) {
            return json(409, errorBody("internt_fel", escalation, trace, anropId, hoppade));
          }
          if (styrflaggaEskalerar(r.klass)) {
            return json(409, errorBody("internt_fel", lastGovernance, trace, anropId, hoppade));
          }
          continue;
        }
        // Strukturerat svar: beslutet (fel, inte klar; nästa kandidat, inte tyst return)
        // ligger i struktureratSvarBeslut. Kostnaden bokförs så 353:s felspärr hoppar över modellen.
        const formBeslut = struktureratSvarBeslut({
          kraver: anropKraverJsonBlock(r),
          text: contentText(svar.content),
          lasStor,
          kontrollprov: recoveryProbe != null,
        });
        if (formBeslut.krav && !formBeslut.ok) {
          lastError = `${route.model}: ${formBeslut.fel}`;
          await finish(anropId, {
            status: formBeslut.status, kostnad_sek: cost, latency_ms: Date.now() - started,
            tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
            tokens_out: usage.output_tokens ?? 0,
            fel: lastError.slice(0, 500),
            ...accountingFields,
          });
          rejectCandidate(route, formBeslut.orsak);
          if (recoveryProbe) {
            await db("rpc/zeus_modellanslutning_slutfor", {method: "POST", body: JSON.stringify({
              p_probe: recoveryProbe.probe_id, p_anrop_id: anropId, p_capability_ok: false,
            })});
          }
          if (formBeslut.nasta === "avbryt") {
            return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
          }
          continue;
        }
        await finish(anropId, {
          status: "klar", kostnad_sek: cost, latency_ms: Date.now() - started,
          tokens_in: (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0),
          tokens_out: usage.output_tokens ?? 0,
          ...accountingFields,
        });
        if (recoveryProbe) {
          const formOK = probeCapabilityOK(recoveryProbe, svar.content);
          // Underkänt prov: logga bara svarets form (blocktyper och verktygsnamn), aldrig innehåll.
          if (!formOK) console.log(JSON.stringify({kontrollprov: "underkant", probe: recoveryProbe.probe_id,
            capability: recoveryProbe.capability, form: probeForm(svar.content),
            stop_reason: probeStopp(svar.stop_reason)}));
          await db("rpc/zeus_modellanslutning_slutfor", {method: "POST", body: JSON.stringify({
            p_probe: recoveryProbe.probe_id, p_anrop_id: anropId, p_capability_ok: formOK,
          })});
        }
        return json(200, responseBody({
          anrop_id: anropId, req: r, provider: route.provider, model: route.model, steg, topp: route.topp === true,
          content: svar.content, stop_reason: svar.stop_reason, usage, kostnad_sek: cost, hoppade,
        }));
      } catch (e) {
        // The provider may already have billed this request. Preserve the
        // reservation and never retry a different model on uncertain usage.
        // Do not expose raw exceptions: they may contain credentials or prompts.
        const accounting = phase === "accounting";
        lastError = `${route.model}: ${accounting ? "bokforing_misslyckades" : "leverantorssvar_osakert"}; reservation behålls; HTTP ${status ?? "okänd"}` +
          (accounting && kandAvrakning ? `; ${kandAvrakning}; ${e instanceof Error ? e.name : "okänt"}` : "");
        try {
          // Research (146): mark uncertain explicitly so zeus_vaxel_avstam finds the row.
          await finish(anropId, { ...((research || pilotBound) ? {status:"osaker"} : {}), latency_ms: Date.now() - started, fel: lastError });
        } catch { /* Original reservation remains durable even if metadata fails. */ }
        if (recoveryEnabled) {
          try { await db("rpc/zeus_modellanslutning_rapport", {method: "POST", body: JSON.stringify({
            p_anrop_id: anropId, p_reason: "temporary", p_reset_at: null,
            p_capability: Array.isArray(r.request.tools) && r.request.tools.length ? "tools" : "text",
          })}); } catch { /* Missing metadata never releases the original reservation. */ }
        }
        rejectCandidate(route,accounting?"cost_reconciliation_required":"transport_result_unknown");
        try { await saveAttemptChoice(null,"blocked"); } catch { /* Audit failure never releases uncertain money. */ }
        // las-stor: ett transportfel är Vertex EU nere; reservationen ligger kvar som för andra klasser.
        if (lasStor && !accounting) return lasStorNere(lastError, anropId);
        return json(accounting ? 500 : 502, errorBody(accounting ? "internt_fel" : "leverantor_fel", lastError, trace, anropId, hoppade));
      }
    }
    await saveAttemptChoice(null,"blocked");
    if (recoveryProbe && forsok === 0) await abortUnsentProbe("no_eligible_route_before_transport");
    if (lasStor) {
      return lasStorNere(forsok === 0 ? `${LAS_STOR_LEVERANTOR} kunde inte anropas (se hoppade)` : lastError, anropId);
    }
    if (forsok === 0) {
      return json(409, errorBody("ingen_modell", `ingen modell i klassen ${r.klass} är tillgänglig för arbetsytan ${r.workspace}`, trace, null, hoppade));
    }
    if (lastGovernance) {
      return json(409, errorBody("internt_fel", lastGovernance, trace, anropId, hoppade));
    }
    if (lastProviderFailure) {
      const refusal = providerFailureReply(lastProviderFailure, lastError, trace, anropId, hoppade);
      return json(refusal.status, refusal.body);
    }
    return json(502, errorBody("leverantor_fel", lastError, trace, anropId, hoppade));
  } catch (e) {
    const fel = e instanceof DbError ? mapDbError(e.message) : "internt_fel";
    return json(errorStatus(fel), errorBody(fel, String((e as Error).message), trace, anropId, hoppade));
  }
});



