/**
 * Guide §8 — stream hook. Prefer WebSocket `/ws`; fall back to SSE `/api/stream?live=1`.
 * Connection lifecycle is independent of persona/lensId (in-band SWITCH_PERSONA / SUBSCRIBE_LENS).
 */
import { useCallback, useEffect, useRef, useState } from "react";

export type PersonaKey = "admin" | "kund_a" | "kund_b";

export interface LensRow {
  nodeId: string;
  entityId?: string;
  properties: Record<string, unknown>;
  provenance?: string;
}

export interface LensProjection {
  lensId?: string;
  lensName?: string;
  layout?: string;
  workspaceRevision?: number;
  rows: LensRow[];
  telemetry?: Record<string, number>;
}

export interface StreamState {
  connected: boolean;
  transport: "ws" | "sse" | null;
  persona: PersonaKey;
  streamGeneration: number;
  projection: LensProjection | null;
  lastTelemetry: Record<string, number | undefined>;
  lastBridgeResults: Array<{ badge?: string; simulated?: boolean }>;
  error: string | null;
}

function wsBaseFromApi(apiBaseUrl: string): string {
  try {
    const u = new URL(
      apiBaseUrl,
      typeof window !== "undefined" ? window.location.href : "http://127.0.0.1",
    );
    u.protocol = u.protocol === "https:" ? "wss:" : "ws:";
    u.pathname = "/ws";
    u.search = "";
    u.hash = "";
    return u.toString().replace(/\/$/, "");
  } catch {
    const proto =
      typeof window !== "undefined" && window.location.protocol === "https:"
        ? "wss:"
        : "ws:";
    const host =
      typeof window !== "undefined" ? window.location.host : "127.0.0.1:8787";
    return `${proto}//${host}/ws`;
  }
}

type StreamMsg = {
  type: string;
  persona?: PersonaKey;
  streamGeneration?: number;
  projection?: LensProjection;
  message?: string;
  reason?: string;
};

