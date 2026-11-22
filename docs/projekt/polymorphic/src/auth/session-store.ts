/**
 * Server-side session store (P2). Client tokens only look up sessions — never grant roles.
 * Bounded in-memory store: max size, TTL, and mint rate limit (Hosting DoS bound).
 */
import { randomUUID } from "node:crypto";
import type { Principal } from "./principal";

export type DemoSeatKey = "admin" | "kund_a" | "kund_b";

/** Cap live demo sessions per process. */
export const SESSION_MAX = 64;
/** Demo session TTL (ms). */
export const SESSION_TTL_MS = 2 * 60 * 60 * 1000;
/** Max demo seat mints per rolling window. */
export const SESSION_MINT_RATE_MAX = 30;
/** Rolling window for mint rate (ms). */
export const SESSION_MINT_RATE_WINDOW_MS = 60_000;
/** Max authenticated mutations / reads that count as actions per session window. */
export const SESSION_ACTION_RATE_MAX = 120;
/** Rolling window for per-session action rate (ms). */
export const SESSION_ACTION_RATE_WINDOW_MS = 60_000;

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

export class SessionLimitError extends Error {
  readonly code = "SESSION_LIMIT";
  constructor(message: string) {
    super(message);
    this.name = "SessionLimitError";
  }
}

function envAllowsAdminMint(): boolean {
  return (process.env.POLY_DEMO_ALLOW_ADMIN_MINT ?? "").trim() === "1";
}

type StoredSession = { principal: Principal; expiresAt: number };

export class SessionStore {
  private sessions = new Map<string, StoredSession>();
  /** Open admin mint count this process (Hosting: at most one unless env unlock). */
  private adminMints = 0;
  /** Mint timestamps within the rate window. */
  private mintAt: number[] = [];
  /** Per-session action timestamps within the action rate window. */
  private actionAt = new Map<string, number[]>();

  private now(): number {
    return Date.now();
  }

  private pruneExpired(now = this.now()): void {
    for (const [id, row] of this.sessions) {
      if (row.expiresAt <= now) this.sessions.delete(id);
    }
  }

  private assertMintRate(now = this.now()): void {
    const cut = now - SESSION_MINT_RATE_WINDOW_MS;
    this.mintAt = this.mintAt.filter((t) => t > cut);
    if (this.mintAt.length >= SESSION_MINT_RATE_MAX) {
      throw new SessionLimitError(
        `Demo session mint rate exceeded (max ${SESSION_MINT_RATE_MAX}/${SESSION_MINT_RATE_WINDOW_MS / 1000}s)`,
      );
    }
    this.mintAt.push(now);
  }

  private assertCapacity(now = this.now()): void {
    this.pruneExpired(now);
    if (this.sessions.size >= SESSION_MAX) {
      throw new SessionLimitError(
        `Demo session cap reached (max ${SESSION_MAX} live sessions)`,
      );
    }
  }

  issue(partial: Omit<Principal, "sessionId" | "streamGeneration"> & {
    sessionId?: string;
    streamGeneration?: number;
  }): Principal {
    const now = this.now();
    this.assertCapacity(now);
    const sessionId = partial.sessionId ?? `sess_${randomUUID()}`;
    const principal: Principal = {
      subject: partial.subject,
      tenantId: partial.tenantId,
      sessionId,
      memberships: structuredClone(partial.memberships),
      streamGeneration: partial.streamGeneration ?? 1,
      ...(partial.cursorViewerSub
        ? { cursorViewerSub: partial.cursorViewerSub }
        : {}),
    };
    this.sessions.set(sessionId, {
      principal,
      expiresAt: now + SESSION_TTL_MS,
    });
    return structuredClone(principal);
  }

  /**
   * Per-session action rate (mutations / LLM / authenticated workspace reads).
   * Hosting DoS bound after opaque Bearer is presented.
   */
  assertActionRate(sessionId: string): void {
    const now = this.now();
    const cut = now - SESSION_ACTION_RATE_WINDOW_MS;
    const prev = (this.actionAt.get(sessionId) ?? []).filter((t) => t > cut);
    if (prev.length >= SESSION_ACTION_RATE_MAX) {
      throw new SessionLimitError(
        `Demo session action rate exceeded (max ${SESSION_ACTION_RATE_MAX}/${SESSION_ACTION_RATE_WINDOW_MS / 1000}s)`,
      );
    }
    prev.push(now);
    this.actionAt.set(sessionId, prev);
  }

  get(sessionId: string): Principal | undefined {
    const now = this.now();
    const row = this.sessions.get(sessionId);
    if (!row) return undefined;
    if (row.expiresAt <= now) {
      this.sessions.delete(sessionId);
      return undefined;
    }
    return structuredClone(row.principal);
  }

  revoke(sessionId: string): boolean {
    this.actionAt.delete(sessionId);
    return this.sessions.delete(sessionId);
  }

  /** Live session count after prune (tests / health). */
  size(): number {
    this.pruneExpired();
    return this.sessions.size;
  }

  /**
   * Issue a pre-authorized demo seat.
   * Admin mint: Hosting fail-closed — requires POLY_DEMO_ALLOW_ADMIN_MINT=1
   * (no cold-process first-caller free mint).
   */
  bootstrapDemoSeat(
    seat: DemoSeatKey = "admin",
    opts?: { cursorViewerSub?: string },
  ): Principal {
    this.assertMintRate();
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
    const viewerSub = opts?.cursorViewerSub?.trim();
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
      ...(viewerSub ? { cursorViewerSub: viewerSub } : {}),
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
    const now = this.now();
    const row = this.sessions.get(sessionId);
    if (!row || row.expiresAt <= now) {
      if (row) this.sessions.delete(sessionId);
      return undefined;
    }
    const current = row.principal;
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
      ...(current.cursorViewerSub
        ? { cursorViewerSub: current.cursorViewerSub }
        : {}),
    };
    this.sessions.set(sessionId, {
      principal: next,
      expiresAt: now + SESSION_TTL_MS,
    });
    return structuredClone(next);
  }
}
