/**
 * Guide §8 — persona switcher, time machine, X-Ray (0 LOC invariant).
 */
import { useEffect, useState } from "react";
import type { PersonaKey } from "./usePolymorphicStream";

interface SnapshotSummary {
  revision: number;
  description: string;
  timestamp?: string;
  nodeCount?: number;
}

export function ControlBar(props: {
  apiBaseUrl: string;
  persona: PersonaKey;
  activeRevision?: number;
  connected: boolean;
  xrayOpen: boolean;
  onSwitchPersona: (p: PersonaKey) => void;
  onToggleXray: () => void;
  onRestored: () => void;
}) {
  const [snapshots, setSnapshots] = useState<SnapshotSummary[]>([]);

  useEffect(() => {
    fetch(`${props.apiBaseUrl}/api/time-machine/snapshots`)
      .then((r) => r.json())
      .then((d: { snapshots?: SnapshotSummary[] }) =>
        setSnapshots(d.snapshots ?? []),
      )
      .catch(() => setSnapshots([]));
  }, [props.apiBaseUrl, props.activeRevision]);

  async function restore(revision: number) {
    await fetch(`${props.apiBaseUrl}/api/time-machine/restore`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-persona": "admin",
      },
      body: JSON.stringify({ revision }),
    });
    props.onRestored();
  }

  return (
    <header className="control-bar">
      <div className="row">
        <strong className="brand-sm">
          Polymorphic <span className="muted">v2.0.0</span>
        </strong>
        <span className={props.connected ? "pill live" : "pill offline"}>
          {props.connected ? "SSE LIVE" : "OFFLINE"}
        </span>
      </div>

      <div className="row persona-switch">
        {(["admin", "kund_a", "kund_b"] as PersonaKey[]).map((p) => (
          <button
            key={p}
            type="button"
            className={props.persona === p ? undefined : "ghost compact"}
            onClick={() => props.onSwitchPersona(p)}
          >
            {p === "admin" ? "Admin" : p === "kund_a" ? "Kund A" : "Kund B"}
          </button>
        ))}
      </div>

      <div className="row">
        <span className="muted">Tidsmaskin</span>
        {snapshots.map((s) => (
          <button
            key={s.revision}
            type="button"
            className={
              props.activeRevision === s.revision ? "compact" : "ghost compact"
            }
            title={s.description}
            onClick={() => void restore(s.revision)}
          >
            v{s.revision}
          </button>
        ))}
        <button
          type="button"
          className={props.xrayOpen ? "compact" : "ghost compact"}
          onClick={props.onToggleXray}
        >
          X-Ray
        </button>
      </div>
    </header>
  );
}

export function XRayInspector(props: {
  apiBaseUrl: string;
  telemetry: Record<string, number | undefined>;
  streamGeneration: number;
}) {
  const [xray, setXray] = useState<{
    linesOfCodeGenerated: number;
    snapshots?: unknown[];
  } | null>(null);

  useEffect(() => {
    fetch(`${props.apiBaseUrl}/api/xray`)
      .then((r) => r.json())
      .then(setXray)
      .catch(() => setXray(null));
  }, [props.apiBaseUrl, props.telemetry, props.streamGeneration]);

  return (
    <aside className="panel xray">
      <p className="eyebrow">X-Ray</p>
      <p className="xray-loc">
        {xray?.linesOfCodeGenerated ?? 0} lines of code generated
      </p>
      <p className="muted">
        Auto-MCP: <code>POST /mcp</code>
      </p>
      <p className="muted">streamGen {props.streamGeneration}</p>
      <dl className="metrics">
        {(
          ["tLlmMs", "tValidateMs", "tCommitMs", "tPushMs", "tRenderMs"] as const
        ).map((k) => (
          <div key={k} className="prop-row">
            <dt>{k}</dt>
            <dd>{props.telemetry[k] ?? "—"}</dd>
          </div>
        ))}
      </dl>
    </aside>
  );
}