export function usePolymorphicStream(options: {
  apiBaseUrl: string;
  initialPersona?: PersonaKey;
  lensId?: string;
  /** Prefer WebSocket; set false to force SSE. Default true. */
  preferWebSocket?: boolean;
}) {
  const {
    apiBaseUrl,
    initialPersona = "admin",
    lensId = "default",
    preferWebSocket = true,
  } = options;
  const wsRef = useRef<WebSocket | null>(null);
  const esRef = useRef<EventSource | null>(null);
  const genRef = useRef(1);
  const personaRef = useRef<PersonaKey>(initialPersona);
  const lensIdRef = useRef(lensId);
  const [persona, setPersona] = useState<PersonaKey>(initialPersona);
  const [activeLensId, setActiveLensId] = useState(lensId);

  const [state, setState] = useState<StreamState>({
    connected: false,
    transport: null,
    persona: initialPersona,
    streamGeneration: 1,
    projection: null,
    lastTelemetry: {},
    lastBridgeResults: [],
    error: null,
  });

  personaRef.current = persona;
  lensIdRef.current = activeLensId;

  const applyMessage = useCallback((msg: StreamMsg) => {
    if (msg.type === "CACHE_FLUSH_REQUIRED") {
      const gen = msg.streamGeneration ?? genRef.current + 1;
      genRef.current = gen;
      if (msg.persona) personaRef.current = msg.persona;
      setState((prev) => ({
        ...prev,
        persona: msg.persona ?? prev.persona,
        streamGeneration: gen,
        projection: null,
        error: null,
      }));
      if (msg.persona) setPersona(msg.persona);
      return;
    }

    if (msg.type === "LENS_PROJECTION" && msg.projection) {
      const gen = msg.streamGeneration ?? genRef.current;
      if (gen < genRef.current) return;
      genRef.current = gen;
      if (msg.persona) personaRef.current = msg.persona;
      setState((prev) => ({
        ...prev,
        connected: true,
        persona: msg.persona ?? prev.persona,
        streamGeneration: gen,
        projection: msg.projection!,
        lastTelemetry: {
          ...prev.lastTelemetry,
          ...msg.projection!.telemetry,
        },
        error: null,
      }));
      if (msg.persona) setPersona(msg.persona);
      return;
    }

    if (msg.type === "ERROR") {
      setState((prev) => ({ ...prev, error: msg.message ?? "stream error" }));
    }
  }, []);

  // Connection lifecycle: only apiBaseUrl / preferWebSocket rebuild the socket.
  useEffect(() => {
    wsRef.current?.close();
    esRef.current?.close();
    wsRef.current = null;
    esRef.current = null;

    let cancelled = false;
    let opened = false;
    let reconnectAttempt = 0;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

    const clearReconnect = () => {
      if (reconnectTimer) {
        clearTimeout(reconnectTimer);
        reconnectTimer = null;
      }
    };

    const startSse = () => {
      if (cancelled) return;
      clearReconnect();
      wsRef.current?.close();
      wsRef.current = null;
      esRef.current?.close();
      const p = personaRef.current;
      const url = `${apiBaseUrl}/api/stream?live=1&persona=${encodeURIComponent(p)}`;
      const es = new EventSource(url);
      esRef.current = es;
      es.onopen = () =>
        setState((prev) => ({
          ...prev,
          connected: true,
          transport: "sse",
          persona: p,
          error: null,
        }));
      es.onerror = () => setState((prev) => ({ ...prev, connected: false }));
      es.onmessage = (event) => {
        try {
          applyMessage(JSON.parse(String(event.data)) as StreamMsg);
        } catch {
          /* ignore */
        }
      };
    };

    const connectWs = () => {
      if (cancelled) return;
      esRef.current?.close();
      esRef.current = null;
      const p = personaRef.current;
      const lid = lensIdRef.current;
      const url = `${wsBaseFromApi(apiBaseUrl)}?persona=${encodeURIComponent(p)}&lensId=${encodeURIComponent(lid)}`;
      const ws = new WebSocket(url);
      wsRef.current = ws;
      opened = false;

      ws.onopen = () => {
        opened = true;
        reconnectAttempt = 0;
        setState((prev) => ({
          ...prev,
          connected: true,
          transport: "ws",
          persona: personaRef.current,
          error: null,
        }));
      };
      ws.onmessage = (event) => {
        try {
          applyMessage(JSON.parse(String(event.data)) as StreamMsg);
        } catch {
          /* ignore */
        }
      };
      ws.onerror = () => {
        // Handled via onclose / fallback
      };
      ws.onclose = () => {
        if (cancelled) return;
        setState((prev) =>
          prev.transport === "ws" ? { ...prev, connected: false } : prev,
        );
        if (!opened) {
          // Never established — fall back to SSE once
          startSse();
          return;
        }
        // Dropped after open: brief reconnect with backoff, then SSE
        reconnectAttempt += 1;
        if (reconnectAttempt > 3) {
          startSse();
          return;
        }
        const delayMs = Math.min(1000 * 2 ** (reconnectAttempt - 1), 4000);
        clearReconnect();
        reconnectTimer = setTimeout(() => {
          if (!cancelled) connectWs();
        }, delayMs);
      };
    };

    if (!preferWebSocket || typeof WebSocket === "undefined") {
      startSse();
    } else {
      connectWs();
    }

    return () => {
      cancelled = true;
      clearReconnect();
      wsRef.current?.close();
      esRef.current?.close();
      wsRef.current = null;
      esRef.current = null;
    };
  }, [apiBaseUrl, preferWebSocket, applyMessage]);

  // In-band persona / lens updates when WS is open; SSE reconnects on persona.
  useEffect(() => {
    const ws = wsRef.current;
    if (ws && ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type: "SUBSCRIBE_LENS", lensId: activeLensId }));
      return;
    }
  }, [activeLensId]);

  // Keep lensId prop in sync without tearing down WS
  useEffect(() => {
    setActiveLensId(lensId);
  }, [lensId]);

  const switchPersona = useCallback((next: PersonaKey) => {
    const ws = wsRef.current;
    if (ws && ws.readyState === WebSocket.OPEN) {
      personaRef.current = next;
      setPersona(next);
      ws.send(JSON.stringify({ type: "SWITCH_PERSONA", persona: next }));
      return;
    }
    // SSE path: bump gen and reconnect EventSource with new persona
    genRef.current += 1;
    personaRef.current = next;
    setPersona(next);
    setState((prev) => ({
      ...prev,
      persona: next,
      streamGeneration: genRef.current,
      projection: null,
    }));
    if (esRef.current) {
      esRef.current.close();
      const url = `${apiBaseUrl}/api/stream?live=1&persona=${encodeURIComponent(next)}`;
      const es = new EventSource(url);
      esRef.current = es;
      es.onopen = () =>
        setState((prev) => ({
          ...prev,
          connected: true,
          transport: "sse",
          persona: next,
          error: null,
        }));
      es.onerror = () => setState((prev) => ({ ...prev, connected: false }));
      es.onmessage = (event) => {
        try {
          applyMessage(JSON.parse(String(event.data)) as StreamMsg);
        } catch {
          /* ignore */
        }
      };
    }
  }, [apiBaseUrl, applyMessage]);

  const updateNodeProperty = useCallback(
    async (nodeId: string, propertyId: string, value: unknown) => {
      const res = await fetch(`${apiBaseUrl}/api/node/update`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-persona": state.persona,
          "x-stream-gen": String(state.streamGeneration),
        },
        body: JSON.stringify({ nodeId, propertyId, value }),
      });
      const body = (await res.json()) as {
        code?: string;
        message?: string;
        bridgeResults?: Array<{ badge?: string; simulated?: boolean }>;
        telemetry?: Record<string, number>;
      };
      if (!res.ok) {
        const err = `${body.code ?? "ERROR"}: ${body.message ?? res.status}`;
        setState((prev) => ({ ...prev, error: err }));
        throw new Error(err);
      }
      setState((prev) => ({
        ...prev,
        lastBridgeResults: body.bridgeResults ?? [],
        lastTelemetry: { ...prev.lastTelemetry, ...body.telemetry },
        error: null,
      }));
      return body;
    },
    [apiBaseUrl, state.persona, state.streamGeneration],
  );

  const mergeTelemetry = useCallback(
    (telemetry: Record<string, number | undefined> | undefined | null) => {
      if (
        !telemetry ||
        typeof telemetry !== "object" ||
        Array.isArray(telemetry)
      ) {
        return;
      }
      setState((prev) => {
        const nextTelemetry = { ...prev.lastTelemetry };
        for (const [key, val] of Object.entries(telemetry)) {
          if (val !== undefined && val !== null && typeof val === "number") {
            nextTelemetry[key] = val;
          }
        }
        return { ...prev, lastTelemetry: nextTelemetry };
      });
    },
    [],
  );

  return { state, switchPersona, updateNodeProperty, mergeTelemetry };
}
