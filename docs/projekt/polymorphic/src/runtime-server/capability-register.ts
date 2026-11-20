/**
 * P6 — Bridge / atom capability register (Master §10.3, AT-17–19 companion).
 * Invoking a bridge requires the named capability; demo mocks stay badged.
 */
import type { Capability, Id } from "../schema/dna-schema";
import { hasCapability } from "../auth/capabilities";
import { MOCK_BADGE } from "./outbox";

export interface BridgeRegistration {
  bridgeId: Id;
  atom: string;
  requiredCapability: Capability;
  simulatedInDemo: boolean;
  envClass: "demo" | "pilot" | "production";
}

export class CapabilityRegisterError extends Error {
  constructor(
    public readonly code: "CAPABILITY_DENIED" | "BRIDGE_NOT_FOUND" | "PRECONDITION_FAILED",
    message: string,
  ) {
    super(message);
  }
}

export class CapabilityRegister {
  private bridges = new Map<Id, BridgeRegistration>();

  register(reg: BridgeRegistration): void {
    if (reg.envClass === "production" && reg.simulatedInDemo) {
      throw new CapabilityRegisterError(
        "PRECONDITION_FAILED",
        "production bridge cannot be simulatedInDemo",
      );
    }
    this.bridges.set(reg.bridgeId, { ...reg });
  }

  get(bridgeId: Id): BridgeRegistration | undefined {
    const b = this.bridges.get(bridgeId);
    return b ? { ...b } : undefined;
  }

  /**
   * Authorize invoke. Returns payload envelope; demo always forces mock badge.
   */
  authorizeInvoke(args: {
    bridgeId: Id;
    granted: ReadonlySet<Capability>;
    payload: Record<string, unknown>;
  }): { bridgeId: Id; atom: string; payload: Record<string, unknown> } {
    const reg = this.bridges.get(args.bridgeId);
    if (!reg) {
      throw new CapabilityRegisterError(
        "BRIDGE_NOT_FOUND",
        `bridge ${args.bridgeId}`,
      );
    }
    if (!hasCapability(args.granted, reg.requiredCapability)) {
      throw new CapabilityRegisterError(
        "CAPABILITY_DENIED",
        `Missing ${reg.requiredCapability} for ${reg.bridgeId}`,
      );
    }
    const payload = { ...args.payload };
    if (reg.simulatedInDemo) {
      payload._simulationBadge = MOCK_BADGE;
    }
    return { bridgeId: reg.bridgeId, atom: reg.atom, payload };
  }
}
