/** Routningsdata för koda-liten i Växelns egna prov (spår 2 / hälsa 341: minst två familjer). */
export const KODA_LITEN_ROUTING = [
  { klass: "koda-liten", ordning: 1, provider: "anthropic", model: "claude-sonnet-5-5" },
  { klass: "koda-liten", ordning: 2, provider: "openai", model: "gpt-6.1-sol" },
] as const;
