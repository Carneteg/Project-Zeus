/**
 * Guide §8 — stream hook. Zeus-adapted: EventSource SSE (`/api/stream?live=1`)
 * instead of WebSocket `/ws` (no `ws` dependency).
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
}

export interface StreamState {
  connected: boolean;
  persona: PersonaKey;
  streamGeneration: number;
  projection: LensProjection | null;
  lastTelemetry: Record<string, number | undefined>;
  lastBridgeResults: Array<{ badge?: string; simulated?: boolean }>;
  error: string | null;
}

export function usePolymorphicStream(options: {
  apiBaseUrl: string;
  initialPersona?: PersonaKey;
}) {
  const { apiBaseUrl, initialPersona = "admin" } = options;
  const esRef = useRef<EventSource | null>(null);
  const genRef = useRef(1);
  const [persona, setPersona] = useState<PersonaKey>(initialPersona);

  const [state, setState] = useState<StreamState>({
    connected: false,
    persona: initialPersona,
    streamGeneration: 1,
    projection: null,
    lastTelemetry: {},
    lastBridgeResults: [],
    error: null,
  });

  useEffect(() => {
    esRef.current?.close();
    const url = `${apiBaseUrl}/api/stream?live=1&persona=${encodeURIComponent(persona)}`;
    const es = new EventSource(url);
    esRef.current = es;

    es.onopen = () =>
      setState((prev) => ({ ...prev, connected: true, persona, error: null }));
    es.onerror = () =>
      setState((prev) => ({ ...prev, connected: false }));

    es.onmessage = (event) => {
      let msg: {
        type: string;
        persona?: PersonaKey;
        streamGeneration?: number;
        projection?: LensProjection;
        message?: string;
      };
      try {
        msg = JSON.parse(String(event.data));
      } catch {
        return;
      }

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
          error: null,
        }));
        return;
      }

      if (msg.type === "ERROR") {
        setState((prev) => ({ ...prev, error: msg.message ?? "stream error" }));
      }
    };

    return () => {
      es.close();
      esRef.current = null;
    };
  }, [apiBaseUrl, persona]);

  const switchPersona = useCallback((next: PersonaKey) => {
    genRef.current += 1;
    setPersona(next);
    setState((prev) => ({
      ...prev,
      persona: next,
      streamGeneration: genRef.current,
      projection: null,
    }));
  }, []);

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
