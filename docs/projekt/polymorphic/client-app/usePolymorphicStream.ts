/**
 * Guide §8 — stream hook. Prefer WebSocket `/ws`; fall back to SSE `/api/stream?live=1`.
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
    const u = new URL(apiBaseUrl, typeof window !== "undefined" ? window.location.href : "http://127.0.0.1");
    u.protocol = u.protocol === "https:" ? "wss:" : "ws:";
    u.pathname = "/ws";
    u.search = "";
    u.hash = "";
    return u.toString().replace(/\/$/, "");
  } catch {
    const proto =
      typeof window !== "undefined" && window.location.protocol === "https:" ? "wss:" : "ws:";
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
  const [persona, setPersona] = useState<PersonaKey>(initialPersona);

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

  const applyMessage = useCallback((msg: StreamMsg) => {
    if (msg.type === "CACHE_FLUSH_REQUIRED") {
      const gen = msg.streamGeneration ?? genRef.current + 1;
      genRef.current = gen;
      setState((prev) => ({
        ...prev,
        persona: msg.persona ?? prev.persona,
        streamGeneration: gen,
        projection: null,
        error: null,
      }));
      return;
    }

    if (msg.type === "LENS_PROJECTION" && msg.projection) {
      const gen = msg.streamGeneration ?? genRef.current;
      if (gen < genRef.current) return;
      genRef.current = gen;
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
      return;
    }

    if (msg.type === "ERROR") {
      setState((prev) => ({ ...prev, error: msg.message ?? "stream error" }));
    }
  }, []);

  useEffect(() => {
    wsRef.current?.close();
    esRef.current?.close();
    wsRef.current = null;
    esRef.current = null;

    let cancelled = false;

    const startSse = () => {
      if (cancelled) return;
      const url = `${apiBaseUrl}/api/stream?live=1&persona=${encodeURIComponent(persona)}`;
      const es = new EventSource(url);
      esRef.current = es;
      es.onopen = () =>
        setState((prev) => ({
          ...prev,
          connected: true,
          transport: "sse",
          persona,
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

    if (!preferWebSocket || typeof WebSocket === "undefined") {
      startSse();
      return () => {
        cancelled = true;
        esRef.current?.close();
      };
    }

    const url = `${wsBaseFromApi(apiBaseUrl)}?persona=${encodeURIComponent(persona)}&lensId=${encodeURIComponent(lensId)}`;
    const ws = new WebSocket(url);
    wsRef.current = ws;
    let opened = false;

    ws.onopen = () => {
      opened = true;
      setState((prev) => ({
        ...prev,
        connected: true,
        transport: "ws",
        persona,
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
      if (!opened && !cancelled) {
        ws.close();
        startSse();
      }
    };
    ws.onclose = () => {
      setState((prev) =>
        prev.transport === "ws" ? { ...prev, connected: false } : prev,
      );
    };

    return () => {
      cancelled = true;
      ws.close();
      esRef.current?.close();
      wsRef.current = null;
      esRef.current = null;
    };
  }, [apiBaseUrl, persona, lensId, preferWebSocket, applyMessage]);

  const switchPersona = useCallback(
    (next: PersonaKey) => {
      const ws = wsRef.current;
      if (ws && ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: "SWITCH_PERSONA", persona: next }));
        setPersona(next);
        return;
      }
      genRef.current += 1;
      setPersona(next);
      setState((prev) => ({
        ...prev,
        persona: next,
        streamGeneration: genRef.current,
        projection: null,
      }));
    },
    [],
  );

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

  return { state, switchPersona, updateNodeProperty };
}
