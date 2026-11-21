/**
 * N4 — React client shell against HTTP API (sample-data).
 * G1/G2/G3 surface: health, PCS, intent, ledger, offers, partners.
 */
import "@fontsource/fraunces/500.css";
import "@fontsource/fraunces/700.css";
import "@fontsource/sora/400.css";
import "@fontsource/sora/600.css";

import { useState, useTransition } from "react";
import { createRoot } from "react-dom/client";
import { IntentBox } from "./IntentBox";
import { DeltaPatchBox } from "./DeltaPatchBox";
import { usePolymorphicStream } from "./usePolymorphicStream";
import { PolymorphicEngine } from "./PolymorphicEngine";
import { ControlBar, XRayInspector } from "./ControlBarAndXRay";
import { authJsonHeaders } from "./demoSession";

const API =
  (import.meta as ImportMeta & { env?: { VITE_POLY_API?: string } }).env
    ?.VITE_POLY_API ?? "";

const WS = "ws_demo";

function App() {
  const [out, setOut] = useState("Ready.");
  const [badge, setBadge] = useState("");
  const [status, setStatus] = useState("—");
  const [genesisLocked, setGenesisLocked] = useState(true);
  const [xrayOpen, setXrayOpen] = useState(true);
  const [pending, start] = useTransition();
  const { state: stream, switchPersona, updateNodeProperty, mergeTelemetry } =
    usePolymorphicStream({ apiBaseUrl: API, initialPersona: "kund_a" });

  async function call(path: string, init?: RequestInit) {
    let res: Response;
    try {
      const headers = new Headers(init?.headers);
      const needsSession =
        path.startsWith(`/workspaces/`) &&
        !path.includes("/sessions/demo") &&
        !path.includes("/sessions/demo-admin") &&
        !headers.has("authorization");
      if (needsSession) {
        const auth = await authJsonHeaders(API, stream.persona || "kund_a");
        for (const [k, v] of Object.entries(auth)) {
          if (!headers.has(k)) headers.set(k, v);
        }
      }
      res = await fetch(`${API}${path}`, { ...init, headers });
    } catch (e) {
      setStatus("nätverksfel");
      setOut(String(e));
      throw e;
    }
    const text = await res.text();
    let parsed: unknown = text;
    try {
      parsed = JSON.parse(text);
    } catch {
      setStatus(`status ${res.status} ogiltig JSON`);
      setOut(text.slice(0, 400));
      return { __raw: true, status: res.status } as Record<string, unknown>;
    }
    setStatus(res.ok ? `ok ${res.status}` : `fail ${res.status}`);
    setOut(JSON.stringify({ status: res.status, body: parsed }, null, 2));
    return parsed as Record<string, unknown>;
  }

  function run(label: string, fn: () => Promise<void>) {
    start(async () => {
      setStatus(`… ${label}`);
      try {
        await fn();
      } catch {
        /* call() already set out */
      }
    });
  }

  return (
    <main className="shell">
      <ControlBar
        apiBaseUrl={API}
        persona={stream.persona}
        activeRevision={stream.projection?.workspaceRevision}
        connected={stream.connected}
        xrayOpen={xrayOpen}
        onSwitchPersona={switchPersona}
        onToggleXray={() => setXrayOpen((v) => !v)}
        onRestored={() => {
          setStatus("restored");
          setOut("Time machine restore requested.");
        }}
      />
      <div className="shell-body">
        <div className="shell-main">
      <p className="eyebrow">Polymorphic</p>
      <h1 className="brand">Client shell</h1>
      <p className="lead">
        React mot HTTP API + SSE lens stream (guide WS stand-in). Sample-data,
        mock-LLM, 0 LOC generated.
      </p>
      {badge ? <p className="badge">{badge}</p> : null}
      <p className="status">{status}</p>
      {stream.error ? <p className="badge">{stream.error}</p> : null}

      <IntentBox
        apiBase={API}
        genesisLocked={genesisLocked}
        onProjected={() => setGenesisLocked(true)}
        onTelemetry={mergeTelemetry}
      />
      <DeltaPatchBox
        apiBase={API}
        workspaceId={WS}
        onTelemetry={mergeTelemetry}
      />

      <PolymorphicEngine
        projection={stream.projection}
        bridgeResults={stream.lastBridgeResults}
        onMutateProperty={(nodeId, propertyId, value) => {
          void updateNodeProperty(nodeId, propertyId, value).catch(() => {});
        }}
      />

      <div className="row">
        <button
          type="button"
          disabled={pending}
          onClick={() =>
            run("health", async () => {
              const live = await call("/health/live");
              const ready = await call("/health/ready");
              const h = await call("/health");
              if (h && typeof h === "object" && "genesisLocked" in h) {
                setGenesisLocked(Boolean((h as { genesisLocked?: boolean }).genesisLocked));
              }
              setOut(JSON.stringify({ live, ready, health: h }, null, 2));
            })
          }
        >
          Health
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("pcs", async () => {
              await call(`/workspaces/${WS}/pcs/manifest`);
            })
          }
        >
          PCS
        </button>
        <button
          type="button"
          disabled={pending}
          onClick={() =>
            run("intent", async () => {
              const body = await call(`/workspaces/${WS}/intent-sessions`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  requestId: `req_${Date.now()}`,
                  input: "byt status på bokning",
                  mode: "CORRECT",
                  clientCapabilities: ["dna:patch", "llm"],
                }),
              });
              const llm = body.llm as
                | { badge?: string; simulated?: boolean }
                | undefined;
              setBadge(
                llm?.badge ??
                  (llm?.simulated ? "[Atom.Bridge / MCP Simulated]" : ""),
              );
            })
          }
        >
          Intent
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("action", async () => {
              await call(`/workspaces/${WS}/actions/default`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  requestId: `req_act_${Date.now()}`,
                  eventId: `evt_${Date.now()}`,
                  nodeId: "node_8",
                  expectedNodeVersion: 16,
                  input: { to: "Confirmed" },
                }),
              });
            })
          }
        >
          Action
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("ledger", async () => {
              await call(`/workspaces/${WS}/ledger`);
            })
          }
        >
          Ledger
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("offers", async () => {
              await call(`/workspaces/${WS}/offers`);
            })
          }
        >
          Offers
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("offer-intent", async () => {
              await call(`/workspaces/${WS}/offers/intent`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  offerId: "pilot-monthly",
                  partnerId: "partner_demo",
                }),
              });
            })
          }
        >
          Offer intent
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("funnel", async () => {
              await call(`/workspaces/${WS}/partners`);
            })
          }
        >
          Funnel
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("pcs-verify", async () => {
              const body = await call(`/workspaces/${WS}/intent-sessions`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  requestId: `req_verify_${Date.now()}`,
                  input: "pcs verify roundtrip",
                  mode: "CORRECT",
                  clientCapabilities: ["dna:patch", "llm"],
                }),
              });
              const replay = (body as { replay?: unknown } | null)?.replay;
              if (!replay) return;
              await call(`/workspaces/${WS}/pcs/verify`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify(replay),
              });
            })
          }
        >
          PCS verify
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("g2-wedge", async () => {
              await call(`/workspaces/${WS}/intent-sessions`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  requestId: `req_wedge_${Date.now()}`,
                  input:
                    "Create Booking entity with start Instant and status enum Open|Confirmed|Cancelled",
                  mode: "CORRECT",
                  clientCapabilities: ["dna:patch", "llm"],
                }),
              });
            })
          }
        >
          G2 wedge
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("partner", async () => {
              await call(`/workspaces/${WS}/partners`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  name: "Client Partner",
                  domain: "booking",
                }),
              });
            })
          }
        >
          Partner
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("session", async () => {
              const issued = await call(`/workspaces/${WS}/sessions/demo`, {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({ persona: "kund_a" }),
              });
              const sid =
                issued &&
                typeof issued === "object" &&
                "principal" in issued
                  ? (issued.principal as { sessionId?: string } | undefined)
                      ?.sessionId
                  : undefined;
              if (!sid) return;
              await call(`/workspaces/${WS}/sessions/me`, {
                headers: { authorization: `Bearer ${sid}` },
              });
            })
          }
        >
          Session
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("dna", async () => {
              await call(`/workspaces/${WS}/dna`);
            })
          }
        >
          DNA
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("revisions", async () => {
              await call(`/workspaces/${WS}/revisions`);
            })
          }
        >
          Revisions
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("graph-store", async () => {
              await call(`/workspaces/${WS}/graph-store`);
            })
          }
        >
          Graph store
        </button>
        <button
          type="button"
          className="ghost"
          disabled={pending}
          onClick={() =>
            run("checkpoint", async () => {
              await call(`/workspaces/${WS}/durable/checkpoint`, {
                method: "POST",
              });
            })
          }
        >
          Checkpoint
        </button>
      </div>
      <pre>{out}</pre>
        </div>
        {xrayOpen ? (
          <XRayInspector
            apiBaseUrl={API}
            telemetry={stream.lastTelemetry}
            streamGeneration={stream.streamGeneration}
            lastBridgeResults={stream.lastBridgeResults}
          />
        ) : null}
      </div>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(<App />);
