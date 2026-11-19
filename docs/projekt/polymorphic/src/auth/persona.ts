/**
 * Polymorphic P2 — Persona switcher (AT-23).
 * Switch = new pre-authorized demo session. Old rights do not accumulate.
 * Streams close, caches clear, streamGeneration increments.
 */

import type { Id } from "../schema/dna-schema";
import { deny, type AuthDecision, type Principal } from "./principal";
import { requireCapabilities } from "./capabilities";
import type { Capability } from "../schema/dna-schema";

export type DemoPersona = "Admin" | "Kund_A" | "Kund_B";

export interface DemoSeat {
  persona: DemoPersona;
  /** Fully formed principal for that seat (server-issued). */
  principal: Principal;
}

export interface PersonaSwitchResult {
  decision: AuthDecision;
  /** New principal when allowed; undefined on deny. */
  principal?: Principal;
  /** Generation that clients must use; messages with lower gen are dropped. */
  streamGeneration?: number;
  /** Side effects the runtime must apply. */
  effects?: {
    closeStreams: true;
    clearClientCache: true;
    discardBufferedEvents: true;
  };
}

/**
 * Switch to another pre-authorized demo seat.
 * Caller must hold demo:persona_switch. Target seat must share tenant.
 * Returns a NEW principal object; previous session rights are not merged.
 */
export function switchPersona(
  current: Principal,
  capabilities: ReadonlySet<Capability>,
  seats: readonly DemoSeat[],
  targetPersona: DemoPersona,
  newSessionId: Id,
): PersonaSwitchResult {
  const cap = requireCapabilities(capabilities, ["demo:persona_switch"]);
  if (!cap.allowed) {
    return { decision: cap };
  }

  const seat = seats.find((s) => s.persona === targetPersona);
  if (!seat) {
    return {
      decision: deny(
        "CAPABILITY_DENIED",
        `No pre-authorized demo seat for persona ${targetPersona}`,
        `persona:${targetPersona}`,
      ),
    };
  }

  if (seat.principal.tenantId !== current.tenantId) {
    return {
      decision: deny(
        "TENANT_MISMATCH",
        "Demo seat tenant does not match current principal",
      ),
    };
  }

  const nextGen = current.streamGeneration + 1;
  const principal: Principal = {
    subject: seat.principal.subject,
    tenantId: seat.principal.tenantId,
    sessionId: newSessionId,
    memberships: seat.principal.memberships.map((m) => ({
      ...m,
      roleIds: [...m.roleIds],
      persona: targetPersona,
    })),
    streamGeneration: nextGen,
  };

  return {
    decision: { allowed: true },
    principal,
    streamGeneration: nextGen,
    effects: {
      closeStreams: true,
      clearClientCache: true,
      discardBufferedEvents: true,
    },
  };
}

/** Drop events/messages from a prior stream generation (AT-23). */
export function acceptStreamGeneration(
  principal: Principal,
  messageGeneration: number,
): AuthDecision {
  if (messageGeneration < principal.streamGeneration) {
    return deny(
      "STALE_STREAM_GENERATION",
      "Message generation older than principal streamGeneration",
    );
  }
  if (messageGeneration > principal.streamGeneration) {
    return deny(
      "STALE_STREAM_GENERATION",
      "Message generation ahead of principal streamGeneration",
    );
  }
  return { allowed: true };
}
