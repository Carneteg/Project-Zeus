/**
 * P2 — Demo persona switcher (AT-23).
 * Switch = new pre-authorized session; rights never accumulate across personas.
 * Closes streams, clears client cache buffers, bumps streamGeneration.
 */
import type { Id } from "../schema/dna-schema";
import type { DemoPersonaLabel, Principal } from "./principal";

export interface DemoPersonaSession {
  persona: DemoPersonaLabel;
  principal: Principal;
  streamGeneration: number;
  /** True while this session is the active push/query context. */
  active: boolean;
}

export interface PersonaSwitchResult {
  previous: DemoPersonaSession;
  next: DemoPersonaSession;
  invalidate: {
    closeStreams: true;
    clearClientCache: true;
    discardBelowGeneration: number;
  };
}

export interface PersonaCatalogEntry {
  label: DemoPersonaLabel;
  /** Fresh principal template for that demo seat (server-minted). */
  mintPrincipal: (sessionId: string) => Principal;
}

/**
 * Build the three MVP demo seats. Each call to switch mints a new sessionId
 * so capabilities from the previous persona cannot leak (AT-23).
 */
export function createPersonaSwitcher(
  catalog: readonly PersonaCatalogEntry[],
  initial: DemoPersonaLabel,
  newSessionId: () => string = defaultSessionId,
): {
  current(): DemoPersonaSession;
  switchTo(label: DemoPersonaLabel): PersonaSwitchResult;
} {
  const byLabel = new Map(catalog.map((c) => [c.label, c]));
  if (!byLabel.has(initial)) {
    throw new Error(`unknown initial persona ${initial}`);
  }
  let current = mintSession(byLabel.get(initial)!, 0, newSessionId());

  return {
    current: () => ({ ...current, principal: { ...current.principal } }),
    switchTo(label: DemoPersonaLabel): PersonaSwitchResult {
      const entry = byLabel.get(label);
      if (!entry) {
        throw new Error(`unknown persona ${label}`);
      }
      const previous: DemoPersonaSession = {
        ...current,
        active: false,
        principal: { ...current.principal },
      };
      const nextGen = current.streamGeneration + 1;
      current = mintSession(entry, nextGen, newSessionId());
      return {
        previous,
        next: { ...current, principal: { ...current.principal } },
        invalidate: {
          closeStreams: true,
          clearClientCache: true,
          discardBelowGeneration: nextGen,
        },
      };
    },
  };
}

function mintSession(
  entry: PersonaCatalogEntry,
  streamGeneration: number,
  sessionId: string,
): DemoPersonaSession {
  const principal = entry.mintPrincipal(sessionId);
  if (principal.personaLabel !== entry.label) {
    throw new Error(
      `persona mint mismatch: expected ${entry.label}, got ${principal.personaLabel}`,
    );
  }
  if (principal.sessionId !== sessionId) {
    throw new Error("persona mint must use the provided sessionId");
  }
  return {
    persona: entry.label,
    principal,
    streamGeneration,
    active: true,
  };
}

function defaultSessionId(): string {
  return `sess_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 10)}`;
}

/** Drop push messages whose generation is older than the active session. */
export function acceptStreamGeneration(
  active: DemoPersonaSession,
  messageGeneration: number,
): boolean {
  return active.active && messageGeneration >= active.streamGeneration;
}

export function workspaceIdOrThrow(principal: Principal): Id {
  if (principal.memberships.length !== 1) {
    throw new Error("demo principal must have exactly one workspace membership");
  }
  return principal.memberships[0].workspaceId;
}
