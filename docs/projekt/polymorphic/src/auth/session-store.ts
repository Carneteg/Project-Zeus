/**
 * Server-side session store (P2). Client tokens only look up sessions — never grant roles.
 */
import { randomUUID } from "node:crypto";
import type { Principal } from "./principal";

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

  /** Demo bootstrap: Admin in ws_demo. */
  bootstrapDemoAdmin(): Principal {
    return this.issue({
      subject: "demo-admin",
      tenantId: "tenant_demo",
      memberships: [
        {
          workspaceId: "ws_demo",
          tenantId: "tenant_demo",
          roleIds: ["role_admin"],
          persona: "Admin",
          subjectNodeIds: ["node_admin"],
        },
      ],
    });
  }
}
