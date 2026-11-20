/**
 * P12 — Persona Switcher UI (AT-22, AT-23).
 * Wraps demo seat switching: close streams, clear cache, bump generation.
 */
export type PersonaLabel = "Admin" | "Kund A" | "Kund B";

export interface PersonaUiState {
  active: PersonaLabel;
  streamGeneration: number;
  cacheCleared: boolean;
  streamsClosed: boolean;
  sessionId: string;
}

export function createPersonaUi(
  initial: PersonaLabel,
  sessionId: string,
): PersonaUiState {
  return {
    active: initial,
    streamGeneration: 0,
    cacheCleared: true,
    streamsClosed: true,
    sessionId,
  };
}

export function switchPersonaUi(
  state: PersonaUiState,
  next: PersonaLabel,
  newSessionId: string,
): PersonaUiState {
  return {
    active: next,
    streamGeneration: state.streamGeneration + 1,
    cacheCleared: true,
    streamsClosed: true,
    sessionId: newSessionId,
  };
}

export function acceptPush(
  state: PersonaUiState,
  messageGeneration: number,
): boolean {
  return messageGeneration >= state.streamGeneration;
}
