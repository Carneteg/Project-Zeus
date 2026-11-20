/**
 * N3 — Intent LLM provider boundary (Master §4.4).
 * Never receives DB handles, tools, or secret values — only text + schema hints.
 * Mock fallback when POLY_LLM_API_KEY / provider unset.
 */
export type LlmProviderKind = "mock" | "http";

export interface LlmStructuredRequest {
  requestId: string;
  system: string;
  user: string;
  /** Schema hint only — provider must not execute against DB. */
  outputHint: "intent_proposal" | "clarifying";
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

export class MockLlmProvider implements LlmProvider {
  readonly kind = "mock" as const;

  async complete(req: LlmStructuredRequest): Promise<LlmStructuredResponse> {
    const clarifying = /\?|eller|vilken|clarify/i.test(req.user);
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

/**
 * Optional HTTP provider. Reads key from env at call time; never logs the key.
 * Falls back to mock when unset or on network failure (demo-safe).
 */
export class HttpLlmProvider implements LlmProvider {
  readonly kind = "http" as const;
  private fallback = new MockLlmProvider();

  constructor(
    private readonly endpoint =
      process.env.POLY_LLM_ENDPOINT ?? "https://api.openai.com/v1/chat/completions",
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

export function createLlmProvider(): LlmProvider {
  if (process.env.POLY_LLM_API_KEY) return new HttpLlmProvider();
  return new MockLlmProvider();
}
