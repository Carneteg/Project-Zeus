/**
 * Guide §7 — Lens live stream over WebSocket `/ws`.
 * Persona/lensId query; SWITCH_PERSONA / SUBSCRIBE_LENS; LENS_PROJECTION push.
 * Authz matches HTTP lens routes (default-deny). SSE `/api/stream` remains.
 */
import type { Server } from "node:http";
import { WebSocketServer, WebSocket } from "ws";
import type { Id } from "../schema/dna-schema";
import { LensQueryService } from "../runtime-server/lens-query";
import { AutoMcpServer } from "../runtime-server/auto-mcp-server";
import type { ApiContext } from "./http-api";
import { createNodeAuthorizer, normalizePersona } from "./guide-http";

export interface LensWsHub {
  broadcast(reason: string): void;
  sessionCount(): number;
  close(): void;
}

interface ClientSession {
  ws: WebSocket;
  persona: string;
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
    const url = new URL(req.url ?? "/ws", "http://127.0.0.1");
    const persona = normalizePersona(url.searchParams.get("persona") ?? "admin");
    const lensParam = url.searchParams.get("lensId") ?? "default";

    const session: ClientSession = {
      ws,
      persona,
      streamGeneration: 1,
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
          const next = normalizePersona(msg.persona);
          session.persona = next;
          session.streamGeneration += 1;
          sendJson(ws, {
            type: "CACHE_FLUSH_REQUIRED",
            persona: next,
            streamGeneration: session.streamGeneration,
          });
          pushProjection(session, "PERSONA_SWITCHED");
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
