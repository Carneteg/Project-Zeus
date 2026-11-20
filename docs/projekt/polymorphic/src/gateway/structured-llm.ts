/**
 * Structured LLM client for Active Gatekeeper envelopes (guide §6).
 * Mock-safe without API key (HeuristicStructuredLLM). Optional keyed HTTP path
 * via POLY_LLM_API_KEY — fail-closed on transport/parse errors (no silent DNA guess).
 * Never logs the key. No Anthropic SDK dependency (fetch + JSON object mode).
 */
import {
  GatekeeperGateway,
  HeuristicStructuredLLM,
  parseGatekeeperEnvelope,
  type StructuredLLMClient,
} from "../runtime-server/gatekeeper-gateway";

const GATEKEEPER_JSON_HINT = `
Return ONLY a JSON object matching GatekeeperEnvelope:
- status: "CLARIFYING" | "READY_TO_PROJECT" | "PATCH_PROPOSAL"
- CLARIFYING: domainDetected, explanationToUser, questions[3..4] with id, question, mappedAtom, options[]
- READY_TO_PROJECT: domainDetected, explanationToUser, dnaWorkspace (schemaVersion "2.0.0")
- PATCH_PROPOSAL: explanationToUser, patch { schemaVersion, patchId, baseRevision, operations }
Never emit application source code.
`.trim();

/** Resolve OpenAI-compatible chat completions URL. POLY_LLM_ENDPOINT wins as-is;
 * POLY_LLM_BASE_URL appends `/chat/completions` when missing (avoid 404/405 on base). */
export function resolveStructuredLlmEndpoint(
  endpoint = process.env.POLY_LLM_ENDPOINT,
  baseUrl = process.env.POLY_LLM_BASE_URL,
): string {
  if (endpoint?.trim()) return endpoint.trim();
  if (baseUrl?.trim()) {
    const base = baseUrl.trim().replace(/\/$/, "");
    return base.endsWith("/chat/completions")
      ? base
      : `${base}/chat/completions`;
  }
  return "https://api.openai.com/v1/chat/completions";
}

function llmEndpoint(): string {
  return resolveStructuredLlmEndpoint();
}

function llmModel(): string {
  return process.env.POLY_LLM_MODEL ?? "gpt-4o-mini";
}

function apiKeyFromEnv(): string | undefined {
  const k = process.env.POLY_LLM_API_KEY?.trim();
  return k || undefined;
}

/**
 * Optional keyed StructuredLLMClient. Throws on missing key, HTTP failure,
 * or envelope that fails parseGatekeeperEnvelope (fail-closed / default-deny).
 */
export class StructuredHttpLlmClient implements StructuredLLMClient {
  constructor(
    private readonly endpoint = llmEndpoint(),
    private readonly model = llmModel(),
    private readonly apiKey = apiKeyFromEnv(),
  ) {
    if (!this.apiKey) {
      throw new Error("POLY_LLM_API_KEY required for StructuredHttpLlmClient");
    }
  }

  async completeJson<T>(params: {
    systemPrompt: string;
    userPrompt: string;
    schemaName: string;
  }): Promise<T> {
    const key = this.apiKey!;
    const system = `${params.systemPrompt}\n\n${GATEKEEPER_JSON_HINT}\nschemaName=${params.schemaName}`;
    let res: Response;
    try {
      res = await fetch(this.endpoint, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          authorization: `Bearer ${key}`,
        },
        body: JSON.stringify({
          model: this.model,
          messages: [
            { role: "system", content: system },
            { role: "user", content: params.userPrompt },
          ],
          response_format: { type: "json_object" },
        }),
        signal: AbortSignal.timeout(15_000),
      });
    } catch (err) {
      throw new Error(`Structured LLM transport failed: ${String(err)}`);
    }
    if (!res.ok) {
      throw new Error(`Structured LLM HTTP ${res.status}`);
    }
    const body = (await res.json()) as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    const text = body.choices?.[0]?.message?.content;
    if (!text || typeof text !== "string") {
      throw new Error("Structured LLM returned empty content");
    }
    let parsed: unknown;
    try {
      parsed = JSON.parse(text);
    } catch {
      throw new Error("Structured LLM returned non-JSON content");
    }
    // Fail-closed structural parity before GatekeeperGateway compile checks
    return parseGatekeeperEnvelope(parsed) as T;
  }
}

/** Prefer heuristic mock when unset; keyed HTTP only when POLY_LLM_API_KEY is set. */
export function createStructuredLlmClient(): StructuredLLMClient {
  if (apiKeyFromEnv()) {
    return new StructuredHttpLlmClient();
  }
  return new HeuristicStructuredLLM();
}

export function structuredLlmMode(): "heuristic" | "http" {
  return apiKeyFromEnv() ? "http" : "heuristic";
}

/** Guide/HTTP default: env-selected structured client (mock-safe without key). */
export function createEnvGatekeeper(): GatekeeperGateway {
  return new GatekeeperGateway(createStructuredLlmClient());
}
