import {
  CONTRACT_VERSION, compactContext, contextPath, extractAnswer, systemPrompt,
  type Context, type DialogRequest, validateDialogRequest,
} from "./core.ts";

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

async function rest(path: string, auth: string, init: RequestInit = {}): Promise<unknown> {
  const response = await fetch(SUPABASE_URL + "/rest/v1/" + path, {
    ...init,
    headers: { apikey: ANON_KEY, Authorization: auth, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  const text = await response.text();
  if (!response.ok) throw new Error("context");
  return text ? JSON.parse(text) : null;
}

async function rpc(name: string, args: Record<string, unknown>, auth: string): Promise<unknown> {
  return await rest("rpc/" + name, auth, { method: "POST", body: JSON.stringify(args) });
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
  if (missing.length === input.contexts.length) {
    return problem(origin, 503, "context_unavailable", "vald Zeus-kontext kunde inte hämtas", traceId);
  }

  const promptText = "VERIFIERAD ZEUS-KONTEXT (JSON):\n" + compactContext(found) +
    "\n\nFRÅGA FRÅN TOBIAS:\n" + input.question.trim();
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
        prompt_version: "zeus-dialog-v1",
        idempotency_key: "dialog." + input.idempotency_key,
        exekverare: "zeus-dialog",
        request: {
          system: systemPrompt(input.contexts, missing),
          messages: [{ role: "user", content: promptText }],
          max_tokens: 1600,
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
  return json(origin, 200, {
    contract_version: CONTRACT_VERSION,
    answer,
    provider: data.provider,
    model: data.model,
    cost_sek: data.kostnad_sek,
    contexts: input.contexts,
    missing_contexts: missing,
    hoppade: Array.isArray(data.hoppade) ? data.hoppade : [],
    trace_id: traceId,
  });
});
