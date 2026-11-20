/**
 * P9 — Intent / Correction UI state machine (pairs with P3 gatekeeper).
 * Never creates proposal/commit while clarifying (AT-03).
 */
export type UiIntentState = "idle" | "clarifying" | "proposed" | "rejected";

export interface UiQuestion {
  id: string;
  text: string;
  options: Array<{ id: string; label: string }>;
}

export interface IntentUiModel {
  state: UiIntentState;
  sessionId?: string;
  questions: UiQuestion[];
  answers: Record<string, string>;
  proposalId?: string;
  canCommit: boolean;
}

export function initialIntentUi(): IntentUiModel {
  return {
    state: "idle",
    questions: [],
    answers: {},
    canCommit: false,
  };
}

export function applyClarifying(
  model: IntentUiModel,
  sessionId: string,
  questions: UiQuestion[],
): IntentUiModel {
  return {
    ...model,
    state: "clarifying",
    sessionId,
    questions,
    canCommit: false,
    proposalId: undefined,
  };
}

export function applyProposed(
  model: IntentUiModel,
  proposalId: string,
): IntentUiModel {
  if (model.state === "clarifying" && Object.keys(model.answers).length === 0) {
    // AT-03: cannot jump
    return { ...model, canCommit: false };
  }
  return {
    ...model,
    state: "proposed",
    proposalId,
    canCommit: true,
  };
}

export function answerQuestion(
  model: IntentUiModel,
  questionId: string,
  optionId: string,
): IntentUiModel {
  if (model.state !== "clarifying") return model;
  return {
    ...model,
    answers: { ...model.answers, [questionId]: optionId },
    canCommit: false,
  };
}
