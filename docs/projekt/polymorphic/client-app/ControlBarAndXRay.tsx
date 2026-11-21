/**
 * Guide §8 — persona switcher, time machine, X-Ray (0 LOC invariant).
 */
import { useEffect, useState } from "react";
import { authJsonHeaders } from "./demoSession";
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
    void (async () => {
      try {
        const headers = await authJsonHeaders(props.apiBaseUrl, props.persona);
        const r = await fetch(`${props.apiBaseUrl}/api/time-machine/snapshots`, {
          headers,
        });
        const d = (await r.json()) as { snapshots?: SnapshotSummary[] };
        setSnapshots(d.snapshots ?? []);
      } catch {
        setSnapshots([]);
      }
    })();
  }, [props.apiBaseUrl, props.activeRevision, props.persona]);

  async function restore(revision: number) {
    const headers = await authJsonHeaders(props.apiBaseUrl, props.persona);
    await fetch(`${props.apiBaseUrl}/api/time-machine/restore`, {
      method: "POST",
      headers,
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

interface XrayOutboxEntry {
  id?: string;
  atom?: string;
  bridgeId?: string;
  simulatedInDemo?: boolean;
}

export function XRayInspector(props: {
  apiBaseUrl: string;
  telemetry: Record<string, number | undefined>;
  streamGeneration: number;
  /** Optional live bridge results from last node/patch mutation. */
  lastBridgeResults?: Array<{ badge?: string; simulated?: boolean }>;
}) {
  const [xray, setXray] = useState<{
    linesOfCodeGenerated: number;
    snapshots?: unknown[];
    outboxLog?: XrayOutboxEntry[];
  } | null>(null);

  useEffect(() => {
    fetch(`${props.apiBaseUrl}/api/xray`)
      .then((r) => r.json())
      .then((body: unknown) => {
        if (!body || typeof body !== "object" || Array.isArray(body)) {
          setXray(null);
          return;
        }
        const b = body as {
          linesOfCodeGenerated?: number;
          snapshots?: unknown[];
          outboxLog?: unknown;
        };
        const outboxLog = Array.isArray(b.outboxLog)
          ? (b.outboxLog as XrayOutboxEntry[])
          : [];
        setXray({
          linesOfCodeGenerated:
            typeof b.linesOfCodeGenerated === "number"
              ? b.linesOfCodeGenerated
              : 0,
          snapshots: b.snapshots,
          outboxLog,
        });
      })
      .catch(() => setXray(null));
    // Depend on primitive telemetry clocks (not the Record identity) so
    // outbox refetches after mutations without a fetch-per-render storm.
  }, [
    props.apiBaseUrl,
    props.streamGeneration,
    props.telemetry.tCommitMs,
    props.telemetry.tValidateMs,
    props.telemetry.tLlmMs,
  ]);

  const outbox = xray?.outboxLog ?? [];
  const bridges = props.lastBridgeResults;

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
      <p className="muted">Outbox / Integration Fabric ({outbox.length})</p>
      {outbox.length > 0 ? (
        <ul className="xray-outbox">
          {outbox.slice(-8).map((e, i) => (
            <li key={e.id ?? `${e.atom ?? "emit"}-${i}`}>
              <code>{e.atom ?? "emit"}</code>
              {e.bridgeId ? ` → ${e.bridgeId}` : ""}
              {e.simulatedInDemo ? " [simulated]" : ""}
            </li>
          ))}
        </ul>
      ) : null}
      {bridges && bridges.length > 0 ? (
        <p className="muted">
          Last bridge:{" "}
          {bridges
            .map((b) => b.badge ?? (b.simulated ? "simulated" : "ok"))
            .join(", ")}
        </p>
      ) : null}
    </aside>
  );
}
