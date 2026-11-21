/**
 * Single-Genesis helpers (CURSOR_MASTER_BUILD_GUIDE §1 rule 2).
 * Forma en gång → genesisLocked; vidare ändringar via /api/patch/*.
 */
import type { DNAPatch, DNAWorkspace, ExecutionTelemetry } from "../schema/dna-schema";
import { isAmbiguousIntent, type IntentOutcome } from "../control-plane/proposal";

export type GuideClarifyingEnvelope = {
  status: "CLARIFYING";
  domainDetected: string;
  explanationToUser: string;
  questions: Array<{
    id: string;
    question: string;
    mappedAtom: string;
    options: string[];
  }>;
};

export type GuideReadyEnvelope = {
  status: "READY_TO_PROJECT";
  domainDetected: string;
  explanationToUser: string;
  dnaWorkspace: DNAWorkspace;
};

export type GuidePatchEnvelope = {
  status: "PATCH_PROPOSAL";
  explanationToUser: string;
  patch: DNAPatch;
};

export type GuideGatekeeperEnvelope =
  | GuideClarifyingEnvelope
  | GuideReadyEnvelope
  | GuidePatchEnvelope;

export function detectDomain(prompt: string): string {
  const p = prompt.toLowerCase();
  if (/padel|bana|court|bokning|booking/.test(p)) return "Facility_Booking";
  if (/crm|kund|lead/.test(p)) return "CRM_Sales";
  return "Custom_Hybrid";
}

export function clarifyingFromOutcome(
  outcome: Extract<IntentOutcome, { state: "CLARIFYING" }>,
  prompt: string,
): GuideClarifyingEnvelope {
  return {
    status: "CLARIFYING",
    domainDetected: detectDomain(prompt),
    explanationToUser:
      "Avsikten är tvetydig. Svara på kryssfrågorna innan Genesis (AT-03).",
    questions: outcome.questions.map((q) => ({
      id: q.id,
      question: q.text,
      mappedAtom: "#Lens",
      options: q.options.map((o) => o.label),
    })),
  };
}

export function padelClarifyEnvelope(prompt: string): GuideClarifyingEnvelope {
  return {
    status: "CLARIFYING",
    domainDetected: detectDomain(prompt),
    explanationToUser: "Innan jag projicerar padelhallen behöver jag 3 snabba val:",
    questions: [
      {
        id: "q_lens",
        question: "Vilken huvudvy?",
        mappedAtom: "#Lens",
        options: ["Grid", "Timeline"],
      },
      {
        id: "q_pay",
        question: "Betalning?",
        mappedAtom: "Atom.Finance",
        options: ["Swish", "Fortnox MCP"],
      },
      {
        id: "q_rules",
        question: "Väderregler?",
        mappedAtom: "!Pulse",
        options: ["Ja", "Nej"],
      },
    ],
  };
}

export function readyEnvelope(dna: DNAWorkspace, prompt: string): GuideReadyEnvelope {
  return {
    status: "READY_TO_PROJECT",
    domainDetected: detectDomain(prompt),
    explanationToUser:
      "Genesis projicerad. Workspace är låst (Single-Genesis). Använd /api/patch/propose.",
    dnaWorkspace: dna,
  };
}

export function intentShouldClarify(
  prompt: string,
  answeredPreferences?: Record<string, string>,
): boolean {
  if (answeredPreferences && Object.keys(answeredPreferences).length >= 3) {
    return false;
  }
  return isAmbiguousIntent(prompt) || !answeredPreferences;
}

export function emptyTelemetry(): ExecutionTelemetry {
  return { tLlmMs: 0, tValidateMs: 0 };
}

export function lockDna(dna: DNAWorkspace): DNAWorkspace {
  return {
    ...dna,
    metadata: {
      ...dna.metadata,
      genesisLocked: true,
    },
  };
}
