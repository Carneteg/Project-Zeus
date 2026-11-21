/**
 * Hosted Demo Lab request auth: persona and rights come only from SessionStore.
 * Client x-persona / persona query are never trusted as authority.
 */
import type { IncomingMessage } from "node:http";
import type { Principal } from "../auth/principal";
import type { ApiContext } from "./http-api";

export type DemoPersonaKey = "admin" | "kund_a" | "kund_b";

const DEMO_KEYS = new Set<DemoPersonaKey>(["admin", "kund_a", "kund_b"]);

export function asDemoPersonaKey(raw: string | null | undefined): DemoPersonaKey {
  const key = String(raw ?? "admin").toLowerCase().replace(/\s+/g, "_");
  return DEMO_KEYS.has(key as DemoPersonaKey) ? (key as DemoPersonaKey) : "admin";
}

export function bearerToken(req: IncomingMessage): string | null {
  const auth = req.headers.authorization;
  if (typeof auth !== "string" || !auth.startsWith("Bearer ")) return null;
  const token = auth.slice(7).trim();
  return token || null;
}

/** Map SessionStore membership persona label → demo key. */
export function personaKeyFromPrincipal(principal: Principal): DemoPersonaKey {
  const raw = String(principal.memberships[0]?.persona ?? "Admin");
  return asDemoPersonaKey(raw);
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

/** Hosted default: admin mint locked unless POLY_DEMO_ALLOW_ADMIN_MINT=1. */
export function adminMintAllowed(): boolean {
  return (process.env.POLY_DEMO_ALLOW_ADMIN_MINT ?? "").trim() === "1";
}

/**
 * Resolve authenticated demo principal. Fail closed without session.
 * Token from Authorization Bearer, or `sessionId` query (EventSource cannot set headers).
 */
export function requireSession(
  ctx: ApiContext,
  req: IncomingMessage,
  url?: URL,
): AuthOk | AuthFail {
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
