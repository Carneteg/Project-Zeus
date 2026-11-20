/**
 * P3 — Intent / Proposal gatekeeper (Master §8.3, AT-03).
 * Ambiguous intent → CLARIFYING with 3–4 cross-questions.
 * No proposal (and thus no preview/commit) before an unambiguous choice.
 */
import type { Id } from "../schema/dna-schema";

export type IntentMode = "CREATE" | "CORRECT" | "EXTEND";

export type IntentSessionState =
  | "RECEIVED"
  | "CLARIFYING"
  | "PROPOSED"
  | "REJECTED";

export interface IntentOption {
  id: string;
  label: string;
}

export interface IntentQuestion {
  id: string;
  text: string;
  options: IntentOption[];
}

export interface IntentRequest {
  requestId: string;
  mode: IntentMode;
  input: string;
  clientCapabilities: string[];
  /** Prior answers when continuing a clarifying session. */
  sessionId?: string;
  answers?: Record<string, string>;
}

export interface ClarifyingResponse {
  requestId: string;
  sessionId: string;
  state: "CLARIFYING";
  questions: IntentQuestion[];
}

export interface ProposalResponse {
  requestId: string;
  sessionId: string;
  state: "PROPOSED";
  proposalId: string;
  baseRevision: number;
  schemaVersion: "2.0.0";
  candidateSummary: string;
  expiresAt: string;
}

export interface RejectedResponse {
  requestId: string;
  sessionId: string;
  state: "REJECTED";
  reason: string;
}

export type IntentOutcome =
  | ClarifyingResponse
  | ProposalResponse
  | RejectedResponse;

export interface IntentSessionRecord {
  sessionId: string;
  requestId: string;
  mode: IntentMode;
  input: string;
  state: IntentSessionState;
  questions: IntentQuestion[];
  answers: Record<string, string>;
  proposalId?: string;
  baseRevision: number;
  createdAt: string;
}

const AMBIGUITY_MARKERS = [
  /eller/i,
  /\b(kanske|maybe|perhaps)\b/i,
  /\?/,
  /\b(och\/eller|and\/or)\b/i,
  /\b(välja|choose|decide)\b/i,
];

/**
 * Heuristic ambiguity for the MVP gatekeeper.
 * Ö-13 (skip clarification for low-risk) is NOT enabled — always clarify when ambiguous.
 */
export function isAmbiguousIntent(input: string): boolean {
  const trimmed = input.trim();
  if (trimmed.length < 12) return true;
  return AMBIGUITY_MARKERS.some((re) => re.test(trimmed));
}

function defaultQuestions(input: string): IntentQuestion[] {
  return [
    {
      id: "q_payment",
      text: "Hur ska betalning hanteras?",
      options: [
        { id: "pay_now", label: "Betala vid bokning" },
        { id: "pay_later", label: "Betala på plats" },
        { id: "pay_none", label: "Ingen betalning i MVP" },
      ],
    },
    {
      id: "q_actors",
      text: "Vilka huvudroller behövs?",
      options: [
        { id: "admin_customer", label: "Admin + kund" },
        { id: "admin_only", label: "Bara admin" },
        { id: "multi_tenant", label: "Flera kundkonton" },
      ],
    },
    {
      id: "q_scope",
      text: `Vad är första leveransen för: "${input.slice(0, 48)}"?`,
      options: [
        { id: "seed_demo", label: "Seedad demo" },
        { id: "empty_schema", label: "Tomt schema först" },
        { id: "import_existing", label: "Importera befintlig data" },
      ],
    },
    {
      id: "q_theme",
      text: "Vilket tema ska demot använda?",
      options: [
        { id: "nordic", label: "Nordic_Light" },
        { id: "slate", label: "Enterprise_Slate" },
        { id: "apple", label: "Apple_Minimal" },
      ],
    },
  ];
}

function newId(prefix: string): string {
  return `${prefix}_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`;
}

export class IntentGatekeeper {
  private sessions = new Map<string, IntentSessionRecord>();

  constructor(
    private readonly getBaseRevision: () => number = () => 0,
    private readonly nowMs: () => number = () => Date.now(),
  ) {}

