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

export class SessionStore {
  private sessions = new Map<string, Principal>();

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

  /** Issue a pre-authorized demo seat. Persona is server-chosen, never client-spoofed later. */
  bootstrapDemoSeat(seat: DemoSeatKey = "admin"): Principal {
    const spec = SEAT_SPECS[seat] ?? SEAT_SPECS.admin;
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
   */
  switchDemoSeat(sessionId: string, seat: DemoSeatKey): Principal | undefined {
    const current = this.sessions.get(sessionId);
    if (!current) return undefined;
    const spec = SEAT_SPECS[seat] ?? SEAT_SPECS.admin;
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
