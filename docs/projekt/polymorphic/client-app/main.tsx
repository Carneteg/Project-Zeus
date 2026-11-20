/**
 * N4 — Minimal React client shell against N1 HTTP API (sample-data).
 */
import { useState, useTransition } from "react";
import { createRoot } from "react-dom/client";

const API =
  (import.meta as ImportMeta & { env?: { VITE_POLY_API?: string } }).env
    ?.VITE_POLY_API ?? "";

function App() {
  const [out, setOut] = useState("Ready.");
  const [badge, setBadge] = useState("");
  const [pending, start] = useTransition();

  async function call(path: string, init?: RequestInit) {
    const res = await fetch(`${API}${path}`, init);
    const text = await res.text();
    let parsed: unknown = text;
    try {
      parsed = JSON.parse(text);
    } catch {
      /* keep text */
    }
    setOut(JSON.stringify({ status: res.status, body: parsed }, null, 2));
    return parsed as Record<string, unknown>;
  }

  return (
    <main>
      <h1 className="brand">Polymorphic</h1>
      <p className="lead">
        React-skal mot HTTP API (sample-data). Health, intent och action — ingen
        Zeus-drift.
      </p>
      {badge ? <p className="badge">{badge}</p> : null}
      <div className="row">
        <button
          type="button"
          disabled={pending}
          onClick={() =>
            start(async () => {
              const live = await call("/health/live");
              const ready = await call("/health/ready");
              setOut(JSON.stringify({ live, ready }, null, 2));
            })
          }
        >
          Health
        </button>
        <button
          type="button"
          disabled={pending}
          onClick={() =>
            start(async () => {
              const body = await call("/workspaces/ws_demo/intent-sessions", {
                method: "POST",
                headers: { "content-type": "application/json" },
                body: JSON.stringify({
                  requestId: `req_${Date.now()}`,
                  input: "byt status på bokning",
                  clientCapabilities: ["dna:patch"],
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
            start(async () => {
              await call("/workspaces/ws_demo/actions/default", {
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
      </div>
      <pre>{out}</pre>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(<App />);