  /**
   * AT-03: ambiguous → CLARIFYING; skipping answers while clarifying yields no proposal.
   */
  handle(req: IntentRequest): IntentOutcome {
    if (!req.clientCapabilities.includes("dna-2.0.0")) {
      const sessionId = req.sessionId ?? newId("is");
      return {
        requestId: req.requestId,
        sessionId,
        state: "REJECTED",
        reason: "clientCapabilities must include dna-2.0.0",
      };
    }

    let session = req.sessionId
      ? this.sessions.get(req.sessionId)
      : undefined;

    if (!session) {
      const sessionId = newId("is");
      const ambiguous = isAmbiguousIntent(req.input);
      session = {
        sessionId,
        requestId: req.requestId,
        mode: req.mode,
        input: req.input,
        state: ambiguous ? "CLARIFYING" : "RECEIVED",
        questions: ambiguous ? defaultQuestions(req.input) : [],
        answers: {},
        baseRevision: this.getBaseRevision(),
        createdAt: new Date(this.nowMs()).toISOString(),
      };
      this.sessions.set(sessionId, session);

      if (ambiguous) {
        return {
          requestId: req.requestId,
          sessionId,
          state: "CLARIFYING",
          questions: session.questions,
        };
      }
      return this.promoteToProposed(session, req.requestId);
    }

    if (session.state === "PROPOSED" && session.proposalId) {
      return {
        requestId: req.requestId,
        sessionId: session.sessionId,
        state: "PROPOSED",
        proposalId: session.proposalId,
        baseRevision: session.baseRevision,
        schemaVersion: "2.0.0",
        candidateSummary: summarize(session),
        expiresAt: new Date(this.nowMs() + 15 * 60_000).toISOString(),
      };
    }

    if (session.state === "CLARIFYING") {
      const answers = { ...session.answers, ...(req.answers ?? {}) };
      session.answers = answers;

      // Attempt to skip without answering → stay CLARIFYING (AT-03)
      const required = session.questions.map((q) => q.id);
      const missing = required.filter((id) => !answers[id]);
      if (missing.length > 0) {
        return {
          requestId: req.requestId,
          sessionId: session.sessionId,
          state: "CLARIFYING",
          questions: session.questions.filter((q) => missing.includes(q.id)),
        };
      }

      // Validate option ids
      for (const q of session.questions) {
        const chosen = answers[q.id];
        if (!q.options.some((o) => o.id === chosen)) {
          return {
            requestId: req.requestId,
            sessionId: session.sessionId,
            state: "CLARIFYING",
            questions: [q],
          };
        }
      }

      return this.promoteToProposed(session, req.requestId);
    }

    return this.promoteToProposed(session, req.requestId);
  }

  /** Hard rule: proposals are not patches and cannot be committed directly. */
  assertNotCommitable(proposal: ProposalResponse): void {
    if ((proposal as unknown as { patchId?: string }).patchId) {
      throw new Error("Proposal must not carry a patchId");
    }
  }

  getSession(sessionId: string): IntentSessionRecord | undefined {
    return this.sessions.get(sessionId);
  }

  private promoteToProposed(
    session: IntentSessionRecord,
    requestId: string,
  ): ProposalResponse {
    session.state = "PROPOSED";
    session.proposalId = session.proposalId ?? newId("prop");
    session.baseRevision = this.getBaseRevision();
    return {
      requestId,
      sessionId: session.sessionId,
      state: "PROPOSED",
      proposalId: session.proposalId,
      baseRevision: session.baseRevision,
      schemaVersion: "2.0.0",
      candidateSummary: summarize(session),
      expiresAt: new Date(this.nowMs() + 15 * 60_000).toISOString(),
    };
  }
}

function summarize(session: IntentSessionRecord): string {
  const bits = Object.entries(session.answers)
    .map(([k, v]) => `${k}=${v}`)
    .join(", ");
  return bits
    ? `${session.mode}: ${session.input.slice(0, 40)} (${bits})`
    : `${session.mode}: ${session.input.slice(0, 80)}`;
}

export type WorkspaceId = Id;
