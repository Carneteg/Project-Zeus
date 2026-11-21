/**
 * Server-side session store (P2). Client tokens only look up sessions — never grant roles.
 */
import { randomUUID } from "node:crypto";
import type { Principal } from "./principal";

export type DemoSeatKey = "admin" | "kund_a" | "kund_b";

const SEAT_SPECS: Record<
  DemoSeatKey,
  {
    subject: string;
    persona: "Admin" | "Kund_A" | "Kund_B";
    roleIds: string[];
    subjectNodeIds: string[];
  }
> = {
  admin: {
    subject: "demo-admin",
    persona: "Admin",
    roleIds: ["role_admin"],
    subjectNodeIds: ["node_user_admin", "node_admin"],
  },
  kund_a: {
    subject: "demo-kund-a",
    persona: "Kund_A",
    roleIds: ["role_customer"],
    subjectNodeIds: ["node_user_kund_a"],
  },
  kund_b: {
    subject: "demo-kund-b",
    persona: "Kund_B",
    roleIds: ["role_customer"],
    subjectNodeIds: ["node_user_kund_b"],
  },
};

export class DemoSeatDeniedError extends Error {
  readonly code = "CAPABILITY_DENIED";
  constructor(message: string) {
    super(message);
    this.name = "DemoSeatDeniedError";
  }
}

function envAllowsAdminMint(): boolean {
  return (process.env.POLY_DEMO_ALLOW_ADMIN_MINT ?? "").trim() === "1";
}

export class SessionStore {
  private sessions = new Map<string, Principal>();
  /** Open admin mint count this process (Hosting: at most one unless env unlock). */
  private adminMints = 0;

  issue(partial: Omit<Principal, "sessionId" | "streamGeneration"> & {
    sessionId?: string;
    streamGeneration?: number;
  }): Principal {
    const sessionId = partial.sessionId ?? `sess_${randomUUID()}`;
    const principal: Principal = {
      subject: partial.subject,
      tenantId: partial.tenantId,
      sessionId,
      memberships: structuredClone(partial.memberships),
      streamGeneration: partial.streamGeneration ?? 1,
    };
    this.sessions.set(sessionId, principal);
    return structuredClone(principal);
  }

  get(sessionId: string): Principal | undefined {
    const p = this.sessions.get(sessionId);
    return p ? structuredClone(p) : undefined;
  }

  revoke(sessionId: string): boolean {
    return this.sessions.delete(sessionId);
  }

  /**
   * Issue a pre-authorized demo seat.
   * Admin mint: Hosting fail-closed — requires POLY_DEMO_ALLOW_ADMIN_MINT=1
   * (no cold-process first-caller free mint).
   */
  bootstrapDemoSeat(seat: DemoSeatKey = "admin"): Principal {
    if (seat === "admin") {
      if (!envAllowsAdminMint()) {
        throw new DemoSeatDeniedError(
          "Admin demo seat mint locked (set POLY_DEMO_ALLOW_ADMIN_MINT=1 for tests/local)",
        );
      }
      this.adminMints += 1;
    }
    const spec = SEAT_SPECS[seat];
    if (!spec) {
      throw new DemoSeatDeniedError(`Unknown demo seat: ${String(seat)}`);
    }
    return this.issue({
      subject: spec.subject,
      tenantId: "tenant_demo",
      memberships: [
        {
          workspaceId: "ws_demo",
          tenantId: "tenant_demo",
          roleIds: [...spec.roleIds],
          persona: spec.persona,
          subjectNodeIds: [...spec.subjectNodeIds],
        },
      ],
    });
  }

  /** Demo bootstrap: Admin in ws_demo. */
  bootstrapDemoAdmin(): Principal {
    return this.bootstrapDemoSeat("admin");
  }

  /**
   * Switch an existing authenticated session to another demo seat (AT-23).
   * Same sessionId; streamGeneration bumps. Rights do not accumulate.
   * Switch into admin requires unlock env or an already-admin session.
   */
  switchDemoSeat(sessionId: string, seat: DemoSeatKey): Principal | undefined {
    const current = this.sessions.get(sessionId);
    if (!current) return undefined;
    const currentPersona = String(current.memberships[0]?.persona ?? "");
    const alreadyAdmin = currentPersona.toLowerCase() === "admin";
    if (seat === "admin" && !alreadyAdmin && !envAllowsAdminMint()) {
      throw new DemoSeatDeniedError(
        "Cannot switch to admin demo seat without POLY_DEMO_ALLOW_ADMIN_MINT=1",
      );
    }
    const spec = SEAT_SPECS[seat];
    if (!spec) {
      throw new DemoSeatDeniedError(`Unknown demo seat: ${String(seat)}`);
    }
    const next: Principal = {
      subject: spec.subject,
      tenantId: current.tenantId,
      sessionId,
      memberships: [
        {
          workspaceId: "ws_demo",
          tenantId: "tenant_demo",
          roleIds: [...spec.roleIds],
          persona: spec.persona,
          subjectNodeIds: [...spec.subjectNodeIds],
        },
      ],
      streamGeneration: current.streamGeneration + 1,
    };
    this.sessions.set(sessionId, next);
    return structuredClone(next);
  }
}
