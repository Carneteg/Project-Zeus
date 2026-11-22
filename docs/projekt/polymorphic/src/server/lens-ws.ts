/**
 * Guide §7 — Lens live stream over WebSocket `/ws`.
 * Requires `sessionId` query bound to SessionStore; persona from that session only.
 * SWITCH_PERSONA updates SessionStore seat (AT-23). SSE `/api/stream` remains.
 */
import type { IncomingMessage } from "node:http";
import type { Server } from "node:http";
import { WebSocketServer, WebSocket } from "ws";
import type { Id } from "../schema/dna-schema";
import { LensQueryService } from "../runtime-server/lens-query";
import { AutoMcpServer } from "../runtime-server/auto-mcp-server";
import type { ApiContext } from "./http-api";
import { createNodeAuthorizer } from "./guide-http";
import { getIdentity } from "../../cursor/identity.js";
import {
  parseDemoPersonaKey,
  personaKeyFromPrincipal,
  type DemoPersonaKey,
} from "./request-auth";

export interface LensWsHub {
  broadcast(reason: string): void;
  sessionCount(): number;
  close(): void;
}

interface ClientSession {
  ws: WebSocket;
  sessionId: string;
  persona: DemoPersonaKey;
  streamGeneration: number;
  activeLensId: Id;
}

function resolveLensId(ctx: ApiContext, requested: string): Id {
  const dna = ctx.plane.getActiveRevision().dna;
  if (requested === "default" || !requested) {
    return (AutoMcpServer.defaultLensId(dna) ?? dna.lenses[0]?.id ?? "default") as Id;
  }
  const exists = dna.lenses.some((l) => l.id === requested);
  if (exists) return requested as Id;
  return (dna.lenses[0]?.id ?? requested) as Id;
}

function buildProjection(ctx: ApiContext, persona: string, lensId: Id, gen: number) {
  const dna = ctx.plane.getActiveRevision().dna;
  const lens = dna.lenses.find((l) => l.id === lensId) ?? dna.lenses[0];
  if (!lens) {
    throw new Error("No lens in workspace");
  }
  const allow = createNodeAuthorizer(ctx, persona);
  const svc = new LensQueryService(ctx.graph, (node) =>
    allow(node.id, node.entityId),
  );
  const view = svc.query({
    lens,
    streamGeneration: gen,
    activeStreamGeneration: gen,
  });
  return {
    lensId: view.lensId,
    lensName: lens.name,
    layout: view.layout,
    workspaceRevision: ctx.plane.getActiveRevision().revision,
    rows: view.nodes.map((n) => ({
      nodeId: n.nodeId,
      entityId: n.entityId,
      properties: n.properties,
      provenance: ctx.graph.getNode(n.nodeId)?.provenance ?? "seed",
    })),
    telemetry: {} as Record<string, number>,
  };
}

function sendJson(ws: WebSocket, payload: unknown): void {
  if (ws.readyState !== WebSocket.OPEN) return;
  ws.send(JSON.stringify(payload));
}

function sessionIdFromUpgrade(req: IncomingMessage, url: URL): string | null {
  const q = url.searchParams.get("sessionId")?.trim();
  if (q) return q;
  const auth = req.headers.authorization;
  if (typeof auth === "string" && auth.startsWith("Bearer ")) {
    const token = auth.slice(7).trim();
    return token || null;
  }
  return null;
}

