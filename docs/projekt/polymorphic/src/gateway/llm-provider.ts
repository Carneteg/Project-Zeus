/**
 * N3 — Intent LLM provider boundary (Master §4.4).
 * Never receives DB handles, tools, or secret values — only text + schema hints.
 * Mock fallback when POLY_LLM_API_KEY / provider unset.
 * Gatekeeper structured path uses StructuredLLMClient (see structured-llm.ts);
 * outputHint "gatekeeper_envelope" returns guide-parity GatekeeperEnvelope JSON.
 */
export type LlmProviderKind = "mock" | "http";

export interface LlmStructuredRequest {
  requestId: string;
  system: string;
  user: string;
  /** Schema hint only — provider must not execute against DB. */
  outputHint: "intent_proposal" | "clarifying" | "gatekeeper_envelope";
}

export interface LlmStructuredResponse {
  provider: LlmProviderKind;
  simulated: boolean;
  text: string;
  usage?: { inputTokens: number; outputTokens: number };
}

export interface LlmProvider {
  readonly kind: LlmProviderKind;
  complete(req: LlmStructuredRequest): Promise<LlmStructuredResponse>;
}

function mockGatekeeperEnvelopeText(user: string): string {
  const vague =
    user.length < 40 ||
    /\b(bygg|skapa|gör|system|app|fixixa|ändra)\b/i.test(user);
  if (vague || /clarify|\?/i.test(user)) {
    return JSON.stringify({
      status: "CLARIFYING",
      domainDetected: "Custom_Hybrid",
      explanationToUser:
        "Preferensram krävs innan Genesis. Inga gissningar tillåts.",
      questions: [
        {
          id: "q_actors",
          question: "Vilka aktörer ska se olika vyer?",
          mappedAtom: "#Lens",
          options: ["Admin + kunder", "Bara admin", "Teamroller"],
        },
        {
          id: "q_status",
          question: "Behövs statusmaskin för livscykel?",
          mappedAtom: "StateMachine",
          options: ["Ja (Open→Done)", "Nej", "Ja med Cancel"],
        },
        {
          id: "q_pulse",
          question: "Automatiska regler vid händelser?",
          mappedAtom: "!Pulse",
          options: ["Ja", "Nej", "Senare"],
        },
      ],
    });
  }
  return JSON.stringify({
    status: "PATCH_PROPOSAL",
    explanationToUser: "Mock Gatekeeper patch proposal (provider boundary).",
    patch: {
      schemaVersion: "2.0.0",
      patchId: "patch_mock_provider_01",
      baseRevision: 1,
      operations: [],
    },
  });
}

export class MockLlmProvider implements LlmProvider {
  readonly kind = "mock" as const;

  async complete(req: LlmStructuredRequest): Promise<LlmStructuredResponse> {
    if (req.outputHint === "gatekeeper_envelope") {
      const text = mockGatekeeperEnvelopeText(req.user);
      return {
        provider: "mock",
        simulated: true,
        text,
        usage: { inputTokens: req.user.length, outputTokens: text.length },
      };
    }
    const clarifying =
      req.outputHint === "clarifying" ||
      /\?|eller|vilken|clarify/i.test(req.user);
    const text = clarifying
      ? JSON.stringify({
          state: "CLARIFYING",
          questions: [
            "Vilken entitet?",
            "Vilken egenskap?",
            "Nytt värde?",
            "Bekräfta patch?",
          ],
        })
      : JSON.stringify({
          state: "PROPOSED",
          summary: `Mock proposal for: ${req.user.slice(0, 80)}`,
        });
    return {
      provider: "mock",
      simulated: true,
      text,
      usage: { inputTokens: req.user.length, outputTokens: text.length },
    };
  }
}

/** POLY_LLM_ENDPOINT as-is; POLY_LLM_BASE_URL appends `/chat/completions` if missing. */
export function resolveLlmEndpoint(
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

/**
 * Optional HTTP provider. Reads key from env at call time; never logs the key.
 * Falls back to mock when unset or on network failure (demo-safe).
 */
export class HttpLlmProvider implements LlmProvider {
  readonly kind = "http" as const;
  private fallback = new MockLlmProvider();

  constructor(
    private readonly endpoint = resolveLlmEndpoint(),
    private readonly model = process.env.POLY_LLM_MODEL ?? "gpt-4o-mini",
  ) {}

  async complete(req: LlmStructuredRequest): Promise<LlmStructuredResponse> {
    const key = process.env.POLY_LLM_API_KEY;
    if (!key) return this.fallback.complete(req);
    try {
      const res = await fetch(this.endpoint, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          authorization: `Bearer ${key}`,
        },
        body: JSON.stringify({
          model: this.model,
          messages: [
            {
              role: "system",
              content: /json/i.test(req.system)
                ? req.system
                : `${req.system} Respond in valid JSON format.`,
            },
            { role: "user", content: req.user },
          ],
          response_format: { type: "json_object" },
        }),
      });
      if (!res.ok) return this.fallback.complete(req);
      const body = (await res.json()) as {
        choices?: Array<{ message?: { content?: string } }>;
        usage?: { prompt_tokens?: number; completion_tokens?: number };
      };
      const text = body.choices?.[0]?.message?.content ?? "{}";
      return {
        provider: "http",
        simulated: false,
        text,
        usage: {
          inputTokens: body.usage?.prompt_tokens ?? 0,
          outputTokens: body.usage?.completion_tokens ?? 0,
        },
      };
    } catch {
      return this.fallback.complete(req);
    }
  }
}

/** Mock by default. Paid HTTP only when POLY_LLM_API_KEY is non-empty (explicit opt-in). */
export function createLlmProvider(): LlmProvider {
  const key = (process.env.POLY_LLM_API_KEY ?? "").trim();
  if (key) return new HttpLlmProvider();
  return new MockLlmProvider();
}
