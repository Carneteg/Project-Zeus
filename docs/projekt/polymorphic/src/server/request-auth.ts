/**
 * Hosted Demo Lab request auth: persona and rights come only from SessionStore.
 * Client x-persona / persona query are never trusted as authority.
 * Demo seat mint requires a Cursor app viewer (private/team Hosting identity).
 */
import type { IncomingMessage } from "node:http";
import { getIdentity } from "../../cursor/identity.js";
import type { Principal } from "../auth/principal";
import type { ApiContext } from "./http-api";

export type DemoPersonaKey = "admin" | "kund_a" | "kund_b";

const DEMO_KEYS = new Set<DemoPersonaKey>(["admin", "kund_a", "kund_b"]);

/**
 * Parse a client-supplied demo seat key. Unknown/empty → null (never admin).
 * Callers must reject with 400 / WS ERROR — do not mint on null.
 */
export function parseDemoPersonaKey(
  raw: string | null | undefined,
): DemoPersonaKey | null {
  const key = String(raw ?? "")
    .trim()
    .toLowerCase()
    .replace(/\s+/g, "_");
  if (!key) return null;
  return DEMO_KEYS.has(key as DemoPersonaKey) ? (key as DemoPersonaKey) : null;
}

/**
 * @deprecated Prefer parseDemoPersonaKey for client input (reject null).
 * Kept for callers that already validated; unknown → kund_a (never admin).
 */
export function asDemoPersonaKey(raw: string | null | undefined): DemoPersonaKey {
  return parseDemoPersonaKey(raw) ?? "kund_a";
}

export function bearerToken(req: IncomingMessage): string | null {
  const auth = req.headers.authorization;
  if (typeof auth !== "string" || !auth.startsWith("Bearer ")) return null;
  const token = auth.slice(7).trim();
  return token || null;
}

/**
 * Map SessionStore membership persona label → demo key.
 * Unknown labels fail closed to kund_a (never admin).
 */
export function personaKeyFromPrincipal(principal: Principal): DemoPersonaKey {
  const raw = String(principal.memberships[0]?.persona ?? "");
  return parseDemoPersonaKey(raw) ?? "kund_a";
}

export type AuthOk = {
  ok: true;
  principal: Principal;
  persona: DemoPersonaKey;
  sessionId: string;
};

export type AuthFail = {
  ok: false;
  status: 401 | 403;
  body: { error: { code: string; message: string } };
};

/** Admin-only demo ops (restore, genesis, DNA patch commit, etc.). */
export function requireAdminSeat(auth: AuthOk): AuthFail | null {
  if (auth.persona !== "admin") {
    return {
      ok: false,
      status: 403,
      body: {
        error: {
          code: "CAPABILITY_DENIED",
          message: "Admin demo seat required for this operation",
        },
      },
    };
  }
  return null;
}

/** Hosting fail-closed: admin mint only when POLY_DEMO_ALLOW_ADMIN_MINT=1. */
export function adminMintAllowed(): boolean {
  return (process.env.POLY_DEMO_ALLOW_ADMIN_MINT ?? "").trim() === "1";
}

/**
 * Gate demo session mint on Cursor Hosting identity (private/team viewer).
 * Locally (no CURSOR_APP_ID/VERCEL) getIdentity returns the simulated viewer.
 */
export async function requireCursorViewer(
  req: IncomingMessage,
): Promise<AuthOk | AuthFail> {
  const identity = await getIdentity(req);
  if (!identity.verified) {
    return {
      ok: false,
      status: 401,
      body: {
        error: {
          code: "CURSOR_AUTH_REQUIRED",
          message: `Signed-in Cursor viewer required to mint demo sessions (${identity.reason})`,
        },
      },
    };
  }
  // Synthetic AuthOk — mint paths do not use SessionStore yet.
  return {
    ok: true,
    principal: {
      subject: identity.sub,
      tenantId: "tenant_demo",
      sessionId: `cursor_${identity.sub}`,
      memberships: [],
      streamGeneration: 1,
    },
    persona: "kund_a",
    sessionId: `cursor_${identity.sub}`,
  };
}

/**
 * Resolve authenticated demo principal. Fail closed without session.
 * Token from Authorization Bearer, or `sessionId` query (EventSource cannot set headers).
 * When the session was minted with a Cursor viewer, that same verified viewer must
 * present on every use (opaque Bearer alone is not enough on Hosting).
 */
export async function requireSession(
  ctx: ApiContext,
  req: IncomingMessage,
  url?: URL,
): Promise<AuthOk | AuthFail> {
  const q = url?.searchParams.get("sessionId")?.trim() || null;
  const token = bearerToken(req) ?? q;
  if (!token) {
    return {
      ok: false,
      status: 401,
      body: {
        error: {
          code: "AUTH_REQUIRED",
          message:
            "Bearer or sessionId query required (POST /workspaces/ws_demo/sessions/demo)",
        },
      },
    };
  }
  const principal = ctx.sessions.get(token);
  if (!principal) {
    return {
      ok: false,
      status: 401,
      body: {
        error: {
          code: "AUTH_REQUIRED",
          message: "Unknown or revoked session",
        },
      },
    };
  }
  const bound = principal.cursorViewerSub?.trim();
  if (bound) {
    const identity = await getIdentity(req);
    if (!identity.verified || identity.sub !== bound) {
      return {
        ok: false,
        status: 401,
        body: {
          error: {
            code: "CURSOR_AUTH_REQUIRED",
            message:
              "Signed-in Cursor viewer must match the session mint (Bearer alone is not enough)",
          },
        },
      };
    }
  } else if (
    (process.env.CURSOR_APP_ID ?? "").trim() ||
    (process.env.VERCEL ?? "").trim()
  ) {
    // Hosting: reject legacy unbound sessions.
    return {
      ok: false,
      status: 401,
      body: {
        error: {
          code: "CURSOR_AUTH_REQUIRED",
          message: "Re-mint demo session (Cursor viewer binding required)",
        },
      },
    };
  }
  return {
    ok: true,
    principal,
    persona: personaKeyFromPrincipal(principal),
    sessionId: token,
  };
}

/**
 * CORS for private hosted demo: never `*`.
 * Allowlist via POLY_CORS_ORIGINS (comma-separated). Default = local Vite + API.
 */
export function resolveCorsOrigin(req: IncomingMessage): string | undefined {
  const raw =
    process.env.POLY_CORS_ORIGINS ??
    "http://127.0.0.1:5173,http://localhost:5173,http://127.0.0.1:8787,http://localhost:8787";
  const allowed = raw
    .split(",")
    .map((s) => s.trim())
    .filter((s) => s && s !== "*");
  const origin = req.headers.origin;
  if (typeof origin === "string" && allowed.includes(origin)) return origin;
  return undefined;
}

export function corsHeaderFields(req: IncomingMessage): Record<string, string> {
  const headers: Record<string, string> = {
    "access-control-allow-methods": "GET,POST,OPTIONS",
    "access-control-allow-headers": "content-type,authorization,x-stream-gen",
  };
  const origin = resolveCorsOrigin(req);
  if (origin) {
    headers["access-control-allow-origin"] = origin;
    headers["access-control-allow-credentials"] = "true";
    headers.vary = "Origin";
  }
  return headers;
}
