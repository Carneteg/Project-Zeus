import {
  CONTRACT_VERSION, type CellInput, cellContext, cellPaths, cellSystemPrompt, contextPath, extractAnswer,
  historyLines, promptText, systemPrompt, tradPaths, type Context, type DialogRequest, validateDialogRequest,
} from "./core.ts";
import { intervjuPrompt, intervjuSystem, type IntervjuSvar, tolkaIntervju } from "./intervju.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const ORIGINS = [
  "https://zeus-kommandobrygga.tobias-carneteg.chatgpt.site",
  "https://zeus-kommandobrygga.superisle32.chatgpt.site",
  "https://project-zeus-sites-admin.vercel.app",
];
const cors = (origin: string | null) => ({
  "Access-Control-Allow-Origin": origin && ORIGINS.includes(origin) ? origin : ORIGINS[0],
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const json = (origin: string | null, status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type": "application/json" } });
const problem = (origin: string | null, status: number, code: string, message: string, trace_id: string | null = null) =>
  json(origin, status, { contract_version: CONTRACT_VERSION, error: code, message: message.slice(0, 500), trace_id });

async function rest(path: string, auth: string, init: RequestInit = {}, apikey = ANON_KEY): Promise<unknown> {
  const response = await fetch(SUPABASE_URL + "/rest/v1/" + path, {
    ...init,
    headers: { apikey, Authorization: auth, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  const text = await response.text();
  if (!response.ok) throw new Error("context");
  return text ? JSON.parse(text) : null;
}

async function rpc(name: string, args: Record<string, unknown>, auth: string, apikey = ANON_KEY): Promise<unknown> {
  return await rest("rpc/" + name, auth, { method: "POST", body: JSON.stringify(args) }, apikey);
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return problem(origin, 405, "invalid_request", "bara POST");
  const auth = req.headers.get("Authorization");
  if (!auth) return problem(origin, 401, "unauthorized", "inloggning krävs");

  let owner = false;
  try { owner = (await rpc("is_admin", {}, auth)) === true; } catch { owner = false; }
  if (!owner) return problem(origin, 403, "unauthorized", "bara ägaren får fråga Zeus");

  let body: unknown;
  try { body = await req.json(); } catch { return problem(origin, 400, "invalid_request", "anropet är inte JSON"); }
  const problems = validateDialogRequest(body);
  if (problems.length) return problem(origin, 400, "invalid_request", problems.join("; "));
  const input = body as DialogRequest;
  const traceId = "dialog-" + crypto.randomUUID();

  const found: Partial<Record<Context, unknown>> = {};
  const missing: Context[] = [];
  for (const context of input.contexts) {
    try {
      found[context] = context === "drift"
        ? await rpc("zeus_driftstatus", {}, auth)
        : await rest(contextPath(context, input.project_slug)!, auth);
    } catch { missing.push(context); }
  }
  if (!input.intervju && missing.length === input.contexts.length) {
    return problem(origin, 503, "context_unavailable", "vald Zeus-kontext kunde inte hämtas", traceId);
  }

  // Cellens kontext och trådens historik (196), bara när project_id och trad_id är satta. Utan dem är
  // anropet exakt som förut. Allt läses med ägarens inloggning (RLS).
  let extra: CellInput | undefined;
  if (input.project_id) {
    const paths = cellPaths(input.project_id);
    const [styrning, ekonomi] = await Promise.all([
      rest(paths.styrning, auth).catch(() => null),
      rest(paths.ekonomi, auth).catch(() => null),
    ]);
    const cell = cellContext(styrning, ekonomi);
    let history: string[] | null = null;
    if (input.trad_id) {
      const t = tradPaths(input.trad_id);
      let trad: unknown, rows: unknown;
      try {
        [trad, rows] = await Promise.all([rest(t.trad, auth), rest(t.historik, auth)]);
      } catch {
        return problem(origin, 503, "context_unavailable", "tråden kunde inte hämtas", traceId);
      }
      const rad = Array.isArray(trad) && trad.length === 1 ? trad[0] as Record<string, unknown> : null;
      if (!rad || rad.project_id !== input.project_id) {
        return problem(origin, 400, "invalid_request", "tråden finns inte i den cellen", traceId);
      }
      history = historyLines(rows, input.question);
    }
    extra = { cell, cellMissing: cell === null, history };
  }

  const intervju = input.intervju;
  const prompt = intervju ? intervjuPrompt(input.question, intervju) : promptText(found, input.question, extra);
  let response: Response;
  try {
    response = await fetch(SUPABASE_URL + "/functions/v1/vaxel", {
      method: "POST",
      signal: AbortSignal.timeout(125000),
      headers: { apikey: SERVICE_KEY, Authorization: "Bearer " + SERVICE_KEY, "Content-Type": "application/json" },
      body: JSON.stringify({
        contract_version: 2,
        workspace: "zeus",
        klass: "sammanfatta",
        trace_id: traceId,
        prompt_version: intervju ? "zeus-dialog-v3-intervju" : extra ? "zeus-dialog-v2-cell" : "zeus-dialog-v1",
        idempotency_key: "dialog." + input.idempotency_key,
        exekverare: "zeus-dialog",
        request: {
          system: intervju ? intervjuSystem(intervju) : cellSystemPrompt(systemPrompt(input.contexts, missing), extra),
          messages: [{ role: "user", content: prompt }],
          max_tokens: intervju ? 2500 : 900,
        },
      }),
    });
  } catch {
    return problem(origin, 502, "model_unavailable", "Zeus nådde inte Växeln", traceId);
  }
  const data = await response.json().catch(() => null) as Record<string, unknown> | null;
  if (!response.ok || !data) {
    return problem(origin, response.status === 402 ? 402 : 502, "model_unavailable",
      "Zeus kunde inte få ett verifierat modellsvar", traceId);
  }
  const answer = extractAnswer(data.content);
  if (!answer) return problem(origin, 502, "model_unavailable", "modellen lämnade inget textsvar", traceId);
  let intervjuSvar: IntervjuSvar | null = null;
  if (intervju) {
    intervjuSvar = tolkaIntervju(answer, intervju);
    if (!intervjuSvar) return problem(origin, 502, "model_unavailable", "modellens svar gick inte att läsa, försök igen", traceId);
  }
  // Svaret läggs in i tråden med servernyckeln: bara Zeus får skriva svar (zeus_trad_svara, 196). Går det
  // inte returneras svaret ändå, med trad_svar_id null, så att sidan säger att det inte sparades.
  let tradSvarId: string | null = null;
  if (input.trad_id) {
    try {
      const saved = await rpc("zeus_trad_svara", { p_trad_id: input.trad_id, p_text: answer.slice(0, 20000), p_trace_id: traceId },
        "Bearer " + SERVICE_KEY, SERVICE_KEY) as Record<string, unknown> | null;
      tradSvarId = typeof saved?.meddelande_id === "string" ? saved.meddelande_id : null;
    } catch { tradSvarId = null; }
  }
  return json(origin, 200, {
    contract_version: CONTRACT_VERSION,
    answer: intervjuSvar ? intervjuSvar.fraga ?? "Sammanfattningen är klar." : answer,
    provider: data.provider,
    model: data.model,
    cost_sek: data.kostnad_sek,
    contexts: input.contexts,
    missing_contexts: missing,
    hoppade: Array.isArray(data.hoppade) ? data.hoppade : [],
    trace_id: traceId,
    ...(intervjuSvar ? { intervju: intervjuSvar } : {}),
    ...(input.trad_id ? { trad_svar_id: tradSvarId } : {}),
  });
});