export function attachLensWebSocket(server: Server, ctx: ApiContext): LensWsHub {
  const wss = new WebSocketServer({ server, path: "/ws" });
  const sessions = new Set<ClientSession>();

  function pushProjection(session: ClientSession, reason: string): void {
    try {
      const lensId = resolveLensId(ctx, session.activeLensId);
      session.activeLensId = lensId;
      const t0 = performance.now();
      const projection = buildProjection(
        ctx,
        session.persona,
        lensId,
        session.streamGeneration,
      );
      const tPushMs = Number((performance.now() - t0).toFixed(2));
      projection.telemetry = { ...projection.telemetry, tPushMs };
      sendJson(session.ws, {
        type: "LENS_PROJECTION",
        reason,
        persona: session.persona,
        streamGeneration: session.streamGeneration,
        projection,
      });
    } catch (err) {
      sendJson(session.ws, {
        type: "ERROR",
        code: "OBJECT_NOT_FOUND",
        message: err instanceof Error ? err.message : String(err),
      });
    }
  }

  function broadcast(reason: string): void {
    for (const session of sessions) {
      pushProjection(session, reason);
    }
  }

  wss.on("connection", (ws, req) => {
    void (async () => {
    const url = new URL(req.url ?? "/ws", "http://127.0.0.1");
    const sessionId = sessionIdFromUpgrade(req, url);
    if (!sessionId) {
      sendJson(ws, {
        type: "ERROR",
        code: "AUTH_REQUIRED",
        message: "sessionId query or Bearer required",
      });
      ws.close(1008, "AUTH_REQUIRED");
      return;
    }
    const principal = ctx.sessions.get(sessionId);
    if (!principal) {
      sendJson(ws, {
        type: "ERROR",
        code: "AUTH_REQUIRED",
        message: "Unknown or revoked session",
      });
      ws.close(1008, "AUTH_REQUIRED");
      return;
    }
    const bound = principal.cursorViewerSub?.trim();
    if (bound) {
      const identity = await getIdentity(req);
      if (!identity.verified || identity.sub !== bound) {
        sendJson(ws, {
          type: "ERROR",
          code: "CURSOR_AUTH_REQUIRED",
          message: "Signed-in Cursor viewer must match the session mint",
        });
        ws.close(1008, "CURSOR_AUTH_REQUIRED");
        return;
      }
    } else if (
      (process.env.CURSOR_APP_ID ?? "").trim() ||
      (process.env.VERCEL ?? "").trim()
    ) {
      sendJson(ws, {
        type: "ERROR",
        code: "CURSOR_AUTH_REQUIRED",
        message: "Re-mint demo session (Cursor viewer binding required)",
      });
      ws.close(1008, "CURSOR_AUTH_REQUIRED");
      return;
    }

    const persona = personaKeyFromPrincipal(principal);
    const lensParam = url.searchParams.get("lensId") ?? "default";
    // Query `persona` is ignored for authz — SessionStore wins.

    const session: ClientSession = {
      ws,
      sessionId,
      persona,
      streamGeneration: principal.streamGeneration,
      activeLensId: resolveLensId(ctx, lensParam),
    };
    sessions.add(session);
    pushProjection(session, "CONNECTED");

    ws.on("message", (raw) => {
      try {
        const msg = JSON.parse(String(raw)) as
          | { type: "SWITCH_PERSONA"; persona: string }
          | { type: "SUBSCRIBE_LENS"; lensId: string };

        if (msg.type === "SWITCH_PERSONA") {
          const next = parseDemoPersonaKey(msg.persona);
          if (!next) {
            sendJson(ws, {
              type: "ERROR",
              code: "INVALID_PERSONA",
              message: "persona must be admin, kund_a, or kund_b",
            });
            return;
          }
          try {
            const updated = ctx.sessions.switchDemoSeat(session.sessionId, next);
            if (!updated) {
              sendJson(ws, {
                type: "ERROR",
                code: "AUTH_REQUIRED",
                message: "Session revoked",
              });
              ws.close(1008, "AUTH_REQUIRED");
              return;
            }
            session.persona = next;
            session.streamGeneration = updated.streamGeneration;
            sendJson(ws, {
              type: "CACHE_FLUSH_REQUIRED",
              persona: next,
              streamGeneration: session.streamGeneration,
            });
            pushProjection(session, "PERSONA_SWITCHED");
          } catch (err) {
            sendJson(ws, {
              type: "ERROR",
              code:
                err instanceof Error && "code" in err
                  ? String((err as { code: string }).code)
                  : "CAPABILITY_DENIED",
              message: err instanceof Error ? err.message : "Switch denied",
            });
          }
          return;
        }

        if (msg.type === "SUBSCRIBE_LENS") {
          session.activeLensId = resolveLensId(ctx, String(msg.lensId ?? "default"));
          pushProjection(session, "LENS_CHANGED");
        }
      } catch (err) {
        sendJson(ws, {
          type: "ERROR",
          message: err instanceof Error ? err.message : String(err),
        });
      }
    });

    // Prevent uncaughtException on abrupt disconnect / network errors.
    ws.on("error", () => {
      /* swallow — close handler removes the session */
    });

    ws.on("close", () => {
      sessions.delete(session);
    });
    })().catch((err) => {
      console.error("Lens WS connection error:", err);
      try {
        ws.close(1011, "INTERNAL_ERROR");
      } catch {
        /* already closed */
      }
    });
  });

  return {
    broadcast,
    sessionCount: () => sessions.size,
    close: () => {
      for (const s of sessions) {
        try {
          s.ws.close();
        } catch {
          /* ignore */
        }
      }
      sessions.clear();
      wss.close();
    },
  };
}
